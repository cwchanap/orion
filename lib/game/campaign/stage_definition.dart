import 'package:orion/game/models/game_models.dart';

enum CampaignReward { bonusGold, bonusHealth, challengeBadge }

class StageDefinition {
  StageDefinition({
    required this.id,
    required List<GridPosition> pathCells,
    required List<WaveDefinition> waves,
    List<String> unlockDependencies = const [],
    this.isMainPath = true,
    this.mainPathOrder,
    this.reward,
    this.blueprint,
    this.firstClearScrip = 0,
    this.replayScrip = 0,
    this.mapPosition,
    List<StageModifier> modifiers = const [],
  }) : pathCells = List.unmodifiable(pathCells),
       waves = List.unmodifiable(waves),
       unlockDependencies = List.unmodifiable(unlockDependencies),
       modifiers = List.unmodifiable(modifiers);

  /// Stable key. The stage's name, map label and description are text keyed
  /// by this id: see `l10n/stage_text.dart`.
  final String id;
  final List<GridPosition> pathCells;
  final List<WaveDefinition> waves;
  final List<String> unlockDependencies;
  final bool isMainPath;
  final int? mainPathOrder;
  final CampaignReward? reward;

  /// Boss blueprint module recovered from this stage's first committed clear;
  /// null for lightweight test stages with no blueprint reward.
  final RunModuleId? blueprint;

  /// One-time Scrip bonus paid on this stage's first successful mission
  /// clear (HPA-923); zero for lightweight test fixtures outside campaign
  /// validation.
  final int firstClearScrip;

  /// Medal-scaled Scrip base paid on every successful mission clear,
  /// including the first; zero for lightweight test fixtures outside
  /// campaign validation.
  final int replayScrip;

  /// The stage's centre on the route map, as fractions of the plot (0–1,
  /// y growing downward). Optional so fixtures that never show the map can
  /// omit it; campaign validation and the map layout both require it.
  final ({double x, double y})? mapPosition;
  final List<StageModifier> modifiers;

  /// The number shown beside this stage as "ROUTE nn" on the map and in its
  /// briefing, so the two always agree. It is the [mainPathOrder], which
  /// optional side routes do not have: they return 0, and callers show no
  /// number rather than one that collides with a main route.
  int get routeNumber => mainPathOrder ?? 0;
}
