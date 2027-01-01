import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/board_projection.dart';
import 'package:orion/game/rules/board_scenery.dart';

/// Closed-rect intersection, matching the rules: touching counts.
bool _touches(Rect a, Rect b) =>
    a.left <= b.right &&
    b.left <= a.right &&
    a.top <= b.bottom &&
    b.top <= a.bottom;

/// Maps a point in `BoardComponent`'s flat, local frame (origin at the grid's
/// top-left) through the height-0 ground transform the board paints the lane
/// in. The component sits at [BoardProjection.origin].
double _tiltedLocalY(BoardProjection projection, double localY) {
  final ground = projection.groundTransform(0);
  return (projection.origin.dy + localY) * ground.scaleY + ground.offsetY;
}

double _gateLeft(BoardProjection projection, GridPosition gate) =>
    projection.origin.dx + gate.column * projection.cellSize;

/// The protected grid as painted: the snow surface is the 0..columns by
/// 0..rows rectangle in the snow-height frame, plus the snow rim's half-width
/// (widened by `rimWidth / 2` horizontally, squashed vertically by the ground
/// transform).
Rect _paintedGridRect(BoardProjection projection) {
  final topLeft = projection.project(
    Offset(projection.origin.dx, projection.origin.dy),
    height: projection.snowHeight,
  );
  final bottomRight = projection.project(
    Offset(
      projection.origin.dx + BoardLayout.columns * projection.cellSize,
      projection.origin.dy + BoardLayout.rows * projection.cellSize,
    ),
    height: projection.snowHeight,
  );
  final rimHalf = projection.rimWidth / 2;
  final rowScale = projection.groundTransform(projection.snowHeight).scaleY;
  return Rect.fromLTRB(
    topLeft.dx - rimHalf,
    topLeft.dy - rimHalf * rowScale,
    bottomRight.dx + rimHalf,
    bottomRight.dy + rimHalf * rowScale,
  );
}

/// The west lane as `BoardComponent` paints it: on the gate row in the
/// height-0 lane frame, the north bank face top is
/// `gateRow * cellSize - bankRise` (`_renderBankFace`) and the snowy south
/// edge / visible lane bottom is `(gateRow + 1) * cellSize - bankRise`
/// (`_renderFarLane`, `_renderSnowEdges`). The rim is centred on both lines
/// with `projection.rimWidth`, so half its width lies outside each edge.
Rect _paintedWestLaneBand(BoardProjection projection, GridPosition gate) {
  final cell = projection.cellSize;
  final rimHalf = projection.rimWidth / 2;
  return Rect.fromLTRB(
    double.negativeInfinity,
    _tiltedLocalY(projection, gate.row * cell - projection.bankRise - rimHalf),
    _gateLeft(projection, gate),
    _tiltedLocalY(
      projection,
      (gate.row + 1) * cell - projection.bankRise + rimHalf,
    ),
  );
}

/// The north bank face alone, from its top line to the lane's top edge.
Rect _paintedBankFace(BoardProjection projection, GridPosition gate) {
  final cell = projection.cellSize;
  return Rect.fromLTRB(
    double.negativeInfinity,
    _tiltedLocalY(projection, gate.row * cell - projection.bankRise),
    _gateLeft(projection, gate),
    _tiltedLocalY(projection, gate.row * cell),
  );
}

/// The visible lane road, from the lane's top edge to its snowy south edge.
Rect _paintedLaneRoad(BoardProjection projection, GridPosition gate) {
  final cell = projection.cellSize;
  return Rect.fromLTRB(
    double.negativeInfinity,
    _tiltedLocalY(projection, gate.row * cell),
    _gateLeft(projection, gate),
    _tiltedLocalY(projection, (gate.row + 1) * cell - projection.bankRise),
  );
}

void _expectSameRect(Rect actual, Rect expected, {String? reason}) {
  expect(actual.left, expected.left, reason: '$reason left');
  expect(actual.top, closeTo(expected.top, 1e-9), reason: '$reason top');
  expect(actual.right, closeTo(expected.right, 1e-9), reason: '$reason right');
  expect(
    actual.bottom,
    closeTo(expected.bottom, 1e-9),
    reason: '$reason bottom',
  );
}

