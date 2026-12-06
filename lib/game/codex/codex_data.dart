import '../campaign/campaign_progress.dart';
import '../campaign/orion_campaign.dart';
import '../campaign/stage_definition.dart';
import '../models/game_models.dart';

/// One playable roster member in the Codex. Identity comes from
/// [Character]; combat numbers come from the member's internal style.
class CodexCharacterEntry {
  const CodexCharacterEntry({
    required this.character,
    required this.baseStats,
    required this.deployCost,
    required this.upgradeCost,
    required this.signatureCost,
    required this.signature,
  });

  final Character character;
  final TowerStats baseStats;
  final int deployCost;
  final int upgradeCost;
  final int signatureCost;
  final CodexSignatureEntry signature;
}

/// A member's one fixed tier-3 signature — there is no specialization
/// picker, so the Codex exposes exactly this entry per member.
class CodexSignatureEntry {
  const CodexSignatureEntry({
    required this.specialization,
    required this.specializedStats,
  });

  final TowerSpecialization specialization;
  final TowerStats specializedStats;
}

class CodexEnemyEntry {
  const CodexEnemyEntry({
    required this.archetype,
    required this.stats,
    required this.traits,
  });

  final EnemyArchetype archetype;
  final EnemyStats stats;
  final List<EnemyTrait> traits;
}

/// The mechanics the Effects section explains, in display order. [name]
/// doubles as the stable id.
enum CodexEffect {
  slow,
  corrosion,
  armorShred,
  shieldDamage,
  pierce,
  chain,
  splash,
  drones,
  gravityField,
}

class CodexEffectEntry {
  const CodexEffectEntry({
    required this.effect,
    required this.relatedCharacters,
  });

  final CodexEffect effect;

  /// The playable members whose fixed signature produces this effect,
  /// deduplicated in [Character.values] order. Derived from the roster —
  /// never from `TowerSpecialization.values`, which holds combat variants
  /// with no playable member.
  final List<Character> relatedCharacters;
}

class CodexStageEntry {
  const CodexStageEntry({
    required this.stage,
    required this.status,
    required this.modifiers,
    required this.waveCount,
  });

  final StageDefinition stage;
  final StageProgressStatus status;

  /// The stage's modifiers; empty means standard conditions.
  final List<StageModifier> modifiers;
  final int waveCount;

  bool get isCleared => status == StageProgressStatus.cleared;
}

/// Ids, numbers and relations for the Codex. Every player-facing word comes
/// from the ARB files: `l10n/codex_text.dart` maps these entries to text and
/// builds the searchable terms the UI hands to [codexMatches].
class CodexData {
  const CodexData._();

  static List<CodexCharacterEntry> get characters => [
    for (final member in Character.values) characterFor(member),
  ];

  static CodexCharacterEntry characterFor(Character character) {
    // The catalog's declared reference level is the member's level-1
    // baseline: apply the same rank+level damage-channel scaling
    // TowerStatsResolver applies in battle and Camp, so the entry shows
    // the member's real deploy numbers (S-rank Hikari reads damage 24,
    // not the raw style's 12). Costs stay style-based — scaling only
    // touches damage channels.
    final factor = GameBalance.characterScalingFactor(character.rank, 1);
    final baseStats = GameBalance.towerStats(
      character.style,
      level: 1,
    ).scaleDamageChannels(factor);
    return CodexCharacterEntry(
      character: character,
      baseStats: baseStats,
      deployCost: baseStats.cost,
      upgradeCost: baseStats.upgradeCost,
      signatureCost: baseStats.specializationCost,
      signature: CodexSignatureEntry(
        specialization: character.signature,
        specializedStats: GameBalance.towerStats(
          character.style,
          level: 3,
          specialization: character.signature,
        ).scaleDamageChannels(factor),
      ),
    );
  }

  static List<CodexEnemyEntry> get enemies => [
    for (final archetype in EnemyArchetype.values)
      CodexEnemyEntry(
        archetype: archetype,
        stats: GameBalance.enemyArchetype(archetype),
        traits: EnemyTrait.values
            .where(GameBalance.enemyArchetype(archetype).traits.contains)
            .toList(growable: false),
      ),
  ];

  /// The trait glossary, in [EnemyTrait] order.
  static List<EnemyTrait> get traits => EnemyTrait.values;

  static List<CodexEffectEntry> get effects => [
    for (final effect in CodexEffect.values)
      CodexEffectEntry(
        effect: effect,
        relatedCharacters: _membersWhere(switch (effect) {
          CodexEffect.slow => (s) => s.slowMultiplier < 1,
          CodexEffect.corrosion => (s) => s.corrosionDamagePerSecond > 0,
          CodexEffect.armorShred => (s) => s.armorShred > 0,
          CodexEffect.shieldDamage => (s) => s.shieldDamageMultiplier != 1,
          CodexEffect.pierce => (s) => s.pierceCount > 0,
          CodexEffect.chain => (s) => s.chainCount > 0,
          CodexEffect.splash => (s) => s.splashRadius > 0,
          CodexEffect.drones => (s) => s.droneCount > 0,
          CodexEffect.gravityField => (s) => s.fieldRadius > 0,
        }),
      ),
  ];

  static List<CodexStageEntry> stagesFor(CampaignProgress progress) {
    return [
      for (final stage in OrionCampaign.stages)
        CodexStageEntry(
          stage: stage,
          status: progress.statusFor(stage),
          modifiers: stage.modifiers,
          waveCount: stage.waves.length,
        ),
    ];
  }

  /// The roster members whose fixed signature's specialized stats satisfy
  /// [predicate], in [Character.values] order. Scanning
  /// `TowerSpecialization.values` here advertised combat variants with no
  /// playable member (Hunter Bay, Overload Relay, Replicator Nanites,
  /// Crush Well) in the Effects view.
  static List<Character> _membersWhere(bool Function(TowerStats) predicate) {
    return [
      for (final member in Character.values)
        if (predicate(
          GameBalance.towerStats(
            member.style,
            level: 3,
            specialization: member.signature,
          ),
        ))
          member,
    ];
  }
}

/// Pure codex search predicate: an empty (or whitespace-only) query matches
/// everything; otherwise the whole query must occur inside one of [terms],
/// case-insensitively.
bool codexMatches(String query, Iterable<String> terms) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return terms.any((t) => t.trim().toLowerCase().contains(q));
}
