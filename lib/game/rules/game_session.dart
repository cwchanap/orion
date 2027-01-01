// The private offer picker is injected through the public factory's named
// argument to keep the private constructor inaccessible to callers.
// ignore_for_file: prefer_initializing_formals

import '../campaign/campaign_progress.dart';
import '../campaign/orion_campaign.dart';
import '../campaign/stage_definition.dart';
import '../models/game_models.dart';
import 'board_layout.dart';
import 'endless_rules.dart';
import 'module_offer_picker.dart';
import 'run_module_rules.dart';
import 'run_module_unlocks.dart';
import 'stage_modifier_rules.dart';
import 'tower_stats_resolver.dart';

class GameSession {
  factory GameSession.initial({
    StageDefinition? stage,
    RunMode mode = RunMode.mission,
    CampaignModifiers campaignModifiers = CampaignModifiers.empty,
    int? gold,
    int? baseHealth,
    Iterable<RunModuleId>? availableRunModules,
    ModuleOfferPicker? offerPicker,
    Map<Character, int>? squad,
  }) {
    final resolvedStage = stage ?? OrionCampaign.stageOne;
    final resolvedGold = gold ?? campaignModifiers.adjustedStartingGold;
    final campaignAdjustedBaseHealth =
        baseHealth ?? campaignModifiers.adjustedStartingBaseHealth;
    final resolvedBaseHealth = StageModifierRules.effectiveStartingBaseHealth(
      campaignAdjustedBaseHealth: campaignAdjustedBaseHealth,
      stageModifiers: resolvedStage.modifiers,
    );
    return GameSession._(
      stage: resolvedStage,
      mode: mode,
      campaignModifiers: campaignModifiers,
      startingGold: resolvedGold,
      startingBaseHealth: resolvedBaseHealth,
      availableRunModules: availableRunModules ?? RunModuleUnlocks.baseModules,
      offerPicker: offerPicker ?? RandomModuleOfferPicker(),
      squad: squad ?? GameBalance.starterOwnedLevels,
    );
  }

  GameSession._({
    required this.stage,
    required this.mode,
    required CampaignModifiers campaignModifiers,
    required int startingGold,
    required int startingBaseHealth,
    required Iterable<RunModuleId> availableRunModules,
    required ModuleOfferPicker offerPicker,
    required Map<Character, int> squad,
  }) : _campaignModifiers = campaignModifiers,
       _startingGold = startingGold,
       _startingBaseHealth = startingBaseHealth,
       _availableRunModules = Set<RunModuleId>.unmodifiable(
         availableRunModules,
       ),
       _gold = startingGold,
       _baseHealth = startingBaseHealth,
       _squad = Map<Character, int>.of(squad),
       _offerPicker = offerPicker {
    if (stage.waves.isEmpty) {
      throw ArgumentError.value(
        stage.id,
        'stage',
        'Stage must define at least one wave',
      );
    }
    if (squad.length > GameBalance.squadMaxSize) {
      throw ArgumentError.value(
        squad.length,
        'squad',
        'Squad cannot exceed ${GameBalance.squadMaxSize} members',
      );
    }
  }

  final StageDefinition stage;
  final RunMode mode;
  final ModuleOfferPicker _offerPicker;

  /// Selected squad members mapped to their persistent profile level,
  /// insertion-ordered as the squad roster (HPA-922).
  final Map<Character, int> _squad;
  final Map<GridPosition, PlacedTower> _towersByPosition = {};
  final List<RunModuleId> _acquiredRunModules = [];
  int _startingGold;
  int _startingBaseHealth;
  CampaignModifiers _campaignModifiers;
  Set<RunModuleId> _availableRunModules;
  int _nextTowerId = 1;
  int _gold;
  int _baseHealth;
  int _waveIndex = 0;
  RunModuleOffer? _pendingRunModuleOffer;
  int _nextModuleOfferId = 1;
  GamePhase _phase = GamePhase.build;

