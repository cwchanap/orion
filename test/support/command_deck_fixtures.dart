import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';

/// Logical viewports for no-overflow/reachability smoke coverage of the
/// command deck: two phone portraits and one landscape.
const List<Size> commandDeckSmokeViewports = [
  Size(390, 844),
  Size(375, 812),
  Size(844, 390),
];

/// Runs [body] once per [commandDeckSmokeViewports] entry, setting the test
/// viewport to that logical size first and restoring the original view
/// afterwards. Intended for smoke checks (no overflow, key controls
/// reachable), not repeated content assertions.
Future<void> pumpAcrossCommandDeckViewports(
  WidgetTester tester,
  Future<void> Function(Size viewport) body,
) async {
  final previousPhysicalSize = tester.view.physicalSize;
  final previousDevicePixelRatio = tester.view.devicePixelRatio;
  addTearDown(() {
    tester.view.physicalSize = previousPhysicalSize;
    tester.view.devicePixelRatio = previousDevicePixelRatio;
  });

  for (final viewport in commandDeckSmokeViewports) {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    await body(viewport);
  }
}

GameSnapshot commandDeckSnapshot({
  GamePhase phase = GamePhase.build,
  int gold = 150,
  int baseHealth = 20,
  int startingBaseHealth = 20,
  int waveNumber = 1,
  int? missionWaveTotal = 8,
  int wavesCleared = 0,
  int? waveHostilesTotal,
  int? waveHostilesRemaining,
  int? waveClearBonus,
  String stageId = 'outpost-alpha',
  List<TowerType> unlockedTowerTypes = const [
    TowerType.laser,
    TowerType.rocket,
    TowerType.cryo,
    TowerType.railgun,
    TowerType.ionChain,
    TowerType.nanite,
    TowerType.gravityWell,
    TowerType.droneBay,
  ],
  List<Character> squad = const [Character.haruto, Character.mio],
  Map<Character, int> squadLevels = const {
    Character.haruto: 1,
    Character.mio: 1,
  },
  List<StageModifier> stageModifiers = const [],
  WavePreview? nextWavePreview,
  GridPosition? selectedCell,
  PlacedTower? selectedTower,
  TowerStats? selectedTowerStats,
  TowerStats? selectedTowerUpgradeStats,
  int? selectedTowerLevelUpCost,
  TowerStats? selectedTowerLevelStats,
  String? feedback,
  FeedbackTone feedbackTone = FeedbackTone.neutral,
  bool isPaused = false,
  double speedMultiplier = 1,
  bool autoStartEnabled = false,
  double? autoStartCountdownRemaining,
  RunModuleOffer? pendingRunModuleOffer,
  List<RunModuleId> acquiredRunModules = const [],
  Map<RunModuleId, int> pendingRunModuleBeneficiaries = const {},
  List<PlacedTower> placedTowers = const [],
  bool selectedCellBuildable = true,
}) {
  return GameSnapshot(
    phase: phase,
    gold: gold,
    baseHealth: baseHealth,
    startingBaseHealth: startingBaseHealth,
    waveNumber: waveNumber,
    missionWaveTotal: missionWaveTotal,
    wavesCleared: wavesCleared,
    waveHostilesTotal: waveHostilesTotal,
    waveHostilesRemaining: waveHostilesRemaining,
    waveClearBonus: waveClearBonus,
    stageId: stageId,
    unlockedTowerTypes: unlockedTowerTypes,
    squad: squad,
    squadLevels: squadLevels,
    stageModifiers: stageModifiers,
    nextWavePreview: nextWavePreview,
    selectedCell: selectedCell,
    selectedTower: selectedTower,
    selectedTowerStats: selectedTowerStats,
    selectedTowerUpgradeStats: selectedTowerUpgradeStats,
    selectedTowerLevelUpCost: selectedTowerLevelUpCost,
    selectedTowerLevelStats: selectedTowerLevelStats,
    feedback: feedback,
    feedbackTone: feedbackTone,
    isPaused: isPaused,
    speedMultiplier: speedMultiplier,
    autoStartEnabled: autoStartEnabled,
    autoStartCountdownRemaining: autoStartCountdownRemaining,
    pendingRunModuleOffer: pendingRunModuleOffer,
    acquiredRunModules: acquiredRunModules,
    pendingRunModuleBeneficiaries: pendingRunModuleBeneficiaries,
    placedTowers: placedTowers,
    selectedCellBuildable: selectedCellBuildable,
  );
}

WavePreview commandDeckPreview({
  int waveNumber = 1,
  int? missionWaveTotal = 8,
  double enemyHealthMultiplier = 1,
  List<WavePreviewGroup>? groups,
  Set<EnemyTrait> traits = const {},
  int clearBonus = 30,
  List<TowerType> recommendedTowerTypes = const [TowerType.laser],
}) {
  return WavePreview(
    waveNumber: waveNumber,
    missionWaveTotal: missionWaveTotal,
    enemyHealthMultiplier: enemyHealthMultiplier,
    groups:
        groups ??
        [
          WavePreviewGroup(
            enemyCount: 8,
            archetype: EnemyArchetype.basicDrone,
            traits: const {},
          ),
        ],
    traits: traits,
    clearBonus: clearBonus,
    recommendedTowerTypes: recommendedTowerTypes,
  );
}
