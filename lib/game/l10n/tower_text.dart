import '../models/game_models.dart';
import 'l10n.dart';

extension TowerTypeText on TowerType {
  /// The combat style's player-facing name ("Direct Fire", "Frost", ...).
  String label(AppLocalizations l10n) => switch (this) {
    TowerType.laser => l10n.towerTypeLaser,
    TowerType.rocket => l10n.towerTypeRocket,
    TowerType.cryo => l10n.towerTypeCryo,
    TowerType.railgun => l10n.towerTypeRailgun,
    TowerType.ionChain => l10n.towerTypeIonChain,
    TowerType.nanite => l10n.towerTypeNanite,
    TowerType.gravityWell => l10n.towerTypeGravityWell,
    TowerType.droneBay => l10n.towerTypeDroneBay,
  };
}

extension TowerSpecializationText on TowerSpecialization {
  String label(AppLocalizations l10n) => switch (this) {
    TowerSpecialization.pulseLaser => l10n.specializationPulseLaser,
    TowerSpecialization.prismLaser => l10n.specializationPrismLaser,
    TowerSpecialization.siegeRocket => l10n.specializationSiegeRocket,
    TowerSpecialization.clusterRocket => l10n.specializationClusterRocket,
    TowerSpecialization.deepFreeze => l10n.specializationDeepFreeze,
    TowerSpecialization.frostbite => l10n.specializationFrostbite,
    TowerSpecialization.lanceRailgun => l10n.specializationLanceRailgun,
    TowerSpecialization.magneticRailgun => l10n.specializationMagneticRailgun,
    TowerSpecialization.stormRelay => l10n.specializationStormRelay,
    TowerSpecialization.overloadRelay => l10n.specializationOverloadRelay,
    TowerSpecialization.dissolverNanites => l10n.specializationDissolverNanites,
    TowerSpecialization.replicatorNanites =>
      l10n.specializationReplicatorNanites,
    TowerSpecialization.singularityWell => l10n.specializationSingularityWell,
    TowerSpecialization.crushWell => l10n.specializationCrushWell,
    TowerSpecialization.interceptorBay => l10n.specializationInterceptorBay,
    TowerSpecialization.hunterBay => l10n.specializationHunterBay,
  };

  /// One-sentence gameplay role shared by the Codex and the tower inspector.
  String role(AppLocalizations l10n) => switch (this) {
    TowerSpecialization.pulseLaser => l10n.specializationPulseLaserRole,
    TowerSpecialization.prismLaser => l10n.specializationPrismLaserRole,
    TowerSpecialization.siegeRocket => l10n.specializationSiegeRocketRole,
    TowerSpecialization.clusterRocket => l10n.specializationClusterRocketRole,
    TowerSpecialization.deepFreeze => l10n.specializationDeepFreezeRole,
    TowerSpecialization.frostbite => l10n.specializationFrostbiteRole,
    TowerSpecialization.lanceRailgun => l10n.specializationLanceRailgunRole,
    TowerSpecialization.magneticRailgun =>
      l10n.specializationMagneticRailgunRole,
    TowerSpecialization.stormRelay => l10n.specializationStormRelayRole,
    TowerSpecialization.overloadRelay => l10n.specializationOverloadRelayRole,
    TowerSpecialization.dissolverNanites =>
      l10n.specializationDissolverNanitesRole,
    TowerSpecialization.replicatorNanites =>
      l10n.specializationReplicatorNanitesRole,
    TowerSpecialization.singularityWell =>
      l10n.specializationSingularityWellRole,
    TowerSpecialization.crushWell => l10n.specializationCrushWellRole,
    TowerSpecialization.interceptorBay => l10n.specializationInterceptorBayRole,
    TowerSpecialization.hunterBay => l10n.specializationHunterBayRole,
  };
}

extension TowerTargetingModeText on TowerTargetingMode {
  String label(AppLocalizations l10n) => switch (this) {
    TowerTargetingMode.first => l10n.targetingModeFirst,
    TowerTargetingMode.strongest => l10n.targetingModeStrongest,
    TowerTargetingMode.weakest => l10n.targetingModeWeakest,
    TowerTargetingMode.closest => l10n.targetingModeClosest,
    TowerTargetingMode.shielded => l10n.targetingModeShielded,
    TowerTargetingMode.armored => l10n.targetingModeArmored,
  };

  /// What the mode does, shown as a tooltip in the tower inspector.
  String tooltip(AppLocalizations l10n) => switch (this) {
    TowerTargetingMode.first => l10n.targetingModeFirstTooltip,
    TowerTargetingMode.strongest => l10n.targetingModeStrongestTooltip,
    TowerTargetingMode.weakest => l10n.targetingModeWeakestTooltip,
    TowerTargetingMode.closest => l10n.targetingModeClosestTooltip,
    TowerTargetingMode.shielded => l10n.targetingModeShieldedTooltip,
    TowerTargetingMode.armored => l10n.targetingModeArmoredTooltip,
  };
}
