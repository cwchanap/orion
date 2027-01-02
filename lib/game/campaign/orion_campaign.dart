import 'dart:math' as math;

import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_layout.dart';

class OrionCampaign {
  const OrionCampaign._();

  static const String stageOneId = 'outpost-alpha';

  static final List<StageDefinition> stages = List.unmodifiable([
    StageDefinition(
      id: stageOneId,
      pathCells: BoardLayout.pathCells,
      waves: GameBalance.waves,
      unlockDependencies: const [],
      isMainPath: true,
      mainPathOrder: 1,
      blueprint: RunModuleId.relayCalibration,
      firstClearScrip: 900,
      replayScrip: 100,
      mapPosition: (x: 0.26, y: 0.86),
    ),
    StageDefinition(
      id: 'nebula-relay',
      pathCells: _nebulaRelayPath,
      waves: _nebulaRelayWaves,
      unlockDependencies: const [stageOneId],
      isMainPath: true,
      mainPathOrder: 2,
      blueprint: RunModuleId.relayArc,
      firstClearScrip: 180,
      replayScrip: 120,
      finalWaveHealthMultiplier: 4,
      mapPosition: (x: 0.47, y: 0.65),
      modifiers: const [StageModifier.shieldRecharge],
    ),
    StageDefinition(
      id: 'salvage-rift',
      pathCells: _salvageRiftPath,
      waves: _salvageRiftWaves,
      unlockDependencies: const ['nebula-relay'],
      isMainPath: false,
      mainPathOrder: null,
      reward: CampaignReward.bonusGold,
      blueprint: RunModuleId.salvagedDrones,
      firstClearScrip: 220,
      replayScrip: 140,
      finalWaveHealthMultiplier: 4,
      mapPosition: (x: 0.79, y: 0.71),
      modifiers: const [StageModifier.swarmBounty],
    ),
    StageDefinition(
      id: 'asteroid-foundry',
      pathCells: _asteroidFoundryPath,
      waves: _asteroidFoundryWaves,
      unlockDependencies: const ['nebula-relay'],
      isMainPath: true,
      mainPathOrder: 3,
      blueprint: RunModuleId.foundryNanites,
      firstClearScrip: 240,
      replayScrip: 160,
      finalWaveHealthMultiplier: 3.5,
      mapPosition: (x: 0.28, y: 0.48),
      modifiers: const [StageModifier.reinforcedArmor],
    ),
    StageDefinition(
      id: 'aurora-gate',
      pathCells: _auroraGatePath,
      waves: _auroraGateWaves,
      unlockDependencies: const ['asteroid-foundry'],
      isMainPath: true,
      mainPathOrder: 4,
      blueprint: RunModuleId.auroraFocus,
      firstClearScrip: 300,
      replayScrip: 200,
      finalWaveHealthMultiplier: 6,
      mapPosition: (x: 0.54, y: 0.315),
      modifiers: const [StageModifier.regenPressurePulses],
    ),
    StageDefinition(
      id: 'void-bastion',
      pathCells: _voidBastionPath,
      waves: _voidBastionWaves,
      unlockDependencies: const ['aurora-gate'],
      isMainPath: false,
      mainPathOrder: null,
      reward: CampaignReward.bonusHealth,
      blueprint: RunModuleId.siegeRounds,
      firstClearScrip: 380,
      replayScrip: 220,
      finalWaveHealthMultiplier: 6,
      mapPosition: (x: 0.83, y: 0.36),
      modifiers: const [
        StageModifier.reducedStartingHealth,
        StageModifier.enhancedClearBonus,
      ],
    ),
    StageDefinition(
      id: 'singularity-core',
      pathCells: _singularityCorePath,
      waves: _singularityCoreWaves,
      unlockDependencies: const ['aurora-gate'],
      isMainPath: true,
      mainPathOrder: 5,
      blueprint: RunModuleId.gravityEcho,
      firstClearScrip: 440,
      replayScrip: 260,
      finalWaveHealthMultiplier: 7,
      mapPosition: (x: 0.38, y: 0.14),
      modifiers: const [
        StageModifier.enemySpeedSurge,
        StageModifier.amplifiedGravityWells,
      ],
    ),
  ]);

