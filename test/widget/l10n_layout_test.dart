import 'dart:async';
import 'dart:math' as math;

import 'package:flame/flame.dart';
import 'package:flame/widgets.dart' show SpriteWidget;
import 'package:material_ui/material_ui.dart' show CloseButton, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/l10n/tip_text.dart';
import 'package:orion/game/l10n/tower_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/onboarding/contextual_tips.dart';
import 'package:orion/game/onboarding/first_mission_guide.dart';
import 'package:orion/game/onboarding/first_mission_guide_store.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/rules/flare_rules.dart';
import 'package:orion/game/ui/acquired_run_module_control.dart';
import 'package:orion/game/ui/first_mission_guide_callout.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/util/format.dart';
import 'package:orion/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/command_deck_fixtures.dart';
import '../support/orion_finders.dart';
import '../support/real_fonts.dart';
import '../widget_test.dart' as fixtures;
import '../support/battle_image_files.dart';

/// Every main screen in Japanese and Traditional Chinese at 390x844, plus the
/// Camp roster, detail and dialog flow and Codex character detail flow at
/// 320x568 in Japanese, Traditional Chinese and English; the Camp flow also
/// runs at 390x844 in English. The Camp flow covers the roster, the
/// squad-filtered roster, the expanded signature, the Profile dialog and the
/// locked dialog. The Flare screens get their own flows at both sizes in
/// every language: one committed single flare (a recruit, then a duplicate
/// fired again) and the fire screen with both packs unaffordable. The open
/// next-wave scanner is checked at 320x568 in all three languages with the
/// campaign climb's largest +600% health callout.
///
/// The screens are pumped through the real localization delegates and the
/// real page, and a layout exception (an overflowing Row or Column, an
/// unbounded constraint) on any of them fails the test and names the screen.
/// Text that merely ellipsizes does not throw; the screenshots cover that.
/// In Japanese and Traditional Chinese, each screen's rendered text (and its
/// tooltips and screen-reader labels) is also scanned for English left behind:
/// any run of two or more Latin letters other than the few the game keeps (see
/// [_englishRuns]) fails the test. English screens skip that scan.
///
/// The host test harness has no CJK font, so the theme falls back to a
/// generated font that gives every CJK character its real 1em advance (see
/// `loadCjkMetricsFont`); without it Japanese would measure 40% narrower than
/// on a device. Titles and numerals name `ChakraPetch` as their own fallback
/// and keep the narrow stand-in widths, which they tolerate by scaling down.
void main() {
  const viewport = Size(390, 844);
  const compactViewport = Size(320, 568);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the CJK stand-in font gives every character a 1em advance', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await loadRealFonts();
      await loadCjkMetricsFont();
    });
    final painter = TextPainter(
      text: const TextSpan(
        text: '仲間の爐火、「完了」ー：',
        style: TextStyle(
          fontFamily: 'ChakraPetch',
          fontFamilyFallback: [cjkMetricsFamily],
          fontSize: 10,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(painter.dispose);

    expect(painter.width, closeTo(12 * 10, 0.01));
  });

  Future<void> prepare(WidgetTester tester, {Size size = viewport}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await loadRealFonts();
      await loadCjkMetricsFont();
      for (final name in _gameImages) {
        await Flame.images.load(name);
      }
    });
    OrionArtDescriptor.resetSpriteCache();
    addTearDown(Flame.images.clearCache);
  }

  Future<void> pumpHost(
    WidgetTester tester,
    AppLanguage language,
    _Screens screens, {
    bool startOnWorldMap = true,
    CampaignProgressStore? store,
    FirstMissionGuideStore? guideStore,
    math.Random? flareRandom,
    ValueChanged<OrionDefenseGame>? onGameCreated,
  }) async {
    await tester.pumpWidget(
      fixtures.languageHostPage(
        <AppLanguage>[],
        initialLanguage: language,
        theme: orionThemeData.copyWith(
          textTheme: orionThemeData.textTheme.apply(
            fontFamilyFallback: const [cjkMetricsFamily],
          ),
        ),
        progressStore: store ?? screens.richStore(),
        firstMissionGuideStore: guideStore,
        startOnWorldMap: startOnWorldMap,
        flareRandom: flareRandom,
        onGameCreated: onGameCreated,
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    });
  }

  Future<void> runCampSheetFlow(
    WidgetTester tester,
    _Screens screens,
    Size size,
  ) async {
    await prepare(tester, size: size);
    // Leave one member unowned so the first-ten guarantee line is up,
    // exercising its metrics and overflow in this flow.
    await pumpHost(
      tester,
      screens.language,
      screens,
      store: screens.richStore(omitCharacter: Character.sayo),
      flareRandom: math.Random(7),
    );
    final l10n = screens.l10n;

    await tester.tap(findOrionTooltip(l10n.commonCamp));
    await tester.pumpAndSettle();
    await _warmCampFaces(tester);
    _expectCampArtDecoded(tester);
    await screens.check(
      tester,
      'camp roster',
      find.byKey(const ValueKey('camp-card-hikari')),
    );

    await tester.tap(find.byKey(const ValueKey('camp-card-hikari')));
    await screens.check(
      tester,
      'character sheet',
      find.byKey(const ValueKey('character-sheet')),
    );
    _expectSignatureArtDecoded(tester);

    // The signature effect is collapsed by default; expand it so its prose
    // joins the localized layout scan.
    final signature = find.byKey(const ValueKey('character-signature-tile'));
    await tester.ensureVisible(signature);
    await tester.pumpAndSettle();
    await tester.tap(find.text(Character.hikari.signatureName(l10n)));
    await screens.check(
      tester,
      'detail with signature expanded',
      find.text(Character.hikari.signature.role(l10n)),
    );

    // Profile dialog: portrait and bio in a scrollable AlertDialog.
    await tester.tap(findOrionTooltip(l10n.campProfileButton));
    await tester.pumpAndSettle();
    await _warmPortrait(tester, Character.hikari);
    _expectPortraitDecoded(tester);
    await screens.check(
      tester,
      'profile dialog',
      find.byKey(const ValueKey('character-portrait-dialog')),
    );
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('character-portrait-dialog')),
      findsNothing,
    );

    await tester.tap(findOrionTooltip(l10n.commonBack));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('character-sheet')), findsNothing);

    // Filtered roster: only owned squad members remain.
    await tester.tap(find.byKey(const ValueKey('camp-squad-filter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('camp-card-akane')), findsNothing);
    expect(find.byKey(const ValueKey('camp-card-sayo')), findsNothing);
    await screens.check(
      tester,
      'filtered roster',
      find.byKey(const ValueKey('camp-card-jin')),
    );
    await tester.tap(find.byKey(const ValueKey('camp-squad-filter')));
    await tester.pumpAndSettle();

    // Locked dialog: the omitted member explains recruitment, opens no sheet.
    final locked = find.byKey(const ValueKey('camp-card-sayo'));
    await tester.scrollUntilVisible(
      locked,
      250,
      scrollable: find.descendant(
        of: find.byType(GridView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(locked);
    await tester.pumpAndSettle();
    await tester.tap(locked);
    await tester.pumpAndSettle();
    await screens.check(
      tester,
      'locked dialog',
      find.text(l10n.campLockedBody),
    );
    expect(find.byKey(const ValueKey('character-sheet')), findsNothing);
    expect(find.byKey(const ValueKey('level-up-button')), findsNothing);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text(l10n.campLockedBody), findsNothing);

    await tester.tap(findOrionTooltip(l10n.menuTabFlare));
    await screens.check(
      tester,
      'signal flare',
      find.byKey(const ValueKey('flare-fire-10')),
    );
    // The localized guarantee line is part of this screen's layout.
    expect(find.text(l10n.flareGuaranteeLine), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('flare-fire-10')));
    await tester.pumpAndSettle();
    if (size == compactViewport) {
      // The five-across face grid takes a short scroll on compact screens;
      // check the result with its last draw actually reached.
      await tester.ensureVisible(find.byKey(const ValueKey('flare-draw-9')));
    }
    await screens.check(
      tester,
      'ten-pull result',
      find.byKey(const ValueKey('flare-draw-9')),
    );

    await tester.tap(findOrionTooltip(l10n.settingsTitle));
    await screens.check(tester, 'settings sheet', find.text(l10n.settingsDone));
    await tester.tap(find.text(l10n.settingsResetCampaign));
    await screens.check(
      tester,
      'reset campaign dialog',
      find.byKey(const ValueKey('reset-campaign-dialog')),
    );

    screens.expectNoProblems();
  }

  Future<void> runCodexDetailFlow(
    WidgetTester tester,
    _Screens screens,
    Size size,
  ) async {
    await prepare(tester, size: size);
    await pumpHost(tester, screens.language, screens);
    final l10n = screens.l10n;

    await tester.tap(findOrionTooltip(l10n.commonCodex));
    await screens.check(
      tester,
      'codex characters',
      find.byKey(const ValueKey('codex-tile-hikari')),
    );

    await tester.enterText(
      find.byType(TextField),
      Character.mio.displayName(l10n),
    );
    await screens.check(
      tester,
      'codex characters, filtered',
      find.byKey(const ValueKey('codex-tile-mio')),
    );
    await tester.tap(findOrionTooltip(l10n.commonClear));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('codex-tile-hikari')));
    await screens.check(
      tester,
      'codex character detail',
      find.byKey(const ValueKey('codex-detail')),
    );
    for (final (key, title, shows) in [
      (
        'character-signature-tile',
        Character.hikari.signatureName(l10n),
        Character.hikari.signature.role(l10n),
      ),
      ('codex-profile-tile', l10n.codexProfile, Character.hikari.bio(l10n)),
    ]) {
      final heading = find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.text(title),
      );
      await tester.ensureVisible(heading);
      await tester.pumpAndSettle();
      await tester.tap(heading);
      await screens.check(
        tester,
        'codex detail, $key expanded',
        find.text(shows),
      );
    }
    final portrait = find.text(l10n.codexViewPortrait);
    await tester.ensureVisible(portrait);
    await tester.pumpAndSettle();
    await tester.tap(portrait);
    await tester.pumpAndSettle();
    await _warmPortrait(tester, Character.hikari);
    await screens.check(
      tester,
      'codex portrait dialog',
      find.byKey(const ValueKey('character-portrait-dialog')),
    );
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(findOrionTooltip(l10n.commonBack));
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.codexTabEnemies));
    await tester.pumpAndSettle();
    // The compact viewport builds only the top of the enemies list.
    final heavyDrone = find.byKey(
      const ValueKey('codex-enemy-tile-heavyDrone'),
    );
    await tester.scrollUntilVisible(
      heavyDrone,
      200,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey<int>(1)),
        matching: find.byType(Scrollable),
      ),
    );
    await screens.check(tester, 'codex enemies', heavyDrone);
    await tester.tap(heavyDrone);
    await screens.check(
      tester,
      'codex enemy detail',
      find.byKey(const ValueKey('codex-enemy-detail')),
    );

    await tester.tap(find.text(l10n.codexTabEffects));
    await screens.check(
      tester,
      'codex effects',
      find.text(l10n.codexTabEffects),
    );

    await tester.tap(find.text(l10n.codexTabStages));
    await screens.check(tester, 'codex stages', find.text(l10n.codexTabStages));

    screens.expectNoProblems();
  }

  /// The seed whose first single pull recruits the omitted Sayo and whose
  /// second (fired from the result's Fire Again) duplicates Kaito for +60
  /// — replayed through `FlareRules` below so the test names both draws.
  const flareResultSeed = 14;

  /// One committed single flare at [size]: first a new recruit, then —
  /// after Fire Again — a duplicate with its refund and trade-in summary.
  /// The page's seeded rolls are replayed through `FlareRules` with the
  /// same random so each hero portrait is named exactly.
  Future<void> runFlareResultFlow(
    WidgetTester tester,
    _Screens screens,
    Size size,
  ) async {
    await prepare(tester, size: size);
    final rolls = math.Random(flareResultSeed);
    final ownedWithoutSayo = {
      for (final character in Character.values)
        if (character != Character.sayo) character,
    };
    final recruit = FlareRules.roll(ownedWithoutSayo, 1, rolls).draws.single;
    final duplicate = FlareRules.roll(Character.values, 1, rolls).draws.single;
    await pumpHost(
      tester,
      screens.language,
      screens,
      store: screens.richStore(omitCharacter: Character.sayo),
      flareRandom: math.Random(flareResultSeed),
    );
    final l10n = screens.l10n;

    await tester.tap(findOrionTooltip(l10n.menuTabFlare));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('flare-fire-1')));
    await screens.check(
      tester,
      'single result (new recruit)',
      find.byKey(ValueKey('flare-hero-${recruit.character.name}')),
    );
    expect(find.text(l10n.flareFiredCount(1)), findsOneWidget);
    // The outcome caption rides the portrait; the result heading title
    // reads the same "NEW RECRUIT" string, so scope the caption to it.
    expect(
      find.descendant(
        of: find.byKey(ValueKey('flare-hero-${recruit.character.name}')),
        matching: find.text(l10n.flareNewRecruit),
      ),
      findsOneWidget,
    );
    // A duplicate-free single pull paints no draw tile and no trade-in.
    expect(find.byKey(const ValueKey('flare-draw-0')), findsNothing);
    expect(find.text(l10n.flareDogTagsTraded(1)), findsNothing);

    await tester.tap(find.byKey(const ValueKey('flare-again')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('flare-fire-1')));
    await screens.check(
      tester,
      'single result (duplicate)',
      find.byKey(ValueKey('flare-hero-${duplicate.character.name}')),
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('flare-hero-${duplicate.character.name}')),
        matching: find.text(
          l10n.flareDrawRefund(grouped(duplicate.scripRefund)),
        ),
      ),
      findsOneWidget,
    );
    expect(find.text(l10n.flareDogTagsTraded(1)), findsOneWidget);
    // The result summary, keyed so the summary's own readouts can be
    // asserted exactly: in Japanese and Chinese the refund total reads
    // the same string as the portrait's caption, and the balance reads
    // the same as the shell's Scrip chip — neither may leak into these
    // matchers.
    final summary = find.byKey(const ValueKey('flare-summary'));
    expect(
      find.descendant(
        of: summary,
        matching: find.text(
          l10n.flareRefundTotal(grouped(duplicate.scripRefund)),
        ),
      ),
      findsOneWidget,
    );
    // 1,240 − 2 × 100 + 60: the summary's balance readout, scoped so the
    // shell's Scrip chip cannot satisfy it.
    expect(
      find.descendant(of: summary, matching: find.text(grouped(1100))),
      findsOneWidget,
    );

    screens.expectNoProblems();
  }

  /// The fire screen with a wallet short of both packs at [size]: each
  /// pack is disabled with its NEEDS… reason, and Sayo still being
  /// unowned keeps the first-ten guarantee line up.
  Future<void> runUnderfundedFlare(
    WidgetTester tester,
    _Screens screens,
    Size size,
  ) async {
    await prepare(tester, size: size);
    await pumpHost(
      tester,
      screens.language,
      screens,
      store: screens.richStore(omitCharacter: Character.sayo, scrip: 90),
    );
    final l10n = screens.l10n;

    await tester.tap(findOrionTooltip(l10n.menuTabFlare));
    await screens.check(
      tester,
      'underfunded flare',
      find.text(l10n.commonNeedsScrip(grouped(10 * GameBalance.flareCost))),
    );
    expect(find.text(l10n.flareGuaranteeLine), findsOneWidget);
    for (final count in FlareRules.allowedPackCounts) {
      expect(
        find.text(
          l10n.commonNeedsScrip(grouped(count * GameBalance.flareCost)),
        ),
        findsOneWidget,
        reason: 'flare-fire-$count',
      );
      expect(
        tester
            .widget<OrionPrimaryButton>(
              find.byKey(ValueKey('flare-fire-$count')),
            )
            .onPressed,
        isNull,
        reason: 'flare-fire-$count',
      );
    }

    screens.expectNoProblems();
  }

  /// The open next-wave scanner at the compact floor with the campaign climb's
  /// largest callout: a real 7× multiplier renders "+600%" whole.
  Future<void> runScannerHealthFlow(
    WidgetTester tester,
    _Screens screens,
    Size size,
  ) async {
    await prepare(tester, size: size);
    OrionDefenseGame? game;
    await pumpHost(
      tester,
      screens.language,
      screens,
      store: screens.richStore(emberCleared: false),
      onGameCreated: (value) => game = value,
    );
    await screens.startEmber(tester);
    await tester.pump();
    await tester.pump();

    game!.stateNotifier.value = commandDeckSnapshot(
      waveNumber: 8,
      nextWavePreview: commandDeckPreview(
        waveNumber: 8,
        enemyHealthMultiplier: 7,
      ),
    );
    await tester.pump();
    await tester.tap(findOrionTooltip(screens.l10n.scannerExpand));

    final expected = switch (screens.language) {
      AppLanguage.en => 'ENEMIES +600% HEALTH',
      AppLanguage.ja => '敵のHP +600%',
      AppLanguage.zhHant => '敵人生命 +600%',
    };
    await screens.check(
      tester,
      'open scanner, +600% enemy health',
      find.text(expected),
      settle: false,
    );
    expect(find.text(expected), findsOneWidget);
    if (screens.language != AppLanguage.en) {
      expect(find.text('ENEMIES +600% HEALTH'), findsNothing);
    }
    screens.expectNoProblems();
  }

  /// The route map's four states at [size]: the recommended route selected
  /// on open, a locked route's Deploy reason, the busy Deploy while a
  /// campaign write is in flight, and a fully cleared campaign. The busy
  /// state holds a delayed reset open — the same `_isBusy` flag a pending
  /// save raises, which is the only busy trigger reachable on the map
  /// without a battle — and releases it before anything settles, because
  /// the Deploy spinner never lets `pumpAndSettle` return while it spins.
  Future<void> runRouteMapFlow(
    WidgetTester tester,
    _Screens screens,
    Size size,
  ) async {
    await prepare(tester, size: size);
    final l10n = screens.l10n;
    // Ember Road cleared leaves Frozen Rail Yard recommended; everything
    // past it stays locked until its own clear lands.
    final store = _DelayedResetStore(screens.richStore());
    await pumpHost(tester, screens.language, screens, store: store);

    await screens.check(
      tester,
      'route map, recommended',
      find.byKey(const ValueKey('map-selected-panel')),
    );
    expect(find.text(l10n.mapDeploy), findsOneWidget);
    // Ember Road's clear leaves Frozen Rail Yard recommended; the panel
    // header names the selected route.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('map-selected-panel')),
        matching: find.text(OrionCampaign.stages[1].name(l10n).toUpperCase()),
      ),
      findsOneWidget,
    );

    // The Cold Heart's first unmet dependency is Aurora Gate, so its
    // locked Deploy names that route as the way in.
    final lockedNode = find.byKey(
      const ValueKey('sector-stage-singularity-core'),
    );
    await tester.ensureVisible(lockedNode);
    await tester.pump();
    await tester.tap(lockedNode);
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('map-deploy-button')));
    await tester.pump();
    await screens.check(
      tester,
      'route map, locked',
      find.text(l10n.mapUnlockReason(OrionCampaign.stages[4].name(l10n))),
    );

    // A locked Deploy ignores the busy flag, so re-select the open route
    // before holding a write: Deploy then carries the saving state.
    final openNode = find.byKey(const ValueKey('sector-stage-nebula-relay'));
    await tester.ensureVisible(openNode);
    await tester.pump();
    await tester.tap(openNode);
    await tester.pump();

    await tester.tap(findOrionTooltip(l10n.settingsTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsResetCampaign));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.resetCampaignConfirm));
    // The confirm pops a dialog whose exit animation only advances on
    // clocked pumps, then the reset queues behind the save queue; give it
    // frames to reach the store without ever settling the spinner.
    for (var i = 0; i < 40 && store.resetGates.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(store.resetGates, hasLength(1));
    await screens.check(
      tester,
      'route map, saving',
      find.text(l10n.commonSaving),
      settle: false,
    );

    // Release before anything settles: the busy flag clears, the wiped
    // profile re-selects Ember Road and the shell reports the reset.
    store.resetGates.single.complete();
    await tester.pumpAndSettle();
    await screens.check(
      tester,
      'route map, after reset',
      find.text(l10n.campaignResetDone),
    );

    // Fully cleared needs its own profile: every route holds a medal, so
    // the recommended pick is the last stage and the Challenge Badge star
    // joins the scan.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    final cleared = InMemoryCampaignProgressStore(
      knownStages: OrionCampaign.stages,
    );
    await cleared.save(
      CampaignSave(
        progress: CampaignProgress(
          bestResultsByStageId: {
            for (final stage in OrionCampaign.stages)
              stage.id: const StageResult(
                medal: StageMedal.gold,
                bestBaseHealth: 20,
              ),
          },
        ),
        ownedLevels: CampaignSave.starterOwnedLevels,
        squad: CampaignSave.starterSquad,
        scrip: 0,
      ),
    );
    await pumpHost(tester, screens.language, screens, store: cleared);
    await screens.check(
      tester,
      'route map, fully cleared',
      find.byKey(const ValueKey('map-selected-panel')),
    );
    expect(find.text(l10n.mapDeploy), findsOneWidget);
    // Every route cleared: the panel names the last stage and the earned
    // Challenge Badge star carries its localized semantics.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('map-selected-panel')),
        matching: find.text(OrionCampaign.stages.last.name(l10n).toUpperCase()),
      ),
      findsOneWidget,
    );
    fixtures.expectSemanticsLabel(
      tester,
      l10n.mapChallengeBadgeEarned,
      findsOneWidget,
    );

    screens.expectNoProblems();
  }

  for (final language in [AppLanguage.ja, AppLanguage.zhHant]) {
    group(language.label, () {
      late _Screens screens;

      setUp(() => screens = _Screens(language));

      testWidgets('title, patrol map and stage briefing', (tester) async {
        await prepare(tester);
        await pumpHost(tester, language, screens, startOnWorldMap: false);
        await screens.check(
          tester,
          'title',
          find.byKey(const ValueKey('title-primary-cta')),
        );

        await tester.tap(find.text(screens.l10n.commonRoutes));
        await screens.check(
          tester,
          'patrol map',
          find.byKey(const ValueKey('world-map-plot')),
        );
        // The selected-route panel carries the localized stage name,
        // description and Deploy copy — the plot alone does not prove it.
        await screens.check(
          tester,
          'patrol map selected route',
          find.byKey(const ValueKey('map-selected-panel')),
        );

        await openStageBriefingFromMap(
          tester,
          stageId: OrionCampaign.stages.first.id,
        );
        await screens.check(
          tester,
          'stage briefing',
          find.byKey(const ValueKey('stage-briefing')),
        );

        final edit = find.byKey(const ValueKey('briefing-squad-edit'));
        await tester.ensureVisible(edit);
        await tester.tap(edit);
        await screens.check(
          tester,
          'briefing squad editor',
          find.byKey(const ValueKey('briefing-squad-pick-haruto')),
        );

        screens.expectNoProblems();
      });

      for (final size in const [viewport, compactViewport]) {
        final sizeSuffix = size == viewport
            ? ''
            : ' (${size.width.toInt()}x${size.height.toInt()})';

        testWidgets('camp, character sheet, flare and settings$sizeSuffix', (
          tester,
        ) async {
          await runCampSheetFlow(tester, screens, size);
        });

        testWidgets('codex tabs and details$sizeSuffix', (tester) async {
          await runCodexDetailFlow(tester, screens, size);
        });

        testWidgets('flare single result$sizeSuffix', (tester) async {
          await runFlareResultFlow(tester, screens, size);
        });

        testWidgets('underfunded flare$sizeSuffix', (tester) async {
          await runUnderfundedFlare(tester, screens, size);
        });

        testWidgets('route map states$sizeSuffix', (tester) async {
          await runRouteMapFlow(tester, screens, size);
        });
      }

      testWidgets('open scanner shows +600% enemy health at 320x568', (
        tester,
      ) async {
        await runScannerHealthFlow(tester, screens, compactViewport);
      });

      testWidgets('battle in build phase, in a wave and its defeat report', (
        tester,
      ) async {
        await prepare(tester);
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          language,
          screens,
          store: screens.richStore(emberCleared: false),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();
        await screens.check(
          tester,
          'battle, empty board',
          find.byKey(const ValueKey('command-dock-idle')),
          settle: false,
        );

        final cells = _openCells(game!);
        await fixtures.tapBoardCell(tester, game!, cells.first);
        await screens.check(
          tester,
          'battle, cell selected',
          find.byKey(const ValueKey('tower-card-haruto')),
          settle: false,
        );
        game!.placeTower(Character.haruto);
        await tester.pump();
        await fixtures.tapBoardCell(tester, game!, cells.last);
        game!.placeTower(Character.mio);
        await tester.pump();
        await screens.check(
          tester,
          'battle, members deployed',
          find.byKey(const ValueKey('command-dock-idle')),
          settle: false,
        );

        // Zoomed battle: the Fit chip mounts, so the Latin-leak/overflow
        // scan below sees its localized tooltip/semantics in this language.
        game!.zoomBoardCameraAt(
          oldFocalPoint: game!.boardViewportRect!.center,
          newFocalPoint: game!.boardViewportRect!.center,
          scaleFactor: 2,
        );
        await screens.check(
          tester,
          'battle, zoomed with Fit',
          find.byKey(const ValueKey('mission-board-fit')),
          settle: false,
        );
        expect(findOrionTooltip(screens.l10n.missionBoardFit), findsOneWidget);
        game!.resetBoardCamera();
        await tester.pump();

        await fixtures.tapBoardCell(tester, game!, cells.first);
        await tester.tap(findOrionTooltip(screens.l10n.chromeInspectMember));
        await screens.check(
          tester,
          'member inspector',
          find.byKey(const ValueKey('tower-inspector')),
          settle: false,
        );
        await tester.tap(findOrionTooltip(screens.l10n.inspectorClose));
        await tester.pump();

        game!.startWave();
        for (var tick = 0; tick < 24; tick++) {
          game!.update(0.5);
          await tester.pump();
        }
        await screens.check(
          tester,
          'battle, during a wave',
          find.byKey(const ValueKey('mission-hostiles-remaining')),
          settle: false,
        );

        await fixtures.publishLoss(tester, game!);
        await screens.check(
          tester,
          'defeat report',
          find.byKey(const ValueKey('mission-report-result-art')),
          settle: false,
        );

        screens.expectNoProblems();
      });

      testWidgets('field module draft and acquired modules', (tester) async {
        await prepare(tester);
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          language,
          screens,
          store: screens.richStore(emberCleared: false),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();

        // Every module, three to an offer: first with nothing deployed for it
        // to affect, then with two members it would.
        const modules = RunModuleId.values;
        for (final deployed in [0, 2]) {
          for (var start = 0; start < modules.length; start += 3) {
            final ids = modules.sublist(
              start,
              math.min(start + 3, modules.length),
            );
            game!.stateNotifier.value = commandDeckSnapshot(
              pendingRunModuleOffer: RunModuleOffer(
                offerId: start + 1,
                draftNumber: 1 + start ~/ 3 % 3,
                draftTotal: 3,
                moduleIds: ids,
              ),
              pendingRunModuleBeneficiaries: {
                for (final id in ids) id: deployed,
              },
            );
            await screens.check(
              tester,
              'field module draft, ${ids.first.name} (deployed $deployed)',
              find.byKey(const ValueKey('run-module-draft-frame')),
              settle: false,
            );
          }
        }

        game!.stateNotifier.value = commandDeckSnapshot(
          acquiredRunModules: modules,
        );
        await tester.pump();
        await tester.tap(find.byType(AcquiredRunModuleControl));
        await screens.check(
          tester,
          'acquired field modules',
          find.byKey(const ValueKey('acquired-modules-expanded')),
          settle: false,
        );

        screens.expectNoProblems();
      });

      testWidgets('first-mission guide callouts', (tester) async {
        await prepare(tester);
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          language,
          screens,
          store: screens.richStore(emberCleared: false),
          // A fresh install: the tutorial has not been completed.
          guideStore: InMemoryFirstMissionGuideStore(),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();
        await screens.checkGuide(tester, FirstMissionGuideStep.buildCell);

        final cells = _openCells(game!);
        await fixtures.tapBoardCell(tester, game!, cells.first);
        await screens.checkGuide(tester, FirstMissionGuideStep.towerCard);

        game!.placeTower(Character.haruto);
        await tester.pump();
        await tester.pump();
        await screens.checkGuide(tester, FirstMissionGuideStep.startWave);

        // The later steps need played waves; project the snapshots they read.
        final tower = PlacedTower(
          id: 1,
          character: Character.haruto,
          position: cells.first,
        );
        game!.stateNotifier.value = commandDeckSnapshot(
          waveNumber: 2,
          placedTowers: [tower],
        );
        await screens.checkGuide(tester, FirstMissionGuideStep.upgrade);

        game!.stateNotifier.value = commandDeckSnapshot(
          waveNumber: 3,
          placedTowers: [tower],
          pendingRunModuleOffer: RunModuleOffer(
            offerId: 1,
            draftNumber: 1,
            draftTotal: 3,
            moduleIds: const [
              RunModuleId.heavyCaliber,
              RunModuleId.longSight,
              RunModuleId.emergencySalvage,
            ],
          ),
        );
        await screens.checkGuide(tester, FirstMissionGuideStep.salvageModule);

        game!.stateNotifier.value = commandDeckSnapshot(
          waveNumber: 3,
          placedTowers: [tower],
          acquiredRunModules: const [RunModuleId.heavyCaliber],
          nextWavePreview: commandDeckPreview(waveNumber: 3),
        );
        await screens.checkGuide(tester, FirstMissionGuideStep.scanner);

        screens.expectNoProblems();
      });

      testWidgets('contextual tips', (tester) async {
        await prepare(tester);

        // Frozen Rail Yard carries a modifier, so its briefing shows the tip.
        await pumpHost(tester, language, screens);
        await openStageBriefingFromMap(
          tester,
          stageId: OrionCampaign.stages[1].id,
        );
        await screens.checkTip(tester, ContextualTip.stageModifier);
        await tester.tap(findOrionTooltip(screens.l10n.briefingDismiss));
        await tester.pumpAndSettle();

        // A fresh host for the battle: Ember Road is unplayed there.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 100));
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          language,
          screens,
          store: screens.richStore(emberCleared: false),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();

        game!.stateNotifier.value = commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(
            waveNumber: 8,
            groups: [
              WavePreviewGroup(
                enemyCount: 1,
                traits: const {},
                boss: GameBalance.relayBreaker,
              ),
            ],
          ),
        );
        await screens.checkTip(tester, ContextualTip.bossWave);

        final cell = _openCells(game!).first;
        game!.stateNotifier.value = commandDeckSnapshot(
          gold: 500,
          placedTowers: [
            PlacedTower(
              id: 1,
              character: Character.haruto,
              position: cell,
              level: 2,
            ),
          ],
        );
        await screens.checkTip(tester, ContextualTip.signature);

        // The targeting tip points at the radial of a really deployed member.
        await fixtures.tapBoardCell(tester, game!, cell);
        game!.placeTower(Character.haruto);
        await tester.pump();
        await fixtures.tapBoardCell(tester, game!, cell);
        await screens.checkTip(tester, ContextualTip.targeting);

        screens.expectNoProblems();
      });

      testWidgets('victory report', (tester) async {
        await prepare(tester);
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          language,
          screens,
          store: screens.richStore(emberCleared: false),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();

        await fixtures.publishVictory(
          tester,
          game!,
          result: const StageResult(
            medal: StageMedal.silver,
            bestBaseHealth: 15,
          ),
          // A nonzero leftover bonus so the localized row's layout is
          // exercised: 150 unspent gold pays 10% = 15 Scrip under the cap.
          gold: 150,
          detailsLabel: screens.l10n.reportDetails,
        );
        // The localized leftover row renders whole, directly above the total.
        expect(
          find.text(screens.l10n.rewardLeftoverGold('15')),
          findsOneWidget,
        );
        expect(
          find.text(screens.l10n.rewardLeftoverGoldDetail(10, '150', '100')),
          findsOneWidget,
        );
        await screens.check(
          tester,
          'victory report',
          find.byKey(const ValueKey('mission-report-result-art')),
          settle: false,
        );

        screens.expectNoProblems();
      });

      testWidgets('compact victory report scrolls to the leftover row and '
          'keeps both actions reachable', (tester) async {
        // The report ships down to the 320x568 compact floor: at that width
        // the rewards card scrolls, and the pinned action row must keep both
        // localized exits inside the viewport.
        await prepare(tester, size: compactViewport);
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          language,
          screens,
          store: screens.richStore(emberCleared: false),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();

        await fixtures.publishVictory(
          tester,
          game!,
          result: const StageResult(
            medal: StageMedal.silver,
            bestBaseHealth: 15,
          ),
          gold: 150,
          detailsLabel: screens.l10n.reportDetails,
        );

        final leftoverTitle = find.text(screens.l10n.rewardLeftoverGold('15'));
        expect(leftoverTitle, findsOneWidget);
        await tester.ensureVisible(leftoverTitle);
        // The mounted game keeps a live ticker, so only fixed pumps here.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final leftoverRect = tester.getRect(leftoverTitle);
        expect(leftoverRect.left, greaterThanOrEqualTo(0));
        expect(leftoverRect.right, lessThanOrEqualTo(320));
        expect(leftoverRect.bottom, lessThanOrEqualTo(568));
        expect(
          find.text(screens.l10n.rewardLeftoverGoldDetail(10, '150', '100')),
          findsOneWidget,
        );

        // Both localized exits are enabled and physically inside the compact
        // viewport while the card is scrolled to the leftover row.
        for (final label in [
          screens.l10n.reportReplayMission,
          screens.l10n.commonPatrolMap,
        ]) {
          final button = find.ancestor(
            of: find.text(label),
            matching: find.byType(OrionPrimaryButton),
          );
          expect(button, findsOneWidget, reason: label);
          expect(
            tester.widget<OrionPrimaryButton>(button).onPressed,
            isNotNull,
            reason: label,
          );
          final rect = tester.getRect(button);
          expect(rect.left, greaterThanOrEqualTo(0), reason: label);
          expect(rect.right, lessThanOrEqualTo(320), reason: label);
          expect(rect.top, greaterThanOrEqualTo(0), reason: label);
          expect(rect.bottom, lessThanOrEqualTo(568), reason: label);
        }

        await screens.check(
          tester,
          'compact victory report',
          find.byKey(const ValueKey('mission-report-result-art')),
          settle: false,
        );
        screens.expectNoProblems();
      });
    });
  }

  group(AppLanguage.en.label, () {
    late _Screens screens;

    setUp(() => screens = _Screens(AppLanguage.en));

    for (final size in const [viewport, compactViewport]) {
      final sizeSuffix = size == viewport
          ? ''
          : ' (${size.width.toInt()}x${size.height.toInt()})';

      testWidgets('camp, character sheet, flare and settings$sizeSuffix', (
        tester,
      ) async {
        await runCampSheetFlow(tester, screens, size);
      });

      testWidgets('flare single result$sizeSuffix', (tester) async {
        await runFlareResultFlow(tester, screens, size);
      });

      testWidgets('underfunded flare$sizeSuffix', (tester) async {
        await runUnderfundedFlare(tester, screens, size);
      });

      testWidgets('route map states$sizeSuffix', (tester) async {
        await runRouteMapFlow(tester, screens, size);
      });
    }

    testWidgets('codex tabs and details (320x568)', (tester) async {
      await runCodexDetailFlow(tester, screens, compactViewport);
    });

    testWidgets('open scanner shows +600% enemy health at 320x568', (
      tester,
    ) async {
      await runScannerHealthFlow(tester, screens, compactViewport);
    });
  });
}

