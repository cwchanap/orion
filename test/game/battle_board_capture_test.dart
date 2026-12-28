import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' hide Timer;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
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
    const pixelRatio = 2.0;
    final recorder = PictureRecorder();
    game.renderTree(Canvas(recorder)..scale(pixelRatio));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (screen.width * pixelRatio).round(),
      (screen.height * pixelRatio).round(),
    );
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    picture.dispose();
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

  for (final MapEntry(key: screen, value: viewport) in _screens.entries) {
    for (final stage in OrionCampaign.stages) {
      test('${stage.id} fits ${screen.width.toInt()} wide', () async {
        await loadRealFonts();
        const squad = [Character.haruto, Character.mio];
        final game = OrionDefenseGame(
          stage: stage,
          squad: {for (final member in squad) member: 1},
        );
        addTearDown(game.stateNotifier.dispose);
        game.onGameResize(Vector2(screen.width, screen.height));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        await game.onLoad();
        game.setBoardViewport(viewport);
        for (final cell in stage.pathCells) {
          expect(viewport.contains(game.boardCellCenter(cell)), isTrue);
        }

        final camps = campsBeside(stage, 5);
        void deploy(Character member, GridPosition cell) {
          game.handleBoardTap(game.boardCellCenter(cell));
          game.placeTower(member);
        }

        deploy(Character.haruto, camps[1]);
        void settle(double seconds) {
          for (var t = 0.0; t < seconds; t += 1 / 30) {
            game.update(1 / 30);
            game.processLifecycleEvents();
            // Effects only age once they have been drawn.
            game.renderTree(Canvas(PictureRecorder()));
          }
        }

        settle(0.1);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        final prefix = '${stage.id}-${screen.width.toInt()}';
        await capture(game, screen, '$prefix-build');
        game.beginTowerPlacementPreview(Character.mio);
        game.updateTowerPlacementPreview(game.boardCellCenter(camps[3]));
        await capture(game, screen, '$prefix-place');
        game.cancelTowerPlacementPreview();
        deploy(Character.mio, camps[3]);
        game.startWave();
        settle(7);
        await capture(game, screen, '$prefix-wave');
      });
    }
  }
}
