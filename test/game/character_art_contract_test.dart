import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';

import '../support/image_contract_helpers.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/l10n.dart';

/// HPA-922 Task 5 asset contract, extended for HPA-924 and HPA-1166: every
/// Last Hearth roster member ships exactly four images under
/// `assets/images/characters/{id}/`. Portrait and chibi are addressable through
/// the shared `OrionArtDescriptor` registry — never through mockup screenshot
/// crops, a parallel path table, or a second image cache.
///
/// * `portrait.png`: 1024x1536 full-size card art, un-cropped.
/// * `face.png`: 512x512 fully opaque square face thumbnail, addressable as
///   the square-identity descriptor (HPA-926).
/// * `chibi.png`: 512x512 RGBA full-body battle sprite with a fully
///   transparent 1px frame.
/// * `attack.png`: 1024x1024 RGBA grid of 16 attack frames in 4x4 cells of
///   256 px, read left to right, then top to bottom (1-4 anticipation,
///   5 wind-up, 6 whip, 7 strike, 8-9 impact and recoil, 10-11
///   follow-through, 12-15 recover, 16 settled). Each cell is the chibi's
///   canvas at half scale: it has a fully transparent 1px frame and stands on
///   the chibi's feet line, so a frame swaps in for the chibi without jitter.
///
/// Flutter bundles each per-ID directory whole, so that directory may hold
/// nothing beyond these files.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('per-ID character art contract', () {
    test('the roster still has exactly the 12 catalogued members', () {
      // The path table below is meaningless if the roster drifts.
      expect(Character.values, hasLength(12));
    });

    test('every member resolves portrait, face and chibi descriptors at its '
        'canonical per-ID paths', () {
      for (final character in Character.values) {
        final portrait = OrionArt.characterPortrait(character);
        expect(
          portrait.fileName,
          'characters/${character.name}/portrait.png',
          reason: character.name,
        );
        expect(
          portrait.semanticLabel(englishL10n),
          contains(character.displayName(englishL10n)),
          reason: character.name,
        );

        final face = OrionArt.characterFace(character);
        expect(
          face.fileName,
          'characters/${character.name}/face.png',
          reason: character.name,
        );
        expect(
          face.semanticLabel(englishL10n),
          contains(character.displayName(englishL10n)),
          reason: character.name,
        );

        final chibi = OrionArt.characterChibi(character);
        expect(
          chibi.fileName,
          'characters/${character.name}/chibi.png',
          reason: character.name,
        );
        expect(
          chibi.semanticLabel(englishL10n),
          contains(character.displayName(englishL10n)),
          reason: character.name,
        );
      }
    });

    test('descriptors draw the full frame — no mockup-source crops', () {
      for (final character in Character.values) {
        for (final art in [
          OrionArt.characterPortrait(character),
          OrionArt.characterFace(character),
          OrionArt.characterChibi(character),
        ]) {
          final rect = art.sourceRectFor(imageWidth: 640, imageHeight: 960);
          expect(
            rect,
            const ui.Rect.fromLTWH(0, 0, 640, 960),
            reason:
                '${character.name}/${art.fileName} must sample the whole '
                'approved frame',
          );
        }
      }
    });

    test('each per-ID directory holds exactly portrait, face, chibi and '
        'attack PNGs', () {
      for (final character in Character.values) {
        final dir = Directory('$_artRoot/${character.name}');
        expect(dir.existsSync(), isTrue, reason: '${dir.path} is missing');
        const files = _artFiles;
        // Flutter bundles the whole folder, so any extra entry would ship.
        expect(
          [
            for (final entity in dir.listSync())
              entity.uri.pathSegments.lastWhere(
                (segment) => segment.isNotEmpty,
              ),
          ],
          unorderedEquals(files),
          reason: '${character.name}/ must contain exactly $files',
        );
      }
    });

    test('every per-ID PNG has the approved size and color type', () {
      for (final character in Character.values) {
        final name = character.name;
        final portrait = pngInfo(
          _artBytes('$name/portrait.png'),
          name: '$_artRoot/$name/portrait.png',
        );
        expect(
          (portrait.width, portrait.height),
          (1024, 1536),
          reason:
              '$name/portrait.png must be the full-size approved concept, '
              'not a crop',
        );

        final face = pngInfo(
          _artBytes('$name/face.png'),
          name: '$_artRoot/$name/face.png',
        );
        expect(
          (face.width, face.height),
          (512, 512),
          reason: '$name/face.png must be the 512px square face thumbnail',
        );

        final chibi = pngInfo(
          _artBytes('$name/chibi.png'),
          name: '$_artRoot/$name/chibi.png',
        );
        expect(
          (chibi.width, chibi.height),
          (512, 512),
          reason: '$name/chibi.png must be the paired 512px PNG',
        );
        expect(
          chibi.colorType,
          6,
          reason:
              '$name/chibi.png must keep its alpha channel (RGBA color type 6)',
        );
      }
    });

    test('every attack grid is a 1024x1024 RGBA PNG of 16 cells of 256px', () {
      for (final character in Character.values) {
        final key = '${character.name}/attack.png';
        final grid = pngInfo(_artBytes(key), name: '$_artRoot/$key');
        expect(
          (grid.width, grid.height),
          (_attackGridSide, _attackGridSide),
          reason:
              '$key must hold $_attackFrames frames of ${_attackCell}px in '
              '$_attackColumns columns',
        );
        expect(
          grid.colorType,
          6,
          reason: '$key must keep its alpha channel (RGBA color type 6)',
        );
      }
    });

    test('every attack frame has a transparent 1px border, visible art, '
        "the chibi's feet line and registered half-scale art", () async {
      for (final character in Character.values) {
        final name = character.name;
        late final double chibiFeet;
        late final int chibiHeight;
        late final double chibiBootMidpoint;
        await _decodeFrame(
          '$name/chibi.png',
          width: _chibiSide,
          height: _chibiSide,
          checkPixels: (rgba) {
            final row = _lowestVisibleRow(rgba, _chibiSide, 0, 0, _chibiSide);
            expect(
              row,
              isNotNull,
              reason:
                  '$name/chibi.png must have a pixel above alpha '
                  '$_feetAlphaFloor to set the feet line',
            );
            chibiFeet = row! * _attackCell / _chibiSide;
            chibiHeight = _visibleHeight(rgba, _chibiSide, 0, 0, _chibiSide)!;
            final midpoint = _bootPairMidpoint(
              rgba,
              _chibiSide,
              0,
              0,
              side: _chibiSide,
            );
            expect(
              midpoint,
              isNotNull,
              reason:
                  '$name/chibi.png must have two substantial boot clusters '
                  'for horizontal attack registration',
            );
            chibiBootMidpoint = midpoint!;
            expect(
              chibiHeight,
              _chibiVisibleHeightBudget,
              reason:
                  '$name/chibi.png must use the roster-visible height budget '
                  'so one member does not draw larger or bury the spawn '
                  'marker relative to the others',
            );
          },
        );
        final key = '$name/attack.png';
        final bootMidpoints = <double>[];
        await _decodeFrame(
          key,
          width: _attackGridSide,
          height: _attackGridSide,
          checkPixels: (rgba) {
            for (var frame = 0; frame < _attackFrames; frame++) {
              final label = '$key frame ${frame + 1}';
              final left = frame % _attackColumns * _attackCell;
              final top = frame ~/ _attackColumns * _attackCell;
              expect(
                _firstVisibleCellBorderPixel(rgba, _attackGridSide, left, top),
                isNull,
                reason: '$label must have a fully transparent 1px border',
              );
              final feet = _lowestVisibleRow(
                rgba,
                _attackGridSide,
                left,
                top,
                _attackCell,
              );
              expect(feet, isNotNull, reason: '$label must not be empty');
              expect(
                (feet! - chibiFeet).abs(),
                lessThanOrEqualTo(_feetTolerance),
                reason:
                    '$label must stand on the chibi feet line (row '
                    '$chibiFeet at ${_attackCell}px, found $feet) so it swaps '
                    'in without jitter',
              );
              if (frame == 0) {
                final attackHeight = _visibleHeight(
                  rgba,
                  _attackGridSide,
                  left,
                  top,
                  _attackCell,
                );
                expect(
                  (attackHeight! - chibiHeight / 2).abs(),
                  lessThanOrEqualTo(_restScaleTolerance),
                  reason:
                      '$label must be the resting chibi at half scale '
                      '(height $attackHeight against ${chibiHeight / 2}); '
                      'a larger mismatch makes the member grow or shrink '
                      'when the attack starts',
                );
              }
              final midpoint = _bootPairMidpoint(
                rgba,
                _attackGridSide,
                left,
                top,
              );
              expect(
                midpoint,
                isNotNull,
                reason:
                    '$label must have two substantial boot clusters in its '
                    'bottom band; weapon pixels alone must not define the '
                    'horizontal registration',
              );
              bootMidpoints.add(midpoint!);
            }
          },
        );
        expect(bootMidpoints, hasLength(_attackFrames));
        final attackRestMidpoint = bootMidpoints.first;
        for (var frame = 1; frame < _attackFrames; frame++) {
          expect(
            (bootMidpoints[frame] - attackRestMidpoint).abs(),
            lessThanOrEqualTo(_bootTravelTolerance),
            reason:
                '$key frame ${frame + 1} shifts the boot-pair midpoint '
                '${(bootMidpoints[frame] - attackRestMidpoint).abs()} px from the '
                'resting frame; intentional lunges may travel, but a larger '
                'shift reads as sliding sideways on the deployment ring',
          );
        }
        expect(
          (bootMidpoints.first - chibiBootMidpoint).abs(),
          lessThanOrEqualTo(_settledBootTolerance),
          reason:
              '$key frame 1 must start within $_settledBootTolerance px of '
              'the resting chibi boot midpoint (found '
              '${(bootMidpoints.first - chibiBootMidpoint).abs()} px), '
              'otherwise the member jumps sideways when the attack starts',
        );
        expect(
          (bootMidpoints.last - attackRestMidpoint).abs(),
          lessThanOrEqualTo(_settledBootTolerance),
          reason:
              '$key frame 16 must settle back within $_settledBootTolerance '
              'px of frame 1 horizontally (found '
              '${(bootMidpoints.last - attackRestMidpoint).abs()} px), otherwise '
              'the attack leaves the member displaced on the ring',
        );
        expect(
          (bootMidpoints.last - chibiBootMidpoint).abs(),
          lessThanOrEqualTo(_settledBootTolerance),
          reason:
              '$key frame 16 must settle within $_settledBootTolerance px of '
              'the resting chibi boot midpoint (found '
              '${(bootMidpoints.last - chibiBootMidpoint).abs()} px), '
              'otherwise recovery snaps the member sideways on the ring',
        );
      }
    });

    test('every member launch point touches its strike frame (F7) art', () async {
      for (final character in Character.values) {
        final key = '${character.name}/attack.png';
        // forward is toward the NATIVE strike side; F7 is grid column 2, row 1.
        final sign = character.facing == AttackFacing.right ? 1.0 : -1.0;
        final cx =
            2 * _attackCell +
            _attackCell / 2 +
            sign * character.attackAnchorForward * _attackCell;
        final cy =
            1 * _attackCell +
            _attackCell -
            character.attackAnchorUp * _attackCell;
        var found = false;
        await _decodeFrame(
          key,
          width: _attackGridSide,
          height: _attackGridSide,
          checkPixels: (rgba) {
            for (
              var dy = -_launchPointTolerance;
              dy <= _launchPointTolerance;
              dy++
            ) {
              for (
                var dx = -_launchPointTolerance;
                dx <= _launchPointTolerance;
                dx++
              ) {
                // A true 6 px radius, not a square, and only pixels inside
                // frame 7's cell count: a neighbouring frame's art can
                // never satisfy the guard.
                if (dx * dx + dy * dy >
                    _launchPointTolerance * _launchPointTolerance) {
                  continue;
                }
                final x = cx.round() + dx;
                final y = cy.round() + dy;
                if (x < 2 * _attackCell ||
                    x >= 3 * _attackCell ||
                    y < 1 * _attackCell ||
                    y >= 2 * _attackCell) {
                  continue;
                }
                final alpha = rgba.getUint8((y * _attackGridSide + x) * 4 + 3);
                if (alpha > _launchAlphaFloor) found = true;
              }
            }
          },
        );
        expect(
          found,
          isTrue,
          reason:
              '$key frame 7 has no art within $_launchPointTolerance px of the '
              'stored launch point (${cx.toStringAsFixed(1)}, '
              '${cy.toStringAsFixed(1)}); re-measure '
              'Character.${character.name}.attackAnchorForward and '
              'attackAnchorUp on the strike frame',
        );
      }
    });

    test('every portrait fully decodes to a 1024x1536 frame', () async {
      for (final character in Character.values) {
        await _decodeFrame(
          '${character.name}/portrait.png',
          width: 1024,
          height: 1536,
        );
      }
    });

    test('every face fully decodes to an opaque 512x512 frame', () async {
      for (final character in Character.values) {
        final key = '${character.name}/face.png';
        await _decodeFrame(
          key,
          width: 512,
          height: 512,
          checkPixels: (rgba) => expect(
            firstNonOpaquePixel(rgba, 512),
            isNull,
            reason: '$key must be fully opaque in every pixel',
          ),
        );
      }
    });

    test('every chibi fully decodes to a 512x512 frame with a transparent 1px '
        'border', () async {
      for (final character in Character.values) {
        final key = '${character.name}/chibi.png';
        await _decodeFrame(
          key,
          width: 512,
          height: 512,
          checkPixels: (rgba) => expect(
            firstVisibleBorderPixel(rgba, 512, 512),
            isNull,
            reason: '$key must have a fully transparent 1px border',
          ),
        );
      }
    });

    test('provenance.json has a valid schema record for every art file', () {
      final file = File('$_artRoot/provenance.json');
      expect(file.existsSync(), isTrue, reason: '${file.path} is missing');
      final decoded = jsonDecode(file.readAsStringSync());
      expect(
        decoded,
        isA<Map<String, dynamic>>(),
        reason: 'provenance.json must be a JSON object keyed by "{id}/{file}"',
      );
      final map = decoded as Map<String, dynamic>;
      final recorded = map.keys.toSet();
      final expected = _artKeys();
      expect(
        expected.difference(recorded),
        isEmpty,
        reason: 'provenance.json has no entry for these art files',
      );
      expect(
        recorded.difference(expected),
        isEmpty,
        reason: 'provenance.json has entries for files outside the contract',
      );

      for (final character in Character.values) {
        for (final (fileName, expectedRole) in [
          ('portrait.png', 'card'),
          ('face.png', 'face'),
          ('chibi.png', 'chibi'),
          ('attack.png', 'attack'),
        ]) {
          final key = '${character.name}/$fileName';
          final entry = map[key];
          expect(entry, isA<Map<String, dynamic>>(), reason: key);
          final record = entry as Map<String, dynamic>;
          expect(
            record['role'],
            expectedRole,
            reason: '$key role must be "$expectedRole"',
          );
          final method = record['method'];
          expect(
            method,
            isIn(_allowedProvenanceMethods),
            reason:
                '$key method must be one of $_allowedProvenanceMethods '
                '(got $method)',
          );
          for (final field in ['approval', 'source', 'reference']) {
            final value = record[field];
            expect(
              value,
              isA<String>(),
              reason: '$key $field must be a String',
            );
            expect(
              (value as String).trim(),
              isNotEmpty,
              reason: '$key $field must not be empty',
            );
          }
          if (method == 'generated') {
            for (final field in ['model', 'prompt']) {
              final value = record[field];
              expect(
                value,
                isA<String>(),
                reason: '$key $field must be recorded when method is generated',
              );
              expect(
                (value as String).trim(),
                isNotEmpty,
                reason: '$key $field must not be empty when generated',
              );
            }
          } else {
            for (final field in ['model', 'prompt']) {
              expect(
                record.containsKey(field),
                isTrue,
                reason:
                    '$key $field must be present (null) when method is $method',
              );
              expect(
                record[field],
                isNull,
                reason: '$key $field must be null when method is $method',
              );
            }
          }
        }
      }
    });

    test('every attack grid entry is generated from its own chibi', () {
      final decoded =
          jsonDecode(File('$_artRoot/provenance.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final character in Character.values) {
        final key = '${character.name}/attack.png';
        final record = decoded[key] as Map<String, dynamic>;
        expect(
          record['method'],
          'generated',
          reason: '$key is new art generated for HPA-1166',
        );
        expect(
          record['source'],
          '${character.name}/chibi.png',
          reason: '$key must name the approved chibi used as its reference',
        );
      }
    });

    test('every face entry names its source portrait and crop rectangle', () {
      final decoded =
          jsonDecode(File('$_artRoot/provenance.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final character in Character.values) {
        final key = '${character.name}/face.png';
        final entry = decoded[key];
        expect(entry, isA<Map<String, dynamic>>(), reason: key);
        final record = entry as Map<String, dynamic>;
        expect(
          record['method'],
          'cropped',
          reason: '$key is produced by cropping the final portrait',
        );
        expect(
          record['source'],
          '${character.name}/portrait.png',
          reason: '$key must name the final portrait it was cropped from',
        );
        final crop = record['crop'];
        expect(
          crop,
          isA<Map<String, dynamic>>(),
          reason:
              '$key must record the source crop rectangle so a later '
              'portrait edit can be re-cropped deliberately',
        );
        final rect = crop as Map<String, dynamic>;
        final x = rect['x'], y = rect['y'], side = rect['side'];
        for (final (field, value) in [('x', x), ('y', y), ('side', side)]) {
          expect(value, isA<int>(), reason: '$key crop.$field must be an int');
        }
        expect(
          (x as int) >= 0 && (y as int) >= 0 && (side as int) > 0,
          isTrue,
          reason: '$key crop must be a non-empty source rectangle',
        );
        expect(
          x + side <= 1024 && y + side <= 1536,
          isTrue,
          reason:
              '$key crop ($x, $y, ${side}px) must fit inside the '
              '1024x1536 source portrait',
        );
      }
    });

    test(
      'the asset bundle ships every art file but not provenance.json',
      () async {
        final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
        final bundled = manifest.listAssets().toSet();
        expect(
          {for (final key in _artKeys()) '$_artRoot/$key'}.difference(bundled),
          isEmpty,
          reason: 'these art files are missing from the Flutter asset bundle',
        );
        expect(
          bundled.contains('$_artRoot/provenance.json'),
          isFalse,
          reason: 'provenance.json is metadata and must not ship in the app',
        );
      },
    );

    test('every per-ID asset directory is registered in pubspec.yaml', () {
      final pubspecLines = File(
        'pubspec.yaml',
      ).readAsLinesSync().map((line) => line.trim());
      for (final character in Character.values) {
        expect(
          pubspecLines,
          contains('- assets/images/characters/${character.name}/'),
          reason:
              'assets/images/characters/${character.name}/ must be '
              'registered in pubspec.yaml',
        );
      }
    });
  });

  group('character art cache path', () {
    test('descriptors are process-lifetime singletons shared with the '
        'OrionArt registry', () {
      for (final character in Character.values) {
        expect(
          identical(
            OrionArt.characterChibi(character),
            OrionArt.characterChibi(character),
          ),
          isTrue,
          reason: character.name,
        );
        expect(
          identical(
            OrionArt.characterPortrait(character),
            OrionArt.characterPortrait(character),
          ),
          isTrue,
          reason: character.name,
        );
        expect(
          identical(
            OrionArt.characterFace(character),
            OrionArt.characterFace(character),
          ),
          isTrue,
          reason: character.name,
        );
      }
    });

    test('resetSpriteCache drops the memoized character sprite', () {
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(OrionArtDescriptor.resetSpriteCache);

      final descriptor = OrionArt.characterChibi(Character.haruto);
      final first = descriptor.sprite;
      OrionArtDescriptor.resetSpriteCache();
      final second = descriptor.sprite;
      expect(
        identical(first, second),
        isFalse,
        reason: 'the test reset must drop the memoized sprite future',
      );
    });

    test(
      'a failed load retries below the cap, then keeps the failure',
      () async {
        final descriptor = OrionArtDescriptor(
          fileName: 'characters/__missing__/chibi.png',
          sourceRectFor: ({required imageWidth, required imageHeight}) =>
              ui.Rect.fromLTWH(0, 0, imageWidth, imageHeight),
          semanticLabel: (_) => 'Missing chibi',
          fallbackIcon: Icons.broken_image,
        );
        addTearDown(OrionArtDescriptor.resetSpriteCache);

        // Flame's _ImageAsset attaches a listener-less .then to every load
        // future, so a missing asset always surfaces an unhandled error that
        // no caller can reach; contain it in a guarded zone so the retry
        // assertions can still observe the descriptor's own futures.
        await runZonedGuarded(() async {
          final first = descriptor.sprite;
          await expectLater(first, throwsA(anything));

          final second = descriptor.sprite;
          expect(
            identical(first, second),
            isFalse,
            reason:
                'below the retry cap a transient failure drops the memo so '
                'the next access retries',
          );
          await expectLater(second, throwsA(anything));

          final third = descriptor.sprite;
          expect(identical(second, third), isFalse);
          await expectLater(third, throwsA(anything));

          expect(
            identical(descriptor.sprite, third),
            isTrue,
            reason:
                'past the attempt cap the failed future stays memoized '
                'instead of paying another load on every access',
          );
        }, (error, stack) {});
      },
    );
  });
}

