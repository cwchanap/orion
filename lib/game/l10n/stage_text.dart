import '../campaign/campaign_progress.dart';
import '../campaign/stage_definition.dart';
import '../models/game_models.dart';
import 'l10n.dart';

/// Stage copy is keyed by [StageDefinition.id], a String, so the compiler
/// cannot prove every campaign stage has text: `stage_text_test.dart` walks
/// `OrionCampaign.stages` and fails on any id that falls through. Ids outside
/// the shipped campaign (lightweight test fixtures) read as their own id.
extension StageDefinitionText on StageDefinition {
  String name(AppLocalizations l10n) => _stageName(l10n, id);

  /// Short caption used on the map.
  String mapLabel(AppLocalizations l10n) => switch (id) {
    'outpost-alpha' => l10n.stageEmberRoadMapLabel,
    'nebula-relay' => l10n.stageFrozenRailYardMapLabel,
    'salvage-rift' => l10n.stageSunkenDepotMapLabel,
    'asteroid-foundry' => l10n.stageDeadFoundryMapLabel,
    'aurora-gate' => l10n.stageAuroraGateMapLabel,
    'void-bastion' => l10n.stageWhiteBastionMapLabel,
    'singularity-core' => l10n.stageColdHeartMapLabel,
    _ => id,
  };

  String description(AppLocalizations l10n) => switch (id) {
    'outpost-alpha' => l10n.stageEmberRoadDescription,
    'nebula-relay' => l10n.stageFrozenRailYardDescription,
    'salvage-rift' => l10n.stageSunkenDepotDescription,
    'asteroid-foundry' => l10n.stageDeadFoundryDescription,
    'aurora-gate' => l10n.stageAuroraGateDescription,
    'void-bastion' => l10n.stageWhiteBastionDescription,
    'singularity-core' => l10n.stageColdHeartDescription,
    _ => '',
  };

  /// Player-facing reward label shared by the map and the Codex: "+30 Gold"
  /// once cleared, "Reward: +30 Gold" before; null when the stage has none.
  String? rewardLabel(AppLocalizations l10n, {required bool isCleared}) {
    final amount = switch (reward) {
      CampaignReward.bonusGold => l10n.stageRewardBonusGold(
        GameBalance.salvageRiftGoldBonus,
      ),
      CampaignReward.bonusHealth => l10n.stageRewardBonusHealth(
        GameBalance.voidBastionHealthBonus,
      ),
      CampaignReward.challengeBadge || null => null,
    };
    if (amount == null) return null;
    return isCleared ? amount : l10n.stageRewardPending(amount);
  }
}

extension GameSnapshotStageText on GameSnapshot {
  /// Name of the stage this snapshot belongs to.
  String stageName(AppLocalizations l10n) => _stageName(l10n, stageId);
}

String _stageName(AppLocalizations l10n, String stageId) => switch (stageId) {
  'outpost-alpha' => l10n.stageEmberRoadName,
  'nebula-relay' => l10n.stageFrozenRailYardName,
  'salvage-rift' => l10n.stageSunkenDepotName,
  'asteroid-foundry' => l10n.stageDeadFoundryName,
  'aurora-gate' => l10n.stageAuroraGateName,
  'void-bastion' => l10n.stageWhiteBastionName,
  'singularity-core' => l10n.stageColdHeartName,
  _ => stageId,
};

extension StageMedalText on StageMedal {
  String label(AppLocalizations l10n) => switch (this) {
    StageMedal.clear => l10n.medalClear,
    StageMedal.silver => l10n.medalSilver,
    StageMedal.gold => l10n.medalGold,
  };
}