  int get startingGold => _startingGold;
  int get startingBaseHealth => _startingBaseHealth;
  CampaignModifiers get campaignModifiers => _campaignModifiers;
  Set<RunModuleId> get availableRunModules =>
      Set<RunModuleId>.unmodifiable(_availableRunModules);
  int get gold => _gold;
  int get baseHealth => _baseHealth;
  int get waveIndex => _waveIndex;
  int get clearedWaveCount => _waveIndex;
  GamePhase get phase => _phase;
  List<PlacedTower> get towers => List.unmodifiable(_towersByPosition.values);
  RunModuleOffer? get pendingRunModuleOffer => _pendingRunModuleOffer;
  List<RunModuleId> get acquiredRunModules =>
      List.unmodifiable(_acquiredRunModules);

  /// The ordered squad roster launched with this battle — one entry per
  /// member, in selection order.
  List<Character> get squad => List.unmodifiable(_squad.keys);

  /// The persistent level a squad member carries into this battle, or null
  /// when the character is not in the squad.
  int? squadLevel(Character character) => _squad[character];

  /// Internal projection consumed by the scanner and module draft: the
  /// squad's combat styles deduplicated in squad order. Deployment legality
  /// itself is character-based — [validatePlacement] checks squad membership,
  /// never this list.
  List<TowerType> get unlockedTowerTypes {
    final styles = <TowerType>{};
    for (final character in _squad.keys) {
      styles.add(character.style);
    }
    return List.unmodifiable(styles);
  }

  WaveDefinition? get activeWave {
    if (mode == RunMode.endless) {
      return EndlessRules.waveAt(stage.waves, _waveIndex);
    }
    if (_waveIndex >= stage.waves.length) {
      return null;
    }
    return stage.waves[_waveIndex];
  }

  double get enemyHealthMultiplier => mode == RunMode.endless
      ? EndlessRules.healthMultiplier(_waveIndex, stage.waves.length)
      : stage.healthMultiplierForWave(_waveIndex);

  /// Whether [character] is currently deployed on the field.
  bool isCharacterDeployed(Character character) =>
      _towersByPosition.values.any((tower) => tower.character == character);

  bool get _canMutateBuild =>
      _phase == GamePhase.build && _pendingRunModuleOffer == null;

