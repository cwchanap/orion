import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/board_projection.dart';

void main() {
  const cell = 48.75;
  const origin = Offset(0, 41.5);

  BoardProjection projectionFor(List<GridPosition> pathCells) =>
      BoardProjection(cellSize: cell, origin: origin, pathCells: pathCells);

  final emberRoad = projectionFor(OrionCampaign.stageOne.pathCells);

  test('rows shrink with the lean, columns do not', () {
    final a = emberRoad.project(const Offset(100, 100));
    final right = emberRoad.project(const Offset(100 + cell, 100));
    final below = emberRoad.project(const Offset(100, 100 + cell));
    expect(right - a, offsetMoreOrLessEquals(const Offset(cell, 0)));
    expect(
      below - a,
      offsetMoreOrLessEquals(const Offset(0, cell * 0.809), epsilon: 0.02),
    );
  });

  test('height lifts a point straight up', () {
    final lane = emberRoad.project(const Offset(100, 100));
    final snow = emberRoad.project(
      const Offset(100, 100),
      height: emberRoad.snowHeight,
    );
    expect(
      snow - lane,
      offsetMoreOrLessEquals(const Offset(0, -0.247 * cell), epsilon: 0.02),
    );
    expect(emberRoad.snowLift, closeTo(0.247 * cell, 0.02));
  });

  test('points convert and convert back at both ground heights', () {
    const flat = Offset(133, 271);
    for (final height in [0.0, emberRoad.snowHeight]) {
      expect(
        emberRoad.unproject(
          emberRoad.project(flat, height: height),
          height: height,
        ),
        offsetMoreOrLessEquals(flat),
      );
    }
  });

  test('the ground transform matches the projected points', () {
    for (final height in [0.0, emberRoad.snowHeight]) {
      final ground = emberRoad.groundTransform(height);
      const flat = Offset(133, 271);
      expect(
        Offset(flat.dx, flat.dy * ground.scaleY + ground.offsetY),
        offsetMoreOrLessEquals(emberRoad.project(flat, height: height)),
      );
    }
  });

  test('the bounds keep the headroom above the top row', () {
    final top = emberRoad.project(origin).dy;
    final bottom = emberRoad
        .project(origin + const Offset(0, BoardLayout.rows * cell))
        .dy;
    expect(emberRoad.bounds.left, origin.dx);
    expect(emberRoad.bounds.width, BoardLayout.columns * cell);
    expect(emberRoad.bounds.top, closeTo(top - 1.45 * cell, 1e-9));
    expect(emberRoad.bounds.bottom, closeTo(bottom, 1e-9));
  });

  test('exposes the shared snow rim width', () {
    expect(emberRoad.rimWidth, closeTo(cell * 0.048, 1e-9));
  });

  for (final stage in OrionCampaign.stages) {
    test('${stage.id}: every cell resolves to itself from its anchor', () {
      final projection = projectionFor(stage.pathCells);
      for (var row = 0; row < BoardLayout.rows; row += 1) {
        for (var column = 0; column < BoardLayout.columns; column += 1) {
          final position = GridPosition(column, row);
          expect(
            projection.cellAt(projection.cellAnchor(position)),
            position,
            reason: '$column,$row',
          );
        }
      }
    });
  }

  test('open cells anchor on the snow and route cells in the lane', () {
    Offset center(GridPosition p) =>
        BoardLayout.cellCenter(p, cellSize: cell, boardOrigin: origin);
    const open = GridPosition(1, 2);
    const lane = GridPosition(1, 1);
    expect(
      emberRoad.cellAnchor(open),
      emberRoad.project(center(open), height: emberRoad.snowHeight),
    );
    expect(emberRoad.cellAnchor(lane), emberRoad.project(center(lane)));
  });

  test('a tap on a bank lands on the raised cell above it', () {
    // Row 1 starts the lane; its bank covers the strip just above the lane.
    final laneTop = emberRoad.project(origin + const Offset(1.5 * cell, cell));
    final onBank = laneTop - Offset(0, emberRoad.snowLift / 2);
    expect(emberRoad.cellAt(onBank), const GridPosition(1, 0));
    expect(
      emberRoad.cellAt(laneTop + const Offset(0, 2)),
      const GridPosition(1, 1),
    );
  });

  test('points off the board resolve to nothing', () {
    final bounds = emberRoad.bounds;
    final lane = emberRoad.cellAnchor(const GridPosition(0, 1));
    for (final point in [
      bounds.topCenter,
      bounds.bottomCenter + const Offset(0, 2),
      Offset(bounds.right + 2, bounds.center.dy),
      // The lane goes on outside the gate, but no cell is there.
      lane - const Offset(cell, 0),
    ]) {
      expect(emberRoad.cellAt(point), isNull, reason: '$point');
    }
  });
}
