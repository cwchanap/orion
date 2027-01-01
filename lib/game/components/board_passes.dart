import 'dart:ui';

import 'package:flame/components.dart';

import '../rules/board_projection.dart';
import 'board_component.dart';
import 'enemy_component.dart';

/// What a battle component draws on and above the tilted ground.
///
/// Marks are drawn flat, exactly as the simulation sees them; the pass lays
/// them on the lane or on the snow, so a circle becomes an oval.
mixin BoardDrawing on Component {
  void renderLaneMarks(Canvas canvas) {}

  /// Light lying flat on the ground, drawn after the lane and its banks and
  /// before the marks.
  void renderGroundLight(Canvas canvas) {}

  void renderSnowMarks(Canvas canvas) {}

  /// Shots and effects in mid-air, in tilted board coordinates.
  void renderAir(Canvas canvas, BoardProjection projection) {}
}

/// The soft shadow under everyone and everything that stands.
const Color footShadowColor = Color(0x57121C42);

/// Art that stands upright with its feet on the component's position.
mixin StandingArt on PositionComponent {
  /// Back-to-front order: the flat row position, so a lower one is in front.
  double get depth => position.y;

  bool get standsOnSnow => false;

  void renderUpright(Canvas canvas);
}

/// How visible an enemy stays behind the art in front of it.
const double _hiddenEnemyOpacity = 0.26;

/// Draws the battle in its three passes: ground, upright, overlay.
///
/// The camera transform is already on [canvas]. [westEdge] is the flat x of
/// the screen's left edge, which the lane runs out to.
void renderBattle(
  Canvas canvas, {
  required Iterable<Component> components,
  required BoardProjection projection,
  required double westEdge,
}) {
  final drawn = components.whereType<BoardDrawing>().toList();
  final enemies = components.whereType<EnemyComponent>().toList();

  /// Lays everything [draw] paints flat on the ground at [height].
  void onGround(double height, void Function() draw) {
    final ground = projection.groundTransform(height);
    canvas
      ..save()
      ..translate(0, ground.offsetY)
      ..scale(1, ground.scaleY);
    draw();
    canvas.restore();
  }

  void inPlace(Component component, void Function() draw) {
    if (component is! PositionComponent) return draw();
    final corner = component.topLeftPosition;
    canvas
      ..save()
      ..translate(corner.x, corner.y);
    draw();
    canvas.restore();
  }

  void upright<T extends StandingArt>(T component, void Function() draw) {
    final feet = projection.project(
      component.position.toOffset(),
      height: component.standsOnSnow ? projection.snowHeight : 0,
    );
    final local = component.position - component.topLeftPosition;
    canvas
      ..save()
      ..translate(feet.dx - local.x, feet.dy - local.y);
    draw();
    canvas.restore();
  }

  onGround(0, () {
    for (final board in components.whereType<BoardComponent>()) {
      inPlace(
        board,
        () =>
            board.renderTerrain(canvas, westEdge: westEdge - board.position.x),
      );
    }
    for (final component in drawn) {
      inPlace(component, () => component.renderGroundLight(canvas));
    }
    for (final component in drawn) {
      inPlace(component, () => component.renderLaneMarks(canvas));
    }
  });
  onGround(projection.snowHeight, () {
    for (final component in drawn) {
      inPlace(component, () => component.renderSnowMarks(canvas));
    }
  });

  // List.sort is not stable, so equal depths keep their child order.
  final standing = components.whereType<StandingArt>().indexed.toList()
    ..sort((a, b) {
      final byDepth = a.$2.depth.compareTo(b.$2.depth);
      return byDepth != 0 ? byDepth : a.$1.compareTo(b.$1);
    });
  for (final (_, component) in standing) {
    upright(component, () => component.renderUpright(canvas));
  }

  for (final enemy in enemies) {
    upright(
      enemy,
      () => enemy.renderUpright(canvas, opacity: _hiddenEnemyOpacity),
    );
  }
  for (final component in drawn) {
    component.renderAir(canvas, projection);
  }
  for (final enemy in enemies) {
    upright(enemy, () => enemy.renderReadouts(canvas));
  }
}
