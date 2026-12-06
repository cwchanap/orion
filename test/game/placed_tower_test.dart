import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';

import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';

void main() {
  group('TowerTargetingMode', () {
    test('exposes human-readable labels', () {
      expect(TowerTargetingMode.first.label(englishL10n), 'First');
      expect(TowerTargetingMode.strongest.label(englishL10n), 'Strongest');
      expect(TowerTargetingMode.weakest.label(englishL10n), 'Weakest');
      expect(TowerTargetingMode.closest.label(englishL10n), 'Closest');
      expect(TowerTargetingMode.shielded.label(englishL10n), 'Ice-shelled');
      expect(TowerTargetingMode.armored.label(englishL10n), 'Scrap-plated');
    });
  });

  group('PlacedTower targeting mode', () {
    test('defaults to First', () {
      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      );
      expect(tower.targetingMode, TowerTargetingMode.first);
    });

    test('copyWith changes only the targeting mode', () {
      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      );
      final retargeted = tower.copyWith(
        targetingMode: TowerTargetingMode.strongest,
      );
      expect(retargeted.targetingMode, TowerTargetingMode.strongest);
      expect(retargeted.id, 1);
      expect(retargeted.type, TowerType.laser);
      expect(retargeted.position, const GridPosition(0, 0));
      expect(retargeted.level, 1);
    });

    test('copyWith with no argument preserves the targeting mode', () {
      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
        targetingMode: TowerTargetingMode.closest,
      );
      expect(tower.copyWith().targetingMode, TowerTargetingMode.closest);
      expect(tower.copyWith().id, 1);
    });

    test('upgraded preserves the targeting mode', () {
      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
        targetingMode: TowerTargetingMode.weakest,
      );
      expect(tower.upgraded().targetingMode, TowerTargetingMode.weakest);
    });

    test('tier-3 upgrade applies the member fixed signature', () {
      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
        level: 2,
        targetingMode: TowerTargetingMode.closest,
      );
      final specialized = tower.upgraded();
      expect(specialized.targetingMode, TowerTargetingMode.closest);
      expect(specialized.level, 3);
      expect(specialized.specialization, TowerSpecialization.pulseLaser);
    });
  });
}
