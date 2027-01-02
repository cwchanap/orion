import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/tower_stats_resolver.dart';

import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/l10n/tower_text.dart';

void main() {
  group('GameBalance', () {
    test('matches the approved starting economy and base health', () {
      expect(GameBalance.startingGold, 150);
      expect(GameBalance.initialBaseHealth, 20);
      expect(GameBalance.salvageRiftGoldBonus, 30);
      expect(GameBalance.voidBastionHealthBonus, 5);
    });

    test('environmental modifier tuning matches the approved design', () {
      expect(GameBalance.shieldRechargeDelay, 3.0);
      expect(GameBalance.shieldRechargeRatePerSecond, 0.10);
      expect(GameBalance.swarmBountyMultiplier, 1.50);
      expect(GameBalance.reinforcedArmorBonus, 0.10);
      expect(GameBalance.regenPulseBurstSize, 3);
      expect(GameBalance.regenPulseInterval, 0.20);
      expect(GameBalance.regenPulseGap, 2.0);
      expect(GameBalance.reducedStartingHealthPenalty, 5);
      expect(GameBalance.enhancedClearBonusMultiplier, 1.50);
      expect(GameBalance.enemySpeedSurgeMultiplier, 1.15);
      expect(GameBalance.amplifiedGravityWellRadiusMultiplier, 1.20);
      expect(GameBalance.amplifiedGravityWellDurationMultiplier, 1.25);
    });

    test('endless loop health growth matches the approved design', () {
      expect(GameBalance.endlessLoopHealthGrowth, 1.6);
    });

    test('defines the combat-style order', () {
      expect(TowerType.values, [
        TowerType.laser,
        TowerType.rocket,
        TowerType.cryo,
        TowerType.railgun,
        TowerType.ionChain,
        TowerType.nanite,
        TowerType.gravityWell,
        TowerType.droneBay,
      ]);
    });

    test('defines two labeled specializations for each tower', () {
      const expectedSpecializations = {
        TowerType.laser: [
          TowerSpecialization.pulseLaser,
          TowerSpecialization.prismLaser,
        ],
        TowerType.rocket: [
          TowerSpecialization.siegeRocket,
          TowerSpecialization.clusterRocket,
        ],
        TowerType.cryo: [
          TowerSpecialization.deepFreeze,
          TowerSpecialization.frostbite,
        ],
        TowerType.railgun: [
          TowerSpecialization.lanceRailgun,
          TowerSpecialization.magneticRailgun,
        ],
        TowerType.ionChain: [
          TowerSpecialization.stormRelay,
          TowerSpecialization.overloadRelay,
        ],
        TowerType.nanite: [
          TowerSpecialization.dissolverNanites,
          TowerSpecialization.replicatorNanites,
        ],
        TowerType.gravityWell: [
          TowerSpecialization.singularityWell,
          TowerSpecialization.crushWell,
        ],
        TowerType.droneBay: [
          TowerSpecialization.interceptorBay,
          TowerSpecialization.hunterBay,
        ],
      };

      for (final entry in expectedSpecializations.entries) {
        final specializations = GameBalance.specializationsFor(entry.key);

        expect(specializations, entry.value);
        expect(specializations, hasLength(2));
        for (final specialization in specializations) {
          expect(specialization.type, entry.key);
          expect(specialization.label(englishL10n), isNotEmpty);
        }
      }
    });

    test('defines the approved tower specialization labels', () {
      const expectedLabels = {
        TowerSpecialization.pulseLaser: 'Pulse Laser',
        TowerSpecialization.prismLaser: 'Prism Laser',
        TowerSpecialization.siegeRocket: 'Siege Rocket',
        TowerSpecialization.clusterRocket: 'Cluster Rocket',
        TowerSpecialization.deepFreeze: 'Deep Freeze',
        TowerSpecialization.frostbite: 'Frostbite',
        TowerSpecialization.lanceRailgun: 'Lance Railgun',
        TowerSpecialization.magneticRailgun: 'Magnetic Railgun',
        TowerSpecialization.stormRelay: 'Storm Relay',
        TowerSpecialization.overloadRelay: 'Overload Relay',
        TowerSpecialization.dissolverNanites: 'Dissolver Nanites',
        TowerSpecialization.replicatorNanites: 'Replicator Nanites',
        TowerSpecialization.singularityWell: 'Singularity Well',
        TowerSpecialization.crushWell: 'Crush Well',
        TowerSpecialization.interceptorBay: 'Interceptor Bay',
        TowerSpecialization.hunterBay: 'Hunter Bay',
      };

      expect(TowerSpecialization.values, expectedLabels.keys.toList());
      for (final entry in expectedLabels.entries) {
        expect(entry.key.label(englishL10n), entry.value);
      }
    });

    test(
      'defines starter cost, upgrade, and specialization cost per tower',
      () {
        const expectedCosts = {
          TowerType.laser: _ExpectedTowerCosts(
            cost: 50,
            upgradeCost: 70,
            specializationCost: 120,
          ),
          TowerType.rocket: _ExpectedTowerCosts(
            cost: 80,
            upgradeCost: 100,
            specializationCost: 150,
          ),
          TowerType.cryo: _ExpectedTowerCosts(
            cost: 70,
            upgradeCost: 90,
            specializationCost: 140,
          ),
          TowerType.railgun: _ExpectedTowerCosts(
            cost: 110,
            upgradeCost: 150,
            specializationCost: 210,
          ),
          TowerType.ionChain: _ExpectedTowerCosts(
            cost: 95,
            upgradeCost: 130,
            specializationCost: 190,
          ),
          TowerType.nanite: _ExpectedTowerCosts(
            cost: 90,
            upgradeCost: 125,
            specializationCost: 180,
          ),
          TowerType.gravityWell: _ExpectedTowerCosts(
            cost: 120,
            upgradeCost: 160,
            specializationCost: 220,
          ),
          TowerType.droneBay: _ExpectedTowerCosts(
            cost: 130,
            upgradeCost: 170,
            specializationCost: 240,
          ),
        };

        for (final entry in expectedCosts.entries) {
          final stats = GameBalance.towerStats(entry.key, level: 1);

          expect(stats.cost, entry.value.cost);
          expect(stats.upgradeCost, entry.value.upgradeCost);
          expect(stats.specializationCost, entry.value.specializationCost);
        }
      },
    );

    test('defines tower level progression flags', () {
      for (final type in TowerType.values) {
        final levelOneStats = GameBalance.towerStats(type, level: 1);
        final levelTwoStats = GameBalance.towerStats(type, level: 2);
        final specialization = GameBalance.specializationsFor(type).first;
        final specializedStats = GameBalance.towerStats(
          type,
          level: 3,
          specialization: specialization,
        );

        // Merged progression: one next-tier step until tier 3.
        expect(levelOneStats.canUpgrade, isTrue);
        expect(levelOneStats.nextUpgradeCost, levelOneStats.upgradeCost);
        expect(levelOneStats.isMaxLevel, isFalse);
        expect(levelTwoStats.canUpgrade, isTrue);
        expect(levelTwoStats.nextUpgradeCost, levelTwoStats.specializationCost);
        expect(levelTwoStats.isMaxLevel, isFalse);
        expect(specializedStats.canUpgrade, isFalse);
        expect(specializedStats.nextUpgradeCost, isNull);
        expect(specializedStats.isMaxLevel, isTrue);
        expect(specializedStats.specialization, specialization);
      }
    });

    test('defines the approved tower stat values', () {
      const expectedStats = [
        _ExpectedTowerStats(
          type: TowerType.laser,
          level: 1,
          range: 145,
          damage: 12,
          fireInterval: 0.42,
          projectileSpeed: 420,
        ),
        _ExpectedTowerStats(
          type: TowerType.laser,
          level: 2,
          range: 160,
          damage: 18,
          fireInterval: 0.34,
          projectileSpeed: 460,
        ),
        _ExpectedTowerStats(
          type: TowerType.laser,
          level: 3,
          specialization: TowerSpecialization.pulseLaser,
          range: 165,
          damage: 18,
          fireInterval: 0.24,
          projectileSpeed: 480,
        ),
        _ExpectedTowerStats(
          type: TowerType.laser,
          level: 3,
          specialization: TowerSpecialization.prismLaser,
          range: 170,
          damage: 20,
          fireInterval: 0.34,
          projectileSpeed: 470,
          prismSplitDamageMultiplier: 0.35,
          prismSplitRange: 55,
        ),
        _ExpectedTowerStats(
          type: TowerType.rocket,
          level: 1,
          range: 165,
          damage: 26,
          fireInterval: 1.15,
          projectileSpeed: 300,
          splashRadius: 58,
        ),
        _ExpectedTowerStats(
          type: TowerType.rocket,
          level: 2,
          range: 180,
          damage: 40,
          fireInterval: 1.00,
          projectileSpeed: 330,
          splashRadius: 72,
        ),
        _ExpectedTowerStats(
          type: TowerType.rocket,
          level: 3,
          specialization: TowerSpecialization.siegeRocket,
          range: 190,
          damage: 54,
          fireInterval: 1.05,
          projectileSpeed: 330,
          splashRadius: 96,
        ),
        _ExpectedTowerStats(
          type: TowerType.rocket,
          level: 3,
          specialization: TowerSpecialization.clusterRocket,
          range: 180,
          damage: 42,
          fireInterval: 1.00,
          projectileSpeed: 340,
          splashRadius: 72,
          clusterBurstCount: 2,
          clusterBurstDamageMultiplier: 0.45,
          clusterBurstRadius: 42,
        ),
        _ExpectedTowerStats(
          type: TowerType.cryo,
          level: 1,
          range: 135,
          damage: 5,
          fireInterval: 0.85,
          projectileSpeed: 360,
          slowMultiplier: 0.62,
          slowDuration: 1.4,
        ),
        _ExpectedTowerStats(
          type: TowerType.cryo,
          level: 2,
          range: 150,
          damage: 8,
          fireInterval: 0.72,
          projectileSpeed: 390,
          slowMultiplier: 0.48,
          slowDuration: 2.0,
        ),
        _ExpectedTowerStats(
          type: TowerType.cryo,
          level: 3,
          specialization: TowerSpecialization.deepFreeze,
          range: 160,
          damage: 8,
          fireInterval: 0.70,
          projectileSpeed: 400,
          slowMultiplier: 0.38,
          slowDuration: 2.8,
        ),
        _ExpectedTowerStats(
          type: TowerType.cryo,
          level: 3,
          specialization: TowerSpecialization.frostbite,
          range: 155,
          damage: 14,
          fireInterval: 0.68,
          projectileSpeed: 410,
          slowMultiplier: 0.50,
          slowDuration: 1.8,
          slowedDamageMultiplier: 1.6,
        ),
        _ExpectedTowerStats(
          type: TowerType.railgun,
          level: 1,
          range: 210,
          damage: 42,
          fireInterval: 1.45,
          projectileSpeed: 620,
          pierceCount: 2,
          pierceWidth: 22,
        ),
        _ExpectedTowerStats(
          type: TowerType.railgun,
          level: 2,
          range: 230,
          damage: 62,
          fireInterval: 1.30,
          projectileSpeed: 680,
          pierceCount: 3,
          pierceWidth: 24,
        ),
        _ExpectedTowerStats(
          type: TowerType.railgun,
          level: 3,
          specialization: TowerSpecialization.lanceRailgun,
          range: 255,
          damage: 70,
          fireInterval: 1.25,
          projectileSpeed: 720,
          pierceCount: 5,
          pierceWidth: 28,
        ),
        _ExpectedTowerStats(
          type: TowerType.railgun,
          level: 3,
          specialization: TowerSpecialization.magneticRailgun,
          range: 235,
          damage: 68,
          fireInterval: 1.28,
          projectileSpeed: 700,
          pierceCount: 3,
          pierceWidth: 24,
          armorDamageMultiplier: 1.55,
        ),
        _ExpectedTowerStats(
          type: TowerType.ionChain,
          level: 1,
          range: 150,
          damage: 16,
          fireInterval: 0.95,
          projectileSpeed: 500,
          chainCount: 3,
          chainRange: 85,
          chainFalloff: 0.72,
        ),
        _ExpectedTowerStats(
          type: TowerType.ionChain,
          level: 2,
          range: 165,
          damage: 22,
          fireInterval: 0.82,
          projectileSpeed: 540,
          chainCount: 4,
          chainRange: 95,
          chainFalloff: 0.76,
        ),
        _ExpectedTowerStats(
          type: TowerType.ionChain,
          level: 3,
          specialization: TowerSpecialization.stormRelay,
          range: 175,
          damage: 24,
          fireInterval: 0.78,
          projectileSpeed: 560,
          chainCount: 6,
          chainRange: 110,
          chainFalloff: 0.78,
        ),
        _ExpectedTowerStats(
          type: TowerType.ionChain,
          level: 3,
          specialization: TowerSpecialization.overloadRelay,
          range: 168,
          damage: 24,
          fireInterval: 0.82,
          projectileSpeed: 550,
          chainCount: 4,
          chainRange: 100,
          chainFalloff: 0.76,
          shieldDamageMultiplier: 1.65,
        ),
        _ExpectedTowerStats(
          type: TowerType.nanite,
          level: 1,
          range: 140,
          damage: 6,
          fireInterval: 0.90,
          projectileSpeed: 360,
          corrosionDamagePerSecond: 6,
          corrosionDuration: 2.5,
          armorShred: 0.12,
        ),
        _ExpectedTowerStats(
          type: TowerType.nanite,
          level: 2,
          range: 155,
          damage: 8,
          fireInterval: 0.80,
          projectileSpeed: 390,
          corrosionDamagePerSecond: 9,
          corrosionDuration: 3.2,
          armorShred: 0.18,
        ),
        _ExpectedTowerStats(
          type: TowerType.nanite,
          level: 3,
          specialization: TowerSpecialization.dissolverNanites,
          range: 165,
          damage: 9,
          fireInterval: 0.78,
          projectileSpeed: 400,
          corrosionDamagePerSecond: 11,
          corrosionDuration: 3.6,
          armorShred: 0.32,
        ),
        _ExpectedTowerStats(
          type: TowerType.nanite,
          level: 3,
          specialization: TowerSpecialization.replicatorNanites,
          range: 160,
          damage: 8,
          fireInterval: 0.76,
          projectileSpeed: 410,
          corrosionDamagePerSecond: 10,
          corrosionDuration: 3.2,
          armorShred: 0.20,
        ),
        _ExpectedTowerStats(
          type: TowerType.gravityWell,
          level: 1,
          range: 155,
          damage: 4,
          fireInterval: 1.25,
          projectileSpeed: 300,
          fieldRadius: 72,
          fieldDuration: 2.0,
          fieldTickInterval: 0.5,
        ),
        _ExpectedTowerStats(
          type: TowerType.gravityWell,
          level: 2,
          range: 170,
          damage: 6,
          fireInterval: 1.12,
          projectileSpeed: 320,
          fieldRadius: 86,
          fieldDuration: 2.5,
          fieldTickInterval: 0.5,
        ),
        _ExpectedTowerStats(
          type: TowerType.gravityWell,
          level: 3,
          specialization: TowerSpecialization.singularityWell,
          range: 185,
          damage: 6,
          fireInterval: 1.05,
          projectileSpeed: 330,
          slowMultiplier: 0.42,
          slowDuration: 0.7,
          fieldRadius: 104,
          fieldDuration: 3.1,
          fieldTickInterval: 0.45,
        ),
        _ExpectedTowerStats(
          type: TowerType.gravityWell,
          level: 3,
          specialization: TowerSpecialization.crushWell,
          range: 175,
          damage: 14,
          fireInterval: 1.10,
          projectileSpeed: 330,
          slowMultiplier: 0.55,
          slowDuration: 0.6,
          fieldRadius: 88,
          fieldDuration: 2.8,
          fieldTickInterval: 0.45,
        ),
        _ExpectedTowerStats(
          type: TowerType.droneBay,
          level: 1,
          range: 150,
          damage: 0,
          fireInterval: 2.50,
          projectileSpeed: 0,
          droneCount: 2,
          droneLifetime: 4.0,
          droneDamage: 8,
          droneAttackInterval: 0.65,
          maxActiveDrones: 4,
        ),
        _ExpectedTowerStats(
          type: TowerType.droneBay,
          level: 2,
          range: 165,
          damage: 0,
          fireInterval: 2.25,
          projectileSpeed: 0,
          droneCount: 3,
          droneLifetime: 4.5,
          droneDamage: 10,
          droneAttackInterval: 0.58,
          maxActiveDrones: 6,
        ),
        _ExpectedTowerStats(
          type: TowerType.droneBay,
          level: 3,
          specialization: TowerSpecialization.interceptorBay,
          range: 175,
          damage: 0,
          fireInterval: 2.05,
          projectileSpeed: 0,
          droneCount: 4,
          droneLifetime: 4.0,
          droneDamage: 9,
          droneAttackInterval: 0.50,
          maxActiveDrones: 8,
        ),
        _ExpectedTowerStats(
          type: TowerType.droneBay,
          level: 3,
          specialization: TowerSpecialization.hunterBay,
          range: 175,
          damage: 0,
          fireInterval: 2.30,
          projectileSpeed: 0,
          droneCount: 2,
          droneLifetime: 5.4,
          droneDamage: 18,
          droneAttackInterval: 0.72,
          maxActiveDrones: 4,
        ),
      ];

      for (final expected in expectedStats) {
        final stats = GameBalance.towerStats(
          expected.type,
          level: expected.level,
          specialization: expected.specialization,
        );

        expect(stats.type, expected.type);
        expect(stats.level, expected.level);
        expect(stats.specialization, expected.specialization);
        expect(stats.range, expected.range);
        expect(stats.damage, expected.damage);
        expect(stats.fireInterval, expected.fireInterval);
        expect(stats.projectileSpeed, expected.projectileSpeed);
        expect(stats.splashRadius, expected.splashRadius);
        expect(stats.slowMultiplier, expected.slowMultiplier);
        expect(stats.slowDuration, expected.slowDuration);
        expect(stats.pierceCount, expected.pierceCount);
        expect(stats.pierceWidth, expected.pierceWidth);
        expect(stats.chainCount, expected.chainCount);
        expect(stats.chainRange, expected.chainRange);
        expect(stats.chainFalloff, expected.chainFalloff);
        expect(
          stats.corrosionDamagePerSecond,
          expected.corrosionDamagePerSecond,
        );
        expect(stats.corrosionDuration, expected.corrosionDuration);
        expect(stats.armorShred, expected.armorShred);
        expect(stats.fieldRadius, expected.fieldRadius);
        expect(stats.fieldDuration, expected.fieldDuration);
        expect(stats.fieldTickInterval, expected.fieldTickInterval);
        expect(stats.droneCount, expected.droneCount);
        expect(stats.droneLifetime, expected.droneLifetime);
        expect(stats.droneDamage, expected.droneDamage);
        expect(stats.droneAttackInterval, expected.droneAttackInterval);
        expect(stats.maxActiveDrones, expected.maxActiveDrones);
        expect(stats.shieldDamageMultiplier, expected.shieldDamageMultiplier);
        expect(stats.armorDamageMultiplier, expected.armorDamageMultiplier);
        expect(stats.slowedDamageMultiplier, expected.slowedDamageMultiplier);
        expect(
          stats.prismSplitDamageMultiplier,
          expected.prismSplitDamageMultiplier,
        );
        expect(stats.prismSplitRange, expected.prismSplitRange);
        expect(stats.clusterBurstCount, expected.clusterBurstCount);
        expect(
          stats.clusterBurstDamageMultiplier,
          expected.clusterBurstDamageMultiplier,
        );
        expect(stats.clusterBurstRadius, expected.clusterBurstRadius);
      }
    });

    test('defines the approved enemy archetype table', () {
      const expectedArchetypes = {
        EnemyArchetype.basicDrone: _ExpectedEnemyStats(
          health: 36,
          speed: 74,
          baseDamage: 1,
          goldReward: 8,
        ),
        EnemyArchetype.basicEliteDrone: _ExpectedEnemyStats(
          health: 90,
          speed: 86,
          baseDamage: 1,
          goldReward: 13,
        ),
        EnemyArchetype.armoredDrone: _ExpectedEnemyStats(
          health: 70,
          speed: 66,
          baseDamage: 1,
          goldReward: 12,
          traits: {EnemyTrait.armored},
          armorReduction: 0.30,
        ),
        EnemyArchetype.shieldedDrone: _ExpectedEnemyStats(
          health: 48,
          speed: 78,
          baseDamage: 1,
          goldReward: 12,
          traits: {EnemyTrait.shielded},
          shieldHealth: 35,
        ),
        EnemyArchetype.swarmDrone: _ExpectedEnemyStats(
          health: 22,
          speed: 100,
          baseDamage: 1,
          goldReward: 5,
          traits: {EnemyTrait.swarm},
        ),
        EnemyArchetype.regenDrone: _ExpectedEnemyStats(
          health: 78,
          speed: 72,
          baseDamage: 1,
          goldReward: 14,
          traits: {EnemyTrait.regen},
          regenPerSecond: 2.5,
        ),
        EnemyArchetype.heavyDrone: _ExpectedEnemyStats(
          health: 150,
          speed: 58,
          baseDamage: 2,
          goldReward: 18,
          traits: {EnemyTrait.heavy},
        ),
        EnemyArchetype.armoredHeavyDrone: _ExpectedEnemyStats(
          health: 175,
          speed: 54,
          baseDamage: 2,
          goldReward: 22,
          traits: {EnemyTrait.armored, EnemyTrait.heavy},
          armorReduction: 0.35,
        ),
        EnemyArchetype.regenHeavyDrone: _ExpectedEnemyStats(
          health: 190,
          speed: 54,
          baseDamage: 3,
          goldReward: 25,
          traits: {EnemyTrait.regen, EnemyTrait.heavy},
          regenPerSecond: 3.0,
        ),
      };

      for (final entry in expectedArchetypes.entries) {
        final stats = GameBalance.enemyArchetype(entry.key);

        expect(stats.health, entry.value.health);
        expect(stats.speed, entry.value.speed);
        expect(stats.baseDamage, entry.value.baseDamage);
        expect(stats.goldReward, entry.value.goldReward);
        expect(stats.traits, entry.value.traits);
        expect(stats.shieldHealth, entry.value.shieldHealth);
        expect(stats.armorReduction, entry.value.armorReduction);
        expect(stats.regenPerSecond, entry.value.regenPerSecond);
        for (final trait in EnemyTrait.values) {
          expect(stats.hasTrait(trait), entry.value.traits.contains(trait));
        }
      }
    });

    test(
      'defines eight waves with approved enemy counts and clear bonuses',
      () {
        const expectedWaves = [
          _ExpectedWave(enemyCount: 8, clearBonus: 30),
          _ExpectedWave(enemyCount: 10, clearBonus: 40),
          _ExpectedWave(enemyCount: 14, clearBonus: 50),
          _ExpectedWave(enemyCount: 16, clearBonus: 65),
          _ExpectedWave(enemyCount: 24, clearBonus: 80),
          _ExpectedWave(enemyCount: 22, clearBonus: 95),
          _ExpectedWave(enemyCount: 28, clearBonus: 115),
          _ExpectedWave(enemyCount: 47, clearBonus: 0),
        ];

        expect(GameBalance.waves, hasLength(expectedWaves.length));
        for (final (index, expected) in expectedWaves.indexed) {
          final wave = GameBalance.waves[index];

          expect(wave.enemyCount, expected.enemyCount);
          expect(wave.clearBonus, expected.clearBonus);
        }
      },
    );

    test('defines the approved wave groups and spawn intervals', () {
      const expectedWaves = [
        [_ExpectedWaveGroup(EnemyArchetype.basicDrone, 8, 0.85)],
        [
          _ExpectedWaveGroup(EnemyArchetype.basicDrone, 8, 0.85),
          _ExpectedWaveGroup(EnemyArchetype.armoredDrone, 2, 1.00),
        ],
        [
          _ExpectedWaveGroup(EnemyArchetype.basicDrone, 10, 0.85),
          _ExpectedWaveGroup(EnemyArchetype.shieldedDrone, 4, 0.90),
        ],
        [
          _ExpectedWaveGroup(EnemyArchetype.basicDrone, 8, 0.85),
          _ExpectedWaveGroup(EnemyArchetype.armoredDrone, 4, 1.00),
          _ExpectedWaveGroup(EnemyArchetype.shieldedDrone, 4, 0.90),
        ],
        [
          _ExpectedWaveGroup(EnemyArchetype.swarmDrone, 20, 0.35),
          _ExpectedWaveGroup(EnemyArchetype.heavyDrone, 4, 1.20),
        ],
        [
          _ExpectedWaveGroup(EnemyArchetype.shieldedDrone, 10, 0.90),
          _ExpectedWaveGroup(EnemyArchetype.regenDrone, 6, 1.00),
          _ExpectedWaveGroup(EnemyArchetype.swarmDrone, 6, 0.35),
        ],
        [
          _ExpectedWaveGroup(EnemyArchetype.armoredHeavyDrone, 8, 1.25),
          _ExpectedWaveGroup(EnemyArchetype.shieldedDrone, 8, 0.90),
          _ExpectedWaveGroup(EnemyArchetype.swarmDrone, 12, 0.35),
        ],
        [
          _ExpectedWaveGroup(EnemyArchetype.basicEliteDrone, 8, 0.75),
          _ExpectedWaveGroup(EnemyArchetype.shieldedDrone, 8, 0.90),
          _ExpectedWaveGroup(EnemyArchetype.armoredDrone, 8, 1.00),
          _ExpectedWaveGroup(EnemyArchetype.swarmDrone, 18, 0.35),
          _ExpectedWaveGroup(EnemyArchetype.regenHeavyDrone, 4, 1.30),
          _ExpectedWaveGroup.boss(GameBalance.relayBreaker, 1, 2.5),
        ],
      ];

      expect(GameBalance.waves, hasLength(expectedWaves.length));
      for (final (waveIndex, expectedGroups) in expectedWaves.indexed) {
        final wave = GameBalance.waves[waveIndex];

        expect(wave.groups, hasLength(expectedGroups.length));
        for (final (groupIndex, expectedGroup) in expectedGroups.indexed) {
          final group = wave.groups[groupIndex];

          expect(group.enemyCount, expectedGroup.enemyCount);
          if (expectedGroup.boss != null) {
            expect(group.enemyStats, expectedGroup.boss);
            expect(group.initialDelay, expectedGroup.initialDelay);
          } else {
            final enemyStats = GameBalance.enemyArchetype(
              expectedGroup.archetype,
            );
            expect(group.enemyStats, enemyStats);
            expect(group.spawnInterval, expectedGroup.spawnInterval);
            expect(group.initialDelay, 0);
          }
        }
      }

      expect(
        GameBalance.waves[7].groups.any(
          (group) => group.enemyStats.hasTrait(EnemyTrait.swarm),
        ),
        isTrue,
      );
    });

    test('builds a preview for a multi-group baseline wave', () {
      final wave = GameBalance.waves[4];
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: 5,
        missionWaveTotal: 8,
        unlockedTowerTypes: const [
          TowerType.laser,
          TowerType.rocket,
          TowerType.cryo,
          TowerType.railgun,
          TowerType.ionChain,
          TowerType.nanite,
          TowerType.gravityWell,
        ],
        effectiveClearBonus: wave.clearBonus,
      );

      expect(preview.waveNumber, 5);
      expect(preview.missionWaveTotal, 8);
      expect(preview.clearBonus, 80);
      expect(
        preview.groups.map(
          (group) => '${group.enemyCount} ${group.label(englishL10n)}',
        ),
        ['20 Crawlers', '4 Brutes'],
      );
      expect(preview.traits.toList(), [EnemyTrait.swarm, EnemyTrait.heavy]);
      expect(preview.recommendedTowerTypes, [
        TowerType.rocket,
        TowerType.cryo,
        TowerType.gravityWell,
      ]);
    });

    test('filters wave preview recommendations to unlocked towers', () {
      final wave = GameBalance.waves[4];
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: 5,
        missionWaveTotal: 8,
        unlockedTowerTypes: const [TowerType.laser, TowerType.rocket],
        effectiveClearBonus: wave.clearBonus,
      );

      expect(preview.recommendedTowerTypes, [TowerType.rocket]);
    });

    test('labels every approved enemy archetype in wave previews', () {
      const expectedLabels = {
        EnemyArchetype.basicDrone: 'Walkers',
        EnemyArchetype.basicEliteDrone: 'Elite Walkers',
        EnemyArchetype.armoredDrone: 'Scrap-plated Walkers',
        EnemyArchetype.shieldedDrone: 'Ice-shelled Walkers',
        EnemyArchetype.swarmDrone: 'Crawlers',
        EnemyArchetype.regenDrone: 'Regrowing Walkers',
        EnemyArchetype.heavyDrone: 'Brutes',
        EnemyArchetype.armoredHeavyDrone: 'Scrap-plated Brutes',
        EnemyArchetype.regenHeavyDrone: 'Regrowing Brutes',
      };

      for (final entry in expectedLabels.entries) {
        final wave = WaveDefinition(
          groups: [
            WaveGroup(
              enemyCount: 1,
              enemyStats: GameBalance.enemyArchetype(entry.key),
            ),
          ],
          clearBonus: 0,
        );
        final preview = GameBalance.wavePreview(
          wave: wave,
          waveNumber: 1,
          missionWaveTotal: 1,
          unlockedTowerTypes: const [],
          effectiveClearBonus: wave.clearBonus,
        );

        expect(preview.groups.single.label(englishL10n), entry.value);
      }
    });

    test(
      'falls back to the generic Frostbitten label for custom enemy stats',
      () {
        const wave = WaveDefinition(
          groups: [
            WaveGroup(
              enemyCount: 3,
              enemyStats: EnemyStats(
                health: 111,
                speed: 42,
                baseDamage: 2,
                goldReward: 9,
                traits: {EnemyTrait.shielded, EnemyTrait.armored},
                shieldHealth: 10,
                armorReduction: 0.1,
              ),
            ),
          ],
          clearBonus: 12,
        );
        final preview = GameBalance.wavePreview(
          wave: wave,
          waveNumber: 1,
          missionWaveTotal: 1,
          unlockedTowerTypes: const [],
          effectiveClearBonus: wave.clearBonus,
        );

        expect(preview.groups.single.label(englishL10n), 'Frostbitten');
        expect(preview.groups.single.traits.toList(), [
          EnemyTrait.armored,
          EnemyTrait.shielded,
        ]);
        expect(preview.traits.toList(), [
          EnemyTrait.armored,
          EnemyTrait.shielded,
        ]);
        expect(preview.recommendedTowerTypes, isEmpty);
      },
    );

    test('builds an empty wave preview without filler text data', () {
      const wave = WaveDefinition(groups: [], clearBonus: 0);
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: 1,
        missionWaveTotal: 1,
        unlockedTowerTypes: const [TowerType.laser],
        effectiveClearBonus: wave.clearBonus,
      );

      expect(preview.groups, isEmpty);
      expect(preview.traits, isEmpty);
      expect(preview.clearBonus, 0);
      expect(preview.recommendedTowerTypes, isEmpty);
    });

    test('wave preview collections cannot be mutated', () {
      final wave = GameBalance.waves.first;
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: 1,
        missionWaveTotal: 8,
        unlockedTowerTypes: const [TowerType.laser],
        effectiveClearBonus: wave.clearBonus,
      );

      expect(
        () => preview.groups.add(
          WavePreviewGroup(
            enemyCount: 1,
            archetype: EnemyArchetype.basicDrone,
            traits: const {},
          ),
        ),
        throwsUnsupportedError,
      );
      expect(
        () => preview.traits.add(EnemyTrait.heavy),
        throwsUnsupportedError,
      );
      expect(
        () => preview.recommendedTowerTypes.add(TowerType.rocket),
        throwsUnsupportedError,
      );
    });

    test('keeps wave compatibility getters backed by the first group', () {
      final wave = GameBalance.waves[1];
      final firstGroup = wave.groups.first;

      expect(wave.enemyCount, 10);
      expect(wave.enemyStats, firstGroup.enemyStats);
      expect(wave.spawnInterval, firstGroup.spawnInterval);
    });

    test('rejects invalid tower stat requests', () {
      expect(
        () => GameBalance.towerStats(TowerType.laser, level: 0),
        throwsArgumentError,
      );
      expect(
        () => GameBalance.towerStats(TowerType.laser, level: 3),
        throwsArgumentError,
      );
      expect(
        () => GameBalance.towerStats(
          TowerType.laser,
          level: 3,
          specialization: TowerSpecialization.siegeRocket,
        ),
        throwsArgumentError,
      );
      expect(
        () => GameBalance.towerStats(
          TowerType.laser,
          level: 1,
          specialization: TowerSpecialization.pulseLaser,
        ),
        throwsArgumentError,
      );
      expect(
        () => GameBalance.towerStats(
          TowerType.laser,
          level: 2,
          specialization: TowerSpecialization.pulseLaser,
        ),
        throwsArgumentError,
      );
    });

    test('refundValue returns 70 percent of invested gold, truncated', () {
      // Level 1 base values.
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.haruto,
            position: GridPosition(0, 0),
          ),
        ),
        35,
      );
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.mio,
            position: GridPosition(0, 0),
          ),
        ),
        56,
      );
      // Float regression: 90 * 0.7 floors to 62; integer math yields 63.
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.shiori,
            position: GridPosition(0, 0),
          ),
        ),
        63,
      );

      // Level 2 adds the upgrade cost.
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.haruto,
            position: GridPosition(0, 0),
            level: 2,
          ),
        ),
        84,
      );

      // Level 3 specialized adds the specialization cost.
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.haruto,
            position: GridPosition(0, 0),
            level: 3,
          ),
        ),
        168,
      );
      // Float regression: 330 total -> 231 (not 230).
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.akane,
            position: GridPosition(0, 0),
            level: 3,
          ),
        ),
        231,
      );
      // Truncation: 415 * 70 ~/ 100 = 290 (the .5 is dropped).
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.kaito,
            position: GridPosition(0, 0),
            level: 3,
          ),
        ),
        290,
      );
      // DroneBay is the largest investment in the game (540 total).
      expect(
        GameBalance.refundValue(
          const PlacedTower(
            id: 1,
            character: Character.tetsuo,
            position: GridPosition(0, 0),
            level: 3,
          ),
        ),
        378,
      );
    });

    test('cluster rocket burst radius stays within its splash radius', () {
      const tower = PlacedTower(
        id: 1,
        character: Character.mio,
        position: GridPosition(0, 0),
        level: 3,
      );

      // Guards the assumption that the normal splash visual covers the full
      // area affected by cluster bursts, so no second burst VFX path is
      // needed. The guarantee must hold on session-resolved stats, not just
      // base tuning: run modules scale splashRadius at resolve time while
      // clusterBurstRadius is never adjusted.
      final moduleSets = <Iterable<RunModuleId>>[
        const <RunModuleId>[],
        for (final module in runModuleCatalog) [module.id],
        runModuleCatalog.map((module) => module.id),
      ];
      for (final modules in moduleSets) {
        final resolved = TowerStatsResolver.resolve(tower, runModules: modules);
        expect(
          resolved.clusterBurstRadius,
          lessThanOrEqualTo(resolved.splashRadius),
          reason:
              'fails with run modules: '
              '${modules.map((m) => m.name).join(', ')}',
        );
      }
    });
  });

  group('TowerStats.copyWith', () {
    test('overrides damage and slowDuration only', () {
      final base = GameBalance.towerStats(TowerType.laser, level: 1);
      final tuned = base.copyWith(damage: base.damage * 1.10);
      expect(tuned.damage, closeTo(base.damage * 1.10, 1e-9));
      expect(tuned.slowDuration, base.slowDuration);
      expect(tuned.range, base.range);
      expect(tuned.cost, base.cost);
    });

    test('overrides slowDuration only', () {
      final base = GameBalance.towerStats(TowerType.cryo, level: 1);
      final cooled = base.copyWith(slowDuration: base.slowDuration + 0.30);
      expect(cooled.slowDuration, closeTo(base.slowDuration + 0.30, 1e-9));
      expect(cooled.damage, base.damage);
    });

    test('overrides gravity field dimensions only', () {
      final base = GameBalance.towerStats(TowerType.gravityWell, level: 1);
      final amplified = base.copyWith(
        fieldRadius: base.fieldRadius * 1.20,
        fieldDuration: base.fieldDuration * 1.25,
      );

      expect(amplified.fieldRadius, closeTo(base.fieldRadius * 1.20, 1e-9));
      expect(amplified.fieldDuration, closeTo(base.fieldDuration * 1.25, 1e-9));
      expect(amplified.fieldTickInterval, base.fieldTickInterval);
      expect(amplified.range, base.range);
      expect(amplified.damage, base.damage);
      expect(amplified.slowDuration, base.slowDuration);
    });

    test('overrides chain and pierce counts only', () {
      final base = GameBalance.towerStats(TowerType.ionChain, level: 1);
      final tuned = base.copyWith(
        chainCount: base.chainCount + 1,
        pierceCount: base.pierceCount + 1,
      );

      expect(tuned.chainCount, base.chainCount + 1);
      expect(tuned.pierceCount, base.pierceCount + 1);
      expect(tuned.chainRange, base.chainRange);
      expect(tuned.chainFalloff, base.chainFalloff);
      expect(tuned.pierceWidth, base.pierceWidth);
      expect(tuned.damage, base.damage);
      expect(tuned.range, base.range);
      expect(tuned.fireInterval, base.fireInterval);
      expect(tuned.cost, base.cost);
    });
  });

  group('SummonMechanic', () {
    test('rejects non-positive interval', () {
      expect(
        () => SummonMechanic(
          interval: 0,
          minionStats: const EnemyStats(
            health: 1,
            speed: 1,
            baseDamage: 1,
            goldReward: 1,
          ),
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('rejects negative firstDelay and non-positive count', () {
      const stats = EnemyStats(
        health: 1,
        speed: 1,
        baseDamage: 1,
        goldReward: 1,
      );
      expect(
        () => SummonMechanic(interval: 1, minionStats: stats, firstDelay: -1),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => SummonMechanic(interval: 1, minionStats: stats, count: 0),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('BossDefinition constants', () {
    test('defines seven bosses in stage order', () {
      expect(GameBalance.bosses, hasLength(7));
      expect(GameBalance.bosses.map((b) => b.sprite), BossSprite.values);
    });

    test('only the Gatebreaker has a summon mechanic', () {
      final summoners = GameBalance.bosses.where(
        (b) => b.summonMechanic != null,
      );
      expect(summoners, hasLength(1));
      expect(summoners.single.name(englishL10n), 'Gatebreaker');
    });

    test('Relay Breaker pairs shield and armor with their traits', () {
      final boss = GameBalance.relayBreaker;
      expect(boss.shieldHealth, greaterThan(0));
      expect(boss.traits, contains(EnemyTrait.shielded));
      expect(boss.traits, contains(EnemyTrait.armored));
      expect(boss.traits, contains(EnemyTrait.heavy));
    });

    test('every defense is paired with its trait', () {
      for (final boss in GameBalance.bosses) {
        if (boss.shieldHealth > 0) {
          expect(
            boss.traits,
            contains(EnemyTrait.shielded),
            reason:
                '${boss.name(englishL10n)} has shield without shielded trait',
          );
        }
        if (boss.armorReduction > 0) {
          expect(
            boss.traits,
            contains(EnemyTrait.armored),
            reason: '${boss.name(englishL10n)} has armor without armored trait',
          );
        }
        if (boss.regenPerSecond > 0) {
          expect(
            boss.traits,
            contains(EnemyTrait.regen),
            reason: '${boss.name(englishL10n)} has regen without regen trait',
          );
        }
      }
    });

    test('Relay Breaker summons basic drones', () {
      final minionStats = GameBalance.relayBreaker.summonMechanic!.minionStats;
      expect(
        minionStats,
        same(GameBalance.enemyArchetype(EnemyArchetype.basicDrone)),
      );
    });

    test('wave preview labels a boss by name and carries its identity', () {
      final wave = WaveDefinition(
        groups: [
          WaveGroup(enemyCount: 1, enemyStats: GameBalance.relayBreaker),
        ],
        clearBonus: 0,
      );
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: 8,
        missionWaveTotal: 8,
        unlockedTowerTypes: const [],
        effectiveClearBonus: wave.clearBonus,
      );
      expect(preview.groups.last.label(englishL10n), 'Gatebreaker');
      expect(preview.groups.last.boss, same(GameBalance.relayBreaker));
      expect(preview.bossGroups.map((g) => g.boss), [GameBalance.relayBreaker]);
    });

    test('every boss preview group carries its own boss identity', () {
      for (final boss in GameBalance.bosses) {
        final preview = GameBalance.wavePreview(
          wave: WaveDefinition(
            groups: [WaveGroup(enemyCount: 1, enemyStats: boss)],
            clearBonus: 0,
          ),
          waveNumber: 8,
          missionWaveTotal: 8,
          unlockedTowerTypes: const [],
          effectiveClearBonus: 0,
        );
        expect(
          preview.groups.single.boss,
          same(boss),
          reason: boss.name(englishL10n),
        );
        expect(
          preview.bossGroups.single.label(englishL10n),
          boss.name(englishL10n),
          reason: boss.name(englishL10n),
        );
      }
    });

    test('an ordinary group carries no boss', () {
      final group = WavePreviewGroup(
        enemyCount: 6,
        archetype: EnemyArchetype.basicDrone,
        traits: const {},
      );
      final preview = WavePreview(
        waveNumber: 4,
        missionWaveTotal: 8,
        groups: [group],
        traits: const {},
        clearBonus: 0,
        recommendedTowerTypes: const [],
      );
      expect(group.boss, isNull);
      expect(preview.bossGroups, isEmpty);
    });

    test('a group carrying a boss definition resolves as a boss', () {
      final group = WavePreviewGroup(
        enemyCount: 1,
        traits: const {},
        boss: GameBalance.swarmQueen,
      );
      final preview = WavePreview(
        waveNumber: 8,
        missionWaveTotal: 8,
        groups: [group],
        traits: const {},
        clearBonus: 0,
        recommendedTowerTypes: const [],
      );
      expect(preview.bossGroups.single, same(group));
    });
  });

  group('Scanner recommendations for mixed waves', () {
    /// Pinned copy of the trait→answer table inside GameBalance (private
    /// there): the sweep checks that every trait the squad can answer gets
    /// an answer in the advice, so it needs the same mapping.
    const answersForTrait = <EnemyTrait, Set<TowerType>>{
      EnemyTrait.armored: {TowerType.rocket, TowerType.railgun},
      EnemyTrait.shielded: {TowerType.ionChain},
      EnemyTrait.swarm: {
        TowerType.rocket,
        TowerType.cryo,
        TowerType.gravityWell,
      },
      EnemyTrait.regen: {TowerType.laser, TowerType.ionChain, TowerType.nanite},
      EnemyTrait.heavy: {TowerType.rocket, TowerType.railgun},
    };

    /// The catalog enemy carrying only [trait], so a trait mix becomes one
    /// single-trait group per trait.
    const archetypeForTrait = <EnemyTrait, EnemyArchetype>{
      EnemyTrait.armored: EnemyArchetype.armoredDrone,
      EnemyTrait.shielded: EnemyArchetype.shieldedDrone,
      EnemyTrait.swarm: EnemyArchetype.swarmDrone,
      EnemyTrait.regen: EnemyArchetype.regenDrone,
      EnemyTrait.heavy: EnemyArchetype.heavyDrone,
    };

    /// Every non-empty squad style set — 2^8 − 1 = 255 combinations.
    final towerSets = <List<TowerType>>[
      for (var mask = 1; mask < (1 << TowerType.values.length); mask += 1)
        [
          for (var bit = 0; bit < TowerType.values.length; bit += 1)
            if (mask & (1 << bit) != 0) TowerType.values[bit],
        ],
    ];

    /// Every non-empty enemy-trait mix — 2^5 − 1 = 31 combinations.
    final traitMixes = <List<EnemyTrait>>[
      for (var mask = 1; mask < (1 << EnemyTrait.values.length); mask += 1)
        [
          for (var bit = 0; bit < EnemyTrait.values.length; bit += 1)
            if (mask & (1 << bit) != 0) EnemyTrait.values[bit],
        ],
    ];

    /// Each mix as a wave with one single-trait group per trait, spawning
    /// in reverse trait order so regrowth precedes ice shells — the advice
    /// must not depend on spawn order. The last wave keeps regrowth before
    /// ice shells with uneven group sizes, swarm and heavy crowding the
    /// three advice slots.
    final traitMixWaves = <(String, WaveDefinition)>[
      for (final traits in traitMixes)
        (
          'mix ${traits.map((trait) => trait.name).join('+')}',
          WaveDefinition(
            groups: [
              for (final trait in traits.reversed)
                WaveGroup(
                  enemyCount: 1,
                  enemyStats: GameBalance.enemyArchetype(
                    archetypeForTrait[trait]!,
                  ),
                ),
            ],
            clearBonus: 0,
          ),
        ),
      (
        'regrowth before ice shells',
        WaveDefinition(
          groups: [
            WaveGroup(
              enemyCount: 2,
              enemyStats: GameBalance.enemyArchetype(EnemyArchetype.regenDrone),
            ),
            WaveGroup(
              enemyCount: 2,
              enemyStats: GameBalance.enemyArchetype(
                EnemyArchetype.shieldedDrone,
              ),
            ),
            WaveGroup(
              enemyCount: 6,
              enemyStats: GameBalance.enemyArchetype(EnemyArchetype.swarmDrone),
            ),
            WaveGroup(
              enemyCount: 1,
              enemyStats: GameBalance.enemyArchetype(EnemyArchetype.heavyDrone),
            ),
          ],
          clearBonus: 0,
        ),
      ),
    ];

    void expectAdviceCoversTraits({
      required String label,
      required WaveDefinition wave,
      required List<TowerType> unlockedTowerTypes,
    }) {
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: 1,
        missionWaveTotal: null,
        unlockedTowerTypes: unlockedTowerTypes,
        effectiveClearBonus: wave.clearBonus,
      );
      final recommended = preview.recommendedTowerTypes;
      expect(
        recommended.length,
        lessThanOrEqualTo(3),
        reason: '$label lists ${recommended.length} styles',
      );
      for (final trait in preview.traits) {
        final answers = answersForTrait[trait]!;
        if (!unlockedTowerTypes.any(answers.contains)) {
          continue;
        }
        expect(
          recommended.any(answers.contains),
          isTrue,
          reason:
              '$label: the squad can answer ${trait.name} '
              '(${unlockedTowerTypes.map((t) => t.name).join(', ')}) '
              'but the advice is '
              '${recommended.map((t) => t.name).join(', ')}',
        );
      }
    }

    test('every campaign wave gets advice answering each trait the squad can '
        'answer', () {
      for (final stage in OrionCampaign.stages) {
        for (
          var waveIndex = 0;
          waveIndex < stage.waves.length;
          waveIndex += 1
        ) {
          final wave = stage.waves[waveIndex];
          for (final unlockedTowerTypes in towerSets) {
            expectAdviceCoversTraits(
              label: '${stage.id} wave ${waveIndex + 1}',
              wave: wave,
              unlockedTowerTypes: unlockedTowerTypes,
            );
          }
        }
      }
    });

    test('every enemy-trait mix gets advice answering each trait the squad can '
        'answer', () {
      for (final (label, wave) in traitMixWaves) {
        for (final unlockedTowerTypes in towerSets) {
          expectAdviceCoversTraits(
            label: label,
            wave: wave,
            unlockedTowerTypes: unlockedTowerTypes,
          );
        }
      }
    });
  });

  group('Shipped campaign catalog labels', () {
    /// Every preview label a shipped wave may produce: the nine catalog
    /// archetype labels plus the seven boss names. Anything else — in
    /// particular the generic Frostbitten fallback — means authored content
    /// lost its explicit label.
    final shippedLabels = <String>{
      for (final a in EnemyArchetype.values) a.label(englishL10n),
      for (final b in GameBalance.bosses) b.name(englishL10n),
    };

    test('every shipped wave group previews an exact catalog label', () {
      final labels = <String>{};
      for (final stage in OrionCampaign.stages) {
        for (var w = 0; w < stage.waves.length; w += 1) {
          final preview = GameBalance.wavePreview(
            wave: stage.waves[w],
            waveNumber: w + 1,
            missionWaveTotal: stage.waves.length,
            unlockedTowerTypes: const [],
            effectiveClearBonus: stage.waves[w].clearBonus,
          );
          for (final group in preview.groups) {
            labels.add(group.label(englishL10n));
            expect(
              shippedLabels,
              contains(group.label(englishL10n)),
              reason: '${stage.id} wave ${w + 1}',
            );
            expect(
              group.label(englishL10n),
              isNot('Frostbitten'),
              reason: '${stage.id} wave ${w + 1} fell back to the generic',
            );
          }
        }
      }
      // The sweep itself must cover the whole vocabulary, not a subset.
      expect(labels, containsAll(shippedLabels));
      expect(labels, shippedLabels.toSet());
    });

    test('each authored group previews the exact label its stats own', () {
      // Independent of _enemyLabelForStats's identity switch: the expected
      // label is derived here from the archetype table and a pinned
      // boss-sprite table, so swapping two valid labels inside the
      // projection cannot pass.
      const bossNames = <BossSprite, String>{
        BossSprite.relayBreaker: 'Gatebreaker',
        BossSprite.shieldMatriarch: 'Rime Matriarch',
        BossSprite.swarmQueen: 'Brood Mother',
        BossSprite.armoredExcavator: 'Scrap Colossus',
        BossSprite.regenWarden: 'Thawless Warden',
        BossSprite.siegeCarrier: 'Corpse Hauler',
        BossSprite.singularityCore: 'The Frost Heart',
      };
      final archetypeLabels = <EnemyStats, String>{
        for (final a in EnemyArchetype.values)
          GameBalance.enemyArchetype(a): a.label(englishL10n),
      };
      expect(archetypeLabels, hasLength(EnemyArchetype.values.length));

      for (final stage in OrionCampaign.stages) {
        for (var w = 0; w < stage.waves.length; w += 1) {
          final wave = stage.waves[w];
          final preview = GameBalance.wavePreview(
            wave: wave,
            waveNumber: w + 1,
            missionWaveTotal: stage.waves.length,
            unlockedTowerTypes: const [],
            effectiveClearBonus: wave.clearBonus,
          );
          expect(preview.groups, hasLength(wave.groups.length));
          for (var g = 0; g < wave.groups.length; g += 1) {
            final stats = wave.groups[g].enemyStats;
            final expected = stats is BossDefinition
                ? bossNames[stats.sprite]
                : archetypeLabels[stats];
            expect(
              expected,
              isNotNull,
              reason:
                  '${stage.id} wave ${w + 1} group $g: stats off the '
                  'authored catalog',
            );
            expect(
              preview.groups[g].label(englishL10n),
              expected,
              reason: '${stage.id} wave ${w + 1} group $g',
            );
          }
        }
      }
    });

    test('pins the authored stage presentation table', () {
      // The complete §2 table — id, name, compact map label and
      // description — pinned literally per stage, so renaming one route
      // cannot slip through a membership check.
      const table = <String, (String, String, String)>{
        'outpost-alpha': (
          'Ember Road',
          'Ember',
          'First patrol on the road to the Hearth.',
        ),
        'nebula-relay': (
          'Frozen Rail Yard',
          'Rail Yard',
          'Ice-shelled walkers advance through a curved rail approach.',
        ),
        'salvage-rift': (
          'Sunken Depot',
          'Depot',
          'Optional supply patrol through fast crawlers.',
        ),
        'asteroid-foundry': (
          'Dead Foundry',
          'Foundry',
          'Scrap-plated enemies cross a long industrial road.',
        ),
        'aurora-gate': (
          'Aurora Gate',
          'Gate',
          'Ice-shelled and regrowing Frostbitten test different defenses.',
        ),
        'void-bastion': (
          'White Bastion',
          'Bastion',
          'Optional fortress route crowded with brutes.',
        ),
        'singularity-core': (
          'The Cold Heart',
          'Cold Heart',
          'Final patrol confronts every Frostbitten threat.',
        ),
      };
      expect(
        OrionCampaign.stages.map((s) => s.id).toList(),
        table.keys.toList(),
        reason: 'the seven authored routes, in campaign order',
      );
      for (final stage in OrionCampaign.stages) {
        final (name, mapLabel, description) = table[stage.id]!;
        expect(stage.name(englishL10n), name, reason: '${stage.id} name');
        expect(
          stage.mapLabel(englishL10n),
          mapLabel,
          reason: '${stage.id} map label',
        );
        expect(
          stage.description(englishL10n),
          description,
          reason: '${stage.id} description',
        );
      }
    });
  });

  group('Character scaling constants', () {
    test('rank multipliers match the approved initial values', () {
      expect(GameBalance.characterRankMultipliers, {
        CharacterRank.e: 1.0,
        CharacterRank.d: 1.2,
        CharacterRank.c: 1.4,
        CharacterRank.b: 1.6,
        CharacterRank.a: 1.8,
        CharacterRank.s: 2.0,
      });
    });

    test('level growth is 5 percent per level above 1, capped at 40', () {
      expect(GameBalance.characterLevelGrowthPerLevel, 0.05);
      expect(GameBalance.characterMaxLevel, 40);
    });

    test('characterScalingFactor combines rank and level additively', () {
      expect(GameBalance.characterScalingFactor(CharacterRank.e, 1), 1.0);
      expect(GameBalance.characterScalingFactor(CharacterRank.e, 2), 1.05);
      expect(
        GameBalance.characterScalingFactor(CharacterRank.e, 40),
        closeTo(2.95, 1e-9),
      );
      expect(GameBalance.characterScalingFactor(CharacterRank.s, 1), 2.0);
      expect(
        GameBalance.characterScalingFactor(CharacterRank.s, 40),
        closeTo(5.9, 1e-9),
      );
      expect(
        GameBalance.characterScalingFactor(CharacterRank.b, 20),
        closeTo(1.6 * 1.95, 1e-9),
      );
    });

    test('level growth adds a flat base step instead of compounding', () {
      final at3 = GameBalance.characterScalingFactor(CharacterRank.s, 3);
      expect(at3, closeTo(2.0 * 1.10, 1e-9));
      expect(at3, isNot(closeTo(2.0 * 1.05 * 1.05, 1e-9)));
    });

    test('characterScalingFactor clamps level to 1-40', () {
      expect(
        GameBalance.characterScalingFactor(CharacterRank.b, 0),
        GameBalance.characterScalingFactor(CharacterRank.b, 1),
      );
      expect(
        GameBalance.characterScalingFactor(CharacterRank.b, 41),
        GameBalance.characterScalingFactor(CharacterRank.b, 40),
      );
    });
  });

  group('Scrip economy', () {
    test('levelUpCost follows the approved price curve', () {
      expect(GameBalance.levelUpCost(1), 60);
      expect(GameBalance.levelUpCost(2), 100);
      expect(GameBalance.levelUpCost(4), 180);
      expect(GameBalance.levelUpCost(39), 60 + 40 * 38);
    });

    test('levelUpCost stops at the cap and out-of-band levels', () {
      expect(GameBalance.characterMaxLevel, 40);
      expect(GameBalance.levelUpCost(GameBalance.characterMaxLevel), isNull);
      expect(
        GameBalance.levelUpCost(GameBalance.characterMaxLevel + 1),
        isNull,
      );
      expect(GameBalance.levelUpCost(0), isNull);
      expect(GameBalance.levelUpCost(-1), isNull);
    });

    test('battleLevelUpCost charges 100 gold per current level', () {
      expect(GameBalance.battleLevelUpCost(1), 100);
      expect(GameBalance.battleLevelUpCost(5), 500);
      expect(GameBalance.battleLevelUpCost(10), 1000);
      expect(GameBalance.battleLevelUpCost(39), 3900);
    });

    test('battleLevelUpCost stops at the cap and out-of-band levels', () {
      expect(GameBalance.battleLevelUpCost(40), isNull);
      expect(GameBalance.battleLevelUpCost(41), isNull);
      expect(GameBalance.battleLevelUpCost(0), isNull);
    });

    test('flare pull price matches the approved design', () {
      expect(GameBalance.flareCost, 100);
      expect(GameBalance.flareCost * 10, 1000);
    });

    test('flare rank weights match the approved table and sum to 10,000', () {
      expect(GameBalance.flareRankWeights, {
        CharacterRank.e: 6740,
        CharacterRank.d: 2000,
        CharacterRank.c: 1000,
        CharacterRank.b: 200,
        CharacterRank.a: 50,
        CharacterRank.s: 10,
      });
      expect(
        GameBalance.flareRankWeights.values.fold<int>(
          0,
          (sum, weight) => sum + weight,
        ),
        10000,
      );
    });

    test('flare duplicate refunds match the approved table', () {
      expect(GameBalance.flareDuplicateScripRefund, {
        CharacterRank.e: 10,
        CharacterRank.d: 25,
        CharacterRank.c: 60,
        CharacterRank.b: 200,
        CharacterRank.a: 600,
        CharacterRank.s: 2000,
      });
    });

    test('scrip medal payout percentages match the approved design', () {
      expect(GameBalance.scripMedalPercentClear, 100);
      expect(GameBalance.scripMedalPercentSilver, 125);
      expect(GameBalance.scripMedalPercentGold, 150);
    });
  });

  group('TowerStats.scaleDamageChannels', () {
    test('scales damage, corrosion and drone channels together', () {
      final base = GameBalance.towerStats(TowerType.nanite, level: 2);
      final scaled = base.scaleDamageChannels(1.5);

      expect(scaled.damage, closeTo(base.damage * 1.5, 1e-9));
      expect(
        scaled.corrosionDamagePerSecond,
        closeTo(base.corrosionDamagePerSecond * 1.5, 1e-9),
      );
      expect(scaled.droneDamage, closeTo(base.droneDamage * 1.5, 1e-9));
    });

    test('leaves every non-damage channel and all costs untouched', () {
      final base = GameBalance.towerStats(
        TowerType.droneBay,
        level: 3,
        specialization: TowerSpecialization.interceptorBay,
      );
      final scaled = base.scaleDamageChannels(2.0);

      expect(scaled.range, base.range);
      expect(scaled.fireInterval, base.fireInterval);
      expect(scaled.projectileSpeed, base.projectileSpeed);
      expect(scaled.splashRadius, base.splashRadius);
      expect(scaled.slowMultiplier, base.slowMultiplier);
      expect(scaled.slowDuration, base.slowDuration);
      expect(scaled.pierceCount, base.pierceCount);
      expect(scaled.chainCount, base.chainCount);
      expect(scaled.corrosionDuration, base.corrosionDuration);
      expect(scaled.armorShred, base.armorShred);
      expect(scaled.fieldRadius, base.fieldRadius);
      expect(scaled.fieldDuration, base.fieldDuration);
      expect(scaled.droneCount, base.droneCount);
      expect(scaled.droneLifetime, base.droneLifetime);
      expect(scaled.droneAttackInterval, base.droneAttackInterval);
      expect(scaled.maxActiveDrones, base.maxActiveDrones);
      expect(scaled.cost, base.cost);
      expect(scaled.upgradeCost, base.upgradeCost);
      expect(scaled.specializationCost, base.specializationCost);
      expect(scaled.level, base.level);
      expect(scaled.type, base.type);
      expect(scaled.specialization, base.specialization);
    });
  });

  group('TowerStats.nextUpgradeCost', () {
    test('tier 1 returns the upgrade price', () {
      final stats = GameBalance.towerStats(TowerType.laser, level: 1);
      expect(stats.nextUpgradeCost, stats.upgradeCost);
    });

    test('tier 2 returns the signature price', () {
      final stats = GameBalance.towerStats(TowerType.laser, level: 2);
      expect(stats.nextUpgradeCost, stats.specializationCost);
    });

    test('tier 3 returns null', () {
      for (final specialization in GameBalance.specializationsFor(
        TowerType.laser,
      )) {
        final stats = GameBalance.towerStats(
          TowerType.laser,
          level: 3,
          specialization: specialization,
        );
        expect(stats.nextUpgradeCost, isNull);
      }
    });

    test('one getter prices both transitions for every style', () {
      for (final type in TowerType.values) {
        final tier1 = GameBalance.towerStats(type, level: 1);
        final tier2 = GameBalance.towerStats(type, level: 2);
        final tier3 = GameBalance.towerStats(
          type,
          level: 3,
          specialization: GameBalance.specializationsFor(type).first,
        );

        expect(tier1.nextUpgradeCost, tier1.upgradeCost, reason: type.name);
        expect(
          tier2.nextUpgradeCost,
          tier2.specializationCost,
          reason: type.name,
        );
        expect(tier3.nextUpgradeCost, isNull, reason: type.name);
      }
    });
  });
}

class _ExpectedTowerCosts {
  const _ExpectedTowerCosts({
    required this.cost,
    required this.upgradeCost,
    required this.specializationCost,
  });

  final int cost;
  final int upgradeCost;
  final int specializationCost;
}

class _ExpectedTowerStats {
  const _ExpectedTowerStats({
    required this.type,
    required this.level,
    this.specialization,
    required this.range,
    required this.damage,
    required this.fireInterval,
    required this.projectileSpeed,
    this.splashRadius = 0,
    this.slowMultiplier = 1,
    this.slowDuration = 0,
    this.pierceCount = 0,
    this.pierceWidth = 0,
    this.chainCount = 0,
    this.chainRange = 0,
    this.chainFalloff = 1,
    this.corrosionDamagePerSecond = 0,
    this.corrosionDuration = 0,
    this.armorShred = 0,
    this.fieldRadius = 0,
    this.fieldDuration = 0,
    this.fieldTickInterval = 0,
    this.droneCount = 0,
    this.droneLifetime = 0,
    this.droneDamage = 0,
    this.droneAttackInterval = 0,
    this.maxActiveDrones = 0,
    this.shieldDamageMultiplier = 1,
    this.armorDamageMultiplier = 1,
    this.slowedDamageMultiplier = 1,
    this.prismSplitDamageMultiplier = 0,
    this.prismSplitRange = 0,
    this.clusterBurstCount = 0,
    this.clusterBurstDamageMultiplier = 0,
    this.clusterBurstRadius = 0,
  });

  final TowerType type;
  final int level;
  final TowerSpecialization? specialization;
  final double range;
  final double damage;
  final double fireInterval;
  final double projectileSpeed;
  final double splashRadius;
  final double slowMultiplier;
  final double slowDuration;
  final int pierceCount;
  final double pierceWidth;
  final int chainCount;
  final double chainRange;
  final double chainFalloff;
  final double corrosionDamagePerSecond;
  final double corrosionDuration;
  final double armorShred;
  final double fieldRadius;
  final double fieldDuration;
  final double fieldTickInterval;
  final int droneCount;
  final double droneLifetime;
  final double droneDamage;
  final double droneAttackInterval;
  final int maxActiveDrones;
  final double shieldDamageMultiplier;
  final double armorDamageMultiplier;
  final double slowedDamageMultiplier;
  final double prismSplitDamageMultiplier;
  final double prismSplitRange;
  final int clusterBurstCount;
  final double clusterBurstDamageMultiplier;
  final double clusterBurstRadius;
}

class _ExpectedEnemyStats {
  const _ExpectedEnemyStats({
    required this.health,
    required this.speed,
    required this.baseDamage,
    required this.goldReward,
    this.traits = const <EnemyTrait>{},
    this.shieldHealth = 0,
    this.armorReduction = 0,
    this.regenPerSecond = 0,
  });

  final double health;
  final double speed;
  final int baseDamage;
  final int goldReward;
  final Set<EnemyTrait> traits;
  final double shieldHealth;
  final double armorReduction;
  final double regenPerSecond;
}

class _ExpectedWave {
  const _ExpectedWave({required this.enemyCount, required this.clearBonus});

  final int enemyCount;
  final int clearBonus;
}

class _ExpectedWaveGroup {
  const _ExpectedWaveGroup(this.archetype, this.enemyCount, this.spawnInterval)
    : boss = null,
      initialDelay = 0;

  const _ExpectedWaveGroup.boss(this.boss, this.enemyCount, this.initialDelay)
    : archetype = EnemyArchetype.basicDrone,
      spawnInterval = 0;

  final EnemyArchetype archetype;
  final BossDefinition? boss;
  final int enemyCount;
  final double spawnInterval;
  final double initialDelay;
}
