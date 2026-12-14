import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/tower_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/enemy_logic.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

Future<ui.Image> _solidImage(
  int width,
  int height, [
  int argb = 0xFFFFFFFF,
]) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = ui.Color(argb),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

Future<ByteData> _renderPixels(TowerComponent tower, {int size = 100}) async {
  final recorder = ui.PictureRecorder();
  tower.render(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!;
}

({int r, int g, int b, int a}) _pixelAt(ByteData data, int x, int y) {
  final index = (y * 100 + x) * 4;
  return (
    r: data.getUint8(index),
    g: data.getUint8(index + 1),
    b: data.getUint8(index + 2),
    a: data.getUint8(index + 3),
  );
}

TowerComponent _deployedChibi(
  Character character,
  Sprite chibi, {
  double radius = 15,
}) {
  return TowerComponent(
    tower: PlacedTower(
      id: 1,
      character: character,
      position: const GridPosition(1, 1),
    ),
    center: Vector2(radius, radius),
    resolveStats: (tower) =>
        GameBalance.towerStats(tower.type, level: tower.level),
    acquireTarget: (_) => null,
    launchProjectile: (_, _) => true,
    chibiSprite: chibi,
    radius: radius,
  );
}

/// The first fully opaque pixel in the vertical band under the socket —
/// where the rank-colored deployment ring's bottom edge is stroked. The
/// translucent platform glow (alpha < 1) and the transparent corners of
/// the chibi are skipped by the alpha check.
({int r, int g, int b, int a}) _ringEdgePixel(ByteData data, double radius) {
  for (var y = (radius * 1.2).round(); y < (radius * 1.9).round(); y++) {
    final pixel = _pixelAt(data, radius.round(), y);
    if (pixel.a > 220) {
      return pixel;
    }
  }
  throw StateError('no ring edge pixel found under the socket');
}

void main() {
  group('TowerComponent board readability (HPA-699)', () {
    test(
      'the drawn sprite keeps its footprint while board art changes',
      () async {
        final spriteSheet = GameSpriteSheet.fromImage(
          await _solidImage(1024, 768),
        );
        const radius = 15.0;
        final tower = TowerComponent(
          tower: const PlacedTower(
            id: 1,
            character: Character.haruto,
            position: GridPosition(1, 1),
          ),
          center: Vector2(radius, radius),
          resolveStats: (tower) =>
              GameBalance.towerStats(tower.type, level: tower.level),
          acquireTarget: (_) => null,
          launchProjectile: (_, _) => true,
          spriteSheet: spriteSheet,
          radius: radius,
        );

        final data = await _renderPixels(tower);

        final x = (radius + radius * 1.9).round();
        final index = (radius.round() * 100 + x) * 4;
        expect(data.getUint8(index + 3), greaterThan(0));
      },
    );
  });

  group('TowerComponent chibi deployment (HPA-922)', () {
    test(
      'renders the full-body chibi standing on the rank ring, not a socket fill',
      () async {
        const radius = 15.0;
        final source = await _solidImage(512, 512, 0xFFCC2200);
        addTearDown(source.dispose);
        final chibi = Sprite(source);
        final tower = _deployedChibi(Character.hikari, chibi, radius: radius);

        final data = await _renderPixels(tower);

        // The sprite is anchored bottom-center on the ring, so its body
        // fills the canvas well above the socket edge.
        final body = _pixelAt(data, radius.round(), 3);
        expect(
          body.a,
          greaterThan(200),
          reason: 'chibi must draw above the ring',
        );
        expect(body.r, greaterThan(150));
        expect(
          body.g,
          lessThan(80),
          reason: 'the chibi art must be drawn, not the socket paint',
        );

        // The ring's bottom edge is stroked in the member's rank color —
        // S rank is the command gold, not the legacy type palette.
        final ring = _ringEdgePixel(data, radius);
        expect(ring.r, greaterThan(200), reason: 'S-rank ring must be gold');
        expect(ring.g, greaterThan(160));
        expect(ring.b, lessThan(140));
      },
    );

    test(
      'rank rings match the roster palette, including same-style members',
      () async {
        const radius = 15.0;
        final transparentChibi = Sprite(await _solidImage(1, 1, 0x00000000));
        for (final character in [
          Character.hikari,
          Character.akane,
          Character.elena,
          Character.rin,
          Character.sayo,
          Character.haruto,
        ]) {
          final tower = _deployedChibi(
            character,
            transparentChibi,
            radius: radius,
          );
          final pixel = _ringEdgePixel(await _renderPixels(tower), radius);
          final expected = character.rank.orionColor(OrionUiTheme.dark);
          final reason = '${character.rank.label}-rank ring must match Camp';
          expect(pixel.r, closeTo(expected.r * 255, 3), reason: reason);
          expect(pixel.g, closeTo(expected.g * 255, 3), reason: reason);
          expect(pixel.b, closeTo(expected.b * 255, 3), reason: reason);
        }
      },
    );

    test(
      'a member without a preloaded chibi keeps the legacy socket rendering',
      () async {
        final spriteSheet = GameSpriteSheet.fromImage(
          await _solidImage(1024, 768),
        );
        const radius = 15.0;
        final tower = TowerComponent(
          tower: const PlacedTower(
            id: 1,
            character: Character.haruto,
            position: GridPosition(1, 1),
          ),
          center: Vector2(radius, radius),
          resolveStats: (tower) =>
              GameBalance.towerStats(tower.type, level: tower.level),
          acquireTarget: (_) => null,
          launchProjectile: (_, _) => true,
          spriteSheet: spriteSheet,
          radius: radius,
        );

        final data = await _renderPixels(tower);
        final x = (radius + radius * 1.9).round();
        final index = (radius.round() * 100 + x) * 4;
        expect(data.getUint8(index + 3), greaterThan(0));
      },
    );

    test('deployed chibi keeps the approved reference proportion on a '
        'scaled-down board (320x568 board transform)', () async {
      // Measured at final head: the 320x568 build board renders at a
      // ~0.43 board scale (viewport squeezed between HUD and command
      // dock), cellSize 40 -> radius 11.2, one screen cell = ~17.2px.
      // The approved reference sheet's "in-game size" strip scales each
      // chibi 56px / 48px / 40px against the board's own 40px cell — i.e.
      // the chibi is 1.0-1.4 cells tall AT THE BOARD'S NATIVE SCALE. A
      // hard 40px SCREEN floor instead forced 2.33 cells at compact
      // scale: adjacent legal placements overlapped, sockets and
      // spawn/Hearth markers were buried, and visible sprites resolved
      // taps to other cells. The board-relative size must stay inside
      // the approved band at every transform, so vertically adjacent
      // members can never cover more than the art's own overhang.
      const boardScale = 0.43;
      const cellSize = 40.0;
      const radius = 11.2;
      final source = await _solidImage(512, 512, 0xFFCC2200);
      addTearDown(source.dispose);
      final chibi = Sprite(source);
      final tower = _deployedChibi(Character.hikari, chibi, radius: radius);

      // Rasterize through the same canvas transform the board applies
      // (translate then scale), socket near the bottom with headroom
      // above for the enlarged sprite.
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)
        ..translate(65, 190)
        ..scale(boardScale);
      tower.render(canvas);
      final picture = recorder.endRecording();
      late final ui.Image image;
      try {
        image = await picture.toImage(130, 200);
        addTearDown(image.dispose);
      } finally {
        picture.dispose();
      }
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

      int chibiTop = -1;
      int chibiBottom = -1;
      for (var y = 0; y < 200; y++) {
        for (var x = 40; x < 95; x++) {
          final index = (y * 130 + x) * 4;
          final a = data!.getUint8(index + 3);
          final r = data.getUint8(index);
          final g = data.getUint8(index + 1);
          if (a > 200 && r > 150 && g < 80) {
            chibiTop = chibiTop < 0 ? y : chibiTop;
            chibiBottom = y;
            break;
          }
        }
      }
      expect(chibiTop, greaterThanOrEqualTo(0), reason: 'chibi not found');
      final screenExtent = chibiBottom - chibiTop + 1;
      final screenCell = cellSize * boardScale;
      expect(
        screenExtent / screenCell,
        lessThanOrEqualTo(1.4),
        reason:
            'compact-board chibi painted ${screenExtent / screenCell} cells '
            'on screen ($screenExtent px at ${(boardScale * 100).toStringAsFixed(0)}% '
            'scale); the approved reference bounds a chibi at 1.4 cells '
            '(56px on the 40px cell), so taller sprites overlap adjacent '
            'legal placements and markers',
      );
      expect(
        screenExtent / screenCell,
        greaterThanOrEqualTo(1.0),
        reason:
            'compact-board chibi painted only ${screenExtent / screenCell} '
            'cells on screen; the member must stay at least a full cell '
            'tall to read as the deployed unit',
      );
    });

    test(
      'chibi keeps its board-relative footprint on an unscaled board',
      () async {
        const radius = 11.2;
        final source = await _solidImage(512, 512, 0xFFCC2200);
        addTearDown(source.dispose);
        final chibi = Sprite(source);
        final tower = _deployedChibi(Character.hikari, chibi, radius: radius);

        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)..translate(65, 190);
        tower.render(canvas);
        final picture = recorder.endRecording();
        late final ui.Image image;
        try {
          image = await picture.toImage(200, 220);
          addTearDown(image.dispose);
        } finally {
          picture.dispose();
        }
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

        int chibiTop = -1;
        int chibiBottom = -1;
        for (var y = 0; y < 220; y++) {
          for (var x = 0; x < 200; x++) {
            final index = (y * 200 + x) * 4;
            final a = data!.getUint8(index + 3);
            final r = data.getUint8(index);
            final g = data.getUint8(index + 1);
            if (a > 200 && r > 150 && g < 80) {
              chibiTop = chibiTop < 0 ? y : chibiTop;
              chibiBottom = y;
              break;
            }
          }
        }
        final screenExtent = chibiBottom - chibiTop + 1;
        // radius * 4.2 = 47.04 at scale 1 — the approved 1.18-cell proportion.
        expect(
          screenExtent,
          closeTo(radius * 4.2, 2),
          reason: 'unscaled board chibi must keep its radius*4.2 footprint',
        );
      },
    );
  });

  group('TowerComponent launch contract (HPA-1172 task 3a)', () {
    EnemyComponent liveEnemy() {
      const stats = EnemyStats(
        health: 10000,
        speed: 0,
        baseDamage: 1,
        goldReward: 0,
      );
      return EnemyComponent(
        enemyId: 1,
        stats: stats,
        logic: EnemyLogic(
          enemyId: 1,
          stats: stats,
          waypoints: const [ui.Offset(0, 0), ui.Offset(1000, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );
    }

    TowerComponent towerWithLauncher(
      EnemyComponent enemy,
      ProjectileLauncher launch,
    ) {
      return TowerComponent(
        tower: const PlacedTower(
          id: 1,
          character: Character.haruto,
          position: GridPosition(1, 1),
        ),
        center: Vector2.zero(),
        resolveStats: (tower) =>
            GameBalance.towerStats(tower.type, level: tower.level),
        acquireTarget: (_) => enemy,
        launchProjectile: launch,
      );
    }

    test('a launcher returning false still pays the full cooldown', () {
      var attempts = 0;
      final tower = towerWithLauncher(liveEnemy(), (_, _) {
        attempts += 1;
        return false;
      });
      final fireInterval = tower.stats.fireInterval;

      // Ready tick: the launch is rejected...
      tower.update(0);
      expect(attempts, 1);

      // ...but the cooldown still resets to the full interval: no second
      // attempt until it elapses, crossing zero on the consuming tick.
      tower.update(fireInterval / 2);
      tower.update(fireInterval / 2);
      expect(attempts, 1);

      tower.update(0); // the next ready tick after the elapse
      expect(attempts, 2);
    });

    test('cooldown timing is unchanged by the bool contract', () {
      var launches = 0;
      final tower = towerWithLauncher(liveEnemy(), (_, _) {
        launches += 1;
        return true;
      });
      final fireInterval = tower.stats.fireInterval;

      // Ready tick launches and resets the cooldown.
      tower.update(0);
      expect(launches, 1);

      // Zero-dt settles on a cooling tower launch and change nothing.
      tower.update(0);
      tower.update(0);
      expect(launches, 1);

      // The tick that consumes the interval crosses zero and returns.
      tower.update(fireInterval);
      expect(launches, 1);

      // The launch happens on the next ready tick.
      tower.update(0);
      expect(launches, 2);
    });
  });
}