/// The sheets the mounted game's onLoad resolves from Flame's image cache,
/// the chibis and attack grids of the squad [_Screens.richStore] launches
/// with, and the Camp and winter-clearing backdrops.
const _gameImages = [
  ...battleImageFiles,
  'reactor_rim_ui/backdrops/tech-tree-rnd-bay.png',
  'reactor_rim_ui/backdrops/winter-clearing.png',
  'reactor_rim_ui/signatures/signature-sheet.png',
  'characters/haruto/chibi.png',
  'characters/haruto/attack.png',
  'characters/mio/chibi.png',
  'characters/mio/attack.png',
  'characters/hikari/chibi.png',
  'characters/hikari/attack.png',
  'characters/jin/chibi.png',
  'characters/jin/attack.png',
];

/// Primes the roster's face tiles at the cache width the grid requests.
/// Face tiles decode through Flutter's `ImageCache` (`cacheWidth`), so each
/// one must be precached under the test binding's real async.
Future<void> _warmCampFaces(WidgetTester tester) async {
  final sample = tester.widget<Image>(
    find
        .descendant(of: find.byType(GridView), matching: find.byType(Image))
        .first,
  );
  final width = (sample.image as ResizeImage).width!;
  final context = tester.element(
    find.byKey(const ValueKey('camp-roster-toolbar')),
  );
  await tester.runAsync(() async {
    for (final character in Character.values) {
      await precacheImage(
        ResizeImage(
          AssetImage(
            'assets/images/${OrionArt.characterFace(character).fileName}',
          ),
          width: width,
        ),
        context,
      );
    }
  });
  await tester.pumpAndSettle();
}

