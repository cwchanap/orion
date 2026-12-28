import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/combat_feedback_component.dart';
import 'package:orion/game/components/drone_component.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/enemy_logic.dart';

import '../support/tilted_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TowerStats makeDroneStats() => const TowerStats(
    type: TowerType.droneBay,
    level: 1,
    cost: 0,
    upgradeCost: 0,
    specializationCost: 0,
    range: 150,
    damage: 0,
    fireInterval: 2.5,
    projectileSpeed: 0,
    splashRadius: 0,
    slowMultiplier: 1,
    slowDuration: 0,
    droneCount: 2,
    droneLifetime: 4,
    droneDamage: 8,
    droneAttackInterval: 0.65,
    maxActiveDrones: 12,
  );

  EnemyComponent makeEnemy({
    int id = 1,
    Offset position = const Offset(100, 100),
    double health = 1000,
  }) {
    final stats = EnemyStats(
      health: health,
      speed: 0,
      baseDamage: 1,
      goldReward: 1,
    );
    return EnemyComponent(
      enemyId: id,
      stats: stats,
      logic: EnemyLogic(
        enemyId: id,
        stats: stats,
        waypoints: [position, position],
      ),
      onKilled: (_) {},
      onReachedBase: (_) {},
    );
  }

  group('DroneComponent drawn flight (ORION-58)', () {
    final cruise = tiltedBoard.cellSize * 0.8;
    const weapon = Offset(10, -30);

    DroneComponent makeDrone({
      double renderOffsetSeconds = 0.12,
      DroneTargetProvider? acquireTarget,
      List<CombatFeedbackComponent>? feedbacks,
    }) => DroneComponent(
      ownerTowerId: 1,
      stats: makeDroneStats(),
      startPosition: Vector2(100, 100),
      acquireTarget: acquireTarget ?? (_) => null,
      onExpired: (_) {},
      onCombatFeedback: feedbacks?.add,
      initialRenderOffset: Vector2(weapon.dx, weapon.dy),
      renderOffsetSeconds: renderOffsetSeconds,
    );

    final atWeapon =
        tiltedBoard.project(
          const Offset(100, 100),
          height: tiltedBoard.snowHeight,
        ) +
        weapon;
    final cruising = drawnAt(100, 100, lift: cruise);

    void expectDrawnAt(DroneComponent drone, Offset expected) {
      final canvas = TestRecordingCanvas();
      drone.renderAir(canvas, tiltedBoard);
      final circle = canvas.invocations.single.invocation;
      expect(circle.memberName, #drawCircle);
      final center = circle.positionalArguments[0] as Offset;
      expect(center.dx, closeTo(expected.dx, 1e-6));
      expect(center.dy, closeTo(expected.dy, 1e-6));
    }

    test('leaves the weapon and glides to one cruise height', () {
      final drone = makeDrone();
      expectDrawnAt(drone, atWeapon);
      drone.update(0.06);
      expectDrawnAt(drone, Offset.lerp(atWeapon, cruising, 0.5)!);
      drone.update(0.06);
      expectDrawnAt(drone, cruising);
      drone.update(0.5);
      expectDrawnAt(drone, cruising);
    });

    test('without a glide it cruises from the start', () {
      for (final seconds in [0.0, -0.01]) {
        expectDrawnAt(makeDrone(renderOffsetSeconds: seconds), cruising);
      }
    });

    test('a hit flashes on the enemy it damaged after a change of target', () {
      final first = makeEnemy(id: 1, position: const Offset(400, 100));
      final second = makeEnemy(id: 2, position: const Offset(110, 100));
      var target = first;
      final feedbacks = <CombatFeedbackComponent>[];
      final drone = makeDrone(
        acquireTarget: (_) => target,
        feedbacks: feedbacks,
      );
      drone.update(0.01);
      expect(feedbacks, isEmpty);

      target = second;
      drone.update(0.01);

      expect(first.health, 1000);
      expect(second.health, 992);
      final flash = feedbacks.single;
      expect(flash.kind, CombatFeedbackKind.impact);
      expect(flash.origin, second.position);
      expect(flash.lift, second.midBodyLift);
    });

    test('movement, attack cadence and lifetime are identical with and without '
        'the offset', () {
      final plainEnemy = makeEnemy(id: 1);
      final plainExpired = <DroneComponent>[];
      final plainPositions = <Vector2>[];
      final plain = DroneComponent(
        ownerTowerId: 1,
        stats: makeDroneStats(),
        startPosition: Vector2(0, 100),
        acquireTarget: (_) => plainEnemy,
        onExpired: plainExpired.add,
      );
      final offsetEnemy = makeEnemy(id: 2);
      final offsetExpired = <DroneComponent>[];
      final offsetPositions = <Vector2>[];
      final offsetted = DroneComponent(
        ownerTowerId: 1,
        stats: makeDroneStats(),
        startPosition: Vector2(0, 100),
        acquireTarget: (_) => offsetEnemy,
        onExpired: offsetExpired.add,
        initialRenderOffset: Vector2(14, -30),
        renderOffsetSeconds: 0.12,
      );

      final plainHealth = <double>[];
      final offsetHealth = <double>[];
      var plainExpiryTick = -1;
      var offsetExpiryTick = -1;

      // Each drone runs to its own expiry: per-tick health catches any
      // attack-cadence difference, and both expiry ticks get recorded.
      for (
        var tick = 0;
        tick < 1000 && (plainExpiryTick < 0 || offsetExpiryTick < 0);
        tick += 1
      ) {
        if (plainExpiryTick < 0) {
          plain.update(0.01);
          plainPositions.add(plain.position.clone());
          plainHealth.add(plainEnemy.health);
          if (plainExpired.isNotEmpty) plainExpiryTick = tick;
        }
        if (offsetExpiryTick < 0) {
          offsetted.update(0.01);
          offsetPositions.add(offsetted.position.clone());
          offsetHealth.add(offsetEnemy.health);
          if (offsetExpired.isNotEmpty) offsetExpiryTick = tick;
        }
      }

      expect(plainExpiryTick, greaterThan(0)); // both really expired
      expect(offsetExpiryTick, plainExpiryTick); // identical lifetime
      expect(offsetHealth, plainHealth); // identical attack cadence
      expect(offsetPositions, hasLength(plainPositions.length));
      expect(
        offsetPositions.map((p) => [p.x, p.y]),
        plainPositions.map((p) => [p.x, p.y]),
      );
      expect(plainExpired.single, same(plain));
      expect(offsetExpired.single, same(offsetted));
      // Sanity: the pair really flew and struck before expiring.
      expect(plainEnemy.health, lessThan(1000));
      expect(plainExpiryTick, greaterThan(100));
    });
  });
}
