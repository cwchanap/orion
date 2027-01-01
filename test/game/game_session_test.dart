import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/game_session.dart';
import 'package:orion/game/rules/module_offer_picker.dart';
import 'package:orion/game/rules/run_module_unlocks.dart';

import 'game_test_fixtures.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';

/// Six-member squad (the `squadMaxSize` ceiling) spanning six distinct
/// styles — the shared "deploy freely" fixture for this file. Tests that
/// need members outside it (Tetsuo's droneBay, Rin's same-style cryo)
/// build their own `testSquadOf` instead.
final testDeploySquad = testSquadOf([
  Character.hikari, // laser stand-in (testCharacterFor(laser))
  Character.akane, // rocket stand-in (testCharacterFor(rocket))
  Character.jin, // cryo stand-in (testCharacterFor(cryo))
  Character.elena, // railgun stand-in (testCharacterFor(railgun))
  Character.ren, // gravityWell stand-in (testCharacterFor(gravityWell))
  Character.haruto, // named laser member for co-deploy/level tests
]);

final class _FixedModuleOfferPicker implements ModuleOfferPicker {
  _FixedModuleOfferPicker(this.offers);

  final List<List<RunModuleId>> offers;
  final List<List<RunModuleId>> seenCandidates = [];
  int _index = 0;

  @override
  List<RunModuleId> pick(List<RunModuleId> candidates, {required int count}) {
    final requested = offers[_index++];
    seenCandidates.add(List.unmodifiable(candidates));
    expect(requested, hasLength(count));
    expect(requested.every(candidates.contains), isTrue);
    return List.unmodifiable(requested);
  }
}

void completeWave(GameSession session) {
  expect(session.startWave(), isTrue);
  session.finishActiveWave();
}

void clearTwoWaves(GameSession session) {
  expect(session.startWave(), isTrue);
  session.finishActiveWave();
  expect(session.startWave(), isTrue);
  session.finishActiveWave();
}

final class _RecordingOfferPicker implements ModuleOfferPicker {
  final List<List<RunModuleId>> candidateHistory = [];

  @override
  List<RunModuleId> pick(List<RunModuleId> candidates, {required int count}) {
    candidateHistory.add(List<RunModuleId>.unmodifiable(candidates));
    return List<RunModuleId>.unmodifiable(candidates.take(count));
  }
}

void selectPendingModuleIfNeeded(GameSession session) {
  final offer = session.pendingRunModuleOffer;
  if (offer == null) return;
  final moduleId = offer.moduleIds.firstWhere(
    (id) => id != RunModuleId.emergencySalvage,
  );
  expect(
    session.selectRunModule(offerId: offer.offerId, moduleId: moduleId),
    isTrue,
  );
}

/// Every [TowerStats] field, so "preview equals real stats" also covers the
/// specialization-only mechanics. Keep in sync with the constructor.
List<Object?> _statsSignature(TowerStats stats) => [
  stats.type,
  stats.level,
  stats.specialization,
  stats.cost,
  stats.upgradeCost,
  stats.specializationCost,
  stats.range,
  stats.damage,
  stats.fireInterval,
  stats.projectileSpeed,
  stats.splashRadius,
  stats.slowMultiplier,
  stats.slowDuration,
  stats.pierceCount,
  stats.pierceWidth,
  stats.chainCount,
  stats.chainRange,
  stats.chainFalloff,
  stats.corrosionDamagePerSecond,
  stats.corrosionDuration,
  stats.armorShred,
  stats.fieldRadius,
  stats.fieldDuration,
  stats.fieldTickInterval,
  stats.droneCount,
  stats.droneLifetime,
  stats.droneDamage,
  stats.droneAttackInterval,
  stats.maxActiveDrones,
  stats.shieldDamageMultiplier,
  stats.armorDamageMultiplier,
  stats.slowedDamageMultiplier,
  stats.prismSplitDamageMultiplier,
  stats.prismSplitRange,
  stats.clusterBurstCount,
  stats.clusterBurstDamageMultiplier,
  stats.clusterBurstRadius,
];

const _laserCell = GridPosition(0, 2);
const _cryoCell = GridPosition(1, 2);
const _gravityCell = GridPosition(2, 2);

/// A session with an active campaign modifier, a tower-affecting stage
/// modifier, and two acquired Salvage Modules, with Laser, Cryo, and Gravity
/// Well towers placed at level 1.
GameSession _modifiedSession() {
  final session = GameSession.initial(
    squad: testDeploySquad,
    stage: stageWithWaveCount(
      8,
      modifiers: const [StageModifier.amplifiedGravityWells],
    ),
    campaignModifiers: const CampaignModifiers(bonusGold: 30, bonusHealth: 5),
    gold: 100000,
    offerPicker: _RecordingOfferPicker(),
  );
  expect(
    session.placeTower(_laserCell, testCharacterFor(TowerType.laser)).isAllowed,
    isTrue,
  );
  expect(
    session.placeTower(_cryoCell, testCharacterFor(TowerType.cryo)).isAllowed,
    isTrue,
  );
  for (final moduleId in [RunModuleId.heavyCaliber, RunModuleId.longSight]) {
    completeWave(session);
    completeWave(session);
    final offer = session.pendingRunModuleOffer!;
    expect(
      session.selectRunModule(offerId: offer.offerId, moduleId: moduleId),
      isTrue,
    );
  }
  expect(
    session
        .placeTower(_gravityCell, testCharacterFor(TowerType.gravityWell))
        .isAllowed,
    isTrue,
  );
  return session;
}

