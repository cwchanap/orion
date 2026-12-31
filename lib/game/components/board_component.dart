import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../assets/game_path_tiles.dart';
import '../models/game_models.dart';
import '../rules/board_layout.dart';
import '../rules/board_projection.dart';
import 'board_passes.dart';

/// The board's ground: the lane cut into the snow, its banks, and the board's
/// own marks on both.
///
/// The backdrop is the raised snow, so only the lane is painted here. All of
/// it is flat drawing; see [BoardDrawing].
class BoardComponent extends PositionComponent with BoardDrawing {
  BoardComponent({
    required this.cellSize,
    required this.pathCells,
    this.bankRise = 0,
    this.selectedCell,
    this.pathTiles,
    super.position,
    super.priority,
  }) : assert(pathCells.isNotEmpty, 'BoardComponent requires path cells.'),
       super(
         size: Vector2(
           BoardLayout.columns * cellSize,
           BoardLayout.rows * cellSize,
         ),
       );

  final double cellSize;
  final List<GridPosition> pathCells;

  /// How high the snow stands over the lane, in this flat frame: a bank
  /// covers this much of the cell north of the lane, and the snow to the
  /// south hides as much of the lane.
  final double bankRise;
  final GamePathTiles? pathTiles;

  late final Set<GridPosition> _lane = pathCells.toSet();

  /// The route with the stretch that comes in from the west, so the first
  /// tile joins it instead of starting with a cap.
  late final List<GridPosition> _route = [
    for (final step in const [2, 1])
      GridPosition(pathCells.first.column - step, pathCells.first.row),
    ...pathCells,
  ];

  // The route is immutable for a board instance, so each tile is resolved
  // once instead of on every frame.
  late final Map<GridPosition, (Sprite, int)> _pathSpritePlacements = {
    for (final cell in _route.skip(1))
      cell: () {
        final (tile, quarterTurns) = GamePathTiles.placementForCell(
          cell,
          _route,
        );
        return (pathTiles!.sprite(tile), quarterTurns);
      }(),
  };

  // The banks never change either: one gradient serves a whole row, and each
  // cell keeps its icicles as an x and a length.
  final Map<int, Gradient> _bankGradients = {};
  final Map<GridPosition, List<(double x, double length)>> _icicles = {};

  /// How far west of the gate the lane keeps its tiles and icicles. No phone
  /// shows this much, except while an open panel squeezes the board to almost
  /// nothing; then thousands of invisible cells would reach the screen's edge.
  static const int _maxEntranceTiles = 24;

  bool _isLane(GridPosition cell) =>
      _lane.contains(cell) ||
      (cell.row == pathCells.first.row && cell.column < pathCells.first.column);

  GridPosition? selectedCell;
  double selectedRange = 0;

  // Placement-preview presentation only (scene 1e). The board owns no
  // placement logic; the game resolves candidate validity and range.
  bool previewActive = false;
  Set<GridPosition> previewBuildableCells = const {};
  GridPosition? previewCandidate;
  bool previewAllowed = false;
  double previewRange = 0;