  GameSnapshot snapshot({
    GridPosition? selectedCell,
    PlacedTower? selectedTower,
    String? feedback,
    FeedbackTone feedbackTone = FeedbackTone.neutral,
    bool isPaused = false,
    bool bossActive = false,
    double speedMultiplier = 1,
    bool autoStartEnabled = false,
    double? autoStartCountdownRemaining,
    int waveEnemiesResolved = 0,
    int waveEnemiesSummoned = 0,
  }) {
    final waveNumber = mode == RunMode.endless
        ? _waveIndex + 1
        : (_waveIndex + 1).clamp(1, stage.waves.length).toInt();
    final missionWaveTotal = mode == RunMode.endless
        ? null
        : stage.waves.length;
    final unlockedTypes = unlockedTowerTypes;
    final wave = activeWave;
    final waveRunning = _phase == GamePhase.wave && wave != null;
    final nextWavePreview = _phase == GamePhase.build && wave != null
        ? GameBalance.wavePreview(
            wave: wave,
            waveNumber: waveNumber,
            missionWaveTotal: missionWaveTotal,
            unlockedTowerTypes: unlockedTypes,
            effectiveClearBonus: _effectiveClearBonus(wave.clearBonus),
            enemyHealthMultiplier: enemyHealthMultiplier,
          )
        : null;

    return GameSnapshot(
      phase: _phase,
      gold: _gold,
      baseHealth: _baseHealth,
      startingBaseHealth: startingBaseHealth,
      waveNumber: waveNumber,
      missionWaveTotal: missionWaveTotal,
      wavesCleared: clearedWaveCount,
      waveHostilesTotal: waveRunning
          ? wave.enemyCount + waveEnemiesSummoned
          : null,
      waveHostilesRemaining: waveRunning
          ? wave.enemyCount + waveEnemiesSummoned - waveEnemiesResolved
          : null,
      waveClearBonus: waveRunning
          ? _effectiveClearBonus(wave.clearBonus)
          : null,
      stageId: stage.id,
      unlockedTowerTypes: unlockedTypes,
      squad: squad,
      squadLevels: _squad,
      stageModifiers: stage.modifiers,
      nextWavePreview: nextWavePreview,
      selectedCell: selectedCell,
      selectedTower: selectedTower,
      selectedCellBuildable:
          selectedCell != null &&
          BoardLayout.isBuildableCell(selectedCell, pathCells: stage.pathCells),
      feedback: feedback,
      feedbackTone: feedbackTone,
      isPaused: isPaused,
      bossActive: bossActive,
      speedMultiplier: speedMultiplier,
      autoStartEnabled: autoStartEnabled,
      autoStartCountdownRemaining: autoStartCountdownRemaining,
      pendingRunModuleOffer: _pendingRunModuleOffer,
      acquiredRunModules: _acquiredRunModules,
      placedTowers: towers,
      selectedTowerStats: selectedTower == null
          ? null
          : resolveTowerStats(selectedTower),
      selectedTowerUpgradeStats:
          selectedTower != null && selectedTower.canUpgrade
          ? resolveTowerStats(selectedTower.upgraded())
          : null,
      selectedTowerLevelUpCost:
          selectedTower != null && selectedTower.canLevelUp
          ? GameBalance.battleLevelUpCost(selectedTower.characterLevel)
          : null,
      selectedTowerLevelStats: selectedTower != null && selectedTower.canLevelUp
          ? resolveTowerStats(
              selectedTower.copyWith(
                characterLevel: selectedTower.characterLevel + 1,
              ),
            )
          : null,
      pendingRunModuleBeneficiaries: {
        for (final id in _pendingRunModuleOffer?.moduleIds ?? const [])
          id: RunModuleRules.beneficiaryCount(
            runModuleDefinition(id),
            _towersByPosition.values,
          ),
      },
    );
  }

  TowerStats resolveTowerStats(PlacedTower tower) {
    return TowerStatsResolver.resolve(
      tower,
      stageModifiers: stage.modifiers,
      runModules: _acquiredRunModules,
    );
  }

  /// The sole placement-validity authority (HPA-922): phase, draft lock,
  /// bounds, path and occupancy first, then squad membership, the
  /// one-deployment-per-character rule, and finally gold.
  PlacementResult validatePlacement(
    GridPosition position,
    Character character,
  ) {
    if (_phase != GamePhase.build) {
      return const PlacementResult.denied(PlacementFailure.invalidPhase);
    }
    if (_pendingRunModuleOffer != null) {
      return const PlacementResult.denied(PlacementFailure.pendingModuleDraft);
    }
    if (!BoardLayout.isInBounds(position)) {
      return const PlacementResult.denied(PlacementFailure.offBoard);
    }
    if (BoardLayout.isPathCell(position, pathCells: stage.pathCells)) {
      return const PlacementResult.denied(PlacementFailure.pathBlocked);
    }
    if (_towersByPosition.containsKey(position)) {
      return const PlacementResult.denied(PlacementFailure.occupied);
    }
    if (!_squad.containsKey(character)) {
      return const PlacementResult.denied(PlacementFailure.notInSquad);
    }
    if (isCharacterDeployed(character)) {
      return const PlacementResult.denied(PlacementFailure.alreadyDeployed);
    }
    final cost = GameBalance.towerStats(character.style, level: 1).cost;
    if (_gold < cost) {
      return const PlacementResult.denied(PlacementFailure.insufficientGold);
    }
    return const PlacementResult.allowed();
  }

