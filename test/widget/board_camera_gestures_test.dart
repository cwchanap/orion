import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, kLongPressTimeout;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/tower_component.dart';
import 'package:orion/game/feedback/game_feedback.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/onboarding/contextual_tips.dart';
import 'package:orion/game/onboarding/first_mission_guide_store.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/ui/first_mission_guide_callout.dart';
import 'package:orion/game/ui/mission_chrome.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/tower_inspector.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/orion_finders.dart';
import '../support/command_deck_fixtures.dart';
import '../support/real_fonts.dart';
import '../support/enemy_sprite_files.dart';

Widget _host(
  ValueChanged<OrionDefenseGame> onGameCreated, {
  FirstMissionGuideStore? guideStore,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: orionThemeData,
    home: OrionGamePage(
      startOnWorldMap: true,
      firstMissionGuideStore:
          guideStore ?? InMemoryFirstMissionGuideStore(completed: true),
      onGameCreated: onGameCreated,
      gameFeedback: const NoOpGameFeedback(),
    ),
  );
}

Future<void> _startStage(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Ember'));
  await tester.tap(find.text('Ember'));
  await tester.pumpAndSettle();
  expect(findOrionTooltip('Start Mission'), findsOneWidget);
  await tester.tap(findOrionTooltip('Start Mission'));
  await tester.pump();
}

/// Mounts the real stage with a live (warm-cache) Flame game. Returns the
/// game and registers view/image teardown plus GameWidget unmount so the
/// live ticker never leaks into the next test.
Future<OrionDefenseGame> _mountStage(
  WidgetTester tester, {
  FirstMissionGuideStore? guideStore,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(loadRealFonts);
  // Warm Flame's image cache before the game exists so onLoad completes
  // under the fake-async binding and raw Flame taps dispatch for real.
  await tester.runAsync(() async {
    for (final name in [
      'reactor_rim_ui/boards/nebula.png',
      'orion_path_tiles.png',
      'orion_sprite_sheet.png',
      'orion_tower_variety_sheet.png',
      'orion_boss_sheet.png',
      ...enemySpriteFiles,
      'characters/haruto/chibi.png',
      'characters/mio/chibi.png',
      'characters/haruto/attack.png',
      'characters/mio/attack.png',
    ]) {
      await Flame.images.load(name);
    }
  });
  OrionArtDescriptor.resetSpriteCache();
  addTearDown(Flame.images.clearCache);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });

  OrionDefenseGame? game;
  await tester.pumpWidget(
    _host((created) => game = created, guideStore: guideStore),
  );
  await tester.pumpAndSettle();
  await _startStage(tester);
  // Fixed pumps: the briefing pop is a 220ms route animation and the
  // mounted game loop never lets pumpAndSettle settle afterwards.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  expect(game!.isMounted, isTrue);
  // MissionChrome reports the measured board viewport in a post-frame
  // callback after the stage mounts.
  for (var i = 0; i < 5 && game!.boardViewportRect == null; i += 1) {
    await tester.pump();
  }
  expect(game!.boardViewportRect, isNotNull);
  return game!;
}

Rect _gameRect(WidgetTester tester) =>
    tester.getRect(find.bySubtype<GameWidget>());

Offset _globalFor(OrionDefenseGame game, GridPosition cell, Rect rect) =>
    rect.topLeft + game.boardCellCenter(cell);

