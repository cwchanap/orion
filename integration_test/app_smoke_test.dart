import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:orion/game/feedback/feedback_preferences.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/module_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/main.dart';

import '../test/support/orion_finders.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('deploys the starter squad and starts a wave', (tester) async {
    await tester.runAsync(() async {
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesFeedbackPreferencesStore(
        preferences: preferences,
      );
      // Capture the user's real feedback preferences so they can be
      // restored after the test overwrites them with the disabled set.
      final originalPreferences = await store.load();
      addTearDown(() => store.save(originalPreferences));
      // All three channels stay silent: music that actually plays leaves a
      // ticking audioplayers position updater at tree teardown, which the
      // integration binding reports as a still-running animation.
      await store.save(
        const FeedbackPreferences(
          soundEffectsEnabled: false,
          hapticsEnabled: false,
          musicEnabled: false,
        ),
      );
      // Pinned to English: the app otherwise follows the device language, and
      // every finder below is an English string.
      await tester.pumpWidget(const OrionApp(initialLanguage: AppLanguage.en));
    });

    await _pumpUntil(tester, () => tester.any(findOrionTooltip('Routes')));
    await tester.tap(findOrionTooltip('Routes'));

    // 1. Patrol Map is showing with Ember Road selected.
    await _pumpUntil(tester, () => tester.any(find.text('MAP')));
    expect(
      find.byKey(const ValueKey('sector-stage-outpost-alpha')),
      findsOneWidget,
    );

    // 2. Enter the first stage: select Ember Road's node, then Deploy opens
    //    its briefing (scene 1b); its launch action is "Start Mission", and
    //    Dismiss must return to the map without launching.
    await _deployFromMap(tester);
    // The launch action renders "DEPLOY" (artboard 1b); its Tooltip and
    // Semantics label keep the readable "Start Mission" copy.
    await _pumpUntil(
      tester,
      () => tester.any(findOrionTooltip('Start Mission')),
    );
    // The briefing is a full-height modal sheet (scene 1b): its entrance
    // animation only advances with real frames, and until it settles the
    // bottom action row is still below the screen edge. Let it finish in
    // real time before tapping near-sheet-bottom controls.
    await _settleSheetEntrance(tester);
    expect(find.bySemanticsLabel('Ember Road'), findsOneWidget);
    expect(find.bySemanticsLabel('Standard Conditions'), findsOneWidget);
    expect(find.text('No environmental modifiers'), findsOneWidget);
    await tester.ensureVisible(findOrionTooltip('Dismiss'));
    await tester.pump();
    await tester.tap(findOrionTooltip('Dismiss'));
    // The modal sheet slides out over an animation window during which the
    // map is already visible beneath it; wait for the sheet to leave too.
    await _pumpUntil(
      tester,
      () =>
          tester.any(find.text('MAP')) &&
          !tester.any(findOrionTooltip('Start Mission')),
    );
    expect(
      find.byKey(const ValueKey('sector-stage-outpost-alpha')),
      findsOneWidget,
    );

    // 3. Re-enter and start for real.
    await _deployFromMap(tester);
    await _pumpUntil(
      tester,
      () => tester.any(findOrionTooltip('Start Mission')),
    );
    await _settleSheetEntrance(tester);
    await tester.ensureVisible(findOrionTooltip('Start Mission'));
    await tester.pump();
    await tester.tap(findOrionTooltip('Start Mission'));
    // The phase chip displays caps copy ("BUILD"); the readable label rides
    // on its Semantics ("Outpost Alpha. Wave 1 of 8, Build").
    await _pumpUntil(tester, () => tester.any(find.text('BUILD')));
    expect(find.text('BUILD'), findsOneWidget);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);
    await _pumpUntil(tester, () {
      final game =
          (tester.state(find.bySubtype<GameWidget>())
                  as GameWidgetState<OrionDefenseGame>)
              .currentGame;
      return game.isAttached &&
          game.children.whereType<MultiTapDispatcher>().isNotEmpty;
    });
    await tester.pump();
    final game =
        (tester.state(find.bySubtype<GameWidget>())
                as GameWidgetState<OrionDefenseGame>)
            .currentGame;
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('New wave preview available')),
      findsOneWidget,
    );
    // The mission HUD is driven by real GameSession snapshots: its Gold
    // label must equal the campaign-adjusted starting gold, not canned data.
    expect(find.byKey(const ValueKey('mission-status-hud')), findsOneWidget);
    expect(
      find.bySemanticsLabel('Gold ${GameBalance.startingGold}'),
      findsOneWidget,
    );

    final startingGold = GameBalance.startingGold;
    final harutoCost = GameBalance.towerStats(
      Character.haruto.style,
      level: 1,
    ).cost;
    final mioCost = GameBalance.towerStats(Character.mio.style, level: 1).cost;

    // 4. Tap the center of a known buildable cell to open the tower picker.
    //    Cell (0,0) is never on the enemy path (see BoardLayout.pathCells)
    //    and is a former regression guard: the interactive top-flow controls
    //    once consumed taps over the top board rows, so this tap proves the
    //    command-deck overlay keeps row 0 tappable.
    //    cellCenter is recomputed inside the action closure on each retry so a
    //    mid-loop resize (e.g. async board layout settling) can't tap a stale
    //    coordinate.
    const targetCell = GridPosition(0, 0);
    await _tapUntil(
      tester,
      () => tester.tapAt(_cellCenter(tester, targetCell)),
      () => tester.any(find.byKey(const ValueKey('command-dock-build'))),
      timeoutMessage:
          'Tapping buildable cell (0,0) did not open the tower '
          'picker within the timeout.',
    );

    // 5. Deploy Haruto via TAP — tap placement must keep working
    //    alongside the drag path; gold decreases and the picker closes.
    await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
    await _pumpUntil(
      tester,
      () =>
          tester.any(
            find.bySemanticsLabel('Gold ${startingGold - harutoCost}'),
          ) &&
          !tester.any(find.byKey(const ValueKey('command-dock-build'))),
    );
    expect(
      find.bySemanticsLabel('Gold ${startingGold - harutoCost}'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('command-dock-build')), findsNothing);
    expect(game.stateNotifier.value.deployedCharacters, {Character.haruto});

    // 6. Tap the top-RIGHT buildable cell (7,0) to verify the scanner overlay
    //    does not swallow taps on the upper-right board area. Cell (7,0) is
    //    buildable (not on the enemy path) and sits directly beneath where
    //    the collapsed scanner is positioned on short viewports: taps that
    //    land on a buildable cell are forwarded to the game by the scanner's
    //    tap arbiter, so this tap reaches the cell and switches the dock to
    //    the build rail.
    const topRightCell = GridPosition(7, 0);
    await _tapUntil(
      tester,
      () => tester.tapAt(_cellCenter(tester, topRightCell)),
      () => tester.any(find.byKey(const ValueKey('command-dock-build'))),
      timeoutMessage:
          'Tapping buildable cell (7,0) did not open the tower '
          'picker within the timeout. The scanner overlay may be '
          'intercepting taps on the upper-right board area.',
    );

    // Haruto is already deployed and cannot be placed a second time.
    await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
    await tester.pump();
    expect(game.stateNotifier.value.deployedCharacters, {Character.haruto});
    expect(game.stateNotifier.value.placedTowers, hasLength(1));
    expect(
      find.bySemanticsLabel('Gold ${startingGold - harutoCost}'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);

    // 6b. Long-press drag from the build rail with an OFF-BOARD release must
    //     cancel (scene 1e wiring): the DROP TO DEPLOY preview appears while
    //     airborne, but releasing over a non-board point places nothing and
    //     spends nothing — the no-fallback contract.
    await _dragMioCard(tester, dropPoint: _pointAboveBoard(tester));
    expect(find.text('DROP TO DEPLOY'), findsNothing);
    expect(
      find.bySemanticsLabel('Gold ${startingGold - harutoCost}'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);

    // 6c. A valid long-press drag/drop onto the selected buildable cell
    //     (7,0) deploys Mio EXACTLY ONCE: gold drops by exactly her cost
    //     and the successful placement clears the selection, leaving the
    //     build rail.
    await _dragMioCard(tester, dropPoint: _cellCenter(tester, topRightCell));
    expect(find.text('DROP TO DEPLOY'), findsNothing);
    await _pumpUntil(
      tester,
      () => tester.any(
        find.bySemanticsLabel('Gold ${startingGold - harutoCost - mioCost}'),
      ),
    );
    expect(
      find.bySemanticsLabel('Gold ${startingGold - harutoCost - mioCost}'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('command-dock-build')), findsNothing);
    expect(game.stateNotifier.value.deployedCharacters, {
      Character.haruto,
      Character.mio,
    });
    expect(game.stateNotifier.value.placedTowers, hasLength(2));
    expect(
      game.stateNotifier.value.placedTowers
          .singleWhere((tower) => tower.character == Character.mio)
          .position,
      topRightCell,
    );

    // 6d. Deselect the cell so the idle dock restores the pacing controls.
    //     Nothing interactive then hovers over board row 1, so every buildable
    //     cell there must be tappable. Speed selection stays live in the build
    //     phase while no cell or tower is selected.
    await _tapUntil(
      tester,
      () => tester.tapAt(_pointAboveBoard(tester)),
      () => tester.any(find.byKey(const ValueKey('command-dock-idle'))),
      timeoutMessage:
          'Could not dismiss the build rail to restore the idle dock.',
    );
    expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
    // Speed is one cycling button (1x -> 2x -> 3x -> 1x), not segments: tap
    // it once per step and confirm the multiplier lands on the live game.
    await tester.tap(findOrionTooltip('Game speed'));
    await _pumpUntil(tester, () => game.speedMultiplier == 2);
    await tester.pump();
    await tester.tap(findOrionTooltip('Game speed'));
    await _pumpUntil(tester, () => game.speedMultiplier == 3);
    await tester.pump();
    await tester.tap(findOrionTooltip('Game speed'));
    await _pumpUntil(tester, () => game.speedMultiplier == 1);
    await tester.pump();
    for (final cell in const [
      GridPosition(4, 1),
      GridPosition(5, 1),
      GridPosition(6, 1),
      GridPosition(7, 1),
    ]) {
      // Deselect first so every probe starts from the idle dock.
      await tester.tapAt(_pointAboveBoard(tester));
      await tester.pump(const Duration(milliseconds: 150));
      await _tapUntil(
        tester,
        () => tester.tapAt(_cellCenter(tester, cell)),
        () => tester.any(find.byKey(const ValueKey('command-dock-build'))),
        timeoutMessage:
            'Tapping buildable cell $cell did not open the tower picker '
            'within the timeout.',
      );
    }

    // 6e. Bottom-left buildable cell (0,11): the lower board must stay
    //     reachable past the bottom chrome. Deselect first so the idle dock
    //     (whose dead space forwards board taps) is active, not the build
    //     rail whose tower cards would consume the tap.
    await tester.tapAt(_pointAboveBoard(tester));
    await tester.pump(const Duration(milliseconds: 150));
    await _tapUntil(
      tester,
      () => tester.tapAt(_cellCenter(tester, const GridPosition(0, 11))),
      () => tester.any(find.byKey(const ValueKey('command-dock-build'))),
      timeoutMessage:
          'Tapping buildable cell (0,11) did not open the tower picker '
          'within the timeout.',
    );

    // 7. Dismiss the cell selection by tapping outside the board so the idle
    //    dock (with Start Wave) returns.
    await _tapUntil(
      tester,
      () => tester.tapAt(_pointAboveBoard(tester)),
      () => !tester.any(find.byKey(const ValueKey('command-dock-build'))),
      timeoutMessage:
          'Could not dismiss the build rail to return to the idle dock.',
    );

    // 8. Select the placed Haruto: tapping his cell opens the radial tower
    //    actions (artboard 1d); Inspect opens the tower inspector, and a
    //    targeting change hits the real game session.
    await _tapUntil(
      tester,
      () => tester.tapAt(_cellCenter(tester, targetCell)),
      () => tester.any(findOrionTooltip('Inspect member')),
      timeoutMessage:
          'Tapping the placed tower at (0,0) did not open the radial '
          'tower actions within the timeout.',
    );
    await tester.tap(findOrionTooltip('Inspect member'));
    await _pumpUntil(
      tester,
      () => tester.any(find.byKey(const ValueKey('tower-inspector'))),
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('tower-target-strongest')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tower-target-strongest')));
    await _pumpUntil(
      tester,
      () =>
          game.stateNotifier.value.selectedTower?.targetingMode ==
          TowerTargetingMode.strongest,
    );

    // 9. Close the inspector, then deselect the tower so the idle dock's
    //    pacing controls are unobstructed; toggle auto-start on and off.
    await tester.tap(findOrionTooltip('Close inspector'));
    await _pumpUntil(
      tester,
      () => !tester.any(find.byKey(const ValueKey('tower-inspector'))),
    );
    await _tapUntil(
      tester,
      () => tester.tapAt(_pointAboveBoard(tester)),
      () =>
          tester.any(find.byKey(const ValueKey('command-dock-idle'))) &&
          game.stateNotifier.value.selectedTower == null,
      timeoutMessage: 'Could not deselect the tower after inspection.',
    );
    await tester.tap(findOrionTooltip('Auto-start waves'));
    await _pumpUntil(tester, () => game.autoStartEnabled);
    await tester.pump();
    await tester.tap(findOrionTooltip('Auto-start waves'));
    await _pumpUntil(tester, () => !game.autoStartEnabled);
    await tester.pump();

    // 10. Open and close the next-wave scanner. Expanded is now the
    //     full-screen scene 1c; it closes via its own collapse button.
    await tester.tap(find.byKey(const ValueKey('next-wave-scanner-collapsed')));
    await _pumpUntil(
      tester,
      () =>
          tester.any(find.byKey(const ValueKey('next-wave-scanner-expanded'))),
    );
    await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
    await _pumpUntil(
      tester,
      () =>
          !tester.any(find.byKey(const ValueKey('next-wave-scanner-expanded'))),
    );
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );

    // 11. Run one wave at 3x: the phase chip flips from Build to Wave
    //     Active, pause/resume both hit the live loop, and the wave clears
    //     back into the build phase (two towers cannot lose wave 1: eight
    //     leaking drones deal at most 8 of 20 base damage).
    await tester.tap(findOrionTooltip('Game speed'));
    await tester.pump();
    await tester.tap(findOrionTooltip('Game speed'));
    await _pumpUntil(tester, () => game.speedMultiplier == 3);
    await tester.pump();
    await tester.tap(findOrionTooltip('Start Wave'));
    await _pumpUntil(tester, () => tester.any(find.text('WAVE ACTIVE')));
    expect(find.text('WAVE ACTIVE'), findsOneWidget);
    expect(find.text('BUILD'), findsNothing);
    expect(find.textContaining('Environment:'), findsNothing);
    await _tapUntil(
      tester,
      () => tester.tap(findOrionTooltip('Pause')),
      () => game.isPaused,
      timeoutMessage: 'Tapping Pause did not pause the active wave.',
    );
    expect(findOrionTooltip('Resume'), findsOneWidget);
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.tap(findOrionTooltip('Resume'));
    await _pumpUntil(tester, () => !game.isPaused);
    // The tap flips the game field synchronously, but the HUD label only
    // updates on the next rendered frame.
    await tester.pump();
    expect(find.text('PAUSED'), findsNothing);
    expect(find.text('WAVE ACTIVE'), findsOneWidget);
    await _runUntil(
      tester,
      () =>
          game.stateNotifier.value.phase == GamePhase.build ||
          game.stateNotifier.value.isEnded,
    );
    await _takeFirstDraftOffer(tester, game);

    // 12. Return to the map while the mission is in its build phase — the
    //     only phase where the Patrol Map action is enabled.
    await _tapUntil(
      tester,
      () => tester.tap(find.byKey(const ValueKey('world-map-action'))),
      () => tester.any(find.text('MAP')),
      timeoutMessage:
          'Tapping the Patrol Map action in the build phase did not return '
          'to the patrol map.',
    );
    expect(
      find.byKey(const ValueKey('sector-stage-outpost-alpha')),
      findsOneWidget,
    );

    // 13. Camp: open from the bottom nav and verify the fresh profile owns
    //     the two starters. The app always embeds Camp in the menu shell,
    //     so the standalone header's recruited-count chip never renders —
    //     the roster state is asserted on the cards' semantics. Haruto and
    //     Mio close the roster order and the grid builds lazily, so scroll
    //     their cards into view before asserting.
    await tester.tap(findOrionTooltip('Camp'));
    await _pumpUntil(
      tester,
      () => tester.any(find.byKey(const ValueKey('camp-card-hikari'))),
    );
    // The grid is the only Camp scrollable; the shell's tab bar scrollview
    // must not receive the drag. Card labels merge with their inner text in
    // the semantics tree, so match the authored label as the leading run.
    final rosterScrollable = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('camp-card-haruto')),
      250,
      scrollable: rosterScrollable,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('camp-card-mio')),
      250,
      scrollable: rosterScrollable,
    );
    expect(
      find.bySemanticsLabel(RegExp('^Haruto, rank E, level 1, squad member')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('^Mio, rank E, level 1, squad member')),
      findsOneWidget,
    );
    await tester.tap(findOrionTooltip('Patrol Map'));
    await _pumpUntil(tester, () => tester.any(find.text('MAP')));

    // 14. Mission Report representative action path: run a fresh defense
    //     with no towers, let leaked waves extinguish the Hearth, and
    //     return to the map from the loss report.
    await _deployFromMap(tester);
    await _pumpUntil(
      tester,
      () => tester.any(findOrionTooltip('Start Mission')),
    );
    await _settleSheetEntrance(tester);
    await tester.ensureVisible(findOrionTooltip('Start Mission'));
    await tester.pump();
    await tester.tap(findOrionTooltip('Start Mission'));
    await _pumpUntil(tester, () => tester.any(find.text('BUILD')));
    await _pumpUntil(tester, () {
      final lossRunGame =
          (tester.state(find.bySubtype<GameWidget>())
                  as GameWidgetState<OrionDefenseGame>)
              .currentGame;
      return lossRunGame.isAttached &&
          lossRunGame.children.whereType<MultiTapDispatcher>().isNotEmpty;
    });
    final lossRunGame =
        (tester.state(find.bySubtype<GameWidget>())
                as GameWidgetState<OrionDefenseGame>)
            .currentGame;
    await tester.tap(findOrionTooltip('Game speed'));
    await tester.pump();
    await tester.tap(findOrionTooltip('Game speed'));
    await _pumpUntil(tester, () => lossRunGame.speedMultiplier == 3);
    await tester.pump();

    // Each wave leaks damage and each wave clear interrupts with a Field
    // Module draft; take the first offer and keep starting waves — every
    // enemy leaks with no towers up, so the Hearth (20 hp) is destroyed
    // within a few waves and the loss report appears.
    await tester.tap(findOrionTooltip('Start Wave'));
    await _pumpUntil(tester, () => tester.any(find.text('WAVE ACTIVE')));
    while (!lossRunGame.stateNotifier.value.isEnded) {
      await _runUntil(
        tester,
        () =>
            lossRunGame.stateNotifier.value.phase == GamePhase.build ||
            lossRunGame.stateNotifier.value.isEnded,
      );
      if (lossRunGame.stateNotifier.value.isEnded) {
        break;
      }
      await _takeFirstDraftOffer(tester, lossRunGame);
      await tester.tap(findOrionTooltip('Start Wave'));
      await _pumpUntil(tester, () => tester.any(find.text('WAVE ACTIVE')));
    }
    expect(lossRunGame.stateNotifier.value.phase, GamePhase.lost);
    await _pumpUntil(tester, () => tester.any(find.text('MISSION FAILED')));
    expect(find.text('MISSION FAILED'), findsOneWidget);
    await _tapUntil(
      tester,
      () => tester.tap(find.text('Patrol Map')),
      () => tester.any(find.text('MAP')),
      timeoutMessage:
          'Tapping the loss report Patrol Map action did not return to the '
          'patrol map.',
    );
    expect(
      find.byKey(const ValueKey('sector-stage-outpost-alpha')),
      findsOneWidget,
    );
  });
}

