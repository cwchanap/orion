import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui'
    show
        Canvas,
        Image,
        PictureRecorder,
        PointerDeviceKind,
        Rect,
        Offset,
        Size,
        ImageByteFormat;
import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/flame.dart';
import 'package:material_ui/material_ui.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/components/board_backdrop_component.dart';
import 'package:orion/game/components/combat_feedback_component.dart';
import 'package:orion/game/components/board_component.dart';
import 'package:orion/game/components/drone_component.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/gravity_field_component.dart';
import 'package:orion/game/components/projectile_component.dart';
import 'package:orion/game/components/tower_component.dart';
import 'package:orion/game/feedback/game_feedback.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/attack_animation.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/enemy_logic.dart';
import 'package:orion/game/rules/enemy_overlay_state.dart';
import 'package:orion/game/rules/module_offer_picker.dart';
import 'package:orion/game/rules/run_module_unlocks.dart';
import 'package:orion/game/ui/mission_chrome.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/l10n/app_localizations.dart' show lookupAppLocalizations;

import '../support/command_deck_fixtures.dart';
import '../support/real_fonts.dart';
import 'game_test_fixtures.dart';

import 'package:orion/game/l10n/tower_text.dart';
import 'package:orion/l10n/app_localizations_en.dart';

/// Six-member deploy squad for game-level tests — first stand-in per used
/// style (laser/cryo/railgun/gravityWell/droneBay) plus Haruto so named
/// laser placements can co-deploy with Hikari.
final testGameSquad = testSquadOf([
  Character.hikari,
  Character.haruto,
  Character.jin,
  Character.elena,
  Character.ren,
  Character.tetsuo,
]);

enum _RecordedFeedbackCall {
  towerConfirmed,
  waveCleared,
  moduleSelected,
  towerFired,
  splashImpact,
  chainImpact,
  pierceImpact,
  enemyDestroyed,
  coreHit,
  waveStarted,
  bossArrived,
  bossDefeated,
  towerSold,
  missionVictory,
  baseDefeated,
  flareLaunched,
  recruitRevealed,
  characterLeveledUp,
  scripGained,
}

final class _RecordingGameFeedback implements GameFeedback {
  final calls = <_RecordedFeedbackCall>[];

  /// Typed payloads for the `towerFired` entries in [calls], index-aligned.
  final firedTowerTypes = <TowerType>[];

  @override
  void towerConfirmed() => calls.add(_RecordedFeedbackCall.towerConfirmed);
  @override
  void waveCleared() => calls.add(_RecordedFeedbackCall.waveCleared);
  @override
  void moduleSelected() => calls.add(_RecordedFeedbackCall.moduleSelected);
  @override
  void towerFired(TowerType type) {
    calls.add(_RecordedFeedbackCall.towerFired);
    firedTowerTypes.add(type);
  }

  @override
  void splashImpact() => calls.add(_RecordedFeedbackCall.splashImpact);
  @override
  void chainImpact() => calls.add(_RecordedFeedbackCall.chainImpact);
  @override
  void pierceImpact() => calls.add(_RecordedFeedbackCall.pierceImpact);
  @override
  void enemyDestroyed() => calls.add(_RecordedFeedbackCall.enemyDestroyed);
  @override
  void coreHit() => calls.add(_RecordedFeedbackCall.coreHit);
  @override
  void waveStarted() => calls.add(_RecordedFeedbackCall.waveStarted);
  @override
  void bossArrived() => calls.add(_RecordedFeedbackCall.bossArrived);
  @override
  void bossDefeated() => calls.add(_RecordedFeedbackCall.bossDefeated);
  @override
  void towerSold() => calls.add(_RecordedFeedbackCall.towerSold);
  @override
  void missionVictory() => calls.add(_RecordedFeedbackCall.missionVictory);
  @override
  void baseDefeated() => calls.add(_RecordedFeedbackCall.baseDefeated);
  @override
  void flareLaunched() => calls.add(_RecordedFeedbackCall.flareLaunched);
  @override
  void recruitRevealed({required bool rare}) =>
      calls.add(_RecordedFeedbackCall.recruitRevealed);
  @override
  void characterLeveledUp() =>
      calls.add(_RecordedFeedbackCall.characterLeveledUp);
  @override
  void scripGained() => calls.add(_RecordedFeedbackCall.scripGained);
}

final class _FixedModuleOfferPicker implements ModuleOfferPicker {
  _FixedModuleOfferPicker(this.offers);

  final List<List<RunModuleId>> offers;
  int _index = 0;

  @override
  List<RunModuleId> pick(List<RunModuleId> candidates, {required int count}) {
    final requested = offers[_index++];
    expect(requested, hasLength(count));
    expect(requested.every(candidates.contains), isTrue);
    return List.unmodifiable(requested);
  }
}

/// A seeded real picker whose offers never lead with [demoted]: the test
/// helper picks the first offered module that is not Emergency Salvage, so
/// as long as every offer also holds other non-Emergency-Salvage modules,
/// moving [demoted] to the end of each offer keeps it out of the picks.
final class _DemotingModuleOfferPicker implements ModuleOfferPicker {
  _DemotingModuleOfferPicker(this.demoted, math.Random random)
    : _inner = RandomModuleOfferPicker(random);

  final Set<RunModuleId> demoted;
  final RandomModuleOfferPicker _inner;

  @override
  List<RunModuleId> pick(List<RunModuleId> candidates, {required int count}) {
    final offered = _inner.pick(candidates, count: count);
    return List.unmodifiable([
      for (final id in offered)
        if (!demoted.contains(id)) id,
      ...offered.where(demoted.contains),
    ]);
  }
}

/// Delays [load] for the named files until [gate] completes — a real
/// loader barrier on the shared `Flame.images` seam OrionArtDescriptor
/// awaits, used to hold a member's chibi mid-flight while a placement
/// commits.
class _GatedImages extends Images {
  _GatedImages({required this.gate, required this.delayed});

  final Future<void> gate;
  final Set<String> delayed;

  @override
  Future<Image> load(String fileName, {String? key, String? package}) async {
    if (delayed.contains(fileName)) {
      await gate;
    }
    return super.load(fileName, key: key, package: package);
  }
}

/// Fails [load] for exactly the named files — a real failure on the shared
/// `Flame.images` seam, unlike [_GatedImages]'s delay. Because the subclass
/// answers the failure itself, this regression covers the game's handled
/// error path without Flame's engine-level uncaught-future behaviour for a
/// genuinely missing bundled file.
class _FailingImages extends Images {
  _FailingImages(this.failing);

  final Set<String> failing;

