import '../models/game_models.dart';
import '../util/format.dart';

class StageModifierMetadata {
  const StageModifierMetadata({required this.title, required this.description});

  final String title;
  final String description;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StageModifierMetadata &&
          title == other.title &&
          description == other.description;

  @override
  int get hashCode => Object.hash(title, description);

  static const standardConditions = StageModifierMetadata(
    title: 'Standard Conditions',
    description: 'No environmental modifiers',
  );

  static StageModifierMetadata forModifier(StageModifier modifier) {
    return switch (modifier) {
      StageModifier.shieldRecharge => StageModifierMetadata(
        title: 'Refreezing Shells',
        description:
            'Ice-shelled enemies recharge '
            '${percent(GameBalance.shieldRechargeRatePerSecond)} max shields '
            'per second after '
            '${number(GameBalance.shieldRechargeDelay)} seconds without damage.',
      ),
      StageModifier.swarmBounty => StageModifierMetadata(
        title: 'Crawler Bounty',
        description:
            'Crawlers grant '
            '${percent(GameBalance.swarmBountyMultiplier - 1)} more kill gold, '
            'rounded to whole gold.',
      ),
      StageModifier.reinforcedArmor => StageModifierMetadata(
        title: 'Reinforced Plating',
        description:
            'Scrap-plated enemies gain '
            '${(GameBalance.reinforcedArmorBonus * 100).round()} percentage '
            'points of armor.',
      ),
      StageModifier.regenPressurePulses => StageModifierMetadata(
        title: 'Regrowing Hordes',
        description:
            'Regrowing enemies arrive in bursts of '
            '${GameBalance.regenPulseBurstSize}.',
      ),
      StageModifier.reducedStartingHealth => StageModifierMetadata(
        title: 'Fading Hearth',
        description:
            'Begin with ${GameBalance.reducedStartingHealthPenalty} less Hearth health.',
      ),
      StageModifier.enhancedClearBonus => StageModifierMetadata(
        title: 'Supply Cache',
        description:
            'Wave clear bonuses are increased by '
            '${percent(GameBalance.enhancedClearBonusMultiplier - 1)}.',
      ),
      StageModifier.enemySpeedSurge => StageModifierMetadata(
        title: 'Blizzard Rush',
        description:
            'Enemies move '
            '${percent(GameBalance.enemySpeedSurgeMultiplier - 1)} faster.',
      ),
      StageModifier.amplifiedGravityWells => StageModifierMetadata(
        title: 'Gravity Surge',
        description:
            'Gravity Field fields gain '
            '${percent(GameBalance.amplifiedGravityWellRadiusMultiplier - 1)} '
            'radius and '
            '${percent(GameBalance.amplifiedGravityWellDurationMultiplier - 1)} '
            'duration.',
      ),
    };
  }
}