/// Selects [stageId]'s node on the world map and taps Deploy — the
/// select-then-deploy route flow (ORION-43). Real pumps only: the map has
/// no pending frames of its own here, and the caller owns the briefing's
/// real-frame entrance wait.
Future<void> _deployFromMap(
  WidgetTester tester, {
  String stageId = 'outpost-alpha',
}) async {
  final node = find.byKey(ValueKey('sector-stage-$stageId'));
  await tester.ensureVisible(node);
  await tester.pump();
  await tester.tap(node);
  await tester.pump();
  final deploy = find.byKey(const ValueKey('map-deploy-button'));
  await tester.ensureVisible(deploy);
  await tester.pump();
  await tester.tap(deploy);
}

/// Long-press drags Mio's squad card to [dropPoint]. The hold runs in
/// real time inside [WidgetTester.runAsync] so it reliably exceeds
/// kLongPressTimeout on the simulator (the established pattern from prior
/// tasks for gesture-recognizer timeouts), then approaches the drop point in
/// hops so the placement preview tracks the pointer.
Future<void> _dragMioCard(
  WidgetTester tester, {
  required Offset dropPoint,
}) async {
  final cardCenter = tester.getCenter(
    find.byKey(const ValueKey('tower-card-mio')),
  );
  await tester.runAsync(() async {
    final gesture = await tester.startGesture(cardCenter);
    // kLongPressTimeout is 500ms, but on the simulator each synthetic
    // pointer event takes real wall time to dispatch, so poll for the drag
    // actually starting (the rail overlay flips to DROP TO DEPLOY) instead of
    // assuming a fixed hold is enough.
    final dragStarted = DateTime.now().add(const Duration(seconds: 5));
    while (!tester.any(find.text('DROP TO DEPLOY')) &&
        DateTime.now().isBefore(dragStarted)) {
      // The binding's frame policy is onlyPumps: real delays let the
      // 500ms long-press timer fire, and each pump draws the frame that
      // materializes the resulting drag overlay.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
    expect(
      tester.any(find.text('DROP TO DEPLOY')),
      isTrue,
      reason:
          'Holding Mio\'s card did not start the placement drag; the '
          'long-press gesture never began.',
    );
    final hop = (dropPoint - cardCenter) / 3;
    for (var i = 0; i < 3; i++) {
      await gesture.moveBy(hop);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await tester.pump();
    }
    await gesture.up();
    await Future<void>.delayed(const Duration(milliseconds: 150));
  });
  await tester.pump();
}

/// Accepts the pending Field Module draft (offered after each wave clear)
/// by taking its first option, so the mission dock — and with it Start Wave
/// and the Patrol Map action — becomes reachable again.
Future<void> _takeFirstDraftOffer(
  WidgetTester tester,
  OrionDefenseGame game,
) async {
  final offer = game.stateNotifier.value.pendingRunModuleOffer;
  if (offer == null) {
    return;
  }
  final firstTitle = runModuleDefinition(
    offer.moduleIds.first,
  ).title(englishL10n);
  await _pumpUntil(
    tester,
    () => tester.any(find.text(firstTitle)),
    timeoutMessage:
        'A draft offer ("$firstTitle") was pending but its sheet never '
        'appeared, leaving the mission dock blocked.',
  );
  await tester.tap(find.text(firstTitle));
  await _pumpUntil(
    tester,
    () => game.stateNotifier.value.pendingRunModuleOffer == null,
    timeoutMessage:
        'Tapping "$firstTitle" did not clear the pending draft offer; the '
        'tap was swallowed and the dock stays blocked.',
  );
  await tester.pump();
}

/// Polls [predicate] against the live game loop. The binding's frame policy
/// is onlyPumps, so each iteration yields real wall time (letting timers
/// fire and the Flame ticker accumulate delta) and then pumps an actual
/// frame — the simulation only advances on frames.
Future<void> _runUntil(
  WidgetTester tester,
  bool Function() predicate, {
  Duration timeout = const Duration(minutes: 4),
}) async {
  await tester.runAsync(() async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (predicate()) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await tester.pump();
    }
  });
  if (!predicate()) {
    fail('Condition was not met within $timeout.');
  }
}

