import 'dart:ui';

import '../models/game_models.dart';
import 'board_layout.dart';
import 'board_projection.dart';

/// The eight winter scenery sprites from the ORION-59 pack.
enum SceneryKind {
  pineTall,
  pineMedium,
  pineSmall,
  rockCluster,
  rockLarge,
  lanternPost,
  palisade,
  supplyCrates,
}

/// One piece of scenery: its kind, its feet in flat board cells measured from
/// the grid's top-left, and the side of its square upright art box in cells.
class SceneryPiece {
  const SceneryPiece(this.kind, this.x, this.y, this.size);

  final SceneryKind kind;

  /// Feet position in flat board cells, relative to the grid's top-left.
  final double x;
  final double y;

  /// Side of the square upright art box, in cells.
  final double size;
}

/// The shared scenery layout and its two clearance rules, in board cells.
///
/// The 94 positions were transcribed from the ORION-60 mockup captures at
/// 390x844 and 320x568; the standalone mockup HTML list was not available.
/// Sizes were tuned against the real ORION-59 art, which fills its square
/// box more than the mockup stand-ins did.
class BoardScenery {
  const BoardScenery._();

  /// The feet line in the 512-square art, as a fraction of its side from the
  /// top.
  static const double artFeetFraction = 488 / 512;

  /// The shadow's radius, as a fraction of the piece's size, in flat cells.
  static const double shadowRadiusFactor = 0.25;