/// The four files every roster member ships, in the order the contract names
/// them.
const _artFiles = ['portrait.png', 'face.png', 'chibi.png', 'attack.png'];

/// Side of the square chibi canvas.
const _chibiSide = 512;

/// Side of one attack frame: the chibi canvas at half scale.
const _attackCell = 256;

/// Frames per attack, read left to right, then top to bottom.
const _attackFrames = 16;

/// Cells per row of the attack grid.
const _attackColumns = 4;

/// Side of the square attack grid.
const _attackGridSide = _attackCell * _attackColumns;

/// How far, in attack-cell pixels, a frame's lowest visible row may sit from
/// the chibi's (scaled to the cell). 2 px of 256 is under half a pixel at the
/// 56 px battle size.
const _feetTolerance = 2;

/// Shared visible-height budget, in source pixels on the 512 px chibi canvas.
/// At the compact board size this keeps the figure at roughly one board cell
/// while leaving the spawn marker legible on the cell above.
const _chibiVisibleHeightBudget = 440;

/// Frame 1 is a rest pose, so its visible height should match the chibi at
/// half scale. The tolerance covers small pose/equipment differences without
/// permitting a visible growth or shrink when the attack starts.
const _restScaleTolerance = 8;

/// Boot midpoints may travel during a committed lunge, but not beyond this
/// share of the 256 px cell without reading as horizontal misregistration.
const _bootTravelTolerance = 36;