  static StageDefinition get stageOne => stageById(stageOneId);

  static List<StageDefinition> get mainStages {
    final sorted = stages
        .where((stage) => stage.isMainPath)
        .toList(growable: false);
    sorted.sort((a, b) => a.mainPathOrder!.compareTo(b.mainPathOrder!));
    return List.unmodifiable(sorted);
  }

  static List<StageDefinition> get sideStages {
    return List.unmodifiable(stages.where((stage) => !stage.isMainPath));
  }

  static StageDefinition stageById(String id) {
    try {
      return stages.firstWhere((stage) => stage.id == id);
    } on StateError {
      throw ArgumentError.value(id, 'id', 'Unknown stage id');
    }
  }

  static List<String> validate() {
    return validateStages(stages);
  }

  static List<String> validateStages(Iterable<StageDefinition> definitions) {
    final stageList = definitions.toList(growable: false);
    final mainStageList = stageList
        .where((stage) => stage.isMainPath)
        .toList(growable: false);
    final sideStageList = stageList
        .where((stage) => !stage.isMainPath)
        .toList(growable: false);
    final errors = <String>[];
    final ids = <String>{};

    for (final stage in stageList) {
      if (!ids.add(stage.id)) {
        errors.add('Duplicate stage id: ${stage.id}');
      }
    }

    if (stageList.length != 7) {
      errors.add('Campaign must contain exactly 7 stages.');
    }
    if (mainStageList.length != 5) {
      errors.add('Campaign must contain exactly 5 main stages.');
    }
    if (sideStageList.length != 2) {
      errors.add('Campaign must contain exactly 2 side stages.');
    }

    final mainPathOrders = <int>[];
    final seenMainPathOrders = <int>{};
    for (final stage in mainStageList) {
      final order = stage.mainPathOrder;
      if (order == null) {
        errors.add('${stage.id} main stage must have an order.');
        continue;
      }
      mainPathOrders.add(order);
      if (!seenMainPathOrders.add(order)) {
        errors.add('Duplicate main path order: $order.');
      }
    }
    for (final stage in sideStageList) {
      if (stage.mainPathOrder != null) {
        errors.add('${stage.id} side stage must not have an order.');
      }
    }
    errors.addAll(_validateRewards(mainStageList, sideStageList));
    errors.addAll(_validateScrip(stageList));
    final sortedMainPathOrders = mainPathOrders.toList(growable: false)..sort();
    if (!_listEquals(sortedMainPathOrders, const [1, 2, 3, 4, 5])) {
      errors.add('Main path orders must be exactly [1, 2, 3, 4, 5].');
    }

    for (final stage in stageList) {
      final seenModifiers = <StageModifier>{};
      for (final modifier in stage.modifiers) {
        if (!seenModifiers.add(modifier)) {
          errors.add(
            '${stage.id} contains duplicate modifier: ${modifier.name}.',
          );
        }
      }
      for (final dependency in stage.unlockDependencies) {
        if (!ids.contains(dependency)) {
          errors.add('${stage.id} depends on unknown stage $dependency.');
        }
      }
      if (stage.waves.length != 8) {
        errors.add('${stage.id} must define exactly 8 waves.');
      }
      if (stage.pathCells.length < 2) {
        errors.add('${stage.id} must define at least 2 path cells.');
      }
      for (final position in stage.pathCells) {
        if (!BoardLayout.isInBounds(position)) {
          errors.add('${stage.id} has out-of-bounds path cell $position.');
        }
      }
      for (var index = 1; index < stage.pathCells.length; index += 1) {
        if (stage.pathCells[index - 1].distanceTo(stage.pathCells[index]) !=
            1) {
          errors.add('${stage.id} path is not continuous at index $index.');
        }
      }
      final mapPosition = stage.mapPosition;
      if (mapPosition == null) {
        errors.add('${stage.id} must define a map position.');
      } else if (!(mapPosition.x >= 0 && mapPosition.x <= 1) ||
          !(mapPosition.y >= 0 && mapPosition.y <= 1)) {
        errors.add('${stage.id} map position must be within 0 to 1.');
      }
      if (!(stage.finalWaveHealthMultiplier.isFinite &&
          stage.finalWaveHealthMultiplier >= 1)) {
        errors.add(
          '${stage.id} finalWaveHealthMultiplier must be finite and at least 1.',
        );
      }
      final bossGroups = <int>[];
      for (var w = 0; w < stage.waves.length; w++) {
        for (final g in stage.waves[w].groups) {
          if (g.enemyStats is BossDefinition) bossGroups.add(w);
        }
      }
      if (bossGroups.length != 1) {
        errors.add(
          '${stage.id} must have exactly one boss group; found ${bossGroups.length}.',
        );
      } else if (bossGroups.single != stage.waves.length - 1) {
        errors.add('${stage.id} boss must be in the final wave.');
      } else {
        final lastGroup = stage.waves.last.groups.last;
        if (lastGroup.enemyStats is! BossDefinition) {
          errors.add(
            '${stage.id} boss must be the final group of the final wave.',
          );
        } else if (lastGroup.enemyCount != 1) {
          errors.add('${stage.id} boss group must have enemyCount 1.');
        }
      }
    }

    return List.unmodifiable(errors);
  }