  /// Every piece of scenery, shared by all routes. Routes differ only by the
  /// pieces they leave out.
  static const List<SceneryPiece> pieces = [
    // Behind the board: far row of tall pines.
    SceneryPiece(SceneryKind.pineTall, -4.5, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, -3.37, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, -2.24, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, -1.11, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 0.02, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 1.15, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 2.28, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 3.41, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 4.54, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 5.67, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 6.8, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 7.93, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 9.06, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 10.19, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 11.32, -2.6, 2.22),
    SceneryPiece(SceneryKind.pineTall, 12.45, -2.6, 2.22),
    // Behind the board: nearer row of pines.
    SceneryPiece(SceneryKind.pineMedium, -4.0, -1.05, 1.85),
    SceneryPiece(SceneryKind.pineSmall, -2.75, -0.71, 1.45),
    SceneryPiece(SceneryKind.pineMedium, -1.55, -0.95, 1.85),
    SceneryPiece(SceneryKind.pineSmall, -0.3, -0.68, 1.45),
    SceneryPiece(SceneryKind.pineMedium, 0.9, -0.85, 1.85),
    SceneryPiece(SceneryKind.pineSmall, 2.2, -0.61, 1.45),
    SceneryPiece(SceneryKind.pineMedium, 3.4, -0.75, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 4.7, -0.54, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 5.9, -0.85, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 7.1, -0.75, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 8.4, -0.78, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 9.75, -0.71, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 11.0, -0.78, 1.85),
    SceneryPiece(SceneryKind.pineSmall, 12.2, -0.84, 1.45),
    // West of the board.
    SceneryPiece(SceneryKind.pineTall, -2.9, 1.15, 2.22),
    SceneryPiece(SceneryKind.pineTall, -1.4, 1.45, 2.22),
    SceneryPiece(SceneryKind.pineMedium, -4.5, 1.57, 1.85),
    SceneryPiece(SceneryKind.rockLarge, -0.76, 2.93, 0.9),
    SceneryPiece(SceneryKind.pineSmall, -2.0, 3.32, 1.45),
    SceneryPiece(SceneryKind.pineTall, -3.7, 3.7, 2.22),
    SceneryPiece(SceneryKind.rockCluster, -2.7, 5.0, 0.7),
    SceneryPiece(SceneryKind.pineSmall, -1.1, 4.72, 1.45),
    SceneryPiece(SceneryKind.pineMedium, -4.5, 5.26, 1.85),
    SceneryPiece(SceneryKind.pineSmall, -2.0, 6.32, 1.45),
    SceneryPiece(SceneryKind.pineTall, -3.41, 7.01, 2.22),
    SceneryPiece(SceneryKind.pineMedium, -1.05, 7.65, 1.85),
    SceneryPiece(SceneryKind.pineSmall, -4.5, 8.33, 1.45),
    SceneryPiece(SceneryKind.rockLarge, -2.3, 8.73, 0.9),
    SceneryPiece(SceneryKind.pineTall, -3.41, 10.01, 2.22),
    SceneryPiece(SceneryKind.pineMedium, -1.21, 10.18, 1.85),
    SceneryPiece(SceneryKind.pineSmall, -4.47, 10.85, 1.45),
    SceneryPiece(SceneryKind.pineMedium, -4.4, 11.3, 1.85),
    SceneryPiece(SceneryKind.pineSmall, -2.1, 11.95, 1.45),
    // East of the board.
    SceneryPiece(SceneryKind.pineTall, 10.8, 1.18, 2.22),
    SceneryPiece(SceneryKind.pineMedium, 9.1, 1.45, 1.85),
    SceneryPiece(SceneryKind.pineSmall, 9.9, 3.13, 1.45),
    SceneryPiece(SceneryKind.pineSmall, 12.3, 1.55, 1.45),
    SceneryPiece(SceneryKind.pineSmall, 11.5, 2.9, 1.45),
    SceneryPiece(SceneryKind.pineMedium, 12.5, 5.53, 1.85),
    SceneryPiece(SceneryKind.pineTall, 9.25, 5.56, 2.22),
    SceneryPiece(SceneryKind.pineSmall, 10.7, 5.83, 1.45),
    SceneryPiece(SceneryKind.pineTall, 11.7, 7.69, 2.22),
    SceneryPiece(SceneryKind.pineSmall, 8.9, 7.0, 1.45),
    SceneryPiece(SceneryKind.pineMedium, 12.5, 9.74, 1.85),
    SceneryPiece(SceneryKind.pineSmall, 11.2, 10.32, 1.45),
    SceneryPiece(SceneryKind.rockCluster, 8.7, 11.15, 0.7),
    SceneryPiece(SceneryKind.pineTall, 12.1, 12.61, 2.22),
    SceneryPiece(SceneryKind.pineSmall, 9.2, 14.33, 1.45),
    SceneryPiece(SceneryKind.pineMedium, 12.5, 15.14, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 9.3, 17.06, 1.85),
    SceneryPiece(SceneryKind.pineSmall, 11.8, 17.23, 1.45),
    SceneryPiece(SceneryKind.pineTall, 10.8, 20.2, 2.22),
    SceneryPiece(SceneryKind.rockLarge, 8.7, 3.75, 0.9),
    SceneryPiece(SceneryKind.palisade, 9.95, 8.5, 1.35),
    SceneryPiece(SceneryKind.lanternPost, 8.85, 9.5, 1.0),
    SceneryPiece(SceneryKind.supplyCrates, 9.68, 10.2, 1.15),
    // Below the board.
    SceneryPiece(SceneryKind.rockCluster, 3.89, 13.3, 0.7),
    SceneryPiece(SceneryKind.supplyCrates, 6.4, 13.75, 1.15),
    SceneryPiece(SceneryKind.pineSmall, 0.36, 13.94, 1.45),
    SceneryPiece(SceneryKind.rockLarge, 2.79, 14.45, 0.9),
    SceneryPiece(SceneryKind.pineTall, -3.0, 14.4, 2.22),
    SceneryPiece(SceneryKind.pineMedium, -1.1, 14.4, 1.85),
    SceneryPiece(SceneryKind.palisade, 5.09, 14.5, 1.35),
    SceneryPiece(SceneryKind.pineMedium, 1.6, 14.56, 1.85),
    SceneryPiece(SceneryKind.pineMedium, -4.43, 14.73, 1.85),
    SceneryPiece(SceneryKind.pineTall, 7.79, 14.97, 2.22),
    SceneryPiece(SceneryKind.rockCluster, 3.99, 16.22, 0.7),
    SceneryPiece(SceneryKind.pineSmall, -2.0, 16.52, 1.45),
    SceneryPiece(SceneryKind.pineTall, -0.2, 16.92, 2.22),
    SceneryPiece(SceneryKind.pineSmall, 5.5, 16.92, 1.45),
    SceneryPiece(SceneryKind.pineMedium, -3.82, 16.96, 1.85),
    SceneryPiece(SceneryKind.pineMedium, 2.39, 16.96, 1.85),
    SceneryPiece(SceneryKind.pineTall, 6.99, 17.23, 2.22),
    SceneryPiece(SceneryKind.pineMedium, 0.89, 19.55, 1.85),
    SceneryPiece(SceneryKind.pineTall, -2.62, 19.59, 2.22),
    SceneryPiece(SceneryKind.pineMedium, 8.09, 19.76, 1.85),
    SceneryPiece(SceneryKind.pineTall, 4.38, 19.79, 2.22),
    SceneryPiece(SceneryKind.lanternPost, 7.4, 13.5, 1.0),
  ];

