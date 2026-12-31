import 'dart:io';
import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_scenery_sprites.dart';
import 'package:orion/game/rules/board_scenery.dart';

import '../support/image_contract_helpers.dart';

/// The eight ORION-59 scenery sprites: one bundled 512x512 RGBA file per kind,
/// clear of the image border and standing on the agreed feet line.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canvas = 512;

  test(
    'every scenery kind has its own file and the folder holds no others',
    () {
      final files = {
        for (final kind in SceneryKind.values)
          GameScenerySprites.fileNameFor(kind),
      };
      expect(files, hasLength(SceneryKind.values.length));
      expect(
        Directory(
          'assets/images/scenery',
        ).listSync().map((f) => f.path).toSet(),
        {for (final file in files) 'assets/images/$file'},
      );
    },
  );

  for (final kind in SceneryKind.values) {
    test(
      '${kind.name} is a clear 512x512 image with its feet on row 488',
      () async {
        final fileName = GameScenerySprites.fileNameFor(kind);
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
            expect(firstNonOpaquePixel(rgba, canvas), isNotNull);
            expect(firstVisibleBorderPixel(rgba, canvas, canvas), isNull);
            bool visible(int row) => Iterable<int>.generate(
              canvas,
            ).any((x) => rgba.getUint8((row * canvas + x) * 4 + 3) >= 128);
            final rows = [
              for (var row = 0; row < canvas; row += 1)
                if (visible(row)) row,
            ];
            expect(rows, isNotEmpty);
            expect(rows.last / canvas, closeTo(488 / 512, 0.005));
          },
        );
      },
    );
  }

  test('a missing file leaves only that sprite out', () async {
    final sprites = await GameScenerySprites.load(
      _FailingImages('palisade.png'),
    );
    expect(sprites.sprite(SceneryKind.palisade), isNull);
    expect(
      SceneryKind.values.where((kind) => sprites.sprite(kind) != null),
      hasLength(SceneryKind.values.length - 1),
    );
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