/// The multitap recognizer behind Flame's TapCallbacks arms a 40ms
/// double-tap countdown on every pointer down; advancing the fake clock
/// past it after the gesture lifts keeps the pinned CI stack from
/// reporting a still-pending timer when the widget tree is disposed.
Future<void> _flushTapCountdown(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _tapAtCell(
  WidgetTester tester,
  OrionDefenseGame game,
  GridPosition cell, {
  int pointer = 31,
}) async {
  final gesture = await tester.startGesture(
    _globalFor(game, cell, _gameRect(tester)),
    pointer: pointer,
  );
  await tester.pump();
  await gesture.up();
  await tester.pump();
  await _flushTapCountdown(tester);
}

Future<void> _zoomViaPinch(WidgetTester tester, OrionDefenseGame game) async {
  final rect = _gameRect(tester);
  final center = rect.topLeft + game.boardViewportRect!.center;
  final first = await tester.startGesture(
    center - const Offset(40, 0),
    pointer: 41,
  );
  await tester.pump();
  final second = await tester.startGesture(
    center + const Offset(40, 0),
    pointer: 42,
  );
  await tester.pump();
  for (final halfSpan in [70.0, 100.0]) {
    // Both fingers move together per step, like a real pinch: the focal
    // point stays at the viewport center and pan does not drift.
    await first.moveTo(center - Offset(halfSpan, 0));
    await second.moveTo(center + Offset(halfSpan, 0));
    await tester.pump();
  }
  await first.up();
  await second.up();
  await tester.pump();
  expect(game.boardZoom, greaterThan(1.5));
  await _flushTapCountdown(tester);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('tap selects only on lift', (tester) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(2, 3);
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 11,
    );
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);

    await gesture.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, cell);
    await _flushTapCountdown(tester);
  });

  testWidgets('mouse tap drifting a few px still selects on lift', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(2, 3);
    // Flame's tap recognizer cancels a mouse tap after ~1px of drift and
    // the scale recognizer claims the gesture at 2px, doing nothing at
    // fit: the release must still select.
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      kind: PointerDeviceKind.mouse,
      pointer: 12,
    );
    await gesture.moveBy(const Offset(3, 1));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, cell);
    await _flushTapCountdown(tester);
  });

  testWidgets('touch tap rolling past slop still selects on lift', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(3, 4);
    final start = _globalFor(game, cell, _gameRect(tester));
    // A tap that rolls past the tap slop (cancelling Flame's tap and
    // handing the release to the scale recognizer) but settles back
    // near where it started: ending near the start still counts as a tap.
    final gesture = await tester.startGesture(start, pointer: 13);
    await gesture.moveBy(const Offset(25, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    final endCell = game.boardCellAt(
      start + const Offset(5, 0) - _gameRect(tester).topLeft,
    );
    expect(game.snapshot.selectedCell, endCell);
    expect(endCell, isNotNull);
    await _flushTapCountdown(tester);
  });

  testWidgets('mouse drag at zoom pans without selecting on release', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    const cell = GridPosition(4, 5);
    final before = game.boardCellCenter(cell);
    // The same few-px mouse drift that selects at fit is a camera pan at
    // zoom: the release must not also select.
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      kind: PointerDeviceKind.mouse,
      pointer: 14,
    );
    await gesture.moveBy(const Offset(3, 1));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    expect(
      game.boardCellCenter(cell).dx,
      isNot(closeTo(before.dx, 0.1)),
      reason: 'the drag must still have panned the camera',
    );
    await _flushTapCountdown(tester);
  });

  testWidgets(
    'clamped zoomed pan dismisses the radial without re-tapping on release',
    (tester) async {
      final game = await _mountStage(tester);
      await _zoomViaPinch(tester, game);
      // Clamp the pan at the positive edge on both axes so a further
      // small drag in that direction cannot move the camera.
      game.panBoardCamera(const Offset(10000, 10000));
      final cameraBefore = game.boardCamera;
      expect(game.isBoardZoomed, isTrue);

      final visibleBuildable = [
        for (var row = 0; row < BoardLayout.rows; row++)
          for (var column = 0; column < BoardLayout.columns; column++)
            if (BoardLayout.isBuildableCell(
                  GridPosition(column, row),
                  pathCells: game.stage.pathCells,
                ) &&
                game.boardViewportContains(
                  game.boardCellCenter(GridPosition(column, row)),
                ))
              GridPosition(column, row),
      ];
      final towerCell = visibleBuildable.first;
      game.handleBoardTap(game.boardCellCenter(towerCell));
      game.placeTower(Character.haruto);
      game.update(0);
      game.processLifecycleEvents();
      await _tapAtCell(tester, game, towerCell, pointer: 61);
      expect(game.snapshot.selectedTower?.position, towerCell);

      // Start the clamped drag far from the open radial so the radial
      // cannot intercept the pointer, and end within drift slop.
      final towerGlobal = _globalFor(game, towerCell, _gameRect(tester));
      Offset? farGlobal;
      var farthest = 0.0;
      for (final candidate in visibleBuildable) {
        final global = _globalFor(game, candidate, _gameRect(tester));
        final distance = (global - towerGlobal).distance;
        if (distance > farthest) {
          farthest = distance;
          farGlobal = global;
        }
      }
      expect(farthest, greaterThan(120));
      final gesture = await tester.startGesture(
        farGlobal!,
        kind: PointerDeviceKind.mouse,
        pointer: 62,
      );
      await gesture.moveBy(const Offset(3, 1));
      await tester.pump();
      expect(
        game.boardCamera,
        cameraBefore,
        reason: 'precondition: the pan is clamped at the edge',
      );
      expect(
        game.snapshot.selectedTower,
        isNull,
        reason: 'a clamped zoomed pan still dismisses the radial',
      );
      await gesture.up();
      await tester.pump();
      expect(
        game.snapshot.selectedTower,
        isNull,
        reason: 'release must not re-open the just-dismissed radial',
      );
      expect(game.snapshot.selectedCell, isNull);
      await _flushTapCountdown(tester);
    },
  );

  testWidgets('touch pan returning near its start at zoom selects nothing', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    const cell = GridPosition(4, 5);
    final before = game.boardCellCenter(cell);
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 14,
    );
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-35, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    expect(
      game.boardCellCenter(cell).dx,
      closeTo(before.dx + 5, 0.5),
      reason: 'the pan netted 5px and still counts as a pan',
    );
    await _flushTapCountdown(tester);
  });

  testWidgets('touch drag out-and-back at fit selects nothing', (tester) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    // The fitted equivalent of the zoomed out-and-back pan: a genuine
    // 60px drag that returns to within drift slop of its start must not
    // select on release (the rolling-tap case above only excursions
    // 25px and still selects).
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 11,
    );
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-55, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(game.boardZoom, 1);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    await _flushTapCountdown(tester);
  });

  testWidgets('one-finger drag at fit is a no-op and selects nothing', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    final before = game.boardCellCenter(cell);
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 11,
    );
    await gesture.moveBy(const Offset(60, 40));
    await tester.pump();
    await gesture.moveBy(const Offset(20, 10));
    await tester.pump();
    expect(game.boardZoom, 1);
    expect(game.boardCellCenter(cell), before);

    await gesture.up();
    await tester.pump();
    expect(game.boardZoom, 1);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    await _flushTapCountdown(tester);
  });

  testWidgets(
    'pinch zooms, 1->2->1 pointers never jump, drag pans without selecting',
    (tester) async {
      final game = await _mountStage(tester);
      final rect = _gameRect(tester);
      final center = rect.topLeft + game.boardViewportRect!.center;
      const probeCell = GridPosition(4, 5);

      final first = await tester.startGesture(
        center - const Offset(40, 0),
        pointer: 11,
      );
      await tester.pump();
      final second = await tester.startGesture(
        center + const Offset(40, 0),
        pointer: 12,
      );
      await tester.pump();
      // Adding the second finger restarts the scale segment in place.
      expect(game.boardZoom, 1);

      for (final halfSpan in [70.0, 110.0]) {
        await first.moveTo(center - Offset(halfSpan, 0));
        await tester.pump();
        await second.moveTo(center + Offset(halfSpan, 0));
        await tester.pump();
      }
      final zoomed = game.boardZoom;
      expect(zoomed, greaterThan(1.8));

      // Lifting to one finger keeps the zoom; continuing to drag pans by
      // exactly the focal delta (no segment-restart jump, no double delta).
      await second.up();
      await tester.pump();
      expect(game.boardZoom, closeTo(zoomed, 0.001));
      final beforePan = game.boardCellCenter(probeCell);
      await first.moveBy(const Offset(50, -30));
      await tester.pump();
      expect(game.boardZoom, closeTo(zoomed, 0.001));
      final afterPan = game.boardCellCenter(probeCell);
      expect(afterPan.dx, closeTo(beforePan.dx + 50, 0.5));
      expect(afterPan.dy, closeTo(beforePan.dy - 30, 0.5));

      await first.up();
      await tester.pump();
      expect(game.snapshot.selectedCell, isNull);
      expect(game.snapshot.selectedTower, isNull);
      await _flushTapCountdown(tester);
    },
  );

  testWidgets('slow pinch past the long-press deadline still zooms', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    final rect = _gameRect(tester);
    final center = rect.topLeft + game.boardViewportRect!.center;

    final first = await tester.startGesture(
      center - const Offset(40, 0),
      pointer: 15,
    );
    // Let over half the long-press deadline pass with one finger down.
    await tester.pump(const Duration(milliseconds: 300));
    final second = await tester.startGesture(
      center + const Offset(40, 0),
      pointer: 16,
    );
    // Cross the deadline while still pinched at the initial span: without
    // the hold recognizer yielding to the second finger, hold-to-inspect
    // would win the arena here and the spread below would do nothing.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(TowerInspector), findsNothing);

    await first.moveTo(center - const Offset(80, 0));
    await second.moveTo(center + const Offset(80, 0));
    await tester.pump();
    await first.moveTo(center - const Offset(110, 0));
    await second.moveTo(center + const Offset(110, 0));
    await tester.pump();

    expect(game.boardZoom, greaterThan(1.5));
    expect(find.byType(TowerInspector), findsNothing);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);

    await first.up();
    await second.up();
    await tester.pump();
  });

  testWidgets(
    'slow pinch after first-finger drag does not fire hold-to-inspect',
    (tester) async {
      final game = await _mountStage(tester);
      const cell = GridPosition(4, 5);
      game.handleBoardTap(game.boardCellCenter(cell));
      game.placeTower(Character.haruto);
      game.update(0);
      game.processLifecycleEvents();
      expect(game.snapshot.selectedTower, isNull);
      final memberGlobal = _globalFor(game, cell, _gameRect(tester));

      // First finger drags past the long-press slop: the hold recognizer
      // stops tracking it, so the second finger would get a fresh
      // long-press timer of its own.
      final first = await tester.startGesture(memberGlobal, pointer: 18);
      await first.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 100));
      final second = await tester.startGesture(
        memberGlobal + const Offset(90, 0),
        pointer: 19,
      );
      // Cross the second finger's whole long-press deadline while the
      // pinch is still at its initial span: no inspector, no selection.
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(TowerInspector), findsNothing);
      expect(game.snapshot.selectedTower, isNull);
      expect(game.snapshot.selectedCell, isNull);

      // The slow spread still zooms: the hold yielded the arena.
      await first.moveTo(memberGlobal - const Offset(30, 0));
      await second.moveTo(memberGlobal + const Offset(150, 0));
      await tester.pump();
      await first.moveTo(memberGlobal - const Offset(70, 0));
      await second.moveTo(memberGlobal + const Offset(190, 0));
      await tester.pump();
      expect(game.boardZoom, greaterThan(1.3));
      expect(find.byType(TowerInspector), findsNothing);
      expect(game.snapshot.selectedTower, isNull);

      await first.up();
      await second.up();
      await tester.pump();
      await _flushTapCountdown(tester);
    },
  );

  testWidgets('second finger before slop suppresses the board tap on release', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(Character.haruto);
    game.update(0);
    game.processLifecycleEvents();
    await _zoomViaPinch(tester, game);
    expect(game.snapshot.selectedTower, isNull);
    final memberGlobal = _globalFor(game, cell, _gameRect(tester));

    // First finger on the member, second finger joins before the hold
    // deadline and before the scale recognizer crosses slop: lifting
    // the first finger must not award the release to the board tap
    // (which would open the radial) — the sequence is a camera attempt
    // until every pointer ends.
    final first = await tester.startGesture(memberGlobal, pointer: 31);
    await tester.pump(const Duration(milliseconds: 100));
    final second = await tester.startGesture(
      memberGlobal + const Offset(30, 0),
      pointer: 32,
    );
    await tester.pump();
    await first.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      game.snapshot.selectedTower,
      isNull,
      reason: 'two-finger camera attempt must not select on release',
    );
    await second.up();
    await tester.pump();
    expect(game.snapshot.selectedTower, isNull);

    // A single-finger tap still selects afterwards.
    await _tapAtCell(tester, game, cell, pointer: 33);
    expect(game.snapshot.selectedTower?.position, cell);
  });

  testWidgets('small pre-deadline drag does not break the next hold', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(Character.haruto);
    game.update(0);
    game.processLifecycleEvents();

    // A 25px drag crosses the long-press slop (18) but not the scale pan
    // slop (36): the long-press recognizer stops tracking before the
    // release, so no up/cancel ever reaches the hold recognizer subclass.
    final drag = await tester.startGesture(
      _globalFor(game, const GridPosition(2, 3), _gameRect(tester)),
      pointer: 17,
    );
    await drag.moveBy(const Offset(25, 0));
    await tester.pump();
    await drag.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);

    // The next gesture must still hold-to-inspect normally (regression:
    // stale pointer state used to take the pinch-yield path here).
    final hold = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 18,
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await tester.pump();
    expect(find.byType(TowerInspector), findsOneWidget);
    await hold.up();
    await tester.pump();
  });

  testWidgets(
    'semantics long-press action inspects the centered member at zoom',
    (tester) async {
      final game = await _mountStage(tester);
      const cell = GridPosition(4, 5);
      game.handleBoardTap(game.boardCellCenter(cell));
      game.placeTower(Character.haruto);
      game.update(0);
      game.processLifecycleEvents();

      // Center the member under the detector center at zoom: the semantics
      // action fires there, and the zoom hold gate admits a pointer-free
      // invocation whose point lies inside the viewport.
      final rect = _gameRect(tester);
      final localCenter = Offset(rect.width / 2, rect.height / 2);
      game.zoomBoardCameraAt(
        oldFocalPoint: localCenter,
        newFocalPoint: localCenter,
        scaleFactor: 2,
      );
      game.panBoardCamera(localCenter - game.boardCellCenter(cell));
      expect(game.isBoardZoomed, isTrue);
      expect(game.boardViewportContains(localCenter), isTrue);
      expect(game.boardCellCenter(cell).dx, closeTo(localCenter.dx, 0.5));
      expect(game.boardCellCenter(cell).dy, closeTo(localCenter.dy, 0.5));

      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pump();
        final node = tester.getSemantics(
          find.ancestor(
            of: find.bySubtype<GameWidget>(),
            matching: find.bySubtype<RawGestureDetector>(),
          ),
        );
        expect(
          node.getSemanticsData().hasAction(SemanticsAction.longPress),
          isTrue,
        );
        node.owner!.performAction(node.id, SemanticsAction.longPress);
        await tester.pump();
        expect(find.byType(TowerInspector), findsOneWidget);
        expect(game.snapshot.selectedTower?.position, cell);
      } finally {
        semanticsHandle.dispose();
      }
    },
  );

  testWidgets('drag at zoom pans without selecting on release', (tester) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    const cell = GridPosition(4, 5);
    final before = game.boardCellCenter(cell);
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 11,
    );
    await gesture.moveBy(const Offset(35, 15));
    await tester.pump();

    await gesture.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    final after = game.boardCellCenter(cell);
    expect(after.dx, closeTo(before.dx + 35, 0.5));
    expect(after.dy, closeTo(before.dy + 15, 0.5));
    await _flushTapCountdown(tester);
  });

  testWidgets('hold inspects the member once, at fit and at zoom', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(Character.haruto);
    game.update(0);
    game.processLifecycleEvents();

    Future<void> holdAndExpectInspector() async {
      final gesture = await tester.startGesture(
        _globalFor(game, cell, _gameRect(tester)),
        pointer: 13,
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();
      expect(find.byType(TowerInspector), findsOneWidget);
      await gesture.up();
      await tester.pump();
      expect(find.byType(TowerInspector), findsOneWidget);
      expect(game.snapshot.selectedTower?.position, cell);
    }

    await holdAndExpectInspector();
    // Close the modal inspector before continuing at zoom.
    final close = findOrionTooltip('Close inspector');
    if (close.evaluate().isNotEmpty) {
      await tester.tap(close);
      await tester.pump();
    }
    expect(find.byType(TowerInspector), findsNothing);

    // Deselect so the radial menu cannot cover the pinch start points.
    await _tapAtCell(tester, game, const GridPosition(2, 3), pointer: 14);
    expect(game.snapshot.selectedTower, isNull);

    await _zoomViaPinch(tester, game);
    expect(game.boardViewportContains(game.boardCellCenter(cell)), isTrue);
    await holdAndExpectInspector();
  });

  testWidgets('pointer cancel produces no tap; a fresh gesture still works', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(2, 3);
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 11,
    );
    await tester.pump();
    await gesture.cancel();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);

    await _tapAtCell(tester, game, cell, pointer: 12);
    expect(game.snapshot.selectedCell, cell);
    await _flushTapCountdown(tester);
  });

  testWidgets('cancel after the scale recognizer claims a drift taps nothing', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(2, 3);
    // The few-px mouse drift claims the scale recognizer (starting the
    // drifted-tap candidacy); cancelling instead of releasing must not
    // synthesize the tap the release path would.
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      kind: PointerDeviceKind.mouse,
      pointer: 14,
    );
    await gesture.moveBy(const Offset(3, 1));
    await tester.pump();
    await gesture.cancel();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);

    await _tapAtCell(tester, game, cell, pointer: 15);
    expect(game.snapshot.selectedCell, cell);
    await _flushTapCountdown(tester);
  });

  testWidgets('wheel over chrome is ignored; wheel over board anchors', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    final rect = _gameRect(tester);
    final viewport = game.boardViewportRect!;
    const cell = GridPosition(4, 5);
    final localCenter = game.boardCellCenter(cell);
    expect(viewport.contains(localCenter), isTrue);

    Future<void> wheelAt(Offset global, Offset delta) async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: global,
          scrollDelta: delta,
          kind: PointerDeviceKind.mouse,
        ),
      );
      await tester.pump();
    }

    // Over the top chrome band (outside the measured viewport): no zoom.
    await wheelAt(
      rect.topLeft + Offset(viewport.center.dx, viewport.top - 24),
      const Offset(0, -150),
    );
    expect(game.boardZoom, 1);

    await wheelAt(rect.topLeft + localCenter, const Offset(0, -150));
    expect(game.boardZoom, greaterThan(1.1));
    expect(game.boardZoom, lessThanOrEqualTo(2.5));
    // Anchored: the board point under the cursor did not move.
    final anchored = game.boardCellCenter(cell);
    expect(anchored.dx, closeTo(localCenter.dx, 1.0));
    expect(anchored.dy, closeTo(localCenter.dy, 1.0));
    expect(game.boardCellAt(localCenter), cell);
  });

  testWidgets('wheel dismisses the open member radial', (tester) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(Character.haruto);
    game.update(0);
    game.processLifecycleEvents();
    await _tapAtCell(tester, game, cell);
    expect(game.snapshot.selectedTower?.position, cell);

    final rect = _gameRect(tester);
    final viewport = game.boardViewportRect!;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        // Far from the radial anchored on the member cell.
        position: rect.topLeft + Offset(viewport.left + 16, viewport.top + 16),
        scrollDelta: const Offset(0, -150),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await tester.pump();
    expect(game.boardZoom, greaterThan(1.1));
    expect(game.snapshot.selectedTower, isNull);
    await _flushTapCountdown(tester);
  });

  testWidgets('native trackpad pinch is admitted like touch', (tester) async {
    final game = await _mountStage(tester);
    final rect = _gameRect(tester);
    final center = rect.topLeft + game.boardViewportRect!.center;
    // Trackpad sequences start with pan/zoom events, not a pointer down:
    // admission must be decided there (same gates as touch).
    final pinch = await tester.startGesture(
      center,
      pointer: 71,
      kind: PointerDeviceKind.trackpad,
    );
    await tester.pump();
    await pinch.panZoomUpdate(center + const Offset(60, 20), scale: 1.8);
    await tester.pump();
    expect(game.boardZoom, greaterThan(1.4));
    final zoomedCenter = game.boardCellCenter(const GridPosition(4, 5));
    await pinch.up();
    await tester.pump();
    expect(game.boardZoom, greaterThan(1.4));
    expect(game.boardCellCenter(const GridPosition(4, 5)), zoomedCenter);
  });

  testWidgets('native trackpad pan at fit never synthesizes a board tap', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    final center = _globalFor(game, cell, _gameRect(tester));
    // A scale-1 trackpad pan at fit cannot move the camera and reports a
    // single pointer, so only the pan/zoom-sequence gate can keep the
    // drifted-tap fallback from selecting the cell under the cursor.
    // Pan out past slop and back near the start: the release lands within
    // drift distance of the scale-start focal point.
    final gesture = await tester.startGesture(
      center,
      pointer: 71,
      kind: PointerDeviceKind.trackpad,
    );
    await tester.pump();
    await gesture.panZoomUpdate(center + const Offset(40, 0));
    await tester.pump();
    await gesture.panZoomUpdate(center + const Offset(3, 1));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(game.boardZoom, 1);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);

    // A stationary trackpad pinch-out at fit (already at min zoom, so the
    // camera cannot move) must not tap the cell under the focal point
    // either.
    final pinchOut = await tester.startGesture(
      center,
      pointer: 73,
      kind: PointerDeviceKind.trackpad,
    );
    await tester.pump();
    await pinchOut.panZoomUpdate(center, scale: 0.5);
    await tester.pump();
    await pinchOut.up();
    await tester.pump();
    expect(game.boardZoom, 1);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);

    // A following ordinary touch tap still selects (sequence state cleared).
    await _tapAtCell(tester, game, cell, pointer: 72);
    expect(game.snapshot.selectedCell, cell);
  });

  testWidgets('dock drag at zoom previews and deploys without panning; '
      'release over chrome cannot deploy', (tester) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    // Pick two distinct visible buildable cells at whatever pan the pinch
    // ended with.
    final visibleBuildable = [
      for (var row = 0; row < BoardLayout.rows; row++)
        for (var column = 0; column < BoardLayout.columns; column++)
          if (BoardLayout.isBuildableCell(
                GridPosition(column, row),
                pathCells: game.stage.pathCells,
              ) &&
              game.boardViewportContains(
                game.boardCellCenter(GridPosition(column, row)),
              ))
            GridPosition(column, row),
    ];
    expect(visibleBuildable.length, greaterThanOrEqualTo(2));
    final startCell = visibleBuildable[0];
    final dropCell = visibleBuildable[1];
    game.handleBoardTap(game.boardCellCenter(startCell));
    await tester.pump();
    final zoomBefore = game.boardZoom;
    final centerBefore = game.boardCellCenter(dropCell);
    final goldBefore = game.snapshot.gold;

    Future<void> dockDrag(String cardKey, Offset releaseGlobal) async {
      final start = tester.getCenter(find.byKey(ValueKey(cardKey)));
      final gesture = await tester.startGesture(start, pointer: 21);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.moveTo(releaseGlobal);
      await tester.pump();
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    final validRelease = _globalFor(game, dropCell, _gameRect(tester));
    final cardStart = tester.getCenter(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    final dragGesture = await tester.startGesture(cardStart, pointer: 21);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await dragGesture.moveTo(validRelease);
    await tester.pump();
    expect(game.placementPreview.cell, dropCell);
    expect(game.placementPreview.allowed, isTrue);
    expect(game.boardZoom, zoomBefore);
    expect(game.boardCellCenter(dropCell), centerBefore);
    await dragGesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.children.whereType<TowerComponent>(), hasLength(1));
    expect(
      game.snapshot.gold,
      goldBefore - GameBalance.towerStats(TowerType.laser, level: 1).cost,
    );

    // Release over the top chrome band (outside the viewport) cancels.
    game.handleBoardTap(game.boardCellCenter(startCell));
    await tester.pump();
    final chromeRelease =
        _gameRect(tester).topLeft +
        Offset(
          game.boardViewportRect!.center.dx,
          game.boardViewportRect!.top - 30,
        );
    await dockDrag('tower-card-mio', chromeRelease);
    expect(game.children.whereType<TowerComponent>(), hasLength(1));
    expect(game.boardZoom, zoomBefore);
  });

  testWidgets('HUD-down crossing into the board is rejected; '
      'board-edge-down outward stays admitted', (tester) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    final rect = _gameRect(tester);
    final viewport = game.boardViewportRect!;
    const probeCell = GridPosition(4, 5);
    final centerBefore = game.boardCellCenter(probeCell);
    final zoomBefore = game.boardZoom;

    final hudStart =
        rect.topLeft + Offset(viewport.center.dx, viewport.top - 30);
    final hudGesture = await tester.startGesture(hudStart, pointer: 51);
    await tester.pump();
    await hudGesture.moveTo(rect.topLeft + viewport.center);
    await tester.pump();
    await hudGesture.moveBy(const Offset(40, 30));
    await tester.pump();
    expect(game.boardZoom, zoomBefore);
    expect(game.boardCellCenter(probeCell), centerBefore);
    await hudGesture.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);

    final edgeStart =
        rect.topLeft + Offset(viewport.left + 6, viewport.center.dy);
    final edgeGesture = await tester.startGesture(edgeStart, pointer: 52);
    await tester.pump();
    await edgeGesture.moveBy(const Offset(-70, 0));
    await tester.pump();
    await edgeGesture.moveBy(const Offset(-30, 0));
    await tester.pump();
    final afterEdge = game.boardCellCenter(probeCell);
    expect(afterEdge.dx, lessThan(centerBefore.dx));
    await edgeGesture.up();
    await tester.pump();
    await _flushTapCountdown(tester);
  });

  testWidgets('final cancel clears ownership; fresh gestures re-decide', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    final rect = _gameRect(tester);
    final viewport = game.boardViewportRect!;
    const probeCell = GridPosition(4, 5);

    final first = await tester.startGesture(
      rect.topLeft + viewport.center,
      pointer: 61,
    );
    await tester.pump();
    await first.moveBy(const Offset(60, 0));
    await tester.pump();
    final afterDrag = game.boardCellCenter(probeCell);
    await first.cancel();
    await tester.pump();

    // A fresh HUD-originated gesture is still rejected after the cancel.
    final hud = await tester.startGesture(
      rect.topLeft + Offset(viewport.center.dx, viewport.top - 30),
      pointer: 62,
    );
    await tester.pump();
    await hud.moveTo(rect.topLeft + viewport.center);
    await tester.pump();
    await hud.moveBy(const Offset(30, 10));
    await tester.pump();
    expect(game.boardCellCenter(probeCell), afterDrag);
    await hud.up();
    await tester.pump();

    // A fresh board-originated gesture pans again.
    final fresh = await tester.startGesture(
      rect.topLeft + viewport.center,
      pointer: 63,
    );
    await tester.pump();
    await fresh.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(game.boardCellCenter(probeCell).dx, closeTo(afterDrag.dx - 60, 0.5));
    await fresh.up();
    await tester.pump();
    await _flushTapCountdown(tester);
  });

  testWidgets('HUD long-press at zoom opens no inspector and keeps selection; '
      'board long-press inside the viewport inspects', (tester) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(Character.haruto);
    game.update(0);
    game.processLifecycleEvents();
    await _zoomViaPinch(tester, game);
    final rect = _gameRect(tester);
    final viewport = game.boardViewportRect!;
    final memberCenter = game.boardCellCenter(cell);
    expect(viewport.contains(memberCenter), isTrue);

    await _tapAtCell(tester, game, cell, pointer: 71);
    expect(game.snapshot.selectedTower?.position, cell);

    final hudHold = await tester.startGesture(
      rect.topLeft + Offset(viewport.center.dx, viewport.top - 30),
      pointer: 72,
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(TowerInspector), findsNothing);
    expect(game.snapshot.selectedTower?.position, cell);
    await hudHold.up();
    await tester.pump();
    expect(find.byType(TowerInspector), findsNothing);
    expect(game.snapshot.selectedTower?.position, cell);

    // Recovery is a fresh board HOLD (not a tap on the already-selected
    // member): the rejected HUD hold must leave subsequent board holds
    // working, opening the inspector before release.
    final boardHold = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 73,
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(TowerInspector), findsOneWidget);
    expect(game.snapshot.selectedTower?.position, cell);
    await boardHold.up();
    await tester.pump();
    await _flushTapCountdown(tester);
  });

  testWidgets('two fingers starting coincident cannot poison the scale', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    final rect = _gameRect(tester);
    final center = rect.topLeft + game.boardViewportRect!.center;
    final first = await tester.startGesture(center, pointer: 81);
    await tester.pump();
    final second = await tester.startGesture(center, pointer: 82);
    await tester.pump();
    await second.moveTo(center + const Offset(80, 0));
    await tester.pump();
    await first.moveTo(center - const Offset(80, 0));
    await tester.pump();
    expect(game.boardZoom.isFinite, isTrue);
    expect(game.boardZoom, inInclusiveRange(1, 2.5));
    expect(tester.takeException(), isNull);
    await first.up();
    await second.up();
    await tester.pump();
    await _flushTapCountdown(tester);
  });

  testWidgets('resize during layout keeps zoom, coalesces notifications, '
      'and raises no assertion', (tester) async {
    final game = await _mountStage(tester);
    game.zoomBoardCameraAt(
      oldFocalPoint: game.boardViewportRect!.center,
      newFocalPoint: game.boardViewportRect!.center,
      scaleFactor: 2,
    );
    expect(game.boardZoom, 2);
    var notifications = 0;
    void listener() => notifications += 1;
    game.cameraNotifier.addListener(listener);
    addTearDown(() => game.cameraNotifier.removeListener(listener));

    tester.view.physicalSize = const Size(360, 640);
    await tester.pump();
    final afterFirstFrame = notifications;
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(tester.takeException(), isNull);
    // All transform updates inside one layout pass coalesce to at most
    // one notification; a later post-frame viewport remeasure may add
    // one more, never one per intermediate layout.
    expect(afterFirstFrame, lessThanOrEqualTo(1));
    expect(notifications, lessThanOrEqualTo(2));
    expect(game.boardZoom, 2);
    expect(game.cameraNotifier.value.camera, game.boardCamera);
    expect(game.cameraNotifier.value.viewport, game.boardViewportRect);
  });

  testWidgets('replacing the game discards its camera and old callbacks', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    game.zoomBoardCameraAt(
      oldFocalPoint: game.boardViewportRect!.center,
      newFocalPoint: game.boardViewportRect!.center,
      scaleFactor: 2,
    );
    final oldZoom = game.boardZoom;
    final oldCenter = game.boardCellCenter(const GridPosition(4, 5));

    // Return to the map while a board pointer is still down (admitted):
    // its later movement must not drive the removed game's camera.
    final rect = _gameRect(tester);
    final held = await tester.startGesture(
      rect.topLeft + game.boardViewportRect!.center,
      pointer: 91,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('world-map-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await held.moveBy(const Offset(40, 0));
    await tester.pump();
    await held.up();
    await tester.pump();
    expect(game.boardZoom, oldZoom);
    expect(game.boardCellCenter(const GridPosition(4, 5)), oldCenter);

    // Re-entering battle mounts a fresh detector/recognizer: the first
    // hold of the new battle must open the inspector, not be misread as
    // a second finger by a disposed recognizer still holding pointer 91.
    await _startStage(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    final newGame =
        tester.widget<GameWidget>(find.bySubtype<GameWidget>()).game
            as OrionDefenseGame;
    for (var i = 0; i < 5 && newGame.boardViewportRect == null; i += 1) {
      await tester.pump();
    }
    expect(newGame.boardViewportRect, isNotNull);
    // The replacement battle starts fitted — it must not inherit the old
    // battle's centered 2x zoom (which could still pass the inspector
    // checks below).
    expect(newGame.boardZoom, 1);
    expect(find.byKey(const ValueKey('mission-board-fit')), findsNothing);
    const cell = GridPosition(4, 5);
    newGame.handleBoardTap(newGame.boardCellCenter(cell));
    newGame.placeTower(Character.haruto);
    newGame.update(0);
    newGame.processLifecycleEvents();

    final hold = await tester.startGesture(
      _globalFor(newGame, cell, _gameRect(tester)),
      pointer: 92,
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await tester.pump();
    expect(find.byType(TowerInspector), findsOneWidget);
    expect(newGame.snapshot.selectedTower?.position, cell);
    await hold.up();
    await tester.pump();
  });

  testWidgets('module draft opening mid-pan revokes the admitted gesture', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    const probeCell = GridPosition(4, 5);
    final rect = _gameRect(tester);
    final pan = await tester.startGesture(
      rect.topLeft + game.boardViewportRect!.center,
      pointer: 83,
    );
    await pan.moveBy(const Offset(30, 20));
    await tester.pump();
    final afterFirstPan = game.boardCellCenter(probeCell);
    final zoomAfterFirstPan = game.boardZoom;

    // The draft takes over mid-gesture (same snapshot-replacement seam
    // the signature-tip test above uses): further movement must not
    // pan or zoom the camera out from under the modal.
    game.stateNotifier.value = commandDeckSnapshot(
      pendingRunModuleOffer: RunModuleOffer(
        offerId: 1,
        draftNumber: 1,
        draftTotal: GameBalance.moduleDraftWaves.length,
        moduleIds: const [
          RunModuleId.heavyCaliber,
          RunModuleId.emergencySalvage,
          RunModuleId.cryoReservoir,
        ],
      ),
    );
    await tester.pump();
    await pan.moveBy(const Offset(60, 40));
    await tester.pump();
    expect(game.boardCellCenter(probeCell), afterFirstPan);
    expect(game.boardZoom, zoomAfterFirstPan);

    // Clearing the draft must not re-admit the SAME held pointer: the
    // revoked decision is retained until every pointer lifts.
    game.stateNotifier.value = commandDeckSnapshot();
    await tester.pump();
    await pan.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(game.boardCellCenter(probeCell), afterFirstPan);
    expect(game.boardZoom, zoomAfterFirstPan);
    await pan.up();
    await tester.pump();

    // A fresh pointer pans again.
    final fresh = await tester.startGesture(
      rect.topLeft + game.boardViewportRect!.center,
      pointer: 85,
    );
    await tester.pump();
    await fresh.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(
      game.boardCellCenter(probeCell).dx,
      closeTo(afterFirstPan.dx - 40, 0.5),
    );
    await fresh.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await _flushTapCountdown(tester);
  });

  testWidgets('blocked drift at fit does not select after the blocker clears', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(3, 4);
    final gesture = await tester.startGesture(
      _globalFor(game, cell, _gameRect(tester)),
      pointer: 86,
    );
    // A rolling tap: past tap slop (Flame's tap cancels) but settling
    // near the start, so the drifted-tap fallback keeps candidacy.
    await gesture.moveBy(const Offset(25, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump();

    // A blocking state takes over and the next update revokes admission;
    // clearing it must not resurrect the revoked sequence as a tap.
    game.stateNotifier.value = commandDeckSnapshot(
      pendingRunModuleOffer: RunModuleOffer(
        offerId: 1,
        draftNumber: 1,
        draftTotal: GameBalance.moduleDraftWaves.length,
        moduleIds: const [
          RunModuleId.heavyCaliber,
          RunModuleId.emergencySalvage,
          RunModuleId.cryoReservoir,
        ],
      ),
    );
    await tester.pump();
    await gesture.moveBy(const Offset(5, 0));
    await tester.pump();
    game.stateNotifier.value = commandDeckSnapshot();
    await tester.pump();
    await gesture.moveBy(const Offset(2, 0));
    await tester.pump();

    await gesture.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    await _flushTapCountdown(tester);
  });

  testWidgets('separate board release cannot cancel an active dock drag', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    // A buildable cell in column 0, so its left edge is the grid edge.
    GridPosition? edgeCell;
    GridPosition? dropCell;
    for (var row = 0; row < BoardLayout.rows; row++) {
      for (var column = 0; column < BoardLayout.columns; column++) {
        final candidate = GridPosition(column, row);
        if (!BoardLayout.isBuildableCell(
          candidate,
          pathCells: game.stage.pathCells,
        )) {
          continue;
        }
        edgeCell ??= column == 0 ? candidate : null;
        dropCell ??= column == 1 ? candidate : null;
      }
    }
    expect(edgeCell, isNotNull);
    expect(dropCell, isNotNull);
    final edge = edgeCell!;
    final drop = dropCell!;
    game.handleBoardTap(game.boardCellCenter(edge));
    await tester.pump();
    expect(game.snapshot.selectedCell, edge);
    final goldBefore = game.snapshot.gold;
    final cellWidth =
        game.boardCellCenter(GridPosition(1, edge.row)).dx -
        game.boardCellCenter(GridPosition(0, edge.row)).dx;
    final insideEdge =
        _globalFor(game, edge, _gameRect(tester)) -
        Offset(cellWidth / 2 - 4, 0);
    final outsideGrid =
        _globalFor(game, edge, _gameRect(tester)) -
        Offset(cellWidth / 2 + 4, 0);

    // Hold the dock card; just before its preview starts, a second
    // finger lands just inside the selected cell's left edge.
    final cardStart = tester.getCenter(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    final drag = await tester.startGesture(cardStart, pointer: 21);
    final boardFinger = await tester.startGesture(insideEdge, pointer: 22);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(game.hasTowerPlacementPreview, isTrue);

    // That finger lifts just outside the grid (still inside the game
    // surface): the release must not clear the selection or cancel the
    // preview out from under the held dock drag.
    await boardFinger.moveTo(outsideGrid);
    await tester.pump();
    await boardFinger.up();
    await tester.pump();
    expect(game.hasTowerPlacementPreview, isTrue);
    expect(game.snapshot.selectedCell, edge);

    // The held drag still deploys on a valid cell.
    await drag.moveTo(_globalFor(game, drop, _gameRect(tester)));
    await tester.pump();
    expect(game.placementPreview.cell, drop);
    expect(game.placementPreview.allowed, isTrue);
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.children.whereType<TowerComponent>(), hasLength(1));
    expect(
      game.snapshot.gold,
      goldBefore - GameBalance.towerStats(TowerType.laser, level: 1).cost,
    );
  });

  testWidgets('second-finger hold during a dock drag at fit selects nothing', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
    final cells = <GridPosition>[];
    for (var row = 0; row < BoardLayout.rows && cells.length < 2; row++) {
      for (var column = 0; column < BoardLayout.columns; column++) {
        final candidate = GridPosition(column, row);
        if (BoardLayout.isBuildableCell(
          candidate,
          pathCells: game.stage.pathCells,
        )) {
          cells.add(candidate);
          if (cells.length == 2) break;
        }
      }
    }
    expect(cells, hasLength(2));
    final holdCell = cells[0];
    final dropCell = cells[1];
    final goldBefore = game.snapshot.gold;

    // Drag from the idle persistent rail and keep that finger held.
    final cardStart = tester.getCenter(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    final drag = await tester.startGesture(cardStart, pointer: 23);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(game.hasTowerPlacementPreview, isTrue);
    expect(game.hasTowerPlacementDrag, isTrue);

    // A second finger holds a different open cell at fit: the hold must
    // not select it (which would swap the dock branch and unmount the
    // rail the live drag came from).
    final boardFinger = await tester.startGesture(
      _globalFor(game, holdCell, _gameRect(tester)),
      pointer: 24,
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(game.snapshot.selectedCell, isNull);
    expect(game.hasTowerPlacementPreview, isTrue);
    expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
    await boardFinger.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.hasTowerPlacementDrag, isTrue);

    // The held drag still deploys on a valid cell.
    await drag.moveTo(_globalFor(game, dropCell, _gameRect(tester)));
    await tester.pump();
    expect(game.placementPreview.cell, dropCell);
    expect(game.placementPreview.allowed, isTrue);
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.children.whereType<TowerComponent>(), hasLength(1));
    expect(
      game.snapshot.gold,
      goldBefore - GameBalance.towerStats(TowerType.laser, level: 1).cost,
    );
  });

  testWidgets('Fit is inert while a dock drag preview owns input', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    await _zoomViaPinch(tester, game);
    expect(find.byKey(const ValueKey('mission-board-fit')), findsOneWidget);
    // Select an empty cell so the dock shows placement cards, then hold
    // a card to begin the drag preview (pointer stays down throughout).
    game.handleBoardTap(game.boardCellCenter(const GridPosition(3, 3)));
    await tester.pump();
    final zoomBefore = game.boardZoom;
    final centerBefore = game.boardCellCenter(const GridPosition(4, 5));
    final cardStart = tester.getCenter(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    final drag = await tester.startGesture(cardStart, pointer: 84);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(game.hasTowerPlacementPreview, isTrue);

    // A second finger taps Fit mid-preview: the camera must not reset,
    // or the preview/release mapping would shift under the held drag.
    await tester.tap(find.byKey(const ValueKey('mission-board-fit')));
    await tester.pump();
    expect(game.boardZoom, zoomBefore);
    expect(game.boardCellCenter(const GridPosition(4, 5)), centerBefore);
    expect(game.hasTowerPlacementPreview, isTrue);

    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Once the preview releases, Fit works again.
    await tester.tap(find.byKey(const ValueKey('mission-board-fit')));
    await tester.pump();
    expect(game.boardZoom, 1);
  });

  testWidgets('wave starting mid-drag does not lock the camera', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    // Select an empty cell so the dock shows placement cards, then hold
    // a card to begin the drag preview (pointer stays down throughout).
    game.handleBoardTap(game.boardCellCenter(const GridPosition(3, 3)));
    await tester.pump();
    final cardStart = tester.getCenter(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    final drag = await tester.startGesture(cardStart, pointer: 86);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(game.hasTowerPlacementPreview, isTrue);

    // The auto-start countdown reaches zero mid-drag: the wave starts,
    // the rail's cards lose their drag recognizers, and no commit/cancel
    // ever reaches the page. The game cancels its own preview, so the
    // camera must not stay locked for the rest of the battle.
    game.startWave();
    await tester.pump();
    expect(game.hasTowerPlacementPreview, isFalse);
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final rect = _gameRect(tester);
    final center = rect.topLeft + game.boardViewportRect!.center;
    final first = await tester.startGesture(
      center - const Offset(40, 0),
      pointer: 87,
    );
    await tester.pump();
    final second = await tester.startGesture(
      center + const Offset(40, 0),
      pointer: 88,
    );
    await tester.pump();
    await first.moveTo(center - const Offset(100, 0));
    await second.moveTo(center + const Offset(100, 0));
    await tester.pump();
    expect(game.boardZoom, greaterThan(1.5));
    await first.up();
    await second.up();
    await tester.pump();
    await _flushTapCountdown(tester);
  });

  testWidgets('radial survives a camera tick and Fit tap, re-anchored', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const cell = GridPosition(4, 5);
    final fittedCenter = game.boardCellCenter(cell);
    await _zoomViaPinch(tester, game);
    game.handleBoardTap(game.boardCellCenter(cell));
    game.placeTower(Character.haruto);
    game.update(0);
    game.processLifecycleEvents();
    await _tapAtCell(tester, game, cell, pointer: 85);
    expect(game.snapshot.selectedTower?.position, cell);
    expect(find.byType(TowerRadialActions), findsOneWidget);
    final snapshotBefore = game.snapshot;
    final radialBefore = tester.getRect(find.byType(TowerRadialActions));

    // A presentation-only camera tick (viewport reclamp + notify, no
    // pan/pinch dismissal) must not publish a snapshot or lose the radial.
    game.setBoardViewport(game.boardViewportRect!.shift(const Offset(1, 0)));
    await tester.pump();
    await tester.pump();
    expect(identical(game.snapshot, snapshotBefore), isTrue);
    expect(find.byType(TowerRadialActions), findsOneWidget);
    expect(game.snapshot.selectedTower?.position, cell);

    // Fit resets only the camera: selection/radial survive with no new
    // snapshot, re-anchored on the member's fitted cell center.
    await tester.tap(find.byKey(const ValueKey('mission-board-fit')));
    await tester.pump();
    expect(game.boardZoom, 1);
    expect(identical(game.snapshot, snapshotBefore), isTrue);
    expect(game.snapshot.selectedTower?.position, cell);
    expect(find.byType(TowerRadialActions), findsOneWidget);
    final radialAfter = tester.getRect(find.byType(TowerRadialActions));
    expect(radialAfter, isNot(radialBefore));
    expect(radialAfter.center.dx, closeTo(fittedCenter.dx, 1.0));
    expect(
      (radialAfter.top - (fittedCenter.dy - 88)).abs(),
      lessThanOrEqualTo(1.0),
    );
    await _flushTapCountdown(tester);
  });

  testWidgets('cell guide callout follows zoom, unmounts off-view without '
      'a ghost ring, and remounts unacknowledged', (tester) async {
    final guideStore = InMemoryFirstMissionGuideStore(completed: false);
    final game = await _mountStage(tester, guideStore: guideStore);
    const bubble = ValueKey('first-mission-guide-callout-bubble');
    expect(firstMissionGuideBubbleKey, bubble);
    // The buildCell lesson points at board cell (2,2) on a fresh stage.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byKey(bubble), findsOneWidget);
    expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
    final bubbleBefore = tester.getRect(find.byKey(bubble));

    // Zoom in place through the real camera entry point: the visible
    // moving target keeps the bubble mounted (no opacity-zero frame).
    final center = game.boardViewportRect!.center;
    game.zoomBoardCameraAt(
      oldFocalPoint: center,
      newFocalPoint: center,
      scaleFactor: 1.5,
    );
    await tester.pump();
    expect(find.byKey(bubble), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Opacity && widget.opacity == 0,
      ),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byKey(bubble), findsOneWidget);
    expect(
      tester.getRect(find.byKey(bubble)),
      isNot(bubbleBefore),
      reason: 'the bubble must follow the moving board cell',
    );

    // Pan the guide cell fully out of the measured viewport: the callout
    // unmounts (no bubble, no connector ring at a fallback point) while
    // the lesson stays unacknowledged.
    game.panBoardCamera(const Offset(-500, -500));
    await tester.pump();
    expect(
      game.boardViewportContains(
        game.boardCellCenter(const GridPosition(2, 2)),
      ),
      isFalse,
    );
    expect(find.byKey(bubble), findsNothing);
    expect(find.text('Tap an empty cell to deploy here.'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(FirstMissionGuideCallout),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    expect(guideStore.completed, isFalse);

    // Pan back: the same lesson remounts by itself, still unacknowledged.
    game.panBoardCamera(const Offset(500, 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump();
    expect(
      game.boardViewportContains(
        game.boardCellCenter(const GridPosition(2, 2)),
      ),
      isTrue,
    );
    expect(find.byKey(bubble), findsOneWidget);
    expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
    expect(guideStore.completed, isFalse);
  });

  testWidgets('signature tip follows zoom, unmounts off-view without a '
      'ghost ring, and remounts unacknowledged', (tester) async {
    final guideStore = InMemoryFirstMissionGuideStore(completed: true);
    final game = await _mountStage(tester, guideStore: guideStore);
    const bubble = ValueKey('first-mission-guide-callout-bubble');
    const copy = 'Signature ready. Upgrade this member to tier 3 to apply it.';
    const tipCell = GridPosition(2, 2);

    // The idle signature tip points at the qualifying tier-2 member's
    // board cell (no selection, affordable tier-3 step, unseen tip).
    game.stateNotifier.value = commandDeckSnapshot(
      gold: 500,
      placedTowers: const [
        PlacedTower(
          id: 1,
          character: Character.haruto,
          position: tipCell,
          level: 2,
        ),
      ],
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byKey(bubble), findsOneWidget);
    expect(find.text(copy), findsOneWidget);
    final bubbleBefore = tester.getRect(find.byKey(bubble));

    // Zoom in place: the visible moving cell keeps the tip mounted and
    // the bubble follows it, with no opacity-zero intermediate frame.
    final center = game.boardViewportRect!.center;
    game.zoomBoardCameraAt(
      oldFocalPoint: center,
      newFocalPoint: center,
      scaleFactor: 1.5,
    );
    await tester.pump();
    expect(find.byKey(bubble), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Opacity && widget.opacity == 0,
      ),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byKey(bubble), findsOneWidget);
    expect(
      tester.getRect(find.byKey(bubble)),
      isNot(bubbleBefore),
      reason: 'the tip bubble must follow the moving board cell',
    );

    // Pan the tip cell fully out of the measured viewport: the tip
    // unmounts (no bubble, no connector ring) and stays unacknowledged.
    game.panBoardCamera(const Offset(-500, -500));
    await tester.pump();
    expect(game.boardViewportContains(game.boardCellCenter(tipCell)), isFalse);
    expect(find.byKey(bubble), findsNothing);
    expect(find.text(copy), findsNothing);
    expect(
      find.descendant(
        of: find.byType(ContextualTipCallout),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    expect(guideStore.seenTips, isNot(contains(ContextualTip.signature)));

    // Pan back: the same tip remounts by itself, still unacknowledged.
    game.panBoardCamera(const Offset(500, 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump();
    expect(game.boardViewportContains(game.boardCellCenter(tipCell)), isTrue);
    expect(find.byKey(bubble), findsOneWidget);
    expect(find.text(copy), findsOneWidget);
    expect(guideStore.seenTips, isNot(contains(ContextualTip.signature)));
  });

  testWidgets('camera ticks never revive or extend an expired toast', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const feedback = 'Toast expiry probe.';
    game.overrideFeedback(feedback);
    await tester.pump();
    expect(find.text(feedback), findsOneWidget);
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);

    // Let the toast expire on its own timer (2400ms), then move the camera
    // with real pinch + pan pointers. The stable snapshot still carries
    // the same feedback string, but no snapshot rebuild may re-accept it:
    // a camera tick must never rebuild the toast (its didUpdateWidget
    // treats every non-null feedback as a fresh event).
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(feedback), findsNothing);
    expect(game.snapshot.feedback, feedback);

    await _zoomViaPinch(tester, game);
    expect(find.byKey(const ValueKey('mission-board-fit')), findsOneWidget);
    final rect = _gameRect(tester);
    final pan = await tester.startGesture(
      rect.topLeft + game.boardViewportRect!.center,
      pointer: 95,
    );
    await pan.moveBy(const Offset(40, -20));
    await tester.pump();
    await pan.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(game.snapshot.selectedTower, isNull);
    expect(find.text(feedback), findsNothing);
    expect(find.byKey(const ValueKey('command-toast')), findsNothing);

    // A visible toast's expiry is not extended by camera ticks either:
    // raise a fresh event, tick the camera halfway through its window,
    // and it still expires on the original schedule.
    game.overrideFeedback(feedback);
    await tester.pump();
    expect(find.text(feedback), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    game.panBoardCamera(const Offset(-40, 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text(feedback),
      findsNothing,
      reason: 'the camera tick must not restart the toast timer',
    );
  });

  testWidgets('real-pointer zoom pan deploy then Fit resets exactly', (
    tester,
  ) async {
    final game = await _mountStage(tester);
    const fittedCell = GridPosition(4, 5);
    final fittedCenter = game.boardCellCenter(fittedCell);
    final fittedZoom = game.boardZoom;
    expect(fittedZoom, 1);
    expect(find.byKey(const ValueKey('mission-board-fit')), findsNothing);

    await _zoomViaPinch(tester, game);
    expect(find.byKey(const ValueKey('mission-board-fit')), findsOneWidget);

    // One-finger pan at zoom (no selection follows from the release).
    // Prove the pan actually landed: the camera pan offset and a board
    // cell's canvas center both move by the gesture delta.
    final panBefore = game.boardCamera.pan;
    final centerBefore = game.boardCellCenter(fittedCell);
    final rect = _gameRect(tester);
    final pan = await tester.startGesture(
      rect.topLeft + game.boardViewportRect!.center,
      pointer: 96,
    );
    await pan.moveBy(const Offset(30, 20));
    await tester.pump();
    await pan.up();
    await tester.pump();
    expect(game.snapshot.selectedCell, isNull);
    expect(
      game.boardCamera.pan.dx,
      closeTo(panBefore.dx + 30, 1.0),
      reason: 'the pan gesture must move the camera pan offset',
    );
    expect(game.boardCamera.pan.dy, closeTo(panBefore.dy + 20, 1.0));
    final centerAfterPan = game.boardCellCenter(fittedCell);
    expect(centerAfterPan.dx, closeTo(centerBefore.dx + 30, 1.0));
    expect(centerAfterPan.dy, closeTo(centerBefore.dy + 20, 1.0));

    // Deploy at zoom on a visible buildable cell via a real tap + card.
    final visibleCells = [
      for (var row = 0; row < BoardLayout.rows; row++)
        for (var column = 0; column < BoardLayout.columns; column++)
          if (BoardLayout.isBuildableCell(
                GridPosition(column, row),
                pathCells: game.stage.pathCells,
              ) &&
              game.boardViewportContains(
                game.boardCellCenter(GridPosition(column, row)),
              ))
            GridPosition(column, row),
    ];
    expect(visibleCells, isNotEmpty);
    final target = visibleCells.first;
    final goldBefore = game.snapshot.gold;
    await _tapAtCell(tester, game, target, pointer: 97);
    expect(game.snapshot.selectedCell, target);
    await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
    await tester.pump();
    expect(game.snapshot.placedTowers.single.position, target);
    expect(
      game.snapshot.gold,
      goldBefore - GameBalance.towerStats(TowerType.laser, level: 1).cost,
    );

    // Fit returns exactly to the fitted view; the deployment survives.
    await tester.tap(find.byKey(const ValueKey('mission-board-fit')));
    await tester.pump();
    expect(game.boardZoom, 1);
    expect(game.boardCellCenter(fittedCell), fittedCenter);
    expect(game.snapshot.placedTowers.single.position, target);
    expect(find.byKey(const ValueKey('mission-board-fit')), findsNothing);
    await _flushTapCountdown(tester);
  });
}