  static List<String> _validateRewards(
    List<StageDefinition> mainStageList,
    List<StageDefinition> sideStageList,
  ) {
    final errors = <String>[];
    for (final stage in mainStageList) {
      if (stage.reward != null) {
        errors.add('${stage.id} main stage must not have a reward.');
      }
    }
    final statRewardCounts = <CampaignReward, int>{};
    for (final stage in sideStageList) {
      final reward = stage.reward;
      if (reward == null) {
        errors.add('${stage.id} side stage must have a reward.');
      } else if (reward == CampaignReward.challengeBadge) {
        errors.add(
          '${stage.id} must not carry challengeBadge; it is compound-derived.',
        );
      } else {
        statRewardCounts[reward] = (statRewardCounts[reward] ?? 0) + 1;
      }
    }
    for (final entry in statRewardCounts.entries) {
      if (entry.value > 1) {
        errors.add(
          '${entry.key} reward appears on ${entry.value} stages; expected at most one.',
        );
      }
    }
    return errors;
  }

  /// Scrip invariants (HPA-923): every validated stage must pay positive
  /// Scrip, and the first main-path stage's first-clear award at Clear medal
  /// (`firstClearScrip + replayScrip`) must fund the ten-flare onboarding
  /// guarantee. Constructor defaults stay at zero for isolated fixtures.
  static List<String> _validateScrip(List<StageDefinition> stageList) {
    final errors = <String>[];
    for (final stage in stageList) {
      if (stage.firstClearScrip <= 0) {
        errors.add('${stage.id} firstClearScrip must be positive.');
      }
      if (stage.replayScrip <= 0) {
        errors.add('${stage.id} replayScrip must be positive.');
      }
      if (stage.isMainPath && stage.mainPathOrder == 1) {
        final firstClearAward = stage.firstClearScrip + stage.replayScrip;
        final tenFlareCost = 10 * GameBalance.flareCost;
        if (firstClearAward < tenFlareCost) {
          errors.add(
            '${stage.id} first-clear award of $firstClearAward Scrip must '
            'cover ten flares costing $tenFlareCost.',
          );
        }
      }
    }
    return errors;
  }
}