  @override
  Future<Image> load(String fileName, {String? key, String? package}) {
    if (failing.contains(fileName)) {
      return Future.error(StateError('simulated load failure: $fileName'));
    }
    return super.load(fileName, key: key, package: package);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OrionDefenseGame', () {
    test(
      'board viewport transforms input without changing combat geometry',
      () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(360, 640));
        const towerCell = GridPosition(4, 5);
        game.handleBoardTap(game.boardCellCenter(towerCell));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.update(0);
        game.processLifecycleEvents();
        final tower = game.children.whereType<TowerComponent>().single;
        final originalPosition = tower.position.clone();
        final originalRadius = tower.radius;
        game.handleBoardTap(game.boardCellCenter(towerCell));
        final originalRange = game.snapshot.selectedTowerStats!.range;

        game.setBoardViewport(const Rect.fromLTWH(20, 80, 320, 360));
        expect(
          game.boardCellCenter(const GridPosition(0, 0)),
          const Offset(75, 95),
        );
        expect(tower.position, originalPosition);
        expect(tower.radius, originalRadius);
        expect(game.snapshot.selectedTowerStats!.range, originalRange);
        for (var row = 0; row < BoardLayout.rows; row++) {
          for (var column = 0; column < BoardLayout.columns; column++) {
            final cell = GridPosition(column, row);
            expect(game.boardCellAt(game.boardCellCenter(cell)), cell);
          }
        }
        const candidate = GridPosition(7, 11);
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.cryo));
        game.updateTowerPlacementPreview(game.boardCellCenter(candidate));
        expect(game.placementPreview.cell, candidate);
        expect(game.placementPreview.allowed, isTrue);
        game.commitTowerPlacementPreview(game.boardCellCenter(candidate));
        game.update(0);
        game.processLifecycleEvents();
        expect(game.children.whereType<TowerComponent>(), hasLength(2));

        game.startWave();
        game.update(.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().first;
        // The independently computed 2/3 transform also applies to enemy taps.
        final displayPosition =
            enemy.position.toOffset() * (2 / 3) + const Offset(60, 80);
        game.handleBoardTap(displayPosition + const Offset(20, 0));
        expect(game.inspectedEnemyId, enemy.enemyId);
      },
    );

    group('board camera at 2x', () {
      // Fixture geometry: 360x640 game -> cellSize 45, board (0,0,360,540);
      // viewport (20,80,320,360) -> fit 2/3, 2x effective 4/3.
      const viewport = Rect.fromLTWH(20, 80, 320, 360);
      const viewportCenter = Offset(180, 260);

      OrionDefenseGame zoomedGame(double factor) {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(360, 640));
        game.setBoardViewport(viewport);
        game.zoomBoardCameraAt(
          oldFocalPoint: viewportCenter,
          newFocalPoint: viewportCenter,
          scaleFactor: factor,
        );
        return game;
      }

      test(
        'ground marker follows the fitted cell through renderTree',
        () async {
          // Marker skin: black with a white square centred on cell (4,5)'s
          // fitted canvas point (195,245) in the 360x640 fixture. The game
          // backdrop is swapped for it so renderTree paints a known ground.
          final skinRecorder = PictureRecorder();
          final skinCanvas = Canvas(skinRecorder);
          skinCanvas.drawRect(
            const Rect.fromLTWH(0, 0, 360, 640),
            Paint()..color = const Color(0xFF000000),
          );
          skinCanvas.drawRect(
            Rect.fromCenter(
              center: const Offset(195, 245),
              width: 20,
              height: 20,
            ),
            Paint()..color = const Color(0xFFFFFFFF),
          );
          final skinPicture = skinRecorder.endRecording();
          final skin = await skinPicture.toImage(360, 640);
          skinPicture.dispose();

          Future<List<int>> pixelAt(OrionDefenseGame game, Offset point) async {
            final recorder = PictureRecorder();
            game.renderTree(Canvas(recorder));
            final picture = recorder.endRecording();
            final frame = await picture.toImage(360, 640);
            final data = await frame.toByteData(
              format: ImageByteFormat.rawRgba,
            );
            picture.dispose();
            frame.dispose();
            final index = (point.dy.round() * 360 + point.dx.round()) * 4;
            return [
              data!.getUint8(index),
              data.getUint8(index + 1),
              data.getUint8(index + 2),
              data.getUint8(index + 3),
            ];
          }

          final game = zoomedGame(2);
          game.children
              .whereType<BoardBackdropComponent>()
              .single
              .removeFromParent();
          game.add(
            BoardBackdropComponent(image: skin, size: Vector2(360, 640)),
          );
          game.update(0);
          game.processLifecycleEvents();
          expect(
            game.children.whereType<BoardBackdropComponent>().single.image,
            same(skin),
          );

          const cell = GridPosition(4, 5);
          final zoomedCenter = game.boardCellCenter(cell);
          expect(zoomedCenter, const Offset(210, 230));
          expect(
            (await pixelAt(game, zoomedCenter))[0],
            greaterThan(0x80),
            reason: 'tinted white ground marker (~0x9E) under the zoomed cell',
          );

          // At fit the same canvas point is black ground: the bright paint
          // only sits there because renderTree drew the ground under D.
          game.resetBoardCamera();
          expect(
            (await pixelAt(game, zoomedCenter))[0],
            lessThan(0x40),
            reason: 'fitted marker is at (195,245), not (210,230)',
          );
        },
      );

      test(
        'first frame after a mid-wave shrink covers ground at extreme pan',
        () async {
          // Resize against the old viewport (which extends past the
          // shrunk canvas) at a pan limit used to leave the transformed
          // ground short of the new canvas edge for the frame before
          // MissionChrome reports the new viewport post-paint.
          final game = zoomedGame(2.5);
          game.panBoardCamera(const Offset(-1000, -1000));
          expect(game.boardCamera.pan.dx, lessThan(0));
          game.startWave();
          game.update(.01);
          game.processLifecycleEvents();

          game.onGameResize(Vector2(100, 500));
          // Render immediately: no setBoardViewport call yet, so this is
          // the first painted frame after the shrink. Probes sit outside
          // the (contained) viewport clip, so only the ground can cover
          // them (fallback paint: opaque, blue > red; a gap is clear).
          final recorder = PictureRecorder();
          game.renderTree(Canvas(recorder));
          final picture = recorder.endRecording();
          final frame = await picture.toImage(100, 500);
          final data = await frame.toByteData(format: ImageByteFormat.rawRgba);
          picture.dispose();
          frame.dispose();
          for (final (x, y) in const [
            (2, 2),
            (97, 2),
            (2, 497),
            (97, 497),
            (2, 250),
            (97, 250),
          ]) {
            final index = (y * 100 + x) * 4;
            expect(
              data!.getUint8(index + 3),
              0xFF,
              reason: 'ground must cover ($x,$y) on the first frame',
            );
            expect(
              data.getUint8(index + 2),
              greaterThan(data.getUint8(index)),
              reason: 'fallback ground (not a gap) at ($x,$y)',
            );
          }
        },
      );

      test('visible cells hit and hidden cells are rejected', () {
        final game = zoomedGame(2);
        expect(game.boardZoom, 2);
        var visibleCount = 0;
        for (var row = 0; row < BoardLayout.rows; row++) {
          for (var column = 0; column < BoardLayout.columns; column++) {
            final cell = GridPosition(column, row);
            final center = game.boardCellCenter(cell);
            if (viewport.contains(center)) {
              visibleCount += 1;
              expect(game.boardCellAt(center), cell, reason: '$cell');
            } else {
              // A hidden board position resolves to no cell at the common
              // conversion every preview/commit/tap path shares.
              expect(game.boardCellAt(center), isNull, reason: '$cell');
            }
          }
        }
        expect(visibleCount, inInclusiveRange(1, 95));

        // A tap on a hidden cell center neither selects nor dismisses.
        game.handleBoardTap(game.boardCellCenter(const GridPosition(0, 0)));
        expect(game.snapshot.selectedCell, isNull);
        expect(game.snapshot.selectedTower, isNull);
      });

      test('member and enemy hits follow the visible board', () {
        final game = zoomedGame(2);
        const memberCell = GridPosition(3, 5);
        game.handleBoardTap(game.boardCellCenter(memberCell));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.update(0);
        game.processLifecycleEvents();
        expect(game.children.whereType<TowerComponent>(), hasLength(1));

        game.handleBoardTap(game.boardCellCenter(memberCell));
        expect(game.snapshot.selectedTower?.position, memberCell);

        // Fit preserves the member selection; re-zooming keeps it tappable.
        game.resetBoardCamera();
        expect(game.snapshot.selectedTower?.position, memberCell);
        game.zoomBoardCameraAt(
          oldFocalPoint: viewportCenter,
          newFocalPoint: viewportCenter,
          scaleFactor: 2,
        );
        game.handleBoardTap(game.boardCellCenter(memberCell));
        expect(game.snapshot.selectedTower?.position, memberCell);

        // Enemy hit radius keeps its minimum screen size at 2x: a tap 20px
        // from the displayed center still lands (radius is 19.8 board units
        // = 26.4px on screen at effective 4/3).
        game.startWave();
        game.update(.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().first;
        // Pan the entry path row into the visible viewport (the spawn cell
        // itself is off-view at the centered 2x pan).
        game.panBoardCamera(const Offset(60, 120));
        final scale =
            (game.boardCellCenter(const GridPosition(1, 0)).dx -
                game.boardCellCenter(const GridPosition(0, 0)).dx) /
            45;
        final boardCenter00 = BoardLayout.cellCenter(
          const GridPosition(0, 0),
          cellSize: 45,
          boardOrigin: Offset.zero,
        );
        final translation =
            game.boardCellCenter(const GridPosition(0, 0)) -
            boardCenter00 * scale;
        final display = enemy.position.toOffset() * scale + translation;
        game.handleBoardTap(display + const Offset(20, 0));
        expect(game.inspectedEnemyId, enemy.enemyId);

        // A hidden tap (outside the viewport at zoom) does not clear the
        // live-wave inspection either.
        game.handleBoardTap(const Offset(2, 2));
        expect(game.inspectedEnemyId, enemy.enemyId);

        // At 1.1x the radius-derived distance is ~14.5px, below the 24px
        // minimum, so a 20px tap lands only through that minimum.
        game.resetBoardCamera();
        game.zoomBoardCameraAt(
          oldFocalPoint: viewportCenter,
          newFocalPoint: viewportCenter,
          scaleFactor: 1.1,
        );
        game.panBoardCamera(const Offset(60, 120));
        final scale11 =
            (game.boardCellCenter(const GridPosition(1, 0)).dx -
                game.boardCellCenter(const GridPosition(0, 0)).dx) /
            45;
        final translation11 =
            game.boardCellCenter(const GridPosition(0, 0)) -
            boardCenter00 * scale11;
        final display11 = enemy.position.toOffset() * scale11 + translation11;
        game.handleBoardTap(display11 + const Offset(20, 0));
        expect(game.inspectedEnemyId, enemy.enemyId);
      });

      test('fully clipped enemy does not steal zoomed taps', () {
        final game = zoomedGame(2);
        game.startWave();
        game.update(.01);
        game.processLifecycleEvents();
        // Pan the entry path so the first enemy's sprite ends just
        // outside the viewport's left edge (x=20) while its touch
        // radius still reaches in: the tap at x=20.2 must fall through
        // to board-cell handling instead of inspecting the enemy.
        game.panBoardCamera(const Offset(24, 120));
        game.handleBoardTap(const Offset(20.2, 110));
        expect(game.inspectedEnemyId, isNull);
      });

      test('placement preview and commit map to visible cells only', () {
        final game = zoomedGame(2);
        final goldBefore = game.snapshot.gold;
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.cryo));
        game.updateTowerPlacementPreview(
          game.boardCellCenter(const GridPosition(4, 5)),
        );
        expect(game.placementPreview.cell, const GridPosition(4, 5));
        expect(game.placementPreview.allowed, isTrue);

        game.updateTowerPlacementPreview(
          game.boardCellCenter(const GridPosition(0, 0)),
        );
        expect(game.placementPreview.cell, isNull);

        // Committing at a hidden release cancels — never a blind placement.
        game.commitTowerPlacementPreview(
          game.boardCellCenter(const GridPosition(0, 0)),
        );
        game.update(0);
        game.processLifecycleEvents();
        expect(game.children.whereType<TowerComponent>(), isEmpty);
        expect(game.snapshot.gold, goldBefore);

        game.beginTowerPlacementPreview(testCharacterFor(TowerType.cryo));
        game.commitTowerPlacementPreview(
          game.boardCellCenter(const GridPosition(4, 5)),
        );
        game.update(0);
        game.processLifecycleEvents();
        expect(game.children.whereType<TowerComponent>(), hasLength(1));
      });

      test('pan and pinch close the member menu but keep empty selection', () {
        final game = zoomedGame(2);
        const cell = GridPosition(2, 3);
        game.handleBoardTap(game.boardCellCenter(cell));
        expect(game.snapshot.selectedCell, cell);

        game.panBoardCamera(const Offset(30, 20));
        expect(game.snapshot.selectedCell, cell);
        game.zoomBoardCameraAt(
          oldFocalPoint: viewportCenter,
          newFocalPoint: viewportCenter,
          scaleFactor: 1.1,
        );
        expect(game.snapshot.selectedCell, cell);
        expect(game.snapshot.selectedTower, isNull);

        game.placeTower(testCharacterFor(TowerType.laser));
        game.handleBoardTap(game.boardCellCenter(cell));
        expect(game.snapshot.selectedTower?.position, cell);
        game.panBoardCamera(const Offset(20, 0));
        expect(game.snapshot.selectedTower, isNull);
        expect(game.snapshot.selectedCell, isNull);

        game.handleBoardTap(game.boardCellCenter(cell));
        expect(game.snapshot.selectedTower?.position, cell);
        game.zoomBoardCameraAt(
          oldFocalPoint: viewportCenter,
          newFocalPoint: viewportCenter,
          scaleFactor: 1.2,
        );
        expect(game.snapshot.selectedTower, isNull);
      });

      test('restart resets, waves and resize preserve the clamped zoom', () {
        final fresh = OrionDefenseGame(squad: testGameSquad);
        expect(fresh.boardZoom, 1);
        expect(fresh.isBoardZoomed, isFalse);

        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(360, 640));
        game.setBoardViewport(viewport);
        const memberCell = GridPosition(3, 5);
        game.handleBoardTap(game.boardCellCenter(memberCell));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.update(0);
        game.processLifecycleEvents();
        final tower = game.children.whereType<TowerComponent>().single;
        final towerPosition = tower.position.clone();
        final towerRadius = tower.radius;
        final towerRange = tower.stats.range;

        game.zoomBoardCameraAt(
          oldFocalPoint: viewportCenter,
          newFocalPoint: viewportCenter,
          scaleFactor: 2.5,
        );
        game.panBoardCamera(const Offset(1000, 1000));
        expect(game.boardZoom, 2.5);
        // Simulation geometry is untouched by camera motion.
        expect(tower.position, towerPosition);
        expect(tower.radius, towerRadius);
        expect(tower.stats.range, towerRange);

        game.startWave();
        expect(game.boardZoom, 2.5);
        game.update(.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().first;
        final enemyPosition = enemy.position.clone();

        // A live-wave resize recomputes only presentation from the frozen
        // board geometry and reported viewport.
        game.onGameResize(Vector2(300, 700));
        expect(tower.position, towerPosition);
        expect(enemy.position, enemyPosition);
        const smallerViewport = Rect.fromLTWH(20, 80, 160, 180);
        game.setBoardViewport(smallerViewport);
        expect(tower.position, towerPosition);
        expect(enemy.position, enemyPosition);
        expect(game.boardZoom, 2.5);
        expect(
          game.boardCamera,
          game.boardCamera.reclamp(
            board: const Rect.fromLTWH(0, 0, 360, 540),
            viewport: smallerViewport,
          ),
        );

        game.restart();
        expect(game.boardZoom, 1);
        expect(game.isBoardZoomed, isFalse);
        expect(game.cameraNotifier.value.camera, game.boardCamera);
      });

      test('pure camera motion publishes no snapshot; bad factors ignored', () {
        final game = zoomedGame(1);
        final before = game.snapshot;
        var notifications = 0;
        void listener() => notifications += 1;
        game.cameraNotifier.addListener(listener);
        addTearDown(() => game.cameraNotifier.removeListener(listener));

        game.zoomBoardCameraAt(
          oldFocalPoint: viewportCenter,
          newFocalPoint: viewportCenter,
          scaleFactor: 2,
        );
        expect(game.boardZoom, 2);
        expect(notifications, 1);
        expect(identical(game.snapshot, before), isTrue);

        for (final bad in [0.0, -1.0, double.nan, double.infinity]) {
          final cameraBefore = game.boardCamera;
          game.zoomBoardCameraAt(
            oldFocalPoint: viewportCenter,
            newFocalPoint: viewportCenter,
            scaleFactor: bad,
          );
          expect(game.boardCamera, cameraBefore, reason: 'factor $bad');
        }
        expect(notifications, 1);
        expect(identical(game.snapshot, before), isTrue);
      });
    });

    test('viewport bounds propagate to spawned and live enemies', () {
      // Wave-8 bosses spawn on the top path row and paint their name label
      // above the overlay stack; the label must know the board viewport's
      // top edge (the chrome boundary) at spawn time and on every
      // viewport change, or it renders under the HUD/Modules chrome. The
      // bottom edge is the paired bound: the command dock overlays it, so
      // a clamp pushed too far down would park the stack under the dock.
      final game = OrionDefenseGame(squad: testGameSquad);
      game.onGameResize(Vector2(360, 640));
      game.setBoardViewport(const Rect.fromLTWH(20, 80, 320, 360));
      game.startWave();
      game.update(.01);
      game.processLifecycleEvents();
      final enemies = game.children.whereType<EnemyComponent>().toList();
      expect(enemies, isNotEmpty);
      for (final enemy in enemies) {
        expect(
          enemy.screenViewport,
          const Rect.fromLTWH(20, 80, 320, 360),
          reason: 'enemies spawned with a viewport set must carry it',
        );
      }

      game.setBoardViewport(const Rect.fromLTWH(20, 110, 320, 360));
      for (final enemy in enemies) {
        expect(
          enemy.screenViewport,
          const Rect.fromLTWH(20, 110, 320, 360),
          reason:
              'live enemies must follow viewport changes (Modules chip '
              'expansion/collapse moves the top edge mid-wave)',
        );
      }

      // A live-wave canvas resize re-derives the effective viewport from
      // the last reported rect (intersected with the new canvas) and
      // pushes it to live enemies before the next frame renders.
      game.onGameResize(Vector2(360, 400));
      for (final enemy in enemies) {
        expect(
          enemy.screenViewport,
          const Rect.fromLTWH(20, 110, 320, 290),
          reason:
              'live enemies must follow resize-derived effective '
              'viewport changes, not only chrome reports',
        );
      }
    });

    test('canvas regrowth restores the reported viewport', () {
      final game = OrionDefenseGame(squad: testGameSquad);
      game.onGameResize(Vector2(360, 640));
      game.setBoardViewport(const Rect.fromLTWH(20, 80, 320, 360));
      game.zoomBoardCameraAt(
        oldFocalPoint: const Offset(180, 260),
        newFocalPoint: const Offset(180, 260),
        scaleFactor: 2,
      );
      expect(game.boardZoom, 2);

      // The effective viewport clamps to the shrunken canvas...
      game.onGameResize(Vector2(360, 400));
      expect(game.boardViewportRect, const Rect.fromLTWH(20, 80, 320, 320));

      // ...and regrowth restores the full reported rect (the clamp is
      // derived, never destructive), keeping the zoom.
      game.onGameResize(Vector2(360, 640));
      expect(game.boardViewportRect, const Rect.fromLTWH(20, 80, 320, 360));
      expect(game.boardZoom, 2);
    });

    test('viewport outside the canvas falls back without admitting input', () {
      final game = OrionDefenseGame(squad: testGameSquad);
      game.onGameResize(Vector2(360, 640));
      // Chrome forced a viewport entirely below a shrunken canvas: the
      // game renders against the canvas fallback (ground coverage stays
      // contained) but admits no camera input against it.
      game.setBoardViewport(const Rect.fromLTWH(8, 700, 344, 100));
      expect(game.boardViewportRect, const Rect.fromLTWH(0, 0, 360, 640));
      expect(game.boardViewportContains(const Offset(180, 320)), isFalse);

      game.setBoardViewport(const Rect.fromLTWH(20, 80, 320, 360));
      expect(game.boardViewportContains(const Offset(180, 260)), isTrue);
    });

    test('unexposed viewport fallback rejects zoomed board mapping', () {
      final game = OrionDefenseGame(squad: testGameSquad);
      game.onGameResize(Vector2(360, 640));
      game.setBoardViewport(const Rect.fromLTWH(20, 80, 320, 360));
      game.zoomBoardCameraAt(
        oldFocalPoint: const Offset(180, 260),
        newFocalPoint: const Offset(180, 260),
        scaleFactor: 2,
      );
      expect(game.boardZoom, 2);
      game.setBoardViewport(const Rect.fromLTWH(8, 700, 344, 100));
      expect(game.boardViewportRect, const Rect.fromLTWH(0, 0, 360, 640));
      expect(game.boardZoom, 2);
      const cell = GridPosition(4, 5);
      final center = game.boardCellCenter(cell);
      expect(game.boardViewportContains(center), isFalse);
      // The fallback viewport is the full canvas, so a raw rect check
      // would still map this point onto the cell; the exposed guard
      // must reject it for preview/commit and tap handling alike.
      expect(game.boardCellAt(center), isNull);
      game.handleBoardTap(center);
      expect(game.snapshot.selectedCell, isNull);
      expect(game.snapshot.selectedTower, isNull);
    });

    test('adjacent members keep their own cells at the compact transform', () {
      // Real 320x568 compact geometry (residual probe, 2026-11-28): the
      // board viewport squeezed between the mission HUD and the command
      // dock renders the 8x12 board at ~0.43 scale. Deployed members must
      // keep the approved board-relative proportion (1.0-1.4 cells, the
      // reference sheet's 56/48/40px rows on the 40px cell) so vertically
      // adjacent LEGAL placements never cover each other's sockets, and
      // taps on the standing area must resolve to the member's own cell.
      final game = OrionDefenseGame(squad: testGameSquad);
      game.onGameResize(Vector2(320, 568));
      const viewport = Rect.fromLTRB(8, 210, 312, 416); // 206px tall
      game.setBoardViewport(viewport);
      const upper = GridPosition(0, 5);
      const lower = GridPosition(0, 6);
      game.handleBoardTap(game.boardCellCenter(upper));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.handleBoardTap(game.boardCellCenter(lower));
      game.placeTower(testCharacterFor(TowerType.cryo));
      game.update(0);
      game.processLifecycleEvents();

      final towers = game.children.whereType<TowerComponent>().toList()
        ..sort((a, b) => a.position.y.compareTo(b.position.y));
      expect(towers, hasLength(2));

      final screenCell =
          (game.boardCellCenter(lower).dy - game.boardCellCenter(upper).dy)
              .abs();
      final scale = screenCell / 40; // one board cell is 40 units
      final radius = towers.first.radius;

      // Socket rings (the members' standing markers) never overlap each
      // other, and every ring point taps back to the member's own cell.
      Rect ringRect(TowerComponent tower) {
        final center = game.boardCellCenter(tower.placedTower.position);
        return Rect.fromCenter(
          center: center,
          width: 2.6 * radius * scale,
          height: 1.3 * radius * scale,
        );
      }

      final upperRing = ringRect(towers[0]);
      final lowerRing = ringRect(towers[1]);
      expect(
        upperRing.overlaps(lowerRing),
        isFalse,
        reason: 'adjacent legal members must keep separate standing areas',
      );
      for (final tower in towers) {
        final cell = tower.placedTower.position;
        final ring = ringRect(tower);
        for (final point in [
          ring.center,
          ring.topLeft,
          ring.topRight,
          ring.bottomLeft,
          ring.bottomRight,
        ]) {
          expect(
            game.boardCellAt(point),
            cell,
            reason: 'a tap on the standing area of $cell must stay on $cell',
          );
        }
      }
    });

    testWidgets('adjacent members at the real Modules build layout with LOADED '
        'shipped art: production touch selection, honest head overhang, '
        'rendered markers', (tester) async {
      // The round-3 version of this test never awaited game.onLoad, so
      // its "real chibi art / marker" frames actually rendered the
      // fallback circles and fallback markers (final-review round 4).
      // This regression awaits the real load — the shipped sprites are
      // what is measured — and drives selection through the production
      // handleBoardTap path into the snapshot's selected-tower/cell
      // state (the state the radial chrome reads), including body vs
      // socket vs overhang taps.
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadRealFonts(withMaterialIcons: false);
      final viewports = <Rect>[];
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: orionThemeData,
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: MissionChrome(
                    snapshot: commandDeckSnapshot(
                      nextWavePreview: commandDeckPreview(),
                      acquiredRunModules: const [RunModuleId.heavyCaliber],
                    ),
                    onBoardTapIntercept: (_) => false,
                    onWorldMap: () {},
                    onStartWave: () {},
                    onTogglePause: () {},
                    onSpeedSelected: (_) {},
                    onToggleAutoStart: () {},
                    onPlaceTower: (_) {},
                    onUpgrade: () {},
                    onTargetingChanged: (_) {},
                    onSell: () {},
                    onBoardViewportChanged: viewports.add,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final viewport = viewports.last;
      expect(viewport.isEmpty, isFalse);

      await tester.runAsync(() async {
        Future<ByteData> finishPicture(PictureRecorder recorder) async {
          final picture = recorder.endRecording();
          Image? image;
          try {
            image = await picture.toImage(320, 568);
            final data = await image.toByteData(
              format: ImageByteFormat.rawRgba,
            );
            return data!;
          } finally {
            image?.dispose();
            picture.dispose();
          }
        }

        Future<ByteData> frame(OrionDefenseGame game) async {
          final recorder = PictureRecorder();
          game.renderTree(Canvas(recorder));
          return finishPicture(recorder);
        }

        Future<OrionDefenseGame> gameWith(
          List<(GridPosition, Character)> deploys, {
          required bool loaded,
        }) async {
          final squadMembers = deploys.map((deploy) => deploy.$2).toSet();
          final game = OrionDefenseGame(
            squad: testSquadOf(
              squadMembers.isEmpty ? {Character.haruto} : squadMembers,
            ),
          );
          _addMountedGameTeardown(game);
          game.onGameResize(Vector2(320, 568));
          // Mounted roots enqueue component adds/removals like production;
          // unmounted fixture removal skips the board's onRemove cleanup.
          // ignore: invalid_use_of_internal_member
          game.setMounted();
          // The shipped sheets and squad chibis: without this await the
          // frames below render the fallback circles (the round-3 gap).
          if (loaded) {
            await game.onLoad();
          }
          game.processLifecycleEvents();
          game.setBoardViewport(viewport);
          for (final (cell, member) in deploys) {
            game.handleBoardTap(game.boardCellCenter(cell));
            game.placeTower(member);
          }
          game.update(0);
          game.processLifecycleEvents();
          // Deselect so no selection ring lands in any frame.
          game.handleBoardTap(const Offset(4, 560));
          // The marker-shadow bake is asynchronous; force it to complete
          // so every frame renders the fully settled board.
          final boards = game.children.whereType<BoardComponent>().toList();
          for (final board in boards) {
            await board.ensureMarkerShadows();
          }
          return game;
        }

        const upper = GridPosition(1, 5);
        const lower = GridPosition(1, 6);
        final emptyGame = await gameWith(const [], loaded: true);
        final fallbackGame = await gameWith(const [], loaded: false);
        final upperGame = await gameWith(const [
          (upper, Character.haruto),
        ], loaded: true);
        final lowerGame = await gameWith(const [
          (lower, Character.mio),
        ], loaded: true);
        final bothGame = await gameWith(const [
          (upper, Character.haruto),
          (lower, Character.mio),
        ], loaded: true);

        // Loaded-art preconditions: the deployed members carry the
        // shipped chibi sprites and the board renders the shipped
        // marker sprites — not the fallback circle path the round-3
        // fixture actually exercised.
        final bothTowers =
            bothGame.children.whereType<TowerComponent>().toList()
              ..sort((a, b) => a.position.y.compareTo(b.position.y));
        expect(bothTowers, hasLength(2));
        for (final tower in bothTowers) {
          expect(
            tower.chibiSprite,
            isNotNull,
            reason:
                '${tower.placedTower.character.name} must render the '
                'shipped chibi after onLoad, not the fallback socket',
          );
        }
        expect(
          bothGame.children.whereType<BoardComponent>().first.spriteSheet,
          isNotNull,
          reason: 'the board must render the shipped marker sprites',
        );

        final emptyFrame = await frame(emptyGame);
        final fallbackFrame = await frame(fallbackGame);
        final upperFrame = await frame(upperGame);
        final lowerFrame = await frame(lowerGame);
        final bothFrame = await frame(bothGame);

        final screenPitch =
            (emptyGame.boardCellCenter(lower).dy -
                    emptyGame.boardCellCenter(upper).dy)
                .abs();
        expect(screenPitch, greaterThan(0));

        // Affine board transform derived from the game's OWN public mapping
        // (screen = board * scale + translation, probed via boardCellCenter).
        // Every direct element raster below renders through this verified
        // transform, so its pixels are comparable with the game frames.
        const fixtureSize = Size(320, 568);
        final fixtureCellSize = (fixtureSize.width / BoardLayout.columns)
            .clamp(0, fixtureSize.height / BoardLayout.rows)
            .toDouble();
        final boardScale = screenPitch / fixtureCellSize;
        final boardTranslation =
            emptyGame.boardCellCenter(const GridPosition(0, 0)) -
            Offset(fixtureCellSize / 2, fixtureCellSize / 2) * boardScale;
        final farProbe = emptyGame.boardCellCenter(const GridPosition(7, 10));
        final farPredicted = Offset(
          7.5 * fixtureCellSize * boardScale + boardTranslation.dx,
          10.5 * fixtureCellSize * boardScale + boardTranslation.dy,
        );
        expect(
          (farProbe - farPredicted).distance,
          lessThan(0.01),
          reason:
              'the derived transform must reproduce the game\'s own '
              'mapping at an independent probe (both axes)',
        );

        Future<Set<int>> rasterShape(void Function(Canvas) paint) async {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder);
          paint(canvas);
          final data = await finishPicture(recorder);
          final pixels = <int>{};
          for (var i = 0; i < 320 * 568; i++) {
            if (data.getUint8(i * 4 + 3) > 8) pixels.add(i);
          }
          return pixels;
        }

        // Chibi-only and ring-only shapes: the EXACT paints
        // TowerComponent.render performs, rendered alone on a transparent
        // canvas through the verified transform. These isolate the member's
        // chibi paint from its socket ring (and from markers/backdrop).
        Future<Set<int>> chibiShapeFor(OrionDefenseGame game) async {
          final towers = game.children.whereType<TowerComponent>().toList()
            ..sort((a, b) => a.position.y.compareTo(b.position.y));
          final tower = towers.first;
          expect(
            tower.chibiSprite,
            isNotNull,
            reason: 'the chibi-only raster needs the loaded sprite',
          );
          return rasterShape((canvas) {
            canvas.translate(
              boardTranslation.dx +
                  (tower.position.x - tower.radius) * boardScale,
              boardTranslation.dy +
                  (tower.position.y - tower.radius) * boardScale,
            );
            canvas.scale(boardScale);
            // The same sprite render call TowerComponent.render makes.
            tower.chibiSprite!.render(
              canvas,
              position: Vector2(tower.radius, tower.radius),
              size: Vector2.all(tower.drawSize),
              anchor: Anchor.bottomCenter,
              overridePaint: Paint()..filterQuality = FilterQuality.medium,
            );
          });
        }

        // REAL RING PAINTS (round-6 rigor): the synthetic filled oval is
        // replaced by the two paints TowerComponent.render actually draws —
        // the 2.2-unit stroke riding the oval edge (which extends ~1.1 board
        // units OUTSIDE the oval path, where a filled oval has no ink) and
        // the alpha-0.22 glow fill inside it. Stroke and glow are rastered
        // separately so the stroke-clear and obscuration checks use the
        // actual stroke band.
        Future<Set<int>> ringPaintShapeFor(
          OrionDefenseGame game,
          Paint paint,
        ) async {
          final towers = game.children.whereType<TowerComponent>().toList()
            ..sort((a, b) => a.position.y.compareTo(b.position.y));
          final tower = towers.first;
          return rasterShape((canvas) {
            canvas.translate(
              boardTranslation.dx +
                  (tower.position.x - tower.radius) * boardScale,
              boardTranslation.dy +
                  (tower.position.y - tower.radius) * boardScale,
            );
            canvas.scale(boardScale);
            // The same oval geometry and paints TowerComponent.render draws
            // (0x38 = 22% of 255, the glow fill's alpha).
            canvas.drawOval(
              Rect.fromCenter(
                center: Offset(tower.radius, tower.radius),
                width: tower.radius * 2.6,
                height: tower.radius * 1.3,
              ),
              paint,
            );
          });
        }

        final upperChibiShape = await chibiShapeFor(upperGame);
        final lowerChibiShape = await chibiShapeFor(lowerGame);
        final upperRingStrokeShape = await ringPaintShapeFor(
          upperGame,
          Paint()
            ..color = const Color(0xFFFFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
        final upperRingGlowShape = await ringPaintShapeFor(
          upperGame,
          Paint()..color = const Color(0x38FFFFFF),
        );
        final lowerRingStrokeShape = await ringPaintShapeFor(
          lowerGame,
          Paint()
            ..color = const Color(0xFFFFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        );
        final lowerRingGlowShape = await ringPaintShapeFor(
          lowerGame,
          Paint()..color = const Color(0x38FFFFFF),
        );
        // The member's full ring footprint: stroke band ∪ glow fill — the
        // exclusion shape for body-core taps and the attribution shape for
        // the member's own paint.
        final upperRingShape = upperRingStrokeShape.union(upperRingGlowShape);
        final lowerRingShape = lowerRingStrokeShape.union(lowerRingGlowShape);
        expect(
          upperChibiShape.length,
          greaterThan(60),
          reason:
              'the shipped chibi must have painted coverage at this scale '
              '(${upperChibiShape.length} px) — an empty shape means the '
              'sprite never rendered',
        );

        // Per-member painted-pixel sets: pixels that differ from the
        // empty board (shipped chibi art + socket ring at the real
        // scale). THRESHOLDED: RGB deltas of 1–2 levels per channel are
        // tolerated so antialiasing rounding cannot flood the sets; the
        // parity claims below use the byte-exact comparator instead.
        Set<int> diffPixels(ByteData base, ByteData other) {
          final pixels = <int>{};
          for (var i = 0; i < 320 * 568; i++) {
            if (base.getUint8(i * 4 + 3) != other.getUint8(i * 4 + 3) ||
                (base.getUint8(i * 4) - other.getUint8(i * 4)).abs() > 2 ||
                (base.getUint8(i * 4 + 1) - other.getUint8(i * 4 + 1)).abs() >
                    2 ||
                (base.getUint8(i * 4 + 2) - other.getUint8(i * 4 + 2)).abs() >
                    2) {
              pixels.add(i);
            }
          }
          return pixels;
        }

        // BYTE-EXACT comparator (round-8 rigor): any nonzero delta on any
        // channel counts. A production drift as small as one color level
        // (e.g. the +2/255 stroke-red mutation, which measured 25 differing
        // bytes — every one of them inside the old comparator's ±2 tolerance)
        // must fail the parity claims instead of passing them vacuously.
        Set<int> exactDiffPixels(ByteData base, ByteData other) {
          final pixels = <int>{};
          for (var i = 0; i < 320 * 568; i++) {
            for (var c = 0; c < 4; c++) {
              if (base.getUint8(i * 4 + c) != other.getUint8(i * 4 + c)) {
                pixels.add(i);
                break;
              }
            }
          }
          return pixels;
        }

        final upperPixels = diffPixels(emptyFrame, upperFrame);
        final lowerPixels = diffPixels(emptyFrame, lowerFrame);
        final bothPixels = diffPixels(emptyFrame, bothFrame);

        // Load guard: the sheet-less control must genuinely render a
        // different board (road tiles vs flat paint) — if the shipped
        // sheets silently failed to load, the loaded frames would equal
        // this fallback and every loaded-art claim below would be void.
        // This is a coarse canary; the isolated marker diff below is the
        // per-marker paint proof.
        expect(
          diffPixels(fallbackFrame, emptyFrame).length,
          greaterThan(500),
          reason:
              'the loaded board must paint the shipped road/marker art, '
              'not the sheet-less fallback',
        );

        expect(
          upperPixels.length,
          greaterThan(40),
          reason:
              'the shipped chibi art must be visibly painted at the '
              'compact scale',
        );
        expect(lowerPixels.length, greaterThan(40));
        expect(bothPixels, containsAll(upperPixels));
        expect(bothPixels, containsAll(lowerPixels));

        // CHIBI ISOLATION (round-5 rigor): the member's diff-vs-empty set
        // alone cannot distinguish "chibi painted" from "only the socket
        // ring painted" — the ring alone clears the old >40 bound (mutation:
        // chibi suppressed still measured 56 px). These assertions compare
        // the member set against the chibi-only and ring-only rasters so a
        // missing chibi paint fails:
        // - most of the chibi-only shape must actually be painted by the
        //   member (measured 1.00; chibi-suppressed mutation measured 0.12);
        // - almost everything the member paints must be explained by its
        //   own chibi or its own ring — nothing may leak in from markers,
        //   road or backdrop (measured ~9% AA residue; mutation 43%);
        // - the chibi must visibly paint inside its own cell (measured
        //   38/36 px), not only above it.
        int pixelsInBoth(Set<int> a, Set<int> b) {
          final small = a.length <= b.length ? a : b;
          final big = identical(small, a) ? b : a;
          return small.where(big.contains).length;
        }

        final upperChibiCovered = pixelsInBoth(upperPixels, upperChibiShape);
        final lowerChibiCovered = pixelsInBoth(lowerPixels, lowerChibiShape);
        expect(
          upperChibiCovered / upperChibiShape.length,
          greaterThan(0.6),
          reason:
              'the shipped chibi must actually be painted by the member '
              'frame (${(upperChibiCovered / upperChibiShape.length).toStringAsFixed(2)} of the '
              'chibi-only shape covered) — a socket-only render would sit '
              'near the 0.12 the suppressed-chibi mutation measures',
        );
        expect(
          lowerChibiCovered / lowerChibiShape.length,
          greaterThan(0.6),
          reason:
              'the shipped chibi must actually be painted by the member '
              'frame (${(lowerChibiCovered / lowerChibiShape.length).toStringAsFixed(2)} of the '
              'chibi-only shape covered)',
        );
        final upperUnexplained = upperPixels
            .where((p) => !upperChibiShape.contains(p))
            .where((p) => !upperRingShape.contains(p))
            .length;
        final lowerUnexplained = lowerPixels
            .where((p) => !lowerChibiShape.contains(p))
            .where((p) => !lowerRingShape.contains(p))
            .length;
        expect(
          upperUnexplained / upperPixels.length,
          lessThan(0.2),
          reason:
              'everything the member paints must be its own chibi or its '
              'own socket ring (unexplained share ${(upperUnexplained / upperPixels.length).toStringAsFixed(2)}, '
              'measured AA residue ~0.09; markers/backdrop leaking in would '
              'push this up, as the 0.43 mutation shows)',
        );
        expect(
          lowerUnexplained / lowerPixels.length,
          lessThan(0.2),
          reason:
              'everything the member paints must be its own chibi or its '
              'own socket ring (unexplained share ${(lowerUnexplained / lowerPixels.length).toStringAsFixed(2)})',
        );
        Rect ownCellRect(GridPosition cell) => Rect.fromCenter(
          center: emptyGame.boardCellCenter(cell),
          width: screenPitch,
          height: screenPitch,
        );
        int pixelsInRect(Set<int> pixels, Rect rect) => pixels
            .where((p) => rect.contains(Offset(p % 320 + 0.5, p ~/ 320 + 0.5)))
            .length;
        expect(
          pixelsInRect(upperChibiShape, ownCellRect(upper)),
          greaterThan(24),
          reason:
              'the shipped chibi must visibly paint inside its own cell '
              '(measured 38 px at this pitch), not only in the overhang '
              'band above',
        );
        expect(
          pixelsInRect(lowerChibiShape, ownCellRect(lower)),
          greaterThan(24),
          reason:
              'the shipped chibi must visibly paint inside its own cell '
              '(measured 36 px at this pitch)',
        );

        int topRow(Set<int> pixels) =>
            pixels.map((p) => p ~/ 320).reduce(math.min);
        int bottomRow(Set<int> pixels) =>
            pixels.map((p) => p ~/ 320).reduce(math.max);

        final upperCenterY = bothGame.boardCellCenter(upper).dy;
        final upperBandTop = upperCenterY - screenPitch / 2;
        final upperArt = topRow(upperPixels);

        // Approved board-relative proportion at this layout: the art is
        // 1.0-1.4 cells tall (feet on the socket, head overhanging the
        // cell above — the reference sheet's 56/48/40px rows). PAINTED
        // extent runs smaller than the draw extent because the 512px
        // chibi source carries transparent padding; the band keeps the
        // art visible while catching the removed 40px screen floor,
        // which painted ~2.3 cells here.
        final upperExtentCells =
            (bottomRow(upperPixels) - upperArt + 1) / screenPitch;
        // MEASURED with the shipped art: the chibi draw extent is
        // radius*4.2 = 1.176 cells (feet ON the socket center) plus the
        // socket ring below (±0.18 cells) plus antialiasing — the
        // painted member spans ~1.5 cells. The draw PROPORTION itself
        // stays pinned by the computed board-relative test above this
        // one; the band here catches the removed 40px screen floor,
        // which painted ~2.3 cells.
        expect(
          upperExtentCells,
          inExclusiveRange(0.9, 1.6),
          reason:
              'member art painted $upperExtentCells cells tall at the '
              'Modules compact layout (shipped art + ring + AA); the '
              'board-relative draw size stays inside the approved '
              '1.0-1.4-cell band and clearly clear of the old '
              '2.3-cell screen floor',
        );

        // The shipped chibi's feet sit ON the socket with the head
        // overhanging the cell band above BY DESIGN (1.176-cell draw
        // band from the socket: 0.5 cell inside the own band, ~0.68
        // above it — Anchor.bottomCenter). Measured painted overhang is
        // pinned to that design band: visibly present, and far from
        // the old 40px screen floor whose ~2.3-cell sprites overhung
        // ~1.8 cells and buried the row above.
        final upperOverhangRows = upperBandTop - upperArt;
        expect(
          upperOverhangRows,
          inExclusiveRange(0.35 * screenPitch, 1.1 * screenPitch),
          reason:
              'painted head overhang above the own-cell band measured '
              '$upperOverhangRows px at the Modules layout — the '
              'approved feet-on-socket art overhangs the band above '
              'by design, without the old floor\'s burial',
        );

        // Each member's painted pixels inside the OTHER member's socket
        // ring rect: adjacent legal placements keep separate standing
        // areas — the lower member's overhanging head may enter the
        // upper member's CELL BAND but the members' RINGS never overlap
        // each other (measured 0 px both directions at this pitch).
        final towerRadius = bothTowers.first.radius;
        Rect ringRect(GridPosition cell) => Rect.fromCenter(
          center: bothGame.boardCellCenter(cell),
          width: 2.6 * towerRadius * (screenPitch / 40),
          height: 1.3 * towerRadius * (screenPitch / 40),
        );
        final lowerRing = ringRect(lower);
        int pixelsIn(Set<int> pixels, Rect rect) {
          var count = 0;
          for (final pixel in pixels) {
            if (rect.contains(Offset(pixel % 320 + 0.5, pixel ~/ 320 + 0.5))) {
              count++;
            }
          }
          return count;
        }

        expect(
          pixelsIn(upperPixels, lowerRing),
          0,
          reason:
              'the upper member\'s art must not cover the lower '
              'member\'s socket ring (its art extends upward, away '
              'from the cell below)',
        );
        // STROKE-OFF CONTROL OBSCURATION (round-7 rigor, replacing the
        // round-6 any-change-inside-the-mask form): the old measure counted
        // ANY pixel change inside the stroke mask between the solo and
        // composite frames as obscuration — chibi/glow paint inside the
        // mask counted as "stroke", and a change caused by the backdrop
        // shifting under the stroke was indistinguishable from the stroke
        // being covered. The control isolates the stroke's MARGINAL
        // contribution: the exact production member paint sequence (glow →
        // 2.2-unit stroke → chibi) is rendered over the real empty board
        // with and without the stroke, solo and in the two-member
        // composite; a pixel belongs to the stroke only if toggling the
        // stroke alone changes the frame with the rest of the scene held
        // fixed. BYTE-EXACT parity with the real frames (asserted below,
        // measured 0 differing bytes both frames) binds the control to
        // production: a suppressed, re-color-shifted, re-parameterized or
        // re-ordered production stroke fails parity instead of silently
        // re-basing the measure on a fiction. The marginal-contribution
        // sets themselves stay THRESHOLDED (±2/channel tolerance) so AA
        // rounding cannot flood the ink sets.
        Future<ByteData> memberControlFrame(
          List<TowerComponent> members, {
          required bool stroke,
        }) async {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder);
          emptyGame.renderTree(canvas);
          for (final tower in members) {
            canvas.save();
            canvas.translate(
              boardTranslation.dx +
                  (tower.position.x - tower.radius) * boardScale,
              boardTranslation.dy +
                  (tower.position.y - tower.radius) * boardScale,
            );
            canvas.scale(boardScale);
            final ringColor = tower.placedTower.character.rank.orionColor(
              OrionUiTheme.dark,
            );
            final ring = Rect.fromCenter(
              center: Offset(tower.radius, tower.radius),
              width: tower.radius * 2.6,
              height: tower.radius * 1.3,
            );
            canvas.drawOval(
              ring,
              Paint()..color = ringColor.withValues(alpha: 0.22),
            );
            if (stroke) {
              canvas.drawOval(
                ring,
                Paint()
                  ..color = ringColor
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2.2,
              );
            }
            expect(
              tower.chibiSprite,
              isNotNull,
              reason: 'the control frame needs the loaded chibi sprite',
            );
            tower.chibiSprite!.render(
              canvas,
              position: Vector2(tower.radius, tower.radius),
              size: Vector2.all(tower.drawSize),
              anchor: Anchor.bottomCenter,
              overridePaint: Paint()..filterQuality = FilterQuality.medium,
            );
            canvas.restore();
          }
          return finishPicture(recorder);
        }

        // Production render order is child order: the upper-placed member
        // paints first, so its ring paints UNDER the lower member's art.
        final renderOrderTowers = bothGame.children
            .whereType<TowerComponent>()
            .toList();
        expect(renderOrderTowers, hasLength(2));
        expect(
          renderOrderTowers.first.position.y,
          lessThan(renderOrderTowers.last.position.y),
          reason:
              'the control frames must paint in production child order '
              '(the upper-placed member first), matching renderTree',
        );
        final soloStrokeOn = await memberControlFrame([
          renderOrderTowers.first,
        ], stroke: true);
        final soloStrokeOff = await memberControlFrame([
          renderOrderTowers.first,
        ], stroke: false);
        final bothStrokeOn = await memberControlFrame(
          renderOrderTowers,
          stroke: true,
        );
        final bothStrokeOff = await memberControlFrame(
          renderOrderTowers,
          stroke: false,
        );
        expect(
          exactDiffPixels(soloStrokeOn, upperFrame),
          hasLength(0),
          reason:
              'the control\'s with-stroke solo frame must reproduce the '
              'REAL production solo frame BYTE-EXACTLY (zero differing '
              'bytes on any channel; measured 0) — otherwise the '
              'obscuration measure below is attributed to a fiction '
              'instead of the shipped paint sequence (a suppressed, '
              'color-shifted, re-parameterized or re-ordered stroke fails '
              'here; the old ±2/channel comparator let a +2/255 red drift '
              'pass with 25 differing bytes on the table)',
        );
        expect(
          exactDiffPixels(bothStrokeOn, bothFrame),
          hasLength(0),
          reason:
              'the control\'s with-stroke composite frame must reproduce '
              'the REAL two-member frame BYTE-EXACTLY (same production '
              'binding as the solo parity check)',
        );
        final soloStrokeInk = diffPixels(soloStrokeOff, soloStrokeOn);
        final bothStrokeInk = diffPixels(bothStrokeOff, bothStrokeOn);
        final strokeObscured = soloStrokeInk
            .where((p) => !bothStrokeInk.contains(p))
            .length;
        final obscuredFraction =
            strokeObscured / math.max(1, soloStrokeInk.length);
        // The fraction is a THRESHOLDED share (±2/channel tolerance): it
        // attributes the stroke's marginal ink, not byte-exact coverage.
        // PAINT-ORDER CONTROL: with the paint sequence reversed (the
        // lower member first, the upper member — stroke included — last)
        // the whole solo contribution survives. The positive production
        // fraction is therefore attributed to the REAL render order, not
        // to mask arithmetic.
        final onTopStrokeInk = diffPixels(
          await memberControlFrame(
            renderOrderTowers.reversed.toList(),
            stroke: false,
          ),
          await memberControlFrame(
            renderOrderTowers.reversed.toList(),
            stroke: true,
          ),
        );
        final obscuredIfStrokePaintedLast = soloStrokeInk
            .where((p) => !onTopStrokeInk.contains(p))
            .length;
        expect(
          obscuredIfStrokePaintedLast,
          0,
          reason:
              'paint-order sensitivity control: when the upper member '
              'paints LAST its stroke\'s whole solo contribution survives '
              '(measured 0 obscured) — the production fraction below is '
              'the covered share under the real order',
        );
        expect(
          soloStrokeInk.length,
          greaterThan(0),
          reason:
              'the real 2.2-unit stroke must contribute ink when the '
              'member is alone (measured ${soloStrokeInk.length} px); a '
              'zero set would mean the control never exercised the '
              'stroke',
        );
        expect(
          obscuredFraction,
          lessThanOrEqualTo(0.5),
          reason:
              'the covered share must stay a MINORITY of the stroke\'s '
              'own contribution (measured fraction '
              '${obscuredFraction.toStringAsFixed(2)} — most of its band '
              'rides outside the lower member\'s opaque paint at this '
              'pitch); majority coverage must not pass',
        );

        // Production touch selection through the game's own input path:
        // socket taps (cell centers) and body-core taps (visible torso
        // pixels) each select that member's radial state in the
        // snapshot the chrome reads.
        bothGame.handleBoardTap(bothGame.boardCellCenter(upper));
        expect(
          bothGame.snapshot.selectedTower?.character,
          Character.haruto,
          reason:
              'a socket tap on $upper must select Haruto through the '
              'production input path',
        );
        bothGame.handleBoardTap(bothGame.boardCellCenter(lower));
        expect(
          bothGame.snapshot.selectedTower?.character,
          Character.mio,
          reason:
              'a socket tap on $lower must select Mio through the '
              'production input path',
        );
        // BODY-CORE TAPS FROM ACTUAL CHIBI PIXELS (round-5 rigor): the old
        // fixed "center − 0.2·pitch" offset could land on the ring stroke's
        // antialiasing (the old point DOES sit inside the ring shape at this
        // pitch — measured). The tap point is now derived from the chibi-only
        // raster: a painted chibi pixel inside the member's own cell that is
        // NOT part of the ring shape — then the production input path must
        // map it to the member's own cell and select that member.
        Offset chibiBodyPoint(
          Set<int> chibiShape,
          Set<int> ringShape,
          GridPosition own,
        ) {
          final cell = ownCellRect(own);
          final candidates = chibiShape
              .where((p) => !ringShape.contains(p))
              .where(
                (p) => cell.contains(Offset(p % 320 + 0.5, p ~/ 320 + 0.5)),
              )
              .toList();
          expect(
            candidates,
            isNotEmpty,
            reason:
                'the shipped chibi must paint visible body pixels inside '
                '$own clear of the ring stroke',
          );
          final mx =
              candidates.map((p) => p % 320 + 0.5).reduce((a, b) => a + b) /
              candidates.length;
          final my =
              candidates.map((p) => p ~/ 320 + 0.5).reduce((a, b) => a + b) /
              candidates.length;
          var best = candidates.first;
          var bestD = double.infinity;
          for (final p in candidates) {
            final d = math.sqrt(
              math.pow(p % 320 + 0.5 - mx, 2) +
                  math.pow(p ~/ 320 + 0.5 - my, 2),
            );
            if (d < bestD) {
              bestD = d;
              best = p;
            }
          }
          return Offset(best % 320 + 0.5, best ~/ 320 + 0.5);
        }

        final upperBodyCore = chibiBodyPoint(
          upperChibiShape,
          upperRingShape,
          upper,
        );
        expect(
          upperRingStrokeShape.contains(
            upperBodyCore.dy.floor() * 320 + upperBodyCore.dx.floor(),
          ),
          isFalse,
          reason:
              'the derived body point must be clear of the REAL 2.2-unit '
              'ring stroke band (the paint production draws, whose edge '
              'extends outside the oval path) — the old fixed offset was '
              'not, and the old synthetic filled oval never modeled the '
              'stroke outside its edge',
        );
        // VISIBLE IN THE COMPOSITE (round-6 rigor): the tap pixel must show
        // the member's own solo ink in the actual two-member composite —
        // if the lower member\'s paint covered it there, the composite frame
        // would differ from the solo frame at this pixel and the tap would
        // land on the lower member\'s art, not the member being asserted.
        expect(
          diffPixels(
            upperFrame,
            bothFrame,
          ).contains(upperBodyCore.dy.floor() * 320 + upperBodyCore.dx.floor()),
          isFalse,
          reason:
              'the body-core pixel must be visibly the member\'s own ink in '
              'the two-member composite frame (composite == solo ink there), '
              'not covered by the other member\'s paint',
        );
        expect(
          bothPixels.contains(
            upperBodyCore.dy.floor() * 320 + upperBodyCore.dx.floor(),
          ),
          isTrue,
          reason: 'the body-core pixel is painted in the composite frame',
        );
        expect(
          bothGame.boardCellAt(upperBodyCore),
          upper,
          reason: 'the torso pixel must sit inside the member\'s own cell',
        );
        bothGame.handleBoardTap(upperBodyCore);
        expect(
          bothGame.snapshot.selectedTower?.character,
          Character.haruto,
          reason:
              'a tap on Haruto\'s visible body must select Haruto '
              '(production path)',
        );
        final lowerBodyCore = chibiBodyPoint(
          lowerChibiShape,
          lowerRingShape,
          lower,
        );
        expect(
          lowerRingStrokeShape.contains(
            lowerBodyCore.dy.floor() * 320 + lowerBodyCore.dx.floor(),
          ),
          isFalse,
          reason:
              'the derived body point must be clear of the REAL 2.2-unit '
              'ring stroke band',
        );
        expect(
          diffPixels(
            lowerFrame,
            bothFrame,
          ).contains(lowerBodyCore.dy.floor() * 320 + lowerBodyCore.dx.floor()),
          isFalse,
          reason:
              'the lower member\'s body-core pixel must also be visibly its '
              'own ink in the composite frame',
        );
        // DIFFERENT FROM THE EMPTY BOARD IN BOTH FRAMES (round-7 rigor):
        // the composite-agreement check above is vacuous if BOTH frames
        // show bare board at the tap pixel — the pixel must carry the
        // member's own ink in the solo frame AND in the composite frame.
        expect(
          lowerPixels.contains(
            lowerBodyCore.dy.floor() * 320 + lowerBodyCore.dx.floor(),
          ),
          isTrue,
          reason:
              'the body-core pixel must be painted in the member\'s own '
              'solo frame (not bare board) — bare board in both frames '
              'would satisfy the composite-agreement check vacuously',
        );
        expect(
          bothPixels.contains(
            lowerBodyCore.dy.floor() * 320 + lowerBodyCore.dx.floor(),
          ),
          isTrue,
          reason:
              'the body-core pixel must be painted in the composite frame '
              '(not bare board)',
        );
        expect(bothGame.boardCellAt(lowerBodyCore), lower);
        bothGame.handleBoardTap(lowerBodyCore);
        expect(bothGame.snapshot.selectedTower?.character, Character.mio);

        // Honest head-overhang accounting: the shipped art overhangs
        // its own cell band, and those visible head pixels resolve —
        // through the game's own cell mapping — to the cell ABOVE.
        // The cell a tap lands in wins whenever it is open ground or holds
        // another member (so the open cell above a member stays a deploy
        // target, and a member's cell always selects its own member). Only
        // a tap on path or off-board ground falls back to the art under the
        // finger. That is why a tap on Mio's overhanging head, which sits in
        // Haruto's cell, opens Haruto's radial.
        int offCellPixels(Set<int> pixels, GridPosition own) {
          var count = 0;
          for (final pixel in pixels) {
            final point = Offset(pixel % 320 + 0.5, pixel ~/ 320 + 0.5);
            if (bothGame.boardCellAt(point) != own) count++;
          }
          return count;
        }

        final upperOffCell = offCellPixels(upperPixels, upper);
        final lowerOffCell = offCellPixels(lowerPixels, lower);
        // Both members overhang the band above (feet on the socket);
        // the overhang stays a bounded minority of each member's own
        // painted set.
        expect(
          upperOffCell,
          greaterThan(0),
          reason:
              'the upper member\'s head enters the EMPTY (1,4) band '
              'above — measured $upperOffCell painted pixels resolve '
              'there through the game\'s own mapping',
        );
        expect(
          lowerOffCell,
          greaterThan(0),
          reason:
              'the shipped chibi head overhangs the cell band above by '
              'design — measured $lowerOffCell painted pixels resolve '
              'to the upper member\'s cell; claiming every painted '
              'pixel selects its own member would be false',
        );
        expect(
          upperOffCell / upperPixels.length,
          lessThan(0.7),
          reason:
              'the off-cell share follows from the approved '
              'feet-on-socket geometry (~0.68 of 1.5 painted cells '
              'above the band); the removed 40px screen floor painted '
              'a far larger share',
        );
        expect(lowerOffCell / lowerPixels.length, lessThan(0.7));
        Offset firstPixelIn(Set<int> pixels, Rect rect) {
          for (final pixel in pixels) {
            final point = Offset(pixel % 320 + 0.5, pixel ~/ 320 + 0.5);
            if (rect.contains(point)) return point;
          }
          throw StateError('no pixel found in $rect');
        }

        final lowerHeadPoint = firstPixelIn(
          lowerPixels,
          Rect.fromLTWH(0, upperBandTop, 320, upperCenterY - upperBandTop),
        );
        expect(
          bothGame.boardCellAt(lowerHeadPoint),
          upper,
          reason:
              'the lower member\'s overhanging head pixel sits in the '
              'upper member\'s cell band',
        );
        bothGame.handleBoardTap(lowerHeadPoint);
        expect(
          bothGame.snapshot.selectedTower?.character,
          Character.haruto,
          reason:
              'a tap on Mio\'s visible overhanging head lands in the UPPER '
              'member\'s cell, and an occupied cell selects its own member',
        );

        // Markers: ISOLATED marker paint (round-5 rigor). The old
        // loaded-vs-fallback disk diff also changed road tiles and backdrop
        // (measured: 63%/78% of the disk's changed pixels lay OUTSIDE the
        // marker sprite's shape), so a missing marker paint was masked by
        // the road. The control renders the SAME loaded road tiles and
        // backdrop through the same transform with NO marker sheet — the
        // frame diff is then marker paint (sprite + baked shadow) and
        // nothing else: measured 242/298 px inside the two disks and 0
        // outside their inflated shadow halos. If the loaded board failed
        // to paint a marker (it would fall back to the control's own
        // state), the diff collapses to ~0 and these fail.
        final loadedBoard = emptyGame.children
            .whereType<BoardComponent>()
            .first;
        final markerControl = BoardComponent(
          cellSize: loadedBoard.cellSize,
          pathCells: loadedBoard.pathCells,
          spriteSheet: null,
          pathTiles: loadedBoard.pathTiles,
        );
        final controlFrame = await (() async {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder);
          // Same renderTree order as the game: full-bleed backdrop, then
          // the transformed board — otherwise the backdrop difference
          // swamps the diff.
          for (final backdrop
              in emptyGame.children.whereType<BoardBackdropComponent>()) {
            backdrop.renderTree(canvas);
          }
          canvas
            ..translate(boardTranslation.dx, boardTranslation.dy)
            ..scale(boardScale);
          markerControl.render(canvas);
          return finishPicture(recorder);
        })();
        final markerDiff = <int>{};
        for (var i = 0; i < 320 * 568; i++) {
          if (controlFrame.getUint8(i * 4 + 3) !=
                  emptyFrame.getUint8(i * 4 + 3) ||
              (controlFrame.getUint8(i * 4) - emptyFrame.getUint8(i * 4))
                      .abs() >
                  2 ||
              (controlFrame.getUint8(i * 4 + 1) -
                          emptyFrame.getUint8(i * 4 + 1))
                      .abs() >
                  2 ||
              (controlFrame.getUint8(i * 4 + 2) -
                          emptyFrame.getUint8(i * 4 + 2))
                      .abs() >
                  2) {
            markerDiff.add(i);
          }
        }
        Rect markerDisk(GridPosition cell, double radiusUnits) =>
            Rect.fromCircle(
              center: emptyGame.boardCellCenter(cell),
              radius: radiusUnits * screenPitch,
            );
        final spawnDisk = markerDisk(const GridPosition(0, 1), 1.35 / 2);
        final hearthDisk = markerDisk(const GridPosition(7, 10), 1.45 / 2);
        // Shadow halo: sigma 12/16 board units * cellSize/46.75 scale to
        // ~10/13 screen px; inflate generously and require NOTHING outside.
        final spawnHalo = spawnDisk.inflate(14);
        final hearthHalo = hearthDisk.inflate(14);
        int diffIn(Rect rect) => markerDiff
            .where((p) => rect.contains(Offset(p % 320 + 0.5, p ~/ 320 + 0.5)))
            .length;
        expect(
          diffIn(spawnDisk),
          greaterThan(40),
          reason:
              'the spawn marker disk must contain the isolated marker-paint '
              'diff (measured ${diffIn(spawnDisk)} px; a missing marker '
              'paint collapses this to ~0 — the round-3 gap this guards)',
        );
        expect(
          diffIn(hearthDisk),
          greaterThan(40),
          reason:
              'the Hearth marker disk must contain the isolated '
              'marker-paint diff (measured ${diffIn(hearthDisk)} px)',
        );
        final outsideBoth = markerDiff
            .where(
              (p) => !spawnHalo.contains(Offset(p % 320 + 0.5, p ~/ 320 + 0.5)),
            )
            .where(
              (p) =>
                  !hearthHalo.contains(Offset(p % 320 + 0.5, p ~/ 320 + 0.5)),
            )
            .length;
        expect(
          outsideBoth,
          0,
          reason:
              'the same-road control isolates marker PAINT (shipped sprite '
              'plus its baked shadow): the diff must not leak into '
              'road/backdrop ($outsideBoth px outside the marker shadow '
              'halos). Scope note (round-6): this disk diff alone cannot '
              'distinguish the sprite draw from the shadow or the control\'s '
              'own fallback circles — the sprite-only proof follows',
        );

        // SHIPPED SPRITE INK AT ITS OPAQUE CORE (round-6 rigor): the sprite
        // is proven SEPARATELY from the baked shadow and the fallback
        // circles by compositing identity. The exact renderRect call
        // _renderMarker makes is rastered alone through the verified
        // transform; where that raster is FULLY OPAQUE, the loaded board
        // frame must equal the sprite\'s own colors EXACTLY — an opaque
        // src-over pixel is the source color no matter what (shadow, road)
        // is beneath, so the shadow cannot produce these colors, and if the
        // sprite draw is missing those pixels show the blurred shadow tint
        // instead and the identity collapses to 0. The fallback circles are
        // unreachable here (the loaded board takes the sprite branch), and
        // a board that fell back would paint the fallback colors, which the
        // identity also rejects. At the ~12px compact pitch the downsampled
        // sprite has only a few fully-opaque pixels (measured: spawn 2, '
        // hearth 1 — exact, deterministic matches; mutation-verified that '
        // suppressing only the sprite renderRect fails here).
        Future<(int, int)> spriteCoreIdentity(
          GameSprite sprite, {
          required GridPosition cell,
          required double outerRadiusFactor,
        }) async {
          final rect = Rect.fromCircle(
            center: loadedBoard.cellCenter(cell),
            radius: loadedBoard.cellSize * outerRadiusFactor,
          );
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder)
            ..translate(boardTranslation.dx, boardTranslation.dy)
            ..scale(boardScale);
          loadedBoard.spriteSheet!.sprite(sprite).renderRect(canvas, rect);
          final data = await finishPicture(recorder);
          var core = 0;
          var exact = 0;
          for (var i = 0; i < 320 * 568; i++) {
            if (data.getUint8(i * 4 + 3) != 255) continue;
            core++;
            final same =
                data.getUint8(i * 4) == emptyFrame.getUint8(i * 4) &&
                data.getUint8(i * 4 + 1) == emptyFrame.getUint8(i * 4 + 1) &&
                data.getUint8(i * 4 + 2) == emptyFrame.getUint8(i * 4 + 2) &&
                data.getUint8(i * 4 + 3) == emptyFrame.getUint8(i * 4 + 3);
            if (same) exact++;
          }
          return (core, exact);
        }

        final (spawnCore, spawnExact) = await spriteCoreIdentity(
          GameSprite.spawnGate,
          cell: loadedBoard.pathCells.first,
          outerRadiusFactor: 1.35 / 2,
        );
        expect(
          spawnCore,
          greaterThan(0),
          reason:
              'the shipped spawn-gate sprite must have opaque core pixels '
              'at this scale (measured $spawnCore) — without them the '
              'identity proof below would be vacuous',
        );
        expect(
          spawnExact,
          spawnCore,
          reason:
              'every opaque core pixel of the shipped spawn-gate sprite '
              'must appear with the sprite\'s EXACT color in the loaded '
              'board frame ($spawnExact of $spawnCore) — a missing sprite '
              'draw leaves the blurred shadow tint there and collapses '
              'this to 0; shadow and fallback circles cannot satisfy it '
              'because neither reproduces the sprite\'s core colors',
        );
        final (hearthCore, hearthExact) = await spriteCoreIdentity(
          GameSprite.baseReactor,
          cell: loadedBoard.pathCells.last,
          outerRadiusFactor: 1.45 / 2,
        );
        expect(
          hearthCore,
          greaterThan(0),
          reason:
              'the shipped Hearth '
              'sprite must have opaque core pixels at this scale '
              '(measured $hearthCore)',
        );
        expect(
          hearthExact,
          hearthCore,
          reason:
              'every opaque core pixel of the shipped Hearth sprite must '
              'appear with the sprite\'s EXACT color in the loaded board '
              'frame ($hearthExact of $hearthCore) — same sprite-only '
              'sensitivity as the spawn gate',
        );

        // Members deployed directly beside the markers must not bury
        // them (majority of each marker sprite's own ink unchanged vs the empty
        // board — measured over isolated marker-ink pixels, not the full
        // disk's road and snow).
        final markersGame = await gameWith(const [
          (GridPosition(0, 2), Character.haruto),
          (GridPosition(6, 10), Character.mio),
        ], loaded: true);
        // BOTH marker-side placements must actually have landed (round-5
        // rigor): with no towers placed the old coverage bound passed
        // vacuously (nothing changed → ~0 coverage). The snapshot's
        // deployed positions and the live components are asserted first.
        final markersTowers =
            markersGame.children.whereType<TowerComponent>().toList()
              ..sort((a, b) => a.position.y.compareTo(b.position.y));
        expect(markersTowers, hasLength(2));
        expect(markersTowers[0].placedTower.position, const GridPosition(0, 2));
        expect(
          markersTowers[1].placedTower.position,
          const GridPosition(6, 10),
        );
        expect(
          markersGame.snapshot.placedTowers.map((t) => t.position).toSet(),
          {const GridPosition(0, 2), const GridPosition(6, 10)},
          reason:
              'both marker-side deploys must exist in the session snapshot '
              'before the burial coverage claim is meaningful',
        );
        for (final tower in markersTowers) {
          expect(
            tower.chibiSprite,
            isNotNull,
            reason:
                '${tower.placedTower.character.name} must carry the '
                'shipped chibi after onLoad',
          );
        }
        final markersFrame = await frame(markersGame);

        Future<Set<int>> markerInk(
          GameSprite sprite, {
          required GridPosition cell,
          required double outerRadiusFactor,
        }) async {
          final rect = Rect.fromCircle(
            center: loadedBoard.cellCenter(cell),
            radius: loadedBoard.cellSize * outerRadiusFactor,
          );
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder)
            ..translate(boardTranslation.dx, boardTranslation.dy)
            ..scale(boardScale);
          loadedBoard.spriteSheet!.sprite(sprite).renderRect(canvas, rect);
          final data = await finishPicture(recorder);
          final pixels = <int>{};
          for (var i = 0; i < 320 * 568; i++) {
            if (data.getUint8(i * 4 + 3) > 8) pixels.add(i);
          }
          return pixels;
        }

        double markerCoverage(Set<int> inkPixels, ByteData memberFrame) {
          expect(
            inkPixels,
            isNotEmpty,
            reason: 'the isolated marker raster must contain marker ink',
          );
          var changed = 0;
          for (final index in inkPixels) {
            if (emptyFrame.getUint8(index * 4 + 3) !=
                    memberFrame.getUint8(index * 4 + 3) ||
                (emptyFrame.getUint8(index * 4) -
                            memberFrame.getUint8(index * 4))
                        .abs() >
                    2 ||
                (emptyFrame.getUint8(index * 4 + 1) -
                            memberFrame.getUint8(index * 4 + 1))
                        .abs() >
                    2 ||
                (emptyFrame.getUint8(index * 4 + 2) -
                            memberFrame.getUint8(index * 4 + 2))
                        .abs() >
                    2) {
              changed++;
            }
          }
          return changed / inkPixels.length;
        }

        final spawnMarkerInk = await markerInk(
          GameSprite.spawnGate,
          cell: loadedBoard.pathCells.first,
          outerRadiusFactor: 1.35 / 2,
        );
        final spawnCovered = markerCoverage(spawnMarkerInk, markersFrame);
        // Equality is the rasterized half-covered boundary; only majority
        // ink coverage counts as burying the marker.
        expect(
          spawnCovered,
          lessThanOrEqualTo(0.5),
          reason:
              'a member standing directly below the spawn gate covers '
              '$spawnCovered of the shipped marker sprite; the approved '
              'overhang must not bury the spawn marker',
        );
        final hearthCovered = markerCoverage(
          await markerInk(
            GameSprite.baseReactor,
            cell: loadedBoard.pathCells.last,
            outerRadiusFactor: 1.45 / 2,
          ),
          markersFrame,
        );
        expect(
          hearthCovered,
          lessThanOrEqualTo(0.5),
          reason:
              'a member standing beside the Hearth covers '
              '$hearthCovered of the shipped marker sprite; the '
              'approved overhang must not bury the Hearth marker',
        );

        // Every roster member must satisfy the same spawn-marker budget on
        // the worst-case cell directly below the gate, not only the two
        // starter members used by the combined placement control above.
        final spawnCoverage = <String, double>{};
        for (final member in Character.values) {
          final memberGame = await gameWith([
            (const GridPosition(0, 2), member),
          ], loaded: true);
          expect(
            memberGame.snapshot.placedTowers.single.character,
            member,
            reason:
                '${member.name} must actually deploy before its spawn-marker '
                'coverage claim is meaningful',
          );
          final memberTower = memberGame.children
              .whereType<TowerComponent>()
              .single;
          expect(
            memberTower.chibiSprite,
            isNotNull,
            reason:
                '${member.name} must carry the shipped chibi before its '
                'spawn-marker coverage is measured; a fallback circle must '
                'not satisfy the art regression test',
          );
          final memberFrame = await frame(memberGame);
          spawnCoverage[member.name] = markerCoverage(
            spawnMarkerInk,
            memberFrame,
          );
        }
        final overBudget = [
          for (final entry in spawnCoverage.entries)
            if (entry.value > 0.5) '${entry.key}: ${entry.value}',
        ];
        expect(
          overBudget,
          isEmpty,
          reason:
              'members standing directly below the spawn gate must not bury '
              'the shipped marker sprite; coverage by member: '
              '${spawnCoverage.entries.map((entry) => '${entry.key}=${entry.value.toStringAsFixed(2)}').join(', ')}',
        );
      });
    });

    testWidgets(
      '390x844 Modules-chip re-fit moves the cell under a fixed screen '
      'point — the r3 browser tap evidence, reconciled',
      (tester) async {
        // Raw r3 session evidence (r3-actions-390.txt): at 02:13:02, with
        // NO Modules chip (wave-1 build), the tap (82,324) selected the
        // EMPTY cell directly below Haruto and Mio deployed there; at
        // 02:17:53, with the Modules chip present (wave-3 build), the
        // SAME screen point opened HARUTO's radial (the ↑70 laser price
        // in r3-390-mio-radial.png), and at 02:23:50 the lower point
        // (90,345) opened MIO's radial (↑100 rocket price in
        // r3-390-radial-check.png). The chip shrinks the board viewport,
        // so the board re-fits (smaller pitch, origin moves down/right)
        // and a fixed screen point lands in a different cell. This
        // regression pins that reconciliation against the real chrome's
        // own measurements at both states — the input is and stays
        // cell-based; no per-pixel hit-testing is claimed.
        await loadRealFonts(withMaterialIcons: false);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final viewports = <Rect>[];
        Future<void> pumpChrome({required bool withModule}) async {
          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: orionThemeData,
              home: Scaffold(
                body: Stack(
                  children: [
                    Positioned.fill(
                      child: MissionChrome(
                        snapshot: commandDeckSnapshot(
                          nextWavePreview: commandDeckPreview(),
                          acquiredRunModules: withModule
                              ? const [RunModuleId.heavyCaliber]
                              : const [],
                        ),
                        onBoardTapIntercept: (_) => false,
                        onWorldMap: () {},
                        onStartWave: () {},
                        onTogglePause: () {},
                        onSpeedSelected: (_) {},
                        onToggleAutoStart: () {},
                        onPlaceTower: (_) {},
                        onUpgrade: () {},
                        onTargetingChanged: (_) {},
                        onSell: () {},
                        onBoardViewportChanged: viewports.add,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();
        }

        await pumpChrome(withModule: false);
        final noChip = viewports.last;
        await pumpChrome(withModule: true);
        final chip = viewports.last;
        expect(
          chip.top,
          greaterThan(noChip.top),
          reason:
              'the Modules chip must shrink the board viewport from the '
              'top (the browser re-fit between the deploy and radial '
              'taps)',
        );

        final game = OrionDefenseGame(
          squad: testSquadOf([Character.haruto, Character.mio]),
        );
        game.onGameResize(Vector2(390, 844));

        // r3 02:12-02:13, wave-1 build WITHOUT the chip: the session
        // selected (1,4) and deployed Haruto, then (82,324) selected the
        // empty cell below and Mio deployed there.
        game.setBoardViewport(noChip);
        game.handleBoardTap(const Offset(83, 294));
        expect(
          game.snapshot.selectedCell,
          const GridPosition(1, 4),
          reason: 'no-chip build: (83,294) selects Haruto\'s cell (1,4)',
        );
        game.placeTower(Character.haruto);
        game.handleBoardTap(const Offset(82, 324));
        expect(
          game.snapshot.selectedCell,
          const GridPosition(1, 5),
          reason:
              'no-chip build: the browser tap (82,324) selected the EMPTY '
              'cell below Haruto — Mio\'s placement target',
        );
        game.placeTower(Character.mio);
        expect(
          game.snapshot.placedTowers.any(
            (tower) =>
                tower.character == Character.mio &&
                tower.position == const GridPosition(1, 5),
          ),
          isTrue,
          reason: 'Mio deployed at (1,5), directly below Haruto at (1,4)',
        );

        // The Modules chip appears from the wave-3 build onward: the
        // board re-fits into the smaller viewport.
        game.setBoardViewport(chip);
        // r3 02:17:53 — the SAME screen point now lands in HARUTO's cell:
        // the radial that opened offered the ↑70 laser tier-2 price.
        game.handleBoardTap(const Offset(82, 324));
        expect(
          game.snapshot.selectedTower?.character,
          Character.haruto,
          reason:
              'chip build: (82,324) maps to Haruto\'s cell (1,4) after '
              'the re-fit — the session\'s "aimed at Mio" tap opened '
              'Haruto\'s radial because the cells moved under the fixed '
              'point, not because input broke',
        );
        // r3 02:23:50 — the lower point still lands in MIO's cell (the
        // radial offered the ↑100 rocket tier-2 price).
        game.handleBoardTap(const Offset(90, 345));
        expect(
          game.snapshot.selectedTower?.character,
          Character.mio,
          reason:
              'chip build: (90,345) maps to Mio\'s cell (1,5) — the '
              'recorded Mio radial',
        );

        game.stateNotifier.dispose();
      },
    );

    test('defaults to campaign stage one', () {
      final game = OrionDefenseGame(squad: testGameSquad);

      expect(game.stage, OrionCampaign.stageOne);
      expect(game.snapshot.stageName(englishL10n), 'Ember Road');
    });

    test('onLoad loads all sprite sheets including the boss sheet', () async {
      final game = OrionDefenseGame(squad: testGameSquad);
      game.onGameResize(Vector2(800, 1200));
      await game.onLoad();

      expect(game.snapshot.phase, GamePhase.build);
      expect(game.hasLayout, isTrue);
    });

    test('onLoad preloads chibi sprites and attack grids for the active squad '
        'only — not portraits or off-squad members', () async {
      Flame.images.clearCache();
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(Flame.images.clearCache);
      addTearDown(OrionArtDescriptor.resetSpriteCache);

      final game = OrionDefenseGame(
        squad: const {Character.haruto: 1, Character.mio: 1},
      );
      game.onGameResize(Vector2(800, 1200));
      await game.onLoad();

      for (final member in const [Character.haruto, Character.mio]) {
        expect(
          Flame.images.containsKey(OrionArt.characterChibi(member).fileName),
          isTrue,
          reason: '${member.name} chibi must preload at battle onLoad',
        );
        expect(
          Flame.images
              .fromCache(OrionArt.characterChibi(member).fileName)
              .width,
          512,
          reason: '${member.name} chibi is the approved 512px PNG',
        );
        expect(
          Flame.images.containsKey(OrionArt.characterAttack(member).fileName),
          isTrue,
          reason: '${member.name} attack grid must preload at battle onLoad',
        );
        expect(
          Flame.images
              .fromCache(OrionArt.characterAttack(member).fileName)
              .width,
          1024,
          reason: '${member.name} attack grid is the approved 1024px PNG',
        );
      }
      for (final member in Character.values.where(
        (member) => member != Character.haruto && member != Character.mio,
      )) {
        expect(
          Flame.images.containsKey(OrionArt.characterChibi(member).fileName),
          isFalse,
          reason:
              '${member.name} is off-squad; preloading all twelve chibis '
              'is what this test guards against',
        );
        expect(
          Flame.images.containsKey(OrionArt.characterAttack(member).fileName),
          isFalse,
          reason:
              '${member.name} is off-squad; preloading all twelve attack '
              'grids is what this test guards against',
        );
      }
      expect(
        Flame.images.containsKey(
          OrionArt.characterPortrait(Character.haruto).fileName,
        ),
        isFalse,
        reason:
            'portraits load when the Camp/sheet UI asks for them, not at '
            'battle onLoad',
      );
    });

    test(
      'a deployed squad member carries the preloaded chibi and sliced attack '
      'grid onto the board',
      () async {
        Flame.images.clearCache();
        OrionArtDescriptor.resetSpriteCache();
        addTearDown(Flame.images.clearCache);
        addTearDown(OrionArtDescriptor.resetSpriteCache);

        final game = OrionDefenseGame(squad: testStarterSquad);
        _addMountedGameTeardown(game);
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        await game.onLoad();
        game.processLifecycleEvents();

        game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 5)));
        game.placeTower(Character.haruto);
        game.processLifecycleEvents();

        final component = game.children.whereType<TowerComponent>().single;
        final chibi = component.chibiSprite;
        expect(
          chibi,
          isNotNull,
          reason: 'the onLoad squad preload must reach the deployed component',
        );
        expect(chibi!.srcSize.x, 512);
        expect(chibi.srcSize.y, 512);
        final frames = component.attackFrames;
        expect(
          frames,
          hasLength(16),
          reason: 'the onLoad preload must slice 16 row-major attack frames',
        );
        // Exact coordinates against the shipped 1024x1024 grid: F7 is
        // zero-based index 6 at (512, 256) of 256x256 (design §2).
        expect(frames![0].srcPosition.x, 0);
        expect(frames[0].srcPosition.y, 0);
        expect(frames[6].srcPosition.x, 512);
        expect(frames[6].srcPosition.y, 256);
        expect(frames[6].srcSize.x, 256);
        expect(frames[6].srcSize.y, 256);
        expect(frames[15].srcPosition.x, 768);
        expect(frames[15].srcPosition.y, 768);
      },
    );

    test('a placement committed while its chibi is still loading upgrades '
        'to the resolved sprite instead of staying legacy', () async {
      final gate = Completer<void>();
      final realImages = Flame.images;
      Flame.images = _GatedImages(
        gate: gate.future,
        delayed: {OrionArt.characterChibi(Character.mio).fileName},
      );
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(() => Flame.images = realImages);
      addTearDown(OrionArtDescriptor.resetSpriteCache);

      final game = OrionDefenseGame(squad: testStarterSquad);
      game.onGameResize(Vector2(800, 1200));
      // ignore: invalid_use_of_internal_member
      game.setMounted();
      final onLoadDone = game.onLoad();

      // The persistent dock can commit a placement while onLoad is still
      // awaiting mio's chibi decode.
      game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 5)));
      game.placeTower(Character.mio);
      game.processLifecycleEvents();

      final component = game.children.whereType<TowerComponent>().single;
      expect(component.placedTower.character, Character.mio);
      expect(
        component.chibiSprite,
        isNull,
        reason: 'the chibi is still gated, so the socket renders for now',
      );

      gate.complete();
      await onLoadDone;
      game.processLifecycleEvents();

      final chibi = component.chibiSprite;
      expect(
        chibi,
        isNotNull,
        reason:
            'a mid-load placement must pick up the chibi once it '
            'resolves rather than rendering the legacy socket all battle',
      );
      expect(chibi!.srcSize.x, 512);
      expect(chibi.srcSize.y, 512);
    });

    test('a placement committed while its attack grid is still loading '
        'upgrades to the sliced frames', () async {
      final gate = Completer<void>();
      final realImages = Flame.images;
      Flame.images = _GatedImages(
        gate: gate.future,
        delayed: {OrionArt.characterAttack(Character.mio).fileName},
      );
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(() => Flame.images = realImages);
      addTearDown(OrionArtDescriptor.resetSpriteCache);

      final game = OrionDefenseGame(squad: testStarterSquad);
      _addMountedGameTeardown(game);
      game.onGameResize(Vector2(800, 1200));
      // ignore: invalid_use_of_internal_member
      game.setMounted();
      final onLoadDone = game.onLoad();

      game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 5)));
      game.placeTower(Character.mio);
      game.processLifecycleEvents();

      final component = game.children.whereType<TowerComponent>().single;
      expect(component.placedTower.character, Character.mio);
      expect(
        component.attackFrames,
        isNull,
        reason: 'the grid is still gated, so the member stays on her chibi',
      );

      gate.complete();
      await onLoadDone;
      game.processLifecycleEvents();

      expect(
        component.attackFrames,
        hasLength(16),
        reason:
            'a mid-load placement must pick up the sliced frames once the '
            'grid resolves, like the chibi backfill does',
      );
    });

    test('a failing attack load falls back to the chibi without blocking '
        'onLoad', () async {
      final realImages = Flame.images;
      Flame.images = _FailingImages({
        OrionArt.characterAttack(Character.mio).fileName,
      });
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(() => Flame.images = realImages);
      addTearDown(OrionArtDescriptor.resetSpriteCache);

      final game = OrionDefenseGame(squad: testStarterSquad);
      _addMountedGameTeardown(game);
      game.onGameResize(Vector2(800, 1200));
      // ignore: invalid_use_of_internal_member
      game.setMounted();
      await game.onLoad();
      game.processLifecycleEvents();

      game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 5)));
      game.placeTower(Character.mio);
      game.handleBoardTap(game.boardCellCenter(const GridPosition(2, 2)));
      game.placeTower(Character.haruto);
      game.processLifecycleEvents();

      final mio = game.children.whereType<TowerComponent>().firstWhere(
        (component) => component.placedTower.character == Character.mio,
      );
      final haruto = game.children.whereType<TowerComponent>().firstWhere(
        (component) => component.placedTower.character == Character.haruto,
      );
      expect(
        mio.attackFrames,
        isNull,
        reason: 'the failed grid must leave mio on her static chibi',
      );
      expect(
        mio.chibiSprite,
        isNotNull,
        reason: 'a failed attack load must not take the chibi down with it',
      );
      expect(
        haruto.attackFrames,
        hasLength(16),
        reason: 'the other member still receives its own valid grid',
      );

      final enemy = fixtureEnemyAt(mio.position.x + 50, mio.position.y);
      expect(mio.launchProjectile(mio, enemy), isTrue);
      game.processLifecycleEvents();
      final projectile = game.children.whereType<ProjectileComponent>().single;
      expect(projectile.initialRenderOffset.x, greaterThan(0));
      expect(
        projectile.initialRenderOffset.y,
        lessThan(0),
        reason:
            'a missing attack grid keeps the weapon anchor because the '
            'bottom-anchored chibi still renders',
      );
    });

    test(
      'a wrong-size attack grid is rejected to the chibi fallback',
      () async {
        Flame.images.add(
          OrionArt.characterAttack(Character.mio).fileName,
          await _solidImage(512, 512),
        );
        OrionArtDescriptor.resetSpriteCache();
        addTearDown(Flame.images.clearCache);
        addTearDown(OrionArtDescriptor.resetSpriteCache);

        final game = OrionDefenseGame(squad: testStarterSquad);
        _addMountedGameTeardown(game);
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        await game.onLoad();
        game.processLifecycleEvents();

        game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 5)));
        game.placeTower(Character.mio);
        game.handleBoardTap(game.boardCellCenter(const GridPosition(2, 2)));
        game.placeTower(Character.haruto);
        game.processLifecycleEvents();

        final mio = game.children.whereType<TowerComponent>().firstWhere(
          (component) => component.placedTower.character == Character.mio,
        );
        final haruto = game.children.whereType<TowerComponent>().firstWhere(
          (component) => component.placedTower.character == Character.haruto,
        );
        expect(
          mio.attackFrames,
          isNull,
          reason: 'slicing must reject a grid that is not 1024x1024',
        );
        expect(
          mio.chibiSprite,
          isNotNull,
          reason: 'the rejected grid must leave mio on her static chibi',
        );
        expect(
          haruto.attackFrames,
          hasLength(16),
          reason: 'the other member still receives its own valid grid',
        );
      },
    );

    test('a failing chibi load keeps shots centered on the socket while the '
        'rest of the squad still loads', () async {
      final realImages = Flame.images;
      Flame.images = _FailingImages({
        OrionArt.characterChibi(Character.mio).fileName,
      });
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(() => Flame.images = realImages);
      addTearDown(OrionArtDescriptor.resetSpriteCache);

      final game = OrionDefenseGame(squad: testStarterSquad);
      _addMountedGameTeardown(game);
      game.onGameResize(Vector2(800, 1200));
      // ignore: invalid_use_of_internal_member
      game.setMounted();
      await game.onLoad();
      game.processLifecycleEvents();

      game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 5)));
      game.placeTower(Character.mio);
      game.handleBoardTap(game.boardCellCenter(const GridPosition(2, 2)));
      game.placeTower(Character.haruto);
      game.processLifecycleEvents();

      final mio = game.children.whereType<TowerComponent>().firstWhere(
        (component) => component.placedTower.character == Character.mio,
      );
      final haruto = game.children.whereType<TowerComponent>().firstWhere(
        (component) => component.placedTower.character == Character.haruto,
      );
      expect(
        mio.chibiSprite,
        isNull,
        reason: 'a failed chibi must keep the legacy socket rendering',
      );
      expect(
        mio.attackFrames,
        hasLength(16),
        reason: 'the chibi and attack loads are independent',
      );
      expect(haruto.chibiSprite, isNotNull);
      expect(haruto.attackFrames, hasLength(16));

      final enemy = fixtureEnemyAt(mio.position.x + 50, mio.position.y);
      expect(mio.launchProjectile(mio, enemy), isTrue);
      game.processLifecycleEvents();
      final projectile = game.children.whereType<ProjectileComponent>().single;
      expect(
        projectile.initialRenderOffset,
        Vector2.zero(),
        reason:
            'without the bottom-anchored chibi the visible fallback is the '
            'centered legacy socket, so the cosmetic launch starts centered',
      );
    });

    test('can be constructed for another stage', () {
      final stage = OrionCampaign.stageById('nebula-relay');
      final game = OrionDefenseGame(squad: testGameSquad, stage: stage);

      expect(game.stage, stage);
      expect(game.snapshot.stageName(englishL10n), 'Frozen Rail Yard');
      expect(game.snapshot.missionWaveTotal, 8);
    });

    test('overrideFeedback republishes the active stage modifiers', () {
      final stage = OrionCampaign.stageById('singularity-core');
      final game = OrionDefenseGame(squad: testGameSquad, stage: stage);

      game.overrideFeedback('Modifier check');

      expect(game.snapshot.feedback, 'Modifier check');
      expect(game.snapshot.stageModifiers, stage.modifiers);
    });

    test('defaults to unpaused 1x pacing with auto-start disabled', () {
      final game = OrionDefenseGame(squad: testGameSquad);

      expect(game.snapshot.isPaused, isFalse);
      expect(game.snapshot.speedMultiplier, 1);
      expect(game.snapshot.autoStartEnabled, isFalse);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);
      expect(game.timeScale, 1);
    });

    test('sets supported speed multipliers and ignores unsupported values', () {
      final game = OrionDefenseGame(squad: testGameSquad);

      game.setSpeedMultiplier(2);
      expect(game.snapshot.speedMultiplier, 2);
      expect(game.timeScale, 2);

      game.setSpeedMultiplier(3);
      expect(game.snapshot.speedMultiplier, 3);
      expect(game.timeScale, 3);

      game.setSpeedMultiplier(4);
      expect(game.snapshot.speedMultiplier, 3);
      expect(game.timeScale, 3);
    });

    test('pause freezes time scale and resume restores selected speed', () {
      final game = OrionDefenseGame(squad: testGameSquad);

      game.setSpeedMultiplier(3);
      game.startWave();
      game.togglePause();

      expect(game.snapshot.isPaused, isTrue);
      expect(game.timeScale, 0);

      game.togglePause();

      expect(game.snapshot.isPaused, isFalse);
      expect(game.timeScale, 3);
    });

    test(
      'toggleAutoStart updates snapshot and clears countdown when disabled',
      () {
        final game = OrionDefenseGame(squad: testGameSquad);

        game.toggleAutoStart();
        expect(game.snapshot.autoStartEnabled, isTrue);

        game.toggleAutoStart();
        expect(game.snapshot.autoStartEnabled, isFalse);
        expect(game.snapshot.autoStartCountdownRemaining, isNull);
      },
    );

    test('auto-start enabled before first wave does not start countdown', () {
      final game = OrionDefenseGame(squad: testGameSquad);

      game.toggleAutoStart();
      game.update(OrionDefenseGame.autoStartCountdownSeconds + 1);

      expect(game.snapshot.autoStartEnabled, isTrue);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);
      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.waveNumber, 1);
    });

    test('returnToMap fires callback during build phase', () {
      var callCount = 0;
      final game = OrionDefenseGame(
        squad: testGameSquad,
        onReturnToMap: () => callCount += 1,
      );

      game.returnToMap();

      expect(callCount, 1);
    });

    test('returnToMap is blocked during an active wave', () {
      var callCount = 0;
      final game = OrionDefenseGame(
        squad: testGameSquad,
        onReturnToMap: () => callCount += 1,
      );

      game.startWave();
      game.returnToMap();

      expect(callCount, 0);
      expect(
        game.snapshot.feedback,
        'Finish the active wave before returning.',
      );
    });

    test('calls onStageWon with a completion result after won snapshot', () {
      final stage = StageDefinition(
        id: 'one-wave-stage',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [
          WaveDefinition(
            groups: [
              WaveGroup(
                enemyCount: 1,
                enemyStats: EnemyStats(
                  health: 100,
                  speed: 10,
                  baseDamage: 1,
                  goldReward: 25,
                ),
              ),
            ],
            clearBonus: 0,
          ),
        ],
        unlockDependencies: const [],
        isMainPath: true,
        mainPathOrder: 1,
        mapColumn: 0,
        mapRow: 0,
      );
      final completions = <StageCompletion>[];
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stage,
        onStageWon: completions.add,
      );

      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();
      final goldBeforeKill = game.snapshot.gold;
      game.children.whereType<EnemyComponent>().single.applyDamage(9999);
      game.processLifecycleEvents();
      game.update(0);
      game.update(0);

      expect(game.snapshot.phase, GamePhase.won);
      expect(completions, hasLength(1));
      expect(completions.single.stage, stage);
      expect(
        completions.single.result,
        const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      expect(
        game.snapshot.gold,
        goldBeforeKill + 25,
        reason: 'the final wave kill reward lands before victory',
      );
      expect(
        completions.single.finalGold,
        game.snapshot.gold,
        reason:
            'the completion captures the published won snapshot gold, '
            'including the final-wave kill reward',
      );
    });

    group('endless mode', () {
      test('reports cleared wave counts past the script and never wins', () {
        final clearedCounts = <int>[];
        var stageWonCalls = 0;
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(2),
          mode: RunMode.endless,
          onEndlessWaveCleared: clearedCounts.add,
          onStageWon: (_) => stageWonCalls += 1,
        );
        game.onGameResize(Vector2(800, 1200));

        for (var wave = 0; wave < 5; wave += 1) {
          game.startWave();
          game.update(0);
          _selectPendingModuleIfNeeded(game);
        }

        expect(clearedCounts, [1, 2, 3, 4, 5]);
        expect(stageWonCalls, 0);
        expect(game.snapshot.phase, GamePhase.build);
        expect(game.snapshot.missionWaveTotal, isNull);
        expect(game.snapshot.wavesCleared, 5);
      });

      test('spawns loop-1 enemies at the loop health multiplier', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(waveCount: 1),
          mode: RunMode.endless,
        );
        game.onGameResize(Vector2(800, 1200));

        game.startWave();
        game.update(double.minPositive);
        var enemy = game.children.whereType<EnemyComponent>().single;
        final scriptedHealth = enemy.stats.health;
        expect(enemy.maxHealth, scriptedHealth);

        enemy.applyDamage(enemy.maxHealth);
        game.update(0);
        game.processLifecycleEvents();
        expect(game.snapshot.wavesCleared, 1);

        game.startWave();
        game.update(double.minPositive);
        enemy = game.children.whereType<EnemyComponent>().single;
        expect(
          enemy.maxHealth,
          scriptedHealth * GameBalance.endlessLoopHealthGrowth,
        );
      });

      test('past the scripted count the snapshot still previews real scaled '
          'waves', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(8),
          mode: RunMode.endless,
        );
        game.onGameResize(Vector2(800, 1200));

        for (var cleared = 0; cleared < 8; cleared += 1) {
          game.startWave();
          game.update(0);
          _selectPendingModuleIfNeeded(game);
        }

        expect(game.snapshot.wavesCleared, 8);
        expect(game.snapshot.missionWaveTotal, isNull);

        final preview = game.snapshot.nextWavePreview;
        expect(preview, isNotNull);
        expect(preview!.waveNumber, 9);
        expect(preview.missionWaveTotal, isNull);
        expect(
          preview.enemyHealthMultiplier,
          closeTo(GameBalance.endlessLoopHealthGrowth, 1e-9),
        );

        game.startWave();
        game.update(0);
        _selectPendingModuleIfNeeded(game);

        expect(game.snapshot.wavesCleared, 9);
        expect(game.snapshot.nextWavePreview!.waveNumber, 10);
        expect(game.snapshot.missionWaveTotal, isNull);
      });

      test('mission run never calls onEndlessWaveCleared', () {
        final clearedCounts = <int>[];
        var stageWonCalls = 0;
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(1),
          onEndlessWaveCleared: clearedCounts.add,
          onStageWon: (_) => stageWonCalls += 1,
        );
        game.onGameResize(Vector2(800, 1200));

        game.startWave();
        game.update(0);

        expect(game.snapshot.phase, GamePhase.won);
        expect(stageWonCalls, 1);
        expect(clearedCounts, isEmpty);
      });
    });

    test(
      'wave clear starts auto-start countdown when another wave remains',
      () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(2),
        );

        game.toggleAutoStart();
        game.startWave();
        game.onGameResize(Vector2(800, 1200));
        game.update(0);

        expect(game.snapshot.phase, GamePhase.build);
        expect(game.snapshot.waveNumber, 2);
        expect(game.snapshot.autoStartEnabled, isTrue);
        expect(game.snapshot.autoStartCountdownRemaining, 3);
      },
    );

    test('auto-start toggled on after a cleared wave starts countdown', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
      );

      game.startWave();
      game.onGameResize(Vector2(800, 1200));
      game.update(0);

      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.waveNumber, 2);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);

      game.toggleAutoStart();

      expect(game.snapshot.autoStartEnabled, isTrue);
      expect(game.snapshot.autoStartCountdownRemaining, 3);
      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.waveNumber, 2);
    });

    test('auto-start countdown can be canceled by turning auto-start off', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
      );

      game.toggleAutoStart();
      game.startWave();
      game.onGameResize(Vector2(800, 1200));
      game.update(0);
      game.toggleAutoStart();

      expect(game.snapshot.autoStartEnabled, isFalse);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);
      expect(game.snapshot.phase, GamePhase.build);
    });

    test(
      'auto-start countdown starts next wave after scaled unpaused time',
      () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(2),
        );

        game.toggleAutoStart();
        game.setSpeedMultiplier(3);
        game.startWave();
        game.onGameResize(Vector2(800, 1200));
        game.update(0);

        game.update(1);

        expect(game.snapshot.phase, GamePhase.wave);
        expect(game.snapshot.waveNumber, 2);
        expect(game.snapshot.autoStartCountdownRemaining, isNull);
      },
    );

    test('paused auto-start countdown does not advance', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
      );

      game.toggleAutoStart();
      game.startWave();
      game.onGameResize(Vector2(800, 1200));
      game.update(0);
      game.togglePause();

      game.update(10);

      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.isPaused, isTrue);
      expect(game.snapshot.autoStartCountdownRemaining, 3);
    });

    test('wave 2 opens a module offer and suspends auto-start pacing', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
      ]);
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(8),
        moduleOfferPicker: picker,
      );
      game.toggleAutoStart();
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0);
      expect(game.snapshot.autoStartCountdownRemaining, 3);

      game.update(3); // auto-start wave 2
      expect(game.snapshot.phase, GamePhase.wave);
      game.update(0); // complete empty wave 2

      expect(game.snapshot.pendingRunModuleOffer, isNotNull);
      expect(game.snapshot.pendingRunModuleOffer!.draftNumber, 1);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);
    });

    test(
      'selecting a valid module starts a fresh full auto-start countdown',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(8),
          moduleOfferPicker: picker,
        );
        game.toggleAutoStart();
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0);
        game.update(3);
        game.update(0);
        final offer = game.snapshot.pendingRunModuleOffer!;

        game.selectRunModule(offer.offerId, offer.moduleIds.first);

        expect(game.snapshot.pendingRunModuleOffer, isNull);
        expect(
          game.snapshot.autoStartCountdownRemaining,
          OrionDefenseGame.autoStartCountdownSeconds,
        );
      },
    );

    test(
      'pending module draft blocks actions and board selection feedback',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(8),
          moduleOfferPicker: picker,
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(2, 1));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();
        _tapCell(game, const GridPosition(2, 1));
        game.upgradeSelectedTower();

        game.startWave();
        game.update(0);
        game.startWave();
        // Tap a buildable cell during wave 2 (before it completes and opens the
        // draft) so a cell — not the tower — is selected when the draft opens.
        // Taps are blocked once the draft is pending, and startWave clears
        // selection, so this is the slot that survives into the pending draft.
        // Selecting a cell deselects the tower (selection is mutually
        // exclusive), which is required for placeTower below to reach the
        // placement-denial path rather than the no-cell early return.
        _tapCell(game, const GridPosition(3, 1));
        game.update(0);

        expect(game.snapshot.pendingRunModuleOffer, isNotNull);
        expect(game.snapshot.selectedCell, const GridPosition(3, 1));

        // placeTower while pending reaches the placement path and is denied
        // with the pendingModuleDraft placement message.
        game.placeTower(testCharacterFor(TowerType.laser));
        expect(game.snapshot.feedback, 'Choose a Field Module first.');

        game.startWave();
        expect(game.snapshot.feedback, 'Choose a Field Module first.');

        game.setTargetingMode(TowerTargetingMode.strongest);
        expect(game.snapshot.feedback, 'Choose a Field Module first.');

        // Tapping while pending does not change the selection: the buildable
        // cell stays selected and no tower is selected.
        _tapCell(game, const GridPosition(4, 1));
        expect(game.snapshot.selectedCell, const GridPosition(3, 1));
        expect(game.snapshot.selectedTower, isNull);
      },
    );

    test('placeTower without a selected cell reports feedback', () {
      final game = OrionDefenseGame(squad: testGameSquad);

      game.placeTower(testCharacterFor(TowerType.laser));

      expect(game.snapshot.feedback, 'Select an open cell first.');
    });

    group('feedback tone and language', () {
      test('each rejection is raised with its own tone', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));

        game.placeTower(testCharacterFor(TowerType.laser));
        expect(game.snapshot.feedback, 'Select an open cell first.');
        expect(game.snapshot.feedbackTone, FeedbackTone.neutral);

        _tapCell(game, const GridPosition(0, 1)); // a path cell
        game.placeTower(testCharacterFor(TowerType.laser));
        expect(game.snapshot.feedback, 'Cannot deploy on the enemy path.');
        expect(game.snapshot.feedbackTone, FeedbackTone.warning);

        game.startWave();
        game.startWave();
        expect(game.snapshot.feedback, 'Wave cannot start right now.');
        expect(game.snapshot.feedbackTone, FeedbackTone.warning);

        game.overrideFeedback(
          'Could not save campaign progress.',
          tone: FeedbackTone.danger,
        );
        expect(game.snapshot.feedbackTone, FeedbackTone.danger);

        game.overrideFeedback('Plain note');
        expect(game.snapshot.feedbackTone, FeedbackTone.neutral);
      });

      test('a message without feedback publishes no tone', () {
        final game = OrionDefenseGame(squad: testGameSquad);

        expect(game.snapshot.feedback, isNull);
        expect(game.snapshot.feedbackTone, FeedbackTone.neutral);
      });

      test('toasts read the game l10n, which can change mid-battle', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          l10n: _ShoutingL10n(),
        );

        game.upgradeSelectedTower();
        expect(game.snapshot.feedback, 'SELECT A MEMBER');

        game.l10n = englishL10n;
        game.upgradeSelectedTower();
        expect(game.snapshot.feedback, 'Select a member first.');
      });
    });

    test('upgradeSelectedTower without a selected tower reports feedback', () {
      final game = OrionDefenseGame(squad: testGameSquad);

      game.upgradeSelectedTower();

      expect(game.snapshot.feedback, 'Select a member first.');
    });

    test('upgradeSelectedTower reports feedback when tower is maxed', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        campaignModifiers: const CampaignModifiers(bonusGold: 200),
      );
      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 0));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.processLifecycleEvents();
      _tapCell(game, const GridPosition(0, 0));
      game.upgradeSelectedTower();
      game.upgradeSelectedTower();

      game.upgradeSelectedTower();

      expect(
        game.snapshot.feedback,
        'That member already carries their signature.',
      );
    });

    group('buySelectedMemberLevel', () {
      test('buys one level, refreshes selection and publishes snapshot', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          campaignModifiers: const CampaignModifiers(bonusGold: 100),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 0));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();
        _tapCell(game, const GridPosition(0, 0));
        final selected = game.snapshot.selectedTower!;
        final goldBefore = game.snapshot.gold;

        final result = game.buySelectedMemberLevel(selected.id, 1);

        expect(result, isNotNull);
        expect(result!.character, selected.character);
        expect(result.level, 2);
        expect(game.snapshot.gold, goldBefore - 100);
        expect(game.snapshot.selectedTower!.characterLevel, 2);
        expect(game.snapshot.squadLevels[selected.character], 2);
        expect(feedback.calls, [_RecordedFeedbackCall.towerConfirmed]);
      });

      test('accepted purchase tracks one silent gold ring', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          campaignModifiers: const CampaignModifiers(bonusGold: 100),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        _tapCell(game, const GridPosition(0, 0));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();
        _tapCell(game, const GridPosition(0, 0));
        final selected = game.snapshot.selectedTower!;
        final component = game.children.whereType<TowerComponent>().single;

        expect(
          game.buySelectedMemberLevel(selected.id, selected.characterLevel),
          isNotNull,
        );
        game.processLifecycleEvents();

        final cues = game.children
            .whereType<CombatFeedbackComponent>()
            .toList();
        expect(cues, hasLength(1));
        expect(cues.single.kind, CombatFeedbackKind.levelUp);
        expect(cues.single.origin, component.position);
        expect(game.snapshot.squadLevels[selected.character], 2);
        expect(feedback.calls, [_RecordedFeedbackCall.towerConfirmed]);
      });

      test('rejected purchase mutates nothing and tracks no ring', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        _tapCell(game, const GridPosition(0, 0));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();
        _tapCell(game, const GridPosition(0, 0));
        final selected = game.snapshot.selectedTower!;
        final goldBefore = game.snapshot.gold;

        expect(game.buySelectedMemberLevel(9999, 1), isNull);
        expect(game.buySelectedMemberLevel(selected.id, 2), isNull);
        game.processLifecycleEvents();

        expect(game.snapshot.gold, goldBefore);
        expect(game.snapshot.selectedTower!.characterLevel, 1);
        expect(game.children.whereType<CombatFeedbackComponent>(), isEmpty);
      });

      test('rejects another member selected at the same level', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          campaignModifiers: const CampaignModifiers(bonusGold: 200),
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 0));
        game.placeTower(Character.hikari);
        _tapCell(game, const GridPosition(0, 2));
        game.placeTower(Character.haruto);
        game.processLifecycleEvents();
        final hikariId = game.children
            .whereType<TowerComponent>()
            .firstWhere((c) => c.placedTower.character == Character.hikari)
            .placedTower
            .id;
        // Placement clears the selection, so select Haruto explicitly:
        // Hikari's id at the same displayed level must not buy a level
        // for Hikari through the selected tower.
        _tapCell(game, const GridPosition(0, 2));
        game.processLifecycleEvents();
        expect(game.snapshot.selectedTower?.character, Character.haruto);
        expect(game.buySelectedMemberLevel(hikariId, 1), isNull);
        expect(game.snapshot.squadLevels[Character.hikari], 1);
        expect(game.snapshot.squadLevels[Character.haruto], 1);
      });

      test('refreshes surviving drones with the purchased stats', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _droneBayUnlockStage(),
          campaignModifiers: const CampaignModifiers(bonusGold: 300),
        );
        game.onGameResize(Vector2(800, 1200));

        // Advance 5 empty waves so the drone bay (unlocks at wave 6) is
        // available.
        for (var wave = 0; wave < 5; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        expect(game.snapshot.phase, GamePhase.build);
        expect(game.snapshot.unlockedTowerTypes, contains(TowerType.droneBay));

        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.droneBay));
        game.processLifecycleEvents();

        game.startWave(); // wave 6: one durable enemy
        game.update(0.01); // spawn the enemy
        game.processLifecycleEvents();
        // Fire via the tower's own update (see the sell tests): launches
        // drones without concurrent modification in unmounted tests.
        game.children.whereType<TowerComponent>().single.update(0.01);
        game.processLifecycleEvents();
        final drone = game.children.whereType<DroneComponent>().first;

        // End the wave by resolving the enemy; the drone lingers into the
        // build phase with its launch stats.
        final enemy = game.children.whereType<EnemyComponent>().single;
        enemy.applyDamage(10000);
        game.update(0.01);
        game.processLifecycleEvents();
        expect(game.snapshot.phase, GamePhase.build);
        _selectPendingModuleIfNeeded(game);
        expect(drone.parent, same(game));
        // Baseline after any draft module refreshes the drone (the offer
        // picker is unseeded and some modules trade damage away), so the
        // assertion below isolates the purchase effect.
        final damageBefore = drone.stats.droneDamage;

        _tapCell(game, const GridPosition(0, 1)); // select the drone bay
        game.processLifecycleEvents();
        final selected = game.snapshot.selectedTower!;
        final result = game.buySelectedMemberLevel(
          selected.id,
          selected.characterLevel,
        );

        expect(result, isNotNull);
        expect(drone.stats.droneDamage, greaterThan(damageBefore));
        expect(
          drone.stats.droneDamage,
          game.children.whereType<TowerComponent>().single.stats.droneDamage,
        );
      });

      test('refreshes selection and component stats without the component', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          campaignModifiers: const CampaignModifiers(bonusGold: 100),
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 0));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();
        _tapCell(game, const GridPosition(0, 0));
        final selected = game.snapshot.selectedTower!;
        final before = game.children.whereType<TowerComponent>().single;
        final damageBefore = before.stats.damage;
        before.removeFromParent();
        game.processLifecycleEvents();
        expect(game.children.whereType<TowerComponent>(), isEmpty);

        final result = game.buySelectedMemberLevel(selected.id, 1);

        expect(result, isNotNull);
        expect(game.snapshot.selectedTower!.characterLevel, 2);
        expect(
          game.snapshot.selectedTowerStats!.damage,
          greaterThan(damageBefore),
        );
      });
    });

    test('successful place, upgrade, and specialize each confirm once', () {
      final feedback = _RecordingGameFeedback();
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
        // bonusGold covers place(50) + upgrade(70) + specialize(120) = 240.
        campaignModifiers: const CampaignModifiers(bonusGold: 100),
        gameFeedback: feedback,
      );
      game.onGameResize(Vector2(800, 1200));

      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.processLifecycleEvents();

      expect(feedback.calls, [_RecordedFeedbackCall.towerConfirmed]);

      _tapCell(game, const GridPosition(0, 1));
      game.upgradeSelectedTower();

      expect(feedback.calls, [
        _RecordedFeedbackCall.towerConfirmed,
        _RecordedFeedbackCall.towerConfirmed,
      ]);

      _tapCell(game, const GridPosition(0, 1));
      game.upgradeSelectedTower();

      expect(feedback.calls, [
        _RecordedFeedbackCall.towerConfirmed,
        _RecordedFeedbackCall.towerConfirmed,
        _RecordedFeedbackCall.towerConfirmed,
      ]);
    });

    test('rejected or unselected tower actions stay silent', () {
      final feedback = _RecordingGameFeedback();
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
        campaignModifiers: const CampaignModifiers(bonusGold: 200),
        gameFeedback: feedback,
      );

      // No cell selected / no tower selected → no cue.
      game.placeTower(testCharacterFor(TowerType.laser));
      game.upgradeSelectedTower();
      expect(feedback.calls, isEmpty);

      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.processLifecycleEvents();
      expect(feedback.calls, [_RecordedFeedbackCall.towerConfirmed]);

      // The same member cannot deploy twice → rejected, silent.
      game.placeTower(testCharacterFor(TowerType.laser));
      expect(feedback.calls, [_RecordedFeedbackCall.towerConfirmed]);

      // Both upgrade tiers confirm; the maxed third upgrade is rejected →
      // silent.
      _tapCell(game, const GridPosition(0, 1)); // select the placed tower
      game.upgradeSelectedTower();
      expect(feedback.calls, hasLength(2));
      game.upgradeSelectedTower();
      expect(feedback.calls, hasLength(3));
      game.upgradeSelectedTower();
      expect(feedback.calls, hasLength(3));
    });

    test('module selection confirms once and stale repeats stay silent', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
      ]);
      final feedback = _RecordingGameFeedback();
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(8),
        moduleOfferPicker: picker,
        gameFeedback: feedback,
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0); // wave 1
      game.startWave();
      game.update(0); // wave 2 opens the draft
      final offer = game.snapshot.pendingRunModuleOffer!;

      game.selectRunModule(offer.offerId, RunModuleId.heavyCaliber);

      // Waves 1-2 were cleared on the way to the draft.
      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.waveCleared,
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.waveCleared,
        _RecordedFeedbackCall.moduleSelected,
      ]);

      // Re-selecting the already-resolved offer is a stale no-op → silent.
      game.selectRunModule(offer.offerId, RunModuleId.heavyCaliber);

      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.waveCleared,
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.waveCleared,
        _RecordedFeedbackCall.moduleSelected,
      ]);
    });

    test(
      'non-terminal clears confirm waveCleared and the final clear wins',
      () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(2),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));

        game.startWave();
        game.update(0); // clear wave 1 → non-terminal

        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.waveCleared,
        ]);

        game.startWave();
        game.update(0); // clear wave 2 → terminal victory

        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.waveCleared,
          _RecordedFeedbackCall.waveStarted,
          // The winning clear plays missionVictory instead of waveCleared.
          _RecordedFeedbackCall.missionVictory,
        ]);
        expect(game.snapshot.phase, GamePhase.won);

        game.update(0);

        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.waveCleared,
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.missionVictory,
        ]);
      },
    );

    test('resize and lifecycle processing cannot replay feedback cues', () {
      final feedback = _RecordingGameFeedback();
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
        gameFeedback: feedback,
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0); // clear wave 1 → one waveCleared
      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.waveCleared,
      ]);

      game.onGameResize(Vector2(390, 640));
      game.processLifecycleEvents();
      game.update(0);

      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.waveCleared,
      ]);
    });

    test('active-wave resize still covers the viewport with the backdrop', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
      );
      game.onGameResize(Vector2(800, 1200));
      final backdrop = game.children.whereType<BoardBackdropComponent>().single;
      final frozenCellCenter = game.boardCellCenter(const GridPosition(0, 0));

      game.startWave();
      game.onGameResize(Vector2(400, 800));

      // The board is not relaid out mid-wave, but the presentation-only
      // backdrop must still cover the resized viewport.
      expect(game.boardCellCenter(const GridPosition(0, 0)), frozenCellCenter);
      expect(backdrop.size.x, 400);
      expect(backdrop.size.y, 800);
    });

    test(
      'update during a pending draft clears any stale auto-start countdown',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(8),
          moduleOfferPicker: picker,
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0); // wave 1
        game.startWave();
        game.update(0); // wave 2 opens draft
        expect(game.snapshot.pendingRunModuleOffer, isNotNull);

        game.update(0.1);

        expect(game.snapshot.pendingRunModuleOffer, isNotNull);
      },
    );

    test(
      'module selection refreshes existing and newly placed tower stats',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(8),
          moduleOfferPicker: picker,
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(Character.haruto);
        game.processLifecycleEvents();
        final initialComponent = game.children
            .whereType<TowerComponent>()
            .single;
        final base = GameBalance.towerStats(TowerType.laser, level: 1);
        expect(initialComponent.stats.damage, base.damage);

        game.startWave();
        game.update(0); // wave 1
        game.startWave();
        game.update(0); // wave 2 opens draft 1
        final offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.heavyCaliber);

        final heavy = runModuleDefinition(RunModuleId.heavyCaliber);
        expect(
          initialComponent.stats.damage,
          closeTo(base.damage * heavy.damageMultiplier, 1e-9),
        );
        expect(
          initialComponent.stats.fireInterval,
          closeTo(base.fireInterval * heavy.fireIntervalMultiplier, 1e-9),
        );

        // A second member — Hikari, same laser style — joins with her own
        // rank scaling under the same modules.
        _tapCell(game, const GridPosition(2, 1));
        game.placeTower(Character.hikari);
        game.processLifecycleEvents();
        final components = game.children.whereType<TowerComponent>().toList();
        expect(components, hasLength(2));
        expect(
          components[1].stats.damage,
          closeTo(
            base.damage *
                GameBalance.characterScalingFactor(Character.hikari.rank, 1) *
                heavy.damageMultiplier,
            1e-9,
          ),
        );
        expect(
          components[1].stats.fireInterval,
          initialComponent.stats.fireInterval,
        );
      },
    );

    test('Drone Bay applies Heavy Caliber and Overclock to drone channels', () {
      final picker = _FixedModuleOfferPicker([
        const [
          RunModuleId.heavyCaliber,
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
        ],
        const [
          RunModuleId.overclockRelay,
          RunModuleId.longSight,
          RunModuleId.emergencySalvage,
        ],
      ]);
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(8),
        moduleOfferPicker: picker,
      );
      game.onGameResize(Vector2(800, 1200));

      game.startWave();
      game.update(0); // wave 1
      game.startWave();
      game.update(0); // wave 2, draft 1
      var offer = game.snapshot.pendingRunModuleOffer!;
      game.selectRunModule(offer.offerId, RunModuleId.heavyCaliber);
      game.startWave();
      game.update(0); // wave 3
      game.startWave();
      game.update(0); // wave 4, draft 2
      offer = game.snapshot.pendingRunModuleOffer!;
      game.selectRunModule(offer.offerId, RunModuleId.overclockRelay);
      game.startWave();
      game.update(0); // wave 5 unlocks Drone Bay for the next build phase

      _tapCell(game, const GridPosition(2, 1));
      game.placeTower(testCharacterFor(TowerType.droneBay));
      game.processLifecycleEvents();
      final component = game.children.whereType<TowerComponent>().single;
      final base = GameBalance.towerStats(TowerType.droneBay, level: 1);
      final heavy = runModuleDefinition(RunModuleId.heavyCaliber);
      final overclock = runModuleDefinition(RunModuleId.overclockRelay);
      expect(
        component.stats.droneDamage,
        closeTo(
          base.droneDamage *
              GameBalance.characterScalingFactor(Character.tetsuo.rank, 1) *
              heavy.damageMultiplier *
              overclock.damageMultiplier,
          1e-9,
        ),
      );
      expect(
        component.stats.fireInterval,
        closeTo(
          base.fireInterval *
              heavy.fireIntervalMultiplier *
              overclock.fireIntervalMultiplier,
          1e-9,
        ),
      );
      expect(component.stats.damage, 0);
    });

    test(
      'module selection refreshes a surviving drone without resetting its state',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.emergencySalvage,
          ],
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            // Drone Bay's own blueprint is uncommitted, so draft 3's third
            // candidate comes from the unlocked-family fallback instead.
            RunModuleId.cryoReservoir,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _droneBayModuleRefreshStage(),
          moduleOfferPicker: picker,
        );
        game.onGameResize(Vector2(800, 1200));

        // Clear waves 1-2 and choose Long Sight from draft 1.
        game.startWave();
        game.update(0);
        game.startWave();
        game.update(0);
        var offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.longSight);

        // Clear waves 3-4 and choose Emergency Salvage from draft 2.
        game.startWave();
        game.update(0);
        game.startWave();
        game.update(0);
        offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.emergencySalvage);

        // Drone Bay unlocks for wave 6 after wave 5 is cleared.
        game.startWave();
        game.update(0);
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.droneBay));
        game.processLifecycleEvents();

        game.startWave();
        game.update(0.01); // spawn wave 6's durable enemy
        game.processLifecycleEvents();
        game.children.whereType<TowerComponent>().single.update(0.01);
        game.processLifecycleEvents();
        final drone = game.children.whereType<DroneComponent>().first;

        // Put the drone on a live attack cooldown and consume some lifetime
        // before wave 6 is cleared.
        drone.update(0.5);

        game.children.whereType<EnemyComponent>().single.applyDamage(1000000);
        game.update(0.01); // clear wave 6 and open draft 3
        game.processLifecycleEvents();
        offer = game.snapshot.pendingRunModuleOffer!;

        game.selectRunModule(offer.offerId, RunModuleId.heavyCaliber);
        final heavy = runModuleDefinition(RunModuleId.heavyCaliber);
        final base = GameBalance.towerStats(TowerType.droneBay, level: 1);
        expect(drone.parent, same(game));
        expect(
          drone.stats.droneDamage,
          closeTo(
            base.droneDamage *
                GameBalance.characterScalingFactor(Character.tetsuo.rank, 1) *
                heavy.damageMultiplier,
            1e-9,
          ),
        );

        // The same drone survives into wave 7 and applies its refreshed
        // damage only after the pre-selection cooldown has elapsed.
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        final healthBeforeAttack = enemy.health;
        // The pre-selection cooldown is still active: a refresh that resets
        // it would damage the new wave's enemy immediately.
        drone.update(0.1);
        expect(enemy.health, healthBeforeAttack);
        drone.update(base.droneAttackInterval);
        expect(
          enemy.health,
          closeTo(
            healthBeforeAttack -
                base.droneDamage *
                    GameBalance.characterScalingFactor(
                      Character.tetsuo.rank,
                      1,
                    ) *
                    heavy.damageMultiplier,
            1e-9,
          ),
        );

        // The elapsed pre-selection lifetime is preserved too: this duration
        // is longer than the remaining lifetime but shorter than a reset one.
        drone.update(base.droneLifetime * 0.8);
        expect(drone.parent, isNull);
      },
    );

    test(
      'module selection refreshes a lingering gravity field without resetting its state',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.emergencySalvage,
          ],
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            // Gravity Well's own blueprint is uncommitted, so draft 3's third
            // candidate comes from the unlocked-family fallback instead.
            RunModuleId.cryoReservoir,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _gravityWellModuleRefreshStage(),
          moduleOfferPicker: picker,
        );
        game.onGameResize(Vector2(800, 1200));

        // Clear waves 1-2 and choose Long Sight from draft 1.
        game.startWave();
        game.update(0);
        game.startWave();
        game.update(0);
        var offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.longSight);

        // Clear waves 3-4 and choose Emergency Salvage from draft 2.
        game.startWave();
        game.update(0);
        game.startWave();
        game.update(0);
        offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.emergencySalvage);

        // Gravity Well unlocks at wave 5. Place it, then clear the empty
        // wave 5 so wave 6 (which opens draft 3 on clear) is next.
        expect(
          game.snapshot.unlockedTowerTypes,
          contains(TowerType.gravityWell),
        );
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.gravityWell));
        game.processLifecycleEvents();
        game.startWave(); // wave 5: empty
        game.update(0);
        game.processLifecycleEvents();

        // Wave 6: spawn the durable enemy and fire the gravity well so a
        // field is created. Firing via the tower's own update() avoids a
        // concurrent-modification error in unmounted unit tests.
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        game.children.whereType<TowerComponent>().single.update(0.01);
        game.processLifecycleEvents();
        final field = game.children.whereType<GravityFieldComponent>().single;
        expect(field.parent, same(game));

        // Consume some field duration and establish a live tick cooldown
        // before wave 6 is cleared. The first update ticks immediately
        // (tickRemaining starts at 0); 0.5s leaves ~0.0s of the next tick
        // interval and ~1.5s of remaining duration.
        field.update(0.5);

        // Clear wave 6 by resolving the enemy; the field lingers because
        // its fieldDuration (2.0s) has not elapsed. Draft 3 opens.
        game.children.whereType<EnemyComponent>().single.applyDamage(1000000);
        game.update(0.01);
        game.processLifecycleEvents();
        expect(game.snapshot.phase, GamePhase.build);
        offer = game.snapshot.pendingRunModuleOffer!;
        expect(field.parent, same(game)); // lingers into the draft

        // Select Heavy Caliber, which raises damage by 20%. The lingering
        // field must pick up the refreshed stats; without a refresh it would
        // keep dealing the pre-module base damage.
        game.selectRunModule(offer.offerId, RunModuleId.heavyCaliber);
        game.processLifecycleEvents();
        final heavy = runModuleDefinition(RunModuleId.heavyCaliber);
        final base = GameBalance.towerStats(TowerType.gravityWell, level: 1);
        expect(
          field.stats.damage,
          closeTo(
            base.damage *
                GameBalance.characterScalingFactor(Character.ren.rank, 1) *
                heavy.damageMultiplier,
            1e-9,
          ),
        );

        // Start wave 7 and spawn its enemy at the same path start the field
        // is centered on. The preserved tick cooldown means a short update
        // does not damage the new enemy yet.
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final wave7Enemy = game.children.whereType<EnemyComponent>().single;
        final healthBeforeTick = wave7Enemy.health;
        field.update(0.1);
        expect(wave7Enemy.health, healthBeforeTick); // cooldown preserved

        // After the remaining tick cooldown elapses, the field deals the
        // refreshed (Heavy Caliber) damage.
        field.update(base.fieldTickInterval);
        expect(
          wave7Enemy.health,
          closeTo(
            healthBeforeTick -
                base.damage *
                    GameBalance.characterScalingFactor(Character.ren.rank, 1) *
                    heavy.damageMultiplier,
            1e-9,
          ),
        );

        // The pre-selection duration is preserved too: this duration is
        // longer than the remaining lifetime but shorter than a reset one.
        field.update(base.fieldDuration);
        expect(field.parent, isNull);
      },
    );

    test(
      'gravity echo grows a lingering gravity field\'s radius and reach',
      () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.emergencySalvage,
          ],
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            // Offered as a real unlock: gravityEcho is committed in
            // availableRunModules and gravity well is placed by draft 3.
            RunModuleId.gravityEcho,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _gravityWellModuleRefreshStage(),
          moduleOfferPicker: picker,
          // Gravity Echo is a stage blueprint; mark it committed so it is
          // eligible for the draft like a real committed-clear unlock.
          availableRunModules: {
            ...RunModuleUnlocks.baseModules,
            RunModuleId.gravityEcho,
          },
        );
        game.onGameResize(Vector2(800, 1200));

        // Clear waves 1-2 and choose Long Sight from draft 1.
        game.startWave();
        game.update(0);
        game.startWave();
        game.update(0);
        var offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.longSight);

        // Clear waves 3-4 and choose Emergency Salvage from draft 2.
        game.startWave();
        game.update(0);
        game.startWave();
        game.update(0);
        offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.emergencySalvage);

        // Place the wave-5 gravity well and clear the empty wave.
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.gravityWell));
        game.processLifecycleEvents();
        game.startWave();
        game.update(0);
        game.processLifecycleEvents();

        // Wave 6: fire the gravity well so a field is created, then consume
        // some of its duration so it lingers into the draft.
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        game.children.whereType<TowerComponent>().single.update(0.01);
        game.processLifecycleEvents();
        final field = game.children.whereType<GravityFieldComponent>().single;
        final base = GameBalance.towerStats(TowerType.gravityWell, level: 1);
        expect(field.radius, closeTo(base.fieldRadius, 0.001));
        field.update(0.5);

        game.children.whereType<EnemyComponent>().single.applyDamage(1000000);
        game.update(0.01);
        game.processLifecycleEvents();
        expect(game.snapshot.phase, GamePhase.build);
        offer = game.snapshot.pendingRunModuleOffer!;
        expect(field.parent, same(game)); // lingers into the draft

        // Gravity Echo multiplies fieldRadius by 1.15; the lingering field's
        // collision circle must grow too, not only its stats.
        game.selectRunModule(offer.offerId, RunModuleId.gravityEcho);
        game.processLifecycleEvents();
        final echo = runModuleDefinition(RunModuleId.gravityEcho);
        final expectedRadius = base.fieldRadius * echo.fieldRadiusMultiplier;
        expect(field.stats.fieldRadius, closeTo(expectedRadius, 1e-9));
        expect(field.radius, closeTo(expectedRadius, 0.001));

        // An enemy outside the original radius but inside the grown one is
        // now damaged on the next tick.
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final wave7Enemy = game.children.whereType<EnemyComponent>().single;
        wave7Enemy.position.setFrom(
          field.position + Vector2(base.fieldRadius + 6, 0),
        );
        expect(
          wave7Enemy.position.distanceTo(field.position),
          greaterThan(base.fieldRadius),
        );
        final healthBeforeTick = wave7Enemy.health;
        field.update(base.fieldTickInterval);
        expect(wave7Enemy.health, lessThan(healthBeforeTick));
      },
    );

    test(
      'TowerComponent.updateTower resolves through its provider callback',
      () {
        var resolveCalls = 0;
        TowerStats resolve(PlacedTower tower) {
          resolveCalls += 1;
          return GameBalance.towerStats(tower.type, level: tower.level);
        }

        final tower = PlacedTower(
          id: 1,
          character: Character.haruto,
          position: const GridPosition(0, 0),
        );
        final component = TowerComponent(
          tower: tower,
          center: Vector2.zero(),
          resolveStats: resolve,
          acquireTarget: (_) => null,
          launchProjectile: (_, _) => true,
        );
        expect(resolveCalls, 1);
        expect(component.stats.level, 1);

        component.updateTower(tower.upgraded());

        expect(resolveCalls, 2);
        expect(component.stats.level, 2);
      },
    );

    test('paused active-wave update does not run combat components', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );

      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.processLifecycleEvents();
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();

      expect(game.children.whereType<ProjectileComponent>(), isEmpty);
      game.togglePause();

      expect(() {
        game.update(1);
        game.update(1);
        game.update(1);
        game.processLifecycleEvents();
      }, returnsNormally);

      expect(game.snapshot.phase, GamePhase.wave);
      expect(game.snapshot.isPaused, isTrue);
      expect(game.children.whereType<ProjectileComponent>(), isEmpty);
    });

    test('paused wave freezes enemy movement and spawn timer', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _twoEnemyDelayedSpawnStage(),
      );

      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();

      final enemy = game.children.whereType<EnemyComponent>().single;
      final position = enemy.position.clone();
      final pathProgress = enemy.pathProgress;

      game.togglePause();
      game.update(10);
      game.processLifecycleEvents();

      expect(game.children.whereType<EnemyComponent>(), hasLength(1));
      expect(enemy.position, position);
      expect(enemy.pathProgress, pathProgress);
      expect(game.snapshot.phase, GamePhase.wave);
      expect(game.snapshot.isPaused, isTrue);
    });

    test('tapping an active enemy marks it inspected', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _twoEnemyImmediateSpawnStage(),
      );

      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.05);
      game.processLifecycleEvents();

      final enemies = game.children.whereType<EnemyComponent>().toList();
      expect(enemies, hasLength(2));
      enemies[0].position = Vector2(120, 200);
      enemies[1].position = Vector2(420, 200);

      _tapPoint(game, enemies[0].position);

      expect(game.inspectedEnemyId, enemies[0].enemyId);
      expect(enemies[0].isInspected, isTrue);
      expect(enemies[1].isInspected, isFalse);
      expect(enemies[0].overlayState.isExpanded, isTrue);
    });

    test('tapping another active enemy switches inspection', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _twoEnemyImmediateSpawnStage(),
      );

      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.05);
      game.processLifecycleEvents();

      final enemies = game.children.whereType<EnemyComponent>().toList();
      enemies[0].position = Vector2(120, 200);
      enemies[1].position = Vector2(420, 200);

      _tapPoint(game, enemies[0].position);
      _tapPoint(game, enemies[1].position);

      expect(game.inspectedEnemyId, enemies[1].enemyId);
      expect(enemies[0].isInspected, isFalse);
      expect(enemies[1].isInspected, isTrue);
    });

    test('tapping away from enemies clears inspection', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );

      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();

      final enemy = game.children.whereType<EnemyComponent>().single;
      enemy.position = Vector2(120, 200);

      _tapPoint(game, enemy.position);
      _tapPoint(game, Vector2(700, 1100));

      expect(game.inspectedEnemyId, isNull);
      expect(enemy.isInspected, isFalse);
    });

    test('resolving the inspected enemy clears inspection', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );

      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();

      final enemy = game.children.whereType<EnemyComponent>().single;
      enemy.position = Vector2(120, 200);
      _tapPoint(game, enemy.position);

      enemy.applyDamage(1000);
      game.processLifecycleEvents();

      expect(game.inspectedEnemyId, isNull);
      expect(enemy.isResolved, isTrue);
    });

    test('inspected enemy reaching the base clears inspection', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );

      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();

      final enemy = game.children.whereType<EnemyComponent>().single;
      _tapPoint(game, enemy.position);

      expect(game.inspectedEnemyId, enemy.enemyId);

      game.update(100);
      game.processLifecycleEvents();

      expect(game.inspectedEnemyId, isNull);
      expect(enemy.isResolved, isTrue);
    });

    test('3x speed accelerates real enemy progress compared with 1x', () {
      final oneXGame = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );
      final threeXGame = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );

      oneXGame.setSpeedMultiplier(1);
      threeXGame.setSpeedMultiplier(3);
      oneXGame.onGameResize(Vector2(800, 1200));
      threeXGame.onGameResize(Vector2(800, 1200));
      oneXGame.startWave();
      threeXGame.startWave();
      oneXGame.update(0.01);
      threeXGame.update(0.01);
      oneXGame.processLifecycleEvents();
      threeXGame.processLifecycleEvents();

      oneXGame.update(0.5);
      threeXGame.update(0.5);

      final oneXProgress = oneXGame.children
          .whereType<EnemyComponent>()
          .single
          .pathProgress;
      final threeXProgress = threeXGame.children
          .whereType<EnemyComponent>()
          .single
          .pathProgress;

      expect(threeXProgress, greaterThan(oneXProgress));
      expect(threeXProgress, closeTo(oneXProgress * 3, 0.001));
    });

    test('normal enemy receives selected stage profile', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _modifierStage(
          modifiers: const [StageModifier.enemySpeedSurge],
          enemyStats: const EnemyStats(
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
          ),
        ),
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(double.minPositive);

      final enemy = game.children.whereType<EnemyComponent>().single;
      expect(enemy.logic.modifierProfile.speedMultiplier, 1.15);
    });

    test('enemy speed surge composes with the player 3x time scale', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _modifierStage(
          modifiers: const [StageModifier.enemySpeedSurge],
          enemyStats: const EnemyStats(
            health: 100,
            speed: 10,
            baseDamage: 1,
            goldReward: 1,
          ),
        ),
      );
      game.onGameResize(Vector2(800, 1200));
      game.setSpeedMultiplier(3);
      game.startWave();
      game.update(double.minPositive);
      game.update(1);

      final enemy = game.children.whereType<EnemyComponent>().single;
      expect(enemy.pathProgress, closeTo(34.5, 0.001));
    });

    test('onGameResize with unchanged cellSize reuses BoardComponent', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );
      game.onGameResize(Vector2(400, 800));
      game.processLifecycleEvents();

      final initialBoard = game.children.whereType<BoardComponent>().single;
      final initialBackdrop = game.children
          .whereType<BoardBackdropComponent>()
          .single;

      game.onGameResize(Vector2(400, 900));
      game.processLifecycleEvents();

      final boardsAfter = game.children.whereType<BoardComponent>().toList();
      final backdropsAfter = game.children
          .whereType<BoardBackdropComponent>()
          .toList();
      expect(boardsAfter, hasLength(1));
      expect(identical(boardsAfter.single, initialBoard), isTrue);
      expect(backdropsAfter, hasLength(1));
      expect(identical(backdropsAfter.single, initialBackdrop), isTrue);
    });

    test('swarm kill callback awards rounded stage bounty', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _modifierStage(
          modifiers: const [StageModifier.swarmBounty],
          enemyStats: const EnemyStats(
            health: 10,
            speed: 1,
            baseDamage: 1,
            goldReward: 5,
            traits: {EnemyTrait.swarm},
          ),
        ),
      );
      final startingGold = game.snapshot.gold;
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(double.minPositive);
      game.children.whereType<EnemyComponent>().single.applyDamage(999);

      expect(game.snapshot.gold, startingGold + 8);
    });

    test('regen pressure pulses spawn at the accepted six-enemy cadence', () {
      const regen = EnemyStats(
        health: 1000,
        speed: 0,
        baseDamage: 1,
        goldReward: 1,
        traits: {EnemyTrait.regen},
      );
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _modifierStage(
          modifiers: const [StageModifier.regenPressurePulses],
          enemyStats: regen,
          enemyCount: 6,
        ),
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();

      game.update(double.minPositive);
      expect(game.children.whereType<EnemyComponent>(), hasLength(1));
      game.update(0.201);
      expect(game.children.whereType<EnemyComponent>(), hasLength(2));
      game.update(0.201);
      expect(game.children.whereType<EnemyComponent>(), hasLength(3));
      game.update(1.997);
      expect(game.children.whereType<EnemyComponent>(), hasLength(3));
      game.update(0.002);
      expect(game.children.whereType<EnemyComponent>(), hasLength(4));
      game.update(0.201);
      expect(game.children.whereType<EnemyComponent>(), hasLength(5));
      game.update(0.201);
      expect(game.children.whereType<EnemyComponent>(), hasLength(6));
    });

    test('large dt crosses intra-burst intervals and one pulse gap', () {
      const regen = EnemyStats(
        health: 1000,
        speed: 0,
        baseDamage: 1,
        goldReward: 1,
        traits: {EnemyTrait.regen},
      );
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _modifierStage(
          modifiers: const [StageModifier.regenPressurePulses],
          enemyStats: regen,
          enemyCount: 6,
        ),
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(double.minPositive);
      game.update(2.601);

      expect(game.children.whereType<EnemyComponent>(), hasLength(5));
    });

    test('non-regen groups retain their base interval', () {
      const normal = EnemyStats(
        health: 1000,
        speed: 0,
        baseDamage: 1,
        goldReward: 1,
      );
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _modifierStage(
          modifiers: const [StageModifier.regenPressurePulses],
          enemyStats: normal,
          enemyCount: 2,
          spawnInterval: 1,
        ),
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(double.minPositive);
      game.update(0.5);
      expect(game.children.whereType<EnemyComponent>(), hasLength(1));
      game.update(0.501);
      expect(game.children.whereType<EnemyComponent>(), hasLength(2));
    });

    test('summoned minions inherit the synthetic stage profile', () {
      const minion = EnemyStats(
        health: 100,
        speed: 1,
        baseDamage: 1,
        goldReward: 1,
      );
      const boss = BossDefinition(
        health: 1000,
        speed: 0,
        baseDamage: 1,
        goldReward: 1,
        sprite: BossSprite.relayBreaker,
        summonMechanic: SummonMechanic(
          interval: 100,
          firstDelay: 0.1,
          count: 1,
          maxActive: 1,
          minionStats: minion,
        ),
      );
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _modifierStage(
          modifiers: const [StageModifier.enemySpeedSurge],
          enemyStats: boss,
        ),
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(double.minPositive);
      game.update(0.101);
      game.update(0);

      final minionComponent = game.children
          .whereType<EnemyComponent>()
          .singleWhere((enemy) => enemy.minionOf != null);
      expect(minionComponent.logic.modifierProfile.speedMultiplier, 1.15);
    });

    test('Outpost Alpha keeps identity enemy profile', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: OrionCampaign.stageOne,
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(double.minPositive);

      final enemy = game.children.whereType<EnemyComponent>().single;
      expect(enemy.logic.modifierProfile.speedMultiplier, 1);
      expect(enemy.logic.modifierProfile.armorReductionBonus, 0);
      expect(enemy.logic.modifierProfile.shieldRecharge, isNull);
    });

    test(
      'shieldRecharge stage modifier recharges a damaged shield via game.update',
      () {
        // End-to-end coverage for the StageDefinition -> OrionDefenseGame ->
        // EnemyModifierProfile -> EnemyLogic.tick shield-recharge bridge.
        // The pure EnemyLogic tests cover the arithmetic; this test guards the
        // wiring through the game's update loop.
        const enemyStats = EnemyStats(
          health: 100,
          speed: 0, // stationary so the enemy survives past the recharge delay
          baseDamage: 1,
          goldReward: 1,
          shieldHealth: 200,
          traits: {EnemyTrait.shielded},
        );
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _modifierStage(
            modifiers: const [StageModifier.shieldRecharge],
            enemyStats: enemyStats,
          ),
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(double.minPositive);

        final enemy = game.children.whereType<EnemyComponent>().single;
        expect(enemy.logic.modifierProfile.shieldRecharge?.delay, 3);
        expect(enemy.logic.modifierProfile.shieldRecharge?.ratePerSecond, 0.10);
        expect(enemy.shield, 200);

        // Damage the shield; the recharge delay restarts from zero.
        enemy.applyDamage(100);
        expect(enemy.shield, 100);

        // Advancing within the delay must not recharge.
        game.update(2.9);
        expect(enemy.shield, 100);

        // Crossing the delay boundary recharges the shield for the overshoot.
        // 200 max * 0.10/s * 1.0s of overshoot = 20.
        game.update(1.1);
        expect(enemy.shield, 120);
      },
    );

    for (final firstGroupCount in [1, 3]) {
      test(
        'next-group initialDelay wins after $firstGroupCount regen enemies',
        () {
          const regen = EnemyStats(
            health: 1000,
            speed: 0,
            baseDamage: 1,
            goldReward: 1,
            traits: {EnemyTrait.regen},
          );
          const normal = EnemyStats(
            health: 1000,
            speed: 0,
            baseDamage: 1,
            goldReward: 1,
          );
          final stage = StageDefinition(
            id: 'group-transition',
            pathCells: const [
              GridPosition(0, 0),
              GridPosition(1, 0),
              GridPosition(2, 0),
            ],
            waves: [
              WaveDefinition(
                groups: [
                  WaveGroup(
                    enemyCount: firstGroupCount,
                    enemyStats: regen,
                    spawnInterval: 1,
                  ),
                  const WaveGroup(
                    enemyCount: 1,
                    enemyStats: normal,
                    initialDelay: 5,
                  ),
                ],
                clearBonus: 0,
              ),
            ],
            modifiers: const [StageModifier.regenPressurePulses],
            mapColumn: 0,
            mapRow: 0,
          );
          final game = OrionDefenseGame(squad: testGameSquad, stage: stage);
          game.onGameResize(Vector2(800, 1200));
          game.startWave();
          game.update(double.minPositive);
          if (firstGroupCount == 3) {
            game.update(0.201);
            game.update(0.201);
          }

          expect(
            game.children.whereType<EnemyComponent>(),
            hasLength(firstGroupCount),
          );
          game.update(4.996);
          expect(
            game.children.whereType<EnemyComponent>(),
            hasLength(firstGroupCount),
          );
          game.update(0.005);
          expect(
            game.children.whereType<EnemyComponent>(),
            hasLength(firstGroupCount + 1),
          );
        },
      );
    }

    test('restart resets pacing state', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
      );

      game.toggleAutoStart();
      game.setSpeedMultiplier(3);
      game.startWave();
      game.togglePause();

      game.restart();

      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.isPaused, isFalse);
      expect(game.snapshot.speedMultiplier, 1);
      expect(game.snapshot.autoStartEnabled, isFalse);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);
      expect(game.timeScale, 1);
    });

    test('won state resets pacing state', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(1),
      );

      game.toggleAutoStart();
      game.setSpeedMultiplier(3);
      game.startWave();
      game.onGameResize(Vector2(800, 1200));
      game.update(0);

      expect(game.snapshot.phase, GamePhase.won);
      expect(game.snapshot.isPaused, isFalse);
      expect(game.snapshot.speedMultiplier, 1);
      expect(game.snapshot.autoStartEnabled, isFalse);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);
      expect(game.timeScale, 1);
    });

    test('lost state resets pacing state', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _lethalSingleEnemyStage(),
      );

      game.toggleAutoStart();
      game.setSpeedMultiplier(3);
      game.startWave();
      game.onGameResize(Vector2(800, 1200));
      game.update(0.01);

      game.update(1);
      game.processLifecycleEvents();

      expect(game.snapshot.phase, GamePhase.lost);
      expect(game.snapshot.isPaused, isFalse);
      expect(game.snapshot.speedMultiplier, 1);
      expect(game.snapshot.autoStartEnabled, isFalse);
      expect(game.snapshot.autoStartCountdownRemaining, isNull);
      expect(game.timeScale, 1);
    });

    test('setTargetingMode without a selected tower reports feedback', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );
      game.onGameResize(Vector2(800, 1200));

      game.setTargetingMode(TowerTargetingMode.strongest);

      expect(game.snapshot.feedback, 'Select a member first.');
      expect(game.snapshot.selectedTower, isNull);
    });

    test('setTargetingMode updates the selected tower during build phase', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );
      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.processLifecycleEvents();

      // Re-tap the placed tower's cell to select it.
      _tapCell(game, const GridPosition(0, 1));
      game.processLifecycleEvents();

      final tower = game.snapshot.selectedTower;
      expect(tower, isNotNull);
      expect(tower!.targetingMode, TowerTargetingMode.first);

      game.setTargetingMode(TowerTargetingMode.strongest);

      expect(
        game.snapshot.selectedTower!.targetingMode,
        TowerTargetingMode.strongest,
      );
      expect(game.snapshot.feedback, isNull);
    });

    test('setTargetingMode is denied during an active wave', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );
      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.processLifecycleEvents();
      game.startWave();

      // startWave clears the selection; re-select the tower during the wave.
      _tapCell(game, const GridPosition(0, 1));
      game.processLifecycleEvents();
      expect(game.snapshot.selectedTower, isNotNull);

      game.setTargetingMode(TowerTargetingMode.strongest);

      expect(game.snapshot.phase, GamePhase.wave);
      expect(
        game.snapshot.feedback,
        'Targeting can only change during build phase.',
      );
      // Mode is unchanged.
      expect(
        game.snapshot.selectedTower!.targetingMode,
        TowerTargetingMode.first,
      );
    });

    test(
      'sellSelectedTower removes the component, clears selection, refunds',
      () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _singleEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();
        _tapCell(game, const GridPosition(0, 1)); // select the placed tower
        game.processLifecycleEvents();
        expect(game.snapshot.selectedTower, isNotNull);
        expect(game.children.whereType<TowerComponent>(), hasLength(1));

        game.sellSelectedTower();
        game.processLifecycleEvents();

        expect(game.children.whereType<TowerComponent>(), isEmpty);
        expect(game.snapshot.selectedTower, isNull);
        expect(game.snapshot.feedback, 'Recalled for 35 gold.');
        expect(game.snapshot.gold, GameBalance.startingGold - 50 + 35);
      },
    );

    test('sellSelectedTower with no selection reports feedback', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );
      game.onGameResize(Vector2(800, 1200));

      game.sellSelectedTower();

      expect(game.snapshot.feedback, 'Select a member first.');
    });

    test('sellSelectedTower is denied during an active wave', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
      );
      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.laser));
      game.processLifecycleEvents();
      game.startWave();
      _tapCell(game, const GridPosition(0, 1)); // re-select during wave
      game.processLifecycleEvents();
      expect(game.snapshot.selectedTower, isNotNull);

      game.sellSelectedTower();
      game.processLifecycleEvents();

      expect(game.snapshot.feedback, 'Recall members between waves.');
      expect(game.children.whereType<TowerComponent>(), hasLength(1));
    });

    test('sellSelectedTower despawns a sold drone bay live drones', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _droneBayUnlockStage(),
      );
      game.onGameResize(Vector2(800, 1200));

      // Advance 5 empty waves so the drone bay (unlocks at wave 6) is available.
      for (var wave = 0; wave < 5; wave += 1) {
        game.startWave();
        game.update(0);
        game.processLifecycleEvents();
        _selectPendingModuleIfNeeded(game);
      }
      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.unlockedTowerTypes, contains(TowerType.droneBay));

      // Place the drone bay adjacent to the wave-6 path and run that wave.
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.droneBay));
      game.processLifecycleEvents();
      expect(game.children.whereType<TowerComponent>(), hasLength(1));

      game.startWave(); // wave 6: one durable enemy
      game.update(0.01); // spawn the enemy
      game.processLifecycleEvents();
      // The game is not mounted in unit tests, so add() during updateTree
      // iteration modifies the children set directly instead of queueing,
      // which throws a concurrent-modification error when the drone bay fires
      // inside game.update(). Firing the tower via its own update() (outside
      // the iteration) launches the drones safely; the end state matches the
      // real mounted-game behavior.
      game.children.whereType<TowerComponent>().single.update(0.01);
      game.processLifecycleEvents();

      final dronesBefore = game.children.whereType<DroneComponent>().toList();
      expect(dronesBefore, isNotEmpty); // guards against a vacuous pass

      // End the wave (sell is build-phase only) by resolving the enemy.
      final enemy = game.children.whereType<EnemyComponent>().single;
      enemy.applyDamage(10000);
      game.update(0.01);
      game.processLifecycleEvents();
      expect(game.snapshot.phase, GamePhase.build);
      _selectPendingModuleIfNeeded(game);

      final droneBayId = game.snapshot.selectedTower?.id;
      expect(droneBayId, isNull); // not selected yet

      _tapCell(game, const GridPosition(0, 1)); // select the drone bay
      game.processLifecycleEvents();
      final ownerTowerId = game.snapshot.selectedTower!.id;

      game.sellSelectedTower();
      game.processLifecycleEvents();

      expect(
        game.children.whereType<DroneComponent>().where(
          (d) => d.ownerTowerId == ownerTowerId,
        ),
        isEmpty,
      );
      expect(game.children.whereType<TowerComponent>(), isEmpty);
    });

    test('sellSelectedTower despawns a sold gravity well lingering fields', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _gravityWellUnlockStage(),
      );
      game.onGameResize(Vector2(800, 1200));

      // Advance 4 empty waves so the gravity well (unlocks at wave 5) is
      // available.
      for (var wave = 0; wave < 4; wave += 1) {
        game.startWave();
        game.update(0);
        game.processLifecycleEvents();
        _selectPendingModuleIfNeeded(game);
      }
      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.unlockedTowerTypes, contains(TowerType.gravityWell));

      // Place the gravity well adjacent to the wave-5 path and run that wave.
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(testCharacterFor(TowerType.gravityWell));
      game.processLifecycleEvents();
      expect(game.children.whereType<TowerComponent>(), hasLength(1));

      game.startWave(); // wave 5: one durable enemy
      game.update(0.01); // spawn the enemy
      game.processLifecycleEvents();
      // See the drone bay test: firing the tower via its own update() avoids
      // a concurrent-modification error in unmounted unit tests.
      game.children.whereType<TowerComponent>().single.update(0.01);
      game.processLifecycleEvents();

      final fieldsBefore = game.children
          .whereType<GravityFieldComponent>()
          .toList();
      expect(fieldsBefore, isNotEmpty); // guards against a vacuous pass

      // End the wave (sell is build-phase only) by resolving the enemy. The
      // field's fieldDuration (2.0s) has NOT elapsed, so it would otherwise
      // linger into the next wave.
      final enemy = game.children.whereType<EnemyComponent>().single;
      enemy.applyDamage(10000);
      game.update(0.01);
      game.processLifecycleEvents();
      expect(game.snapshot.phase, GamePhase.build);

      // The lingering field is still on screen before the sell.
      final ownerTowerId = game.children
          .whereType<TowerComponent>()
          .single
          .placedTower
          .id;
      expect(
        game.children.whereType<GravityFieldComponent>().where(
          (f) => f.ownerTowerId == ownerTowerId,
        ),
        isNotEmpty,
      );

      _tapCell(game, const GridPosition(0, 1)); // select the gravity well
      game.processLifecycleEvents();
      game.sellSelectedTower();
      game.processLifecycleEvents();

      expect(
        game.children.whereType<GravityFieldComponent>().where(
          (f) => f.ownerTowerId == ownerTowerId,
        ),
        isEmpty,
      );
      expect(game.children.whereType<TowerComponent>(), isEmpty);
    });

    test(
      'sellSelectedTower cancels a drone still queued to mount when the wave ends',
      () async {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _droneBayUnlockStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // setMounted() gives add() the real enqueue-a-mount semantics: an
        // entity launched during combat is not in children until the next
        // processLifecycleEvents, so a children-only Recall sweep misses it.
        // ignore: invalid_use_of_internal_member
        game.setMounted();

        // Advance 5 empty waves so the drone bay (unlocks at wave 6) is
        // available.
        for (var wave = 0; wave < 5; wave += 1) {
          game.startWave();
          game.update(0.01);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.droneBay));
        game.processLifecycleEvents();

        game.startWave(); // wave 6: one durable enemy
        game.update(0.01); // spawn the enemy
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        // Leave it at 1hp under lethal corrosion so it dies inside the same
        // update that fires the drone bay — the drone's mount is then still
        // queued when the wave flips to build phase.
        enemy.applyDamage(enemy.maxHealth - 1, bypassArmor: true);
        enemy.applyCorrosion(damagePerSecond: 1000, duration: 1, armorShred: 0);
        _tapCell(game, const GridPosition(0, 1)); // select the bay mid-wave
        game.processLifecycleEvents();

        game.update(0.01);
        expect(feedback.firedTowerTypes, contains(TowerType.droneBay));
        expect(game.snapshot.phase, GamePhase.build);
        _selectPendingModuleIfNeeded(game);
        // The drone add is queued but not yet mounted.
        expect(game.children.whereType<DroneComponent>(), isEmpty);

        final ownerTowerId = game.snapshot.selectedTower!.id;
        game.sellSelectedTower();
        game.processLifecycleEvents();
        game.update(0.01);
        game.processLifecycleEvents();

        expect(
          game.children.whereType<DroneComponent>().where(
            (d) => d.ownerTowerId == ownerTowerId,
          ),
          isEmpty,
        );
        expect(game.children.whereType<DroneComponent>(), isEmpty);
        expect(game.children.whereType<TowerComponent>(), isEmpty);
      },
    );

    test(
      'gravity field safely resolves multiple enemies in one tick',
      () async {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _lethalGravityFieldStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // ignore: invalid_use_of_internal_member
        game.setMounted();

        for (var wave = 0; wave < 4; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.gravityWell));
        game.processLifecycleEvents();

        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        expect(game.children.whereType<EnemyComponent>(), hasLength(2));

        // Fire directly so both targets are still co-located when the field
        // receives its first tick.
        game.children.whereType<TowerComponent>().single.update(0.01);
        game.processLifecycleEvents();
        expect(game.children.whereType<GravityFieldComponent>(), isNotEmpty);

        // Both enemies are inside the same lethal field. Resolving the first
        // removes it from the provider's backing map, so the field must iterate
        // a stable snapshot before continuing to the second.
        game.update(0.01);
        game.processLifecycleEvents();

        expect(game.children.whereType<EnemyComponent>(), isEmpty);
        expect(game.snapshot.phase, GamePhase.build);
      },
    );

    test('applies campaign modifiers to session starting values', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
        campaignModifiers: const CampaignModifiers(
          bonusGold: 30,
          bonusHealth: 5,
        ),
      );

      expect(game.snapshot.gold, GameBalance.startingGold + 30);
      expect(game.snapshot.baseHealth, GameBalance.initialBaseHealth + 5);
      expect(
        game.snapshot.startingBaseHealth,
        GameBalance.initialBaseHealth + 5,
      );
    });

    test('defaults to no campaign modifiers and baseline economy', () {
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: stageWithWaveCount(2),
      );

      expect(game.snapshot.gold, GameBalance.startingGold);
      expect(game.snapshot.baseHealth, GameBalance.initialBaseHealth);
    });

    test('campaign modifiers never amplify the wave-clear gold bonus', () {
      // The removed Salvage Crew clear-bonus fraction scaled this payout;
      // campaign modifiers now carry only side-stage rewards (starting
      // gold/health, Challenge Badge), so the authored bonus pays through
      // unchanged regardless of modifiers.
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _clearBonusStage(clearBonus: 100),
        campaignModifiers: const CampaignModifiers(
          bonusGold: 30,
          bonusHealth: 5,
        ),
      );
      game.onGameResize(Vector2(800, 1200));

      final goldBefore = game.snapshot.gold;
      game.startWave();
      game.update(0);

      expect(game.snapshot.phase, GamePhase.build);
      expect(game.snapshot.gold, goldBefore + 100);
    });

    test(
      'wave-clear gold bonus is unscaled when campaign modifiers are absent',
      () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _clearBonusStage(clearBonus: 100),
        );
        game.onGameResize(Vector2(800, 1200));

        final goldBefore = game.snapshot.gold;
        game.startWave();
        game.update(0);

        expect(game.snapshot.phase, GamePhase.build);
        expect(game.snapshot.gold, goldBefore + 100);
      },
    );

    test(
      'laser tower stats resolve from base values under campaign modifiers',
      () {
        // TowerComponent resolves its stats through TowerStatsResolver.resolve.
        // Campaign modifiers no longer touch tower stats — the removed
        // laser/cryo tech bonuses were the only channels — so a placed tower
        // uses unmodified base values even with non-empty modifiers.
        const mods = CampaignModifiers(bonusGold: 100);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _singleEnemyStage(),
          campaignModifiers: mods,
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 1));
        // Haruto is rank e (multiplier 1.0) so his resolved stats sit on the
        // style base values.
        game.placeTower(Character.haruto);
        game.processLifecycleEvents();

        final component = game.children.whereType<TowerComponent>().single;
        final base = GameBalance.towerStats(TowerType.laser, level: 1);
        expect(component.stats.damage, base.damage);
      },
    );

    test('upgrading a laser tower re-resolves stats via updateTower', () {
      // Exercises the updateTower call site in upgradeSelectedTower.
      // If updateTower fails to re-resolve stats through
      // TowerStatsResolver.resolve, the upgraded tower keeps stale level-1
      // stats instead of the level-2 base damage.
      const mods = CampaignModifiers(bonusGold: 100);
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
        campaignModifiers: mods,
      );
      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(Character.haruto);
      game.processLifecycleEvents();
      _tapCell(game, const GridPosition(0, 1)); // select the placed tower
      game.processLifecycleEvents();

      game.upgradeSelectedTower();
      game.processLifecycleEvents();

      final component = game.children.whereType<TowerComponent>().single;
      final base = GameBalance.towerStats(TowerType.laser, level: 2);
      expect(component.stats.damage, base.damage);
    });

    test('specializing a laser tower re-resolves stats via updateTower', () {
      // Exercises the updateTower call site in specializeSelectedTower.
      // bonusGold covers place(50) + upgrade(70) + specialize(120) = 240.
      const mods = CampaignModifiers(bonusGold: 100);
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _singleEnemyStage(),
        campaignModifiers: mods,
      );
      game.onGameResize(Vector2(800, 1200));
      _tapCell(game, const GridPosition(0, 1));
      game.placeTower(Character.haruto);
      game.processLifecycleEvents();
      _tapCell(game, const GridPosition(0, 1)); // select the placed tower
      game.processLifecycleEvents();

      game.upgradeSelectedTower();
      game.processLifecycleEvents();

      game.upgradeSelectedTower();
      game.processLifecycleEvents();

      final component = game.children.whereType<TowerComponent>().single;
      // Haruto's fixed signature is the pulse laser, so the resolved tier-3
      // stats match the pulse profile. Character scaling never touches the
      // damage channels at rank e level 1.
      final base = GameBalance.towerStats(
        TowerType.laser,
        level: 3,
        specialization: TowerSpecialization.pulseLaser,
      );
      expect(component.stats.damage, base.damage);
    });

    test(
      'retargeting a laser tower preserves resolved stats via updateTower',
      () {
        // Exercises the updateTower call site in setTargetingMode. If
        // updateTower fails to re-resolve stats, the targeting-mode change
        // could drop resolved values.
        const mods = CampaignModifiers(bonusGold: 100);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _singleEnemyStage(),
          campaignModifiers: mods,
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(Character.haruto);
        game.processLifecycleEvents();
        _tapCell(game, const GridPosition(0, 1)); // select the placed tower
        game.processLifecycleEvents();

        game.setTargetingMode(TowerTargetingMode.strongest);
        game.processLifecycleEvents();

        final component = game.children.whereType<TowerComponent>().single;
        final base = GameBalance.towerStats(TowerType.laser, level: 1);
        expect(component.stats.damage, base.damage);
        expect(
          component.placedTower.targetingMode,
          TowerTargetingMode.strongest,
        );
      },
    );

    {
      const specialization = TowerSpecialization.singularityWell;
      test(
        'tower component retains amplified stats through ${specialization.label(englishL10n)}',
        () {
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _gravityWellUnlockStage(
              modifiers: const [StageModifier.amplifiedGravityWells],
            ),
            campaignModifiers: const CampaignModifiers(bonusGold: 1000),
          );
          game.onGameResize(Vector2(800, 1200));
          for (var wave = 0; wave < 4; wave += 1) {
            game.startWave();
            game.update(0);
            _selectPendingModuleIfNeeded(game);
          }
          _tapCell(game, const GridPosition(0, 1));
          game.placeTower(testCharacterFor(TowerType.gravityWell));
          game.processLifecycleEvents();

          var component = game.children.whereType<TowerComponent>().single;
          var base = GameBalance.towerStats(TowerType.gravityWell, level: 1);
          expect(
            component.stats.fieldRadius,
            closeTo(base.fieldRadius * 1.20, 0.001),
          );

          _tapCell(game, const GridPosition(0, 1));
          game.upgradeSelectedTower();
          component = game.children.whereType<TowerComponent>().single;
          base = GameBalance.towerStats(TowerType.gravityWell, level: 2);
          expect(
            component.stats.fieldDuration,
            closeTo(base.fieldDuration * 1.25, 0.001),
          );

          game.upgradeSelectedTower();
          component = game.children.whereType<TowerComponent>().single;
          base = GameBalance.towerStats(
            TowerType.gravityWell,
            level: 3,
            specialization: specialization,
          );
          expect(
            component.stats.fieldRadius,
            closeTo(base.fieldRadius * 1.20, 0.001),
          );
          expect(
            component.stats.fieldDuration,
            closeTo(base.fieldDuration * 1.25, 0.001),
          );
        },
      );
    }

    test(
      'restart resets base health to campaign-modifier-adjusted starting value',
      () {
        // A session created with non-zero campaign modifiers must reset back to the
        // adjusted starting values (not the unmodified baseline, and not the
        // damaged mid-wave value) after restart.
        const bonusHealth = 5;
        const bonusGold = 30;
        const adjustedStartingHealth =
            GameBalance.initialBaseHealth + bonusHealth;
        const adjustedStartingGold = GameBalance.startingGold + bonusGold;
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _lethalSingleEnemyStage(),
          campaignModifiers: const CampaignModifiers(
            bonusGold: bonusGold,
            bonusHealth: bonusHealth,
          ),
        );

        expect(game.snapshot.gold, adjustedStartingGold);
        expect(game.snapshot.baseHealth, adjustedStartingHealth);
        expect(game.snapshot.startingBaseHealth, adjustedStartingHealth);

        // Damage the base: the lethal enemy deals initialBaseHealth damage,
        // which the bonus health absorbs so the base survives but is hurt.
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        game.update(1);
        game.processLifecycleEvents();

        expect(
          game.snapshot.baseHealth,
          lessThan(adjustedStartingHealth),
          reason: 'base should be damaged before restart',
        );
        expect(game.snapshot.baseHealth, greaterThan(0));

        game.restart();

        expect(game.snapshot.phase, GamePhase.build);
        expect(game.snapshot.baseHealth, adjustedStartingHealth);
        expect(game.snapshot.startingBaseHealth, adjustedStartingHealth);
        expect(game.snapshot.gold, adjustedStartingGold);
      },
    );

    test('restart forwards refreshed run inputs to the same game session', () {
      final game = OrionDefenseGame(squad: testGameSquad);
      const refreshed = CampaignModifiers(bonusGold: 25);

      game.restart(
        campaignModifiers: refreshed,
        availableRunModules: {
          ...RunModuleUnlocks.baseModules,
          RunModuleId.relayCalibration,
        },
      );

      expect(game.campaignModifiers, refreshed);
      expect(game.snapshot.gold, GameBalance.startingGold + 25);
      expect(game.availableRunModules, contains(RunModuleId.relayCalibration));
      expect(game.snapshot.acquiredRunModules, isEmpty);
      expect(game.snapshot.pendingRunModuleOffer, isNull);
      expect(game.snapshot.phase, GamePhase.build);
    });

    test('a boss name plate is set in the language it spawned under', () {
      final l10n = lookupAppLocalizations(AppLanguage.zhHant.locale);
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _bossSummonStage(),
        l10n: l10n,
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();

      final boss = game.children.whereType<EnemyComponent>().single;
      expect(boss.bossName, (boss.stats as BossDefinition).name(l10n));
      expect(boss.bossNameLocale, AppLanguage.zhHant.locale);
    });

    test(
      'boss summons minions that path from its position and block completion',
      () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _bossSummonStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        // Spawn the boss. firstDelay (0.5s) has not elapsed, so no summon yet
        // and no concurrent-modification risk on this tick.
        game.update(0.01);
        game.processLifecycleEvents();

        final boss = game.children.whereType<EnemyComponent>().single;
        expect(boss.stats, isA<BossDefinition>());
        expect(game.snapshot.bossActive, isTrue);

        // Advance the boss directly past firstDelay to trigger the summon.
        game.update(0.5 + 0.01);
        game.processLifecycleEvents();

        final minions = game.children
            .whereType<EnemyComponent>()
            .where((e) => e.minionOf == boss.enemyId)
            .toList();
        // Boss requests count=3 per trigger but maxActive=2 caps the spawn.
        expect(minions, hasLength(2));
        for (final minion in minions) {
          expect(minion.pathProgress, closeTo(boss.pathProgress, 1e-6));
        }

        // Killing the boss leaves minions alive, blocking wave completion.
        boss.applyDamage(boss.maxHealth);
        game.processLifecycleEvents();
        game.update(0.01);
        game.processLifecycleEvents();

        expect(
          game.children.whereType<EnemyComponent>().where(
            (e) => e.minionOf != null,
          ),
          isNotEmpty,
        );
        expect(game.snapshot.bossActive, isFalse);
        expect(game.snapshot.phase, GamePhase.wave);

        // Clearing the minions completes the wave.
        for (final minion
            in game.children.whereType<EnemyComponent>().toList()) {
          minion.applyDamage(minion.maxHealth);
        }
        game.processLifecycleEvents();
        game.update(0.01);
        game.processLifecycleEvents();

        expect(game.children.whereType<EnemyComponent>(), isEmpty);
        expect(game.snapshot.phase, GamePhase.build);
      },
    );

    test(
      'corrosion applied by a projectile during super.update ticks lethal same frame',
      () async {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // FlameGame is never mounted in unit tests (no GameWidget drives the
        // lifecycle), so removeFromParent() during super.update modifies the
        // children set immediately instead of enqueueing — causing concurrent
        // modification when the projectile lands and removes itself mid-
        // iteration. setMounted() puts the game into the mounted state so
        // removals enqueue.
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        // Corrosion is NOT yet active before the projectile lands — this is
        // what makes the test prove the projectile-to-tick ordering: the
        // corrosion must be applied during super.update and then consumed by
        // _tickEnemyLogic later in the SAME frame.
        expect(enemy.isCorroded, isFalse);
        // Mount a real nanite projectile 50 units from the enemy. With
        // projectileSpeed=100 it does NOT land on update(0) (50 > max(0, 11))
        // but DOES land on update(1) (50 <= 100) during super.update, applying
        // corrosion. _tickEnemyLogic then runs in the same frame and ticks 1s
        // of corrosion → lethal. damage=10 is non-lethal so the corrosion tick
        // (not the projectile hit) must be the killer.
        final projectileStats = const TowerStats(
          type: TowerType.nanite,
          level: 1,
          cost: 0,
          upgradeCost: 0,
          specializationCost: 0,
          range: 100,
          damage: 10,
          fireInterval: 1,
          projectileSpeed: 100,
          splashRadius: 0,
          slowMultiplier: 1,
          slowDuration: 0,
          corrosionDamagePerSecond: 1000,
          corrosionDuration: 10,
          armorShred: 0,
        );
        game.add(
          ProjectileComponent(
            stats: projectileStats,
            target: enemy,
            startPosition: enemy.position + Vector2(50, 0),
            enemiesProvider: () => game.children.whereType<EnemyComponent>(),
            priority: 30,
          ),
        );
        // update(0) mounts the projectile without it landing (scaledDt=0,
        // 50 > max(0, radius=11)).
        game.update(0);
        game.processLifecycleEvents();
        expect(
          enemy.isCorroded,
          isFalse,
          reason: 'projectile must not land on the mount frame',
        );
        // dt=1: the projectile lands during super.update applying corrosion;
        // _tickEnemyLogic then ticks 1s of corrosion → lethal. If enemy
        // ticking moved before super.update, or projectile-applied effects
        // were delayed until next frame, the enemy would NOT die this frame.
        game.update(1);
        game.processLifecycleEvents();
        expect(enemy.isResolved, isTrue); // corrosion killed it this frame
        expect(game.children.whereType<EnemyComponent>(), isEmpty);
      },
    );

    test('killing a boss fires bossDefeated exactly once', () async {
      final feedback = _RecordingGameFeedback();
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _bossSummonStage(),
        gameFeedback: feedback,
      );
      game.onGameResize(Vector2(800, 1200));
      await game.onLoad();
      // FlameGame is never mounted in unit tests (no GameWidget drives the
      // lifecycle), so removeFromParent() during super.update modifies the
      // children set immediately instead of enqueueing — causing concurrent
      // modification when the projectile lands and removes itself mid-
      // iteration. setMounted() puts the game into the mounted state so
      // removals enqueue.
      // ignore: invalid_use_of_internal_member
      game.setMounted();
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();
      final boss = game.children.whereType<EnemyComponent>().single;
      expect(boss.stats, isA<BossDefinition>());

      // Advance the boss past firstDelay so minions are alive when it dies.
      // The survivors block wave completion, keeping the clear non-terminal
      // (no waveCleared) and isolating the bossDefeated cue.
      game.update(0.5 + 0.01);
      game.processLifecycleEvents();
      expect(
        game.children.whereType<EnemyComponent>().where((e) => e != boss),
        isNotEmpty,
        reason: 'summoned minions must block wave completion',
      );

      // Mount a real lethal projectile 50 units from the boss so it does NOT
      // land on update(0) (50 > max(0, 11)) but DOES land on update(1)
      // (50 <= projectileSpeed * 1). damage=5000 exceeds the boss's 5000
      // health cap via maxHealth.
      const projectileStats = TowerStats(
        type: TowerType.laser,
        level: 1,
        cost: 0,
        upgradeCost: 0,
        specializationCost: 0,
        range: 100,
        damage: 5000,
        fireInterval: 1,
        projectileSpeed: 10000,
        splashRadius: 0,
        slowMultiplier: 1,
        slowDuration: 0,
        corrosionDamagePerSecond: 0,
        corrosionDuration: 0,
        armorShred: 0,
      );
      game.add(
        ProjectileComponent(
          stats: projectileStats,
          target: boss,
          startPosition: boss.position + Vector2(50, 0),
          enemiesProvider: () => game.children.whereType<EnemyComponent>(),
          priority: 30,
        ),
      );
      game.update(0);
      game.processLifecycleEvents();
      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.bossArrived,
      ], reason: 'projectile must not land on the mount frame');

      game.update(1);
      game.processLifecycleEvents();

      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.bossArrived,
        _RecordedFeedbackCall.bossDefeated,
      ], reason: 'the kill resolves during super.update');
      // Minions survive so the wave is not complete — phase stays wave.
      expect(game.snapshot.phase, GamePhase.wave);

      // Lifecycle/update work after resolution appends nothing.
      game.update(0);
      game.processLifecycleEvents();
      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.bossArrived,
        _RecordedFeedbackCall.bossDefeated,
      ]);
    });

    test(
      'final-boss kill and mission victory fire in one frame in order',
      () async {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _singleBossVictoryStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // FlameGame is never mounted in unit tests (no GameWidget drives the
        // lifecycle), so removeFromParent() during super.update modifies the
        // children set immediately instead of enqueueing — causing concurrent
        // modification when the projectile lands and removes itself mid-
        // iteration. setMounted() puts the game into the mounted state so
        // removals enqueue.
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final boss = game.children.whereType<EnemyComponent>().single;
        expect(boss.stats, isA<BossDefinition>());

        // Lethal projectile 50 units from the boss: lands on update(1) during
        // super.update (kill → bossDefeated), then _finishWaveIfComplete runs
        // later in the SAME frame (victory → missionVictory).
        const projectileStats = TowerStats(
          type: TowerType.laser,
          level: 1,
          cost: 0,
          upgradeCost: 0,
          specializationCost: 0,
          range: 100,
          damage: 1000,
          fireInterval: 1,
          projectileSpeed: 10000,
          splashRadius: 0,
          slowMultiplier: 1,
          slowDuration: 0,
          corrosionDamagePerSecond: 0,
          corrosionDuration: 0,
          armorShred: 0,
        );
        game.add(
          ProjectileComponent(
            stats: projectileStats,
            target: boss,
            startPosition: boss.position + Vector2(50, 0),
            enemiesProvider: () => game.children.whereType<EnemyComponent>(),
            priority: 30,
          ),
        );
        // update(0) mounts the projectile without it landing (scaledDt=0,
        // 50 > max(0, radius=11)).
        game.update(0);
        game.processLifecycleEvents();
        // dt=1: the projectile lands during super.update, killing the boss.
        // _finishWaveIfComplete then clears the only wave → victory.
        game.update(1);
        game.processLifecycleEvents();

        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.bossArrived,
          _RecordedFeedbackCall.bossDefeated,
          _RecordedFeedbackCall.missionVictory,
        ]);
        expect(game.snapshot.phase, GamePhase.won);

        // Follow-up frames must not replay or add a waveCleared token.
        game.update(0);
        game.processLifecycleEvents();
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.bossArrived,
          _RecordedFeedbackCall.bossDefeated,
          _RecordedFeedbackCall.missionVictory,
        ]);
      },
    );

    test('defeat mid-tick stops ticking remaining enemies', () {
      final feedback = _RecordingGameFeedback();
      var stageWonCalls = 0;
      final game = OrionDefenseGame(
        squad: testGameSquad,
        stage: _twoEnemyDefeatStage(),
        gameFeedback: feedback,
        onStageWon: (_) => stageWonCalls += 1,
      );
      game.onGameResize(Vector2(800, 1200));
      game.startWave();
      game.update(0.01);
      game.processLifecycleEvents();
      // With spawnInterval=0, both enemies are already on the board before the
      // lethal update — the trailing one must NOT be dispatched as killed or
      // reach-base, and no fresh enemy may be spawned after defeat.
      final enemiesBeforeLethal = game.children
          .whereType<EnemyComponent>()
          .toList();
      expect(enemiesBeforeLethal, hasLength(2));
      final goldBefore = game.snapshot.gold;
      // Advance: the lead enemy reaches base and defeats the player.
      // The loop must break so the trailing enemy is NOT dispatched as killed.
      game.update(60);
      game.processLifecycleEvents();
      expect(game.snapshot.phase, GamePhase.lost);
      expect(stageWonCalls, 0, reason: 'a defeat never completes a stage');
      expect(
        feedback.calls,
        [_RecordedFeedbackCall.waveStarted, _RecordedFeedbackCall.baseDefeated],
        reason: 'base defeat fires exactly once on the wave → lost transition',
      );
      // reach-base never rewards gold; a spurious onKilled for the trailing
      // enemy would have called rewardKill and increased gold.
      expect(game.snapshot.gold, goldBefore);
      // _handleEnemyReachedBase runs _clearCombatComponents on defeat, and the
      // post-tick phase guard prevents _spawnWaveEnemies from repopulating the
      // board. No remainder enemy may survive or be freshly spawned.
      expect(game.children.whereType<EnemyComponent>(), isEmpty);

      // A follow-up frame after defeat must not replay the cue.
      game.update(0);
      expect(feedback.calls, [
        _RecordedFeedbackCall.waveStarted,
        _RecordedFeedbackCall.baseDefeated,
      ], reason: 'post-defeat updates must not replay base defeat');
    });

    test(
      'onKilled fires exactly once when lethal damage lands on a would-overrun frame',
      () async {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // FlameGame is never mounted in unit tests (no GameWidget drives the
        // lifecycle), so removeFromParent() during super.update modifies the
        // children set immediately instead of enqueueing — causing concurrent
        // modification when a projectile lands and removes itself mid-iteration.
        // setMounted() puts the game into the mounted state so removals enqueue.
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        // _oneEnemyStage path is [(50,50),(150,50)] (length 100); speed 10.
        // Advance until the enemy is 1 unit from the base so the next tick
        // would overrun it.
        game.update(9.9);
        game.processLifecycleEvents();
        expect(enemy.isAlive, isTrue);
        expect(enemy.position.x, closeTo(149, 0.5));
        final goldBefore = game.snapshot.gold;
        final baseHealthBefore = game.snapshot.baseHealth;
        // Mount a real lethal projectile 50 units from the enemy so it does NOT
        // land on update(0) (50 > target.radius 11) but DOES land on update(1)
        // (50 <= projectileSpeed*1 = 100). This makes the kill and the would-be
        // overrun compete on the same frame.
        final projectileStats = const TowerStats(
          type: TowerType.laser,
          level: 1,
          cost: 0,
          upgradeCost: 0,
          specializationCost: 0,
          range: 100,
          damage: 100,
          fireInterval: 1,
          projectileSpeed: 100,
          splashRadius: 0,
          slowMultiplier: 1,
          slowDuration: 0,
        );
        game.add(
          ProjectileComponent(
            stats: projectileStats,
            target: enemy,
            startPosition: enemy.position + Vector2(50, 0),
            enemiesProvider: () => game.children.whereType<EnemyComponent>(),
            priority: 30,
          ),
        );
        // update(0) mounts the projectile without it landing (scaledDt=0,
        // 50 > max(0, radius=11)) and without advancing the enemy.
        game.update(0);
        game.processLifecycleEvents();
        expect(
          game.snapshot.gold,
          goldBefore,
          reason: 'projectile must not land on the mount frame',
        );
        // dt=1: the projectile lands (50 <= 100) during super.update, killing
        // the enemy and dispatching onKilled. _tickEnemyLogic then runs but the
        // enemy is already removed from _activeEnemyComponents — the would-be
        // overrun is preempted by the kill.
        game.update(1);
        game.processLifecycleEvents();
        // Only the kill callback path wins: gold awarded exactly once.
        expect(game.snapshot.gold, goldBefore + enemy.stats.goldReward);
        // Base health unchanged — reach-base was preempted by the kill.
        expect(game.snapshot.baseHealth, baseHealthBefore);
        // The enemy is gone; no duplicate resolution is possible.
        expect(game.children.whereType<EnemyComponent>(), isEmpty);
      },
    );

    test(
      'overlay drops slow/corrosion on tick expiry without an external apply',
      () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        enemy.applySlow(multiplier: 0.5, duration: 1);
        enemy.applyCorrosion(damagePerSecond: 1, duration: 1, armorShred: 0);
        expect(enemy.overlayState.badges, contains(EnemyOverlayBadge.slowed));
        game.update(1);
        game.processLifecycleEvents(); // both expire via tick
        expect(enemy.isSlowed, isFalse);
        expect(enemy.isCorroded, isFalse);
        expect(
          enemy.overlayState.badges,
          isNot(contains(EnemyOverlayBadge.slowed)),
        );
      },
    );

    group('tower placement preview', () {
      // 800x1200 lays the 8x12 board out at exactly 100px cells, origin (0,0).
      Offset cellPoint(GridPosition position) => BoardLayout.cellCenter(
        position,
        cellSize: 100,
        boardOrigin: Offset.zero,
      );

      BoardComponent boardOf(OrionDefenseGame game) =>
          game.children.whereType<BoardComponent>().single;

      test('begin preview stores tower type but mutates nothing', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));

        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));

        expect(game.placementPreview.character, Character.hikari);
        expect(game.snapshot.gold, GameBalance.startingGold);
        expect(game.children.whereType<TowerComponent>(), isEmpty);
        expect(game.snapshot.selectedCell, isNull);
        expect(game.snapshot.selectedTower, isNull);
      });

      test('update maps GameWidget-local pointer through boardCellAt', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));

        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        expect(game.placementPreview.cell, const GridPosition(2, 0));
      });

      test('valid empty cell previews allowed with a resolved range', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));

        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        expect(game.placementPreview.allowed, isTrue);
        expect(
          game.placementPreview.range,
          GameBalance.towerStats(TowerType.laser, level: 1).range,
        );
      });

      test('path cell previews denied', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));

        game.updateTowerPlacementPreview(cellPoint(const GridPosition(0, 1)));

        expect(game.placementPreview.cell, const GridPosition(0, 1));
        expect(game.placementPreview.allowed, isFalse);
        expect(game.placementPreview.range, 0);
      });

      test('occupied cell previews denied', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(2, 0));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.cryo));

        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        expect(game.placementPreview.allowed, isFalse);
      });

      test(
        'off-squad member previews denied when game API is invoked directly',
        () {
          // The default starter squad is Haruto + Mio; Elena is not in it.
          final game = OrionDefenseGame();
          game.onGameResize(Vector2(800, 1200));
          game.beginTowerPlacementPreview(Character.elena);

          game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

          expect(game.placementPreview.character, Character.elena);
          expect(game.placementPreview.cell, const GridPosition(2, 0));
          expect(game.placementPreview.allowed, isFalse);
        },
      );

      test('insufficient gold previews denied', () {
        final laserCost = GameBalance.towerStats(
          TowerType.laser,
          level: 1,
        ).cost;
        final game = OrionDefenseGame(
          squad: testGameSquad,
          campaignModifiers: const CampaignModifiers(bonusGold: -149),
        );
        game.onGameResize(Vector2(800, 1200));
        expect(game.snapshot.gold, lessThan(laserCost));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));

        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        expect(game.placementPreview.allowed, isFalse);
        expect(game.placementPreview.range, 0);
      });

      test('preview spends no gold and creates no tower', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));

        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(4, 0)));

        expect(game.snapshot.gold, GameBalance.startingGold);
        expect(game.children.whereType<TowerComponent>(), isEmpty);
        expect(game.snapshot.phase, GamePhase.build);
      });

      test('preview fields replace normal selected-cell render state', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        final board = boardOf(game);
        _tapCell(game, const GridPosition(2, 0));
        expect(board.selectedCell, const GridPosition(2, 0));
        expect(board.showsSelectionHighlight, isTrue);

        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        expect(board.previewActive, isTrue);
        expect(board.previewCandidate, const GridPosition(2, 0));
        expect(board.previewAllowed, isTrue);
        expect(board.showsSelectionHighlight, isFalse);

        // Denied candidate state is what drives the board's non-color-only
        // ✗ glyph paint over the blocked fill (column 0, row 1 is a path
        // cell, so it always resolves denied).
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(0, 1)));
        expect(board.previewActive, isTrue);
        expect(board.previewCandidate, const GridPosition(0, 1));
        expect(board.previewAllowed, isFalse);

        game.cancelTowerPlacementPreview();
        expect(board.previewActive, isFalse);
        expect(board.showsSelectionHighlight, isTrue);
      });

      test(
        'null/off-board update clears candidate and range but keeps preview',
        () {
          final game = OrionDefenseGame(squad: testGameSquad);
          game.onGameResize(Vector2(800, 1200));
          game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
          game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));
          expect(game.placementPreview.cell, isNotNull);

          game.updateTowerPlacementPreview(const Offset(-40, -40));

          expect(game.placementPreview.character, Character.hikari);
          expect(game.placementPreview.cell, isNull);
          expect(game.placementPreview.allowed, isFalse);
          expect(game.placementPreview.range, 0);
        },
      );

      test('off-board final commit cancels and never uses _selectedCell', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(2, 0)); // selection must not be used
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(4, 0)));

        game.commitTowerPlacementPreview(const Offset(5000, 5000));

        expect(game.children.whereType<TowerComponent>(), isEmpty);
        expect(game.snapshot.gold, GameBalance.startingGold);
        expect(game.placementPreview.character, isNull);
      });

      test(
        'valid final commit places exactly one tower and spends one cost',
        () {
          final game = OrionDefenseGame(squad: testGameSquad);
          game.onGameResize(Vector2(800, 1200));
          final laserCost = GameBalance.towerStats(
            TowerType.laser,
            level: 1,
          ).cost;
          game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
          game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

          game.commitTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

          expect(game.children.whereType<TowerComponent>(), hasLength(1));
          expect(game.snapshot.gold, GameBalance.startingGold - laserCost);
          expect(game.placementPreview.character, isNull);
          expect(game.snapshot.selectedCell, isNull);
        },
      );

      test('invalid commit places nothing and clears preview', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(0, 1)));

        game.commitTowerPlacementPreview(cellPoint(const GridPosition(0, 1)));

        expect(game.children.whereType<TowerComponent>(), isEmpty);
        expect(game.snapshot.gold, GameBalance.startingGold);
        expect(game.placementPreview.character, isNull);
        expect(game.snapshot.feedback, 'Cannot deploy on the enemy path.');
      });

      test('cancel clears preview', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        game.cancelTowerPlacementPreview();

        expect(game.placementPreview.character, isNull);
        expect(game.placementPreview.cell, isNull);
        expect(game.placementPreview.allowed, isFalse);
        expect(game.placementPreview.range, 0);
      });

      test('miss-tap clears leftover preview; active drag blocks tap', () {
        final game = OrionDefenseGame(squad: testGameSquad);
        game.onGameResize(Vector2(800, 1200));
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        // No drag in flight (the rail vanished mid-drag, leaving the
        // preview behind): the miss-tap clears the selection and the
        // leftover preview with it, as it did before the camera work.
        _tapPoint(game, Vector2(850, 1100));
        expect(game.placementPreview.character, isNull);
        expect(game.snapshot.selectedCell, isNull);

        // While a drag is actually in flight, a separate finger's
        // board release must not clear the preview out from under it.
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
        game.setTowerPlacementDragActive(true);
        _tapPoint(game, Vector2(850, 1100));
        expect(game.placementPreview.character, isNotNull);

        // The drag ending without a commit/cancel (rail gone) unblocks
        // taps again: the next miss-tap clears the leftover preview.
        game.setTowerPlacementDragActive(false);
        _tapPoint(game, Vector2(850, 1100));
        expect(game.placementPreview.character, isNull);
      });

      test(
        'startWave, restart, sell, and place cleanup cannot leave preview',
        () {
          final game = OrionDefenseGame(squad: testGameSquad);
          game.onGameResize(Vector2(800, 1200));

          game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
          game.startWave();
          expect(game.placementPreview.character, isNull);

          game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
          game.restart();
          expect(game.placementPreview.character, isNull);

          // Select before beginning the preview; placing then cleans
          // the preview up.
          _tapCell(game, const GridPosition(2, 0));
          game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
          game.placeTower(testCharacterFor(TowerType.laser));
          game.processLifecycleEvents();
          expect(game.placementPreview.character, isNull); // place cleans up

          _tapCell(game, const GridPosition(2, 0)); // select the placed tower
          game.beginTowerPlacementPreview(testCharacterFor(TowerType.cryo));
          game.sellSelectedTower();
          game.processLifecycleEvents();
          expect(game.placementPreview.character, isNull);
        },
      );

      test('allowed returnToMap clears preview before callback', () {
        Character? previewTypeAtCallback;
        OrionDefenseGame? gameRef;
        final game = OrionDefenseGame(
          squad: testGameSquad,
          onReturnToMap: () {
            previewTypeAtCallback = gameRef?.placementPreview.character;
          },
        );
        gameRef = game;
        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));

        game.returnToMap();

        expect(previewTypeAtCallback, isNull);
        expect(game.placementPreview.character, isNull);
      });

      test('Long Sight preview range uses the session resolver pipeline', () {
        final picker = _FixedModuleOfferPicker([
          const [
            RunModuleId.heavyCaliber,
            RunModuleId.overclockRelay,
            RunModuleId.longSight,
          ],
        ]);
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(8),
          moduleOfferPicker: picker,
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0); // clear wave 1
        game.startWave();
        game.update(0); // clear wave 2, opening draft 1
        final offer = game.snapshot.pendingRunModuleOffer!;
        game.selectRunModule(offer.offerId, RunModuleId.longSight);

        game.beginTowerPlacementPreview(testCharacterFor(TowerType.laser));
        game.updateTowerPlacementPreview(cellPoint(const GridPosition(2, 0)));

        // Expected value from GameBalance only — never the resolver under
        // test — with Long Sight as the only range modifier.
        final baseRange = GameBalance.towerStats(
          TowerType.laser,
          level: 1,
        ).range;
        expect(game.placementPreview.range, closeTo(baseRange * 1.15, 0.001));
        expect(game.placementPreview.range, greaterThan(baseRange));
      });
    });

    group('combat feedback cues', () {
      test('kill emits one enemyDestroyed cue and preserves the reward', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        final goldBefore = game.snapshot.gold;
        final killOrigin = enemy.position.clone();
        final killRadius = enemy.radius;

        enemy.applyDamage(9999);
        game.processLifecycleEvents();

        expect(game.snapshot.gold, goldBefore + enemy.stats.goldReward);
        final cues = game.children
            .whereType<CombatFeedbackComponent>()
            .toList();
        expect(cues, hasLength(1));
        expect(cues.single.kind, CombatFeedbackKind.enemyDestroyed);
        // The burst must sit on the killed enemy, not board origin/zero radius.
        expect(cues.single.origin, killOrigin);
        expect(cues.single.radius, killRadius);
        expect(killRadius, greaterThan(0));
      });

      test('non-losing leak emits one coreImpact cue and damages the base', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        final baseHealthBefore = game.snapshot.baseHealth;

        game.update(11);
        game.processLifecycleEvents();

        expect(
          game.snapshot.baseHealth,
          baseHealthBefore - enemy.stats.baseDamage,
        );
        expect(game.snapshot.phase, isNot(GamePhase.lost));
        final cues = game.children
            .whereType<CombatFeedbackComponent>()
            .toList();
        expect(cues, hasLength(1));
        expect(cues.single.kind, CombatFeedbackKind.coreImpact);
        // The mark must sit on the leaked enemy's last position (the enemy
        // stops ticking once removed, so its position is frozen at the leak).
        expect(cues.single.origin, enemy.position);
        expect(cues.single.radius, enemy.radius);
      });

      test('losing leak does not leave a queued coreImpact cue behind', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _lethalSingleEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        expect(game.children.whereType<EnemyComponent>(), hasLength(1));

        // The lethal leak queues the coreImpact cue and runs defeat cleanup in
        // the same frame. The cue is not in `children` until the next
        // lifecycle pass, so cleanup must cancel the pending add rather than
        // only sweeping attached components.
        game.update(1);
        game.processLifecycleEvents();

        expect(game.snapshot.phase, GamePhase.lost);
        // The cue was emitted on the losing path before cleanup swept it;
        // without this the empty-children check below would pass vacuously.
        expect(game.emittedFeedbackCueCount, 1);
        expect(game.children.whereType<CombatFeedbackComponent>(), isEmpty);
        // Clearing the tracking set is what drops the still-queued add —
        // Flame does not mark it isRemoved until it mounts.
        expect(game.trackedFeedbackCueCount, 0);
      });

      test('new cues prune expired entries from feedback tracking', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _twoEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemies = game.children.whereType<EnemyComponent>().toList();
        expect(enemies, hasLength(2));

        enemies.first.applyDamage(9999);
        game.processLifecycleEvents();
        expect(game.trackedFeedbackCueCount, 1);

        // Let the first cue expire, then emit another: the dead entry must be
        // pruned instead of lingering until combat teardown. Cues hold their
        // clock at zero until first drawn, so render once before aging it.
        _renderCues(game);
        game.update(1);
        game.processLifecycleEvents();
        expect(game.children.whereType<CombatFeedbackComponent>(), isEmpty);

        enemies.last.applyDamage(9999);
        game.processLifecycleEvents();
        expect(game.trackedFeedbackCueCount, 1);
      });

      test('restart removes outstanding combat feedback cues', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        game.children.whereType<EnemyComponent>().single.applyDamage(9999);
        game.processLifecycleEvents();
        expect(
          game.children.whereType<CombatFeedbackComponent>(),
          isNotEmpty,
          reason: 'kill cue must exist before restart sweeps it',
        );

        game.restart();
        game.processLifecycleEvents();

        expect(game.children.whereType<CombatFeedbackComponent>(), isEmpty);
      });
    });

    group('combat sound emission hooks', () {
      // Places [type] in range of the path start, lets it fire once at the
      // two co-located enemies, and lands the projectile, returning the
      // single resolved impact cue through the real resolution pipeline.
      CombatFeedbackComponent landImpactOnColocatedEnemies(
        OrionDefenseGame game, {
        required Character member,
      }) {
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        for (var wave = 0; wave < 2; wave += 1) {
          game.startWave();
          game.update(0); // clear the empty unlock wave
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(member);
        game.processLifecycleEvents();

        game.startWave(); // wave 3: two co-located durable enemies
        game.update(0.01);
        game.processLifecycleEvents();
        expect(game.children.whereType<EnemyComponent>(), hasLength(2));

        game.children.whereType<TowerComponent>().single.update(0.01); // fire
        game.update(1); // the projectile lands mid-frame
        game.processLifecycleEvents();

        final cues = game.children
            .whereType<CombatFeedbackComponent>()
            .toList();
        expect(cues, hasLength(1));
        return cues.single;
      }

      test('projectile tower emits one typed towerFired per shot', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();

        game.startWave();
        game.update(0.01); // spawn the enemy after super.update
        game.processLifecycleEvents();

        game.children.whereType<TowerComponent>().single.update(0.01);
        game.processLifecycleEvents();
        expect(feedback.calls, [
          _RecordedFeedbackCall.towerConfirmed,
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.towerFired,
        ]);
        expect(feedback.firedTowerTypes, [TowerType.laser]);

        // The next shot after the fire interval fires again: one token per
        // launch, never per frame. One update consumes the interval; the
        // following frame launches.
        final tower = game.children.whereType<TowerComponent>().single;
        tower.update(tower.stats.fireInterval);
        game.processLifecycleEvents();
        expect(feedback.firedTowerTypes, [TowerType.laser]);
        tower.update(0.01);
        game.processLifecycleEvents();
        expect(feedback.firedTowerTypes, [TowerType.laser, TowerType.laser]);
      });

      test('gravity well emits towerFired when its field is tracked', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _gravityWellUnlockStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));

        for (var wave = 0; wave < 4; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.gravityWell));
        game.processLifecycleEvents();

        game.startWave(); // wave 5: one durable enemy
        game.update(0.01);
        game.processLifecycleEvents();
        game.children.whereType<TowerComponent>().single.update(0.01);
        game.processLifecycleEvents();

        expect(game.children.whereType<GravityFieldComponent>(), hasLength(1));
        expect(feedback.firedTowerTypes, [TowerType.gravityWell]);
      });

      test(
        'drone bay emits one towerFired per batch and stays silent at capacity',
        () {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _droneBayUnlockStage(),
            gameFeedback: feedback,
          );
          game.onGameResize(Vector2(800, 1200));

          for (var wave = 0; wave < 5; wave += 1) {
            game.startWave();
            game.update(0);
            game.processLifecycleEvents();
            _selectPendingModuleIfNeeded(game);
          }
          _tapCell(game, const GridPosition(0, 1));
          game.placeTower(testCharacterFor(TowerType.droneBay));
          game.processLifecycleEvents();

          game.startWave(); // wave 6: one durable enemy
          game.update(0.01);
          game.processLifecycleEvents();

          final tower = game.children.whereType<TowerComponent>().single;
          // Run modules resolved during the unlock loop may scale the fire
          // interval, so read it off the live tower stats.
          final fireInterval = tower.stats.fireInterval;
          tower.update(0.01); // batch 1: two drones, one sound
          game.processLifecycleEvents();
          expect(game.children.whereType<DroneComponent>(), hasLength(2));
          expect(feedback.firedTowerTypes, [TowerType.droneBay]);

          // One update consumes the fire interval without launching; the
          // next frame fires batch 2: two more drones, still one sound.
          tower.update(fireInterval);
          game.processLifecycleEvents();
          expect(game.children.whereType<DroneComponent>(), hasLength(2));
          tower.update(0.01);
          game.processLifecycleEvents();
          expect(game.children.whereType<DroneComponent>(), hasLength(4));
          expect(feedback.firedTowerTypes, [
            TowerType.droneBay,
            TowerType.droneBay,
          ]);

          // Bay at per-tower capacity → no launch, no firing sound.
          tower.update(fireInterval);
          tower.update(0.01);
          game.processLifecycleEvents();
          expect(game.children.whereType<DroneComponent>(), hasLength(4));
          expect(feedback.firedTowerTypes, hasLength(2));
        },
      );

      test('_launchProjectile returns true for a queued projectile', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();

        game.startWave();
        game.update(0.01); // spawn the enemy after super.update
        game.processLifecycleEvents();

        final tower = game.children.whereType<TowerComponent>().single;
        final enemy = game.children.whereType<EnemyComponent>().single;
        expect(game.children.whereType<ProjectileComponent>(), isEmpty);

        expect(tower.launchProjectile(tower, enemy), isTrue);
        final projectile = game.children
            .whereType<ProjectileComponent>()
            .single;
        expect(projectile.position, tower.position);
      });

      test('_launchProjectile returns true for a tracked gravity field', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _gravityWellUnlockStage(),
        );
        game.onGameResize(Vector2(800, 1200));

        for (var wave = 0; wave < 4; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.gravityWell));
        game.processLifecycleEvents();

        game.startWave(); // wave 5: one durable enemy
        game.update(0.01);
        game.processLifecycleEvents();

        final tower = game.children.whereType<TowerComponent>().single;
        final enemy = game.children.whereType<EnemyComponent>().single;
        expect(game.children.whereType<GravityFieldComponent>(), isEmpty);

        expect(tower.launchProjectile(tower, enemy), isTrue);
        final field = game.children.whereType<GravityFieldComponent>().single;
        expect(field.position, enemy.position);
      });

      test(
        '_launchDrones returns true for a partial batch and false at capacity',
        () {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _droneBayUnlockStage(),
            gameFeedback: feedback,
          );
          game.onGameResize(Vector2(800, 1200));

          for (var wave = 0; wave < 5; wave += 1) {
            game.startWave();
            game.update(0);
            game.processLifecycleEvents();
            _selectPendingModuleIfNeeded(game);
          }
          _tapCell(game, const GridPosition(0, 1));
          game.placeTower(testCharacterFor(TowerType.droneBay));
          game.processLifecycleEvents();

          game.startWave(); // wave 6: one durable enemy
          game.update(0.01);
          game.processLifecycleEvents();

          final tower = game.children.whereType<TowerComponent>().single;
          final enemy = game.children.whereType<EnemyComponent>().single;

          // Batch 1: a full batch of two, one sound.
          expect(tower.launchProjectile(tower, enemy), isTrue);
          expect(game.children.whereType<DroneComponent>(), hasLength(2));
          expect(feedback.firedTowerTypes, [TowerType.droneBay]);

          // Raise the bay to level 2 (requested 3, cap 6) without touching
          // session gold, so a partial batch becomes reachable: batches of
          // two can never land mid-cap at level 1.
          tower.updateTower(tower.placedTower.upgraded());

          // Batch 2: three more drones, five active of the six cap.
          expect(tower.launchProjectile(tower, enemy), isTrue);
          expect(game.children.whereType<DroneComponent>(), hasLength(5));

          // Batch 3: partially capped — one drone instead of the requested
          // three still counts as a successful (true, one-sound) launch.
          expect(tower.launchProjectile(tower, enemy), isTrue);
          expect(game.children.whereType<DroneComponent>(), hasLength(6));
          expect(feedback.firedTowerTypes, [
            TowerType.droneBay,
            TowerType.droneBay,
            TowerType.droneBay,
          ]);

          // Cap reached — per-tower and session caps coincide with a single
          // bay — returns false with zero new drones and zero towerFired.
          expect(tower.launchProjectile(tower, enemy), isFalse);
          expect(game.children.whereType<DroneComponent>(), hasLength(6));
          expect(feedback.firedTowerTypes, hasLength(3));
        },
      );

      test(
        'allowedDroneLaunchesFor mirrors the launch cap without mutating',
        () {
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _droneBayUnlockStage(),
          );
          game.onGameResize(Vector2(800, 1200));

          for (var wave = 0; wave < 5; wave += 1) {
            game.startWave();
            game.update(0);
            game.processLifecycleEvents();
            _selectPendingModuleIfNeeded(game);
          }
          _tapCell(game, const GridPosition(0, 1));
          game.placeTower(testCharacterFor(TowerType.droneBay));
          game.processLifecycleEvents();

          game.startWave(); // wave 6: one durable enemy
          game.update(0.01);
          game.processLifecycleEvents();

          final tower = game.children.whereType<TowerComponent>().single;
          final enemy = game.children.whereType<EnemyComponent>().single;
          // A non-drone member off-board: the helper must report zero for it.
          final laser = TowerComponent(
            tower: PlacedTower(
              id: 99,
              character: testCharacterFor(TowerType.laser),
              position: const GridPosition(7, 11),
            ),
            center: Vector2.zero(),
            resolveStats: (tower) =>
                GameBalance.towerStats(tower.type, level: tower.level),
            acquireTarget: (_) => null,
            launchProjectile: (_, _) => true,
          );

          // Non-drone style: always zero.
          expect(game.allowedDroneLaunchesFor(laser), 0);

          // No active drones: the full requested batch, stable across calls.
          expect(game.allowedDroneLaunchesFor(tower), tower.stats.droneCount);
          expect(game.allowedDroneLaunchesFor(tower), tower.stats.droneCount);

          // One batch halves the remaining per-tower and session capacity;
          // the helper call itself left nothing mutated.
          expect(tower.launchProjectile(tower, enemy), isTrue);
          expect(game.children.whereType<DroneComponent>(), hasLength(2));
          expect(game.allowedDroneLaunchesFor(tower), 2);
          expect(game.allowedDroneLaunchesFor(tower), 2);

          // Second batch reaches the per-tower cap — with a single bay that is
          // also the session cap — and the helper and the launcher agree it is
          // empty.
          expect(tower.launchProjectile(tower, enemy), isTrue);
          expect(game.children.whereType<DroneComponent>(), hasLength(4));
          expect(game.allowedDroneLaunchesFor(tower), 0);
          expect(tower.launchProjectile(tower, enemy), isFalse);
        },
      );

      test(
        'session cap exhausts a launch whose own per-tower limit has room',
        () {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _droneBayUnlockStage(),
            gameFeedback: feedback,
          );
          game.onGameResize(Vector2(800, 1200));

          for (var wave = 0; wave < 5; wave += 1) {
            game.startWave();
            game.update(0);
            game.processLifecycleEvents();
            _selectPendingModuleIfNeeded(game);
          }
          _tapCell(game, const GridPosition(0, 1));
          game.placeTower(testCharacterFor(TowerType.droneBay));
          game.processLifecycleEvents();

          game.startWave(); // wave 6: one durable enemy
          game.update(0.01);
          game.processLifecycleEvents();

          final tower = game.children.whereType<TowerComponent>().single;
          final enemy = game.children.whereType<EnemyComponent>().single;

          // Off-board bay that is never registered with the game, so it
          // cannot raise the session cap: it requests 4 with its own cap at
          // 12, so its own limit always has room. The real launcher is read
          // off the placed tower's public field.
          final offBoard = TowerComponent(
            tower: PlacedTower(
              id: 99,
              character: testCharacterFor(TowerType.droneBay),
              position: const GridPosition(7, 11),
            ),
            center: Vector2(12, 34),
            resolveStats: (placed) => const TowerStats(
              type: TowerType.droneBay,
              level: 1,
              cost: 0,
              upgradeCost: 0,
              specializationCost: 0,
              range: 150,
              damage: 0,
              fireInterval: 2.5,
              projectileSpeed: 0,
              splashRadius: 0,
              slowMultiplier: 1,
              slowDuration: 0,
              droneCount: 4,
              droneLifetime: 4,
              droneDamage: 8,
              droneAttackInterval: 0.65,
              maxActiveDrones: 12,
            ),
            acquireTarget: (_) => null,
            launchProjectile: tower.launchProjectile,
          );

          // The session cap is the placed bay's own cap (4), so the
          // off-board bay may spend all of it — its own 12-drone limit is
          // not what binds here.
          expect(game.allowedDroneLaunchesFor(offBoard), 4);

          // The placed bay spends the session cap: two batches of two.
          expect(tower.launchProjectile(tower, enemy), isTrue);
          expect(tower.launchProjectile(tower, enemy), isTrue);
          expect(game.children.whereType<DroneComponent>(), hasLength(4));

          // Session exhausted while the off-board bay's own limit still has
          // room: the helper reports zero and the launcher refuses — no new
          // drones and no firing sound.
          expect(game.allowedDroneLaunchesFor(offBoard), 0);
          expect(offBoard.launchProjectile(offBoard, enemy), isFalse);
          expect(game.children.whereType<DroneComponent>(), hasLength(4));
          expect(feedback.firedTowerTypes, [
            TowerType.droneBay,
            TowerType.droneBay,
          ]);
        },
      );

      test('launched entities keep priorities, starts and launch order', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _droneBayUnlockStage(),
        );
        game.onGameResize(Vector2(800, 1200));

        for (var wave = 0; wave < 5; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.droneBay));
        game.processLifecycleEvents();

        game.startWave(); // wave 6: one durable enemy
        game.update(0.01);
        game.processLifecycleEvents();

        final tower = game.children.whereType<TowerComponent>().single;
        final enemy = game.children.whereType<EnemyComponent>().single;
        final launcher = tower.launchProjectile;

        // Off-board projectile and field towers driven through the same
        // real launcher, plus an off-board bay so two distinguishable
        // drone batches (different owner ids) can be launched in order.
        final shooter = TowerComponent(
          tower: PlacedTower(
            id: 97,
            character: testCharacterFor(TowerType.laser),
            position: const GridPosition(7, 9),
          ),
          center: Vector2(10, 20),
          resolveStats: (placed) =>
              GameBalance.towerStats(TowerType.laser, level: 1),
          acquireTarget: (_) => null,
          launchProjectile: launcher,
        );
        final well = TowerComponent(
          tower: PlacedTower(
            id: 98,
            character: testCharacterFor(TowerType.gravityWell),
            position: const GridPosition(7, 10),
          ),
          center: Vector2(30, 40),
          resolveStats: (placed) =>
              GameBalance.towerStats(TowerType.gravityWell, level: 1),
          acquireTarget: (_) => null,
          launchProjectile: launcher,
        );
        final offBoardBay = TowerComponent(
          tower: PlacedTower(
            id: 99,
            character: testCharacterFor(TowerType.droneBay),
            position: const GridPosition(7, 11),
          ),
          center: Vector2(50, 60),
          resolveStats: (placed) => const TowerStats(
            type: TowerType.droneBay,
            level: 1,
            cost: 0,
            upgradeCost: 0,
            specializationCost: 0,
            range: 150,
            damage: 0,
            fireInterval: 2.5,
            projectileSpeed: 0,
            splashRadius: 0,
            slowMultiplier: 1,
            slowDuration: 0,
            droneCount: 4,
            droneLifetime: 4,
            droneDamage: 8,
            droneAttackInterval: 0.65,
            maxActiveDrones: 12,
          ),
          acquireTarget: (_) => null,
          launchProjectile: launcher,
        );

        expect(shooter.launchProjectile(shooter, enemy), isTrue);
        expect(well.launchProjectile(well, enemy), isTrue);
        expect(tower.launchProjectile(tower, enemy), isTrue);
        expect(offBoardBay.launchProjectile(offBoardBay, enemy), isTrue);
        game.processLifecycleEvents();

        // The historical priorities are untouched.
        final field = game.children.whereType<GravityFieldComponent>().single;
        final projectile = game.children
            .whereType<ProjectileComponent>()
            .single;
        final drones = game.children.whereType<DroneComponent>().toList();
        expect(field.priority, 25);
        expect(projectile.priority, 30);
        expect(drones.map((drone) => drone.priority), everyElement(35));

        // Physical starts are unchanged: the projectile leaves the
        // shooter, the field anchors on the target, and every drone
        // lifts off from its own tower.
        expect(projectile.position, shooter.position);
        expect(field.position, enemy.position);
        expect(
          drones.take(2).map((drone) => drone.position),
          everyElement(tower.position),
        );
        expect(
          drones.skip(2).map((drone) => drone.position),
          everyElement(offBoardBay.position),
        );

        // Same-priority entities keep launch order: the placed bay's
        // batch precedes the off-board bay's. Drones inside one batch
        // are identical, so their relative order carries no observable
        // property.
        expect(drones.map((drone) => drone.ownerTowerId), [
          tower.placedTower.id,
          tower.placedTower.id,
          offBoardBay.placedTower.id,
          offBoardBay.placedTower.id,
        ]);
      });

      test(
        'one splash sound per resolved splash component with two targets',
        () {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testSquadOf([Character.mio]),
            stage: _impactColocatedStage(),
            gameFeedback: feedback,
          );
          final cue = landImpactOnColocatedEnemies(game, member: Character.mio);

          // One resolved component carries both co-located targets and asks
          // for exactly one splash sound.
          expect(cue.kind, CombatFeedbackKind.splash);
          expect(cue.positions, hasLength(2));
          expect(
            feedback.calls.where(
              (call) => call == _RecordedFeedbackCall.splashImpact,
            ),
            hasLength(1),
          );
          expect(feedback.firedTowerTypes, [TowerType.rocket]);
        },
      );

      test('one chain sound per resolved chain component with two targets', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testSquadOf([Character.kaito]),
          stage: _impactColocatedStage(),
          gameFeedback: feedback,
        );
        final cue = landImpactOnColocatedEnemies(game, member: Character.kaito);

        expect(cue.kind, CombatFeedbackKind.chain);
        expect(cue.positions, hasLength(2));
        expect(
          feedback.calls.where(
            (call) => call == _RecordedFeedbackCall.chainImpact,
          ),
          hasLength(1),
        );
        expect(feedback.firedTowerTypes, [TowerType.ionChain]);
      });

      test(
        'one pierce sound per resolved pierce component with two targets',
        () {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _impactColocatedStage(),
            gameFeedback: feedback,
          );
          final cue = landImpactOnColocatedEnemies(
            game,
            member: Character.elena,
          );

          expect(cue.kind, CombatFeedbackKind.pierce);
          expect(cue.positions, hasLength(2));
          expect(
            feedback.calls.where(
              (call) => call == _RecordedFeedbackCall.pierceImpact,
            ),
            hasLength(1),
          );
          expect(feedback.firedTowerTypes, [TowerType.railgun]);
        },
      );

      test(
        'normal kill in wave phase emits enemyDestroyed and keeps reward',
        () {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _oneEnemyStage(),
            gameFeedback: feedback,
          );
          game.onGameResize(Vector2(800, 1200));
          game.startWave();
          game.update(0.01);
          game.processLifecycleEvents();
          final enemy = game.children.whereType<EnemyComponent>().single;
          final goldBefore = game.snapshot.gold;

          enemy.applyDamage(9999);
          game.processLifecycleEvents();

          expect(feedback.calls, [
            _RecordedFeedbackCall.waveStarted,
            _RecordedFeedbackCall.enemyDestroyed,
          ]);
          expect(game.snapshot.gold, goldBefore + enemy.stats.goldReward);
        },
      );

      test('kill after loss emits no kill audio and keeps reward', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _twoEnemyDefeatStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemies = game.children.whereType<EnemyComponent>().toList();
        expect(enemies, hasLength(2));

        // The lead leak defeats the player; the loop breaks so the trailing
        // enemy is still alive (off-board) afterwards.
        game.update(60);
        game.processLifecycleEvents();
        expect(game.snapshot.phase, GamePhase.lost);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.baseDefeated,
        ]);

        final goldBefore = game.snapshot.gold;
        enemies.last.applyDamage(9999);
        game.processLifecycleEvents();
        // Non-vacuous: the damage dispatched the kill resolution.
        expect(enemies.last.isAlive, isFalse);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.baseDefeated,
        ], reason: 'post-loss kills must stay silent');
        // Kill rewards are wave-gated by the session (pre-existing), so gold
        // is unchanged; the assertion above is about the audio silence.
        expect(game.snapshot.gold, goldBefore);
      });

      test('nonlethal leak in wave phase emits coreHit before waveCleared', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _oneEnemyStage(waveCount: 2),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();

        game.update(11);
        game.processLifecycleEvents();

        expect(game.snapshot.phase, isNot(GamePhase.lost));
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.coreHit,
          _RecordedFeedbackCall.waveCleared,
        ]);
      });

      test('fatal leak emits baseDefeated instead of coreHit', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _lethalSingleEnemyStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();

        game.update(1);
        game.processLifecycleEvents();

        expect(game.snapshot.phase, GamePhase.lost);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.baseDefeated,
        ]);
      });

      test('second same-tick leak after fatal damage emits nothing', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _twoEnemyDefeatStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final enemies = game.children.whereType<EnemyComponent>().toList();
        expect(enemies, hasLength(2));

        game.update(60);
        game.processLifecycleEvents();
        expect(game.snapshot.phase, GamePhase.lost);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.baseDefeated,
        ]);

        // A second leak in the same tick after the fatal one must produce no
        // core-hit audio and no second defeat stinger. Its visual cue still
        // resolves, proving the handler ran and the audio gating is real.
        enemies.last.resolveReachedBase();
        game.processLifecycleEvents();
        final cues = game.children
            .whereType<CombatFeedbackComponent>()
            .toList();
        expect(cues, hasLength(1), reason: 'the leak still resolves visually');
        expect(cues.single.kind, CombatFeedbackKind.coreImpact);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.baseDefeated,
        ]);
      });

      test('startWave emits waveStarted on success only, manual and auto', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(2),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));

        // Manual success.
        game.startWave();
        expect(feedback.calls, [_RecordedFeedbackCall.waveStarted]);

        // Rejected while a wave is active → no second token.
        game.startWave();
        expect(feedback.calls, [_RecordedFeedbackCall.waveStarted]);

        // Clear wave 1, then auto-start fires startWave for wave 2.
        game.update(0);
        game.toggleAutoStart();
        game.update(3);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.waveCleared,
          _RecordedFeedbackCall.waveStarted,
        ]);
      });

      test('boss spawn emits bossArrived once; minions never do', () async {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _bossSummonStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // ignore: invalid_use_of_internal_member
        game.setMounted();

        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final boss = game.children.whereType<EnemyComponent>().single;
        expect(boss.stats, isA<BossDefinition>());
        expect(game.snapshot.bossActive, isTrue);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.bossArrived,
        ]);

        // Summoned minions arrive via _spawnMinion — no extra bossArrived.
        game.update(0.51);
        game.processLifecycleEvents();
        final minions = game.children
            .whereType<EnemyComponent>()
            .where((enemy) => enemy != boss)
            .toList();
        expect(minions, isNotEmpty);
        expect(game.snapshot.bossActive, isTrue);
        expect(
          feedback.calls.where(
            (call) => call == _RecordedFeedbackCall.bossArrived,
          ),
          hasLength(1),
        );
      });

      test('boss snapshot clears on kill and preserves existing SFX', () async {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _bossSummonStage(),
          gameFeedback: feedback,
        );
        _addMountedGameTeardown(game);
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // ignore: invalid_use_of_internal_member
        game.setMounted();

        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final boss = game.children.whereType<EnemyComponent>().single;
        expect(game.snapshot.bossActive, isTrue);

        boss.applyDamage(boss.maxHealth);
        game.processLifecycleEvents();

        expect(game.snapshot.bossActive, isFalse);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.bossArrived,
          _RecordedFeedbackCall.bossDefeated,
        ]);
      });

      test('boss snapshot clears on a nonlethal base leak', () async {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _bossSummonStage(),
          gameFeedback: feedback,
        );
        _addMountedGameTeardown(game);
        game.onGameResize(Vector2(800, 1200));
        await game.onLoad();
        // ignore: invalid_use_of_internal_member
        game.setMounted();

        game.startWave();
        game.update(0.01);
        game.processLifecycleEvents();
        final boss = game.children.whereType<EnemyComponent>().single;
        expect(game.snapshot.bossActive, isTrue);

        boss.resolveReachedBase();
        game.processLifecycleEvents();

        expect(game.snapshot.bossActive, isFalse);
        expect(game.snapshot.phase, GamePhase.wave);
        expect(game.snapshot.baseHealth, GameBalance.initialBaseHealth - 1);
        expect(feedback.calls, [
          _RecordedFeedbackCall.waveStarted,
          _RecordedFeedbackCall.bossArrived,
          _RecordedFeedbackCall.coreHit,
        ]);
      });

      test(
        'multiple live bosses keep the projection true until the last dies',
        () async {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _multipleBossStage(),
            gameFeedback: feedback,
          );
          _addMountedGameTeardown(game);
          game.onGameResize(Vector2(800, 1200));
          await game.onLoad();
          // ignore: invalid_use_of_internal_member
          game.setMounted();

          game.startWave();
          game.update(0.03);
          game.processLifecycleEvents();
          final bosses = game.children.whereType<EnemyComponent>().toList();
          expect(bosses, hasLength(2));
          expect(game.snapshot.bossActive, isTrue);

          bosses.first.applyDamage(bosses.first.maxHealth);
          game.processLifecycleEvents();
          expect(game.snapshot.bossActive, isTrue);

          bosses.last.applyDamage(bosses.last.maxHealth);
          game.processLifecycleEvents();
          expect(game.snapshot.bossActive, isFalse);
          expect(
            feedback.calls.where(
              (call) => call == _RecordedFeedbackCall.bossArrived,
            ),
            hasLength(2),
          );
        },
      );

      test(
        'restart clears live boss projection without extra feedback',
        () async {
          final feedback = _RecordingGameFeedback();
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _bossSummonStage(),
            gameFeedback: feedback,
          );
          _addMountedGameTeardown(game);
          game.onGameResize(Vector2(800, 1200));
          await game.onLoad();
          // ignore: invalid_use_of_internal_member
          game.setMounted();

          game.startWave();
          game.update(0.01);
          game.processLifecycleEvents();
          expect(game.snapshot.bossActive, isTrue);

          game.restart();

          expect(game.snapshot.bossActive, isFalse);
          expect(feedback.calls, [
            _RecordedFeedbackCall.waveStarted,
            _RecordedFeedbackCall.bossArrived,
          ]);
        },
      );

      test('towerSold fires on refund only; denied sale stays silent', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: stageWithWaveCount(2),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.laser));
        game.processLifecycleEvents();

        // Denied during an active wave (no refund) → no towerSold.
        game.startWave();
        _tapCell(game, const GridPosition(0, 1)); // re-select during wave
        game.processLifecycleEvents();
        game.sellSelectedTower();
        game.processLifecycleEvents();
        expect(game.snapshot.feedback, 'Recall members between waves.');
        expect(
          feedback.calls.where(
            (call) => call == _RecordedFeedbackCall.towerSold,
          ),
          isEmpty,
        );

        // Back in build phase after the empty wave clears → refund → one cue.
        game.update(0);
        game.processLifecycleEvents();
        expect(game.snapshot.phase, GamePhase.build);
        _tapCell(game, const GridPosition(0, 1));
        game.processLifecycleEvents();
        game.sellSelectedTower();
        game.processLifecycleEvents();
        expect(
          feedback.calls.where(
            (call) => call == _RecordedFeedbackCall.towerSold,
          ),
          hasLength(1),
        );
        expect(game.children.whereType<TowerComponent>(), isEmpty);
      });
    });

    group('attack playback end to end (HPA-1172 task 3b)', () {
      /// One durable, motionless enemy whose path START sits to the RIGHT
      /// of a tower deployed at cell (0,1): reversed path cells put the
      /// spawn at (150, 50) while the tower stands at (50, 150) — 141.4
      /// board units away, inside every level-1 range used here.
      StageDefinition facingStage() => StageDefinition(
        id: 'attack-facing-stage',
        pathCells: const [GridPosition(1, 0), GridPosition(0, 0)],
        waves: [
          WaveDefinition(
            groups: [
              WaveGroup(
                enemyCount: 1,
                enemyStats: EnemyStats(
                  health: 10000,
                  speed: 0,
                  baseDamage: 1,
                  goldReward: 0,
                ),
              ),
            ],
            clearBonus: 0,
          ),
          const WaveDefinition(groups: [], clearBonus: 0),
        ],
        unlockDependencies: const [],
        isMainPath: true,
        mainPathOrder: 1,
        mapColumn: 0,
        mapRow: 0,
      );

      /// Five empty unlock waves, then [enemyCount] enemies walking the
      /// top row at speed 30 past a bay deployed at (1,1) (spawned in the
      /// same tick when [enemyCount] > 1), then an empty wave so the stage
      /// returns to build phase.
      StageDefinition droneSweepStage({int enemyCount = 1}) => StageDefinition(
        id: 'drone-sweep-stage',
        pathCells: const [
          GridPosition(0, 0),
          GridPosition(1, 0),
          GridPosition(2, 0),
          GridPosition(3, 0),
        ],
        waves: [
          for (var wave = 0; wave < 5; wave += 1)
            const WaveDefinition(groups: [], clearBonus: 0),
          WaveDefinition(
            groups: [
              WaveGroup(
                enemyCount: enemyCount,
                enemyStats: const EnemyStats(
                  health: 10000,
                  speed: 30,
                  baseDamage: 1,
                  goldReward: 0,
                ),
                spawnInterval: enemyCount > 1 ? 0 : 0.85,
              ),
            ],
            clearBonus: 0,
          ),
          const WaveDefinition(groups: [], clearBonus: 0),
        ],
        unlockDependencies: const [],
        isMainPath: true,
        mainPathOrder: 1,
        mapColumn: 0,
        mapRow: 0,
      );

      /// Resizes, deploys [member] at cell (0,1), starts wave 1, spawns
      /// the enemy, and fires the first ready-tick shot. Returns (game,
      /// tower, enemy).
      (OrionDefenseGame, TowerComponent, EnemyComponent) firedAtRightSideTarget(
        StageDefinition stage,
        Character member, {
        Sprite? chibi,
      }) {
        final game = OrionDefenseGame(squad: testGameSquad, stage: stage);
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted(); // mid-update launches enqueue, then flush
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(member);
        game.processLifecycleEvents();
        game.startWave();
        game.update(0.01); // spawns the enemy after super.update
        game.processLifecycleEvents();
        final tower = game.children.whereType<TowerComponent>().single;
        final enemy = game.children.whereType<EnemyComponent>().single;
        tower.chibiSprite = chibi;
        game.update(0); // ready tick: the first shot
        game.processLifecycleEvents(); // flush the enqueued projectile mount
        return (game, tower, enemy);
      }

      test('a successful projectile launch commits facing, starts playback and '
          'keeps the launch coordinates', () {
        final (game, tower, enemy) = firedAtRightSideTarget(
          facingStage(),
          testCharacterFor(TowerType.laser), // hikari: natively LEFT
        );

        expect(enemy.position.x, greaterThan(tower.position.x));
        expect(tower.facing, AttackFacing.right); // committed at launch
        expect(tower.currentAttackFrame, attackLaunchFrameIndex);
        expect(tower.attackFlashStrength, greaterThan(0));

        final projectile = game.children
            .whereType<ProjectileComponent>()
            .single;
        expect(projectile.position, tower.position); // launch point intact
      });

      test('a gravity field launch commits facing the same way', () {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _gravityWellUnlockStage(),
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        for (var wave = 0; wave < 4; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.placeTower(testCharacterFor(TowerType.gravityWell)); // ren: LEFT
        game.processLifecycleEvents();

        game.startWave(); // wave 5: one durable enemy
        game.update(0.01);
        game.processLifecycleEvents();
        final tower = game.children.whereType<TowerComponent>().single;
        expect(tower.facing, AttackFacing.left);

        // The enemy spawns exactly above the tower (tie retains facing);
        // nudge it right so the launch commits the opposite facing.
        game.children.whereType<EnemyComponent>().single.position = Vector2(
          51,
          50,
        );
        game.update(0); // ready tick: field launch toward the right side
        game.processLifecycleEvents(); // flush the enqueued field mount
        expect(tower.facing, AttackFacing.right);
        expect(tower.currentAttackFrame, attackLaunchFrameIndex);
        expect(game.children.whereType<GravityFieldComponent>(), hasLength(1));
      });

      test('a capped drone bay never turns while its target passes it', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: droneSweepStage(),
          gameFeedback: feedback,
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        for (var wave = 0; wave < 5; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(1, 1));
        game.placeTower(testCharacterFor(TowerType.droneBay)); // tetsuo: RIGHT
        game.processLifecycleEvents();

        game.startWave(); // wave 6: the walking enemy
        game.update(0.01);
        game.processLifecycleEvents();

        final tower = game.children.whereType<TowerComponent>().single;
        final enemy = game.children.whereType<EnemyComponent>().single;
        expect(tower.facing, AttackFacing.right); // native

        // Fire until the bay reaches its four-drone cap (level 1: two
        // batches of two). Batch 1 commits facing LEFT toward the enemy
        // approaching from the left.
        var ticks = 0;
        while (game.children.whereType<DroneComponent>().length < 4 &&
            ticks < 4000) {
          game.update(0.01);
          game.processLifecycleEvents();
          ticks += 1;
        }
        expect(game.children.whereType<DroneComponent>(), hasLength(4));
        expect(feedback.firedTowerTypes, hasLength(2));
        expect(tower.facing, AttackFacing.left);

        // Tick until the enemy crosses to the tower's RIGHT side — still
        // inside the capped window (batch-2 drones live ~4 s, the next
        // ready tick only comes at ~5 s).
        while (enemy.position.x <= tower.position.x && ticks < 4000) {
          game.update(0.01);
          game.processLifecycleEvents();
          ticks += 1;
        }
        expect(enemy.position.x, greaterThan(tower.position.x));

        // Keep ticking at the cap: an opposite-side target must never
        // snap-turn the bay.
        for (var i = 0; i < 30; i += 1) {
          game.update(0.01);
          game.processLifecycleEvents();
        }
        expect(enemy.position.x, greaterThan(tower.position.x));
        expect(game.children.whereType<DroneComponent>(), hasLength(4));
        expect(feedback.firedTowerTypes, hasLength(2)); // no launch at cap
        expect(tower.facing, AttackFacing.left); // wind-up stayed blocked

        // Once batch-1 drones expire and free capacity, the next ready
        // tick launches again — proving the capacity predicate was the
        // only blocker — and commits the new (right) facing.
        ticks = 0;
        while (feedback.firedTowerTypes.length < 3 && ticks < 4000) {
          game.update(0.01);
          game.processLifecycleEvents();
          ticks += 1;
        }
        expect(feedback.firedTowerTypes, hasLength(3));
        expect(tower.facing, AttackFacing.right);
      });

      test('a session cap alone blocks wind-up: no frame, no turn, no '
          'launch, no sound', () {
        final feedback = _RecordingGameFeedback();
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _droneBayUnlockStage(),
          gameFeedback: feedback,
          // Heavy Caliber is the one module that stretches a fire interval
          // (x1.10 -> 2.75 s). The test helper picks the first offered
          // module that is not Emergency Salvage, and every offer also
          // holds other non-Emergency-Salvage modules, so demoting Heavy
          // Caliber to the end of each offer keeps it out of this test's
          // picks.
          moduleOfferPicker: _DemotingModuleOfferPicker(const {
            RunModuleId.heavyCaliber,
          }, math.Random(1172)),
        );
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        for (var wave = 0; wave < 5; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(1, 1));
        game.placeTower(testCharacterFor(TowerType.droneBay)); // tetsuo: RIGHT
        game.processLifecycleEvents();

        game.startWave(); // wave 6: a slow enemy parks LEFT of the bay
        game.update(0.01);
        game.processLifecycleEvents();

        final tower = game.children.whereType<TowerComponent>().single;
        // Any interval the 2.6 s loop below spans (the other modules only
        // shorten it).
        expect(tower.stats.fireInterval, lessThan(2.6));
        final enemy = game.children.whereType<EnemyComponent>().single;
        expect(tower.facing, AttackFacing.right); // native
        expect(enemy.position.x, lessThan(tower.position.x)); // opposite side

        // A synthetic drone bay (task 3a technique) spends the SESSION cap
        // through the real launcher while the placed bay's own per-tower
        // limit still has full room — so only the session cap can block.
        final synthetic = TowerComponent(
          tower: PlacedTower(
            id: 99,
            character: testCharacterFor(TowerType.droneBay),
            position: const GridPosition(7, 11),
          ),
          center: Vector2(12, 34),
          resolveStats: (placed) => const TowerStats(
            type: TowerType.droneBay,
            level: 1,
            cost: 0,
            upgradeCost: 0,
            specializationCost: 0,
            range: 150,
            damage: 0,
            fireInterval: 2.5,
            projectileSpeed: 0,
            splashRadius: 0,
            slowMultiplier: 1,
            slowDuration: 0,
            droneCount: 4,
            droneLifetime: 4,
            droneDamage: 8,
            droneAttackInterval: 0.65,
            maxActiveDrones: 12,
          ),
          acquireTarget: (_) => null,
          launchProjectile: tower.launchProjectile,
        );
        expect(game.allowedDroneLaunchesFor(synthetic), 4);
        expect(synthetic.launchProjectile(synthetic, enemy), isTrue);
        game.processLifecycleEvents();
        expect(game.children.whereType<DroneComponent>(), hasLength(4));
        expect(feedback.firedTowerTypes, hasLength(1)); // the fill itself

        // Tick past one full cooldown window (2.6 s spans one full
        // cooldown — Heavy Caliber, the only module that could stretch it
        // past the loop, is never picked because the helper takes the
        // first offered module that is not Emergency Salvage and every
        // offer also holds other non-Emergency-Salvage modules — and
        // stays under the 4 s drone lifetime, so the session stays full):
        // the placed bay always has a live target but never a wind-up
        // frame, turn, launch or sound.
        for (var i = 0; i < 260; i += 1) {
          game.update(0.01);
          game.processLifecycleEvents();
          expect(tower.currentAttackFrame, isNull);
          expect(feedback.firedTowerTypes, hasLength(1));
        }
        expect(enemy.position.x, lessThan(tower.position.x));
        expect(tower.facing, AttackFacing.right); // facing never changed
        expect(game.children.whereType<DroneComponent>(), hasLength(4));
        expect(tower.launchProjectile(tower, enemy), isFalse);
        expect(feedback.firedTowerTypes, hasLength(1));
      });

      test(
        'a wave clears and the member settles to rest in its last facing',
        () {
          final (game, tower, enemy) = firedAtRightSideTarget(
            facingStage(),
            testCharacterFor(TowerType.laser),
          );
          expect(tower.currentAttackFrame, attackLaunchFrameIndex);

          enemy.applyDamage(99999); // clear the wave mid-recovery
          game.update(0);
          game.processLifecycleEvents();
          expect(game.snapshot.phase, GamePhase.build);

          // The recovery (stride 2: 0.175 s) finishes naturally in build.
          for (var i = 0; i < 60; i += 1) {
            game.update(0.01);
          }
          expect(tower.currentAttackFrame, isNull);
          expect(tower.attackFlashStrength, 0);
          expect(tower.facing, AttackFacing.right);

          // And stays settled through the rest of build.
          for (var i = 0; i < 100; i += 1) {
            game.update(0.01);
          }
          expect(tower.currentAttackFrame, isNull);
          expect(tower.facing, AttackFacing.right);
        },
      );

      test('pause freezes the pose and resume continues it', () {
        final (game, tower, _) = firedAtRightSideTarget(
          facingStage(),
          testCharacterFor(TowerType.laser),
        );
        expect(tower.currentAttackFrame, attackLaunchFrameIndex);

        game.togglePause();
        game.update(0.1);
        expect(tower.currentAttackFrame, attackLaunchFrameIndex); // frozen
        expect(tower.attackFlashStrength, 1.0);

        game.togglePause();
        game.update(0.035); // stride 2: the next recovery frame
        expect(tower.currentAttackFrame, 8);
      });

      test('2x and 3x speeds advance the pose proportionally with no '
          'double-scaled dt', () {
        // Laser (stride 2): after one 35 ms update at n× the recovery
        // elapsed is exactly n slots, so the frame index is 6 + 2n.
        final expectations = {1: 8, 2: 10, 3: 12};
        for (final entry in expectations.entries) {
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: facingStage(),
          );
          game.setSpeedMultiplier(entry.key.toDouble());
          game.onGameResize(Vector2(800, 1200));
          // ignore: invalid_use_of_internal_member
          game.setMounted();
          _tapCell(game, const GridPosition(0, 1));
          game.placeTower(testCharacterFor(TowerType.laser));
          game.processLifecycleEvents();
          game.startWave();
          game.update(0.01);
          game.processLifecycleEvents();
          final tower = game.children.whereType<TowerComponent>().single;
          game.update(0); // first shot
          expect(tower.currentAttackFrame, attackLaunchFrameIndex);

          game.update(0.035);
          expect(
            tower.currentAttackFrame,
            entry.value,
            reason:
                '${entry.key}x must advance exactly ${entry.key} frame '
                'slots for one 35 ms update',
          );
        }
      });

      test('recall and restart remove the deployed member component', () {
        // Recall (sell) during build after a settled shot.
        var (game, tower, enemy) = firedAtRightSideTarget(
          facingStage(),
          testCharacterFor(TowerType.laser),
        );
        enemy.applyDamage(99999);
        game.update(0);
        game.processLifecycleEvents();
        for (var i = 0; i < 60; i += 1) {
          game.update(0.01);
        }
        _tapCell(game, const GridPosition(0, 1));
        game.sellSelectedTower();
        game.processLifecycleEvents();
        expect(game.children.whereType<TowerComponent>(), isEmpty);

        // Restart during an active pose.
        (game, tower, _) = firedAtRightSideTarget(
          facingStage(),
          testCharacterFor(TowerType.laser),
        );
        expect(tower.currentAttackFrame, attackLaunchFrameIndex);
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.restart();
        game.processLifecycleEvents();
        expect(game.children.whereType<TowerComponent>(), isEmpty);
      });

      group('launch render offset (HPA-1172 task 4)', () {
        /// The weapon-side anchor for the committed facing: the exact offset
        /// the game derives for a launch against that target side.
        Vector2 expectedAnchor(TowerComponent tower) {
          final anchor = attackWeaponAnchor(
            character: tower.placedTower.character,
            facing: tower.facing,
            drawSize: tower.drawSize,
          );
          return Vector2(anchor.dx, anchor.dy);
        }

        /// Resizes, deploys a drone bay at (1,1), clears five unlock waves
        /// and starts wave 6 with [enemyCount] enemies, the first parked
        /// [offsetFromTower] from the bay. Returns (game, tower, enemies).
        (OrionDefenseGame, TowerComponent, List<EnemyComponent>)
        droneBayWithEnemy(Vector2 offsetFromTower, {int enemyCount = 1}) {
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: droneSweepStage(enemyCount: enemyCount),
          );
          game.onGameResize(Vector2(800, 1200));
          // ignore: invalid_use_of_internal_member
          game.setMounted();
          for (var wave = 0; wave < 5; wave += 1) {
            game.startWave();
            game.update(0);
            game.processLifecycleEvents();
            _selectPendingModuleIfNeeded(game);
          }
          _tapCell(game, const GridPosition(1, 1));
          game.placeTower(testCharacterFor(TowerType.droneBay));
          game.processLifecycleEvents();
          game.startWave(); // wave 6: enemies approaching on the top row
          game.update(0.01); // spawns them after super.update (same tick)
          game.processLifecycleEvents();
          final tower = game.children.whereType<TowerComponent>().single;
          final enemies = game.children.whereType<EnemyComponent>().toList();
          expect(enemies, hasLength(enemyCount));
          enemies.first.position = tower.position + offsetFromTower;
          return (game, tower, enemies);
        }

        test('the drawn projectile starts on the weapon side of the '
            'candidate facing and the committed facing agrees', () async {
          final (game, tower, enemy) = firedAtRightSideTarget(
            facingStage(),
            testCharacterFor(TowerType.laser), // hikari: natively LEFT
            chibi: await _solidSprite(),
          );

          final projectile = game.children
              .whereType<ProjectileComponent>()
              .single;
          expect(enemy.position.x, greaterThan(tower.position.x));
          expect(tower.facing, AttackFacing.right); // candidate committed
          expect(
            tower.attackFrames,
            isNull,
            reason: 'the launch point is character data, not frame data',
          );
          expect(projectile.initialRenderOffset, expectedAnchor(tower));
          expect(projectile.initialRenderOffset.x, greaterThan(0)); // right
          expect(
            projectile.renderOffsetSeconds,
            closeTo(
              math.min(
                0.12,
                tower.position.distanceTo(enemy.position) /
                    tower.stats.projectileSpeed,
              ),
              1e-9,
            ),
          );
        });

        test('an opposite-side target flips the drawn offset sign', () async {
          final (game, tower, enemy) = firedAtRightSideTarget(
            facingStage(),
            testCharacterFor(TowerType.laser),
            chibi: await _solidSprite(),
          );
          final first = game.children.whereType<ProjectileComponent>().single;
          expect(first.initialRenderOffset.x, greaterThan(0)); // right

          // The next shot's target sits LEFT of the member; the launcher
          // itself has no cooldown, so fire it directly.
          enemy.position = Vector2(tower.position.x - 60, tower.position.y);
          expect(tower.launchProjectile(tower, enemy), isTrue);
          game.processLifecycleEvents();

          final second = game.children.whereType<ProjectileComponent>().last;
          expect(second.initialRenderOffset.x, lessThan(0)); // left
          final anchor = attackWeaponAnchor(
            character: tower.placedTower.character,
            facing: AttackFacing.left,
            drawSize: tower.drawSize,
          );
          expect(second.initialRenderOffset, Vector2(anchor.dx, anchor.dy));
        });

        test(
          'a zero-distance launch gets a zero budget and no drawn glide',
          () async {
            final (game, tower, enemy) = firedAtRightSideTarget(
              facingStage(),
              testCharacterFor(TowerType.laser),
              chibi: await _solidSprite(),
            );

            // The next shot's target sits exactly on the member's feet point:
            // equal x retains the committed facing, so the anchor stays
            // nonzero while the budget must collapse to zero.
            enemy.position = tower.position.clone();
            expect(tower.launchProjectile(tower, enemy), isTrue);
            game.processLifecycleEvents();

            final second = game.children.whereType<ProjectileComponent>().last;
            expect(second.renderOffsetSeconds, 0);
            expect(second.initialRenderOffset, expectedAnchor(tower));
          },
        );

        test('a gravity field launch gets no offset and stays centered on '
            'its target', () {
          final game = OrionDefenseGame(
            squad: testGameSquad,
            stage: _gravityWellUnlockStage(),
          );
          game.onGameResize(Vector2(800, 1200));
          // ignore: invalid_use_of_internal_member
          game.setMounted();
          for (var wave = 0; wave < 4; wave += 1) {
            game.startWave();
            game.update(0);
            game.processLifecycleEvents();
            _selectPendingModuleIfNeeded(game);
          }
          _tapCell(game, const GridPosition(0, 1));
          game.placeTower(testCharacterFor(TowerType.gravityWell)); // ren: LEFT
          game.processLifecycleEvents();
          game.startWave(); // wave 5: one durable enemy
          game.update(0.01);
          game.processLifecycleEvents();
          final enemy = game.children.whereType<EnemyComponent>().single;
          enemy.position = Vector2(51, 50); // fires toward the right side
          game.update(0);
          game.processLifecycleEvents();

          final field = game.children.whereType<GravityFieldComponent>().single;
          expect(field.position, enemy.position); // target center, no offset
          expect(game.children.whereType<ProjectileComponent>(), isEmpty);
        });

        test('every drone of a batch carries the launch offset and budget, '
            'while acquisition stays its own', () async {
          final (game, tower, enemies) = droneBayWithEnemy(
            Vector2(-18, 0), // 18 board units LEFT: budget 18 / 180 = 0.1 s
            enemyCount: 2,
          );
          tower.chibiSprite = await _solidSprite();
          final launchTarget = enemies.first; // parked LEFT by the fixture
          final nearer = enemies.last;
          nearer.position = tower.position + Vector2(60, 0); // right side

          expect(tower.launchProjectile(tower, launchTarget), isTrue);
          game.processLifecycleEvents();

          final drones = game.children.whereType<DroneComponent>().toList();
          expect(drones, hasLength(2)); // a level-1 bay launches two drones
          final anchor = attackWeaponAnchor(
            character: tower.placedTower.character,
            facing: AttackFacing.left,
            drawSize: tower.drawSize,
          );
          for (final drone in drones) {
            expect(drone.initialRenderOffset.x, lessThan(0)); // left side
            expect(drone.initialRenderOffset, Vector2(anchor.dx, anchor.dy));
            expect(drone.renderOffsetSeconds, closeTo(0.1, 1e-9));
          }

          // The budget came from the LAUNCH target's 18-unit distance.
          // Park a DIFFERENT enemy nearer than the launch target's new
          // spot, so the drones' own nearest-target acquisition must
          // switch to it, while the visual budget stays frozen at the
          // launch-target derivation.
          launchTarget.position = tower.position + Vector2(-150, 0);
          game.update(0.01);
          game.processLifecycleEvents();
          for (final drone in drones) {
            expect(drone.renderOffsetSeconds, closeTo(0.1, 1e-9)); // budget
            expect(drone.initialRenderOffset, Vector2(anchor.dx, anchor.dy));
            // Pursued the NEARER second enemy: the drones' first tick
            // reads the parked component positions (enemy render positions
            // only re-sync from their path logic after the tick), and the
            // first-tick travel — 180 * 0.01 = 1.8 board units — went due
            // +x, the exact direction of the parked second enemy and away
            // from the relocated launch target on the far left.
            expect(drone.position.x, closeTo(tower.position.x + 1.8, 0.001));
            expect(drone.position.y, tower.position.y);
          }
        });

        test('a capped launch creates no entity', () {
          final (game, tower, enemies) = droneBayWithEnemy(Vector2(-18, 0));
          final enemy = enemies.single;

          expect(tower.launchProjectile(tower, enemy), isTrue); // batch 1
          game.processLifecycleEvents();
          expect(tower.launchProjectile(tower, enemy), isTrue); // batch 2
          game.processLifecycleEvents();
          expect(game.children.whereType<DroneComponent>(), hasLength(4));
          expect(game.allowedDroneLaunchesFor(tower), 0);

          expect(tower.launchProjectile(tower, enemy), isFalse); // capped
          game.processLifecycleEvents();
          expect(game.children.whereType<DroneComponent>(), hasLength(4));
          expect(game.children.whereType<ProjectileComponent>(), isEmpty);
        });
      });
    });
  });

  group('mounted member row depth (HPA-1172 task 5)', () {
    const fixtureWidth = 320;
    const fixtureHeight = 568;
    const upperCell = GridPosition(1, 5);
    const lowerCell = GridPosition(1, 6);

    /// Board-unit cell center at the fixed fixture viewport (cell pitch
    /// 320/8 = 40, clamped by 568/12; origin (0,0)) — the same mapping the
    /// game's own _cellCenter uses for the mounted members.
    Vector2 boardCenter(GridPosition cell) =>
        Vector2((cell.column + 0.5) * 40, (cell.row + 0.5) * 40);

    TowerStats fixtureStats(TowerType type) => TowerStats(
      type: type,
      level: 1,
      cost: 10,
      upgradeCost: 20,
      specializationCost: 30,
      range: 120,
      damage: 10,
      fireInterval: 1.4,
      projectileSpeed: 100,
      splashRadius: 0,
      slowMultiplier: 1,
      slowDuration: 0,
    );

    /// Loaded game at the fixture viewport with the given deploys; the
    /// board settles (update, marker shadows) so every captured frame is
    /// fully deterministic.
    Future<OrionDefenseGame> loadedGameWith(
      List<(GridPosition, Character)> deploys, {
      List<EnemyComponent> enemies = const [],
    }) async {
      final game = OrionDefenseGame(
        squad: testSquadOf([Character.haruto, Character.mio]),
      );
      _addMountedGameTeardown(game);
      game.onGameResize(
        Vector2(fixtureWidth.toDouble(), fixtureHeight.toDouble()),
      );
      // ignore: invalid_use_of_internal_member
      game.setMounted();
      await game.onLoad();
      game.processLifecycleEvents();
      game.setBoardViewport(
        Rect.fromLTWH(0, 0, fixtureWidth.toDouble(), fixtureHeight.toDouble()),
      );
      for (final (cell, member) in deploys) {
        game.handleBoardTap(game.boardCellCenter(cell));
        game.placeTower(member);
      }
      for (final enemy in enemies) {
        game.add(enemy);
      }
      game.update(0);
      game.processLifecycleEvents();
      // Deselect so no selection ring lands in any frame.
      game.handleBoardTap(const Offset(4, 560));
      // The marker-shadow bake is asynchronous; force it to complete so
      // every frame renders the fully settled board.
      final boards = game.children.whereType<BoardComponent>().toList();
      for (final board in boards) {
        await board.ensureMarkerShadows();
      }
      return game;
    }

    Future<ByteData> captureFrame(OrionDefenseGame game) async {
      final recorder = PictureRecorder();
      game.renderTree(Canvas(recorder));
      final picture = recorder.endRecording();
      Image? image;
      try {
        image = await picture.toImage(fixtureWidth, fixtureHeight);
        final data = await image.toByteData(format: ImageByteFormat.rawRgba);
        return data!;
      } finally {
        image?.dispose();
        picture.dispose();
      }
    }

    bool pixelClose(ByteData a, ByteData b, int i) {
      for (var c = 0; c < 3; c++) {
        if ((a.getUint8(i * 4 + c) - b.getUint8(i * 4 + c)).abs() > 2) {
          return false;
        }
      }
      return a.getUint8(i * 4 + 3) == b.getUint8(i * 4 + 3);
    }

    /// Pixels where [frame] differs from [base] (the empty board).
    Set<int> paintedPixels(ByteData base, ByteData frame) {
      final pixels = <int>{};
      for (var i = 0; i < fixtureWidth * fixtureHeight; i++) {
        if (!pixelClose(base, frame, i)) pixels.add(i);
      }
      return pixels;
    }

    /// The overlap pixels must be painted by whoever is IN FRONT: they
    /// match the front member's solo frame, not the back member's.
    void expectFrontIs(
      ByteData bothData,
      ByteData frontSoloData,
      ByteData backSoloData,
      Set<int> overlap,
      String label,
    ) {
      final frontWins = overlap
          .where((p) => pixelClose(bothData, frontSoloData, p))
          .length;
      final backWins = overlap
          .where((p) => pixelClose(bothData, backSoloData, p))
          .length;
      expect(
        frontWins / overlap.length,
        greaterThan(0.5),
        reason:
            '$label: the front member must paint over the back member in '
            'the overlap (front match $frontWins/${overlap.length}, '
            'back match $backWins; the remainder is AA blend pixels that '
            'match neither solo frame)',
      );
      expect(
        backWins / overlap.length,
        lessThan(0.3),
        reason:
            '$label: the back member must not paint over the front member '
            'in the overlap (back match $backWins/${overlap.length})',
      );
    }

    testWidgets('a member in a lower row renders in front of an upper-row '
        'member in BOTH deploy orders', (tester) async {
      await loadRealFonts(withMaterialIcons: false);
      late final ByteData emptyData, upperSoloData, lowerSoloData;
      late final ByteData upperFirstData, lowerFirstData;
      await tester.runAsync(() async {
        final empty = await loadedGameWith(const []);
        final upperSolo = await loadedGameWith(const [
          (upperCell, Character.haruto),
        ]);
        final lowerSolo = await loadedGameWith(const [
          (lowerCell, Character.mio),
        ]);
        final upperFirst = await loadedGameWith(const [
          (upperCell, Character.haruto),
          (lowerCell, Character.mio),
        ]);
        final lowerFirst = await loadedGameWith(const [
          (lowerCell, Character.mio),
          (upperCell, Character.haruto),
        ]);

        // Loaded-art precondition: both members render the shipped chibis.
        for (final game in [upperFirst, lowerFirst]) {
          final towers = game.children.whereType<TowerComponent>().toList();
          expect(towers, hasLength(2));
          for (final tower in towers) {
            expect(
              tower.chibiSprite,
              isNotNull,
              reason: 'row-depth attribution needs the shipped chibi art',
            );
          }
        }

        Future<ByteData> frame(OrionDefenseGame game) => captureFrame(game);
        emptyData = await frame(empty);
        upperSoloData = await frame(upperSolo);
        lowerSoloData = await frame(lowerSolo);
        upperFirstData = await frame(upperFirst);
        lowerFirstData = await frame(lowerFirst);
      });

      final upperPainted = paintedPixels(emptyData, upperSoloData);
      final lowerPainted = paintedPixels(emptyData, lowerSoloData);
      final overlap = upperPainted.intersection(lowerPainted);
      expect(
        overlap.length,
        greaterThan(20),
        reason:
            'the members\' art must actually overlap at the real layout '
            '(${overlap.length} shared pixels)',
      );
      // Attribution only means something if the members paint DIFFERENT
      // pixels in the overlap — identical art would make the winner check
      // vacuous.
      final divergent = overlap
          .where((p) => !pixelClose(upperSoloData, lowerSoloData, p))
          .length;
      expect(
        divergent / overlap.length,
        greaterThan(0.3),
        reason:
            'the two members must paint differently in the overlap '
            '($divergent/${overlap.length} diverge)',
      );

      expectFrontIs(
        upperFirstData,
        lowerSoloData,
        upperSoloData,
        overlap,
        'upper deployed first',
      );
      expectFrontIs(
        lowerFirstData,
        lowerSoloData,
        upperSoloData,
        overlap,
        'lower deployed first',
      );
    });

    testWidgets('same-row members render deterministically: the composed '
        'frame never depends on insertion order, and when same-row art '
        'overlaps the child-order tie-break decides', (tester) async {
      await loadRealFonts(withMaterialIcons: false);
      const leftCell = GridPosition(0, 6);
      const rightCell = GridPosition(1, 6);
      late final ByteData realLeftFirstData, realRightFirstData;
      late final ByteData emptyData, leftSoloData, rightSoloData;
      late final ByteData leftFirstData, rightFirstData;
      await tester.runAsync(() async {
        // Real members at the real layout: adjacent same-row chibis do not
        // overlap (0 shared pixels), so both insertion orders must compose
        // the IDENTICAL frame — the tie-break never changes what players see.
        final realLeftFirst = await loadedGameWith(const [
          (leftCell, Character.haruto),
          (rightCell, Character.mio),
        ]);
        final realRightFirst = await loadedGameWith(const [
          (rightCell, Character.mio),
          (leftCell, Character.haruto),
        ]);
        realLeftFirstData = await captureFrame(realLeftFirst);
        realRightFirstData = await captureFrame(realRightFirst);

        // Same-row art CAN overlap: fixture members with production
        // priority 10 and a socket radius wide enough to cross cells make
        // the equal-row tie-break observable. Laser fills green, rocket
        // fills orange — opaque paints attributed cleanly.
        Future<OrionDefenseGame> plainGameWith(
          List<TowerComponent> towers,
        ) async {
          final game = OrionDefenseGame(
            squad: testSquadOf([Character.haruto, Character.mio]),
          );
          addTearDown(game.stateNotifier.dispose);
          game.onGameResize(
            Vector2(fixtureWidth.toDouble(), fixtureHeight.toDouble()),
          );
          // ignore: invalid_use_of_internal_member
          game.setMounted();
          game.processLifecycleEvents();
          for (final tower in towers) {
            game.add(tower);
          }
          game.processLifecycleEvents();
          return game;
        }

        TowerComponent socketMember(
          int id,
          TowerType type,
          GridPosition cell,
        ) => TowerComponent(
          tower: testTower(id: id, character: Character.haruto, position: cell),
          center: boardCenter(cell),
          radius: 24,
          resolveStats: (_) => fixtureStats(type),
          acquireTarget: (_) => null,
          launchProjectile: (_, _) => true,
          priority: 10,
        );

        final empty = await plainGameWith(const []);
        final leftSolo = await plainGameWith([
          socketMember(400, TowerType.laser, leftCell),
        ]);
        final rightSolo = await plainGameWith([
          socketMember(401, TowerType.rocket, rightCell),
        ]);
        final leftFirst = await plainGameWith([
          socketMember(402, TowerType.laser, leftCell),
          socketMember(403, TowerType.rocket, rightCell),
        ]);
        final rightFirst = await plainGameWith([
          socketMember(404, TowerType.rocket, rightCell),
          socketMember(405, TowerType.laser, leftCell),
        ]);

        Future<ByteData> frame(OrionDefenseGame game) => captureFrame(game);
        emptyData = await frame(empty);
        leftSoloData = await frame(leftSolo);
        rightSoloData = await frame(rightSolo);
        leftFirstData = await frame(leftFirst);
        rightFirstData = await frame(rightFirst);
      });

      int differingPixels(ByteData a, ByteData b) {
        var differing = 0;
        for (var i = 0; i < fixtureWidth * fixtureHeight; i++) {
          if (!pixelClose(a, b, i)) differing++;
        }
        return differing;
      }

      expect(
        differingPixels(realLeftFirstData, realRightFirstData),
        0,
        reason:
            'same-row members\' chibis do not overlap at the real layout, '
            'so both insertion orders must compose the identical frame',
      );

      final leftPainted = paintedPixels(emptyData, leftSoloData);
      final rightPainted = paintedPixels(emptyData, rightSoloData);
      final overlap = leftPainted.intersection(rightPainted);
      expect(
        overlap.length,
        greaterThan(20),
        reason:
            'the wide same-row sockets must overlap for the tie to be '
            'observable (${overlap.length} shared pixels)',
      );
      // Equal rows tie-break to CHILD order: the second-inserted member
      // is in front, in both insertion orders.
      expectFrontIs(
        leftFirstData,
        rightSoloData,
        leftSoloData,
        overlap,
        'left inserted first',
      );
      expectFrontIs(
        rightFirstData,
        leftSoloData,
        rightSoloData,
        overlap,
        'right inserted first',
      );
    });

    testWidgets('a fixture enemy overlapping a member draws in front of it', (
      tester,
    ) async {
      await loadRealFonts(withMaterialIcons: false);
      late final ByteData emptyData, memberSoloData, enemySoloData, bothData;
      await tester.runAsync(() async {
        // The member stands at (1,6) → board feet (60, 260); the enemy
        // sits right on the member's feet cell so their paints overlap.
        final empty = await loadedGameWith(const []);
        final memberSolo = await loadedGameWith(const [
          (lowerCell, Character.mio),
        ]);
        final enemySolo = await loadedGameWith(
          const [],
          enemies: [fixtureEnemyAt(60, 260)],
        );
        final both = await loadedGameWith(
          const [(lowerCell, Character.mio)],
          enemies: [fixtureEnemyAt(60, 260)],
        );

        Future<ByteData> frame(OrionDefenseGame game) => captureFrame(game);
        emptyData = await frame(empty);
        memberSoloData = await frame(memberSolo);
        enemySoloData = await frame(enemySolo);
        bothData = await frame(both);
      });

      final memberPainted = paintedPixels(emptyData, memberSoloData);
      final enemyPainted = paintedPixels(emptyData, enemySoloData);
      final overlap = memberPainted.intersection(enemyPainted);
      expect(
        overlap.length,
        greaterThan(10),
        reason:
            'the enemy must overlap the member\'s art '
            '(${overlap.length} shared pixels)',
      );
      expectFrontIs(
        bothData,
        enemySoloData,
        memberSoloData,
        overlap,
        'enemy over member',
      );
    });

    test('mounted members acquire and launch in child (insertion) order '
        'after a rendered frame; the displayed strike frame keeps '
        'artHitBounds at its rest box', () async {
      // A solid 512x512 sheet sliced into a rest chibi and the 16-frame
      // attack grid: the fixture towers display real F7 art, so the launch
      // renders exercise the animated band — not playback state alone.
      final sheetRecorder = PictureRecorder();
      Canvas(sheetRecorder).drawRect(
        const Rect.fromLTWH(0, 0, 512, 512),
        Paint()..color = const Color(0xFF38536D),
      );
      final sheetPicture = sheetRecorder.endRecording();
      final sheet = await sheetPicture.toImage(512, 512);
      sheetPicture.dispose();
      addTearDown(sheet.dispose);
      final chibi = Sprite(sheet);
      final attackFrames = [
        for (var row = 0; row < 4; row += 1)
          for (var col = 0; col < 4; col += 1)
            Sprite(
              sheet,
              srcPosition: Vector2(col * 128.0, row * 128.0),
              srcSize: Vector2(128, 128),
            ),
      ];

      Future<void> launchOrder(List<GridPosition> cells) async {
        final game = OrionDefenseGame(
          squad: testSquadOf([Character.haruto, Character.mio]),
        );
        addTearDown(game.stateNotifier.dispose);
        game.onGameResize(
          Vector2(fixtureWidth.toDouble(), fixtureHeight.toDouble()),
        );
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        game.processLifecycleEvents();
        final acquired = <String>[];
        final launched = <String>[];
        final boundsBefore = <TowerComponent, Rect>{};
        final towers = <TowerComponent>[];
        final enemy = fixtureEnemyAt(90, 90);
        var id = 200;
        for (final (index, cell) in cells.indexed) {
          final tower = TowerComponent(
            tower: testTower(
              id: id++,
              character: Character.haruto,
              position: cell,
            ),
            center: boardCenter(cell),
            resolveStats: (_) => fixtureStats(TowerType.laser),
            acquireTarget: (_) {
              acquired.add('tower-$index');
              return enemy;
            },
            launchProjectile: (_, _) {
              launched.add('tower-$index');
              return true;
            },
            chibiSprite: chibi,
            attackFrames: attackFrames,
            priority: 10,
          );
          boundsBefore[tower] = tower.artHitBounds;
          towers.add(tower);
          game.add(tower);
        }
        game.processLifecycleEvents();
        // Exercise the row sort FIRST: a render that reordered children
        // must not change what the next update decides.
        final restRecorder = PictureRecorder();
        game.renderTree(Canvas(restRecorder));
        restRecorder.endRecording().dispose();
        game.update(0.016);
        expect(
          acquired,
          ['tower-0', 'tower-1'],
          reason:
              'acquisitions must follow child (insertion) order, '
              'never the render row order',
        );
        expect(
          launched,
          ['tower-0', 'tower-1'],
          reason:
              'launches must follow child (insertion) order, '
              'never the render row order',
        );
        // Render the DISPLAYED strike frame through the row-sorted band:
        // F7 is on screen, playback stays put and the hit box is the
        // rest box mid-animation.
        final strikeRecorder = PictureRecorder();
        game.renderTree(Canvas(strikeRecorder));
        strikeRecorder.endRecording().dispose();
        for (final tower in towers) {
          expect(
            tower.currentAttackFrame,
            attackLaunchFrameIndex,
            reason: 'a successful launch must display the strike frame F7',
          );
          expect(
            tower.artHitBounds,
            boundsBefore[tower],
            reason:
                'artHitBounds on the displayed F7 frame must equal the '
                'rest box — the render sort must not move the art box',
          );
        }
      }

      // Different rows: row order would REVERSE the first pair — child
      // order must win.
      await launchOrder(const [GridPosition(1, 2), GridPosition(1, 6)]);
      await launchOrder(const [GridPosition(1, 6), GridPosition(1, 2)]);
    });

    test('drone-cap contention decided after a rendered frame has the '
        'same outcome as without one', () async {
      // The existing session-cap scenario (a launch whose own per-tower
      // limit still has room): the placed bay supplies the session cap
      // (its own level-1 4-drone max). Two synthetic bays at rows 6 and 2
      // — inserted in child order 6-then-2, so a render that reordered
      // children would flip the winner — contend through the real tick
      // loop; each requests 4 against an own cap of 12, so only the
      // session cap can refuse.
      Future<
        ({
          List<int> allowedAfter,
          List<String> attempts,
          int firstDrones,
          int placedDrones,
          int secondDrones,
          int sessionDrones,
        })
      >
      contend({required bool renderFirst}) async {
        final game = OrionDefenseGame(
          squad: testGameSquad,
          stage: _droneBayUnlockStage(),
        );
        addTearDown(game.stateNotifier.dispose);
        game.onGameResize(Vector2(800, 1200));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        for (var wave = 0; wave < 5; wave += 1) {
          game.startWave();
          game.update(0);
          game.processLifecycleEvents();
          _selectPendingModuleIfNeeded(game);
        }
        _tapCell(game, const GridPosition(1, 1));
        game.placeTower(testCharacterFor(TowerType.droneBay));
        game.processLifecycleEvents();

        game.startWave(); // wave 6: one durable enemy
        game.update(0.01);
        game.processLifecycleEvents();
        final enemy = game.children.whereType<EnemyComponent>().single;
        final placed = game.children.whereType<TowerComponent>().single;
        final sessionLauncher = placed.launchProjectile;

        TowerStats sessionBayStats(PlacedTower _) => const TowerStats(
          type: TowerType.droneBay,
          level: 1,
          cost: 0,
          upgradeCost: 0,
          specializationCost: 0,
          range: 150,
          damage: 0,
          fireInterval: 2.5,
          projectileSpeed: 0,
          splashRadius: 0,
          slowMultiplier: 1,
          slowDuration: 0,
          droneCount: 4,
          droneLifetime: 4,
          droneDamage: 8,
          droneAttackInterval: 0.65,
          maxActiveDrones: 12,
        );

        final attempts = <String>[];
        final bays = <TowerComponent>[];
        var id = 900;
        for (final (index, cell) in [
          const GridPosition(1, 6),
          const GridPosition(1, 2),
        ].indexed) {
          final bay = TowerComponent(
            tower: PlacedTower(
              id: id++,
              character: testCharacterFor(TowerType.droneBay),
              position: cell,
            ),
            center: Vector2((cell.column + 0.5) * 100, (cell.row + 0.5) * 100),
            resolveStats: sessionBayStats,
            acquireTarget: (_) => enemy,
            launchProjectile: (tower, target) {
              attempts.add('bay-$index');
              return sessionLauncher(tower, target);
            },
            priority: 10,
          );
          bays.add(bay);
          game.add(bay);
        }
        game.processLifecycleEvents();

        if (renderFirst) {
          final recorder = PictureRecorder();
          game.renderTree(Canvas(recorder));
          recorder.endRecording().dispose();
        }
        game.update(0.01);
        game.processLifecycleEvents();

        int dronesOf(TowerComponent bay) => game.children
            .whereType<DroneComponent>()
            .where((drone) => drone.ownerTowerId == bay.placedTower.id)
            .length;
        return (
          attempts: attempts,
          placedDrones: dronesOf(placed),
          firstDrones: dronesOf(bays[0]),
          secondDrones: dronesOf(bays[1]),
          sessionDrones: game.children.whereType<DroneComponent>().length,
          allowedAfter: [
            for (final bay in bays) game.allowedDroneLaunchesFor(bay),
          ],
        );
      }

      final withoutFrame = await contend(renderFirst: false);
      final withFrame = await contend(renderFirst: true);

      // Identical contention outcome, decided after a rendered frame or not.
      expect(withFrame.attempts, withoutFrame.attempts);
      expect(withFrame.placedDrones, withoutFrame.placedDrones);
      expect(withFrame.firstDrones, withoutFrame.firstDrones);
      expect(withFrame.secondDrones, withoutFrame.secondDrones);
      expect(withFrame.sessionDrones, withoutFrame.sessionDrones);
      expect(withFrame.allowedAfter, withoutFrame.allowedAfter);

      // The session cap (the placed bay's own 4-drone max) is what decided:
      // the child-order-first synthetic bay won, the other was refused
      // although its own per-tower limit (12) still had room.
      expect(withFrame.attempts, [
        'bay-0',
        'bay-1',
      ], reason: 'contention is decided in child (insertion) tick order');
      expect(
        withFrame.secondDrones,
        0,
        reason:
            'the session cap exhausts the second bay\'s launch although '
            'its own per-tower limit still has room',
      );
      expect(
        withFrame.firstDrones,
        greaterThan(0),
        reason: 'the child-order-first bay wins the session cap',
      );
      expect(
        withFrame.placedDrones + withFrame.firstDrones + withFrame.secondDrones,
        4,
        reason: 'the session cap (4) bounds the whole contention',
      );
      expect(
        withFrame.sessionDrones,
        4,
        reason: 'the session is left full in both orders',
      );
      expect(withFrame.allowedAfter, [
        0,
        0,
      ], reason: 'neither bay may launch again after the session is full');
    });

    test('each mounted tower renders exactly once per frame', () async {
      final game = OrionDefenseGame(
        squad: testSquadOf([Character.haruto, Character.mio]),
      );
      addTearDown(game.stateNotifier.dispose);
      game.onGameResize(
        Vector2(fixtureWidth.toDouble(), fixtureHeight.toDouble()),
      );
      // ignore: invalid_use_of_internal_member
      game.setMounted();
      game.processLifecycleEvents();
      var id = 300;
      final towers = [GridPosition(1, 2), GridPosition(1, 6)].map((cell) {
        final tower = _CountingTower(
          tower: testTower(
            id: id++,
            character: Character.haruto,
            position: cell,
          ),
          center: boardCenter(cell),
          resolveStats: (_) => fixtureStats(TowerType.laser),
          acquireTarget: (_) => null,
          launchProjectile: (_, _) => true,
        );
        game.add(tower);
        return tower;
      }).toList();
      game.processLifecycleEvents();
      for (var frameIndex = 1; frameIndex <= 2; frameIndex++) {
        final recorder = PictureRecorder();
        game.renderTree(Canvas(recorder));
        recorder.endRecording().dispose();
        for (final tower in towers) {
          expect(
            tower.renderTreeCalls,
            frameIndex,
            reason:
                'each mounted tower must render exactly once per frame '
                '(frame $frameIndex)',
          );
        }
      }
    });
  });
}

