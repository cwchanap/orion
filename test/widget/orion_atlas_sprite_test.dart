import 'dart:ui' as ui;

import 'package:flame/flame.dart';
import 'package:flame/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_boss_sheet.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/assets/game_tower_variety_sheet.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';

import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';

void main() {
  test('every tower resolves through an existing loader helper', () {
    for (final type in TowerType.values) {
      final art = OrionArt.tower(type);
      final rect = art.sourceRectFor(imageWidth: 400, imageHeight: 400);
      expect(rect.width, greaterThan(0), reason: type.name);
      expect(rect.height, greaterThan(0), reason: type.name);
    }

    expect(
      OrionArt.tower(
        TowerType.cryo,
      ).sourceRectFor(imageWidth: 400, imageHeight: 300),
      GameSpriteSheet.sourceRectFor(
        GameSprite.cryoTower,
        imageWidth: 400,
        imageHeight: 300,
      ),
    );
    expect(
      OrionArt.tower(
        TowerType.droneBay,
      ).sourceRectFor(imageWidth: 400, imageHeight: 400),
      GameTowerVarietySheet.sourceRectFor(
        GameTowerVarietySprite.droneBayTower,
        imageWidth: 400,
        imageHeight: 400,
      ),
    );
  });

  test('every campaign stage resolves to its authored final boss sprite', () {
    for (final stage in OrionCampaign.stages) {
      final boss = stage.waves.last.groups.last.enemyStats as BossDefinition;
      final art = OrionArt.stage(stage);
      expect(
        art.sourceRectFor(imageWidth: 400, imageHeight: 200),
        GameBossSheet.sourceRectFor(
          boss.sprite,
          imageWidth: 400,
          imageHeight: 200,
        ),
        reason: stage.id,
      );
    }
  });

  test('real wave preview preserves boss art at the projection seam', () {
    for (final boss in GameBalance.bosses) {
      final preview = GameBalance.wavePreview(
        wave: WaveDefinition(
          groups: [WaveGroup(enemyCount: 1, enemyStats: boss)],
          clearBonus: 0,
        ),
        waveNumber: 1,
        missionWaveTotal: 1,
        unlockedTowerTypes: TowerType.values,
        effectiveClearBonus: 0,
      );
      expect(
        OrionArt.previewGroup(
          preview.groups.single,
        ).sourceRectFor(imageWidth: 400, imageHeight: 200),
        GameBossSheet.sourceRectFor(
          boss.sprite,
          imageWidth: 400,
          imageHeight: 200,
        ),
        reason: boss.name(englishL10n),
      );
    }

    final queen = WavePreviewGroup(
      enemyCount: 1,
      traits: {EnemyTrait.swarm, EnemyTrait.regen},
      boss: GameBalance.swarmQueen,
    );
    // The same boss under a different trait set keeps the boss art: the
    // sprite comes from the carried boss object, never the traits.
    final disguised = WavePreviewGroup(
      enemyCount: 1,
      traits: const {},
      boss: GameBalance.swarmQueen,
    );
    // An ordinary group never gets boss art: identity is the carried boss
    // object.
    final impostor = WavePreviewGroup(
      enemyCount: 6,
      archetype: EnemyArchetype.basicDrone,
      traits: const {},
    );
    final heavy = WavePreviewGroup(
      enemyCount: 4,
      archetype: EnemyArchetype.heavyDrone,
      traits: {EnemyTrait.heavy},
    );
    final basic = WavePreviewGroup(
      enemyCount: 8,
      archetype: EnemyArchetype.basicDrone,
      traits: const {},
    );

    expect(OrionArt.previewGroup(queen).fileName, GameBossSheet.fileName);
    expect(
      OrionArt.previewGroup(
        queen,
      ).sourceRectFor(imageWidth: 400, imageHeight: 200),
      GameBossSheet.sourceRectFor(
        BossSprite.swarmQueen,
        imageWidth: 400,
        imageHeight: 200,
      ),
    );
    expect(OrionArt.previewGroup(disguised).fileName, GameBossSheet.fileName);
    expect(
      OrionArt.previewGroup(
        disguised,
      ).sourceRectFor(imageWidth: 400, imageHeight: 200),
      GameBossSheet.sourceRectFor(
        BossSprite.swarmQueen,
        imageWidth: 400,
        imageHeight: 200,
      ),
    );
    expect(OrionArt.previewGroup(impostor).fileName, GameSpriteSheet.fileName);
    expect(
      OrionArt.previewGroup(
        heavy,
      ).sourceRectFor(imageWidth: 400, imageHeight: 300),
      GameSpriteSheet.sourceRectFor(
        GameSprite.heavyDroneEnemy,
        imageWidth: 400,
        imageHeight: 300,
      ),
    );
    expect(
      OrionArt.previewGroup(
        basic,
      ).sourceRectFor(imageWidth: 400, imageHeight: 300),
      GameSpriteSheet.sourceRectFor(
        GameSprite.basicDroneEnemy,
        imageWidth: 400,
        imageHeight: 300,
      ),
    );
    expect(
      OrionArt.previewGroup(heavy).semanticLabel(englishL10n),
      'Threat: ${EnemyArchetype.heavyDrone.label(englishL10n)}',
    );
    expect(
      OrionArt.previewGroup(basic).semanticLabel(englishL10n),
      'Threat: ${EnemyArchetype.basicDrone.label(englishL10n)}',
    );
  });

  test('trait art reuses indicator cells and shape fallbacks', () {
    expect(OrionArt.trait(EnemyTrait.armored), isNotNull);
    expect(OrionArt.trait(EnemyTrait.shielded), isNotNull);
    expect(OrionArt.trait(EnemyTrait.regen), isNotNull);
    expect(OrionArt.trait(EnemyTrait.swarm), isNull);
    expect(OrionArt.trait(EnemyTrait.heavy), isNull);
  });

  testWidgets('stage artwork is filtered without softening sprite sheets', (
    tester,
  ) async {
    final stage = OrionArt.stage(
      OrionCampaign.stageOne,
      crop: OrionStageArtCrop.mapSquare,
    );
    Flame.images.add(stage.fileName, await _blankImage(400, 400));
    OrionArtDescriptor.resetSpriteCache();
    addTearDown(Flame.images.clearCache);
    addTearDown(OrionArtDescriptor.resetSpriteCache);

    await tester.pumpWidget(
      MaterialApp(
        home: OrionAtlasSprite(art: stage, size: const Size(80, 80)),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SpriteWidget>(find.byType(SpriteWidget))
          .paint
          ?.filterQuality,
      FilterQuality.medium,
    );
    expect(OrionArt.tower(TowerType.laser).filterQuality, FilterQuality.none);
  });

  testWidgets('renders through SpriteWidget and reuses the canonical future', (
    tester,
  ) async {
    Flame.images.add(GameSpriteSheet.fileName, await _blankImage(400, 300));
    final art = OrionArt.tower(TowerType.laser);
    final firstSpriteFuture = art.sprite;

    await tester.pumpWidget(
      MaterialApp(
        home: OrionAtlasSprite(art: art, size: const Size.square(64)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SpriteWidget), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: OrionAtlasSprite(
          art: OrionArt.tower(TowerType.laser),
          size: const Size.square(64),
        ),
      ),
    );
    expect(
      identical(firstSpriteFuture, OrionArt.tower(TowerType.laser).sprite),
      isTrue,
    );
  });

  testWidgets('sprite resolution failure renders the descriptor fallback', (
    tester,
  ) async {
    const failingSheet = 'failing-command-deck-sheet.png';
    Flame.images.add(failingSheet, await _blankImage(64, 64));
    final failing = OrionArtDescriptor(
      fileName: failingSheet,
      sourceRectFor: ({required imageWidth, required imageHeight}) =>
          throw StateError('Simulated atlas resolution failure'),
      semanticLabel: (_) => 'Unavailable command-deck art',
      fallbackIcon: Icons.broken_image,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OrionAtlasSprite(art: failing, size: const Size.square(64)),
      ),
    );
    await tester.pumpAndSettle();

    // Flame 1.37 emits a second unhandled cache future for a truly missing
    // key. Failing after its local cache boundary exercises the same widget
    // error snapshot without coupling this regression to that package bug.
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });

  testWidgets('sliceAttackFrames slices a 1024x1024 grid row-major into 16 '
      'frames', (tester) async {
    final image = await _blankImage(1024, 1024);
    addTearDown(image.dispose);

    final frames = OrionArt.sliceAttackFrames(Sprite(image));

    expect(frames, hasLength(16));
    // Exact row-major coordinates: one-based frame n occupies
    // (((n-1)%4)*256, ((n-1)~/4)*256) — F7 is zero-based index 6.
    for (var i = 0; i < frames.length; i++) {
      expect(frames[i].srcPosition.x, (i % 4) * 256, reason: 'F${i + 1} x');
      expect(frames[i].srcPosition.y, (i ~/ 4) * 256, reason: 'F${i + 1} y');
      expect(frames[i].srcSize.x, 256, reason: 'F${i + 1} width');
      expect(frames[i].srcSize.y, 256, reason: 'F${i + 1} height');
    }
    // F1 opens the grid, F4/F5 straddle the first row boundary, F7 is the
    // strike frame, F16 closes it.
    expect(frames[3].srcPosition.x, 768);
    expect(frames[4].srcPosition.x, 0);
    expect(frames[4].srcPosition.y, 256);
    expect(frames[6].srcPosition.x, 512);
    expect(frames[6].srcPosition.y, 256);
    expect(frames[15].srcPosition.x, 768);
    expect(frames[15].srcPosition.y, 768);
    expect(
      () => frames.add(frames.first),
      throwsUnsupportedError,
      reason: 'the slice is immutable so callers cannot reshare frames',
    );
  });

  testWidgets('sliceAttackFrames rejects a wrong-size grid', (tester) async {
    final image = await _blankImage(512, 512);
    addTearDown(image.dispose);

    expect(() => OrionArt.sliceAttackFrames(Sprite(image)), throwsStateError);
  });

  testWidgets('cacheWidth branch forwards fit and alignment', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OrionAtlasSprite(
          art: OrionArt.characterFace(Character.haruto),
          size: const Size.square(80),
          cacheWidth: 160,
          fit: BoxFit.cover,
          alignment: const Alignment(0.6, -0.2),
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    expect(image.alignment, const Alignment(0.6, -0.2));
  });

  testWidgets('cacheWidth branch defaults to contain and center', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OrionAtlasSprite(
          art: OrionArt.characterFace(Character.haruto),
          size: const Size.square(80),
          cacheWidth: 160,
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.contain);
    expect(image.alignment, Alignment.center);
  });

  testWidgets('cacheWidth branch never shows the previous art after a swap', (
    tester,
  ) async {
    Future<void> pumpFace(Character character) => tester.pumpWidget(
      MaterialApp(
        home: OrionAtlasSprite(
          art: OrionArt.characterFace(character),
          cacheWidth: 160,
        ),
      ),
    );
    ui.Image? painted() => tester.widget<RawImage>(find.byType(RawImage)).image;

    await pumpFace(Character.haruto);
    final image = find.byType(Image);
    await tester.runAsync(
      () => precacheImage(
        tester.widget<Image>(image).image,
        tester.element(image),
      ),
    );
    await tester.pump();
    expect(painted(), isNotNull);

    await pumpFace(Character.mio);
    expect(painted(), isNull, reason: "Haruto's face under Mio's name");
  });

  test('non-default fit or alignment requires a positive cacheWidth', () {
    final art = OrionArt.characterFace(Character.haruto);
    expect(
      () => OrionAtlasSprite(art: art, fit: BoxFit.cover),
      throwsAssertionError,
    );
    expect(
      () => OrionAtlasSprite(art: art, alignment: Alignment.topLeft),
      throwsAssertionError,
    );
    for (final width in [0, -160]) {
      expect(
        () => OrionAtlasSprite(art: art, cacheWidth: width, fit: BoxFit.cover),
        throwsAssertionError,
        reason: 'width=$width fit',
      );
      expect(
        () => OrionAtlasSprite(
          art: art,
          cacheWidth: width,
          alignment: Alignment.topLeft,
        ),
        throwsAssertionError,
        reason: 'width=$width alignment',
      );
    }
    expect(
      () => OrionAtlasSprite(
        art: art,
        cacheWidth: 160,
        fit: BoxFit.cover,
        alignment: Alignment.topLeft,
      ),
      returnsNormally,
    );
  });
}

Future<ui.Image> _blankImage(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}
