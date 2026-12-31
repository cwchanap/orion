import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart' show Sprite;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/board_passes.dart';
import 'package:orion/game/components/board_scenery_painter.dart';
import 'package:orion/game/rules/board_projection.dart';
import 'package:orion/game/rules/board_scenery.dart';

const int _width = 360;
const int _height = 360;
const Color _white = Color(0xFFFFFFFF);

final _projection = BoardProjection(
  cellSize: 45,
  origin: const Offset(40, 40),
  pathCells: const [],
);

Future<Sprite> _spriteFromRows(List<List<int>> rows) async {
  final height = rows.length;
  final width = rows.first.length;
  final pixels = Uint8List(width * height * 4);
  for (var y = 0; y < height; y += 1) {
    for (var x = 0; x < width; x += 1) {
      final color = rows[y][x];
      final index = (y * width + x) * 4;
      pixels[index] = color >> 16 & 0xFF;
      pixels[index + 1] = color >> 8 & 0xFF;
      pixels[index + 2] = color & 0xFF;
      pixels[index + 3] = color >> 24 & 0xFF;
    }
  }
  final completer = Completer<Image>();
  decodeImageFromPixels(
    pixels,
    width,
    height,
    PixelFormat.rgba8888,
    completer.complete,
  );
  return Sprite(await completer.future);
}

/// Top half opaque [color], bottom half transparent: the opaque half shows
/// the image rect, the transparent half lets the shadow underneath show.
Future<Sprite> _halfOpaque(int color) {
  final transparent = color & 0x00FFFFFF;
  return _spriteFromRows([
    for (var y = 0; y < 8; y += 1)
      [for (var x = 0; x < 8; x += 1) y < 4 ? color : transparent],
  ]);
}

Future<Sprite> _solid(int color) {
  return _spriteFromRows([
    for (var y = 0; y < 8; y += 1) [for (var x = 0; x < 8; x += 1) color],
  ]);
}

Future<Image> _render(
  BoardSceneryPainter painter,
  List<SceneryPiece> pieces,
) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, _width.toDouble(), _height.toDouble()),
    Paint()..color = _white,
  );
  painter.paint(canvas, projection: _projection, pieces: pieces);
  final picture = recorder.endRecording();
  final image = await picture.toImage(_width, _height);
  picture.dispose();
  return image;
}

Future<List<int>> _rgbaAt(Image image, Offset point) async {
  final data = await image.toByteData(format: ImageByteFormat.rawRgba);
  final x = point.dx.floor().clamp(0, image.width - 1);
  final y = point.dy.floor().clamp(0, image.height - 1);
  final index = (y * image.width + x) * 4;
  return [
    data!.getUint8(index),
    data.getUint8(index + 1),
    data.getUint8(index + 2),
    data.getUint8(index + 3),
  ];
}

