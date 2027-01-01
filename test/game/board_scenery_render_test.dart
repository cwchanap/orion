import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/cache.dart' show Images;
import 'package:flame/components.dart' show Sprite, Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_scenery_sprites.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/components/board_backdrop_component.dart';
import 'package:orion/game/components/board_component.dart';
import 'package:orion/game/components/board_endpoint_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/board_projection.dart';
import 'package:orion/game/rules/board_scenery.dart';

const _width = 390;
const _height = 844;
const _viewport = Rect.fromLTRB(3, 82, 387, 618.5);

BoardProjection _projectionFor(StageDefinition stage) {
  final cell = math
      .min(_width / BoardLayout.columns, _height / BoardLayout.rows)
      .toDouble();
  final origin = Offset(
    (_width - BoardLayout.columns * cell) / 2,
    math.max(0, (_height - BoardLayout.rows * cell - 176) / 2),
  );
  return BoardProjection(
    cellSize: cell,
    origin: origin,
    pathCells: stage.pathCells,
  );
}

Future<OrionDefenseGame> _start(StageDefinition stage) async {
  final game = OrionDefenseGame(
    stage: stage,
    squad: const {Character.haruto: 1, Character.mio: 1},
  );
  addTearDown(game.stateNotifier.dispose);
  game.onGameResize(Vector2(_width.toDouble(), _height.toDouble()));
  // ignore: invalid_use_of_internal_member
  game.setMounted();
  await game.onLoad();
  game.setBoardViewport(_viewport);
  game.processLifecycleEvents();
  for (final end in game.children.whereType<BoardEndpointComponent>()) {
    await end.ensureHalo();
  }
  return game;
}