/// Primes the Profile dialog's portrait at the cache width it requests.
Future<void> _warmPortrait(WidgetTester tester, Character character) async {
  final sample = tester.widget<Image>(
    find.descendant(
      of: find.byKey(const ValueKey('character-portrait-image')),
      matching: find.byType(Image),
    ),
  );
  final width = (sample.image as ResizeImage).width!;
  final context = tester.element(
    find.byKey(const ValueKey('character-portrait-dialog')),
  );
  await tester.runAsync(
    () => precacheImage(
      ResizeImage(
        AssetImage(
          'assets/images/${OrionArt.characterPortrait(character).fileName}',
        ),
        width: width,
      ),
      context,
    ),
  );
  await tester.pumpAndSettle();
}

/// The Camp backdrop loads through `Flame.images`, and every roster face
/// decodes through Flutter's `ImageCache` (`cacheWidth`).
void _expectCampArtDecoded(WidgetTester tester) {
  expect(
    find.descendant(
      of: find.byKey(const ValueKey('camp-backdrop-art')),
      matching: find.byType(SpriteWidget),
    ),
    findsOneWidget,
    reason: 'the Camp backdrop must be warmed through Flame.images',
  );
  final faces = tester.widgetList<RawImage>(
    find.descendant(of: find.byType(GridView), matching: find.byType(RawImage)),
  );
  expect(faces, isNotEmpty, reason: 'the roster grid must show face tiles');
  expect(
    faces.every((face) => face.image != null),
    isTrue,
    reason: 'every roster face must decode through the ImageCache',
  );
}

