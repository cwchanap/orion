import '../codex/codex_data.dart';
import '../models/game_models.dart';
import 'character_text.dart';
import 'enemy_text.dart';
import 'l10n.dart';
import 'stage_modifier_text.dart';
import 'stage_text.dart';
import 'tower_text.dart';

/// Codex copy. Each `searchTerms` list is the text the player can read on
/// that entry's card, in the active language, so `codexMatches` finds exactly
/// what is on screen. Dynamic data (status, wave count, reward) stays out.

extension CodexCharacterText on CodexCharacterEntry {
  String label(AppLocalizations l10n) => character.displayName(l10n);

  /// Names and role, the combat style, and the fixed signature's names and
  /// role sentence. The style and signature labels are playable-only
  /// aliases: they still appear on inspector and module surfaces, so
  /// queries like "Cryo" or "Deep Freeze" must resolve to the members that
  /// field them without ever advertising an unused combat variant.
  Iterable<String> searchTerms(AppLocalizations l10n) => [
    label(l10n),
    character.fullName(l10n),
    character.role(l10n),
    character.style.label(l10n),
    character.signatureName(l10n),
    signature.specialization.label(l10n),
    signature.specialization.role(l10n),
  ];
}

extension CodexTraitText on EnemyTrait {
  /// The glossary sentence for this trait.
  String effect(AppLocalizations l10n) => switch (this) {
    EnemyTrait.armored => l10n.codexTraitArmoredEffect,
    EnemyTrait.shielded => l10n.codexTraitShieldedEffect,
    EnemyTrait.swarm => l10n.codexTraitSwarmEffect,
    EnemyTrait.regen => l10n.codexTraitRegenEffect,
    EnemyTrait.heavy => l10n.codexTraitHeavyEffect,
  };

  Iterable<String> codexSearchTerms(AppLocalizations l10n) => [
    label(l10n),
    effect(l10n),
  ];
}

extension CodexEnemyText on CodexEnemyEntry {
  String label(AppLocalizations l10n) => archetype.label(l10n);

  String roleDescription(AppLocalizations l10n) => switch (archetype) {
    EnemyArchetype.basicDrone => l10n.codexEnemyBasicDroneRole,
    EnemyArchetype.basicEliteDrone => l10n.codexEnemyBasicEliteDroneRole,
    EnemyArchetype.armoredDrone => l10n.codexEnemyArmoredDroneRole,
    EnemyArchetype.shieldedDrone => l10n.codexEnemyShieldedDroneRole,
    EnemyArchetype.swarmDrone => l10n.codexEnemySwarmDroneRole,
    EnemyArchetype.regenDrone => l10n.codexEnemyRegenDroneRole,
    EnemyArchetype.heavyDrone => l10n.codexEnemyHeavyDroneRole,
    EnemyArchetype.armoredHeavyDrone => l10n.codexEnemyArmoredHeavyDroneRole,
    EnemyArchetype.regenHeavyDrone => l10n.codexEnemyRegenHeavyDroneRole,
  };

  Iterable<String> searchTerms(AppLocalizations l10n) => [
    label(l10n),
    roleDescription(l10n),
    ...traits.map((t) => t.label(l10n)),
  ];
}

extension CodexEffectText on CodexEffectEntry {
  String title(AppLocalizations l10n) => switch (effect) {
    CodexEffect.slow => l10n.codexEffectSlowTitle,
    CodexEffect.corrosion => l10n.codexEffectCorrosionTitle,
    CodexEffect.armorShred => l10n.codexEffectArmorShredTitle,
    CodexEffect.shieldDamage => l10n.codexEffectShieldDamageTitle,
    CodexEffect.pierce => l10n.codexEffectPierceTitle,
    CodexEffect.chain => l10n.codexEffectChainTitle,
    CodexEffect.splash => l10n.codexEffectSplashTitle,
    CodexEffect.drones => l10n.codexEffectDronesTitle,
    CodexEffect.gravityField => l10n.codexEffectGravityFieldTitle,
  };

  String description(AppLocalizations l10n) => switch (effect) {
    CodexEffect.slow => l10n.codexEffectSlowDescription,
    CodexEffect.corrosion => l10n.codexEffectCorrosionDescription,
    CodexEffect.armorShred => l10n.codexEffectArmorShredDescription,
    CodexEffect.shieldDamage => l10n.codexEffectShieldDamageDescription,
    CodexEffect.pierce => l10n.codexEffectPierceDescription,
    CodexEffect.chain => l10n.codexEffectChainDescription,
    CodexEffect.splash => l10n.codexEffectSplashDescription,
    CodexEffect.drones => l10n.codexEffectDronesDescription,
    CodexEffect.gravityField => l10n.codexEffectGravityFieldDescription,
  };

  /// Title, description, and each related member's name and signature name.
  Iterable<String> searchTerms(AppLocalizations l10n) => [
    title(l10n),
    description(l10n),
    for (final member in relatedCharacters) ...[
      member.displayName(l10n),
      member.signatureName(l10n),
    ],
  ];
}

extension CodexStageText on CodexStageEntry {
  /// Name, map label, description, and the modifier titles and descriptions
  /// (standard conditions when the stage has none).
  Iterable<String> searchTerms(AppLocalizations l10n) => [
    stage.name(l10n),
    stage.mapLabel(l10n),
    stage.description(l10n),
    if (modifiers.isEmpty) ...[
      l10n.stageModifierStandardTitle,
      l10n.stageModifierStandardDescription,
    ] else
      for (final m in modifiers) ...[m.title(l10n), m.description(l10n)],
  ];
}