Future<ByteData> _frame(OrionDefenseGame game) async {
  final recorder = PictureRecorder();
  game.renderTree(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(_width, _height);
  final data = await image.toByteData(format: ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();
  return data!;
}

int _pixelIndex(Offset point) =>
    point.dy.round().clamp(0, _height - 1) * _width +
    point.dx.round().clamp(0, _width - 1);

int _maxDiff(ByteData a, ByteData b, int pixel) {
  var max = 0;
  for (var c = 0; c < 4; c += 1) {
    final delta = (a.getUint8(pixel * 4 + c) - b.getUint8(pixel * 4 + c)).abs();
    if (delta > max) max = delta;
  }
  return max;
}

int _diffCount(ByteData a, ByteData b, int threshold) {
  var count = 0;
  for (var pixel = 0; pixel < _width * _height; pixel += 1) {
    if (_maxDiff(a, b, pixel) > threshold) count += 1;
  }
  return count;
}

Future<Image> _solidImage(Color color) async {
  final recorder = PictureRecorder();
  Canvas(
    recorder,
  ).drawRect(const Rect.fromLTWH(0, 0, 8, 8), Paint()..color = color);
  final picture = recorder.endRecording();
  final image = await picture.toImage(8, 8);
  picture.dispose();
  return image;
}

Future<void> _replaceBackdrop(OrionDefenseGame game, Image? image) async {
  for (final component
      in game.children.whereType<BoardBackdropComponent>().toList()) {
    component.removeFromParent();
  }
  game.add(
    BoardBackdropComponent(
      image: image,
      size: Vector2(_width.toDouble(), _height.toDouble()),
    ),
  );
  game.update(0);
  game.processLifecycleEvents();
}

Future<void> _replaceBoard(OrionDefenseGame game, BoardComponent board) async {
  for (final component in game.children.whereType<BoardComponent>().toList()) {
    component.removeFromParent();
  }
  game.update(0);
  game.processLifecycleEvents();
  game.add(board);
  game.update(0);
  game.processLifecycleEvents();
}

Rect _screenUprightBox(
  OrionDefenseGame game,
  BoardProjection projection,
  SceneryPiece piece,
) {
  final frame = _screenFrame(game, projection, piece);
  final box = BoardScenery.uprightBox(piece, projection);
  final boxOffset = box.topLeft - BoardScenery.feetOnBoard(piece, projection);
  return Rect.fromLTWH(
    frame.feet.dx + boxOffset.dx * frame.scale,
    frame.feet.dy + boxOffset.dy * frame.scale,
    box.width * frame.scale,
    box.height * frame.scale,
  );
}

int _spriteAlphaAt(
  Sprite sprite,
  ByteData imageData,
  Rect screenBox,
  Offset point,
) {
  if (!screenBox.contains(point)) return 0;
  final x =
      (sprite.src.left +
              (point.dx - screenBox.left) / screenBox.width * sprite.src.width)
          .floor();
  final y =
      (sprite.src.top +
              (point.dy - screenBox.top) / screenBox.height * sprite.src.height)
          .floor();
  if (x < 0 || x >= sprite.image.width || y < 0 || y >= sprite.image.height) {
    return 0;
  }
  return imageData.getUint8((y * sprite.image.width + x) * 4 + 3);
}

({Offset feet, double scale}) _screenFrame(
  OrionDefenseGame game,
  BoardProjection projection,
  SceneryPiece piece,
) {
  final flat = Offset(
    projection.origin.dx + piece.x * projection.cellSize,
    projection.origin.dy + piece.y * projection.cellSize,
  );
  final feet = game.boardPointOnCanvas(flat, height: projection.snowHeight);
  final step = game.boardPointOnCanvas(
    flat + Offset(projection.cellSize, 0),
    height: projection.snowHeight,
  );
  return (feet: feet, scale: (step.dx - feet.dx) / projection.cellSize);
}

/// Maps a point in a piece's upright box (board-space offsets from its feet)
/// to canvas coordinates under the game's current camera.
Offset _screenOffset(Offset feet, double scale, Offset offsetInBoard) =>
    feet + offsetInBoard * scale;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'scenery draws after ground, before lane/characters and vignette',
    () async {
      final stage = OrionCampaign.stageOne;
      final projection = _projectionFor(stage);
      final game = await _start(stage);
      final realPieces = BoardScenery.piecesFor(projection, stage.pathCells);
      final sprites = game.scenerySprites!;
      final skin = game.children
          .whereType<BoardBackdropComponent>()
          .single
          .image;

      // Ground first: hiding the scenery changes a large area, so the scenery
      // is painted over the opaque full-bleed ground.
      final withScenery = await _frame(game);
      game.debugSetScenerySprites(null);
      final noScenery = await _frame(game);
      game.debugSetScenerySprites(sprites);
      expect(_diffCount(withScenery, noScenery, 20), greaterThan(500));

      // Vignette last (of the backdrop passes): an opaque scenery pixel is
      // independent of the ground image but darker than the same pixel drawn
      // when the vignette is absent.
      final normal = await _frame(game);
      final altGround = await _solidImage(const Color(0xFF808080));
      await _replaceBackdrop(game, altGround);
      final alt = await _frame(game);
      await _replaceBackdrop(game, null);
      final noVignette = await _frame(game);
      await _replaceBackdrop(game, skin);
      var darkenedScenery = 0;
      for (var pixel = 0; pixel < _width * _height; pixel += 1) {
        // Opaque scenery: unchanged by swapping the ground behind it.
        if (_maxDiff(normal, alt, pixel) > 2) continue;
        // Battle art (lane, endpoints, members) is drawn after the vignette,
        // so it is unchanged without it; only scenery/vignette pixels change.
        if (_maxDiff(normal, noVignette, pixel) > 12) darkenedScenery += 1;
      }
      expect(
        darkenedScenery,
        greaterThan(100),
        reason: 'scenery pixels must be darkened by the vignette pass',
      );

      // Before the lane: a piece injected over a lane cell is hidden by the
      // opaque lane art drawn after it, yet visible elsewhere.
      final laneCell = stage.pathCells[7];
      final lanePiece = SceneryPiece(
        SceneryKind.rockLarge,
        laneCell.column + 0.5,
        laneCell.row + 1.25,
        2.5,
      );
      game.debugSetSceneryPieces([lanePiece]);
      final laneCovered = await _frame(game);
      game.debugSetSceneryPieces(const []);
      final laneBare = await _frame(game);
      expect(
        _diffCount(laneCovered, laneBare, 20),
        greaterThan(200),
        reason: 'the injected piece still draws outside the lane',
      );
      final laneCentre = game.boardCellCenter(laneCell);
      final laneSamples = [
        for (final dx in const [-2.0, 0.0, 2.0])
          for (final dy in const [-2.0, 0.0, 2.0]) laneCentre + Offset(dx, dy),
      ];
      for (final point in laneSamples) {
        expect(
          _maxDiff(laneCovered, laneBare, _pixelIndex(point)),
          lessThanOrEqualTo(2),
          reason: 'the lane covers the piece at $point',
        );
      }

      // The sampled lane pixels must be rock body, not only its soft shadow:
      // without the lane, at least one opaque sprite pixel changes there.
      final board = game.children.whereType<BoardComponent>().single;
      await _replaceBoard(
        game,
        _LanelessBoardComponent(
          cellSize: board.cellSize,
          pathCells: board.pathCells,
          bankRise: board.bankRise,
          pathTiles: board.pathTiles,
          position: board.position.clone(),
          priority: board.priority,
        ),
      );
      game.debugSetSceneryPieces([lanePiece]);
      final lanelessRock = await _frame(game);
      game.debugSetSceneryPieces(const []);
      final lanelessBare = await _frame(game);
      await _replaceBoard(game, board);

      final rockSprite = sprites.sprite(SceneryKind.rockLarge)!;
      final rockImageData = await rockSprite.image.toByteData(
        format: ImageByteFormat.rawRgba,
      );
      final rockBox = _screenUprightBox(game, projection, lanePiece);
      final exposedBodySamples = [
        for (final point in laneSamples)
          if (_spriteAlphaAt(rockSprite, rockImageData!, rockBox, point) >=
                  200 &&
              _maxDiff(lanelessRock, lanelessBare, _pixelIndex(point)) > 20)
            point,
      ];
      expect(
        exposedBodySamples,
        isNotEmpty,
        reason: 'the rock body must cross the sampled lane pixels',
      );
      for (final point in exposedBodySamples) {
        expect(
          _maxDiff(laneCovered, laneBare, _pixelIndex(point)),
          lessThanOrEqualTo(2),
          reason: 'the lane hides the rock body at $point',
        );
      }

      // Before characters: a deployed member hides the piece behind it.
      final memberCell = const GridPosition(1, 2);
      final memberPiece = SceneryPiece(
        SceneryKind.rockLarge,
        memberCell.column + 0.5,
        memberCell.row + 0.5,
        2.5,
      );
      game.debugSetSceneryPieces([memberPiece]);
      final pieceBare = await _frame(game);
      game.debugSetSceneryPieces(const []);
      final emptyBare = await _frame(game);
      expect(_diffCount(pieceBare, emptyBare, 20), greaterThan(200));

      game.handleBoardTap(game.boardCellCenter(memberCell));
      game.placeTower(Character.haruto);
      game.update(0);
      game.processLifecycleEvents();
      game.debugSetSceneryPieces(const []);
      final memberNoPiece = await _frame(game);
      game.debugSetSceneryPieces([memberPiece]);
      final memberWithPiece = await _frame(game);
      game.debugSetSceneryPieces(realPieces);

      var memberInk = 0;
      var hiddenByMember = 0;
      for (var pixel = 0; pixel < _width * _height; pixel += 1) {
        // Strong member-over-ground pixels: opaque character art.
        if (_maxDiff(memberNoPiece, emptyBare, pixel) <= 80) continue;
        memberInk += 1;
        if (_maxDiff(memberWithPiece, memberNoPiece, pixel) > 10) {
          hiddenByMember += 1;
        }
      }
      expect(memberInk, greaterThan(200));
      expect(
        hiddenByMember / memberInk,
        lessThan(0.05),
        reason: 'members draw over the scenery behind them',
      );
    },
  );

  test(
    'scenery follows zoom and pan and is not clipped to the viewport',
    () async {
      final stage = OrionCampaign.stageOne;
      final projection = _projectionFor(stage);
      final game = await _start(stage);
      final sprites = game.scenerySprites!;
      final realPieces = BoardScenery.piecesFor(projection, stage.pathCells);

      Future<ByteData> frameWith(bool scenery) async {
        game.debugSetScenerySprites(scenery ? sprites : null);
        final data = await _frame(game);
        game.debugSetScenerySprites(sprites);
        return data;
      }

      final fitOn = await frameWith(true);
      final fitOff = await frameWith(false);
      final fitMask = <int>{
        for (var pixel = 0; pixel < _width * _height; pixel += 1)
          if (_maxDiff(fitOn, fitOff, pixel) > 20) pixel,
      };
      expect(fitMask.length, greaterThan(500));
      final topBand = fitMask
          .where((pixel) => pixel ~/ _width < _viewport.top)
          .length;
      final bottomBand = fitMask
          .where((pixel) => pixel ~/ _width > _viewport.bottom)
          .length;
      expect(topBand, greaterThan(100), reason: 'trees show above the board');
      expect(
        bottomBand,
        greaterThan(100),
        reason: 'foreground pieces show below the board',
      );

      // Pick a foreground piece that a modest zoom moves below the board
      // viewport while it stays on the canvas.
      final piece = realPieces.firstWhere(
        (p) => p.kind == SceneryKind.rockCluster && p.y > 13 && p.y < 14,
      );
      final fit = _screenFrame(game, projection, piece);
      final fitBox = _screenUprightBox(game, projection, piece);
      Offset? chosen;
      var chosenDiff = 0;
      for (var y = fitBox.top.floor(); y <= fitBox.bottom.floor(); y += 1) {
        for (var x = fitBox.left.floor(); x <= fitBox.right.floor(); x += 1) {
          if (x < 0 || x >= _width || y < 0 || y >= _height) continue;
          final delta = _maxDiff(fitOn, fitOff, y * _width + x);
          if (delta > chosenDiff) {
            chosenDiff = delta;
            chosen = Offset(x.toDouble(), y.toDouble());
          }
        }
      }
      expect(chosen, isNotNull);
      expect(chosenDiff, greaterThan(20));
      final localOffset = (chosen! - fit.feet) / fit.scale;

      game.zoomBoardCameraAt(
        oldFocalPoint: _viewport.center,
        newFocalPoint: _viewport.center,
        scaleFactor: 1.2,
      );
      expect(game.boardZoom, closeTo(1.2, 1e-6));
      final zoomed = _screenFrame(game, projection, piece);
      final zoomedPoint = _screenOffset(zoomed.feet, zoomed.scale, localOffset);
      expect(
        zoomedPoint.dy,
        greaterThan(_viewport.bottom),
        reason:
            'the chosen foreground piece now lies below the clipped viewport',
      );
      expect(zoomedPoint.dy, lessThan(_height - 2));
      final zoomOn = await frameWith(true);
      final zoomOff = await frameWith(false);
      expect(
        _maxDiff(zoomOn, zoomOff, _pixelIndex(zoomedPoint)),
        greaterThan(20),
        reason: 'scenery must move with the board camera, unclipped',
      );
      final zoomMask = <int>{
        for (var pixel = 0; pixel < _width * _height; pixel += 1)
          if (_maxDiff(zoomOn, zoomOff, pixel) > 20) pixel,
      };
      expect(
        zoomMask.intersection(fitMask).length / zoomMask.length,
        lessThan(0.75),
        reason: 'the zoomed scenery layer differs from the fitted one',
      );

      // Pan: at fixed zoom, scenery moves by the same delta as the board.
      const referenceCell = GridPosition(0, 0);
      final beforePan = game.boardCellCenter(referenceCell);
      game.panBoardCamera(const Offset(-100, 0));
      final panDelta = game.boardCellCenter(referenceCell) - beforePan;
      expect(panDelta.dx.abs(), greaterThan(5));
      final pannedPoint = zoomedPoint + panDelta;
      final panOn = await frameWith(true);
      final panOff = await frameWith(false);
      expect(pannedPoint.dy, lessThan(_height));
      expect(
        _maxDiff(panOn, panOff, _pixelIndex(pannedPoint)),
        greaterThan(20),
        reason: 'scenery follows the pan exactly as the board does',
      );
    },
  );

  test('a wave plays and clears with every scenery sprite missing', () async {
    final base = OrionCampaign.stageOne;
    final stage = StageDefinition(
      id: base.id,
      pathCells: base.pathCells,
      waves: [
        WaveDefinition(
          groups: [
            WaveGroup(
              enemyCount: 1,
              enemyStats: GameBalance.enemyArchetype(EnemyArchetype.swarmDrone),
            ),
          ],
          clearBonus: 0,
        ),
      ],
    );
    final game = await _start(stage);
    final missing = await GameScenerySprites.load(_FailingImages());
    for (final kind in SceneryKind.values) {
      expect(missing.sprite(kind), isNull);
    }
    game.debugSetScenerySprites(missing);

    // The battle renders at build even with no scenery art.
    final buildFrame = await _frame(game);
    final groundPixel = _pixelIndex(const Offset(_width / 2, 400));
    expect(buildFrame.getUint8(groundPixel * 4 + 3), 0xFF);

    // Deploy far from the route so the wave plays out and clears.
    final cell = const GridPosition(7, 0);
    expect(
      BoardLayout.isBuildableCell(cell, pathCells: stage.pathCells),
      isTrue,
    );
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(Character.haruto);
    game.update(0);
    game.processLifecycleEvents();
    game.startWave();
    expect(game.snapshot.phase, GamePhase.wave);

    var renderedMidWave = 0;
    for (
      var tick = 0;
      tick < 6000 && game.snapshot.phase == GamePhase.wave;
      tick += 1
    ) {
      game.update(1 / 30);
      game.processLifecycleEvents();
      if (tick % 30 == 0) {
        await _frame(game);
        if (game.snapshot.phase == GamePhase.wave) renderedMidWave += 1;
      }
    }
    expect(game.snapshot.phase, GamePhase.won);
    expect(renderedMidWave, greaterThan(0));
    expect(game.snapshot.wavesCleared, 1);
    final wonFrame = await _frame(game);
    expect(wonFrame.getUint8(groundPixel * 4 + 3), 0xFF);
  });
}

class _LanelessBoardComponent extends BoardComponent {
  _LanelessBoardComponent({
    required super.cellSize,
    required super.pathCells,
    super.bankRise,
    super.pathTiles,
    super.position,
    super.priority,
  });

  @override
  void renderTerrain(Canvas canvas, {double westEdge = 0}) {}
}

class _FailingImages extends Images {
  @override
  Future<Image> load(String fileName, {String? key, String? package}) {
    throw StateError('missing $fileName');
  }
}
