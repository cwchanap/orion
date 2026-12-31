import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flutter/foundation.dart';

import '../rules/board_scenery.dart';

/// Loads the eight ORION-59 scenery pieces. A missing image is left out, so
/// the battle goes on without that piece.
class GameScenerySprites {
  GameScenerySprites._(this._sprites);

  final Map<SceneryKind, Sprite> _sprites;

  static Future<GameScenerySprites> load(Images images) async {
    final sprites = <SceneryKind, Sprite>{};
    await Future.wait([
      for (final kind in SceneryKind.values)
        () async {
          try {
            sprites[kind] = Sprite(await images.load(fileNameFor(kind)));
          } catch (_) {
            debugPrint('scenery sprite preload failed for ${kind.name}');
          }
        }(),
    ]);
    return GameScenerySprites._(sprites);
  }

  Sprite? sprite(SceneryKind kind) => _sprites[kind];

  static String fileNameFor(SceneryKind kind) {
    final name = switch (kind) {
      SceneryKind.pineTall => 'pine_tall',
      SceneryKind.pineMedium => 'pine_medium',
      SceneryKind.pineSmall => 'pine_small',
      SceneryKind.rockCluster => 'rock_cluster',
      SceneryKind.rockLarge => 'rock_large',
      SceneryKind.lanternPost => 'lantern_post',
      SceneryKind.palisade => 'palisade',
      SceneryKind.supplyCrates => 'supply_crates',
    };
    return 'scenery/$name.png';
  }
}
