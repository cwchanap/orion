import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_boss_sheet.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/assets/game_tower_variety_sheet.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/enemy_overlay.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/enemy_logic.dart';
import 'package:orion/game/rules/enemy_overlay_state.dart';
import 'package:orion/game/rules/stage_modifier_rules.dart';

import '../support/real_fonts.dart';

void main() {
  group('EnemyComponent', () {
    test(
      'component overlay state reflects runtime health shield and effects',
      () {
        final enemy = EnemyComponent(
          enemyId: 1,
          stats: const EnemyStats(
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
            shieldHealth: 40,
            traits: {EnemyTrait.shielded, EnemyTrait.regen},
            regenPerSecond: 10,
          ),
          logic: EnemyLogic(
            enemyId: 1,
            stats: const EnemyStats(
              health: 100,
              speed: 10,
              baseDamage: 1,
              goldReward: 1,
              shieldHealth: 40,
              traits: {EnemyTrait.shielded, EnemyTrait.regen},
              regenPerSecond: 10,
            ),
            waypoints: const [Offset(0, 0), Offset(1000, 0)],
          ),
          onKilled: (_) {},
          onReachedBase: (_) {},
        );

        enemy.applyDamage(30);
        enemy.applySlow(multiplier: 0.5, duration: 2);
        enemy.applyCorrosion(damagePerSecond: 5, duration: 2, armorShred: 0.1);

        final state = enemy.overlayState;

        expect(state.shouldRender, isTrue);
        expect(state.isSlowed, isTrue);
        expect(state.isCorroded, isTrue);
        expect(state.healthRatio, 1);
        expect(state.shieldRatio, 0.25);
        expect(state.showHealthBar, isTrue);
        expect(state.showShieldBar, isTrue);
        expect(state.badges, [
          EnemyOverlayBadge.corroded,
          EnemyOverlayBadge.slowed,
        ]);

        // overlayState is built through EnemyOverlayState.fromData, so the
        // flag + ring assertions below lock the whole production chain:
        // applySlow/applyCorrosion -> data -> fromData -> layout radii.
        final layout = EnemyOverlayLayout.compute(state, enemy.radius);
        expect(layout.slowedRingRadius, greaterThan(0));
        expect(layout.corrodedRingRadius, greaterThan(0));
        expect(layout.corrodedRingRadius, greaterThan(1.2 * enemy.radius));
        expect(layout.slowedRingRadius, greaterThan(1.2 * enemy.radius));
      },
    );

    test('component overlay shield bar uses the scaled maxShield', () {
      const stats = EnemyStats(
        health: 100,
        speed: 10,
        baseDamage: 1,
        goldReward: 1,
        shieldHealth: 40,
        traits: {EnemyTrait.shielded},
      );
      final enemy = EnemyComponent(
        enemyId: 1,
        stats: stats,
        logic: EnemyLogic(
          enemyId: 1,
          stats: stats,
          modifierProfile: const EnemyModifierProfile(healthMultiplier: 2),
          waypoints: const [Offset(0, 0), Offset(1000, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );

      expect(enemy.maxShield, 80);
      enemy.applyDamage(60);
      expect(enemy.shield, 20);
      expect(enemy.overlayState.shieldRatio, 0.25);
    });

    test('component inspection expands the overlay state', () {
      const stats = EnemyStats(
        health: 100,
        speed: 10,
        baseDamage: 1,
        goldReward: 1,
      );
      final enemy = EnemyComponent(
        enemyId: 1,
        stats: stats,
        logic: EnemyLogic(
          enemyId: 1,
          stats: stats,
          waypoints: const [Offset(0, 0), Offset(1000, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );

      expect(enemy.isInspected, isFalse);
      expect(enemy.overlayState.shouldRender, isFalse);

      enemy.setInspected(true);

      expect(enemy.isInspected, isTrue);
      expect(enemy.overlayState.shouldRender, isTrue);
      expect(enemy.overlayState.isExpanded, isTrue);
      expect(enemy.overlayState.showHealthBar, isTrue);
    });

    test('targetCandidate exposes runtime health shield and trait flags', () {
      final enemy = EnemyComponent(
        enemyId: 1,
        stats: const EnemyStats(
          health: 100,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
          shieldHealth: 40,
          traits: {EnemyTrait.shielded, EnemyTrait.armored},
        ),
        logic: EnemyLogic(
          enemyId: 1,
          stats: const EnemyStats(
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
            shieldHealth: 40,
            traits: {EnemyTrait.shielded, EnemyTrait.armored},
          ),
          waypoints: const [Offset(0, 0), Offset(1000, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );

      enemy.applyDamage(30);

      final candidate = enemy.targetCandidate;
      expect(candidate.id, 1);
      expect(candidate.isAlive, isTrue);
      expect(candidate.currentHealth, enemy.health);
      expect(candidate.currentShield, enemy.shield);
      expect(candidate.isShielded, isTrue);
      expect(candidate.isArmored, isTrue);
      expect(candidate.effectiveHealth, enemy.health + enemy.shield);
    });

    test('targetCandidate reports no traits for plain enemies', () {
      final enemy = EnemyComponent(
        enemyId: 2,
        stats: const EnemyStats(
          health: 100,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
        ),
        logic: EnemyLogic(
          enemyId: 2,
          stats: const EnemyStats(
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
          ),
          waypoints: const [Offset(0, 0), Offset(1000, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );

      final candidate = enemy.targetCandidate;
      expect(candidate.currentHealth, 100);
      expect(candidate.currentShield, 0);
      expect(candidate.isShielded, isFalse);
      expect(candidate.isArmored, isFalse);
    });

    test('overlay state is cached until a mutation marks it dirty', () {
      final enemy = EnemyComponent(
        enemyId: 1,
        stats: const EnemyStats(
          health: 100,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
        ),
        logic: EnemyLogic(
          enemyId: 1,
          stats: const EnemyStats(
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
          ),
          waypoints: const [Offset(0, 0), Offset(1000, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );

      enemy.applyDamage(20);
      final first = enemy.overlayState;
      expect(identical(enemy.overlayState, first), isTrue);

      enemy.applyDamage(10);
      final afterMutation = enemy.overlayState;
      expect(identical(afterMutation, first), isFalse);
      expect(afterMutation.healthRatio, closeTo(0.7, 0.001));
      expect(identical(enemy.overlayState, afterMutation), isTrue);
    });

    test('initialCompletedDistance seeds pathProgress', () {
      final boss = EnemyComponent(
        enemyId: 1,
        stats: const EnemyStats(
          health: 10,
          speed: 0,
          baseDamage: 1,
          goldReward: 1,
        ),
        logic: EnemyLogic(
          enemyId: 1,
          stats: const EnemyStats(
            health: 10,
            speed: 0,
            baseDamage: 1,
            goldReward: 1,
          ),
          waypoints: const [Offset(0, 0), Offset(100, 0)],
          initialCompletedDistance: 50,
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );
      expect(boss.pathProgress, closeTo(50, 0.001));
    });

    test(
      'applyDamage lethal fires onKilled exactly once via the new guard',
      () {
        var killed = 0;
        const stats = EnemyStats(
          health: 10,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
        );
        final logic = EnemyLogic(
          enemyId: 1,
          stats: stats,
          waypoints: const [Offset(0, 0), Offset(1000, 0)],
        );
        final enemy = EnemyComponent(
          enemyId: 1,
          stats: stats,
          logic: logic,
          onKilled: (_) => killed += 1,
          onReachedBase: (_) {},
        );
        enemy.applyDamage(10);
        expect(killed, 1);
        expect(logic.isResolved, isTrue);
        // A second lethal hit must not re-fire (guard holds even with logic
        // already resolved).
        enemy.applyDamage(10);
        expect(killed, 1);
      },
    );

    test(
      'resolveKilled then resolveReachedBase dispatches only the first callback',
      () {
        // This directly exercises the _resolutionDispatched guard in _resolve:
        // a competing kill and reach-base dispatch must fire only the first.
        // Unlike applyDamage-then-applyDamage (which returns at !isAlive
        // before reaching _resolve), both resolveKilled() and
        // resolveReachedBase() go straight to _resolve, so removing the guard
        // makes this test fail with reachedBase == 1.
        var killed = 0;
        var reachedBase = 0;
        const stats = EnemyStats(
          health: 10,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
        );
        final enemy = EnemyComponent(
          enemyId: 1,
          stats: stats,
          logic: EnemyLogic(
            enemyId: 1,
            stats: stats,
            waypoints: const [Offset(0, 0), Offset(1000, 0)],
          ),
          onKilled: (_) => killed += 1,
          onReachedBase: (_) => reachedBase += 1,
        );
        enemy.resolveKilled();
        expect(killed, 1);
        expect(reachedBase, 0);
        enemy.resolveReachedBase();
        expect(killed, 1);
        expect(reachedBase, 0);
      },
    );

    test(
      'resolveReachedBase then resolveKilled dispatches only the first callback',
      () {
        // Symmetric ordering: reach-base wins, the later kill dispatch is
        // suppressed by _resolutionDispatched.
        var killed = 0;
        var reachedBase = 0;
        const stats = EnemyStats(
          health: 10,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
        );
        final enemy = EnemyComponent(
          enemyId: 1,
          stats: stats,
          logic: EnemyLogic(
            enemyId: 1,
            stats: stats,
            waypoints: const [Offset(0, 0), Offset(1000, 0)],
          ),
          onKilled: (_) => killed += 1,
          onReachedBase: (_) => reachedBase += 1,
        );
        enemy.resolveReachedBase();
        expect(reachedBase, 1);
        expect(killed, 0);
        enemy.resolveKilled();
        expect(reachedBase, 1);
        expect(killed, 0);
      },
    );

    test('syncRender derives position from logic.position', () {
      final enemy = EnemyComponent(
        enemyId: 1,
        stats: const EnemyStats(
          health: 100,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
        ),
        logic: EnemyLogic(
          enemyId: 1,
          stats: const EnemyStats(
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
          ),
          waypoints: const [Offset(0, 0), Offset(100, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );

      enemy.logic.tick(1); // moves 10 units along x
      expect(enemy.position.x, 0); // not yet synced
      enemy.syncRender();
      expect(enemy.position.x, closeTo(10, 0.001));
      expect(enemy.position.y, 0);
    });

    group('EnemyOverlayState', () {
      test('overlay data defensively copies traits', () {
        final traits = {EnemyTrait.armored};
        final data = EnemyOverlayData(
          isResolved: false,
          health: 100,
          maxHealth: 100,
          shield: 0,
          maxShield: 0,
          traits: traits,
          isSlowed: false,
          isCorroded: false,
        );

        traits.add(EnemyTrait.regen);

        expect(data.traits, {EnemyTrait.armored});
        expect(
          () => data.traits.add(EnemyTrait.shielded),
          throwsUnsupportedError,
        );
      });

      test('copyWith preserves fields not explicitly provided', () {
        final original = EnemyOverlayData(
          isResolved: false,
          isInspected: true,
          health: 50,
          maxHealth: 100,
          shield: 10,
          maxShield: 40,
          traits: {EnemyTrait.armored},
          isSlowed: true,
          isCorroded: false,
        );

        final copy = original.copyWith(health: 75);

        expect(copy.isInspected, isTrue);
        expect(copy.isResolved, isFalse);
        expect(copy.health, 75);
        expect(copy.maxHealth, 100);
        expect(copy.shield, 10);
        expect(copy.maxShield, 40);
        expect(copy.traits, {EnemyTrait.armored});
        expect(copy.isSlowed, isTrue);
        expect(copy.isCorroded, isFalse);
      });

      test('overlay state defensively copies badges', () {
        final badges = [EnemyOverlayBadge.armored];
        final state = EnemyOverlayState(
          shouldRender: true,
          isSlowed: false,
          isCorroded: false,
          isExpanded: true,
          healthRatio: 1,
          shieldRatio: 0,
          showHealthBar: true,
          showShieldBar: false,
          badges: badges,
        );

        badges.add(EnemyOverlayBadge.regen);

        expect(state.badges, [EnemyOverlayBadge.armored]);
        expect(
          () => state.badges.add(EnemyOverlayBadge.shielded),
          throwsUnsupportedError,
        );
      });

      test('full-health traitless enemies do not render normal overlays', () {
        final state = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: false,
            health: 100,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: {},
            isSlowed: false,
            isCorroded: false,
          ),
        );

        expect(state.shouldRender, isFalse);
        expect(state.showHealthBar, isFalse);
        expect(state.showShieldBar, isFalse);
        expect(state.badges, isEmpty);
      });

      test('damaged enemies expose clamped health ratio', () {
        final damaged = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: false,
            health: 25,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: {},
            isSlowed: false,
            isCorroded: false,
          ),
        );
        final overhealed = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: false,
            health: 125,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: {},
            isSlowed: false,
            isCorroded: false,
          ),
        );

        expect(damaged.shouldRender, isTrue);
        expect(damaged.healthRatio, 0.25);
        expect(damaged.showHealthBar, isTrue);
        expect(overhealed.healthRatio, 1);
      });

      test('shielded enemies expose shield state separately from health', () {
        final state = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: false,
            health: 100,
            maxHealth: 100,
            shield: 10,
            maxShield: 40,
            traits: {EnemyTrait.shielded},
            isSlowed: false,
            isCorroded: false,
          ),
        );

        expect(state.shouldRender, isTrue);
        expect(state.healthRatio, 1);
        expect(state.shieldRatio, 0.25);
        expect(state.showHealthBar, isTrue);
        expect(state.showShieldBar, isTrue);
        expect(state.badges, [EnemyOverlayBadge.shielded]);
      });

      test('resolved enemies suppress overlays even when inspected', () {
        final state = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: true,
            isInspected: true,
            health: 25,
            maxHealth: 100,
            shield: 10,
            maxShield: 40,
            traits: {EnemyTrait.armored, EnemyTrait.regen},
            isSlowed: true,
            isCorroded: true,
          ),
        );

        expect(state.shouldRender, isFalse);
        expect(state.isExpanded, isFalse);
        expect(state.showHealthBar, isFalse);
        expect(state.showShieldBar, isFalse);
        expect(state.badges, isEmpty);
      });

      test('inspected enemies expand even when not otherwise notable', () {
        final state = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: true,
            health: 100,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: {},
            isSlowed: false,
            isCorroded: false,
          ),
        );

        expect(state.shouldRender, isTrue);
        expect(state.isExpanded, isTrue);
        expect(state.showHealthBar, isTrue);
        expect(state.showShieldBar, isFalse);
      });

      test('badges are ordered and capped by overlay mode', () {
        final data = EnemyOverlayData(
          isResolved: false,
          health: 50,
          maxHealth: 100,
          shield: 10,
          maxShield: 40,
          traits: {
            EnemyTrait.shielded,
            EnemyTrait.armored,
            EnemyTrait.regen,
            EnemyTrait.heavy,
            EnemyTrait.swarm,
          },
          isSlowed: true,
          isCorroded: true,
        );

        final normal = EnemyOverlayState.fromData(
          data.copyWith(isInspected: false),
        );
        final expanded = EnemyOverlayState.fromData(
          data.copyWith(isInspected: true),
        );

        expect(normal.badges, [
          EnemyOverlayBadge.corroded,
          EnemyOverlayBadge.slowed,
        ]);
        expect(expanded.badges, [
          EnemyOverlayBadge.corroded,
          EnemyOverlayBadge.slowed,
          EnemyOverlayBadge.shielded,
          EnemyOverlayBadge.armored,
        ]);
      });

      test('corroded regen enemies keep both badges in priority order', () {
        final state = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: true,
            health: 80,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: {EnemyTrait.regen},
            isSlowed: false,
            isCorroded: true,
          ),
        );

        expect(state.badges, [
          EnemyOverlayBadge.corroded,
          EnemyOverlayBadge.regen,
        ]);
      });

      test('swarm-only enemies are not automatically notable', () {
        final normal = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: false,
            health: 100,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: {EnemyTrait.swarm},
            isSlowed: false,
            isCorroded: false,
          ),
        );
        final inspected = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: true,
            health: 100,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: {EnemyTrait.swarm},
            isSlowed: false,
            isCorroded: false,
          ),
        );

        expect(normal.shouldRender, isFalse);
        expect(normal.badges, isEmpty);
        expect(inspected.shouldRender, isTrue);
        expect(inspected.badges, [EnemyOverlayBadge.swarm]);
      });

      test('boss overlay always shows health bar at full health', () {
        final state = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isInspected: false,
            health: 100,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: const {},
            isSlowed: false,
            isCorroded: false,
            isBoss: true,
          ),
        );
        expect(state.shouldRender, isTrue);
        expect(state.showHealthBar, isTrue);
      });

      test(
        'non-boss overlay renders nothing at full health with no traits',
        () {
          final state = EnemyOverlayState.fromData(
            EnemyOverlayData(
              isResolved: false,
              isInspected: false,
              health: 100,
              maxHealth: 100,
              shield: 0,
              maxShield: 0,
              traits: const {},
              isSlowed: false,
              isCorroded: false,
            ),
          );
          expect(state.shouldRender, isFalse);
        },
      );
    });

    group('EnemyOverlayRenderer', () {
      test('overlay layout height scales linearly with enemy radius', () {
        final state = EnemyOverlayState(
          shouldRender: true,
          isSlowed: false,
          isCorroded: false,
          isExpanded: false,
          healthRatio: 0.5,
          shieldRatio: 0.25,
          showHealthBar: true,
          showShieldBar: true,
          badges: [EnemyOverlayBadge.corroded, EnemyOverlayBadge.slowed],
        );

        final small = EnemyOverlayLayout.compute(state, 10);
        final large = EnemyOverlayLayout.compute(state, 20);

        expect(small.height, greaterThan(0));
        expect(large.height, greaterThan(small.height));
        expect(large.height / small.height, closeTo(2, 0.001));
      });

      test('overlay layout reports zero height when not rendering', () {
        final state = EnemyOverlayState(
          shouldRender: false,
          isSlowed: false,
          isCorroded: false,
          isExpanded: false,
          healthRatio: 0.5,
          shieldRatio: 0.25,
          showHealthBar: true,
          showShieldBar: true,
          badges: [EnemyOverlayBadge.corroded],
        );

        final layout = EnemyOverlayLayout.compute(state, 20);

        expect(layout.height, 0);
        expect(layout.badgesY, isNull);
        expect(layout.healthBarY, isNull);
        expect(layout.shieldBarY, isNull);
      });

      test('layout derives status ring geometry from status flags', () {
        EnemyOverlayState stateWith({
          bool isSlowed = false,
          bool isCorroded = false,
          List<EnemyOverlayBadge> badges = const [],
        }) => EnemyOverlayState(
          shouldRender: true,
          isExpanded: false,
          isSlowed: isSlowed,
          isCorroded: isCorroded,
          healthRatio: 0.5,
          shieldRatio: 0,
          showHealthBar: true,
          showShieldBar: false,
          badges: badges,
        );

        final slowed = EnemyOverlayLayout.compute(
          stateWith(isSlowed: true, badges: [EnemyOverlayBadge.slowed]),
          20,
        );
        expect(slowed.slowedRingRadius, greaterThan(0));
        expect(slowed.corrodedRingRadius, 0);

        final corroded = EnemyOverlayLayout.compute(
          stateWith(isCorroded: true, badges: [EnemyOverlayBadge.corroded]),
          20,
        );
        expect(corroded.corrodedRingRadius, greaterThan(0));
        expect(corroded.slowedRingRadius, 0);

        final both = EnemyOverlayLayout.compute(
          stateWith(
            isSlowed: true,
            isCorroded: true,
            badges: [EnemyOverlayBadge.corroded, EnemyOverlayBadge.slowed],
          ),
          20,
        );
        expect(both.slowedRingRadius, greaterThan(0));
        expect(both.corrodedRingRadius, greaterThan(0));
        expect(
          both.slowedRingRadius,
          isNot(both.corrodedRingRadius),
          reason: 'coexisting rings must not coincide',
        );

        // Rings come from the status flags, not the badge list: a truncated
        // or empty badge row must never hide a live status ring.
        final noBadges = EnemyOverlayLayout.compute(
          stateWith(isSlowed: true, isCorroded: true),
          20,
        );
        expect(noBadges.slowedRingRadius, greaterThan(0));
        expect(noBadges.corrodedRingRadius, greaterThan(0));

        final none = EnemyOverlayLayout.compute(stateWith(), 20);
        expect(none.slowedRingRadius, 0);
        expect(none.corrodedRingRadius, 0);
      });

      test('status rings clear the sprite half-extent', () {
        // EnemyComponent draws the sprite at 2.4 x radius, so a ring must sit
        // beyond 1.2 x radius to read as around the enemy, not painted on it.
        final state = EnemyOverlayState(
          shouldRender: true,
          isExpanded: false,
          isSlowed: true,
          isCorroded: true,
          healthRatio: 0.5,
          shieldRatio: 0,
          showHealthBar: true,
          showShieldBar: false,
          badges: const [],
        );
        final layout = EnemyOverlayLayout.compute(state, 20);
        expect(layout.corrodedRingRadius, greaterThan(1.2 * 20));
        expect(layout.slowedRingRadius, greaterThan(layout.corrodedRingRadius));
      });

      test('status rings clear the board.js-scaled sprite half-extent', () {
        final state = EnemyOverlayState(
          shouldRender: true,
          isExpanded: false,
          isSlowed: true,
          isCorroded: true,
          healthRatio: 0.5,
          shieldRatio: 0,
          showHealthBar: true,
          showShieldBar: false,
          badges: const [],
        );
        final layout = EnemyOverlayLayout.compute(state, 20);
        expect(layout.corrodedRingRadius, greaterThan(1.7 * 20));
        expect(layout.slowedRingRadius, greaterThan(layout.corrodedRingRadius));
      });

      test('resolved overlay exposes no status ring geometry', () {
        final state = EnemyOverlayState(
          shouldRender: false,
          isSlowed: false,
          isCorroded: false,
          isExpanded: false,
          healthRatio: 0,
          shieldRatio: 0,
          showHealthBar: false,
          showShieldBar: false,
          badges: [EnemyOverlayBadge.corroded, EnemyOverlayBadge.slowed],
        );

        final layout = EnemyOverlayLayout.compute(state, 20);

        expect(layout.slowedRingRadius, 0);
        expect(layout.corrodedRingRadius, 0);
      });

      test('overlay layout omits skipped elements', () {
        final state = EnemyOverlayState(
          shouldRender: true,
          isSlowed: false,
          isCorroded: false,
          isExpanded: true,
          healthRatio: 0.5,
          shieldRatio: 0,
          showHealthBar: true,
          showShieldBar: false,
          badges: [],
        );

        final layout = EnemyOverlayLayout.compute(state, 20);

        expect(layout.badgesY, isNull);
        expect(layout.healthBarY, isNotNull);
        expect(layout.shieldBarY, isNull);
        expect(layout.height, closeTo(layout.healthBarHeight, 0.001));
      });

      test(
        'render with tower variety sheet uses sprites for indicator badges',
        () async {
          final sheet = GameTowerVarietySheet.fromImage(
            await _blankImage(1024, 1024),
          );
          final state = EnemyOverlayState(
            shouldRender: true,
            isSlowed: false,
            isCorroded: false,
            isExpanded: true,
            healthRatio: 0.5,
            shieldRatio: 0.25,
            showHealthBar: true,
            showShieldBar: true,
            badges: [
              EnemyOverlayBadge.shielded,
              EnemyOverlayBadge.armored,
              EnemyOverlayBadge.regen,
              EnemyOverlayBadge.corroded,
              EnemyOverlayBadge.slowed,
              EnemyOverlayBadge.heavy,
              EnemyOverlayBadge.swarm,
            ],
          );
          final renderer = EnemyOverlayRenderer();

          expect(
            () => _renderOverlayToCanvas(
              renderer: renderer,
              state: state,
              radius: 20,
              towerVarietySheet: sheet,
            ),
            returnsNormally,
          );
        },
      );

      test(
        'render fallback shapes for all badge types without sheet',
        () async {
          for (final badge in EnemyOverlayBadge.values) {
            final state = EnemyOverlayState(
              shouldRender: true,
              isSlowed: false,
              isCorroded: false,
              isExpanded: true,
              healthRatio: 0.5,
              shieldRatio: 0.25,
              showHealthBar: true,
              showShieldBar: true,
              badges: [badge],
            );
            final renderer = EnemyOverlayRenderer();

            expect(
              () => _renderOverlayToCanvas(
                renderer: renderer,
                state: state,
                radius: 20,
              ),
              returnsNormally,
            );
          }
        },
      );

      test('EnemyOverlayRenderer.render accepts and draws a boss name', () {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        final renderer = EnemyOverlayRenderer();
        final state = EnemyOverlayState.fromData(
          EnemyOverlayData(
            isResolved: false,
            isBoss: true,
            health: 100,
            maxHealth: 100,
            shield: 0,
            maxShield: 0,
            traits: const {},
            isSlowed: false,
            isCorroded: false,
          ),
        );
        // Must not throw; the name is drawn above the layout origin.
        renderer.render(
          canvas,
          state: state,
          radius: 20,
          name: 'Relay Breaker',
        );
        expect(recorder.endRecording(), isNotNull);
      });
    });

    group('EnemyComponent.render', () {
      test(
        'render draws sprite and overlay when sprite sheet is provided',
        () async {
          final spriteSheet = GameSpriteSheet.fromImage(
            await _blankImage(1024, 768),
          );
          final enemy = EnemyComponent(
            enemyId: 1,
            stats: const EnemyStats(
              health: 100,
              speed: 10,
              baseDamage: 1,
              goldReward: 1,
            ),
            logic: EnemyLogic(
              enemyId: 1,
              stats: const EnemyStats(
                health: 100,
                speed: 10,
                baseDamage: 1,
                goldReward: 1,
              ),
              waypoints: const [Offset(0, 0), Offset(1000, 0)],
            ),
            onKilled: (_) {},
            onReachedBase: (_) {},
            spriteSheet: spriteSheet,
          );
          enemy.setInspected(true);

          expect(() => _renderEnemyToCanvas(enemy), returnsNormally);
        },
      );

      test(
        'the board.js silhouette reaches past the legacy 2.4r draw box',
        () async {
          final spriteSheet = GameSpriteSheet.fromImage(
            await _blankImage(1024, 768),
          );
          const radius = 20.0;
          final enemy = EnemyComponent(
            enemyId: 1,
            stats: const EnemyStats(
              health: 100,
              speed: 10,
              baseDamage: 1,
              goldReward: 1,
            ),
            logic: EnemyLogic(
              enemyId: 1,
              stats: const EnemyStats(
                health: 100,
                speed: 10,
                baseDamage: 1,
                goldReward: 1,
              ),
              waypoints: const [Offset(0, 0), Offset(1000, 0)],
            ),
            onKilled: (_) {},
            onReachedBase: (_) {},
            spriteSheet: spriteSheet,
            radius: radius,
          );

          final recorder = ui.PictureRecorder();
          enemy.render(ui.Canvas(recorder));
          final picture = recorder.endRecording();
          final image = await picture.toImage(80, 80);
          picture.dispose();
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );

          final x = (radius + radius * 1.5).round();
          final index = (radius.round() * image.width + x) * 4;
          expect(
            data!.getUint8(index + 3),
            greaterThan(0),
            reason:
                'the drawn sprite — not EnemyComponent.radius — carries '
                'the enlargement',
          );
        },
      );

      test('render draws fallback circle and overlay without sprite sheet', () {
        const stats = EnemyStats(
          health: 100,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
        );
        final enemy = EnemyComponent(
          enemyId: 1,
          stats: stats,
          logic: EnemyLogic(
            enemyId: 1,
            stats: stats,
            waypoints: const [Offset(0, 0), Offset(1000, 0)],
          ),
          onKilled: (_) {},
          onReachedBase: (_) {},
        );
        enemy.setInspected(true);

        expect(() => _renderEnemyToCanvas(enemy), returnsNormally);
      });

      test(
        'render draws boss sprite and name overlay when boss sheet is provided',
        () async {
          final bossSheet = GameBossSheet.fromImage(
            await _blankImage(400, 200),
          );
          final enemy = EnemyComponent(
            enemyId: 1,
            stats: GameBalance.relayBreaker,
            logic: EnemyLogic(
              enemyId: 1,
              stats: GameBalance.relayBreaker,
              waypoints: const [Offset(0, 0), Offset(1000, 0)],
            ),
            onKilled: (_) {},
            onReachedBase: (_) {},
            bossSheet: bossSheet,
            radius: 20,
          );
          enemy.setInspected(true);

          expect(() => _renderEnemyToCanvas(enemy), returnsNormally);
        },
      );

      test(
        'render falls back to sprite sheet when boss stats lack a boss sheet',
        () async {
          final spriteSheet = GameSpriteSheet.fromImage(
            await _blankImage(1024, 768),
          );
          final enemy = EnemyComponent(
            enemyId: 1,
            stats: GameBalance.relayBreaker,
            logic: EnemyLogic(
              enemyId: 1,
              stats: GameBalance.relayBreaker,
              waypoints: const [Offset(0, 0), Offset(1000, 0)],
            ),
            onKilled: (_) {},
            onReachedBase: (_) {},
            spriteSheet: spriteSheet,
          );
          enemy.setInspected(true);

          expect(() => _renderEnemyToCanvas(enemy), returnsNormally);
        },
      );

      test(
        'boss name label stays below the viewport top it is given',
        () async {
          // Wave-8 bosses spawn on the first path cell (top grid row). At
          // real compact-board scales their name label paints above the
          // board viewport's top edge, into the region the mission HUD and
          // Modules chip cover — the chrome overlays the unclipped Flame
          // canvas, so the label disappears under it. The component must
          // keep the label's screen top at or below the floor it is given.
          const stats = BossDefinition(
            name: 'Probe Boss',
            sprite: BossSprite.relayBreaker,
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
          );
          EnemyComponent bossAt(double? minTopScreenY) => EnemyComponent(
            enemyId: 1,
            stats: stats,
            logic: EnemyLogic(
              enemyId: 1,
              stats: stats,
              waypoints: const [Offset(0, 0), Offset(1000, 0)],
            ),
            onKilled: (_) {},
            onReachedBase: (_) {},
            radius: 20,
          )..minTopScreenY = minTopScreenY;

          // Enemy center at screen (60, 60), board scale 1: without the
          // floor the label paints with its top ~4px above this canvas —
          // under the 30 mark a real compact viewport reserves for the HUD
          // band, exactly like a top-row boss under the mission chrome.
          Future<ui.Image> renderBoss(EnemyComponent enemy) async {
            final recorder = ui.PictureRecorder();
            final canvas = ui.Canvas(recorder)
              ..translate(60 - 20, 60 - 20)
              ..scale(1);
            enemy.render(canvas);
            final picture = recorder.endRecording();
            final image = await picture.toImage(220, 160);
            picture.dispose();
            return image;
          }

          // Byte-based predicate: ui.Color channels are normalized 0..1
          // doubles on this SDK, so thresholds must compare raw bytes.
          bool isLabelPixel(int a, int r, int g, int b) =>
              a > 200 && r > 245 && g > 245 && b > 245;

          final clamped = await renderBoss(bossAt(30));
          final clampedData = await clamped.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          clamped.dispose();
          var aboveFloor = 0;
          var belowFloor = 0;
          for (var y = 0; y < 160; y++) {
            for (var x = 0; x < 220; x++) {
              final index = (y * 220 + x) * 4;
              if (!isLabelPixel(
                clampedData!.getUint8(index + 3),
                clampedData.getUint8(index),
                clampedData.getUint8(index + 1),
                clampedData.getUint8(index + 2),
              )) {
                continue;
              }
              if (y < 30) {
                aboveFloor++;
              } else {
                belowFloor++;
              }
            }
          }
          expect(
            aboveFloor,
            0,
            reason:
                'boss name label painted $aboveFloor px above the given '
                'viewport-top floor (30); the HUD/Modules chrome covers that '
                'band over the unclipped board canvas',
          );
          expect(
            belowFloor,
            greaterThan(0),
            reason: 'the clamped label must remain painted and readable',
          );

          // Neutral default: with no floor the label keeps its original
          // unclamped position above the enemy — full-viewport boards never
          // push the label under chrome, and nothing else may change.
          final unfloored = await renderBoss(bossAt(null));
          final unflooredData = await unfloored.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          unfloored.dispose();
          var unflooredAbove = 0;
          for (var y = 0; y < 160; y++) {
            for (var x = 0; x < 220; x++) {
              final index = (y * 220 + x) * 4;
              if (isLabelPixel(
                    unflooredData!.getUint8(index + 3),
                    unflooredData.getUint8(index),
                    unflooredData.getUint8(index + 1),
                    unflooredData.getUint8(index + 2),
                  ) &&
                  y < 30) {
                unflooredAbove++;
              }
            }
          }
          expect(
            unflooredAbove,
            greaterThan(0),
            reason:
                'without a floor the label must keep its original '
                'unclamped position',
          );
        },
      );

      test('clamped boss plate stays inside the viewport with bars and badges '
          'still readable', () async {
        // Real Roboto: the placeholder test font renders every glyph as a
        // solid block, which cannot tell a readable label from a white
        // rectangle (the fixture-capture failure mode called out in
        // review). Glyph pixels below are production letterforms.
        await loadRealFonts(withMaterialIcons: false);
        // Wave-8 bosses spawn on the first path row, ~60 board px below
        // the viewport's top edge — the HUD/Modules chrome boundary. At
        // the real compact scale (~0.43, residual probe 2026-11-28) that
        // leaves ~26 screen px between the floor and the boss center for
        // the whole overlay stack. Production only ever applies
        // translate + uniform scale (OrionDefenseGame.renderTree), which
        // is the transform modeled here. With a shield and trait badges
        // the stack is at its tallest: label plate, badge row, health
        // bar, shield bar must ALL stay inside the viewport and remain
        // painted when the floor clamps the label down.
        const stats = BossDefinition(
          name: 'Probe Boss',
          sprite: BossSprite.relayBreaker,
          health: 100,
          speed: 10,
          baseDamage: 1,
          goldReward: 1,
          shieldHealth: 40,
          traits: {EnemyTrait.shielded, EnemyTrait.heavy},
        );
        Future<EnemyComponent> bossAt(double? minTopScreenY) async {
          final boss = EnemyComponent(
            enemyId: 1,
            stats: stats,
            logic: EnemyLogic(
              enemyId: 1,
              stats: stats,
              waypoints: const [Offset(0, 0), Offset(1000, 0)],
            ),
            onKilled: (_) {},
            onReachedBase: (_) {},
            // Neutral dark sheet art so the color predicates below only
            // match overlay pixels, not the boss body.
            spriteSheet: GameSpriteSheet.fromImage(
              await _solidImage(1024, 768, 0xFF333333),
            ),
            radius: 11,
          );
          return boss..minTopScreenY = minTopScreenY;
        }

        const scale = 0.43;
        Future<ui.Image> renderBoss(EnemyComponent enemy, double floor) async {
          final centerY = floor + 60 * scale;
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder)
            ..translate(60 - 11 * scale, centerY - 11 * scale)
            ..scale(scale);
          enemy.render(canvas);
          final picture = recorder.endRecording();
          final image = await picture.toImage(220, 160);
          picture.dispose();
          return image;
        }

        bool isGlyph(int a, int r, int g, int b) =>
            a > 200 && r > 245 && g > 245 && b > 245;
        bool closeTo(int a, int r, int g, int b, ui.Color color) =>
            a > 200 &&
            (r - (color.r * 255).round()).abs() < 12 &&
            (g - (color.g * 255).round()).abs() < 12 &&
            (b - (color.b * 255).round()).abs() < 12;
        Future<
          ({int aboveFloor, int glyphs, int health, int shield, int heavyBadge})
        >
        scan(ui.Image image, double floor) async {
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          var aboveFloor = 0;
          var glyphs = 0;
          var health = 0;
          var shield = 0;
          var heavyBadge = 0;
          for (var y = 0; y < 160; y++) {
            for (var x = 0; x < 220; x++) {
              final index = (y * 220 + x) * 4;
              // rawRgba byte order is R, G, B, A.
              final a = data!.getUint8(index + 3);
              final r = data.getUint8(index);
              final g = data.getUint8(index + 1);
              final b = data.getUint8(index + 2);
              if (a > 0 && y < floor) {
                aboveFloor++;
              }
              if (isGlyph(a, r, g, b)) {
                glyphs++;
              }
              if (closeTo(a, r, g, b, const ui.Color(0xFFE35D6A))) {
                health++;
              }
              // Heavy badge fallback is 0xFFFFB84D but at the compact
              // scale the badge's interior is ~2 screen px — warm
              // dominance survives the anti-aliased edge against the
              // dark plate and its white stroke.
              if (a > 150 && r > 180 && g > 120 && g < 215 && b < 150) {
                heavyBadge++;
              }
              // Shield bar and shielded badge share CombatColors.shield;
              // at the compact scale both are ~1 screen px tall, so the
              // predicate is blue-dominance-based to survive anti-aliasing
              // against the dark plate/sprite behind.
              if (a > 100 && b > 110 && b > r + 60) {
                shield++;
              }
            }
          }
          return (
            aboveFloor: aboveFloor,
            glyphs: glyphs,
            health: health,
            shield: shield,
            heavyBadge: heavyBadge,
          );
        }

        void expectAllReadable(
          ({int aboveFloor, int glyphs, int health, int shield, int heavyBadge})
          counts,
          double floor,
        ) {
          expect(
            counts.aboveFloor,
            0,
            reason:
                '${counts.aboveFloor} overlay pixels painted above the '
                'viewport floor $floor — the plate inflation and the '
                'clamped label push chrome-covered pixels past the edge',
          );
          expect(
            counts.glyphs,
            greaterThan(20),
            reason: 'the boss name must stay readable below the floor',
          );
          expect(
            counts.health,
            greaterThan(8),
            reason:
                'the health bar must stay visible under the clamped '
                'label, not covered by its plate',
          );
          expect(
            counts.shield,
            greaterThan(6),
            reason:
                'shield bar and shielded badge must stay visible '
                'under the clamped label',
          );
          expect(
            counts.heavyBadge,
            greaterThan(1),
            reason:
                'the heavy badge interior (~2 px at the compact scale) '
                'must stay painted under the clamped label — 0 would '
                'mean the label plate covers it',
          );
        }

        // Spawn floor (HUD/Modules chrome edge): everything readable.
        final spawned = await renderBoss(await bossAt(20), 20);
        expectAllReadable(await scan(spawned, 20), 20);
        spawned.dispose();

        // Modules chip expands mid-wave: the floor drops and the label
        // (and with it the whole overlay stack) must shift down while
        // staying readable and inside the viewport.
        final expanded = await renderBoss(await bossAt(45), 45);
        expectAllReadable(await scan(expanded, 45), 45);
        expanded.dispose();
      });
    });
  });
}

Future<ui.Image> _blankImage(int width, int height) async {
  return _solidImage(width, height, 0xFFFFFFFF);
}

Future<ui.Image> _solidImage(int width, int height, int argb) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = ui.Color(argb),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

void _renderOverlayToCanvas({
  required EnemyOverlayRenderer renderer,
  required EnemyOverlayState state,
  required double radius,
  GameTowerVarietySheet? towerVarietySheet,
}) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..translate(60, 80);
  renderer.render(
    canvas,
    state: state,
    radius: radius,
    towerVarietySheet: towerVarietySheet,
  );
  recorder.endRecording().dispose();
}

void _renderEnemyToCanvas(EnemyComponent enemy) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..translate(60, 80);
  enemy.render(canvas);
  recorder.endRecording().dispose();
}
