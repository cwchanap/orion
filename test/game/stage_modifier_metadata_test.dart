import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/stage_modifier_metadata.dart';
import 'package:orion/game/models/game_models.dart';

void main() {
  test('every modifier has non-empty metadata', () {
    for (final modifier in StageModifier.values) {
      final metadata = StageModifierMetadata.forModifier(modifier);
      expect(metadata.title, isNotEmpty);
      expect(metadata.description, isNotEmpty);
    }
  });

  test('pins the exact design title for every modifier', () {
    // Each authored title pinned literally per modifier — not just
    // non-empty, and not a membership check — so renaming or swapping two
    // titles fails here.
    const titles = <StageModifier, String>{
      StageModifier.shieldRecharge: 'Refreezing Shells',
      StageModifier.swarmBounty: 'Crawler Bounty',
      StageModifier.reinforcedArmor: 'Reinforced Plating',
      StageModifier.regenPressurePulses: 'Regrowing Hordes',
      StageModifier.reducedStartingHealth: 'Fading Hearth',
      StageModifier.enhancedClearBonus: 'Supply Cache',
      StageModifier.enemySpeedSurge: 'Blizzard Rush',
      StageModifier.amplifiedGravityWells: 'Gravity Surge',
    };
    for (final MapEntry(key: modifier, value: title) in titles.entries) {
      expect(
        StageModifierMetadata.forModifier(modifier).title,
        title,
        reason: modifier.name,
      );
    }
    // Every modifier is covered by the pinned table.
    expect(titles.keys.toSet(), StageModifier.values.toSet());
  });

  test('numeric copy matches GameBalance tuning', () {
    expect(
      StageModifierMetadata.forModifier(
        StageModifier.shieldRecharge,
      ).description,
      'Ice-shelled enemies recharge 10% max shields per second after '
      '3 seconds without damage.',
    );
    expect(
      StageModifierMetadata.forModifier(
        StageModifier.amplifiedGravityWells,
      ).description,
      'Gravity Field fields gain 20% radius and 25% duration.',
    );
  });

  test('defines the standard-conditions fallback', () {
    expect(
      StageModifierMetadata.standardConditions.title,
      'Standard Conditions',
    );
    expect(
      StageModifierMetadata.standardConditions.description,
      'No environmental modifiers',
    );
  });
}