/// TowerComponent double that counts its own renderTree calls so a test
/// can assert the game renders each mounted tower exactly once per frame.
class _CountingTower extends TowerComponent {
  _CountingTower({
    required super.tower,
    required super.center,
    required super.resolveStats,
    required super.acquireTarget,
    required super.launchProjectile,
  }) : super(priority: 10);

  int renderTreeCalls = 0;

  @override
  void renderTree(Canvas canvas) {
    renderTreeCalls++;
    super.renderTree(canvas);
  }
}

StageDefinition _modifierStage({
  required List<StageModifier> modifiers,
  required EnemyStats enemyStats,
  int enemyCount = 1,
  double spawnInterval = 1,
}) {
  return StageDefinition(
    id: 'modifier-stage',
    pathCells: const [
      GridPosition(0, 0),
      GridPosition(1, 0),
      GridPosition(2, 0),
      GridPosition(3, 0),
    ],
    waves: [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: enemyCount,
            enemyStats: enemyStats,
            spawnInterval: spawnInterval,
          ),
        ],
        clearBonus: 0,
      ),
    ],
    modifiers: modifiers,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _clearBonusStage({required int clearBonus, int waveCount = 2}) {
  return StageDefinition(
    id: 'clear-bonus-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: List<WaveDefinition>.generate(
      waveCount,
      (_) => WaveDefinition(groups: const [], clearBonus: clearBonus),
      growable: false,
    ),
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _singleEnemyStage() {
  return StageDefinition(
    id: 'single-enemy-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 1,
            enemyStats: EnemyStats(
              health: 100,
              speed: 1,
              baseDamage: 1,
              goldReward: 0,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _twoEnemyDelayedSpawnStage() {
  return StageDefinition(
    id: 'two-enemy-delayed-spawn-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 2,
            spawnInterval: 5,
            enemyStats: EnemyStats(
              health: 100,
              speed: 1,
              baseDamage: 1,
              goldReward: 0,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _twoEnemyImmediateSpawnStage() {
  return StageDefinition(
    id: 'two-enemy-immediate-spawn-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 2,
            spawnInterval: 0.01,
            enemyStats: EnemyStats(
              health: 100,
              speed: 0,
              baseDamage: 1,
              goldReward: 0,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _bossSummonStage() {
  return StageDefinition(
    id: 'boss-summon-stage',
    pathCells: const [
      GridPosition(0, 0),
      GridPosition(1, 0),
      GridPosition(2, 0),
      GridPosition(3, 0),
      GridPosition(4, 0),
    ],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 1,
            enemyStats: BossDefinition(
              health: 5000,
              speed: 10,
              baseDamage: 1,
              goldReward: 0,
              sprite: BossSprite.swarmQueen,
              summonMechanic: SummonMechanic(
                interval: 100,
                firstDelay: 0.5,
                count: 3,
                maxActive: 2,
                minionStats: EnemyStats(
                  health: 50,
                  speed: 10,
                  baseDamage: 1,
                  goldReward: 0,
                ),
              ),
            ),
          ),
        ],
        clearBonus: 0,
      ),
      // A trailing empty wave so clearing the boss wave lands in build phase.
      WaveDefinition(groups: [], clearBonus: 0),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _multipleBossStage() {
  return StageDefinition(
    id: 'multiple-boss-stage',
    pathCells: [
      GridPosition(0, 0),
      GridPosition(1, 0),
      GridPosition(2, 0),
      GridPosition(3, 0),
      GridPosition(4, 0),
    ],
    waves: [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 2,
            spawnInterval: 0.01,
            enemyStats: BossDefinition(
              health: 5000,
              speed: 0,
              baseDamage: 1,
              goldReward: 0,
              sprite: BossSprite.swarmQueen,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _singleBossVictoryStage() {
  return StageDefinition(
    id: 'single-boss-victory-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 1,
            enemyStats: BossDefinition(
              health: 50,
              speed: 0,
              baseDamage: 1,
              goldReward: 0,
              sprite: BossSprite.swarmQueen,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _lethalSingleEnemyStage() {
  return StageDefinition(
    id: 'lethal-single-enemy-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 1,
            enemyStats: EnemyStats(
              health: 100,
              speed: 1000,
              baseDamage: GameBalance.initialBaseHealth,
              goldReward: 0,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _oneEnemyStage({int waveCount = 1}) {
  return StageDefinition(
    id: 'one-enemy-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: [
      for (var i = 0; i < waveCount; i += 1)
        const WaveDefinition(
          groups: [
            WaveGroup(
              enemyCount: 1,
              enemyStats: EnemyStats(
                health: 100,
                speed: 10,
                baseDamage: 1,
                goldReward: 1,
              ),
            ),
          ],
          clearBonus: 0,
        ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

/// Stage whose first two waves are empty (so wave 3 unlocks every impact
/// tower used here) and whose third wave spawns two co-located durable
/// enemies for impact sound tests.
StageDefinition _impactColocatedStage() {
  return StageDefinition(
    id: 'impact-colocated-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(groups: [], clearBonus: 0),
      WaveDefinition(groups: [], clearBonus: 0),
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 2,
            spawnInterval: 0,
            enemyStats: EnemyStats(
              health: 10000,
              speed: 1,
              baseDamage: 1,
              goldReward: 0,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _twoEnemyStage() {
  return StageDefinition(
    id: 'two-enemy-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 2,
            // spawnInterval=0 so both enemies are alive in the same tick.
            spawnInterval: 0,
            enemyStats: EnemyStats(
              health: 100,
              speed: 10,
              baseDamage: 1,
              goldReward: 1,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _twoEnemyDefeatStage() {
  return StageDefinition(
    id: 'two-enemy-defeat-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: const [
      WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 2,
            // spawnInterval=0 so both enemies are alive in the same tick,
            // exercising the mid-tick defeat break in _tickEnemyLogic.
            spawnInterval: 0,
            enemyStats: EnemyStats(
              health: 100,
              speed: 10,
              baseDamage: GameBalance.initialBaseHealth,
              goldReward: 50,
            ),
          ),
        ],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

/// Stage whose first 5 waves are empty (to unlock the wave-6 drone bay) and
/// whose 6th wave spawns a single durable enemy for drone-launch tests.
StageDefinition _droneBayUnlockStage() {
  return StageDefinition(
    id: 'drone-bay-unlock-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: [
      for (var wave = 0; wave < 5; wave += 1)
        const WaveDefinition(groups: [], clearBonus: 0),
      const WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 1,
            enemyStats: EnemyStats(
              health: 10000,
              speed: 1,
              baseDamage: 1,
              goldReward: 0,
            ),
          ),
        ],
        clearBonus: 0,
      ),
      // A trailing empty wave so clearing wave 6 leaves the game in build
      // phase (not won), allowing the sell-during-build flow to be tested.
      const WaveDefinition(groups: [], clearBonus: 0),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

StageDefinition _droneBayModuleRefreshStage() {
  const durableEnemy = EnemyStats(
    health: 100000,
    speed: 1,
    baseDamage: 1,
    goldReward: 0,
  );
  return StageDefinition(
    id: 'drone-bay-module-refresh-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: [
      for (var wave = 0; wave < 5; wave += 1)
        const WaveDefinition(groups: [], clearBonus: 0),
      const WaveDefinition(
        groups: [WaveGroup(enemyCount: 1, enemyStats: durableEnemy)],
        clearBonus: 0,
      ),
      const WaveDefinition(
        groups: [WaveGroup(enemyCount: 1, enemyStats: durableEnemy)],
        clearBonus: 0,
      ),
      const WaveDefinition(groups: [], clearBonus: 0),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

/// Stage that unlocks the gravity well at wave 5 and keeps a lingering field
/// alive across the wave-6 module draft. Waves 1-5 are empty (drafts at 2 and
/// 4 must be dismissed), wave 6 spawns a durable enemy whose gravity field can
/// survive the wave clear into draft 3, and wave 7 spawns another durable
/// enemy to exercise the refreshed field's tick.
StageDefinition _gravityWellModuleRefreshStage() {
  const durableEnemy = EnemyStats(
    health: 100000,
    speed: 1,
    baseDamage: 1,
    goldReward: 0,
  );
  return StageDefinition(
    id: 'gravity-well-module-refresh-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: [
      for (var wave = 0; wave < 5; wave += 1)
        const WaveDefinition(groups: [], clearBonus: 0),
      const WaveDefinition(
        groups: [WaveGroup(enemyCount: 1, enemyStats: durableEnemy)],
        clearBonus: 0,
      ),
      const WaveDefinition(
        groups: [WaveGroup(enemyCount: 1, enemyStats: durableEnemy)],
        clearBonus: 0,
      ),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

/// Stage whose first 4 waves are empty (to unlock the wave-5 gravity well) and
/// whose 5th wave spawns a single durable enemy for gravity-field tests.
StageDefinition _gravityWellUnlockStage({
  List<StageModifier> modifiers = const [],
}) {
  return StageDefinition(
    id: 'gravity-well-unlock-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: [
      for (var wave = 0; wave < 4; wave += 1)
        const WaveDefinition(groups: [], clearBonus: 0),
      const WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 1,
            enemyStats: EnemyStats(
              health: 10000,
              speed: 1,
              baseDamage: 1,
              goldReward: 0,
            ),
          ),
        ],
        clearBonus: 0,
      ),
      // A trailing empty wave so clearing wave 5 leaves the game in build
      // phase (not won), allowing the sell-during-build flow to be tested.
      const WaveDefinition(groups: [], clearBonus: 0),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
    modifiers: modifiers,
  );
}

StageDefinition _lethalGravityFieldStage() {
  return StageDefinition(
    id: 'lethal-gravity-field-stage',
    pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
    waves: [
      for (var wave = 0; wave < 4; wave += 1)
        const WaveDefinition(groups: [], clearBonus: 0),
      const WaveDefinition(
        groups: [
          WaveGroup(
            enemyCount: 2,
            enemyStats: EnemyStats(
              health: 1,
              speed: 0,
              baseDamage: 1,
              goldReward: 0,
            ),
            spawnInterval: 0,
          ),
        ],
        clearBonus: 0,
      ),
      const WaveDefinition(groups: [], clearBonus: 0),
    ],
    unlockDependencies: const [],
    isMainPath: true,
    mainPathOrder: 1,
    mapColumn: 0,
    mapRow: 0,
  );
}

/// Fixture enemy standing at (x, y) board units: sprite-less, so it
/// renders the production body circle plus its own health overlay —
/// one opaque paint attributed cleanly in pixel comparisons.
EnemyComponent fixtureEnemyAt(double x, double y) {
  const stats = EnemyStats(
    health: 10000,
    speed: 0,
    baseDamage: 1,
    goldReward: 0,
  );
  return EnemyComponent(
    enemyId: 900,
    stats: stats,
    logic: EnemyLogic(
      enemyId: 900,
      stats: stats,
      waypoints: [Offset(x, y), Offset(x + 1, y)],
    ),
    onKilled: (_) {},
    onReachedBase: (_) {},
    priority: 20,
  );
}

/// Builds a blank real [Image] of the given size for cache injection.
Future<Image> _solidImage(int width, int height) async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

/// Builds a minimal real sprite for tests that need member art present.
Future<Sprite> _solidSprite() async {
  final image = await _solidImage(1, 1);
  addTearDown(image.dispose);
  return Sprite(image);
}

void _renderCues(OrionDefenseGame game) {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  for (final cue in game.children.whereType<CombatFeedbackComponent>()) {
    cue.render(canvas);
  }
  recorder.endRecording().dispose();
}

/// Manually mounted fixture games never receive a root teardown, so remove
/// their children while the root is still mounted for BoardComponent.onRemove.
void _addMountedGameTeardown(OrionDefenseGame game) {
  addTearDown(() {
    game.processLifecycleEvents();
    final boards = game.children.whereType<BoardComponent>().toList();
    for (final child in game.children.toList()) {
      child.removeFromParent();
    }
    game.processLifecycleEvents();
    for (final board in boards) {
      expect(
        board.isRemoved,
        isTrue,
        reason: 'fixture board cleanup must run through onRemove',
      );
    }
    game.stateNotifier.dispose();
  });
}

void _tapCell(OrionDefenseGame game, GridPosition position) {
  final center = BoardLayout.cellCenter(
    position,
    cellSize: 100,
    boardOrigin: Offset.zero,
  );
  game.onTapUp(
    TapUpEvent(
      1,
      game,
      TapUpDetails(globalPosition: center, kind: PointerDeviceKind.touch),
    ),
  );
}

void _selectPendingModuleIfNeeded(OrionDefenseGame game) {
  final offer = game.snapshot.pendingRunModuleOffer;
  if (offer == null) return;
  final moduleId = offer.moduleIds.firstWhere(
    (id) => id != RunModuleId.emergencySalvage,
  );
  game.selectRunModule(offer.offerId, moduleId);
}

void _tapPoint(OrionDefenseGame game, Vector2 point) {
  game.onTapUp(
    TapUpEvent(
      1,
      game,
      TapUpDetails(
        globalPosition: Offset(point.x, point.y),
        kind: PointerDeviceKind.touch,
      ),
    ),
  );
}

/// English with one toast reworded, to prove the game reads its own l10n.
class _ShoutingL10n extends AppLocalizationsEn {
  @override
  String get toastSelectMember => 'SELECT A MEMBER';
}
