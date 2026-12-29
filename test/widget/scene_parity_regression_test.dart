import '../support/orion_finders.dart';
import '../support/command_deck_fixtures.dart';
import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';
import '../widget_test.dart' as fixtures;
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';
import 'package:flame/flame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/ui/camp_view.dart';
import 'package:orion/game/ui/codex_view.dart';
import 'package:orion/game/ui/mission_chrome.dart';
import 'package:orion/game/ui/mission_command_dock.dart';
import 'package:orion/game/ui/next_wave_scanner.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/tower_inspector.dart';
import 'package:orion/game/ui/world_map_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/enemy_sprite_files.dart';

Future<OrionDefenseGame> _startRadialMission(
  WidgetTester tester,
  GlobalKey boundary,
  double scale, {
  Size viewport = const Size(360, 640),
  TargetPlatform platform = TargetPlatform.android,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadRealFonts();
  await tester.runAsync(() async {
    for (final name in [
      'reactor_rim_ui/boards/nebula.png',
      'orion_path_tiles.png',
      'orion_sprite_sheet.png',
      'orion_tower_variety_sheet.png',
      'orion_boss_sheet.png',
      ...enemySpriteFiles,
      // onLoad also preloads the active squad's chibis and attack grids —
      // the default page mounts the starter squad.
      'characters/haruto/chibi.png',
      'characters/mio/chibi.png',
      'characters/haruto/attack.png',
      'characters/mio/attack.png',
    ]) {
      await Flame.images.load(name);
    }
  });
  OrionArtDescriptor.resetSpriteCache();
  OrionDefenseGame? game;
  final host =
      fixtures.testGamePage(onGameCreated: (g) => game = g) as MaterialApp;
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: host.theme!.copyWith(platform: platform),
        home: host.home,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await fixtures.startStageFromBriefing(tester);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  expect(game!.isMounted, isTrue);
  game!.handleBoardTap(game!.boardCellCenter(const GridPosition(4, 5)));
  game!.placeTower(Character.haruto);
  game!.handleBoardTap(game!.boardCellCenter(const GridPosition(4, 5)));
  await tester.pump();
  await tester.pump();
  return game!;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final scale in [1.0, 1.5, 2.0, 3.0]) {
    testWidgets('radial upgrade at text scale $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadRealFonts();
      final boundary = GlobalKey();
      final tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: const GridPosition(4, 5),
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: orionThemeData,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: TowerRadialActions(
                  snapshot: commandDeckSnapshot(
                    selectedTower: tower,
                    selectedTowerStats: GameBalance.towerStats(
                      TowerType.laser,
                      level: 1,
                    ),
                  ),
                  onUpgrade: () {},
                  onInspect: () {},
                  onSell: () {},
                  onTargetingChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      final error = tester.takeException();
      await tester.runAsync(
        () => captureReactorRimFixture(boundary, 'radial-text-$scale.png'),
      );
      expect(
        error,
        isNull,
        reason: 'Upgrade cost must fit at the requested text scale.',
      );
    });
  }
  testWidgets('retry clears the old inspector identity', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadRealFonts();
    await tester.runAsync(() async {
      for (final name in [
        'reactor_rim_ui/boards/nebula.png',
        'orion_path_tiles.png',
        'orion_sprite_sheet.png',
        'orion_tower_variety_sheet.png',
        'orion_boss_sheet.png',
        ...enemySpriteFiles,
        // onLoad also preloads the active squad's chibis and attack grids —
        // the default page mounts the starter squad.
        'characters/haruto/chibi.png',
        'characters/mio/chibi.png',
        'characters/haruto/attack.png',
        'characters/mio/attack.png',
      ]) {
        await Flame.images.load(name);
      }
    });
    OrionArtDescriptor.resetSpriteCache();
    OrionDefenseGame? game;
    await tester.pumpWidget(
      fixtures.testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await fixtures.startStageFromBriefing(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(game!.isMounted, isTrue);
    void placeAndSelect() {
      game!.handleBoardTap(game!.boardCellCenter(const GridPosition(4, 5)));
      game!.placeTower(Character.haruto);
      game!.handleBoardTap(game!.boardCellCenter(const GridPosition(4, 5)));
    }

    placeAndSelect();
    await tester.pump();
    await tester.pump();
    await tester.tap(findOrionTooltip('Inspect member'));
    await tester.pump();
    expect(find.byType(TowerInspector), findsOneWidget);
    game!.stateNotifier.value = commandDeckSnapshot(
      phase: GamePhase.lost,
      baseHealth: 0,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(findOrionTooltip('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(game!.snapshot.phase, GamePhase.build);
    placeAndSelect();
    await tester.pump();
    await tester.pump();
    final openInspectors = find.byType(TowerInspector).evaluate().length;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    Flame.images.clearCache();
    expect(
      openInspectors,
      0,
      reason:
          'Selecting a new-attempt tower must show its radial, not reopen the old inspector.',
    );
  });

  for (final scene in ['scanner', 'map', 'codex', 'camp']) {
    for (final scale in [1.0, 3.0]) {
      testWidgets('$scene at 360x640 and text $scale', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await loadRealFonts();
        OrionArtDescriptor.resetSpriteCache();
        await tester.runAsync(() async {
          for (final path in [
            'orion_sprite_sheet.png',
            'orion_tower_variety_sheet.png',
            'orion_boss_sheet.png',
            ...enemySpriteFiles,
          ]) {
            await Flame.images.load(path);
          }
          if (scene == 'map') {
            // The backdrop still resolves through Flame's sprite cache;
            // stage art decodes through Image.asset's ResizeImage branch
            // below, so no per-stage Flame loads are needed here.
            await Flame.images.load('reactor_rim_ui/backdrops/world-map.png');
          }
        });
        final errors = <FlutterErrorDetails>[];
        final previous = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = previous);
        final boundary = GlobalKey();
        final Widget content;
        switch (scene) {
          case 'scanner':
            content = WaveScannerScene(
              preview: commandDeckPreview(),
              squad: const [Character.haruto, Character.mio],
              modifierTitles: const ['Standard Conditions'],
              onClose: () {},
              onStartWave: () {},
            );
          case 'map':
            content = WorldMapView(
              stages: OrionCampaign.stages,
              progress: CampaignProgress(),
              isBusy: false,
              onDeploy: (_) {},
            );
          case 'codex':
            content = CodexView(progress: CampaignProgress(), onBack: () {});
          case 'camp':
            content = CampView(
              ownedLevels: const {Character.haruto: 1, Character.mio: 1},
              squad: const [Character.haruto, Character.mio],
              scrip: 0,
              onBack: () {},
            );
          default:
            throw StateError('Unknown review scene: $scene');
        }
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: orionThemeData,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(body: content),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await warmSceneImages(tester.element(find.byType(Scaffold)), [
            if (scene == 'scanner')
              'reactor_rim_ui/backdrops/command-center.png',
            if (scene == 'codex') 'reactor_rim_ui/backdrops/map-room.png',
            if (scene == 'camp')
              'reactor_rim_ui/backdrops/tech-tree-rnd-bay.png',
          ]);
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        if (scene == 'map') {
          // Stage art decodes through Image.asset's ResizeImage branch at
          // the same cacheWidth the view computes — 80 logical px times the
          // device pixel ratio — so warm those exact cache entries or the
          // capture paints placeholders.
          await tester.runAsync(() async {
            final cacheWidth = (80 * tester.view.devicePixelRatio).round();
            for (final stage in OrionCampaign.stages) {
              await precacheImage(
                ResizeImage.resizeIfNeeded(
                  cacheWidth,
                  null,
                  AssetImage(
                    'assets/images/reactor_rim_ui/stages/${stage.id}.png',
                  ),
                ),
                tester.element(find.byType(WorldMapView)),
              );
            }
          });
          await tester.pump();
        }
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => captureReactorRimFixture(boundary, '$scene-text-$scale.png'),
        );
        bool? obscuresAlpha;
        if (scene == 'map') {
          final panel = find.byKey(const ValueKey('map-selected-panel'));
          final footer = tester.getRect(panel);
          final alpha = tester.getRect(
            find.byKey(const ValueKey('sector-stage-outpost-alpha')),
          );
          obscuresAlpha = footer.overlaps(alpha);
        }
        FlutterError.onError = previous;
        expect(
          errors.map((e) => e.exceptionAsString()).toList(),
          isEmpty,
          reason: 'Scene must render without layout errors.',
        );
        if (obscuresAlpha != null) {
          expect(
            obscuresAlpha,
            isFalse,
            reason:
                'The destination panel must not cover the first playable map node.',
          );
        }
      });
    }
  }

  testWidgets('expanded scanner blocks the real underlying Auto control', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var autoToggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: Scaffold(
          body: MissionChrome(
            snapshot: commandDeckSnapshot(
              nextWavePreview: commandDeckPreview(),
            ),
            onBoardTapIntercept: (_) => false,
            onWorldMap: () {},
            onStartWave: () {},
            onTogglePause: () {},
            onSpeedSelected: (_) {},
            onToggleAutoStart: () => autoToggles++,
            onPlaceTower: (_) {},
            onUpgrade: () {},
            onTargetingChanged: (_) {},
            onSell: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final autoFocus = Focus.of(tester.element(find.text('Auto')));
    autoFocus.requestFocus();
    await tester.pump();
    expect(autoFocus.hasFocus, isTrue);
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    expect(find.byType(WaveScannerScene), findsOneWidget);
    expect(autoFocus.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(
      autoToggles,
      0,
      reason:
          'The full-screen scanner must prevent activation of the obscured Auto control.',
    );
    await tester.pumpAndSettle();
    expect(find.byType(WaveScannerScene), findsNothing);
    expect(autoFocus.hasFocus, isTrue);
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        autoFocus.hasFocus,
        isFalse,
        reason: 'Traversal must stay in the scanner.',
      );
    }
    await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
    await tester.pumpAndSettle();
    expect(autoFocus.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(autoToggles, 1, reason: 'Closing restores keyboard use of Auto.');
  });

  testWidgets('radial cycles all targeting modes only during build', (
    tester,
  ) async {
    await loadRealFonts();
    for (final phase in [GamePhase.build, GamePhase.wave]) {
      for (final mode in TowerTargetingMode.values) {
        final calls = <TowerTargetingMode>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: orionThemeData,
            home: Scaffold(
              body: Center(
                child: TowerRadialActions(
                  snapshot: commandDeckSnapshot(
                    phase: phase,
                    selectedTower: PlacedTower(
                      id: 1,
                      character: Character.haruto,
                      position: const GridPosition(4, 5),
                      targetingMode: mode,
                    ),
                    selectedTowerStats: GameBalance.towerStats(
                      TowerType.laser,
                      level: 1,
                    ),
                  ),
                  onUpgrade: () {},
                  onInspect: () {},
                  onSell: () {},
                  onTargetingChanged: calls.add,
                ),
              ),
            ),
          ),
        );
        expect(
          find.text(mode.label(englishL10n).toUpperCase()),
          findsOneWidget,
        );
        await tester.tap(
          findOrionTooltip(
            'Targeting: ${mode.label(englishL10n)}. Change targeting',
          ),
        );
        expect(
          calls,
          phase == GamePhase.build
              ? [
                  TowerTargetingMode.values[(mode.index + 1) %
                      TowerTargetingMode.values.length],
                ]
              : isEmpty,
        );
      }
    }
  });

  testWidgets('optional targeting guide anchor wraps only the targeting action', (
    tester,
  ) async {
    await loadRealFonts();
    const anchorKey = ValueKey('targeting-guide-anchor');
    final calls = <TowerTargetingMode>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: Scaffold(
          body: Center(
            child: TowerRadialActions(
              snapshot: commandDeckSnapshot(
                selectedTower: PlacedTower(
                  id: 1,
                  character: Character.haruto,
                  position: const GridPosition(4, 5),
                ),
                selectedTowerStats: GameBalance.towerStats(
                  TowerType.laser,
                  level: 1,
                ),
              ),
              onUpgrade: () {},
              onInspect: () {},
              onSell: () {},
              onTargetingChanged: calls.add,
              upgradeGuideAnchorKey: const ValueKey('upgrade-guide-anchor'),
              targetingGuideAnchorKey: anchorKey,
            ),
          ),
        ),
      ),
    );
    final targetingButton = findOrionTooltip(
      'Targeting: First. Change targeting',
    );
    expect(targetingButton, findsOneWidget);
    // The anchor wraps exactly the targeting action…
    expect(
      find.ancestor(of: targetingButton, matching: find.byKey(anchorKey)),
      findsOneWidget,
    );
    // …and never the upgrade surface or its own separate anchor.
    final upgradeSurface = findOrionTooltip(
      'Upgrade ${GameBalance.towerStats(TowerType.laser, level: 1).upgradeCost}',
    );
    expect(upgradeSurface, findsOneWidget);
    expect(
      find.ancestor(of: upgradeSurface, matching: find.byKey(anchorKey)),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: upgradeSurface,
        matching: find.byKey(const ValueKey('upgrade-guide-anchor')),
      ),
      findsOneWidget,
    );
    // The wrapped action still works: a tap cycles the targeting mode.
    await tester.tap(targetingButton);
    expect(calls, [TowerTargetingMode.strongest]);
  });

  testWidgets(
    'radial top action is a Max level badge, not Specialize, at level 3',
    (tester) async {
      await loadRealFonts();
      for (final level in [2, 3]) {
        var inspected = 0;
        final tower = PlacedTower(
          id: 1,
          character: Character.haruto,
          position: const GridPosition(4, 5),
          level: level,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: orionThemeData,
            home: Scaffold(
              body: Center(
                child: TowerRadialActions(
                  snapshot: commandDeckSnapshot(
                    selectedTower: tower,
                    selectedTowerStats: GameBalance.towerStats(
                      TowerType.laser,
                      level: level,
                      specialization: tower.specialization,
                    ),
                  ),
                  onUpgrade: () => inspected++,
                  onInspect: () => inspected++,
                  onSell: () {},
                  onTargetingChanged: (_) {},
                ),
              ),
            ),
          ),
        );
        if (level == 2) {
          expect(findOrionTooltip('Upgrade 120'), findsOneWidget);
          await tester.tap(findOrionTooltip('Upgrade 120'));
          expect(inspected, 1);
        } else {
          // A max-level tower cannot upgrade; the action must not
          // advertise it. The badge is inert — inspect stays dedicated below.
          expect(findOrionTooltip('Upgrade 120'), findsNothing);
          expect(findOrionTooltip('Max level'), findsOneWidget);
          await tester.tap(findOrionTooltip('Max level'));
          expect(inspected, 0);
        }
      }
    },
  );

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
    for (final action in ['gap tap', 'selected tower long press']) {
      testWidgets('mounted radial preserves $action with ${kind.name}', (
        tester,
      ) async {
        final boundary = GlobalKey();
        final game = await _startRadialMission(
          tester,
          boundary,
          1,
          platform: kind == PointerDeviceKind.mouse
              ? TargetPlatform.macOS
              : TargetPlatform.android,
        );
        final radial = find.byType(TowerRadialActions);
        final rect = tester.getRect(radial);
        await tester.runAsync(
          () => captureReactorRimFixture(boundary, 'mounted-radial.png'),
        );
        if (action == 'gap tap') {
          // The five-action top row (Upgrade + LV+) covers the old (2,3)
          // gap, so probe nearby cells for a live gap: inside the radial
          // rect but outside every control. The dismiss behavior under
          // test is unchanged — only the calibrated point moved.
          final controls = [
            for (final element
                in find
                    .descendant(of: radial, matching: find.byType(IconButton))
                    .evaluate())
              tester.getRect(find.byWidget(element.widget)),
          ];
          Offset? point;
          for (var column = 0; column < BoardLayout.columns; column++) {
            final candidate = game.boardCellCenter(GridPosition(column, 3));
            if (rect.contains(candidate) &&
                controls.every((control) => !control.contains(candidate))) {
              point = candidate;
              break;
            }
          }
          expect(
            point,
            isNotNull,
            reason: 'the radial must leave a dismiss gap in row 3',
          );
          await tester.tapAt(point!, kind: kind);
          // Flame's multi-tap tracker keeps a 40 ms gesture timer.
          await tester.pump(const Duration(milliseconds: 50));
          final selectedTower = game.snapshot.selectedTower;
          final selectedCell = game.snapshot.selectedCell;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          // The tap reached the board, which dismisses the open member menu
          // without selecting the cell under it (HPA-1282: a new selection
          // would hide Start).
          expect(
            selectedTower,
            isNull,
            reason: 'A transparent radial gap must pass the board tap through.',
          );
          expect(selectedCell, isNull);
        } else {
          await tester.longPressAt(
            game.boardCellCenter(const GridPosition(4, 5)),
            kind: kind,
          );
          await tester.pump();
          final count = find.byType(TowerInspector).evaluate().length;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          expect(
            count,
            1,
            reason:
                'Long pressing the selected tower must still open its inspector.',
          );
        }
      });
    }
  }
  testWidgets('board input works outside the radial rectangle', (tester) async {
    final game = await _startRadialMission(tester, GlobalKey(), 1);
    const outside = GridPosition(0, 0);
    final point = game.boardCellCenter(outside);
    expect(
      tester.getRect(find.byType(TowerRadialActions)).contains(point),
      isFalse,
    );
    await tester.tapAt(point);
    await tester.pump();
    // Bare board outside the radial closes the member menu and selects
    // nothing (HPA-1282).
    expect(game.snapshot.selectedTower, isNull);
    expect(game.snapshot.selectedCell, isNull);
    await tester.longPressAt(game.boardCellCenter(const GridPosition(4, 5)));
    await tester.pump();
    expect(find.byType(TowerInspector), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  for (final scale in [1.0, 1.5, 2.0, 3.0]) {
    testWidgets('mounted radial stays above actual dock at text $scale', (
      tester,
    ) async {
      final boundary = GlobalKey();
      final game = await _startRadialMission(tester, boundary, scale);
      // Move the selected tower near the bottom to exercise the radial clamp.
      // The first tap only dismisses Haruto's open menu; the second selects
      // the empty cell.
      game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 10)));
      game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 10)));
      // Haruto is already deployed at (4,5) — character identity means one
      // deployment per member, so the second card is a different member.
      game.placeTower(Character.mio);
      game.handleBoardTap(game.boardCellCenter(const GridPosition(4, 10)));
      await tester.pump();
      await tester.pump();
      final dock = tester.getRect(find.byType(MissionCommandDock));
      final target = findOrionTooltip('Targeting: First. Change targeting');
      final targetRect = tester.getRect(target);
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundary,
          'mounted-bottom-radial-$scale.png',
        ),
      );
      await tester.tap(target);
      await tester.pump();
      final mode = game.snapshot.selectedTower?.targetingMode;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(
        targetRect.overlaps(dock),
        isFalse,
        reason: 'The targeting control must stay above the measured dock.',
      );
      expect(mode, TowerTargetingMode.strongest);
    });
  }

  testWidgets(
    'constrained radial scrolls to targeting without covering the dock',
    (tester) async {
      final boundary = GlobalKey();
      final game = await _startRadialMission(
        tester,
        boundary,
        3,
        viewport: const Size(320, 568),
      );
      final target = findOrionTooltip('Targeting: First. Change targeting');
      await tester.drag(findOrionTooltip('Upgrade 70'), const Offset(0, -140));
      await tester.pump();
      final targetRect = tester.getRect(target);
      final dock = tester.getRect(find.byType(MissionCommandDock));
      expect(targetRect.bottom, lessThanOrEqualTo(dock.top));
      await tester.tap(target);
      await tester.pump();
      expect(
        game.snapshot.selectedTower?.targetingMode,
        TowerTargetingMode.strongest,
      );
      final changedTarget = tester.getRect(
        findOrionTooltip('Targeting: Strongest. Change targeting'),
      );
      expect(changedTarget.bottom, lessThanOrEqualTo(dock.top));
      expect(changedTarget.left, greaterThanOrEqualTo(8));
      expect(changedTarget.right, lessThanOrEqualTo(312));
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundary,
          'mounted-radial-scrolled-320.png',
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
  testWidgets('inspector keyboard focus enters the open modal', (tester) async {
    final boundary = GlobalKey();
    final game = await _startRadialMission(
      tester,
      boundary,
      1,
      platform: TargetPlatform.macOS,
    );
    final previousFocus = FocusManager.instance.primaryFocus;
    await tester.longPressAt(
      game.boardCellCenter(const GridPosition(4, 5)),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(find.byType(TowerInspector), findsOneWidget);
    final inspector = tester.element(find.byType(TowerInspector));
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final context = FocusManager.instance.primaryFocus?.context;
      var inside = context == inspector;
      context?.visitAncestorElements((element) {
        if (element == inspector) inside = true;
        return !inside;
      });
      expect(
        inside,
        isTrue,
        reason: 'Traversal must stay inside the inspector.',
      );
    }
    await tester.tap(findOrionTooltip('Close inspector'));
    await tester.pump();
    expect(find.byType(TowerInspector), findsNothing);
    expect(FocusManager.instance.primaryFocus, same(previousFocus));
    await tester.longPressAt(
      game.boardCellCenter(const GridPosition(4, 5)),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.byType(TowerInspector), findsNothing);
    expect(FocusManager.instance.primaryFocus, same(previousFocus));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  for (final scale in [1.0, 3.0]) {
    testWidgets('specialized radial salvage amount fits at text $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadRealFonts();
      final boundary = GlobalKey();
      final tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: const GridPosition(4, 5),
        level: 3,
      );
      final errors = <FlutterErrorDetails>[];
      final prior = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() {
        FlutterError.onError = prior;
      });
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: orionThemeData,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: TowerRadialActions(
                  snapshot: commandDeckSnapshot(
                    selectedTower: tower,
                    selectedTowerStats: GameBalance.towerStats(
                      TowerType.laser,
                      level: 3,
                      specialization: tower.specialization,
                    ),
                  ),
                  onUpgrade: () {},
                  onInspect: () {},
                  onSell: () {},
                  onTargetingChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => captureReactorRimFixture(boundary, 'review5-salvage-$scale.png'),
      );
      FlutterError.onError = prior;

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(
        errors.map((e) => e.exceptionAsString()).toList(),
        isEmpty,
        reason: 'The full real salvage refund must fit the radial control.',
      );
    });
  }

  group('HPA-923 task 6 economy regression sweep', () {
    Finder scripSection() =>
        find.byKey(const ValueKey('briefing-scrip-reward'));

    testWidgets(
      'the real briefing carries the Scrip projection beside squad draft '
      'and Launch, and a committed clear claims it on replay',
      (tester) async {
        OrionDefenseGame? game;
        await tester.pumpWidget(
          fixtures.testGamePage(onGameCreated: (g) => game = g),
        );
        await tester.pumpAndSettle();

        // Open Alpha's briefing through the real map route — the projection
        // must read at the Clear-medal floor beside the squad editor.
        await openStageBriefingFromMap(tester);
        expect(scripSection(), findsOneWidget);
        await tester.ensureVisible(scripSection());
        await tester.pumpAndSettle();
        for (final label in [
          'SCRIP REWARD',
          'FIRST CLEAR',
          'REPLAY CLEAR',
          'GOLD MEDAL',
        ]) {
          expect(
            find.descendant(of: scripSection(), matching: find.text(label)),
            findsOneWidget,
            reason: label,
          );
        }
        expect(
          find.descendant(
            of: scripSection(),
            matching: find.textContaining('Signal Flares'),
          ),
          findsOneWidget,
          reason: 'the stage-one ten-flare guarantee stays legible',
        );
        expect(
          find.byKey(const ValueKey('briefing-squad-edit')),
          findsOneWidget,
        );

        // Launch still works beside the new section.
        await tester.tap(findOrionTooltip('Start Mission'));
        await tester.pumpAndSettle();
        expect(game!.snapshot.phase, GamePhase.build);

        await fixtures.publishVictory(
          tester,
          game!,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await tester.pumpAndSettle();
        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pumpAndSettle();

        // Reopen the briefing: the committed clear claims the first-clear
        // tile — no stale 1,000 payout projection rides into the replay.
        await openStageBriefingFromMap(tester);
        expect(scripSection(), findsOneWidget);
        expect(
          find.descendant(of: scripSection(), matching: find.text('CLAIMED')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: scripSection(), matching: find.text('1,000')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'a retained best credits the run Scrip beside the kept medal in the '
      'real report',
      (tester) async {
        final store = InMemoryCampaignProgressStore(
          knownStages: OrionCampaign.stages,
        );
        await store.save(
          CampaignSave(
            progress: CampaignProgress(
              bestResultsByStageId: {
                'outpost-alpha': const StageResult(
                  medal: StageMedal.gold,
                  bestBaseHealth: 20,
                ),
              },
            ),
            ownedLevels: const {Character.haruto: 1, Character.mio: 1},
            squad: const [Character.haruto, Character.mio],
            scrip: 500,
          ),
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          fixtures.testGamePage(
            progressStore: store,
            onGameCreated: (g) => game = g,
          ),
        );
        await tester.pumpAndSettle();

        await fixtures.startStageFromBriefing(
          tester,
          actionLabel: 'Replay Mission',
        );
        await fixtures.publishVictory(
          tester,
          game!,
          result: const StageResult(
            medal: StageMedal.silver,
            bestBaseHealth: 14,
          ),
          gold: 150,
        );
        await tester.pumpAndSettle();

        // Saved copy, kept medal and credited Scrip are separate, honest
        // statements — the retained best never denies the payout. 150 unspent
        // gold pays the 10% bonus beside the 125 medal-scaled replay base, so
        // the wallet credits 140 in one write.
        expect(
          find.text('Result saved. Best medal unchanged.'),
          findsOneWidget,
        );
        expect(find.text('Best medal kept: Gold'), findsOneWidget);
        expect(find.text('Leftover gold: +15 Scrip'), findsOneWidget);
        expect(
          find.text('10% of 150 unspent gold, up to 100.'),
          findsOneWidget,
        );
        expect(find.text('Scrip credited: 140'), findsOneWidget);
        expect(find.text('Blueprint recovered: Watch Training'), findsNothing);

        final reloaded = await store.load();
        expect(reloaded.scrip, 640);
        expect(
          reloaded.progress.resultFor('outpost-alpha'),
          const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
      },
    );
  });
}
