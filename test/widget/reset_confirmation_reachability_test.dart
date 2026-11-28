import 'package:flame/flame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/onboarding/first_mission_guide_store.dart';
import 'package:orion/game/feedback/game_feedback.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/orion_finders.dart';
import '../support/real_fonts.dart';

/// Compact/large-text reachability for the reset confirmation dialog
/// (residual-fix cycle 2026-11-28). Lives in its own file on purpose: the
/// reachability assertions need real Roboto metrics (loaded once, first in
/// this isolate) and must not depend on the ordering of the big page suite,
/// where briefing-opening tests leave harness state that can hang a later
/// `runAsync` font load.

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

CampaignProgress _progressWithResults(Iterable<String> stageIds) {
  return CampaignProgress(
    bestResultsByStageId: {
      for (final stageId in stageIds)
        stageId: const StageResult(medal: StageMedal.clear, bestBaseHealth: 1),
    },
  );
}

void main() {
  testWidgets('reset confirmation keeps warning and both actions reachable at '
      '320x568 with 4x text, and both actions really work', (tester) async {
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
          scrip: 120,
        ),
      ),
    });

    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Real Roboto metrics: reachability at 4x text is a text-metrics
    // question, and the placeholder 1em-per-glyph font overflows chrome
    // the shipped fonts keep inside.
    await tester.runAsync(loadRealFonts);
    await tester.runAsync(() async {
      for (final name in [
        'reactor_rim_ui/boards/nebula.png',
        'orion_path_tiles.png',
        'orion_sprite_sheet.png',
        'orion_tower_variety_sheet.png',
        'orion_boss_sheet.png',
        'characters/haruto/chibi.png',
        'characters/mio/chibi.png',
      ]) {
        await Flame.images.load(name);
      }
    });
    OrionArtDescriptor.resetSpriteCache();
    addTearDown(Flame.images.clearCache);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: orionThemeData,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(4)),
          child: child!,
        ),
        home: OrionGamePage(
          startOnWorldMap: true,
          firstMissionGuideStore: InMemoryFirstMissionGuideStore(
            completed: true,
          ),
          gameFeedback: const NoOpGameFeedback(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Profile is intact before anything is touched.
    expectSemanticsLabel(
      tester,
      RegExp(r'The Cold Heart.*Open'),
      findsOneWidget,
    );

    final viewport = Offset.zero & const Size(320, 568);
    void expectTappable(Finder finder, String description) {
      final rect = tester.getRect(finder);
      expect(
        viewport.contains(rect.center),
        isTrue,
        reason:
            '$description center must sit inside the 320x568 viewport '
            '(was $rect)',
      );
    }

    Future<void> openDialogFromOpenSheet() async {
      await tester.ensureVisible(find.text('Reset Campaign'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset Campaign'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await openDialogFromOpenSheet();

    expect(tester.takeException(), isNull, reason: 'no overflow at 4x text');
    expect(findOrionTitle('Reset Campaign'), findsOneWidget);

    final warning = find.textContaining('whole saved profile');
    expect(warning, findsOneWidget);
    // The whole warning must be readable: scrolling to it (real gesture
    // path in production) must bring its top into the viewport.
    await tester.ensureVisible(warning);
    await tester.pumpAndSettle();
    final warningRect = tester.getRect(warning);
    expect(
      warningRect.overlaps(viewport) && warningRect.top >= viewport.top,
      isTrue,
      reason:
          'warning must be readable inside the viewport '
          '(was $warningRect)',
    );

    final cancel = find.widgetWithText(TextButton, 'Cancel');
    final reset = find.widgetWithText(TextButton, 'Reset');
    expect(cancel, findsOneWidget);
    expect(reset, findsOneWidget);
    expectTappable(cancel, 'Cancel action');
    expectTappable(reset, 'Reset action');

    // Real Cancel: dialog closes, nothing is reset. Cancel also closes
    // the settings sheet (it pops back to the map), so the Cold Heart
    // semantics is directly visible again.
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(find.textContaining('whole saved profile'), findsNothing);
    expect(find.text('Campaign reset.'), findsNothing);
    expect(find.text('Done'), findsNothing);
    expectSemanticsLabel(
      tester,
      RegExp(r'The Cold Heart.*Open'),
      findsOneWidget,
    );

    // Real Reset: confirmation path completes with no exception.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await openDialogFromOpenSheet();
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(TextButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Campaign reset.'), findsOneWidget);
    expectSemanticsLabel(
      tester,
      RegExp(r'The Cold Heart.*Locked'),
      findsOneWidget,
    );
  });

  testWidgets(
    'reset confirmation renders without scroll or overflow at 320x568 '
    'normal text',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      tester.view.physicalSize = const Size(320, 568);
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
          'characters/haruto/chibi.png',
          'characters/mio/chibi.png',
        ]) {
          await Flame.images.load(name);
        }
      });
      OrionArtDescriptor.resetSpriteCache();
      addTearDown(Flame.images.clearCache);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: orionThemeData,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.noScaling),
            child: child!,
          ),
          home: OrionGamePage(
            startOnWorldMap: true,
            firstMissionGuideStore: InMemoryFirstMissionGuideStore(
              completed: true,
            ),
            gameFeedback: const NoOpGameFeedback(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset Campaign'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final warning = find.textContaining('whole saved profile');
      expect(warning, findsOneWidget);
      // At normal scale the whole warning fits: no scrolling needed.
      expect(tester.getRect(warning).top, greaterThanOrEqualTo(0));
      final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
      final reset = tester.getRect(find.widgetWithText(TextButton, 'Reset'));
      expect(cancel.bottom, lessThanOrEqualTo(568));
      expect(reset.bottom, lessThanOrEqualTo(568));
    },
  );
}