  /// The kept pieces for a route: the shared list minus any piece that would
  /// touch the grid or the lane west of [pathCells]'s gate.
  static List<SceneryPiece> piecesFor(
    BoardProjection projection,
    List<GridPosition> pathCells,
  ) {
    return List.unmodifiable([
      for (final piece in pieces)
        if (fitsRoute(piece, projection, pathCells)) piece,
    ]);
  }

  /// Whether [piece]'s whole upright image box and shadow clear the 8x12 grid
  /// and the lane west of the gate on this route.
  static bool fitsRoute(
    SceneryPiece piece,
    BoardProjection projection,
    List<GridPosition> pathCells,
  ) {
    assert(pathCells.isNotEmpty, 'A route needs a gate cell.');
    final box = uprightBox(piece, projection);
    final shadow = shadowRect(piece, projection);
    final grid = gridRect(projection);
    final lane = laneWestRect(projection, pathCells.first);
    return !_touches(box, grid) &&
        !_touches(shadow, grid) &&
        !_touches(box, lane) &&
        !_touches(shadow, lane);
  }

  /// The piece's feet on the tilted snow, in board coordinates.
  static Offset feetOnBoard(SceneryPiece piece, BoardProjection projection) {
    final flat = Offset(
      projection.origin.dx + piece.x * projection.cellSize,
      projection.origin.dy + piece.y * projection.cellSize,
    );
    return projection.project(flat, height: projection.snowHeight);
  }

  /// The whole upright image box on the tilted board, in board coordinates.
  ///
  /// The art is a square of side [SceneryPiece.size] cells with its feet on
  /// row 488 of 512, horizontally centred on the piece's x.
  static Rect uprightBox(SceneryPiece piece, BoardProjection projection) {
    final feet = feetOnBoard(piece, projection);
    final side = piece.size * projection.cellSize;
    return Rect.fromLTWH(
      feet.dx - side / 2,
      feet.dy - artFeetFraction * side,
      side,
      side,
    );
  }

  /// The soft oval shadow's footprint on the tilted board, in board
  /// coordinates.
  ///
  /// It is a flat circle of radius [shadowRadiusFactor] times the piece's size
  /// in the snow ground frame, squashed by the projection. Draw it with
  /// `canvas.drawOval(shadowRect, paint)` so the painter and the rules share
  /// one footprint.
  static Rect shadowRect(SceneryPiece piece, BoardProjection projection) {
    final feet = feetOnBoard(piece, projection);
    final radius = piece.size * projection.cellSize * shadowRadiusFactor;
    final rowScale = projection.groundTransform(0).scaleY;
    return Rect.fromCenter(
      center: feet,
      width: radius * 2,
      height: radius * 2 * rowScale,
    );
  }

  /// The protected 8x12 grid as drawn on the snow, including the half of the
  /// painted rim that lies outside the snow's edge.
  static Rect gridRect(BoardProjection projection) {
    final rimHalf = projection.rimWidth / 2;
    final rowScale = projection.groundTransform(0).scaleY;
    final topLeft = _projectCell(projection, 0, 0);
    final bottomRight = _projectCell(
      projection,
      BoardLayout.columns.toDouble(),
      BoardLayout.rows.toDouble(),
    );
    return Rect.fromLTRB(
      topLeft.dx - rimHalf,
      topLeft.dy - rimHalf * rowScale,
      bottomRight.dx + rimHalf,
      bottomRight.dy + rimHalf * rowScale,
    );
  }

  /// The protected lane west of [gate]: the lane strip, its north bank and
  /// the rim on either edge, extended west past the grid.
  static Rect laneWestRect(BoardProjection projection, GridPosition gate) {
    final rimHalf = projection.rimWidth / 2;
    final rowScale = projection.groundTransform(0).scaleY;
    final top = _projectCell(
      projection,
      gate.column.toDouble(),
      gate.row.toDouble(),
    ).dy;
    final bottom = _projectCell(
      projection,
      gate.column.toDouble(),
      (gate.row + 1).toDouble(),
    ).dy;
    final gateLeft = projection.origin.dx + gate.column * projection.cellSize;
    return Rect.fromLTRB(
      double.negativeInfinity,
      top - rimHalf * rowScale,
      gateLeft,
      bottom + rimHalf * rowScale,
    );
  }

  static Offset _projectCell(BoardProjection projection, double x, double y) {
    return projection.project(
      Offset(
        projection.origin.dx + x * projection.cellSize,
        projection.origin.dy + y * projection.cellSize,
      ),
      height: projection.snowHeight,
    );
  }

  /// Closed-rect intersection: touching edges count as a hit.
  static bool _touches(Rect a, Rect b) {
    return a.left <= b.right &&
        b.left <= a.right &&
        a.top <= b.bottom &&
        b.top <= a.bottom;
  }
}
