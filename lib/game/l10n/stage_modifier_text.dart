import '../models/game_models.dart';
import '../util/format.dart';
import 'l10n.dart';

/// The title and description of each of a stage's [modifiers], or the single
/// Standard Conditions row when it has none.
List<({String title, String description})> modifierRows(
  AppLocalizations l10n,
  Iterable<StageModifier> modifiers,
) => modifiers.isEmpty
    ? [
        (
          title: l10n.stageModifierStandardTitle,
          description: l10n.stageModifierStandardDescription,
        ),
      ]
    : [
        for (final modifier in modifiers)
          (
            title: modifier.title(l10n),
            description: modifier.description(l10n),
          ),
      ];

extension StageModifierText on StageModifier {
  String title(AppLocalizations l10n) => switch (this) {
    StageModifier.shieldRecharge => l10n.stageModifierShieldRechargeTitle,
    StageModifier.swarmBounty => l10n.stageModifierSwarmBountyTitle,
    StageModifier.reinforcedArmor => l10n.stageModifierReinforcedArmorTitle,
    StageModifier.regenPressurePulses =>
      l10n.stageModifierRegenPressurePulsesTitle,
    StageModifier.reducedStartingHealth =>
      l10n.stageModifierReducedStartingHealthTitle,
    StageModifier.enhancedClearBonus =>
      l10n.stageModifierEnhancedClearBonusTitle,
    StageModifier.enemySpeedSurge => l10n.stageModifierEnemySpeedSurgeTitle,
    StageModifier.amplifiedGravityWells =>
      l10n.stageModifierAmplifiedGravityWellsTitle,
  };

  /// What the modifier does, with its numbers read from [GameBalance].
  String description(AppLocalizations l10n) => switch (this) {
    StageModifier.shieldRecharge => l10n.stageModifierShieldRechargeDescription(
      percent(GameBalance.shieldRechargeRatePerSecond),
      number(GameBalance.shieldRechargeDelay),
    ),
    StageModifier.swarmBounty => l10n.stageModifierSwarmBountyDescription(
      percent(GameBalance.swarmBountyMultiplier - 1),
    ),
    StageModifier.reinforcedArmor =>
      l10n.stageModifierReinforcedArmorDescription(
        (GameBalance.reinforcedArmorBonus * 100).round(),
      ),
    StageModifier.regenPressurePulses =>
      l10n.stageModifierRegenPressurePulsesDescription(
        GameBalance.regenPulseBurstSize,
      ),
    StageModifier.reducedStartingHealth =>
      l10n.stageModifierReducedStartingHealthDescription(
        GameBalance.reducedStartingHealthPenalty,
      ),
    StageModifier.enhancedClearBonus =>
      l10n.stageModifierEnhancedClearBonusDescription(
        percent(GameBalance.enhancedClearBonusMultiplier - 1),
      ),
    StageModifier.enemySpeedSurge =>
      l10n.stageModifierEnemySpeedSurgeDescription(
        percent(GameBalance.enemySpeedSurgeMultiplier - 1),
      ),
    StageModifier.amplifiedGravityWells =>
      l10n.stageModifierAmplifiedGravityWellsDescription(
        percent(GameBalance.amplifiedGravityWellRadiusMultiplier - 1),
        percent(GameBalance.amplifiedGravityWellDurationMultiplier - 1),
      ),
  };
}
