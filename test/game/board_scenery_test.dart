import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_projection.dart';
import 'package:orion/game/rules/board_scenery.dart';

/// Closed-rect intersection, matching the rules: touching counts.
bool _touches(Rect a, Rect b) =>
    a.left <= b.right &&
    b.left <= a.right &&
    a.top <= b.bottom &&
    b.top <= a.bottom;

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

  for (final stage in OrionCampaign.stages) {
    test('${stage.id}: kept pieces clear the grid and the west lane', () {
      final projection = projectionFor(stage.pathCells);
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

      final grid = BoardScenery.gridRect(projection);
      final lane = BoardScenery.laneWestRect(projection, stage.pathCells.first);
      for (final piece in kept) {
        final box = BoardScenery.uprightBox(piece, projection);
        final shadow = BoardScenery.shadowRect(piece, projection);
        final label =
            '${stage.id} ${piece.kind.name} '
            '(${piece.x}, ${piece.y})';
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
