import 'dart:ui';

import 'package:orion/game/components/combat_feedback_component.dart';
import 'package:orion/game/rules/board_projection.dart';

/// The tilt over a bare board, for components tested without a game.
final BoardProjection tiltedBoard = BoardProjection(
  cellSize: 45,
  origin: Offset.zero,
  pathCells: const [],
);

/// Where a point [lift] above a flat lane position is drawn.
Offset drawnAt(double x, double y, {double lift = 0}) =>
    tiltedBoard.project(Offset(x, y)) - Offset(0, lift);

/// Everything a cue draws, whichever pass it belongs to.
void renderCue(CombatFeedbackComponent cue, Canvas canvas) {
  cue
    ..renderLaneMarks(canvas)
    ..renderSnowMarks(canvas)
    ..renderAir(canvas, tiltedBoard);
}
