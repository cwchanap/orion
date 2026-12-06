import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/models/game_models.dart';

void main() {
  // Salvage Rift = bonusGold side stage; Void Bastion = bonusHealth side stage.
  final salvageRift = OrionCampaign.stageById('salvage-rift');
  final voidBastion = OrionCampaign.stageById('void-bastion');
  // Outpost Alpha = main stage, no reward.
  final outpostAlpha = OrionCampaign.stageById(OrionCampaign.stageOneId);

  test('main stage with no reward returns null', () {
    expect(outpostAlpha.rewardLabel(englishL10n, isCleared: false), isNull);
    expect(outpostAlpha.rewardLabel(englishL10n, isCleared: true), isNull);
  });

  test('uncleared side stage shows the "Reward:" prefix', () {
    expect(
      salvageRift.rewardLabel(englishL10n, isCleared: false),
      'Reward: +${GameBalance.salvageRiftGoldBonus} Gold',
    );
    expect(
      voidBastion.rewardLabel(englishL10n, isCleared: false),
      'Reward: +${GameBalance.voidBastionHealthBonus} HP',
    );
  });

  test('cleared side stage drops the prefix', () {
    expect(
      salvageRift.rewardLabel(englishL10n, isCleared: true),
      '+${GameBalance.salvageRiftGoldBonus} Gold',
    );
  });

  // Stage text is keyed by a String id, so the compiler cannot prove each
  // campaign stage has copy: walk the whole catalog instead. A stage without
  // an entry falls back to its own id (name, map label) or an empty
  // description, all of which fail here.
  group('every campaign stage has English copy', () {
    for (final stage in OrionCampaign.stages) {
      test(stage.id, () {
        expect(stage.name(englishL10n), isNot(anyOf(isEmpty, stage.id)));
        expect(stage.mapLabel(englishL10n), isNot(anyOf(isEmpty, stage.id)));
        expect(stage.description(englishL10n), isNotEmpty);
      });
    }
  });

  test('pins the shipped stage names', () {
    expect(
      [for (final stage in OrionCampaign.stages) stage.name(englishL10n)],
      [
        'Ember Road',
        'Frozen Rail Yard',
        'Sunken Depot',
        'Dead Foundry',
        'Aurora Gate',
        'White Bastion',
        'The Cold Heart',
      ],
    );
  });

  test('a stage outside the campaign reads as its own id', () {
    final fixture = StageDefinition(
      id: 'test-fixture',
      pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
      waves: const [],
      mapColumn: 0,
      mapRow: 0,
    );
    expect(fixture.name(englishL10n), 'test-fixture');
    expect(fixture.mapLabel(englishL10n), 'test-fixture');
    expect(fixture.description(englishL10n), isEmpty);
  });

  test('medal labels', () {
    expect(
      [for (final medal in StageMedal.values) medal.label(englishL10n)],
      ['Clear', 'Silver', 'Gold'],
    );
  });
}