/// The settled frame must return close to the resting boot alignment.
const _settledBootTolerance = 12;

const _launchPointTolerance = 6;
const _launchAlphaFloor = 32;

/// The five provenance methods allowed by the HPA-924 design spec.
const _allowedProvenanceMethods = {
  'reused',
  'optimized',
  'cropped',
  'retouched',
  'generated',
};

const _artRoot = 'assets/images/characters';

/// Every `{id}/{file}` key: exactly the entries provenance.json must record.
Set<String> _artKeys() => {
  for (final character in Character.values)
    for (final file in _artFiles) '${character.name}/$file',
};

/// Highest alpha that still counts as empty when finding the feet line.
/// Downscaling a frame to its 256 px cell leaves alpha 1-4 ringing a row or
/// two below the boots: invisible on screen, but it is not where the feet are.
const _feetAlphaFloor = 4;

/// Visible height in pixels of the [side]-px square cell of [rgba]
/// ([width] pixels per row) whose top-left corner is ([left], [top]), using
/// the same alpha floor as the feet-line check.
int? _visibleHeight(ByteData rgba, int width, int left, int top, int side) {
  var minY = side;
  var maxY = -1;
  for (var y = 0; y < side; y++) {
    for (var x = left; x < left + side; x++) {
      final alpha = rgba.getUint8(((top + y) * width + x) * 4 + 3);
      if (alpha > _feetAlphaFloor) {
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  return maxY < 0 ? null : maxY - minY + 1;
}

/// Midpoint between the two heaviest visible clusters in the bottom boot
/// band of one [side]-px cell, returned in 256 px attack-cell coordinates.
/// Boots dominate this band; counting cluster weight rather than the full
/// alpha centroid keeps swords, staves and other low weapon pixels from
/// pulling the measurement sideways.
double? _bootPairMidpoint(
  ByteData rgba,
  int width,
  int left,
  int top, {
  int side = _attackCell,
}) {
  const alphaFloor = 32;
  final scale = side / _attackCell;
  final bandTop = side - (10 * scale).round();
  final bandBottom = side - (2 * scale).round();
  final clusterGap = (2 * scale).round();
  final minimumWeight = (3 * scale).round();
  final counts = List<int>.filled(side, 0);
  for (var x = 0; x < side; x++) {
    for (var y = bandTop; y <= bandBottom; y++) {
      final alpha = rgba.getUint8(((top + y) * width + left + x) * 4 + 3);
      if (alpha > alphaFloor) counts[x]++;
    }
  }
  final occupied = [
    for (var x = 0; x < side; x++)
      if (counts[x] > 0) x,
  ];
  if (occupied.isEmpty) return null;

  final clusters = <(double center, int weight)>[];
  var clusterStart = 0;
  while (clusterStart < occupied.length) {
    var clusterEnd = clusterStart;
    var weight = counts[occupied[clusterStart]];
    var weightedX =
        occupied[clusterStart] * counts[occupied[clusterStart]].toDouble();
    while (clusterEnd + 1 < occupied.length &&
        occupied[clusterEnd + 1] - occupied[clusterEnd] <= clusterGap) {
      clusterEnd++;
      final x = occupied[clusterEnd];
      weight += counts[x];
      weightedX += x * counts[x];
    }
    if (weight >= minimumWeight) clusters.add((weightedX / weight, weight));
    clusterStart = clusterEnd + 1;
  }
  clusters.sort((a, b) => b.$2.compareTo(a.$2));
  if (clusters.length < 2) return null;
  return (clusters[0].$1 + clusters[1].$1) / 2 / scale;
}

/// The lowest row, counted from [top], of the [side]-px square cell of [rgba]
/// (RGBA8, [width] pixels per row) whose top-left corner is ([left], [top])
/// that holds a pixel with alpha above [_feetAlphaFloor], or null when there
/// is none.
int? _lowestVisibleRow(ByteData rgba, int width, int left, int top, int side) {
  for (var y = side - 1; y >= 0; y--) {
    for (var x = left; x < left + side; x++) {
      final alpha = rgba.getUint8(((top + y) * width + x) * 4 + 3);
      if (alpha > _feetAlphaFloor) return y;
    }
  }
  return null;
}

/// Describes the first pixel on the 1px frame of the [_attackCell]-px cell
/// whose top-left corner is ([left], [top]) in [rgba] ([width] pixels per row)
/// whose alpha is not 0, or returns null when that frame is fully transparent.
String? _firstVisibleCellBorderPixel(
  ByteData rgba,
  int width,
  int left,
  int top,
) {
  final right = left + _attackCell - 1;
  final bottom = top + _attackCell - 1;
  String? check(String side, int x, int y) {
    final alpha = rgba.getUint8((y * width + x) * 4 + 3);
    if (alpha == 0) return null;
    return '$side pixel (${x - left}, ${y - top}) in the cell, '
        '($x, $y) in the grid, has alpha $alpha';
  }

  for (var x = left; x <= right; x++) {
    final hit = check('top row', x, top) ?? check('bottom row', x, bottom);
    if (hit != null) return hit;
  }
  // The corners were checked with the rows above.
  for (var y = top + 1; y < bottom; y++) {
    final hit =
        check('left column', left, y) ?? check('right column', right, y);
    if (hit != null) return hit;
  }
  return null;
}

/// The art bytes for [key] (`{id}/{file}`); the file must exist on disk.
ByteData _artBytes(String key) {
  final file = File('$_artRoot/$key');
  expect(file.existsSync(), isTrue, reason: '$key is missing');
  return ByteData.sublistView(file.readAsBytesSync());
}

Future<void> _decodeFrame(
  String key, {
  required int width,
  required int height,
  void Function(ByteData rgba)? checkPixels,
}) => decodePngFrame(
  _artBytes(key),
  name: '$_artRoot/$key',
  width: width,
  height: height,
  checkPixels: checkPixels,
);
