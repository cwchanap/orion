import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/board_backdrop_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_camera.dart';
import 'package:orion/game/rules/board_layout.dart';

Future<Image> _solidImage(int width, int height, Color color) async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = color,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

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

Future<Image> _markerImage(int width, int height, Rect marker) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF000000),
  );
  canvas.drawRect(marker, Paint()..color = const Color(0xFFFFFFFF));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

Future<Image> _renderGround(
  Image? skin,
  int width,
  int height, {
  BoardCameraTransform? transform,
}) async {
  final recorder = PictureRecorder();
  BoardBackdropComponent(
    image: skin,
    size: Vector2(width.toDouble(), height.toDouble()),
  ).renderGround(Canvas(recorder), cameraTransform: transform);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

Future<Image> _renderSplit(
  Image skin,
  int width,
  int height, {
  BoardCameraTransform? transform,
}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final component = BoardBackdropComponent(
    image: skin,
    size: Vector2(width.toDouble(), height.toDouble()),
  );
  component.renderGround(canvas, cameraTransform: transform);
  component.renderVignette(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

Future<Image> _renderBackdrop(Image skin, int width, int height) async {
  final recorder = PictureRecorder();
  final component = BoardBackdropComponent(
    image: skin,
    size: Vector2(width.toDouble(), height.toDouble()),
  );
  component.render(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

void main() {
  group('BoardBackdropComponent board.js field treatment (HPA-699)', () {
    test('dims the skin to a dusk blue, not a lift', () async {
      final skin = await _solidImage(64, 64, const Color(0xFF808080));
      final image = await _renderBackdrop(skin, 128, 128);

      final center = await _rgbaAt(image, 64, 64);
      expect(center[3], 0xFF);
      expect(
        center[0],
        lessThan(0x60),
        reason:
            'the dusk tint puts a 0x80 source near 0x41; a lift to '
            '~0xA0 leaves the board fighting the chrome for contrast',
      );
      expect(center[0], greaterThan(0x20));
      expect(center[2], greaterThan(center[1]));
      expect(center[1], greaterThan(center[0]));
    });

    test('vignettes the field edges darker than the middle', () async {
      final skin = await _solidImage(64, 64, const Color(0xFF808080));
      final image = await _renderBackdrop(skin, 128, 128);

      final center = await _rgbaAt(image, 64, 64);
      final corner = await _rgbaAt(image, 8, 8);
      expect(
        corner[0],
        lessThan(center[0]),
        reason: 'the kit board falls off toward the edges',
      );
    });

    test('the vignette is the kit ellipse, not a generic round fade', () async {
      final skin = await _solidImage(64, 64, const Color(0xFF808080));
      final image = await _renderBackdrop(skin, 375, 667);

      final center = await _rgbaAt(image, 187, 333);
      expect(
        center[0],
        closeTo(0x41, 6),
        reason:
            'radial-gradient(75% 60% at 50% 50%, transparent 40%) leaves '
            'the middle untouched by the vignette',
      );

      final midEdge = await _rgbaAt(image, 373, 333);
      expect(
        midEdge[0],
        inInclusiveRange(0x24, 0x38),
        reason:
            'at the horizontal edge the kit ellipse is mid-ramp '
            '(~u 0.66 -> ~0x2D); a circular fade barely darkens there '
            '(~0x40)',
      );

      final corner = await _rgbaAt(image, 3, 3);
      expect(
        corner[0],
        lessThan(0x20),
        reason:
            'corners sit outside the ellipse and take rgba(3,6,10,.75) '
            'over the dimmed skin (~0x16), not a light haze',
      );
      expect(
        corner[2],
        greaterThan(corner[0]),
        reason:
            'the vignette colour is the near-black blue rgba(3,6,10,.75), '
            'so blue stays above red at the edges',
      );
    });

    test('keeps painting the full-viewport fallback without a skin', () {
      final recorder = PictureRecorder();
      BoardBackdropComponent(
        image: null,
        size: Vector2(200, 200),
      ).render(Canvas(recorder));

      expect(recorder.endRecording(), isNotNull);
    });
  });

  group('BoardBackdropComponent ground under camera delta (HPA-1180)', () {
    // Same synthetic fixture geometry as the game camera tests: a 360x640
    // canvas, board (0,0,360,540), viewport (20,80,320,360). Fit scale is
    // 2/3 with translation (60,80), so cell (4,5) centre (202.5,247.5)
    // lands at fitted canvas (195,245) — where the marker is painted.
    const board = Rect.fromLTWH(0, 0, 360, 540);
    const viewport = Rect.fromLTWH(20, 80, 320, 360);
    final boardPoint = BoardLayout.cellCenter(
      const GridPosition(4, 5),
      cellSize: 45,
      boardOrigin: Offset.zero,
    );

    BoardCameraTransform zoomedTransform({required Offset pan}) {
      final camera = BoardCamera()
          .zoomAt(
            board: board,
            viewport: viewport,
            oldFocalPoint: viewport.center,
            newFocalPoint: viewport.center,
            scaleFactor: 2,
          )
          .panBy(pan, board: board, viewport: viewport);
      return camera.resolve(board: board, viewport: viewport);
    }

    test('ground marker follows the fitted cell under D', () async {
      final fitted = BoardCamera().resolve(board: board, viewport: viewport);
      final fittedCanvas = fitted.boardToCanvas(boardPoint);
      expect(fittedCanvas, const Offset(195, 245));

      // A 20x20 white marker centred on the fitted canvas point, on black.
      final skin = await _markerImage(
        360,
        640,
        Rect.fromCenter(center: fittedCanvas, width: 20, height: 20),
      );

      final fitGround = await _renderGround(skin, 360, 640);
      expect(
        (await _rgbaAt(
          fitGround,
          fittedCanvas.dx.round(),
          fittedCanvas.dy.round(),
        ))[0],
        greaterThan(0x78),
        reason: 'at fit the tinted white marker stays at the fitted point',
      );

      final transform = zoomedTransform(pan: const Offset(10, -20));
      // D composed with fit is exactly the effective board mapping, so the
      // marker must land on the zoomed cell centre.
      final expected = transform.backgroundToCanvas(fittedCanvas);
      expect(expected, transform.boardToCanvas(boardPoint));

      final zoomGround = await _renderGround(
        skin,
        360,
        640,
        transform: transform,
      );
      expect(
        (await _rgbaAt(
          zoomGround,
          expected.dx.round(),
          expected.dy.round(),
        ))[0],
        greaterThan(0x78),
        reason: 'tinted white marker (~0x82) follows the cell under D',
      );
      // 60px above the marker on canvas is black ground under the inverse
      // delta, so the bright paint moved with the cell instead of staying.
      final above = await _rgbaAt(
        zoomGround,
        expected.dx.round(),
        expected.dy.round() - 60,
      );
      expect(
        above[0],
        lessThan(0x10),
        reason: 'above the moved marker: $above',
      );
    });

    test(
      'transformed full-screen ground covers canvas at extreme pan/zoom',
      () async {
        const extremeBoard = Rect.fromLTWH(0, 60, 390, 585);
        const extremeViewport = Rect.fromLTWH(8, 145, 374, 540);
        final zoomed = BoardCamera().zoomAt(
          board: extremeBoard,
          viewport: extremeViewport,
          oldFocalPoint: extremeViewport.center,
          newFocalPoint: extremeViewport.center,
          scaleFactor: BoardCamera.maxZoom,
        );
        final skin = await _solidImage(64, 64, const Color(0xFF808080));
        const probes = [
          (2, 2),
          (387, 2),
          (2, 841),
          (387, 841),
          (195, 2),
          (195, 841),
          (2, 422),
          (387, 422),
        ];
        for (final delta in const [
          Offset(1e6, 1e6),
          Offset(-1e6, -1e6),
          Offset(1e6, -1e6),
          Offset(-1e6, 1e6),
        ]) {
          final camera = zoomed.panBy(
            delta,
            board: extremeBoard,
            viewport: extremeViewport,
          );
          final transform = camera.resolve(
            board: extremeBoard,
            viewport: extremeViewport,
          );
          final image = await _renderGround(
            skin,
            390,
            844,
            transform: transform,
          );
          for (final (x, y) in probes) {
            final pixel = await _rgbaAt(image, x, y);
            expect(
              pixel[3],
              0xFF,
              reason: 'corner/edge ($x,$y) at pan $delta must be covered',
            );
            expect(
              pixel[0],
              greaterThan(0x20),
              reason:
                  'tinted grey ground (~0x4F) at ($x,$y), pan $delta: $pixel',
            );
          }
        }
      },
    );

    test('fallback ground covers canvas at extreme pan/zoom', () async {
      const extremeBoard = Rect.fromLTWH(0, 60, 390, 585);
      const extremeViewport = Rect.fromLTWH(8, 145, 374, 540);
      final camera = BoardCamera()
          .zoomAt(
            board: extremeBoard,
            viewport: extremeViewport,
            oldFocalPoint: extremeViewport.center,
            newFocalPoint: extremeViewport.center,
            scaleFactor: BoardCamera.maxZoom,
          )
          .panBy(
            const Offset(-1e6, 1e6),
            board: extremeBoard,
            viewport: extremeViewport,
          );
      final transform = camera.resolve(
        board: extremeBoard,
        viewport: extremeViewport,
      );
      final image = await _renderGround(null, 390, 844, transform: transform);
      for (final (x, y) in const [(2, 2), (387, 2), (2, 841), (387, 841)]) {
        final pixel = await _rgbaAt(image, x, y);
        expect(pixel[3], 0xFF, reason: 'fallback covers ($x,$y)');
        expect(
          pixel[0],
          lessThan(0x10),
          reason: 'fallback 0xFF05080D at ($x,$y): $pixel',
        );
        expect(
          pixel[2],
          greaterThan(pixel[0]),
          reason: 'fallback blue at ($x,$y): $pixel',
        );
      }
    });

    test('vignette geometry is unchanged under the camera delta', () async {
      final skin = await _solidImage(64, 64, const Color(0xFF808080));
      final legacy = await _renderBackdrop(skin, 375, 667);
      final transform = zoomedTransform(pan: const Offset(1e6, -1e6));
      final split = await _renderSplit(skin, 375, 667, transform: transform);
      // Solid ground is invariant under D, so any pixel difference would
      // mean the vignette moved (or the tint/crop changed in the split).
      for (final (x, y) in const [
        (187, 333),
        (373, 333),
        (3, 3),
        (187, 3),
        (187, 663),
      ]) {
        expect(
          await _rgbaAt(split, x, y),
          await _rgbaAt(legacy, x, y),
          reason: 'pixel ($x,$y) must match the fitted legacy render',
        );
      }
    });
  });
}
