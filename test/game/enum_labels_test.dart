import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';

/// Canonical Last Hearth presentation vocabulary (HPA-926 spec §2). The
/// enum values are internal and unchanged; only the display labels moved.
void main() {
  test('TowerType labels are non-empty for every value', () {
    for (final type in TowerType.values) {
      expect(type.label, isNotEmpty);
    }
    expect(TowerType.laser.label, 'Direct Fire');
    expect(TowerType.rocket.label, 'Fire Blast');
    expect(TowerType.cryo.label, 'Frost');
    expect(TowerType.railgun.label, 'Piercing Shot');
    expect(TowerType.ionChain.label, 'Chain Lightning');
    expect(TowerType.nanite.label, 'Corrosion');
    expect(TowerType.gravityWell.label, 'Gravity Field');
    expect(TowerType.droneBay.label, 'Scrap Drones');
  });

  test('EnemyTrait labels match the canonical adjectives', () {
    expect(EnemyTrait.armored.label, 'Scrap-plated');
    expect(EnemyTrait.shielded.label, 'Ice-shelled');
    expect(EnemyTrait.swarm.label, 'Crawlers');
    expect(EnemyTrait.regen.label, 'Regrowing');
    expect(EnemyTrait.heavy.label, 'Brute');
  });

  test('EnemyArchetype labels match wave-preview text exactly', () {
    expect(EnemyArchetype.basicDrone.label, 'Walkers');
    expect(EnemyArchetype.basicEliteDrone.label, 'Elite Walkers');
    expect(EnemyArchetype.armoredDrone.label, 'Scrap-plated Walkers');
    expect(EnemyArchetype.shieldedDrone.label, 'Ice-shelled Walkers');
    expect(EnemyArchetype.swarmDrone.label, 'Crawlers');
    expect(EnemyArchetype.regenDrone.label, 'Regrowing Walkers');
    expect(EnemyArchetype.heavyDrone.label, 'Brutes');
    expect(EnemyArchetype.armoredHeavyDrone.label, 'Scrap-plated Brutes');
    expect(EnemyArchetype.regenHeavyDrone.label, 'Regrowing Brutes');
  });

  test('targeting filters use the corresponding trait labels', () {
    expect(TowerTargetingMode.shielded.label, 'Ice-shelled');
    expect(TowerTargetingMode.armored.label, 'Scrap-plated');
  });

  test('boss names carry the Last Hearth identities', () {
    expect(GameBalance.relayBreaker.name, 'Gatebreaker');
    expect(GameBalance.shieldMatriarch.name, 'Rime Matriarch');
    expect(GameBalance.swarmQueen.name, 'Brood Mother');
    expect(GameBalance.armoredExcavator.name, 'Scrap Colossus');
    expect(GameBalance.regenWarden.name, 'Thawless Warden');
    expect(GameBalance.siegeCarrier.name, 'Corpse Hauler');
    expect(GameBalance.singularityCore.name, 'The Frost Heart');
  });
}