bool _listEquals(List<int> left, List<int> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

const _nebulaRelayPath = [
  GridPosition(0, 2),
  GridPosition(1, 2),
  GridPosition(2, 2),
  GridPosition(2, 3),
  GridPosition(2, 4),
  GridPosition(3, 4),
  GridPosition(4, 4),
  GridPosition(4, 5),
  GridPosition(4, 6),
  GridPosition(5, 6),
  GridPosition(6, 6),
  GridPosition(6, 7),
  GridPosition(6, 8),
  GridPosition(5, 8),
  GridPosition(4, 8),
  GridPosition(3, 8),
  GridPosition(3, 9),
  GridPosition(3, 10),
  GridPosition(4, 10),
  GridPosition(5, 10),
  GridPosition(6, 10),
  GridPosition(7, 10),
];

const _asteroidFoundryPath = [
  GridPosition(0, 0),
  GridPosition(1, 0),
  GridPosition(1, 1),
  GridPosition(1, 2),
  GridPosition(2, 2),
  GridPosition(3, 2),
  GridPosition(4, 2),
  GridPosition(4, 3),
  GridPosition(4, 4),
  GridPosition(3, 4),
  GridPosition(2, 4),
  GridPosition(1, 4),
  GridPosition(1, 5),
  GridPosition(1, 6),
  GridPosition(2, 6),
  GridPosition(3, 6),
  GridPosition(4, 6),
  GridPosition(5, 6),
  GridPosition(5, 7),
  GridPosition(5, 8),
  GridPosition(6, 8),
  GridPosition(7, 8),
  GridPosition(7, 9),
];

const _auroraGatePath = [
  GridPosition(0, 3),
  GridPosition(1, 3),
  GridPosition(2, 3),
  GridPosition(3, 3),
  GridPosition(4, 3),
  GridPosition(5, 3),
  GridPosition(5, 4),
  GridPosition(5, 5),
  GridPosition(4, 5),
  GridPosition(3, 5),
  GridPosition(2, 5),
  GridPosition(2, 6),
  GridPosition(2, 7),
  GridPosition(3, 7),
  GridPosition(4, 7),
  GridPosition(5, 7),
  GridPosition(6, 7),
  GridPosition(6, 8),
  GridPosition(6, 9),
  GridPosition(5, 9),
  GridPosition(4, 9),
  GridPosition(4, 10),
  GridPosition(5, 10),
  GridPosition(6, 10),
  GridPosition(7, 10),
];

const _singularityCorePath = [
  GridPosition(0, 1),
  GridPosition(0, 2),
  GridPosition(1, 2),
  GridPosition(2, 2),
  GridPosition(3, 2),
  GridPosition(4, 2),
  GridPosition(4, 3),
  GridPosition(4, 4),
  GridPosition(5, 4),
  GridPosition(6, 4),
  GridPosition(7, 4),
  GridPosition(7, 5),
  GridPosition(6, 5),
  GridPosition(5, 5),
  GridPosition(4, 5),
  GridPosition(3, 5),
  GridPosition(2, 5),
  GridPosition(1, 5),
  GridPosition(1, 6),
  GridPosition(1, 7),
  GridPosition(2, 7),
  GridPosition(3, 7),
  GridPosition(4, 7),
  GridPosition(5, 7),
  GridPosition(5, 8),
  GridPosition(5, 9),
  GridPosition(6, 9),
  GridPosition(7, 9),
];

const _salvageRiftPath = [
  GridPosition(0, 10),
  GridPosition(1, 10),
  GridPosition(1, 9),
  GridPosition(1, 8),
  GridPosition(2, 8),
  GridPosition(3, 8),
  GridPosition(3, 7),
  GridPosition(3, 6),
  GridPosition(4, 6),
  GridPosition(5, 6),
  GridPosition(5, 5),
  GridPosition(5, 4),
  GridPosition(6, 4),
  GridPosition(7, 4),
];

const _voidBastionPath = [
  GridPosition(0, 5),
  GridPosition(1, 5),
  GridPosition(2, 5),
  GridPosition(2, 4),
  GridPosition(2, 3),
  GridPosition(3, 3),
  GridPosition(4, 3),
  GridPosition(4, 4),
  GridPosition(4, 5),
  GridPosition(5, 5),
  GridPosition(6, 5),
  GridPosition(6, 6),
  GridPosition(6, 7),
  GridPosition(5, 7),
  GridPosition(4, 7),
  GridPosition(4, 8),
  GridPosition(4, 9),
  GridPosition(5, 9),
  GridPosition(6, 9),
  GridPosition(7, 9),
];

final _nebulaRelayWaves = _waves([
  [_group(10, EnemyArchetype.basicDrone)],
  [_group(6, EnemyArchetype.shieldedDrone)],
  [
    _group(5, EnemyArchetype.basicDrone),
    _group(2, EnemyArchetype.shieldedDrone),
  ],
  [
    _group(5, EnemyArchetype.shieldedDrone),
    _group(6, EnemyArchetype.basicDrone),
  ],
  [
    _group(12, EnemyArchetype.swarmDrone),
    _group(2, EnemyArchetype.shieldedDrone),
  ],
  [
    _group(6, EnemyArchetype.shieldedDrone),
    _group(4, EnemyArchetype.regenDrone),
  ],
  [
    _group(3, EnemyArchetype.shieldedDrone),
    _group(4, EnemyArchetype.regenDrone),
    _group(4, EnemyArchetype.swarmDrone),
  ],
  [
    _group(6, EnemyArchetype.shieldedDrone),
    _group(3, EnemyArchetype.regenHeavyDrone),
  ],
], finaleBoss: GameBalance.shieldMatriarch);

final _asteroidFoundryWaves = _waves([
  [_group(8, EnemyArchetype.basicDrone)],
  [_group(6, EnemyArchetype.armoredDrone)],
  [
    _group(5, EnemyArchetype.armoredDrone),
    _group(5, EnemyArchetype.basicDrone),
  ],
  [
    _group(3, EnemyArchetype.armoredDrone),
    _group(3, EnemyArchetype.shieldedDrone),
  ],
  [_group(5, EnemyArchetype.heavyDrone), _group(6, EnemyArchetype.swarmDrone)],
  [
    _group(6, EnemyArchetype.armoredDrone),
    _group(4, EnemyArchetype.regenDrone),
  ],
  [
    _group(5, EnemyArchetype.armoredHeavyDrone),
    _group(6, EnemyArchetype.shieldedDrone),
  ],
  [
    _group(7, EnemyArchetype.armoredHeavyDrone),
    _group(7, EnemyArchetype.armoredDrone),
  ],
], finaleBoss: GameBalance.armoredExcavator);

final _auroraGateWaves = _waves([
  [_group(8, EnemyArchetype.basicDrone)],
  [_group(4, EnemyArchetype.shieldedDrone)],
  [
    _group(3, EnemyArchetype.shieldedDrone),
    _group(3, EnemyArchetype.regenDrone),
  ],
  [
    _group(3, EnemyArchetype.armoredDrone),
    _group(3, EnemyArchetype.regenDrone),
  ],
  [
    _group(6, EnemyArchetype.shieldedDrone),
    _group(4, EnemyArchetype.regenDrone),
  ],
  [_group(5, EnemyArchetype.regenDrone), _group(10, EnemyArchetype.swarmDrone)],
  [
    _group(6, EnemyArchetype.armoredHeavyDrone),
    _group(4, EnemyArchetype.regenDrone),
  ],
  [
    _group(5, EnemyArchetype.shieldedDrone),
    _group(4, EnemyArchetype.regenHeavyDrone),
  ],
], finaleBoss: GameBalance.regenWarden);

final _singularityCoreWaves = _waves([
  [_group(10, EnemyArchetype.basicDrone)],
  [_group(6, EnemyArchetype.armoredDrone)],
  [
    _group(3, EnemyArchetype.armoredDrone),
    _group(3, EnemyArchetype.shieldedDrone),
  ],
  [
    _group(4, EnemyArchetype.armoredDrone),
    _group(4, EnemyArchetype.regenDrone),
  ],
  [
    _group(2, EnemyArchetype.shieldedDrone),
    _group(14, EnemyArchetype.swarmDrone),
  ],
  [
    _group(5, EnemyArchetype.armoredHeavyDrone),
    _group(6, EnemyArchetype.regenDrone),
  ],
  [
    _group(3, EnemyArchetype.heavyDrone),
    _group(5, EnemyArchetype.shieldedDrone),
  ],
  [
    _group(2, EnemyArchetype.armoredHeavyDrone),
    _group(5, EnemyArchetype.shieldedDrone),
    _group(2, EnemyArchetype.regenHeavyDrone),
  ],
], finaleBoss: GameBalance.singularityCore);

final _salvageRiftWaves = _waves([
  [_group(14, EnemyArchetype.swarmDrone)],
  [_group(18, EnemyArchetype.swarmDrone)],
  [_group(4, EnemyArchetype.basicDrone), _group(6, EnemyArchetype.swarmDrone)],
  [
    _group(4, EnemyArchetype.shieldedDrone),
    _group(8, EnemyArchetype.swarmDrone),
  ],
  [_group(2, EnemyArchetype.regenDrone), _group(18, EnemyArchetype.swarmDrone)],
  [_group(5, EnemyArchetype.regenDrone), _group(10, EnemyArchetype.swarmDrone)],
  [_group(1, EnemyArchetype.heavyDrone), _group(6, EnemyArchetype.swarmDrone)],
  [_group(4, EnemyArchetype.heavyDrone), _group(12, EnemyArchetype.swarmDrone)],
], finaleBoss: GameBalance.swarmQueen);

final _voidBastionWaves = _waves([
  [_group(6, EnemyArchetype.armoredDrone)],
  [_group(8, EnemyArchetype.shieldedDrone)],
  [
    _group(4, EnemyArchetype.heavyDrone),
    _group(4, EnemyArchetype.armoredDrone),
  ],
  [_group(2, EnemyArchetype.heavyDrone), _group(4, EnemyArchetype.regenDrone)],
  [
    _group(5, EnemyArchetype.armoredHeavyDrone),
    _group(6, EnemyArchetype.shieldedDrone),
  ],
  [
    _group(5, EnemyArchetype.armoredDrone),
    _group(4, EnemyArchetype.regenHeavyDrone),
  ],
  [
    _group(7, EnemyArchetype.armoredHeavyDrone),
    _group(3, EnemyArchetype.regenHeavyDrone),
  ],
  [
    _group(3, EnemyArchetype.armoredHeavyDrone),
    _group(5, EnemyArchetype.regenHeavyDrone),
  ],
], finaleBoss: GameBalance.siegeCarrier);

List<WaveDefinition> _waves(
  List<List<WaveGroup>> waves, {
  BossDefinition? finaleBoss,
  double bossInitialDelay = 2.5,
}) {
  const clearBonuses = [30, 40, 50, 65, 80, 95, 115, 0];
  return List.unmodifiable([
    for (var index = 0; index < waves.length; index += 1)
      WaveDefinition(
        groups: List.unmodifiable([
          ..._spacedGroups(waves[index]),
          if (index == waves.length - 1 && finaleBoss != null)
            WaveGroup(
              enemyCount: 1,
              enemyStats: finaleBoss,
              initialDelay: bossInitialDelay,
            ),
        ]),
        clearBonus: clearBonuses[index],
      ),
  ]);
}

// A later group waits the longer of its own and the previous group's spawn
// interval, so consecutive groups are never due at the same moment — a long
// frame can still spawn them together as the spawner catches up.
List<WaveGroup> _spacedGroups(List<WaveGroup> groups) {
  return [
    for (var index = 0; index < groups.length; index += 1)
      index == 0
          ? groups[index]
          : WaveGroup(
              enemyCount: groups[index].enemyCount,
              enemyStats: groups[index].enemyStats,
              spawnInterval: groups[index].spawnInterval,
              initialDelay: math.max(
                groups[index].spawnInterval,
                groups[index - 1].spawnInterval,
              ),
            ),
  ];
}

WaveGroup _group(int count, EnemyArchetype archetype) {
  return WaveGroup(
    enemyCount: count,
    enemyStats: GameBalance.enemyArchetype(archetype),
    spawnInterval: switch (archetype) {
      EnemyArchetype.swarmDrone => 0.35,
      EnemyArchetype.armoredHeavyDrone ||
      EnemyArchetype.regenHeavyDrone ||
      EnemyArchetype.heavyDrone => 1.20,
      EnemyArchetype.shieldedDrone => 0.90,
      EnemyArchetype.armoredDrone || EnemyArchetype.regenDrone => 1.00,
      EnemyArchetype.basicEliteDrone => 0.75,
      EnemyArchetype.basicDrone => 0.85,
    },
  );
}
