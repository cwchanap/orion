import 'dart:async';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/components/board_endpoint_component.dart';

const _cell = 46.75; // the kit cell the halo blurs are authored for

/// Fails [failures] lookups, after [working] that go through.
class _FailingSheet implements GameSpriteSheet {
  _FailingSheet(this.delegate, {this.failures = 0, this.working = 0});

  final GameSpriteSheet delegate;
  int failures;
  int working;
  int lookups = 0;

  @override
  Sprite sprite(GameSprite sprite) {
    lookups += 1;
    if (working > 0) {
      working -= 1;
    } else if (failures > 0) {
      failures -= 1;
      throw StateError('sprite lookup failure');
    }
    return delegate.sprite(sprite);
  }
}

Future<Image> _rasterize(
  int width,
  int height,
  void Function(Canvas) draw,
) async {
  final recorder = PictureRecorder();
  draw(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

void _renderOnce(BoardEndpointComponent endpoint) {
  final recorder = PictureRecorder();
  endpoint.renderUpright(Canvas(recorder));
  recorder.endRecording().dispose();
}

/// Every image created from now on; whatever is left is disposed at the end.
List<Image> _trackImages() {
  final created = <Image>[];
  final previous = Image.onCreate;
  Image.onCreate = (image) {
    previous?.call(image);
    created.add(image);
  };
  addTearDown(() {
    Image.onCreate = previous;
    for (final image in created) {
      if (!image.debugDisposed) image.dispose();
    }
  });
  return created;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameSpriteSheet sheet;
  setUpAll(() async {
    sheet = GameSpriteSheet.fromImage(
      await Flame.images.load(GameSpriteSheet.fileName),
    );
  });

  BoardEndpointComponent make(
    BoardEndpoint endpoint, {
    GameSpriteSheet? spriteSheet,
  }) => BoardEndpointComponent(
    endpoint: endpoint,
    cellSize: _cell,
    spriteSheet: spriteSheet,
    position: Vector2(100, 200),
  );

  group('placement', () {
    /// The visible art's box around the cell's centre, in cells.
    Future<Rect> visibleArt(BoardEndpoint endpoint) async {
      final component = make(endpoint, spriteSheet: sheet);
      final sprite = sheet.sprite(endpoint.sprite);
      const size = 200;
      final image = await _rasterize(size, size, (canvas) {
        canvas.translate(size / 2, size / 2);
        sprite.renderRect(canvas, component.artRect);
      });
      final data = await image.toByteData(format: ImageByteFormat.rawRgba);
      image.dispose();
      Rect? box;
      for (var y = 0; y < size; y += 1) {
        for (var x = 0; x < size; x += 1) {
          if (data!.getUint8((y * size + x) * 4 + 3) < 128) continue;
          final pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
          box = box?.expandToInclude(pixel) ?? pixel;
        }
      }
      final art = box!.translate(-size / 2, -size / 2);
      return Rect.fromLTRB(
        art.left / _cell,
        art.top / _cell,
        art.right / _cell,
        art.bottom / _cell,
      );
    }

    test('the gate is 1.75 cells wide and stands just below the centre of its '
        'cell', () async {
      final art = await visibleArt(BoardEndpoint.gate);
      expect(art.width, closeTo(1.75, 0.08));
      expect(art.center.dx, closeTo(0, 0.08));
      expect(art.bottom, closeTo(0.12, 0.08));
    });

    test(
      'the Hearth is 1.12 cells wide and fills its cell to the front',
      () async {
        final art = await visibleArt(BoardEndpoint.hearth);
        expect(art.width, closeTo(1.12, 0.08));
        expect(art.center.dx, closeTo(0, 0.08));
        expect(art.bottom, closeTo(0.42, 0.08));
      },
    );

    test('the gate sorts behind its cell and the Hearth in front of it', () {
      expect(make(BoardEndpoint.gate).depth, 200 - _cell / 2);
      expect(make(BoardEndpoint.hearth).depth, 200 + _cell / 2);
    });

    test('only the Hearth casts a foot shadow', () {
      int marks(BoardEndpoint endpoint) {
        final canvas = TestRecordingCanvas();
        make(endpoint).renderLaneMarks(canvas);
        return canvas.invocations.length;
      }

      expect(marks(BoardEndpoint.gate), 0);
      expect(marks(BoardEndpoint.hearth), 1);
    });

    test('without a sheet each end is drawn as a circle on its feet', () async {
      for (final endpoint in BoardEndpoint.values) {
        final image = await _rasterize(120, 120, (canvas) {
          canvas.translate(60, 60);
          make(endpoint).renderUpright(canvas);
        });
        final data = await image.toByteData(format: ImageByteFormat.rawRgba);
        image.dispose();
        int alphaAt(double y) =>
            data!.getUint8(((60 + y * _cell).round() * 120 + 60) * 4 + 3);
        expect(alphaAt(endpoint.feetDrop - 0.1), 255, reason: endpoint.name);
        expect(alphaAt(endpoint.feetDrop + 0.1), 0, reason: endpoint.name);
      }
    });
  });

  group('halo', () {
    test('follows the art, not its padded sheet cell', () async {
      // The sheet cells of both ends, filled only in their right half.
      final source = await _rasterize(400, 300, (canvas) {
        final paint = Paint()..color = const Color(0xFFFFFFFF);
        canvas
          ..drawRect(const Rect.fromLTRB(50, 200, 100, 300), paint)
          ..drawRect(const Rect.fromLTRB(150, 200, 200, 300), paint);
      });
      addTearDown(source.dispose);
      for (final endpoint in BoardEndpoint.values) {
        final component = make(
          endpoint,
          spriteSheet: GameSpriteSheet.fromImage(source),
        );
        addTearDown(component.onRemove);
        await component.ensureHalo();
        final image = await _rasterize(300, 300, (canvas) {
          canvas.translate(150, 150);
          component.renderUpright(canvas);
        });
        final data = await image.toByteData(format: ImageByteFormat.rawRgba);
        image.dispose();
        final art = component.artRect;
        List<int> pixelAt(double x) {
          final index =
              ((150 + art.center.dy).round() * 300 + (150 + x).round()) * 4;
          return [for (var i = 0; i < 4; i += 1) data!.getUint8(index + i)];
        }

        final beside = pixelAt(art.right + 6);
        final empty = pixelAt(art.left - 6);
        expect(beside[3], greaterThan(20), reason: '${endpoint.name}: $beside');
        expect(empty[3], lessThan(beside[3] / 2), reason: endpoint.name);
        // Ice blue for the gate, amber for the Hearth.
        expect(
          beside[2] > beside[0],
          endpoint == BoardEndpoint.gate,
          reason: '${endpoint.name}: $beside',
        );
      }
    });

    test('one failed attempt is made up for by the next', () async {
      final failing = _FailingSheet(sheet, failures: 1);
      final gate = make(BoardEndpoint.gate, spriteSheet: failing);
      addTearDown(gate.onRemove);

      await gate.ensureHalo();

      expect(gate.hasHalo, isTrue);
      expect(failing.lookups, 2);
    });

    test('errors stay inside the component, from a frame or a mount', () async {
      for (final fromFrame in [true, false]) {
        // A frame looks its sprite up before it starts the bake.
        final failing = _FailingSheet(
          sheet,
          working: fromFrame ? 1 : 0,
          failures: 2,
        );
        final gate = make(BoardEndpoint.gate, spriteSheet: failing);
        addTearDown(gate.onRemove);
        final uncaught = <Object>[];
        await runZonedGuarded(() async {
          fromFrame ? _renderOnce(gate) : gate.onMount();
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }, (error, stack) => uncaught.add(error));
        expect(failing.failures, 0, reason: 'the injected errors were reached');
        expect(uncaught, isEmpty);
      }
    });

    testWidgets('removing the component drops the halo, and a remount bakes a '
        'new one', (tester) async {
      final game = FlameGame();
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.runAsync(() async {
        final created = _trackImages();
        final gate = make(BoardEndpoint.gate, spriteSheet: sheet);
        for (var mount = 0; mount < 2; mount += 1) {
          game
            ..add(gate)
            ..processLifecycleEvents();
          await gate.ensureHalo();
          expect(gate.hasHalo, isTrue);
          expect(created.where((image) => !image.debugDisposed), hasLength(1));

          gate.removeFromParent();
          game.processLifecycleEvents();
          expect(created.every((image) => image.debugDisposed), isTrue);
        }
      });
    });

    testWidgets('removal during a bake leaves no image behind', (tester) async {
      final game = FlameGame();
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.runAsync(() async {
        final created = _trackImages();
        final gate = make(BoardEndpoint.gate, spriteSheet: sheet);
        game
          ..add(gate)
          ..processLifecycleEvents();
        final bake = gate.ensureHalo();
        expect(created, isNotEmpty);
        gate.removeFromParent();
        game.processLifecycleEvents();
        await bake;
        expect(gate.hasHalo, isFalse);
        expect(created.every((image) => image.debugDisposed), isTrue);
      });
    });
  });

  test('a sheet that keeps failing is asked only a few times', () async {
    final failing = _FailingSheet(sheet, failures: 1000);
    final gate = make(BoardEndpoint.gate, spriteSheet: failing);
    addTearDown(gate.onRemove);
    for (var frame = 0; frame < 10; frame += 1) {
      _renderOnce(gate);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(failing.lookups, lessThanOrEqualTo(4));
  });
}