  /// The snow cells' outlines, so the open ground still reads as a grid.
  final Paint _cellOutlinePaint = Paint()
    ..color = const Color(0x21E1EEFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  // The armed-placement cells, in naniteGreen: "here is where this can go".
  final Paint _gridPaint = Paint()
    ..color =
        const Color(0x617BE495) // naniteGreen @ 38%
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  final Paint _openCellPaint = Paint()
    ..color = const Color(0x217BE495); // naniteGreen @ 13%
  final Paint _lanePaint = Paint()..color = const Color(0xFFB4C1E4);
  final Paint _tilePaint = Paint()
    ..colorFilter = const ColorFilter.mode(
      Color(0xFFE6EDFF),
      BlendMode.modulate,
    );
  final Paint _bankPaint = Paint();
  final Paint _iciclePaint = Paint()
    ..color = const Color(0x80DEEBFF)
    ..strokeCap = StrokeCap.round;
  final Paint _northShadePaint = Paint()..color = const Color(0x6B26366E);
  final Paint _westShadePaint = Paint()..color = const Color(0x4226366E);
  final Paint _snowEdgePaint = Paint()
    ..color = const Color(0xFFE0EBFF)
    ..strokeCap = StrokeCap.round;
  // naniteGreen for an allowed cell, dangerRed for a blocked one, each a
  // wash under a full-strength stroke.
  final Paint _buildableSelectionPaint = Paint()
    ..color = const Color(0x597BE495); // naniteGreen @ 35%
  final Paint _blockedSelectionPaint = Paint()
    ..color =
        const Color(0x24FF5D6C) // dangerRed @ 14%
    ..style = PaintingStyle.fill;
  final Paint _selectionStrokePaint = Paint()
    ..color =
        const Color(0xFF7BE495) // naniteGreen
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final Paint _pathDangerPaint = Paint()
    ..color =
        const Color(0x24FF5D6C) // dangerRed @ 14%
    ..isAntiAlias = false; // no seams between cells
  // The range ring belongs to the allowed state, not to the tower: the
  // artboard strokes it in the same naniteGreen as the buildable cell it
  // surrounds, and draws no ring at all over a blocked candidate.
  final Paint _rangeRingPaint = Paint()
    ..color =
        const Color(0xB37BE495) // naniteGreen @ 70%
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final Paint _rangeWashPaint = Paint()..style = PaintingStyle.fill;
  final Paint _deniedGlyphPaint = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;

  Rect cellRect(GridPosition position) {
    return Rect.fromLTWH(
      position.column * cellSize,
      position.row * cellSize,
      cellSize,
      cellSize,
    );
  }

  Offset cellCenter(GridPosition position) {
    return Offset(
      (position.column + 0.5) * cellSize,
      (position.row + 0.5) * cellSize,
    );
  }

  /// The part of a lane cell the snow to its south leaves in view.
  @visibleForTesting
  Rect laneRect(GridPosition cell) {
    final rect = cellRect(cell);
    final south = GridPosition(cell.column, cell.row + 1);
    return _isLane(south)
        ? rect
        : Rect.fromLTRB(
            rect.left,
            rect.top,
            rect.right,
            rect.bottom - bankRise,
          );
  }

  @override
  void render(Canvas canvas) {
    renderTerrain(canvas);
    renderLaneMarks(canvas);
    renderSnowMarks(canvas);
  }

  /// The lane and its banks. The lane also runs west from the gate to
  /// [westEdge], the screen's left edge in this component's frame.
  void renderTerrain(Canvas canvas, {double westEdge = 0}) {
    if (cellSize <= 0) return;
    final gate = pathCells.first;
    final west = (westEdge / cellSize).floor();
    final tiled = math.max(west, gate.column - _maxEntranceTiles);
    if (west < tiled) _renderFarLane(canvas, west, tiled, gate.row);
    final cells = [
      for (var column = tiled; column < gate.column; column++)
        GridPosition(column, gate.row),
      ...pathCells,
    ];
    for (final cell in cells) {
      _renderLaneCell(canvas, cell);
    }
    if (bankRise <= 0) return;
    for (final cell in cells) {
      if (!_isLane(GridPosition(cell.column, cell.row - 1))) {
        _renderBank(canvas, cell);
      }
    }
    for (final cell in cells) {
      _renderSnowEdges(canvas, cell);
    }
  }

  /// The lane between two columns west of the tiled stretch, in plain colours.
  void _renderFarLane(Canvas canvas, int from, int to, int row) {
    final left = from * cellSize;
    final right = to * cellSize;
    canvas.drawRect(
      Rect.fromLTRB(
        left,
        row * cellSize,
        right,
        (row + 1) * cellSize - bankRise,
      ),
      _lanePaint,
    );
    if (bankRise > 0) _renderBankFace(canvas, left, right, row);
  }

  void _renderLaneCell(Canvas canvas, GridPosition cell) {
    final rect = cellRect(cell);
    final visible = laneRect(cell);
    canvas.drawRect(visible, _lanePaint);
    canvas
      ..save()
      ..clipRect(visible.inflate(0.5));
    if (pathTiles != null) {
      final (sprite, quarterTurns) =
          _pathSpritePlacements[cell] ?? _pathSpritePlacements[_route[1]]!;
      canvas
        ..translate(rect.center.dx, rect.center.dy)
        ..rotate(quarterTurns * math.pi / 2)
        ..translate(-rect.center.dx, -rect.center.dy);
      sprite.renderRect(canvas, rect, overridePaint: _tilePaint);
    }
    canvas.restore();
    if (bankRise <= 0) return;
    if (!_isLane(GridPosition(cell.column, cell.row - 1))) {
      canvas.drawRect(
        Rect.fromLTWH(rect.left, rect.top, cellSize, cellSize * 0.3),
        _northShadePaint,
      );
    }
    if (!_isLane(GridPosition(cell.column - 1, cell.row))) {
      canvas.drawRect(
        Rect.fromLTRB(
          rect.left,
          rect.top,
          rect.left + cellSize * 0.24,
          visible.bottom,
        ),
        _westShadePaint,
      );
    }
  }

  /// The snow wall that stands north of a lane row.
  void _renderBankFace(Canvas canvas, double left, double right, int row) {
    final foot = row * cellSize;
    final top = foot - bankRise;
    _bankPaint.shader = _bankGradients[row] ??= Gradient.linear(
      Offset(0, top),
      Offset(0, foot),
      const [Color(0xFF8499BE), Color(0xFF526CA2)],
    );
    canvas.drawRect(Rect.fromLTRB(left, top, right, foot), _bankPaint);
  }

  /// The snow wall north of a lane cell, with a few icicles.
  void _renderBank(Canvas canvas, GridPosition cell) {
    final lane = cellRect(cell);
    final top = lane.top - bankRise;
    _renderBankFace(canvas, lane.left, lane.right, cell.row);
    _iciclePaint.strokeWidth = cellSize * 0.033;
    for (final (x, length) in _icicles[cell] ??= _placeIcicles(cell)) {
      canvas.drawLine(Offset(x, top), Offset(x, top + length), _iciclePaint);
    }
  }

  List<(double x, double length)> _placeIcicles(GridPosition cell) {
    final random = math.Random(cell.column * 31 + cell.row);
    const count = 5;
    return [
      for (var i = 0; i < count; i++)
        (
          cellSize *
              (cell.column + (i + 0.2 + 0.6 * random.nextDouble()) / count),
          bankRise * (0.35 + 0.5 * random.nextDouble()),
        ),
    ];
  }

  /// The rim stroke width in this board's units, shared with the layout rules.
  @visibleForTesting
  double get snowEdgeStrokeWidth => BoardProjection.rimWidthAt(cellSize);

  /// The bright rim of the snow around a lane cell.
  void _renderSnowEdges(Canvas canvas, GridPosition cell) {
    final snow = cellRect(cell).translate(0, -bankRise);
    _snowEdgePaint.strokeWidth = snowEdgeStrokeWidth;
    for (final (columnStep, rowStep, from, to) in [
      (0, -1, snow.topLeft, snow.topRight),
      (0, 1, snow.bottomLeft, snow.bottomRight),
      (-1, 0, snow.topLeft, snow.bottomLeft),
      (1, 0, snow.topRight, snow.bottomRight),
    ]) {
      final neighbour = GridPosition(
        cell.column + columnStep,
        cell.row + rowStep,
      );
      if (!_isLane(neighbour)) canvas.drawLine(from, to, _snowEdgePaint);
    }
  }

  @override
  void renderLaneMarks(Canvas canvas) {
    if (previewActive) {
      for (final cell in pathCells) {
        canvas.drawRect(laneRect(cell), _pathDangerPaint);
      }
    }
    final marked = _markedCell;
    if (marked != null && _lane.contains(marked)) {
      _renderCellMark(canvas, laneRect(marked), allowed: false);
    }
  }

  @override
  void renderSnowMarks(Canvas canvas) {
    for (var row = 0; row < BoardLayout.rows; row++) {
      for (var column = 0; column < BoardLayout.columns; column++) {
        final cell = GridPosition(column, row);
        if (_lane.contains(cell)) continue;
        canvas.drawRect(
          cellRect(cell).deflate(cellSize * 0.03),
          _cellOutlinePaint,
        );
      }
    }
    if (previewActive) {
      for (final cell in previewBuildableCells) {
        final rect = cellRect(cell).deflate(cellSize * 0.04);
        canvas
          ..drawRect(rect, _openCellPaint)
          ..drawRect(rect, _gridPaint);
      }
    }

    final marked = _markedCell;
    if (marked == null || _lane.contains(marked)) return;
    final allowed = !previewActive || previewAllowed;
    final range = previewActive ? previewRange : selectedRange;
    if (allowed && range > 0) {
      _renderRangeRing(canvas, cellCenter(marked), range);
    }
    _renderCellMark(canvas, cellRect(marked), allowed: allowed);
  }

  /// The one highlighted cell: the candidate while a placement is previewed,
  /// otherwise the selection. Never both.
  GridPosition? get _markedCell =>
      previewActive ? previewCandidate : selectedCell;

  void _renderCellMark(Canvas canvas, Rect cell, {required bool allowed}) {
    final rect = cell.deflate(cellSize * 0.04);
    canvas
      ..drawRect(
        rect,
        allowed ? _buildableSelectionPaint : _blockedSelectionPaint,
      )
      ..drawRect(rect, _selectionStrokePaint);
    if (previewActive && !allowed) _renderDeniedGlyph(canvas, cell);
  }

  /// [source] cut into [dash]-long segments separated by [gap].
  ///
  /// A non-positive [dash] would advance the walk by nothing and never
  /// terminate, and a negative [gap] can cancel the advance entirely, so
  /// degenerate input (a zero [cellSize] board before the first resize)
  /// yields the undashed line rather than a hang.
  @visibleForTesting
  static Path dashed(Path source, {required double dash, required double gap}) {
    if (dash <= 0 || gap < 0) {
      return source;
    }
    final result = Path();
    for (final metric in source.computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        final end = math.min(start + dash, metric.length);
        result.addPath(metric.extractPath(start, end), Offset.zero);
        start = end + gap;
      }
    }
    return result;
  }

