import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_layout.dart';

import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_text.dart';

void main() {
  group('OrionCampaign', () {
    test('defines seven stages with five main and two side stages', () {
      expect(OrionCampaign.stages, hasLength(7));
      expect(OrionCampaign.mainStages, hasLength(5));
      expect(OrionCampaign.sideStages, hasLength(2));
      expect(OrionCampaign.stageOne.id, 'outpost-alpha');
    });

    test('route numbers follow main-path order; side routes have none', () {
      // HPA-1282: the map and the briefing must print the same number, and
      // an optional side route must not share a main route's number.
      expect(
        OrionCampaign.mainStages.map((stage) => stage.routeNumber).toList(),
        [1, 2, 3, 4, 5],
        reason: 'five main routes numbered without gaps',
      );
      for (final stage in OrionCampaign.mainStages) {
        expect(
          stage.routeNumber,
          stage.mainPathOrder,
          reason: stage.name(englishL10n),
        );
      }
      for (final stage in OrionCampaign.sideStages) {
        expect(
          stage.routeNumber,
          0,
          reason: '${stage.name(englishL10n)} is optional',
        );
      }
    });

    test('defines approved unlock graph', () {
      expect(OrionCampaign.stageById('outpost-alpha').unlockDependencies, []);
      expect(OrionCampaign.stageById('nebula-relay').unlockDependencies, [
        'outpost-alpha',
      ]);
      expect(OrionCampaign.stageById('salvage-rift').unlockDependencies, [
        'nebula-relay',
      ]);
      expect(OrionCampaign.stageById('asteroid-foundry').unlockDependencies, [
        'nebula-relay',
      ]);
      expect(OrionCampaign.stageById('aurora-gate').unlockDependencies, [
        'asteroid-foundry',
      ]);
      expect(OrionCampaign.stageById('void-bastion').unlockDependencies, [
        'aurora-gate',
      ]);
      expect(OrionCampaign.stageById('singularity-core').unlockDependencies, [
        'aurora-gate',
      ]);
    });

    test('modifier lists are immutable', () {
      final stage = StageDefinition(
        id: 'test',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [],
        modifiers: const [StageModifier.shieldRecharge],
      );

      expect(
        () => stage.modifiers.add(StageModifier.swarmBounty),
        throwsUnsupportedError,
      );
    });

    test('campaign assigns exact environmental modifiers', () {
      expect(OrionCampaign.stageById('outpost-alpha').modifiers, isEmpty);
      expect(OrionCampaign.stageById('nebula-relay').modifiers, [
        StageModifier.shieldRecharge,
      ]);
      expect(OrionCampaign.stageById('salvage-rift').modifiers, [
        StageModifier.swarmBounty,
      ]);
      expect(OrionCampaign.stageById('asteroid-foundry').modifiers, [
        StageModifier.reinforcedArmor,
      ]);
      expect(OrionCampaign.stageById('aurora-gate').modifiers, [
        StageModifier.regenPressurePulses,
      ]);
      expect(OrionCampaign.stageById('void-bastion').modifiers, [
        StageModifier.reducedStartingHealth,
        StageModifier.enhancedClearBonus,
      ]);
      expect(OrionCampaign.stageById('singularity-core').modifiers, [
        StageModifier.enemySpeedSurge,
        StageModifier.amplifiedGravityWells,
      ]);
    });

    test('assigns the exact boss blueprint to every stage', () {
      const expectedBlueprints = <String, RunModuleId>{
        'outpost-alpha': RunModuleId.relayCalibration,
        'nebula-relay': RunModuleId.relayArc,
        'salvage-rift': RunModuleId.salvagedDrones,
        'asteroid-foundry': RunModuleId.foundryNanites,
        'aurora-gate': RunModuleId.auroraFocus,
        'void-bastion': RunModuleId.siegeRounds,
        'singularity-core': RunModuleId.gravityEcho,
      };

      for (final stage in OrionCampaign.stages) {
        expect(
          stage.blueprint,
          expectedBlueprints[stage.id],
          reason: '${stage.id} carries the wrong blueprint',
        );
      }
    });

    test('stage blueprints are non-null, unique, and catalogued once', () {
      expect(OrionCampaign.stages, hasLength(7));
      final blueprints = OrionCampaign.stages
          .map((stage) => stage.blueprint)
          .whereType<RunModuleId>()
          .toSet();

      expect(blueprints, hasLength(7));
      for (final blueprint in blueprints) {
        expect(
          runModuleCatalog.where((definition) => definition.id == blueprint),
          hasLength(1),
          reason: '$blueprint must exist exactly once in the catalog',
        );
      }
    });

    test('standalone test stages default to a null blueprint', () {
      final stage = StageDefinition(
        id: 'blueprint-less',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [],
      );

      expect(stage.blueprint, isNull);
    });

    test(
      'validation rejects duplicate modifiers without campaign-specific rules',
      () {
        final source = OrionCampaign.stageOne;
        final duplicateStage = StageDefinition(
          id: source.id,
          pathCells: source.pathCells,
          waves: source.waves,
          unlockDependencies: source.unlockDependencies,
          isMainPath: source.isMainPath,
          mainPathOrder: source.mainPathOrder,
          reward: source.reward,
          firstClearScrip: source.firstClearScrip,
          replayScrip: source.replayScrip,
          mapPosition: source.mapPosition,
          modifiers: const [
            StageModifier.shieldRecharge,
            StageModifier.shieldRecharge,
          ],
        );
        final stages = [duplicateStage, ...OrionCampaign.stages.skip(1)];

        expect(
          OrionCampaign.validateStages(stages),
          contains(
            'outpost-alpha contains duplicate modifier: shieldRecharge.',
          ),
        );
      },
    );

    test('each stage has eight waves and in-bounds continuous path cells', () {
      for (final stage in OrionCampaign.stages) {
        expect(stage.waves, hasLength(8), reason: stage.id);
        expect(stage.pathCells.length, greaterThanOrEqualTo(2));
        for (final position in stage.pathCells) {
          expect(BoardLayout.isInBounds(position), isTrue, reason: stage.id);
        }
        for (var index = 1; index < stage.pathCells.length; index += 1) {
          expect(
            stage.pathCells[index - 1].distanceTo(stage.pathCells[index]),
            1,
            reason: stage.id,
          );
        }
      }
    });

    test('stage one keeps the current baseline path and waves', () {
      final stage = OrionCampaign.stageOne;

      expect(stage.pathCells, BoardLayout.pathCells);
      expect(stage.waves, GameBalance.waves);
    });

    test('wave group lists are immutable', () {
      final extraGroup = WaveGroup(
        enemyCount: 1,
        enemyStats: GameBalance.enemyArchetype(EnemyArchetype.basicDrone),
      );

      for (final stage in OrionCampaign.stages) {
        for (final wave in stage.waves) {
          expect(() => wave.groups.add(extraGroup), throwsUnsupportedError);
        }
      }
    });

    test(
      'defines approved main path order and side stage order invariants',
      () {
        expect(OrionCampaign.mainStages.map((stage) => stage.mainPathOrder), [
          1,
          2,
          3,
          4,
          5,
        ]);
        expect(
          OrionCampaign.sideStages.map((stage) => stage.mainPathOrder),
          everyElement(isNull),
        );
      },
    );

    test('validation reports malformed main path order data', () {
      final invalidStages = [
        _stage(id: 'stage-one', mainPathOrder: 1),
        _stage(id: 'stage-two'),
        _stage(id: 'stage-three', mainPathOrder: 1),
        _stage(id: 'side-stage', isMainPath: false, mainPathOrder: 2),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('stage-two main stage must have an order.'));
      expect(errors, contains('side-stage side stage must not have an order.'));
      expect(errors, contains('Duplicate main path order: 1.'));
      expect(
        errors,
        contains('Main path orders must be exactly [1, 2, 3, 4, 5].'),
      );
    });

    test('every stage wave 8 ends in a single boss with enemyCount 1', () {
      for (final stage in OrionCampaign.stages) {
        final wave = stage.waves.last;
        expect(wave.groups, isNotEmpty);
        final last = wave.groups.last;
        expect(
          last.enemyStats,
          isA<BossDefinition>(),
          reason: '${stage.id} wave 8 must end in a boss',
        );
        expect(
          last.enemyCount,
          1,
          reason: '${stage.id} boss group must be count 1',
        );
        for (var i = 0; i < wave.groups.length - 1; i++) {
          expect(
            wave.groups[i].enemyStats,
            isNot(isA<BossDefinition>()),
            reason: '${stage.id} has a non-final boss group',
          );
        }
        for (var w = 0; w < stage.waves.length - 1; w++) {
          for (final g in stage.waves[w].groups) {
            expect(
              g.enemyStats,
              isNot(isA<BossDefinition>()),
              reason: '${stage.id} has a boss before wave 8',
            );
          }
        }
      }
    });

    test('each stage wave-8 boss maps to its approved BossSprite', () {
      const expected = <String, BossSprite>{
        'outpost-alpha': BossSprite.relayBreaker,
        'nebula-relay': BossSprite.shieldMatriarch,
        'salvage-rift': BossSprite.swarmQueen,
        'asteroid-foundry': BossSprite.armoredExcavator,
        'aurora-gate': BossSprite.regenWarden,
        'void-bastion': BossSprite.siegeCarrier,
        'singularity-core': BossSprite.singularityCore,
      };

      for (final stage in OrionCampaign.stages) {
        final boss = stage.waves.last.groups.last.enemyStats;
        expect(boss, isA<BossDefinition>(), reason: stage.id);
        expect(
          (boss as BossDefinition).sprite,
          expected[stage.id],
          reason: '${stage.id} boss sprite mismatch',
        );
      }
    });

    test('waves 3 to 8 on the six later routes mix enemy types with exact '
        'group gaps', () {
      const laterRouteIds = [
        'nebula-relay',
        'salvage-rift',
        'asteroid-foundry',
        'aurora-gate',
        'void-bastion',
        'singularity-core',
      ];

      for (final id in laterRouteIds) {
        final stage = OrionCampaign.stageById(id);
        for (
          var waveIndex = 0;
          waveIndex < stage.waves.length;
          waveIndex += 1
        ) {
          final wave = stage.waves[waveIndex];
          final waveLabel = '$id wave ${waveIndex + 1}';

          if (waveIndex < 2) {
            expect(
              wave.groups,
              hasLength(1),
              reason: '$waveLabel introduces the route with one group',
            );
          } else {
            final enemyGroups = wave.groups
                .where((group) => group.enemyStats is! BossDefinition)
                .toList();
            expect(
              enemyGroups.length,
              greaterThanOrEqualTo(2),
              reason: '$waveLabel must field at least two enemy groups',
            );
            expect(
              enemyGroups
                  .map(
                    (group) => GameBalance.drawnArchetypeFor(group.enemyStats),
                  )
                  .toSet()
                  .length,
              greaterThanOrEqualTo(2),
              reason: '$waveLabel must mix at least two enemy types',
            );
          }

          for (
            var groupIndex = 0;
            groupIndex < wave.groups.length;
            groupIndex += 1
          ) {
            final group = wave.groups[groupIndex];
            final groupLabel = '$waveLabel group ${groupIndex + 1}';
            if (groupIndex == 0) {
              expect(
                group.initialDelay,
                0,
                reason: '$groupLabel opens its wave without a delay',
              );
            } else if (group.enemyStats is BossDefinition) {
              expect(
                group.initialDelay,
                2.5,
                reason: '$groupLabel keeps the 2.5 second boss delay',
              );
            } else {
              final previous = wave.groups[groupIndex - 1];
              expect(
                group.initialDelay,
                math.max(group.spawnInterval, previous.spawnInterval),
                reason:
                    '$groupLabel waits the longer of its own and the '
                    "previous group's spawn interval",
              );
            }
          }
        }
      }
    });

    test('validation rejects a stage whose final wave has no boss', () {
      final bosslessWaves = List<WaveDefinition>.generate(
        8,
        (_) => WaveDefinition(
          groups: [
            WaveGroup(
              enemyCount: 1,
              enemyStats: GameBalance.enemyArchetype(EnemyArchetype.basicDrone),
            ),
          ],
          clearBonus: 0,
        ),
      );

      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5, waves: bosslessWaves),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(
        errors,
        contains('stage-5 must have exactly one boss group; found 0.'),
      );
    });

    test('validation rejects a boss that is not the final wave-8 group', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(
          id: 'stage-5',
          mainPathOrder: 5,
          waves: _bossShapedWaves(bossLastInWave: false),
        ),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(
        errors,
        contains('stage-5 boss must be the final group of the final wave.'),
      );
    });

    test('validation rejects a boss placed before the final wave', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(
          id: 'stage-5',
          mainPathOrder: 5,
          waves: _bossShapedWaves(bossWaveIndex: 6),
        ),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('stage-5 boss must be in the final wave.'));
    });

    test('validation rejects a boss group whose enemyCount is not 1', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(
          id: 'stage-5',
          mainPathOrder: 5,
          waves: _bossShapedWaves(bossEnemyCount: 2),
        ),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('stage-5 boss group must have enemyCount 1.'));
    });

    test('validation rejects a wave-8 with more than one boss group', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(
          id: 'stage-5',
          mainPathOrder: 5,
          waves: _bossShapedWaves(bossCount: 2),
        ),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(
        errors,
        contains('stage-5 must have exactly one boss group; found 2.'),
      );
    });

    test('validation returns no errors for shipped campaign data', () {
      expect(OrionCampaign.validate(), isEmpty);
    });

    test('side stages carry campaign rewards and main stages do not', () {
      expect(
        OrionCampaign.stageById('salvage-rift').reward,
        CampaignReward.bonusGold,
      );
      expect(
        OrionCampaign.stageById('void-bastion').reward,
        CampaignReward.bonusHealth,
      );
      for (final stage in OrionCampaign.mainStages) {
        expect(stage.reward, isNull, reason: stage.id);
      }
    });

    test('validation rejects main stage with a reward', () {
      final invalidStages = [
        _stage(
          id: 'stage-1',
          mainPathOrder: 1,
          reward: CampaignReward.bonusGold,
        ),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('stage-1 main stage must not have a reward.'));
    });

    test('validation rejects side stage without a reward', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(id: 'side-a', isMainPath: false),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('side-a side stage must have a reward.'));
    });

    test('validation rejects challengeBadge on an individual stage', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.challengeBadge,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(
        errors,
        contains(
          'side-b must not carry challengeBadge; it is compound-derived.',
        ),
      );
    });

    test('validation rejects duplicate stat rewards across side stages', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(
        errors,
        contains(
          '${CampaignReward.bonusGold} reward appears on 2 stages; '
          'expected at most one.',
        ),
      );
    });

    test('campaign stages carry the approved Scrip payouts', () {
      const expected = <String, ({int firstClear, int replay})>{
        'outpost-alpha': (firstClear: 900, replay: 100),
        'nebula-relay': (firstClear: 180, replay: 120),
        'salvage-rift': (firstClear: 220, replay: 140),
        'asteroid-foundry': (firstClear: 240, replay: 160),
        'aurora-gate': (firstClear: 300, replay: 200),
        'void-bastion': (firstClear: 380, replay: 220),
        'singularity-core': (firstClear: 440, replay: 260),
      };

      for (final stage in OrionCampaign.stages) {
        final stageExpected = expected[stage.id]!;
        expect(
          stage.firstClearScrip,
          stageExpected.firstClear,
          reason: '${stage.id} firstClearScrip',
        );
        expect(
          stage.replayScrip,
          stageExpected.replay,
          reason: '${stage.id} replayScrip',
        );
      }
    });

    test(
      'campaign stages carry the approved final-wave health multipliers',
      () {
        const expected = <String, double>{
          'outpost-alpha': 1,
          'nebula-relay': 4,
          'salvage-rift': 4,
          'asteroid-foundry': 3.5,
          'aurora-gate': 6,
          'void-bastion': 6,
          'singularity-core': 7,
        };

        for (final stage in OrionCampaign.stages) {
          expect(
            stage.finalWaveHealthMultiplier,
            expected[stage.id],
            reason: '${stage.id} finalWaveHealthMultiplier',
          );
        }
      },
    );

    test(
      'route health climbs to its number and never past it, even after a win',
      () {
        for (final stage in OrionCampaign.stages) {
          final finalMultiplier = stage.finalWaveHealthMultiplier;
          final lastIndex = stage.waves.length - 1;
          expect(
            stage.healthMultiplierForWave(0),
            1,
            reason: '${stage.id} wave 1',
          );
          expect(
            stage.healthMultiplierForWave(lastIndex),
            finalMultiplier,
            reason: '${stage.id} wave 8',
          );
          var previous = 0.0;
          for (var wave = 0; wave <= stage.waves.length; wave += 1) {
            final multiplier = stage.healthMultiplierForWave(wave);
            expect(
              multiplier,
              lessThanOrEqualTo(finalMultiplier),
              reason: '${stage.id} waveIndex $wave',
            );
            expect(
              multiplier,
              greaterThanOrEqualTo(previous),
              reason: '${stage.id} waveIndex $wave',
            );
            previous = multiplier;
          }
          expect(
            stage.healthMultiplierForWave(stage.waves.length),
            finalMultiplier,
            reason: '${stage.id} after win',
          );
        }
      },
    );

    test('Ember Road stays at 1x in all eight waves', () {
      final stage = OrionCampaign.stageById('outpost-alpha');

      expect(stage.finalWaveHealthMultiplier, 1);
      for (var wave = 0; wave < stage.waves.length; wave += 1) {
        expect(
          stage.healthMultiplierForWave(wave),
          1,
          reason: 'outpost-alpha waveIndex $wave',
        );
      }
    });

    test('standalone test stages default to zero Scrip payouts', () {
      final stage = StageDefinition(
        id: 'scrip-less',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [],
      );

      expect(stage.firstClearScrip, 0);
      expect(stage.replayScrip, 0);
    });

    test('validation accepts a fully valid fixture campaign', () {
      final stages = [
        _stage(id: 'stage-1', mainPathOrder: 1),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      expect(OrionCampaign.validateStages(stages), isEmpty);
    });

    test('validation rejects a stage with no map position', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1, mapPosition: null),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('stage-1 must define a map position.'));
    });

    test('validation rejects map positions outside the 0 to 1 range', () {
      final invalidStages = [
        _stage(
          id: 'stage-1',
          mainPathOrder: 1,
          mapPosition: const (x: -0.1, y: 0.5),
        ),
        _stage(
          id: 'stage-2',
          mainPathOrder: 2,
          mapPosition: const (x: 0.5, y: 1.5),
        ),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('stage-1 map position must be within 0 to 1.'));
      expect(errors, contains('stage-2 map position must be within 0 to 1.'));
    });

    test('validation accepts map positions on the 0 to 1 boundary', () {
      final stages = [
        _stage(
          id: 'stage-1',
          mainPathOrder: 1,
          mapPosition: const (x: 0, y: 0),
        ),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(
          id: 'stage-3',
          mainPathOrder: 3,
          mapPosition: const (x: 1, y: 1),
        ),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      expect(OrionCampaign.validateStages(stages), isEmpty);
    });

    test('health climb runs linearly from 1x in wave 1 to the final wave', () {
      final stage = _stage(
        id: 'climb',
        mainPathOrder: 1,
        finalWaveHealthMultiplier: 4,
      );

      expect(stage.waves, hasLength(8));
      expect(stage.healthMultiplierForWave(0), 1);
      expect(stage.healthMultiplierForWave(3), closeTo(16 / 7, 1e-9));
      expect(stage.healthMultiplierForWave(7), 4);
    });

    test('health climb clamps below wave 1 and past the last wave', () {
      final stage = _stage(
        id: 'clamped',
        mainPathOrder: 1,
        finalWaveHealthMultiplier: 7,
      );

      expect(stage.healthMultiplierForWave(-1), 1);
      expect(stage.healthMultiplierForWave(7), 7);
      expect(stage.healthMultiplierForWave(8), 7);
      expect(stage.healthMultiplierForWave(99), 7);
    });

    test('a route without a final health number stays at 1x', () {
      final stage = StageDefinition(
        id: 'no-climb',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: GameBalance.waves,
      );

      expect(stage.finalWaveHealthMultiplier, 1);
      for (var wave = 0; wave < stage.waves.length; wave += 1) {
        expect(stage.healthMultiplierForWave(wave), 1);
      }
    });

    test('a route with one wave or none stays at 1x', () {
      final oneWave = _stage(
        id: 'one-wave',
        mainPathOrder: 1,
        waves: const [WaveDefinition(groups: [], clearBonus: 0)],
        finalWaveHealthMultiplier: 7,
      );
      final noWaves = _stage(
        id: 'no-waves',
        mainPathOrder: 1,
        waves: const [],
        finalWaveHealthMultiplier: 7,
      );

      expect(oneWave.healthMultiplierForWave(0), 1);
      expect(noWaves.healthMultiplierForWave(0), 1);
    });

    test(
      'validation rejects a final health multiplier below 1, NaN or infinity',
      () {
        final invalidStages = [
          _stage(
            id: 'stage-1',
            mainPathOrder: 1,
            finalWaveHealthMultiplier: 0.9,
          ),
          _stage(
            id: 'stage-2',
            mainPathOrder: 2,
            finalWaveHealthMultiplier: double.nan,
          ),
          _stage(
            id: 'stage-3',
            mainPathOrder: 3,
            finalWaveHealthMultiplier: double.infinity,
          ),
          _stage(id: 'stage-4', mainPathOrder: 4),
          _stage(id: 'stage-5', mainPathOrder: 5),
          _stage(
            id: 'side-a',
            isMainPath: false,
            reward: CampaignReward.bonusGold,
          ),
          _stage(
            id: 'side-b',
            isMainPath: false,
            reward: CampaignReward.bonusHealth,
          ),
        ];

        final errors = OrionCampaign.validateStages(invalidStages);

        for (final id in ['stage-1', 'stage-2', 'stage-3']) {
          expect(
            errors,
            contains(
              '$id finalWaveHealthMultiplier must be finite and at least 1.',
            ),
          );
        }
      },
    );

    test('validation rejects zero or negative Scrip payouts', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1, firstClearScrip: 0),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3, replayScrip: -10),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
          firstClearScrip: -1,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
          replayScrip: 0,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(errors, contains('stage-1 firstClearScrip must be positive.'));
      expect(errors, contains('stage-3 replayScrip must be positive.'));
      expect(errors, contains('side-a firstClearScrip must be positive.'));
      expect(errors, contains('side-b replayScrip must be positive.'));
    });

    test('validation rejects a stage one that cannot fund ten flares', () {
      final invalidStages = [
        _stage(id: 'stage-1', mainPathOrder: 1, firstClearScrip: 899),
        _stage(id: 'stage-2', mainPathOrder: 2),
        _stage(id: 'stage-3', mainPathOrder: 3),
        _stage(id: 'stage-4', mainPathOrder: 4),
        _stage(id: 'stage-5', mainPathOrder: 5),
        _stage(
          id: 'side-a',
          isMainPath: false,
          reward: CampaignReward.bonusGold,
        ),
        _stage(
          id: 'side-b',
          isMainPath: false,
          reward: CampaignReward.bonusHealth,
        ),
      ];

      final errors = OrionCampaign.validateStages(invalidStages);

      expect(
        errors,
        contains(
          'stage-1 first-clear award of 999 Scrip must cover ten flares '
          'costing ${10 * GameBalance.flareCost}.',
        ),
      );
    });

    test(
      'validation only applies the ten-flare guarantee to main-path order 1',
      () {
        // A low-payout stage is still valid as long as it pays positive
        // Scrip and is not the first main-path stage.
        final stages = [
          _stage(id: 'stage-1', mainPathOrder: 1),
          _stage(
            id: 'stage-2',
            mainPathOrder: 2,
            firstClearScrip: 5,
            replayScrip: 5,
          ),
          _stage(id: 'stage-3', mainPathOrder: 3),
          _stage(id: 'stage-4', mainPathOrder: 4),
          _stage(id: 'stage-5', mainPathOrder: 5),
          _stage(
            id: 'side-a',
            isMainPath: false,
            reward: CampaignReward.bonusGold,
            firstClearScrip: 5,
            replayScrip: 5,
          ),
          _stage(
            id: 'side-b',
            isMainPath: false,
            reward: CampaignReward.bonusHealth,
          ),
        ];

        expect(OrionCampaign.validateStages(stages), isEmpty);
      },
    );
  });
}

