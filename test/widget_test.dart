import 'package:orion/game/ui/tower_inspector.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flame/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_tower_variety_sheet.dart';
import 'package:orion/game/components/board_component.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/enemy_overlay.dart';
import 'package:orion/game/components/tower_component.dart';
import 'package:orion/game/feedback/feedback_preferences.dart';
import 'package:orion/game/feedback/game_feedback.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/module_text.dart';
import 'package:orion/game/l10n/stage_modifier_text.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/l10n/tower_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/onboarding/contextual_tips.dart';
import 'package:orion/game/onboarding/first_mission_guide_store.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/enemy_logic.dart';
import 'package:orion/game/rules/enemy_overlay_placement.dart';
import 'package:orion/game/rules/enemy_overlay_state.dart';
import 'package:orion/game/rules/game_session.dart';
import 'package:orion/game/rules/module_offer_picker.dart';
import 'package:orion/game/ui/acquired_run_module_control.dart';
import 'package:orion/game/ui/camp_view.dart';
import 'package:orion/game/ui/character_detail_parts.dart';
import 'package:orion/game/ui/feedback_settings_sheet.dart';
import 'package:orion/game/ui/first_mission_guide_callout.dart';
import 'package:orion/game/ui/flare_view.dart';
import 'package:orion/game/ui/mission_chrome.dart';
import 'package:orion/game/ui/mission_command_dock.dart';
import 'package:orion/game/ui/mission_report_panel.dart';
import 'package:orion/game/ui/next_wave_scanner.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:orion/game/ui/orion_menu_shell.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/run_module_draft_panel.dart';
import 'package:orion/game/util/format.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/orion_finders.dart';
import 'support/command_deck_fixtures.dart';
import 'support/reactor_rim_visual_capture.dart';
import 'support/real_fonts.dart';
import 'support/enemy_sprite_files.dart';

/// Common page shell for widget tests. Defaults to a no-op feedback service
/// so ordinary tests never touch the native audio/haptics layer, and to an
/// already-completed first-mission guide store so the tutorial overlay only
/// appears in tests that opt in with their own store.
Widget testGamePage({
  CampaignProgressStore? progressStore,
  Future<CampaignProgressStore> Function()? progressStoreLoader,
  FeedbackPreferencesStore? feedbackPreferencesStore,
  FirstMissionGuideStore? firstMissionGuideStore,
  ModuleOfferPicker? moduleOfferPicker,
  math.Random? flareRandom,
  ValueChanged<OrionDefenseGame>? onGameCreated,
  GameFeedback gameFeedback = const NoOpGameFeedback(),
  bool startOnWorldMap = true,
}) {
  return MaterialApp(
    // The product app hides this banner; a fixture host must too, or the
    // parity evidence carries a stripe the shipped game never shows.
    debugShowCheckedModeBanner: false,
    // The real theme, not Flutter's defaults: Material components the game
    // still uses (segmented button, chips, text buttons) take their colours
    // from here, so a bare MaterialApp renders evidence fixtures that do not
    // match the shipped app.
    theme: orionThemeData,
    home: OrionGamePage(
      startOnWorldMap: startOnWorldMap,
      progressStore: progressStore,
      progressStoreLoader: progressStoreLoader,
      feedbackPreferencesStore: feedbackPreferencesStore,
      // Guide OFF unless a test opts in: a store with no written record
      // loads `null` and resolves through campaign progress — empty test
      // progress means not-completed — so the callout would cover every
      // Alpha mount/parity capture that did not ask for it.
      firstMissionGuideStore:
          firstMissionGuideStore ??
          InMemoryFirstMissionGuideStore(completed: true),
      moduleOfferPicker: moduleOfferPicker,
      flareRandom: flareRandom,
      onGameCreated: onGameCreated,
      gameFeedback: gameFeedback,
    ),
  );
}

/// The page inside a host that does what `OrionApp` does: it owns the
/// language and rebuilds the `MaterialApp` when the settings sheet changes it.
///
/// [initialLanguage], [theme] and the page parameters let a language
/// fixture start in Japanese or Chinese with its own save, over a theme that
/// carries a CJK fallback font (see `loadCjkMetricsFont`). The first-mission
/// guide is off unless [firstMissionGuideStore] says otherwise.
Widget languageHostPage(
  List<AppLanguage> changes, {
  AppLanguage initialLanguage = AppLanguage.en,
  ThemeData? theme,
  CampaignProgressStore? progressStore,
  FirstMissionGuideStore? firstMissionGuideStore,
  bool startOnWorldMap = true,
  math.Random? flareRandom,
  ValueChanged<OrionDefenseGame>? onGameCreated,
}) {
  var language = initialLanguage;
  return StatefulBuilder(
    builder: (context, setState) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme ?? orionThemeData,
      locale: language.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: OrionGamePage(
        startOnWorldMap: startOnWorldMap,
        progressStore: progressStore,
        firstMissionGuideStore:
            firstMissionGuideStore ??
            InMemoryFirstMissionGuideStore(completed: true),
        flareRandom: flareRandom,
        onGameCreated: onGameCreated,
        gameFeedback: const NoOpGameFeedback(),
        onLanguageChanged: (chosen) {
          changes.add(chosen);
          setState(() => language = chosen);
        },
      ),
    ),
  );
}

Future<void> openResetCampaignDialog(WidgetTester tester) async {
  await tester.tap(findOrionTooltip('Settings'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Reset Campaign'));
  await tester.pumpAndSettle();
}

/// Opens the Camp tab and the sheet for [character] on the running page.
///
/// Pass [settle] false while a write is in flight: the sheet's loading
/// spinner animates forever, so pumpAndSettle would time out.
Future<void> openSheet(
  WidgetTester tester,
  Character character, {
  bool settle = true,
}) async {
  Future<void> advance() async {
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  await tester.tap(findOrionTooltip('Camp'));
  await advance();
  final card = find.byKey(ValueKey('camp-card-${character.name}'));
  await tester.scrollUntilVisible(
    card,
    250,
    scrollable: find.descendant(
      of: find.byType(GridView),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.ensureVisible(card);
  await advance();
  await tester.tap(card);
  await advance();
  expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
}

/// Opens the Flare tab on the running page.
Future<void> openFlare(WidgetTester tester) async {
  await tester.tap(findOrionTooltip('Flare'));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('flare-fire-1')), findsOneWidget);
}

Finder fireButton(int count) => find.byKey(ValueKey('flare-fire-$count'));

/// A ten-pull scripted as ten E-rank Haruto/Mio duplicates (rank roll 0,
/// pick 0/1) followed by the first-ten replacement's D-rank roll (0 of the
/// 2,000 eligible D weight) and uniform pick (0 → Sayo).
const _guaranteedTenRolls = [
  0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, // duplicates
  0, 0, // guaranteed replacement
];

/// Forces a genuine in-place rebuild of the mounted `_OrionGamePageState` —
/// and with it every committed subtree the page renders (mission report,
/// camp sheet, flare result) — without running any transaction: re-pumps
/// [host], handing the existing page element a fresh, non-const
/// `OrionGamePage` instance with the same type, key and tree position, so
/// the framework runs `didUpdateWidget` + `build` on the existing State.
/// A descendant-only probe (e.g. a growing `Text`) would not catch a cue
/// wrongly emitted from the page's or a panel's own build.
///
/// Proves the rebuild stayed in place: the page `State` object identity
/// must survive the pump — a remount (new State) fails here and would void
/// the caller's cue-count assertions.
Future<void> rebuildMountedPage(
  WidgetTester tester,
  Widget Function() host,
) async {
  final State pageBefore = tester.state(find.byType(OrionGamePage));
  await tester.pumpWidget(host());
  expect(
    identical(pageBefore, tester.state(find.byType(OrionGamePage))),
    isTrue,
    reason:
        'the host re-pump must rebuild _OrionGamePageState in place, not '
        'remount it — only the surviving State makes the surrounding '
        'cue-count assertions mean a build never re-emitted a cue',
  );
  await tester.pumpAndSettle();
}

/// Opens the briefing for [stageId] and taps [actionLabel]. Launch awaits
/// one queued squad write before the route pops (HPA-922 task 6), so a
/// delayed store holds the stage start hostage: pass the store's
/// save-completions list as [drainCompletions] and this helper completes the
/// launch write so the stage can mount.
Future<void> startStageFromBriefing(
  WidgetTester tester, {
  String stageId = 'outpost-alpha',
  String actionLabel = 'Start Mission',
  List<Completer<void>>? drainCompletions,
}) async {
  await openStageBriefingFromMap(tester, stageId: stageId);
  expect(findOrionTooltip(actionLabel), findsOneWidget);
  final completionsBefore = drainCompletions?.length ?? 0;
  await tester.tap(findOrionTooltip(actionLabel));
  await tester.pump();
  if (drainCompletions != null) {
    await _pumpUntil(tester, () => drainCompletions.length > completionsBefore);
    drainCompletions[completionsBefore].complete();
    // Fixed pumps: the pop animation hands off to _startStage, and the
    // mounted game then keeps a live ticker that never settles.
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }
}

void expectSemanticsLabel(
  WidgetTester tester,
  Pattern label,
  Matcher matcher, {
  String? reason,
}) {
  final handle = tester.ensureSemantics();
  try {
    expect(find.bySemanticsLabel(label), matcher, reason: reason);
  } finally {
    handle.dispose();
  }
}

/// The merged screen-reader label of the Camp detail's gain row.
String campGainRowLabel(WidgetTester tester) => tester
    .widget<Semantics>(find.byKey(const ValueKey('camp-gain-row')))
    .properties
    .label!;

/// The gain-row label the sheet should render for [character] at [level].
String expectedCampGainLabel(Character character, int level) {
  final l10n = englishL10n;
  TowerStats statsAt(int value) =>
      GameBalance.towerStats(character.style, level: 1).scaleDamageChannels(
        GameBalance.characterScalingFactor(character.rank, value),
      );
  final (metric, current) = characterPrimaryStat(statsAt(level));
  final (_, next) = characterPrimaryStat(statsAt(level + 1));
  final statLabel = metric == null
      ? l10n.inspectorStatDamage
      : l10n.inspectorStatDroneDamage;
  return l10n.campLevelGainSemantics(
    '$level',
    '${level + 1}',
    statLabel,
    number(current),
    number(next),
  );
}

OrionPrimaryButton campLevelUpButton(WidgetTester tester) => tester
    .widget<OrionPrimaryButton>(find.byKey(const ValueKey('level-up-button')));

void expectCampStat(WidgetTester tester, String metric, String value) {
  expect(
    tester.widget<Text>(find.byKey(ValueKey('character-stat-$metric'))).data,
    value,
  );
}

Future<InMemoryCampaignProgressStore> storeWithResults(
  Map<String, StageResult> results,
) async {
  final store = InMemoryCampaignProgressStore(
    knownStages: OrionCampaign.stages,
  );
  await store.save(
    CampaignSave(
      progress: CampaignProgress(bestResultsByStageId: results),
      ownedLevels: CampaignSave.starterOwnedLevels,
      squad: CampaignSave.starterSquad,
      scrip: 0,
    ),
  );
  return store;
}

/// A [FeedbackPreferencesStore] whose [load] completes only when [complete]
/// is called, so a test can observe the window between campaign loading
/// finishing (_isLoading clearing) and the feedback preference store
/// resolving (_feedbackPreferencesLoaded flipping). The existing
/// [_DelayedFeedbackPreferencesStore] delays save, not load; this is the
/// load-side counterpart for the lifecycle-race regression.
class _LoadDelayedFeedbackPreferencesStore implements FeedbackPreferencesStore {
  _LoadDelayedFeedbackPreferencesStore(this._value);

  final FeedbackPreferences _value;
  final Completer<FeedbackPreferences> _loadCompleter =
      Completer<FeedbackPreferences>();

  void complete() {
    if (!_loadCompleter.isCompleted) {
      _loadCompleter.complete(_value);
    }
  }

  @override
  Future<FeedbackPreferences> load() => _loadCompleter.future;

  @override
  Future<void> save(FeedbackPreferences preferences) async {}
}

void main() {
  // The page now builds a default SharedPreferences-backed feedback store
  // whenever a test does not inject one, so every test needs the in-memory
  // plugin mock. Tests that seed specific values call setMockInitialValues
  // themselves after this, overriding the empty default.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'top-row build cell remains selectable without exiting the mission',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts);
      await tester.runAsync(() async {
        for (final name in [
          'reactor_rim_ui/boards/nebula.png',
          'orion_path_tiles.png',
          'orion_sprite_sheet.png',
          'orion_tower_variety_sheet.png',
          'orion_boss_sheet.png',
          ...enemySpriteFiles,
          // onLoad also preloads the active squad's chibis and attack
          // grids — the default page mounts the starter squad.
          'characters/haruto/chibi.png',
          'characters/mio/chibi.png',
          'characters/haruto/attack.png',
          'characters/mio/attack.png',
        ]) {
          await Flame.images.load(name);
        }
      });
      // A cold-mount earlier in this file can leave pending futures in the
      // descriptor memo; clear it so the warmed cache is the one used.
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(Flame.images.clearCache);
      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(onGameCreated: (value) => game = value),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);
      await tester.pump();
      await tester.pump();
      final rect = tester.getRect(find.bySubtype<GameWidget>());
      final point =
          rect.topLeft + game!.boardCellCenter(const GridPosition(6, 0));
      expect(game!.boardCellAt(point - rect.topLeft), const GridPosition(6, 0));
      final mapRect = tester.getRect(
        find.byKey(const ValueKey('world-map-action')),
      );
      expect(mapRect.contains(point), isFalse);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.bySubtype<GameWidget>(), findsOneWidget);
      expect(game!.stateNotifier.value.selectedCell, const GridPosition(6, 0));
    },
  );

  for (final viewSize in [const Size(390, 844), const Size(360, 640)]) {
    testWidgets('capture scene 1e fixture $viewSize', (tester) async {
      tester.view.physicalSize = viewSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final suffix = viewSize.height < 700 ? '-compact' : '';
      // Representative scene 1e state, captured mid-drag: a buildable cell is
      // selected (rail visible), the Laser card is long-press-lifted (source
      // LIFTED, rail header DROP TO DEPLOY, finger ghost + cost pill airborne)
      // and the pointer hovers a valid cell (allowed candidate, resolved range
      // ring, path danger wash on the board). Real Roboto for true metrics.
      await loadRealFonts();

      // Warm Flame's global image cache BEFORE the game exists so its onLoad
      // resolves from cache instead of racing real engine decodes, which
      // never complete under the fake-async test binding.
      await tester.runAsync(() async {
        for (final name in [
          'reactor_rim_ui/boards/nebula.png',
          'orion_path_tiles.png',
          'orion_sprite_sheet.png',
          'orion_tower_variety_sheet.png',
          'orion_boss_sheet.png',
          ...enemySpriteFiles,
          // onLoad also preloads the active squad's chibis and attack
          // grids — the default page mounts the starter squad.
          'characters/haruto/chibi.png',
          'characters/mio/chibi.png',
          'characters/haruto/attack.png',
          'characters/mio/attack.png',
        ]) {
          await Flame.images.load(name);
        }
      });
      OrionArtDescriptor.resetSpriteCache();

      final boundaryKey = GlobalKey();
      OrionDefenseGame? game;
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: testGamePage(onGameCreated: (created) => game = created),
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);
      // Fixed pumps from here: once the warm-cache load completes the game
      // mounts and its live loop never lets pumpAndSettle settle.
      await tester.pump();
      await tester.pump();
      expect(game!.isMounted, isTrue);
      // Restore the cold image cache: later tests were written against the
      // never-mounts-under-test-binding behavior and their pumpAndSettles
      // would hang against a live mounted game loop.
      addTearDown(Flame.images.clearCache);

      final gameRect = tester.getRect(find.bySubtype<GameWidget>());
      Offset globalFor(GridPosition cell) =>
          gameRect.topLeft + game!.boardCellCenter(cell);

      // The mounted game loop never settles under fake async, so every frame
      // wait from here on is a fixed pump.
      game!.handleBoardTap(
        globalFor(const GridPosition(2, 3)) - gameRect.topLeft,
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);

      final start = tester.getCenter(
        find.byKey(const ValueKey('tower-card-haruto')),
      );
      final holdTarget = globalFor(const GridPosition(4, 5));
      final gesture = await tester.startGesture(start);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.moveBy(holdTarget - start);
      await tester.pump();
      await tester.pump();

      // All five 1e treatments must be live while the gesture is held.
      expect(find.text('LIFTED'), findsOneWidget);
      expect(find.text('DROP TO DEPLOY'), findsOneWidget);
      expect(game!.placementPreview.cell, const GridPosition(4, 5));
      expect(game!.placementPreview.allowed, isTrue);
      expect(game!.placementPreview.range, greaterThan(0));

      // PNG encoding is real async engine work; capture while held.
      await tester.runAsync(
        () => captureReactorRimFixture(boundaryKey, 'fixture-1e$suffix.png'),
      );

      await gesture.moveTo(globalFor(const GridPosition(6, 5)));
      await tester.pump();
      expect(game!.placementPreview.allowed, isFalse);
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'fixture-1e-invalid$suffix.png',
        ),
      );
      await gesture.up();
      await tester.pump();
      expect(game!.stateNotifier.value.gold, 150);
      expect(game!.stateNotifier.value.selectedTower, isNull);
      // Tear the mounted game down so its live loop ticker does not leak into
      // the tests that follow this fixture.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    });
  }

  for (final viewSize in [const Size(390, 844), const Size(360, 640)]) {
    testWidgets('capture scene 1a fixture $viewSize', (tester) async {
      tester.view.physicalSize = viewSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // Scene 1a is the playable HUD *over the board* — the artboard's whole
      // subject is chrome reading against a live mission. Captured from the
      // real game page rather than a chrome-only host, which could only ever
      // show the bands floating on a flat fill.
      //
      // Capture both idle build controls and a selected tower with radial actions.
      await loadRealFonts();

      // Warm Flame's global image cache BEFORE the game exists so its onLoad
      // resolves from cache instead of racing real engine decodes, which never
      // complete under the fake-async test binding.
      await tester.runAsync(() async {
        for (final name in [
          'reactor_rim_ui/boards/nebula.png',
          'orion_path_tiles.png',
          'orion_sprite_sheet.png',
          'orion_tower_variety_sheet.png',
          'orion_boss_sheet.png',
          ...enemySpriteFiles,
          // onLoad also preloads the active squad's chibis and attack
          // grids — the default page mounts the starter squad.
          'characters/haruto/chibi.png',
          'characters/mio/chibi.png',
          'characters/haruto/attack.png',
          'characters/mio/attack.png',
        ]) {
          await Flame.images.load(name);
        }
      });

      // A cold-cache test earlier in this process can leave a pending future
      // in the sprite memo; clear it so this fixture resolves against the warm
      // cache instead of waiting on a load that already failed to arrive.
      OrionArtDescriptor.resetSpriteCache();

      final suffix = viewSize.height < 700 ? '-compact' : '';
      final boundaryKey = GlobalKey();
      OrionDefenseGame? game;
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: testGamePage(onGameCreated: (created) => game = created),
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);
      // Fixed pumps from here: the mounted game's live loop never settles, so
      // pumpAndSettle would hang. The briefing is a route over the game page
      // and leaves on a 220ms transition, so give it real frames -- two bare
      // pumps capture the sheet still sitting on top of the scene.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(game!.isMounted, isTrue);
      addTearDown(Flame.images.clearCache);

      // Guard the state, not merely the widgets: 'Start Wave' lives in the dock
      // *underneath* the briefing, so asserting it alone would pass on a
      // capture of the briefing sheet. The briefing being gone is the check.
      expect(
        findOrionTooltip('Start Mission'),
        findsNothing,
        reason: 'the briefing route is still over the scene',
      );
      expect(find.bySubtype<GameWidget>(), findsOneWidget);
      expect(find.byKey(const ValueKey('mission-status-hud')), findsOneWidget);
      expect(findOrionTooltip('Start Wave'), findsOneWidget);

      // The rail's cards render an empty box until their card art resolves,
      // so capturing straight away photographs text-only cards. Dock cards
      // load their face thumbnails through the bounded image cache: the
      // Image builds a RawImage with a null image before the decode
      // completes. Require EACH squad member's own card to carry its decoded
      // avatar — counting only the RawImages that happen to exist would let
      // one decoded avatar mask a sibling that fell back to an icon — and
      // require the rail's decoded avatar count to equal the squad size.
      final squad = game!.stateNotifier.value.squad;
      for (final member in squad) {
        await pumpUntilDecoded(
          tester,
          find.descendant(
            of: find.byKey(ValueKey('tower-card-${member.name}')),
            matching: find.byType(RawImage),
          ),
          'the tower rail captured before ${member.displayName(englishL10n)}\'s avatar '
          'resolved',
        );
      }
      final railAvatars = tester.widgetList<RawImage>(
        find.descendant(
          of: find.byKey(const ValueKey('command-dock-persistent-rail')),
          matching: find.byType(RawImage),
        ),
      );
      expect(
        railAvatars.length,
        squad.length,
        reason: 'the rail must render exactly one avatar per squad member',
      );
      expect(
        railAvatars.where((image) => image.image != null).length,
        squad.length,
        reason: 'every squad member\'s rail avatar must be decoded',
      );

      final dockRect = tester.getRect(find.byType(MissionCommandDock));
      final scannerRect = tester.getRect(find.byType(NextWaveScanner));
      final gameRect = tester.getRect(find.bySubtype<GameWidget>());
      for (var row = 0; row < BoardLayout.rows; row++) {
        for (var column = 0; column < BoardLayout.columns; column++) {
          final center =
              gameRect.topLeft +
              game!.boardCellCenter(GridPosition(column, row));
          expect(center.dy, lessThan(dockRect.top));
          expect(scannerRect.contains(center), isFalse);
        }
      }
      // Every bottom-row cell remains reachable through the same canvas mapping.
      const bottomCell = GridPosition(7, 11);
      await tester.tapAt(gameRect.topLeft + game!.boardCellCenter(bottomCell));
      await tester.pump();
      expect(game!.snapshot.selectedCell, bottomCell);
      game!.handleBoardTap(Offset.zero);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.runAsync(
        () => captureReactorRimFixture(boundaryKey, 'fixture-1a$suffix.png'),
      );
      game!.handleBoardTap(game!.boardCellCenter(const GridPosition(4, 5)));
      game!.placeTower(Character.haruto);
      game!.handleBoardTap(game!.boardCellCenter(const GridPosition(4, 5)));
      await tester.pump();
      await tester.pump();
      expect(game!.stateNotifier.value.selectedTower, isNotNull);
      expect(findOrionTooltip('Inspect member'), findsOneWidget);
      expect(
        game!.children.whereType<BoardComponent>().single.selectedRange,
        game!.stateNotifier.value.selectedTowerStats!.range,
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'fixture-1a-radial$suffix.png',
        ),
      );
      final gotIt = find.text('Got it');
      if (tester.any(gotIt)) {
        await tester.tap(gotIt);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(
          () => captureReactorRimFixture(
            boundaryKey,
            'fixture-1a-radial-clear$suffix.png',
          ),
        );
      }
      await tester.tap(findOrionTooltip('Inspect member'));
      await tester.pump();
      expect(find.byType(TowerInspector), findsOneWidget);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump();
      await pumpUntilDecoded(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('tower-inspector-hero')),
          matching: find.byType(RawImage),
        ),
        'The inspector artwork must load before the capture.',
      );
      await tester.runAsync(
        () =>
            captureReactorRimFixture(boundaryKey, 'inspector-live$suffix.png'),
      );
      final navigator = Navigator.of(
        tester.element(find.byType(TowerInspector)),
      );
      expect(await navigator.maybePop(), isTrue);
      await tester.pump();
      expect(find.byType(TowerInspector), findsNothing);

      // Tear the mounted game down so its ticker does not leak into the tests
      // that follow.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    });
  }

  testWidgets('boots into the Orion world map first', (tester) async {
    await tester.pumpWidget(testGamePage());
    await tester.pumpAndSettle();

    expect(find.text('MAP'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('sector-stage-outpost-alpha')),
      findsOneWidget,
    );
    // The recommended route's panel names it in caps.
    expect(find.text('EMBER ROAD'), findsOneWidget);
    expect(findOrionTooltip('Start Wave'), findsNothing);
  });

  testWidgets('unlocked stage opens briefing before game creation', (
    tester,
  ) async {
    OrionDefenseGame? createdGame;
    await tester.pumpWidget(
      testGamePage(
        progressStore: InMemoryCampaignProgressStore(
          knownStages: OrionCampaign.stages,
        ),
        onGameCreated: (game) => createdGame = game,
      ),
    );
    await tester.pumpAndSettle();

    await openStageBriefingFromMap(tester);

    expect(findOrionTitle('Ember Road'), findsOneWidget);
    expectSemanticsLabel(tester, 'Standard Conditions', findsOneWidget);
    expect(find.text('No environmental modifiers'), findsOneWidget);
    expect(createdGame, isNull);

    await tester.tap(findOrionTooltip('Start Mission'));
    await tester.pump();
    expect(createdGame?.stage.id, 'outpost-alpha');
  });

  testWidgets('dismiss does not launch and replay shows best result', (
    tester,
  ) async {
    final store = await storeWithResults({
      'outpost-alpha': const StageResult(
        medal: StageMedal.silver,
        bestBaseHealth: 14,
      ),
    });
    OrionDefenseGame? createdGame;
    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (game) => createdGame = game,
      ),
    );
    await tester.pumpAndSettle();

    await openStageBriefingFromMap(tester);
    expect(findOrionTooltip('Replay Mission'), findsOneWidget);
    expect(find.text('Best: Silver • 14 hearth health'), findsOneWidget);
    await tester.tap(findOrionTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(createdGame, isNull);
  });

  testWidgets('briefing uses stage art and preserves committed blueprint copy', (
    tester,
  ) async {
    final store = await storeWithResults({
      OrionCampaign.stageOneId: const StageResult(
        medal: StageMedal.clear,
        bestBaseHealth: 5,
      ),
    });
    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await openStageBriefingFromMap(tester);

    expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);
    final module = runModuleDefinition(OrionCampaign.stageOne.blueprint!);
    expect(
      find.text(
        'Blueprint recovered: ${module.title(englishL10n)} • ${module.effectText(englishL10n)}',
      ),
      findsOneWidget,
    );
    expect(findOrionTooltip('Replay Mission'), findsOneWidget);
    expect(find.byType(OrionAtlasSprite), findsWidgets);
  });

  testWidgets('every modified stage shows its accepted briefing copy', (
    tester,
  ) async {
    final results = {
      for (final stage in OrionCampaign.stages)
        stage.id: const StageResult(medal: StageMedal.clear, bestBaseHealth: 5),
    };
    final store = await storeWithResults(results);
    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    for (final stage in OrionCampaign.stages.skip(1)) {
      await openStageBriefingFromMap(tester, stageId: stage.id);
      for (final modifier in stage.modifiers) {
        // The lead modifier's name is the fact-row tile, which shows caps and
        // keeps real copy as its semantics label; later ones stay as
        // conditions rows. bySemanticsLabel matches both.
        expectSemanticsLabel(
          tester,
          modifier.title(englishL10n),
          findsOneWidget,
          reason:
              '${stage.id}: ${modifier.title(englishL10n)} is not announced in the briefing',
        );
        expect(find.text(modifier.description(englishL10n)), findsOneWidget);
      }
      if (stage.id == 'salvage-rift') {
        expect(
          find.text('Reward earned: +${GameBalance.salvageRiftGoldBonus} Gold'),
          findsOneWidget,
        );
      }
      if (stage.id == 'void-bastion') {
        expect(
          find.text('Reward earned: +${GameBalance.voidBastionHealthBonus} HP'),
          findsOneWidget,
        );
      }
      await tester.ensureVisible(findOrionTooltip('Dismiss'));
      await tester.pumpAndSettle();
      await tester.tap(findOrionTooltip('Dismiss'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('briefing scrolls on a compact portrait surface', (tester) async {
    tester.view.physicalSize = const Size(390, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await storeWithResults({
      for (final stage in OrionCampaign.stages)
        stage.id: const StageResult(medal: StageMedal.clear, bestBaseHealth: 5),
    });
    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await openStageBriefingFromMap(tester, stageId: 'singularity-core');
    await tester.ensureVisible(findOrionTooltip('Replay Mission'));
    await tester.pump();

    expect(findOrionTooltip('Replay Mission'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'briefing action stays reachable at 1.3x text across approved portraits',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final size in const [
        Size(375, 812),
        Size(390, 844),
        Size(430, 932),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.3),
              ),
              child: child!,
            ),
            home: OrionGamePage(
              startOnWorldMap: true,
              progressStore: InMemoryCampaignProgressStore(
                knownStages: OrionCampaign.stages,
              ),
              feedbackPreferencesStore: InMemoryFeedbackPreferencesStore(),
              gameFeedback: const NoOpGameFeedback(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await openStageBriefingFromMap(tester);
        await tester.pump();
        expect(findOrionTitle('Ember Road'), findsOneWidget);

        final action = findOrionTooltip('Start Mission');
        await tester.ensureVisible(action);
        await tester.pump();
        final actionRect = tester.getRect(action);
        expect(actionRect.left, greaterThanOrEqualTo(0));
        expect(actionRect.top, greaterThanOrEqualTo(0));
        expect(actionRect.right, lessThanOrEqualTo(size.width));
        expect(actionRect.bottom, lessThanOrEqualTo(size.height));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    },
  );

  testWidgets('next-wave scanner follows the build interaction flow', (
    tester,
  ) async {
    final store = await storeWithResults({
      for (final stage in OrionCampaign.stages)
        stage.id: const StageResult(medal: StageMedal.clear, bestBaseHealth: 5),
    });
    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (value) => game = value,
      ),
    );
    await tester.pumpAndSettle();
    await openStageBriefingFromMap(tester, stageId: 'singularity-core');
    await tester.tap(findOrionTooltip('Replay Mission'));
    await tester.pump();

    expect(find.byKey(const ValueKey('mission-status-hud')), findsOneWidget);
    expect(find.byType(NextWaveScanner), findsOneWidget);
    expect(
      _activeIgnorePointerAncestorsOf(find.byType(NextWaveScanner)),
      findsNothing,
    );
    expect(find.textContaining('Environment:'), findsNothing);

    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );
    final formerExpandedRect = tester.getRect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
    );

    final buildSnapshot = game!.snapshot;
    game!.stateNotifier.value = GameSnapshot(
      phase: GamePhase.build,
      gold: buildSnapshot.gold,
      baseHealth: buildSnapshot.baseHealth,
      startingBaseHealth: buildSnapshot.startingBaseHealth,
      waveNumber: buildSnapshot.waveNumber,
      missionWaveTotal: buildSnapshot.missionWaveTotal,
      wavesCleared: buildSnapshot.wavesCleared,
      stageId: buildSnapshot.stageId,
      unlockedTowerTypes: buildSnapshot.unlockedTowerTypes,
      squad: buildSnapshot.squad,
      squadLevels: buildSnapshot.squadLevels,
      stageModifiers: buildSnapshot.stageModifiers,
      nextWavePreview: buildSnapshot.nextWavePreview,
      selectedCell: const GridPosition(1, 1),
      selectedTower: buildSnapshot.selectedTower,
      selectedTowerStats: buildSnapshot.selectedTowerStats,
      feedback: buildSnapshot.feedback,
      isPaused: buildSnapshot.isPaused,
      speedMultiplier: buildSnapshot.speedMultiplier,
      autoStartEnabled: buildSnapshot.autoStartEnabled,
      autoStartCountdownRemaining: buildSnapshot.autoStartCountdownRemaining,
      pendingRunModuleOffer: buildSnapshot.pendingRunModuleOffer,
      acquiredRunModules: buildSnapshot.acquiredRunModules,
    );
    await tester.pump(const Duration(milliseconds: 1));
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsNothing,
    );
    // The old expanded detector must be gone before the fade settles, so the
    // board/build rail receives taps in the former 212 x 168 area.
    await tester.tapAt(formerExpandedRect.center);
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    game!.startWave();
    await tester.pump();
    expect(find.byType(NextWaveScanner), findsNothing);

    game!.stateNotifier.value = commandDeckSnapshot(
      nextWavePreview: commandDeckPreview(),
      pendingRunModuleOffer: RunModuleOffer(
        offerId: 1,
        draftNumber: 1,
        draftTotal: 3,
        moduleIds: const [RunModuleId.heavyCaliber],
      ),
    );
    await tester.pump();
    expect(find.byType(RunModuleDraftPanel), findsOneWidget);
    expect(find.byType(NextWaveScanner), findsNothing);
    expect(find.textContaining('Environment:'), findsNothing);
  });

  testWidgets('starts an unlocked stage from the world map', (tester) async {
    await tester.pumpWidget(testGamePage());
    await tester.pumpAndSettle();

    await startStageFromBriefing(tester);
    await tester.pumpAndSettle();

    expect(findOrionTooltip('Ember Road'), findsOneWidget);
    expect(find.byKey(const ValueKey('mission-status-hud')), findsOneWidget);
    expectSemanticsLabel(tester, 'Hearth 20 of 20', findsOneWidget);
    expectSemanticsLabel(tester, 'Gold 150', findsOneWidget);
    expectSemanticsLabel(
      tester,
      'Ember Road. Wave 1 of 8, Build',
      findsOneWidget,
    );
    expect(find.textContaining('Next Wave'), findsNothing);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);
  });

  testWidgets('long-press drag commits placement through the page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);
    await tester.pumpAndSettle();

    final gameRect = tester.getRect(find.bySubtype<GameWidget>());
    Offset globalFor(GridPosition cell) =>
        gameRect.topLeft + game!.boardCellCenter(cell);

    // Under the fake-async test binding the Flame surface never completes
    // onLoad (real image decode), so it never mounts and raw board taps are
    // inert. Route the selection exactly the way the chrome arbiters do.
    game!.handleBoardTap(
      globalFor(const GridPosition(2, 3)) - gameRect.topLeft,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);

    // Long-press the Laser card, drag it over a buildable cell, release. The
    // commit must land through the page's event plumbing at the final global
    // pointer position — not at the selected cell.
    final laserCost = GameBalance.towerStats(TowerType.laser, level: 1).cost;
    final start = tester.getCenter(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    final dropTarget = globalFor(const GridPosition(4, 0));
    final gesture = await tester.startGesture(start);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await gesture.moveBy(dropTarget - start);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(game!.children.whereType<TowerComponent>(), hasLength(1));
    expect(game!.snapshot.gold, GameBalance.startingGold - laserCost);
    expect(game!.placementPreview.character, isNull);

    // Board interaction recovers after the drag ended: the next selection
    // goes through and leaves no preview state behind.
    game!.handleBoardTap(
      globalFor(const GridPosition(6, 0)) - gameRect.topLeft,
    );
    await tester.pump();
    expect(game!.snapshot.selectedCell, const GridPosition(6, 0));
  });

  testWidgets('mission toast latches through null republishes', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);

    const feedback =
        'Not enough gold. This long mission feedback copy checks the portrait toast width cap.';
    game!.overrideFeedback(feedback);
    await tester.pump();
    expect(find.byKey(const ValueKey('mission-command-toast')), findsOneWidget);
    expect(find.text(feedback), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('command-toast'))).width,
      lessThanOrEqualTo(328),
    );

    game!.setSpeedMultiplier(2);
    await tester.pump();
    expect(find.text(feedback), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2399));
    expect(find.text(feedback), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 140));
    expect(find.text(feedback), findsNothing);

    game!.setSpeedMultiplier(1);
    await tester.pump();
    game!.overrideFeedback(feedback);
    await tester.pump();
    expect(find.text(feedback), findsOneWidget);
  });

  testWidgets(
    'top-right board cell stays outside interactive chrome on Android CI viewport',
    (tester) async {
      tester.view.physicalSize = const Size(411, 731);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(onGameCreated: (value) => game = value),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);

      final gameRect = tester.getRect(find.bySubtype<GameWidget>());
      const topRightCell = GridPosition(7, 0);
      final topRightCenter =
          gameRect.topLeft + game!.boardCellCenter(topRightCell);
      final scannerRect = tester.getRect(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      );
      final dockFrameRect = tester.getRect(
        find
            .descendant(
              of: find.byType(MissionCommandDock),
              matching: find.byType(OrionSurface),
            )
            .first,
      );

      expect(
        scannerRect.contains(topRightCenter),
        isFalse,
        reason: 'Scanner $scannerRect overlaps cell center $topRightCenter.',
      );
      expect(
        dockFrameRect.contains(topRightCenter),
        isFalse,
        reason:
            'Command dock frame $dockFrameRect overlaps cell center '
            '$topRightCenter.',
      );
    },
  );

  testWidgets('collapsed scanner stays above the board on short viewports', (
    tester,
  ) async {
    // Short viewport: the whole collapsed radar overlaps the board, so the
    // tap arbiter would otherwise claim every touch and leave touch users
    // no way to open the next-wave preview.
    tester.view.physicalSize = const Size(430, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);

    final gameRect = tester.getRect(find.bySubtype<GameWidget>());
    GridPosition? cellAtGlobal(Offset point) =>
        game!.boardCellAt(point - gameRect.topLeft);

    final scannerRect = tester.getRect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
    );
    final centerCell = cellAtGlobal(scannerRect.center);
    expect(
      centerCell,
      isNull,
      reason: 'The rendered board must clear the radar control.',
    );

    // The painted radar itself opens the preview…
    await tester.tapAt(scannerRect.center);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );
    expect(game!.snapshot.selectedCell, isNull);

    // The explicit close action returns to the board.
    await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );

    final boardPoint =
        gameRect.topLeft + game!.boardCellCenter(const GridPosition(6, 0));
    expect(scannerRect.contains(boardPoint), isFalse);
    expect(cellAtGlobal(boardPoint), const GridPosition(6, 0));
  });

  testWidgets('selection replaces pacing with build or inspector controls', (
    tester,
  ) async {
    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);

    // Pacing lives inside the idle dock while nothing is selected.
    expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
    expect(findOrionTooltip('Pause'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);

    game!.stateNotifier.value = commandDeckSnapshot(
      selectedCell: const GridPosition(1, 1),
    );
    await tester.pump();

    expect(findOrionTooltip('Pause'), findsNothing);
    expect(find.text('1x'), findsNothing);
    expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);

    final tower = const PlacedTower(
      id: 1,
      character: Character.haruto,
      position: GridPosition(1, 1),
    );
    game!.stateNotifier.value = commandDeckSnapshot(
      selectedTower: tower,
      selectedTowerStats: GameBalance.towerStats(
        tower.type,
        level: tower.level,
      ),
    );
    await tester.pump();

    expect(findOrionTooltip('Pause'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(findOrionTooltip('Inspect member'), findsOneWidget);
    await tester.tap(findOrionTooltip('Inspect member'));
    await tester.pump();
    expect(find.byKey(const ValueKey('tower-inspector')), findsOneWidget);
  });

  testWidgets('mission screen exposes pause speed and auto-start controls', (
    tester,
  ) async {
    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();

    await startStageFromBriefing(tester);

    // Pacing lives inside the idle dock: pause must be reachable while an
    // auto-start countdown runs, and countdowns run during the build phase.
    expect(findOrionTooltip('Pause'), findsOneWidget);
    expect(findOrionTooltip('Game speed'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(findOrionTooltip('Auto-start waves'), findsOneWidget);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);

    // Speed cycles during the build phase, and every multiplier is still
    // reachable: 1x -> 2x -> 3x -> 1x.
    await tester.tap(findOrionTooltip('Game speed'));
    await tester.pump();
    expect(game!.speedMultiplier, 2.0);
    expect(find.text('2x'), findsOneWidget);

    await tester.tap(findOrionTooltip('Game speed'));
    await tester.pump();
    expect(game!.speedMultiplier, 3.0);
    expect(find.text('3x'), findsOneWidget);

    await tester.tap(findOrionTooltip('Game speed'));
    await tester.pump();
    expect(game!.speedMultiplier, 1.0);
    expect(find.text('1x'), findsOneWidget);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);

    game!.stateNotifier.value = commandDeckSnapshot(
      phase: GamePhase.wave,
      acquiredRunModules: const [RunModuleId.heavyCaliber],
    );
    await tester.pump();
    // The GameWidget fills the full SafeArea so cellSize is preserved. The
    // status HUD is the non-interactive overlay (IgnorePointer) so taps pass
    // through to the board; the acquired-module details control stays
    // interactive (it collapses on selection) and pacing stays interactive
    // inside the idle dock in the bottom command chrome.
    expect(findOrionTooltip('Pause'), findsOneWidget);
    expect(findOrionTooltip('Game speed'), findsOneWidget);
    expect(findOrionTooltip('Auto-start waves'), findsOneWidget);
    final gameRect = tester.getRect(find.bySubtype<GameWidget>());
    final safeAreaRect = tester.getRect(
      find
          .ancestor(
            of: find.bySubtype<GameWidget>(),
            matching: find.bySubtype<SafeArea>(),
          )
          .first,
    );
    expect(gameRect, equals(safeAreaRect));
    expect(
      _activeIgnorePointerAncestorsOf(
        find.byKey(const ValueKey('mission-status-hud')),
      ),
      findsOneWidget,
    );
    expect(
      _activeIgnorePointerAncestorsOf(find.byType(AcquiredRunModuleControl)),
      findsNothing,
    );
    expect(
      _activeIgnorePointerAncestorsOf(
        find.byKey(const ValueKey('command-dock-idle')),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'module draft and mission report stay later blocking stack entries',
    (tester) async {
      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(onGameCreated: (created) => game = created),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);

      int stackIndexOfType(Type type) {
        final stack = tester.widget<Stack>(
          find
              .ancestor(
                of: find.bySubtype<GameWidget>(),
                matching: find.byType(Stack),
              )
              .first,
        );
        return stack.children.indexWhere((child) {
          final inner = child is Positioned ? child.child : child;
          return inner.runtimeType == type;
        });
      }

      // Mission-control coordinates recorded while the dock is reachable.
      final startWaveCenter = tester.getCenter(findOrionTooltip('Start Wave'));
      final scannerCenter = tester.getCenter(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      );

      // The draft overlay is ordered after the chrome…
      game!.stateNotifier.value = commandDeckSnapshot(
        nextWavePreview: commandDeckPreview(),
        pendingRunModuleOffer: RunModuleOffer(
          offerId: 1,
          draftNumber: 1,
          draftTotal: 3,
          moduleIds: const [RunModuleId.heavyCaliber],
        ),
      );
      await tester.pump();
      expect(
        stackIndexOfType(MissionChrome),
        lessThan(stackIndexOfType(RunModuleDraftPanel)),
      );

      // …and blocks the board: a tap through the middle reaches no cell.
      await tester.tapAt(tester.getCenter(find.bySubtype<GameWidget>()));
      await tester.pump();
      expect(game!.snapshot.selectedCell, isNull);
      expect(find.byType(RunModuleDraftPanel), findsOneWidget);

      // Taps at the underlying mission-control coordinates reach neither the
      // dock (no wave start, no speed change) nor the scanner.
      await tester.tapAt(startWaveCenter);
      await tester.pump();
      await tester.tapAt(scannerCenter);
      await tester.pump();
      expect(game!.snapshot.phase, GamePhase.build);
      expect(game!.snapshot.speedMultiplier, 1);
      expect(game!.snapshot.selectedCell, isNull);
      expect(find.byType(RunModuleDraftPanel), findsOneWidget);

      // The loss report is likewise a later blocking entry.
      game!.selectRunModule(1, RunModuleId.heavyCaliber);
      await tester.pump();
      await publishLoss(tester, game!);
      expect(
        stackIndexOfType(MissionChrome),
        lessThan(stackIndexOfType(MissionReportPanel)),
      );

      // A tap at the underlying scanner coordinate is absorbed by the report
      // (its own action row owns the bottom edge, so the bottom-band dock
      // probes stay exclusive to the draft leg) and reaches neither the dock
      // nor the world map.
      await tester.tapAt(scannerCenter);
      await tester.pump();
      expect(game!.snapshot.phase, GamePhase.lost);
      expect(find.text('MISSION FAILED'), findsOneWidget);
      await tester.tapAt(tester.getCenter(find.bySubtype<GameWidget>()));
      await tester.pump();
      expect(find.text('MISSION FAILED'), findsOneWidget);
      expect(find.text('MAP'), findsNothing);
    },
  );

  testWidgets('victory panel shows earned medal and base health', (
    tester,
  ) async {
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();

    await startStageFromBriefing(tester);

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
    );

    expect(find.text('ROUTE SECURED'), findsOneWidget);
    expect(find.text('Silver medal • Hearth 14/20'), findsOneWidget);
    expect(find.textContaining('Environment:'), findsNothing);
  });

  testWidgets('loss panel hides the environment reminder', (tester) async {
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();

    await startStageFromBriefing(tester);

    final snapshot = game!.stateNotifier.value;
    game!.stateNotifier.value = GameSnapshot(
      phase: GamePhase.lost,
      gold: snapshot.gold,
      baseHealth: 0,
      startingBaseHealth: snapshot.startingBaseHealth,
      waveNumber: snapshot.waveNumber,
      missionWaveTotal: snapshot.missionWaveTotal,
      wavesCleared: snapshot.wavesCleared,
      stageId: snapshot.stageId,
      unlockedTowerTypes: snapshot.unlockedTowerTypes,
      squad: snapshot.squad,
      squadLevels: snapshot.squadLevels,
      stageModifiers: const [
        StageModifier.enemySpeedSurge,
        StageModifier.amplifiedGravityWells,
      ],
      nextWavePreview: null,
      selectedCell: snapshot.selectedCell,
      selectedTower: snapshot.selectedTower,
      feedback: snapshot.feedback,
      isPaused: snapshot.isPaused,
      speedMultiplier: snapshot.speedMultiplier,
      autoStartEnabled: snapshot.autoStartEnabled,
      autoStartCountdownRemaining: snapshot.autoStartCountdownRemaining,
    );
    await tester.pump();

    expect(find.text('MISSION FAILED'), findsOneWidget);
    expect(find.textContaining('Environment:'), findsNothing);
  });

  testWidgets('locked stage tap selects it and Deploy explains the lock', (
    tester,
  ) async {
    OrionDefenseGame? createdGame;

    await tester.pumpWidget(
      testGamePage(onGameCreated: (game) => createdGame = game),
    );
    await tester.pumpAndSettle();

    // Tapping a locked route only selects it: the Deploy button carries the
    // lock reason, no briefing opens, no shell message appears and no game
    // is created.
    await tester.ensureVisible(
      find.byKey(const ValueKey('sector-stage-singularity-core')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('sector-stage-singularity-core')),
    );
    await tester.pumpAndSettle();

    expect(find.text('The Cold Heart is locked.'), findsNothing);
    expect(find.byKey(const ValueKey('map-selected-panel')), findsOneWidget);
    expect(find.text('Clear Aurora Gate to unlock'), findsOneWidget);
    expect(findOrionTooltip('Start Wave'), findsNothing);
    expect(findOrionTooltip('Start Mission'), findsNothing);
    expect(findOrionTooltip('Replay Mission'), findsNothing);
    expect(createdGame, isNull);
  });

  testWidgets('map feedback stays on the map across tab visits', (
    tester,
  ) async {
    await tester.pumpWidget(
      testGamePage(
        progressStore: _TestCampaignProgressStore(loadError: StateError('no')),
      ),
    );
    await tester.pumpAndSettle();

    // The failed load reports once on the map's shell message line.
    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('Could not load campaign progress.'), findsOneWidget);

    // Camp and Codex show their own (empty) message slot — the map notice
    // does not follow the player to another destination.
    await tester.tap(findOrionTooltip('Camp'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load campaign progress.'), findsNothing);

    await tester.tap(findOrionTooltip('Codex'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load campaign progress.'), findsNothing);

    // Back on the map the same notice is still there — once, not duplicated.
    await tester.tap(findOrionTooltip('Patrol Map'));
    await tester.pumpAndSettle();
    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('Could not load campaign progress.'), findsOneWidget);
  });

  testWidgets(
    'Deploy reopens the dismissed briefing for the tapped route and Replay '
    'launches it with the edited squad order',
    (tester) async {
      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(
          // Ember Road cleared: Frozen Rail Yard is the recommended route,
          // but the player can still pick Ember Road on the map.
          progressStore: _TestCampaignProgressStore(
            progress: _progressWithAlphaCleared(),
          ),
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MAP'), findsOneWidget);
      expect(find.text('FROZEN RAIL YARD'), findsOneWidget);
      await openStageBriefingFromMap(tester, stageId: 'outpost-alpha');
      expect(findOrionTitle('Ember Road'), findsOneWidget);
      expect(findOrionTooltip('Replay Mission'), findsOneWidget);

      // Dismiss, then Deploy without touching a node: the tapped selection
      // survives the sheet, so Ember Road's briefing opens again — not the
      // recommended Frozen Rail Yard's.
      await tester.ensureVisible(findOrionTooltip('Dismiss'));
      await tester.tap(findOrionTooltip('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);
      expect(find.text('EMBER ROAD'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('map-deploy-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);
      expect(findOrionTitle('Ember Road'), findsOneWidget);

      // Reorder the draft — drop Haruto and re-append him so the squad
      // reads Mio, Haruto — then Replay Mission must launch Ember Road
      // with that exact order.
      await tester.ensureVisible(
        find.byKey(const ValueKey('briefing-squad-edit')),
      );
      await tester.tap(find.byKey(const ValueKey('briefing-squad-edit')));
      await tester.pumpAndSettle();
      final harutoPick = find.byKey(
        const ValueKey('briefing-squad-pick-haruto'),
      );
      await tester.ensureVisible(harutoPick);
      await tester.tap(harutoPick);
      await tester.pumpAndSettle();
      await tester.tap(harutoPick);
      await tester.pumpAndSettle();
      await tester.tap(findOrionTooltip('Replay Mission'));
      // Fixed pumps: the mounted game's ticker never settles.
      for (var i = 0; i < 6; i++) {
        await tester.pump();
      }

      expect(game, isNotNull);
      expect(game!.stage.id, 'outpost-alpha');
      expect(game!.snapshot.squad, [Character.mio, Character.haruto]);
    },
  );

  testWidgets(
    'clearing a route moves selection to the new recommended route and a '
    'reset returns it to Ember Road',
    (tester) async {
      final store = _TestCampaignProgressStore();
      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      // Fresh profile: Ember Road is recommended and selected.
      expect(find.text('EMBER ROAD'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sector-stage-outpost-alpha-glow')),
        findsOneWidget,
      );

      // Clear Ember Road and return: the recommended route moved on to
      // Frozen Rail Yard, so the selection snaps to it.
      await startStageFromBriefing(tester);
      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Patrol Map'));
      await tester.pumpAndSettle();

      expect(find.text('MAP'), findsOneWidget);
      expect(find.text('FROZEN RAIL YARD'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sector-stage-nebula-relay-glow')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('sector-stage-outpost-alpha-glow')),
        findsNothing,
      );

      // Reset from the later route: the empty profile recommends Ember
      // Road again and the selection follows.
      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      expect(find.text('Campaign reset.'), findsOneWidget);
      expect(find.text('EMBER ROAD'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sector-stage-outpost-alpha-glow')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('sector-stage-nebula-relay-glow')),
        findsNothing,
      );
    },
  );

  testWidgets('reset confirmation clears campaign progress', (tester) async {
    SharedPreferences.setMockInitialValues({
      'orion.campaign.progress': CampaignProgressCodec.encode(
        CampaignSave(
          progress: _progressWithResults({
            'outpost-alpha',
            'nebula-relay',
            'asteroid-foundry',
            'aurora-gate',
          }),
          ownedLevels: CampaignSave.starterOwnedLevels,
          squad: CampaignSave.starterSquad,
          scrip: 0,
        ),
      ),
    });

    await tester.pumpWidget(testGamePage());
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('sector-stage-singularity-core')),
      findsOneWidget,
    );
    expectSemanticsLabel(
      tester,
      RegExp(r'The Cold Heart.*Open'),
      findsOneWidget,
    );

    await openResetCampaignDialog(tester);

    expect(findOrionTitle('Reset Campaign'), findsOneWidget);
    // The confirmation must describe the real reset scope — the whole
    // persisted profile, not just campaign progress.
    final confirmBody = find.textContaining('whole saved profile');
    expect(confirmBody, findsOneWidget);
    final bodyText = tester.widget<Text>(confirmBody).data!;
    for (final category in [
      'recruited members',
      'levels',
      'squad',
      'route results',
      'Endless records',
      'Scrip',
    ]) {
      expect(
        bodyText,
        contains(category),
        reason: 'confirmation must name $category',
      );
    }

    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Campaign reset.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('sector-stage-outpost-alpha')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('sector-stage-singularity-core')),
      findsOneWidget,
    );
    expectSemanticsLabel(
      tester,
      RegExp(r'The Cold Heart.*Locked'),
      findsOneWidget,
    );
    expect(findOrionTooltip('Start Wave'), findsNothing);
  });

  testWidgets('reset campaign wipes the Scrip wallet with the profile', (
    tester,
  ) async {
    // The reset rebuilds the whole aggregate — wallet included — so the
    // next load (and any view reading the committed save) sees 0 Scrip.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 5,
        Character.mio: 3,
        Character.sayo: 2,
      },
      squad: const [Character.sayo],
      scrip: 900,
    );
    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Campaign reset.'), findsOneWidget);
    expect(store.resetCalls, 1);
    expect(store.scrip, 0);
    expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
    expect(store.squad, CampaignSave.starterSquad);

    final reloaded = await store.load();
    expect(reloaded.scrip, 0);
    expect(reloaded.ownedLevels, CampaignSave.starterOwnedLevels);
    expect(reloaded.squad, CampaignSave.starterSquad);
  });

  testWidgets('reset confirmation uses OrionSurface and keeps behavior', (
    tester,
  ) async {
    final store = await storeWithResults({
      OrionCampaign.stageOneId: const StageResult(
        medal: StageMedal.clear,
        bestBaseHealth: 5,
      ),
    });
    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();
    await openResetCampaignDialog(tester);

    expect(find.byKey(const ValueKey('reset-campaign-dialog')), findsOneWidget);
    expect(find.byType(OrionSurface), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();
    expectSemanticsLabel(
      tester,
      RegExp(r'Ember Road.*Blueprint • Locked'),
      findsOneWidget,
    );
  });

  testWidgets('falls back to empty world map when progress load fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      testGamePage(
        progressStore: _TestCampaignProgressStore(loadError: StateError('no')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('Could not load campaign progress.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('sector-stage-outpost-alpha')),
      findsOneWidget,
    );
    expect(findOrionTooltip('Start Wave'), findsNothing);
  });

  testWidgets(
    'Mission improving victory keeps visible progress unchanged while saving',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );

      expect(find.text('Saving result…'), findsOneWidget);
      expect(
        store.progress.resultFor('outpost-alpha'),
        const StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
      );
    },
  );

  testWidgets('Mission save success publishes committed result', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      delaySaves: true,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(find.text('Saved.'), findsOneWidget);
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
  });

  testWidgets('Mission Replay restarts the stage after a saved victory', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      delaySaves: true,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(find.text('Saved.'), findsOneWidget);
    expect(findOrionTooltip('Replay Mission'), findsOneWidget);

    await tester.tap(findOrionTooltip('Replay Mission'));
    await tester.pumpAndSettle();

    // The mission report is gone and the stage is back in build phase.
    expect(find.text('Saved.'), findsNothing);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);
    expect(game!.snapshot.phase, GamePhase.build);
  });

  testWidgets(
    'stage launch derives module eligibility from committed progress',
    (tester) async {
      final store = await storeWithResults({
        OrionCampaign.stageOneId: const StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 5,
        ),
      });
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      expect(game!.availableRunModules, contains(RunModuleId.relayCalibration));
    },
  );

  // The primary HPA-528 lifecycle proof: a first-clear attempt must NOT carry
  // Watch Training, the pending/saved reward copy must surface, and after
  // commit a Replay on the SAME game object must refresh module eligibility.
  testWidgets(
    'first-clear commit then same-game Replay refreshes module eligibility',
    (tester) async {
      final store = _TestCampaignProgressStore(delaySaves: true);
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);

      final firstAttemptGame = game!;
      expect(
        firstAttemptGame.availableRunModules,
        isNot(contains(RunModuleId.relayCalibration)),
      );

      await publishVictory(
        tester,
        firstAttemptGame,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      expect(find.text('Blueprint recovery pending'), findsOneWidget);
      expect(
        firstAttemptGame.availableRunModules,
        isNot(contains(RunModuleId.relayCalibration)),
      );

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(find.text('Blueprint recovered: Watch Training'), findsOneWidget);

      await tester.tap(findOrionTooltip('Replay Mission'));
      await tester.pumpAndSettle();

      expect(identical(game, firstAttemptGame), isTrue);
      expect(
        firstAttemptGame.availableRunModules,
        contains(RunModuleId.relayCalibration),
      );
      expect(findOrionTooltip('Start Wave'), findsOneWidget);
    },
  );

  // Pre-existing stale-reward-on-replay regression, now fixed by the same
  // run-boundary rule that refreshes blueprints: Sunken Depot's bonus gold
  // must apply on the Replay after its first clear commits.
  testWidgets(
    'Sunken Depot first clear refreshes bonus gold on same-game Replay',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha', 'nebula-relay'}),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(
        tester,
        stageId: 'salvage-rift',
        actionLabel: 'Start Mission',
      );

      expect(game!.snapshot.gold, GameBalance.startingGold);

      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Replay Mission'));
      await tester.pumpAndSettle();

      expect(
        game!.snapshot.gold,
        GameBalance.startingGold + GameBalance.salvageRiftGoldBonus,
      );
    },
  );

  testWidgets(
    'fresh first-clear save failure reports Blueprint not recovered',
    (tester) async {
      final store = _TestCampaignProgressStore(failOnSaveIndices: {0});
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);

      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await tester.pumpAndSettle();

      expect(find.text('Blueprint not recovered'), findsOneWidget);
    },
  );

  testWidgets('failed Retry Save then success reports Blueprint recovered', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(find.text('Blueprint not recovered'), findsOneWidget);
    expect(findOrionTooltip('Retry Save'), findsOneWidget);
    store.failOnSaveIndices.clear();

    await tester.tap(findOrionTooltip('Retry Save'));
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    expect(find.text('Blueprint recovered: Watch Training'), findsOneWidget);
  });

  testWidgets('already-cleared replay suppresses blueprint reward copy', (
    tester,
  ) async {
    final store = await storeWithResults({
      OrionCampaign.stageOneId: const StageResult(
        medal: StageMedal.gold,
        bestBaseHealth: 20,
      ),
    });
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    // A worse result on a cleared stage is retained — no first-clear reward.
    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
    );
    await tester.pumpAndSettle();

    expect(find.text('Blueprint recovery pending'), findsNothing);
    expect(find.text('Blueprint not recovered'), findsNothing);
    expect(find.text('Blueprint recovered: Watch Training'), findsNothing);
  });

  // The Mission Report resolves the module generically from the mission's
  // own stage: a side-stage first clear must celebrate ITS blueprint,
  // not Alpha's.
  testWidgets(
    'side-stage first-clear Mission Report reports that stage\'s blueprint',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha', 'nebula-relay'}),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(
        tester,
        stageId: 'salvage-rift',
        actionLabel: 'Start Mission',
      );

      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      expect(find.text('Blueprint recovery pending'), findsOneWidget);
      expect(
        find.text('Scrap Workshop unlocks after this result is saved.'),
        findsOneWidget,
      );

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(find.text('Blueprint recovered: Scrap Workshop'), findsOneWidget);
    },
  );

  // HPA-415 Task 4: the Alpha lifecycle proof replayed on a non-Alpha
  // blueprint — a first Frozen Rail Yard clear must not carry Forked Lightning while
  // the save is pending, must celebrate Forked Lightning after commit, and a
  // same-object Replay must pick up the refreshed eligibility.
  testWidgets(
    'Frozen Rail Yard first-clear commit then same-game Replay refreshes Forked Lightning eligibility',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(
        tester,
        stageId: 'nebula-relay',
        actionLabel: 'Start Mission',
      );

      final firstAttemptGame = game!;
      expect(
        firstAttemptGame.availableRunModules,
        isNot(contains(RunModuleId.relayArc)),
      );

      await publishVictory(
        tester,
        firstAttemptGame,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      expect(find.text('Blueprint recovery pending'), findsOneWidget);
      expect(
        firstAttemptGame.availableRunModules,
        isNot(contains(RunModuleId.relayArc)),
      );

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(
        find.text('Blueprint recovered: Forked Lightning'),
        findsOneWidget,
      );

      await tester.tap(findOrionTooltip('Replay Mission'));
      await tester.pumpAndSettle();

      expect(identical(game, firstAttemptGame), isTrue);
      expect(
        firstAttemptGame.availableRunModules,
        contains(RunModuleId.relayArc),
      );
      expect(findOrionTooltip('Start Wave'), findsOneWidget);
    },
  );

  // HPA-415 Task 4: the retry path on a later optional stage — Void
  // Bastion's failed first-clear save reports Blueprint not recovered, and
  // Retry Save then recovers Piercing Rounds, the stage's own blueprint.
  testWidgets(
    'White Bastion failed Retry Save then success recovers Piercing Rounds',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({
          'outpost-alpha',
          'nebula-relay',
          'asteroid-foundry',
          'aurora-gate',
        }),
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(
        tester,
        stageId: 'void-bastion',
        actionLabel: 'Start Mission',
      );
      expect(
        game!.availableRunModules,
        isNot(contains(RunModuleId.siegeRounds)),
      );

      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      expect(find.text('Blueprint not recovered'), findsOneWidget);
      expect(findOrionTooltip('Retry Save'), findsOneWidget);
      store.failOnSaveIndices.clear();

      await tester.tap(findOrionTooltip('Retry Save'));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(find.text('Blueprint recovered: Piercing Rounds'), findsOneWidget);
    },
  );

  // HPA-415 Task 4: an already-cleared non-Alpha replay stays silent about
  // first-clear recovery even when the replay earns a better medal.
  testWidgets(
    'already-cleared Frozen Rail Yard replay with a better medal has no recovery fact',
    (tester) async {
      final store = await storeWithResults({
        OrionCampaign.stageOneId: const StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 1,
        ),
        'nebula-relay': const StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 1,
        ),
      });
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(
        tester,
        stageId: 'nebula-relay',
        actionLabel: 'Replay Mission',
      );

      // A strictly better result on a cleared stage is retained — the
      // first-clear reward copy must not appear.
      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      await tester.pumpAndSettle();

      expect(find.text('Blueprint recovery pending'), findsNothing);
      expect(find.text('Blueprint not recovered'), findsNothing);
      expect(find.text('Blueprint recovered: Forked Lightning'), findsNothing);
    },
  );

  // HPA-415 Task 4: reset clears a non-Alpha blueprint both ways — the map
  // node loses its Recovered status, and eligibility observed through a
  // Replay before the reset no longer survives it (the node itself locks
  // again; rules-level removal is covered by run_module_unlocks_test).
  testWidgets(
    'campaign reset removes Frozen Rail Yard recovered status and eligibility',
    (tester) async {
      final store = await storeWithResults({
        OrionCampaign.stageOneId: const StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 1,
        ),
        'nebula-relay': const StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 1,
        ),
      });
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      expectSemanticsLabel(
        tester,
        RegExp(r'Frozen Rail Yard.*Blueprint • Recovered'),
        findsOneWidget,
      );

      await startStageFromBriefing(
        tester,
        stageId: 'nebula-relay',
        actionLabel: 'Replay Mission',
      );
      expect(game!.availableRunModules, contains(RunModuleId.relayArc));

      await tester.tap(findOrionTooltip('Patrol Map').last);
      await tester.pumpAndSettle();

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      expect(find.text('Campaign reset.'), findsOneWidget);
      expectSemanticsLabel(
        tester,
        RegExp(r'Frozen Rail Yard.*Blueprint • Locked'),
        findsOneWidget,
      );
      expectSemanticsLabel(
        tester,
        RegExp(r'Blueprint • Recovered'),
        findsNothing,
      );
    },
  );

  testWidgets('mission save composes with a subsequent mission save', (
    tester,
  ) async {
    const expectedResult = StageResult(
      medal: StageMedal.gold,
      bestBaseHealth: 20,
    );
    const relayResult = StageResult(
      medal: StageMedal.silver,
      bestBaseHealth: 14,
    );
    // A non-default, subset-ordered profile: result writes must carry these
    // levels and this squad order through every composed save unchanged, and
    // each launched game must read them from committed state.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 1,
        Character.mio: 5,
        Character.sayo: 9,
        Character.tetsuo: 4,
      },
      squad: const [Character.tetsuo, Character.sayo],
      delaySaves: true,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    // The first game launches on the committed non-default squad, in order.
    expect(game!.snapshot.squadLevels.keys.toList(), [
      Character.tetsuo,
      Character.sayo,
    ]);
    expect(game!.snapshot.squadLevels.values.toList(), [4, 9]);

    await publishVictory(tester, game!, result: expectedResult);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(store.progress.resultFor('outpost-alpha'), expectedResult);
    await tester.tap(findOrionTooltip('Patrol Map').last);
    await tester.pumpAndSettle();

    await startStageFromBriefing(
      tester,
      stageId: 'nebula-relay',
      actionLabel: 'Start Mission',
    );
    // The second launch reads the same committed squad and levels.
    expect(game!.snapshot.squadLevels.keys.toList(), [
      Character.tetsuo,
      Character.sayo,
    ]);
    expect(game!.snapshot.squadLevels.values.toList(), [4, 9]);
    await publishVictory(tester, game!, result: relayResult);
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    expect(store.progress.resultFor('outpost-alpha'), expectedResult);
    expect(store.progress.resultFor('nebula-relay'), relayResult);
    // Ownership and squad carry through every composed save untouched.
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.mio: 5,
      Character.sayo: 9,
      Character.tetsuo: 4,
    });
    expect(store.squad, [Character.tetsuo, Character.sayo]);
  });

  testWidgets('Mission save failure reports unchanged progress', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      scrip: 300,
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(find.text('Save failed — progress unchanged.'), findsOneWidget);
    expect(find.text('Could not save campaign progress.'), findsNothing);
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
    );
    // The failed write credited nothing: the wallet is the committed 300.
    expect(store.scrip, 300);
  });

  testWidgets('Mission Retry Save retries once and can commit', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(findOrionTooltip('Retry Save'), findsOneWidget);
    expect(store.saveCalls, 1);
    store.failOnSaveIndices.clear();

    await tester.tap(findOrionTooltip('Retry Save'));
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    expect(store.saveCalls, 2);
    expect(find.text('Saved.'), findsOneWidget);
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
  });

  testWidgets('a retained best still pays the captured award exactly once', (
    tester,
  ) async {
    // Seeded prior is strictly better than the replay below (same medal,
    // more HP left), so the record must be retained — while the captured
    // award still credits exactly once.
    final store = _TestCampaignProgressStore(
      progress: CampaignProgress(
        bestResultsByStageId: const {
          'outpost-alpha': StageResult(
            medal: StageMedal.gold,
            bestBaseHealth: 30,
          ),
        },
      ),
      delaySaves: true,
    );
    final feedback = _CueCountingFeedback();
    OrionDefenseGame? game;
    Widget host() => testGamePage(
      progressStore: store,
      onGameCreated: (created) => game = created,
      gameFeedback: feedback,
    );

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      gold: 0,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    await tester.pump();

    // In flight: the award is not on disk yet, so no cue. Replay gold on
    // Alpha pays a positive 150.
    expect(feedback.scripGainedCalls, 0);

    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(find.text('Result saved. Best medal unchanged.'), findsOneWidget);
    expect(store.scrip, 150);
    expect(feedback.scripGainedCalls, 1);
    // The worse replay stays off the record: the persisted result still
    // equals the strictly better seeded best.
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.gold, bestBaseHealth: 30),
    );

    // A genuine in-place rebuild of the mounted page — the committed
    // report included — re-emits nothing: the cue belongs to the commit,
    // not to any build.
    final cuesBeforeRebuild = feedback.cueSnapshot();
    await rebuildMountedPage(tester, host);
    expect(find.text('Result saved. Best medal unchanged.'), findsOneWidget);
    expect(feedback.cueSnapshot(), cuesBeforeRebuild);
  });

  testWidgets('the Scrip gain cue waits for the successful retry', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    final feedback = _CueCountingFeedback();
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
        gameFeedback: feedback,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      gold: 0,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(findOrionTooltip('Retry Save'), findsOneWidget);
    expect(store.scrip, 0);
    expect(feedback.scripGainedCalls, 0);

    store.failOnSaveIndices.clear();
    await tester.tap(findOrionTooltip('Retry Save'));
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    expect(store.saveCalls, 2);
    expect(find.text('Saved.'), findsOneWidget);
    expect(store.scrip, 150);
    expect(feedback.scripGainedCalls, 1);
  });

  testWidgets('a defeat never queues a payout or a Scrip cue', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
    );
    final feedback = _CueCountingFeedback();
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
        gameFeedback: feedback,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');
    final savesAfterLaunch = store.saveCalls;

    await publishLoss(tester, game!);
    await tester.pump();
    await tester.pump();

    expect(find.text('MISSION FAILED'), findsOneWidget);
    // No victory, no reward rows: neither the leftover nor the Scrip total
    // may appear on a lost campaign mission.
    expect(find.textContaining('Leftover gold'), findsNothing);
    expect(find.textContaining('Scrip credited'), findsNothing);
    expect(store.saveCalls, savesAfterLaunch);
    expect(feedback.scripGainedCalls, 0);
  });

  testWidgets('Mission Retry Save is single-flight on rapid taps', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      scrip: 300,
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      gold: 0,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(findOrionTooltip('Retry Save'), findsOneWidget);
    expect(store.saveCalls, 1);
    store.failOnSaveIndices.clear();

    // Both taps happen before the first retry completion. The save-state
    // guard must collapse them into one additional queued write — and the
    // wallet must credit the captured award exactly once.
    final retryButton = findOrionTooltip('Retry Save');
    await tester.tap(retryButton);
    await tester.tap(retryButton);
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);

    expect(store.saveCalls, 2);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    expect(store.saveCalls, 2);
    expect(find.text('Saved.'), findsOneWidget);
    expect(store.scrip, 450);
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
  });

  testWidgets('Mission loss does not write campaign progress', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      scrip: 500,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    final snapshot = game!.stateNotifier.value;
    game!.stateNotifier.value = GameSnapshot(
      phase: GamePhase.lost,
      gold: snapshot.gold,
      baseHealth: 0,
      startingBaseHealth: snapshot.startingBaseHealth,
      waveNumber: snapshot.waveNumber,
      missionWaveTotal: snapshot.missionWaveTotal,
      wavesCleared: snapshot.wavesCleared,
      stageId: snapshot.stageId,
      unlockedTowerTypes: snapshot.unlockedTowerTypes,
      squad: snapshot.squad,
      squadLevels: snapshot.squadLevels,
      stageModifiers: snapshot.stageModifiers,
      nextWavePreview: null,
      selectedCell: null,
      selectedTower: null,
      feedback: null,
      isPaused: false,
      speedMultiplier: 1,
      autoStartEnabled: false,
      autoStartCountdownRemaining: null,
      acquiredRunModules: snapshot.acquiredRunModules,
    );
    await tester.pump();

    expect(find.text('MISSION FAILED'), findsOneWidget);
    expect(store.saveCalls, 0);
    // A loss is never a Scrip event: the wallet stays exactly as committed.
    expect(store.scrip, 500);
    expect(
      find.descendant(
        of: find.byType(MissionReportPanel),
        matching: find.textContaining('Scrip'),
      ),
      findsNothing,
    );
  });

  testWidgets('Mission Retry survives consecutive losses', (tester) async {
    // Regression: _restartFromMissionReport cleared _missionStageId, which is
    // only restored by _startStage (world-map re-launch) or _handleStageWon
    // (win). A loss does neither, so loss → Retry → loss → Retry hit the
    // `_missionStageId!` null check on the second retry.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    // First loss → Retry.
    await publishLoss(tester, game!);
    expect(find.text('MISSION FAILED'), findsOneWidget);
    await tester.tap(findOrionTooltip('Retry'));
    await tester.pumpAndSettle();
    expect(game!.snapshot.phase, GamePhase.build);

    // Second loss → Retry. Previously crashed on `_missionStageId!`.
    await publishLoss(tester, game!);
    expect(find.text('MISSION FAILED'), findsOneWidget);
    await tester.tap(findOrionTooltip('Retry'));
    await tester.pumpAndSettle();
    expect(game!.snapshot.phase, GamePhase.build);
    expect(store.saveCalls, 0);
  });

  testWidgets('Mission Retry is safe under rapid taps on a loss', (
    tester,
  ) async {
    // A fast double-tap on Retry before the report rebuilds reaches the same
    // `_missionStageId!` null assertion as the consecutive-loss path.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishLoss(tester, game!);
    final retryButton = findOrionTooltip('Retry');
    expect(retryButton, findsOneWidget);

    // Both taps land before the report rebuilds.
    await tester.tap(retryButton);
    await tester.tap(retryButton);
    await tester.pumpAndSettle();

    expect(game!.snapshot.phase, GamePhase.build);
    expect(store.saveCalls, 0);
  });

  testWidgets('Mission World Map exit stays blocked while saving', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      delaySaves: true,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    game!.returnToMap();
    await tester.pump();

    expect(find.text('Saving result…'), findsOneWidget);
    expect(find.text('MAP'), findsNothing);

    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();
  });

  testWidgets('World Map stays reachable while a build cell is selected', (
    tester,
  ) async {
    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);
    await tester.pumpAndSettle();

    const cell = GridPosition(7, 11);
    game!.handleBoardTap(game!.boardCellCenter(cell));
    await tester.pump();
    expect(game!.snapshot.selectedCell, cell);
    expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);

    expect(
      findOrionTooltip('Patrol Map'),
      findsWidgets,
      reason: 'selecting a build cell must not hide the only map exit',
    );
    await tester.tap(findOrionTooltip('Patrol Map').last);
    await tester.pumpAndSettle();
    expect(find.text('MAP'), findsOneWidget);
  });

  testWidgets('an active wave exposes no actionable map exit', (tester) async {
    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);
    await tester.pumpAndSettle();

    game!.startWave();
    await tester.pump();
    expect(game!.snapshot.phase, GamePhase.wave);

    final handle = tester.ensureSemantics();
    try {
      await tester.pump();
      final exits = find.bySemanticsLabel('Patrol Map');
      for (var index = 0; index < exits.evaluate().length; index += 1) {
        expect(
          tester.getSemantics(exits.at(index)),
          matchesSemantics(
            label: 'Patrol Map',
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
          reason: 'an active wave must never offer an actionable map exit',
        );
      }
    } finally {
      handle.dispose();
    }

    final chip = findOrionTooltip('Patrol Map');
    if (chip.evaluate().isNotEmpty) {
      await tester.tap(chip.last, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(find.text('MAP'), findsNothing);
    expect(game!.snapshot.phase, GamePhase.wave);
  });

  testWidgets('a paused wave exposes no actionable map exit', (tester) async {
    OrionDefenseGame? game;
    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);
    await tester.pumpAndSettle();

    game!.startWave();
    game!.togglePause();
    await tester.pump();
    expect(game!.snapshot.phase, GamePhase.wave);
    expect(game!.snapshot.isPaused, isTrue);

    final handle = tester.ensureSemantics();
    try {
      await tester.pump();
      final exits = find.bySemanticsLabel('Patrol Map');
      for (var index = 0; index < exits.evaluate().length; index += 1) {
        expect(
          tester.getSemantics(exits.at(index)),
          matchesSemantics(
            label: 'Patrol Map',
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
          reason: 'a paused wave must never offer an actionable map exit',
        );
      }
    } finally {
      handle.dispose();
    }

    final chip = findOrionTooltip('Patrol Map');
    if (chip.evaluate().isNotEmpty) {
      await tester.tap(chip.last, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(find.text('MAP'), findsNothing);
    expect(game!.snapshot.isPaused, isTrue);
  });

  testWidgets(
    'endless waves past the scripted count still show no first-mission '
    'guide',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          firstMissionGuideStore: InMemoryFirstMissionGuideStore(
            completed: false,
          ),
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');
      await tester.pumpAndSettle();
      expect(game!.mode, RunMode.endless);
      expect(find.byType(FirstMissionGuideCallout), findsNothing);

      await publishEndlessWaveClear(tester, game!, 8);
      await tester.pumpAndSettle();

      expect(game!.snapshot.waveNumber, 9);
      expect(game!.snapshot.missionWaveTotal, isNull);
      expect(find.byType(FirstMissionGuideCallout), findsNothing);
      expect(find.textContaining('Wave 9 of 8'), findsNothing);
    },
  );

  testWidgets('Mission failed exit leaves an unsaved breadcrumb', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      gold: 0,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Patrol Map (Unsaved)'));
    await tester.pumpAndSettle();

    expect(find.text('MAP'), findsOneWidget);
    expect(
      find.text('Mission result and 150 Scrip were not saved.'),
      findsOneWidget,
    );
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
    );
    // The World Map derives its display from the page's in-memory _progress,
    // not the backing store. A regression that optimistically mutated
    // _progress before the save completed (e.g. reintroducing nextProgress:)
    // would show the unsaved Gold medal here while every store assertion
    // above stays green. Alpha must still display the previously committed
    // Clear result.
    expectSemanticsLabel(
      tester,
      RegExp(r'Ember Road.*Medal • Clear'),
      findsOneWidget,
    );
    expectSemanticsLabel(
      tester,
      RegExp(r'Ember Road.*Medal • Gold'),
      findsNothing,
    );

    // The unsaved-result notice stays on the map across a Camp visit —
    // Camp shows its own (empty) message slot and the notice returns
    // with the map, once.
    await tester.tap(findOrionTooltip('Camp'));
    await tester.pumpAndSettle();
    expect(
      find.text('Mission result and 150 Scrip were not saved.'),
      findsNothing,
    );
    await tester.tap(findOrionTooltip('Patrol Map'));
    await tester.pumpAndSettle();
    expect(find.text('MAP'), findsOneWidget);
    expect(
      find.text('Mission result and 150 Scrip were not saved.'),
      findsOneWidget,
    );
  });

  testWidgets('Mission delayed failure after disposal is setState safe', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');
    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(store.saveCalls, 1);
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
    );
  });

  testWidgets('Endless launch is offered only after a committed clear', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(endlessBest: 3),
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    // Unlocked but uncleared: Frozen Rail Yard opens on the Alpha clear yet has
    // no committed result, so the sheet keeps the single mission launch.
    await openStageBriefingFromMap(tester, stageId: 'nebula-relay');
    expect(findOrionTooltip('Start Mission'), findsOneWidget);
    expect(findOrionTooltip('Endless'), findsNothing);
    expect(find.text('No endless run yet'), findsNothing);
    expect(find.textContaining('Endless best:'), findsNothing);
    await tester.tap(findOrionTooltip('Dismiss'));
    await tester.pumpAndSettle();

    // The committed Alpha clear offers Endless and surfaces the saved best.
    await openStageBriefingFromMap(tester);
    expect(findOrionTooltip('Replay Mission'), findsOneWidget);
    expect(findOrionTooltip('Endless'), findsOneWidget);
    expect(find.text('Endless best: 3 waves'), findsOneWidget);
  });

  testWidgets('Endless launch mounts an endless run with the endless HUD', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(),
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');
    await tester.pumpAndSettle();

    expect(game, isNotNull);
    expect(game!.mode, RunMode.endless);
    expect(game!.snapshot.isEndless, isTrue);
    expect(game!.snapshot.missionWaveTotal, isNull);
    expectSemanticsLabel(
      tester,
      'Ember Road. Endless. Wave 1, Build',
      findsOneWidget,
    );
    expect(find.text('Wave 1 of 8'), findsNothing);
  });

  testWidgets('Endless wave clears save the best and lower runs keep it', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(),
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await tester.pumpAndSettle();
    expect(store.progress.endlessBestFor('outpost-alpha'), 4);

    await publishEndlessWaveClear(tester, game!, 7);
    await tester.pumpAndSettle();
    expect(store.progress.endlessBestFor('outpost-alpha'), 7);
    expect(store.saveCalls, 2);
    // Endless writes never touch the mission result or award rewards.
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
    );

    await publishLoss(tester, game!);
    await tester.pump();
    expect(find.text('ENDLESS RUN OVER'), findsOneWidget);
    expectSemanticsLabel(tester, 'Endless Run Over', findsOneWidget);
    expect(find.text('New best!'), findsOneWidget);
    expect(find.text('Saved.'), findsOneWidget);
    expect(find.text('R&D'), findsNothing);
    await tester.ensureVisible(find.text('MISSION DETAILS'));
    await tester.tap(find.text('MISSION DETAILS'));
    await tester.pump();
    expect(find.text('Survived 7 waves'), findsOneWidget);

    // Replay keeps the endless mode and recaptures the committed best.
    await tester.tap(findOrionTooltip('Replay Endless'));
    await tester.pumpAndSettle();
    expect(game!.mode, RunMode.endless);
    expect(game!.snapshot.phase, GamePhase.build);
    expect(game!.snapshot.isEndless, isTrue);

    // A run that does not beat the saved best never queues a write.
    await publishEndlessWaveClear(tester, game!, 3);
    await tester.pumpAndSettle();
    expect(store.saveCalls, 2);
    expect(store.progress.endlessBestFor('outpost-alpha'), 7);

    await publishLoss(tester, game!);
    await tester.pump();
    expect(find.text('Best: 7 waves'), findsOneWidget);
    expect(find.text('Best result already saved.'), findsOneWidget);
    await tester.ensureVisible(find.text('MISSION DETAILS'));
    await tester.tap(find.text('MISSION DETAILS'));
    await tester.pump();
    expect(find.text('Survived 3 waves'), findsOneWidget);
  });

  testWidgets('endless best saves play no Scrip gain cue', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(),
    );
    final feedback = _CueCountingFeedback();
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
        gameFeedback: feedback,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await tester.pumpAndSettle();

    expect(store.progress.endlessBestFor('outpost-alpha'), 4);
    expect(feedback.scripGainedCalls, 0);
    expect(feedback.characterLeveledUpCalls, 0);
  });

  testWidgets('Endless run never shows the first-mission guide', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(),
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        firstMissionGuideStore: InMemoryFirstMissionGuideStore(
          completed: false,
        ),
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();

    // Control: the same Alpha under the mission mode is guide-eligible.
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');
    expect(find.byType(FirstMissionGuideCallout), findsOneWidget);
    game!.returnToMap();
    await tester.pumpAndSettle();

    await startStageFromBriefing(tester, actionLabel: 'Endless');
    expect(game!.mode, RunMode.endless);
    expect(game!.snapshot.isEndless, isTrue);
    expect(find.byType(FirstMissionGuideCallout), findsNothing);
  });

  testWidgets('Endless best is cleared by reset campaign', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(endlessBest: 6),
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(store.progress.endlessBestFor('outpost-alpha'), isNull);
    expect(store.progress.isCleared('outpost-alpha'), isFalse);

    // Without the committed clear the briefing no longer offers Endless.
    await openStageBriefingFromMap(tester);
    expect(findOrionTooltip('Start Mission'), findsOneWidget);
    expect(findOrionTooltip('Endless'), findsNothing);
    expect(find.textContaining('Endless best:'), findsNothing);
  });

  testWidgets(
    'Endless defeat waits on the pending best write before enabling exits',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      await publishEndlessWaveClear(tester, game!, 5);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      await publishLoss(tester, game!);
      await tester.pump();
      expect(find.text('ENDLESS RUN OVER'), findsOneWidget);
      expect(find.text('Saving result…'), findsOneWidget);
      // Both report exits stay disabled while the best write is in flight.
      expect(reportActionOnPressed(tester, 'Replay Endless'), isNull);
      expect(reportActionOnPressed(tester, 'Patrol Map'), isNull);

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(find.text('Saved.'), findsOneWidget);
      expect(reportActionOnPressed(tester, 'Replay Endless'), isNotNull);
      expect(reportActionOnPressed(tester, 'Patrol Map'), isNotNull);

      await tester.tap(findOrionTooltip('Replay Endless'));
      await tester.pumpAndSettle();
      expect(game!.snapshot.phase, GamePhase.build);
      expect(game!.snapshot.isEndless, isTrue);

      // The replayed run sees the committed best: clearing the same count is
      // a no-op while the next higher count queues a fresh write.
      await publishEndlessWaveClear(tester, game!, 5);
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      await publishEndlessWaveClear(tester, game!, 6);
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();
      expect(store.progress.endlessBestFor('outpost-alpha'), 6);
    },
  );

  testWidgets(
    'Endless failed final write offers Retry Save that commits the run score',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      await publishEndlessWaveClear(tester, game!, 4);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      await publishLoss(tester, game!);
      await tester.pump();
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      expect(find.text('Save failed — progress unchanged.'), findsOneWidget);
      expect(findOrionTooltip('Retry Save'), findsOneWidget);
      expect(findOrionTooltip('Patrol Map (Unsaved)'), findsOneWidget);
      expect(store.progress.endlessBestFor('outpost-alpha'), isNull);

      await tester.tap(findOrionTooltip('Retry Save'));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(find.text('Saved.'), findsOneWidget);
      expect(store.progress.endlessBestFor('outpost-alpha'), 4);
    },
  );

  testWidgets('Endless failed final write names the committed mid-run best', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(),
      delaySaves: true,
      failOnSaveIndices: {1},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    // Wave 4's record write commits; wave 7's fails. The report must name
    // the standing record — "progress unchanged" would be a lie here.
    await publishEndlessWaveClear(tester, game!, 4);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();
    expect(store.progress.endlessBestFor('outpost-alpha'), 4);

    await publishEndlessWaveClear(tester, game!, 7);
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);

    await publishLoss(tester, game!);
    await tester.pump();
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    expect(find.text('Save failed — best 4 waves kept.'), findsOneWidget);
    expect(find.text('Save failed — progress unchanged.'), findsNothing);
    expect(findOrionTooltip('Retry Save'), findsOneWidget);
    expect(store.progress.endlessBestFor('outpost-alpha'), 4);
  });

  testWidgets(
    'Endless Retry Save queues once while a retry is already in flight',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
        // The best write fails, and a duplicate retry (index 2) would fail
        // too if it ever queued.
        failOnSaveIndices: {0, 2},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');
      await tester.pumpAndSettle();

      await publishEndlessWaveClear(tester, game!, 4);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await publishLoss(tester, game!);
      await tester.pump();
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(findOrionTooltip('Retry Save'), findsOneWidget);

      // Two activations before the retry's rebuild: the second must not
      // queue a duplicate of the same score. Without a guard it sits in
      // the serialized queue behind the first retry, then its configured
      // failure flips the committed record's report back to failed.
      await tester.tap(findOrionTooltip('Retry Save'));
      await tester.tap(findOrionTooltip('Retry Save'));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);

      store.saveCompletions.last.complete();
      await tester.pumpAndSettle();
      expect(store.saveCalls, 2);

      for (final pending in store.saveCompletions) {
        if (!pending.isCompleted) pending.complete();
      }
      await tester.pumpAndSettle();
      expect(store.progress.endlessBestFor('outpost-alpha'), 4);
      expect(find.text('Saved.'), findsOneWidget);
      expect(reportActionOnPressed(tester, 'Replay Endless'), isNotNull);
    },
  );

  testWidgets('Endless failed final write still allows an unsaved exit', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(),
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

    await publishLoss(tester, game!);
    await tester.pump();
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();

    expect(find.text('Save failed — progress unchanged.'), findsOneWidget);
    await tester.tap(findOrionTooltip('Patrol Map (Unsaved)'));
    await tester.pumpAndSettle();

    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('Endless best was not saved.'), findsOneWidget);
    expect(store.progress.endlessBestFor('outpost-alpha'), isNull);
  });

  testWidgets(
    'Endless failed final write names committed best when leaving to map',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
        failOnSaveIndices: {1},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      // Wave 4 commits; wave 7 fails.
      await publishEndlessWaveClear(tester, game!, 4);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(store.progress.endlessBestFor('outpost-alpha'), 4);

      await publishEndlessWaveClear(tester, game!, 7);
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);

      await publishLoss(tester, game!);
      await tester.pump();
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(find.text('Save failed — best 4 waves kept.'), findsOneWidget);
      await tester.tap(findOrionTooltip('Patrol Map (Unsaved)'));
      await tester.pumpAndSettle();

      expect(find.text('MAP'), findsOneWidget);
      expect(
        find.text('Endless save failed — best 4 waves kept.'),
        findsOneWidget,
      );
      expect(store.progress.endlessBestFor('outpost-alpha'), 4);
    },
  );

  testWidgets(
    'in-game World Map button during in-flight Endless save reports feedback',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      await publishEndlessWaveClear(tester, game!, 4);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      // Tapping the in-game World Map button while save is in flight.
      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pump();

      expect(find.text('MAP'), findsNothing);
      expect(
        find.text('Saving Endless best… Finish saving before returning.'),
        findsOneWidget,
      );

      // After save settles, returning to map works.
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pumpAndSettle();
      expect(find.text('MAP'), findsOneWidget);
    },
  );

  testWidgets(
    'earlier failed Endless write replaced by later queued write does not report failure',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      await publishEndlessWaveClear(tester, game!, 4);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await publishEndlessWaveClear(tester, game!, 7);
      await tester.pump();

      // First best save fails.
      store.saveCompletions[0].complete();
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      await tester.pump();

      // Failure toast is suppressed because write 2 is queued.
      expect(find.text('Could not save campaign progress.'), findsNothing);

      // Second best save succeeds.
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(store.progress.endlessBestFor('outpost-alpha'), 7);
    },
  );

  testWidgets(
    'Endless queued writes keep the report saving until the last settles',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      await publishEndlessWaveClear(tester, game!, 4);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      // The second clear queues behind the in-flight write — the serialized
      // queue has not reached the store for it yet.
      await publishEndlessWaveClear(tester, game!, 7);
      await tester.pump();
      expect(store.saveCalls, 1);

      await publishLoss(tester, game!);
      await tester.pump();
      expect(find.text('Saving result…'), findsOneWidget);

      // The first commit's callback ran while the second write still counted
      // in _pendingSaves, so it must not unblock the report actions.
      store.saveCompletions[0].complete();
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      await tester.pump();
      expect(find.text('Saving result…'), findsOneWidget);
      expect(reportActionOnPressed(tester, 'Replay Endless'), isNull);
      expect(reportActionOnPressed(tester, 'Patrol Map'), isNull);

      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();
      expect(find.text('Saved.'), findsOneWidget);
      expect(reportActionOnPressed(tester, 'Replay Endless'), isNotNull);
      // The larger queued score is what disk keeps.
      expect(store.progress.endlessBestFor('outpost-alpha'), 7);
    },
  );

  testWidgets(
    'Endless zero-wave and non-improving losses report saved with no write',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(endlessBest: 5),
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');
      await tester.pumpAndSettle();

      // Wave-1 defeat clears nothing: the seeded saved state writes nothing
      // and both exit actions work immediately.
      await publishLoss(tester, game!);
      await tester.pump();
      expect(find.text('ENDLESS RUN OVER'), findsOneWidget);
      expect(find.text('Best: 5 waves'), findsOneWidget);
      expect(find.text('Best result already saved.'), findsOneWidget);
      expect(store.saveCalls, 0);
      await tester.ensureVisible(find.text('MISSION DETAILS'));
      await tester.tap(find.text('MISSION DETAILS'));
      await tester.pump();
      expect(find.text('Survived 0 waves'), findsOneWidget);

      await tester.tap(findOrionTooltip('Replay Endless'));
      await tester.pumpAndSettle();
      expect(game!.snapshot.phase, GamePhase.build);
      expect(game!.snapshot.isEndless, isTrue);

      // A run that does not beat the saved best never queues a write.
      await publishEndlessWaveClear(tester, game!, 3);
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);

      await publishLoss(tester, game!);
      await tester.pump();
      expect(find.text('Best: 5 waves'), findsOneWidget);
      expect(find.text('Best result already saved.'), findsOneWidget);
      expect(reportActionOnPressed(tester, 'Patrol Map'), isNotNull);
      await tester.tap(find.text('Patrol Map'));
      await tester.pumpAndSettle();
      expect(find.text('MAP'), findsOneWidget);
    },
  );

  testWidgets(
    'Endless first-attempt zero-wave loss reports no record and briefing agrees',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');
      await tester.pumpAndSettle();

      await publishLoss(tester, game!);
      await tester.pump();
      expect(find.text('ENDLESS RUN OVER'), findsOneWidget);
      expect(find.text('No endless best yet'), findsOneWidget);
      expect(find.textContaining('New best'), findsNothing);
      expect(find.text('No result to save.'), findsOneWidget);
      expect(find.text('Best result already saved.'), findsNothing);
      expect(store.saveCalls, 0);
      expect(reportActionOnPressed(tester, 'Replay Endless'), isNotNull);
      expect(reportActionOnPressed(tester, 'Patrol Map'), isNotNull);

      await tester.tap(find.text('Patrol Map'));
      await tester.pumpAndSettle();
      expect(find.text('MAP'), findsOneWidget);

      await openStageBriefingFromMap(tester);
      expect(find.text('No endless run yet'), findsOneWidget);
      expect(findOrionTooltip('Endless'), findsOneWidget);
    },
  );

  testWidgets(
    'Endless save failure during an active run surfaces feedback and recovers',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      await publishEndlessWaveClear(tester, game!, 2);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pump();
      await tester.pump();

      // The run is still active, so the suppressed default toast is re-raised
      // through the game feedback channel instead of the report.
      expect(game!.snapshot.isEnded, isFalse);
      expect(game!.snapshot.feedback, 'Could not save campaign progress.');
      expect(find.text('Could not save campaign progress.'), findsOneWidget);

      // The next improving wave recovers: a fresh write commits the best.
      await publishEndlessWaveClear(tester, game!, 3);
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();
      expect(store.progress.endlessBestFor('outpost-alpha'), 3);

      await publishLoss(tester, game!);
      await tester.pump();
      expect(find.text('Saved.'), findsOneWidget);
      expect(reportActionOnPressed(tester, 'Replay Endless'), isNotNull);

      await tester.tap(find.text('Patrol Map'));
      await tester.pumpAndSettle();
      expect(find.text('MAP'), findsOneWidget);
      expect(find.text('Could not save campaign progress.'), findsNothing);
    },
  );

  testWidgets('ordinary mission loss keeps the plain retry actions', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithAlphaCleared(),
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishLoss(tester, game!);
    await tester.pump();
    expect(find.text('MISSION FAILED'), findsOneWidget);
    expect(findOrionTooltip('Retry'), findsOneWidget);
    expect(find.text('Patrol Map'), findsOneWidget);
    expect(findOrionTooltip('Retry Save'), findsNothing);
    expect(find.text('Saved.'), findsNothing);
    expect(find.text('Best result already saved.'), findsNothing);
  });

  testWidgets('queued endless saves drain in order while the map exit stays '
      'gated', (tester) async {
    // The serialized save queue composes each payload on the last committed
    // state: a second endless best queued behind the first still writes
    // after it drains, and the mission exit stays gated until the queue
    // empties. A non-default, subset-ordered profile must ride through every
    // queued write untouched — and launch the game with its own levels.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 1,
        Character.mio: 6,
        Character.kaito: 8,
        Character.sayo: 3,
      },
      squad: const [Character.sayo, Character.kaito],
      delaySaves: true,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    // The endless launch also reads the committed non-default squad.
    expect(game!.snapshot.squadLevels.keys.toList(), [
      Character.sayo,
      Character.kaito,
    ]);
    expect(game!.snapshot.squadLevels.values.toList(), [3, 8]);

    await publishEndlessWaveClear(tester, game!, 4);
    await publishEndlessWaveClear(tester, game!, 7);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

    // Save A is in flight, save B is queued behind it — the exit is gated.
    game!.returnToMap();
    await tester.pump();
    expect(find.text('MAP'), findsNothing);

    // Save A drains but B is still pending, so the exit stays gated.
    store.saveCompletions[0].complete();
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    game!.returnToMap();
    await tester.pump();
    expect(find.text('MAP'), findsNothing);

    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    game!.returnToMap();
    await tester.pumpAndSettle();
    expect(find.text('MAP'), findsOneWidget);
    expect(store.saveCalls, 2);
    // The queued saves committed in order: the later best (7) survives.
    expect(store.progress.endlessBestFor('outpost-alpha'), 7);
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.mio: 6,
      Character.kaito: 8,
      Character.sayo: 3,
    });
    expect(store.squad, [Character.sayo, Character.kaito]);
  });

  testWidgets('queued endless saves compose on the committed aggregate and '
      'keep the Scrip wallet', (tester) async {
    // Save B is queued while save A is in flight: B's payload builds on A's
    // committed result, so the wallet and roster ride through both writes
    // untouched (HPA-923 task 2 — no reconstruction may zero the wallet).
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 1,
        Character.mio: 6,
        Character.kaito: 8,
      },
      squad: const [Character.mio, Character.kaito],
      scrip: 750,
      delaySaves: true,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await publishEndlessWaveClear(tester, game!, 7);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

    // Wave 7's write is already queued behind the in-flight wave-4 write:
    // the queue serializes them — only save A has reached the store.
    expect(store.saveCalls, 1);

    // Save A drains first; save B was queued behind it and now runs.
    store.saveCompletions[0].complete();
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    expect(store.progress.endlessBestFor('outpost-alpha'), 7);
    expect(store.scrip, 750);
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.mio: 6,
      Character.kaito: 8,
    });
    expect(store.squad, [Character.mio, Character.kaito]);

    // The same aggregate survives the load path a restarted page would take.
    final reloaded = await store.load();
    expect(reloaded.scrip, 750);
    expect(reloaded.progress.endlessBestFor('outpost-alpha'), 7);
    expect(reloaded.ownedLevels, store.ownedLevels);
    expect(reloaded.squad, store.squad);
  });

  testWidgets('a failed second write keeps the last committed Scrip and '
      'roster', (tester) async {
    // Write A commits (best 4); write B fails. The committed aggregate —
    // not the attempted payload — is what every later view and reload sees.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 1,
        Character.mio: 6,
        Character.sayo: 3,
      },
      squad: const [Character.mio, Character.sayo],
      scrip: 750,
      delaySaves: true,
      failOnSaveIndices: {1},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();
    expect(store.progress.endlessBestFor('outpost-alpha'), 4);

    await publishEndlessWaveClear(tester, game!, 7);
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    await publishLoss(tester, game!);
    await tester.pump();
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    // Nothing from the failed payload advanced: committed best stays 4 and
    // the wallet and roster are exactly what write A committed.
    expect(find.text('Save failed — best 4 waves kept.'), findsOneWidget);
    expect(store.progress.endlessBestFor('outpost-alpha'), 4);
    expect(store.scrip, 750);
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.mio: 6,
      Character.sayo: 3,
    });
    expect(store.squad, [Character.mio, Character.sayo]);

    final reloaded = await store.load();
    expect(reloaded.scrip, 750);
    expect(reloaded.progress.endlessBestFor('outpost-alpha'), 4);
  });

  testWidgets('a queued second write still commits after the in-flight '
      'first write fails', (tester) async {
    // Write B is issued while write A is in flight; A then fails. The
    // queue must not be poisoned: B still builds on the committed
    // aggregate and persists its own delta — a queue that dies on the
    // first failure, or that replays A's payload for B, fails this test.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 1,
        Character.mio: 6,
        Character.kaito: 8,
      },
      squad: const [Character.mio, Character.kaito],
      scrip: 750,
      delaySaves: true,
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await publishEndlessWaveClear(tester, game!, 7);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    // Wave 7's write is already queued behind in-flight write A: only A
    // has reached the store so far.
    expect(store.saveCalls, 1);

    // A fails; B runs anyway and commits on the committed aggregate.
    store.saveCompletions[0].complete();
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    // B persisted its own delta (best 7) despite A's failure. A's failure
    // is superseded by the newer queued write — no failure banner for the
    // player, and the wallet and roster rode through untouched.
    expect(store.saveCalls, 2);
    expect(store.progress.endlessBestFor('outpost-alpha'), 7);
    expect(store.scrip, 750);
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.mio: 6,
      Character.kaito: 8,
    });
    expect(store.squad, [Character.mio, Character.kaito]);
    expect(find.text('Could not save campaign progress.'), findsNothing);

    // Committed-profile probe, not just storage: a stale page aggregate
    // would surface here — the fresh briefing reads its endless best
    // straight from _committed.
    await publishLoss(tester, game!);
    await tester.pump();
    expect(find.text('Saved.'), findsOneWidget);
    await tester.tap(find.text('Patrol Map'));
    await tester.pumpAndSettle();
    await openStageBriefingFromMap(tester);
    expect(find.text('Endless best: 7 waves'), findsOneWidget);

    final reloaded = await store.load();
    expect(reloaded.scrip, 750);
    expect(reloaded.progress.endlessBestFor('outpost-alpha'), 7);
    expect(reloaded.ownedLevels, store.ownedLevels);
    expect(reloaded.squad, store.squad);
  });

  testWidgets('a queued second write that fails leaves the first write '
      'committed and reports live', (tester) async {
    // Write B is issued while write A is in flight; A commits, B fails.
    // Nothing from B's payload may advance: the committed aggregate keeps
    // exactly what A wrote, and the live run surfaces the failure.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 1,
        Character.mio: 6,
        Character.kaito: 8,
      },
      squad: const [Character.mio, Character.kaito],
      scrip: 750,
      delaySaves: true,
      failOnSaveIndices: {1},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await publishEndlessWaveClear(tester, game!, 7);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    expect(store.saveCalls, 1);

    store.saveCompletions[0].complete();
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();

    // Only A's delta is on disk and in the committed aggregate; B's
    // failure reports on the still-running game.
    expect(store.saveCalls, 2);
    expect(store.progress.endlessBestFor('outpost-alpha'), 4);
    expect(store.scrip, 750);
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.mio: 6,
      Character.kaito: 8,
    });
    expect(store.squad, [Character.mio, Character.kaito]);
    expect(find.text('Could not save campaign progress.'), findsOneWidget);

    // Reload immediately after B's failure — before any later write — so
    // the outcome B failed into is what's asserted, not a superseding one.
    final failedReload = await store.load();
    expect(failedReload.scrip, 750);
    expect(failedReload.progress.endlessBestFor('outpost-alpha'), 4);

    // Committed-state UI probe: the ended report projects its saved best
    // straight from _committed — a stale page aggregate would render a
    // different "kept" best than the one write A committed.
    await publishLoss(tester, game!);
    await tester.pump();
    expect(find.text('Save failed — best 4 waves kept.'), findsOneWidget);
    expect(reportActionOnPressed(tester, 'Retry Save'), isNotNull);

    final reloaded = await store.load();
    expect(reloaded.scrip, 750);
    expect(reloaded.progress.endlessBestFor('outpost-alpha'), 4);
    expect(reloaded.ownedLevels, store.ownedLevels);
    expect(reloaded.squad, store.squad);
  });

  testWidgets('a write issued after a queued write fails recomposes on '
      'the committed aggregate', (tester) async {
    // Continuation counterpart to the second-write-failure case: the run
    // keeps going after a failed write, and the next cleared wave issues
    // a fresh write that must compose on the committed aggregate — the
    // failed payload's best never leaks into it.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      ownedLevels: const {
        Character.haruto: 1,
        Character.mio: 6,
        Character.kaito: 8,
      },
      squad: const [Character.mio, Character.kaito],
      scrip: 750,
      delaySaves: true,
      failOnSaveIndices: {1},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Endless');

    await publishEndlessWaveClear(tester, game!, 4);
    await publishEndlessWaveClear(tester, game!, 7);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
    store.saveCompletions[0].complete();
    await _pumpUntil(tester, () => store.saveCompletions.length > 1);
    store.saveCompletions[1].complete();
    await tester.pumpAndSettle();
    expect(store.progress.endlessBestFor('outpost-alpha'), 4);

    await publishEndlessWaveClear(tester, game!, 9);
    await _pumpUntil(tester, () => store.saveCompletions.length > 2);
    store.saveCompletions[2].complete();
    await tester.pumpAndSettle();

    expect(store.saveCalls, 3);
    expect(store.progress.endlessBestFor('outpost-alpha'), 9);
    expect(store.scrip, 750);
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.mio: 6,
      Character.kaito: 8,
    });
    expect(store.squad, [Character.mio, Character.kaito]);

    final reloaded = await store.load();
    expect(reloaded.scrip, 750);
    expect(reloaded.progress.endlessBestFor('outpost-alpha'), 9);
    expect(reloaded.ownedLevels, store.ownedLevels);
    expect(reloaded.squad, store.squad);
  });

  testWidgets('navigation and Settings stay disabled while a campaign '
      'reset is in flight', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({
        'outpost-alpha',
        'nebula-relay',
        'asteroid-foundry',
      }),
      delayResets: true,
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await _pumpUntil(tester, () => store.resetCompletions.isNotEmpty);
    await tester.pump();

    // The bottom tabs are inert while the reset is in flight — Camp cannot
    // be reached. Fixed pumps: the in-flight reset spins the map's Deploy
    // button forever, so pumpAndSettle can never return while busy.
    await tester.tap(findOrionTooltip('Camp'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(findOrionTitle('Camp'), findsNothing);
    expect(find.text('MAP'), findsOneWidget);

    final settingsGear = tester.widget<InkWell>(
      find.descendant(
        of: findOrionTooltip('Settings'),
        matching: find.byType(InkWell),
      ),
    );
    expect(settingsGear.onTap, isNull);

    store.resetCompletions.single.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'persists queued mission save even if page is disposed before it runs',
    (tester) async {
      const result = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({
          'outpost-alpha',
          'nebula-relay',
          'asteroid-foundry',
        }),
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      await publishVictory(tester, game!, gold: 0, result: result);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(store.progress.resultFor('outpost-alpha'), result);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
      expect(store.squad, CampaignSave.starterSquad);
    },
  );

  testWidgets(
    'failed mission save after disposal does not call setState on a defunct '
    'State',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({
          'outpost-alpha',
          'nebula-relay',
          'asteroid-foundry',
        }),
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      await publishVictory(
        tester,
        game!,
        result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(store.saveCalls, 1);
    },
  );

  // HPA-923 task 3 mandatory regression: an unchanged best is a wallet
  // event, not a no-op — the run still queues exactly one win transaction
  // and the report's saved copy no longer implies nothing was earned.
  testWidgets(
    'retained replay result still pays its Scrip award once committed',
    (tester) async {
      const savedBest = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
      final store = _TestCampaignProgressStore(
        progress: CampaignProgress(
          bestResultsByStageId: {'outpost-alpha': savedBest},
        ),
        scrip: 500,
        delaySaves: true,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      await publishVictory(
        tester,
        game!,
        gold: 0,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      // The Silver replay award (100 × 125%) is pending — the report shows
      // the exact captured amount before the write commits.
      expect(store.saveCalls, 1);
      expect(find.text('Scrip pending'), findsOneWidget);
      expect(
        find.text('125 Scrip after this result is saved.'),
        findsOneWidget,
      );

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      // The stored Gold best is retained untouched while the wallet
      // still credits the replay award.
      expect(store.progress.resultFor('outpost-alpha'), savedBest);
      expect(store.scrip, 625);
      expect(find.text('Could not save campaign progress.'), findsNothing);
      expect(find.text('Best result already saved.'), findsNothing);
      expect(find.text('Result saved. Best medal unchanged.'), findsOneWidget);
      expect(find.text('Scrip credited: 125'), findsOneWidget);

      final reloaded = await store.load();
      expect(reloaded.scrip, 625);
      expect(reloaded.progress.resultFor('outpost-alpha'), savedBest);
    },
  );

  group('mission Scrip awards (HPA-923 task 3)', () {
    testWidgets(
      'first clear pays the first-clear award and reports pending then '
      'credited Scrip beside the blueprint fact',
      (tester) async {
        final store = _TestCampaignProgressStore(delaySaves: true);
        OrionDefenseGame? game;

        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);

        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

        // Alpha first clear at Gold: 900 + (100 × 150%) = 1050, shown as
        // exact pending copy before the write commits — never "credited".
        expect(find.text('Scrip pending'), findsOneWidget);
        expect(
          find.text('1,050 Scrip after this result is saved.'),
          findsOneWidget,
        );
        expect(find.textContaining('credited'), findsNothing);
        expect(find.text('Blueprint recovery pending'), findsOneWidget);

        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();

        expect(store.scrip, 1050);
        expect(find.text('Scrip credited: 1,050'), findsOneWidget);
        expect(
          find.text('Blueprint recovered: Watch Training'),
          findsOneWidget,
        );

        final reloaded = await store.load();
        expect(reloaded.scrip, 1050);
        expect(
          reloaded.progress.resultFor('outpost-alpha'),
          const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
      },
    );

    // HPA-923 task 6: the report separates the medal it persisted from the
    // Scrip the run earned — both are their own MissionRewardFact entries,
    // tracked through pending and credited states alongside the blueprint.
    testWidgets(
      'a first-clear report lists the saved best medal and the run Scrip '
      'as separate rewards',
      (tester) async {
        final store = _TestCampaignProgressStore(delaySaves: true);
        OrionDefenseGame? game;

        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);

        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

        // While the write is in flight both facts are pending — neither
        // claims to be on record yet.
        expect(find.text('Best medal pending: Gold'), findsOneWidget);
        expect(find.text('Scrip pending'), findsOneWidget);
        expect(find.text('Blueprint recovery pending'), findsOneWidget);
        expect(find.text('Best medal saved: Gold'), findsNothing);

        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();

        expect(find.text('Best medal saved: Gold'), findsOneWidget);
        expect(find.text('20 hearth health on record.'), findsOneWidget);
        expect(find.text('Scrip credited: 1,050'), findsOneWidget);
        expect(find.text('Added to your Scrip wallet.'), findsOneWidget);
        expect(
          find.text('Blueprint recovered: Watch Training'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a retained best lists the kept medal and the run Scrip as separate '
      'rewards',
      (tester) async {
        const savedBest = StageResult(
          medal: StageMedal.gold,
          bestBaseHealth: 20,
        );
        final store = _TestCampaignProgressStore(
          progress: CampaignProgress(
            bestResultsByStageId: {'outpost-alpha': savedBest},
          ),
          scrip: 500,
        );
        OrionDefenseGame? game;

        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(
            medal: StageMedal.silver,
            bestBaseHealth: 14,
          ),
        );
        await tester.pumpAndSettle();

        // The kept record is the stored Gold best — not the run's Silver —
        // and it was never this save's doing, so the fact says the medal is
        // kept rather than newly saved. The Scrip fact still credits this
        // run's 125 award; the two entries must not collapse into one row.
        expect(
          find.text('Result saved. Best medal unchanged.'),
          findsOneWidget,
        );
        expect(find.text('Best medal kept: Gold'), findsOneWidget);
        expect(
          find.text(
            '20 hearth health already on record — this run did not replace it.',
          ),
          findsOneWidget,
        );
        expect(find.text('Best medal saved: Silver'), findsNothing);
        expect(find.text('Scrip credited: 125'), findsOneWidget);
        // A replay recovers no blueprint — the list has no third fact.
        expect(find.text('Blueprint recovered: Watch Training'), findsNothing);
      },
    );

    // HPA-923 task 6 fix round 1: a non-improving replay must never frame
    // the committed medal as pending or unsaved — the stored record stays
    // on file through the failed write, and the retry that credits Scrip
    // still records no new medal.
    testWidgets('a retained best stays on record through a failed save and the '
        'scrip-crediting retry', (tester) async {
      const savedBest = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
      final store = _TestCampaignProgressStore(
        progress: CampaignProgress(
          bestResultsByStageId: {'outpost-alpha': savedBest},
        ),
        scrip: 500,
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      await publishVictory(
        tester,
        game!,
        gold: 0,
        result: const StageResult(medal: StageMedal.silver, bestBaseHealth: 14),
      );
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

      // While the write runs the medal is not "pending" — it is already
      // committed; only the run's Scrip award is.
      expect(find.text('Best medal kept: Gold'), findsOneWidget);
      expect(find.text('Best medal pending: Gold'), findsNothing);
      expect(find.text('Scrip pending'), findsOneWidget);
      expect(
        find.text('125 Scrip after this result is saved.'),
        findsOneWidget,
      );

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      // The failed write leaves the stored record exactly where it was —
      // "not saved" would claim otherwise — while Scrip correctly reports
      // itself uncredited.
      expect(find.text('Best medal kept: Gold'), findsOneWidget);
      expect(find.text('Best medal not saved'), findsNothing);
      expect(find.text('Scrip not credited'), findsOneWidget);
      expect(
        find.text('Retry Save to keep this 125 Scrip award.'),
        findsOneWidget,
      );
      expect(store.scrip, 500);
      expect(store.progress.resultFor('outpost-alpha'), savedBest);

      store.failOnSaveIndices.clear();
      await tester.tap(findOrionTooltip('Retry Save'));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      // Retry credits the captured 125 once and still records no new
      // medal — the kept Gold record outlives every save state.
      expect(find.text('Best medal kept: Gold'), findsOneWidget);
      expect(find.text('Result saved. Best medal unchanged.'), findsOneWidget);
      expect(find.text('Scrip credited: 125'), findsOneWidget);
      expect(store.scrip, 625);
      expect(store.progress.resultFor('outpost-alpha'), savedBest);
      final reloaded = await store.load();
      expect(reloaded.scrip, 625);
      expect(reloaded.progress.resultFor('outpost-alpha'), savedBest);
    });

    testWidgets(
      'a failed save marks the best medal unsaved beside the uncredited '
      'Scrip, then retry commits both',
      (tester) async {
        const savedBest = StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 1,
        );
        final store = _TestCampaignProgressStore(
          progress: CampaignProgress(
            bestResultsByStageId: {'outpost-alpha': savedBest},
          ),
          scrip: 300,
          delaySaves: true,
          failOnSaveIndices: {0},
        );
        OrionDefenseGame? game;

        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();

        expect(find.text('Best medal not saved'), findsOneWidget);
        expect(find.text('Scrip not credited'), findsOneWidget);
        expect(store.scrip, 300);
        expect(store.progress.resultFor('outpost-alpha'), savedBest);

        store.failOnSaveIndices.clear();
        await tester.tap(findOrionTooltip('Retry Save'));
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        store.saveCompletions[1].complete();
        await tester.pumpAndSettle();

        expect(find.text('Best medal saved: Gold'), findsOneWidget);
        expect(find.text('Scrip credited: 150'), findsOneWidget);
        expect(store.scrip, 450);
      },
    );

    testWidgets('a higher-medal replay pays more Scrip', (tester) async {
      // Alpha replay base 100 scales by medal: Clear pays 100, Gold 150.
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      await publishVictory(
        tester,
        game!,
        gold: 0,
        result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      await tester.pumpAndSettle();
      expect(store.scrip, 150);

      // The same-stage replay at Clear pays less — medal scales the award.
      await tester.tap(findOrionTooltip('Replay Mission'));
      await tester.pumpAndSettle();
      await publishVictory(
        tester,
        game!,
        gold: 0,
        result: const StageResult(medal: StageMedal.clear, bestBaseHealth: 3),
      );
      await tester.pumpAndSettle();

      expect(store.scrip, 250);
      expect(find.text('Scrip credited: 100'), findsOneWidget);
      final reloaded = await store.load();
      expect(reloaded.scrip, 250);
    });

    testWidgets(
      'a failed save keeps prior Scrip and medal, then Retry Save credits '
      'the same captured award once',
      (tester) async {
        const savedBest = StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 1,
        );
        final store = _TestCampaignProgressStore(
          progress: CampaignProgress(
            bestResultsByStageId: {'outpost-alpha': savedBest},
          ),
          scrip: 300,
          delaySaves: true,
          failOnSaveIndices: {0},
        );
        OrionDefenseGame? game;

        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();

        // Nothing advanced: wallet, best and report all say not credited.
        expect(find.text('Scrip not credited'), findsOneWidget);
        expect(
          find.text('Retry Save to keep this 150 Scrip award.'),
          findsOneWidget,
        );
        expect(store.scrip, 300);
        expect(store.progress.resultFor('outpost-alpha'), savedBest);

        store.failOnSaveIndices.clear();
        await tester.tap(findOrionTooltip('Retry Save'));
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        store.saveCompletions[1].complete();
        await tester.pumpAndSettle();

        // The retry credits the captured 150 — not recomputed, not doubled.
        expect(store.saveCalls, 2);
        expect(store.scrip, 450);
        expect(find.text('Scrip credited: 150'), findsOneWidget);
        expect(
          store.progress.resultFor('outpost-alpha'),
          const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        final reloaded = await store.load();
        expect(reloaded.scrip, 450);
      },
    );

    testWidgets('a duplicate stage-won callback does not double-pay', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore();
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);

      const result = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
      await publishVictory(tester, game!, gold: 0, result: result);
      // A second completion for the same attempt is dropped by the page's
      // first-StageCompletion guard before it can queue another award.
      game!.onStageWon?.call(
        StageCompletion(
          stage: game!.stage,
          result: result,
          finalGold: game!.snapshot.gold,
        ),
      );
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(store.scrip, 1050);
    });

    testWidgets(
      'a replay after the committed first clear pays the replay award, '
      'not another first-clear bonus',
      (tester) async {
        final store = _TestCampaignProgressStore();
        OrionDefenseGame? game;

        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);

        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await tester.pumpAndSettle();
        expect(store.scrip, 1050);

        // Replay recaptures the committed result, so firstClear is false:
        // this win pays only the Gold replay award (150), never 1050 again.
        await tester.tap(findOrionTooltip('Replay Mission'));
        await tester.pumpAndSettle();
        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await tester.pumpAndSettle();

        expect(store.saveCalls, 2);
        expect(store.scrip, 1200);
        expect(find.text('Scrip credited: 150'), findsOneWidget);
        expect(
          find.text('Result saved. Best medal unchanged.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a win after reset pays the first-clear award again on the wiped '
      'profile',
      (tester) async {
        final store = _TestCampaignProgressStore();
        OrionDefenseGame? game;

        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);

        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await tester.pumpAndSettle();
        expect(store.scrip, 1050);

        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pumpAndSettle();
        await openResetCampaignDialog(tester);
        await tester.tap(find.widgetWithText(TextButton, 'Reset'));
        await tester.pumpAndSettle();
        expect(store.scrip, 0);

        await startStageFromBriefing(tester);
        await publishVictory(
          tester,
          game!,
          gold: 0,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
        await tester.pumpAndSettle();

        // The reset wiped the committed best, so the next clear is a fresh
        // first clear — the award recomputes from the wiped profile.
        expect(store.scrip, 1050);
        expect(
          store.progress.resultFor('outpost-alpha'),
          const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
      },
    );

    testWidgets('endless clears and the run-over report never pay Scrip', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        scrip: 500,
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');

      await publishEndlessWaveClear(tester, game!, 4);
      await tester.pumpAndSettle();
      await publishLoss(tester, game!);
      await tester.pumpAndSettle();

      expect(find.text('ENDLESS RUN OVER'), findsOneWidget);
      expect(find.textContaining('Scrip'), findsNothing);
      expect(find.textContaining('Leftover gold'), findsNothing);
      expect(store.scrip, 500);
      final reloaded = await store.load();
      expect(reloaded.scrip, 500);
    });
  });

  group('mission leftover gold (HPA-1284)', () {
    // The fact rows that are direct children of the rewards card's Column,
    // with only the empty spacing boxes ignored. Any intervening row —
    // whatever widget it renders, even a SizedBox that wraps content — stays
    // in this list, so adjacency is asserted on the sibling widgets
    // themselves rather than on their text.
    List<Widget> rewardRowSiblings(WidgetTester tester, String factTitle) {
      final row = find
          .ancestor(of: find.text(factTitle), matching: find.byType(Row))
          .first;
      final column = tester.widget<Column>(
        find.ancestor(of: row, matching: find.byType(Column)).first,
      );
      return column.children
          .where((child) => !(child is SizedBox && child.child == null))
          .toList();
    }

    // The leftover row sits immediately above the Scrip total in the Rewards
    // card — the panel builds facts top-down, so comparing their layout
    // offsets pins that order without counting rendered strings.
    void expectLeftoverAboveTotal(
      WidgetTester tester,
      String leftover,
      String total,
    ) {
      expect(
        tester.getTopLeft(find.text(leftover)).dy,
        lessThan(tester.getTopLeft(find.text(total)).dy),
        reason: 'the leftover row must render immediately above the total',
      );
    }

    testWidgets(
      'a first clear at 1,953 gold reports the capped leftover row above the '
      'composed total, credits once and survives a rebuild',
      (tester) async {
        final store = _TestCampaignProgressStore();
        final feedback = _CueCountingFeedback();
        OrionDefenseGame? game;
        Widget host() => testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
          gameFeedback: feedback,
        );

        await tester.pumpWidget(host());
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);

        await publishVictory(
          tester,
          game!,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
          gold: 1953,
        );
        await tester.pumpAndSettle();

        // Alpha first Clear at Gold: 900 + 150 base + min(100, 195) = 1,150.
        // The report hides no numbers: its gold stat shows the same captured
        // run gold the leftover detail derives from.
        expect(find.text('Best medal saved: Gold'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(MissionReportPanel),
            matching: find.text('1,953'),
          ),
          findsOneWidget,
        );
        expect(find.text('Leftover gold: +100 Scrip'), findsOneWidget);
        expect(
          find.text('10% of 1,953 unspent gold, up to 100.'),
          findsOneWidget,
        );
        expect(find.text('Scrip credited: 1,150'), findsOneWidget);
        expectLeftoverAboveTotal(
          tester,
          'Leftover gold: +100 Scrip',
          'Scrip credited: 1,150',
        );
        // Immediately before the total: after the blueprint fact and before
        // the Scrip total, as adjacent siblings with no fact between them.
        expect(
          tester
              .getTopLeft(find.text('Blueprint recovered: Watch Training'))
              .dy,
          lessThan(
            tester.getTopLeft(find.text('Leftover gold: +100 Scrip')).dy,
          ),
        );
        final siblings = rewardRowSiblings(tester, 'Leftover gold: +100 Scrip');
        // Header plus one row per fact — best, blueprint, leftover, total —
        // with only spacing boxes between them. A fifth fact or any extra
        // widget between the rows would break the length or the order.
        expect(siblings, hasLength(5));
        expect(siblings[3], isA<Row>());
        expect(siblings[4], isA<Row>());
        expect(
          find.descendant(
            of: find.byWidget(siblings[3]),
            matching: find.text('Leftover gold: +100 Scrip'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byWidget(siblings[4]),
            matching: find.text('Scrip credited: 1,150'),
          ),
          findsOneWidget,
          reason: 'the total row must be the leftover row\'s next sibling',
        );
        expect(store.scrip, 1150);
        expect(feedback.scripGainedCalls, 1);

        // A rebuild of the mounted page re-emits neither a cue nor a write.
        final cuesBeforeRebuild = feedback.cueSnapshot();
        await rebuildMountedPage(tester, host);
        expect(find.text('Leftover gold: +100 Scrip'), findsOneWidget);
        expect(find.text('Scrip credited: 1,150'), findsOneWidget);
        expect(feedback.cueSnapshot(), cuesBeforeRebuild);
        expect(store.saveCalls, 1);
        expect(store.scrip, 1150);

        final reloaded = await store.load();
        expect(reloaded.scrip, 1150);
      },
    );

    testWidgets(
      'replays compose the medal-scaled base with the capped leftover bonus '
      'for 1,953, 99 and 0 gold',
      (tester) async {
        final store = _TestCampaignProgressStore(
          progress: _progressWithResults({'outpost-alpha'}),
          scrip: 500,
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

        // Gold replay at 1,953 gold: 150 + min(100, 195) = 250. The Clear
        // best improves, while the leftover row caps at the unscaled 100.
        await publishVictory(
          tester,
          game!,
          result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
          gold: 1953,
        );
        await tester.pumpAndSettle();
        expect(find.text('Best medal saved: Gold'), findsOneWidget);
        expect(find.text('Leftover gold: +100 Scrip'), findsOneWidget);
        expect(find.text('Scrip credited: 250'), findsOneWidget);
        expect(store.scrip, 750);

        // Silver replay at 99 gold: 125 + floor(9.9) = 134; the Gold best is
        // retained and the new attempt recomputes from this run's gold.
        await tester.tap(findOrionTooltip('Replay Mission'));
        await tester.pumpAndSettle();
        await publishVictory(
          tester,
          game!,
          result: const StageResult(
            medal: StageMedal.silver,
            bestBaseHealth: 14,
          ),
          gold: 99,
        );
        await tester.pumpAndSettle();
        expect(find.text('Best medal kept: Gold'), findsOneWidget);
        expect(find.text('Leftover gold: +9 Scrip'), findsOneWidget);
        expect(find.text('10% of 99 unspent gold, up to 100.'), findsOneWidget);
        expect(find.text('Scrip credited: 134'), findsOneWidget);
        // The report gold stat quotes the same 99 gold the detail derives
        // the 9 Scrip from.
        expect(
          find.descendant(
            of: find.byType(MissionReportPanel),
            matching: find.text('99'),
          ),
          findsOneWidget,
        );
        expect(store.scrip, 884);

        // Clear replay at 0 gold: the 100 base plus an explicit +0 row —
        // every victory shows it, and nothing stale survives the replay.
        await tester.tap(findOrionTooltip('Replay Mission'));
        await tester.pumpAndSettle();
        await publishVictory(
          tester,
          game!,
          result: const StageResult(medal: StageMedal.clear, bestBaseHealth: 3),
          gold: 0,
        );
        await tester.pumpAndSettle();
        expect(find.text('Best medal kept: Gold'), findsOneWidget);
        expect(find.text('Leftover gold: +0 Scrip'), findsOneWidget);
        expect(find.text('10% of 0 unspent gold, up to 100.'), findsOneWidget);
        expect(find.text('Scrip credited: 100'), findsOneWidget);
        // A zero-gold victory still reports the run's actual gold stat.
        expect(
          find.descendant(
            of: find.byType(MissionReportPanel),
            matching: find.text('0'),
          ),
          findsOneWidget,
        );
        expect(store.scrip, 984);

        final reloaded = await store.load();
        expect(reloaded.scrip, 984);
        expect(
          reloaded.progress.resultFor('outpost-alpha'),
          const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
        );
      },
    );

    testWidgets(
      'a composed first-clear award survives failed saves and repeated '
      'retries after live gold and the saved best change',
      (tester) async {
        const result = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
        const committedBest = StageResult(
          medal: StageMedal.gold,
          bestBaseHealth: 30,
        );
        // The committed profile the page loads answers "no saved best" at
        // launch, then flips to a better win after the failed save — a
        // page-visible concurrent commit that needs no production seam.
        final lateBest = _LateCommittedProgress('outpost-alpha', committedBest);
        final store = _TestCampaignProgressStore(
          progress: lateBest,
          scrip: 500,
          delaySaves: true,
          failOnSaveIndices: {0, 1},
        );
        final feedback = _CueCountingFeedback();
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
            gameFeedback: feedback,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);

        await publishVictory(tester, game!, result: result, gold: 1953);
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

        // Pending first clear: 900 + 150 base + min(100, 195) = 1,150. The
        // neutral leftover row already states the captured breakdown; only
        // the total row says the credit is pending.
        expect(find.text('Leftover gold: +100 Scrip'), findsOneWidget);
        expect(
          find.text('10% of 1,953 unspent gold, up to 100.'),
          findsOneWidget,
        );
        expect(find.text('Scrip pending'), findsOneWidget);
        expect(
          find.text('1,150 Scrip after this result is saved.'),
          findsOneWidget,
        );
        expect(store.scrip, 500);
        expect(feedback.scripGainedCalls, 0);

        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();
        expect(find.text('Scrip not credited'), findsOneWidget);
        expect(
          find.text('Retry Save to keep this 1,150 Scrip award.'),
          findsOneWidget,
        );
        expect(find.text('Leftover gold: +100 Scrip'), findsOneWidget);
        expect(store.scrip, 500);

        // The page-visible committed best now reports a better win — exactly
        // as a concurrent commit would — and the game reports 0 gold. A retry
        // that recomputed from either would pay the 150 replay base with no
        // leftover; the captured breakdown must keep paying 1,150.
        lateBest.committed = true;
        await publishVictory(tester, game!, result: result, gold: 0);
        await tester.pump();
        expect(
          find.text('10% of 1,953 unspent gold, up to 100.'),
          findsOneWidget,
        );
        expect(
          find.text('Retry Save to keep this 1,150 Scrip award.'),
          findsOneWidget,
        );
        expect(store.scrip, 500);

        // A repeated retry still fails: the identical captured breakdown is
        // retried, never recomputed from live gold or the saved best.
        await tester.tap(findOrionTooltip('Retry Save'));
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        store.saveCompletions[1].complete();
        await tester.pumpAndSettle();
        expect(find.text('Scrip not credited'), findsOneWidget);
        expect(
          find.text('Retry Save to keep this 1,150 Scrip award.'),
          findsOneWidget,
        );
        expect(
          find.text('10% of 1,953 unspent gold, up to 100.'),
          findsOneWidget,
        );
        expect(store.scrip, 500);
        expect(feedback.scripGainedCalls, 0);

        // The later retry commits exactly the captured 1,150 once.
        store.failOnSaveIndices.clear();
        await tester.tap(findOrionTooltip('Retry Save'));
        await _pumpUntil(tester, () => store.saveCompletions.length > 2);
        store.saveCompletions[2].complete();
        await tester.pumpAndSettle();
        expect(store.saveCalls, 3);
        expect(find.text('Scrip credited: 1,150'), findsOneWidget);
        expect(find.text('Scrip credited: 150'), findsNothing);
        expect(find.text('Scrip credited: 1,250'), findsNothing);
        expect(find.text('Leftover gold: +100 Scrip'), findsOneWidget);
        expect(store.scrip, 1650);
        expect(feedback.scripGainedCalls, 1);
        final reloaded = await store.load();
        expect(reloaded.scrip, 1650);
        // The retried write credits the captured award without downgrading
        // the concurrently committed better best.
        expect(reloaded.progress.resultFor('outpost-alpha'), committedBest);
      },
    );

    testWidgets(
      'a failed composed save exits with the composed total in the unsaved '
      'breadcrumb',
      (tester) async {
        final store = _TestCampaignProgressStore(
          progress: _progressWithResults({'outpost-alpha'}),
          scrip: 500,
          failOnSaveIndices: {0},
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

        // Silver replay at 1,953 gold: 125 + 100 = 225.
        await publishVictory(
          tester,
          game!,
          result: const StageResult(
            medal: StageMedal.silver,
            bestBaseHealth: 14,
          ),
          gold: 1953,
        );
        await tester.pumpAndSettle();
        expect(find.text('Leftover gold: +100 Scrip'), findsOneWidget);
        expect(find.text('Scrip not credited'), findsOneWidget);
        expect(store.scrip, 500);

        await tester.tap(findOrionTooltip('Patrol Map (Unsaved)'));
        await tester.pumpAndSettle();

        expect(
          find.text('Mission result and 225 Scrip were not saved.'),
          findsOneWidget,
        );
        expect(find.textContaining('Leftover gold'), findsNothing);
        expect(store.scrip, 500);
      },
    );
  });

  testWidgets('failed reset retains a result committed before the reset runs', (
    tester,
  ) async {
    // The reset path is unreachable while a save is in flight — the
    // report's exit and the shell Settings entry are both busy-gated, so
    // the ordering can never be exercised. This test covers what the
    // sequence actually reaches: a save commits, then a reset runs and
    // fails. Progress — including the just-saved result — is retained.
    const result = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({
        'outpost-alpha',
        'nebula-relay',
        'asteroid-foundry',
      }),
      delaySaves: true,
      resetResults: [StateError('reset failed')],
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(tester, game!, gold: 0, result: result);
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

    // While the write is in flight the report's exit is disabled — Reset
    // cannot be reached from here or from the shell it leads back to.
    expect(
      tester
          .widget<OrionPrimaryButton>(
            find.widgetWithText(OrionPrimaryButton, 'Patrol Map'),
          )
          .onPressed,
      isNull,
    );

    // Drain the pending save, then return to the map and trigger the
    // reset.
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();
    await tester.tap(findOrionTooltip('Patrol Map').last);
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Could not reset campaign progress.'), findsOneWidget);
    expect(store.resetCalls, 1);
    expect(store.progress.bestResultsByStageId.keys, {
      'outpost-alpha',
      'nebula-relay',
      'asteroid-foundry',
    });
    // The saved result and the profile survive the failed reset.
    expect(store.progress.resultFor('outpost-alpha'), result);
    expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
    expect(store.squad, CampaignSave.starterSquad);
  });

  testWidgets('a failed reset from the Codex keeps the Codex and reports the '
      'error through the shell', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      resetResults: [StateError('reset failed')],
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Codex'));
    await tester.pumpAndSettle();
    expect(findOrionTitle('Codex'), findsOneWidget);

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Could not reset campaign progress.'), findsOneWidget);
    expect(findOrionTitle('Codex'), findsOneWidget);
    expect(find.text('MAP'), findsNothing);
    expect(store.resetCalls, 1);
    expect(store.progress.bestResultsByStageId.keys, {'outpost-alpha'});
  });

  testWidgets('successful reset from Codex keeps Codex active', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Codex'));
    await tester.pumpAndSettle();
    expect(findOrionTitle('Codex'), findsOneWidget);

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Campaign reset.'), findsOneWidget);
    expect(findOrionTitle('Codex'), findsOneWidget);
    expect(find.text('MAP'), findsNothing);
    expect(store.resetCalls, 1);
    expect(store.progress.bestResultsByStageId, isEmpty);
  });

  testWidgets('successful reset from Title keeps Title active and Settings '
      'respects in-flight busy state', (tester) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
      delayResets: true,
    );

    await tester.pumpWidget(
      testGamePage(progressStore: store, startOnWorldMap: false),
    );
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pump();

    // While the reset is in flight, Title Settings must remain disabled.
    await tester.tap(findOrionTooltip('Settings'));
    await tester.pump();
    expect(find.text('Reset Campaign'), findsNothing);

    store.resetCompletions.single.complete();
    await tester.pumpAndSettle();

    expect(find.text('Campaign reset.'), findsOneWidget);
    expect(find.text('MAP'), findsNothing);
    expect(store.resetCalls, 1);
  });

  testWidgets('successful reset wipes a result committed before it runs', (
    tester,
  ) async {
    // The reset path is unreachable while a save is in flight — the
    // report's exit and the shell Settings entry are both busy-gated, so
    // the ordering can never be exercised. This test covers what the
    // sequence actually reaches: a save commits, then a reset runs and
    // wipes the store.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({
        'outpost-alpha',
        'nebula-relay',
        'asteroid-foundry',
      }),
      delaySaves: true,
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);

    // While the write is in flight the report's exit is disabled — Reset
    // cannot be reached from here or from the shell it leads back to.
    expect(
      tester
          .widget<OrionPrimaryButton>(
            find.widgetWithText(OrionPrimaryButton, 'Patrol Map'),
          )
          .onPressed,
      isNull,
    );

    // Drain the pending save first.
    store.saveCompletions[0].complete();
    await tester.pumpAndSettle();
    await tester.tap(findOrionTooltip('Patrol Map').last);
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Campaign reset.'), findsOneWidget);
    expect(store.resetCalls, 1);
    expect(store.progress.bestResultsByStageId, isEmpty);
    // The fresh profile restores the two starters and an empty progress.
    expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
    expect(store.squad, CampaignSave.starterSquad);
  });

  testWidgets('reset reports failure when no progress store is available', (
    tester,
  ) async {
    await tester.pumpWidget(
      testGamePage(
        progressStoreLoader: () async => throw StateError('no store'),
      ),
    );
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Could not reset campaign progress.'), findsOneWidget);
    expect(find.text('Campaign reset.'), findsNothing);
  });

  testWidgets('reset is single-flight: a second reset is blocked', (
    tester,
  ) async {
    // Round-3 review P1: concurrent resets could move the generation
    // backwards and resurrect stale progress. The reset is now
    // single-flight — the Reset button is disabled while a reset is in
    // flight, and a second programmatic call is a no-op.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({
        'outpost-alpha',
        'nebula-relay',
        'asteroid-foundry',
      }),
      delayResets: true,
    );
    OrionDefenseGame? createdGame;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (game) => createdGame = game,
      ),
    );
    await tester.pumpAndSettle();

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    // Fixed pumps: the in-flight reset spins the map's Deploy button
    // forever, so pumpAndSettle can never return while busy.
    await _pumpUntil(tester, () => store.resetCompletions.isNotEmpty);
    await tester.pump();

    // The reset is now in flight (delayed). The Reset button must be
    // disabled, so tapping it does nothing.
    expect(store.resetCalls, 1);
    expect(store.resetCompletions, isNotEmpty);

    // A route select plus Deploy during the in-flight reset still opens
    // nothing: _isBusy holds the map's Deploy inert.
    await tester.tap(find.byKey(const ValueKey('sector-stage-outpost-alpha')));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('map-deploy-button')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);
    expect(findOrionTooltip('Start Mission'), findsNothing);
    expect(findOrionTooltip('Replay Mission'), findsNothing);
    expect(createdGame, isNull);

    final settingsGear = tester.widget<InkWell>(
      find.descendant(
        of: findOrionTooltip('Settings'),
        matching: find.byType(InkWell),
      ),
    );
    expect(settingsGear.onTap, isNull);

    // No second reset was triggered.
    expect(store.resetCalls, 1);

    // Complete the in-flight reset.
    store.resetCompletions.single.complete();
    await tester.pumpAndSettle();

    expect(find.text('Campaign reset.'), findsOneWidget);
    expect(store.resetCalls, 1);
  });

  testWidgets(
    'failed mission save reports failure on the report and a breadcrumb on '
    'the map',
    (tester) async {
      // A mission save that fails marks the report's save state and leaves
      // an unsaved breadcrumb once the player returns to the map.
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({
          'outpost-alpha',
          'nebula-relay',
          'asteroid-foundry',
        }),
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      await publishVictory(
        tester,
        game!,
        gold: 0,
        result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
      );
      await tester.pumpAndSettle();

      // The report shows the failure inline.
      expect(find.text('Save failed — progress unchanged.'), findsOneWidget);
      expect(find.text('Retry Save'), findsOneWidget);

      // Returning to the map leaves the unsaved breadcrumb.
      await tester.tap(findOrionTooltip('Patrol Map (Unsaved)'));
      await tester.pumpAndSettle();

      expect(
        find.text('Mission result and 150 Scrip were not saved.'),
        findsOneWidget,
      );
      expect(find.text('MAP'), findsOneWidget);
    },
  );

  testWidgets('successful save retry clears the failed save state', (
    tester,
  ) async {
    // A failed mission save offers Retry Save; after the retry succeeds the
    // report reads saved and the map shows no stale failure breadcrumb. The
    // non-default levels and subset squad order ride through the failed
    // attempt and the retried write unchanged.
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({
        'outpost-alpha',
        'nebula-relay',
        'asteroid-foundry',
      }),
      ownedLevels: const {
        Character.haruto: 1,
        Character.sayo: 8,
        Character.kaito: 3,
      },
      squad: const [Character.kaito, Character.sayo],
      failOnSaveIndices: {0},
    );
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

    // First save attempt fails (save index 1).
    await publishVictory(
      tester,
      game!,
      result: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save failed — progress unchanged.'), findsOneWidget);

    // The retry (save index 2) succeeds.
    await tester.tap(findOrionTooltip('Retry Save'));
    await tester.pumpAndSettle();
    expect(find.text('Saved.'), findsOneWidget);

    // Returning to the map shows no stale failure breadcrumb.
    await tester.tap(findOrionTooltip('Patrol Map').last);
    await tester.pumpAndSettle();

    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('Mission result was not saved.'), findsNothing);
    expect(
      store.progress.resultFor('outpost-alpha'),
      const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
    );
    // Failure and retry never touched the roster halves of the save.
    expect(store.ownedLevels, {
      Character.haruto: 1,
      Character.sayo: 8,
      Character.kaito: 3,
    });
    expect(store.squad, [Character.kaito, Character.sayo]);
  });

  testWidgets('null store blocks launch without throwing', (tester) async {
    // The squad write is the launch precondition (HPA-922 task 6): with no
    // store it can never commit, so the sheet stays open with retryable
    // feedback and no run mounts — instead of launching a run whose report
    // could only fail.
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStoreLoader: () async => throw StateError('no store'),
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not load campaign progress.'), findsOneWidget);

    await openStageBriefingFromMap(tester);
    await tester.tap(findOrionTooltip('Start Mission'));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not save squad changes — tap a launch action to retry.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);
    expect(game, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('launch retries store initialization after a failed load', (
    tester,
  ) async {
    // A transient initial-load failure leaves _store null; Launch must retry
    // the loader — not return false forever — so a recoverable failure cannot
    // permanently disable stage starts.
    var loadAttempts = 0;
    final recoveredStore = _TestCampaignProgressStore();
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(
        progressStoreLoader: () async {
          loadAttempts += 1;
          if (loadAttempts == 1) {
            throw StateError('no store');
          }
          return recoveredStore;
        },
        onGameCreated: (created) => game = created,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not load campaign progress.'), findsOneWidget);

    await openStageBriefingFromMap(tester);
    await tester.tap(findOrionTooltip('Start Mission'));
    await tester.pump();
    await tester.pump();

    expect(loadAttempts, 2);
    // The committed profile reloaded on retry and skipped the redundant squad
    // write, so the run mounts cleanly.
    expect(recoveredStore.saveCalls, 0);
    expect(recoveredStore.squad, CampaignSave.starterSquad);
    expect(game?.stage.id, 'outpost-alpha');
  });

  testWidgets('the economy tabs offer retry after a failed campaign load', (
    tester,
  ) async {
    var loadAttempts = 0;
    final recoveredStore = _TestCampaignProgressStore(scrip: 1240);

    await tester.pumpWidget(
      testGamePage(
        progressStoreLoader: () async {
          loadAttempts += 1;
          if (loadAttempts == 1) {
            throw StateError('no store');
          }
          return recoveredStore;
        },
      ),
    );
    await tester.pumpAndSettle();

    // The economy tabs would otherwise read the empty profile as dead
    // packs — the unavailable state carries the retry instead.
    await tester.tap(findOrionTooltip('Flare'));
    await tester.pumpAndSettle();
    expect(find.text('CAMPAIGN PROGRESS UNAVAILABLE'), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-fire-1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('campaign-load-retry')));
    await tester.pumpAndSettle();

    expect(loadAttempts, 2);
    expect(find.byKey(const ValueKey('flare-fire-1')), findsOneWidget);
    expect(find.text('Could not load campaign progress.'), findsNothing);
  });

  testWidgets(
    'shell retry locks navigation while in flight and announces failure to '
    'screen readers',
    (tester) async {
      var loadAttempts = 0;
      final retryCompleter = Completer<CampaignProgressStore>();

      await tester.pumpWidget(
        testGamePage(
          progressStoreLoader: () async {
            loadAttempts += 1;
            if (loadAttempts == 1) {
              throw StateError('no store');
            }
            return retryCompleter.future;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Flare'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('campaign-load-retry')));
      await tester.pump();

      // While retrying, navigation stays disabled so another route cannot
      // start a competing retry.
      expect(
        tester
            .widget<OrionMenuShell>(find.byType(OrionMenuShell))
            .navigationEnabled,
        isFalse,
      );
      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pump();
      // The ignored tap leaves the unavailable Flare tab in place.
      expect(find.text('CAMPAIGN PROGRESS UNAVAILABLE'), findsOneWidget);

      final semantics = tester.ensureSemantics();
      try {
        retryCompleter.completeError(StateError('still unavailable'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('campaign-load-retry-error')),
          findsOneWidget,
        );
        expect(
          find.text('Retry failed — could not load campaign progress.'),
          findsOneWidget,
        );
        final errorSemantics = tester.getSemantics(
          find.byKey(const ValueKey('campaign-load-retry-error')),
        );
        expect(errorSemantics.flagsCollection.isLiveRegion, isTrue);
        expect(
          tester
              .widget<OrionMenuShell>(find.byType(OrionMenuShell))
              .navigationEnabled,
          isTrue,
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'retrying campaign load infers first-mission guide completion for '
    'experienced players with no stored flag',
    (tester) async {
      var loadAttempts = 0;
      final recoveredStore = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
      );
      final guideStore = InMemoryFirstMissionGuideStore(completed: null);

      await tester.pumpWidget(
        testGamePage(
          progressStoreLoader: () async {
            loadAttempts += 1;
            if (loadAttempts == 1) {
              throw StateError('no store');
            }
            return recoveredStore;
          },
          firstMissionGuideStore: guideStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Flare'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('campaign-load-retry')));
      await tester.pumpAndSettle();

      expect(guideStore.completed, isTrue);

      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

      expect(find.text('Tap an empty cell to deploy here.'), findsNothing);
    },
  );

  testWidgets('campaign retry honors a recovered guide flag before inferring '
      'completion from the Alpha result', (tester) async {
    var loadAttempts = 0;
    final recoveredStore = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
    );
    // A persisted Replay Tutorial flag whose startup read threw once:
    // inference is pending, and the retry must read the store again
    // instead of letting the recovered Alpha result mark the guide done.
    final guideStore = _FlakyLoadFirstMissionGuideStore(
      InMemoryFirstMissionGuideStore(completed: false),
    );

    await tester.pumpWidget(
      testGamePage(
        progressStoreLoader: () async {
          loadAttempts += 1;
          if (loadAttempts == 1) {
            throw StateError('no store');
          }
          return recoveredStore;
        },
        firstMissionGuideStore: guideStore,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Flare'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('campaign-load-retry')));
    await tester.pumpAndSettle();

    // The recovered false is honored: nothing inferred, nothing written.
    expect(guideStore.completed, isFalse);

    await tester.tap(findOrionTooltip('Patrol Map'));
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');
    await tester.pump();
    await tester.pump();

    expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a failed guide read on campaign retry writes nothing over a stored '
    'Replay Tutorial flag',
    (tester) async {
      var loadAttempts = 0;
      final recoveredStore = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
      );
      // The startup read throws AND the retry's re-read throws: the record
      // was never seen, so recovery must not write an inferred completion
      // over the stored false — inference stays pending for a later read.
      final guideStore = _FlakyLoadFirstMissionGuideStore(
        InMemoryFirstMissionGuideStore(completed: false),
        failLoadCount: 2,
      );

      await tester.pumpWidget(
        testGamePage(
          progressStoreLoader: () async {
            loadAttempts += 1;
            if (loadAttempts == 1) {
              throw StateError('no store');
            }
            return recoveredStore;
          },
          firstMissionGuideStore: guideStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Flare'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('campaign-load-retry')));
      await tester.pumpAndSettle();

      // The unread record survives: no inferred true was persisted over
      // it, and the callout still re-arms on the next Alpha mount rather
      // than staying suppressed by a flag nobody could read.
      expect(guideStore.completed, isFalse);

      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Replay Mission');
      await tester.pump();
      await tester.pump();

      expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a still-pending guide flag re-reads on Alpha mount and honors a '
      'recovered completion record', (tester) async {
    var loadAttempts = 0;
    final recoveredStore = _TestCampaignProgressStore(
      progress: _progressWithResults({'outpost-alpha'}),
    );
    // The startup read throws AND the retry's re-read throws, leaving
    // inference pending after _store already recovered — neither Retry
    // nor Launch consults it again, so only the Alpha mount's deferred
    // settle re-reads and finds the stored true.
    final guideStore = _FlakyLoadFirstMissionGuideStore(
      InMemoryFirstMissionGuideStore(completed: true),
      failLoadCount: 2,
    );

    await tester.pumpWidget(
      testGamePage(
        progressStoreLoader: () async {
          loadAttempts += 1;
          if (loadAttempts == 1) {
            throw StateError('no store');
          }
          return recoveredStore;
        },
        firstMissionGuideStore: guideStore,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Flare'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('campaign-load-retry')));
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Patrol Map'));
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester, actionLabel: 'Replay Mission');
    await tester.pump();
    await tester.pump();
    await tester.pump();

    // The healed read recovered the stored true: the callout stays
    // suppressed instead of re-arming against a completed flag.
    expect(find.text('Tap an empty cell to deploy here.'), findsNothing);
    expect(guideStore.completed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed store.load() leaves no writable store so Launch cannot wipe saved campaign',
    (tester) async {
      final store = _TestCampaignProgressStore(
        loadError: StateError('corrupt save'),
        progress: _progressWithResults({'outpost-alpha'}),
        ownedLevels: const {Character.haruto: 5, Character.kaito: 7},
        squad: const [Character.kaito],
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      await openStageBriefingFromMap(tester);
      await tester.tap(findOrionTooltip('Start Mission'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 0);
      expect(store.squad, [Character.kaito]);
      expect(store.ownedLevels[Character.kaito], 7);
      expect(store.progress.resultFor('outpost-alpha'), isNotNull);
      expect(game, isNull);
    },
  );

  testWidgets(
    'launch retry recovering a non-starter profile does not overwrite the real squad or launch with stale briefing',
    (tester) async {
      var loadAttempts = 0;
      final realStore = _TestCampaignProgressStore(
        progress: _progressWithResults({
          'outpost-alpha',
          'nebula-relay',
          'salvage-rift',
        }),
        ownedLevels: const {
          Character.haruto: 1,
          Character.mio: 1,
          Character.kaito: 6,
          Character.sayo: 4,
        },
        squad: const [Character.kaito, Character.sayo],
      );
      final feedbackStore = InMemoryFeedbackPreferencesStore(
        value: const FeedbackPreferences(
          soundEffectsEnabled: true,
          hapticsEnabled: true,
          musicEnabled: true,
        ),
      );
      final guideStore = InMemoryFirstMissionGuideStore(completed: true);
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStoreLoader: () async {
            loadAttempts += 1;
            if (loadAttempts == 1) {
              throw StateError('transient read failure');
            }
            return realStore;
          },
          feedbackPreferencesStore: feedbackStore,
          firstMissionGuideStore: guideStore,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      // Mutate tutorial state mid-session and poison the backing stores in
      // memory to verify Launch retry does not re-read guide/seenTips/feedback.
      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replay Tutorial'));
      await tester.pumpAndSettle();
      expect(guideStore.completed, isFalse);
      // Close Settings sheet.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      guideStore.completed = true;
      feedbackStore.value = const FeedbackPreferences(
        soundEffectsEnabled: false,
        hapticsEnabled: false,
        musicEnabled: false,
      );

      // Open Alpha briefing while initial load failed (starter defaults shown).
      await openStageBriefingFromMap(tester);
      await tester.tap(findOrionTooltip('Start Mission'));
      await tester.pumpAndSettle();

      expect(loadAttempts, 2);
      expect(realStore.saveCalls, 0);
      expect(realStore.squad, [Character.kaito, Character.sayo]);
      expect(game, isNull);
      expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);
      expect(
        find.text(
          'Campaign progress recovered — review squad before launching.',
        ),
        findsOneWidget,
      );

      // The recovered-profile notice stays on the map across a Camp visit
      // and returns with it — once, not duplicated.
      await tester.tap(findOrionTooltip('Camp'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Campaign progress recovered — review squad before launching.',
        ),
        findsNothing,
      );
      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Campaign progress recovered — review squad before launching.',
        ),
        findsOneWidget,
      );

      // Reopening the briefing now displays the recovered real squad and
      // launches cleanly — and Replay Tutorial's in-memory false survived.
      await openStageBriefingFromMap(tester);
      expect(
        find.byKey(const ValueKey('briefing-squad-token-kaito')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('briefing-squad-token-sayo')),
        findsOneWidget,
      );
      await tester.tap(findOrionTooltip('Replay Mission'));
      await tester.pump();
      await tester.pump();
      expect(game, isNotNull);
      expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
    },
  );

  testWidgets(
    'a covered briefing keeps the recovery guard so a stale draft cannot launch',
    (tester) async {
      var loadAttempts = 0;
      final recoveryCompleter = Completer<CampaignProgressStore>();
      final realStore = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
        // The recovered profile owns no Mio — the starter draft the briefing
        // seeded from is stale once this profile lands.
        ownedLevels: const {
          Character.haruto: 1,
          Character.kaito: 6,
          Character.sayo: 4,
        },
        squad: const [Character.kaito, Character.sayo],
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStoreLoader: () async {
            loadAttempts += 1;
            if (loadAttempts == 1) {
              throw StateError('transient read failure');
            }
            return recoveryCompleter.future;
          },
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      // Open the Alpha briefing while the initial load failed — it shows the
      // starter defaults.
      await openStageBriefingFromMap(tester);
      final sheetElement = tester.element(
        find.byKey(const ValueKey('stage-briefing')),
      );

      // Launch parks on the pending recovery; another route covering the
      // briefing keeps the mismatch pop from dismissing it.
      await tester.tap(findOrionTooltip('Start Mission'));
      await tester.pump();
      expect(loadAttempts, 2);
      unawaited(
        Navigator.of(sheetElement).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('cover')),
          ),
        ),
      );
      await tester.pump();
      recoveryCompleter.complete(realStore);
      await tester.pumpAndSettle();

      // Mismatch was detected but the covered sheet was not dismissed and
      // nothing was written.
      expect(realStore.saveCalls, 0);
      expect(find.text('cover'), findsOneWidget);

      // Uncover the briefing and retry — the guard must still abort instead
      // of writing the starter draft over the recovered squad.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);
      await tester.tap(findOrionTooltip('Start Mission'));
      await tester.pumpAndSettle();

      expect(realStore.saveCalls, 0);
      expect(realStore.squad, [Character.kaito, Character.sayo]);
      expect(realStore.ownedLevels.containsKey(Character.mio), isFalse);
      expect(game, isNull);
      expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);
      expect(
        find.text(
          'Campaign progress recovered — review squad before launching.',
        ),
        findsOneWidget,
      );
    },
  );

  test('snapshot exposes the current tower unlocks', () {
    // Squad unlocks follow the wave schedule on the squad's own styles:
    // wave-1 styles first, railgun after Wave 1 clears.
    final session = GameSession.initial(
      squad: const {
        Character.haruto: 1,
        Character.mio: 1,
        Character.jin: 1,
        Character.elena: 1,
        Character.kaito: 1,
      },
    );

    // Squad styles are all placeable from wave 1 under the squad model;
    // the deduplicated list stays stable across waves.
    expect(session.snapshot().unlockedTowerTypes, [
      TowerType.laser,
      TowerType.rocket,
      TowerType.cryo,
      TowerType.railgun,
      TowerType.ionChain,
    ]);

    expect(session.startWave(), isTrue);
    session.finishActiveWave();

    expect(session.snapshot().unlockedTowerTypes, [
      TowerType.laser,
      TowerType.rocket,
      TowerType.cryo,
      TowerType.railgun,
      TowerType.ionChain,
    ]);
  });

  test('snapshot exposes stage identity and wave total', () {
    final snapshot = GameSession.initial().snapshot();

    expect(snapshot.stageId, 'outpost-alpha');
    expect(snapshot.stageName(englishL10n), 'Ember Road');
    expect(snapshot.missionWaveTotal, 8);
  });

  test('snapshot tower unlocks cannot be mutated after capture', () {
    final snapshot = GameSession.initial(
      squad: const {Character.haruto: 1, Character.mio: 1, Character.jin: 1},
    ).snapshot();

    expect(
      () => snapshot.unlockedTowerTypes[0] = TowerType.droneBay,
      throwsUnsupportedError,
    );
    expect(snapshot.unlockedTowerTypes, [
      TowerType.laser,
      TowerType.rocket,
      TowerType.cryo,
    ]);
  });

  testWidgets('tapping the Camp tab opens the roster and the Map tab returns', (
    tester,
  ) async {
    await tester.pumpWidget(testGamePage());
    await tester.pumpAndSettle();

    // Wired callback → button is visible and tappable.
    expect(findOrionTooltip('Camp'), findsOneWidget);

    await tester.tap(findOrionTooltip('Camp'));
    await tester.pumpAndSettle();

    // CampView is now rendered: its header appears and the world-map
    // header is replaced.
    expect(findOrionTitle('Camp'), findsOneWidget);
    expect(find.text('MAP'), findsNothing);
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);

    // The two starters render as owned squad members.
    expect(find.byKey(const ValueKey('camp-card-haruto')), findsOneWidget);
    expect(find.byKey(const ValueKey('camp-card-mio')), findsOneWidget);

    // The Map tab returns the player to the world map.
    await tester.tap(findOrionTooltip('Patrol Map'));
    await tester.pumpAndSettle();

    expect(find.text('MAP'), findsOneWidget);
    expect(findOrionTitle('Camp'), findsNothing);
  });

  group('camp detail shell bar', () {
    testWidgets(
      'opening an owned member hides the shell bar and shows the detail Back; '
      'a tab switch restores the roster bar',
      (tester) async {
        await tester.pumpWidget(testGamePage());
        await tester.pumpAndSettle();
        await openSheet(tester, Character.haruto);

        expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
        expect(findOrionTooltip('Settings'), findsNothing);
        expect(findOrionTooltip('Back'), findsOneWidget);
        // The detail header carries the Camp title while the shell bar hides.
        expect(findOrionTitle('Camp'), findsOneWidget);
        expect(findOrionTooltip('Character profile'), findsOneWidget);

        await tester.tap(findOrionTooltip('Flare'));
        await tester.pumpAndSettle();
        expect(findOrionTooltip('Settings'), findsOneWidget);
        expect(find.byKey(const ValueKey('flare-fire-1')), findsOneWidget);

        await tester.tap(findOrionTooltip('Camp'));
        await tester.pumpAndSettle();
        expect(findOrionTooltip('Settings'), findsOneWidget);
        expect(find.byKey(const ValueKey('character-sheet')), findsNothing);
        expect(find.byKey(const ValueKey('camp-card-haruto')), findsOneWidget);
      },
    );

    testWidgets('system back from the camp detail restores the shell bar', (
      tester,
    ) async {
      await tester.pumpWidget(testGamePage());
      await tester.pumpAndSettle();
      await openSheet(tester, Character.haruto);
      expect(findOrionTooltip('Settings'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('character-sheet')), findsNothing);
      expect(findOrionTooltip('Settings'), findsOneWidget);
    });

    testWidgets('a missing profile keeps the shell bar on the unavailable '
        'camp view', (tester) async {
      await tester.pumpWidget(
        testGamePage(
          progressStore: _TestCampaignProgressStore(
            loadError: StateError('no'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(findOrionTooltip('Camp'));
      await tester.pumpAndSettle();

      expect(find.text('CAMPAIGN PROGRESS UNAVAILABLE'), findsOneWidget);
      expect(findOrionTooltip('Settings'), findsOneWidget);
      expect(findOrionTooltip('Back'), findsNothing);
    });
  });

  group('codex detail shell bar', () {
    Future<void> openMember(
      WidgetTester tester, [
      Character member = Character.mio,
    ]) async {
      await tester.tap(findOrionTooltip('Codex'));
      await tester.pumpAndSettle();
      final tile = find.byKey(ValueKey('codex-tile-${member.name}'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('codex-detail')), findsOneWidget);
    }

    testWidgets('opening a member hides the shell bar; Back and a tab switch '
        'restore it', (tester) async {
      await tester.pumpWidget(testGamePage());
      await tester.pumpAndSettle();
      await openMember(tester);
      expect(findOrionTooltip('Settings'), findsNothing);
      expect(findOrionTooltip('Back'), findsOneWidget);

      await tester.tap(findOrionTooltip('Back'));
      await tester.pumpAndSettle();
      expect(findOrionTooltip('Settings'), findsOneWidget);
      expect(find.byKey(const ValueKey('codex-detail')), findsNothing);

      await openMember(tester);
      await tester.tap(findOrionTooltip('Flare'));
      await tester.pumpAndSettle();
      expect(findOrionTooltip('Settings'), findsOneWidget);

      // Reopening the tab starts on the gallery.
      await tester.tap(findOrionTooltip('Codex'));
      await tester.pumpAndSettle();
      expect(findOrionTooltip('Settings'), findsOneWidget);
      expect(find.byKey(const ValueKey('codex-detail')), findsNothing);
    });

    testWidgets('system back from a member restores the shell bar', (
      tester,
    ) async {
      await tester.pumpWidget(testGamePage());
      await tester.pumpAndSettle();
      await openMember(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('codex-detail')), findsNothing);
      expect(findOrionTooltip('Settings'), findsOneWidget);
    });

    testWidgets('a level-12 member reads as level one, with nothing to buy', (
      tester,
    ) async {
      await tester.pumpWidget(
        testGamePage(
          progressStore: _TestCampaignProgressStore(
            ownedLevels: const {Character.haruto: 12, Character.mio: 1},
            squad: const [Character.haruto, Character.mio],
            scrip: 1240,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openMember(tester, Character.haruto);

      expect(find.text('Lv 1'), findsOneWidget);
      expectCampStat(tester, 'damage', '12');
      expect(find.byKey(const ValueKey('level-up-button')), findsNothing);
    });
  });

  group('camp level-up purchases (HPA-923 task 4)', () {
    testWidgets(
      'a press commits one atomic write, republishes the sheet and the '
      'raised level reaches battle',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {Character.haruto: 1, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();
        await openSheet(tester, Character.haruto);

        final sheet = find.byKey(const ValueKey('character-sheet'));
        final l10n = englishL10n;

        // HPA-1284: rank-E Haruto's tier-1 laser starts at 12 and the
        // additive 5% first step previews 12.6 in the gain row; the stat
        // strip carries the current damage.
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 1),
        );
        expectCampStat(tester, 'damage', '12');
        // levelUpCost(1) = 60 rides on the button's semantics label.
        expect(
          campLevelUpButton(tester).semanticsLabel,
          l10n.campLevelUpCost('60'),
        );
        expectSemanticsLabel(
          tester,
          l10n.campLevelUpCost('60'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('level-up-button')));
        await tester.pumpAndSettle();

        // One write: the level raised and the wallet debited in the same
        // committed payload.
        expect(store.saveCalls, 1);
        expect(store.ownedLevels[Character.haruto], 2);
        expect(store.scrip, 440);

        // The sheet stays mounted and republishes committed state — level,
        // balance, the committed 12.6 damage and the new 2→3 price all read
        // the saved profile.
        expect(sheet, findsOneWidget);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 2),
        );
        // The sheet chip and the shell's top-bar chip both read the
        // committed wallet; scope this to the sheet's own affordance.
        expect(
          find.descendant(
            of: sheet,
            matching: find.bySemanticsLabel('440 Scrip'),
          ),
          findsOneWidget,
        );
        expectCampStat(tester, 'damage', '12.6');
        expect(
          campLevelUpButton(tester).semanticsLabel,
          l10n.campLevelUpCost('${GameBalance.levelUpCost(2)}'),
        );

        // Back to the roster — the committed level shows there too.
        await tester.tap(findOrionTooltip('Back'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('camp-card-haruto')),
            matching: find.text('Lv 2'),
          ),
          findsOneWidget,
        );

        // The raised persistent level reaches battle: a launched run reads
        // the committed profile for its squad levels.
        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);
        expect(game!.snapshot.squadLevels[Character.haruto], 2);

        final reloaded = await store.load();
        expect(reloaded.ownedLevels[Character.haruto], 2);
        expect(reloaded.scrip, 440);
      },
    );

    testWidgets(
      'a failed write keeps level and wallet, leaves the sheet mounted '
      'and stays retryable',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {Character.haruto: 4, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
          delaySaves: true,
          failOnSaveIndices: {0},
        );
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();
        await openSheet(tester, Character.haruto);

        await tester.tap(find.byKey(const ValueKey('level-up-button')));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();

        // Nothing advanced: the committed level, wallet and sheet all read
        // the pre-press state, the shell breadcrumb reports, and the page
        // did not navigate anywhere.
        expect(find.text('Could not save campaign progress.'), findsOneWidget);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 4),
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('character-sheet')),
            matching: find.bySemanticsLabel('500 Scrip'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
        expect(findOrionTooltip('Back'), findsOneWidget);
        expect(store.ownedLevels[Character.haruto], 4);
        expect(store.scrip, 500);
        expect(store.saveCalls, 1);

        // The action is retryable: not busy, not disabled.
        final retryable = tester.widget<OrionPrimaryButton>(
          find.byKey(const ValueKey('level-up-button')),
        );
        expect(retryable.onPressed, isNotNull);
        expect(retryable.loading, isFalse);

        await tester.tap(find.byKey(const ValueKey('level-up-button')));
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        store.saveCompletions[1].complete();
        await tester.pumpAndSettle();

        expect(store.saveCalls, 2);
        expect(store.ownedLevels[Character.haruto], 5);
        expect(store.scrip, 320);
        expect(find.text('Could not save campaign progress.'), findsNothing);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 5),
        );

        final reloaded = await store.load();
        expect(reloaded.ownedLevels[Character.haruto], 5);
        expect(reloaded.scrip, 320);
      },
    );

    testWidgets(
      'level up is single-flight and cues once only after the commit',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {Character.haruto: 4, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
          delaySaves: true,
        );
        final feedback = _CueCountingFeedback();
        Widget host() =>
            testGamePage(progressStore: store, gameFeedback: feedback);
        await tester.pumpWidget(host());
        await tester.pumpAndSettle();
        await openSheet(tester, Character.haruto);

        // Both presses land before the busy rebuild: the page's
        // single-flight guard must collapse them into one queued write —
        // the same protection the mission Retry Save guard provides.
        final levelUp = find.byKey(const ValueKey('level-up-button'));
        await tester.tap(levelUp);
        await tester.tap(levelUp);
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        expect(store.saveCalls, 1);
        expect(store.saveCompletions, hasLength(1));

        // The busy rebuild lands on the next frame — the write is still in
        // flight, so the action renders inert and further taps reach nothing.
        await tester.pump();
        final busy = tester.widget<OrionPrimaryButton>(levelUp);
        expect(busy.loading, isTrue);
        // The pending reason announces itself to assistive tech as a live
        // region, not just visible copy.
        final semanticsHandle = tester.ensureSemantics();
        try {
          final data = tester.getSemantics(levelUp).getSemanticsData();
          expect(data.flagsCollection.isLiveRegion, isTrue);
          expect(data.label, englishL10n.commonSaving);
        } finally {
          semanticsHandle.dispose();
        }
        await tester.tap(levelUp);
        await tester.pump();
        expect(store.saveCalls, 1);
        // The busy press queued no second write, so no second cue.
        expect(feedback.characterLeveledUpCalls, 0);

        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();
        expect(store.saveCalls, 1);
        expect(store.ownedLevels[Character.haruto], 5);
        expect(store.scrip, 320);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 5),
        );
        expect(feedback.characterLeveledUpCalls, 1);

        // A genuine in-place rebuild of the mounted page — the committed
        // sheet included — re-emits nothing: the cue belongs to the
        // commit, not to any build.
        final cuesBeforeRebuild = feedback.cueSnapshot();
        await rebuildMountedPage(tester, host);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 5),
        );
        expect(feedback.cueSnapshot(), cuesBeforeRebuild);
      },
    );

    testWidgets('a failed level write cues nothing until the retry commits', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        ownedLevels: const {Character.haruto: 4, Character.mio: 1},
        squad: const [Character.haruto, Character.mio],
        scrip: 500,
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      final feedback = _CueCountingFeedback();
      await tester.pumpWidget(
        testGamePage(progressStore: store, gameFeedback: feedback),
      );
      await tester.pumpAndSettle();
      await openSheet(tester, Character.haruto);

      await tester.tap(find.byKey(const ValueKey('level-up-button')));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      // The write failed: wallet and level untouched, failure breadcrumb,
      // no success cue.
      expect(find.text('Could not save campaign progress.'), findsOneWidget);
      expect(store.saveCalls, 1);
      expect(store.ownedLevels[Character.haruto], 4);
      expect(store.scrip, 500);
      expect(feedback.characterLeveledUpCalls, 0);

      store.failOnSaveIndices.clear();
      await tester.tap(find.byKey(const ValueKey('level-up-button')));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(store.saveCalls, 2);
      expect(store.ownedLevels[Character.haruto], 5);
      expect(store.scrip, 320);
      expect(
        campGainRowLabel(tester),
        expectedCampGainLabel(Character.haruto, 5),
      );
      expect(feedback.characterLeveledUpCalls, 1);
    });

    testWidgets(
      'a committed purchase awaiting its frame rejects a stale-button '
      'press priced at the old level',
      (tester) async {
        // Immediate (undelayed) saves: the queued write drains on the
        // tap's own microtask flush, so _committed advances and _isBusy
        // clears before any rebuild — the previously rendered enabled
        // button still dispatches, carrying the OLD displayed level.
        final store = _TestCampaignProgressStore(
          ownedLevels: const {Character.haruto: 4, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
        );
        final feedback = _CueCountingFeedback();
        await tester.pumpWidget(
          testGamePage(progressStore: store, gameFeedback: feedback),
        );
        await tester.pumpAndSettle();
        await openSheet(tester, Character.haruto);

        // Both presses land on the same stale sheet — no pump between.
        final levelUp = find.byKey(const ValueKey('level-up-button'));
        await tester.tap(levelUp);
        await tester.tap(levelUp);
        await tester.pumpAndSettle();

        // One write, one debit at the displayed 180: the stale second
        // press rejects instead of charging the 5→6 price, and nothing
        // reports a phantom failure over the committed purchase.
        expect(store.saveCalls, 1);
        expect(store.ownedLevels[Character.haruto], 5);
        expect(store.scrip, 320);
        expect(find.text('Could not complete level up.'), findsNothing);
        expect(find.text('Could not save campaign progress.'), findsNothing);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 5),
        );
        // The rejected stale press added no cue over the committed one.
        expect(feedback.characterLeveledUpCalls, 1);

        // The republished price is live: a new press buys 5→6 for 220.
        expect(
          campLevelUpButton(tester).semanticsLabel,
          englishL10n.campLevelUpCost('${GameBalance.levelUpCost(5)}'),
        );
        await tester.tap(levelUp);
        await tester.pumpAndSettle();
        expect(store.saveCalls, 2);
        expect(store.ownedLevels[Character.haruto], 6);
        expect(store.scrip, 100);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 6),
        );
        expect(feedback.characterLeveledUpCalls, 2);
      },
    );

    testWidgets(
      'insufficient funds and the cap keep the button off the write path',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: GameBalance.characterMaxLevel,
          },
          squad: const [Character.haruto],
          scrip: 30,
        );
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();
        await openSheet(tester, Character.haruto);

        expect(
          campLevelUpButton(tester).label,
          englishL10n.commonNeedsScrip('${GameBalance.levelUpCost(1)}'),
        );
        expect(
          find.text('NEEDS ${GameBalance.levelUpCost(1)} SCRIP'),
          findsOneWidget,
        );
        var button = campLevelUpButton(tester);
        expect(button.onPressed, isNull);
        await tester.tap(find.byKey(const ValueKey('level-up-button')));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 0);

        // Back to the roster and open the capped member: the cap reason
        // replaces the price and stays off the write path as well.
        await tester.tap(findOrionTooltip('Back'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('camp-card-mio')));
        await tester.pumpAndSettle();
        expect(
          campLevelUpButton(tester).label,
          englishL10n.campMaxLevelReached,
        );
        expect(find.text('MAX LEVEL REACHED'), findsOneWidget);
        button = campLevelUpButton(tester);
        expect(button.onPressed, isNull);
        await tester.tap(find.byKey(const ValueKey('level-up-button')));
        await tester.pumpAndSettle();

        expect(store.saveCalls, 0);
        expect(store.ownedLevels[Character.mio], GameBalance.characterMaxLevel);
        expect(store.scrip, 30);
      },
    );

    testWidgets('an in-flight reset holds Level Up off the write path from an '
        'open sheet', (tester) async {
      final store = _TestCampaignProgressStore(
        ownedLevels: const {Character.haruto: 4, Character.mio: 1},
        squad: const [Character.haruto, Character.mio],
        scrip: 500,
        delayResets: true,
      );
      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();
      await tester.tap(findOrionTooltip('Camp'));
      await tester.pumpAndSettle();

      // Settings lives in the roster's shell bar: start the delayed reset
      // there, then open the sheet while the store write runs.
      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await _pumpUntil(tester, () => store.resetCompletions.isNotEmpty);
      await tester.pump();
      await openSheet(tester, Character.haruto, settle: false);

      expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
      final levelUp = find.byKey(const ValueKey('level-up-button'));
      expect(tester.widget<OrionPrimaryButton>(levelUp).loading, isTrue);
      await tester.tap(levelUp);
      await tester.pump();
      expect(store.saveCalls, 0);

      store.resetCompletions.single.complete();
      await tester.pumpAndSettle();

      // The sheet republishes the wiped profile — starter level and
      // wallet, the reset notice intact, and no purchase queued behind
      // the reset to debit afterward or overwrite the breadcrumb.
      expect(find.text('Campaign reset.'), findsOneWidget);
      expect(find.text('Could not save campaign progress.'), findsNothing);
      expect(
        campGainRowLabel(tester),
        expectedCampGainLabel(Character.haruto, 1),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('character-sheet')),
          matching: find.bySemanticsLabel('0 Scrip'),
        ),
        findsOneWidget,
      );
      expect(
        campLevelUpButton(tester).label,
        englishL10n.commonNeedsScrip('60'),
      );
      expect(find.text('NEEDS 60 SCRIP'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(store.ownedLevels[Character.haruto], 1);
      expect(store.scrip, 0);
    });

    testWidgets(
      'a failed reset queues no purchase and leaves Level Up retryable',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {Character.haruto: 4, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
          delayResets: true,
          resetResults: [StateError('reset failed')],
        );
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();
        await tester.tap(findOrionTooltip('Camp'));
        await tester.pumpAndSettle();

        // Settings lives in the roster's shell bar: start the delayed reset
        // there, then open the sheet while the store write runs.
        await openResetCampaignDialog(tester);
        await tester.tap(find.widgetWithText(TextButton, 'Reset'));
        await _pumpUntil(tester, () => store.resetCompletions.isNotEmpty);
        await tester.pump();
        await openSheet(tester, Character.haruto, settle: false);

        // Inert while the reset runs — nothing may queue behind it.
        expect(
          tester
              .widget<OrionPrimaryButton>(
                find.byKey(const ValueKey('level-up-button')),
              )
              .loading,
          isTrue,
        );
        await tester.tap(find.byKey(const ValueKey('level-up-button')));
        await tester.pump();
        expect(store.saveCalls, 0);

        store.resetCompletions.single.complete();
        await tester.pumpAndSettle();

        // The failed reset keeps the committed profile; the action is
        // retryable and a purchase now writes normally.
        expect(find.text('Could not reset campaign progress.'), findsOneWidget);
        expect(
          campGainRowLabel(tester),
          expectedCampGainLabel(Character.haruto, 4),
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('character-sheet')),
            matching: find.bySemanticsLabel('500 Scrip'),
          ),
          findsOneWidget,
        );
        final retryable = tester.widget<OrionPrimaryButton>(
          find.byKey(const ValueKey('level-up-button')),
        );
        expect(retryable.onPressed, isNotNull);

        await tester.tap(find.byKey(const ValueKey('level-up-button')));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 1);
        expect(store.ownedLevels[Character.haruto], 5);
        expect(store.scrip, 320);
      },
    );

    testWidgets(
      'a reset completing under a non-starter sheet falls back to the roster '
      'and restores the shell bar',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 4,
            Character.mio: 1,
            Character.sayo: 3,
          },
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
          delayResets: true,
        );
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();
        await tester.tap(findOrionTooltip('Camp'));
        await tester.pumpAndSettle();

        await openResetCampaignDialog(tester);
        await tester.tap(find.widgetWithText(TextButton, 'Reset'));
        await _pumpUntil(tester, () => store.resetCompletions.isNotEmpty);
        await tester.pump();

        // Open the non-starter detail while the wipe is still pending.
        await openSheet(tester, Character.sayo, settle: false);
        expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
        expect(findOrionTooltip('Settings'), findsNothing);

        store.resetCompletions.single.complete();
        await tester.pumpAndSettle();

        // The page published CampaignSave.empty (starters only): Sayo is no
        // longer owned, so both Camp and the shell fall back to the roster.
        expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
        expect(find.byKey(const ValueKey('character-sheet')), findsNothing);
        expect(find.byKey(const ValueKey('camp-card-haruto')), findsOneWidget);
        expect(findOrionTooltip('Settings'), findsOneWidget);
        expect(find.text('Campaign reset.'), findsOneWidget);
      },
    );
  });

  group('flare purchases (HPA-923 task 5)', () {
    testWidgets('the Flare tab shows the fixed rates, balance and both '
        'packs', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 1240);
      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();
      await openFlare(tester);

      // The shell top bar carries the committed wallet next to the medals.
      expect(find.bySemanticsLabel('1,240 Scrip'), findsOneWidget);
      expect(find.bySemanticsLabel('0 of 21 campaign medals'), findsOneWidget);
      expect(
        find.text('Duplicates refund 10–2,000 Scrip by rank'),
        findsOneWidget,
      );
      for (final rate in ['0.1%', '0.5%', '2%', '10%', '20%', '67.4%']) {
        expect(find.text(rate), findsOneWidget, reason: 'rate $rate');
      }
      expect(find.text('FIRE FLARE'), findsOneWidget);
      // The price line paints the Scrip icon plus the grouped amount.
      expect(find.text('100'), findsOneWidget);
      expect(find.text('FIRE 10'), findsOneWidget);
      expect(find.text('1,000'), findsOneWidget);
    });

    testWidgets(
      'a fired flare rolls inside the queued save, commits one atomic '
      'write and reveals the batch without touching the squad',
      (tester) async {
        final store = _TestCampaignProgressStore(scrip: 1240);
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            // D-rank roll, first D pick → sayo, new to the starter roster.
            flareRandom: _ScriptedRandom([6740, 0]),
          ),
        );
        await tester.pumpAndSettle();
        await openFlare(tester);

        await tester.tap(fireButton(1));
        await tester.pumpAndSettle();

        // One write carried fee + recruit + no squad edit in a single
        // payload — 100 for the pack, sayo joins at level 1, squad stays
        // the two starters.
        expect(store.saveCalls, 1);
        expect(store.scrip, 1140);
        expect(store.ownedLevels[Character.sayo], 1);
        expect(store.squad, CampaignSave.starterSquad);

        // The committed result is revealed: kicker, portrait, balance in
        // shell and summary. A duplicate-free single pull draws no tile
        // and no refund block.
        expect(find.text('1 FLARE FIRED'), findsOneWidget);
        expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
        expect(find.byKey(const ValueKey('flare-draw-0')), findsNothing);
        expect(find.textContaining('SPARE DOG TAG'), findsNothing);
        expect(find.text('BALANCE'), findsOneWidget);
        // The balance readout and the shell's Scrip chip both carry 1,140.
        expect(find.text('1,140'), findsWidgets);
        expect(find.bySemanticsLabel('1,140 Scrip'), findsOneWidget);

        // TO ROSTER lands on Camp, where the recruit reads owned at
        // level 1 and the squad count is untouched.
        await tester.tap(find.byKey(const ValueKey('flare-to-roster')));
        await tester.pumpAndSettle();
        expect(findOrionTitle('Camp'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('camp-squad-filter')),
            matching: find.text('Squad 2/6'),
          ),
          findsOneWidget,
        );
        final sayoCard = find.byKey(const ValueKey('camp-card-sayo'));
        await tester.scrollUntilVisible(
          sayoCard,
          250,
          scrollable: find.descendant(
            of: find.byType(GridView),
            matching: find.byType(Scrollable),
          ),
        );
        expect(
          find.descendant(of: sayoCard, matching: find.text('Lv 1')),
          findsOneWidget,
        );

        // Returning to Flare shows the fire screen again — the revealed
        // batch does not linger across destinations.
        await tester.tap(findOrionTooltip('Flare'));
        await tester.pumpAndSettle();
        expect(
          find.text('Duplicates refund 10–2,000 Scrip by rank'),
          findsOneWidget,
        );
        expect(find.text('1 FLARE FIRED'), findsNothing);
      },
    );

    testWidgets('a ten-pull shows every ordered draw, refund totals and the '
        'resulting balance', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 1240);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // Rank roll then same-rank pick per draw:
          // sayo NEW, haruto dup+10, tetsuo NEW, mio dup+10, hikari NEW,
          // sayo in-batch dup+25, haruto dup+10, kaito NEW, mio dup+10,
          // elena NEW → 5 recruits, 65 refunded, balance 305.
          flareRandom: _ScriptedRandom([
            6740,
            0,
            0,
            0,
            6740,
            1,
            0,
            1,
            9990,
            0,
            6740,
            0,
            0,
            0,
            8740,
            1,
            0,
            1,
            9740,
            0,
          ]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      // Eligible first ten: the promise line sits under the odds.
      expect(
        find.byKey(const ValueKey('flare-guarantee-line')),
        findsOneWidget,
      );

      await tester.tap(fireButton(10));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      // The naturally successful first ten consumes the guarantee too.
      expect(store.firstTenFlareUsed, isTrue);
      expect(store.scrip, 305);
      for (final recruit in [
        Character.sayo,
        Character.tetsuo,
        Character.hikari,
        Character.kaito,
        Character.elena,
      ]) {
        expect(store.ownedLevels[recruit], 1, reason: recruit.name);
      }
      expect(store.squad, CampaignSave.starterSquad);

      expect(find.text('10 FLARES FIRED'), findsOneWidget);
      expect(findOrionTitle('5 new recruits'), findsOneWidget);
      for (var index = 0; index < 10; index += 1) {
        expect(
          find.byKey(ValueKey('flare-draw-$index')),
          findsOneWidget,
          reason: 'draw $index',
        );
      }
      expect(find.text('5 SPARE DOG TAGS TRADED'), findsOneWidget);
      expect(find.text('+65 Scrip'), findsOneWidget);
      // The balance readout and the shell's Scrip chip both carry 305.
      expect(find.text('305'), findsWidgets);

      // FIRE AGAIN returns to the fire screen for another roll.
      await tester.tap(find.byKey(const ValueKey('flare-again')));
      await tester.pumpAndSettle();
      expect(
        find.text('Duplicates refund 10–2,000 Scrip by rank'),
        findsOneWidget,
      );
      expect(find.text('FIRE FLARE'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
    });

    testWidgets('the batch is revealed only after the save commits', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(scrip: 1240, delaySaves: true);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([6740, 0]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(1));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await tester.pump();

      // The write is still in flight: nothing is revealed, the fired
      // pack reads SAVING… and holds its spinner, the other keeps its
      // own price line.
      expect(find.text('1 FLARE FIRED'), findsNothing);
      expect(find.text('SAVING…'), findsOneWidget);
      expect(find.text('1,000'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-draw-0')), findsNothing);
      expect(
        tester.widget<OrionPrimaryButton>(fireButton(1)).onPressed,
        isNull,
      );

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      expect(find.text('1 FLARE FIRED'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
    });

    testWidgets('a second pack tap before the page updates is ignored: one '
        'write, one debit, one result, and only Fire Flare loads and '
        'announces', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 1240, delaySaves: true);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // D-rank roll, first D pick → sayo, new to the starter roster.
          flareRandom: _ScriptedRandom([6740, 0]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      // No pump between the taps: isSavingProgress is still false when
      // the second lands, so the view's own claim must reject it.
      await tester.tap(fireButton(1));
      await tester.tap(fireButton(10));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await tester.pump();

      // One write accepted; the fired pack alone is loading and live.
      expect(store.saveCalls, 1);
      final one = tester.widget<OrionPrimaryButton>(fireButton(1));
      final ten = tester.widget<OrionPrimaryButton>(fireButton(10));
      expect(one.loading, isTrue);
      expect(one.liveRegion, isTrue);
      expect(ten.loading, isFalse);
      expect(ten.liveRegion, isFalse);

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      // The debit and the result are for one flare.
      expect(store.saveCalls, 1);
      expect(store.scrip, 1140);
      expect(find.text('1 FLARE FIRED'), findsOneWidget);
    });

    testWidgets('the same held save holds with Fire 10 first: one write, '
        'one debit, one result, and only Fire 10 loads and announces', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(scrip: 1240, delaySaves: true);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // Rank roll then same-rank pick per draw: sayo NEW, haruto
          // dup+10, tetsuo NEW, mio dup+10, hikari NEW, sayo in-batch
          // dup+25, haruto dup+10, kaito NEW, mio dup+10, elena NEW → 5
          // recruits, 65 refunded: 1,240 − 1,000 + 65 = balance 305.
          flareRandom: _ScriptedRandom([
            6740,
            0,
            0,
            0,
            6740,
            1,
            0,
            1,
            9990,
            0,
            6740,
            0,
            0,
            0,
            8740,
            1,
            0,
            1,
            9740,
            0,
          ]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(10));
      await tester.tap(fireButton(1));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await tester.pump();

      expect(store.saveCalls, 1);
      final one = tester.widget<OrionPrimaryButton>(fireButton(1));
      final ten = tester.widget<OrionPrimaryButton>(fireButton(10));
      expect(ten.loading, isTrue);
      expect(ten.liveRegion, isTrue);
      expect(one.loading, isFalse);
      expect(one.liveRegion, isFalse);

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      // The debit and the result are for ten flares — 1,000 once, the
      // 65 duplicate refund credited back.
      expect(store.saveCalls, 1);
      expect(store.scrip, 305);
      expect(find.text('10 FLARES FIRED'), findsOneWidget);
    });

    testWidgets('a failed save keeps balance, roster and place; a retry '
        'rolls fresh', (tester) async {
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // First roll recruits sayo (rejected write); the retry consumes
          // the next scripted pair and recruits tetsuo instead.
          flareRandom: _ScriptedRandom([6740, 0, 6740, 1]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(1));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      // The shell breadcrumb reports on the Flare screen; nothing moved —
      // no result, no Scrip, no roster change, no navigation.
      expect(find.text('Could not save campaign progress.'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-fire-1')), findsOneWidget);
      expect(find.text('1 FLARE FIRED'), findsNothing);
      expect(find.bySemanticsLabel('1,240 Scrip'), findsOneWidget);
      expect(store.saveCalls, 1);
      expect(store.scrip, 1240);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);

      // Retry is a fresh roll — the second scripted pair recruits tetsuo.
      await tester.tap(fireButton(1));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(store.saveCalls, 2);
      expect(store.scrip, 1140);
      expect(store.ownedLevels[Character.tetsuo], 1);
      expect(store.ownedLevels.containsKey(Character.sayo), isFalse);
      expect(find.byKey(const ValueKey('flare-hero-tetsuo')), findsOneWidget);
      expect(find.text('Could not save campaign progress.'), findsNothing);
    });

    testWidgets('flare purchases are single-flight on rapid taps', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(scrip: 1240, delaySaves: true);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // A second queued purchase could still roll and commit — the
          // script must survive long enough for that to be observable.
          flareRandom: _ScriptedRandom([6740, 0, 6740, 1]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      // Both presses land before the busy rebuild: the page guard must
      // collapse them into one queued write.
      final fire = fireButton(1);
      await tester.tap(fire);
      await tester.tap(fire);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      expect(store.saveCalls, 1);
      expect(store.saveCompletions, hasLength(1));

      // While the write is in flight a further tap reaches nothing.
      await tester.tap(fire);
      await tester.pump();
      expect(store.saveCalls, 1);

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(store.scrip, 1140);
      // Rejected, not silently failed: no second write and no failure
      // breadcrumb from an exhausted or refused second roll.
      expect(find.text('Could not save campaign progress.'), findsNothing);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
    });

    testWidgets(
      'an accepted pack cues the launch on validation and the reveal once '
      'on commit',
      (tester) async {
        final store = _TestCampaignProgressStore(scrip: 1240, delaySaves: true);
        final feedback = _CueCountingFeedback();
        final scriptedRandom = _ScriptedRandom([6740, 0]);
        Widget host() => testGamePage(
          progressStore: store,
          // 6740 → D rank, pick 0 → sayo, new to the roster.
          flareRandom: scriptedRandom,
          gameFeedback: feedback,
        );
        await tester.pumpWidget(host());
        await tester.pumpAndSettle();
        await openFlare(tester);

        await tester.tap(fireButton(1));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        await tester.pump();

        // The launch is an attempt cue: played inside the queued buildSave
        // once the payload validated, while the write is still in flight.
        // The reveal waits for the commit.
        expect(store.scrip, 1240);
        expect(feedback.flareLaunchedCalls, 1);
        expect(feedback.recruitRevealedCalls, 0);
        expect(find.text('1 FLARE FIRED'), findsNothing);

        store.saveCompletions[0].complete();
        await tester.pumpAndSettle();

        expect(store.scrip, 1140);
        expect(find.text('1 FLARE FIRED'), findsOneWidget);
        expect(feedback.flareLaunchedCalls, 1);
        expect(feedback.recruitRevealedNormalCalls, 1);
        expect(feedback.recruitRevealedRareCalls, 0);

        // A genuine in-place rebuild of the mounted page — the committed
        // result still mounted — re-emits nothing: the reveal belongs to
        // the one commit.
        final cuesBeforeRebuild = feedback.cueSnapshot();
        await rebuildMountedPage(tester, host);
        expect(find.text('1 FLARE FIRED'), findsOneWidget);
        expect(feedback.cueSnapshot(), cuesBeforeRebuild);

        // Navigating on adds no reveal: the cue belongs to the one commit,
        // not to the results screen's lifetime.
        await tester.tap(find.byKey(const ValueKey('flare-again')));
        await tester.pumpAndSettle();
        expect(
          find.text('Duplicates refund 10–2,000 Scrip by rank'),
          findsOneWidget,
        );
        expect(feedback.recruitRevealedCalls, 1);
      },
    );

    testWidgets('an A/S draw flips the committed reveal to the rare variant', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(scrip: 1240);
      final feedback = _CueCountingFeedback();
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // 9990 → S rank, pick 0 → hikari, new to the roster.
          flareRandom: _ScriptedRandom([9990, 0]),
          gameFeedback: feedback,
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(1));
      await tester.pumpAndSettle();

      expect(store.ownedLevels[Character.hikari], 1);
      expect(store.scrip, 1140);
      expect(find.text('1 FLARE FIRED'), findsOneWidget);
      expect(feedback.flareLaunchedCalls, 1);
      expect(feedback.recruitRevealedRareCalls, 1);
      expect(feedback.recruitRevealedNormalCalls, 0);
    });

    testWidgets('a mixed ten-pull reveals rare exactly once', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 1240);
      final feedback = _CueCountingFeedback();
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // Same script as the ordered-draw test: five recruits including
          // the S-rank hikari among five duplicate refunds.
          flareRandom: _ScriptedRandom([
            6740,
            0,
            0,
            0,
            6740,
            1,
            0,
            1,
            9990,
            0,
            6740,
            0,
            0,
            0,
            8740,
            1,
            0,
            1,
            9740,
            0,
          ]),
          gameFeedback: feedback,
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(10));
      await tester.pumpAndSettle();

      expect(store.scrip, 305);
      expect(find.text('10 FLARES FIRED'), findsOneWidget);
      expect(feedback.flareLaunchedCalls, 1);
      expect(feedback.recruitRevealedRareCalls, 1);
      expect(feedback.recruitRevealedNormalCalls, 0);
      expect(feedback.scripGainedCalls, 0);
    });

    testWidgets(
      'a duplicate-only batch still reveals once and pays no gain cue',
      (tester) async {
        final store = _TestCampaignProgressStore(scrip: 1240);
        final feedback = _CueCountingFeedback();
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            // 0 → E rank, pick 0 → haruto, owned by the starter profile.
            flareRandom: _ScriptedRandom([0, 0]),
            gameFeedback: feedback,
          ),
        );
        await tester.pumpAndSettle();
        await openFlare(tester);

        await tester.tap(fireButton(1));
        await tester.pumpAndSettle();

        expect(store.saveCalls, 1);
        // 1240 − 100 pack + 10 duplicate refund.
        expect(store.scrip, 1150);
        expect(find.text('1 FLARE FIRED'), findsOneWidget);
        expect(feedback.recruitRevealedNormalCalls, 1);
        expect(feedback.recruitRevealedRareCalls, 0);
        // A refund is shown on the reveal, never announced as a gain.
        expect(feedback.scripGainedCalls, 0);
      },
    );

    testWidgets(
      'a duplicate-only rare draw reveals rare once and pays no gain cue',
      (tester) async {
        // Unlike the E-rank duplicate-only case above, the pack here is
        // all duplicates AND rare: a rarity check that filtered duplicates
        // out would wrongly go silent.
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 1,
            Character.hikari: 1,
          },
          scrip: 1240,
        );
        final feedback = _CueCountingFeedback();
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            // 9990 → S rank, pick 0 → hikari — already owned, so the
            // 1-pack lands as a single rare duplicate.
            flareRandom: _ScriptedRandom([9990, 0]),
            gameFeedback: feedback,
          ),
        );
        await tester.pumpAndSettle();
        await openFlare(tester);

        await tester.tap(fireButton(1));
        await tester.pumpAndSettle();

        expect(store.saveCalls, 1);
        // 1240 − 100 pack + 2000 S-rank duplicate refund.
        expect(store.scrip, 3140);
        // The roster is unchanged: the duplicate traded back as Scrip.
        expect(store.ownedLevels, {
          Character.haruto: 1,
          Character.mio: 1,
          Character.hikari: 1,
        });
        expect(find.text('1 FLARE FIRED'), findsOneWidget);
        expect(feedback.flareLaunchedCalls, 1);
        expect(feedback.recruitRevealedRareCalls, 1);
        expect(feedback.recruitRevealedNormalCalls, 0);
        // A rare duplicate is still a refund, never a Scrip gain.
        expect(feedback.scripGainedCalls, 0);
      },
    );

    testWidgets('an insufficient-Scrip press never launches', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 30);
      final feedback = _CueCountingFeedback();
      await tester.pumpWidget(
        testGamePage(progressStore: store, gameFeedback: feedback),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      // The packs render disabled on 30 Scrip, so the rejection arrives
      // through the view callback: withFlareBatch re-validates affordability
      // inside the queue and rejects before any cue could fire.
      final flareView = tester.widget<FlareView>(find.byType(FlareView));
      expect(fireButton(1), findsOneWidget);
      expect(
        tester.widget<OrionPrimaryButton>(fireButton(1)).onPressed,
        isNull,
      );
      flareView.onFire!(1);
      await tester.pumpAndSettle();

      expect(find.text('Not enough Scrip.'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(feedback.flareLaunchedCalls, 0);
      expect(feedback.recruitRevealedCalls, 0);
    });

    testWidgets('a failed store allows the launch but never the reveal', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      final feedback = _CueCountingFeedback();
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // First roll recruits sayo (write fails); the retry's fresh roll
          // recruits tetsuo.
          flareRandom: _ScriptedRandom([6740, 0, 6740, 1]),
          gameFeedback: feedback,
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(1));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      expect(find.text('Could not save campaign progress.'), findsOneWidget);
      expect(find.text('1 FLARE FIRED'), findsNothing);
      expect(store.scrip, 1240);
      // The payload validated, so the attempt cue played; the reveal has
      // nothing committed to announce.
      expect(feedback.flareLaunchedCalls, 1);
      expect(feedback.recruitRevealedCalls, 0);

      store.failOnSaveIndices.clear();
      await tester.tap(fireButton(1));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(store.saveCalls, 2);
      expect(store.scrip, 1140);
      expect(find.byKey(const ValueKey('flare-hero-tetsuo')), findsOneWidget);
      expect(feedback.flareLaunchedCalls, 2);
      expect(feedback.recruitRevealedNormalCalls, 1);
    });

    testWidgets('a committed result awaiting its frame rejects a second '
        'fire dispatched by the stale button', (tester) async {
      // Immediate (undelayed) saves: the queued write drains on the tap's
      // own microtask flush, so _flareResult commits and _isBusy clears
      // before any rebuild — the previously rendered enabled Fire button
      // is what a second tap still dispatches against.
      final store = _TestCampaignProgressStore(scrip: 1240);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([6740, 0, 6740, 1]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      // Both presses land on the same stale fire screen — no pump between.
      final fire = fireButton(1);
      await tester.tap(fire);
      await tester.tap(fire);
      await tester.pumpAndSettle();

      // One write, one debit, and the FIRST batch revealed — a second
      // purchase must not have replaced the unseen result.
      expect(store.saveCalls, 1);
      expect(store.scrip, 1140);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-hero-tetsuo')), findsNothing);

      // FIRE AGAIN clears the committed batch and re-arms the packs: the
      // intended repeat-purchase path rolls the second scripted pair.
      await tester.tap(find.byKey(const ValueKey('flare-again')));
      await tester.pumpAndSettle();
      await tester.tap(fire);
      await tester.pumpAndSettle();
      expect(store.saveCalls, 2);
      expect(store.scrip, 1040);
      expect(find.byKey(const ValueKey('flare-hero-tetsuo')), findsOneWidget);
    });

    testWidgets('insufficient committed funds keep the pack off the write '
        'path', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 500);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // No values scripted: a reached roll would throw out of values.
          flareRandom: _ScriptedRandom([]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      // Fire 1 is affordable (500 >= 100); Fire 10 is not — the readable
      // reason rides above the disabled pack.
      expect(find.text('NEEDS 1,000 SCRIP'), findsOneWidget);
      expect(
        tester.widget<OrionPrimaryButton>(fireButton(10)).onPressed,
        isNull,
      );
      await tester.tap(fireButton(10));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);
    });

    testWidgets('a Flare-route reset failure renders the shell breadcrumb', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        resetResults: [StateError('reset failed')],
      );
      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();
      await openFlare(tester);

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      // The failure must land on the visible shell line — not the hidden
      // map breadcrumb the old camp||codex branch would have used.
      expect(find.text('Could not reset campaign progress.'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-fire-1')), findsOneWidget);
      expect(find.bySemanticsLabel('1,240 Scrip'), findsOneWidget);
      expect(store.scrip, 1240);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
    });

    testWidgets(
      'rejected purchases report domain reasons instead of save failure',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: GameBalance.characterMaxLevel,
            Character.mio: 1,
          },
          squad: const [Character.haruto, Character.mio],
          scrip: 10,
        );
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();

        // Camp: unaffordable level-up reports "Not enough Scrip.".
        await tester.tap(findOrionTooltip('Camp'));
        await tester.pumpAndSettle();
        final campView = tester.widget<CampView>(find.byType(CampView));
        campView.onLevelUp!(Character.mio, 1);
        await tester.pumpAndSettle();
        expect(find.text('Not enough Scrip.'), findsOneWidget);
        expect(find.text('Could not save campaign progress.'), findsNothing);

        // Camp: max-level character reports "Already at max level.".
        campView.onLevelUp!(Character.haruto, GameBalance.characterMaxLevel);
        await tester.pumpAndSettle();
        expect(find.text('Already at max level.'), findsOneWidget);
        expect(find.text('Could not save campaign progress.'), findsNothing);

        // Flare: unaffordable pack reports "Not enough Scrip.".
        await tester.tap(findOrionTooltip('Flare'));
        await tester.pumpAndSettle();
        final flareView = tester.widget<FlareView>(find.byType(FlareView));
        flareView.onFire!(1);
        await tester.pumpAndSettle();
        expect(find.text('Not enough Scrip.'), findsOneWidget);
        expect(find.text('Could not save campaign progress.'), findsNothing);
        expect(store.saveCalls, 0);
      },
    );

    testWidgets('a Flare-route feedback-save failure renders the shell '
        'breadcrumb', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 1240);
      final feedbackStore = _FailingFeedbackPreferencesStore(
        value: const FeedbackPreferences(
          soundEffectsEnabled: true,
          hapticsEnabled: true,
        ),
      );
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          feedbackPreferencesStore: feedbackStore,
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Sound Effects'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Could not save feedback settings.'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-fire-1')), findsOneWidget);
    });

    testWidgets('an in-flight reset holds flare packs off the write path', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(scrip: 1240, delayResets: true);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([6740, 0]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await _pumpUntil(tester, () => store.resetCompletions.isNotEmpty);
      await tester.pump();

      // While the reset runs both packs are inert with a readable reason —
      // no purchase may queue behind the wipe (spec §2: both show SAVING…).
      expect(find.text('SAVING…'), findsNWidgets(2));
      expect(
        tester.widget<OrionPrimaryButton>(fireButton(1)).onPressed,
        isNull,
      );
      await tester.tap(fireButton(1));
      await tester.tap(fireButton(10));
      await tester.pump();
      expect(store.saveCalls, 0);

      store.resetCompletions.single.complete();
      await tester.pumpAndSettle();

      // The wiped profile republishes: 'Campaign reset.' shows, the wallet
      // is 0 and the packs gate on funds instead of writing.
      expect(find.text('Campaign reset.'), findsOneWidget);
      expect(find.bySemanticsLabel('0 Scrip'), findsWidgets);
      expect(find.text('NEEDS 100 SCRIP'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(store.scrip, 0);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
    });

    testWidgets('an unreadable profile gates the Flare screen: the '
        'CAMPAIGN PROGRESS UNAVAILABLE panel replaces the packs, nothing '
        'queues a write, and the retry restores them untouched', (
      tester,
    ) async {
      // The acceptance contract is "true exactly when the write was
      // queued": with no store, _persistSave declines before enqueueing,
      // so the verdict must be false. The page gates that state outright —
      // the unavailable profile replaces the packs — so the observable
      // page-level consequence is pinned here: nothing can be attempted,
      // no saving state is claimed anywhere, and no write is queued. The
      // verdict's consumer side (a false onFire claims nothing) is pinned
      // by the flare_view_test rejection test.
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        loadError: StateError('no store'),
        failLoadCount: 1,
      );
      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();
      expect(find.text('Could not load campaign progress.'), findsOneWidget);

      await tester.tap(findOrionTooltip('Flare'));
      await tester.pumpAndSettle();
      expect(find.text('CAMPAIGN PROGRESS UNAVAILABLE'), findsOneWidget);
      expect(fireButton(1), findsNothing);
      expect(fireButton(10), findsNothing);
      expect(find.text('SAVING…'), findsNothing);
      expect(store.saveCalls, 0);

      // RETRY is the only way back: the recovered store restores the packs
      // with the wallet untouched — no purchase drained through the
      // failure path.
      await tester.tap(find.byKey(const ValueKey('campaign-load-retry')));
      await tester.pumpAndSettle();
      expect(fireButton(1), findsOneWidget);
      expect(store.loadCalls, 2);
      expect(store.saveCalls, 0);
      expect(store.scrip, 1240);
    });

    testWidgets('a newly recruited character is selectable in the briefing '
        'picker but never squad-edited', (tester) async {
      final store = _TestCampaignProgressStore(scrip: 1240);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([6740, 0]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);
      await tester.tap(fireButton(1));
      await tester.pumpAndSettle();
      expect(store.ownedLevels[Character.sayo], 1);
      expect(store.squad, CampaignSave.starterSquad);

      // The briefing's squad picker now offers sayo among owned members.
      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pumpAndSettle();
      await openStageBriefingFromMap(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('briefing-squad-edit')),
      );
      await tester.tap(find.byKey(const ValueKey('briefing-squad-edit')));
      await tester.pumpAndSettle();
      final sayoPick = find.byKey(const ValueKey('briefing-squad-pick-sayo'));
      await tester.ensureVisible(sayoPick);
      expect(sayoPick, findsOneWidget);
      // And the committed squad is still the two starters — the draft
      // stayed untouched by the recruitment.
      expect(
        find.byKey(const ValueKey('briefing-squad-token-haruto')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('briefing-squad-token-sayo')),
        findsNothing,
      );
    });

    testWidgets('a successful reset clears an open flare result', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(scrip: 1240);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([6740, 0]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);
      await tester.tap(fireButton(1));
      await tester.pumpAndSettle();
      expect(find.text('1 FLARE FIRED'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      // The wiped profile cannot back a stale reveal: the result is
      // dismissed to the fire screen, the balance reads the reset wallet
      // and the recruit is gone from the save.
      expect(find.text('Campaign reset.'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-fire-1')), findsOneWidget);
      expect(find.text('1 FLARE FIRED'), findsNothing);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsNothing);
      expect(
        find.text('Duplicates refund 10–2,000 Scrip by rank'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('0 Scrip'), findsWidgets);
      expect(find.text('NEEDS 100 SCRIP'), findsOneWidget);
      expect(store.scrip, 0);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
    });

    testWidgets('a failed reset preserves an open flare result', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        resetResults: [StateError('reset failed')],
      );
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([6740, 0]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);
      await tester.tap(fireButton(1));
      await tester.pumpAndSettle();
      expect(find.text('1 FLARE FIRED'), findsOneWidget);

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      // The committed batch still matches the committed profile — nothing
      // about the reveal is dismissed by the rejected wipe.
      expect(find.text('Could not reset campaign progress.'), findsOneWidget);
      expect(find.text('1 FLARE FIRED'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
      expect(find.bySemanticsLabel('1,140 Scrip'), findsOneWidget);
      expect(store.scrip, 1140);
      expect(store.ownedLevels[Character.sayo], 1);
    });

    testWidgets('the first-ten guarantee line shows only while eligible', (
      tester,
    ) async {
      final badge = find.byKey(const ValueKey('flare-guarantee-line'));

      // Visible with no pack affordable: the promise is profile state, not
      // an enabled action.
      final starter = _TestCampaignProgressStore(scrip: 30);
      await tester.pumpWidget(testGamePage(progressStore: starter));
      await tester.pumpAndSettle();
      await openFlare(tester);
      expect(badge, findsOneWidget);
      expect(
        find.text('1 new recruit guaranteed with Fire 10'),
        findsOneWidget,
      );
      expect(
        tester.widget<OrionPrimaryButton>(fireButton(10)).onPressed,
        isNull,
      );
      expect(find.text('NEEDS 1,000 SCRIP'), findsOneWidget);

      // A full roster has nobody left to promise.
      final fullRoster = _TestCampaignProgressStore(
        ownedLevels: {for (final character in Character.values) character: 1},
        scrip: 1240,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(testGamePage(progressStore: fullRoster));
      await tester.pumpAndSettle();
      await openFlare(tester);
      expect(badge, findsNothing);
    });

    testWidgets('a single pull leaves the first-ten guarantee intact', (
      tester,
    ) async {
      final badge = find.byKey(const ValueKey('flare-guarantee-line'));
      final store = _TestCampaignProgressStore(scrip: 1240, delaySaves: true);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([6740, 0]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);
      expect(badge, findsOneWidget);

      await tester.tap(fireButton(1));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await tester.pump();
      // Still advertised while the single-pull write drains.
      expect(badge, findsOneWidget);

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(store.firstTenFlareUsed, isFalse);
      expect(find.text('1 FLARE FIRED'), findsOneWidget);
      // The result screen is not a purchase surface.
      expect(badge, findsNothing);

      await tester.tap(find.byKey(const ValueKey('flare-again')));
      await tester.pumpAndSettle();
      expect(badge, findsOneWidget);
    });

    testWidgets('the first committed ten forces a new recruit when every '
        'draw would duplicate', (tester) async {
      final badge = find.byKey(const ValueKey('flare-guarantee-line'));
      final store = _TestCampaignProgressStore(scrip: 1240);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom(_guaranteedTenRolls),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);
      expect(badge, findsOneWidget);

      await tester.tap(fireButton(10));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(store.firstTenFlareUsed, isTrue);
      expect(store.ownedLevels[Character.sayo], 1);
      // 1,240 − 1,000 + nine 10-Scrip refunds; the replaced draw pays none.
      expect(store.scrip, 330);
      expect(find.text('10 FLARES FIRED'), findsOneWidget);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
      expect(find.text('9 SPARE DOG TAGS TRADED'), findsOneWidget);
      expect(badge, findsNothing);

      await tester.tap(find.byKey(const ValueKey('flare-again')));
      await tester.pumpAndSettle();
      expect(
        find.text('Duplicates refund 10–2,000 Scrip by rank'),
        findsOneWidget,
      );
      expect(badge, findsNothing);
    });

    testWidgets('once used, a later ten-pull stays all duplicates', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        firstTenFlareUsed: true,
      );
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // Exactly ten draws: a guarantee would consume two more values and
          // throw on the exhausted script.
          flareRandom: _ScriptedRandom(_guaranteedTenRolls.sublist(0, 20)),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);
      expect(find.byKey(const ValueKey('flare-guarantee-line')), findsNothing);

      await tester.tap(fireButton(10));
      await tester.pumpAndSettle();

      expect(store.firstTenFlareUsed, isTrue);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
      // Ten duplicate refunds this time: 1,240 − 1,000 + 100.
      expect(store.scrip, 340);
      expect(findOrionTitle('No new recruits'), findsOneWidget);
      expect(find.text('10 SPARE DOG TAGS TRADED'), findsOneWidget);
    });

    testWidgets('a full roster takes ten duplicates and still consumes the '
        'guarantee', (tester) async {
      final store = _TestCampaignProgressStore(
        ownedLevels: {for (final character in Character.values) character: 1},
        scrip: 1240,
      );
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          // No replacement is possible or attempted: only the ten draws are
          // scripted, so a stray guaranteed pick would exhaust the script.
          flareRandom: _ScriptedRandom(_guaranteedTenRolls.sublist(0, 20)),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(10));
      await tester.pumpAndSettle();

      // Explicit full-roster exception: ordinary duplicates are valid, and
      // the first committed ten is spent either way.
      expect(store.firstTenFlareUsed, isTrue);
      expect(store.scrip, 340);
      expect(findOrionTitle('No new recruits'), findsOneWidget);
      expect(store.ownedLevels.values.every((level) => level == 1), isTrue);
    });

    testWidgets('a failed ten-save consumes nothing; the retry commits once '
        'and hides the badge', (tester) async {
      final badge = find.byKey(const ValueKey('flare-guarantee-line'));
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        delaySaves: true,
        failOnSaveIndices: {0},
      );
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([
            ..._guaranteedTenRolls,
            ..._guaranteedTenRolls,
          ]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      await tester.tap(fireButton(10));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();

      // The rejected write leaves wallet, roster, flag and badge untouched,
      // and reveals nothing.
      expect(find.text('Could not save campaign progress.'), findsOneWidget);
      expect(find.text('10 FLARES FIRED'), findsNothing);
      expect(store.scrip, 1240);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
      expect(store.firstTenFlareUsed, isFalse);
      expect(badge, findsOneWidget);

      store.failOnSaveIndices.clear();
      await tester.tap(fireButton(10));
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pumpAndSettle();

      expect(store.saveCalls, 2);
      expect(store.scrip, 330);
      expect(store.firstTenFlareUsed, isTrue);
      expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
      expect(badge, findsNothing);
    });

    testWidgets('ten-pull presses stay single-flight under rapid taps', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(scrip: 2240, delaySaves: true);
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom([
            ..._guaranteedTenRolls,
            ..._guaranteedTenRolls.sublist(0, 20),
          ]),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);

      final fire = fireButton(10);
      await tester.tap(fire);
      await tester.tap(fire);
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      expect(store.saveCalls, 1);
      expect(store.saveCompletions, hasLength(1));

      await tester.tap(fire);
      await tester.pump();
      expect(store.saveCalls, 1);

      store.saveCompletions[0].complete();
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(store.scrip, 1330);
      expect(store.firstTenFlareUsed, isTrue);
      expect(find.text('Could not save campaign progress.'), findsNothing);
      expect(find.byKey(const ValueKey('flare-guarantee-line')), findsNothing);
    });

    testWidgets('a committed ten survives reload; a failed reset keeps it '
        'and a successful reset clears it', (tester) async {
      final badge = find.byKey(const ValueKey('flare-guarantee-line'));
      final store = _TestCampaignProgressStore(
        scrip: 1240,
        resetResults: [StateError('reset failed')],
      );
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          flareRandom: _ScriptedRandom(_guaranteedTenRolls),
        ),
      );
      await tester.pumpAndSettle();
      await openFlare(tester);
      await tester.tap(fireButton(10));
      await tester.pumpAndSettle();
      expect(store.firstTenFlareUsed, isTrue);

      // Relaunch against the same store: the flag comes back committed.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();
      await openFlare(tester);
      expect(badge, findsNothing);

      // A rejected wipe keeps the used guarantee and its hidden badge.
      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();
      expect(find.text('Could not reset campaign progress.'), findsOneWidget);
      expect(store.firstTenFlareUsed, isTrue);
      expect(badge, findsNothing);

      // A successful retry wipes the profile back to starters: the promise
      // returns with the fresh roster.
      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();
      expect(find.text('Campaign reset.'), findsOneWidget);
      expect(store.firstTenFlareUsed, isFalse);
      expect(badge, findsOneWidget);
    });
  });

  testWidgets(
    'selected tower panel shows targeting chips reflecting the current mode',
    (tester) async {
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(onGameCreated: (created) => game = created),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);

      final snapshot = game!.stateNotifier.value;
      const selectedTower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
        targetingMode: TowerTargetingMode.strongest,
      );
      game!.stateNotifier.value = GameSnapshot(
        phase: GamePhase.build,
        gold: snapshot.gold,
        baseHealth: snapshot.baseHealth,
        startingBaseHealth: snapshot.startingBaseHealth,
        waveNumber: snapshot.waveNumber,
        missionWaveTotal: snapshot.missionWaveTotal,
        wavesCleared: snapshot.wavesCleared,
        stageId: snapshot.stageId,
        unlockedTowerTypes: snapshot.unlockedTowerTypes,
        squad: snapshot.squad,
        squadLevels: snapshot.squadLevels,
        stageModifiers: const [],
        nextWavePreview: snapshot.nextWavePreview,
        selectedCell: snapshot.selectedCell,
        selectedTower: selectedTower,
        feedback: snapshot.feedback,
        isPaused: snapshot.isPaused,
        speedMultiplier: snapshot.speedMultiplier,
        autoStartEnabled: snapshot.autoStartEnabled,
        autoStartCountdownRemaining: snapshot.autoStartCountdownRemaining,
      );
      await tester.pump();
      await tester.tap(findOrionTooltip('Inspect member'));
      await tester.pump();

      for (final mode in TowerTargetingMode.values) {
        expect(find.text(mode.label(englishL10n)), findsOneWidget);
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tower-target-strongest')),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('targeting chips are disabled during wave phase', (tester) async {
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);

    final snapshot = game!.stateNotifier.value;
    const selectedTower = PlacedTower(
      id: 1,
      character: Character.haruto,
      position: GridPosition(0, 0),
    );
    game!.stateNotifier.value = GameSnapshot(
      phase: GamePhase.wave,
      gold: snapshot.gold,
      baseHealth: snapshot.baseHealth,
      startingBaseHealth: snapshot.startingBaseHealth,
      waveNumber: snapshot.waveNumber,
      missionWaveTotal: snapshot.missionWaveTotal,
      wavesCleared: snapshot.wavesCleared,
      stageId: snapshot.stageId,
      unlockedTowerTypes: snapshot.unlockedTowerTypes,
      squad: snapshot.squad,
      squadLevels: snapshot.squadLevels,
      stageModifiers: const [],
      nextWavePreview: snapshot.nextWavePreview,
      selectedCell: snapshot.selectedCell,
      selectedTower: selectedTower,
      feedback: snapshot.feedback,
      isPaused: snapshot.isPaused,
      speedMultiplier: snapshot.speedMultiplier,
      autoStartEnabled: snapshot.autoStartEnabled,
      autoStartCountdownRemaining: snapshot.autoStartCountdownRemaining,
    );
    await tester.pump();
    await tester.tap(findOrionTooltip('Inspect member'));
    await tester.pump();

    final firstCell = tester.widget<InkWell>(
      find.descendant(
        of: find.byKey(const ValueKey('tower-target-first')),
        matching: find.byType(InkWell),
      ),
    );
    expect(firstCell.onTap, isNull);
  });

  testWidgets('tapping a targeting chip invokes game.setTargetingMode', (
    tester,
  ) async {
    OrionDefenseGame? game;

    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);

    final snapshot = game!.stateNotifier.value;
    const selectedTower = PlacedTower(
      id: 1,
      character: Character.haruto,
      position: GridPosition(0, 0),
      targetingMode: TowerTargetingMode.first,
    );
    game!.stateNotifier.value = GameSnapshot(
      phase: GamePhase.build,
      gold: snapshot.gold,
      baseHealth: snapshot.baseHealth,
      startingBaseHealth: snapshot.startingBaseHealth,
      waveNumber: snapshot.waveNumber,
      missionWaveTotal: snapshot.missionWaveTotal,
      wavesCleared: snapshot.wavesCleared,
      stageId: snapshot.stageId,
      unlockedTowerTypes: snapshot.unlockedTowerTypes,
      squad: snapshot.squad,
      squadLevels: snapshot.squadLevels,
      stageModifiers: const [],
      nextWavePreview: snapshot.nextWavePreview,
      selectedCell: snapshot.selectedCell,
      selectedTower: selectedTower,
      feedback: snapshot.feedback,
      isPaused: snapshot.isPaused,
      speedMultiplier: snapshot.speedMultiplier,
      autoStartEnabled: snapshot.autoStartEnabled,
      autoStartCountdownRemaining: snapshot.autoStartCountdownRemaining,
    );
    await tester.pump();
    await tester.tap(findOrionTooltip('Inspect member'));
    await tester.pump();

    // The game session has no real selected member, so retargeting reports
    // the "select a member first" feedback — proving the chip callback ran.
    // The command-deck status HUD intentionally no longer renders legacy
    // feedback copy, so assert the snapshot seam instead of a removed text
    // label.
    await tester.tap(find.text('Weakest'));
    await tester.pump();

    expect(game!.snapshot.feedback, 'Select a member first.');
  });

  testWidgets('selected tower panel stacks summary and actions when narrow', (
    tester,
  ) async {
    OrionDefenseGame? game;

    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      testGamePage(onGameCreated: (created) => game = created),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);

    final snapshot = game!.stateNotifier.value;
    const selectedTower = PlacedTower(
      id: 1,
      character: Character.haruto,
      position: GridPosition(0, 0),
    );
    game!.stateNotifier.value = GameSnapshot(
      phase: GamePhase.build,
      gold: snapshot.gold,
      baseHealth: snapshot.baseHealth,
      startingBaseHealth: snapshot.startingBaseHealth,
      waveNumber: snapshot.waveNumber,
      missionWaveTotal: snapshot.missionWaveTotal,
      wavesCleared: snapshot.wavesCleared,
      stageId: snapshot.stageId,
      unlockedTowerTypes: snapshot.unlockedTowerTypes,
      squad: snapshot.squad,
      squadLevels: snapshot.squadLevels,
      stageModifiers: const [],
      nextWavePreview: snapshot.nextWavePreview,
      selectedCell: snapshot.selectedCell,
      selectedTower: selectedTower,
      feedback: snapshot.feedback,
      isPaused: snapshot.isPaused,
      speedMultiplier: snapshot.speedMultiplier,
      autoStartEnabled: snapshot.autoStartEnabled,
      autoStartCountdownRemaining: snapshot.autoStartCountdownRemaining,
    );
    await tester.pump();
    await tester.tap(findOrionTooltip('Inspect member'));
    await tester.pump();

    // The narrow-width branch renders the targeting picker; the "Targeting"
    // label confirms the panel built via the stacked Column layout.
    expect(find.text('Targeting'), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
  });

  testWidgets(
    'starting a stage after clearing salvage rift applies bonus gold',
    (tester) async {
      final store = InMemoryCampaignProgressStore(
        knownStages: OrionCampaign.stages,
      );
      await store.save(
        CampaignSave(
          progress: CampaignProgress(
            bestResultsByStageId: {
              'outpost-alpha': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
              'nebula-relay': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
              'salvage-rift': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
            },
          ),
          ownedLevels: CampaignSave.starterOwnedLevels,
          squad: CampaignSave.starterSquad,
          scrip: 0,
        ),
      );

      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      // Tap the salvage-rift stage node (it should be unlocked).
      await startStageFromBriefing(
        tester,
        stageId: 'salvage-rift',
        actionLabel: 'Replay Mission',
      );

      expect(game, isNotNull);
      expect(
        game!.snapshot.gold,
        GameBalance.startingGold + GameBalance.salvageRiftGoldBonus,
      );
    },
  );

  testWidgets('world map shows reward teaser on uncleared side stage', (
    tester,
  ) async {
    final store = InMemoryCampaignProgressStore(
      knownStages: OrionCampaign.stages,
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    expectSemanticsLabel(
      tester,
      RegExp(r'Sunken Depot.*Reward: \+30 Gold'),
      findsOneWidget,
    );
    expectSemanticsLabel(
      tester,
      RegExp(r'White Bastion.*Reward: \+5 HP'),
      findsOneWidget,
    );
  });

  testWidgets('world map shows earned reward label on cleared side stage', (
    tester,
  ) async {
    final store = InMemoryCampaignProgressStore(
      knownStages: OrionCampaign.stages,
    );
    await store.save(
      CampaignSave(
        progress: CampaignProgress(
          bestResultsByStageId: {
            'outpost-alpha': const StageResult(
              medal: StageMedal.clear,
              bestBaseHealth: 1,
            ),
            'nebula-relay': const StageResult(
              medal: StageMedal.clear,
              bestBaseHealth: 1,
            ),
            'salvage-rift': const StageResult(
              medal: StageMedal.clear,
              bestBaseHealth: 1,
            ),
          },
        ),
        ownedLevels: CampaignSave.starterOwnedLevels,
        squad: CampaignSave.starterSquad,
        scrip: 0,
      ),
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    expectSemanticsLabel(
      tester,
      RegExp(r'Sunken Depot.*\+30 Gold'),
      findsOneWidget,
    );
  });

  testWidgets(
    'world map shows challenge badge when both side stages are cleared',
    (tester) async {
      final store = InMemoryCampaignProgressStore(
        knownStages: OrionCampaign.stages,
      );
      await store.save(
        CampaignSave(
          progress: CampaignProgress(
            bestResultsByStageId: {
              'outpost-alpha': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
              'nebula-relay': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
              'asteroid-foundry': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
              'aurora-gate': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
              'salvage-rift': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
              'void-bastion': const StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 1,
              ),
            },
          ),
          ownedLevels: CampaignSave.starterOwnedLevels,
          squad: CampaignSave.starterSquad,
          scrip: 0,
        ),
      );

      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();

      expectSemanticsLabel(
        tester,
        'Challenge Badge Earned - All side stages cleared',
        findsOneWidget,
      );
    },
  );

  // HPA-528 Task 4: the Ember Road node exposes the first blueprint
  // recovery through its compact glyph semantics. The label reflects
  // committed progress only — a fresh campaign reports Locked and a cleared
  // Alpha reports Recovered. Exactly one such signal exists across the map.
  testWidgets(
    'fresh world map shows Alpha blueprint locked and no recovered row',
    (tester) async {
      final store = InMemoryCampaignProgressStore(
        knownStages: OrionCampaign.stages,
      );

      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();

      expectSemanticsLabel(
        tester,
        RegExp(r'Ember Road.*Blueprint • Locked'),
        findsOneWidget,
      );
      expectSemanticsLabel(
        tester,
        RegExp(r'Blueprint • Recovered'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'cleared Alpha world map shows blueprint recovered, other stages stay locked',
    (tester) async {
      final store = await storeWithResults({
        OrionCampaign.stageOneId: const StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 1,
        ),
      });

      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();

      expectSemanticsLabel(
        tester,
        RegExp(r'Ember Road.*Blueprint • Recovered'),
        findsOneWidget,
      );
      expectSemanticsLabel(
        tester,
        RegExp(r'Ember Road.*Blueprint • Locked'),
        findsNothing,
      );
      // Every other blueprint stage node keeps its Locked signal.
      expectSemanticsLabel(
        tester,
        RegExp(r'Blueprint • Locked'),
        findsNWidgets(6),
      );
      expectSemanticsLabel(
        tester,
        RegExp(r'Frozen Rail Yard.*Blueprint • Locked'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Alpha briefing shows blueprint recovered line when committed', (
    tester,
  ) async {
    final store = await storeWithResults({
      OrionCampaign.stageOneId: const StageResult(
        medal: StageMedal.clear,
        bestBaseHealth: 1,
      ),
    });

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await openStageBriefingFromMap(tester);

    final module = runModuleDefinition(OrionCampaign.stageOne.blueprint!);
    expect(
      find.text(
        'Blueprint recovered: ${module.title(englishL10n)} • ${module.effectText(englishL10n)}',
      ),
      findsOneWidget,
    );
  });

  testWidgets('fresh Alpha briefing teases the locked blueprint module', (
    tester,
  ) async {
    final store = InMemoryCampaignProgressStore(
      knownStages: OrionCampaign.stages,
    );

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    await openStageBriefingFromMap(tester);

    final module = runModuleDefinition(OrionCampaign.stageOne.blueprint!);
    expect(
      find.text(
        'Blueprint locked: ${module.title(englishL10n)} • ${module.effectText(englishL10n)}',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Blueprint recovered'), findsNothing);
  });

  testWidgets('Alpha blueprint glyph fits at 360x640', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final store = await storeWithResults({
      OrionCampaign.stageOneId: const StageResult(
        medal: StageMedal.clear,
        bestBaseHealth: 1,
      ),
    });

    await tester.pumpWidget(testGamePage(progressStore: store));
    await tester.pumpAndSettle();

    expectSemanticsLabel(
      tester,
      RegExp(r'Ember Road.*Blueprint • Recovered'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  // Reset proof (HPA-528 Task 4 Step 6): after a campaign reset the derived
  // blueprint unlock must disappear from BOTH surfaces — the Alpha map node
  // reverts to "Blueprint • Locked", and a fresh game launched on Alpha no
  // longer carries the Watch Training run module.
  testWidgets(
    'reset wipes first blueprint from map and run module eligibility',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({
          'outpost-alpha',
          'nebula-relay',
          'asteroid-foundry',
          'aurora-gate',
        }),
      );
      OrionDefenseGame? game;

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      expectSemanticsLabel(
        tester,
        RegExp(r'Ember Road.*Blueprint • Recovered'),
        findsOneWidget,
      );

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      expectSemanticsLabel(
        tester,
        RegExp(r'Ember Road.*Blueprint • Locked'),
        findsOneWidget,
      );
      // The reset re-derives Locked for all seven blueprint stages.
      expectSemanticsLabel(
        tester,
        RegExp(r'Blueprint • Locked'),
        findsNWidgets(7),
      );
      expectSemanticsLabel(
        tester,
        RegExp(r'Blueprint • Recovered'),
        findsNothing,
      );

      await startStageFromBriefing(tester);
      expect(
        game!.availableRunModules,
        isNot(contains(RunModuleId.relayCalibration)),
      );
    },
  );

  testWidgets(
    'feedback settings reflect loaded preferences and persist toggles',
    (tester) async {
      final feedbackStore = InMemoryFeedbackPreferencesStore(
        value: const FeedbackPreferences(
          soundEffectsEnabled: false,
          hapticsEnabled: true,
        ),
      );

      await tester.pumpWidget(
        testGamePage(feedbackPreferencesStore: feedbackStore),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();

      SwitchListTile soundSwitch() => tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Sound Effects'),
      );
      SwitchListTile hapticsSwitch() => tester.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Haptics'),
      );
      expect(soundSwitch().value, isFalse);
      expect(hapticsSwitch().value, isTrue);

      // Toggle only Haptics off, then Done persists the draft.
      await tester.tap(find.widgetWithText(SwitchListTile, 'Haptics'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(
        feedbackStore.value,
        const FeedbackPreferences(
          soundEffectsEnabled: false,
          hapticsEnabled: false,
        ),
      );

      // Reopening Settings shows the effective saved state.
      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(soundSwitch().value, isFalse);
      expect(hapticsSwitch().value, isFalse);
    },
  );

  testWidgets('picking a language re-renders the open sheet and the dialog', (
    tester,
  ) async {
    double chipBorder(String label) {
      final material = tester.widget<Material>(
        find
            .ancestor(of: find.text(label), matching: find.byType(Material))
            .first,
      );
      return (material.shape! as RoundedRectangleBorder).side.width;
    }

    final changes = <AppLanguage>[];
    await tester.pumpWidget(languageHostPage(changes));
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Sound Effects'), findsOneWidget);
    expect(chipBorder('English'), 2);

    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();

    // The sheet stayed open and now speaks Japanese.
    expect(changes, [AppLanguage.ja]);
    expect(find.byType(FeedbackSettingsSheet), findsOneWidget);
    expect(find.text('Sound Effects'), findsNothing);
    expect(find.text('効果音'), findsOneWidget);
    expect(chipBorder('日本語'), 2);
    expect(chipBorder('English'), 1);

    // Done closes it; reopening shows the page's current language selected.
    await tester.tap(find.text('完了'));
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackSettingsSheet), findsNothing);
    // The title's own Settings button speaks Japanese too.
    await tester.tap(findOrionTooltip('設定'));
    await tester.pumpAndSettle();
    expect(chipBorder('日本語'), 2);

    // The confirmation dialog shares the sheet's localized warning.
    await tester.tap(find.text('キャンペーンをリセット'));
    await tester.pumpAndSettle();
    final warning = AppLocalizations.of(
      tester.element(find.byType(OrionGamePage)),
    ).resetCampaignWarning;
    expect(warning, startsWith('リセットすると'));
    expect(find.text(warning), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a notice already on screen follows a language switch', (
    tester,
  ) async {
    final changes = <AppLanguage>[];
    await tester.pumpWidget(languageHostPage(changes));
    await tester.pumpAndSettle();

    // Reset Campaign leaves its confirmation on the patrol map.
    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Campaign reset.'), findsOneWidget);

    // Switching the language keeps the notice but says it in the new one.
    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完了'));
    await tester.pumpAndSettle();
    expect(changes, [AppLanguage.ja]);
    expect(find.text('Campaign reset.'), findsNothing);
    expect(find.text('キャンペーンをリセットしました。'), findsOneWidget);

    await tester.tap(findOrionTooltip('設定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('繁體中文'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('キャンペーンをリセットしました。'), findsNothing);
    expect(find.text('戰役已重置。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the open sheet switches through Japanese and Chinese and back', (
    tester,
  ) async {
    // A phone-sized screen: on the 800x600 default the sheet fills the window
    // and the barrier drops out of the semantics tree.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    // What a screen reader gets for the dimmed area behind the open sheet.
    // showModalBottomSheet fixes the barrier's label and tap hint when the
    // route is pushed, so both must be re-resolved when the language changes
    // under the open sheet. Desktop hosts leave the barrier out of the
    // semantics tree, so this runs as on a phone.
    void expectScrim(String label) {
      expect(find.byType(FeedbackSettingsSheet), findsOneWidget);
      final barrier = tester.widget<ModalBarrier>(
        find.byType(ModalBarrier).last,
      );
      final material = MaterialLocalizations.of(
        tester.element(find.byType(FeedbackSettingsSheet)),
      );
      final hint = material.scrimOnTapHint(material.bottomSheetLabel);
      expect(barrier.dismissible, isTrue);
      expect(barrier.semanticsLabel, label);
      expect(barrier.semanticsOnTapHint, hint);
      // The semantics tree agrees, and no node still speaks another language.
      expect(find.semantics.byLabel(label), findsOneWidget);
      for (final other in ['Scrim', 'スクリム', '紗罩']) {
        if (other != label) {
          expect(find.semantics.byLabel(other), findsNothing);
        }
      }
    }

    final changes = <AppLanguage>[];
    await tester.pumpWidget(languageHostPage(changes));
    await tester.pumpAndSettle();
    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    expectScrim('Scrim');

    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();
    expect(find.text('効果音'), findsOneWidget);
    expectScrim('スクリム');

    await tester.tap(find.text('繁體中文'));
    await tester.pumpAndSettle();
    expect(find.text('音效'), findsOneWidget);
    expect(find.text('重置戰役'), findsOneWidget);
    expectScrim('紗罩');

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Sound Effects'), findsOneWidget);
    expectScrim('Scrim');
    expect(changes, [AppLanguage.ja, AppLanguage.zhHant, AppLanguage.en]);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('failed feedback save keeps values and shows breadcrumb', (
    tester,
  ) async {
    final feedbackStore = _FailingFeedbackPreferencesStore(
      value: const FeedbackPreferences(
        soundEffectsEnabled: true,
        hapticsEnabled: true,
      ),
    );

    await tester.pumpWidget(
      testGamePage(feedbackPreferencesStore: feedbackStore),
    );
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Sound Effects'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Effective values stay unchanged; the failure surfaces as a breadcrumb.
    expect(find.text('Could not save feedback settings.'), findsOneWidget);
    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    final soundSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Sound Effects'),
    );
    expect(soundSwitch.value, isTrue);
  });

  testWidgets('settings stay disabled while feedback save is in flight', (
    tester,
  ) async {
    // A slow store: save() blocks on a completer the test controls, so the
    // save stays pending until the test releases it.
    final feedbackStore = _DelayedFeedbackPreferencesStore(
      value: const FeedbackPreferences(
        soundEffectsEnabled: true,
        hapticsEnabled: true,
      ),
    );

    await tester.pumpWidget(
      testGamePage(feedbackPreferencesStore: feedbackStore),
    );
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Sound Effects'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // The save is still pending: the Settings button is disabled and the
    // prior effective value is untouched.
    InkWell settingsGear() => tester.widget<InkWell>(
      find.descendant(
        of: findOrionTooltip('Settings'),
        matching: find.byType(InkWell),
      ),
    );
    expect(settingsGear().onTap, isNull);
    expect(
      feedbackStore.value,
      const FeedbackPreferences(
        soundEffectsEnabled: true,
        hapticsEnabled: true,
      ),
    );

    // Release the save; the button re-enables and the new value is
    // effective in the reopened sheet.
    feedbackStore.saveCompletions.single.complete();
    await tester.pumpAndSettle();
    expect(settingsGear().onTap, isNotNull);

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    final soundSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Sound Effects'),
    );
    expect(soundSwitch.value, isFalse);
    expect(
      feedbackStore.value,
      const FeedbackPreferences(
        soundEffectsEnabled: false,
        hapticsEnabled: true,
      ),
    );
  });

  testWidgets('campaign reset leaves feedback preferences untouched', (
    tester,
  ) async {
    final store = _TestCampaignProgressStore(
      progress: _progressWithResults({
        'outpost-alpha',
        'nebula-relay',
        'asteroid-foundry',
        'aurora-gate',
      }),
    );
    final feedbackStore = InMemoryFeedbackPreferencesStore(
      value: const FeedbackPreferences(
        soundEffectsEnabled: false,
        hapticsEnabled: false,
      ),
    );

    await tester.pumpWidget(
      testGamePage(
        progressStore: store,
        feedbackPreferencesStore: feedbackStore,
      ),
    );
    await tester.pumpAndSettle();
    expectSemanticsLabel(
      tester,
      RegExp(r'Ember Road.*Blueprint • Recovered'),
      findsOneWidget,
    );

    await openResetCampaignDialog(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    // Campaign reset while the non-default feedback preferences survive.
    expectSemanticsLabel(
      tester,
      RegExp(r'Ember Road.*Blueprint • Locked'),
      findsOneWidget,
    );
    expectSemanticsLabel(
      tester,
      RegExp(r'Blueprint • Recovered'),
      findsNothing,
    );
    expect(
      feedbackStore.value,
      const FeedbackPreferences(
        soundEffectsEnabled: false,
        hapticsEnabled: false,
      ),
    );
  });

  testWidgets(
    'a changed settings draft finishes saving before the reset dialog '
    'opens',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
      );
      final feedbackStore = _DelayedFeedbackPreferencesStore(
        value: const FeedbackPreferences(hapticsEnabled: false),
      );

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          feedbackPreferencesStore: feedbackStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Haptics'));
      await tester.pump();
      await tester.tap(find.text('Reset Campaign'));
      await tester.pumpAndSettle();

      expect(feedbackStore.saveCompletions, hasLength(1));
      expect(find.byKey(const ValueKey('reset-campaign-dialog')), findsNothing);
      expect(store.resetCalls, 0);

      feedbackStore.saveCompletions.single.complete();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reset-campaign-dialog')),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      expect(store.resetCalls, 1);
      expect(
        feedbackStore.value,
        const FeedbackPreferences(hapticsEnabled: true),
      );
      expect(find.text('Campaign reset.'), findsOneWidget);
    },
  );

  testWidgets(
    'a failed settings save shows the error and never opens the reset '
    'dialog',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
      );
      final feedbackStore = _FailingFeedbackPreferencesStore();

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          feedbackPreferencesStore: feedbackStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Haptics'));
      await tester.pump();
      await tester.tap(find.text('Reset Campaign'));
      await tester.pumpAndSettle();

      expect(find.text('Could not save feedback settings.'), findsOneWidget);
      expect(find.byKey(const ValueKey('reset-campaign-dialog')), findsNothing);
      expect(store.resetCalls, 0);
    },
  );

  testWidgets(
    'cancelling the reset dialog keeps the already-saved preferences',
    (tester) async {
      final store = _TestCampaignProgressStore(
        progress: _progressWithResults({'outpost-alpha'}),
      );
      final feedbackStore = InMemoryFeedbackPreferencesStore(
        value: const FeedbackPreferences(hapticsEnabled: false),
      );

      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          feedbackPreferencesStore: feedbackStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Haptics'));
      await tester.pump();
      await tester.tap(find.text('Reset Campaign'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('reset-campaign-dialog')),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(store.resetCalls, 0);
      expect(
        feedbackStore.value,
        const FeedbackPreferences(hapticsEnabled: true),
      );
      expect(find.text('Campaign reset.'), findsNothing);
    },
  );

  testWidgets('feedback preferences load failure falls back to defaults', (
    tester,
  ) async {
    // A store whose load() throws must not block the page: defaults become
    // effective and settings still opens (with both toggles on), while the
    // store is wired so a later save can persist.
    final feedbackStore = _LoadFailingFeedbackPreferencesStore();

    await tester.pumpWidget(
      testGamePage(feedbackPreferencesStore: feedbackStore),
    );
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Sound Effects'),
          )
          .value,
      isTrue,
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Haptics'),
          )
          .value,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('successful feedback save clears a stale failure breadcrumb', (
    tester,
  ) async {
    final feedbackStore = _FlakyFeedbackPreferencesStore(
      value: const FeedbackPreferences(
        soundEffectsEnabled: true,
        hapticsEnabled: true,
      ),
    )..failSave = true;

    await tester.pumpWidget(
      testGamePage(feedbackPreferencesStore: feedbackStore),
    );
    await tester.pumpAndSettle();

    // First save fails -> the breadcrumb appears on the world map.
    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Sound Effects'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save feedback settings.'), findsOneWidget);

    // Second save succeeds -> the matching breadcrumb is cleared.
    feedbackStore.failSave = false;
    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Sound Effects'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save feedback settings.'), findsNothing);
  });

  testWidgets('default platform feedback reads the live preference toggles', (
    tester,
  ) async {
    // No gameFeedback is injected, so the page builds a PlatformGameFeedback
    // whose enabled-closures read _feedbackPreferences. The audioplayers
    // channels are stubbed by the shared test/flutter_test_config.dart;
    // stub haptics here so the detached emit futures complete (with errors
    // PlatformGameFeedback swallows) instead of hanging on a missing engine.
    final binding = TestWidgetsFlutterBinding.instance;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async => null,
    );

    final feedbackStore = InMemoryFeedbackPreferencesStore(
      value: const FeedbackPreferences(
        soundEffectsEnabled: true,
        hapticsEnabled: true,
      ),
    );
    OrionDefenseGame? capturedGame;
    await tester.pumpWidget(
      MaterialApp(
        home: OrionGamePage(
          startOnWorldMap: true,
          progressStore: InMemoryCampaignProgressStore(
            knownStages: OrionCampaign.stages,
          ),
          feedbackPreferencesStore: feedbackStore,
          onGameCreated: (game) => capturedGame = game,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await startStageFromBriefing(tester);

    // Driving a feedback event exercises the page's PlatformGameFeedback
    // closures (soundEffectsEnabled/hapticsEnabled) without letting audio
    // or haptic failures escape.
    capturedGame!.gameFeedback.towerConfirmed();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'delayed feedback preference load: cues stay silent until the store '
    'resolves even when stored preferences are off',
    (tester) async {
      // Regression for the lifecycle race between campaign loading
      // (_isLoading clearing) and the feedback preference store resolving
      // (_feedbackPreferencesLoaded flipping). _feedbackPreferences defaults
      // to both-enabled; without gating the predicates on the loaded flag,
      // a cue fired during that window would honor the default true values
      // and violate a user's saved soundEffectsEnabled:false /
      // hapticsEnabled:false choice.
      final binding = TestWidgetsFlutterBinding.instance;
      // The audioplayers channels are stubbed by the shared
      // test/flutter_test_config.dart; only haptics need a local mock here.
      final hapticCalls = <Object?>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            hapticCalls.add(call.arguments);
          }
          return null;
        },
      );

      final feedbackStore = _LoadDelayedFeedbackPreferencesStore(
        const FeedbackPreferences(
          soundEffectsEnabled: false,
          hapticsEnabled: false,
        ),
      );
      OrionDefenseGame? capturedGame;
      await tester.pumpWidget(
        MaterialApp(
          home: OrionGamePage(
            startOnWorldMap: true,
            progressStore: InMemoryCampaignProgressStore(
              knownStages: OrionCampaign.stages,
            ),
            feedbackPreferencesStore: feedbackStore,
            onGameCreated: (game) => capturedGame = game,
          ),
        ),
      );
      // Advance past campaign loading so _isLoading clears and the world map
      // becomes interactive — but the feedback store load is still pending
      // on the completer, so _feedbackPreferencesLoaded is still false.
      await tester.pumpAndSettle();

      await startStageFromBriefing(tester);
      final game = capturedGame;
      expect(game, isNotNull);

      // A cue fired during the pre-resolution window must be suppressed by
      // the loaded-flag gate, even though _feedbackPreferences still holds
      // the default both-enabled value.
      game!.gameFeedback.towerConfirmed();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(hapticCalls, isEmpty);

      // Now resolve the store with both channels off. Cues must still be
      // silent — the loaded flag is now true, but the persisted values are
      // false.
      feedbackStore.complete();
      await tester.pumpAndSettle();
      game.gameFeedback.towerConfirmed();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(hapticCalls, isEmpty);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion: briefing and settings sheets appear instantly on the '
    '360x640 view',
    (tester) async {
      // Geometry comes from the actual 360x640 test view, never from a
      // MediaQueryData.size wrapper above MaterialApp.
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final campaignStore = InMemoryCampaignProgressStore(
        knownStages: OrionCampaign.stages,
      );
      final feedbackStore = InMemoryFeedbackPreferencesStore();

      // Inject only the accessibility state through MediaQuery; the explicit
      // no-op feedback keeps the native audio/haptics layer untouched.
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: OrionGamePage(
              startOnWorldMap: true,
              progressStore: campaignStore,
              feedbackPreferencesStore: feedbackStore,
              gameFeedback: const NoOpGameFeedback(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.view.physicalSize, const Size(360, 640));

      // The briefing sheet is already fully visible under reduced motion —
      // no slide transition to wait out: one pump after the tap is enough.
      await openStageBriefingFromMap(tester, settle: false);
      // Widget presence alone would also pass mid-slide: the sheet must
      // already fill the view, and the title and launch action must be
      // hit-testable, not parked below the fold or still translated in.
      expect(
        tester.getRect(find.byKey(const ValueKey('stage-briefing'))),
        const Rect.fromLTRB(0, 0, 360, 640),
      );
      expect(findOrionTitle('Ember Road').hitTestable(), findsOneWidget);
      expect(findOrionTooltip('Start Mission').hitTestable(), findsOneWidget);

      // Dismiss without starting the mission.
      await tester.tap(findOrionTooltip('Dismiss'));
      await tester.pumpAndSettle();
      expect(findOrionTooltip('Start Mission'), findsNothing);

      // The Settings sheet is also visible immediately.
      await tester.tap(findOrionTooltip('Settings'));
      await tester.pump();
      expect(find.text('Follows system • On'), findsOneWidget);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion status shows Off when system animations are enabled',
    (tester) async {
      final campaignStore = InMemoryCampaignProgressStore(
        knownStages: OrionCampaign.stages,
      );
      final feedbackStore = InMemoryFeedbackPreferencesStore();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: MaterialApp(
            home: OrionGamePage(
              startOnWorldMap: true,
              progressStore: campaignStore,
              feedbackPreferencesStore: feedbackStore,
              gameFeedback: const NoOpGameFeedback(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Follows system • Off'), findsOneWidget);

      expect(tester.takeException(), isNull);
    },
  );

  // --- HPA-412 first-mission guidance: real-path, soft behavior, lifetime.

  testWidgets('first-mission guide walks the full fresh Alpha path to Got it', (
    tester,
  ) async {
    final guideStore = InMemoryFirstMissionGuideStore();
    final game = await pumpMountedMission(
      tester,
      firstMissionGuideStore: guideStore,
      moduleOfferPicker: _ScriptedModuleOfferPicker(_scriptedModuleOffers),
    );

    // Fresh Alpha build: the first callout points at the (2, 2) cell.
    expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tapping the guided cell flips the callout to the tower lesson.
    await tapBoardCell(tester, game, const GridPosition(2, 2));
    expect(find.text('Pick a squad member.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Picking the laser mounts the tower and moves on to the wave copy.
    await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
    await tester.pump();
    await tester.pump();
    expect(
      find.text(
        "Start the wave when you're ready. Your squad fires on their own.",
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // While Wave 1 is active no guide shows at all.
    await tester.tap(findOrionTooltip('Start Wave'));
    await tester.pump();
    await tester.pump();
    expect(game.snapshot.phase, GamePhase.wave);
    expect(find.byType(FirstMissionGuideCallout), findsNothing);

    // Wave 1 clears into the Wave-2 build: the upgrade lesson appears.
    await advanceUntil(
      tester,
      game,
      (snapshot) =>
          snapshot.phase == GamePhase.build && snapshot.waveNumber == 2,
    );
    expect(
      find.text('Tap a deployed member, then Upgrade between waves.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // Tapping the placed tower re-anchors the same copy on the radial
    // Upgrade control; upgrading past the lesson silences the guide.
    await tapBoardCell(tester, game, const GridPosition(2, 2));
    expect(
      find.text('Tap a deployed member, then Upgrade between waves.'),
      findsOneWidget,
    );
    await tester.tap(findOrionTooltip('Upgrade 70'));
    await tester.pump();
    await tester.pump();
    expect(game.snapshot.placedTowers.single.level, 2);
    expect(find.byType(FirstMissionGuideCallout), findsNothing);

    // Wave 2 ends in the first module draft: the salvage lesson.
    await tester.tap(findOrionTooltip('Start Wave'));
    await tester.pump();
    await advanceUntil(
      tester,
      game,
      (snapshot) => snapshot.pendingRunModuleOffer != null,
    );
    // The anchored callout renders nothing until its post-frame measure
    // lands — give it a frame to attach.
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Field Modules last only for this mission.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // Any offered module hands off to the scanner lesson.
    await tester.tap(find.text('Heavy Caliber'));
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Check the scanner before the next wave.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // The anchored scanner callout takes three frames to reveal — hidden
    // while the anchor measures, invisible while the bubble measures —
    // before its buttons are tappable.
    await tester.pump();

    // Got it completes the guide and retires the callout for this run.
    await tester.tap(find.text('Got it'));
    await tester.pump();
    await tester.pump();
    expect(guideStore.completed, isTrue);
    expect(find.byType(FirstMissionGuideCallout), findsNothing);
  });

  testWidgets(
    'laser drag from the idle rail commits straight to the wave lesson',
    (tester) async {
      final game = await pumpMountedMission(
        tester,
        firstMissionGuideStore: InMemoryFirstMissionGuideStore(),
      );
      expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);

      // Long-press-drag Laser from the persistent rail onto a buildable cell;
      // the soft callout never joins the gesture arena.
      final start = tester.getCenter(
        find.byKey(const ValueKey('tower-card-haruto')),
      );
      final dropTarget = boardCellPoint(tester, game, const GridPosition(4, 8));
      final gesture = await tester.startGesture(start);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.moveBy(dropTarget - start);
      await tester.pump();
      await tester.pump();
      expect(game.placementPreview.allowed, isTrue);
      await gesture.up();
      await tester.pump();
      await tester.pump();

      // Committed without ever selecting a cell first: the guide moves
      // straight to the wave copy.
      expect(game.stateNotifier.value.gold, GameBalance.startingGold - 50);
      expect(
        find.text(
          "Start the wave when you're ready. Your squad fires on their own.",
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a tower upgraded before Wave 1 clears silences the Wave-2 upgrade guide',
    (tester) async {
      final game = await pumpMountedMission(
        tester,
        firstMissionGuideStore: InMemoryFirstMissionGuideStore(),
      );

      // Build and upgrade the laser out of order, before Wave 1 ever starts.
      await tapBoardCell(tester, game, const GridPosition(2, 2));
      await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
      await tester.pump();
      await tester.pump();
      await tapBoardCell(tester, game, const GridPosition(2, 2));
      await tester.tap(findOrionTooltip('Upgrade 70'));
      await tester.pump();
      await tester.pump();
      expect(game.snapshot.placedTowers.single.level, 2);

      await tester.tap(findOrionTooltip('Start Wave'));
      await tester.pump();
      await advanceUntil(
        tester,
        game,
        (snapshot) =>
            snapshot.phase == GamePhase.build && snapshot.waveNumber == 2,
      );

      // The upgrade milestone is already behind the player: no guide at all.
      expect(find.byType(FirstMissionGuideCallout), findsNothing);
      expect(
        find.text('Tap a deployed member, then Upgrade between waves.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'selecting a tower while gold is short of the upgrade cost shows no '
    'callout on the disabled Upgrade button',
    (tester) async {
      final drainStore = InMemoryCampaignProgressStore(
        knownStages: OrionCampaign.stages,
      );
      await drainStore.save(
        CampaignSave(
          progress: CampaignProgress(),
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 1,
            Character.jin: 1,
            Character.elena: 1,
          },
          squad: const [
            Character.haruto,
            Character.mio,
            Character.jin,
            Character.elena,
          ],
          scrip: 0,
        ),
      );
      final game = await pumpMountedMission(
        tester,
        firstMissionGuideStore: InMemoryFirstMissionGuideStore(),
        progressStore: drainStore,
        // The warm-up must cover every chibi this seeded squad preloads.
        squad: const [
          Character.haruto,
          Character.mio,
          Character.jin,
          Character.elena,
        ],
      );

      await tapBoardCell(tester, game, const GridPosition(2, 2));
      await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
      await tester.pump();
      await tester.pump();
      await tester.tap(findOrionTooltip('Start Wave'));
      await tester.pump();
      await advanceUntil(
        tester,
        game,
        (snapshot) =>
            snapshot.phase == GamePhase.build && snapshot.waveNumber == 2,
      );
      expect(
        find.text('Tap a deployed member, then Upgrade between waves.'),
        findsOneWidget,
      );

      // Drain gold below the 70g upgrade cost so the selected tower's
      // Upgrade button renders disabled. Upgrading any tower would mark the
      // milestone learned, so drain with placements only — needs a seeded
      // squad bigger than the two-member starter.
      const fillerCells = [
        GridPosition(0, 0),
        GridPosition(1, 0),
        GridPosition(3, 0),
        GridPosition(4, 0),
        GridPosition(5, 0),
        GridPosition(7, 0),
      ];
      const drainSquad = [
        Character.haruto,
        Character.mio,
        Character.jin,
        Character.elena,
      ];
      var placed = 0;
      while (game.snapshot.gold >= 70 && placed < drainSquad.length) {
        await tapBoardCell(tester, game, fillerCells[placed]);
        await tester.tap(
          find.byKey(ValueKey('tower-card-${drainSquad[placed].name}')),
        );
        await tester.pump();
        await tester.pump();
        placed += 1;
      }
      expect(game.snapshot.gold, lessThan(70));

      // Selected + unaffordable: the callout stays away rather than
      // pointing at a button that cannot respond.
      await tapBoardCell(tester, game, const GridPosition(2, 2));
      expect(game.snapshot.selectedTower, isNotNull);
      await tester.pump();
      await tester.pump();
      expect(find.byType(FirstMissionGuideCallout), findsNothing);

      // Deselecting restores the hint, anchored back on the tower cell.
      await tapBoardCell(tester, game, const GridPosition(6, 0));
      await tester.pump();
      await tester.pump();
      expect(
        find.text('Tap a deployed member, then Upgrade between waves.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'selecting a path cell keeps the build-cell lesson instead of the tower '
    'card',
    (tester) async {
      final game = await pumpMountedMission(
        tester,
        firstMissionGuideStore: InMemoryFirstMissionGuideStore(),
      );
      expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);

      // (3, 2) is a path cell on Alpha: it still selects (enemies stay
      // inspectable there during waves), but no tower can be placed on it,
      // so the guide must not advance to a card that can only fail.
      await tapBoardCell(tester, game, const GridPosition(3, 2));
      expect(game.snapshot.selectedCell, const GridPosition(3, 2));
      expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
      expect(find.text('Pick a squad member.'), findsNothing);

      // A buildable selection still advances the lesson as before.
      await tapBoardCell(tester, game, const GridPosition(2, 2));
      expect(find.text('Pick a squad member.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'selecting a cell or tower during the scanner lesson redirects it to a '
    'usable target',
    (tester) async {
      final game = await pumpMountedMission(
        tester,
        firstMissionGuideStore: InMemoryFirstMissionGuideStore(),
        moduleOfferPicker: _ScriptedModuleOfferPicker(_scriptedModuleOffers),
      );

      // Reach the Wave-3 scanner lesson with the laser still at Level 1.
      await tapBoardCell(tester, game, const GridPosition(2, 2));
      await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
      await tester.pump();
      await tester.pump();
      await tester.tap(findOrionTooltip('Start Wave'));
      await tester.pump();
      await advanceUntil(
        tester,
        game,
        (snapshot) =>
            snapshot.phase == GamePhase.build && snapshot.waveNumber == 2,
      );
      await tester.tap(findOrionTooltip('Start Wave'));
      await tester.pump();
      await advanceUntil(
        tester,
        game,
        (snapshot) => snapshot.pendingRunModuleOffer != null,
      );
      await tester.tap(find.text('Heavy Caliber'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(
        find.text('Check the scanner before the next wave.'),
        findsOneWidget,
      );

      // A cell selection collapses the scanner into a control that ignores
      // taps: the callout leaves it and points at the still-pending upgrade
      // milestone instead.
      await tapBoardCell(tester, game, const GridPosition(4, 8));
      expect(game.snapshot.selectedCell, const GridPosition(4, 8));
      expect(
        find.text('Check the scanner before the next wave.'),
        findsNothing,
      );
      expect(
        find.text('Tap a deployed member, then Upgrade between waves.'),
        findsOneWidget,
      );

      // Selecting the tower collapses the scanner the same way; the upgrade
      // copy re-anchors on the radial's usable Upgrade surface.
      await tapBoardCell(tester, game, const GridPosition(2, 2));
      expect(game.snapshot.selectedTower, isNotNull);
      expect(
        find.text('Check the scanner before the next wave.'),
        findsNothing,
      );
      expect(
        find.text('Tap a deployed member, then Upgrade between waves.'),
        findsOneWidget,
      );

      // Deselecting restores the scanner callout once the control can open.
      game.handleBoardTap(const Offset(-1, -1));
      await tester.pump();
      await tester.pump();
      expect(game.snapshot.selectedCell, isNull);
      expect(game.snapshot.selectedTower, isNull);
      expect(
        find.text('Check the scanner before the next wave.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the guide callout leaves gameplay interactive while visible', (
    tester,
  ) async {
    final game = await pumpMountedMission(
      tester,
      firstMissionGuideStore: InMemoryFirstMissionGuideStore(),
    );
    expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);

    // With the callout up, another buildable cell still selects: the
    // tutorial guides, it never hard-locks the game. Selecting the cell
    // advances the (still visible) callout to the tower lesson.
    await tapBoardCell(tester, game, const GridPosition(6, 0));
    expect(game.stateNotifier.value.selectedCell, const GridPosition(6, 0));
    expect(find.text('Pick a squad member.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a completed guide never shows on a fresh Alpha run', (
    tester,
  ) async {
    await pumpMountedMission(
      tester,
      firstMissionGuideStore: InMemoryFirstMissionGuideStore(completed: true),
    );

    expect(find.byType(FirstMissionGuideCallout), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the first-mission guide stays exclusive to Alpha', (
    tester,
  ) async {
    final progressStore = await storeWithResults({
      'outpost-alpha': const StageResult(
        medal: StageMedal.gold,
        bestBaseHealth: 20,
      ),
    });

    // An absent record would resolve through the committed Alpha result —
    // only an explicit false leaves the stage gate as the sole suppressor.
    await pumpMountedMission(
      tester,
      stageId: 'nebula-relay',
      progressStore: progressStore,
      firstMissionGuideStore: InMemoryFirstMissionGuideStore(completed: false),
    );

    expect(find.byType(FirstMissionGuideCallout), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'skipping the first callout completes the guide for the next Alpha run',
    (tester) async {
      final guideStore = InMemoryFirstMissionGuideStore();
      await pumpMountedMission(tester, firstMissionGuideStore: guideStore);
      expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);

      await tester.tap(find.text('Skip tutorial'));
      await tester.pump();
      await tester.pump();
      expect(guideStore.completed, isTrue);
      expect(find.byType(FirstMissionGuideCallout), findsNothing);

      // Retire the first run's mounted game loop before relaunching, or its
      // live ticker keeps the next pumpAndSettle from ever settling.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));

      // Relaunching Alpha with the same persisted store shows no guide.
      await pumpMountedMission(tester, firstMissionGuideStore: guideStore);
      expect(find.byType(FirstMissionGuideCallout), findsNothing);
    },
  );

  testWidgets(
    'starting the next wave from the scanner callout completes the guide',
    (tester) async {
      final guideStore = InMemoryFirstMissionGuideStore();
      final game = await pumpMountedMission(
        tester,
        firstMissionGuideStore: guideStore,
      );

      // Project the Wave-3 post-draft state so the scanner lesson is up.
      game.stateNotifier.value = commandDeckSnapshot(
        waveNumber: 3,
        nextWavePreview: commandDeckPreview(waveNumber: 3),
        acquiredRunModules: const [RunModuleId.heavyCaliber],
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.text('Check the scanner before the next wave.'),
        findsOneWidget,
      );
      expect(find.text('Got it'), findsOneWidget);

      // Starting the wave instead of tapping Got it still completes.
      await tester.tap(findOrionTooltip('Start Wave'));
      await tester.pump();
      await tester.pump();
      expect(guideStore.completed, isTrue);
      expect(find.byType(FirstMissionGuideCallout), findsNothing);
    },
  );

  testWidgets(
    'a wave starting past the scanner lesson completes the guide even '
    'without the button path',
    (tester) async {
      final guideStore = InMemoryFirstMissionGuideStore();
      final game = await pumpMountedMission(
        tester,
        firstMissionGuideStore: guideStore,
      );

      // The auto-start countdown calls game.startWave() directly, so the
      // chrome's onStartWave never runs: completion must derive from the
      // snapshot itself — the wave left the build phase under the scanner
      // lesson's preconditions.
      game.stateNotifier.value = commandDeckSnapshot(
        phase: GamePhase.wave,
        waveNumber: 3,
        acquiredRunModules: const [RunModuleId.heavyCaliber],
      );
      await tester.pump();
      await tester.pump();

      expect(guideStore.completed, isTrue);
      expect(find.byType(FirstMissionGuideCallout), findsNothing);
    },
  );

  testWidgets(
    'a committed Alpha result with no guide record suppresses the tutorial',
    (tester) async {
      // The player cleared Ember Road before the guide flag existed, so
      // a never-written guide store resolves the flag through campaign
      // progress: no record + an Alpha result means completed.
      final progressStore = await storeWithResults({
        OrionCampaign.stageOneId: const StageResult(
          medal: StageMedal.silver,
          bestBaseHealth: 14,
        ),
      });
      await pumpMountedMission(
        tester,
        actionLabel: 'Replay Mission',
        progressStore: progressStore,
        firstMissionGuideStore: InMemoryFirstMissionGuideStore(),
      );

      expect(find.byType(FirstMissionGuideCallout), findsNothing);
      expect(find.text('Tap an empty cell to deploy here.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Replay Tutorial stays enabled without confirming when the guide '
      'store write fails', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      testGamePage(firstMissionGuideStore: _FailingFirstMissionGuideStore()),
    );
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replay Tutorial'));
    await tester.pumpAndSettle();

    expect(
      find.text('Tutorial will replay on your next Ember Road run.'),
      findsNothing,
    );
    final tile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Replay Tutorial'),
    );
    expect(tile.enabled, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a campaign load failure still builds the guide store so Skip persists',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts);
      await _warmGameImages(tester);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });
      OrionDefenseGame? game;
      // No firstMissionGuideStore and a failing campaign store: the page's
      // catch branch must build the default SharedPreferences-backed guide
      // store itself, or Skip/Got it persist nothing.
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: orionThemeData,
          home: OrionGamePage(
            startOnWorldMap: true,
            progressStore: _TestCampaignProgressStore(
              loadError: StateError('campaign load failed'),
              failLoadCount: 1,
            ),
            onGameCreated: (value) => game = value,
            gameFeedback: const NoOpGameFeedback(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);
      // The mounted game loop never settles under fake async: fixed pumps.
      await tester.pump();
      await tester.pump();
      expect(game!.isMounted, isTrue);
      expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);

      await tester.tap(find.text('Skip tutorial'));
      await tester.pump();
      await tester.pump();

      // The guide store was acquired in the catch branch, so the skip
      // actually persisted to SharedPreferences.
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getBool(SharedPreferencesFirstMissionGuideStore.key),
        isTrue,
        reason: 'Skip must persist even when campaign loading failed',
      );
    },
  );

  testWidgets('the default guide store persists Skip through the success-path '
      'SharedPreferences instance', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadRealFonts);
    await _warmGameImages(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    });
    OrionDefenseGame? game;
    // No stores injected anywhere: the page must reuse the
    // SharedPreferences instance acquired for the default campaign
    // store to back the default guide store on the successful load
    // path too — not only in the failure branch covered above.
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: orionThemeData,
        home: OrionGamePage(
          startOnWorldMap: true,
          onGameCreated: (value) => game = value,
          gameFeedback: const NoOpGameFeedback(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await startStageFromBriefing(tester);
    // The mounted game loop never settles under fake async: fixed pumps.
    await tester.pump();
    await tester.pump();
    expect(game!.isMounted, isTrue);
    expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);

    await tester.tap(find.text('Skip tutorial'));
    await tester.pump();
    await tester.pump();

    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getBool(SharedPreferencesFirstMissionGuideStore.key),
      isTrue,
      reason:
          'Skip must persist through the default guide store when '
          'campaign loading succeeded',
    );
  });

  testWidgets(
    'Reset Campaign leaves a completed first-mission guide completed',
    (tester) async {
      final guideStore = InMemoryFirstMissionGuideStore(completed: true);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(testGamePage(firstMissionGuideStore: guideStore));
      await tester.pumpAndSettle();

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      expect(guideStore.completed, isTrue);
    },
  );

  testWidgets(
    'an Alpha-result-inferred completion persists through Reset Campaign '
    'and relaunch',
    (tester) async {
      // A veteran who cleared Alpha before the flag existed has no record;
      // the load-time inference must be frozen into the guide store, or
      // wiping the campaign — which removes the result the inference
      // reads — re-arms the tutorial on the next launch.
      final progressStore = await storeWithResults({
        OrionCampaign.stageOneId: const StageResult(
          medal: StageMedal.silver,
          bestBaseHealth: 14,
        ),
      });
      final guideStore = InMemoryFirstMissionGuideStore();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // The committed Alpha result renders a medal sprite on the world map.
      await tester.runAsync(loadRealFonts);
      await _warmGameImages(tester);
      await tester.pumpWidget(
        testGamePage(
          progressStore: progressStore,
          firstMissionGuideStore: guideStore,
        ),
      );
      await tester.pumpAndSettle();

      // The Alpha-result inference is frozen into the guide store at load.
      expect(guideStore.completed, isTrue);

      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();
      expect(guideStore.completed, isTrue);

      // Relaunch into Alpha: the reset campaign has no result left to
      // infer from, so only the persisted record suppresses the tutorial.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      await pumpMountedMission(
        tester,
        progressStore: progressStore,
        firstMissionGuideStore: guideStore,
      );
      expect(find.byType(FirstMissionGuideCallout), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Replay Tutorial re-arms the guide for the next Alpha run', (
    tester,
  ) async {
    final guideStore = InMemoryFirstMissionGuideStore(completed: true);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testGamePage(firstMissionGuideStore: guideStore));
    await tester.pumpAndSettle();

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replay Tutorial'));
    await tester.pumpAndSettle();
    expect(guideStore.completed, isFalse);
    expect(
      find.text('Tutorial will replay on your next Ember Road run.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // The next Alpha run opens with the build-cell callout again.
    await pumpMountedMission(tester, firstMissionGuideStore: guideStore);
    expect(find.text('Tap an empty cell to deploy here.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an active wave renders live progress, hostiles and clear bonus from '
    'real wave state',
    (tester) async {
      final game = await pumpMountedMission(tester);
      final wave = OrionCampaign.stageOne.waves.first;
      final hostiles = find.byKey(const ValueKey('mission-hostiles-remaining'));

      game.startWave();
      await tester.pump();
      await tester.pump();

      expect(game.snapshot.phase, GamePhase.wave);
      expect(
        find.byKey(const ValueKey('mission-wave-progress')),
        findsOneWidget,
        reason: 'the running wave must show its progress readout',
      );
      expect(hostiles, findsOneWidget);
      expect(find.byKey(const ValueKey('mission-clear-bonus')), findsOneWidget);
      expect(
        find.descendant(
          of: hostiles,
          matching: find.textContaining('${wave.enemyCount}'),
        ),
        findsOneWidget,
        reason:
            'at wave start every hostile is unresolved; the readout must '
            'show the real ${wave.enemyCount}, not an invented count',
      );

      var pumps = 0;
      while (game.snapshot.baseHealth >= game.snapshot.startingBaseHealth &&
          pumps < 400) {
        await tester.pump(const Duration(milliseconds: 250));
        pumps += 1;
      }
      expect(
        game.snapshot.baseHealth,
        lessThan(game.snapshot.startingBaseHealth),
        reason:
            'untowered, every drone leaks for one base damage; the pump '
            'loop timed out before any hostile resolved',
      );
      final resolved =
          game.snapshot.startingBaseHealth - game.snapshot.baseHealth;
      final remaining = wave.enemyCount - resolved;
      expect(
        find.descendant(
          of: hostiles,
          matching: find.textContaining('$remaining'),
        ),
        findsOneWidget,
        reason:
            'with $resolved hostile(s) resolved the readout must show '
            '$remaining remaining — the live count, not the wave total',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mission-clear-bonus')),
          matching: find.textContaining('${wave.clearBonus}'),
        ),
        findsOneWidget,
        reason:
            'Ember Road wave 1 still clears for ${wave.clearBonus} '
            'mid-wave; the readout must keep showing that reward',
      );
    },
  );

  for (final viewSize in [const Size(390, 844), const Size(360, 640)]) {
    testWidgets('capture active-wave evidence fixture $viewSize', (
      tester,
    ) async {
      final boundaryKey = GlobalKey();
      OrionDefenseGame? game;
      tester.view.physicalSize = viewSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts);
      await _warmGameImages(tester);
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: testGamePage(onGameCreated: (value) => game = value),
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester);
      await tester.pump();
      await tester.pump();
      expect(game!.isMounted, isTrue);

      game!.startWave();
      await tester.pump();
      await tester.pump();
      expect(game!.snapshot.phase, GamePhase.wave);
      expect(
        game!.snapshot.waveHostilesTotal,
        OrionCampaign.stageOne.waves.first.enemyCount,
      );
      for (var i = 0; i < 12; i += 1) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mission-status-base')),
          matching: find.byType(InternalSpriteWidget),
        ),
        findsOneWidget,
        reason: 'The hull emblem must load before the wave capture.',
      );

      final suffix = viewSize.height < 700 ? '-compact' : '';
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'fixture-live-wave$suffix.png',
        ),
      );
      final hudRect = tester.getRect(
        find.byKey(const ValueKey('mission-status-hud')),
      );
      final dockRect = tester.getRect(find.byType(MissionCommandDock));
      final gameRect = tester.getRect(find.bySubtype<GameWidget>());
      for (var column = 0; column < BoardLayout.columns; column++) {
        final topCell =
            gameRect.topLeft + game!.boardCellCenter(GridPosition(column, 0));
        final bottomCell =
            gameRect.topLeft +
            game!.boardCellCenter(GridPosition(column, BoardLayout.rows - 1));
        expect(topCell.dy, greaterThan(hudRect.bottom));
        expect(bottomCell.dy, lessThan(dockRect.top));
      }
    });
  }

  for (final viewSize in [const Size(390, 844), const Size(360, 640)]) {
    testWidgets('capture fighting-boss evidence fixture $viewSize', (
      tester,
    ) async {
      final boundaryKey = GlobalKey();
      Rect? reportedViewport;
      tester.view.physicalSize = viewSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts);
      await _warmGameImages(tester);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });

      final game = OrionDefenseGame(
        stage: StageDefinition(
          id: 'boss-fight-fixture',
          pathCells: BoardLayout.pathCells,
          waves: const [
            WaveDefinition(
              groups: [
                WaveGroup(enemyCount: 1, enemyStats: GameBalance.relayBreaker),
              ],
              clearBonus: 40,
            ),
            WaveDefinition(groups: [], clearBonus: 0),
          ],
        ),
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: orionThemeData,
            home: Scaffold(
              body: SafeArea(
                child: ValueListenableBuilder<GameSnapshot>(
                  valueListenable: game.stateNotifier,
                  builder: (context, snapshot, _) => Stack(
                    children: [
                      Positioned.fill(child: GameWidget(game: game)),
                      Positioned.fill(
                        child: MissionChrome(
                          snapshot: snapshot,
                          onBoardTapIntercept: (_) => false,
                          onWorldMap: game.returnToMap,
                          onStartWave: game.startWave,
                          onTogglePause: game.togglePause,
                          onSpeedSelected: game.setSpeedMultiplier,
                          onToggleAutoStart: game.toggleAutoStart,
                          onPlaceTower: game.placeTower,
                          onUpgrade: game.upgradeSelectedTower,
                          onTargetingChanged: game.setTargetingMode,
                          onSell: game.sellSelectedTower,
                          onBoardViewportChanged: (viewport) {
                            if (!viewport.isEmpty) {
                              reportedViewport = viewport;
                              game.setBoardViewport(viewport);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(game.isMounted, isTrue);

      game.startWave();
      await tester.pump();
      expect(game.snapshot.phase, GamePhase.wave);

      await advanceUntil(
        tester,
        game,
        (snapshot) => game.children
            .whereType<EnemyComponent>()
            .where((enemy) => enemy.minionOf != null && !enemy.isResolved)
            .isNotEmpty,
      );
      final enemies = game.children.whereType<EnemyComponent>().toList();
      final boss = enemies.singleWhere(
        (enemy) => enemy.stats is BossDefinition,
      );
      expect(boss.isAlive, isTrue, reason: 'the boss must be fighting');
      expect(
        boss.overlayState.shouldRender,
        isTrue,
        reason: 'a live boss paints its overlay chrome',
      );
      expect(
        boss.overlayState.showShieldBar && boss.overlayState.shieldRatio > 0,
        isTrue,
        reason:
            'Relay Breaker enters shielded: the fixture must show its '
            'live shield bar, not a generic health bar alone',
      );
      expect(boss.overlayState.showHealthBar, isTrue);
      expect(
        boss.stats.traits,
        containsAll(<EnemyTrait>{
          EnemyTrait.armored,
          EnemyTrait.shielded,
          EnemyTrait.heavy,
        }),
        reason: 'the real trait set feeds the overlay badges and rings',
      );
      expect(
        enemies
            .where((enemy) => enemy.minionOf != null && !enemy.isResolved)
            .length,
        greaterThan(0),
        reason: 'real summoned minions share the lane in the fixture',
      );

      final gameSize = game.size;
      final simCellSize = math.min(
        gameSize.x / BoardLayout.columns,
        gameSize.y / BoardLayout.rows,
      );
      final simBoardWidth = BoardLayout.columns * simCellSize;
      final simBoardHeight = BoardLayout.rows * simCellSize;
      final simBoardOrigin = Offset(
        (gameSize.x - simBoardWidth) / 2,
        math.max(0, (gameSize.y - simBoardHeight - 176) / 2),
      );
      final viewport = reportedViewport;
      expect(
        viewport,
        isNotNull,
        reason:
            'chrome must report its board viewport before geometry '
            'assertions can map simulation points to the screen',
      );
      final boardScale = math.min(
        1.0,
        math.min(
          viewport!.width / simBoardWidth,
          viewport.height / simBoardHeight,
        ),
      );
      final boardTranslation =
          viewport.center -
          (simBoardOrigin + Offset(simBoardWidth / 2, simBoardHeight / 2)) *
              boardScale;
      Offset simToCanvas(Offset sim) => sim * boardScale + boardTranslation;

      GridPosition? bossSimCell() => BoardLayout.cellAt(
        boss.position.toOffset(),
        cellSize: simCellSize,
        boardOrigin: simBoardOrigin,
      );

      await advanceUntil(
        tester,
        game,
        (snapshot) => (bossSimCell()?.row ?? 0) >= 3,
      );

      boss.applySlow(multiplier: 0.6, duration: 60);
      boss.applyCorrosion(damagePerSecond: 1, duration: 60, armorShred: 0.1);
      await tester.pump();
      final overlayState = boss.overlayState;
      expect(overlayState.isSlowed, isTrue, reason: 'applySlow is live');
      expect(overlayState.isCorroded, isTrue, reason: 'applyCorrosion is live');
      final overlayLayout = EnemyOverlayLayout.compute(
        overlayState,
        boss.radius,
        bodyTop: boss.bodyBox.top,
      );
      expect(
        overlayLayout.slowedRingRadius,
        greaterThan(boss.radius),
        reason:
            'the slow ring must exceed the boss body to draw around it; '
            'a zero radius means applySlow never reached the overlay',
      );
      expect(
        overlayLayout.corrodedRingRadius,
        greaterThan(boss.radius),
        reason: 'the corrosion ring must exceed the boss body to draw',
      );
      expect(
        overlayLayout.slowedRingRadius,
        greaterThan(overlayLayout.corrodedRingRadius),
        reason: 'both rings must stay visible when they coexist',
      );
      expect(
        overlayLayout.originY,
        lessThan(0),
        reason: 'bars and badges hang above the boss, not on it',
      );

      final hudRect = tester.getRect(
        find.byKey(const ValueKey('mission-status-hud')),
      );
      final dockRect = tester.getRect(find.byType(MissionCommandDock));
      final gameRect = tester.getRect(find.bySubtype<GameWidget>());
      for (var column = 0; column < BoardLayout.columns; column++) {
        final topCell =
            gameRect.topLeft + game.boardCellCenter(GridPosition(column, 0));
        final bottomCell =
            gameRect.topLeft +
            game.boardCellCenter(GridPosition(column, BoardLayout.rows - 1));
        expect(topCell.dy, greaterThan(hudRect.bottom));
        expect(bottomCell.dy, lessThan(dockRect.top));
      }
      final bossCell = bossSimCell();
      expect(
        bossCell,
        isNotNull,
        reason: 'the live boss must be walking the lane',
      );
      final bossCanvas = simToCanvas(boss.position.toOffset());
      final bossScreen = gameRect.topLeft + bossCanvas;
      expect(
        bossScreen.dy > hudRect.bottom && bossScreen.dy < dockRect.top,
        isTrue,
        reason:
            'the fighting boss renders inside the board band, clear of '
            'the chrome the PNG photographs it under',
      );
      final radius = boss.radius;
      final name = (boss.stats as BossDefinition).name(englishL10n);
      final namePainter = TextPainter(
        text: TextSpan(
          text: name,
          style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final badgeWidth =
          overlayState.badges.length * overlayLayout.badgeSize +
          (overlayState.badges.length - 1) * overlayLayout.badgeGap;
      final localBounds = <String, Rect>{
        'name': Rect.fromLTWH(
          radius - namePainter.width / 2,
          // The label clears its 2px plate inflation plus the badges'
          // full 1-unit stroke (clearance 2/scale + 1; this raster is at
          // scale 1) — see EnemyOverlayRenderer.
          radius + overlayLayout.originY - namePainter.height - 3,
          namePainter.width,
          namePainter.height,
        ).inflate(2),
        'badges': Rect.fromLTWH(
          radius - badgeWidth / 2,
          radius + overlayLayout.badgesY!,
          badgeWidth,
          overlayLayout.badgeSize,
        ).inflate(0.5),
        'health bar': Rect.fromLTWH(
          radius - overlayLayout.healthBarWidth / 2,
          radius + overlayLayout.healthBarY!,
          overlayLayout.healthBarWidth,
          overlayLayout.healthBarHeight,
        ),
        'shield bar': Rect.fromLTWH(
          radius - overlayLayout.shieldBarWidth / 2,
          radius + overlayLayout.shieldBarY!,
          overlayLayout.shieldBarWidth,
          overlayLayout.shieldBarHeight,
        ),
        'slow ring': Rect.fromCircle(
          center: Offset(radius, radius),
          radius: overlayLayout.slowedRingRadius + 0.75,
        ),
        'corrosion ring': Rect.fromCircle(
          center: Offset(radius, radius),
          radius: overlayLayout.corrodedRingRadius + 0.75,
        ),
      };
      namePainter.dispose();

      Rect screenBounds(Rect rect) {
        final corners =
            [
              rect.topLeft,
              rect.topRight,
              rect.bottomLeft,
              rect.bottomRight,
            ].map((local) {
              final sim = boss.absolutePositionOf(Vector2(local.dx, local.dy));
              return gameRect.topLeft + simToCanvas(sim.toOffset());
            }).toList();
        return Rect.fromLTRB(
          corners.map((p) => p.dx).reduce(math.min),
          corners.map((p) => p.dy).reduce(math.min),
          corners.map((p) => p.dx).reduce(math.max),
          corners.map((p) => p.dy).reduce(math.max),
        );
      }

      final viewportScreen = viewport.shift(gameRect.topLeft);
      void expectClearance(String part, Rect rect) {
        final screen = screenBounds(rect);
        expect(screen.left, greaterThanOrEqualTo(gameRect.left), reason: part);
        expect(screen.right, lessThanOrEqualTo(gameRect.right), reason: part);
        expect(screen.top, greaterThanOrEqualTo(gameRect.top), reason: part);
        expect(screen.bottom, lessThanOrEqualTo(gameRect.bottom), reason: part);
        expect(
          screen.left,
          greaterThanOrEqualTo(viewportScreen.left),
          reason: part,
        );
        expect(
          screen.right,
          lessThanOrEqualTo(viewportScreen.right),
          reason: part,
        );
        expect(
          screen.top,
          greaterThanOrEqualTo(viewportScreen.top),
          reason: part,
        );
        expect(
          screen.bottom,
          lessThanOrEqualTo(viewportScreen.bottom),
          reason: part,
        );
        expect(screen.top, greaterThan(hudRect.bottom), reason: part);
        expect(screen.bottom, lessThan(dockRect.top), reason: part);
      }

      for (final entry in localBounds.entries) {
        expectClearance(entry.key, entry.value);
      }
      final localUnion = localBounds.values.reduce(
        (a, b) => a.expandToInclude(b),
      );
      expectClearance('complete overlay union', localUnion);

      const rasterSize = 256;
      const padding = 128.0;
      final pixels = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)..translate(padding, padding);
        final renderer = EnemyOverlayRenderer();
        renderer.renderStatusRings(canvas, state: overlayState, radius: radius);
        renderer.render(
          canvas,
          state: overlayState,
          radius: radius,
          towerVarietySheet: boss.towerVarietySheet,
          name: name,
          body: boss.bodyBox,
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(rasterSize, rasterSize);
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        image.dispose();
        picture.dispose();
        return bytes;
      });
      expect(pixels, isNotNull);
      var left = rasterSize;
      var top = rasterSize;
      var right = -1;
      var bottom = -1;
      final paintedByPart = <String, int>{
        'name': 0,
        'badges': 0,
        'health bar': 0,
        'shield bar': 0,
      };
      for (var y = 0; y < rasterSize; y++) {
        for (var x = 0; x < rasterSize; x++) {
          if (pixels!.getUint8((y * rasterSize + x) * 4 + 3) == 0) continue;
          left = math.min(left, x);
          top = math.min(top, y);
          right = math.max(right, x);
          bottom = math.max(bottom, y);
          final point = Offset(x + 0.5 - padding, y + 0.5 - padding);
          for (final part in paintedByPart.keys) {
            if (localBounds[part]!.contains(point)) {
              paintedByPart[part] = paintedByPart[part]! + 1;
            }
          }
        }
      }
      for (final entry in paintedByPart.entries) {
        expect(entry.value, greaterThan(0), reason: '${entry.key} must paint');
      }
      bool ringPainted(
        double ringRadius,
        bool Function(int, int) colorMatches,
      ) {
        final x = (padding + radius + ringRadius).round();
        final y = (padding + radius).round();
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final index = ((y + dy) * rasterSize + x + dx) * 4;
            if (pixels!.getUint8(index + 3) > 0 &&
                colorMatches(
                  pixels.getUint8(index + 1),
                  pixels.getUint8(index + 2),
                )) {
              return true;
            }
          }
        }
        return false;
      }

      expect(
        ringPainted(overlayLayout.slowedRingRadius, (g, b) => b > g),
        isTrue,
        reason: 'slow ring must paint at its own radius',
      );
      expect(
        ringPainted(overlayLayout.corrodedRingRadius, (g, b) => g > b + 30),
        isTrue,
        reason: 'corrosion ring must paint at its own radius',
      );
      expect(left, greaterThan(0));
      expect(top, greaterThan(0));
      expect(right, lessThan(rasterSize - 1));
      expect(bottom, lessThan(rasterSize - 1));
      final paintedBounds = Rect.fromLTRB(
        left - padding,
        top - padding,
        right + 1 - padding,
        bottom + 1 - padding,
      );
      final antialiasedUnion = localUnion.inflate(1.5);
      expect(paintedBounds.left, greaterThanOrEqualTo(antialiasedUnion.left));
      expect(paintedBounds.top, greaterThanOrEqualTo(antialiasedUnion.top));
      expect(paintedBounds.right, lessThanOrEqualTo(antialiasedUnion.right));
      expect(paintedBounds.bottom, lessThanOrEqualTo(antialiasedUnion.bottom));
      expectClearance('rasterized overlay', paintedBounds);

      final suffix = viewSize.height < 700 ? '-compact' : '';
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'fixture-boss-fight$suffix.png',
        ),
      );
    });
  }

  testWidgets(
    'live Gatebreaker stays readable from spawn through the real Modules '
    'chip expansion — one live enemy across the viewport change',
    (tester) async {
      // Final-review round 4 (boss verification): the readability proof
      // must (a) run ONE live enemy through the real build→wave→Modules
      // transition instead of constructing a second boss per floor, (b)
      // use the real loaded sheets/fonts at the production boss radius
      // under the chrome the live snapshot drives (including the real
      // wave-phase dock reserve), and (c) classify each overlay element in
      // its own spatial region — white pixels above the badge band are the
      // label glyphs (badge strokes are white too and live in the badge
      // band), blue strictly BELOW the badge band is the shield BAR (blue
      // inside the band is the shielded badge sprite), and the boundary
      // row at an integer viewport bottom counts as covered dock area.
      await loadRealFonts();
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _warmGameImages(tester);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });

      const minionStats = EnemyStats(
        health: 10,
        speed: 10,
        baseDamage: 1,
        goldReward: 5,
        traits: {},
      );
      final game = OrionDefenseGame(
        stage: StageDefinition(
          id: 'boss-modules-transition-fixture',
          pathCells: BoardLayout.pathCells,
          waves: [
            WaveDefinition(
              groups: [WaveGroup(enemyCount: 1, enemyStats: minionStats)],
              clearBonus: 40,
            ),
            WaveDefinition(
              groups: [WaveGroup(enemyCount: 1, enemyStats: minionStats)],
              clearBonus: 40,
            ),
            WaveDefinition(
              groups: [
                WaveGroup(enemyCount: 1, enemyStats: GameBalance.relayBreaker),
              ],
              clearBonus: 40,
            ),
            const WaveDefinition(groups: [], clearBonus: 0),
          ],
        ),
      );
      Rect? reportedViewport;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: orionThemeData,
          home: Scaffold(
            body: SafeArea(
              child: ValueListenableBuilder<GameSnapshot>(
                valueListenable: game.stateNotifier,
                builder: (context, snapshot, _) => Stack(
                  children: [
                    Positioned.fill(child: GameWidget(game: game)),
                    Positioned.fill(
                      child: MissionChrome(
                        snapshot: snapshot,
                        onBoardTapIntercept: (_) => false,
                        onWorldMap: game.returnToMap,
                        onStartWave: game.startWave,
                        onTogglePause: game.togglePause,
                        onSpeedSelected: game.setSpeedMultiplier,
                        onToggleAutoStart: game.toggleAutoStart,
                        onPlaceTower: game.placeTower,
                        onUpgrade: game.upgradeSelectedTower,
                        onTargetingChanged: game.setTargetingMode,
                        onSell: game.sellSelectedTower,
                        onBoardViewportChanged: (viewport) {
                          if (!viewport.isEmpty) {
                            reportedViewport = viewport;
                            game.setBoardViewport(viewport);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(game.isMounted, isTrue);
      expect(reportedViewport, isNotNull);

      // Waves 1-2: one weak minion each; wave 2's completion opens the
      // REAL module draft (GameBalance.moduleDraftWaves), and selecting
      // through the game's own API acquires the module and shows the chip
      // — no snapshot injection anywhere.
      for (var wave = 0; wave < 2; wave++) {
        game.startWave();
        await advanceUntil(tester, game, (s) => s.phase == GamePhase.wave);
        await advanceUntil(
          tester,
          game,
          (s) => game.children.whereType<EnemyComponent>().isNotEmpty,
        );
        for (final enemy
            in game.children.whereType<EnemyComponent>().toList()) {
          enemy.applyDamage(1e6, bypassArmor: true);
        }
        await advanceUntil(tester, game, (s) => s.phase == GamePhase.build);
      }
      final offer = game.snapshot.pendingRunModuleOffer;
      expect(
        offer,
        isNotNull,
        reason: 'wave 2 completion must open the real module draft',
      );
      game.selectRunModule(offer!.offerId, offer.moduleIds.first);
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('acquired-modules-collapsed')),
        findsOneWidget,
        reason: 'the acquired module must show the collapsed chip',
      );

      // Wave 3: the Gatebreaker spawns at the path start — the near-spawn
      // top-row scenario the browser sessions could not reach (both were
      // defeated at wave 7 before the wave-8 boss).
      game.startWave();
      await advanceUntil(tester, game, (s) => s.phase == GamePhase.wave);
      await advanceUntil(
        tester,
        game,
        (s) => game.children.whereType<EnemyComponent>().isNotEmpty,
      );
      final boss = game.children.whereType<EnemyComponent>().singleWhere(
        (enemy) => enemy.stats is BossDefinition,
      );
      expect(boss.isAlive, isTrue);
      expect(boss.radius, 20.0, reason: 'production boss radius');
      expect(
        (boss.stats as BossDefinition).name(englishL10n),
        'Gatebreaker',
        reason: 'the named boss must carry the real label',
      );
      final collapsedViewport = reportedViewport!;
      expect(
        boss.screenViewport,
        collapsedViewport,
        reason: 'the live boss carries the real collapsed-chip viewport',
      );

      // The transform the boss's upright art is drawn with, taken from the
      // game's own mapping: `translation + position * scale` is where the
      // boss's feet land. The live-render probe below checks it against what
      // the game itself draws, on both axes.
      (double, Offset, double) boardTransform(Rect viewport) {
        final feet = game.boardPointOnCanvas(boss.position.toOffset());
        final aside = game.boardPointOnCanvas(
          boss.position.toOffset() + const Offset(100, 0),
        );
        final scale = (aside.dx - feet.dx) / 100;
        expect(viewport.contains(feet), isTrue);
        return (scale, feet - boss.position.toOffset() * scale, boss.cellSize);
      }

      Future<ByteData> renderFrame() async {
        // Rasterize the LIVE boss component through the verified transform
        // (from the game's real layout + mapping, both axes). A transparent
        // canvas keeps the clip scans overlay-only — the full-bleed backdrop
        // would otherwise saturate them.
        final viewport = reportedViewport!;
        final (scale, translation, _) = boardTransform(viewport);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)
          ..translate(
            translation.dx + (boss.position.x - boss.radius) * scale,
            translation.dy + (boss.position.y - boss.radius) * scale,
          )
          ..scale(scale);
        boss.render(canvas);
        final picture = recorder.endRecording();
        ui.Image? image;
        try {
          image = await picture.toImage(320, 568);
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return data!;
        } finally {
          image?.dispose();
          picture.dispose();
        }
      }

      Future<void> expectLiveGameBossPlacement(
        EnemyComponent enemy,
        Rect viewport,
      ) async {
        final bytes = await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          game.renderTree(ui.Canvas(recorder));
          final picture = recorder.endRecording();
          ui.Image? image;
          try {
            image = await picture.toImage(320, 568);
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            return data!;
          } finally {
            image?.dispose();
            picture.dispose();
          }
        });
        final (scale, translation, _) = boardTransform(viewport);
        final center = Offset(
          translation.dx + enemy.position.x * scale,
          translation.dy + enemy.position.y * scale,
        );
        // Probe the actual OrionDefenseGame.renderTree output, not the
        // isolated component raster: the compact health fill is highly
        // red-dominant and sits within ~60px of the boss center in every
        // clamp placement. If renderTree drops its board scale, the boss
        // lands hundreds of pixels away and this probe collapses to zero.
        final probe = Rect.fromCenter(center: center, width: 90, height: 130);
        var healthPixels = 0;
        for (
          var y = probe.top.floor().clamp(0, 567);
          y <= probe.bottom.ceil().clamp(0, 567);
          y++
        ) {
          for (
            var x = probe.left.floor().clamp(0, 319);
            x <= probe.right.ceil().clamp(0, 319);
            x++
          ) {
            if (!probe.contains(Offset(x + 0.5, y + 0.5))) continue;
            final index = (y * 320 + x) * 4;
            final a = bytes!.getUint8(index + 3);
            final r = bytes.getUint8(index);
            final g = bytes.getUint8(index + 1);
            final b = bytes.getUint8(index + 2);
            if (a > 150 && r > 140 && r > g + 60 && r > b + 50) {
              healthPixels++;
            }
          }
        }
        expect(
          healthPixels,
          greaterThan(0),
          reason:
              'the live game render must place the boss health bar at the '
              'board-transformed center $center — isolated component rasters '
              'cannot catch a missing canvas.scale in renderTree',
        );
      }

      // COMPONENT-PATH RASTERS (round-6): every raster — the positive frames
      // and every differential control — goes through EnemyComponent.render,
      // the component's own render path, with the component's own state
      // carrying the varied property (stats/name, trait list, sheet, ratio
      // fields). No separate EnemyOverlayRenderer invocation exists anywhere
      // in this harness, so if EnemyComponent.render stops drawing the
      // overlay (or draws it with different parameters), the base frame AND
      // the controls lose the overlay together and every differential
      // assertion below fails — the gap the round-5 direct-invocation
      // harness could not close.
      Future<ByteData> renderEnemy(EnemyComponent enemy) async {
        final (scale, translation, _) = boardTransform(reportedViewport!);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)
          ..translate(
            translation.dx + (enemy.position.x - enemy.radius) * scale,
            translation.dy + (enemy.position.y - enemy.radius) * scale,
          )
          ..scale(scale);
        enemy.render(canvas);
        final picture = recorder.endRecording();
        final image = await picture.toImage(320, 568);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        picture.dispose();
        return data!;
      }

      // A twin of the live boss rendered through the same component path,
      // with exactly ONE state input varied per control. The twin shares the
      // live boss's position, radius, sheets, floor/ceiling fields and
      // full health/shield defaults, so its overlay stack geometry is
      // identical to the live boss's (asserted below) and per-pixel diffs
      // isolate exactly the varied element's ink. The boss body renders on
      // these canvases too — identically in base and control — so it
      // cancels in every diff, and the predicate-nowhere scans exclude the
      // body rect so body ink can never satisfy an element predicate.
      EnemyComponent bossTwin({
        BossDefinition? stats,
        String? name,
        bool useVarietySheet = true,
        double? health,
        double? shield,
        bool corroded = false,
      }) {
        final def = stats ?? (boss.stats as BossDefinition);
        final logic = EnemyLogic(
          enemyId: -1,
          stats: def,
          waypoints: [
            boss.position.toOffset(),
            boss.position.toOffset() + const Offset(1, 0),
          ],
        );
        final twin = EnemyComponent(
          enemyId: -1,
          stats: def,
          logic: logic,
          onKilled: (_) {},
          onReachedBase: (_) {},
          spriteSheet: boss.spriteSheet,
          towerVarietySheet: useVarietySheet ? boss.towerVarietySheet : null,
          bossSheet: boss.bossSheet,
          bossName: name ?? boss.bossName,
          bossNameLocale: boss.bossNameLocale,
          radius: boss.radius,
          cellSize: boss.cellSize,
        );
        if (health != null) logic.health = health;
        if (shield != null) logic.shield = shield;
        if (corroded) {
          logic.applyCorrosion(
            damagePerSecond: 0.001,
            duration: 5,
            armorShred: 0,
          );
          // Corrosion's immediate tick is undone so only the BADGE LIST
          // varies (the corroded badge also truncates armored off the cap —
          // exactly the list change this control isolates).
          logic.health = boss.logic.health;
        }
        twin.screenViewport = boss.screenViewport;
        return twin;
      }

      Future<void> expectReadable(ByteData bytes, Rect viewport) async {
        final floor = viewport.top;
        final ceiling = viewport.bottom;
        final (scale, translation, cellSize) = boardTransform(viewport);
        // The boss center must map identically through the raster transform
        // and the game's own mapping — again on BOTH axes (the Y leg is the
        // verification the old fixture lacked).
        final centerX = translation.dx + boss.position.x * scale;
        final centerY = translation.dy + boss.position.y * scale;
        final cellProbe = game.boardCellCenter(
          BoardLayout.cellAt(
            boss.position.toOffset(),
            cellSize: cellSize,
            boardOrigin: Offset.zero,
          )!,
        );
        expect(
          (Offset(centerX, centerY) - cellProbe).distance,
          lessThan(0.01),
          reason:
              'the live boss center must land at the same screen point '
              'through the raster transform and the game\'s own mapping, '
              'X and Y alike',
        );
        final localTop = centerY - boss.radius * scale;

        // The live boss's ACTUAL badge list: at the normal (non-inspected)
        // cap the shielded+heavy+armored trait set renders exactly
        // [shielded, armored] — heavy is truncated. Each is proven
        // independently below; nothing may pool.
        expect(
          boss.overlayState.badges,
          [EnemyOverlayBadge.shielded, EnemyOverlayBadge.armored],
          reason:
              'Gatebreaker carries shielded+armored+heavy traits, and the '
              'normal badge cap renders exactly [shielded, armored] — the '
              'old band anchored on an amber heavy fallback the live boss '
              'never paints',
        );

        // Expected element bands come from the same pure placement solver
        // the component uses, with the label height supplied by the real
        // text layout the harness renders with.
        final layout = EnemyOverlayLayout.compute(
          boss.overlayState,
          boss.radius,
          bodyTop: boss.bodyBox.top,
        );
        final labelPainter = TextPainter(
          text: TextSpan(
            text: (boss.stats as BossDefinition).name(englishL10n),
            style: TextStyle(
              color: const Color(0xFFFFFFFF),
              fontSize: 12 / scale,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final placement = EnemyOverlayLabelPlacement.compute(
          radius: boss.radius,
          body: boss.bodyBox,
          layout: layout,
          labelSize: labelPainter.size,
          scale: scale,
          translation: Offset(centerX - boss.radius * scale, localTop),
          viewport: viewport,
        );
        labelPainter.dispose();
        final shiftPx = placement.stackShift * scale;
        final labelTopScreen = localTop + placement.labelTop * scale;
        final badgeTop = centerY + layout.badgesY! * scale + shiftPx;
        final badgeBottom = badgeTop + layout.badgeSize * scale;
        final healthTop = centerY + layout.healthBarY! * scale + shiftPx;
        final healthBottom = healthTop + layout.healthBarHeight * scale;
        final shieldTop = centerY + layout.shieldBarY! * scale + shiftPx;
        final shieldBottom = shieldTop + layout.shieldBarHeight * scale;
        final healthBand = Rect.fromLTRB(
          centerX - 24,
          (badgeBottom + healthTop) / 2,
          centerX + 24,
          (healthBottom + shieldTop) / 2,
        );
        final shieldBand = Rect.fromLTRB(
          centerX - 24,
          (healthBottom + shieldTop) / 2,
          centerX + 24,
          shieldBottom + 2,
        );
        // The label band ends exactly at the badge band's top edge — the old
        // +5px bottom padding overlapped the badge strokes, which are white
        // and satisfy the glyph predicate.
        final labelBand = Rect.fromLTRB(
          centerX - 60,
          labelTopScreen + shiftPx - 2,
          centerX + 60,
          badgeTop - 2,
        );
        // Per-badge slot rects straight from the layout the renderer uses
        // (badges draw left→right from the centered row start).
        final badgeCount = boss.overlayState.badges.length;
        final slotSize = layout.badgeSize * scale;
        final slotGap = layout.badgeGap * scale;
        final rowStartX =
            centerX - (badgeCount * slotSize + (badgeCount - 1) * slotGap) / 2;
        final leftSlot = Rect.fromLTWH(rowStartX, badgeTop, slotSize, slotSize);
        final rightSlot = Rect.fromLTWH(
          rowStartX + slotSize + slotGap,
          badgeTop,
          slotSize,
          slotSize,
        );
        // The shield BAR sits strictly below the badge band (the bar rows
        // start after the badge band's bottom edge) — the spatial
        // separation the element predicates rely on.
        expect(
          shieldTop,
          greaterThan(badgeBottom),
          reason:
              'layout order must place the shield bar strictly below the '
              'badge band so badge-blue and bar-blue never pool',
        );

        int alpha(int index) => bytes.getUint8(index + 3);
        // Every element predicate takes the raster it evaluates — the
        // control rasters must be judged by their own bytes, never by the
        // live frame's (a closure over `bytes` here silently classified
        // control pixels with the live frame's ink).
        bool isGlyph(ByteData data, int index) =>
            data.getUint8(index + 3) > 200 &&
            data.getUint8(index) > 245 &&
            data.getUint8(index + 1) > 245 &&
            data.getUint8(index + 2) > 245;
        bool isShieldBlue(ByteData data, int index) =>
            data.getUint8(index + 3) > 100 &&
            data.getUint8(index + 2) > 110 &&
            data.getUint8(index + 2) > data.getUint8(index) + 60;
        // The compact-scale bar is ~1.5 SCREEN px tall, so every pixel is
        // an antialiasing coverage blend of the fill over the dark bar
        // background — an exact (0xE3,0x5D,0x6A) match can never fire
        // there. Match the fill's strongly red-dominant hue instead (the
        // scale-1.0 isolation control in the round-4 cycle proved the
        // renderer's paints are opaque and correct); muted sprite reds
        // (r−g < 60) stay excluded.
        bool isHealthFill(ByteData data, int index) =>
            data.getUint8(index + 3) > 150 &&
            data.getUint8(index) > 140 &&
            data.getUint8(index) > data.getUint8(index + 1) + 60 &&
            data.getUint8(index) > data.getUint8(index + 2) + 50;

        // Clip checks on the FULL live raster: overlay pixels outside the
        // viewport bands are covered by the chrome; the boss body (draw
        // rect) is excluded — only the clamped overlay carries the floors.
        var aboveFloor = 0;
        var belowDock = 0;
        final bodyRect = Rect.fromCircle(
          center: Offset(centerX, centerY),
          radius: boss.radius * 1.75 * scale + 2,
        );
        for (var y = 0; y < 568; y++) {
          for (var x = 0; x < 320; x++) {
            final index = (y * 320 + x) * 4;
            if (alpha(index) < 8) continue;
            final point = Offset(x + 0.5, y + 0.5);
            if (!bodyRect.contains(point) && (x - centerX).abs() <= 60) {
              // Classify both edges at the same row-center coordinate;
              // fractional viewport edges can otherwise split a row between
              // floor and ceiling classifications. At an integer ceiling the
              // boundary row's center still lies outside the viewport.
              if (point.dy < floor) aboveFloor++;
              if (point.dy >= ceiling) belowDock++;
            }
          }
        }
        expect(
          aboveFloor,
          0,
          reason:
              '$aboveFloor overlay pixels painted above the viewport floor '
              '${floor.toStringAsFixed(1)} — the mission HUD/Modules chip '
              'covers that band over the unclipped board canvas',
        );
        expect(
          belowDock,
          0,
          reason:
              '$belowDock overlay pixels painted at or below the viewport '
              'bottom ${ceiling.toStringAsFixed(1)} — the command dock '
              'covers that band (boundary row included)',
        );

        // COMPONENT-STATE CONTROLS (round-6): every control is a twin of the
        // live boss rendered through EnemyComponent.render with exactly ONE
        // state input varied — the name (same-length whitespace), the trait
        // list (armored dropped → [shielded, heavy]; corroded prepended →
        // [corroded, shielded] — both keep a 2-badge row and both bars, so
        // the stack geometry is identical), the variety sheet (null →
        // fallback badge paints), or the logic health/shield fields (zeroed
        // → the fill collapses). The boss body paints on every control too
        // and cancels in every diff.
        final gb = boss.stats as BossDefinition;
        BossDefinition withStats({Set<EnemyTrait>? traits}) => BossDefinition(
          sprite: gb.sprite,
          health: gb.health,
          speed: gb.speed,
          baseDamage: gb.baseDamage,
          goldReward: gb.goldReward,
          traits: traits ?? gb.traits,
          armorReduction: gb.armorReduction,
          shieldHealth: gb.shieldHealth,
          summonMechanic: gb.summonMechanic,
        );
        final blankTwin = await tester.runAsync(
          () => renderEnemy(bossTwin(name: ' ' * gb.name(englishL10n).length)),
        );
        final dropArmoredTwin = await tester.runAsync(
          () => renderEnemy(
            bossTwin(
              stats: withStats(traits: {EnemyTrait.shielded, EnemyTrait.heavy}),
            ),
          ),
        );
        final corrodedTwin = await tester.runAsync(
          () => renderEnemy(bossTwin(corroded: true)),
        );
        final fallbackTwin = await tester.runAsync(
          () => renderEnemy(bossTwin(useVarietySheet: false)),
        );
        final emptyHealthTwin = await tester.runAsync(
          () => renderEnemy(bossTwin(health: 0)),
        );
        final emptyShieldTwin = await tester.runAsync(
          () => renderEnemy(bossTwin(shield: 0)),
        );
        final baseData = bytes;
        final blankData = blankTwin!;
        final dropArmoredData = dropArmoredTwin!;
        final corrodedData = corrodedTwin!;
        final fallbackData = fallbackTwin!;
        final emptyHealthData = emptyHealthTwin!;
        final emptyShieldData = emptyShieldTwin!;

        // Geometry parity is asserted, not assumed: every control's overlay
        // stack must occupy the same layout as the live boss's (the corroded
        // twin's status ring is excluded — it circles the body, not the
        // stack).
        final controlTwins = <String, EnemyComponent>{
          'blank': bossTwin(name: ' ' * gb.name(englishL10n).length),
          'dropArmored': bossTwin(
            stats: withStats(traits: {EnemyTrait.shielded, EnemyTrait.heavy}),
          ),
          'corroded': bossTwin(corroded: true),
          'fallback': bossTwin(useVarietySheet: false),
          'zeroHealth': bossTwin(health: 0),
          'zeroShield': bossTwin(shield: 0),
        };
        for (final entry in controlTwins.entries) {
          final twinLayout = EnemyOverlayLayout.compute(
            entry.value.overlayState,
            entry.value.radius,
            bodyTop: entry.value.bodyBox.top,
          );
          expect(
            (
              twinLayout.originY,
              twinLayout.badgesY,
              twinLayout.badgeSize,
              twinLayout.badgeGap,
              twinLayout.badgeCornerRadius,
              twinLayout.healthBarY,
              twinLayout.healthBarWidth,
              twinLayout.healthBarHeight,
              twinLayout.shieldBarY,
              twinLayout.shieldBarWidth,
              twinLayout.shieldBarHeight,
              twinLayout.height,
            ),
            (
              layout.originY,
              layout.badgesY,
              layout.badgeSize,
              layout.badgeGap,
              layout.badgeCornerRadius,
              layout.healthBarY,
              layout.healthBarWidth,
              layout.healthBarHeight,
              layout.shieldBarY,
              layout.shieldBarWidth,
              layout.shieldBarHeight,
              layout.height,
            ),
            reason:
                'the ${entry.key} control must keep the live boss\'s stack '
                'geometry so its diff isolates exactly the varied element',
          );
        }

        Set<int> predPixels(
          ByteData data,
          Rect region,
          bool Function(ByteData, int) pred, {
          Rect? exclude,
        }) {
          final pixels = <int>{};
          for (var y = 0; y < 568; y++) {
            for (var x = 0; x < 320; x++) {
              final index = (y * 320 + x) * 4;
              if (data.getUint8(index + 3) < 8) continue;
              if (!region.contains(Offset(x + 0.5, y + 0.5))) continue;
              if (exclude != null &&
                  exclude.contains(Offset(x + 0.5, y + 0.5))) {
                continue;
              }
              if (pred(data, index)) pixels.add(index);
            }
          }
          return pixels;
        }

        int diffCount(ByteData a, ByteData b, Rect region) {
          var count = 0;
          for (var y = 0; y < 568; y++) {
            for (var x = 0; x < 320; x++) {
              if (!region.contains(Offset(x + 0.5, y + 0.5))) continue;
              final index = (y * 320 + x) * 4;
              final aA = a.getUint8(index + 3);
              final bA = b.getUint8(index + 3);
              if ((aA - bA).abs() > 8 ||
                  (aA > 8 || bA > 8) &&
                      ((a.getUint8(index) - b.getUint8(index)).abs() > 8 ||
                          (a.getUint8(index + 1) - b.getUint8(index + 1))
                                  .abs() >
                              8 ||
                          (a.getUint8(index + 2) - b.getUint8(index + 2))
                                  .abs() >
                              8)) {
                count++;
              }
            }
          }
          return count;
        }

        // The boss body paints identically in the base frame and in every
        // twin (same sprite, same rect), so body/background ink cannot be
        // attributed to a varied element: predicateAttribution counts only
        // pixels where the BASE fires the predicate AND the twin — identical
        // except for the one varied element — does not. A missing element
        // collapses its attribution to 0; body pixels that fire the
        // predicate fire in both frames and contribute nothing.
        int predicateAttribution(
          ByteData control,
          Rect region,
          bool Function(ByteData, int) pred,
        ) {
          var count = 0;
          for (var y = 0; y < 568; y++) {
            for (var x = 0; x < 320; x++) {
              if (!region.contains(Offset(x + 0.5, y + 0.5))) continue;
              final index = (y * 320 + x) * 4;
              if (pred(baseData, index) && !pred(control, index)) count++;
            }
          }
          return count;
        }

        int alphaCountIn(ByteData data, Rect slot) => predPixels(
          data,
          slot,
          (data, index) => data.getUint8(index + 3) >= 100,
        ).length;

        // 1. LABEL GLYPHS: white ink inside the label band, proven by the
        // same-geometry diff against the blank-name twin (both through
        // EnemyComponent.render — if the component stops drawing the
        // overlay, both lose the label and the diff collapses).
        final glyphAttribution = predicateAttribution(
          blankData,
          labelBand,
          isGlyph,
        );
        expect(
          glyphAttribution,
          greaterThan(10),
          reason:
              'the boss name must paint glyph ink inside the viewport below '
              'the floor: $glyphAttribution pixels fire the glyph predicate '
              'in the live frame but NOT in the blank-name twin (identical '
              'plate geometry, body and background) — ink uniquely '
              'attributable to the label. Scope: this harness loads the '
              'real fonts (loadRealFonts) and the predicate counts painted '
              'glyph pixels, but letterform legibility at the rendered size '
              'stays owned by the independent visual review, not by this '
              'pixel count',
        );
        final glyphDiff = diffCount(baseData, blankData, labelBand);
        expect(
          glyphDiff,
          greaterThan(10),
          reason:
              'the label ink is proven by the same-geometry diff against '
              'the blank-name twin, both rendered through '
              'EnemyComponent.render ($glyphDiff px differ) — a component '
              'that stopped drawing the overlay loses both frames\' ink '
              'together and collapses this to 0',
        );

        // 2. EACH ACTUAL BADGE, in its own slot, independently — plus ATLAS
        // IDENTIFICATION (round-6): the manual badge-stack raster
        // (background + atlas sprite + stroke, the exact production paint
        // sequence over the exact body paint) must match the live frame
        // PIXEL-EXACTLY in the slot only for that slot's own atlas sprite.
        // This independently identifies the shielded/armored atlas sprites —
        // the round-5 slot diffs could not (they count background/stroke/
        // re-centering and cannot tell which sprite painted).
        Future<int> slotIdentityMatches(
          GameTowerVarietySprite sprite,
          Rect slotScreen,
        ) async {
          final rectBoard = Rect.fromLTWH(
            (slotScreen.left -
                    translation.dx -
                    (boss.position.x - boss.radius) * scale) /
                scale,
            (slotScreen.top -
                    translation.dy -
                    (boss.position.y - boss.radius) * scale) /
                scale,
            slotScreen.width / scale,
            slotScreen.height / scale,
          );
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder)
            ..translate(
              translation.dx + (boss.position.x - boss.radius) * scale,
              translation.dy + (boss.position.y - boss.radius) * scale,
            )
            ..scale(scale);
          // What lies beneath the translucent badge, by the component's own
          // calls.
          boss
            ..renderLaneMarks(canvas)
            ..renderUpright(canvas);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rectBoard,
              Radius.circular(layout.badgeCornerRadius),
            ),
            Paint()..color = const Color(0xD9141B2B),
          );
          boss.towerVarietySheet!
              .sprite(sprite)
              .render(
                canvas,
                position: Vector2(rectBoard.left, rectBoard.top),
                size: Vector2.all(rectBoard.width),
              );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rectBoard,
              Radius.circular(layout.badgeCornerRadius),
            ),
            Paint()
              ..color = const Color(0xCCFFFFFF)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(320, 568);
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          picture.dispose();
          var total = 0;
          var same = 0;
          for (var y = 0; y < 568; y++) {
            for (var x = 0; x < 320; x++) {
              if (!slotScreen.contains(Offset(x + 0.5, y + 0.5))) continue;
              total++;
              final index = (y * 320 + x) * 4;
              var equal = true;
              for (var c = 0; c < 4; c++) {
                if (data!.getUint8(index + c) != baseData.getUint8(index + c)) {
                  equal = false;
                  break;
                }
              }
              if (equal) same++;
            }
          }
          return same * 1000 + total;
        }

        final leftTotal = await tester.runAsync(
          () => slotIdentityMatches(
            GameTowerVarietySprite.shieldIndicator,
            leftSlot,
          ),
        );
        final leftExact = leftTotal! ~/ 1000;
        final leftPixels = leftTotal % 1000;
        expect(
          leftExact,
          greaterThanOrEqualTo((leftPixels * 2 / 3).ceil()),
          reason:
              'the LEFT slot must be the SHIELDED atlas indicator: the '
              'production badge paint sequence must reproduce at least '
              'two-thirds of the compact fractional-AA slot pixels exactly '
              '($leftExact of $leftPixels) — a swapped, shifted or fallback '
              'badge fails this identity',
        );
        final rightTotal = await tester.runAsync(
          () => slotIdentityMatches(
            GameTowerVarietySprite.armorIndicator,
            rightSlot,
          ),
        );
        final rightExact = rightTotal! ~/ 1000;
        final rightPixels = rightTotal % 1000;
        expect(
          rightExact,
          greaterThanOrEqualTo((rightPixels * 2 / 3).ceil()),
          reason:
              'the RIGHT slot must be the ARMORED atlas indicator: the '
              'production badge paint sequence must reproduce at least '
              'two-thirds of the compact fractional-AA slot pixels exactly '
              '($rightExact of $rightPixels)',
        );
        // Negative identity controls: the WRONG atlas sprite must not
        // reproduce the slot (the sprites are similar small icons — the
        // full-slot exact identity is what separates them).
        final wrongSpriteLeft = await tester.runAsync(
          () => slotIdentityMatches(
            GameTowerVarietySprite.armorIndicator,
            leftSlot,
          ),
        );
        expect(
          wrongSpriteLeft! ~/ 1000,
          lessThan(leftExact),
          reason:
              'control: the ARMORED sprite must not reproduce the LEFT '
              'slot (${wrongSpriteLeft ~/ 1000} of '
              '${wrongSpriteLeft % 1000} pixels coincide) — the identity '
              'check above must distinguish the two atlas sprites',
        );
        final wrongSpriteRight = await tester.runAsync(
          () => slotIdentityMatches(
            GameTowerVarietySprite.shieldIndicator,
            rightSlot,
          ),
        );
        expect(
          wrongSpriteRight! ~/ 1000,
          lessThan(rightExact),
          reason:
              'control: the SHIELDED sprite must not reproduce the RIGHT '
              'slot (${wrongSpriteRight ~/ 1000} of '
              '${wrongSpriteRight % 1000} pixels coincide)',
        );

        // Differential state controls through the component path:
        expect(
          alphaCountIn(baseData, leftSlot),
          greaterThan(4),
          reason:
              'the LEFT badge slot must be painted '
              '(${alphaCountIn(baseData, leftSlot)} px)',
        );
        expect(
          alphaCountIn(baseData, rightSlot),
          greaterThan(4),
          reason:
              'the RIGHT badge slot must be painted '
              '(${alphaCountIn(baseData, rightSlot)} px)',
        );
        final dropArmoredLeft = diffCount(baseData, dropArmoredData, leftSlot);
        expect(
          dropArmoredLeft,
          0,
          reason:
              'invariance: dropping ARMORED from the twin\'s traits (same '
              '2-badge row, same bars) must leave the LEFT slot untouched '
              '($dropArmoredLeft px differ) — the shielded badge\'s ink is '
              'stable across the badge-list change',
        );
        final dropArmoredRight = diffCount(
          baseData,
          dropArmoredData,
          rightSlot,
        );
        expect(
          dropArmoredRight,
          greaterThan(0),
          reason:
              'ARMORED badge proven independently: dropping it from the '
              'twin\'s traits (geometry unchanged — heavy takes the slot) '
              'changes the RIGHT slot\'s ink ($dropArmoredRight px differ). '
              'The slot is only ~2-3 screen px at this compact scale '
              '(measured $dropArmoredRight px — the same 4 px round-5 '
              'measured for this slot): both renders share identical '
              'geometry and deterministic rasterization through the '
              'component path, so every differing pixel is armored-vs-heavy '
              'ink and 0 would mean the armored badge never painted',
        );
        final corrodedLeft = diffCount(baseData, corrodedData, leftSlot);
        final corrodedRight = diffCount(baseData, corrodedData, rightSlot);
        expect(
          corrodedLeft,
          greaterThan(0),
          reason:
              'SHIELDED slot tracks the badge LIST: the corroded twin '
              'renders [corroded, shielded] (cap 2) — the left slot\'s '
              'sprite changes ($corrodedLeft px differ at this ~2-3 screen '
              'px slot; deterministic rasterization makes every differing '
              'pixel shield-vs-corrode sprite ink) even though the '
              'shielded badge itself is unchanged in kind',
        );
        expect(
          corrodedRight,
          greaterThan(0),
          reason:
              'the corroded twin truncates ARMORED off the cap — the right '
              'slot changes to the shielded sprite ($corrodedRight px '
              'differ)',
        );
        final fallbackLeft = diffCount(baseData, fallbackData, leftSlot);
        final fallbackRight = diffCount(baseData, fallbackData, rightSlot);
        expect(
          fallbackLeft,
          greaterThan(0),
          reason:
              'the shielded badge renders the SHEET sprite: the sheet-less '
              'twin\'s fallback paint differs in its slot ($fallbackLeft '
              'px at the strict threshold) — both frames share identical '
              'geometry and deterministic rasterization through the '
              'component path, so every differing pixel is '
              'sheet-vs-fallback ink',
        );
        expect(
          fallbackRight,
          greaterThan(0),
          reason:
              'the armored badge renders the SHEET sprite, not the pale '
              'fallback circle (sheet-less twin diff $fallbackRight px in '
              'the right slot)',
        );

        // 3. HEALTH FILL: zero-ratio twin collapses only the fill.
        final healthAttribution = predicateAttribution(
          emptyHealthData,
          healthBand,
          isHealthFill,
        );
        expect(
          healthAttribution,
          greaterThan(2),
          reason:
              'the health bar fill must be visible under the clamped label: '
              '$healthAttribution pixels fire the fill predicate in the '
              'live frame but NOT in the zero-health twin (identical bar '
              'geometry and body) — ink uniquely attributable to the '
              'health fill',
        );
        final healthTwinDiff = diffCount(baseData, emptyHealthData, healthBand);
        expect(
          healthTwinDiff,
          greaterThan(2),
          reason:
              'the health fill is proven by the same-geometry zero-health '
              'twin diff ($healthTwinDiff px differ in the band)',
        );

        // 4. SHIELD BAR: strictly below the badge band, same proof shape.
        final shieldAttribution = predicateAttribution(
          emptyShieldData,
          shieldBand,
          isShieldBlue,
        );
        expect(
          shieldAttribution,
          greaterThan(2),
          reason:
              'the shield BAR must be visible strictly below the badge '
              'band: $shieldAttribution pixels fire the blue predicate in '
              'the live frame but NOT in the zero-shield twin (maxShield '
              'unchanged so bar geometry is identical) — ink uniquely '
              'attributable to the shield bar, never to the badge sprite '
              'above, the boss body or fallback paint',
        );
        final shieldTwinDiff = diffCount(baseData, emptyShieldData, shieldBand);
        expect(
          shieldTwinDiff,
          greaterThan(2),
          reason:
              'the shield ink is proven by the same-geometry zero-shield '
              'twin diff ($shieldTwinDiff px differ in the band)',
        );
      }

      await expectLiveGameBossPlacement(boss, collapsedViewport);
      final collapsedFrame = await tester.runAsync(renderFrame);
      await expectReadable(collapsedFrame!, collapsedViewport);

      // The REAL viewport change: expand the chip mid-wave through the
      // chrome's own control; the game's production wiring re-floors the
      // SAME live boss.
      await tester.tap(
        find.byKey(const ValueKey('acquired-modules-collapsed')),
      );
      await tester.pump();
      await tester.pump();
      final expandedViewport = reportedViewport!;
      expect(
        expandedViewport.top,
        greaterThan(collapsedViewport.top),
        reason: 'the expanded Modules panel must lower the real floor',
      );
      final bossAfter = game.children.whereType<EnemyComponent>().singleWhere(
        (enemy) => enemy.stats is BossDefinition,
      );
      expect(
        identical(bossAfter, boss),
        isTrue,
        reason:
            'the readability proof must run the SAME live enemy across '
            'the viewport change, not a second constructed boss',
      );
      expect(bossAfter.screenViewport, expandedViewport);
      await expectLiveGameBossPlacement(bossAfter, expandedViewport);
      final expandedFrame = await tester.runAsync(renderFrame);
      await expectReadable(expandedFrame!, expandedViewport);
    },
  );
  group('squad launch persistence (HPA-922 task 6)', () {
    Future<void> openBriefing(
      WidgetTester tester, {
      String stageId = 'outpost-alpha',
    }) => openStageBriefingFromMap(tester, stageId: stageId);

    /// Toggles [member] inside the briefing's local draft via the picker's
    /// row — exactly what the draft-edit affordance renders as a tap.
    Future<void> pickSquadMember(WidgetTester tester, Character member) async {
      final pick = find.byKey(ValueKey('briefing-squad-pick-${member.name}'));
      // EDIT toggles — only open the picker when it isn't already showing.
      if (!tester.any(pick)) {
        await tester.ensureVisible(
          find.byKey(const ValueKey('briefing-squad-edit')),
        );
        await tester.tap(find.byKey(const ValueKey('briefing-squad-edit')));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();
    }

    /// Taps a launch action, then fixed-pumps: a mounted game keeps a live
    /// ticker so pumpAndSettle can never be used after launch. The pumps
    /// settle the queued squad save, the one route pop and the single
    /// _startStage continuation.
    Future<void> launchFromBriefing(
      WidgetTester tester, {
      String actionLabel = 'Start Mission',
    }) async {
      await tester.tap(findOrionTooltip(actionLabel));
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    testWidgets(
      'mission launch writes the drafted squad once and the game reads '
      'committed state',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 2,
            Character.sayo: 3,
          },
          squad: const [Character.haruto, Character.mio],
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();

        await openBriefing(tester);
        await pickSquadMember(tester, Character.sayo);
        await launchFromBriefing(tester);

        // Exactly one write: the whole atomic CampaignSave carries the draft.
        expect(store.saveCalls, 1);
        expect(store.squad, [Character.haruto, Character.mio, Character.sayo]);
        expect(store.ownedLevels, const {
          Character.haruto: 1,
          Character.mio: 2,
          Character.sayo: 3,
        });
        // The squad-only write must not touch committed progress.
        expect(store.progress.bestResultsByStageId, isEmpty);

        // The launched game reads the committed result, in draft order.
        expect(game, isNotNull);
        expect(game!.snapshot.squadLevels.keys.toList(), [
          Character.haruto,
          Character.mio,
          Character.sayo,
        ]);
        expect(game!.snapshot.squadLevels[Character.sayo], 3);
      },
    );

    testWidgets('cancel writes nothing and keeps the committed squad', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        ownedLevels: const {
          Character.haruto: 1,
          Character.mio: 1,
          Character.sayo: 3,
        },
        squad: const [Character.haruto, Character.mio],
      );
      await tester.pumpWidget(testGamePage(progressStore: store));
      await tester.pumpAndSettle();

      await openBriefing(tester);
      await pickSquadMember(tester, Character.sayo);
      await tester.tap(findOrionTooltip('Dismiss'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 0);
      expect(store.squad, [Character.haruto, Character.mio]);
    });

    testWidgets('unchanged squad launch skips saving', (tester) async {
      final store = _TestCampaignProgressStore();
      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      await openBriefing(tester);
      await launchFromBriefing(tester);

      expect(store.saveCalls, 0);
      expect(game, isNotNull);
    });

    for (final (actionLabel, mode) in [
      ('Replay Mission', RunMode.mission),
      ('Endless', RunMode.endless),
    ]) {
      testWidgets('$actionLabel launch saves exactly once when squad changes', (
        tester,
      ) async {
        final store = _TestCampaignProgressStore(
          progress: _progressWithResults({OrionCampaign.stageOneId}),
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 1,
            Character.sayo: 3,
          },
          squad: CampaignSave.starterSquad,
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();

        await openBriefing(tester);
        await pickSquadMember(tester, Character.sayo);
        await launchFromBriefing(tester, actionLabel: actionLabel);

        expect(store.saveCalls, 1);
        expect(game, isNotNull);
        expect(game!.mode, mode);
        expect(game!.snapshot.squadLevels.keys.toList(), [
          ...CampaignSave.starterSquad,
          Character.sayo,
        ]);
      });
    }

    testWidgets(
      'an empty committed squad blocks launch until a member is picked',
      (tester) async {
        // A v4 profile can load with a fully-filtered empty squad; the
        // briefing must never launch it.
        final store = _TestCampaignProgressStore(squad: const []);
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();

        await openBriefing(tester);
        expect(
          find.text('Select at least one squad member to deploy.'),
          findsOneWidget,
        );
        await launchFromBriefing(tester);
        expect(store.saveCalls, 0);
        expect(game, isNull);
        expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);

        await pickSquadMember(tester, Character.mio);
        await launchFromBriefing(tester);
        expect(store.saveCalls, 1);
        expect(store.squad, [Character.mio]);
        expect(game, isNotNull);
      },
    );

    testWidgets(
      'a pending launch save keeps the sheet mounted and blocks re-entry',
      (tester) async {
        final store = _TestCampaignProgressStore(delaySaves: true);
        var created = 0;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (game) => created += 1,
          ),
        );
        await tester.pumpAndSettle();

        await openBriefing(tester);
        await pickSquadMember(tester, Character.mio);
        await tester.tap(findOrionTooltip('Start Mission'));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        // The save completer can be created during the tap's microtask drain,
        // before any frame rebuilds the dirty sheet.
        await tester.pump();

        // Mid-flight: the route is still up, the launch action is inert, and
        // a second tap must not enqueue another write.
        expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);
        expect(find.text('Saving squad…'), findsOneWidget);
        await tester.tap(findOrionTooltip('Start Mission'));
        await tester.tap(findOrionTooltip('Dismiss'));
        await tester.pump();
        expect(store.saveCompletions, hasLength(1));
        expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);

        // Real dismissal paths — system back, the barrier's maybePop (its
        // literal onDismiss body) and a downward sheet drag — are all vetoed
        // while the save is in flight.
        await tester.binding.handlePopRoute();
        await tester.pump();
        final sheetContext = tester.element(
          find.byKey(const ValueKey('stage-briefing')),
        );
        await Navigator.maybePop(sheetContext);
        await tester.pump();
        await tester.fling(
          findOrionTooltip('Dismiss'),
          const Offset(0, 300),
          1200,
        );
        // Fixed pumps: the pending launch save keeps the map's Deploy
        // spinner animating under the sheet, so pumpAndSettle can never
        // return while the write is in flight.
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(store.saveCompletions, hasLength(1));
        expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);
        expect(find.text('Saving squad…'), findsOneWidget);

        store.saveCompletions.single.complete();
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect(created, 1);
        expect(store.squad, [Character.haruto]);
      },
    );

    testWidgets(
      'a failed launch save reports inside the still-open sheet and retry '
      'saves once then launches once',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 1,
            Character.sayo: 4,
          },
          squad: const [Character.haruto, Character.mio],
          failOnSaveIndices: {0},
        );
        var created = 0;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (game) => created += 1,
          ),
        );
        await tester.pumpAndSettle();

        await openBriefing(tester);
        await pickSquadMember(tester, Character.sayo);
        await launchFromBriefing(tester);

        // Failed write: no navigation, no commit, draft preserved, retryable
        // feedback inside the modal.
        expect(store.saveCalls, 1);
        expect(created, 0);
        expect(store.squad, [Character.haruto, Character.mio]);
        expect(find.byKey(const ValueKey('stage-briefing')), findsOneWidget);
        expect(
          find.text(
            'Could not save squad changes — tap a launch action to retry.',
          ),
          findsOneWidget,
        );

        await launchFromBriefing(tester);
        expect(store.saveCalls, 2);
        expect(created, 1);
        expect(store.squad, [Character.haruto, Character.mio, Character.sayo]);
        expect(store.ownedLevels[Character.sayo], 4);
      },
    );

    testWidgets(
      'a reloaded page seeds the briefing with the committed squad order',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 2,
            Character.sayo: 3,
          },
          squad: const [Character.haruto, Character.mio],
        );
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();

        // Reorder to [mio, sayo, haruto] — drop/re-add pushes re-added
        // members to the end — then launch: one write.
        await openBriefing(tester);
        await pickSquadMember(tester, Character.haruto);
        await pickSquadMember(tester, Character.haruto);
        await pickSquadMember(tester, Character.sayo);
        await launchFromBriefing(tester);
        expect(store.squad, [Character.mio, Character.haruto, Character.sayo]);

        // "Remount": a fresh page over the same store must reload the saved
        // order — and non-default levels ride along untouched. An empty
        // tree between mounts forces a new element tree: pumpWidget reuses
        // the root element when the root widget type is unchanged.
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();
        await openBriefing(tester);
        final positions = <double>[];
        for (final member in const [
          Character.mio,
          Character.haruto,
          Character.sayo,
        ]) {
          final token = find.byKey(
            ValueKey('briefing-squad-token-${member.name}'),
          );
          await tester.ensureVisible(token);
          positions.add(tester.getRect(token).left);
        }
        expect(positions[0], lessThan(positions[1]));
        expect(positions[1], lessThan(positions[2]));

        // The remounted briefing carries the non-default persistent levels,
        // not starter 1s.
        for (final (member, level) in const [
          (Character.mio, 2),
          (Character.haruto, 1),
          (Character.sayo, 3),
        ]) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey('briefing-squad-token-${member.name}')),
              matching: find.text('Lv $level'),
            ),
            findsOneWidget,
            reason: member.name,
          );
        }
      },
    );

    testWidgets('reset restores the starter roster after a saved launch', (
      tester,
    ) async {
      final store = _TestCampaignProgressStore(
        ownedLevels: const {
          Character.haruto: 1,
          Character.mio: 2,
          Character.sayo: 4,
        },
        squad: const [Character.sayo],
      );
      OrionDefenseGame? game;
      var gameIndex = 0;
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) {
            game = created;
            gameIndex += 1;
          },
        ),
      );
      await tester.pumpAndSettle();

      // A real saved launch first: the drafted subset order and non-default
      // levels reach both the store and the mounted game.
      await openBriefing(tester);
      await pickSquadMember(tester, Character.mio);
      await launchFromBriefing(tester);
      expect(store.saveCalls, 1);
      expect(store.squad, [Character.sayo, Character.mio]);
      expect(game, isNotNull);
      expect(gameIndex, 1);
      expect(game!.snapshot.squadLevels.keys.toList(), [
        Character.sayo,
        Character.mio,
      ]);
      expect(game!.snapshot.squadLevels.values.toList(), [4, 2]);

      // Back to the map, then reset — the page and store revert together.
      game!.returnToMap();
      await tester.pumpAndSettle();
      await openResetCampaignDialog(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Reset'));
      await tester.pumpAndSettle();

      expect(store.resetCalls, 1);
      expect(store.ownedLevels, CampaignSave.starterOwnedLevels);
      expect(store.squad, CampaignSave.starterSquad);

      // The live page already reflects the starters: its next briefing seeds
      // the starter draft in starter order — the sayo token is gone.
      await openBriefing(tester);
      expect(
        find.byKey(const ValueKey('briefing-squad-token-haruto')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('briefing-squad-token-mio')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('briefing-squad-token-sayo')),
        findsNothing,
      );

      // And the next launched game deploys the starter roster at level 1.
      await launchFromBriefing(tester);
      expect(gameIndex, 2);
      expect(game!.snapshot.squadLevels, {
        Character.haruto: 1,
        Character.mio: 1,
      });
    });

    testWidgets(
      'squad and victory writes compose on the committed aggregate and '
      'keep the wallet',
      (tester) async {
        const victory = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 2,
            Character.sayo: 3,
          },
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
          delaySaves: true,
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();

        // Write A: the launch-time squad draft commits through the queue.
        await openBriefing(tester);
        await pickSquadMember(tester, Character.sayo);
        await tester.tap(findOrionTooltip('Start Mission'));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        store.saveCompletions[0].complete();
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        expect(game, isNotNull);
        expect(store.squad, [Character.haruto, Character.mio, Character.sayo]);

        // Write B: the victory result composes on write A's committed
        // payload — squad and wallet ride through; nothing is rebuilt to
        // zero (HPA-923 task 2).
        await publishVictory(tester, game!, gold: 0, result: victory);
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        store.saveCompletions[1].complete();
        await tester.pumpAndSettle();

        expect(find.text('Saved.'), findsOneWidget);
        expect(store.progress.resultFor('outpost-alpha'), victory);
        expect(store.squad, [Character.haruto, Character.mio, Character.sayo]);
        expect(store.ownedLevels[Character.sayo], 3);
        // Task 3: the first-clear Gold award (1050) credits on top of the
        // wallet that write A carried through the queue.
        expect(store.scrip, 1550);

        // The composed aggregate is what a restarted page would reload.
        final reloaded = await store.load();
        expect(reloaded.scrip, 1550);
        expect(reloaded.squad, [
          Character.haruto,
          Character.mio,
          Character.sayo,
        ]);
        expect(reloaded.progress.resultFor('outpost-alpha'), victory);
      },
    );

    testWidgets(
      'a failed squad write leaves committed Scrip and roster out of every '
      'view',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 2,
            Character.sayo: 3,
          },
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
          failOnSaveIndices: {0},
        );
        await tester.pumpWidget(testGamePage(progressStore: store));
        await tester.pumpAndSettle();

        await openBriefing(tester);
        await pickSquadMember(tester, Character.sayo);
        await launchFromBriefing(tester);

        // Failed write: nothing committed — wallet, roster and squad stay
        // put and the still-open sheet reports the retryable failure.
        expect(store.saveCalls, 1);
        expect(store.scrip, 500);
        expect(store.squad, [Character.haruto, Character.mio]);
        expect(
          find.text(
            'Could not save squad changes — tap a launch action to retry.',
          ),
          findsOneWidget,
        );

        // Views read the committed aggregate only: Camp still shows sayo
        // owned at Lv 3 but never shows its squad marker.
        await tester.tap(findOrionTooltip('Dismiss'));
        await tester.pumpAndSettle();
        await tester.tap(findOrionTooltip('Camp'));
        await tester.pumpAndSettle();

        final sayoCard = find.byKey(const ValueKey('camp-card-sayo'));
        expect(sayoCard, findsOneWidget);
        expect(
          find.descendant(of: sayoCard, matching: find.text('Lv 3')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sayoCard,
            matching: find.byKey(const ValueKey('camp-card-squad-sayo')),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('camp-card-mio')),
            matching: find.byKey(const ValueKey('camp-card-squad-mio')),
          ),
          findsOneWidget,
        );

        final reloaded = await store.load();
        expect(reloaded.scrip, 500);
        expect(reloaded.squad, [Character.haruto, Character.mio]);
      },
    );

    testWidgets(
      'a committed squad write updates Camp without a separate projection',
      (tester) async {
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 2,
            Character.sayo: 3,
          },
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();

        await openBriefing(tester);
        await pickSquadMember(tester, Character.sayo);
        await launchFromBriefing(tester);
        expect(game, isNotNull);
        // The squad-only write carries the wallet through untouched.
        expect(store.scrip, 500);

        // One aggregate assignment refreshes every view: back on the map,
        // Camp already tags the newly committed member — no projection
        // setter ran between the commit and this build.
        game!.returnToMap();
        await tester.pumpAndSettle();
        await tester.tap(findOrionTooltip('Camp'));
        await tester.pumpAndSettle();

        final sayoCard = find.byKey(const ValueKey('camp-card-sayo'));
        expect(
          find.descendant(
            of: sayoCard,
            matching: find.byKey(const ValueKey('camp-card-squad-sayo')),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sayoCard, matching: find.text('Lv 3')),
          findsOneWidget,
        );
      },
    );

    testWidgets('a failed victory write keeps the uncommitted win out of the '
        'following squad save and every view', (tester) async {
      const victory = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
      final store = _TestCampaignProgressStore(
        ownedLevels: const {
          Character.haruto: 1,
          Character.mio: 2,
          Character.sayo: 3,
        },
        squad: const [Character.haruto, Character.mio],
        scrip: 500,
        failOnSaveIndices: {0},
      );
      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          onGameCreated: (created) => game = created,
        ),
      );
      await tester.pumpAndSettle();

      // Launch with the committed squad — no squad write — then win:
      // write index 0 is the victory save, and it fails.
      await startStageFromBriefing(tester);
      await publishVictory(tester, game!, gold: 0, result: victory);
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(find.text('Save failed — progress unchanged.'), findsOneWidget);
      expect(store.progress.resultFor('outpost-alpha'), isNull);
      expect(store.scrip, 500);

      // The failed write offered exit; committed progress still locks
      // Frozen Rail Yard — the uncommitted win never advanced the aggregate.
      // Selecting the locked node shows the lock reason on Deploy instead
      // of the old "is locked" breadcrumb.
      await tester.tap(findOrionTooltip('Patrol Map (Unsaved)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sector-stage-nebula-relay')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('map-selected-panel')), findsOneWidget);
      expect(find.text('Frozen Rail Yard is locked.'), findsNothing);
      expect(find.text('Clear Ember Road to unlock'), findsOneWidget);
      expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);

      // The next write — the launch-time squad draft — must compose on
      // the committed aggregate: the squad delta lands WITHOUT the failed
      // victory resurrecting inside its payload.
      await openBriefing(tester);
      await pickSquadMember(tester, Character.sayo);
      await launchFromBriefing(tester);

      expect(store.saveCalls, 2);
      expect(store.squad, [Character.haruto, Character.mio, Character.sayo]);
      expect(store.progress.resultFor('outpost-alpha'), isNull);
      expect(store.ownedLevels, {
        Character.haruto: 1,
        Character.mio: 2,
        Character.sayo: 3,
      });
      expect(store.scrip, 500);
      // The relaunched run deploys the committed roster write 2 committed.
      expect(game!.snapshot.squadLevels, {
        Character.haruto: 1,
        Character.mio: 2,
        Character.sayo: 3,
      });

      // Reload sees exactly what the committed aggregate holds.
      final reloaded = await store.load();
      expect(reloaded.scrip, 500);
      expect(reloaded.squad, [Character.haruto, Character.mio, Character.sayo]);
      expect(reloaded.progress.resultFor('outpost-alpha'), isNull);
    });

    testWidgets(
      'a failed squad write after a committed victory keeps the win and '
      'wallet, and the retry composes on the committed aggregate',
      (tester) async {
        const victory = StageResult(medal: StageMedal.gold, bestBaseHealth: 20);
        final store = _TestCampaignProgressStore(
          ownedLevels: const {
            Character.haruto: 1,
            Character.mio: 2,
            Character.sayo: 3,
          },
          squad: const [Character.haruto, Character.mio],
          scrip: 500,
          failOnSaveIndices: {1},
        );
        OrionDefenseGame? game;
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (created) => game = created,
          ),
        );
        await tester.pumpAndSettle();

        await startStageFromBriefing(tester);
        await publishVictory(tester, game!, gold: 0, result: victory);
        await tester.pumpAndSettle();

        // Write 1 committed: win, squad and wallet are all on disk — the
        // first-clear Gold award (1050) credited on top of the seeded 500.
        expect(find.text('Saved.'), findsOneWidget);
        expect(store.saveCalls, 1);
        expect(store.progress.resultFor('outpost-alpha'), victory);
        expect(store.scrip, 1550);

        await tester.tap(findOrionTooltip('Patrol Map').last);
        await tester.pumpAndSettle();

        // Write 2 — the squad draft — fails: nothing from it may advance.
        // The committed aggregate still carries write 1's win and wallet.
        // Alpha is cleared now, so the launch action reads Replay Mission.
        await openBriefing(tester);
        await pickSquadMember(tester, Character.sayo);
        await launchFromBriefing(tester, actionLabel: 'Replay Mission');

        expect(store.saveCalls, 2);
        expect(
          find.text(
            'Could not save squad changes — tap a launch action to retry.',
          ),
          findsOneWidget,
        );
        expect(store.squad, [Character.haruto, Character.mio]);
        expect(store.progress.resultFor('outpost-alpha'), victory);
        expect(store.scrip, 1550);

        // The retry builds a fresh payload on the committed aggregate: the
        // draft squad lands with write 1's result still riding along.
        await launchFromBriefing(tester, actionLabel: 'Replay Mission');

        expect(store.saveCalls, 3);
        expect(store.squad, [Character.haruto, Character.mio, Character.sayo]);
        expect(store.progress.resultFor('outpost-alpha'), victory);
        expect(store.ownedLevels, {
          Character.haruto: 1,
          Character.mio: 2,
          Character.sayo: 3,
        });
        expect(store.scrip, 1550);
        expect(game!.snapshot.squadLevels, {
          Character.haruto: 1,
          Character.mio: 2,
          Character.sayo: 3,
        });

        // Reload sees exactly the last committed aggregate.
        final reloaded = await store.load();
        expect(reloaded.scrip, 1550);
        expect(reloaded.progress.resultFor('outpost-alpha'), victory);
        expect(reloaded.squad, [
          Character.haruto,
          Character.mio,
          Character.sayo,
        ]);
      },
    );

    group('transaction cues are best effort (HPA-926)', () {
      // The best-effort guard debugPrints a failing cue by design. Capture
      // only that expected line — asserting it proves the guard logged —
      // and forward every other message to the real debugPrint. The swap
      // must be undone before the test body returns (finally, so error
      // paths restore too): the test binding verifies the foundation debug
      // variables right after the body, before addTearDown callbacks run.
      Future<void> captureCueFailurePrints(
        Future<void> Function(List<String> failures) body,
      ) async {
        final failures = <String>[];
        final original = debugPrint;
        debugPrint = (String? message, {int? wrapWidth}) {
          if (message != null &&
              message.startsWith('OrionGamePage: feedback cue failed:')) {
            failures.add(message);
            return;
          }
          original(message, wrapWidth: wrapWidth);
        };
        try {
          await body(failures);
        } finally {
          debugPrint = original;
        }
      }

      testWidgets('a throwing launch cue still commits and reveals the pack', (
        tester,
      ) async {
        await captureCueFailurePrints((cueFailures) async {
          final store = _TestCampaignProgressStore(scrip: 1240);
          final feedback = _CueCountingFeedback(throwOn: 'flareLaunched');
          await tester.pumpWidget(
            testGamePage(
              progressStore: store,
              flareRandom: _ScriptedRandom([6740, 0]),
              gameFeedback: feedback,
            ),
          );
          await tester.pumpAndSettle();
          await openFlare(tester);

          await tester.tap(fireButton(1));
          await tester.pumpAndSettle();

          // The throw happened after the payload validated (attempt counted);
          // the purchase still charged, saved and revealed — not rejected.
          expect(feedback.flareLaunchedCalls, 1);
          expect(store.saveCalls, 1);
          expect(store.scrip, 1140);
          expect(store.ownedLevels[Character.sayo], 1);
          expect(find.text('1 FLARE FIRED'), findsOneWidget);
          expect(feedback.recruitRevealedNormalCalls, 1);
          expect(find.text('Could not fire flare.'), findsNothing);
          expect(find.text('Could not save campaign progress.'), findsNothing);
          // The guard logged the contained throw, exactly once.
          expect(cueFailures, hasLength(1));
          expect(
            cueFailures.single,
            contains('flareLaunched feedback cue failed'),
          );
        });
      });

      testWidgets('a throwing reveal cue cannot turn a commit into a failure', (
        tester,
      ) async {
        await captureCueFailurePrints((cueFailures) async {
          final store = _TestCampaignProgressStore(
            scrip: 1240,
            delaySaves: true,
          );
          final feedback = _CueCountingFeedback(throwOn: 'recruitRevealed');
          await tester.pumpWidget(
            testGamePage(
              progressStore: store,
              flareRandom: _ScriptedRandom([6740, 0]),
              gameFeedback: feedback,
            ),
          );
          await tester.pumpAndSettle();
          await openFlare(tester);

          await tester.tap(fireButton(1));
          await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
          store.saveCompletions[0].complete();
          await tester.pumpAndSettle();

          // The commit already reached disk and published its result: the
          // synchronous throw from the cue must not report a persistence
          // failure or un-charge the pack.
          expect(feedback.recruitRevealedCalls, 1);
          expect(store.saveCalls, 1);
          expect(store.scrip, 1140);
          expect(store.ownedLevels[Character.sayo], 1);
          expect(find.text('1 FLARE FIRED'), findsOneWidget);
          expect(find.text('Could not save campaign progress.'), findsNothing);
          expect(cueFailures, hasLength(1));
          expect(
            cueFailures.single,
            contains('recruitRevealed feedback cue failed'),
          );
        });
      });

      testWidgets('a throwing level cue leaves the purchase committed', (
        tester,
      ) async {
        await captureCueFailurePrints((cueFailures) async {
          final store = _TestCampaignProgressStore(
            ownedLevels: const {Character.haruto: 4, Character.mio: 1},
            squad: const [Character.haruto, Character.mio],
            scrip: 500,
          );
          final feedback = _CueCountingFeedback(throwOn: 'characterLeveledUp');
          await tester.pumpWidget(
            testGamePage(progressStore: store, gameFeedback: feedback),
          );
          await tester.pumpAndSettle();
          await openSheet(tester, Character.haruto);

          await tester.tap(find.byKey(const ValueKey('level-up-button')));
          await tester.pumpAndSettle();

          expect(feedback.characterLeveledUpCalls, 1);
          expect(store.saveCalls, 1);
          expect(store.ownedLevels[Character.haruto], 5);
          expect(store.scrip, 320);
          expect(
            campGainRowLabel(tester),
            expectedCampGainLabel(Character.haruto, 5),
          );
          expect(find.text('Could not save campaign progress.'), findsNothing);
          expect(cueFailures, hasLength(1));
          expect(
            cueFailures.single,
            contains('characterLeveledUp feedback cue failed'),
          );
        });
      });

      testWidgets('a throwing award cue keeps the committed payout', (
        tester,
      ) async {
        await captureCueFailurePrints((cueFailures) async {
          final store = _TestCampaignProgressStore(
            progress: _progressWithResults({'outpost-alpha'}),
            scrip: 300,
          );
          final feedback = _CueCountingFeedback(throwOn: 'scripGained');
          OrionDefenseGame? game;
          await tester.pumpWidget(
            testGamePage(
              progressStore: store,
              onGameCreated: (created) => game = created,
              gameFeedback: feedback,
            ),
          );
          await tester.pumpAndSettle();
          await startStageFromBriefing(tester, actionLabel: 'Replay Mission');

          await publishVictory(
            tester,
            game!,
            gold: 0,
            result: const StageResult(
              medal: StageMedal.gold,
              bestBaseHealth: 20,
            ),
          );
          await tester.pumpAndSettle();

          // The win write committed and credited the 150 replay award; the
          // cue throw must not flip the report into a save failure.
          // (The unchanged starter squad queues no launch write.)
          expect(feedback.scripGainedCalls, 1);
          expect(store.saveCalls, 1);
          expect(store.scrip, 450);
          expect(find.text('Saved.'), findsOneWidget);
          expect(find.text('Save failed — progress unchanged.'), findsNothing);
          expect(findOrionTooltip('Retry Save'), findsNothing);
          // The throw also cannot corrupt or skip persistence: the result
          // on disk is the expected new replay result, not the seeded one.
          expect(
            store.progress.resultFor('outpost-alpha'),
            const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
          );
          expect(cueFailures, hasLength(1));
          expect(
            cueFailures.single,
            contains('scripGained feedback cue failed'),
          );
        });
      });
    });
  });

  group('battle-gold member levels (HPA-1174)', () {
    /// Launches Ember Road with a salvage-cleared profile (180 starting
    /// gold), deploys both starters and clears waves 1-3 through the real
    /// game loop for purchase gold. The wave-2 draft takes the scripted
    /// Salvage Module, so post-wave gold is deterministic.
    Future<OrionDefenseGame> launchGoldRichBattle(
      WidgetTester tester, {
      required _TestCampaignProgressStore store,
      GameFeedback? feedback,
      FeedbackPreferencesStore? feedbackPreferencesStore,
      bool deployMio = true,
      bool playWaves = true,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts);
      await _warmGameImages(tester, squad: CampaignSave.starterSquad);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });
      OrionDefenseGame? game;
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          gameFeedback: feedback ?? const NoOpGameFeedback(),
          feedbackPreferencesStore: feedbackPreferencesStore,
          moduleOfferPicker: _ScriptedModuleOfferPicker(const [
            [
              RunModuleId.emergencySalvage,
              RunModuleId.heavyCaliber,
              RunModuleId.overclockRelay,
            ],
          ]),
          onGameCreated: (value) => game = value,
        ),
      );
      await tester.pumpAndSettle();
      // The seeded squad matches the briefing draft, so launch queues no
      // squad write — the stage mounts after the pop animation.
      await startStageFromBriefing(tester);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final mounted = game!;
      mounted.handleBoardTap(mounted.boardCellCenter(const GridPosition(0, 0)));
      mounted.placeTower(Character.haruto);
      if (deployMio) {
        mounted.handleBoardTap(
          mounted.boardCellCenter(const GridPosition(0, 2)),
        );
        mounted.placeTower(Character.mio);
      }
      await tester.pump();
      await tester.pump();
      if (playWaves) {
        for (var wave = 1; wave <= 3; wave++) {
          mounted.startWave();
          expect(mounted.snapshot.phase, GamePhase.wave);
          await advanceUntil(
            tester,
            mounted,
            (snapshot) => snapshot.phase == GamePhase.build,
          );
          final offer = mounted.snapshot.pendingRunModuleOffer;
          if (offer != null) {
            mounted.selectRunModule(offer.offerId, offer.moduleIds.first);
            await tester.pump();
          }
        }
      }
      expect(mounted.snapshot.phase, GamePhase.build);
      return mounted;
    }

    _TestCampaignProgressStore battleStore({
      Set<int> failOnSaveIndices = const {},
    }) => _TestCampaignProgressStore(
      progress: CampaignProgress(
        bestResultsByStageId: const {
          'salvage-rift': StageResult(
            medal: StageMedal.clear,
            bestBaseHealth: 20,
          ),
        },
      ),
      ownedLevels: const {Character.haruto: 1, Character.mio: 1},
      squad: const [Character.haruto, Character.mio],
      failOnSaveIndices: failOnSaveIndices,
      delaySaves: true,
    );

    /// Selects Haruto's deployed tower through the real board tap path and
    /// pumps the chrome rebuild.
    Future<PlacedTower> selectHaruto(
      WidgetTester tester,
      OrionDefenseGame game,
    ) async {
      game.handleBoardTap(game.boardCellCenter(const GridPosition(0, 0)));
      await tester.pump();
      await tester.pump();
      final selected = game.snapshot.selectedTower!;
      expect(selected.character, Character.haruto);
      return selected;
    }

    String savedToast(String member, int level) =>
        '$member LV $level \u00b7 saved to your roster';

    testWidgets(
      'radial and inspector purchases persist with HUD, dock and saved toast',
      (tester) async {
        final store = battleStore();
        final feedback = _CueCountingFeedback(throwOn: 'characterLeveledUp');
        final game = await launchGoldRichBattle(
          tester,
          store: store,
          feedback: feedback,
        );
        final goldAfterWaves = game.snapshot.gold;
        final selected = await selectHaruto(tester, game);
        final damageBefore = game.snapshot.selectedTowerStats!.damage;

        // Radial LV+ debits gold and levels the member at once.
        await tester.tap(findOrionTooltip('LV+ 100'));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        await tester.pump();
        await tester.pump();
        expect(game.snapshot.gold, goldAfterWaves - 100);
        expect(game.snapshot.squadLevels[Character.haruto], 2);
        expect(game.snapshot.selectedTower!.characterLevel, 2);
        expect(
          game.snapshot.selectedTowerStats!.damage,
          greaterThan(damageBefore),
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('mission-status-credits')),
            matching: find.text('${goldAfterWaves - 100}'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(MissionCommandDock),
            matching: find.text('LV.2'),
          ),
          findsWidgets,
        );
        // The write is queued but uncommitted: durable level unchanged and
        // no saved toast before the commit.
        expect(store.saveCalls, 1);
        expect(store.ownedLevels[Character.haruto], 1);
        expect(find.text(savedToast('Haruto', 2)), findsNothing);

        // The throwing cue must not prevent persistence.
        store.saveCompletions[0].complete();
        await tester.pump();
        await tester.pump();
        expect(store.ownedLevels[Character.haruto], 2);
        expect(store.scrip, 0);
        expect(feedback.characterLeveledUpCalls, 1);
        expect(find.text(savedToast('Haruto', 2)), findsOneWidget);

        // Inspector LV+ buys the next level through the open sheet; the
        // saved toast renders above the sheet, in view, without covering
        // controls — and only once.
        await tester.tap(findOrionTooltip('Inspect member'));
        await tester.pump();
        await tester.pump();
        expect(find.byType(TowerInspector), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const ValueKey('tower-level-up')),
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('tower-level-up')));
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        await tester.pump();
        await tester.pump();
        expect(game.snapshot.squadLevels[Character.haruto], 3);
        expect(store.saveCalls, 2);
        store.saveCompletions[1].complete();
        await tester.pump();
        await tester.pump();
        expect(store.ownedLevels[Character.haruto], 3);
        expect(store.ownedLevels[Character.mio], 1);
        expect(feedback.characterLeveledUpCalls, 2);
        expect(find.text(savedToast('Haruto', 3)), findsOneWidget);
        expect(find.text(savedToast('Haruto', 2)), findsNothing);
        expect(
          find.byKey(const ValueKey('command-toast')),
          findsOneWidget,
          reason: 'exactly one visible toast while the inspector is open',
        );
        final messageRect = tester.getRect(
          find.byKey(const ValueKey('command-toast')),
        );
        final sheetRect = tester.getRect(
          find.byKey(const ValueKey('tower-inspector')),
        );
        expect(messageRect.bottom, lessThanOrEqualTo(sheetRect.top));
        expect(sheetRect.top - messageRect.bottom, lessThanOrEqualTo(16));
        expect(messageRect.top, greaterThanOrEqualTo(0));
        expect(messageRect.bottom, lessThanOrEqualTo(844));
        final levelButtonRect = tester.getRect(
          find.byKey(const ValueKey('tower-level-up')),
        );
        expect(messageRect.overlaps(levelButtonRect), isFalse);
        expect(find.text('Lv.3 \u2022 Tier 1 (Direct Fire)'), findsOneWidget);
        expect(selected.id, game.snapshot.selectedTower!.id);
      },
    );

    testWidgets('a failed save keeps the battle level and warns in the sheet', (
      tester,
    ) async {
      final store = battleStore(failOnSaveIndices: {0});
      final feedback = _CueCountingFeedback();
      final game = await launchGoldRichBattle(
        tester,
        store: store,
        feedback: feedback,
        deployMio: false,
        playWaves: false,
      );
      await selectHaruto(tester, game);
      await tester.tap(findOrionTooltip('Inspect member'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tower-level-up')));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await tester.pump();
      await tester.pump();
      // Battle mutation applies at once; the durable write fails.
      expect(game.snapshot.squadLevels[Character.haruto], 2);
      store.saveCompletions[0].complete();
      await tester.pump();
      await tester.pump();
      expect(store.ownedLevels[Character.haruto], 1);
      expect(store.saveCalls, 1);
      // The cue plays once the purchase is queued — it celebrates the
      // immediate battle mutation, not the commit — while the failure
      // surfaces as the danger toast below.
      expect(feedback.characterLeveledUpCalls, 1);
      // Danger toast stays visible with the inspector still open; no
      // false saved message.
      expect(find.byType(TowerInspector), findsOneWidget);
      expect(find.text('Could not save campaign progress.'), findsOneWidget);
      expect(find.text(savedToast('Haruto', 2)), findsNothing);
    });

    testWidgets('an endless save cannot clear a warning for an unsaved level', (
      tester,
    ) async {
      // The endless-best payload carries progress only, at the old
      // committed levels: its success must not read as recovery for a
      // failed battle level write sharing the same notice kind.
      final store = _TestCampaignProgressStore(
        progress: _progressWithAlphaCleared(),
        ownedLevels: const {Character.haruto: 1, Character.mio: 1},
        squad: const [Character.haruto, Character.mio],
        failOnSaveIndices: {0},
        delaySaves: true,
      );
      final feedback = _CueCountingFeedback();
      OrionDefenseGame? game;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(loadRealFonts);
      await _warmGameImages(tester, squad: CampaignSave.starterSquad);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
      });
      await tester.pumpWidget(
        testGamePage(
          progressStore: store,
          gameFeedback: feedback,
          onGameCreated: (value) => game = value,
        ),
      );
      await tester.pumpAndSettle();
      await startStageFromBriefing(tester, actionLabel: 'Endless');
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      final mounted = game!;
      // Starting gold covers the 50 deploy and leaves the LV1->2 price.
      mounted.handleBoardTap(mounted.boardCellCenter(const GridPosition(0, 0)));
      mounted.placeTower(Character.haruto);
      await tester.pump();
      await tester.pump();
      await selectHaruto(tester, mounted);
      await tester.tap(findOrionTooltip('LV+ 100'));
      await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
      await tester.pump();
      await tester.pump();
      expect(mounted.snapshot.squadLevels[Character.haruto], 2);
      store.saveCompletions[0].complete();
      await tester.pump();
      await tester.pump();
      expect(store.ownedLevels[Character.haruto], 1);
      expect(find.text('Could not save campaign progress.'), findsOneWidget);

      // The endless best commits at the old levels; the warning stays.
      await publishEndlessWaveClear(tester, mounted, 1);
      await _pumpUntil(tester, () => store.saveCompletions.length > 1);
      store.saveCompletions[1].complete();
      await tester.pump();
      await tester.pump();
      expect(store.progress.endlessBestFor('outpost-alpha'), 1);
      expect(store.ownedLevels[Character.haruto], 1);

      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pump();
      await tester.pump();
      expect(find.text('MAP'), findsOneWidget);
      expect(find.text('Could not save campaign progress.'), findsOneWidget);
    });

    testWidgets(
      'a successful level write cannot clear an endless save failure',
      (tester) async {
        // Symmetric to the test above: the Endless-best write fails first
        // (_missionSaveState failed, breadcrumb set), then a battle level
        // purchase commits. The level-only write heals no Endless progress,
        // so the warning must survive onto the Patrol Map.
        final store = _TestCampaignProgressStore(
          progress: _progressWithAlphaCleared(),
          ownedLevels: const {Character.haruto: 1, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          failOnSaveIndices: {0},
          delaySaves: true,
        );
        final feedback = _CueCountingFeedback();
        OrionDefenseGame? game;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(loadRealFonts);
        await _warmGameImages(tester, squad: CampaignSave.starterSquad);
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 100));
        });
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            gameFeedback: feedback,
            onGameCreated: (value) => game = value,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester, actionLabel: 'Endless');
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }
        final mounted = game!;
        // Starting gold covers the 50 deploy and leaves the LV1->2 price.
        mounted.handleBoardTap(
          mounted.boardCellCenter(const GridPosition(0, 0)),
        );
        mounted.placeTower(Character.haruto);
        await tester.pump();
        await tester.pump();

        // The Endless-best write fails first.
        await publishEndlessWaveClear(tester, mounted, 1);
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        store.saveCompletions[0].complete();
        await tester.pump();
        await tester.pump();
        expect(mounted.snapshot.phase, GamePhase.build);
        expect(find.text('Could not save campaign progress.'), findsOneWidget);

        // The next build-phase level purchase commits levels only.
        await selectHaruto(tester, mounted);
        await tester.tap(findOrionTooltip('LV+ 100'));
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        await tester.pump();
        await tester.pump();
        expect(mounted.snapshot.squadLevels[Character.haruto], 2);
        store.saveCompletions[1].complete();
        await tester.pump();
        await tester.pump();
        expect(store.ownedLevels[Character.haruto], 2);
        expect(store.progress.endlessBestFor('outpost-alpha'), isNull);

        // The unsaved Endless progress still warns on the map. The exit
        // path re-derives the endless-specific notice from the failed
        // save state; the level commit must not have cleared it.
        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pump();
        await tester.pump();
        expect(find.text('MAP'), findsOneWidget);
        expect(find.text('Endless best was not saved.'), findsOneWidget);
      },
    );

    testWidgets(
      'a failed purchase heals on the next success with frozen payloads',
      (tester) async {
        final store = battleStore(failOnSaveIndices: {0});
        final feedback = _CueCountingFeedback();
        final game = await launchGoldRichBattle(
          tester,
          store: store,
          feedback: feedback,
        );
        // A: Haruto LV1->2 fails to persist but counts for this battle.
        await selectHaruto(tester, game);
        await tester.tap(findOrionTooltip('LV+ 100'));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        await tester.pump();
        await tester.pump();
        // B: Mio LV1->2 succeeds; the whole-squad floor heals Haruto too.
        game.handleBoardTap(game.boardCellCenter(const GridPosition(0, 2)));
        await tester.pump();
        await tester.pump();
        await tester.tap(findOrionTooltip('LV+ 100'));
        await tester.pump();
        await tester.pump();
        // B queues behind the still-pending A: settle A (it fails) first,
        // then B's write appears.
        store.saveCompletions[0].complete();
        await _pumpUntil(tester, () => store.saveCompletions.length > 1);
        await tester.pump();
        await tester.pump();
        expect(store.ownedLevels[Character.haruto], 1);
        store.saveCompletions[1].complete();
        await tester.pump();
        await tester.pump();
        expect(store.saveCalls, 2);
        expect(store.ownedLevels, {Character.haruto: 2, Character.mio: 2});
        // Same-member higher floor through the same transform.
        await selectHaruto(tester, game);
        await tester.tap(findOrionTooltip('LV+ 200'));
        await _pumpUntil(tester, () => store.saveCompletions.length > 2);
        await tester.pump();
        await tester.pump();
        // Selection moves before the commit; the message keeps the
        // purchase-time identity.
        game.handleBoardTap(game.boardCellCenter(const GridPosition(0, 2)));
        await tester.pump();
        await tester.pump();
        store.saveCompletions[2].complete();
        await tester.pump();
        await tester.pump();
        expect(store.ownedLevels, {Character.haruto: 3, Character.mio: 2});
        expect(feedback.characterLeveledUpCalls, 3);
        expect(find.text(savedToast('Haruto', 3)), findsOneWidget);
        // Back on the map the healed breadcrumb is gone; unrelated
        // notices still surface.
        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pump();
        await tester.pump();
        expect(find.text('MAP'), findsOneWidget);
        expect(find.text('Could not save campaign progress.'), findsNothing);
        // Frozen Rail Yard stays locked — the committed aggregate never
        // saw the side-stage clear — so selecting it shows the lock reason
        // on Deploy instead of the old "is locked" breadcrumb.
        await tester.tap(
          find.byKey(const ValueKey('sector-stage-nebula-relay')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('map-selected-panel')),
          findsOneWidget,
        );
        expect(find.text('Frozen Rail Yard is locked.'), findsNothing);
        expect(find.text('Clear Ember Road to unlock'), findsOneWidget);
        expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);
      },
    );

    testWidgets(
      'leaving with a pending write gates launch and drains silently',
      (tester) async {
        final store = _TestCampaignProgressStore(
          progress: CampaignProgress(
            bestResultsByStageId: const {
              'salvage-rift': StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 20,
              ),
            },
          ),
          ownedLevels: const {Character.haruto: 1, Character.mio: 1},
          squad: const [Character.haruto, Character.mio],
          delaySaves: true,
        );
        OrionDefenseGame? game;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(loadRealFonts);
        await _warmGameImages(tester, squad: CampaignSave.starterSquad);
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 100));
        });
        await tester.pumpWidget(
          testGamePage(
            progressStore: store,
            onGameCreated: (value) => game = value,
          ),
        );
        await tester.pumpAndSettle();
        await startStageFromBriefing(tester);
        // The launch sheet's exit animation only advances on clocked
        // pumps; bare pumps leave it frozen mid-flight and its key still
        // matches later findsNothing checks. Flush it once here.
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        await tester.pump();
        await tester.pump();
        await tester.pump();
        final mounted = game!;
        mounted.handleBoardTap(
          mounted.boardCellCenter(const GridPosition(0, 0)),
        );
        mounted.placeTower(Character.haruto);
        await tester.pump();
        await tester.pump();
        mounted.handleBoardTap(
          mounted.boardCellCenter(const GridPosition(0, 0)),
        );
        await tester.pump();
        await tester.pump();
        // 180 - 50 deploy leaves exactly the LV1->2 price.
        await tester.tap(findOrionTooltip('LV+ 100'));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        await tester.pump();
        await tester.pump();
        expect(mounted.snapshot.squadLevels[Character.haruto], 2);
        expect(store.saveCalls, 1);
        // Leave with the write pending.
        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pump();
        await tester.pump();
        expect(find.text('MAP'), findsOneWidget);
        // Launch stays busy-gated while the write pends: Deploy carries the
        // saving state and tapping it opens nothing.
        expect(find.text('SAVING\u2026'), findsOneWidget);
        // Fixed pumps throughout the pending write: the map's Deploy
        // spinner animates until the save lands, so pumpAndSettle can
        // never return while busy.
        await tester.tap(find.byKey(const ValueKey('map-deploy-button')));
        await tester.pump();
        await tester.pump();
        expect(find.text('MAP'), findsOneWidget);
        expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);
        expect(find.text('SAVING\u2026'), findsOneWidget);
        // Another open route can still be selected and the panel follows —
        // cleared salvage-rift is playable, so its Deploy stays busy-inert.
        await tester.tap(
          find.byKey(const ValueKey('sector-stage-salvage-rift')),
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const ValueKey('map-selected-panel')),
          findsOneWidget,
        );
        expect(find.text('SUNKEN DEPOT'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('map-deploy-button')));
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('stage-briefing')), findsNothing);
        // A locked route shows its lock reason, not the saving state.
        await tester.tap(
          find.byKey(const ValueKey('sector-stage-nebula-relay')),
        );
        await tester.pump();
        await tester.pump();
        expect(find.text('SAVING\u2026'), findsNothing);
        expect(find.text('LOCKED'), findsOneWidget);
        expect(find.text('Clear Ember Road to unlock'), findsOneWidget);
        // The commit drains silently on the map: durable level lands, the
        // busy indicator clears, and no battle toast appears.
        store.saveCompletions[0].complete();
        await tester.pump();
        await tester.pump();
        expect(store.ownedLevels[Character.haruto], 2);
        expect(find.text('SAVING\u2026'), findsNothing);
        expect(find.text(savedToast('Haruto', 2)), findsNothing);
        expect(find.text('Could not save campaign progress.'), findsNothing);
        // A real relaunch through the briefing uses the committed level.
        // The squad is unchanged, so no launch write queues — fixed pumps.
        await openStageBriefingFromMap(tester);
        await tester.tap(findOrionTooltip('Start Mission'));
        for (var i = 0; i < 6; i++) {
          await tester.pump();
        }
        expect(store.saveCalls, 1);
        expect(game!.snapshot.squadLevels[Character.haruto], 2);
      },
    );

    testWidgets(
      'a failed drained save reports once on the map and survives Camp '
      'visits without a Camp notice following',
      (tester) async {
        // Same held-back-write shape as the pending-save test, but the
        // drained write fails: the map's shell line carries the save
        // failure once and keeps it across a Camp visit. The feedback
        // store fails too, so an enabled Camp-side action — the Settings
        // sheet's Sound Effects toggle — raises a distinct Camp notice.
        final store = battleStore(failOnSaveIndices: {0});
        final feedbackStore = _FailingFeedbackPreferencesStore(
          value: const FeedbackPreferences(
            soundEffectsEnabled: true,
            hapticsEnabled: true,
          ),
        );
        final game = await launchGoldRichBattle(
          tester,
          store: store,
          feedbackPreferencesStore: feedbackStore,
        );
        await selectHaruto(tester, game);
        await tester.tap(findOrionTooltip('LV+ 100'));
        await _pumpUntil(tester, () => store.saveCompletions.isNotEmpty);
        await tester.pump();
        await tester.pump();
        expect(store.saveCalls, 1);

        // Leave with the write pending, then let it fail on the map.
        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pump();
        await tester.pump();
        expect(find.text('MAP'), findsOneWidget);
        expect(find.text('SAVING…'), findsOneWidget);
        store.saveCompletions[0].complete();
        await tester.pump();
        await tester.pump();
        await tester.pump();

        expect(store.ownedLevels[Character.haruto], 1);
        expect(find.text('MAP'), findsOneWidget);
        expect(find.text('SAVING…'), findsNothing);
        expect(find.text('Could not save campaign progress.'), findsOneWidget);

        // Camp shows its own message slot — the map notice does not
        // follow — and a Camp-raised notice does not follow back either.
        // The level-up gate is disabled at this wallet, so the Camp notice
        // comes from an enabled action instead: toggling Sound Effects in
        // Settings fails its save and reports on the Camp shell line.
        await tester.tap(findOrionTooltip('Camp'));
        await tester.pumpAndSettle();
        expect(find.text('Could not save campaign progress.'), findsNothing);
        await tester.tap(findOrionTooltip('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(SwitchListTile, 'Sound Effects'));
        await tester.pump();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Could not save feedback settings.'), findsOneWidget);

        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pumpAndSettle();
        expect(find.text('MAP'), findsOneWidget);
        expect(find.text('Could not save feedback settings.'), findsNothing);
        expect(find.text('Could not save campaign progress.'), findsOneWidget);
      },
    );
  });
}

/// Warms fonts and the game's sprite sheets into their process-global caches
/// so a mounted game's onLoad resolves instantly, pumps [testGamePage] at the
/// 360x640 guided-path viewport, starts the stage named by [stageId] from
/// its briefing, and returns the mounted game.
///
/// [squad] must name the members the mounted game's progress store will
/// launch with: onLoad preloads exactly those chibis, so the warm-up has to
/// cover them and nothing more.
Future<OrionDefenseGame> pumpMountedMission(
  WidgetTester tester, {
  String stageId = 'outpost-alpha',
  String actionLabel = 'Start Mission',
  CampaignProgressStore? progressStore,
  FirstMissionGuideStore? firstMissionGuideStore,
  ModuleOfferPicker? moduleOfferPicker,
  Iterable<Character> squad = CampaignSave.starterSquad,
  Size viewSize = const Size(360, 640),
}) async {
  tester.view.physicalSize = viewSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(loadRealFonts);
  await _warmGameImages(tester, squad: squad);
  // Tear the mounted game down so its live ticker never outlives the test.
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });
  OrionDefenseGame? game;
  await tester.pumpWidget(
    testGamePage(
      progressStore: progressStore,
      firstMissionGuideStore: firstMissionGuideStore,
      moduleOfferPicker: moduleOfferPicker,
      onGameCreated: (value) => game = value,
    ),
  );
  await tester.pumpAndSettle();
  await startStageFromBriefing(
    tester,
    stageId: stageId,
    actionLabel: actionLabel,
  );
  // The mounted game loop never settles under fake async: fixed pumps only.
  await tester.pump();
  await tester.pump();
  final mounted = game;
  if (mounted == null) {
    fail('OrionDefenseGame was not created.');
  }
  expect(mounted.isMounted, isTrue);
  return mounted;
}

/// Sprite sheets the mounted game's onLoad resolves from Flame's global
/// image cache.
const _gameImageNames = [
  'reactor_rim_ui/boards/nebula.png',
  'orion_path_tiles.png',
  'orion_sprite_sheet.png',
  'orion_tower_variety_sheet.png',
  'orion_boss_sheet.png',
  ...enemySpriteFiles,
];

/// Names this helper has already decoded. The warm cache deliberately
/// outlives these tests: they are the last tests in this file, and each
/// test file runs in its own isolate, so no other test observes the cache
/// state. Re-decoding real engine images per test has proven to stall late
/// in a long suite when an earlier test's codec callback was dropped across
/// the fake-async boundary.
final Set<String> _warmedGameImages = {};

/// Warms the sheets plus the chibis and attack grids for exactly [squad] —
/// the same set onLoad preloads for the mounted game.
///
/// A name only counts as warm when this helper warmed it AND it is still in
/// Flame's cache: `containsKey` alone also reports the dead pending entries
/// a cold-mount test leaves behind, and a clearCache teardown between tests
/// empties names this helper decoded earlier.
Future<void> _warmGameImages(
  WidgetTester tester, {
  Iterable<Character> squad = CampaignSave.starterSquad,
}) async {
  final names = {
    ..._gameImageNames,
    for (final member in squad) ...[
      OrionArt.characterChibi(member).fileName,
      OrionArt.characterAttack(member).fileName,
    ],
  };
  // The descriptor memo can hold a pending future from an earlier cold-mount
  // test in this process; drop it so this fixture's warmed cache is the one
  // the mounted game's onLoad resolves against.
  OrionArtDescriptor.resetSpriteCache();
  if (names.every(
    (name) =>
        _warmedGameImages.contains(name) && Flame.images.containsKey(name),
  )) {
    return;
  }
  // Flame's Images.load caches the pending future itself (`_assets[name] ??=
  // _ImageAsset.future(...)`). Tests earlier in this file mount games with a
  // cold cache under fake async, so their onLoad loads never complete and
  // those dead pending entries stay in the global cache forever — any later
  // load of the same name would await the dead future and stall. Dropping
  // them first lets the real runAsync decodes below register fresh entries.
  Flame.images.clearCache();
  OrionArtDescriptor.resetSpriteCache();
  for (final name in names) {
    var loaded = false;
    for (var attempt = 0; attempt < 3 && !loaded; attempt++) {
      // runAsync reports callback errors instead of throwing them, so the
      // timeout result has to be produced inside the callback.
      loaded =
          await tester.runAsync(() async {
            try {
              await Flame.images
                  .load(name)
                  .timeout(const Duration(seconds: 10));
              return true;
            } on TimeoutException {
              return false;
            }
          }) ??
          false;
      if (!loaded) {
        // The first attempt's pending future stays cached after its timeout;
        // drop it so the retry starts a fresh decode.
        Flame.images.clear(name);
      }
    }
    if (!loaded) {
      fail('Timed out loading $name for the mounted-game fixture.');
    }
    _warmedGameImages.add(name);
  }
}

/// Advances the mounted game in fixed update slices — the direct
/// game.update/pump technique the game-level tests use — until [until] holds,
/// with a generous tick cap so a broken expectation fails instead of hanging.
Future<void> advanceUntil(
  WidgetTester tester,
  OrionDefenseGame game,
  bool Function(GameSnapshot snapshot) until,
) async {
  for (var tick = 0; tick < 400 && !until(game.snapshot); tick++) {
    game.update(0.25);
    await tester.pump();
  }
  expect(until(game.snapshot), isTrue);
}

/// Global point of a board cell under the current viewport.
Offset boardCellPoint(
  WidgetTester tester,
  OrionDefenseGame game,
  GridPosition cell,
) {
  final gameRect = tester.getRect(find.bySubtype<GameWidget>());
  return gameRect.topLeft + game.boardCellCenter(cell);
}

/// Taps a board cell through the real page, then pumps long enough for the
/// gesture layer's double-tap countdown timers to expire and the snapshot
/// round-trip to rebuild the UI.
Future<void> tapBoardCell(
  WidgetTester tester,
  OrionDefenseGame game,
  GridPosition cell,
) async {
  await tester.tapAt(boardCellPoint(tester, game, cell));
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump();
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var attempt = 0; attempt < 20; attempt += 1) {
    if (condition()) {
      return;
    }
    await tester.pump();
  }

  fail('Condition was not met before pump limit.');
}

/// Bounded decode wait for fixture captures. Flutter's [Image] builds a
/// [RawImage] with a null image before its decode completes, so "the widget
/// exists" proves nothing — require every matching RawImage to carry its
/// decoded image before the capture. Pump-safe for running tickers (no
/// pumpAndSettle): each attempt gives the decode 50 ms of real time.
Future<void> pumpUntilDecoded(
  WidgetTester tester,
  Finder finder,
  String reason,
) async {
  bool decoded() {
    final images = tester.widgetList<RawImage>(finder);
    return images.isNotEmpty && images.every((image) => image.image != null);
  }

  for (var attempt = 0; attempt < 40; attempt += 1) {
    if (decoded()) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  // The final pump may itself be the one that completed the decode, so
  // re-check after the loop before reporting failure.
  if (!decoded()) {
    fail('$reason (RawImage.image stayed null after the decode wait)');
  }
}

Future<void> publishVictory(
  WidgetTester tester,
  OrionDefenseGame game, {
  required StageResult result,
  int? gold,
  String detailsLabel = 'MISSION DETAILS',
}) async {
  final snapshot = game.stateNotifier.value;
  final finalGold = gold ?? snapshot.gold;
  game.stateNotifier.value = GameSnapshot(
    phase: GamePhase.won,
    gold: finalGold,
    baseHealth: result.bestBaseHealth,
    startingBaseHealth: snapshot.startingBaseHealth,
    waveNumber: snapshot.missionWaveTotal ?? snapshot.waveNumber,
    missionWaveTotal: snapshot.missionWaveTotal,
    wavesCleared: snapshot.missionWaveTotal ?? snapshot.wavesCleared,
    stageId: snapshot.stageId,
    unlockedTowerTypes: snapshot.unlockedTowerTypes,
    squad: snapshot.squad,
    squadLevels: snapshot.squadLevels,
    stageModifiers: snapshot.stageModifiers,
    nextWavePreview: null,
    selectedCell: null,
    selectedTower: null,
    feedback: null,
    isPaused: false,
    speedMultiplier: 1,
    autoStartEnabled: false,
    autoStartCountdownRemaining: null,
    acquiredRunModules: snapshot.acquiredRunModules,
  );
  game.onStageWon?.call(
    StageCompletion(stage: game.stage, result: result, finalGold: finalGold),
  );
  await tester.pump();
  await tester.ensureVisible(find.text(detailsLabel));
  await tester.tap(find.text(detailsLabel));
  await tester.pump();
}

// Mirrors publishVictory but for the loss path: publishes a lost snapshot
// without invoking onStageWon (a loss never calls _handleStageWon), which is
// the exact condition that left _missionStageId unrestored between retries.
Future<void> publishLoss(WidgetTester tester, OrionDefenseGame game) async {
  final snapshot = game.stateNotifier.value;
  game.stateNotifier.value = GameSnapshot(
    phase: GamePhase.lost,
    gold: snapshot.gold,
    baseHealth: 0,
    startingBaseHealth: snapshot.startingBaseHealth,
    waveNumber: snapshot.waveNumber,
    missionWaveTotal: snapshot.missionWaveTotal,
    wavesCleared: snapshot.wavesCleared,
    stageId: snapshot.stageId,
    unlockedTowerTypes: snapshot.unlockedTowerTypes,
    squad: snapshot.squad,
    squadLevels: snapshot.squadLevels,
    stageModifiers: snapshot.stageModifiers,
    nextWavePreview: null,
    selectedCell: null,
    selectedTower: null,
    feedback: null,
    isPaused: false,
    speedMultiplier: 1,
    autoStartEnabled: false,
    autoStartCountdownRemaining: null,
    acquiredRunModules: snapshot.acquiredRunModules,
  );
  await tester.pump();
}

/// Endless counterpart to publishLoss for a finished wave: the game publishes
/// the build-phase snapshot carrying the new cleared count before it invokes
/// onEndlessWaveCleared, so the helper does the same.
Future<void> publishEndlessWaveClear(
  WidgetTester tester,
  OrionDefenseGame game,
  int wavesCleared,
) async {
  final snapshot = game.stateNotifier.value;
  game.stateNotifier.value = GameSnapshot(
    phase: GamePhase.build,
    gold: snapshot.gold,
    baseHealth: snapshot.baseHealth,
    startingBaseHealth: snapshot.startingBaseHealth,
    waveNumber: wavesCleared + 1,
    missionWaveTotal: null,
    wavesCleared: wavesCleared,
    stageId: snapshot.stageId,
    unlockedTowerTypes: snapshot.unlockedTowerTypes,
    squad: snapshot.squad,
    squadLevels: snapshot.squadLevels,
    stageModifiers: snapshot.stageModifiers,
    nextWavePreview: null,
    selectedCell: null,
    selectedTower: null,
    feedback: null,
    isPaused: false,
    speedMultiplier: 1,
    autoStartEnabled: false,
    autoStartCountdownRemaining: null,
    acquiredRunModules: snapshot.acquiredRunModules,
  );
  game.onEndlessWaveCleared?.call(wavesCleared);
  await tester.pump();
}

/// The onPressed backing a mission-report action label, or null when the
/// action is disabled. Non-tonal actions are IconButtons; the tonal exit is a
/// TextButton inside OrionPrimaryButton — disabled actions keep their label, so
/// onPressed is the enabled-state authority. Throws if the action label is not
/// rendered on the report.
VoidCallback? reportActionOnPressed(WidgetTester tester, String label) {
  expect(find.text(label), findsOneWidget);
  final iconButton = find.ancestor(
    of: find.text(label),
    matching: find.byType(IconButton),
  );
  if (iconButton.evaluate().isNotEmpty) {
    return tester.widget<IconButton>(iconButton).onPressed;
  }
  final textButton = find.ancestor(
    of: find.text(label),
    matching: find.byType(TextButton),
  );
  if (textButton.evaluate().isNotEmpty) {
    return tester.widget<TextButton>(textButton).onPressed;
  }
  fail('Action $label has neither IconButton nor TextButton ancestor');
}

Finder _activeIgnorePointerAncestorsOf(Finder finder) {
  return find.ancestor(
    of: finder,
    matching: find.byWidgetPredicate(
      (widget) => widget is IgnorePointer && widget.ignoring,
      description: 'active IgnorePointer',
    ),
  );
}

CampaignProgress _progressWithResults(Iterable<String> stageIds) {
  return CampaignProgress(
    bestResultsByStageId: {
      for (final stageId in stageIds)
        stageId: const StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
    },
  );
}

/// Committed Alpha clear with an optional saved endless best — the launch
/// gate and the briefing best line both read committed progress.
CampaignProgress _progressWithAlphaCleared({int? endlessBest}) {
  return CampaignProgress(
    bestResultsByStageId: const {
      'outpost-alpha': StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
    },
    endlessBestByStageId: {'outpost-alpha': ?endlessBest},
  );
}

/// Counts the four HPA-926 transaction cues the page dispatches through
/// its committed-save seams, splitting the recruit reveal into normal and
/// rare buckets. When [throwOn] names a cue, that cue still counts its
/// attempt and then throws synchronously — the page's best-effort guard
/// must contain the throw so the save still commits and publishes.
class _CueCountingFeedback implements GameFeedback {
  _CueCountingFeedback({this.throwOn});

  final String? throwOn;

  int flareLaunchedCalls = 0;
  int recruitRevealedNormalCalls = 0;
  int recruitRevealedRareCalls = 0;
  int characterLeveledUpCalls = 0;
  int scripGainedCalls = 0;

  int get recruitRevealedCalls =>
      recruitRevealedNormalCalls + recruitRevealedRareCalls;

  /// Every committed-cue counter in a stable order, so tests can assert a
  /// genuine in-place rebuild re-emitted none of them.
  List<int> cueSnapshot() => <int>[
    flareLaunchedCalls,
    recruitRevealedNormalCalls,
    recruitRevealedRareCalls,
    characterLeveledUpCalls,
    scripGainedCalls,
  ];

  @override
  void flareLaunched() {
    flareLaunchedCalls += 1;
    _maybeThrow('flareLaunched');
  }

  @override
  void recruitRevealed({required bool rare}) {
    if (rare) {
      recruitRevealedRareCalls += 1;
    } else {
      recruitRevealedNormalCalls += 1;
    }
    _maybeThrow('recruitRevealed');
  }

  @override
  void characterLeveledUp() {
    characterLeveledUpCalls += 1;
    _maybeThrow('characterLeveledUp');
  }

  @override
  void scripGained() {
    scripGainedCalls += 1;
    _maybeThrow('scripGained');
  }

  void _maybeThrow(String cue) {
    if (throwOn == cue) {
      throw StateError('$cue feedback cue failed');
    }
  }

  @override
  void towerConfirmed() {}
  @override
  void waveCleared() {}
  @override
  void moduleSelected() {}
  @override
  void towerFired(TowerType type) {}
  @override
  void splashImpact() {}
  @override
  void chainImpact() {}
  @override
  void pierceImpact() {}
  @override
  void enemyDestroyed() {}
  @override
  void coreHit() {}
  @override
  void waveStarted() {}
  @override
  void bossArrived() {}
  @override
  void bossDefeated() {}
  @override
  void towerSold() {}
  @override
  void missionVictory() {}
  @override
  void baseDefeated() {}
}

/// Committed progress whose saved-best record appears after a concurrent
/// commit flips [committed] — the page captured the pre-commit answer at
/// launch and must keep paying that captured award through a retry.
class _LateCommittedProgress extends CampaignProgress {
  _LateCommittedProgress(this.stageId, this.lateResult);

  final String stageId;
  final StageResult lateResult;
  bool committed = false;

  CampaignProgress get _visibleProgress => CampaignProgress(
    bestResultsByStageId: {
      ...super.bestResultsByStageId,
      if (committed) stageId: lateResult,
    },
    endlessBestByStageId: super.endlessBestByStageId,
  );

  @override
  Map<String, StageResult> get bestResultsByStageId =>
      _visibleProgress.bestResultsByStageId;

  @override
  int get totalMedalRank => _visibleProgress.totalMedalRank;

  @override
  StageResult? resultFor(String stageId) => _visibleProgress.resultFor(stageId);

  @override
  bool isCleared(String stageId) => _visibleProgress.isCleared(stageId);

  @override
  CampaignProgress recordResult(String stageId, StageResult result) =>
      _visibleProgress.recordResult(stageId, result);

  @override
  CampaignProgress recordEndlessBest(String stageId, int wavesCleared) =>
      _visibleProgress.recordEndlessBest(stageId, wavesCleared);
}

class _TestCampaignProgressStore implements CampaignProgressStore {
  _TestCampaignProgressStore({
    this.loadError,
    this.failLoadCount,
    this.delaySaves = false,
    this.delayResets = false,
    this.failOnSaveIndices = const {},
    this.resetResults = const [],
    CampaignProgress? progress,
    Map<Character, int>? ownedLevels,
    List<Character>? squad,
    this.scrip = 0,
    this.firstTenFlareUsed = false,
  }) : progress = progress ?? CampaignProgress(),
       ownedLevels = ownedLevels ?? CampaignSave.starterOwnedLevels,
       squad = squad ?? CampaignSave.starterSquad;

  final Object? loadError;
  final int? failLoadCount;
  final bool delaySaves;
  final bool delayResets;
  final Set<int> failOnSaveIndices;
  final List<Object?> resetResults;
  final List<Completer<void>> saveCompletions = [];
  final List<Completer<void>> resetCompletions = [];
  CampaignProgress progress;
  Map<Character, int> ownedLevels;
  List<Character> squad;
  int scrip;
  bool firstTenFlareUsed;
  int loadCalls = 0;
  int saveCalls = 0;
  int resetCalls = 0;

  @override
  Future<CampaignSave> load() async {
    loadCalls += 1;
    final error = loadError;
    if (error != null &&
        (failLoadCount == null || loadCalls <= failLoadCount!)) {
      throw error;
    }
    return CampaignSave(
      progress: progress,
      ownedLevels: ownedLevels,
      squad: squad,
      scrip: scrip,
      firstTenFlareUsed: firstTenFlareUsed,
    );
  }

  @override
  Future<void> save(CampaignSave save) async {
    saveCalls += 1;

    if (delaySaves) {
      final completer = Completer<void>();
      saveCompletions.add(completer);
      await completer.future;
    }

    if (failOnSaveIndices.contains(saveCalls - 1)) {
      throw StateError('save ${saveCalls - 1} failed');
    }
    progress = save.progress;
    ownedLevels = save.ownedLevels;
    squad = save.squad;
    scrip = save.scrip;
    firstTenFlareUsed = save.firstTenFlareUsed;
  }

  @override
  Future<void> reset() async {
    resetCalls += 1;

    if (delayResets) {
      final completer = Completer<void>();
      resetCompletions.add(completer);
      await completer.future;
    }

    final result = resetCalls - 1 < resetResults.length
        ? resetResults[resetCalls - 1]
        : null;
    if (result != null) {
      throw result;
    }

    progress = CampaignProgress();
    ownedLevels = CampaignSave.starterOwnedLevels;
    squad = CampaignSave.starterSquad;
    scrip = 0;
    firstTenFlareUsed = false;
  }
}

/// A guide store whose first [loadCompleted] calls throw before delegating
/// to the wrapped store — a transient startup read failure that recovers
/// by the campaign Retry, so the retry must re-read the flag instead of
/// inferring completion from progress alone. [failLoadCount] models a
/// read that is still failing when the retry reaches it.
class _FlakyLoadFirstMissionGuideStore implements FirstMissionGuideStore {
  _FlakyLoadFirstMissionGuideStore(this._inner, {int failLoadCount = 1})
    : _failLoadsRemaining = failLoadCount;

  final InMemoryFirstMissionGuideStore _inner;
  int _failLoadsRemaining;

  bool? get completed => _inner.completed;

  @override
  Future<bool?> loadCompleted() async {
    if (_failLoadsRemaining > 0) {
      _failLoadsRemaining -= 1;
      throw StateError('guide read failed');
    }
    return _inner.loadCompleted();
  }

  @override
  Future<void> setCompleted(bool completed) => _inner.setCompleted(completed);

  @override
  Future<Set<ContextualTip>> loadSeenTips() => _inner.loadSeenTips();

  @override
  Future<void> setSeenTips(Set<ContextualTip> tips) => _inner.setSeenTips(tips);

  @override
  Future<void> resetForReplay() => _inner.resetForReplay();
}

/// A guide store whose writes always fail — Replay Tutorial must surface
/// that failure (no confirmation, action stays enabled).
class _FailingFirstMissionGuideStore implements FirstMissionGuideStore {
  bool? completed = true;

  @override
  Future<bool?> loadCompleted() async => completed;

  @override
  Future<void> setCompleted(bool completed) async {
    throw StateError('guide write failed');
  }

  @override
  Future<Set<ContextualTip>> loadSeenTips() async => {};

  @override
  Future<void> setSeenTips(Set<ContextualTip> tips) async {
    throw StateError('guide write failed');
  }

  @override
  Future<void> resetForReplay() async {
    throw StateError('guide write failed');
  }
}

class _FailingFeedbackPreferencesStore implements FeedbackPreferencesStore {
  _FailingFeedbackPreferencesStore({this.value = const FeedbackPreferences()});

  FeedbackPreferences value;

  @override
  Future<FeedbackPreferences> load() async => value;

  @override
  Future<void> save(FeedbackPreferences preferences) async {
    throw StateError('feedback save failed');
  }
}

class _DelayedFeedbackPreferencesStore implements FeedbackPreferencesStore {
  _DelayedFeedbackPreferencesStore({this.value = const FeedbackPreferences()});

  FeedbackPreferences value;
  final List<Completer<void>> saveCompletions = [];

  @override
  Future<FeedbackPreferences> load() async => value;

  @override
  Future<void> save(FeedbackPreferences preferences) async {
    final completer = Completer<void>();
    saveCompletions.add(completer);
    await completer.future;
    value = preferences;
  }
}

class _LoadFailingFeedbackPreferencesStore implements FeedbackPreferencesStore {
  @override
  Future<FeedbackPreferences> load() async =>
      throw StateError('feedback load failed');

  @override
  Future<void> save(FeedbackPreferences preferences) async {}
}

class _FlakyFeedbackPreferencesStore implements FeedbackPreferencesStore {
  _FlakyFeedbackPreferencesStore({this.value = const FeedbackPreferences()});

  FeedbackPreferences value;
  bool failSave = false;

  @override
  Future<FeedbackPreferences> load() async => value;

  @override
  Future<void> save(FeedbackPreferences preferences) async {
    if (failSave) {
      throw StateError('feedback save failed');
    }
    value = preferences;
  }
}

/// Deterministic `math.Random` for injected flare rolls: each `nextInt`
/// returns the next scripted value (which must fit the requested bound), so
/// a page test can aim FlareRules at exact rank buckets and same-rank picks.
/// Each draw consumes two values — the rank roll, then the pick.
class _ScriptedRandom implements math.Random {
  _ScriptedRandom(List<int> values) : _values = List.of(values);

  final List<int> _values;
  var _nextIndex = 0;

  @override
  int nextInt(int max) {
    if (_nextIndex >= _values.length) {
      throw StateError('ScriptedRandom ran out of values.');
    }
    final value = _values[_nextIndex++];
    if (value < 0 || value >= max) {
      throw ArgumentError('Scripted value $value outside [0, $max).');
    }
    return value;
  }

  @override
  double nextDouble() => throw UnimplementedError('nextDouble is unused');

  @override
  bool nextBool() => throw UnimplementedError('nextBool is unused');
}

/// Offers handed out in order by [_ScriptedModuleOfferPicker] so the
/// first-mission module draft is deterministic.
const _scriptedModuleOffers = [
  [RunModuleId.heavyCaliber, RunModuleId.overclockRelay, RunModuleId.longSight],
];

/// A [ModuleOfferPicker] that returns scripted offers in order.
class _ScriptedModuleOfferPicker implements ModuleOfferPicker {
  _ScriptedModuleOfferPicker(this.offers);

  final List<List<RunModuleId>> offers;
  int _index = 0;

  @override
  List<RunModuleId> pick(List<RunModuleId> candidates, {required int count}) {
    final offer = offers[_index++];
    if (offer.length != count) {
      throw StateError('Scripted offer length ${offer.length} != $count');
    }
    return List.unmodifiable(offer);
  }
}
