import '../models/game_models.dart';
import 'l10n.dart';

extension EnemyTraitText on EnemyTrait {
  String label(AppLocalizations l10n) => switch (this) {
    EnemyTrait.armored => l10n.enemyTraitArmored,
    EnemyTrait.shielded => l10n.enemyTraitShielded,
    EnemyTrait.swarm => l10n.enemyTraitSwarm,
    EnemyTrait.regen => l10n.enemyTraitRegen,
    EnemyTrait.heavy => l10n.enemyTraitHeavy,
  };
}

extension EnemyArchetypeText on EnemyArchetype {
  String label(AppLocalizations l10n) => switch (this) {
    EnemyArchetype.basicDrone => l10n.enemyArchetypeBasicDrone,
    EnemyArchetype.basicEliteDrone => l10n.enemyArchetypeBasicEliteDrone,
    EnemyArchetype.armoredDrone => l10n.enemyArchetypeArmoredDrone,
    EnemyArchetype.shieldedDrone => l10n.enemyArchetypeShieldedDrone,
    EnemyArchetype.swarmDrone => l10n.enemyArchetypeSwarmDrone,
    EnemyArchetype.regenDrone => l10n.enemyArchetypeRegenDrone,
    EnemyArchetype.heavyDrone => l10n.enemyArchetypeHeavyDrone,
    EnemyArchetype.armoredHeavyDrone => l10n.enemyArchetypeArmoredHeavyDrone,
    EnemyArchetype.regenHeavyDrone => l10n.enemyArchetypeRegenHeavyDrone,
  };
}

extension BossDefinitionText on BossDefinition {
  /// The boss's display name, looked up from its [BossDefinition.sprite]
  /// (each catalog boss owns one).
  String name(AppLocalizations l10n) => switch (sprite) {
    BossSprite.relayBreaker => l10n.bossGatebreaker,
    BossSprite.shieldMatriarch => l10n.bossRimeMatriarch,
    BossSprite.swarmQueen => l10n.bossBroodMother,
    BossSprite.armoredExcavator => l10n.bossScrapColossus,
    BossSprite.regenWarden => l10n.bossThawlessWarden,
    BossSprite.siegeCarrier => l10n.bossCorpseHauler,
    BossSprite.singularityCore => l10n.bossFrostHeart,
  };
}

extension WavePreviewGroupText on WavePreviewGroup {
  /// The group's enemy name: the boss's name, the archetype's label, or a
  /// generic label for custom stats that match no catalog enemy.
  String label(AppLocalizations l10n) {
    final boss = this.boss;
    if (boss != null) return boss.name(l10n);
    return archetype?.label(l10n) ?? l10n.enemyFallbackLabel;
  }
}
