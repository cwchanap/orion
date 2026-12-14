import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../models/game_models.dart';
import 'enemy_component.dart';

typedef DroneTargetProvider = EnemyComponent? Function(Vector2 position);
typedef DroneExpiredCallback = void Function(DroneComponent drone);

class DroneComponent extends CircleComponent {
  DroneComponent({
    required this.ownerTowerId,
    required this.stats,
    required Vector2 startPosition,
    required this.acquireTarget,
    required this.onExpired,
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
  double _remaining;
  double _attackRemaining;
  bool _expired = false;

  /// Render-only weapon-side offset drawn at launch, gliding linearly back
  /// onto the simulation position over [renderOffsetSeconds] (HPA-1172
  /// task 4). Never touches position, acquisition or any combat behavior.
  final Vector2 _initialRenderOffset;
  final double _renderOffsetSeconds;
  double _renderElapsed = 0;

  /// The weapon-side offset this drone was launched with (cloned).
  Vector2 get initialRenderOffset => _initialRenderOffset.clone();

  /// The decay budget T the game computed from the launch target (0 = no
  /// offset); acquisition keeps using its own nearest target.
  double get renderOffsetSeconds => _renderOffsetSeconds;

  @override
  void render(Canvas canvas) {
    final k = _renderOffsetSeconds > 0
        ? math.max(0.0, 1 - _renderElapsed / _renderOffsetSeconds)
        : 0.0;
    if (k <= 0) {
      super.render(canvas);
      return;
    }
    canvas.save();
    canvas.translate(_initialRenderOffset.x * k, _initialRenderOffset.y * k);
    super.render(canvas);
    canvas.restore();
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
      target.applyDamage(stats.droneDamage);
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
