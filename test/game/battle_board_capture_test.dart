import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' hide Timer;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/components/board_endpoint_component.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_camera.dart';
import 'package:orion/game/rules/board_layout.dart';

import '../support/real_fonts.dart';

/// The measured board area of the running game at each reviewed screen size.
final _screens = {
  const Size(390, 844): const Rect.fromLTRB(3, 82, 387, 618.5),
  const Size(320, 568): const Rect.fromLTRB(3, 82, 317, 286.5),
};

/// Every route on both screens. With `ORION_CAPTURE_DIR` set each board is
/// also written as a PNG for the visual check against the mockups.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> capture(OrionDefenseGame game, Size screen, String name) async {
    final dir = Platform.environment['ORION_CAPTURE_DIR'];
    if (dir == null || dir.isEmpty) return;
    // The gate's and Hearth's halos bake asynchronously; wait for them so an
    // unfinished halo never lands in a capture.
    game.processLifecycleEvents();
    await Future.wait([
      for (final end in game.children.whereType<BoardEndpointComponent>())
        end.ensureHalo(),
    ]);
    const pixelRatio = 2.0;
    // Boss names are kept on screen by reading the canvas transform, so the
    // game draws at 1x as it does in the app and is enlarged afterwards.
    final board = PictureRecorder();
    game.renderTree(Canvas(board));
    final frame = board.endRecording();
    final recorder = PictureRecorder();
    Canvas(recorder)
      ..scale(pixelRatio)
      ..drawPicture(frame);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (screen.width * pixelRatio).round(),
      (screen.height * pixelRatio).round(),
    );
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    frame.dispose();
    Directory(dir).createSync(recursive: true);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  }

  /// The open cells that touch the route, spread along it.
  List<GridPosition> campsBeside(StageDefinition stage, int count) {
    final beside = <GridPosition>{
      for (final cell in stage.pathCells)
        for (final (dx, dy) in const [(0, 1), (1, 0), (-1, 0), (0, -1)])
          if (BoardLayout.isBuildableCell(
            GridPosition(cell.column + dx, cell.row + dy),
            pathCells: stage.pathCells,
          ))
            GridPosition(cell.column + dx, cell.row + dy),
    }.toList();
    return [
      for (var i = 0; i < count; i += 1) beside[i * beside.length ~/ count],
    ];
  }

  StageDefinition withWave(StageDefinition stage, List<WaveGroup> groups) =>
      StageDefinition(
        id: stage.id,
        pathCells: stage.pathCells,
        waves: [WaveDefinition(groups: groups, clearBonus: 0)],
      );

  Future<OrionDefenseGame> start(
    StageDefinition stage,
    Size screen, {
    bool reduceMotion = false,
  }) async {
    final game = OrionDefenseGame(
      stage: stage,
      squad: const {Character.haruto: 1, Character.mio: 1},
      reduceMotion: reduceMotion,
    );
    addTearDown(game.stateNotifier.dispose);
    game.onGameResize(Vector2(screen.width, screen.height));
    // ignore: invalid_use_of_internal_member
    game.setMounted();
    await game.onLoad();
    game.setBoardViewport(_screens[screen]!);
    return game;
  }

  void deploy(OrionDefenseGame game, Character member, GridPosition cell) {
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(member);
  }

  void settle(OrionDefenseGame game, double seconds) {
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      game.update(1 / 30);
      game.processLifecycleEvents();
      // Effects only age once they have been drawn.
      final frame = PictureRecorder();
      game.renderTree(Canvas(frame));
      frame.endRecording().dispose();
    }
  }

  for (final MapEntry(key: screen, value: viewport) in _screens.entries) {
    final width = screen.width.toInt();

    test('a boss enters Dead Foundry $width wide', () async {
      await loadRealFonts();
      final game = await start(
        withWave(
          OrionCampaign.stages.firstWhere((s) => s.id == 'asteroid-foundry'),
          const [
            WaveGroup(enemyCount: 1, enemyStats: GameBalance.armoredExcavator),
          ],
        ),
        screen,
      );
      game.startWave();
      settle(game, 0.02);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await capture(game, screen, 'boss-$width-fit');
      game.zoomBoardCameraAt(
        oldFocalPoint: viewport.topLeft,
        newFocalPoint: viewport.topLeft,
        scaleFactor: 100,
      );
      await capture(game, screen, 'boss-$width-zoomed');
    });

    test(
      'a pale Ice-shelled Walker on Dead Foundry top row $width wide',
      () async {
        await loadRealFonts();
        final stage = OrionCampaign.stages.firstWhere(
          (s) => s.id == 'asteroid-foundry',
        );
        final game = await start(
          withWave(stage, [
            WaveGroup(
              enemyCount: 1,
              enemyStats: GameBalance.enemyArchetype(
                EnemyArchetype.shieldedDrone,
              ),
            ),
          ]),
          screen,
        );
        deploy(game, Character.haruto, const GridPosition(3, 0));
        game.startWave();
        settle(game, 0.3);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await capture(game, screen, 'toprow-$width');
      },
    );

    test('a crawler passes behind a member $width wide', () async {
      await loadRealFonts();
      final stage = OrionCampaign.stageOne;
      final game = await start(
        withWave(stage, [
          WaveGroup(
            enemyCount: 1,
            enemyStats: GameBalance.enemyArchetype(EnemyArchetype.swarmDrone),
          ),
        ]),
        screen,
      );
      // A member just below the lane stands in front of it. Past the first
      // bend, so the gate is out of the picture.
      final lane = stage.pathCells.firstWhere(
        (cell) =>
            cell.row > stage.pathCells.first.row &&
            BoardLayout.isBuildableCell(
              GridPosition(cell.column, cell.row + 1),
              pathCells: stage.pathCells,
            ),
      );
      deploy(game, Character.haruto, GridPosition(lane.column, lane.row + 1));
      game.startWave();
      final passing = game.boardCellCenter(lane);
      // Enemies walk a little off the middle of the lane.
      final reach =
          (game.boardCellCenter(const GridPosition(1, 0)) -
                  game.boardCellCenter(const GridPosition(0, 0)))
              .dx /
          3;
      var away = double.infinity;
      for (var i = 0; i < 400 && away > reach; i += 1) {
        settle(game, 0.03);
        final crawler = game.children.whereType<EnemyComponent>().single;
        // It must live long enough to get there.
        crawler.logic.health = crawler.maxHealth;
        final feet = game.boardPointOnCanvas(crawler.position.toOffset());
        away = (feet - passing).distance;
      }
      expect(away, lessThanOrEqualTo(reach));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await capture(game, screen, 'hidden-$width');
    });

    for (final stage in OrionCampaign.stages) {
      test('${stage.id} fits ${screen.width.toInt()} wide', () async {
        await loadRealFonts();
        final game = await start(
          withWave(stage, [
            for (final archetype in EnemyArchetype.values)
              WaveGroup(
                enemyCount: 1,
                enemyStats: GameBalance.enemyArchetype(archetype),
              ),
          ]),
          screen,
        );
        for (final cell in stage.pathCells) {
          expect(viewport.contains(game.boardCellCenter(cell)), isTrue);
        }

        final camps = campsBeside(stage, 5);
        deploy(game, Character.haruto, camps[1]);
        settle(game, 0.1);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        final prefix = '${stage.id}-${screen.width.toInt()}';
        await capture(game, screen, '$prefix-build');
        game.beginTowerPlacementPreview(Character.mio);
        game.updateTowerPlacementPreview(game.boardCellCenter(camps[3]));
        await capture(game, screen, '$prefix-place');
        game.cancelTowerPlacementPreview();
        deploy(game, Character.mio, camps[3]);
        game.startWave();
        settle(game, 8.5);
        await capture(game, screen, '$prefix-wave');
        // Same fixed game time as the wave capture: only the camera moves.
        for (final (label, cell) in [
          ('entrance', stage.pathCells.first),
          ('hearth', stage.pathCells.last),
        ]) {
          game.resetBoardCamera();
          game.zoomBoardCameraAt(
            oldFocalPoint: game.boardCellCenter(cell),
            newFocalPoint: viewport.center,
            scaleFactor: BoardCamera.maxZoom,
          );
          await capture(game, screen, '$prefix-$label');
        }
      });
    }

    test('Ember Road stays still with Reduced Motion $width wide', () async {
      await loadRealFonts();
      final stage = OrionCampaign.stages.first;
      expect(stage.id, 'outpost-alpha');
      final game = await start(
        withWave(stage, [
          for (final archetype in EnemyArchetype.values)
            WaveGroup(
              enemyCount: 1,
              enemyStats: GameBalance.enemyArchetype(archetype),
            ),
        ]),
        screen,
        reduceMotion: true,
      );
      final camps = campsBeside(stage, 5);
      deploy(game, Character.haruto, camps[1]);
      settle(game, 0.1);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await capture(game, screen, 'reduced-outpost-alpha-$width-build');
      deploy(game, Character.mio, camps[3]);
      game.startWave();
      settle(game, 8.5);
      await capture(game, screen, 'reduced-outpost-alpha-$width-wave');
    });
  }
}
