import 'package:flame/flame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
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
import '../support/enemy_sprite_files.dart';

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
        ...enemySpriteFiles,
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

    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();
    await openDialogFromOpenSheet();

    expect(tester.takeException(), isNull, reason: 'no overflow at 4x text');
    expect(findOrionTitle('Reset Campaign'), findsOneWidget);

    final warning = find.textContaining('whole saved profile');
    expect(warning, findsOneWidget);

    // The whole warning must be readable through the dialog's real scroll
    // path: a drag gesture must change the scroll offset, and after
    // scrolling to the end the FINAL sentence must sit fully inside the
    // scroll viewport's clip (a rect-overlaps-window check cannot see the
    // clipping, and ensureVisible does not prove a gesture works).
    final dialog = find.byKey(const ValueKey('reset-campaign-dialog'));
    final scrollableFinder = find.descendant(
      of: dialog,
      matching: find.byType(Scrollable),
    );
    final scrollPosition = tester
        .state<ScrollableState>(scrollableFinder)
        .position;
    expect(
      scrollPosition.maxScrollExtent,
      greaterThan(0),
      reason: 'at 4x text the warning outgrows the dialog and must scroll',
    );

    final paragraph = tester.renderObject<RenderParagraph>(warning);
    final plain = paragraph.text.toPlainText();
    const finalSentence = 'This cannot be undone.';
    final sentenceStart = plain.indexOf(finalSentence);
    expect(sentenceStart, greaterThanOrEqualTo(0));
    final sentenceSelection = TextSelection(
      baseOffset: sentenceStart,
      extentOffset: sentenceStart + finalSentence.length,
    );

    Rect sentenceRect() {
      final boxes = paragraph.getBoxesForSelection(sentenceSelection);
      expect(boxes, isNotEmpty);
      // The paragraph moves with the scroll offset: resolve its origin on
      // every call so the rect is never stale.
      final origin = paragraph.localToGlobal(Offset.zero);
      return Rect.fromLTRB(
        origin.dx + boxes.first.left,
        origin.dy + boxes.first.top,
        origin.dx + boxes.last.right,
        origin.dy + boxes.last.bottom,
      );
    }

    Rect clipRect() => tester.getRect(scrollableFinder);

    // Before scrolling the final sentence is clipped by the viewport.
    final unscrolled = sentenceRect();
    final unscrolledClip = clipRect();
    expect(
      unscrolled.bottom,
      greaterThan(unscrolledClip.bottom),
      reason:
          'the final warning sentence must start clipped at 4x text '
          '(otherwise the scroll assertions prove nothing)',
    );

    // Real scroll gesture on the visible viewport area (the user's finger
    // lands on the clipped warning region — the raw Text rect center sits
    // outside the clip at 4x): the drag must move the offset, and reaching
    // the end must bring the final sentence fully inside the clip.
    await tester.drag(scrollableFinder, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(
      scrollPosition.pixels,
      greaterThan(0),
      reason: 'a real drag gesture must change the scroll offset',
    );
    // Bounded convergence: each drag of 2000px must advance the offset; a
    // dozen iterations reaching maxScrollExtent is far beyond any real
    // 4x-text dialog, and an unbounded loop would hang on a regression
    // where the offset stops changing.
    var dragAttempts = 0;
    while (scrollPosition.pixels < scrollPosition.maxScrollExtent) {
      expect(
        dragAttempts,
        lessThan(12),
        reason:
            'the scroll offset stopped advancing before reaching the '
            'end of the warning (pixels ${scrollPosition.pixels} / '
            '${scrollPosition.maxScrollExtent} after $dragAttempts drags)',
      );
      dragAttempts += 1;
      await tester.drag(scrollableFinder, const Offset(0, -2000));
      await tester.pumpAndSettle();
    }
    final scrolled = sentenceRect();
    final scrolledClip = clipRect();
    expect(
      scrolled.top >= scrolledClip.top &&
          scrolled.bottom <= scrolledClip.bottom,
      isTrue,
      reason:
          'the final warning sentence must be fully visible inside the '
          'scroll viewport after scrolling to the end '
          '(sentence $scrolled, clip $scrolledClip)',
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
    await tester.tap(findOrionTooltip('Settings'));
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
          ...enemySpriteFiles,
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

      await tester.tap(findOrionTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset Campaign'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final warning = find.textContaining('whole saved profile');
      expect(warning, findsOneWidget);
      // At normal scale the whole warning fits: the dialog's scrollable has
      // no scrollable extent at all (scrolling is unnecessary).
      expect(tester.getRect(warning).top, greaterThanOrEqualTo(0));
      final scrollPosition = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('reset-campaign-dialog')),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      expect(
        scrollPosition.maxScrollExtent,
        lessThanOrEqualTo(0),
        reason: 'at normal text scale the warning must fit without scrolling',
      );
      final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
      final reset = tester.getRect(find.widgetWithText(TextButton, 'Reset'));
      expect(cancel.bottom, lessThanOrEqualTo(568));
      expect(reset.bottom, lessThanOrEqualTo(568));
    },
  );
}
