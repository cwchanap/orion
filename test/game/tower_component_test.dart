import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/tower_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/attack_animation.dart';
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

({int r, int g, int b, int a}) _pixelIn(
  ByteData data,
  int width,
  int x,
  int y,
) {
  final index = (y * width + x) * 4;
  return (
    r: data.getUint8(index),
    g: data.getUint8(index + 1),
    b: data.getUint8(index + 2),
    a: data.getUint8(index + 3),
  );
}

/// Renders [tower] through a translate([dx], [dy]) canvas so overhanging
/// art and the muzzle flash (above the feet) land inside the bitmap.
Future<ByteData> _renderTransformed(
  TowerComponent tower, {
  required double dx,
  required double dy,
  required int width,
  required int height,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..translate(dx, dy);
  tower.render(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!;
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
        final sheetImage = await _solidImage(1024, 768);
        addTearDown(sheetImage.dispose);
        final spriteSheet = GameSpriteSheet.fromImage(sheetImage);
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
        final sheetImage = await _solidImage(1024, 768);
        addTearDown(sheetImage.dispose);
        final spriteSheet = GameSpriteSheet.fromImage(sheetImage);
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

  group('TowerComponent attack playback (HPA-1172 task 3b)', () {
    const artLeft = ui.Color(0xFFCC2200);
    const artRight = ui.Color(0xFF00AA33);
    const artLowerLeft = ui.Color(0xFF2244CC);
    const artLowerRight = ui.Color(0xFFDDCC22);

    /// 512x512 chibi with a red left half and a green right half —
    /// asymmetric about the vertical center so mirroring is observable.
    Future<ui.Image> halfSplitImage() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..drawRect(
          ui.Rect.fromLTWH(0, 0, 256, 512),
          ui.Paint()..color = artLeft,
        )
        ..drawRect(
          ui.Rect.fromLTWH(256, 0, 256, 512),
          ui.Paint()..color = artRight,
        );
      final picture = recorder.endRecording();
      final image = await picture.toImage(512, 512);
      picture.dispose();
      return image;
    }

    /// 512x512 source for the 4x4 attack grid: every 128px frame cell is
    /// itself asymmetric (64px vertical stripes, left [artLeft], right
    /// [artRight]); grid rows 2-3 switch to the blue/yellow pair so frame
    /// advance changes the rendered colors.
    Future<ui.Image> frameGridImage() async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      for (var block = 0; block < 8; block += 1) {
        canvas.drawRect(
          ui.Rect.fromLTWH(block * 64.0, 0, 64, 256),
          ui.Paint()..color = block.isEven ? artLeft : artRight,
        );
        canvas.drawRect(
          ui.Rect.fromLTWH(block * 64.0, 256, 64, 256),
          ui.Paint()..color = block.isEven ? artLowerLeft : artLowerRight,
        );
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(512, 512);
      picture.dispose();
      return image;
    }

    List<Sprite> sliceGrid(ui.Image image) => [
      for (var row = 0; row < 4; row += 1)
        for (var col = 0; col < 4; col += 1)
          Sprite(
            image,
            srcPosition: Vector2(col * 128.0, row * 128.0),
            srcSize: Vector2(128, 128),
          ),
    ];

    TowerStats controlledStats(
      Character character, {
      double fireInterval = 1.4,
    }) => TowerStats(
      type: character.style,
      level: 1,
      cost: 0,
      upgradeCost: 0,
      specializationCost: 0,
      range: 150,
      damage: 1,
      fireInterval: fireInterval,
      projectileSpeed: 100,
      splashRadius: 0,
      slowMultiplier: 1,
      slowDuration: 0,
    );

    EnemyComponent enemyAt(double x, double y) {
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
          waypoints: [ui.Offset(x, y), ui.Offset(x + 1, y)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );
    }

    /// Mio is the fixture member: natively LEFT-facing, so an enemy on the
    /// right turns her and makes the mirror observable.
    TowerComponent playbackTower({
      Character character = Character.mio,
      EnemyComponent? target,
      bool capacity = true,
      required ProjectileLauncher launch,
      Sprite? chibi,
      List<Sprite>? frames,
      double fireInterval = 1.4,
      TargetAcquirer? acquire,
    }) {
      return TowerComponent(
        tower: PlacedTower(
          id: 1,
          character: character,
          position: const GridPosition(1, 1),
        ),
        center: Vector2.zero(),
        resolveStats: (tower) =>
            controlledStats(tower.character, fireInterval: fireInterval),
        acquireTarget: acquire ?? (_) => target,
        launchProjectile: launch,
        chibiSprite: chibi,
        attackFrames: frames,
        hasLaunchCapacity: (_) => capacity,
        radius: 15,
      );
    }

    test('initial facing is the character native facing', () {
      final tower = playbackTower(launch: (_, _) => true);
      expect(tower.facing, Character.mio.facing);
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);
    });

    test('first shot jumps straight from rest to F7 on the launch tick', () {
      final tower = playbackTower(
        target: enemyAt(50, 0),
        launch: (_, _) => true,
      );
      tower.update(0);
      expect(tower.currentAttackFrame, attackLaunchFrameIndex);
      expect(tower.attackFlashStrength, 1.0);
      expect(tower.facing, AttackFacing.right);
    });

    test(
      'frames advance with dt, render, and settle back to the chibi',
      () async {
        final chibiSource = await halfSplitImage();
        addTearDown(chibiSource.dispose);
        final gridSource = await frameGridImage();
        addTearDown(gridSource.dispose);
        final frames = sliceGrid(gridSource);
        // Haruto is natively RIGHT; the enemy on the right keeps him
        // unmirrored so the frame pixels read directly.
        final tower = playbackTower(
          character: Character.haruto,
          target: enemyAt(50, 0),
          launch: (_, _) => true,
          chibi: Sprite(chibiSource),
          frames: frames,
        );

        tower.update(0); // launch: F7, grid row 1 (red/green pair)
        expect(tower.currentAttackFrame, attackLaunchFrameIndex);
        var data = await _renderPixels(tower);
        expect(_pixelAt(data, 5, 8).r, greaterThan(150)); // red half
        expect(_pixelAt(data, 30, 8).g, greaterThan(100)); // green half

        // Recovery stride 1: elapsed 0.14 -> recovery slot 4 -> frame F11
        // (grid row 2: blue/yellow pair) — the attack frame really renders.
        tower.update(0.14);
        expect(tower.currentAttackFrame, 10);
        data = await _renderPixels(tower);
        expect(_pixelAt(data, 5, 8).b, greaterThan(150)); // blue half

        // Recovery P = 0.35 s: 0.35 s of further dt lands back at rest.
        tower.update(0.21);
        expect(tower.currentAttackFrame, isNull);
        expect(tower.attackFlashStrength, 0);
        data = await _renderPixels(tower);
        expect(_pixelAt(data, 5, 8).r, greaterThan(150)); // chibi again
      },
    );

    test(
      'a rejected launch shows no strike frame or flash and keeps facing',
      () {
        final tower = playbackTower(
          target: enemyAt(50, 0),
          launch: (_, _) => false,
        );
        tower.update(0);
        expect(tower.currentAttackFrame, isNull);
        expect(tower.attackFlashStrength, 0);
        expect(tower.facing, Character.mio.facing); // no snap to the candidate
      },
    );

    test(
      'a capped bay does not scan for a target during the wind-up window',
      () {
        var targetScans = 0;
        final tower = playbackTower(
          character: Character.tetsuo,
          capacity: false,
          launch: (_, _) => false,
          fireInterval: 2.5,
          acquire: (_) {
            targetScans += 1;
            return enemyAt(-50, 0);
          },
        );

        tower.update(0); // ready tick: the launch attempt still needs a target
        expect(targetScans, 1);

        tower.update(1.2); // remaining 1.3 > W: outside the wind-up window
        tower.update(1.1); // remaining 0.2 inside W, but capacity is zero
        expect(targetScans, 1);
      },
    );

    test('a capped drone bay never turns toward an opposite-side target', () {
      var attempts = 0;
      // Tetsuo is natively RIGHT; the enemy sits LEFT and the capacity
      // predicate (the capped bay) is false, so no eligible wind-up ever
      // starts and the member never turns.
      final tower = playbackTower(
        character: Character.tetsuo,
        target: enemyAt(-50, 0),
        capacity: false,
        launch: (_, _) {
          attempts += 1;
          return false;
        },
        fireInterval: 2.5,
      );
      tower.update(0); // first ready tick: rejected
      expect(attempts, 1);
      expect(tower.facing, Character.tetsuo.facing);

      tower.update(1.1); // remaining 1.4 > W: nothing to sample
      expect(tower.facing, Character.tetsuo.facing);
      tower.update(1.2); // remaining 0.2 is inside the window: ineligible
      expect(tower.facing, Character.tetsuo.facing);
      expect(tower.currentAttackFrame, isNull);
      tower.update(1.0); // the crossing tick
      expect(tower.currentAttackFrame, isNull);
      expect(tower.facing, Character.tetsuo.facing);

      tower.update(0); // next ready tick: rejected again
      expect(attempts, 2);
      expect(tower.facing, Character.tetsuo.facing);
    });

    test(
      'crossing tick holds the last wind-up frame; launch lands next tick',
      () {
        var launches = 0;
        final tower = playbackTower(
          target: enemyAt(50, 0),
          launch: (_, _) {
            launches += 1;
            return true;
          },
        );
        tower.update(0); // launch: F7, recovery begins
        expect(launches, 1);

        // remaining 0.10 sits inside W = 0.21: wind-up frame F4 (stride 1).
        tower.update(1.30);
        expect(tower.currentAttackFrame, 3);
        expect(launches, 1);

        // The crossing tick: remaining clamps to 0 and holds the LAST
        // wind-up frame F6 — no launch, no still-chibi blink.
        tower.update(0.15);
        expect(tower.currentAttackFrame, 5);
        expect(launches, 1);

        // The launch happens on the next ready tick.
        tower.update(0);
        expect(launches, 2);
        expect(tower.currentAttackFrame, attackLaunchFrameIndex);
      },
    );

    test('strike-only timelines never turn on the crossing tick before a '
        'rejected launch', () {
      var attempts = 0;
      final tower = playbackTower(
        target: enemyAt(50, 0), // opposite side of Mio's native left
        launch: (_, _) {
          attempts += 1;
          return false;
        },
        fireInterval: 0.05, // < 0.105: strike-only, W == 0
      );
      tower.update(0); // rejected launch: native facing, no animation
      expect(attempts, 1);
      expect(tower.facing, AttackFacing.left);
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);

      // The crossing tick clamps the remaining cooldown to 0; a strike-only
      // timeline is NEVER an eligible wind-up, so the live opposite-side
      // target must not turn the member here.
      tower.update(0.05);
      expect(tower.facing, AttackFacing.left);
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);

      // The next ready tick launches (rejected again) and still cannot turn.
      tower.update(0);
      expect(attempts, 2);
      expect(tower.facing, AttackFacing.left);
      expect(tower.currentAttackFrame, isNull);
    });

    test('an interval turned invalid mid-anticipation clears the stale '
        'wind-up when the launch succeeds', () {
      var launches = 0;
      final tower = playbackTower(
        target: enemyAt(50, 0),
        launch: (_, _) {
          launches += 1;
          return true;
        },
      );
      tower.update(0); // first shot
      expect(launches, 1);
      tower.update(1.30); // wind-up F4 toward the right-side enemy
      expect(tower.currentAttackFrame, 3);
      tower.update(0.10); // crossing tick holds F6 (interval still valid)
      expect(tower.currentAttackFrame, 5);

      // The interval turns invalid before the ready tick (stats re-resolve
      // with upgrades/modules): the successful launch must produce NO
      // animation, not the stale wind-up pose.
      tower.stats = controlledStats(Character.mio, fireInterval: 0);
      tower.update(0);
      expect(launches, 2);
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);

      // And it stays at rest — a null timeline never animates.
      tower.update(0.01);
      expect(launches, 3);
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);
    });

    test('strike-only timelines rest through the window', () {
      var launches = 0;
      final tower = playbackTower(
        target: enemyAt(50, 0),
        launch: (_, _) {
          launches += 1;
          return true;
        },
        fireInterval: 0.05, // < 0.105: F7 only
      );
      tower.update(0);
      expect(launches, 1);
      expect(tower.currentAttackFrame, attackLaunchFrameIndex);
      expect(tower.attackFlashStrength, greaterThan(0));

      // Recovery is capped by the interval; the crossing tick then rests
      // (no wind-up frames exist) until the next launch.
      tower.update(0.05);
      expect(launches, 1);
      expect(tower.currentAttackFrame, isNull);
    });

    test('a large dt advances safely to rest and allows the next shot', () {
      var launches = 0;
      final tower = playbackTower(
        target: enemyAt(50, 0),
        launch: (_, _) {
          launches += 1;
          return true;
        },
      );
      tower.update(0);
      // dt 10 s runs the recovery to rest AND crosses the cooldown into
      // the wind-up window in one step; with the target still eligible the
      // crossing tick holds the last wind-up frame (ruling 2 — no blink).
      tower.update(10);
      expect(tower.currentAttackFrame, 5);
      expect(tower.attackFlashStrength, 0);
      expect(tower.facing, AttackFacing.right);
      tower.update(0);
      expect(launches, 2);
      expect(tower.currentAttackFrame, attackLaunchFrameIndex);
    });

    test('lost target mid-wind-up cancels to rest on the same tick', () {
      EnemyComponent? target = enemyAt(50, 0);
      var launches = 0;
      final tower = TowerComponent(
        tower: PlacedTower(
          id: 1,
          character: Character.mio,
          position: const GridPosition(1, 1),
        ),
        center: Vector2.zero(),
        resolveStats: (tower) => controlledStats(tower.character),
        acquireTarget: (_) => target,
        launchProjectile: (_, _) {
          launches += 1;
          return true;
        },
        radius: 15,
      );
      tower.update(0); // first shot commits facing toward the right-side enemy
      expect(launches, 1);
      expect(tower.facing, AttackFacing.right);

      // The anticipation pose is actually live before eligibility is lost.
      tower.update(1.30); // remaining 0.10 inside the window: eligible
      expect(tower.currentAttackFrame, 3);

      target = null; // the acquireTarget closure reads this same variable
      tower.update(0.01); // next tick: ineligible → rest on the same tick
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);
      expect(tower.facing, AttackFacing.right); // wind-up commit retained
      // ~0.09 s of cooldown left: not a ready tick — no launch, rest holds.
      tower.update(0);
      expect(launches, 1);
      expect(tower.currentAttackFrame, isNull);
    });

    test('a previously eligible wind-up turn survives a rejected launch', () {
      var attempts = 0;
      final enemy = enemyAt(50, 0);
      final tower = playbackTower(
        target: enemy,
        launch: (_, _) {
          attempts += 1;
          return false;
        },
      );
      tower.update(0); // rejected: facing stays native left
      expect(attempts, 1);
      expect(tower.facing, AttackFacing.left);

      tower.update(1.30); // eligible wind-up toward the right-side enemy
      expect(tower.facing, AttackFacing.right);
      expect(tower.currentAttackFrame, 3);

      tower.update(0.10); // crossing tick holds F6, still eligible
      expect(tower.currentAttackFrame, 5);

      // The target crosses sides before the ready tick: the candidate is
      // now LEFT, but a rejected launch must not turn the member.
      enemy.position = Vector2(-50, 0);
      tower.update(0);
      expect(attempts, 2);
      expect(tower.facing, AttackFacing.right); // wind-up turn retained
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);
    });

    test('lost capacity mid-wind-up cancels to rest on the same tick', () {
      var capacity = true;
      final tower = TowerComponent(
        tower: PlacedTower(
          id: 1,
          character: Character.tetsuo,
          position: const GridPosition(1, 1),
        ),
        center: Vector2.zero(),
        resolveStats: (tower) =>
            controlledStats(tower.character, fireInterval: 2.5),
        acquireTarget: (_) => enemyAt(-50, 0),
        launchProjectile: (_, _) => capacity,
        chibiSprite: null,
        attackFrames: null,
        hasLaunchCapacity: (_) => capacity,
        radius: 15,
      );
      tower.update(0); // batch 1 commits facing toward the left-side enemy
      expect(tower.facing, AttackFacing.left);

      tower.update(1.20); // remaining 1.3 > W: nothing yet
      expect(tower.currentAttackFrame, isNull);

      // The anticipation pose is actually live before eligibility is lost.
      tower.update(1.19); // remaining 0.11 inside the window: eligible
      expect(tower.currentAttackFrame, 2);

      capacity = false;
      tower.update(0.01); // next tick: ineligible → rest on the same tick
      expect(tower.currentAttackFrame, isNull);
      expect(tower.attackFlashStrength, 0);
      expect(tower.facing, AttackFacing.left); // wind-up commit retained
    });

    test('successful opposite-side launch commits facing, flashes that side, '
        'and mirrors the rest chibi', () async {
      final chibiSource = await halfSplitImage();
      addTearDown(chibiSource.dispose);
      final gridSource = await frameGridImage();
      addTearDown(gridSource.dispose);
      final enemy = enemyAt(50, 0);
      final tower = playbackTower(
        target: enemy,
        launch: (_, _) => true,
        chibi: Sprite(chibiSource),
        frames: sliceGrid(gridSource),
      );
      final boundsBefore = tower.artHitBounds;

      // At rest in the native left facing: source left half (red) renders
      // on the screen left of the feet.
      var data = await _renderPixels(tower);
      expect(_pixelAt(data, 5, 8), const (r: 204, g: 34, b: 0, a: 255));
      expect(_pixelAt(data, 30, 8), const (r: 0, g: 170, b: 51, a: 255));

      tower.update(0); // successful launch: commits facing RIGHT
      expect(tower.facing, AttackFacing.right);
      expect(tower.currentAttackFrame, attackLaunchFrameIndex);
      expect(tower.attackFlashStrength, 1.0);

      // Mid-animation, with F7 actually displayed: the hit box is already
      // the rest box (compared again at rest after the recovery below).
      expect(tower.artHitBounds, boundsBefore);

      // Flash sits at the weapon-side anchor of the COMMITTED facing —
      // right of the feet at muzzle height — never inside the mirrored
      // art transform (which would flip it to the left side). Feet land
      // at (55, 75) under the (40, 60) translate; the anchor is the
      // helper's measured point for Mio (the drawn member) at the
      // committed RIGHT facing, so the flash sample sits at
      // (55 + anchor.dx, 75 + anchor.dy); the opposite-side sample sits at
      // (55 - anchor.dx, 75 + anchor.dy).
      data = await _renderTransformed(
        tower,
        dx: 40,
        dy: 60,
        width: 140,
        height: 140,
      );
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      final flashSide = _pixelIn(
        data,
        140,
        (55 + anchor.dx).floor(),
        (75 + anchor.dy).floor(),
      );
      // At least 97 % flash over the red art, now and after Task 2's glow.
      expect(flashSide.r, greaterThanOrEqualTo(250));
      expect(flashSide.g, greaterThanOrEqualTo(176));
      expect(flashSide.b, greaterThanOrEqualTo(70));
      // No flash on the opposite side: there the mirrored F7 art is the
      // source right half (green).
      expect(
        _pixelIn(data, 140, (55 - anchor.dx).floor(), (75 + anchor.dy).floor()),
        const (r: 0, g: 170, b: 51, a: 255),
      );

      // After the recovery the member rests, mirrored: the chibi's source
      // right half (green) now renders left of the feet.
      for (var i = 0; i < 11; i += 1) {
        tower.update(0.035);
      }
      expect(tower.currentAttackFrame, isNull);
      expect(enemy.isAlive, isTrue);
      data = await _renderPixels(tower);
      expect(_pixelAt(data, 5, 8), const (r: 0, g: 170, b: 51, a: 255));
      expect(_pixelAt(data, 30, 8), const (r: 204, g: 34, b: 0, a: 255));
      expect(tower.artHitBounds, boundsBefore);
    });

    test('the flash is a soft glow: solid core, faded at 60 % of its radius, '
        'gone past its edge', () async {
      final chibiSource = await halfSplitImage();
      addTearDown(chibiSource.dispose);
      final gridSource = await frameGridImage();
      addTearDown(gridSource.dispose);
      final tower = playbackTower(
        target: enemyAt(50, 0),
        launch: (_, _) => true,
        chibi: Sprite(chibiSource),
        frames: sliceGrid(gridSource),
      );
      // F7, strength 1.0, committed facing RIGHT (Mio mirrored)
      tower.update(0);

      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      // Feet at (55, 75) under the (40, 60) translate. Samples run LEFT
      // along the flash centre's own row, where the mirrored F7 art is
      // opaque red (204, 34, 0): each sample reads as a blend of the rocket
      // flash (255, 184, 77) over that red.
      const radius = 0.15 * 63; // _flashRadiusFactor * drawSize
      var data = await _renderTransformed(
        tower,
        dx: 40,
        dy: 60,
        width: 140,
        height: 140,
      );
      final anchorRow = (75 + anchor.dy).round();
      ({int r, int g, int b, int a}) at(double t) =>
          _pixelIn(data, 140, (55 + anchor.dx - t * radius).floor(), anchorRow);

      final full = at(0);
      expect(full.r, inInclusiveRange(250, 255));
      expect(full.g, inInclusiveRange(176, 184));
      expect(at(0.6).r, inInclusiveRange(235, 243));
      expect(at(0.6).g, inInclusiveRange(133, 141));
      // The near-edge sample is anchor-fraction dependent because pixel
      // centers are discrete; it must be nearly back to the red art, not a
      // fixed intensity independent of the member's measured launch point.
      expect(at(0.95).r, inInclusiveRange(204, 214));
      expect(at(0.95).g, inInclusiveRange(34, 60));
      expect(at(1.1), const (r: 204, g: 34, b: 0, a: 255));

      // Part-way through F7's window the whole glow scales with the
      // remaining strength, still over the same red art.
      tower.update(0.02);
      final strength = tower.attackFlashStrength;
      expect(strength, inExclusiveRange(0, 1));
      data = await _renderTransformed(
        tower,
        dx: 40,
        dy: 60,
        width: 140,
        height: 140,
      );
      // Blend is linear in alpha: the partial-strength centre sits between
      // the red art and the full-strength centre in proportion to the
      // strength. Sampled with the same closure so both measurements read
      // the identical pixel.
      final centre = at(0);
      expect(centre.r, closeTo(204 + strength * (full.r - 204), 2));
      expect(centre.g, closeTo(34 + strength * (full.g - 34), 2));

      // The fastest attackers (strike-only timeline) get the glow too.
      final haruto = playbackTower(
        character: Character.haruto,
        target: enemyAt(50, 0),
        launch: (_, _) => true,
        chibi: Sprite(chibiSource),
        frames: sliceGrid(gridSource),
        fireInterval: 0.1,
      );
      haruto.update(0);
      expect(haruto.attackFlashStrength, 1.0);
      final harutoAnchor = attackWeaponAnchor(
        character: Character.haruto,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      data = await _renderTransformed(
        haruto,
        dx: 40,
        dy: 60,
        width: 140,
        height: 140,
      );
      final harutoCentre = _pixelIn(
        data,
        140,
        (55 + harutoAnchor.dx).floor(),
        (75 + harutoAnchor.dy).floor(),
      );
      // Mostly the laser shot colour (183, 247, 212) over the green art half.
      expect(harutoCentre.r, inInclusiveRange(168, 183));
      expect(harutoCentre.b, inInclusiveRange(199, 212));
    });

    test('equal x retains the committed facing through a shot', () async {
      final source = await halfSplitImage();
      addTearDown(source.dispose);
      final tower = playbackTower(
        target: enemyAt(0, 60), // same x as the tower: tie
        launch: (_, _) => true,
        chibi: Sprite(source),
      );
      tower.update(0);
      expect(tower.facing, AttackFacing.left);
      expect(tower.currentAttackFrame, attackLaunchFrameIndex);
      tower.update(1); // large step: settle to rest
      expect(tower.currentAttackFrame, isNull);
      final data = await _renderPixels(tower);
      expect(_pixelAt(data, 5, 8), const (r: 204, g: 34, b: 0, a: 255));
    });

    test('mirrored attack frames mirror only the art; feet, ring and hit '
        'bounds are invariant', () async {
      final source = await frameGridImage();
      addTearDown(source.dispose);
      final frames = sliceGrid(source);

      // Haruto (natively RIGHT): the enemy on the LEFT turns him at the
      // launch, the enemy on the RIGHT keeps him unmirrored.
      final turned = playbackTower(
        character: Character.haruto,
        target: enemyAt(-50, 0),
        launch: (_, _) => true,
        chibi: Sprite(source),
        frames: frames,
      );
      final straight = playbackTower(
        character: Character.haruto,
        target: enemyAt(50, 0),
        launch: (_, _) => true,
        chibi: Sprite(source),
        frames: frames,
      );
      turned.update(0);
      straight.update(0);
      expect(turned.facing, AttackFacing.left);
      expect(straight.facing, AttackFacing.right);
      expect(turned.currentAttackFrame, attackLaunchFrameIndex);

      final turnedData = await _renderPixels(turned);
      final straightData = await _renderPixels(straight);

      // F7 renders mirrored: the source right half (green) lands left of
      // the feet, the source left half (red) right of them.
      expect(_pixelAt(turnedData, 5, 8), const (r: 0, g: 170, b: 51, a: 255));
      expect(_pixelAt(turnedData, 30, 8), const (r: 204, g: 34, b: 0, a: 255));
      expect(_pixelAt(straightData, 5, 8), const (r: 204, g: 34, b: 0, a: 255));
      expect(_pixelAt(straightData, 30, 8), const (
        r: 0,
        g: 170,
        b: 51,
        a: 255,
      ));

      // The feet-line footprint is identical mirrored or not.
      List<int> footprint(ByteData data) => [
        for (var x = 0; x < 50; x += 1)
          if (_pixelAt(data, x, 14).a > 0) x,
      ];
      expect(footprint(turnedData), footprint(straightData));

      // The rank ring is never mirrored.
      expect(_ringEdgePixel(turnedData, 15), _ringEdgePixel(straightData, 15));

      // Hit bounds are geometry, not facing.
      expect(turned.artHitBounds, straight.artHitBounds);
    });

    test(
      'static chibi fallback honours facing without attack frames',
      () async {
        final source = await halfSplitImage();
        addTearDown(source.dispose);
        final tower = playbackTower(
          target: enemyAt(50, 0),
          launch: (_, _) => true,
          chibi: Sprite(source),
          frames: null,
        );
        tower.update(0);
        expect(tower.facing, AttackFacing.right);
        final data = await _renderPixels(tower);
        expect(_pixelAt(data, 5, 8), const (r: 0, g: 170, b: 51, a: 255));
        expect(_pixelAt(data, 30, 8), const (r: 204, g: 34, b: 0, a: 255));
      },
    );

    test('legacy socket rendering is untouched by playback state', () async {
      final sheetImage = await _solidImage(1024, 768);
      addTearDown(sheetImage.dispose);
      final sheet = GameSpriteSheet.fromImage(sheetImage);
      final tower = TowerComponent(
        tower: const PlacedTower(
          id: 1,
          character: Character.haruto,
          position: GridPosition(1, 1),
        ),
        center: Vector2.zero(),
        resolveStats: (tower) => controlledStats(tower.character),
        acquireTarget: (_) => enemyAt(50, 0),
        launchProjectile: (_, _) => true,
        spriteSheet: sheet,
        radius: 15,
      );
      tower.update(0); // launch succeeds: playback state exists
      expect(tower.currentAttackFrame, attackLaunchFrameIndex);
      final data = await _renderPixels(tower);
      final x = (15 + 15 * 1.9).round();
      final index = (15 * 100 + x) * 4;
      expect(data.getUint8(index + 3), greaterThan(0));
    });
  });
}
