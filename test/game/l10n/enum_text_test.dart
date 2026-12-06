import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';

import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';

/// Canonical Last Hearth presentation vocabulary (HPA-926 spec §2). The
/// enum values are internal and unchanged; only the display labels moved.
void main() {
  test('TowerType labels are non-empty for every value', () {
    for (final type in TowerType.values) {
      expect(type.label(englishL10n), isNotEmpty);
    }
    expect(TowerType.laser.label(englishL10n), 'Direct Fire');
    expect(TowerType.rocket.label(englishL10n), 'Fire Blast');
    expect(TowerType.cryo.label(englishL10n), 'Frost');
    expect(TowerType.railgun.label(englishL10n), 'Piercing Shot');
    expect(TowerType.ionChain.label(englishL10n), 'Chain Lightning');
    expect(TowerType.nanite.label(englishL10n), 'Corrosion');
    expect(TowerType.gravityWell.label(englishL10n), 'Gravity Field');
    expect(TowerType.droneBay.label(englishL10n), 'Scrap Drones');
  });

  test('EnemyTrait labels match the canonical adjectives', () {
    expect(EnemyTrait.armored.label(englishL10n), 'Scrap-plated');
    expect(EnemyTrait.shielded.label(englishL10n), 'Ice-shelled');
    expect(EnemyTrait.swarm.label(englishL10n), 'Crawlers');
    expect(EnemyTrait.regen.label(englishL10n), 'Regrowing');
    expect(EnemyTrait.heavy.label(englishL10n), 'Brute');
  });

  test('EnemyArchetype labels match wave-preview text exactly', () {
    expect(EnemyArchetype.basicDrone.label(englishL10n), 'Walkers');
    expect(EnemyArchetype.basicEliteDrone.label(englishL10n), 'Elite Walkers');
    expect(
      EnemyArchetype.armoredDrone.label(englishL10n),
      'Scrap-plated Walkers',
    );
    expect(
      EnemyArchetype.shieldedDrone.label(englishL10n),
      'Ice-shelled Walkers',
    );
    expect(EnemyArchetype.swarmDrone.label(englishL10n), 'Crawlers');
    expect(EnemyArchetype.regenDrone.label(englishL10n), 'Regrowing Walkers');
    expect(EnemyArchetype.heavyDrone.label(englishL10n), 'Brutes');
    expect(
      EnemyArchetype.armoredHeavyDrone.label(englishL10n),
      'Scrap-plated Brutes',
    );
    expect(
      EnemyArchetype.regenHeavyDrone.label(englishL10n),
      'Regrowing Brutes',
    );
  });

  test('targeting filters use the corresponding trait labels', () {
    expect(TowerTargetingMode.shielded.label(englishL10n), 'Ice-shelled');
    expect(TowerTargetingMode.armored.label(englishL10n), 'Scrap-plated');
  });

  test('boss names carry the Last Hearth identities', () {
    expect(GameBalance.relayBreaker.name(englishL10n), 'Gatebreaker');
    expect(GameBalance.shieldMatriarch.name(englishL10n), 'Rime Matriarch');
    expect(GameBalance.swarmQueen.name(englishL10n), 'Brood Mother');
    expect(GameBalance.armoredExcavator.name(englishL10n), 'Scrap Colossus');
    expect(GameBalance.regenWarden.name(englishL10n), 'Thawless Warden');
    expect(GameBalance.siegeCarrier.name(englishL10n), 'Corpse Hauler');
    expect(GameBalance.singularityCore.name(englishL10n), 'The Frost Heart');
  });
}