  /// The artboard's range ring: a naniteGreen wash fading out at 70% of the
  /// radius, under a dashed ring.
  void _renderRangeRing(Canvas canvas, Offset centre, double radius) {
    _rangeWashPaint.shader = Gradient.radial(
      centre,
      radius,
      const <Color>[
        Color(0x247BE495), // naniteGreen @ 14%
        Color(0x007BE495),
        Color(0x007BE495),
      ],
      const <double>[0, 0.7, 1],
    );
    canvas
      ..drawCircle(centre, radius, _rangeWashPaint)
      ..drawPath(rangeRingPath(centre, radius), _rangeRingPaint);
  }

  /// The dashed ring the preview strokes at [radius] around [centre].
  @visibleForTesting
  Path rangeRingPath(Offset centre, double radius) => dashed(
    Path()..addOval(Rect.fromCircle(center: centre, radius: radius)),
    dash: cellSize * 0.17,
    gap: cellSize * 0.17,
  );

  /// The range ring's stroke paint as the last render configured it.
  @visibleForTesting
  Paint get rangeRingPaint => _rangeRingPaint;

  /// Non-color-only denied affordance: a small ✗ glyph over the blocked
  /// candidate fill, mirroring the mock's crosshair, so denial does not rely
  /// on the red fill alone.
  void _renderDeniedGlyph(Canvas canvas, Rect cell) {
    final rect = cell.deflate(cellSize * 0.3);
    canvas
      ..drawLine(rect.topLeft, rect.bottomRight, _deniedGlyphPaint)
      ..drawLine(rect.topRight, rect.bottomLeft, _deniedGlyphPaint);
  }
}
