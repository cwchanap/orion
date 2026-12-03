import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_path_tiles.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/components/board_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_layout.dart';

Path _line(double length) => Path()
  ..moveTo(0, 0)
  ..lineTo(length, 0);

double _totalLength(Path path) =>
    path.computeMetrics().fold<double>(0, (sum, metric) => sum + metric.length);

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

Future<Image> _asymmetricMarkerSheet() => _rasterize(400, 300, (canvas) {
  final paint = Paint()..color = const Color(0xffffffff);
  // The markers occupy atlas cells 8 and 9. Their unequal padding makes the
  // direction of each shadow measurable without relying on shipped artwork.
  canvas.drawRect(const Rect.fromLTRB(15, 201, 85, 270), paint);
  canvas.drawRect(const Rect.fromLTRB(115, 215, 198, 270), paint);
});

Future<List<int>> _rgbaAt(Image image, int x, int y) async {
  final data = await image.toByteData(format: ImageByteFormat.rawRgba);
  final index = (y * image.width + x) * 4;
  return [
    data!.getUint8(index),
    data.getUint8(index + 1),
    data.getUint8(index + 2),
    data.getUint8(index + 3),
  ];
}

class _MarkerSheetProbe implements GameSpriteSheet {
  _MarkerSheetProbe(
    this.delegate, {
    this.failOnce = false,
    this.alwaysFail = false,
    this.failSprite = GameSprite.spawnGate,
    this.failLookup = 1,
  });

  final GameSpriteSheet delegate;
  bool failOnce;
  final bool alwaysFail;
  final GameSprite failSprite;
  final int failLookup;
  int matchingLookups = 0;
  final List<GameSprite> calls = [];

  @override
  Sprite sprite(GameSprite sprite) {
    calls.add(sprite);
    if (sprite == failSprite) matchingLookups++;
    if (sprite == failSprite &&
        (alwaysFail || (failOnce && matchingLookups == failLookup))) {
      failOnce = false;
      throw StateError('transient marker lookup failure');
    }
    return delegate.sprite(sprite);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a failed spawn shadow does not prevent a successful core shadow',
    () async {
      final source = await Flame.images.load(GameSpriteSheet.fileName);
      final sheet = _MarkerSheetProbe(
        GameSpriteSheet.fromImage(source),
        alwaysFail: true,
        failSprite: GameSprite.spawnGate,
      );
      final created = <Image>[];
      final previousOnCreate = Image.onCreate;
      Image.onCreate = (image) {
        previousOnCreate?.call(image);
        created.add(image);
      };
      final board = BoardComponent(
        cellSize: 20,
        pathCells: BoardLayout.pathCells,
        spriteSheet: sheet,
      );
      addTearDown(() {
        Image.onCreate = previousOnCreate;
        board.onRemove();
        for (final image in created) {
          if (!image.debugDisposed) image.dispose();
        }
      });
      await board.ensureMarkerShadows();
      expect(sheet.calls, [
        GameSprite.spawnGate,
        GameSprite.spawnGate,
        GameSprite.baseReactor,
      ]);
      final liveImages = created
          .where((image) => !image.debugDisposed)
          .toList();
      expect(liveImages, hasLength(1));
      board.onRemove();
      expect(created.every((image) => image.debugDisposed), isTrue);
    },
  );

  testWidgets('remounting a removed board rebuilds marker shadows', (
    tester,
  ) async {
    final image = await tester.runAsync(
      () => Flame.images.load(GameSpriteSheet.fileName),
    );
    final sheet = _MarkerSheetProbe(GameSpriteSheet.fromImage(image!));
    final game = FlameGame();
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();

    final created = <Image>[];
    final previousOnCreate = Image.onCreate;
    Image.onCreate = (img) {
      previousOnCreate?.call(img);
      created.add(img);
    };
    addTearDown(() {
      Image.onCreate = previousOnCreate;
      for (final img in created) {
        if (!img.debugDisposed) img.dispose();
      }
    });

    await tester.runAsync(() async {
      final board = BoardComponent(
        cellSize: 20,
        pathCells: BoardLayout.pathCells,
        spriteSheet: sheet,
      );
      game.add(board);
      game.processLifecycleEvents();
      await board.ensureMarkerShadows();
      final firstRender = PictureRecorder();
      board.render(Canvas(firstRender));
      firstRender.endRecording().dispose();

      final firstBatch = created.where((img) => !img.debugDisposed).toList();
      expect(firstBatch, hasLength(2));

      board.removeFromParent();
      game.processLifecycleEvents();
      expect(firstBatch.every((img) => img.debugDisposed), isTrue);

      created.clear();
      game.add(board);
      game.processLifecycleEvents();
      expect(board.isMounted, isTrue);
      await board.ensureMarkerShadows();
      final secondRender = PictureRecorder();
      board.render(Canvas(secondRender));
      secondRender.endRecording().dispose();

      final secondBatch = created.where((img) => !img.debugDisposed).toList();
      expect(secondBatch, hasLength(2));
      board.removeFromParent();
      game.processLifecycleEvents();
      expect(created.every((img) => img.debugDisposed), isTrue);
    });
  });

