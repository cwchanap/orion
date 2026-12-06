import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/codex/codex_data.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/codex_text.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/module_text.dart';
import 'package:orion/game/l10n/stage_modifier_text.dart';
import 'package:orion/game/l10n/tip_text.dart';
import 'package:orion/game/l10n/tower_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/onboarding/contextual_tips.dart';

/// Every enum-keyed mapping is an exhaustive `switch`, so the compiler proves
/// each value has a key. This sweep proves the keys resolve to real English:
/// no empty strings and no unfilled `{placeholder}` leaking through.
void main() {
  void expectCopy(String text, String reason) {
    expect(text.trim(), isNotEmpty, reason: reason);
    expect(text, isNot(contains('{')), reason: '$reason has a raw placeholder');
    expect(text, isNot(contains('}')), reason: '$reason has a raw placeholder');
  }

  test('towers, specializations and targeting modes have copy', () {
    for (final type in TowerType.values) {
      expectCopy(type.label(englishL10n), 'TowerType.${type.name}');
    }
    for (final spec in TowerSpecialization.values) {
      expectCopy(spec.label(englishL10n), 'specialization ${spec.name}');
      expectCopy(spec.role(englishL10n), 'specialization ${spec.name} role');
    }
    for (final mode in TowerTargetingMode.values) {
      expectCopy(mode.label(englishL10n), 'targeting ${mode.name}');
    }
  });

  test('every character has names, role, bio and signature name', () {
    for (final c in Character.values) {
      expectCopy(c.fullName(englishL10n), '${c.name} fullName');
      expectCopy(c.displayName(englishL10n), '${c.name} displayName');
      expectCopy(c.role(englishL10n), '${c.name} role');
      expectCopy(c.bio(englishL10n), '${c.name} bio');
      expectCopy(c.signatureName(englishL10n), '${c.name} signature');
    }
  });

  test('enemies, traits and bosses have copy', () {
    for (final trait in EnemyTrait.values) {
      expectCopy(trait.label(englishL10n), 'trait ${trait.name}');
      expectCopy(trait.effect(englishL10n), 'trait ${trait.name} effect');
    }
    for (final archetype in EnemyArchetype.values) {
      expectCopy(archetype.label(englishL10n), 'archetype ${archetype.name}');
    }
    for (final boss in GameBalance.bosses) {
      expectCopy(boss.name(englishL10n), 'boss ${boss.sprite.name}');
    }
    expect(
      {for (final boss in GameBalance.bosses) boss.name(englishL10n)},
      hasLength(GameBalance.bosses.length),
      reason: 'boss names must be distinct',
    );
  });

  test('every run module has a title, affinity and effect', () {
    for (final module in runModuleCatalog) {
      expectCopy(module.title(englishL10n), '${module.id.name} title');
      expectCopy(module.affinityLabel(englishL10n), '${module.id.name} tag');
      expectCopy(module.effectText(englishL10n), '${module.id.name} effect');
    }
  });

  test('stage modifiers and contextual tips have copy', () {
    for (final modifier in StageModifier.values) {
      expectCopy(modifier.title(englishL10n), '${modifier.name} title');
      expectCopy(
        modifier.description(englishL10n),
        '${modifier.name} description',
      );
    }
    for (final tip in ContextualTip.values) {
      expectCopy(tip.copy(englishL10n), 'tip ${tip.name}');
    }
  });

  test('every Codex entry has copy and searchable text', () {
    for (final entry in CodexData.characters) {
      expectCopy(entry.label(englishL10n), 'codex ${entry.character.name}');
      expect(entry.searchTerms(englishL10n), everyElement(isNotEmpty));
    }
    for (final entry in CodexData.enemies) {
      final name = 'codex ${entry.archetype.name}';
      expectCopy(entry.label(englishL10n), name);
      expectCopy(entry.roleDescription(englishL10n), '$name role');
      expect(entry.searchTerms(englishL10n), everyElement(isNotEmpty));
    }
    for (final trait in CodexData.traits) {
      expect(trait.codexSearchTerms(englishL10n), everyElement(isNotEmpty));
    }
    for (final effect in CodexData.effects) {
      final name = 'codex effect ${effect.effect.name}';
      expectCopy(effect.title(englishL10n), name);
      expectCopy(effect.description(englishL10n), '$name description');
      expect(effect.searchTerms(englishL10n), everyElement(isNotEmpty));
    }
    for (final entry in CodexData.stagesFor(CampaignProgress())) {
      expect(entry.searchTerms(englishL10n), everyElement(isNotEmpty));
    }
  });
}