void _expectColor(List<int> actual, Color expected, {String? reason}) {
  expect(actual[0], closeTo(expected.r * 255, 2), reason: '$reason red');
  expect(actual[1], closeTo(expected.g * 255, 2), reason: '$reason green');
  expect(actual[2], closeTo(expected.b * 255, 2), reason: '$reason blue');
  expect(actual[3], 0xFF, reason: '$reason alpha');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const magenta = 0xFFFF00FF;
  const piece = SceneryPiece(SceneryKind.pineTall, 2, 3, 1.5);

  test('each kind renders its sprite into its uprightBox and shadow', () async {
    final sprite = await _halfOpaque(magenta);
    final box = BoardScenery.uprightBox(piece, _projection);
    final shadow = BoardScenery.shadowRect(piece, _projection);
    final alpha = footShadowColor.a;
    final expectedShadow = Color.fromARGB(
      0xFF,
      (footShadowColor.r * 255 * alpha + 255 * (1 - alpha)).round(),
      (footShadowColor.g * 255 * alpha + 255 * (1 - alpha)).round(),
      (footShadowColor.b * 255 * alpha + 255 * (1 - alpha)).round(),
    );

    for (final kind in SceneryKind.values) {
      final kindPiece = SceneryPiece(kind, piece.x, piece.y, piece.size);
      final painter = BoardSceneryPainter(
        spriteFor: (lookup) => lookup == kind ? sprite : null,
      );
      final image = await _render(painter, [kindPiece]);

      // Opaque top half of the sprite fills the top half of uprightBox.
      expect(
        await _rgbaAt(
          image,
          Offset(box.center.dx, box.top + box.height * 0.25),
        ),
        [255, 0, 255, 255],
        reason: '${kind.name} sprite inside its uprightBox',
      );
      // Just outside the box is bare background.
      _expectColor(
        await _rgbaAt(image, Offset(box.left - 3, box.top + box.height * 0.25)),
        _white,
        reason: '${kind.name} outside uprightBox left',
      );
      _expectColor(
        await _rgbaAt(
          image,
          Offset(box.right + 3, box.top + box.height * 0.25),
        ),
        _white,
        reason: '${kind.name} outside uprightBox right',
      );
      // The shadow shows through the transparent lower half of the sprite at
      // the feet, and ends inside shadowRect.
      final shadowSample = Offset(
        shadow.center.dx,
        shadow.center.dy + shadow.height * 0.3,
      );
      _expectColor(
        await _rgbaAt(image, shadowSample),
        expectedShadow,
        reason: '${kind.name} shadow at $shadowSample',
      );
      _expectColor(
        await _rgbaAt(image, Offset(shadow.center.dx, shadow.bottom + 3)),
        _white,
        reason: '${kind.name} below shadowRect',
      );
    }
  });

  test('missing sprites are skipped without drawing or throwing', () async {
    final sprite = await _halfOpaque(magenta);
    final painter = BoardSceneryPainter(spriteFor: (_) => null);
    final image = await _render(painter, [piece]);
    final box = BoardScenery.uprightBox(piece, _projection);
    _expectColor(
      await _rgbaAt(image, Offset(box.center.dx, box.top + box.height * 0.25)),
      _white,
      reason: 'missing sprite draws no box',
    );
    _expectColor(
      await _rgbaAt(image, BoardScenery.shadowRect(piece, _projection).center),
      _white,
      reason: 'missing sprite draws no shadow',
    );

    // One kind present, one missing: only the present piece draws.
    const other = SceneryPiece(SceneryKind.rockLarge, 4, 3, 1.5);
    final mixed = BoardSceneryPainter(
      spriteFor: (kind) => kind == SceneryKind.pineTall ? sprite : null,
    );
    final mixedImage = await _render(mixed, [piece, other]);
    final otherBox = BoardScenery.uprightBox(other, _projection);
    _expectColor(
      await _rgbaAt(
        mixedImage,
        Offset(box.center.dx, box.top + box.height * 0.25),
      ),
      const Color(0xFFFF00FF),
      reason: 'present kind still draws',
    );
    _expectColor(
      await _rgbaAt(
        mixedImage,
        Offset(otherBox.center.dx, otherBox.top + otherBox.height * 0.25),
      ),
      _white,
      reason: 'missing kind is skipped',
    );
  });

  test('pieces draw back to front, ties keeping list order', () async {
    final red = await _solid(0xFFFF0000);
    final blue = await _solid(0xFF0000FF);
    final painter = BoardSceneryPainter(
      spriteFor: (kind) => switch (kind) {
        SceneryKind.pineSmall => red,
        SceneryKind.pineMedium => blue,
        _ => null,
      },
    );
    const back = SceneryPiece(SceneryKind.pineSmall, 2, 2.0, 1.5);
    const front = SceneryPiece(SceneryKind.pineMedium, 2, 2.5, 1.5);
    final backBox = BoardScenery.uprightBox(back, _projection);
    final frontBox = BoardScenery.uprightBox(front, _projection);
    final overlap = Offset(
      backBox.center.dx,
      (backBox.bottom + frontBox.top) / 2,
    );
    expect(backBox.contains(overlap), isTrue);
    expect(frontBox.contains(overlap), isTrue);

    // Input order does not matter: the lower feet row is in front.
    for (final pieces in [
      [back, front],
      [front, back],
    ]) {
      final image = await _render(painter, pieces);
      _expectColor(
        await _rgbaAt(image, overlap),
        const Color(0xFF0000FF),
        reason: 'front piece wins with input ${pieces.map((p) => p.kind)}',
      );
    }

    // Equal feet rows keep their list order, so the result is deterministic.
    const sameRow = SceneryPiece(SceneryKind.pineMedium, 2, 2.0, 1.5);
    final first = await _render(painter, [back, sameRow]);
    final second = await _render(painter, [sameRow, back]);
    _expectColor(
      await _rgbaAt(first, overlap),
      const Color(0xFF0000FF),
      reason: 'second in list wins a tie',
    );
    _expectColor(
      await _rgbaAt(second, overlap),
      const Color(0xFFFF0000),
      reason: 'swapping the tie order swaps the winner',
    );
  });
}