  PlacementResult placeTower(GridPosition position, Character character) {
    final result = validatePlacement(position, character);
    if (!result.isAllowed) {
      return result;
    }

    final stats = GameBalance.towerStats(character.style, level: 1);
    _gold -= stats.cost;
    _towersByPosition[position] = PlacedTower(
      id: _nextTowerId,
      character: character,
      characterLevel: _squad[character]!,
      position: position,
    );
    _nextTowerId += 1;
    return result;
  }

  /// The single three-tier progression action (HPA-922): tier 1→2 charges
  /// [TowerStats.upgradeCost], tier 2→3 charges
  /// [TowerStats.specializationCost] and applies the character's fixed
  /// signature automatically. Price, gate and mutation all read the shared
  /// [TowerStats.nextUpgradeCost] transition.
  bool upgradeTower(int towerId) {
    if (!_canMutateBuild) {
      return false;
    }

    final entry = _findTowerEntry(towerId);
    if (entry == null) {
      return false;
    }

    final tower = entry.value;
    if (!tower.canUpgrade) {
      return false;
    }

    final stats = GameBalance.towerStats(tower.type, level: tower.level);
    final cost = stats.nextUpgradeCost!;
    if (_gold < cost) {
      return false;
    }

    _gold -= cost;
    _towersByPosition[entry.key] = tower.upgraded();
    return true;
  }

  int? sellTower(int towerId) {
    if (!_canMutateBuild) {
      return null;
    }
    final entry = _findTowerEntry(towerId);
    if (entry == null) {
      return null;
    }
    final refund = GameBalance.refundValue(entry.value);
    _towersByPosition.remove(entry.key);
    _gold += refund;
    return refund;
  }

  bool setTargetingMode(int towerId, TowerTargetingMode mode) {
    if (!_canMutateBuild) {
      return false;
    }

    final entry = _findTowerEntry(towerId);
    if (entry == null) {
      return false;
    }

    _towersByPosition[entry.key] = entry.value.copyWith(targetingMode: mode);
    return true;
  }

  /// Spends battle gold to raise a deployed member's persistent profile
  /// level by exactly one. Validates the displayed [expectedLevel] against
  /// the live tower so a stale button cannot buy another member or silently
  /// charge a higher price. Returns the updated tower, or null when denied
  /// (leaving gold, squad, towers and snapshot unchanged).
  PlacedTower? buyMemberLevel(int towerId, int expectedLevel) {
    if (!_canMutateBuild) {
      return null;
    }
    final entry = _findTowerEntry(towerId);
    if (entry == null) {
      return null;
    }
    final tower = entry.value;
    if (tower.characterLevel != expectedLevel || !tower.canLevelUp) {
      return null;
    }
    final cost = GameBalance.battleLevelUpCost(tower.characterLevel);
    if (cost == null || _gold < cost) {
      return null;
    }
    _gold -= cost;
    final leveled = tower.copyWith(characterLevel: tower.characterLevel + 1);
    _towersByPosition[entry.key] = leveled;
    _squad[tower.character] = leveled.characterLevel;
    return leveled;
  }

  bool startWave() {
    final scriptExhausted =
        mode == RunMode.mission && _waveIndex >= stage.waves.length;
    if (!_canMutateBuild || scriptExhausted) {
      return false;
    }
    _phase = GamePhase.wave;
    return true;
  }

  void finishActiveWave() {
    if (_phase != GamePhase.wave) {
      return;
    }

    final completedWave = activeWave;
    final clearBonus = _effectiveClearBonus(completedWave?.clearBonus ?? 0);
    _waveIndex += 1;
    _gold += clearBonus;
    if (mode == RunMode.mission && _waveIndex >= stage.waves.length) {
      _phase = GamePhase.won;
      return;
    }

    _phase = GamePhase.build;
    _openModuleDraftIfDue();
  }

  bool selectRunModule({required int offerId, required RunModuleId moduleId}) {
    final offer = _pendingRunModuleOffer;
    if (offer == null ||
        offer.offerId != offerId ||
        !offer.moduleIds.contains(moduleId) ||
        _acquiredRunModules.contains(moduleId)) {
      return false;
    }

    _acquiredRunModules.add(moduleId);
    _gold += runModuleDefinition(moduleId).immediateGold;
    _pendingRunModuleOffer = null;
    return true;
  }

