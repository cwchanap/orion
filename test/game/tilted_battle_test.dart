import 'dart:ui';

import 'package:flame/components.dart' hide Timer;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_enemy_sprites.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/components/board_component.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/l10n/app_localizations.dart';

import '../support/real_fonts.dart';

/// The measured board area of the running game at each reviewed screen size.
final _screens = {
  const Size(390, 844): const Rect.fromLTRB(3, 82, 387, 618.5),
  const Size(320, 568): const Rect.fromLTRB(3, 82, 317, 286.5),
};

/// What the tilted board promises the player during a wave, on the real
/// routes at the real screen sizes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  StageDefinition withWave(StageDefinition stage, List<WaveGroup> groups) =>
      StageDefinition(
        id: stage.id,
        pathCells: stage.pathCells,
        waves: [WaveDefinition(groups: groups, clearBonus: 0)],
        mapColumn: 0,
        mapRow: 0,
      );

  Future<OrionDefenseGame> start(
    StageDefinition stage,
    Size screen, {
    RunMode mode = RunMode.mission,
    Locale locale = const Locale('en'),
  }) async {
    final game = OrionDefenseGame(
      stage: stage,
      mode: mode,
      l10n: lookupAppLocalizations(locale),
    );
    addTearDown(game.stateNotifier.dispose);
    game.onGameResize(Vector2(screen.width, screen.height));
    // ignore: invalid_use_of_internal_member
    game.setMounted();
    await game.onLoad();
    game.setBoardViewport(_screens[screen]!);
    return game;
  }

  List<EnemyComponent> enemiesOf(OrionDefenseGame game) =>
      game.children.whereType<EnemyComponent>().toList();

  void tick(OrionDefenseGame game, double dt) {
    game.update(dt);
    game.processLifecycleEvents();
  }

  Offset feetOf(OrionDefenseGame game, EnemyComponent enemy) =>
      game.boardPointOnCanvas(enemy.position.toOffset());

  double scaleOf(OrionDefenseGame game) =>
      (game.boardPointOnCanvas(const Offset(100, 0)) -
              game.boardPointOnCanvas(Offset.zero))
          .dx /
      100;

  Rect bodyOf(OrionDefenseGame game, EnemyComponent enemy) {
    final scale = scaleOf(game);
    final feet = feetOf(game, enemy);
    final body = enemy.bodyBox;
    return Rect.fromLTRB(
      feet.dx + body.left * scale,
      feet.dy + body.top * scale,
      feet.dx + body.right * scale,
      feet.dy + body.bottom * scale,
    );
  }

  group('a boss entering Dead Foundry', () {
    /// The screen area the boss's name, badges and bars are painted in.
    Future<Rect> readoutInk(
      OrionDefenseGame game,
      EnemyComponent boss,
      Size screen,
    ) async {
      const margin = 200;
      final width = screen.width.toInt() + 2 * margin;
      final height = screen.height.toInt() + 2 * margin;
      final feet = feetOf(game, boss);
      final scale = scaleOf(game);
      // The margin is outside the screen: ink there is ink cut off. The
      // renderer reads the canvas transform to find the screen, so the
      // margin is added to the area it is given as well.
      const shift = Offset(margin * 1.0, margin * 1.0);
      final area = boss.screenViewport!;
      boss.screenViewport = area.shift(shift);
      final recorder = PictureRecorder();
      boss.renderReadouts(
        Canvas(recorder)
          ..translate(
            feet.dx - boss.radius * scale + margin,
            feet.dy - boss.radius * scale + margin,
          )
          ..scale(scale),
      );
      boss.screenViewport = area;
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      final bytes = (await image.toByteData())!;
      image.dispose();
      picture.dispose();
      var ink = Rect.fromLTRB(1e9, 1e9, -1e9, -1e9);
      for (var y = 0; y < height; y += 1) {
        for (var x = 0; x < width; x += 1) {
          // Faint edge pixels are antialiasing, not a cut.
          if (bytes.getUint8((y * width + x) * 4 + 3) < 64) continue;
          ink = Rect.fromLTRB(
            x < ink.left ? x * 1.0 : ink.left,
            y < ink.top ? y * 1.0 : ink.top,
            x + 1 > ink.right ? x + 1.0 : ink.right,
            y + 1 > ink.bottom ? y + 1.0 : ink.bottom,
          );
        }
      }
      return ink.shift(-shift);
    }

    for (final MapEntry(key: screen, value: viewport) in _screens.entries) {
      for (final zoomed in [false, true]) {
        for (final locale in const [
          Locale('en'),
          Locale('ja'),
          Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ]) {
          test('is readable on its first frame, ${screen.width.toInt()} wide '
              '${zoomed ? 'zoomed in' : 'at fit'}, $locale', () async {
            await loadRealFonts();
            await loadCjkMetricsFont();
            final foundry = OrionCampaign.stages.firstWhere(
              (stage) => stage.id == 'asteroid-foundry',
            );
            final game = await start(
              withWave(foundry, const [
                WaveGroup(
                  enemyCount: 1,
                  enemyStats: GameBalance.armoredExcavator,
                ),
              ]),
              screen,
              locale: locale,
            );
            if (zoomed) {
              game.zoomBoardCameraAt(
                oldFocalPoint: viewport.topLeft,
                newFocalPoint: viewport.topLeft,
                scaleFactor: 100,
              );
            }
            game.startWave();
            tick(game, 0.01);
            final boss = enemiesOf(game).single;

            final ink = await readoutInk(game, boss, screen);
            expect(ink.width, greaterThan(20));
            expect(
              viewport.inflate(0.5).expandToInclude(ink),
              viewport.inflate(0.5),
              reason: 'name and bars at $ink',
            );

            final body = bodyOf(game, boss);
            final seen = body.intersect(
              Rect.fromLTRB(0, viewport.top, screen.width, viewport.bottom),
            );
            expect(seen.top, body.top, reason: 'the head is not cut off');
            expect(
              seen.width * seen.height / (body.width * body.height),
              greaterThanOrEqualTo(0.8),
            );
          });
        }
      }
    }
  });

  test('a board squeezed to a sliver costs no more to draw', () async {
    final game = await start(OrionCampaign.stages.first, const Size(320, 568));
    int calls() {
      tick(game, 0);
      final canvas = TestRecordingCanvas();
      game.children.whereType<BoardComponent>().single.renderTerrain(
        canvas,
        westEdge: -game.boardPointOnCanvas(Offset.zero).dx / scaleOf(game),
      );
      return canvas.invocations.length;
    }

    final open = calls();
    // What an expanded Field Modules panel can leave of the board.
    game.setBoardViewport(const Rect.fromLTRB(3, 82, 317, 83));
    expect(calls(), lessThan(open * 3));
  });

  test('every enemy type wears its own sprite, also when Endless Watch '
      'has made it tougher', () async {
    final game = await start(
      withWave(OrionCampaign.stageOne, [
        for (final archetype in EnemyArchetype.values)
          WaveGroup(
            enemyCount: 1,
            enemyStats: GameBalance.enemyArchetype(archetype),
            spawnInterval: 0.01,
          ),
      ]),
      const Size(390, 844),
      mode: RunMode.endless,
    );
    for (var loop = 0; loop < 2; loop += 1) {
      game.startWave();
      for (var i = 0; i < 20; i += 1) {
        tick(game, 0.02);
      }
      final enemies = enemiesOf(game);
      expect(enemies, hasLength(EnemyArchetype.values.length));
      for (final (i, enemy) in enemies.indexed) {
        final archetype = EnemyArchetype.values[i];
        final stats = GameBalance.enemyArchetype(archetype);
        expect(enemy.stats, same(stats));
        if (loop > 0) expect(enemy.maxHealth, greaterThan(stats.health));
        final canvas = _ImageCanvas();
        enemy.renderUpright(canvas);
        expect(canvas.images, [
          same(game.images.fromCache(GameEnemySprites.fileNameFor(archetype))),
        ], reason: '${archetype.name} in loop $loop');
      }
      for (final enemy in enemies) {
        enemy.applyDamage(1e6, bypassArmor: true);
      }
      for (var i = 0; i < 20; i += 1) {
        tick(game, 0.02);
      }
      expect(game.snapshot.phase, GamePhase.build);
    }
  });

  test('a tap where two enemies overlap picks the one in front', () async {
    // Two crawlers a few steps apart on Ember Road: after the first bend one
    // is lower on the board and covers part of the other.
    final game = await start(
      withWave(OrionCampaign.stageOne, [
        WaveGroup(
          enemyCount: 2,
          enemyStats: GameBalance.enemyArchetype(EnemyArchetype.swarmDrone),
          spawnInterval: 0.3,
        ),
      ]),
      const Size(390, 844),
    );
    game.startWave();
    var checked = 0;
    for (var i = 0; i < 400 && checked < 20; i += 1) {
      tick(game, 0.05);
      final enemies = enemiesOf(game);
      if (enemies.length != 2) continue;
      final [a, b] = enemies;
      if ((a.position.y - b.position.y).abs() < 4) continue;
      final (front, back) = a.position.y > b.position.y ? (a, b) : (b, a);
      final both = bodyOf(game, front).intersect(bodyOf(game, back));
      if (both.width < 4 || both.height < 4) continue;
      checked += 1;
      game.handleBoardTap(both.center);
      expect(game.inspectedEnemyId, front.enemyId);
    }
    expect(checked, greaterThan(0), reason: 'the two must overlap');
  });

  for (final screen in _screens.keys) {
    test('a tap on one enemy alone picks it, even beside another, '
        '${screen.width.toInt()} wide', () async {
      final game = await start(
        withWave(OrionCampaign.stageOne, [
          WaveGroup(
            enemyCount: 5,
            enemyStats: GameBalance.enemyArchetype(EnemyArchetype.swarmDrone),
            spawnInterval: 0.4,
          ),
        ]),
        screen,
      );
      game.startWave();
      var checked = 0;
      var wrong = 0;
      for (var i = 0; i < 300; i += 1) {
        tick(game, 0.05);
        final enemies = enemiesOf(game);
        for (final enemy in enemies) {
          final tap = bodyOf(game, enemy).center;
          final alone = enemies.every(
            (other) => other == enemy || !bodyOf(game, other).contains(tap),
          );
          if (!alone) continue;
          checked += 1;
          game.handleBoardTap(tap);
          if (game.inspectedEnemyId != enemy.enemyId) wrong += 1;
        }
      }
      expect(checked, greaterThan(100));
      expect(wrong, 0, reason: '$wrong of $checked taps picked a neighbour');
    });
  }
}

/// Records which images are painted.
class _ImageCanvas implements Canvas {
  final images = <Image>[];

  @override
  void drawImageRect(Image image, Rect src, Rect dst, Paint paint) =>
      images.add(image);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