void main() {
  group('GameSession', () {
    test('starts in build phase with approved economy', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(session.phase, GamePhase.build);
      expect(session.gold, GameBalance.startingGold);
      expect(session.baseHealth, GameBalance.initialBaseHealth);
      expect(session.waveIndex, 0);
      expect(session.towers, isEmpty);
    });

    test('exposes the starter squad styles as the deployment set', () {
      final session = GameSession.initial();

      // Starter squad is Haruto (laser) and Mio (rocket); the style list is
      // deduplicated in squad order. Membership, not a wave clock, decides
      // what may deploy.
      expect(session.unlockedTowerTypes, [TowerType.laser, TowerType.rocket]);
      expect(session.unlockedTowerTypes, isNot(contains(TowerType.railgun)));
      expect(session.unlockedTowerTypes, isNot(contains(TowerType.droneBay)));
    });

    test('snapshot exposes default mission pacing state', () {
      final snapshot = GameSession.initial(squad: testDeploySquad).snapshot();

      expect(snapshot.isPaused, isFalse);
      expect(snapshot.speedMultiplier, 1);
      expect(snapshot.autoStartEnabled, isFalse);
      expect(snapshot.autoStartCountdownRemaining, isNull);
    });

    test('snapshot carries read-only boss presence input', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(session.snapshot().bossActive, isFalse);
      expect(session.snapshot(bossActive: true).bossActive, isTrue);
    });

    test('snapshot can carry mission pacing state from the game layer', () {
      final snapshot = GameSession.initial(squad: testDeploySquad).snapshot(
        isPaused: true,
        speedMultiplier: 2,
        autoStartEnabled: true,
        autoStartCountdownRemaining: 1.5,
      );

      expect(snapshot.isPaused, isTrue);
      expect(snapshot.speedMultiplier, 2);
      expect(snapshot.autoStartEnabled, isTrue);
      expect(snapshot.autoStartCountdownRemaining, 1.5);
    });

    test('snapshot stage modifier list cannot be mutated', () {
      final snapshot = GameSession.initial(
        squad: testDeploySquad,
        stage: OrionCampaign.stageById('singularity-core'),
      ).snapshot();

      expect(
        () => snapshot.stageModifiers.add(StageModifier.shieldRecharge),
        throwsUnsupportedError,
      );
    });

    test('snapshot exposes next wave preview only during build phase', () {
      final session = GameSession.initial(squad: testDeploySquad);

      final firstPreview = session.snapshot().nextWavePreview;

      expect(firstPreview, isNotNull);
      expect(firstPreview!.waveNumber, 1);
      expect(firstPreview.missionWaveTotal, 8);
      expect(
        firstPreview.groups.map(
          (group) => '${group.enemyCount} ${group.label(englishL10n)}',
        ),
        ['8 Walkers'],
      );

      expect(session.startWave(), isTrue);
      expect(session.snapshot().nextWavePreview, isNull);

      session.finishActiveWave();
      final secondPreview = session.snapshot().nextWavePreview;

      expect(secondPreview, isNotNull);
      expect(secondPreview!.waveNumber, 2);
      expect(
        secondPreview.groups.map(
          (group) => '${group.enemyCount} ${group.label(englishL10n)}',
        ),
        ['8 Walkers', '2 Scrap-plated Walkers'],
      );
      expect(secondPreview.traits.toList(), [EnemyTrait.armored]);
      expect(secondPreview.recommendedTowerTypes, [
        TowerType.rocket,
        TowerType.railgun,
      ]);
    });

    test('snapshot preview uses selected stage single-group waves', () {
      final stage = StageDefinition(
        id: 'preview-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: [
          WaveDefinition(
            groups: [
              WaveGroup(
                enemyCount: 3,
                // Non-const on purpose: a fresh runtime instance exercises
                // the custom-stats fallback (identical() catalog probes
                // canonicalized const instances). Numbers mirror the
                // regen walker but stay a custom profile.
                enemyStats: EnemyStats(
                  health: 78,
                  speed: 72,
                  baseDamage: 1,
                  goldReward: 14,
                  traits: {EnemyTrait.regen},
                  regenPerSecond: 2.5,
                ),
              ),
            ],
            clearBonus: 42,
          ),
          WaveDefinition(groups: [], clearBonus: 0),
        ],
        unlockDependencies: [],
        isMainPath: true,
        mainPathOrder: 1,
      );

      // The starter squad's styles (laser, rocket) bound the recommendation:
      // only laser counters regen among them.
      final preview = GameSession.initial(
        stage: stage,
      ).snapshot().nextWavePreview;

      expect(preview, isNotNull);
      expect(preview!.waveNumber, 1);
      expect(preview.missionWaveTotal, 2);
      expect(preview.groups.single.enemyCount, 3);
      // Custom (non-catalog) stats fall back to the generic Frostbitten
      // label — but the regen trait and recommendations stay intact.
      expect(preview.groups.single.label(englishL10n), 'Frostbitten');
      expect(preview.groups.single.traits, {EnemyTrait.regen});
      expect(preview.clearBonus, 42);
      expect(preview.recommendedTowerTypes, [TowerType.laser]);
    });

    test('snapshot preview carries final wave zero clear bonus', () {
      final session = GameSession.initial(squad: testDeploySquad);

      for (var wave = 0; wave < 7; wave += 1) {
        expect(session.startWave(), isTrue);
        session.finishActiveWave();
        selectPendingModuleIfNeeded(session);
      }

      final preview = session.snapshot().nextWavePreview;

      expect(preview, isNotNull);
      expect(preview!.waveNumber, 8);
      expect(preview.missionWaveTotal, 8);
      expect(preview.clearBonus, 0);
    });

    test('enemy health multiplier and preview follow the route climb', () {
      final stage = StageDefinition(
        id: 'climbing-health-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: List<WaveDefinition>.generate(
          8,
          (_) => const WaveDefinition(groups: [], clearBonus: 0),
        ),
        finalWaveHealthMultiplier: 4,
      );
      final session = GameSession.initial(squad: testDeploySquad, stage: stage);

      expect(session.enemyHealthMultiplier, 1);
      expect(session.snapshot().nextWavePreview?.enemyHealthMultiplier, 1);

      for (var wave = 0; wave < 3; wave += 1) {
        completeWave(session);
        selectPendingModuleIfNeeded(session);
      }

      expect(session.waveIndex, 3);
      expect(session.enemyHealthMultiplier, closeTo(16 / 7, 1e-9));
      expect(
        session.snapshot().nextWavePreview?.enemyHealthMultiplier,
        closeTo(16 / 7, 1e-9),
      );

      for (var wave = 0; wave < 4; wave += 1) {
        completeWave(session);
        selectPendingModuleIfNeeded(session);
      }

      expect(session.waveIndex, 7);
      expect(session.enemyHealthMultiplier, 4);
      expect(session.snapshot().nextWavePreview?.enemyHealthMultiplier, 4);
    });

    test('The Cold Heart health climbs in campaign but not Endless', () {
      final stage = OrionCampaign.stageById('singularity-core');
      final campaign = GameSession.initial(
        squad: testDeploySquad,
        stage: stage,
      );
      final endless = GameSession.initial(
        squad: testDeploySquad,
        stage: stage,
        mode: RunMode.endless,
      );

      for (var wave = 0; wave < stage.waves.length - 1; wave += 1) {
        completeWave(campaign);
        selectPendingModuleIfNeeded(campaign);
        completeWave(endless);
        selectPendingModuleIfNeeded(endless);
      }

      expect(campaign.waveIndex, 7);
      expect(campaign.enemyHealthMultiplier, 7);
      expect(campaign.snapshot().nextWavePreview?.enemyHealthMultiplier, 7);
      expect(endless.enemyHealthMultiplier, 1);
      expect(endless.snapshot().nextWavePreview?.enemyHealthMultiplier, 1);

      completeWave(campaign);
      selectPendingModuleIfNeeded(campaign);
      completeWave(endless);
      selectPendingModuleIfNeeded(endless);

      expect(campaign.phase, GamePhase.won);
      expect(campaign.enemyHealthMultiplier, 7);
      expect(endless.waveIndex, stage.waves.length);
      expect(endless.snapshot().waveNumber, stage.waves.length + 1);
      expect(
        endless.enemyHealthMultiplier,
        closeTo(GameBalance.endlessLoopHealthGrowth, 1e-9),
      );
      expect(
        endless.snapshot().nextWavePreview?.enemyHealthMultiplier,
        closeTo(GameBalance.endlessLoopHealthGrowth, 1e-9),
      );
    });

    test('custom final wave previews and pays zero despite authored bonus', () {
      final stage = StageDefinition(
        id: 'final-bonus-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [WaveDefinition(groups: [], clearBonus: 30)],
        modifiers: const [StageModifier.enhancedClearBonus],
      );
      final session = GameSession.initial(squad: testDeploySquad, stage: stage);
      final startingGold = session.gold;

      expect(session.snapshot().nextWavePreview?.clearBonus, 0);
      expect(session.startWave(), isTrue);
      session.finishActiveWave();

      expect(session.phase, GamePhase.won);
      expect(session.waveIndex, 1);
      expect(session.gold, startingGold);
    });

    test('snapshot hides next wave preview after win and loss', () {
      final wonSession = GameSession.initial(squad: testDeploySquad);
      for (var wave = 0; wave < wonSession.stage.waves.length; wave += 1) {
        expect(wonSession.startWave(), isTrue);
        wonSession.finishActiveWave();
        selectPendingModuleIfNeeded(wonSession);
      }

      expect(wonSession.phase, GamePhase.won);
      expect(wonSession.snapshot().nextWavePreview, isNull);

      final lostSession = GameSession.initial(squad: testDeploySquad);
      expect(lostSession.startWave(), isTrue);
      lostSession.damageBase(GameBalance.initialBaseHealth);

      expect(lostSession.phase, GamePhase.lost);
      expect(lostSession.snapshot().nextWavePreview, isNull);
    });

    test('validates invalid placements without spending gold', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(
        session
            .validatePlacement(
              const GridPosition(-1, 0),
              testCharacterFor(TowerType.laser),
            )
            .failure,
        PlacementFailure.offBoard,
      );
      expect(
        session
            .validatePlacement(
              const GridPosition(0, 1),
              testCharacterFor(TowerType.laser),
            )
            .failure,
        PlacementFailure.pathBlocked,
      );

      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      expect(
        session
            .validatePlacement(
              const GridPosition(0, 0),
              testCharacterFor(TowerType.cryo),
            )
            .failure,
        PlacementFailure.occupied,
      );
      expect(session.gold, GameBalance.startingGold - 50);
    });

    test('places towers and spends gold', () {
      final session = GameSession.initial(squad: testDeploySquad);

      final result = session.placeTower(
        const GridPosition(0, 0),
        Character.akane,
      );

      expect(result.isAllowed, isTrue);
      expect(session.gold, GameBalance.startingGold - 80);
      expect(session.towers.single.type, TowerType.rocket);
      expect(session.towers.single.level, 1);
    });

    test('denies purchase when gold is insufficient', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 40);

      final result = session.placeTower(
        const GridPosition(0, 0),
        Character.haruto,
      );

      expect(result.isAllowed, isFalse);
      expect(result.failure, PlacementFailure.insufficientGold);
      expect(session.gold, 40);
      expect(session.towers, isEmpty);
    });

    test('denies off-squad placement without spending gold', () {
      final session = GameSession.initial(gold: 500);

      final result = session.placeTower(
        const GridPosition(0, 0),
        Character.tetsuo,
      );

      expect(result.isAllowed, isFalse);
      expect(result.failure, PlacementFailure.notInSquad);
      expect(session.gold, 500);
      expect(session.towers, isEmpty);
    });

    test('denies placement during an active wave without spending gold', () {
      final session = GameSession.initial(squad: testDeploySquad);
      expect(session.startWave(), isTrue);

      final validation = session.validatePlacement(
        const GridPosition(0, 0),
        Character.haruto,
      );
      final result = session.placeTower(
        const GridPosition(0, 0),
        Character.haruto,
      );

      expect(validation.isAllowed, isFalse);
      expect(validation.failure, PlacementFailure.invalidPhase);
      expect(result.isAllowed, isFalse);
      expect(result.failure, PlacementFailure.invalidPhase);
      expect(session.gold, GameBalance.startingGold);
      expect(session.towers, isEmpty);
    });

    test('denies placement after terminal states without spending gold', () {
      final wonSession = GameSession.initial(squad: testDeploySquad);
      for (var wave = 0; wave < wonSession.stage.waves.length; wave += 1) {
        expect(wonSession.startWave(), isTrue);
        wonSession.finishActiveWave();
        selectPendingModuleIfNeeded(wonSession);
      }

      final wonResult = wonSession.placeTower(
        const GridPosition(0, 0),
        Character.haruto,
      );

      expect(wonResult.isAllowed, isFalse);
      expect(wonResult.failure, PlacementFailure.invalidPhase);
      expect(wonSession.gold, 150 + 30 + 40 + 50 + 65 + 80 + 95 + 115);
      expect(wonSession.towers, isEmpty);

      final lostSession = GameSession.initial(
        squad: testDeploySquad,
        baseHealth: 1,
      );
      expect(lostSession.startWave(), isTrue);
      lostSession.damageBase(1);

      final lostResult = lostSession.placeTower(
        const GridPosition(0, 0),
        Character.haruto,
      );

      expect(lostResult.isAllowed, isFalse);
      expect(lostResult.failure, PlacementFailure.invalidPhase);
      expect(lostSession.gold, GameBalance.startingGold);
      expect(lostSession.towers, isEmpty);
    });

    test('pays the authored clear bonus after each cleared wave', () {
      final session = GameSession.initial();

      expect(session.startWave(), isTrue);
      session.finishActiveWave();

      expect(session.phase, GamePhase.build);
      expect(session.gold, 180);
      // Clearing a wave grants the clear bonus; the squad's style set is
      // fixed at launch and does not grow with waves.
      expect(session.unlockedTowerTypes, [TowerType.laser, TowerType.rocket]);
      expect(session.unlockedTowerTypes, isNot(contains(TowerType.railgun)));
    });

    test('upgrades a tower once and spends gold', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 200);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.cryo),
      );
      final tower = session.towers.single;

      final upgraded = session.upgradeTower(tower.id);

      expect(upgraded, isTrue);
      expect(session.towers.single.level, 2);
      expect(session.gold, 40);
      expect(session.upgradeTower(tower.id), isFalse);
    });

    test(
      'denies upgrade during wave without spending gold or changing level',
      () {
        final session = GameSession.initial(squad: testDeploySquad, gold: 200);
        session.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.cryo),
        );
        final tower = session.towers.single;
        expect(session.startWave(), isTrue);

        expect(session.upgradeTower(tower.id), isFalse);
        expect(session.towers.single.level, 1);
        expect(session.gold, 130);
      },
    );

    test(
      'denies upgrade after terminal states without spending gold or level',
      () {
        final wonSession = GameSession.initial(
          squad: testDeploySquad,
          gold: 200,
        );
        wonSession.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.cryo),
        );
        final wonTower = wonSession.towers.single;
        for (var wave = 0; wave < wonSession.stage.waves.length; wave += 1) {
          expect(wonSession.startWave(), isTrue);
          wonSession.finishActiveWave();
          selectPendingModuleIfNeeded(wonSession);
        }

        expect(wonSession.upgradeTower(wonTower.id), isFalse);
        expect(wonSession.towers.single.level, 1);
        expect(wonSession.gold, 130 + 30 + 40 + 50 + 65 + 80 + 95 + 115);

        final lostSession = GameSession.initial(
          squad: testDeploySquad,
          gold: 200,
          baseHealth: 1,
        );
        lostSession.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.cryo),
        );
        final lostTower = lostSession.towers.single;
        expect(lostSession.startWave(), isTrue);
        lostSession.damageBase(1);

        expect(lostSession.upgradeTower(lostTower.id), isFalse);
        expect(lostSession.towers.single.level, 1);
        expect(lostSession.gold, 130);
      },
    );

    test('insufficient upgrade gold preserves tower level and gold', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 100);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.cryo),
      );
      final tower = session.towers.single;

      expect(session.upgradeTower(tower.id), isFalse);
      expect(session.towers.single.level, 1);
      expect(session.gold, 30);
    });

    test('specializes a level two tower once and spends gold', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      expect(session.upgradeTower(tower.id), isTrue);

      // The tier-2->3 step is the same action; it applies Hikari's fixed
      // prism signature automatically.
      final specialized = session.upgradeTower(tower.id);

      expect(specialized, isTrue);
      expect(session.towers.single.level, 3);
      expect(
        session.towers.single.specialization,
        TowerSpecialization.prismLaser,
      );
      expect(session.gold, 260);
      expect(session.upgradeTower(tower.id), isFalse);
      expect(session.gold, 260);
    });

    test('tier-2 upgrade stays below the signature until the next step', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;

      // One upgrade moves tier 1 -> 2 only; the member's signature is not
      // applied until the tier-3 step.
      expect(session.upgradeTower(tower.id), isTrue);
      expect(session.towers.single.level, 2);
      expect(session.towers.single.specialization, isNull);
      expect(session.gold, 380);
    });

    test('rejects tier-3 upgrade during a wave without spending gold', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      expect(session.upgradeTower(tower.id), isTrue);
      expect(session.startWave(), isTrue);

      expect(session.upgradeTower(tower.id), isFalse);
      expect(session.towers.single.level, 2);
      expect(session.towers.single.specialization, isNull);
      expect(session.gold, 380);
    });

    test('insufficient signature gold preserves tower tier and gold', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 239);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      expect(session.upgradeTower(tower.id), isTrue);

      expect(session.upgradeTower(tower.id), isFalse);
      expect(session.towers.single.level, 2);
      expect(session.towers.single.specialization, isNull);
      expect(session.gold, 119);
    });

    test('sells a placed tower, refunds 70 percent, and frees the cell', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 200);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      expect(session.gold, 150); // 200 - 50

      final refund = session.sellTower(tower.id);

      expect(refund, 35); // 70% of 50
      expect(session.gold, 185); // 150 + 35
      expect(session.towers, isEmpty);

      // The cell is free for re-placement.
      final replace = session.placeTower(
        const GridPosition(0, 0),
        Character.jin,
      );
      expect(replace.isAllowed, isTrue);
    });

    test('sellTower refunds upgraded and specialized investment', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(const GridPosition(0, 0), Character.haruto);
      final tower = session.towers.single;
      session.upgradeTower(tower.id);
      session.upgradeTower(tower.id);

      final refund = session.sellTower(session.towers.single.id);

      expect(refund, 168); // 70% of 50 + 70 + 120 = 240
      expect(session.towers, isEmpty);
    });

    test(
      'sellTower returns null during an active wave and keeps the tower',
      () {
        final session = GameSession.initial(squad: testDeploySquad, gold: 200);
        session.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.laser),
        );
        final tower = session.towers.single;
        expect(session.startWave(), isTrue);

        expect(session.sellTower(tower.id), isNull);
        expect(session.towers, hasLength(1));
        expect(session.gold, 150); // unchanged
      },
    );

    test('sellTower returns null for an unknown tower id', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 200);

      expect(session.sellTower(999), isNull);
      expect(session.gold, 200);
    });

    group('targeting mode', () {
      test('newly placed tower defaults to First', () {
        final session = GameSession.initial(squad: testDeploySquad);
        session.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.laser),
        );

        expect(session.towers.single.targetingMode, TowerTargetingMode.first);
      });

      test('setTargetingMode updates the mode during build phase', () {
        final session = GameSession.initial(squad: testDeploySquad);
        session.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.laser),
        );
        final tower = session.towers.single;

        expect(
          session.setTargetingMode(tower.id, TowerTargetingMode.strongest),
          isTrue,
        );
        expect(
          session.towers.single.targetingMode,
          TowerTargetingMode.strongest,
        );
      });

      test('setTargetingMode is denied during wave', () {
        final session = GameSession.initial(squad: testDeploySquad);
        session.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.laser),
        );
        final tower = session.towers.single;
        expect(session.startWave(), isTrue);

        expect(
          session.setTargetingMode(tower.id, TowerTargetingMode.weakest),
          isFalse,
        );
        expect(session.towers.single.targetingMode, TowerTargetingMode.first);
      });

      test('setTargetingMode returns false for an unknown tower id', () {
        final session = GameSession.initial(squad: testDeploySquad);

        expect(
          session.setTargetingMode(999, TowerTargetingMode.closest),
          isFalse,
        );
      });

      test('targeting mode survives upgrade and specialization', () {
        final session = GameSession.initial(squad: testDeploySquad, gold: 500);
        session.placeTower(const GridPosition(0, 0), Character.haruto);
        final tower = session.towers.single;
        expect(
          session.setTargetingMode(tower.id, TowerTargetingMode.closest),
          isTrue,
        );

        expect(session.upgradeTower(tower.id), isTrue);
        expect(session.towers.single.targetingMode, TowerTargetingMode.closest);

        expect(session.upgradeTower(tower.id), isTrue);
        expect(
          session.towers.single.specialization,
          Character.haruto.signature,
        );
        expect(session.towers.single.targetingMode, TowerTargetingMode.closest);
      });
    });

    test('starts waves only from build phase', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(session.startWave(), isTrue);
      expect(session.phase, GamePhase.wave);
      expect(session.startWave(), isFalse);
    });

    test('progresses through all waves and wins after the final clear', () {
      final session = GameSession.initial(squad: testDeploySquad);

      for (var wave = 0; wave < session.stage.waves.length; wave += 1) {
        expect(session.startWave(), isTrue);
        session.finishActiveWave();
        selectPendingModuleIfNeeded(session);
      }

      expect(session.phase, GamePhase.won);
      expect(session.waveIndex, session.stage.waves.length);
    });

    test('startWave remains false after won', () {
      final session = GameSession.initial(squad: testDeploySquad);

      for (var wave = 0; wave < session.stage.waves.length; wave += 1) {
        expect(session.startWave(), isTrue);
        session.finishActiveWave();
        selectPendingModuleIfNeeded(session);
      }

      expect(session.phase, GamePhase.won);
      expect(session.startWave(), isFalse);
    });

    test('rewardKill mutates gold only during wave for positive rewards', () {
      final session = GameSession.initial(squad: testDeploySquad);

      session.rewardKill(8);
      expect(session.gold, GameBalance.startingGold);

      expect(session.startWave(), isTrue);
      session.rewardKill(8);
      session.rewardKill(0);
      session.rewardKill(-4);
      expect(session.gold, GameBalance.startingGold + 8);

      session.damageBase(20);
      expect(session.phase, GamePhase.lost);
      session.rewardKill(8);
      expect(session.gold, GameBalance.startingGold + 8);

      final wonSession = GameSession.initial(squad: testDeploySquad);
      for (var wave = 0; wave < wonSession.stage.waves.length; wave += 1) {
        expect(wonSession.startWave(), isTrue);
        wonSession.finishActiveWave();
        selectPendingModuleIfNeeded(wonSession);
      }

      wonSession.rewardKill(8);
      expect(wonSession.gold, 150 + 30 + 40 + 50 + 65 + 80 + 95 + 115);
    });

    test('damageBase mutates health only during wave for positive damage', () {
      final session = GameSession.initial(squad: testDeploySquad);

      session.damageBase(5);
      expect(session.baseHealth, GameBalance.initialBaseHealth);

      expect(session.startWave(), isTrue);
      session.damageBase(5);
      session.damageBase(0);
      session.damageBase(-4);
      expect(session.baseHealth, GameBalance.initialBaseHealth - 5);

      session.damageBase(20);
      expect(session.baseHealth, 0);
      expect(session.phase, GamePhase.lost);
      session.damageBase(5);
      expect(session.baseHealth, 0);

      final wonSession = GameSession.initial(squad: testDeploySquad);
      for (var wave = 0; wave < wonSession.stage.waves.length; wave += 1) {
        expect(wonSession.startWave(), isTrue);
        wonSession.finishActiveWave();
        selectPendingModuleIfNeeded(wonSession);
      }

      wonSession.damageBase(5);
      expect(wonSession.baseHealth, GameBalance.initialBaseHealth);
    });

    test('loses when base health reaches zero and clamps health', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        baseHealth: 2,
      );

      expect(session.startWave(), isTrue);
      session.damageBase(5);

      expect(session.baseHealth, 0);
      expect(session.phase, GamePhase.lost);
    });

    test('loss cannot later become win by finishing the active wave', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        baseHealth: 1,
      );

      expect(session.startWave(), isTrue);
      session.damageBase(1);
      session.finishActiveWave();

      expect(session.phase, GamePhase.lost);
      expect(session.waveIndex, 0);
    });

    test('restart returns a clean initial state', () {
      final session = GameSession.initial(squad: testDeploySquad);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      session.startWave();
      session.damageBase(20);

      session.restart();

      expect(session.phase, GamePhase.build);
      expect(session.gold, GameBalance.startingGold);
      expect(session.baseHealth, GameBalance.initialBaseHealth);
      expect(session.waveIndex, 0);
      expect(session.towers, isEmpty);
    });

    test('restart clears waves and specialized members', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      expect(session.startWave(), isTrue);
      session.finishActiveWave();
      expect(session.unlockedTowerTypes, contains(TowerType.railgun));
      session.placeTower(const GridPosition(0, 0), Character.elena);
      final tower = session.towers.single;
      expect(session.upgradeTower(tower.id), isTrue);
      expect(session.upgradeTower(tower.id), isTrue);
      expect(
        session.towers.single.specialization,
        TowerSpecialization.magneticRailgun,
      );

      session.restart();

      expect(session.waveIndex, 0);
      expect(session.gold, session.startingGold);
      // The configured squad survives a restart unchanged.
      expect(session.squad, testDeploySquad.keys);
      expect(session.towers, isEmpty);
    });

    test('restart resets tower IDs', () {
      final session = GameSession.initial(squad: testDeploySquad);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );

      expect(session.towers.single.id, 1);

      session.restart();
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );

      expect(session.towers.single.id, 1);
    });

    test('final wave win does not add a clear bonus', () {
      final session = GameSession.initial(squad: testDeploySquad);

      for (var wave = 0; wave < session.stage.waves.length; wave += 1) {
        expect(session.startWave(), isTrue);
        session.finishActiveWave();
        selectPendingModuleIfNeeded(session);
      }

      expect(session.phase, GamePhase.won);
      expect(session.gold, 150 + 30 + 40 + 50 + 65 + 80 + 95 + 115);
    });

    test('uses selected stage waves for mission progress', () {
      final stage = StageDefinition(
        id: 'test-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: GameBalance.waves.take(2).toList(growable: false),
        unlockDependencies: const [],
        isMainPath: true,
        mainPathOrder: 1,
      );
      final session = GameSession.initial(squad: testDeploySquad, stage: stage);

      expect(session.stage, stage);
      expect(session.snapshot().stageId, 'test-stage');
      expect(session.snapshot().missionWaveTotal, 2);

      expect(session.startWave(), isTrue);
      session.finishActiveWave();
      expect(session.phase, GamePhase.build);

      expect(session.startWave(), isTrue);
      session.finishActiveWave();
      expect(session.phase, GamePhase.won);
      expect(session.waveIndex, 2);
    });

    test('uses selected stage path for placement blocking', () {
      final stage = StageDefinition(
        id: 'path-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: GameBalance.waves,
        unlockDependencies: const [],
        isMainPath: true,
        mainPathOrder: 1,
      );
      final session = GameSession.initial(squad: testDeploySquad, stage: stage);

      expect(
        session
            .validatePlacement(
              const GridPosition(0, 0),
              testCharacterFor(TowerType.laser),
            )
            .failure,
        PlacementFailure.pathBlocked,
      );
      expect(
        session
            .validatePlacement(
              const GridPosition(0, 1),
              testCharacterFor(TowerType.laser),
            )
            .isAllowed,
        isTrue,
      );
    });

    test('rejects selected stages without waves', () {
      final stage = StageDefinition(
        id: 'empty-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [],
        unlockDependencies: const [],
        isMainPath: true,
        mainPathOrder: 1,
      );

      expect(
        () => GameSession.initial(squad: testDeploySquad, stage: stage),
        throwsA(
          isA<ArgumentError>()
              .having((error) => error.invalidValue, 'invalidValue', stage.id)
              .having((error) => error.name, 'name', 'stage'),
        ),
      );
    });

    test('stores effective starting gold and base health', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        gold: 200,
        baseHealth: 25,
      );

      expect(session.startingGold, 200);
      expect(session.startingBaseHealth, 25);
    });

    test('starting values default to GameBalance when no override', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(session.startingGold, GameBalance.startingGold);
      expect(session.startingBaseHealth, GameBalance.initialBaseHealth);
    });

    test('damageBase does not clamp below startingBaseHealth ceiling', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        baseHealth: 25,
      );
      session.startWave();

      session.damageBase(1);

      expect(session.baseHealth, 24);
    });

    test(
      'restart restores effective starting values, not GameBalance defaults',
      () {
        final session = GameSession.initial(
          squad: testDeploySquad,
          gold: 200,
          baseHealth: 25,
        );
        session.startWave();
        session.damageBase(5);
        session.rewardKill(50);

        session.restart();

        expect(session.gold, 200);
        expect(session.baseHealth, 25);
        expect(session.phase, GamePhase.build);
      },
    );

    test('Void Bastion resolves campaign health then stage penalty', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: OrionCampaign.stageById('void-bastion'),
        campaignModifiers: const CampaignModifiers(bonusHealth: 5),
      );

      expect(session.startingBaseHealth, 20);
      expect(session.baseHealth, 20);
      session.startWave();
      session.damageBase(3);
      session.restart();
      expect(session.baseHealth, 20);
    });

    test('Void Bastion applies the stage penalty to an explicit override', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: OrionCampaign.stageById('void-bastion'),
        baseHealth: 4,
      );
      expect(session.startingBaseHealth, 1);
    });

    test(
      'Void medal thresholds use resolved health and absolute Silver floor',
      () {
        final session = GameSession.initial(
          squad: testDeploySquad,
          stage: OrionCampaign.stageById('void-bastion'),
          campaignModifiers: const CampaignModifiers(bonusHealth: 5),
        );
        expect(session.startingBaseHealth, 20);
        expect(
          StageResult.fromVictoryBaseHealth(
            20,
            startingBaseHealth: session.startingBaseHealth,
          ).medal,
          StageMedal.gold,
        );
        expect(
          StageResult.fromVictoryBaseHealth(
            10,
            startingBaseHealth: session.startingBaseHealth,
          ).medal,
          StageMedal.silver,
        );
        expect(
          StageResult.fromVictoryBaseHealth(
            9,
            startingBaseHealth: session.startingBaseHealth,
          ).medal,
          StageMedal.clear,
        );
      },
    );

    test('snapshot and payout share the stage clear bonus', () {
      final stage = StageDefinition(
        id: 'clear-bonus-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [
          WaveDefinition(groups: [], clearBonus: 30),
          WaveDefinition(groups: [], clearBonus: 0),
        ],
        modifiers: const [StageModifier.enhancedClearBonus],
      );
      final session = GameSession.initial(squad: testDeploySquad, stage: stage);

      // enhancedClearBonus applies the 1.5× stage multiplier to the authored
      // 30-point bonus: 45 in both the preview and the payout.
      expect(session.snapshot().nextWavePreview?.clearBonus, 45);
      final before = session.gold;
      session.startWave();
      session.finishActiveWave();
      expect(session.gold - before, 45);
    });

    test('opens scheduled module drafts only after waves 2, 4, and 6', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
        const [
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
          RunModuleId.emergencySalvage,
        ],
        const [
          RunModuleId.longSight,
          RunModuleId.emergencySalvage,
          RunModuleId.cryoReservoir,
        ],
      ]);
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        offerPicker: picker,
      );

      for (var wave = 1; wave <= 6; wave += 1) {
        completeWave(session);
        if (wave.isOdd) {
          expect(session.pendingRunModuleOffer, isNull);
          continue;
        }

        final offer = session.pendingRunModuleOffer;
        expect(offer, isNotNull);
        expect(
          offer!.draftNumber,
          GameBalance.moduleDraftWaves.indexOf(wave) + 1,
        );
        final firstSnapshot = session.snapshot();
        final secondSnapshot = session.snapshot();
        expect(firstSnapshot.pendingRunModuleOffer, offer);
        expect(secondSnapshot.pendingRunModuleOffer, offer);
        expect(
          firstSnapshot.pendingRunModuleOffer?.moduleIds,
          secondSnapshot.pendingRunModuleOffer?.moduleIds,
        );
        expect(
          firstSnapshot.pendingRunModuleOffer?.offerId,
          secondSnapshot.pendingRunModuleOffer?.offerId,
        );
        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: offer.moduleIds.first,
          ),
          isTrue,
        );
        expect(session.pendingRunModuleOffer, isNull);
      }

      completeWave(session); // wave 7 must not open another draft
      expect(session.pendingRunModuleOffer, isNull);

      expect(picker.seenCandidates, hasLength(3));
      expect(session.acquiredRunModules, [
        RunModuleId.heavyCaliber,
        RunModuleId.overclockRelay,
        RunModuleId.longSight,
      ]);
    });

    test(
      'module selection rejects stale, wrong, and non-offered choices atomically',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
        ]);
        final session = GameSession.initial(
          squad: testDeploySquad,
          stage: stageWithWaveCount(8),
          offerPicker: picker,
        );
        completeWave(session);
        completeWave(session);
        final offer = session.pendingRunModuleOffer!;
        final goldBefore = session.gold;
        final acquiredBefore = session.acquiredRunModules;

        expect(
          session.selectRunModule(
            offerId: offer.offerId - 1,
            moduleId: offer.moduleIds.first,
          ),
          isFalse,
        );
        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: RunModuleId.cryoReservoir,
          ),
          isFalse,
        );
        expect(session.gold, goldBefore);
        expect(session.acquiredRunModules, acquiredBefore);
        expect(session.pendingRunModuleOffer?.offerId, offer.offerId);

        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: RunModuleId.emergencySalvage,
          ),
          isFalse,
        );
        expect(session.pendingRunModuleOffer?.offerId, offer.offerId);

        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: RunModuleId.heavyCaliber,
          ),
          isTrue,
        );
        expect(session.pendingRunModuleOffer, isNull);
        expect(session.acquiredRunModules, [RunModuleId.heavyCaliber]);
      },
    );

    test(
      'Emergency Salvage grants its definition-owned immediate gold once',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.emergencySalvage,
            RunModuleId.heavyCaliber,
            RunModuleId.longSight,
          ],
        ]);
        final session = GameSession.initial(
          squad: testDeploySquad,
          stage: stageWithWaveCount(8),
          offerPicker: picker,
        );
        completeWave(session);
        completeWave(session);
        final before = session.gold;
        final offer = session.pendingRunModuleOffer!;

        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: RunModuleId.emergencySalvage,
          ),
          isTrue,
        );
        expect(
          session.gold,
          before +
              runModuleDefinition(RunModuleId.emergencySalvage).immediateGold,
        );
        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: RunModuleId.emergencySalvage,
          ),
          isFalse,
        );
        expect(
          session.gold,
          before +
              runModuleDefinition(RunModuleId.emergencySalvage).immediateGold,
        );
      },
    );

    test('restart clears module state but offer IDs continue increasing', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
        const [
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
          RunModuleId.emergencySalvage,
        ],
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
      ]);
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        offerPicker: picker,
      );
      completeWave(session);
      completeWave(session);
      final firstOffer = session.pendingRunModuleOffer!;
      expect(
        session.selectRunModule(
          offerId: firstOffer.offerId,
          moduleId: firstOffer.moduleIds.first,
        ),
        isTrue,
      );
      completeWave(session);
      completeWave(session);
      final secondOffer = session.pendingRunModuleOffer!;
      expect(secondOffer.offerId, greaterThan(firstOffer.offerId));

      session.restart();
      expect(session.pendingRunModuleOffer, isNull);
      expect(session.acquiredRunModules, isEmpty);

      completeWave(session);
      completeWave(session);
      expect(
        session.pendingRunModuleOffer!.offerId,
        greaterThan(secondOffer.offerId),
      );
    });

    test('placed family modules surface as draft candidates once built', () {
      const familyModuleByTower = <TowerType, RunModuleId>{
        TowerType.cryo: RunModuleId.cryoReservoir,
        TowerType.rocket: RunModuleId.rocketFusing,
        TowerType.ionChain: RunModuleId.relayArc,
        TowerType.nanite: RunModuleId.foundryNanites,
        TowerType.laser: RunModuleId.auroraFocus,
        TowerType.railgun: RunModuleId.siegeRounds,
        TowerType.gravityWell: RunModuleId.gravityEcho,
        TowerType.droneBay: RunModuleId.salvagedDrones,
      };

      for (final family in familyModuleByTower.entries) {
        final picker = _RecordingOfferPicker();
        final session = GameSession.initial(
          squad: testSquadOf([testCharacterFor(family.key)]),
          stage: stageWithWaveCount(8),
          gold: 9999,
          offerPicker: picker,
          availableRunModules: {...RunModuleUnlocks.baseModules, family.value},
        );
        const cell = GridPosition(2, 1);

        // Squad membership makes the style deployable from wave 1 — no wave
        // clock gates it — so the member goes down before the first draft.
        expect(
          session.placeTower(cell, testCharacterFor(family.key)).isAllowed,
          isTrue,
          reason: '${family.key} must be placeable from wave 1',
        );

        // The next scheduled draft must surface the placed family's module.
        while (session.pendingRunModuleOffer == null) {
          completeWave(session);
        }
        final draftIndex = picker.candidateHistory.length - 1;
        expect(
          picker.candidateHistory[draftIndex],
          contains(family.value),
          reason:
              'a placed ${family.key} member puts ${family.value} '
              'among draft ${draftIndex + 1} candidates',
        );
        expect(session.pendingRunModuleOffer!.moduleIds.toSet(), hasLength(3));
      }
    });

    test('eligible unplaced family module skips a full first pass', () {
      final picker = _RecordingOfferPicker();
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        offerPicker: picker,
        availableRunModules: {
          ...RunModuleUnlocks.baseModules,
          RunModuleId.gravityEcho,
        },
      );

      clearTwoWaves(session);

      // Four universal candidates remain, so the fallback never runs and the
      // unplaced Gravity Well family is not preferred for draft 1.
      final candidates = picker.candidateHistory.single;
      expect(candidates, hasLength(greaterThanOrEqualTo(3)));
      expect(
        candidates.every((id) => runModuleDefinition(id).tower == null),
        isTrue,
      );
    });

    test(
      'eligible unplaced family module enters via the later-draft fallback',
      () {
        final picker = _RecordingOfferPicker();
        final session = GameSession.initial(
          squad: testDeploySquad,
          stage: stageWithWaveCount(8),
          offerPicker: picker,
          availableRunModules: {
            ...RunModuleUnlocks.baseModules,
            RunModuleId.gravityEcho,
          },
        );

        clearTwoWaves(session);
        var offer = session.pendingRunModuleOffer!;
        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: RunModuleId.heavyCaliber,
          ),
          isTrue,
        );

        clearTwoWaves(session);
        // Draft 2 excludes the acquired Heavy Caliber.
        expect(
          picker.candidateHistory[1],
          isNot(contains(RunModuleId.heavyCaliber)),
        );
        offer = session.pendingRunModuleOffer!;
        expect(
          session.selectRunModule(
            offerId: offer.offerId,
            moduleId: RunModuleId.overclockRelay,
          ),
          isTrue,
        );

        clearTwoWaves(session);
        // Only two universal candidates remain, so the unlocked-family fallback
        // legitimately admits the eligible-but-unplaced Gravity Echo.
        final candidates = picker.candidateHistory[2];
        expect(candidates, isNot(contains(RunModuleId.heavyCaliber)));
        expect(candidates, isNot(contains(RunModuleId.overclockRelay)));
        expect(candidates, contains(RunModuleId.cryoReservoir));
        expect(candidates, contains(RunModuleId.rocketFusing));
        expect(candidates, contains(RunModuleId.gravityEcho));
      },
    );

    test('uncommitted family blueprints are never draft candidates', () {
      final picker = _RecordingOfferPicker();
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        gold: 9999,
        offerPicker: picker,
      );
      const cell = GridPosition(2, 1);

      expect(
        session
            .placeTower(cell, testCharacterFor(TowerType.gravityWell))
            .isAllowed,
        isTrue,
      );
      while (session.pendingRunModuleOffer == null) {
        completeWave(session);
      }

      const gatedBlueprints = {
        RunModuleId.relayCalibration,
        RunModuleId.relayArc,
        RunModuleId.salvagedDrones,
        RunModuleId.foundryNanites,
        RunModuleId.auroraFocus,
        RunModuleId.siegeRounds,
        RunModuleId.gravityEcho,
      };
      expect(
        session.availableRunModules.intersection(gatedBlueprints),
        isEmpty,
      );
      expect(
        picker.candidateHistory.every(
          (ids) => ids.toSet().intersection(gatedBlueprints).isEmpty,
        ),
        isTrue,
        reason:
            'Placed Gravity Well must not surface the uncommitted '
            'Gravity Echo blueprint',
      );
    });

    test('default session excludes the locked blueprint', () {
      final picker = _RecordingOfferPicker();
      final session = GameSession.initial(
        squad: testDeploySquad,
        offerPicker: picker,
      );

      clearTwoWaves(session);

      expect(
        picker.candidateHistory.single,
        isNot(contains(RunModuleId.relayCalibration)),
      );
    });

    test('explicit unlocked eligibility can offer Relay Calibration', () {
      final picker = _RecordingOfferPicker();
      final session = GameSession.initial(
        squad: testDeploySquad,
        offerPicker: picker,
        availableRunModules: {
          ...RunModuleUnlocks.baseModules,
          RunModuleId.relayCalibration,
        },
      );

      clearTwoWaves(session);

      expect(
        picker.candidateHistory.single,
        contains(RunModuleId.relayCalibration),
      );
      expect(session.pendingRunModuleOffer!.moduleIds.toSet(), hasLength(3));
    });

    test('eligible module set stays frozen during one attempt', () {
      final picker = _RecordingOfferPicker();
      final session = GameSession.initial(
        squad: testDeploySquad,
        offerPicker: picker,
        availableRunModules: RunModuleUnlocks.baseModules,
      );

      clearTwoWaves(session);
      final firstOffer = session.pendingRunModuleOffer!;
      expect(
        session.selectRunModule(
          offerId: firstOffer.offerId,
          moduleId: firstOffer.moduleIds.first,
        ),
        isTrue,
      );

      clearTwoWaves(session);

      expect(
        picker.candidateHistory.every(
          (ids) => !ids.contains(RunModuleId.relayCalibration),
        ),
        isTrue,
      );
    });

    test('resolveTowerStats and selected snapshot use acquired modules', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.longSight,
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
        ],
      ]);
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        offerPicker: picker,
      );
      expect(
        session
            .placeTower(
              const GridPosition(2, 1),
              testCharacterFor(TowerType.laser),
            )
            .isAllowed,
        isTrue,
      );
      completeWave(session);
      completeWave(session);
      final offer = session.pendingRunModuleOffer!;
      expect(
        session.selectRunModule(
          offerId: offer.offerId,
          moduleId: RunModuleId.longSight,
        ),
        isTrue,
      );
      final tower = session.towers.single;
      final stats = session.resolveTowerStats(tower);
      final snapshot = session.snapshot(selectedTower: tower);

      expect(snapshot.selectedTowerStats, isNotNull);
      expect(snapshot.selectedTowerStats!.range, stats.range);
      expect(
        stats.range,
        closeTo(
          GameBalance.towerStats(TowerType.laser, level: 1).range *
              runModuleDefinition(RunModuleId.longSight).rangeMultiplier,
          1e-9,
        ),
      );
    });

    test('pending module draft blocks every build mutation until selected', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
      ]);
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        gold: 500,
        offerPicker: picker,
      );
      const towerPosition = GridPosition(2, 1);
      expect(
        session
            .placeTower(towerPosition, testCharacterFor(TowerType.laser))
            .isAllowed,
        isTrue,
      );
      final tower = session.towerAt(towerPosition)!;
      expect(session.upgradeTower(tower.id), isTrue);

      // A separate level-1 member isolates the upgrade gate: Hikari is
      // already deployed above, so Haruto (same laser style, distinct
      // member) supplies the second tower.
      const upgradeCandidatePosition = GridPosition(4, 1);
      expect(
        session
            .placeTower(upgradeCandidatePosition, Character.haruto)
            .isAllowed,
        isTrue,
      );
      final upgradeCandidate = session.towerAt(upgradeCandidatePosition)!;
      expect(upgradeCandidate.level, 1);

      completeWave(session);
      completeWave(session);

      final offer = session.pendingRunModuleOffer!;
      expect(
        session
            .validatePlacement(
              const GridPosition(3, 1),
              testCharacterFor(TowerType.laser),
            )
            .failure,
        PlacementFailure.pendingModuleDraft,
      );
      expect(session.upgradeTower(upgradeCandidate.id), isFalse);
      expect(session.upgradeTower(tower.id), isFalse);
      expect(session.sellTower(tower.id), isNull);
      expect(
        session.setTargetingMode(tower.id, TowerTargetingMode.strongest),
        isFalse,
      );
      expect(session.startWave(), isFalse);
      expect(session.snapshot().canStartWave, isFalse);

      expect(
        session.selectRunModule(
          offerId: offer.offerId,
          moduleId: offer.moduleIds.first,
        ),
        isTrue,
      );
      expect(
        session
            .validatePlacement(const GridPosition(3, 1), Character.elena)
            .isAllowed,
        isTrue,
      );
      expect(session.snapshot().canStartWave, isTrue);
      expect(session.startWave(), isTrue);
    });
  });

  group('GameSession campaign modifiers', () {
    test('defaults to empty when omitted', () {
      final session = GameSession.initial(squad: testDeploySquad);
      expect(session.campaignModifiers, CampaignModifiers.empty);
    });

    test('are stored on the session', () {
      const mods = CampaignModifiers(bonusGold: 30, bonusHealth: 5);
      final session = GameSession.initial(
        squad: testDeploySquad,
        campaignModifiers: mods,
      );
      expect(session.campaignModifiers, mods);
    });

    test('starting gold/health reflect them when no overrides', () {
      const mods = CampaignModifiers(bonusGold: 30, bonusHealth: 5);
      final session = GameSession.initial(
        squad: testDeploySquad,
        campaignModifiers: mods,
      );
      expect(session.startingGold, GameBalance.startingGold + 30);
      expect(session.startingBaseHealth, GameBalance.initialBaseHealth + 5);
    });

    test('explicit gold/baseHealth overrides still win over them', () {
      const mods = CampaignModifiers(bonusGold: 30);
      final session = GameSession.initial(
        squad: testDeploySquad,
        campaignModifiers: mods,
        gold: 999,
        baseHealth: 999,
      );
      expect(session.startingGold, 999);
      expect(session.startingBaseHealth, 999);
    });

    test('wave-clear bonus pays the authored wave value', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(session.startWave(), isTrue);
      session.finishActiveWave();

      // Campaign progress no longer scales wave-clear bonuses: the first
      // wave's authored 30-point bonus pays through unchanged.
      expect(session.phase, GamePhase.build);
      expect(session.gold, GameBalance.startingGold + 30);
    });

    test('clear bonus preview matches the authored Outpost Alpha value', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: OrionCampaign.stageOne,
      );
      final base = OrionCampaign.stageOne.waves.first.clearBonus;

      expect(session.snapshot().nextWavePreview?.clearBonus, base);
    });

    test(
      'restart refreshes starting resources from new campaign modifiers',
      () {
        final session = GameSession.initial(squad: testDeploySquad);

        expect(session.gold, GameBalance.startingGold);
        expect(session.startingBaseHealth, GameBalance.initialBaseHealth);

        const refreshed = CampaignModifiers(bonusGold: 40, bonusHealth: 3);
        session.restart(campaignModifiers: refreshed);

        expect(session.campaignModifiers, refreshed);
        expect(session.startingGold, GameBalance.startingGold + 40);
        expect(session.gold, GameBalance.startingGold + 40);
        expect(session.startingBaseHealth, GameBalance.initialBaseHealth + 3);
        expect(session.baseHealth, GameBalance.initialBaseHealth + 3);
      },
    );
  });

  group('GameSession progression previews', () {
    test('upgrade preview equals the real resolved stats after upgrading', () {
      final session = _modifiedSession();
      expect(session.acquiredRunModules, [
        RunModuleId.heavyCaliber,
        RunModuleId.longSight,
      ]);
      for (final cell in [_laserCell, _cryoCell, _gravityCell]) {
        final tower = session.towerAt(cell)!;
        final preview = session
            .snapshot(selectedTower: tower)
            .selectedTowerUpgradeStats;
        expect(preview, isNotNull, reason: tower.type.name);

        expect(session.upgradeTower(tower.id), isTrue);
        final actual = session.resolveTowerStats(session.towerAt(cell)!);
        expect(
          _statsSignature(preview!),
          _statsSignature(actual),
          reason: tower.type.name,
        );
      }
    });

    test(
      'signature previews equal the real resolved stats after upgrading',
      () {
        for (final cell in [_laserCell, _cryoCell, _gravityCell]) {
          final session = _modifiedSession();
          final tower = session.towerAt(cell)!;
          final id = tower.id;
          expect(session.upgradeTower(id), isTrue);
          // At tier 2 the shared next-tier preview IS the fixed signature.
          final preview = session
              .snapshot(selectedTower: session.towerAt(cell))
              .selectedTowerUpgradeStats;
          expect(preview, isNotNull, reason: tower.character.name);
          expect(
            preview!.specialization,
            tower.character.signature,
            reason: tower.character.name,
          );

          expect(session.upgradeTower(id), isTrue);
          final actual = session.resolveTowerStats(session.towerAt(cell)!);
          expect(
            _statsSignature(preview),
            _statsSignature(actual),
            reason: tower.character.name,
          );
        }
      },
    );

    test('reading previews does not mutate the session', () {
      final session = _modifiedSession();
      final laser = session.towerAt(_laserCell)!;
      expect(session.upgradeTower(laser.id), isTrue);

      List<Object?> state() => [
        session.gold,
        session.phase,
        session.waveIndex,
        session.pendingRunModuleOffer,
        [...session.acquiredRunModules],
        [
          for (final tower in session.towers)
            (tower.id, tower.level, tower.specialization),
        ],
      ];

      final before = state();
      for (var i = 0; i < 3; i += 1) {
        session.snapshot(selectedTower: session.towerAt(_laserCell));
        session.snapshot(selectedTower: session.towerAt(_cryoCell));
      }
      expect(state(), before);
    });

    test('previews only exist for the next available progression step', () {
      final session = _modifiedSession();
      final none = session.snapshot();
      expect(none.selectedTowerUpgradeStats, isNull);

      final level1 = session.snapshot(
        selectedTower: session.towerAt(_cryoCell),
      );
      expect(level1.selectedTowerUpgradeStats, isNotNull);
      expect(level1.selectedTowerUpgradeStats!.level, 2);

      final id = session.towerAt(_cryoCell)!.id;
      expect(session.upgradeTower(id), isTrue);
      final level2 = session.snapshot(
        selectedTower: session.towerAt(_cryoCell),
      );
      // Tier 2 -> 3 is the same next-tier projection, now carrying the
      // member's fixed signature.
      expect(level2.selectedTowerUpgradeStats, isNotNull);
      expect(level2.selectedTowerUpgradeStats!.level, 3);
      expect(
        level2.selectedTowerUpgradeStats!.specialization,
        session.towerAt(_cryoCell)!.character.signature,
      );

      expect(session.upgradeTower(id), isTrue);
      final level3 = session.snapshot(
        selectedTower: session.towerAt(_cryoCell),
      );
      expect(level3.selectedTowerUpgradeStats, isNull);
    });
  });

  group('GameSession module beneficiaries', () {
    test('counts placed beneficiaries for each offered module only', () {
      // Jin and Rin share cryo so the reservoir counts two beneficiaries;
      // Hikari stands in for the laser slot.
      final session = GameSession.initial(
        squad: testSquadOf([Character.jin, Character.rin, Character.hikari]),
        stage: stageWithWaveCount(8),
        gold: 100000,
        offerPicker: _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.cryoReservoir,
            RunModuleId.emergencySalvage,
          ],
        ]),
      );
      expect(session.snapshot().pendingRunModuleBeneficiaries, isEmpty);
      expect(
        session.placeTower(const GridPosition(0, 2), Character.jin).isAllowed,
        isTrue,
      );
      // Rin shares Jin's cryo style but deploys as her own member.
      expect(
        session.placeTower(const GridPosition(1, 2), Character.rin).isAllowed,
        isTrue,
      );
      expect(
        session
            .placeTower(
              const GridPosition(2, 2),
              testCharacterFor(TowerType.laser),
            )
            .isAllowed,
        isTrue,
      );
      completeWave(session);
      completeWave(session);

      final offer = session.pendingRunModuleOffer!;
      expect(offer.moduleIds, [
        RunModuleId.heavyCaliber,
        RunModuleId.cryoReservoir,
        RunModuleId.emergencySalvage,
      ]);
      expect(session.snapshot().pendingRunModuleBeneficiaries, {
        RunModuleId.heavyCaliber: 3,
        RunModuleId.cryoReservoir: 2,
        RunModuleId.emergencySalvage: 0,
      });

      expect(
        session.selectRunModule(
          offerId: offer.offerId,
          moduleId: RunModuleId.cryoReservoir,
        ),
        isTrue,
      );
      expect(session.snapshot().pendingRunModuleBeneficiaries, isEmpty);
    });
  });

  group('GameSession buyMemberLevel', () {
    test('buys one level for exact gold and updates tower and squad', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      session.placeTower(
        const GridPosition(0, 2),
        testCharacterFor(TowerType.cryo),
      );
      final tower = session.towers.firstWhere(
        (t) => t.character == testCharacterFor(TowerType.laser),
      );
      final before = session.snapshot(selectedTower: tower);

      final bought = session.buyMemberLevel(tower.id, 1);

      expect(bought, isNotNull);
      expect(bought!.characterLevel, 2);
      expect(session.gold, 500 - 50 - 70 - 100);
      expect(session.squadLevel(bought.character), 2);
      // Other members are untouched.
      expect(session.squadLevel(testCharacterFor(TowerType.cryo)), 1);
      // Snapshot is immutable: the earlier projection still shows level 1.
      expect(before.squadLevels[bought.character], 1);
      final after = session.snapshot(selectedTower: bought);
      expect(after.squadLevels[bought.character], 2);
      expect(after.squad, testDeploySquad.keys.toList());
      // Next-level preview matches the real stats after purchase.
      expect(before.selectedTowerLevelUpCost, 100);
      expect(
        _statsSignature(before.selectedTowerLevelStats!),
        _statsSignature(session.resolveTowerStats(bought)),
      );
    });

    test('works at tiers 1, 2 and 3 without changing the tier', () {
      for (var tier = 1; tier <= 3; tier++) {
        final session = GameSession.initial(squad: testDeploySquad, gold: 500);
        session.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.laser),
        );
        final id = session.towers.single.id;
        for (var step = 1; step < tier; step++) {
          expect(session.upgradeTower(id), isTrue);
        }
        final bought = session.buyMemberLevel(id, 1);
        expect(bought, isNotNull);
        expect(bought!.characterLevel, 2);
        expect(bought.level, tier);
        expect(session.towers.single.level, tier);
      }
    });

    test(
      'denies purchase with insufficient gold and leaves state unchanged',
      () {
        final session = GameSession.initial(squad: testDeploySquad, gold: 149);
        session.placeTower(
          const GridPosition(0, 0),
          testCharacterFor(TowerType.laser),
        );
        final tower = session.towers.single;
        // 150 - 50 deploy = 100... use 149 - 50 = 99 < 100 price.
        expect(session.buyMemberLevel(tower.id, 1), isNull);
        expect(session.gold, 99);
        expect(session.towers.single.characterLevel, 1);
        expect(session.squadLevel(tower.character), 1);
      },
    );

    test('denies unknown tower, undeployed member and stale level', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      final goldBefore = session.gold;

      expect(session.buyMemberLevel(9999, 1), isNull);
      expect(session.buyMemberLevel(tower.id, 2), isNull);
      expect(session.buyMemberLevel(tower.id, 0), isNull);
      expect(session.gold, goldBefore);
      expect(session.towers.single.characterLevel, 1);
      expect(session.squadLevel(tower.character), 1);
    });

    test('denies purchase at the profile cap', () {
      final capped = {for (final member in testDeploySquad.keys) member: 1}
        ..[testCharacterFor(TowerType.laser)] = 40;
      final session = GameSession.initial(squad: capped, gold: 10000);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      expect(session.buyMemberLevel(tower.id, 40), isNull);
      expect(session.gold, 10000 - 50);
      final snapshot = session.snapshot(selectedTower: tower);
      expect(snapshot.selectedTowerLevelUpCost, isNull);
      expect(snapshot.selectedTowerLevelStats, isNull);
    });

    test('denies purchase outside the build phase', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      expect(session.startWave(), isTrue);
      expect(session.buyMemberLevel(tower.id, 1), isNull);
      expect(session.gold, 500 - 50);
      expect(session.towers.single.characterLevel, 1);
    });

    test('denies purchase after win or loss', () {
      final won = GameSession.initial(squad: testDeploySquad, gold: 500);
      won.placeTower(const GridPosition(0, 0), Character.haruto);
      final wonTower = won.towers.single;
      for (var i = 0; i < won.stage.waves.length; i++) {
        expect(won.startWave(), isTrue);
        won.finishActiveWave();
        selectPendingModuleIfNeeded(won);
      }
      expect(won.phase, GamePhase.won);
      expect(won.buyMemberLevel(wonTower.id, 1), isNull);

      final lost = GameSession.initial(
        squad: testDeploySquad,
        gold: 500,
        baseHealth: 1,
      );
      lost.placeTower(const GridPosition(0, 0), Character.haruto);
      final lostTower = lost.towers.single;
      expect(lost.startWave(), isTrue);
      lost.damageBase(1);
      expect(lost.phase, GamePhase.lost);
      expect(lost.buyMemberLevel(lostTower.id, 1), isNull);
    });

    test('denies purchase with a pending module draft', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      completeWave(session);
      completeWave(session);
      expect(session.pendingRunModuleOffer, isNotNull);
      final tower = session.towers.single;
      expect(session.buyMemberLevel(tower.id, 1), isNull);
      expect(session.towers.single.characterLevel, 1);
    });

    test('works in endless mode', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        gold: 500,
        mode: RunMode.endless,
      );
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final tower = session.towers.single;
      final bought = session.buyMemberLevel(tower.id, 1);
      expect(bought, isNotNull);
      expect(bought!.characterLevel, 2);
    });

    test('applies two sequential purchases at new displayed prices', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final id = session.towers.single.id;
      expect(session.buyMemberLevel(id, 1)?.characterLevel, 2);
      // Stale retry at the old displayed price is denied.
      expect(session.buyMemberLevel(id, 1), isNull);
      expect(session.buyMemberLevel(id, 2)?.characterLevel, 3);
      expect(session.towers.single.characterLevel, 3);
      expect(session.squadLevel(testCharacterFor(TowerType.laser)), 3);
      expect(session.gold, 500 - 50 - 100 - 200);
    });

    test('recall refund excludes level gold and redeploy keeps the level', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final id = session.towers.single.id;
      expect(session.upgradeTower(id), isTrue); // -70
      expect(session.buyMemberLevel(id, 1)?.characterLevel, 2); // -100
      final refund = session.sellTower(id);
      expect(refund, (50 + 70) * 70 ~/ 100);
      expect(session.towers, isEmpty);
      // Redeploying the same member keeps the purchased session level.
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      expect(session.towers.single.characterLevel, 2);
      expect(session.towers.single.level, 1);
    });

    test('restart keeps bought levels but resets gold, towers and tiers', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 500);
      session.placeTower(
        const GridPosition(0, 0),
        testCharacterFor(TowerType.laser),
      );
      final id = session.towers.single.id;
      expect(session.buyMemberLevel(id, 1), isNotNull);
      session.restart();
      expect(session.towers, isEmpty);
      expect(session.gold, 500);
      expect(session.squadLevel(testCharacterFor(TowerType.laser)), 2);
      session.placeTower(
        const GridPosition(0, 2),
        testCharacterFor(TowerType.laser),
      );
      expect(session.towers.single.characterLevel, 2);
      expect(session.towers.single.level, 1);
    });

    test('starting gold cannot fund LV 2 to 3 after deployment', () {
      final plain = GameSession.initial(squad: testDeploySquad);
      plain.placeTower(const GridPosition(0, 0), Character.haruto);
      // 150 - 50 deploy - 100 level = 0; next level costs 200.
      expect(plain.buyMemberLevel(plain.towers.single.id, 1), isNotNull);
      expect(plain.buyMemberLevel(plain.towers.single.id, 2), isNull);

      final salvaged = GameSession.initial(
        squad: testDeploySquad,
        campaignModifiers: const CampaignModifiers(bonusGold: 30),
      );
      salvaged.placeTower(const GridPosition(0, 0), Character.haruto);
      expect(salvaged.buyMemberLevel(salvaged.towers.single.id, 1), isNotNull);
      expect(salvaged.buyMemberLevel(salvaged.towers.single.id, 2), isNull);
    });
  });

  group('GameSession snapshot placed towers', () {
    test('starts empty before any tower is placed', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(session.snapshot().placedTowers, isEmpty);
    });

    test('projects a newly placed tower as a Level-1 entry', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(
        session
            .placeTower(
              const GridPosition(2, 2),
              testCharacterFor(TowerType.laser),
            )
            .isAllowed,
        isTrue,
      );

      final towers = session.snapshot().placedTowers;
      expect(towers, hasLength(1));
      expect(towers.single.type, TowerType.laser);
      expect(towers.single.position, const GridPosition(2, 2));
      expect(towers.single.level, 1);
    });

    test('does not live-update an earlier snapshot after an upgrade', () {
      final session = GameSession.initial(squad: testDeploySquad, gold: 200);
      expect(
        session
            .placeTower(
              const GridPosition(2, 2),
              testCharacterFor(TowerType.laser),
            )
            .isAllowed,
        isTrue,
      );
      final before = session.snapshot();
      final tower = session.towers.single;
      expect(before.placedTowers.single.level, 1);

      expect(session.upgradeTower(tower.id), isTrue);

      expect(before.placedTowers.single.level, 1);
      expect(session.snapshot().placedTowers.single.level, 2);
    });
  });

  group('GameSession endless mode', () {
    test('defaults to the mission run mode', () {
      final session = GameSession.initial(squad: testDeploySquad);

      expect(session.mode, RunMode.mission);
      expect(session.enemyHealthMultiplier, 1);
      final snapshot = session.snapshot();
      expect(snapshot.isEndless, isFalse);
      expect(snapshot.missionWaveTotal, session.stage.waves.length);
      expect(snapshot.wavesCleared, 0);
      expect(
        snapshot.nextWavePreview?.missionWaveTotal,
        session.stage.waves.length,
      );
      expect(snapshot.nextWavePreview?.enemyHealthMultiplier, 1);
    });

    test('wraps the wave script and never wins', () {
      final waves = <WaveDefinition>[
        for (var index = 0; index < 7; index += 1)
          WaveDefinition(groups: const [], clearBonus: 10 + index),
        const WaveDefinition(
          groups: [
            WaveGroup(enemyCount: 1, enemyStats: GameBalance.relayBreaker),
          ],
          clearBonus: 50,
        ),
      ];
      final stage = StageDefinition(
        id: 'endless-distinct-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: waves,
      );
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stage,
        mode: RunMode.endless,
      );

      expect(session.mode, RunMode.endless);
      for (var index = 0; index < waves.length * 2; index += 1) {
        final scriptIndex = index % waves.length;
        expect(
          identical(session.activeWave, waves[scriptIndex]),
          isTrue,
          reason: 'waveIndex $index should read script[$scriptIndex]',
        );
        final preview = session.snapshot().nextWavePreview;
        expect(
          preview?.clearBonus,
          waves[scriptIndex].clearBonus,
          reason: 'waveIndex $index preview should price script[$scriptIndex]',
        );
        if (scriptIndex == waves.length - 1) {
          expect(
            session.activeWave!.groups.single.enemyStats,
            isA<BossDefinition>(),
            reason: 'wave ${index + 1} should be the scripted boss',
          );
          expect(preview?.groups.single.label(englishL10n), 'Gatebreaker');
        }
        completeWave(session);
        selectPendingModuleIfNeeded(session);
      }

      expect(session.phase, GamePhase.build);
      expect(session.waveIndex, waves.length * 2);
      expect(
        identical(session.activeWave, waves.first),
        isTrue,
        reason: 'waveIndex 16 should wrap to script[0]',
      );

      expect(session.startWave(), isTrue);
      session.finishActiveWave();
      selectPendingModuleIfNeeded(session);

      expect(session.phase, GamePhase.build);
      expect(session.waveIndex, waves.length * 2 + 1);
      expect(
        identical(session.activeWave, waves[1]),
        isTrue,
        reason: 'waveIndex 17 should wrap to script[1]',
      );
    });

    test('pays the scripted boss-wave clear bonus instead of zeroing it', () {
      final stage = StageDefinition(
        id: 'endless-boss-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [
          WaveDefinition(groups: [], clearBonus: 30),
          WaveDefinition(
            groups: [
              WaveGroup(enemyCount: 1, enemyStats: GameBalance.relayBreaker),
            ],
            clearBonus: 50,
          ),
        ],
      );
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stage,
        mode: RunMode.endless,
      );
      final startingGold = session.gold;

      completeWave(session);
      expect(session.gold, startingGold + 30);

      final bossPreview = session.snapshot().nextWavePreview;
      expect(bossPreview, isNotNull);
      expect(bossPreview!.groups.single.label(englishL10n), 'Gatebreaker');
      expect(bossPreview.clearBonus, 50);

      completeWave(session);
      expect(session.phase, GamePhase.build);
      expect(session.gold, startingGold + 80);
      expect(session.snapshot().nextWavePreview?.clearBonus, 30);
    });

    test('opens module drafts only in the first loop', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
        const [
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
          RunModuleId.emergencySalvage,
        ],
        const [
          RunModuleId.longSight,
          RunModuleId.emergencySalvage,
          RunModuleId.cryoReservoir,
        ],
      ]);
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        mode: RunMode.endless,
        offerPicker: picker,
      );

      for (var wave = 1; wave <= 14; wave += 1) {
        completeWave(session);
        final offer = session.pendingRunModuleOffer;
        if (wave == 2 || wave == 4 || wave == 6) {
          expect(offer, isNotNull, reason: 'draft expected after wave $wave');
          expect(
            session.selectRunModule(
              offerId: offer!.offerId,
              moduleId: offer.moduleIds.first,
            ),
            isTrue,
          );
        } else {
          expect(offer, isNull, reason: 'no draft expected after wave $wave');
        }
      }

      expect(picker.seenCandidates, hasLength(3));
      expect(session.acquiredRunModules, [
        RunModuleId.heavyCaliber,
        RunModuleId.overclockRelay,
        RunModuleId.longSight,
      ]);
    });

    test('enemyHealthMultiplier grows by loop', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        mode: RunMode.endless,
      );

      expect(session.enemyHealthMultiplier, 1);
      for (var wave = 0; wave < session.stage.waves.length; wave += 1) {
        completeWave(session);
        selectPendingModuleIfNeeded(session);
      }

      expect(
        session.enemyHealthMultiplier,
        closeTo(GameBalance.endlessLoopHealthGrowth, 1e-9),
      );
    });

    test('snapshot keeps counting waves past the script', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        mode: RunMode.endless,
      );

      for (var wave = 0; wave < session.stage.waves.length; wave += 1) {
        completeWave(session);
        selectPendingModuleIfNeeded(session);
      }

      final snapshot = session.snapshot();
      expect(snapshot.isEndless, isTrue);
      expect(snapshot.missionWaveTotal, isNull);
      expect(snapshot.waveNumber, session.stage.waves.length + 1);
      expect(snapshot.wavesCleared, session.stage.waves.length);

      final preview = snapshot.nextWavePreview;
      expect(preview, isNotNull);
      expect(preview!.missionWaveTotal, isNull);
      expect(preview.waveNumber, session.stage.waves.length + 1);
      expect(
        preview.enemyHealthMultiplier,
        closeTo(GameBalance.endlessLoopHealthGrowth, 1e-9),
      );
    });

    test('wavesCleared counts only finished waves on defeat', () {
      final firstWaveLoss = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        mode: RunMode.endless,
      );
      expect(firstWaveLoss.startWave(), isTrue);
      firstWaveLoss.damageBase(firstWaveLoss.startingBaseHealth);

      expect(firstWaveLoss.phase, GamePhase.lost);
      expect(firstWaveLoss.snapshot().wavesCleared, 0);

      final ninthWaveLoss = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        mode: RunMode.endless,
      );
      for (var wave = 0; wave < 8; wave += 1) {
        completeWave(ninthWaveLoss);
        selectPendingModuleIfNeeded(ninthWaveLoss);
      }
      expect(ninthWaveLoss.startWave(), isTrue);
      ninthWaveLoss.damageBase(ninthWaveLoss.startingBaseHealth);

      expect(ninthWaveLoss.phase, GamePhase.lost);
      expect(ninthWaveLoss.snapshot().wavesCleared, 8);
    });

    test('restart keeps the endless run mode', () {
      final session = GameSession.initial(
        squad: testDeploySquad,
        stage: stageWithWaveCount(8),
        mode: RunMode.endless,
      );
      completeWave(session);

      session.restart();

      expect(session.mode, RunMode.endless);
      expect(session.waveIndex, 0);
      expect(session.phase, GamePhase.build);
      expect(session.snapshot().isEndless, isTrue);
      expect(session.snapshot().missionWaveTotal, isNull);

      for (var wave = 0; wave < session.stage.waves.length; wave += 1) {
        completeWave(session);
        selectPendingModuleIfNeeded(session);
      }
      expect(session.phase, GamePhase.build);
      expect(session.startWave(), isTrue);
      expect(session.phase, GamePhase.wave);
    });
  });
}