  for (final checkDisposal in [false, true]) {
    testWidgets(
      checkDisposal
          ? 'removing a board during a marker bake disposes every produced image'
          : 'removing a board during a marker bake stops later markers',
      (tester) async {
        final image = await tester.runAsync(
          () => Flame.images.load(GameSpriteSheet.fileName),
        );
        final sheet = _MarkerSheetProbe(GameSpriteSheet.fromImage(image!));
        final game = FlameGame();
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        expect(game.isMounted, isTrue);

        final created = <Image>[];
        final previousOnCreate = Image.onCreate;
        Image.onCreate = (image) {
          previousOnCreate?.call(image);
          created.add(image);
        };
        addTearDown(() {
          Image.onCreate = previousOnCreate;
          for (final image in created) {
            if (!image.debugDisposed) image.dispose();
          }
        });

        await tester.runAsync(() async {
          final board = BoardComponent(
            cellSize: 20,
            pathCells: BoardLayout.pathCells,
            spriteSheet: sheet,
          );
          game.add(board);
          game.processLifecycleEvents();
          expect(board.isMounted, isTrue);
          final bake = board.ensureMarkerShadows();
          expect(sheet.calls, [GameSprite.spawnGate]);
          expect(created, isNotEmpty);
          board.removeFromParent();
          game.processLifecycleEvents();
          expect(board.isRemoved, isTrue);
          await bake;
          if (checkDisposal) {
            expect(
              created.every((image) => image.debugDisposed),
              isTrue,
              reason: 'no image produced by a removed board may remain owned',
            );
          } else {
            expect(
              sheet.calls,
              [GameSprite.spawnGate],
              reason: 'removal must prevent the core marker bake from starting',
            );
          }
        });
      },
    );
  }

