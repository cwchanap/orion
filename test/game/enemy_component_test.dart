import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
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
import 'package:orion/game/ui/mission_chrome.dart';
import 'package:orion/game/ui/orion_theme_data.dart';

import '../support/command_deck_fixtures.dart';
import '../support/real_fonts.dart';
import '../support/enemy_bodies.dart';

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
        final layout = EnemyOverlayLayout.compute(
          state,
          enemy.radius,
          bodyTop: squareBody(enemy.radius).top,
        );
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

        final small = EnemyOverlayLayout.compute(
          state,
          10,
          bodyTop: squareBody(10).top,
        );
        final large = EnemyOverlayLayout.compute(
          state,
          20,
          bodyTop: squareBody(20).top,
        );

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

        final layout = EnemyOverlayLayout.compute(
          state,
          20,
          bodyTop: squareBody(20).top,
        );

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
          bodyTop: squareBody(20).top,
        );
        expect(slowed.slowedRingRadius, greaterThan(0));
        expect(slowed.corrodedRingRadius, 0);

        final corroded = EnemyOverlayLayout.compute(
          stateWith(isCorroded: true, badges: [EnemyOverlayBadge.corroded]),
          20,
          bodyTop: squareBody(20).top,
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
          bodyTop: squareBody(20).top,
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
          bodyTop: squareBody(20).top,
        );
        expect(noBadges.slowedRingRadius, greaterThan(0));
        expect(noBadges.corrodedRingRadius, greaterThan(0));

        final none = EnemyOverlayLayout.compute(
          stateWith(),
          20,
          bodyTop: squareBody(20).top,
        );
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
        final layout = EnemyOverlayLayout.compute(
          state,
          20,
          bodyTop: squareBody(20).top,
        );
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
        final layout = EnemyOverlayLayout.compute(
          state,
          20,
          bodyTop: squareBody(20).top,
        );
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

        final layout = EnemyOverlayLayout.compute(
          state,
          20,
          bodyTop: squareBody(20).top,
        );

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

        final layout = EnemyOverlayLayout.compute(
          state,
          20,
          bodyTop: squareBody(20).top,
        );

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
          nameLocale: const ui.Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hant',
          ),
          body: squareBody(20),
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
            sprite: BossSprite.relayBreaker,
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
          );
          EnemyComponent bossAt(Rect? viewport) => EnemyComponent(
            enemyId: 1,
            stats: stats,
            logic: EnemyLogic(
              enemyId: 1,
              stats: stats,
              waypoints: const [Offset(0, 0), Offset(1000, 0)],
            ),
            onKilled: (_) {},
            onReachedBase: (_) {},
            bossName: 'Gatebreaker',
            radius: 20,
          )..screenViewport = viewport;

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

          // Viewport top 30 is the binding edge; the sprite (center
          // (60,60), half-extent 35) still intersects it, and the far
          // bottom edge is nonbinding.
          final clamped = await renderBoss(
            bossAt(const Rect.fromLTWH(0, 30, 220, 10000)),
          );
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

      testWidgets(
        'clamped boss plate stays inside the real 320x568 wave viewport '
        'with every element readable through Modules expansion',
        (tester) async {
          // Real Roboto: the placeholder test font renders every glyph as a
          // solid block, which cannot tell a readable label from a white
          // rectangle (the fixture-capture failure mode called out in
          // review). Glyph pixels below are production letterforms.
          await loadRealFonts(withMaterialIcons: false);
          // Floors and transform are MEASURED from the real MissionChrome
          // at the product compact size 320x568 in the wave phase with the
          // Modules chip present: first the collapsed HUD-only floor, then
          // the expanded-panel floor — the actual viewport change the boss
          // must survive mid-wave (the panel re-measures the board viewport
          // on expansion). Wave-8 bosses spawn on the first path cell,
          // 60 board px below the board's top edge. The transform below is
          // production's translate + uniform scale (OrionDefenseGame
          // .renderTree), derived from the measured viewport exactly like
          // _layoutBoard/_updateBoardTransform derive it (cellSize 40 on a
          // 320x568 game size; the (568-480-176) origin term clamps to 0).
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final viewports = <Rect>[];
          Future<void> pumpChrome() async {
            await tester.pumpWidget(
              MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: orionThemeData,
                home: Scaffold(
                  body: Stack(
                    children: [
                      Positioned.fill(
                        child: MissionChrome(
                          snapshot: commandDeckSnapshot(
                            phase: GamePhase.wave,
                            acquiredRunModules: const [
                              RunModuleId.heavyCaliber,
                            ],
                          ),
                          onBoardTapIntercept: (_) => false,
                          onWorldMap: () {},
                          onStartWave: () {},
                          onTogglePause: () {},
                          onSpeedSelected: (_) {},
                          onToggleAutoStart: () {},
                          onPlaceTower: (_) {},
                          onUpgrade: () {},
                          onTargetingChanged: (_) {},
                          onSell: () {},
                          onBoardViewportChanged: viewports.add,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump();
          }

          await pumpChrome();
          final collapsed = viewports.last;
          await tester.tap(
            find.byKey(const ValueKey('acquired-modules-collapsed')),
          );
          await pumpChrome();
          final expanded = viewports.last;
          expect(
            expanded.top,
            greaterThan(collapsed.top),
            reason:
                'the expanded Modules panel must move the real board '
                'viewport floor mid-wave',
          );
          // Sanity: the measured wave viewport must be a genuinely compact
          // board (well below the full 480-unit height) — this is the real
          // chrome's own wave-phase measurement, not a hand-picked floor.
          expect(collapsed.top, greaterThan(0));
          expect(collapsed.height, lessThan(480));
          expect(collapsed.height, greaterThan(200));

          const stats = BossDefinition(
            sprite: BossSprite.relayBreaker,
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
            shieldHealth: 40,
            traits: {EnemyTrait.shielded, EnemyTrait.heavy},
          );
          Future<EnemyComponent> bossAt(Rect viewport) async {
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
              bossName: 'Gatebreaker',
              radius: 20, // production boss radius (OrionDefenseGame)
            );
            return boss..screenViewport = viewport;
          }

          Future<ui.Image> renderBoss(
            EnemyComponent enemy,
            Rect viewport,
          ) async {
            final scale = math.min(
              1.0,
              math.min(viewport.width / 320, viewport.height / 480),
            );
            final translation =
                viewport.center - const Offset(160, 240) * scale;
            // Spawn cell (0,1) center = board (20, 60); the component's
            // local center (radius, radius) sits on the board position, so
            // the canvas maps local (0,0) to board (0, 40) on screen.
            final topLeft = translation + const Offset(0, 40) * scale;
            final recorder = ui.PictureRecorder();
            final canvas = ui.Canvas(recorder)
              ..translate(topLeft.dx, topLeft.dy)
              ..scale(scale);
            enemy.render(canvas);
            final picture = recorder.endRecording();
            final image = await picture.toImage(320, 568);
            picture.dispose();
            return image;
          }

          // Per-element pixel predicates (bytes, not ui.Color — channels
          // are normalized doubles on this SDK). Heavy-badge amber anchors
          // the badge band; shielded-badge blue inside that band is the
          // BADGE, blue below it is the shield BAR — separated spatially
          // because both share CombatColors.shield.
          bool isGlyph(int a, int r, int g, int b) =>
              a > 200 && r > 245 && g > 245 && b > 245;
          bool isHealthFill(int a, int r, int g, int b) =>
              a > 200 &&
              (r - 0xE3).abs() < 12 &&
              (g - 0x5D).abs() < 12 &&
              (b - 0x6A).abs() < 12;
          bool isShieldBlue(int a, int r, int g, int b) =>
              a > 100 && b > 110 && b > r + 60;
          bool isHeavyAmber(int a, int r, int g, int b) =>
              a > 150 && r > 180 && g > 120 && g < 215 && b < 150;

          Future<void> expectAllReadable(ui.Image image, Rect viewport) async {
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final bytes = data!;
            int alpha(int index) => bytes.getUint8(index + 3);
            int red(int index) => bytes.getUint8(index);
            int green(int index) => bytes.getUint8(index + 1);
            int blue(int index) => bytes.getUint8(index + 2);
            final floor = viewport.top;
            final ceiling = viewport.bottom;
            final scale = math.min(
              1.0,
              math.min(viewport.width / 320, viewport.height / 480),
            );
            final translation =
                viewport.center - const Offset(160, 240) * scale;
            final bossCenter = translation + const Offset(20, 60) * scale;
            final spriteSide = 40 * 1.75 * scale;
            // Inset the solid-sprite core so antialiased edges cannot false-
            // positive as coverage. Inside the core the fixture sprite is a
            // uniform opaque 0x33 gray; any other pixel there is overlay ink
            // painted over the boss art.
            final spriteCore = Rect.fromCenter(
              center: bossCenter,
              width: spriteSide - 4,
              height: spriteSide - 4,
            );
            // Pass 1: locate the badge band from the heavy-badge amber
            // rows (both badges share the badge row's vertical extent).
            var heavyBadge = 0;
            var badgeTopRow = -1;
            var badgeBottomRow = -1;
            for (var y = 0; y < 568; y++) {
              for (var x = 0; x < 320; x++) {
                final index = (y * 320 + x) * 4;
                if (isHeavyAmber(
                  alpha(index),
                  red(index),
                  green(index),
                  blue(index),
                )) {
                  heavyBadge++;
                  badgeTopRow = badgeTopRow < 0 ? y : badgeTopRow;
                  badgeBottomRow = y;
                }
              }
            }
            // Pass 2: classify every element against the located band.
            var aboveFloor = 0;
            var belowDock = 0;
            var glyphs = 0;
            var health = 0;
            var shieldBadge = 0;
            var shieldBar = 0;
            var spriteCorePixels = 0;
            var coveredSpritePixels = 0;
            for (var y = 0; y < 568; y++) {
              for (var x = 0; x < 320; x++) {
                final index = (y * 320 + x) * 4;
                // rawRgba byte order is R, G, B, A.
                final a = alpha(index);
                final r = red(index);
                final g = green(index);
                final b = blue(index);
                if (spriteCore.contains(Offset(x + 0.5, y + 0.5))) {
                  spriteCorePixels++;
                  final isSpriteInk =
                      a > 240 &&
                      (r - 0x33).abs() <= 4 &&
                      (g - 0x33).abs() <= 4 &&
                      (b - 0x33).abs() <= 4;
                  if (!isSpriteInk) coveredSpritePixels++;
                }
                if (a > 0) {
                  if (y < floor) aboveFloor++;
                  if (y >= ceiling) belowDock++;
                }
                if (isGlyph(a, r, g, b)) glyphs++;
                if (isHealthFill(a, r, g, b)) health++;
                if (isShieldBlue(a, r, g, b)) {
                  if (y >= badgeTopRow && y <= badgeBottomRow) {
                    shieldBadge++;
                  } else {
                    shieldBar++;
                  }
                }
              }
            }
            expect(
              spriteCorePixels,
              greaterThan(100),
              reason:
                  'positive control: the solid boss-sprite core must cover '
                  'enough pixels for the overlap scan to be meaningful',
            );
            expect(
              coveredSpritePixels,
              0,
              reason:
                  '$coveredSpritePixels pixels inside the boss sprite core '
                  'were overwritten by overlay ink — viewport clamping must '
                  'not move the combat stack into the sprite footprint',
            );
            expect(
              aboveFloor,
              0,
              reason:
                  '$aboveFloor overlay pixels painted above the viewport '
                  'floor ${floor.toStringAsFixed(1)} — the plate inflation '
                  'and the clamped label push chrome-covered pixels past '
                  'the edge',
            );
            expect(
              belowDock,
              0,
              reason:
                  '$belowDock overlay pixels painted below the viewport '
                  'bottom ${ceiling.toStringAsFixed(1)} — the command dock '
                  'chrome covers that band over the unclipped board canvas',
            );
            expect(
              glyphs,
              greaterThan(20),
              reason: 'the boss name must stay readable below the floor',
            );
            expect(
              heavyBadge,
              greaterThan(1),
              reason:
                  'the heavy badge interior (~2 px at the compact scale) '
                  'must stay painted under the clamped label — 0 would '
                  'mean the label plate covers it',
            );
            expect(
              shieldBadge,
              greaterThan(0),
              reason:
                  'the shielded BADGE must stay visible in the badge band '
                  '(blue pixels between the heavy badge rows), separately '
                  'from the shield bar',
            );
            expect(
              shieldBar,
              greaterThan(6),
              reason:
                  'the shield BAR must stay visible below the badge band '
                  'under the clamped label',
            );
            expect(
              health,
              greaterThan(8),
              reason:
                  'the health bar must stay visible under the clamped '
                  'label, not covered by its plate',
            );
          }

          // Rasterization needs real async (toImage), so the frame work
          // runs inside the tester's runAsync escape hatch.
          await tester.runAsync(() async {
            // Collapsed HUD floor: everything readable inside the viewport.
            final spawned = await renderBoss(
              await bossAt(collapsed),
              collapsed,
            );
            await expectAllReadable(spawned, collapsed);
            spawned.dispose();

            // Modules chip expands mid-wave: the REAL floor drops and the
            // label (and with it the whole overlay stack) must shift down
            // while staying readable and inside the viewport.
            final expandedBoss = await bossAt(expanded);
            final expandedFrame = await renderBoss(expandedBoss, expanded);
            await expectAllReadable(expandedFrame, expanded);
            expandedFrame.dispose();
          });
        },
      );
      test(
        'the label plate never paints into the badge row at compact scale',
        () async {
          // The plate inflates by 2 SCREEN px, i.e. 2/scale BOARD units;
          // the fixed 2-board-unit label gap let the inflated plate overlap
          // the badge row (and the badges' 1-unit stroke) by ~1.1 screen px
          // at the compact ~0.43 board scale. Named vs unnamed renders of
          // the SAME overlay state differ ONLY by the label plate + glyphs,
          // so the raster diff pins exactly where the plate paints: not one
          // changed pixel may fall inside the badge band (both badges share
          // badgesY/badgeSize, so the band covers them and their strokes).
          await loadRealFonts(withMaterialIcons: false);
          const radius = 20.0; // production boss radius (OrionDefenseGame)
          const scale = 0.43; // measured compact board scale (320x568)
          final state = EnemyOverlayState(
            shouldRender: true,
            isExpanded: false,
            isSlowed: false,
            isCorroded: false,
            healthRatio: 1,
            shieldRatio: 1,
            showHealthBar: true,
            showShieldBar: true,
            badges: [EnemyOverlayBadge.shielded, EnemyOverlayBadge.heavy],
          );
          final layout = EnemyOverlayLayout.compute(
            state,
            radius,
            bodyTop: squareBody(radius).top,
          );
          final renderer = EnemyOverlayRenderer();

          Future<ui.Image> render({required String? name}) async {
            final recorder = ui.PictureRecorder();
            // Enemy center at screen (80, 90): canvas maps the component's
            // local (radius, radius) center onto it, then the board scale.
            final canvas = ui.Canvas(recorder)
              ..translate(80 - radius * scale, 90 - radius * scale)
              ..scale(scale);
            renderer.render(
              canvas,
              state: state,
              radius: radius,
              name: name,
              body: squareBody(radius),
            );
            final picture = recorder.endRecording();
            final image = await picture.toImage(160, 160);
            picture.dispose();
            return image;
          }

          final named = await render(name: 'Probe Boss');
          final unnamed = await render(name: null);
          final namedData = await named.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final unnamedData = await unnamed.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          named.dispose();
          unnamed.dispose();

          // Badge band in screen rows; a raster row y spans [y, y+1), so it
          // intersects the band iff y+1 > top && y < bottom. The assertion
          // core starts at the first FULLY inside row so the plate may end
          // in the same pixel row the band starts in without false alarm.
          final badgeTop = 90 + layout.badgesY! * scale;
          final badgeBottom = 90 + (layout.badgesY! + layout.badgeSize) * scale;
          final firstFullBadgeRow = badgeTop.ceil();
          expect(
            firstFullBadgeRow + 1,
            lessThanOrEqualTo(badgeBottom.ceil()),
            reason:
                'badge band must span at least two pixel rows at this scale',
          );

          var platePixelsInBadgeBand = 0;
          var platePixelsAboveBadgeBand = 0;
          for (var y = 0; y < 160; y++) {
            for (var x = 0; x < 160; x++) {
              final index = (y * 160 + x) * 4;
              final delta = (
                a:
                    (namedData!.getUint8(index + 3) -
                            unnamedData!.getUint8(index + 3))
                        .abs(),
                r: (namedData.getUint8(index) - unnamedData.getUint8(index))
                    .abs(),
                g:
                    (namedData.getUint8(index + 1) -
                            unnamedData.getUint8(index + 1))
                        .abs(),
                b:
                    (namedData.getUint8(index + 2) -
                            unnamedData.getUint8(index + 2))
                        .abs(),
              );
              final changed =
                  delta.a > 2 || delta.r > 2 || delta.g > 2 || delta.b > 2;
              if (!changed) continue;
              if (y >= firstFullBadgeRow && y < badgeBottom.ceil()) {
                platePixelsInBadgeBand++;
              } else if (y < firstFullBadgeRow) {
                platePixelsAboveBadgeBand++;
              }
            }
          }

          expect(
            platePixelsAboveBadgeBand,
            greaterThan(20),
            reason: 'positive control: the label plate must be painted at all',
          );
          expect(
            platePixelsInBadgeBand,
            0,
            reason:
                'the inflated plate painted $platePixelsInBadgeBand changed '
                'pixels inside the badge band (rows $firstFullBadgeRow..'
                '${badgeBottom.ceil()}); at the compact scale the 2-screen-px '
                'plate inflation exceeds the fixed 2-board-unit label gap and '
                'covers the top of the boss badges and their stroke',
          );
        },
      );

      test(
        'the bottom bound caps a floor-driven downward shift at the ceiling',
        () async {
          await loadRealFonts(withMaterialIcons: false);
          const radius = 20.0;
          const floor = 100.0;
          const ceiling = 210.0;
          final state = EnemyOverlayState(
            shouldRender: true,
            isExpanded: false,
            isSlowed: false,
            isCorroded: false,
            healthRatio: 1,
            shieldRatio: 1,
            showHealthBar: true,
            showShieldBar: true,
            badges: [EnemyOverlayBadge.shielded, EnemyOverlayBadge.heavy],
          );

          Future<ui.Image> render({required Rect viewport}) async {
            final recorder = ui.PictureRecorder();
            // Unit scale: the boss center is at screen (80, 150) and the
            // unshifted combat stack ends at Y=105, above the sprite top
            // (Y=115). A bottom bound alone can therefore never bind for a
            // visible sprite — the sprite must intersect the viewport, and
            // its top is below the natural stack bottom. The bound binds by
            // capping the downward shift the top floor (100) forces below
            // the sprite. The sprite (Y 115..185) lies fully inside the
            // band, so the bounded overlay must paint, not be hidden.
            final canvas = ui.Canvas(recorder)
              ..translate(80 - radius, 150 - radius)
              ..scale(1);
            EnemyOverlayRenderer().render(
              canvas,
              state: state,
              radius: radius,
              name: 'Probe Boss',
              screenViewport: viewport,
              body: squareBody(radius),
            );
            final picture = recorder.endRecording();
            final image = await picture.toImage(160, 240);
            picture.dispose();
            addTearDown(image.dispose);
            return image;
          }

          Future<int> pixelsAtOrBelow(ui.Image image, double y) async {
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            var count = 0;
            for (var row = y.ceil(); row < 240; row++) {
              for (var x = 0; x < 160; x++) {
                if (data!.getUint8((row * 160 + x) * 4 + 3) > 0) count++;
              }
            }
            return count;
          }

          // Nonbinding far bottom edge: only the top floor binds, and its
          // below-sprite placement pushes the stack past the ceiling.
          final unbounded = await render(
            viewport: const Rect.fromLTWH(0, floor, 160, 10000),
          );
          expect(
            await pixelsAtOrBelow(unbounded, ceiling),
            greaterThan(0),
            reason:
                'control: the floor-driven stack really crosses the bottom '
                'bound in this scenario',
          );

          final bounded = await render(
            viewport: const Rect.fromLTWH(0, floor, 160, ceiling - floor),
          );
          expect(
            await pixelsAtOrBelow(bounded, 0),
            greaterThan(0),
            reason: 'the visible boss overlay must still paint',
          );
          expect(
            await pixelsAtOrBelow(bounded, ceiling),
            0,
            reason:
                'the bottom bound must cap the downward shift: no overlay '
                'pixels at or below the viewport bottom',
          );
        },
      );

      test('the clamp caps at the viewport bottom when the viewport cannot '
          'fit plate and stack', () async {
        // Extremely short viewport (synthetic extreme, documented limit):
        // plate + stack are ~30px tall at the compact scale but the
        // viewport band is only 24px. Both ends cannot be satisfied: the
        // cap must keep the combat stack (bars/badges) inside the band
        // and let the name plate cross the floor rather than pushing the
        // whole stack under the bottom chrome.
        await loadRealFonts(withMaterialIcons: false);
        const radius = 20.0;
        const scale = 0.43;
        const floor = 250.0;
        const ceiling = 274.0;
        final state = EnemyOverlayState(
          shouldRender: true,
          isExpanded: false,
          isSlowed: false,
          isCorroded: false,
          healthRatio: 1,
          shieldRatio: 1,
          showHealthBar: true,
          showShieldBar: true,
          badges: [EnemyOverlayBadge.shielded, EnemyOverlayBadge.heavy],
        );

        Future<ui.Image> render({required bool capped}) async {
          final recorder = ui.PictureRecorder();
          // Boss center 60 board px below the floor (spawn row geometry:
          // board top aligns the viewport top at height-limited scales).
          final centerY = floor + 60 * scale;
          final canvas = ui.Canvas(recorder)
            ..translate(80 - radius * scale, centerY - radius * scale)
            ..scale(scale);
          EnemyOverlayRenderer().render(
            canvas,
            state: state,
            radius: radius,
            name: 'Probe Boss',
            // The sprite (center screen (80, ~276), half-extent ~15px at
            // this scale) intersects the band; the uncapped control uses a
            // nonbinding far bottom edge.
            screenViewport: Rect.fromLTWH(
              0,
              floor,
              160,
              capped ? ceiling - floor : 10000,
            ),
            body: squareBody(radius),
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(160, 320);
          picture.dispose();
          return image;
        }

        Future<({int aboveFloor, int belowCeiling})> scan(
          ui.Image image,
        ) async {
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          var aboveFloor = 0;
          var belowCeiling = 0;
          for (var y = 0; y < 320; y++) {
            for (var x = 0; x < 160; x++) {
              if (data!.getUint8((y * 160 + x) * 4 + 3) == 0) continue;
              if (y < floor) aboveFloor++;
              // The boundary row at an integer ceiling is fully covered by
              // the dock chrome (y >= ceiling), so it counts — the old
              // strictly-greater check skipped it.
              if (y >= ceiling) belowCeiling++;
            }
          }
          return (aboveFloor: aboveFloor, belowCeiling: belowCeiling);
        }

        final uncapped = await scan(await render(capped: false));
        expect(
          uncapped.aboveFloor,
          0,
          reason: 'control: the floor clamp itself still holds',
        );
        expect(
          uncapped.belowCeiling,
          greaterThan(0),
          reason:
              'precondition: without a bottom bound the unbounded clamp '
              'really does push overlay pixels past the viewport bottom '
              'in this scenario (otherwise the cap assertion proves '
              'nothing)',
        );

        final capped = await scan(await render(capped: true));
        expect(
          capped.belowCeiling,
          0,
          reason:
              'the shifted stack must stop at the viewport bottom — the '
              'command dock chrome covers everything below it',
        );
        // Documented physical limit, not a guarantee: plate + stack do
        // not fit into a 24px band, so the plate crosses the floor.
        expect(
          capped.aboveFloor,
          greaterThan(0),
          reason:
              'a viewport shorter than plate+stack cannot fit both; the '
              'cap deliberately keeps the bars/badges inside and lets the '
              'name plate cross the top floor (documented limit)',
        );
      });

      test('a feasible short viewport keeps the whole stack between floor and '
          'bottom', () async {
        // Same scenario with a 45px band: plate + stack (~30px) fit, so
        // the bottom cap must not over-restrict — everything below the
        // floor and above the ceiling at once.
        await loadRealFonts(withMaterialIcons: false);
        const radius = 20.0;
        const scale = 0.43;
        const floor = 250.0;
        const ceiling = 295.0;
        final state = EnemyOverlayState(
          shouldRender: true,
          isExpanded: false,
          isSlowed: false,
          isCorroded: false,
          healthRatio: 1,
          shieldRatio: 1,
          showHealthBar: true,
          showShieldBar: true,
          badges: [EnemyOverlayBadge.shielded, EnemyOverlayBadge.heavy],
        );

        final recorder = ui.PictureRecorder();
        final centerY = floor + 60 * scale;
        final canvas = ui.Canvas(recorder)
          ..translate(80 - radius * scale, centerY - radius * scale)
          ..scale(scale);
        EnemyOverlayRenderer().render(
          canvas,
          state: state,
          radius: radius,
          name: 'Probe Boss',
          screenViewport: const Rect.fromLTWH(0, floor, 160, ceiling - floor),
          body: squareBody(radius),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(160, 320);
        picture.dispose();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        var aboveFloor = 0;
        var belowCeiling = 0;
        var painted = 0;
        for (var y = 0; y < 320; y++) {
          for (var x = 0; x < 160; x++) {
            if (data!.getUint8((y * 160 + x) * 4 + 3) == 0) continue;
            painted++;
            if (y < floor) aboveFloor++;
            // Integer ceiling: the boundary row counts (see the cap test).
            if (y >= ceiling) belowCeiling++;
          }
        }
        expect(painted, greaterThan(100), reason: 'overlay must be painted');
        expect(
          aboveFloor,
          0,
          reason: 'feasible band: the plate stays below the floor',
        );
        expect(
          belowCeiling,
          0,
          reason: 'feasible band: the stack stays above the bottom',
        );
      });

      test(
        'a boss fully outside the viewport draws no pinned overlay',
        () async {
          await loadRealFonts(withMaterialIcons: false);
          const radius = 20.0;
          // Sprite half-extent 35px at scale 1.
          const viewport = Rect.fromLTWH(0, 100, 160, 100); // y 100..200
          final state = EnemyOverlayState(
            shouldRender: true,
            isExpanded: false,
            isSlowed: false,
            isCorroded: false,
            healthRatio: 1,
            shieldRatio: 1,
            showHealthBar: true,
            showShieldBar: true,
            badges: [EnemyOverlayBadge.shielded, EnemyOverlayBadge.heavy],
          );

          Future<int> paintedPixels({
            required Offset center,
            required Rect? viewport,
            String? name = 'Probe Boss',
          }) async {
            final recorder = ui.PictureRecorder();
            final canvas = ui.Canvas(recorder)
              ..translate(center.dx - radius, center.dy - radius)
              ..scale(1);
            EnemyOverlayRenderer().render(
              canvas,
              state: state,
              radius: radius,
              name: name,
              screenViewport: viewport,
              body: squareBody(radius),
            );
            final picture = recorder.endRecording();
            final image = await picture.toImage(160, 240);
            picture.dispose();
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            image.dispose();
            var count = 0;
            for (var i = 3; i < data!.lengthInBytes; i += 4) {
              if (data.getUint8(i) > 0) count++;
            }
            return count;
          }

          // Fully above (sprite y 25..95 vs the viewport top at 100):
          // without the off-view rule the clamp would pin the plate
          // into the viewport. It must paint nothing at all.
          expect(
            await paintedPixels(
              center: const Offset(80, 60),
              viewport: viewport,
            ),
            0,
            reason: 'fully above: no pinned or detached boss overlay',
          );
          // Fully left of an inset viewport while the sprite itself is
          // well inside the raster (sprite x 1..71 in a 160-wide image):
          // only the off-view rule can suppress the overlay here.
          const sideViewport = Rect.fromLTWH(80, 100, 80, 100);
          expect(
            await paintedPixels(
              center: const Offset(36, 150),
              viewport: sideViewport,
            ),
            0,
            reason: 'fully left of inset viewport: no boss overlay',
          );
          // Same sprite position without a viewport paints, proving the
          // sprite was inside the image all along.
          expect(
            await paintedPixels(center: const Offset(36, 150), viewport: null),
            greaterThan(0),
            reason: 'no viewport: left-inside-image boss overlay paints',
          );
          // Partially visible at the bottom (sprite y 195..265 vs the
          // viewport bottom at 200) still paints.
          expect(
            await paintedPixels(
              center: const Offset(80, 230),
              viewport: viewport,
            ),
            greaterThan(0),
            reason: 'partially visible boss keeps its overlay',
          );
          // Control: the same off-view placement without a viewport keeps
          // the legacy unbounded overlay.
          expect(
            await paintedPixels(center: const Offset(80, 60), viewport: null),
            greaterThan(0),
            reason: 'no viewport: boss overlay unchanged',
          );
          // Ordinary (unnamed) overlays are not gated by the boss rule.
          expect(
            await paintedPixels(
              center: const Offset(80, 60),
              viewport: viewport,
              name: null,
            ),
            greaterThan(0),
            reason: 'ordinary enemy overlay keeps rendering off-view',
          );
        },
      );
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
    body: squareBody(radius),
  );
  recorder.endRecording().dispose();
}

void _renderEnemyToCanvas(EnemyComponent enemy) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..translate(60, 80);
  enemy.render(canvas);
  recorder.endRecording().dispose();
}
