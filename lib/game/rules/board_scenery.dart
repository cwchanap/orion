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
/// The 94 positions come unchanged from the ORION-60 mockup HTML's
/// `const LAYOUT`, with its kind names mapped to the ORION-59 pack.
class BoardScenery {
  const BoardScenery._();

  /// The feet line in the 512-square art, as a fraction of its side from the
  /// top.
  static const double artFeetFraction = 488 / 512;

  /// Every piece of scenery, shared by all routes. Routes differ only by the
  /// pieces they leave out.
  static const List<SceneryPiece> pieces = [
    // Treeline behind the board: a tall back row and a lower front row.
    SceneryPiece(SceneryKind.pineTall, -4.6, -2.3, 2.5),
    SceneryPiece(SceneryKind.pineTall, -3.3, -1.9, 2.3),
    SceneryPiece(SceneryKind.pineTall, -2.1, -2.4, 2.6),
    SceneryPiece(SceneryKind.pineTall, -0.9, -2.0, 2.3),
    SceneryPiece(SceneryKind.pineTall, 0.3, -2.3, 2.5),
    SceneryPiece(SceneryKind.pineTall, 1.6, -1.9, 2.2),
    SceneryPiece(SceneryKind.pineTall, 2.8, -2.4, 2.6),
    SceneryPiece(SceneryKind.pineTall, 4.1, -2.0, 2.3),
    SceneryPiece(SceneryKind.pineTall, 5.3, -2.3, 2.5),
    SceneryPiece(SceneryKind.pineTall, 6.6, -1.9, 2.2),
    SceneryPiece(SceneryKind.pineTall, 7.8, -2.4, 2.6),
    SceneryPiece(SceneryKind.pineTall, 9.1, -2.0, 2.3),
    SceneryPiece(SceneryKind.pineTall, 10.3, -2.3, 2.5),
    SceneryPiece(SceneryKind.pineTall, 11.5, -1.9, 2.3),
    SceneryPiece(SceneryKind.pineTall, 12.7, -2.4, 2.5),
    SceneryPiece(SceneryKind.pineMedium, -4.0, -0.8, 1.9),
    SceneryPiece(SceneryKind.pineMedium, -1.5, -0.75, 1.9),
    SceneryPiece(SceneryKind.pineMedium, 0.9, -0.8, 1.8),
    SceneryPiece(SceneryKind.pineMedium, 3.4, -0.7, 1.7),
    SceneryPiece(SceneryKind.pineMedium, 5.9, -0.8, 1.8),
    SceneryPiece(SceneryKind.pineMedium, 8.4, -0.75, 1.9),
    SceneryPiece(SceneryKind.pineMedium, 10.9, -0.8, 1.9),
    SceneryPiece(SceneryKind.pineSmall, -2.8, -0.6, 1.5),
    SceneryPiece(SceneryKind.pineSmall, -0.3, -0.65, 1.4),
    SceneryPiece(SceneryKind.pineSmall, 2.2, -0.6, 1.4),
    SceneryPiece(SceneryKind.pineSmall, 4.7, -0.6, 1.4),
    SceneryPiece(SceneryKind.pineSmall, 7.2, -0.65, 1.4),
    SceneryPiece(SceneryKind.pineSmall, 9.7, -0.6, 1.5),
    SceneryPiece(SceneryKind.pineSmall, 12.2, -0.65, 1.5),
    // West side. Pieces on a route's entrance lane are left out.
    SceneryPiece(SceneryKind.pineMedium, -1.15, 1.5, 1.9),
    SceneryPiece(SceneryKind.pineTall, -2.9, 1.2, 2.2),
    SceneryPiece(SceneryKind.pineMedium, -4.5, 1.8, 1.9),
    SceneryPiece(SceneryKind.rockLarge, -0.75, 2.9, 1.1),
    SceneryPiece(SceneryKind.pineSmall, -2.0, 3.4, 1.5),
    SceneryPiece(SceneryKind.pineTall, -3.7, 3.7, 2.2),
    SceneryPiece(SceneryKind.pineMedium, -1.1, 4.9, 1.9),
    SceneryPiece(SceneryKind.rockCluster, -2.7, 5.0, 0.9),
    SceneryPiece(SceneryKind.pineMedium, -4.6, 5.5, 1.9),
    SceneryPiece(SceneryKind.pineSmall, -2.0, 6.4, 1.5),
    SceneryPiece(SceneryKind.pineTall, -3.4, 7.0, 2.2),
    SceneryPiece(SceneryKind.pineMedium, -1.05, 7.7, 1.8),
    SceneryPiece(SceneryKind.pineSmall, -4.7, 8.4, 1.5),
    SceneryPiece(SceneryKind.rockLarge, -2.3, 8.7, 1.1),
    SceneryPiece(SceneryKind.pineTall, -3.4, 10.0, 2.2),
    SceneryPiece(SceneryKind.pineMedium, -1.2, 10.2, 1.9),
    SceneryPiece(SceneryKind.pineMedium, -4.8, 11.2, 1.9),
    SceneryPiece(SceneryKind.pineSmall, -2.1, 12.0, 1.5),
    // East side, with the camp near the Hearth.
    SceneryPiece(SceneryKind.pineMedium, 9.1, 1.5, 1.9),
    SceneryPiece(SceneryKind.pineTall, 10.8, 1.2, 2.2),
    SceneryPiece(SceneryKind.pineMedium, 12.5, 1.8, 1.9),
    SceneryPiece(SceneryKind.pineSmall, 9.9, 3.2, 1.5),
    SceneryPiece(SceneryKind.rockLarge, 8.8, 3.6, 1.1),
    SceneryPiece(SceneryKind.pineTall, 11.7, 3.7, 2.2),
    SceneryPiece(SceneryKind.pineMedium, 9.2, 5.6, 1.9),
    SceneryPiece(SceneryKind.pineMedium, 12.6, 5.6, 1.9),
    SceneryPiece(SceneryKind.pineSmall, 10.7, 5.9, 1.5),
    SceneryPiece(SceneryKind.pineSmall, 8.95, 7.4, 1.4),
    SceneryPiece(SceneryKind.pineTall, 11.7, 7.7, 2.2),
    SceneryPiece(SceneryKind.palisade, 10.0, 8.4, 1.6),
    SceneryPiece(SceneryKind.lanternPost, 8.85, 9.2, 1.3),
    SceneryPiece(SceneryKind.pineMedium, 12.7, 9.8, 1.9),
    SceneryPiece(SceneryKind.supplyCrates, 9.7, 10.1, 1.2),
    SceneryPiece(SceneryKind.pineSmall, 11.2, 10.4, 1.5),
    SceneryPiece(SceneryKind.rockCluster, 8.7, 11.2, 0.9),
    SceneryPiece(SceneryKind.pineMedium, 10.4, 12.2, 1.9),
    SceneryPiece(SceneryKind.pineTall, 12.2, 12.6, 2.2),
    // Foreground, below the last row.
    SceneryPiece(SceneryKind.rockCluster, 3.9, 13.3, 0.9),
    SceneryPiece(SceneryKind.lanternPost, 7.45, 13.55, 1.2),
    SceneryPiece(SceneryKind.supplyCrates, 6.4, 13.7, 1.15),
    SceneryPiece(SceneryKind.pineSmall, 0.35, 14.0, 1.5),
    SceneryPiece(SceneryKind.pineMedium, 1.6, 14.6, 1.8),
    SceneryPiece(SceneryKind.rockLarge, 2.8, 14.4, 1.1),
    SceneryPiece(SceneryKind.palisade, 5.1, 14.5, 1.4),
    SceneryPiece(SceneryKind.pineMedium, -1.1, 14.3, 1.9),
    SceneryPiece(SceneryKind.pineTall, -3.0, 14.4, 2.2),
    SceneryPiece(SceneryKind.pineMedium, -4.7, 14.8, 1.8),
    SceneryPiece(SceneryKind.pineMedium, 7.9, 15.0, 1.8),
    SceneryPiece(SceneryKind.pineSmall, 9.2, 14.4, 1.5),
    SceneryPiece(SceneryKind.pineTall, 10.9, 15.0, 2.2),
    SceneryPiece(SceneryKind.pineMedium, 12.7, 15.2, 1.9),
    SceneryPiece(SceneryKind.pineTall, -0.2, 16.9, 2.3),
    SceneryPiece(SceneryKind.pineSmall, -2.0, 16.6, 1.5),
    SceneryPiece(SceneryKind.pineMedium, -3.8, 17.0, 1.9),
    SceneryPiece(SceneryKind.pineMedium, 2.4, 17.0, 1.9),
    SceneryPiece(SceneryKind.rockCluster, 4.0, 16.2, 0.9),
    SceneryPiece(SceneryKind.pineSmall, 5.5, 17.0, 1.5),
    SceneryPiece(SceneryKind.pineTall, 7.0, 17.2, 2.3),
    SceneryPiece(SceneryKind.pineMedium, 9.3, 17.1, 1.9),
    SceneryPiece(SceneryKind.pineSmall, 11.8, 17.3, 1.5),
    SceneryPiece(SceneryKind.pineMedium, 0.9, 19.6, 1.9),
    SceneryPiece(SceneryKind.pineTall, -2.6, 19.6, 2.2),
    SceneryPiece(SceneryKind.pineTall, 4.4, 19.8, 2.2),
    SceneryPiece(SceneryKind.pineMedium, 8.1, 19.8, 1.9),
    SceneryPiece(SceneryKind.pineTall, 10.8, 19.8, 2.2),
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
  /// coordinates. The offsets and widths follow the visible base of each
  /// piece's art, as shares of its square side; every shadow is 0.18 side
  /// tall, matching the mockup's flat ovals. Draw it with
  /// `canvas.drawOval(shadowRect, paint)` so the painter and the rules share
  /// one footprint.
  static Rect shadowRect(SceneryPiece piece, BoardProjection projection) {
    final feet = feetOnBoard(piece, projection);
    final scale = piece.size * projection.cellSize;
    final (xOffset, halfWidth) = _shadowFootprints[piece.kind]!;
    return Rect.fromCenter(
      center: feet + Offset(xOffset * scale, 0),
      width: halfWidth * 2 * scale,
      height: 0.09 * 2 * scale,
    );
  }

  /// Shadow centre x offset and half-width by kind, as shares of the piece's
  /// square side.
  static const Map<SceneryKind, (double, double)> _shadowFootprints = {
    SceneryKind.pineTall: (0, 0.27),
    SceneryKind.pineMedium: (0, 0.27),
    SceneryKind.pineSmall: (0, 0.27),
    SceneryKind.rockCluster: (0, 0.42),
    SceneryKind.rockLarge: (0, 0.42),
    SceneryKind.lanternPost: (-0.16, 0.14),
    SceneryKind.palisade: (0, 0.44),
    SceneryKind.supplyCrates: (0.03, 0.40),
  };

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
