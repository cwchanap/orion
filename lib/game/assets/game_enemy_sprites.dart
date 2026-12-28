import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flutter/foundation.dart';

import '../models/game_models.dart';

/// Loads the standing sprite of each enemy type. Bosses keep their own sheet.
class GameEnemySprites {
  GameEnemySprites._(this._sprites);

  final Map<EnemyArchetype, Sprite> _sprites;

  /// A sprite that fails to load is left out, so the battle can go on with
  /// the old sheet's enemy.
  static Future<GameEnemySprites> load(Images images) async {
    final sprites = <EnemyArchetype, Sprite>{};
    await Future.wait([
      for (final archetype in EnemyArchetype.values)
        () async {
          try {
            sprites[archetype] = Sprite(
              await images.load(fileNameFor(archetype)),
            );
          } catch (_) {
            debugPrint('enemy sprite preload failed for ${archetype.name}');
          }
        }(),
    ]);
    return GameEnemySprites._(sprites);
  }

  Sprite? sprite(EnemyArchetype archetype) => _sprites[archetype];

  static String fileNameFor(EnemyArchetype archetype) {
    final name = switch (archetype) {
      EnemyArchetype.basicDrone => 'walker',
      EnemyArchetype.basicEliteDrone => 'elite_walker',
      EnemyArchetype.armoredDrone => 'scrap_plated_walker',
      EnemyArchetype.shieldedDrone => 'ice_shelled_walker',
      EnemyArchetype.swarmDrone => 'crawler',
      EnemyArchetype.regenDrone => 'regrowing_walker',
      EnemyArchetype.heavyDrone => 'brute',
      EnemyArchetype.armoredHeavyDrone => 'scrap_plated_brute',
      EnemyArchetype.regenHeavyDrone => 'regrowing_brute',
    };
    return 'enemies/$name.png';
  }
}
