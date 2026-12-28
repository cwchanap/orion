import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../models/game_models.dart';
import '../rules/board_projection.dart';
import 'board_passes.dart';
import 'combat_feedback_component.dart';
import 'enemy_component.dart';

typedef DroneTargetProvider = EnemyComponent? Function(Vector2 position);
typedef DroneExpiredCallback = void Function(DroneComponent drone);

class DroneComponent extends CircleComponent with BoardDrawing {
  DroneComponent({
    required this.ownerTowerId,
    required this.stats,
    required Vector2 startPosition,
    required this.acquireTarget,
    required this.onExpired,
    this.onCombatFeedback,
    super.priority,
    Vector2? initialRenderOffset,
    this._renderOffsetSeconds = 0,
  }) : _remaining = stats.droneLifetime,
       _attackRemaining = 0,
       _initialRenderOffset = initialRenderOffset?.clone() ?? Vector2.zero(),
       super(
         radius: 6,
         anchor: Anchor.center,
         position: startPosition.clone(),
         paint: Paint()..color = const Color(0xFFFFD166),
       );

  /// Fixed cruise speed in board units per second (also the speed the game
  /// uses to budget the cosmetic launch-offset decay).
  static const double speed = 180;

  final int ownerTowerId;
  TowerStats stats;
  final DroneTargetProvider acquireTarget;
  final DroneExpiredCallback onExpired;
  final CombatFeedbackCallback? onCombatFeedback;
  double _remaining;
  double _attackRemaining;
  bool _expired = false;

  /// How high above the lane a drone cruises, in cells as they look on screen.
  static const double _cruiseCells = 0.8;

  /// Where the weapon sits from the owner's feet. The drone is drawn from
  /// there at launch and glides to its cruise over [renderOffsetSeconds].
  /// Drawing only: position, acquisition and combat never read it.
  final Vector2 _initialRenderOffset;
  final double _renderOffsetSeconds;
  double _renderElapsed = 0;

  /// The weapon-side offset this drone was launched with (cloned).
  Vector2 get initialRenderOffset => _initialRenderOffset.clone();

  /// The decay budget T the game computed from the launch target (0 = no
  /// offset); acquisition keeps using its own nearest target.
  double get renderOffsetSeconds => _renderOffsetSeconds;

  /// Where the drone is drawn, in tilted board coordinates.
  @visibleForTesting
  Offset drawnPosition(BoardProjection projection) {
    final flat = position.toOffset();
    final cruising =
        projection.project(flat) -
        Offset(0, projection.cellSize * _cruiseCells);
    final glideLeft = _renderOffsetSeconds > 0
        ? math.max(0.0, 1 - _renderElapsed / _renderOffsetSeconds)
        : 0.0;
    if (glideLeft <= 0) return cruising;
    final fromWeapon =
        projection.project(flat, height: projection.snowHeight) +
        _initialRenderOffset.toOffset();
    return Offset.lerp(cruising, fromWeapon, glideLeft)!;
  }

  @override
  void renderAir(Canvas canvas, BoardProjection projection) {
    canvas.drawCircle(drawnPosition(projection), radius, paint);
  }

  /// Replaces only the combat stats; lifetime and attack cooldown continue
  /// from their current values so a live drone is not restarted mid-run.
  void updateStats(TowerStats stats) {
    this.stats = stats;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _renderElapsed += dt; // cosmetic decay runs even on non-moving ticks
    _remaining -= dt;
    _attackRemaining -= dt;

    if (_remaining <= 0) {
      _expire();
      return;
    }

    final target = acquireTarget(position);
    if (target == null || !target.isAlive) {
      return;
    }

    final toTarget = target.position - position;
    final distance = toTarget.length;
    final travel = speed * dt;
    if (distance > 2) {
      position.add(toTarget.normalized()..scale(math.min(travel, distance)));
    }

    final attackDistance = target.position.distanceTo(position);
    if (attackDistance <= 24 && _attackRemaining <= 0) {
      final impact = CombatFeedbackComponent.impact(
        origin: target.position,
        lift: target.midBodyLift,
        color: paint.color,
      );
      target.applyDamage(stats.droneDamage);
      onCombatFeedback?.call(impact);
      _attackRemaining = stats.droneAttackInterval;
    }
  }

  void _expire() {
    if (_expired) {
      return;
    }

    _expired = true;
    onExpired(this);
    removeFromParent();
  }
}
