import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/drone_component.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/enemy_logic.dart';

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

  group('DroneComponent launch render offset (HPA-1172 task 4)', () {
    List<Symbol> drawnCalls(TestRecordingCanvas canvas) =>
        canvas.invocations.map((call) => call.invocation.memberName).toList();

    void expectOffsetTranslate(
      TestRecordingCanvas canvas,
      Vector2 offset,
      double k,
    ) {
      final translate = canvas.invocations
          .where((call) => call.invocation.memberName == #translate)
          .single
          .invocation
          .positionalArguments;
      expect(translate[0], closeTo(offset.x * k, 1e-9));
      expect(translate[1], closeTo(offset.y * k, 1e-9));
    }

    test('at elapsed 0 the drone draws from the initial offset', () {
      final drone = DroneComponent(
        ownerTowerId: 1,
        stats: makeDroneStats(),
        startPosition: Vector2.zero(),
        acquireTarget: (_) => null,
        onExpired: (_) {},
        initialRenderOffset: Vector2(10, -30),
        renderOffsetSeconds: 0.12,
      );

      final canvas = TestRecordingCanvas();
      drone.render(canvas);

      expect(drawnCalls(canvas), [#save, #translate, #drawCircle, #restore]);
      expectOffsetTranslate(canvas, Vector2(10, -30), 1);
    });

    test('the offset decays linearly and is exactly zero at and after T', () {
      final offset = Vector2(10, -30);
      final drone = DroneComponent(
        ownerTowerId: 1,
        stats: makeDroneStats(),
        startPosition: Vector2.zero(),
        acquireTarget: (_) => null, // decay without any movement
        onExpired: (_) {},
        initialRenderOffset: offset.clone(),
        renderOffsetSeconds: 0.12,
      );

      final canvas = TestRecordingCanvas();
      drone.update(0.06);
      drone.render(canvas);
      expectOffsetTranslate(canvas, offset, 0.5);

      final spent = TestRecordingCanvas();
      drone.update(0.06); // elapsed == T
      drone.render(spent);
      expect(drawnCalls(spent), [#drawCircle]); // exactly as today

      drone.update(0.5); // well past T
      final later = TestRecordingCanvas();
      drone.render(later);
      expect(drawnCalls(later), [#drawCircle]);
    });

    test('a nonpositive renderOffsetSeconds draws exactly as today', () {
      for (final t in [0.0, -0.01]) {
        final drone = DroneComponent(
          ownerTowerId: 1,
          stats: makeDroneStats(),
          startPosition: Vector2.zero(),
          acquireTarget: (_) => null,
          onExpired: (_) {},
          initialRenderOffset: Vector2(10, -30),
          renderOffsetSeconds: t,
        );

        final canvas = TestRecordingCanvas();
        drone.render(canvas);

        expect(drawnCalls(canvas), [#drawCircle], reason: 'T = $t');
      }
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