/// The signature tile icon slices the shared signature sheet loaded through
/// `Flame.images`.
void _expectSignatureArtDecoded(WidgetTester tester) {
  expect(
    find.descendant(
      of: find.byKey(const ValueKey('character-signature-tile')),
      matching: find.byType(SpriteWidget),
    ),
    findsOneWidget,
    reason: 'the signature sheet must be warmed through Flame.images',
  );
}

/// The Profile dialog portrait decodes through Flutter's `ImageCache`
/// (`cacheWidth`).
void _expectPortraitDecoded(WidgetTester tester) {
  final portrait = tester.widget<RawImage>(
    find.descendant(
      of: find.byKey(const ValueKey('character-portrait-image')),
      matching: find.byType(RawImage),
    ),
  );
  expect(
    portrait.image,
    isNotNull,
    reason: 'the profile portrait must decode through the ImageCache',
  );
}

/// Open deploy cells of the running stage, nearest the top of the board first.
List<GridPosition> _openCells(OrionDefenseGame game) => [
  for (var row = 0; row < BoardLayout.rows; row++)
    for (var column = 0; column < BoardLayout.columns; column++)
      if (BoardLayout.isBuildableCell(
        GridPosition(column, row),
        pathCells: game.stage.pathCells,
      ))
        GridPosition(column, row),
];

