import 'dart:math' as math;
import 'dart:ui';

import '../models/game_models.dart';
import 'board_layout.dart';

/// The fixed camera angle of the battle board: the one owner of the lean and
/// of the snow's height above the lane.
///
/// The simulation stays in flat board units, where every cell is square. This
/// maps a flat point and a height to the *tilted* plane, which `BoardCamera`
/// then zooms and pans to the screen. Heights are in flat board units.
class BoardProjection {
  BoardProjection({
    required this.cellSize,
    required this.origin,
    required Iterable<GridPosition> pathCells,
  }) : _lane = Set.unmodifiable(pathCells);

  static const double _lean = 36 * math.pi / 180;
  static final double _rowScale = math.cos(_lean);
  static final double _heightScale = math.sin(_lean);

  /// Snow above the lane, in cells.
  static const double _snowHeightCells = 0.42;

  /// Width of the bright snow rim around the lane, in cells: shared by the
  /// board drawing and the scenery layout rules.
  static const double _rimWidthCells = 0.048;

  /// Room above the top row, in cells: the tallest boss reaches 1.18.
  static const double _headroomCells = 1.45;

  final double cellSize;

  /// The flat top-left corner of the grid.
  final Offset origin;
  final Set<GridPosition> _lane;

  double get snowHeight => _snowHeightCells * cellSize;

  /// The rim's stroke width at [cellSize].
  static double rimWidthAt(double cellSize) => _rimWidthCells * cellSize;

  /// The rim's stroke width on this board.
  double get rimWidth => rimWidthAt(cellSize);

  /// How far the snow sits above the lane once tilted, which is also how tall
  /// a bank is drawn.
  double get snowLift => snowHeight * _heightScale;

  /// A bank's height in the flat frame of the lane's ground.
  double get bankRise => snowLift / _rowScale;

  Offset project(Offset flat, {double height = 0}) {
    final ground = groundTransform(height);
    return Offset(flat.dx, flat.dy * ground.scaleY + ground.offsetY);
  }

  Offset unproject(Offset tilted, {double height = 0}) {
    final ground = groundTransform(height);
    return Offset(tilted.dx, (tilted.dy - ground.offsetY) / ground.scaleY);
  }

  /// The vertical squash and shift that lays flat drawing on the ground at
  /// [height].
  ({double scaleY, double offsetY}) groundTransform(double height) => (
    scaleY: _rowScale,
    offsetY: origin.dy * (1 - _rowScale) - height * _heightScale,
  );

  /// The tilted board including its headroom, for fit and pan limits.
  Rect get bounds {
    final headroom = _headroomCells * cellSize;
    return Rect.fromLTWH(
      origin.dx,
      origin.dy - headroom,
      BoardLayout.columns * cellSize,
      BoardLayout.rows * cellSize * _rowScale + headroom,
    );
  }

  /// The height of the ground a cell's content stands on.
  double heightOf(GridPosition cell) => _lane.contains(cell) ? 0 : snowHeight;

  /// Where a cell's centre is drawn: on the snow, or down in the lane.
  Offset cellAnchor(GridPosition cell) => project(
    BoardLayout.cellCenter(cell, cellSize: cellSize, boardOrigin: origin),
    height: heightOf(cell),
  );

  /// The cell drawn under a tilted point. The snow hides the lane behind it,
  /// so it is read first; a point over the lane is then read again at lane
  /// height, which puts a bank on the raised cell above it.
  GridPosition? cellAt(Offset tilted) {
    final onSnow = _cellAtHeight(tilted, snowHeight);
    if (!_lane.contains(onSnow)) return onSnow;
    return _cellAtHeight(tilted, 0);
  }

  GridPosition? _cellAtHeight(Offset tilted, double height) =>
      BoardLayout.cellAt(
        unproject(tilted, height: height),
        cellSize: cellSize,
        boardOrigin: origin,
      );
}
