import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_path_tiles.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/components/board_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/board_projection.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

    // One more than the route: the stretch that comes in from the west.
    expect(tiles.requested, hasLength(BoardLayout.pathCells.length + 1));
  });

  group('BoardComponent path tile render fixtures', () {
    // The real snow-road sheet is a 4x2 atlas of 444x444 tiles. Rendering
    // the board at that native cell size maps every rendered pixel 1:1 onto
    // a sheet pixel, so the painted output can be compared against the tile
    // art exactly: a deflated tile draw, a swapped tile, or a lane paint
    // over the road all break the equality.
    const cell = 444.0;

    late Image tileSheet;
    setUpAll(() async {
      tileSheet = await Flame.images.load(GamePathTiles.fileName);
    });

    Future<Image> renderBoardRegion(
      List<GridPosition> pathCells,
      Rect region,
    ) async {
      final board = BoardComponent(
        cellSize: cell,
        pathCells: pathCells,
        pathTiles: GamePathTiles.fromImage(tileSheet),
      );
      return _rasterize(region.width.round(), region.height.round(), (canvas) {
        canvas.translate(-region.left, -region.top);
        board.render(canvas);
      });
    }

    /// A sheet pixel under the lane's cool tint.
    Matcher tinted(List<int> sheetPixel) => pairwiseCompare<int, int>(
      [
        for (final (channel, tint) in const [0xE6, 0xED, 0xFF, 0xFF].indexed)
          (sheetPixel[channel] * tint / 255).round(),
      ],
      (expected, actual) => (expected - actual).abs() <= 1,
      'within one step of',
    );

    /// What the rendered board pixel at [boardPoint] must equal: the tile
    /// drawn for [pathCell], sampled at the same cell-local spot.
    Future<Matcher> expectedTilePixel(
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
      return tinted(
        await _rgbaAt(
          tileSheet,
          (src.left + local.dx).round(),
          (src.top + local.dy).round(),
        ),
      );
    }

    test('adjacent straight cells join seamlessly and the road keeps its '
        'own color, not lane paint', () async {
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
      Future<Matcher> expectedAt(GridPosition pathCell, Offset boardPoint) =>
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

      // (c) The route comes in from the west, so its first cell carries the
      // road to its west edge instead of closing it with a cap.
      const westEdge = Offset(2, 1.5 * cell);
      expect(
        (await renderedAt(westEdge))[0],
        lessThan(180),
        reason: 'the first cell must keep road, not snow, on its west edge',
      );
    });

    test('every campaign route starts with a straight tile or a corner', () {
      for (final stage in OrionCampaign.stages) {
        final tiles = _CountingPathTiles(GamePathTiles.fromImage(tileSheet));
        final board = BoardComponent(
          cellSize: 20,
          pathCells: stage.pathCells,
          pathTiles: tiles,
        );
        final recorder = PictureRecorder();
        board.render(Canvas(recorder));
        recorder.endRecording().dispose();

        expect(
          tiles.requested,
          isNot(contains(GamePathTile.startCap)),
          reason: stage.id,
        );
        expect(
          tiles.requested.where((tile) => tile == GamePathTile.endCap),
          hasLength(1),
          reason: stage.id,
        );
      }
    });

    test('a corner tile paints both joining edges and keeps its outer '
        'corner snow', () async {
      const pathCells = [
        GridPosition(0, 0),
        GridPosition(1, 0),
        GridPosition(1, 1),
        GridPosition(2, 1),
        GridPosition(2, 2),
        GridPosition(3, 2),
      ];
      const cornerCell = GridPosition(1, 1);
      expect(
        GamePathTiles.tileForCell(cornerCell, pathCells),
        GamePathTile.cornerNorthEast,
      );
      final crop = await renderBoardRegion(
        pathCells,
        Rect.fromLTWH(cell, cell, 2 * cell, 2 * cell),
      );
      Future<List<int>> renderedAt(Offset boardPoint) => _rgbaAt(
        crop,
        (boardPoint.dx - cell).round(),
        (boardPoint.dy - cell).round(),
      );
      Future<Matcher> expectedAt(Offset boardPoint) =>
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
          lessThan(180),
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
        greaterThan(180),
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
        // A straight cell inside the route.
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
    const gridLine = Color(0x617BE495);
    const markLine = Color(0xFF7BE495);

    BoardComponent board() =>
        BoardComponent(
            cellSize: 32,
            pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
          )
          ..previewBuildableCells = {
            const GridPosition(3, 3),
            const GridPosition(4, 4),
          };

    /// The cells [board] paints a rectangle of [color] on.
    Set<GridPosition> cellsPainted(BoardComponent board, Color color) {
      final canvas = _RectCanvas();
      board.render(canvas);
      return {
        for (final (rect, painted) in canvas.rects)
          if (painted.toARGB32() == color.toARGB32())
            GridPosition(rect.center.dx ~/ 32, rect.center.dy ~/ 32),
      };
    }

    test('marks the open cells only while a placement is armed', () {
      expect(cellsPainted(board(), gridLine), isEmpty);
      expect(
        cellsPainted(
          board()..selectedCell = const GridPosition(2, 2),
          gridLine,
        ),
        isEmpty,
      );
      expect(cellsPainted(board()..previewActive = true, gridLine), {
        const GridPosition(3, 3),
        const GridPosition(4, 4),
      });
    });

    test('the previewed cell replaces the selected one', () {
      final selected = board()..selectedCell = const GridPosition(2, 2);
      expect(cellsPainted(selected, markLine), {const GridPosition(2, 2)});

      selected
        ..previewActive = true
        ..previewAllowed = true
        ..previewCandidate = const GridPosition(4, 4);
      expect(cellsPainted(selected, markLine), {const GridPosition(4, 4)});

      selected.previewCandidate = null;
      expect(cellsPainted(selected, markLine), isEmpty);
    });
  });

  group('BoardComponent board.js readability (HPA-699)', () {
    const cell = 40.0;

    BoardComponent board() =>
        BoardComponent(cellSize: cell, pathCells: BoardLayout.pathCells);

    test('open ground carries a faint light outline, and lane cells none', () {
      return Future.wait([
        for (final (cellAt, matcher) in [
          (const GridPosition(1, 8), allOf(greaterThan(4), lessThan(64))),
          (const GridPosition(2, 8), equals(0)),
        ])
          () async {
            final image = await _rasterize(
              (BoardLayout.columns * cell).ceil(),
              (BoardLayout.rows * cell).ceil(),
              board().renderSnowMarks,
            );
            // Just inside the cell's west edge, halfway down.
            final pixel = await _rgbaAt(
              image,
              (cellAt.column * cell + 1).round(),
              ((cellAt.row + 0.5) * cell).round(),
            );
            expect(pixel[3], matcher, reason: '$cellAt');
            expect(pixel[2], greaterThanOrEqualTo(pixel[1]));
            expect(pixel[1], greaterThanOrEqualTo(pixel[0]));
          }(),
      ]);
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
  });

  group('BoardComponent sunken lane (ORION-58)', () {
    const cell = 40.0;
    const rise = 12.0;
    const route = [GridPosition(0, 1), GridPosition(1, 1), GridPosition(1, 2)];

    BoardComponent board() =>
        BoardComponent(cellSize: cell, pathCells: route, bankRise: rise);

    /// The terrain, with one cell of room to the west.
    Future<Image> renderTerrain({double westEdge = 0}) => _rasterize(
      (4 * cell).round(),
      (4 * cell).round(),
      (canvas) =>
          board().renderTerrain(canvas..translate(cell, 0), westEdge: westEdge),
    );
    Future<int> alphaAt(Image image, double x, double y) async =>
        (await _rgbaAt(image, (x + cell).round(), y.round()))[3];

    test('the snow to the south hides part of a lane cell', () {
      expect(
        board().laneRect(const GridPosition(0, 1)),
        const Rect.fromLTRB(0, cell, cell, 2 * cell - rise),
      );
      // The route turns down here, so nothing stands in front of it.
      expect(
        board().laneRect(const GridPosition(1, 1)),
        const Rect.fromLTWH(cell, cell, cell, cell),
      );
    });

    test('a bank stands north of the lane, and only there', () async {
      final image = await renderTerrain();
      expect(await alphaAt(image, 0.5 * cell, cell - rise / 2), 255);
      expect(await alphaAt(image, 0.5 * cell, cell - rise - 4), 0);
      // Below the lane the snow is the backdrop's.
      expect(await alphaAt(image, 0.5 * cell, 2 * cell - rise / 2), 0);
      // Between two lane cells the lane simply runs on.
      final joint = await _rgbaAt(
        image,
        (2.5 * cell).round(),
        (2 * cell - 4).round(),
      );
      expect(joint[0], greaterThan(0x90), reason: 'lane, not bank: $joint');
    });

    test('the lane runs west from the gate as far as it is asked to', () async {
      final closed = await renderTerrain();
      expect(await alphaAt(closed, -0.5 * cell, 1.4 * cell), 0);

      final open = await renderTerrain(westEdge: -cell);
      expect(await alphaAt(open, -0.5 * cell, 1.4 * cell), 255);
      expect(await alphaAt(open, -0.5 * cell, cell - rise / 2), 255);
    });

    test('far from the gate the lane is one plain strip, without a gap', () {
      const columns = 500;
      final canvas = _RectCanvas();
      board().renderTerrain(canvas, westEdge: -columns * cell);

      bool painted(double x, double y) =>
          canvas.rects.any((painted) => painted.$1.contains(Offset(x, y)));
      for (var column = 1; column <= columns; column += 1) {
        final x = (0.5 - column) * cell;
        expect(painted(x, 1.4 * cell), isTrue, reason: 'lane at -$column');
        expect(painted(x, cell - rise / 2), isTrue, reason: 'bank at -$column');
      }
      expect(canvas.rects.length, lessThan(200));
    });

    test('the snow rim draws with the projection\'s shared width', () {
      final component = board();
      expect(component.snowEdgeStrokeWidth, BoardProjection.rimWidthAt(cell));
      expect(component.snowEdgeStrokeWidth, closeTo(cell * 0.048, 1e-9));
    });
  });
}

class _CountingPathTiles implements GamePathTiles {
  _CountingPathTiles(this.delegate);

  final GamePathTiles delegate;
  final List<GamePathTile> requested = [];

  @override
  Sprite sprite(GamePathTile tile) {
    requested.add(tile);
    return delegate.sprite(tile);
  }
}

/// Records the rectangles that are painted and their colours.
class _RectCanvas implements Canvas {
  final rects = <(Rect, Color)>[];

  @override
  void drawRect(Rect rect, Paint paint) => rects.add((rect, paint.color));

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