/// One language's run through the screens: the strings it looks up and the
/// layout problems found so far.
class _Screens {
  _Screens(this.language) : l10n = lookupAppLocalizations(language.locale);

  final AppLanguage language;
  final AppLocalizations l10n;
  final List<String> problems = [];

  /// Opens the Ember Road briefing from the patrol map and launches it.
  Future<void> startEmber(WidgetTester tester) async {
    await openStageBriefingFromMap(
      tester,
      stageId: OrionCampaign.stages.first.id,
    );
    await tester.tap(findOrionTooltip(l10n.briefingStartMission));
    await tester.pump();
    // The mounted game keeps a live ticker, so only fixed pumps from here.
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  /// A save with a full squad, a medal for Ember Road (unless
  /// [emberCleared] is false) and enough Scrip for a ten-pull (unless
  /// [scrip] lowers the wallet), so the roster, flare and Codex are all
  /// populated. Every member is owned unless [omitCharacter] leaves one
  /// out — the flare flow then has a first-ten guarantee to show.
  CampaignProgressStore richStore({
    bool emberCleared = true,
    Character? omitCharacter,
    int scrip = 1240,
  }) {
    final store = InMemoryCampaignProgressStore(
      knownStages: OrionCampaign.stages,
    );
    store.save(
      CampaignSave(
        progress: CampaignProgress(
          bestResultsByStageId: {
            if (emberCleared)
              OrionCampaign.stages.first.id: const StageResult(
                medal: StageMedal.gold,
                bestBaseHealth: 20,
              ),
          },
        ),
        ownedLevels: {
          for (final (index, character) in Character.values.indexed)
            if (character != omitCharacter) character: 1 + index * 3,
        },
        squad: const [
          Character.haruto,
          Character.mio,
          Character.hikari,
          Character.jin,
        ],
        scrip: scrip,
      ),
    );
    return store;
  }

  /// Settles the screen, then records the layout exception it threw, if any,
  /// and, outside English, any English its rendered text left behind.
  ///
  /// [shows] is something only that screen has, so a flow that stopped short
  /// of it fails instead of passing on the wrong screen.
  Future<void> check(
    WidgetTester tester,
    String screen,
    Finder shows, {
    bool settle = true,
  }) async {
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 400));
    }
    if (shows.evaluate().isEmpty) {
      problems.add('${language.label} / $screen: not on screen');
    }
    final error = tester.takeException();
    if (error != null) {
      final summary = error.toString().split('\n').take(2).join(' ');
      problems.add('${language.label} / $screen: $summary');
    }
    if (language != AppLanguage.en) {
      for (final text in _renderedText(tester)) {
        for (final run in _englishRuns(text)) {
          problems.add(
            '${language.label} / $screen: English "$run" in "$text"',
          );
        }
      }
    }
  }

  /// A first-mission guide callout: [step]'s own copy sits in the bubble.
  Future<void> checkGuide(WidgetTester tester, FirstMissionGuideStep step) =>
      _checkBubble(
        tester,
        'first-mission guide, ${step.name}',
        step.copy(l10n),
      );

  /// A contextual tip bubble: [tip]'s own copy sits in the bubble.
  Future<void> checkTip(WidgetTester tester, ContextualTip tip) =>
      _checkBubble(tester, 'contextual tip, ${tip.name}', tip.copy(l10n));

  /// A callout measures its anchor after a frame and then moves into place,
  /// so give it that frame and its motion window before looking.
  Future<void> _checkBubble(
    WidgetTester tester,
    String screen,
    String copy,
  ) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await check(
      tester,
      screen,
      find.descendant(
        of: find.byKey(firstMissionGuideBubbleKey),
        matching: find.text(copy),
      ),
      settle: false,
    );
  }

  void expectNoProblems() => expect(problems, isEmpty);
}