  for (final failedSprite in [GameSprite.spawnGate, GameSprite.baseReactor]) {
    test(
      'a transient $failedSprite bake error does not poison subsequent attempts',
      () async {
        final sheet = _MarkerSheetProbe(
          GameSpriteSheet.fromImage(
            await Flame.images.load(GameSpriteSheet.fileName),
          ),
          failOnce: true,
          failSprite: failedSprite,
        );
        final board = BoardComponent(
          cellSize: 20,
          pathCells: BoardLayout.pathCells,
          spriteSheet: sheet,
        );
        addTearDown(board.onRemove);
        final errors = <Object>[];
        final completed = <bool>[];
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            await board.ensureMarkerShadows();
            completed.add(true);
          } catch (error) {
            errors.add(error);
            completed.add(false);
          }
        }
        expect(
          sheet.calls.where((sprite) => sprite == failedSprite).length,
          2,
          reason: 'a transient failure must leave a way to retry the marker',
        );
        expect(sheet.calls, contains(GameSprite.baseReactor));
        expect(errors.length, lessThanOrEqualTo(1));
        expect(completed.last, isTrue);
      },
    );
  }

  for (final startFromRender in [false, true]) {
    test('fire-and-forget marker bake errors stay inside the board from '
        '${startFromRender ? 'render' : 'onMount'}', () async {
      final sheet = _MarkerSheetProbe(
        GameSpriteSheet.fromImage(
          await Flame.images.load(GameSpriteSheet.fileName),
        ),
        failOnce: true,
        failLookup: startFromRender ? 2 : 1,
      );
      final board = BoardComponent(
        cellSize: 20,
        pathCells: BoardLayout.pathCells,
        spriteSheet: sheet,
      );
      addTearDown(board.onRemove);
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        if (startFromRender) {
          final recorder = PictureRecorder();
          board.render(Canvas(recorder));
          recorder.endRecording().dispose();
        } else {
          board.onMount();
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }, (error, stack) => uncaught.add(error));
      expect(sheet.failOnce, isFalse, reason: 'the injected error was reached');
      expect(uncaught, isEmpty);
    });
  }

  test(
    'persistent render sprite lookup failure falls back without retrying every frame',
    () async {
      final sheet = _MarkerSheetProbe(
        GameSpriteSheet.fromImage(
          await Flame.images.load(GameSpriteSheet.fileName),
        ),
        alwaysFail: true,
      );
      final board = BoardComponent(
        cellSize: 20,
        pathCells: BoardLayout.pathCells,
        spriteSheet: sheet,
      );
      addTearDown(board.onRemove);
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        for (var frame = 0; frame < 10; frame++) {
          final recorder = PictureRecorder();
          try {
            board.render(Canvas(recorder));
          } catch (error) {
            uncaught.add(error);
          }
          recorder.endRecording().dispose();
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }, (error, stack) => uncaught.add(error));
      expect(uncaught, isEmpty);
      expect(
        sheet.calls.where((sprite) => sprite == GameSprite.spawnGate).length,
        lessThanOrEqualTo(4),
      );
    },
  );

  group('BoardComponent.dashed', () {
    test('cuts a line into dash/gap segments', () {
      final result = BoardComponent.dashed(_line(100), dash: 10, gap: 10);

      // 100 units at a 20-unit period: dashes at 0, 20, 40, 60, 80.
      expect(result.computeMetrics().length, 5);
      expect(_totalLength(result), closeTo(50, 0.01));
    });

    test('clips the trailing dash to the end of the line', () {
      final result = BoardComponent.dashed(_line(25), dash: 10, gap: 10);

      // Dashes at 0-10 and 20-25: the last one is cut short, not extended.
      expect(result.computeMetrics().length, 2);
      expect(_totalLength(result), closeTo(15, 0.01));
    });

    test('returns the undashed line for a non-positive dash', () {
      // A zero dash would advance the walk by nothing and never terminate.
      final result = BoardComponent.dashed(_line(100), dash: 0, gap: 0);

      expect(_totalLength(result), closeTo(100, 0.01));
    });
  });

  group('BoardComponent path rendering', () {
    void renderTo(BoardComponent board) {
      final recorder = PictureRecorder();
      board.render(Canvas(recorder));
      recorder.endRecording();
    }

    test('renders a multi-cell path', () {
      final board = BoardComponent(
        cellSize: 32,
        pathCells: const [
          GridPosition(0, 0),
          GridPosition(1, 0),
          GridPosition(1, 1),
        ],
      );

      expect(() => renderTo(board), returnsNormally);
    });

    test('renders a single-cell path', () {
      final board = BoardComponent(
        cellSize: 32,
        pathCells: const [GridPosition(0, 0)],
      );

      expect(() => renderTo(board), returnsNormally);
    });

    test('renders a degenerate board before the first resize', () {
      final board = BoardComponent(
        cellSize: 0,
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
      );

      expect(() => renderTo(board), returnsNormally);
    });
  });

  test('path tile sprites are resolved once across repeated frames', () async {
    final tileSheet = await Flame.images.load(GamePathTiles.fileName);
    final tiles = _CountingPathTiles(GamePathTiles.fromImage(tileSheet));
    final board = BoardComponent(
      cellSize: 20,
      pathCells: BoardLayout.pathCells,
      pathTiles: tiles,
    );

    for (var frame = 0; frame < 2; frame++) {
      final recorder = PictureRecorder();
      board.render(Canvas(recorder));
      recorder.endRecording().dispose();
    }

    expect(tiles.spriteCalls, BoardLayout.pathCells.length);
  });

  group('BoardComponent path tile render fixtures', () {
    // The real snow-road sheet is a 4x2 atlas of 444x444 tiles. Rendering
    // the board at that native cell size maps every rendered pixel 1:1 onto
    // a sheet pixel, so the painted output can be compared against the tile
    // art exactly: a deflated tile draw, a swapped tile, or a lane paint
    // over the road all break the equality.
    const cell = 444.0;

    Future<Image> renderBoardRegion(
      List<GridPosition> pathCells,
      Rect region, {
      bool showsEndpointMarkers = true,
    }) async {
      final tileSheet = await Flame.images.load(GamePathTiles.fileName);
      final board = BoardComponent(
        cellSize: cell,
        pathCells: pathCells,
        pathTiles: GamePathTiles.fromImage(tileSheet),
        showsEndpointMarkers: showsEndpointMarkers,
      );
      return _rasterize(region.width.round(), region.height.round(), (canvas) {
        canvas.translate(-region.left, -region.top);
        board.render(canvas);
      });
    }

    /// The sheet pixel the rendered board pixel at [boardPoint] must equal:
    /// the tile drawn for [pathCell], sampled at the same cell-local spot.
    Future<List<int>> expectedTilePixel(
      Image tileSheet,
      GridPosition pathCell,
      Offset boardPoint,
      List<GridPosition> pathCells,
    ) async {
      final src = GamePathTiles.sourceRectFor(
        GamePathTiles.tileForCell(pathCell, pathCells),
        imageWidth: tileSheet.width.toDouble(),
        imageHeight: tileSheet.height.toDouble(),
      );
      final local =
          boardPoint - Offset(pathCell.column * cell, pathCell.row * cell);
      return _rgbaAt(
        tileSheet,
        (src.left + local.dx).round(),
        (src.top + local.dy).round(),
      );
    }

    test('adjacent straight cells join seamlessly and the road keeps its '
        'own color, not lane paint', () async {
      final tileSheet = await Flame.images.load(GamePathTiles.fileName);
      const pathCells = [
        GridPosition(0, 1),
        GridPosition(1, 1),
        GridPosition(2, 1),
        GridPosition(3, 1),
      ];
      final row = await renderBoardRegion(
        pathCells,
        Rect.fromLTWH(0, cell, 4 * cell, cell),
      );
      Future<List<int>> renderedAt(Offset boardPoint) =>
          _rgbaAt(row, boardPoint.dx.round(), (boardPoint.dy - cell).round());
      Future<List<int>> expectedAt(GridPosition pathCell, Offset boardPoint) =>
          expectedTilePixel(tileSheet, pathCell, boardPoint, pathCells);

      // (a) The seam between the two straight cells: both edge pixels carry
      // the tile's connector color, so neither cell is deflated away from
      // the join (a 1px deflation leaves background on the seam).
      const seamLeft = Offset(2 * cell - 1, 1.5 * cell);
      const seamRight = Offset(2 * cell, 1.5 * cell);
      expect(
        await renderedAt(seamLeft),
        await expectedAt(pathCells[1], seamLeft),
        reason:
            'the straight cell left of the seam must paint its road to '
            'the cell edge',
      );
      expect(
        await renderedAt(seamRight),
        await expectedAt(pathCells[2], seamRight),
        reason:
            'the straight cell right of the seam must paint its road to '
            'the cell edge',
      );

      // (d) The road reads as the snow-road tile at the cell center —
      // exactly where the removed cyan lane core/chevron paint would have
      // landed.
      const roadCenter = Offset(2.5 * cell, 1.5 * cell);
      final road = await renderedAt(roadCenter);
      expect(
        road,
        await expectedAt(pathCells[2], roadCenter),
        reason: 'the road center must be the tile art, untouched',
      );
      expect(
        road[0],
        greaterThan(120),
        reason: 'a cyan-only lane color (r=0x46) must not cover the road',
      );

      // (c) The cap keeps snow on its non-connecting edge. Sampled at the
      // closed edge's far corners — the only cap pixels the spawn marker
      // (radius 0.675·cell) leaves uncovered. (The end cap's cell is fully
      // covered by its base marker, radius 0.725·cell, so it has no
      // sampleable closed-edge pixel in a bare board.)
      for (final point in [
        const Offset(2, cell + 2),
        const Offset(2, 2 * cell - 3),
      ]) {
        expect(
          await renderedAt(point),
          await expectedAt(pathCells.first, point),
          reason: 'the start cap must keep the tile art on its closed edge',
        );
        expect(
          (await renderedAt(point))[0],
          greaterThan(200),
          reason:
              'the start cap closed edge must stay snow, not road or '
              'lane paint',
        );
      }
    });

    test('a vertical start cap turns its road into the route join', () async {
      final tileSheet = await Flame.images.load(GamePathTiles.fileName);
      const pathCells = [
        GridPosition(3, 1),
        GridPosition(3, 2),
        GridPosition(3, 3),
      ];
      // Markers cover the join, so this fixture renders the bare board.
      final crop = await renderBoardRegion(
        pathCells,
        const Rect.fromLTWH(3 * cell, cell, cell, cell),
        showsEndpointMarkers: false,
      );
      addTearDown(crop.dispose);
      final start = pathCells.first;
      final (tile, quarterTurns) = GamePathTiles.placementForCell(
        start,
        pathCells,
      );
      expect((tile, quarterTurns), (GamePathTile.startCap, 1));
      final src = GamePathTiles.sourceRectFor(
        tile,
        imageWidth: tileSheet.width.toDouble(),
        imageHeight: tileSheet.height.toDouble(),
      );
      // A +90° draw maps source (x, y) to board (cell - y, x), so the join
      // at the south edge samples the cap's authored east edge.
      for (final local in [
        const Offset(cell / 2, cell - 3), // south join: road
        const Offset(3, cell / 2), // west edge: snow
      ]) {
        final rendered = await _rgbaAt(
          crop,
          local.dx.round(),
          local.dy.round(),
        );
        final expected = await _rgbaAt(
          tileSheet,
          (src.left + local.dy).round(),
          (src.top + cell - 1 - local.dx).round(),
        );
        expect(
          rendered,
          expected,
          reason: 'the start cap must be drawn turned into the route',
        );
      }
      expect(
        (await _rgbaAt(crop, (cell / 2).round(), cell.round() - 3))[0],
        lessThan(180),
        reason: 'the turned cap must keep road, not snow, on the join',
      );
    });

    test('a corner tile paints both joining edges and keeps its outer '
        'corner snow', () async {
      final tileSheet = await Flame.images.load(GamePathTiles.fileName);
      const pathCells = [
        GridPosition(3, 2),
        GridPosition(2, 2),
        GridPosition(2, 1),
        GridPosition(1, 1),
        GridPosition(1, 0),
        GridPosition(0, 0),
      ];
      const cornerCell = GridPosition(1, 1);
      expect(
        GamePathTiles.tileForCell(cornerCell, pathCells),
        GamePathTile.cornerNorthEast,
      );
      // The corner sits two cells from either cap, so the endpoint markers
      // cannot cover any probed pixel of its cell.
      final crop = await renderBoardRegion(
        pathCells,
        Rect.fromLTWH(cell, cell, 2 * cell, 2 * cell),
      );
      Future<List<int>> renderedAt(Offset boardPoint) => _rgbaAt(
        crop,
        (boardPoint.dx - cell).round(),
        (boardPoint.dy - cell).round(),
      );
      Future<List<int>> expectedAt(Offset boardPoint) =>
          expectedTilePixel(tileSheet, cornerCell, boardPoint, pathCells);

      // (b) Both joining edges carry the connector color out to the cell
      // edge — a deflated tile draw would leave background here.
      const northEdge = Offset(1.5 * cell, cell + 2);
      const eastEdge = Offset(2 * cell - 1, 1.5 * cell);
      for (final edge in [northEdge, eastEdge]) {
        final pixel = await renderedAt(edge);
        expect(
          pixel,
          await expectedAt(edge),
          reason:
              'the corner tile must paint its connector to the cell '
              'edge',
        );
        expect(
          pixel[0],
          lessThan(200),
          reason: 'the corner joining edge must read as road, not snow',
        );
      }

      // The outer corner turns away: south-west stays snow — the road does
      // not fill the whole cell (no lane-paint rectangle over the cell).
      const outerCorner = Offset(cell + 3, 2 * cell - 6);
      final outer = await renderedAt(outerCorner);
      expect(
        outer,
        await expectedAt(outerCorner),
        reason: 'the corner outer corner must stay tile art',
      );
      expect(
        outer[0],
        greaterThan(200),
        reason:
            'the corner outer corner must stay snow, not road or lane '
            'paint',
      );

      // The road through the corner keeps the tile's own color at the
      // center — no cyan lane paint over it.
      const center = Offset(1.5 * cell, 1.5 * cell);
      final road = await renderedAt(center);
      expect(
        road,
        await expectedAt(center),
        reason: 'the corner road center must be the tile art, untouched',
      );
      expect(
        road[0],
        greaterThan(120),
        reason: 'a cyan-only lane color (r=0x46) must not cover the road',
      );
    });

    test(
      'no pixel of a straight cell reads as the removed chevron cyan',
      () async {
        const pathCells = [
          GridPosition(0, 1),
          GridPosition(1, 1),
          GridPosition(2, 1),
          GridPosition(3, 1),
        ];
        // A straight cell between the caps; the endpoint markers overlap
        // only its outer edges (~100px of the right edge at this cell
        // size), so the scan still samples mostly marker-free road.
        final cellImage = await renderBoardRegion(
          pathCells,
          Rect.fromLTWH(2 * cell, cell, cell, cell),
        );
        final data = await cellImage.toByteData(
          format: ImageByteFormat.rawRgba,
        );

        // The deleted lane's chevron paint: 0xBF46E6FF (round caps/joins).
        // This render has no placement preview active, so the paint tested
        // here is the full-alpha variant, whose compositions stay strongly
        // cyan-dominant (green and blue far above red). The dimmer
        // placement-preview variant (0x5946E6FF) can fall below the
        // dominance cutoff at partial coverage (g−r ≈ 28), so the threshold
        // is calibrated against the paint this test actually renders; the
        // shipped snow-road tile never exceeds g−r = 33 anywhere (its road
        // is blue-gray, its snow near-white), so the threshold still
        // separates art from the active-run chevron paint on both sides.
        bool readsAsChevron(int r, int g, int b) =>
            b - r >= 55 && g - r >= 45 && b >= g - 8;

        // Scan the whole cell on a 2px grid — a thin diagonal stroke slips
        // between single-point samples, not between these. The 1px tile seam
        // on either cell edge is excluded.
        final hits = <Offset>[];
        for (var y = 0; y < cell; y += 2) {
          for (var x = 1; x < cell - 1; x += 2) {
            final index = (y * cellImage.width + x) * 4;
            if (readsAsChevron(
              data!.getUint8(index),
              data.getUint8(index + 1),
              data.getUint8(index + 2),
            )) {
              hits.add(Offset(x.toDouble(), y.toDouble()));
            }
          }
        }
        expect(
          hits,
          isEmpty,
          reason:
              'the old flow-chevron cyan must stay off the path tiles; '
              'near-cyan pixels at ${hits.take(5)}',
        );
      },
    );
  });

  group('BoardComponent range ring', () {
    BoardComponent previewBoard() =>
        BoardComponent(
            cellSize: 32,
            pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
          )
          ..previewActive = true
          ..previewCandidate = const GridPosition(4, 4)
          ..previewAllowed = true
          ..previewRange = 90;

    void renderTo(BoardComponent board) {
      final recorder = PictureRecorder();
      board.render(Canvas(recorder));
      recorder.endRecording();
    }

    test('is dashed, not a solid circle', () {
      const radius = 90.0;
      final board = previewBoard();

      final ring = board.rangeRingPath(Offset.zero, radius);

      // Equal dash and gap, so about half the circumference survives. The
      // slack absorbs what computeMetrics loses walking a polyline
      // approximation of the oval.
      const circumference = 2 * math.pi * radius;
      expect(
        _totalLength(ring),
        closeTo(circumference / 2, 0.1 * circumference / 2),
      );
      expect(ring.computeMetrics().length, greaterThan(20));
    });

    test('is the artboard\'s naniteGreen, at full-strength 2px', () {
      final board = previewBoard();

      renderTo(board);

      // The ring belongs to the allowed state, so it matches the buildable
      // cell's green rather than the dragged tower's own colour.
      expect(
        board.rangeRingPaint.color.toARGB32(),
        const Color(0xB37BE495).toARGB32(),
      );
      expect(board.rangeRingPaint.strokeWidth, 2);
    });

    test('renders without throwing over a blocked candidate', () {
      final board = previewBoard()..previewAllowed = false;

      expect(() => renderTo(board), returnsNormally);
    });
  });

  group('BoardComponent placement grid', () {
    void renderTo(BoardComponent board) {
      final recorder = PictureRecorder();
      board.render(Canvas(recorder));
      recorder.endRecording();
    }

    BoardComponent board() => BoardComponent(
      cellSize: 32,
      pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    );

    test('is hidden at rest and shown while a placement is armed', () {
      // The artboard draws cell lines only while armed; at rest the board is
      // its own art.
      expect(board().showsPlacementGrid, isFalse);

      final armed = board()
        ..previewActive = true
        ..previewCandidate = const GridPosition(4, 4);

      expect(armed.showsPlacementGrid, isTrue);
      expect(() => renderTo(armed), returnsNormally);
    });

    test('is naniteGreen at the artboard alpha, not grey chrome', () {
      expect(
        board().gridPaint.color.toARGB32(),
        const Color(0x2E7BE495).toARGB32(),
      );
    });

    test('a selected cell alone does not arm the grid', () {
      // Selecting a cell shows its highlight; only a placement shows the grid.
      final selected = board()..selectedCell = const GridPosition(2, 2);

      expect(selected.showsSelectionHighlight, isTrue);
      expect(selected.showsPlacementGrid, isFalse);
    });
  });

  group('BoardComponent board.js readability (HPA-699)', () {
    const cell = 40.0;

    BoardComponent board() =>
        BoardComponent(cellSize: cell, pathCells: BoardLayout.pathCells);

    Future<Image> renderBoard() => _rasterize(
      (BoardLayout.columns * cell).ceil(),
      (BoardLayout.rows * cell).ceil(),
      board().render,
    );

    test('a faint always-on grid borders every cell', () async {
      final image = await renderBoard();
      final pixel = await _rgbaAt(image, cell.round(), (8.5 * cell).round());
      expect(pixel[3], greaterThan(0));
      expect(pixel[2], greaterThanOrEqualTo(pixel[0]));
    });

    test('the spawn marker reads larger than its cell', () async {
      final image = await renderBoard();
      final pixel = await _rgbaAt(
        image,
        (0.5 * cell).round(),
        (1.0 * cell).round(),
      );
      expect(pixel[3], greaterThan(0));
    });

    test('the core marker reads larger than its cell', () async {
      final image = await renderBoard();
      final pixel = await _rgbaAt(
        image,
        (6.95 * cell).round(),
        (10.5 * cell).round(),
      );
      expect(pixel[3], greaterThan(0));
    });

    test('cell geometry stays aligned with BoardLayout after the repaint', () {
      final component = board();
      for (final position in BoardLayout.pathCells) {
        expect(
          component.cellCenter(position),
          BoardLayout.cellCenter(
            position,
            cellSize: cell,
            boardOrigin: Offset.zero,
          ),
        );
        expect(
          component.cellRect(position).contains(component.cellCenter(position)),
          isTrue,
        );
      }
    });

    test(
      'the field grid is the kit cyan at seven percent, not opaque',
      () async {
        final image = await renderBoard();
        final pixel = await _rgbaAt(image, cell.round(), (8.5 * cell).round());
        expect(
          pixel[3],
          allOf(greaterThan(4), lessThan(64)),
          reason:
              'rgba(70,230,255,.07) composites to a faint line; an opaque '
              'grid tile is off-kit',
        );
        expect(pixel[2], greaterThanOrEqualTo(pixel[0]));
        expect(pixel[1], greaterThan(pixel[0]));
      },
    );

    test('the spawn marker fills the kit 1.35C disc and no more', () async {
      final image = await renderBoard();
      final covered = await _rgbaAt(
        image,
        (0.5 * cell).round(),
        (0.84 * cell).round(),
      );
      expect(
        covered[3],
        greaterThan(0),
        reason:
            'the kit spawn rift spans C*1.35; 0.66C from centre must still '
            'be inside the disc',
      );
      final outside = await _rgbaAt(
        image,
        (0.5 * cell).round(),
        (0.78 * cell).round(),
      );
      expect(
        outside[3],
        lessThan(20),
        reason:
            '0.72C from centre is outside a 1.35C marker: only the kit '
            'halo\'s faint Gaussian tail may reach it now — an opaque disc '
            'covering the probe still means the spawn inherited the '
            'core\'s larger size',
      );
    });

    test('the core marker fills the kit 1.45C disc and no more', () async {
      final image = await renderBoard();
      final covered = await _rgbaAt(
        image,
        (6.80 * cell).round(),
        (10.5 * cell).round(),
      );
      expect(
        covered[3],
        greaterThan(0),
        reason:
            'the kit core spans C*1.45; 0.70C from centre must still be '
            'inside the disc',
      );
      final outside = await _rgbaAt(
        image,
        (6.69 * cell).round(),
        (10.5 * cell).round(),
      );
      expect(
        outside[3],
        lessThan(20),
        reason:
            '0.81C from centre is outside a 1.45C marker: only the kit '
            'halo\'s faint Gaussian tail may reach it now — an opaque disc '
            'covering the probe still means the core grew past its kit '
            'size',
      );
    });
  });

  group('BoardComponent board.js acceptance — sprite marker drop-shadows '
      '(fix round 2)', () {
    const cell = 46.75;

    Future<Image> renderKitBoard({
      GameSpriteSheet? spriteSheet,
      double pad = 0,
    }) async {
      final board = BoardComponent(
        cellSize: cell,
        pathCells: BoardLayout.pathCells,
        spriteSheet: spriteSheet,
      );
      await board.ensureMarkerShadows();
      return _rasterize(
        (BoardLayout.columns * cell + pad * 2).ceil(),
        (BoardLayout.rows * cell + pad * 2).ceil(),
        (canvas) {
          canvas.translate(pad, pad);
          board.render(canvas);
        },
      );
    }

    test('the spawn sprite casts the kit cyan drop-shadow beyond its art '
        'rect', () async {
      final sheet = GameSpriteSheet.fromImage(
        await Flame.images.load(GameSpriteSheet.fileName),
      );
      final image = await renderKitBoard(spriteSheet: sheet);
      final data = await image.toByteData(format: ImageByteFormat.rawRgba);
      int alphaAt(int x, int y) =>
          data!.getUint8((y * image.width + x) * 4 + 3);
      int redAt(int x, int y) => data!.getUint8((y * image.width + x) * 4);
      int blueAt(int x, int y) => data!.getUint8((y * image.width + x) * 4 + 2);

      final x = (0.5 * cell).round();
      var strongCyan = 0;
      for (var y = (0.62 * cell).ceil(); y <= (0.81 * cell).floor(); y++) {
        if (alphaAt(x, y) >= 8 && blueAt(x, y) > redAt(x, y)) {
          strongCyan += 1;
        }
      }
      expect(
        strongCyan,
        greaterThan(0),
        reason:
            'drop-shadow(0 0 12px rgba(70,230,255,.9)) must bloom the '
            'spawn sprite cyan past its rect; the sprite is painted '
            'bare today — no shadow rows found',
      );
    });

    test('the core sprite casts the kit amber drop-shadow beyond its art '
        'rect', () async {
      final sheet = GameSpriteSheet.fromImage(
        await Flame.images.load(GameSpriteSheet.fileName),
      );
      final image = await renderKitBoard(spriteSheet: sheet);

      const centre = Offset(7.5 * cell, 10.5 * cell);
      const dirs = [Offset(-1, 0), Offset(-0.707, 0.707), Offset(0, 1)];
      var amberGlow = 0;
      for (final dir in dirs) {
        for (var r = 0.74; r <= 0.90; r += 0.04) {
          final x = (centre.dx + dir.dx * r * cell).round();
          final y = (centre.dy + dir.dy * r * cell).round();
          if (x < 0 || y < 0 || x >= image.width || y >= image.height) {
            continue;
          }
          final pixel = await _rgbaAt(image, x, y);
          if (pixel[3] >= 4 && pixel[0] > pixel[2]) {
            amberGlow += 1;
          }
        }
      }
      expect(
        amberGlow,
        greaterThan(0),
        reason:
            'drop-shadow(0 0 16px rgba(255,200,87,.95)) must bloom '
            'the core sprite amber past its rect; nothing renders '
            'outside the sprite clip today',
      );
    });

    test('the spawn shadow is the sprite alpha silhouette, not its padded '
        'cell disc', () async {
      final source = await _asymmetricMarkerSheet();
      addTearDown(source.dispose);
      final sheet = GameSpriteSheet.fromImage(source);
      final image = await renderKitBoard(spriteSheet: sheet);
      final data = await image.toByteData(format: ImageByteFormat.rawRgba);
      int alphaAt(int x, int y) =>
          data!.getUint8((y * image.width + x) * 4 + 3);
      int redAt(int x, int y) => data!.getUint8((y * image.width + x) * 4);
      int blueAt(int x, int y) => data!.getUint8((y * image.width + x) * 4 + 2);
      int cyanAt(int x, int y) =>
          alphaAt(x, y) >= 4 && blueAt(x, y) > redAt(x, y) ? alphaAt(x, y) : 0;

      int bestCyanAt(double y) {
        var best = 0;
        for (var dx = -10; dx <= 10; dx += 2) {
          final v = cyanAt((0.5 * cell).round() + dx, y.round());
          if (v > best) best = v;
        }
        return best;
      }

      final rectTop = 1.5 * cell - 0.675 * cell;
      final rectBottom = 1.5 * cell + 0.675 * cell;
      final topCyan = bestCyanAt(rectTop - 10);
      final bottomCyan = bestCyanAt(rectBottom + 10);
      expect(
        topCyan,
        greaterThanOrEqualTo(20),
        reason:
            'the spawn alpha nearly reaches the cell top, so its '
            'drop-shadow(0 0 12px rgba(70,230,255,.9)) must bloom '
            'cyan visibly just above the marker rect',
      );
      expect(
        bottomCyan,
        lessThanOrEqualTo(25),
        reason:
            'the synthetic spawn alpha ends above the cell bottom edge — '
            'almost no cyan may reach the symmetric bottom probe; '
            'a blurred disc lights it as strongly as the top probe',
      );
      expect(
        topCyan,
        greaterThanOrEqualTo(bottomCyan * 2),
        reason:
            'the sprite silhouette is vertically asymmetric inside its '
            'padded cell; only a disc makes the shadow symmetric',
      );
    });

    test('the core shadow is the sprite alpha silhouette, not its padded '
        'cell disc', () async {
      final source = await _asymmetricMarkerSheet();
      addTearDown(source.dispose);
      final sheet = GameSpriteSheet.fromImage(source);
      const pad = 44.0;
      final image = await renderKitBoard(spriteSheet: sheet, pad: pad);
      final data = await image.toByteData(format: ImageByteFormat.rawRgba);
      int alphaAt(int x, int y) =>
          data!.getUint8((y * image.width + x) * 4 + 3);
      int redAt(int x, int y) => data!.getUint8((y * image.width + x) * 4);
      int blueAt(int x, int y) => data!.getUint8((y * image.width + x) * 4 + 2);
      int amberAt(int x, int y) =>
          alphaAt(x, y) >= 4 && redAt(x, y) > blueAt(x, y) ? alphaAt(x, y) : 0;

      int bestAmberRight(int dx) {
        var best = 0;
        for (
          var y = (10.15 * cell + pad).round();
          y <= (10.9 * cell + pad).round();
          y += 2
        ) {
          final v = amberAt((8.225 * cell + pad).round() + dx, y);
          if (v > best) best = v;
        }
        return best;
      }

      int bestAmberBelow(int dy) {
        var best = 0;
        for (
          var x = (6.9 * cell + pad).round();
          x <= (8.1 * cell + pad).round();
          x += 2
        ) {
          final v = amberAt(x, (10.5 * cell + 0.725 * cell + pad).round() + dy);
          if (v > best) best = v;
        }
        return best;
      }

      final rightAmber = bestAmberRight(4);
      final bottomAmber = bestAmberBelow(10);
      expect(
        rightAmber,
        greaterThanOrEqualTo(20),
        reason:
            'the synthetic core alpha reaches near the rect right edge, so its '
            'drop-shadow(0 0 16px rgba(255,200,87,.95)) must bloom amber '
            'visibly just off that edge — nothing outside the sprite '
            'clip at all means the shadow is not the sprite silhouette',
      );
      expect(
        bottomAmber,
        lessThanOrEqualTo(15),
        reason:
            'the synthetic core alpha ends inside the rect bottom, so '
            'the tail must already be faint here; a blurred rect-edge '
            'shape lights it as strongly as the right probe',
      );
      expect(
        rightAmber,
        greaterThanOrEqualTo(bottomAmber * 2),
        reason:
            'the sprite silhouette is asymmetric inside its padded cell; '
            'only a rect-fitting shape makes the shadow symmetric',
      );
    });
  });
}

class _CountingPathTiles implements GamePathTiles {
  _CountingPathTiles(this.delegate);

  final GamePathTiles delegate;
  var spriteCalls = 0;

  @override
  Sprite sprite(GamePathTile tile) {
    spriteCalls++;
    return delegate.sprite(tile);
  }
}
