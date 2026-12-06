import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_modifier_text.dart';
import 'package:orion/game/models/game_models.dart';

void main() {
  test('every modifier has non-empty metadata', () {
    for (final modifier in StageModifier.values) {
      expect(modifier.title(englishL10n), isNotEmpty);
      expect(modifier.description(englishL10n), isNotEmpty);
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
      expect(modifier.title(englishL10n), title, reason: modifier.name);
    }
    // Every modifier is covered by the pinned table.
    expect(titles.keys.toSet(), StageModifier.values.toSet());
  });

  test('numeric copy matches GameBalance tuning', () {
    expect(
      StageModifier.shieldRecharge.description(englishL10n),
      'Ice-shelled enemies recharge 10% max shields per second after '
      '3 seconds without damage.',
    );
    expect(
      StageModifier.amplifiedGravityWells.description(englishL10n),
      'Gravity Field fields gain 20% radius and 25% duration.',
    );
  });

  test('defines the standard-conditions fallback', () {
    expect(englishL10n.stageModifierStandardTitle, 'Standard Conditions');
    expect(
      englishL10n.stageModifierStandardDescription,
      'No environmental modifiers',
    );
  });
}