  void rewardKill(int goldReward) {
    if (_phase != GamePhase.wave || goldReward <= 0) {
      return;
    }
    _gold += goldReward;
  }

  void damageBase(int amount) {
    if (_phase != GamePhase.wave || amount <= 0) {
      return;
    }
    _baseHealth = (_baseHealth - amount).clamp(0, startingBaseHealth).toInt();
    if (_baseHealth == 0) {
      _phase = GamePhase.lost;
    }
  }

  PlacedTower? towerAt(GridPosition position) => _towersByPosition[position];

  void restart({
    CampaignModifiers? campaignModifiers,
    Iterable<RunModuleId>? availableRunModules,
  }) {
    if (campaignModifiers != null) {
      _campaignModifiers = campaignModifiers;
      _startingGold = campaignModifiers.adjustedStartingGold;
      _startingBaseHealth = StageModifierRules.effectiveStartingBaseHealth(
        campaignAdjustedBaseHealth:
            campaignModifiers.adjustedStartingBaseHealth,
        stageModifiers: stage.modifiers,
      );
    }

    if (availableRunModules != null) {
      _availableRunModules = Set<RunModuleId>.unmodifiable(availableRunModules);
    }

    _towersByPosition.clear();
    _nextTowerId = 1;
    _gold = _startingGold;
    _baseHealth = _startingBaseHealth;
    _waveIndex = 0;
    _phase = GamePhase.build;
    _acquiredRunModules.clear();
    _pendingRunModuleOffer = null;
  }

  int _effectiveClearBonus(int baseClearBonus) {
    if (mode == RunMode.mission && _waveIndex >= stage.waves.length - 1) {
      return 0;
    }
    return StageModifierRules.effectiveClearBonus(
      baseClearBonus: baseClearBonus,
      stageModifiers: stage.modifiers,
    );
  }

  MapEntry<GridPosition, PlacedTower>? _findTowerEntry(int towerId) {
    for (final entry in _towersByPosition.entries) {
      if (entry.value.id == towerId) {
        return entry;
      }
    }
    return null;
  }

  List<RunModuleId> _moduleCandidates() {
    final acquired = _acquiredRunModules.toSet();
    final placedTypes = _towersByPosition.values
        .map((tower) => tower.type)
        .toSet();
    final unlockedTypes = unlockedTowerTypes.toSet();
    final remaining = runModuleCatalog
        .where(
          (definition) =>
              _availableRunModules.contains(definition.id) &&
              !acquired.contains(definition.id),
        )
        .toList(growable: false);
    final candidates = <RunModuleId>[];

    void addMatching(bool Function(RunModuleDefinition definition) matches) {
      for (final definition in remaining) {
        if (matches(definition) && !candidates.contains(definition.id)) {
          candidates.add(definition.id);
        }
      }
    }

    addMatching((definition) {
      final tower = definition.tower;
      return tower == null || placedTypes.contains(tower);
    });

    if (candidates.length < 3) {
      addMatching((definition) {
        final tower = definition.tower;
        return tower != null && unlockedTypes.contains(tower);
      });
    }

    if (candidates.length < 3) {
      addMatching((_) => true);
    }

    return candidates;
  }

  void _openModuleDraftIfDue() {
    if (_pendingRunModuleOffer != null ||
        !GameBalance.moduleDraftWaves.contains(_waveIndex)) {
      return;
    }

    final candidates = _moduleCandidates();
    if (candidates.length < 3) {
      return;
    }

    _pendingRunModuleOffer = RunModuleOffer(
      offerId: _nextModuleOfferId++,
      draftNumber: GameBalance.moduleDraftWaves.indexOf(_waveIndex) + 1,
      draftTotal: GameBalance.moduleDraftWaves.length,
      moduleIds: _offerPicker.pick(candidates, count: 3),
    );
  }
}
