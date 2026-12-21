import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';

import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_text.dart';

void main() {
  group('OrionArt stage key art', () {
    test('every campaign stage resolves stage art for every crop', () {
      for (final stage in OrionCampaign.stages) {
        for (final crop in OrionStageArtCrop.values) {
          final art = OrionArt.stage(stage, crop: crop);
          expect(
            art.fileName,
            'reactor_rim_ui/stages/${stage.id}.png',
            reason: '${stage.id} $crop',
          );
          final rect = art.sourceRectFor(imageWidth: 1024, imageHeight: 1024);
          expect(rect.left, greaterThanOrEqualTo(0), reason: stage.id);
          expect(rect.top, greaterThanOrEqualTo(0), reason: stage.id);
          expect(rect.right, lessThanOrEqualTo(1024), reason: stage.id);
          expect(rect.bottom, lessThanOrEqualTo(1024), reason: stage.id);
        }
      }
    });

    test('briefingWide and mapSquare share one file per stage', () {
      for (final stage in OrionCampaign.stages) {
        final wide = OrionArt.stage(
          stage,
          crop: OrionStageArtCrop.briefingWide,
        );
        final square = OrionArt.stage(stage, crop: OrionStageArtCrop.mapSquare);
        expect(wide.fileName, square.fileName, reason: stage.id);
      }
    });

    test('mapSquare source rect is square', () {
      const sizes = [(1024.0, 1024.0), (1200.0, 800.0), (700.0, 900.0)];
      for (final stage in OrionCampaign.stages) {
        for (final (width, height) in sizes) {
          final rect = OrionArt.stage(
            stage,
            crop: OrionStageArtCrop.mapSquare,
          ).sourceRectFor(imageWidth: width, imageHeight: height);
          expect(
            rect.width,
            rect.height,
            reason: '${stage.id} at ${width}x$height',
          );
        }
      }
    });

    test('briefingWide source rect is wider than tall', () {
      const sizes = [(1024.0, 1024.0), (1200.0, 800.0), (700.0, 900.0)];
      for (final stage in OrionCampaign.stages) {
        for (final (width, height) in sizes) {
          final rect = OrionArt.stage(
            stage,
            crop: OrionStageArtCrop.briefingWide,
          ).sourceRectFor(imageWidth: width, imageHeight: height);
          expect(
            rect.width,
            greaterThan(rect.height),
            reason: '${stage.id} at ${width}x$height',
          );
        }
      }
    });
  });

  test('OrionArt.result(null) resolves defeat art', () {
    expect(OrionArt.result(null).fileName, 'reactor_rim_ui/results/defeat.png');
  });

  test(
    'OrionArt.result(non-null) resolves victory art regardless of medal',
    () {
      for (final medal in StageMedal.values) {
        final art = OrionArt.result(
          StageResult(medal: medal, bestBaseHealth: 12),
        );
        expect(
          art.fileName,
          'reactor_rim_ui/results/victory.png',
          reason: medal.name,
        );
      }
    },
  );

  test('medal remains a separate real StageResult fact', () {
    final gold = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
    final clear = StageResult(medal: StageMedal.clear, bestBaseHealth: 4);
    expect(gold.medal, isNot(clear.medal));
    expect(identical(OrionArt.result(gold), OrionArt.result(clear)), isTrue);
  });

  test('every member resolves one singleton attack-grid descriptor at its '
      'canonical per-ID path', () {
    for (final character in Character.values) {
      final attack = OrionArt.characterAttack(character);
      expect(
        attack.fileName,
        'characters/${character.name}/attack.png',
        reason: character.name,
      );
      expect(
        identical(attack, OrionArt.characterAttack(character)),
        isTrue,
        reason: '${character.name} must reuse one process-lifetime descriptor',
      );
      expect(
        attack.sourceRectFor(imageWidth: 1024, imageHeight: 1024),
        const ui.Rect.fromLTWH(0, 0, 1024, 1024),
        reason: '${character.name}/attack.png is a whole-image descriptor',
      );
    }
    // The map registers one descriptor per member — never one shared one.
    expect(<OrionArtDescriptor>{
      for (final character in Character.values)
        OrionArt.characterAttack(character),
    }, hasLength(Character.values.length));
  });

  test('every member resolves its signature sheet cell in Codex order with a '
      'semantic signatureName label', () {
    for (final character in Character.values) {
      final art = OrionArt.characterSignature(character);
      expect(
        art.fileName,
        'reactor_rim_ui/signatures/signature-sheet.png',
        reason: character.name,
      );
      expect(
        art.sourceRectFor(imageWidth: 724, imageHeight: 543),
        ui.Rect.fromLTWH(
          (character.index % 4) * 181.0,
          (character.index ~/ 4) * 181.0,
          181,
          181,
        ),
        reason: character.name,
      );
      expect(
        art.semanticLabel(englishL10n),
        character.signatureName(englishL10n),
        reason: character.name,
      );
    }
    expect(
      OrionArt.characterSignature(
        Character.hikari,
      ).sourceRectFor(imageWidth: 724, imageHeight: 543),
      const ui.Rect.fromLTWH(0, 0, 181, 181),
    );
    expect(
      OrionArt.characterSignature(
        Character.mio,
      ).sourceRectFor(imageWidth: 724, imageHeight: 543),
      const ui.Rect.fromLTWH(543, 362, 181, 181),
    );
  });

  test('scene backdrops resolve through OrionArt', () {
    expect(
      OrionArt.scene(OrionSceneArt.worldMap).fileName,
      'reactor_rim_ui/backdrops/world-map.png',
    );
    expect(
      OrionArt.scene(OrionSceneArt.camp).fileName,
      'reactor_rim_ui/backdrops/tech-tree-rnd-bay.png',
    );
    expect(
      OrionArt.scene(OrionSceneArt.missionReport).fileName,
      'reactor_rim_ui/backdrops/mission-report-debrief.png',
    );
    expect(
      OrionArt.scene(OrionSceneArt.winterClearing).fileName,
      'reactor_rim_ui/backdrops/winter-clearing.png',
    );
  });

  test(
    'no public parallel resultHeroAssetPath/string-table API is introduced',
    () {
      // Tripwire over all of lib/: stage art stays behind the typed
      // OrionArtDescriptor registry, never a parallel path-string table. The
      // Map<String, String> check is scoped to files that mention art assets
      // at all — an unrelated string map (headers, labels) is not an offender.
      final offenders = <String>[
        for (final entity in Directory('lib').listSync(recursive: true))
          if (entity is File && entity.path.endsWith('.dart'))
            if (entity.readAsStringSync().contains('resultHeroAssetPath') ||
                (RegExp(
                      r'Map<String,\s*String>',
                    ).hasMatch(entity.readAsStringSync()) &&
                    RegExp(
                      r'\.png|assets/images|reactor_rim_ui',
                    ).hasMatch(entity.readAsStringSync())))
              entity.path,
      ];
      expect(offenders, isEmpty);
    },
  );

  test('every campaign stage has a crest descriptor', () {
    for (final stage in OrionCampaign.stages) {
      final crest = OrionArt.crestFor(stage);
      expect(
        crest.fileName,
        'reactor_rim_ui/crests/${stage.id}.png',
        reason: stage.id,
      );
      expect(
        crest.semanticLabel(englishL10n),
        '${stage.name(englishL10n)} crest',
        reason: stage.id,
      );
    }
  });

  test('commandCenter scene art is registered', () {
    expect(OrionSceneArt.values, contains(OrionSceneArt.commandCenter));
    expect(
      OrionArt.scene(OrionSceneArt.commandCenter).fileName,
      'reactor_rim_ui/backdrops/command-center.png',
    );
  });
}
