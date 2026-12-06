import '../models/game_models.dart';
import '../util/format.dart';
import 'l10n.dart';
import 'tower_text.dart';

extension RunModuleDefinitionText on RunModuleDefinition {
  String title(AppLocalizations l10n) => switch (id) {
    RunModuleId.heavyCaliber => l10n.moduleHeavyCaliberTitle,
    RunModuleId.overclockRelay => l10n.moduleOverclockRelayTitle,
    RunModuleId.longSight => l10n.moduleLongSightTitle,
    RunModuleId.emergencySalvage => l10n.moduleEmergencySalvageTitle,
    RunModuleId.cryoReservoir => l10n.moduleCryoReservoirTitle,
    RunModuleId.rocketFusing => l10n.moduleRocketFusingTitle,
    RunModuleId.relayCalibration => l10n.moduleRelayCalibrationTitle,
    RunModuleId.relayArc => l10n.moduleRelayArcTitle,
    RunModuleId.salvagedDrones => l10n.moduleSalvagedDronesTitle,
    RunModuleId.foundryNanites => l10n.moduleFoundryNanitesTitle,
    RunModuleId.auroraFocus => l10n.moduleAuroraFocusTitle,
    RunModuleId.siegeRounds => l10n.moduleSiegeRoundsTitle,
    RunModuleId.gravityEcho => l10n.moduleGravityEchoTitle,
  };

  /// The combat style this module boosts, or "Universal" for every member.
  String affinityLabel(AppLocalizations l10n) =>
      tower?.label(l10n) ?? l10n.moduleAffinityUniversal;

  /// One sentence describing the module's effect, built from its numbers.
  String effectText(AppLocalizations l10n) => switch (id) {
    RunModuleId.heavyCaliber => l10n.moduleHeavyCaliberEffect(
      percent(damageMultiplier - 1),
      percent(fireIntervalMultiplier - 1),
    ),
    RunModuleId.overclockRelay => l10n.moduleOverclockRelayEffect(
      percent(1 - fireIntervalMultiplier),
      percent(1 - damageMultiplier),
    ),
    RunModuleId.longSight => l10n.moduleLongSightEffect(
      percent(rangeMultiplier - 1),
    ),
    RunModuleId.emergencySalvage => l10n.moduleEmergencySalvageEffect(
      immediateGold,
    ),
    RunModuleId.cryoReservoir => l10n.moduleCryoReservoirEffect(
      number(slowDurationBonus),
    ),
    RunModuleId.rocketFusing => l10n.moduleRocketFusingEffect(
      percent(splashRadiusMultiplier - 1),
      percent(1 - damageMultiplier),
    ),
    RunModuleId.relayCalibration => l10n.moduleRelayCalibrationEffect(
      percent(rangeMultiplier - 1),
      percent(1 - fireIntervalMultiplier),
    ),
    RunModuleId.relayArc => l10n.moduleRelayArcEffect(chainCountBonus),
    RunModuleId.salvagedDrones => l10n.moduleSalvagedDronesEffect(
      percent(damageMultiplier - 1),
    ),
    RunModuleId.foundryNanites => l10n.moduleFoundryNanitesEffect(
      percent(damageMultiplier - 1),
    ),
    RunModuleId.auroraFocus => l10n.moduleAuroraFocusEffect(
      percent(1 - fireIntervalMultiplier),
    ),
    RunModuleId.siegeRounds => l10n.moduleSiegeRoundsEffect(pierceCountBonus),
    RunModuleId.gravityEcho => l10n.moduleGravityEchoEffect(
      percent(fieldRadiusMultiplier - 1),
    ),
  };
}