/// A campaign store whose `reset` waits on a test-held completer — this
/// file's copy of widget_test's delayed-store pattern, so the map's busy
/// Deploy can be checked while a campaign write is in flight. Saves pass
/// straight through: the route-map flow only ever holds a reset.
class _DelayedResetStore implements CampaignProgressStore {
  _DelayedResetStore(this._inner);

  final CampaignProgressStore _inner;
  final List<Completer<void>> resetGates = [];

  @override
  Future<CampaignSave> load() => _inner.load();

  @override
  Future<void> save(CampaignSave save) => _inner.save(save);

  @override
  Future<void> reset() {
    final gate = Completer<void>();
    resetGates.add(gate);
    return gate.future.then((_) => _inner.reset());
  }
}

/// Latin letters the game keeps in Japanese and Chinese: the HP and level
/// abbreviations (the same set `l10n_test.dart` allows in the ARB files).
/// Rank letters and unit symbols are single letters and never form a run.
const _keptLatin = {'HP', 'Lv', 'LV'};

/// The app name, which no language translates: the wordmark sets it in caps,
/// its screen-reader label in title case.
const _appNames = ['LAST HEARTH', 'Last Hearth'];

final _latinRun = RegExp(r'[A-Za-z]{2,}');

/// The runs of two or more Latin letters in [text] that the game does not
/// keep in Japanese and Chinese. Nothing else is excused, Flutter's own
/// strings included: the game passes its own words wherever the framework's
/// Traditional Chinese bundle would speak English.
Iterable<String> _englishRuns(String text) {
  // The language chip names the language in its own words, English included.
  if (text == AppLanguage.en.label) return const [];
  var scanned = text;
  for (final name in _appNames) {
    scanned = scanned.replaceAll(name, '');
  }
  return _latinRun
      .allMatches(scanned)
      .map((match) => match[0]!)
      .where((run) => !_keptLatin.contains(run));
}

/// Everything the player can read on the current screen: Text, RichText and
/// EditableText content, plus what a screen reader announces (a tooltip is
/// announced as its Semantics tooltip).
Iterable<String> _renderedText(WidgetTester tester) => [
  for (final widget in tester.widgetList<RichText>(find.byType(RichText)))
    widget.text.toPlainText(),
  for (final widget in tester.widgetList<EditableText>(
    find.byType(EditableText),
  ))
    widget.controller.text,
  for (final widget in tester.widgetList<Semantics>(find.byType(Semantics)))
    for (final spoken in [
      widget.properties.label,
      widget.properties.tooltip,
      widget.properties.hint,
      widget.properties.value,
    ])
      spoken ?? '',
];
