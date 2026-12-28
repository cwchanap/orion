import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/components/combat_feedback_component.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/projectile_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/enemy_logic.dart';

import '../support/tilted_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TowerStats makeStats({
    TowerType type = TowerType.rocket,
    double damage = 20,
    double splashRadius = 0,
    int chainCount = 0,
    double chainRange = 0,
    double chainFalloff = 1,
    int pierceCount = 0,
    double pierceWidth = 0,
    int clusterBurstCount = 0,
    double clusterBurstDamageMultiplier = 0,
    double clusterBurstRadius = 0,
  }) {
    return TowerStats(
      type: type,
      level: 3,
      specialization: switch (type) {
        TowerType.ionChain => TowerSpecialization.stormRelay,
        TowerType.railgun => TowerSpecialization.lanceRailgun,
        _ => TowerSpecialization.siegeRocket,
      },
      cost: 0,
      upgradeCost: 0,
      specializationCost: 0,
      range: 200,
      damage: damage,
      fireInterval: 1,
      projectileSpeed: 100,
      splashRadius: splashRadius,
      slowMultiplier: 1,
      slowDuration: 0,
      chainCount: chainCount,
      chainRange: chainRange,
      chainFalloff: chainFalloff,
      pierceCount: pierceCount,
      pierceWidth: pierceWidth,
      clusterBurstCount: clusterBurstCount,
      clusterBurstDamageMultiplier: clusterBurstDamageMultiplier,
      clusterBurstRadius: clusterBurstRadius,
    );
  }

  EnemyComponent makeEnemy({
    required int id,
    required Offset position,
    double health = 100,
    EnemyKilledCallback onKilled = _noopKilled,
  }) {
    final stats = EnemyStats(
      health: health,
      speed: 1,
      baseDamage: 1,
      goldReward: 1,
    );
    final enemy = EnemyComponent(
      enemyId: id,
      stats: stats,
      logic: EnemyLogic(
        enemyId: id,
        stats: stats,
        waypoints: [position, position + const Offset(1000, 0)],
      ),
      onKilled: onKilled,
      onReachedBase: (_) {},
    );
    // ProjectileComponent.update rejects an unmounted target; standalone
    // fixtures have no FlameGame host, so mark them mounted explicitly.
    // ignore: invalid_use_of_internal_member
    enemy.setMounted();
    return enemy;
  }

  group('ProjectileComponent combat feedback', () {
    test(
      'splash resolves damage and emits one cue with resolved positions',
      () {
        final target = makeEnemy(id: 1, position: const Offset(100, 100));
        final near = makeEnemy(id: 2, position: const Offset(120, 100));
        final far = makeEnemy(id: 3, position: const Offset(300, 300));
        final feedbacks = <CombatFeedbackComponent>[];
        final projectile = ProjectileComponent(
          stats: makeStats(splashRadius: 40, damage: 20),
          target: target,
          startPosition: Vector2(0, 100),
          enemiesProvider: () => [target, near, far],
          onCombatFeedback: feedbacks.add,
        );

        projectile.update(2);

        expect(target.health, closeTo(80, 0.001));
        expect(near.health, closeTo(80, 0.001));
        expect(far.health, 100);
        expect(feedbacks, hasLength(2));
        final cue = feedbacks.first;
        expect(cue.kind, CombatFeedbackKind.splash);
        expect(cue.origin, Vector2(100, 100));
        expect(cue.radius, 40);
        expect(cue.positions, [Vector2(100, 100), Vector2(120, 100)]);
        expect(cue.color, projectile.paint.color);
      },
    );

    test('splash with no secondary records only the primary hit', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      final far = makeEnemy(id: 2, position: const Offset(300, 300));
      final feedbacks = <CombatFeedbackComponent>[];
      final projectile = ProjectileComponent(
        stats: makeStats(splashRadius: 40, damage: 20),
        target: target,
        startPosition: Vector2(0, 100),
        enemiesProvider: () => [target, far],
        onCombatFeedback: feedbacks.add,
      );

      projectile.update(2);

      expect(feedbacks.first.positions, [Vector2(100, 100)]);
      expect(far.health, 100);
    });

    test('chain resolves ordered jumps and emits ordered points', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      final second = makeEnemy(id: 2, position: const Offset(130, 100));
      final third = makeEnemy(id: 3, position: const Offset(160, 100));
      final feedbacks = <CombatFeedbackComponent>[];
      final projectile = ProjectileComponent(
        stats: makeStats(
          type: TowerType.ionChain,
          damage: 40,
          chainCount: 3,
          chainRange: 60,
          chainFalloff: 0.5,
        ),
        target: target,
        startPosition: Vector2(0, 100),
        enemiesProvider: () => [target, second, third],
        onCombatFeedback: feedbacks.add,
      );

      projectile.update(2);

      expect(target.health, closeTo(60, 0.001));
      expect(second.health, closeTo(80, 0.001));
      expect(third.health, closeTo(90, 0.001));
      final cue = feedbacks.first;
      expect(cue.kind, CombatFeedbackKind.chain);
      expect(cue.origin, Vector2(100, 100));
      expect(cue.radius, 0);
      expect(cue.positions, [
        Vector2(100, 100),
        Vector2(130, 100),
        Vector2(160, 100),
      ]);
      expect(cue.lifts, [
        for (final enemy in [target, second, third]) enemy.midBodyLift,
      ]);
    });

    test(
      'pierce resolves line targets and emits origin plus ordered points',
      () {
        final target = makeEnemy(id: 1, position: const Offset(100, 100));
        final beyond = makeEnemy(id: 2, position: const Offset(150, 105));
        final offRay = makeEnemy(id: 3, position: const Offset(110, 140));
        final feedbacks = <CombatFeedbackComponent>[];
        final projectile = ProjectileComponent(
          stats: makeStats(
            type: TowerType.railgun,
            damage: 30,
            pierceCount: 2,
            pierceWidth: 12,
          ),
          target: target,
          startPosition: Vector2(0, 100),
          enemiesProvider: () => [target, beyond, offRay],
          onCombatFeedback: feedbacks.add,
        );

        projectile.update(2);

        expect(target.health, closeTo(70, 0.001));
        expect(beyond.health, closeTo(70, 0.001));
        expect(offRay.health, 100);
        final cue = feedbacks.first;
        expect(cue.kind, CombatFeedbackKind.pierce);
        expect(cue.origin, Vector2(0, 100));
        expect(cue.beamTarget, Vector2(100, 100));
        expect(cue.positions, [Vector2(100, 100), Vector2(150, 105)]);
      },
    );

    test('a plain single-target hit only flashes on the body', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      final feedbacks = <CombatFeedbackComponent>[];
      final projectile = ProjectileComponent(
        stats: makeStats(damage: 10),
        target: target,
        startPosition: Vector2(0, 100),
        enemiesProvider: () => [target],
        onCombatFeedback: feedbacks.add,
      );

      projectile.update(2);

      expect(target.health, closeTo(90, 0.001));
      final flash = feedbacks.single;
      expect(flash.kind, CombatFeedbackKind.impact);
      expect(flash.origin, Vector2(100, 100));
      expect(flash.lift, target.midBodyLift);
      expect(flash.color, projectile.paint.color);
    });

    test('cluster bursts survive kills shrinking the live enemy set', () {
      // Mirrors OrionDefenseGame: the provider hands out the live enemy
      // map view and kills remove entries from that map mid-resolution.
      // Enemy 2 survives the splash hit but dies to the burst tick, so the
      // map mutates while the burst loop is still iterating it.
      final enemies = <int, EnemyComponent>{};
      EnemyComponent register(int id, Offset position, double health) {
        final enemy = makeEnemy(
          id: id,
          position: position,
          health: health,
          onKilled: (_) => enemies.remove(id),
        );
        enemies[id] = enemy;
        return enemy;
      }

      final target = register(1, const Offset(100, 100), 100);
      register(2, const Offset(110, 100), 25);
      final projectile = ProjectileComponent(
        stats: makeStats(
          damage: 20,
          splashRadius: 40,
          clusterBurstCount: 2,
          clusterBurstDamageMultiplier: 1,
          clusterBurstRadius: 40,
        ),
        target: target,
        startPosition: Vector2(0, 100),
        enemiesProvider: () => enemies.values,
        onCombatFeedback: (_) {},
      );

      projectile.update(2);

      expect(enemies.keys, [1]);
      expect(enemies[1]!.health, closeTo(40, 0.001));
    });
  });

  group('drawn flight (ORION-58)', () {
    const weapon = Offset(12, -24);

    ProjectileComponent makeShot(
      EnemyComponent target, {
      TowerType type = TowerType.laser,
      Offset weaponOffset = weapon,
      GameSpriteSheet? spriteSheet,
      List<CombatFeedbackComponent>? feedbacks,
    }) => ProjectileComponent(
      stats: makeStats(type: type, damage: 10),
      target: target,
      startPosition: Vector2(0, 100),
      enemiesProvider: () => [target],
      spriteSheet: spriteSheet,
      onCombatFeedback: feedbacks?.add,
      weaponOffset: weaponOffset,
    );

    Offset weaponPoint(Offset offset) =>
        tiltedBoard.project(
          const Offset(0, 100),
          height: tiltedBoard.snowHeight,
        ) +
        offset;

    void expectAt(Offset actual, Offset expected) {
      expect(actual.dx, closeTo(expected.dx, 1e-6));
      expect(actual.dy, closeTo(expected.dy, 1e-6));
    }

    test('starts at the weapon, on either side', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      for (final offset in const [weapon, Offset(-12, -24)]) {
        final shot = makeShot(target, weaponOffset: offset);
        expectAt(shot.drawnPosition(tiltedBoard), weaponPoint(offset));
      }
    });

    test('flies straight at the middle of the body', () {
      final target = makeEnemy(id: 1, position: const Offset(400, 100));
      final shot = makeShot(target);
      final body = drawnAt(400, 100, lift: target.midBodyLift);

      shot.update(1); // 100 of 400 units
      expectAt(
        shot.drawnPosition(tiltedBoard),
        Offset.lerp(weaponPoint(weapon), body, 0.25)!,
      );
      shot.update(2); // 300 of 400
      expectAt(
        shot.drawnPosition(tiltedBoard),
        Offset.lerp(weaponPoint(weapon), body, 0.75)!,
      );
    });

    test('keeps closing in on a target that walks away', () {
      final target = makeEnemy(id: 1, position: const Offset(300, 100));
      final shot = makeShot(target);
      var left = double.infinity;
      for (var step = 0; step < 20; step += 1) {
        shot.update(0.1);
        target.position.x += 5;
        final body = drawnAt(target.position.x, 100, lift: target.midBodyLift);
        final distance = (shot.drawnPosition(tiltedBoard) - body).distance;
        expect(distance, lessThan(left));
        left = distance;
      }
      // 200 of the 400 units to its last position are flown.
      expect(left, closeTo(200, 10));
    });

    test('the drawn shot is centred there, as a circle or a sprite', () async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(
        recorder,
      ).drawRect(const ui.Rect.fromLTWH(0, 0, 64, 48), ui.Paint());
      final picture = recorder.endRecording();
      final image = await picture.toImage(64, 48);
      picture.dispose();
      addTearDown(image.dispose);

      for (final sheet in [null, GameSpriteSheet.fromImage(image)]) {
        final target = makeEnemy(id: 1, position: const Offset(100, 100));
        final shot = makeShot(
          target,
          type: TowerType.rocket,
          spriteSheet: sheet,
        );
        final canvas = TestRecordingCanvas();
        shot.renderAir(canvas, tiltedBoard);

        expect(canvas.invocations.map((c) => c.invocation.memberName), [
          #save,
          #translate,
          if (sheet == null) #drawCircle else #drawImageRect,
          #restore,
        ]);
        final moved = canvas.invocations
            .elementAt(1)
            .invocation
            .positionalArguments;
        expectAt(
          Offset(moved[0] as double, moved[1] as double) +
              Offset(shot.radius, shot.radius),
          weaponPoint(weapon),
        );
      }
    });

    for (final (name, step) in [('normal steps', 0.05), ('one step', 5.0)]) {
      test('a hit flashes on the moving body in $name', () {
        final target = makeEnemy(id: 1, position: const Offset(100, 100));
        final feedbacks = <CombatFeedbackComponent>[];
        final shot = makeShot(target, feedbacks: feedbacks);
        final host = Component()..add(shot);
        for (var i = 0; i < 200 && shot.parent != null; i += 1) {
          target.position.x += 0.5;
          final healthBefore = target.health;
          shot.update(step);
          // The flash comes on the very tick of the damage.
          expect(feedbacks.isNotEmpty, target.health < healthBefore);
        }
        expect(host.children, isEmpty);
        expect(feedbacks.single.origin, target.position);
        expect(feedbacks.single.lift, target.midBodyLift);
      });
    }

    test('there is no flash when the target is already gone', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      final feedbacks = <CombatFeedbackComponent>[];
      final shot = makeShot(target, feedbacks: feedbacks);
      target.applyDamage(1000);

      shot.update(5);

      expect(feedbacks, isEmpty);
    });

    test('an offset projectile is physically identical to a plain one', () {
      (
        EnemyComponent,
        EnemyComponent,
        ProjectileComponent,
        List<CombatFeedbackComponent>,
      )
      build({Offset weaponOffset = Offset.zero}) {
        final target = makeEnemy(id: 1, position: const Offset(100, 100));
        final near = makeEnemy(id: 2, position: const Offset(120, 100));
        final feedbacks = <CombatFeedbackComponent>[];
        final projectile = ProjectileComponent(
          stats: makeStats(splashRadius: 40, damage: 20),
          target: target,
          startPosition: Vector2(0, 100),
          enemiesProvider: () => [target, near],
          onCombatFeedback: feedbacks.add,
          weaponOffset: weaponOffset,
        );
        // Link to a bare host so the hit branch's removeFromParent()
        // actually detaches: a parentless component cannot show removal.
        final host = Component();
        host.add(projectile);
        return (target, near, projectile, feedbacks);
      }

      final (plainTarget, plainNear, plain, plainFeedbacks) = build();
      final (offsetTarget, offsetNear, offsetted, offsetFeedbacks) = build(
        weaponOffset: const Offset(14, -28),
      );
      final plainPositions = <Vector2>[];
      final offsetPositions = <Vector2>[];
      var plainHitTick = -1;
      var offsetHitTick = -1;
      var plainRemovalTick = -1;
      var offsetRemovalTick = -1;

      for (var tick = 0; tick < 200; tick += 1) {
        // A removed projectile has left the tree in the real game and is
        // never stepped again — a detached one cannot hit or move. Only
        // the FIRST detachment tick is recorded, never overwritten.
        if (plain.parent != null) {
          plain.update(0.01);
          plainPositions.add(plain.position.clone());
          if (plainTarget.health < 100) plainHitTick = tick;
        }
        if (plainRemovalTick < 0 && plain.parent == null) {
          plainRemovalTick = tick;
        }
        if (offsetted.parent != null) {
          offsetted.update(0.01);
          offsetPositions.add(offsetted.position.clone());
          if (offsetTarget.health < 100) offsetHitTick = tick;
        }
        if (offsetRemovalTick < 0 && offsetted.parent == null) {
          offsetRemovalTick = tick;
        }
        if (plainRemovalTick >= 0 && offsetRemovalTick >= 0) break;
      }

      // Lifetime first: the hit branch is also the self-removal branch, so
      // the FIRST detachment tick must match and equal the hit tick — an
      // identical removal tick IS an identical lifetime. A standalone
      // fixture cannot pump a real tree, so the parent link is the removal
      // signal; the game itself never steps a removed projectile again,
      // and neither does this loop.
      expect(offsetRemovalTick, plainRemovalTick);
      expect(offsetRemovalTick, offsetHitTick);

      expect(
        offsetPositions.map((p) => [p.x, p.y]),
        plainPositions.map((p) => [p.x, p.y]),
      );
      expect(offsetHitTick, plainHitTick);
      expect(offsetTarget.health, plainTarget.health);
      expect(offsetNear.health, plainNear.health);
      expect(offsetFeedbacks.first.origin, plainFeedbacks.first.origin);
      expect(offsetFeedbacks.first.positions, plainFeedbacks.first.positions);

      // Sanity: the pair really flew and struck at the same tick.
      expect(plainPositions, hasLength(greaterThan(10)));
      expect(offsetHitTick, greaterThan(10));
    });
  });
}

void _noopKilled(EnemyComponent enemy) {}