void main() {
  const cell = 48.75;
  const origin = Offset(0, 41.5);

  BoardProjection projectionFor(List<GridPosition> pathCells) =>
      BoardProjection(cellSize: cell, origin: origin, pathCells: pathCells);

  test('the shared list has 94 pieces of all eight kinds', () {
    expect(BoardScenery.pieces, hasLength(94));
    expect(SceneryKind.values, hasLength(8));
    expect(
      BoardScenery.pieces.map((piece) => piece.kind).toSet(),
      SceneryKind.values.toSet(),
    );
  });

  test('the projection exposes the shared rim width', () {
    final projection = projectionFor(OrionCampaign.stageOne.pathCells);
    expect(projection.rimWidth, closeTo(cell * 0.048, 1e-9));
    expect(BoardProjection.rimWidthAt(cell), closeTo(cell * 0.048, 1e-9));
  });

  test('the shared list uses the mockup layout', () {
    final backRow = BoardScenery.pieces
        .where((piece) => piece.kind == SceneryKind.pineTall && piece.y < -1)
        .toList();
    expect(backRow, hasLength(15));
    expect(
      backRow.map((piece) => piece.x).toList(),
      orderedEquals([
        -4.6,
        -3.3,
        -2.1,
        -0.9,
        0.3,
        1.6,
        2.8,
        4.1,
        5.3,
        6.6,
        7.8,
        9.1,
        10.3,
        11.5,
        12.7,
      ]),
    );
    expect(
      backRow.map((piece) => piece.y).toList(),
      orderedEquals([
        -2.3,
        -1.9,
        -2.4,
        -2.0,
        -2.3,
        -1.9,
        -2.4,
        -2.0,
        -2.3,
        -1.9,
        -2.4,
        -2.0,
        -2.3,
        -1.9,
        -2.4,
      ]),
    );
    expect(
      backRow.map((piece) => piece.size).toList(),
      orderedEquals([
        2.5,
        2.3,
        2.6,
        2.3,
        2.5,
        2.2,
        2.6,
        2.3,
        2.5,
        2.2,
        2.6,
        2.3,
        2.5,
        2.3,
        2.5,
      ]),
    );

    void expectPiece(SceneryKind kind, double x, double y, double size) {
      final matches = BoardScenery.pieces.where(
        (piece) =>
            piece.kind == kind &&
            piece.x == x &&
            piece.y == y &&
            piece.size == size,
      );
      expect(matches, hasLength(1), reason: '${kind.name} ($x, $y, $size)');
    }

    expectPiece(SceneryKind.pineMedium, 12.5, 1.8, 1.9);
    expectPiece(SceneryKind.pineTall, 11.7, 3.7, 2.2);
    expectPiece(SceneryKind.pineMedium, 10.4, 12.2, 1.9);
    expectPiece(SceneryKind.pineMedium, 7.9, 15, 1.8);
    expect(
      BoardScenery.pieces.where((piece) => piece.x == 7.79 && piece.y == 14.97),
      isEmpty,
      reason: 'the tall transcription pine hid the foreground lantern',
    );
  });

  test('shadow footprints follow each art base', () {
    final projection = projectionFor(OrionCampaign.stageOne.pathCells);
    const expected = {
      SceneryKind.pineTall: (0.0, 0.27),
      SceneryKind.pineMedium: (0.0, 0.27),
      SceneryKind.pineSmall: (0.0, 0.27),
      SceneryKind.rockCluster: (0.0, 0.42),
      SceneryKind.rockLarge: (0.0, 0.42),
      SceneryKind.lanternPost: (-0.16, 0.14),
      SceneryKind.palisade: (0.0, 0.44),
      SceneryKind.supplyCrates: (0.03, 0.40),
    };

    for (final kind in SceneryKind.values) {
      const pieceSize = 2.0;
      final piece = SceneryPiece(kind, 1.5, 4.5, pieceSize);
      final rect = BoardScenery.shadowRect(piece, projection);
      final feet = BoardScenery.feetOnBoard(piece, projection);
      final (xOffset, halfWidth) = expected[kind]!;
      final scale = pieceSize * projection.cellSize;
      expect(
        rect.center.dx,
        closeTo(feet.dx + xOffset * scale, 1e-9),
        reason: '${kind.name} shadow x',
      );
      expect(
        rect.center.dy,
        closeTo(feet.dy, 1e-9),
        reason: '${kind.name} shadow y',
      );
      expect(
        rect.width,
        closeTo(halfWidth * 2 * scale, 1e-9),
        reason: '${kind.name} shadow width',
      );
      expect(
        rect.height,
        closeTo(0.09 * 2 * scale, 1e-9),
        reason: '${kind.name} shadow height',
      );
    }
  });

  for (final stage in OrionCampaign.stages) {
    test('${stage.id}: kept pieces clear the painted grid and west lane', () {
      final projection = projectionFor(stage.pathCells);
      final gate = stage.pathCells.first;
      final kept = BoardScenery.piecesFor(projection, stage.pathCells);
      final skipped = [
        for (final piece in BoardScenery.pieces)
          if (!kept.contains(piece)) piece,
      ];

      // Every route is the shared list minus the pieces it leaves out.
      expect(skipped, hasLength(inInclusiveRange(3, 6)), reason: stage.id);
      expect(kept, hasLength(BoardScenery.pieces.length - skipped.length));
      expect(
        kept.every(BoardScenery.pieces.contains),
        isTrue,
        reason: 'a route may only omit shared pieces, never move them',
      );

      // The rules' protected rects must match what BoardComponent paints.
      final grid = _paintedGridRect(projection);
      final lane = _paintedWestLaneBand(projection, gate);
      _expectSameRect(
        BoardScenery.gridRect(projection),
        grid,
        reason: '${stage.id} gridRect',
      );
      _expectSameRect(
        BoardScenery.laneWestRect(projection, gate),
        lane,
        reason: '${stage.id} laneWestRect',
      );

      for (final piece in kept) {
        final box = BoardScenery.uprightBox(piece, projection);
        final shadow = BoardScenery.shadowRect(piece, projection);
        final label = '${stage.id} ${piece.kind.name} (${piece.x}, ${piece.y})';
        expect(_touches(box, grid), isFalse, reason: '$label box/grid');
        expect(_touches(shadow, grid), isFalse, reason: '$label shadow/grid');
        expect(_touches(box, lane), isFalse, reason: '$label box/lane');
        expect(_touches(shadow, lane), isFalse, reason: '$label shadow/lane');
      }
      for (final piece in skipped) {
        expect(
          BoardScenery.fitsRoute(piece, projection, stage.pathCells),
          isFalse,
          reason:
              '${stage.id} omitted ${piece.kind.name} '
              '(${piece.x}, ${piece.y}) without breaking a rule',
        );
      }
    });
  }

  test('a piece that only reaches the west lane bank or rim is rejected', () {
    // Ember Road's gate is on row 1.
    final stage = OrionCampaign.stages.first;
    final projection = projectionFor(stage.pathCells);
    final gate = stage.pathCells.first;
    final grid = _paintedGridRect(projection);
    final laneBand = _paintedWestLaneBand(projection, gate);
    final bankFace = _paintedBankFace(projection, gate);
    final laneRoad = _paintedLaneRoad(projection, gate);

    // Small pine, west of the grid: its shadow dips into the north bank face
    // only (its box, the lane road and the grid are all clear).
    final bankIntruder = const SceneryPiece(
      SceneryKind.pineSmall,
      -1.5,
      0.9,
      1.45,
    );
    final bankBox = BoardScenery.uprightBox(bankIntruder, projection);
    final bankShadow = BoardScenery.shadowRect(bankIntruder, projection);
    expect(_touches(bankShadow, bankFace), isTrue);
    expect(_touches(bankBox, bankFace), isFalse);
    expect(_touches(bankBox, laneRoad), isFalse);
    expect(_touches(bankShadow, laneRoad), isFalse);
    expect(_touches(bankBox, grid), isFalse);
    expect(_touches(bankShadow, grid), isFalse);
    expect(
      BoardScenery.fitsRoute(bankIntruder, projection, stage.pathCells),
      isFalse,
    );

    // Moved slightly further north, its shadow overlaps only the rim's outer
    // half above the bank's top edge - still rejected.
    final rimIntruder = const SceneryPiece(
      SceneryKind.pineSmall,
      -1.5,
      0.82,
      1.45,
    );
    final rimBox = BoardScenery.uprightBox(rimIntruder, projection);
    final rimShadow = BoardScenery.shadowRect(rimIntruder, projection);
    expect(rimShadow.bottom, lessThan(bankFace.top));
    expect(_touches(rimShadow, laneBand), isTrue);
    expect(_touches(rimShadow, bankFace), isFalse);
    expect(_touches(rimShadow, laneRoad), isFalse);
    expect(_touches(rimBox, laneBand), isFalse);
    expect(_touches(rimBox, grid), isFalse);
    expect(_touches(rimShadow, grid), isFalse);
    expect(
      BoardScenery.fitsRoute(rimIntruder, projection, stage.pathCells),
      isFalse,
    );
  });

  test('every shared piece is kept on at least one route', () {
    final union = <SceneryPiece>{};
    for (final stage in OrionCampaign.stages) {
      union.addAll(
        BoardScenery.piecesFor(projectionFor(stage.pathCells), stage.pathCells),
      );
    }
    expect(union, hasLength(BoardScenery.pieces.length));
  });

  test('Dead Foundry keeps the tall pine just south of its gate', () {
    final stage = OrionCampaign.stageById('asteroid-foundry');
    final projection = projectionFor(stage.pathCells);
    final matches = BoardScenery.pieces.where(
      (piece) =>
          piece.kind == SceneryKind.pineTall &&
          piece.x == -3.7 &&
          piece.y == 3.7,
    );
    expect(matches, hasLength(1));
    final pine = matches.single;

    expect(BoardScenery.fitsRoute(pine, projection, stage.pathCells), isTrue);
    expect(BoardScenery.piecesFor(projection, stage.pathCells), contains(pine));

    // Moving the same piece 0.1 cell north makes it reach the lane's rim.
    final moved = SceneryPiece(pine.kind, -3.7, 3.6, pine.size);
    expect(BoardScenery.fitsRoute(moved, projection, stage.pathCells), isFalse);

    // The kept pine clears the rim by less than a tenth of a cell.
    final box = BoardScenery.uprightBox(pine, projection);
    final lane = BoardScenery.laneWestRect(projection, stage.pathCells.first);
    final clearance = box.top - lane.bottom;
    expect(clearance, greaterThan(0));
    expect(clearance, lessThan(projection.cellSize * 0.1));
  });
}