StageDefinition _stage({
  required String id,
  bool isMainPath = true,
  int? mainPathOrder,
  CampaignReward? reward,
  List<WaveDefinition>? waves,
  int firstClearScrip = 900,
  int replayScrip = 100,
  double finalWaveHealthMultiplier = 1,
  ({double x, double y})? mapPosition = const (x: 0.5, y: 0.5),
}) {
  return StageDefinition(
    id: id,
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: waves ?? GameBalance.waves,
    isMainPath: isMainPath,
    mainPathOrder: mainPathOrder,
    reward: reward,
    firstClearScrip: firstClearScrip,
    replayScrip: replayScrip,
    finalWaveHealthMultiplier: finalWaveHealthMultiplier,
    mapPosition: mapPosition,
  );
}

List<WaveDefinition> _bossShapedWaves({
  int bossWaveIndex = 7,
  int bossEnemyCount = 1,
  bool bossLastInWave = true,
  int bossCount = 1,
}) {
  final normalStats = GameBalance.enemyArchetype(EnemyArchetype.basicDrone);
  WaveGroup normalGroup() => WaveGroup(enemyCount: 4, enemyStats: normalStats);
  WaveGroup bossGroup() => WaveGroup(
    enemyCount: bossEnemyCount,
    enemyStats: GameBalance.relayBreaker,
  );
  final waves = <WaveDefinition>[];
  for (var w = 0; w < 8; w += 1) {
    final groups = <WaveGroup>[normalGroup()];
    if (w == bossWaveIndex) {
      for (var i = 0; i < bossCount; i += 1) {
        if (bossLastInWave) {
          groups.add(bossGroup());
        } else {
          groups.insert(0, bossGroup());
        }
      }
    }
    waves.add(WaveDefinition(groups: List.unmodifiable(groups), clearBonus: 0));
  }
  return List.unmodifiable(waves);
}