Offset _cellCenter(WidgetTester tester, GridPosition cell) {
  final finder = find.bySubtype<GameWidget>();
  final game = tester.widget<GameWidget>(finder).game as OrionDefenseGame;
  return tester.getRect(finder).topLeft + game.boardCellCenter(cell);
}

Offset _pointAboveBoard(WidgetTester tester) {
  final rect = tester.getRect(find.bySubtype<GameWidget>());
  return rect.topLeft + const Offset(1, 1);
}

/// Waits for the modal briefing sheet's entrance to settle by polling for
/// the action row being fully on-screen and stationary — no blind sleep.
/// The full-height briefing sheet (scene 1b) slides up over ~300ms of real
/// frames; until it settles, its bottom action row sits below the screen
/// edge and taps there are lost to the barrier.
Future<void> _settleSheetEntrance(WidgetTester tester) async {
  await tester.runAsync(() async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    Rect? previous;
    while (DateTime.now().isBefore(deadline)) {
      final action = findOrionTooltip('Start Mission');
      if (tester.any(action)) {
        final rect = tester.getRect(action);
        final onScreen =
            rect.top >= 0 &&
            rect.bottom <=
                tester.view.physicalSize.height / tester.view.devicePixelRatio;
        if (onScreen && previous == rect) {
          return;
        }
        previous = rect;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
  });
  if (!tester.any(findOrionTooltip('Start Mission'))) {
    fail('Briefing sheet action row never settled on-screen.');
  }
  await tester.pump();
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 15),
  String? timeoutMessage,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (predicate()) {
      return;
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail(timeoutMessage ?? 'Condition was not met within $timeout.');
}

Future<void> _tapUntil(
  WidgetTester tester,
  Future<void> Function() action,
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 15),
  required String timeoutMessage,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (predicate()) {
      return;
    }
    await action();
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail(timeoutMessage);
}
