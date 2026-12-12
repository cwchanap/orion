import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_camera.dart';
import 'package:orion/game/rules/board_layout.dart';

const board = Rect.fromLTWH(0, 60, 390, 585);
const viewport = Rect.fromLTWH(8, 145, 374, 540);
const cellSize = 48.75;
const boardOrigin = Offset(0, 60);

double priorFitScale(Rect b, Rect v) =>
    math.min(1, math.min(v.width / b.width, v.height / b.height));

Offset priorTranslation(Rect b, Rect v) =>
    v.center - b.center * priorFitScale(b, v);

void expectOffset(Offset actual, Offset expected, {double eps = 1e-6}) {
  expect(
    actual.dx,
    closeTo(expected.dx, eps),
    reason: 'dx: $actual != $expected',
  );
  expect(
    actual.dy,
    closeTo(expected.dy, eps),
    reason: 'dy: $actual != $expected',
  );
}

void main() {
  group('BoardCamera fit parity', () {
    test('fitted scale/translation match prior formula at 1x', () {
      final transform = BoardCamera().resolve(board: board, viewport: viewport);
      expect(transform.isValid, isTrue);
      expect(
        transform.fitScale,
        closeTo(priorFitScale(board, viewport), 1e-12),
      );
      expect(transform.scale, closeTo(priorFitScale(board, viewport), 1e-12));
      expectOffset(transform.translation, priorTranslation(board, viewport));
      // Board center lands on viewport center.
      expectOffset(transform.boardToCanvas(board.center), viewport.center);
    });

    test(
      'fitted formula holds with nonzero board origin and viewport offset',
      () {
        const b = Rect.fromLTWH(37, 91, 300, 400);
        const v = Rect.fromLTWH(11, 53, 250, 500);
        final transform = BoardCamera().resolve(board: b, viewport: v);
        expect(transform.scale, closeTo(priorFitScale(b, v), 1e-12));
        expectOffset(transform.translation, priorTranslation(b, v));
      },
    );

    test('fit scale is capped at 1 when viewport exceeds board', () {
      const b = Rect.fromLTWH(0, 0, 100, 100);
      const v = Rect.fromLTWH(0, 0, 400, 400);
      final transform = BoardCamera().resolve(board: b, viewport: v);
      expect(transform.fitScale, 1.0);
      expect(transform.scale, 1.0);
      expectOffset(transform.boardToCanvas(b.center), v.center);
    });

    test('initial camera is exact fit with zero pan', () {
      final camera = BoardCamera();
      expect(camera.zoom, 1.0);
      expect(camera.pan, Offset.zero);
      expect(camera.isFitted, isTrue);
    });
  });

  group('BoardCamera transforms', () {
    test('forward/inverse round trip incl. cell centers and boundaries', () {
      final camera = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: const Offset(100, 300),
        newFocalPoint: const Offset(100, 300),
        scaleFactor: 1.7,
      );
      final transform = camera.resolve(board: board, viewport: viewport);

      final points = <Offset>[
        board.topLeft,
        board.topRight,
        board.bottomLeft,
        board.bottomRight,
        board.center,
        for (final cell in [
          const GridPosition(0, 0),
          const GridPosition(3, 4),
          const GridPosition(7, 11),
          const GridPosition(7, 0),
          const GridPosition(0, 11),
        ])
          BoardLayout.cellCenter(
            cell,
            cellSize: cellSize,
            boardOrigin: boardOrigin,
          ),
      ];
      for (final point in points) {
        expectOffset(
          transform.canvasToBoard(transform.boardToCanvas(point)),
          point,
        );
      }

      // A cell center survives the full canvas -> board -> cell path.
      const cell = GridPosition(3, 4);
      final center = BoardLayout.cellCenter(
        cell,
        cellSize: cellSize,
        boardOrigin: boardOrigin,
      );
      final canvasPoint = transform.boardToCanvas(center);
      expect(
        BoardLayout.cellAt(
          transform.canvasToBoard(canvasPoint),
          cellSize: cellSize,
          boardOrigin: boardOrigin,
        ),
        cell,
      );
    });

    test('derived scale is fit scale times zoom', () {
      final camera = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 2,
      );
      final transform = camera.resolve(board: board, viewport: viewport);
      expect(camera.zoom, 2.0);
      expect(transform.scale, closeTo(transform.fitScale * 2, 1e-12));
      expect(camera.isFitted, isFalse);
    });
  });

  group('BoardCamera zoom bounds', () {
    test('zoom clamps to 2.5 max and 1 min', () {
      final zoomedIn = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 100,
      );
      expect(zoomedIn.zoom, BoardCamera.maxZoom);
      expect(BoardCamera.maxZoom, 2.5);
      expect(BoardCamera.minZoom, 1.0);

      final zoomedOut = zoomedIn.zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 0.001,
      );
      expect(zoomedOut.zoom, 1.0);
      expect(zoomedOut.pan, Offset.zero);
    });

    test('zoomAt snaps only pinch-outs to fit; zoom-in increments stick', () {
      final fromFit = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 1.0001,
      );
      // A tiny zoom-in step is retained (not snapped back), so a slow
      // pinch or small wheel ticks accumulate instead of stalling at fit.
      expect(fromFit.zoom, greaterThan(1.0));
      expect(fromFit.isFitted, isFalse);

      final barelyIn = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 1.5,
      );
      final pinchedOut = barelyIn.zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 1.00005 / 1.5,
      );
      expect(pinchedOut.zoom, 1.0);
      expect(pinchedOut.isFitted, isTrue);
      expect(pinchedOut.pan, Offset.zero);
    });

    test('constructor clamps zoom into range and zeroes pan at fit', () {
      expect(BoardCamera(zoom: 99).zoom, 2.5);
      final atFit = BoardCamera(zoom: 0.5, pan: const Offset(10, 10));
      expect(atFit.zoom, 1.0);
      expect(atFit.pan, Offset.zero);
    });

    test('invalid scale factors leave camera unchanged', () {
      final camera = BoardCamera();
      for (final factor in [0.0, -1.0, double.nan, double.infinity]) {
        final result = camera.zoomAt(
          board: board,
          viewport: viewport,
          oldFocalPoint: const Offset(100, 300),
          newFocalPoint: const Offset(120, 330),
          scaleFactor: factor,
        );
        expect(result, camera, reason: 'factor $factor');
      }
    });
  });

  group('BoardCamera focal anchoring', () {
    test('stationary focal stays anchored on zoom (before clamp)', () {
      final before = BoardCamera().resolve(board: board, viewport: viewport);
      const focal = Offset(100, 300);
      final camera = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: focal,
        newFocalPoint: focal,
        scaleFactor: 2,
      );
      // Inside clamp bounds, so the lock must hold exactly.
      final transform = camera.resolve(board: board, viewport: viewport);
      expectOffset(transform.canvasToBoard(focal), before.canvasToBoard(focal));
    });

    test('moving focal stays anchored during pinch (before clamp)', () {
      final before = BoardCamera().resolve(board: board, viewport: viewport);
      const oldFocal = Offset(100, 300);
      const newFocal = Offset(120, 330);
      final camera = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: oldFocal,
        newFocalPoint: newFocal,
        scaleFactor: 1.5,
      );
      final transform = camera.resolve(board: board, viewport: viewport);
      expectOffset(
        transform.canvasToBoard(newFocal),
        before.canvasToBoard(oldFocal),
      );
      expect(camera.pan.dx, lessThan(transform.maxPan.dx));
      expect(camera.pan.dy, lessThan(transform.maxPan.dy));
    });

    test(
      'incremental updates compose to the cumulative result without doubling',
      () {
        const start = Offset(100, 300);
        const mid = Offset(120, 330);
        const end = Offset(140, 360);

        final oneShot = BoardCamera().zoomAt(
          board: board,
          viewport: viewport,
          oldFocalPoint: start,
          newFocalPoint: end,
          scaleFactor: 2.25,
        );
        final step1 = BoardCamera().zoomAt(
          board: board,
          viewport: viewport,
          oldFocalPoint: start,
          newFocalPoint: mid,
          scaleFactor: 1.5,
        );
        final step2 = step1.zoomAt(
          board: board,
          viewport: viewport,
          oldFocalPoint: mid,
          newFocalPoint: end,
          scaleFactor: 1.5,
        );

        expect(step2.zoom, closeTo(oneShot.zoom, 1e-12));
        expectOffset(step2.pan, oneShot.pan);
      },
    );

    test('pure pan at constant scale moves focal delta exactly once', () {
      final zoomed = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 2,
      );
      const delta = Offset(30, -15);

      final viaZoomAt = zoomed.zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: const Offset(100, 300),
        newFocalPoint: const Offset(100, 300) + delta,
        scaleFactor: 1,
      );
      final viaPanBy = zoomed.panBy(delta, board: board, viewport: viewport);

      expect(viaZoomAt.zoom, zoomed.zoom);
      expectOffset(viaZoomAt.pan, zoomed.pan + delta);
      expectOffset(viaPanBy.pan, zoomed.pan + delta);
      expectOffset(viaPanBy.pan, viaZoomAt.pan);

      // Applying the same delta twice moves twice the delta, not more.
      final twice = viaPanBy.panBy(delta, board: board, viewport: viewport);
      expectOffset(twice.pan, zoomed.pan + delta * 2);
    });
  });

  group('BoardCamera pan clamping', () {
    test('large pan clamps to exact per-axis edges in both directions', () {
      final zoomed = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 2,
      );
      final transform = zoomed.resolve(board: board, viewport: viewport);
      // Independent bounds: scaled board 720x1080 vs viewport 374x540.
      expectOffset(transform.maxPan, const Offset(173, 270));

      final maxed = zoomed.panBy(
        const Offset(1e6, 1e6),
        board: board,
        viewport: viewport,
      );
      expectOffset(maxed.pan, transform.maxPan);

      final mined = zoomed.panBy(
        const Offset(-1e6, -1e6),
        board: board,
        viewport: viewport,
      );
      expectOffset(mined.pan, -transform.maxPan);
    });

    test('pan at fit is always zero (no overscroll)', () {
      final panned = BoardCamera().panBy(
        const Offset(500, -500),
        board: board,
        viewport: viewport,
      );
      expect(panned.pan, Offset.zero);
      expect(panned.zoom, 1.0);
    });

    test('undersized axis stays centered while the other axis pans', () {
      // Wide, short board: at 2x height still fits inside viewport height.
      const wideBoard = Rect.fromLTWH(0, 0, 800, 200);
      const tallViewport = Rect.fromLTWH(0, 0, 400, 400);
      final wide = BoardCamera().zoomAt(
        board: wideBoard,
        viewport: tallViewport,
        oldFocalPoint: tallViewport.center,
        newFocalPoint: tallViewport.center,
        scaleFactor: 2,
      );
      final widePanned = wide.panBy(
        const Offset(500, 500),
        board: wideBoard,
        viewport: tallViewport,
      );
      expectOffset(widePanned.pan, const Offset(200, 0));
      // Centered undersized axis: board center maps to viewport center on y.
      final wideTransform = widePanned.resolve(
        board: wideBoard,
        viewport: tallViewport,
      );
      expect(
        wideTransform.boardToCanvas(wideBoard.center).dy,
        closeTo(tallViewport.center.dy, 1e-9),
      );

      // Tall, narrow board: mirror image.
      const tallBoard = Rect.fromLTWH(0, 0, 200, 800);
      final tall = BoardCamera().zoomAt(
        board: tallBoard,
        viewport: tallViewport,
        oldFocalPoint: tallViewport.center,
        newFocalPoint: tallViewport.center,
        scaleFactor: 2,
      );
      final tallPanned = tall.panBy(
        const Offset(500, -500),
        board: tallBoard,
        viewport: tallViewport,
      );
      expectOffset(tallPanned.pan, const Offset(0, -200));
    });

    test(
      'clamped focal breaks lock but board edge stays flush with viewport',
      () {
        final camera = BoardCamera().zoomAt(
          board: board,
          viewport: viewport,
          oldFocalPoint: viewport.topLeft,
          newFocalPoint: viewport.topLeft,
          scaleFactor: 2.5,
        );
        final transform = camera.resolve(board: board, viewport: viewport);
        expect(camera.zoom, 2.5);
        expectOffset(camera.pan, const Offset(263, 405));
        expectOffset(camera.pan, transform.maxPan);
        // Left edge of the scaled board is exactly flush with viewport.left.
        expect(
          transform.boardToCanvas(board.topLeft).dx,
          closeTo(viewport.left, 1e-9),
        );
        // Scaled board still covers the viewport on both axes.
        final left = transform.boardToCanvas(board.topLeft);
        final right = transform.boardToCanvas(board.bottomRight);
        expect(left.dx, lessThanOrEqualTo(viewport.left + 1e-9));
        expect(left.dy, lessThanOrEqualTo(viewport.top + 1e-9));
        expect(right.dx, greaterThanOrEqualTo(viewport.right - 1e-9));
        expect(right.dy, greaterThanOrEqualTo(viewport.bottom - 1e-9));
      },
    );
  });

  group('BoardCamera resize and reset', () {
    test('viewport resize retains zoom and reclamps pan', () {
      final zoomed = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 2,
      );
      final maxed = zoomed.panBy(
        const Offset(1e6, 1e6),
        board: board,
        viewport: viewport,
      );
      expectOffset(maxed.pan, const Offset(173, 270));

      const biggerViewport = Rect.fromLTWH(0, 100, 390, 844);
      final reclamped = maxed.reclamp(board: board, viewport: biggerViewport);
      expect(reclamped.zoom, 2.0);
      // Fit scale recomputes for the bigger viewport (f=1), so the scaled
      // board is 780x1170: maxPan = ((780-390)/2, (1170-844)/2) = (195, 163);
      // x pan (173) is within the new bound, y pan (270) clamps to 163.
      expectOffset(reclamped.pan, const Offset(173, 163));
    });

    test('new board geometry retains zoom and reclamps pan', () {
      final zoomed = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 2,
      );
      final maxed = zoomed.panBy(
        const Offset(1e6, 1e6),
        board: board,
        viewport: viewport,
      );

      const smallerBoard = Rect.fromLTWH(0, 60, 195, 292.5);
      final reclamped = maxed.reclamp(board: smallerBoard, viewport: viewport);
      expect(reclamped.zoom, 2.0);
      // Fit caps at 1 here, so scaled board = 2 * (195, 292.5) = (390, 585);
      // maxPan = ((390-374)/2, (585-540)/2).
      expectOffset(reclamped.pan, const Offset(8, 22.5));
    });

    test('zoom out to fit and reset restore exact fit and zero pan', () {
      final zoomed = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: const Offset(100, 300),
        newFocalPoint: const Offset(150, 350),
        scaleFactor: 2.5,
      );
      final zoomedOut = zoomed.zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: const Offset(150, 350),
        newFocalPoint: const Offset(150, 350),
        scaleFactor: 0.1,
      );
      expect(zoomedOut.zoom, 1.0);
      expect(zoomedOut.pan, Offset.zero);

      final reset = zoomed.reset();
      expect(reset, BoardCamera());
      final fitted = BoardCamera().resolve(board: board, viewport: viewport);
      final resetTransform = reset.resolve(board: board, viewport: viewport);
      expect(resetTransform.scale, fitted.scale);
      expect(resetTransform.translation, fitted.translation);
    });
  });

  group('BoardCamera empty geometry', () {
    test('empty rects resolve to identity without dividing by zero', () {
      for (final (b, v) in [
        (board, Rect.zero),
        (Rect.zero, viewport),
        (Rect.zero, Rect.zero),
      ]) {
        final transform = BoardCamera().resolve(board: b, viewport: v);
        expect(transform.isValid, isFalse);
        expect(transform.scale, 1.0);
        expect(transform.translation, Offset.zero);
        expect(transform.scale.isFinite, isTrue);
        expect(transform.translation.dx.isFinite, isTrue);
        expect(transform.translation.dy.isFinite, isTrue);
        expectOffset(
          transform.canvasToBoard(const Offset(12, 34)),
          const Offset(12, 34),
        );
        expectOffset(
          transform.backgroundToCanvas(const Offset(12, 34)),
          const Offset(12, 34),
        );
      }
    });

    test('camera ops with empty geometry leave camera unchanged', () {
      final zoomed = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 2,
      );
      expect(
        zoomed.panBy(
          const Offset(10, 10),
          board: Rect.zero,
          viewport: viewport,
        ),
        zoomed,
      );
      expect(
        zoomed.zoomAt(
          board: board,
          viewport: Rect.zero,
          oldFocalPoint: const Offset(1, 1),
          newFocalPoint: const Offset(2, 2),
          scaleFactor: 1.5,
        ),
        zoomed,
      );
      expect(zoomed.reclamp(board: Rect.zero, viewport: Rect.zero), zoomed);
    });
  });

  group('BoardCamera fitted-relative background mapping', () {
    test('background delta is identity at fit', () {
      final transform = BoardCamera().resolve(board: board, viewport: viewport);
      for (final point in [
        Offset.zero,
        const Offset(390, 844),
        viewport.center,
      ]) {
        expectOffset(transform.backgroundToCanvas(point), point);
      }
    });

    test('background delta applies zoom about viewport center plus pan', () {
      final zoomed = BoardCamera().zoomAt(
        board: board,
        viewport: viewport,
        oldFocalPoint: viewport.center,
        newFocalPoint: viewport.center,
        scaleFactor: 2,
      );
      final panned = zoomed.panBy(
        const Offset(30, -20),
        board: board,
        viewport: viewport,
      );
      final transform = panned.resolve(board: board, viewport: viewport);
      const point = Offset(50, 700);
      final expected =
          (point - viewport.center) * 2 + viewport.center + panned.pan;
      expectOffset(transform.backgroundToCanvas(point), expected);
    });

    test(
      'background delta composed with fit equals effective board mapping',
      () {
        final fitted = BoardCamera().resolve(board: board, viewport: viewport);
        final camera = BoardCamera().zoomAt(
          board: board,
          viewport: viewport,
          oldFocalPoint: const Offset(100, 300),
          newFocalPoint: const Offset(120, 330),
          scaleFactor: 1.5,
        );
        final effective = camera.resolve(board: board, viewport: viewport);

        final boardPoint = BoardLayout.cellCenter(
          const GridPosition(2, 5),
          cellSize: cellSize,
          boardOrigin: boardOrigin,
        );
        expectOffset(
          effective.backgroundToCanvas(fitted.boardToCanvas(boardPoint)),
          effective.boardToCanvas(boardPoint),
        );
      },
    );

    test(
      'transformed full-screen ground covers canvas at extreme pan/zoom',
      () {
        const canvas = Rect.fromLTWH(0, 0, 390, 844);
        final zoomed = BoardCamera().zoomAt(
          board: board,
          viewport: viewport,
          oldFocalPoint: viewport.center,
          newFocalPoint: viewport.center,
          scaleFactor: 2.5,
        );
        for (final delta in [
          const Offset(1e6, 1e6),
          const Offset(-1e6, -1e6),
        ]) {
          final camera = zoomed.panBy(delta, board: board, viewport: viewport);
          final transform = camera.resolve(board: board, viewport: viewport);
          final corners = <Offset>[
            canvas.topLeft,
            canvas.topRight,
            canvas.bottomLeft,
            canvas.bottomRight,
          ].map<Offset>(transform.backgroundToCanvas).toList();
          final xs = corners.map((p) => p.dx).toList();
          final ys = corners.map((p) => p.dy).toList();
          expect(xs.reduce(math.min), lessThanOrEqualTo(canvas.left + 1e-9));
          expect(
            xs.reduce(math.max),
            greaterThanOrEqualTo(canvas.right - 1e-9),
          );
          expect(ys.reduce(math.min), lessThanOrEqualTo(canvas.top + 1e-9));
          expect(
            ys.reduce(math.max),
            greaterThanOrEqualTo(canvas.bottom - 1e-9),
          );
        }
      },
    );
  });
}
