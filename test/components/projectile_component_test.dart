import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/components/combat_feedback_component.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/projectile_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/enemy_logic.dart';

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
        expect(feedbacks, hasLength(1));
        final cue = feedbacks.single;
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

      expect(feedbacks.single.positions, [Vector2(100, 100)]);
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
      final cue = feedbacks.single;
      expect(cue.kind, CombatFeedbackKind.chain);
      expect(cue.origin, Vector2(100, 100));
      expect(cue.radius, 0);
      expect(cue.positions, [
        Vector2(100, 100),
        Vector2(130, 100),
        Vector2(160, 100),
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
        final cue = feedbacks.single;
        expect(cue.kind, CombatFeedbackKind.pierce);
        expect(cue.origin, Vector2(0, 100));
        expect(cue.beamTarget, Vector2(100, 100));
        expect(cue.positions, [Vector2(100, 100), Vector2(150, 105)]);
      },
    );

    test('no feedback is emitted for plain single-target hits', () {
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
      expect(feedbacks, isEmpty);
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

  group('launch render offset (HPA-1172 task 4)', () {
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

    Future<ui.Image> testImage(int width, int height) async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        ui.Paint(),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      picture.dispose();
      return image;
    }

    test('at elapsed 0 the fallback circle draws from the initial offset '
        '(weapon side right)', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      final projectile = ProjectileComponent(
        stats: makeStats(type: TowerType.laser),
        target: target,
        startPosition: Vector2(0, 100),
        enemiesProvider: () => [target],
        initialRenderOffset: Vector2(12, -24),
        renderOffsetSeconds: 0.12,
      );

      final canvas = TestRecordingCanvas();
      projectile.render(canvas);

      expect(drawnCalls(canvas), [#save, #translate, #drawCircle, #restore]);
      expectOffsetTranslate(canvas, Vector2(12, -24), 1);
    });

    test('at elapsed 0 the fallback circle draws from the initial offset '
        '(weapon side left)', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      final projectile = ProjectileComponent(
        stats: makeStats(type: TowerType.laser),
        target: target,
        startPosition: Vector2(0, 100),
        enemiesProvider: () => [target],
        initialRenderOffset: Vector2(-12, -24),
        renderOffsetSeconds: 0.12,
      );

      final canvas = TestRecordingCanvas();
      projectile.render(canvas);

      expect(drawnCalls(canvas), [#save, #translate, #drawCircle, #restore]);
      expectOffsetTranslate(canvas, Vector2(-12, -24), 1);
    });

    test(
      'at elapsed 0 the sprite path draws from the initial offset too',
      () async {
        final image = await testImage(64, 48);
        addTearDown(image.dispose);
        final sheet = GameSpriteSheet.fromImage(image);
        // Both weapon sides: a direction-specific rendering regression on
        // the sprite path must fail.
        for (final offset in [Vector2(14, -28), Vector2(-14, -28)]) {
          final target = makeEnemy(id: 1, position: const Offset(100, 100));
          final projectile = ProjectileComponent(
            stats: makeStats(type: TowerType.rocket),
            target: target,
            startPosition: Vector2(0, 100),
            enemiesProvider: () => [target],
            spriteSheet: sheet,
            initialRenderOffset: offset.clone(),
            renderOffsetSeconds: 0.12,
          );

          final canvas = TestRecordingCanvas();
          projectile.render(canvas);

          expect(drawnCalls(canvas), [
            #save,
            #translate,
            #drawImageRect,
            #restore,
          ], reason: 'offset $offset');
          expectOffsetTranslate(canvas, offset, 1);
        }
      },
    );

    test('the offset decays linearly and is exactly zero at and after T', () {
      final target = makeEnemy(id: 1, position: const Offset(1000, 100));
      final offset = Vector2(12, -24);
      final projectile = ProjectileComponent(
        stats: makeStats(),
        target: target,
        startPosition: Vector2(0, 100),
        enemiesProvider: () => [target],
        initialRenderOffset: offset.clone(),
        renderOffsetSeconds: 0.12,
      );

      final canvas = TestRecordingCanvas();
      projectile.update(0.06); // half the budget, far from any hit
      projectile.render(canvas);
      expectOffsetTranslate(canvas, offset, 0.5);

      final spent = TestRecordingCanvas();
      projectile.update(0.06); // elapsed == T
      projectile.render(spent);
      expect(drawnCalls(spent), [#drawCircle]); // exactly as today

      final later = TestRecordingCanvas();
      projectile.update(0.5); // well past T
      projectile.render(later);
      expect(drawnCalls(later), [#drawCircle]);
    });

    test('a nonpositive renderOffsetSeconds draws exactly as today', () {
      final target = makeEnemy(id: 1, position: const Offset(100, 100));
      for (final t in [0.0, -0.01]) {
        final projectile = ProjectileComponent(
          stats: makeStats(),
          target: target,
          startPosition: Vector2(0, 100),
          enemiesProvider: () => [target],
          initialRenderOffset: Vector2(12, -24),
          renderOffsetSeconds: t,
        );

        final canvas = TestRecordingCanvas();
        projectile.render(canvas);

        expect(drawnCalls(canvas), [#drawCircle], reason: 'T = $t');
      }
    });

    test('an offset projectile is physically identical to a plain one', () {
      (
        EnemyComponent,
        EnemyComponent,
        ProjectileComponent,
        List<CombatFeedbackComponent>,
      )
      build({Vector2? initialRenderOffset, double renderOffsetSeconds = 0}) {
        final target = makeEnemy(id: 1, position: const Offset(100, 100));
        final near = makeEnemy(id: 2, position: const Offset(120, 100));
        final feedbacks = <CombatFeedbackComponent>[];
        final projectile = ProjectileComponent(
          stats: makeStats(splashRadius: 40, damage: 20),
          target: target,
          startPosition: Vector2(0, 100),
          enemiesProvider: () => [target, near],
          onCombatFeedback: feedbacks.add,
          initialRenderOffset: initialRenderOffset,
          renderOffsetSeconds: renderOffsetSeconds,
        );
        // Link to a bare host so the hit branch's removeFromParent()
        // actually detaches: a parentless component cannot show removal.
        final host = Component();
        host.add(projectile);
        return (target, near, projectile, feedbacks);
      }

      final (plainTarget, plainNear, plain, plainFeedbacks) = build();
      final (offsetTarget, offsetNear, offsetted, offsetFeedbacks) = build(
        initialRenderOffset: Vector2(14, -28),
        renderOffsetSeconds: 0.12,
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
      expect(offsetFeedbacks.single.origin, plainFeedbacks.single.origin);
      expect(offsetFeedbacks.single.positions, plainFeedbacks.single.positions);

      // Sanity: the pair really flew and struck at the same tick.
      expect(plainPositions, hasLength(greaterThan(10)));
      expect(offsetHitTick, greaterThan(10));
    });
  });
}

void _noopKilled(EnemyComponent enemy) {}
