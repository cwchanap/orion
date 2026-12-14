import 'dart:ui';

import '../models/game_models.dart';

/// Combat colors shared across enemy rendering and feedback cues so the
/// destroyed burst keeps the enemy body red and the core impact keeps the
/// shield blue.
abstract final class CombatColors {
  static const Color enemyBody = Color(0xFFE35D6A);
  static const Color shield = Color(0xFF6EC6FF);
  static const Color levelUpGold = Color(0xFFFFD166);

  /// The projectile palette per combat style — the drawn projectile's
  /// color (ProjectileComponent) and, with the same values, the member's
  /// muzzle flash (HPA-1172 design §4).
  static Color projectile(TowerType type) {
    return switch (type) {
      TowerType.laser => const Color(0xFFB7F7D4),
      TowerType.rocket => const Color(0xFFFFB84D),
      TowerType.cryo => const Color(0xFF8AD8FF),
      TowerType.railgun => const Color(0xFFE8F1FF),
      TowerType.ionChain => const Color(0xFFD7B2FF),
      TowerType.nanite => const Color(0xFF9EF59A),
      TowerType.gravityWell => const Color(0xFFA9B0FF),
      TowerType.droneBay => const Color(0xFFFFE08A),
    };
  }
}
