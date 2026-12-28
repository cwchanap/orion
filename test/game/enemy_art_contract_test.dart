import 'dart:io';
import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_enemy_sprites.dart';
import 'package:orion/game/models/game_models.dart';

import '../support/image_contract_helpers.dart';

/// The nine HPA-1283 enemy sprites: one bundled 512x512 RGBA file per enemy
/// type, standing on the feet line and reaching the head line that
/// [EnemyArchetype.body] stores for it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canvas = 512;

  test('every enemy type has its own file and the folder holds no others', () {
    final files = {
      for (final archetype in EnemyArchetype.values)
        GameEnemySprites.fileNameFor(archetype),
    };
    expect(files, hasLength(EnemyArchetype.values.length));
    expect(
      Directory('assets/images/enemies').listSync().map((f) => f.path).toSet(),
      {for (final file in files) 'assets/images/$file'},
    );
  });

  for (final archetype in EnemyArchetype.values) {
    test(
      '${archetype.name} stands on its stored feet and head lines',
      () async {
        final fileName = GameEnemySprites.fileNameFor(archetype);
        final data = await rootBundle.load('assets/images/$fileName');
        expect(pngInfo(data, name: fileName), (
          width: canvas,
          height: canvas,
          colorType: 6,
        ));
        await decodePngFrame(
          data,
          name: fileName,
          width: canvas,
          height: canvas,
          checkPixels: (rgba) {
            bool visible(int row) => Iterable<int>.generate(
              canvas,
            ).any((x) => rgba.getUint8((row * canvas + x) * 4 + 3) >= 128);
            final rows = [
              for (var row = 0; row < canvas; row += 1)
                if (visible(row)) row,
            ];
            expect(rows, isNotEmpty);
            expect(
              rows.first / canvas,
              closeTo(archetype.body.headLine, 0.005),
            );
            expect(rows.last / canvas, closeTo(archetype.body.feetLine, 0.005));
          },
        );
      },
    );
  }

  test('sizes follow the approved mockup', () {
    for (final archetype in EnemyArchetype.values) {
      final isBrute = GameBalance.enemyArchetype(
        archetype,
      ).hasTrait(EnemyTrait.heavy);
      expect(archetype.body.size, isBrute ? 1.5 : 1.35, reason: archetype.name);
    }
  });

  test('stats resolve to the body and type they are drawn with', () {
    for (final archetype in EnemyArchetype.values) {
      final stats = GameBalance.enemyArchetype(archetype);
      expect(GameBalance.drawnArchetypeFor(stats), archetype);
      expect(GameBalance.enemyBodyFor(stats), same(archetype.body));
    }
    for (final boss in GameBalance.bosses) {
      expect(GameBalance.enemyBodyFor(boss), same(EnemyBody.boss));
    }
    // Stats outside the catalog fall back by health, as the old sheet does.
    EnemyStats custom(double health) =>
        EnemyStats(health: health, speed: 10, goldReward: 1, baseDamage: 1);
    expect(
      GameBalance.drawnArchetypeFor(custom(20)),
      EnemyArchetype.basicDrone,
    );
    expect(
      GameBalance.drawnArchetypeFor(custom(200)),
      EnemyArchetype.heavyDrone,
    );
  });

  test('a missing file leaves only that sprite out', () async {
    final sprites = await GameEnemySprites.load(_FailingImages('crawler.png'));
    expect(sprites.sprite(EnemyArchetype.swarmDrone), isNull);
    expect(sprites.sprite(EnemyArchetype.basicDrone), isNotNull);
  });
}

class _FailingImages extends Images {
  _FailingImages(this.missing);
  final String missing;

  @override
  Future<Image> load(String fileName, {String? key, String? package}) {
    if (fileName.endsWith(missing)) throw StateError('missing $fileName');
    return super.load(fileName, key: key, package: package);
  }
}
