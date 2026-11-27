import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Diagnostic fixture for the fix-round-4 investigation of the run-I record
/// (task-4 report): under emulated touch input, Haruto's upgrade radial
/// reportedly never reopened after the first "Modules" chip appeared (17
/// attempts) while Mio's opened twice and the pre-module radial opened
/// first-tap. This fixture drives the real page + game selection pipeline at
/// the app's own anchor point (`boardCellCenter`, the exact value the page
/// passes to the radial layout) and holds the tap point constant while the
/// acquired-Modules chip is added at the snapshot layer — the same state run
/// I's blocked screenshots show. A state-dependent radial suppression would
/// reproduce here deterministically.
///
/// Note on scope: the Flame game loop does not run under the widget-test
/// scheduler, so waves cannot be simulated here; the "Modules" chip state is
/// exercised via the snapshot field exactly as the repo's snapshot-injection
/// convention does elsewhere. This fixture is a diagnostic, not an acceptance
/// playthrough.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Boots the real page, starts Ember Road, and returns the live game in
  /// the wave-1 build phase.
  Future<OrionDefenseGame> bootStage(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    OrionDefenseGame? game;
    await tester.pumpWidget(
      MaterialApp(
        home: OrionGamePage(
          startOnWorldMap: true,
          onGameCreated: (created) => game = created,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mapFinder = find.text('Ember');
    await tester.ensureVisible(mapFinder);
    await tester.tap(mapFinder);
    await tester.pumpAndSettle();
    final startFinder = find.byTooltip('Start Mission');
    expect(startFinder, findsOneWidget);
    await tester.tap(startFinder);
    // The mounted game keeps a live ticker that never settles; fixed pumps.
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(game!.snapshot.phase, GamePhase.build);
    return game!;
  }

  Future<void> dismissGuidance(WidgetTester tester) async {
    for (final label in ['Skip tutorial', 'Got it']) {
      final finder = find.text(label);
      if (tester.any(finder)) {
        await tester.tap(finder.first);
        await tester.pump();
      }
    }
  }

  /// Deploys [character] at [cell] through the game's own selection and
  /// placement pipeline, anchored at the app-computed cell center.
  Future<void> deployMember(
    WidgetTester tester,
    OrionDefenseGame game,
    Character character,
    GridPosition cell,
  ) async {
    expect(
      BoardLayout.isBuildableCell(cell),
      isTrue,
      reason: 'fixture cell $cell must be buildable',
    );
    game.handleBoardTap(game.boardCellCenter(cell));
    await tester.pump();
    game.placeTower(character);
    await tester.pump();
    expect(
      game.snapshot.placedTowers.where((tower) => tower.character == character),
      isNotEmpty,
      reason: '$character must be deployed at $cell',
    );
  }

  /// Selects whatever occupies [cell] at the app's own anchor point.
  Future<void> selectCell(
    WidgetTester tester,
    OrionDefenseGame game,
    GridPosition cell,
  ) async {
    game.handleBoardTap(game.boardCellCenter(cell));
    await tester.pump();
  }

  testWidgets(
    'upgrade radial opens via coordinate tap before and after the '
    'acquired-Modules chip appears (same anchor, same phase)',
    (tester) async {
      final game = await bootStage(tester);
      await dismissGuidance(tester);

      // One member so the starting gold also affords the tier-2 upgrade
      // (150 - 80 = 70).
      const mioCell = GridPosition(5, 7);
      await deployMember(tester, game, Character.mio, mioCell);
      game.handleBoardTap(Offset.zero);
      await tester.pump();
      expect(game.snapshot.selectedTower, isNull);
      expect(game.snapshot.selectedCell, isNull);

      // Pre-module state: a coordinate tap at the anchor opens the radial.
      await selectCell(tester, game, mioCell);
      expect(
        game.snapshot.selectedTower?.character,
        Character.mio,
        reason: 'tap at the app anchor must select the member pre-module',
      );
      expect(
        find.byTooltip('Inspect member'),
        findsOneWidget,
        reason: 'pre-module radial must open at the app anchor',
      );

      // Close it the way the acceptance run did (tap empty board space) and
      // re-open: the same anchor still works before any module exists.
      game.handleBoardTap(Offset.zero);
      await tester.pump();
      expect(game.snapshot.selectedTower, isNull);
      expect(find.byTooltip('Inspect member'), findsNothing);
      await selectCell(tester, game, mioCell);
      expect(find.byTooltip('Inspect member'), findsOneWidget);

      // Same selection flow, now with the acquired-Modules chip present —
      // the state run I's blocked screenshots show ("Modules 1" chip, build
      // phase, member cell ring on). Snapshot-layer injection mirrors the
      // repo's established snapshot fixture convention.
      final withModule = game.stateNotifier.value;
      game.stateNotifier.value = GameSnapshot(
        phase: withModule.phase,
        gold: withModule.gold,
        baseHealth: withModule.baseHealth,
        startingBaseHealth: withModule.startingBaseHealth,
        waveNumber: 3,
        missionWaveTotal: withModule.missionWaveTotal,
        wavesCleared: 2,
        stageId: withModule.stageId,
        stageName: withModule.stageName,
        stageLabel: withModule.stageLabel,
        unlockedTowerTypes: withModule.unlockedTowerTypes,
        squad: withModule.squad,
        squadLevels: withModule.squadLevels,
        stageModifiers: withModule.stageModifiers,
        nextWavePreview: withModule.nextWavePreview,
        selectedCell: withModule.selectedCell,
        selectedTower: withModule.selectedTower,
        feedback: withModule.feedback,
        isPaused: withModule.isPaused,
        speedMultiplier: withModule.speedMultiplier,
        autoStartEnabled: withModule.autoStartEnabled,
        autoStartCountdownRemaining: withModule.autoStartCountdownRemaining,
        acquiredRunModules: const [RunModuleId.longSight],
        selectedTowerStats: withModule.selectedTowerStats,
      );
      await tester.pump();
      expect(
        find.textContaining('Modules'),
        findsWidgets,
        reason: 'fixture precondition: the Modules chip must be visible',
      );
      expect(
        find.byTooltip('Inspect member'),
        findsOneWidget,
        reason: 'the acquired-Modules chip must not suppress the radial '
            'while the member stays selected',
      );

      // Re-tapping the same member under the chip keeps the radial.
      await selectCell(tester, game, mioCell);
      expect(find.byTooltip('Inspect member'), findsOneWidget);
    },
  );

  testWidgets(
    'a tap one cell off the member reproduces the run-I signature: '
    'selection ring visible, no radial',
    (tester) async {
      final game = await bootStage(tester);
      await dismissGuidance(tester);

      const mioCell = GridPosition(5, 7);
      const neighborCell = GridPosition(5, 8);
      await deployMember(tester, game, Character.mio, mioCell);
      game.handleBoardTap(Offset.zero);
      await tester.pump();
      expect(BoardLayout.isBuildableCell(neighborCell), isTrue);

      // A tap drifted one cell down from the member's anchor lands on the
      // neighbouring cell: the board selection ring renders there, but no
      // member is selected and no radial appears — the exact combination the
      // run-I blocked screenshots show (ring on, radial absent).
      game.handleBoardTap(game.boardCellCenter(neighborCell));
      await tester.pump();
      expect(
        game.snapshot.selectedTower,
        isNull,
        reason: 'a drifted tap selects only the neighbouring cell',
      );
      expect(
        game.snapshot.selectedCell,
        neighborCell,
        reason: 'the neighbouring cell selection ring is what renders',
      );
      expect(
        find.byTooltip('Inspect member'),
        findsNothing,
        reason: 'no radial for an empty-cell selection — the run-I signature',
      );
    },
  );

  testWidgets(
    'member upgrade via the radial lands at the same anchor the chips '
    'cannot move (real selection, real upgrade)',
    (tester) async {
      final game = await bootStage(tester);
      await dismissGuidance(tester);

      // One Haruto so starting gold affords tier 2 (150 - 50 = 100 >= 70).
      const harutoCell = GridPosition(4, 2);
      await deployMember(tester, game, Character.haruto, harutoCell);
      game.handleBoardTap(Offset.zero);
      await tester.pump();

      await selectCell(tester, game, harutoCell);
      expect(find.byTooltip('Inspect member'), findsOneWidget);
      final upgradeFinder = find.byTooltip(RegExp(r'^Upgrade \d+$'));
      expect(upgradeFinder, findsOneWidget);
      await tester.tap(upgradeFinder);
      await tester.pump();
      expect(
        game.snapshot.selectedTower?.level,
        2,
        reason: 'tier-2 upgrade via the radial must land',
      );

      // The upgrade kept the member selected: the radial surface is still
      // mounted for the tier-3 step.
      expect(find.byTooltip('Inspect member'), findsOneWidget);
      expect(find.byTooltip('Max level'), findsNothing);
      expect(find.byTooltip(RegExp(r'^Upgrade \d+$')), findsOneWidget);
    },
  );
}
