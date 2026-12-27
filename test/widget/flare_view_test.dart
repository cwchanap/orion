import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/flare_rules.dart';
import 'package:orion/game/ui/character_detail_parts.dart';
import 'package:orion/game/ui/flare_view.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_menu_shell.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/orion_scroll_view.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/game/util/format.dart';
import 'package:orion/l10n/app_localizations.dart';
import 'package:orion/l10n/app_localizations_delegates.dart';

import '../support/orion_finders.dart';
import '../support/backdrop_cover_probe.dart';
import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';

const _productViewport = Size(390, 844);

FlareDraw _newDraw(Character character) =>
    FlareDraw(character: character, isNew: true, scripRefund: 0);

FlareDraw _duplicateDraw(Character character) => FlareDraw(
  character: character,
  isNew: false,
  scripRefund: GameBalance.flareDuplicateScripRefund[character.rank]!,
);

/// A ten-draw batch matching artboard 13's shape: two new recruits and
/// eight refunded duplicates interleaved in pull order. Draw 3 is the
/// S-rank duplicate so the widest caption, `+2,000`, rides the grid.
FlareBatch _tenDrawBatch() => FlareBatch([
  _duplicateDraw(Character.haruto),
  _newDraw(Character.kaito),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.hikari),
  _newDraw(Character.tetsuo),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
]);

/// Ten duplicates: no recruits, every draw traded back.
FlareBatch _allDuplicateBatch() => FlareBatch([
  for (var i = 0; i < 10; i += 1) _duplicateDraw(Character.haruto),
]);

/// A ten-draw batch with a single new recruit among duplicates.
FlareBatch _oneRecruitBatch() => FlareBatch([
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
  _newDraw(Character.kaito),
  _duplicateDraw(Character.hikari),
  _duplicateDraw(Character.tetsuo),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
]);

/// Three recruits interleaved with duplicates.
FlareBatch _threeRecruitBatch() => FlareBatch([
  _newDraw(Character.kaito),
  _duplicateDraw(Character.haruto),
  _newDraw(Character.tetsuo),
  _duplicateDraw(Character.mio),
  _newDraw(Character.sayo),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
]);

/// Five recruits: the hero row shows the first three, and the last two
/// (elena at draw 5, rin at draw 6) must still read NEW in the grid.
FlareBatch _fiveRecruitBatch() => FlareBatch([
  _duplicateDraw(Character.haruto),
  _newDraw(Character.kaito),
  _duplicateDraw(Character.mio),
  _newDraw(Character.tetsuo),
  _newDraw(Character.sayo),
  _newDraw(Character.elena),
  _newDraw(Character.rin),
  _duplicateDraw(Character.akane),
  _duplicateDraw(Character.jin),
  _duplicateDraw(Character.shiori),
]);

/// The fire screen's column order, rarest first.
const _rarenessOrder = [
  CharacterRank.s,
  CharacterRank.a,
  CharacterRank.b,
  CharacterRank.c,
  CharacterRank.d,
  CharacterRank.e,
];

/// The fan card's visible edges for pixel sampling.
enum _CardEdge { left, right, top }

AppLocalizations get _en => lookupAppLocalizations(const Locale('en'));
AppLocalizations get _ja => lookupAppLocalizations(const Locale('ja'));

/// The fan height in the 1200px-tall, width-tight saving state of the
/// wrapping-saving test, per locale: the estimate counts the fired pack's
/// wrapping saving line at its spinner-narrowed painted width, and the
/// other pack's price line at its own icon-narrowed width (the tapped
/// pack alone shows SAVING…), so both feed the reserved height.
final _fanWithWrappedSaving = <Locale, double>{
  Locale('en'): 399.0,
  Locale('ja'): 278.0,
  Locale('zh'): 349.0,
};

/// The view's own rate format, applied to the shared table so the test
/// reads its expectations straight from [GameBalance.flareRankWeights].
String _rateLabel(CharacterRank rank) {
  final percent = GameBalance.flareRankWeights[rank]! / 100;
  return percent % 1 == 0 ? '${percent.toInt()}%' : '$percent%';
}

/// The screen's real CJK advance widths — the harness has no CJK font.
ThemeData _cjkTheme() {
  final base = orionThemeData;
  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamilyFallback: const [cjkMetricsFamily],
    ),
  );
}

/// Registers the CJK metrics font as a second face of the title style's
/// own fallback family. [OrionTypography.title] hard-codes
/// `fontFamilyFallback: ['ChakraPetch']`, so the theme-level fallback
/// ([_cjkTheme]/[loadCjkMetricsFont]) never reaches it — without this
/// loader a CJK heading paints the harness's 0.59em notdef boxes and any
/// "it fits/wraps" assertion is measured 40% narrower than a device.
Future<void> loadCjkTitleMetrics() async {
  final loader = FontLoader('ChakraPetch')
    ..addFont(
      Future.value(
        ByteData.view(
          File('test/support/fonts/cjk_metrics.ttf').readAsBytesSync().buffer,
        ),
      ),
    );
  await loader.load();
}

Finder _fireButton(int count) => find.byKey(ValueKey('flare-fire-$count'));
Finder get _fan => find.byKey(const ValueKey('flare-fan'));
Finder _fanCard(String member) => find.byKey(ValueKey('flare-fan-$member'));
Finder get _guaranteeLine => find.byKey(const ValueKey('flare-guarantee-line'));
Finder get _fireScrollable => find.descendant(
  of: find.byType(OrionScrollView),
  matching: find.byType(Scrollable),
);
Finder get _resultScrollable => find.descendant(
  of: find.byType(OrionScrollView),
  matching: find.byType(Scrollable),
);

/// The result content's margins inside the scroll region's padded
/// content box — the painted distances from the region's top padding
/// (8) to the heading and from the region's bottom padding (12) to the
/// summary — plus the region's scroll extent. The scroll padding is
/// fixed chrome the brief keeps, so centring equalizes the margins
/// inside it, exactly where the mockup's `justify-content: center`
/// distributes the free space (inside the padding box).
({double top, double bottom, double maxScrollExtent}) _resultContentMargins(
  WidgetTester tester,
  Finder heading,
) {
  final region = tester.getRect(_resultScrollable);
  final summaryBottom = tester
      .getRect(find.byKey(const ValueKey('flare-summary')))
      .bottom;
  return (
    top: tester.getRect(heading).top - region.top - 8,
    bottom: region.bottom - summaryBottom - 12,
    maxScrollExtent: tester
        .state<ScrollableState>(_resultScrollable)
        .position
        .maxScrollExtent,
  );
}

Future<void> _pumpFlare(
  WidgetTester tester, {
  int scrip = 0,
  bool firstTenFlareEligible = false,
  FlareBatch? result,
  bool isSavingProgress = false,

  /// Simulates the page's real contract: reports whether the purchase
  /// was accepted. Defaults to accepting.
  bool Function(int)? onFire,
  VoidCallback? onResultDone,
  VoidCallback? onOpenRoster,
  Size viewport = _productViewport,
  double devicePixelRatio = 1,
  TextScaler textScaler = TextScaler.noScaling,
  Locale? locale,
  ThemeData? theme,

  /// Simulates the menu shell: the view is constrained to this height
  /// while MediaQuery still reports the full [viewport] size, so the
  /// screen's own compactness decision (`sizeOf.height < 740`) matches
  /// the page's — compact comes from the screen, the box from the shell.
  double? shellViewportHeight,

  /// Hosts the view in the real [OrionMenuShell] the way the page does —
  /// the body box the shell hands the view (~427 px at 568) is the
  /// constraint the results actually lay out under.
  bool realShell = false,

  /// Pumps the real [OrionMenuShell] with a message strip over the view —
  /// the actual constraint a save-failure banner imposes on the screen,
  /// instead of shrinking the simulated screen.
  String? shellFeedback,

  /// Wraps the view in a [RepaintBoundary] so a test can rasterize the
  /// painted scene and sample pixels.
  GlobalKey? repaintBoundaryKey,
}) async {
  await loadRealFonts();
  // physicalSize is the pixel count: keep the stated [viewport] logical at
  // any density, or a DPR of 3 silently shrinks it to a third.
  tester.view.physicalSize = viewport * devicePixelRatio;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);
  Widget home = FlareView(
    scrip: scrip,
    firstTenFlareEligible: firstTenFlareEligible,
    result: result,
    isSavingProgress: isSavingProgress,
    onFire: onFire,
    onResultDone: onResultDone,
    onOpenRoster: onOpenRoster,
  );
  if (shellViewportHeight != null) {
    home = Align(
      // Align hands the box loose constraints — the route's own
      // tight screen constraints would flatten the shell SizedBox.
      child: SizedBox(height: shellViewportHeight, child: home),
    );
  } else if (realShell) {
    home = OrionMenuShell(
      destination: OrionMenuDestination.flare,
      medalEarned: 0,
      medalTotal: 0,
      scrip: scrip,
      onDestinationSelected: (_) {},
      onOpenSettings: () {},
      child: home,
    );
  } else if (shellFeedback != null) {
    home = OrionMenuShell(
      destination: OrionMenuDestination.flare,
      medalEarned: 0,
      medalTotal: 0,
      scrip: scrip,
      onDestinationSelected: (_) {},
      onOpenSettings: () {},
      feedback: shellFeedback,
      child: home,
    );
  }
  if (repaintBoundaryKey != null) {
    home = RepaintBoundary(key: repaintBoundaryKey, child: home);
  }
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme ?? orionThemeData,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

/// Awaits the real decodes behind every [Image] under [finder]: resolves the
/// widget's own provider and returns only when its stream has delivered a
/// frame. Each wait is bounded (10 s) and the listener is removed on frame,
/// error and timeout, so a stream that never delivers fails the test naming
/// its provider instead of hanging until the outer test timeout. The test
/// binding's FakeAsync never finishes an asset decode started during a plain
/// pump — `pumpAndSettle` returns first and the mounted portraits would
/// still paint their empty hull background — so the real wait must run
/// inside [tester.runAsync]. Returns the number of frames delivered.
Future<int> _awaitImageFrames(WidgetTester tester, Finder finder) async {
  var frames = 0;
  String? failure;
  await tester.runAsync(() async {
    for (final element in finder.evaluate()) {
      final provider = (element.widget as Image).image;
      final stream = provider.resolve(createLocalImageConfiguration(element));
      final delivered = Completer<void>();
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          if (!delivered.isCompleted) delivered.complete();
          info.dispose();
        },
        onError: (Object error, StackTrace? stackTrace) {
          if (!delivered.isCompleted) {
            delivered.completeError(error, stackTrace);
          }
        },
      );
      stream.addListener(listener);
      try {
        await delivered.future.timeout(const Duration(seconds: 10));
      } on TimeoutException {
        failure = 'image stream for $provider never delivered a frame';
        return;
      } catch (error) {
        failure = 'image stream for $provider failed: $error';
        return;
      } finally {
        stream.removeListener(listener);
      }
      frames += 1;
    }
  });
  // `fail` inside runAsync would only be reported, not thrown — the zone
  // swallows callback errors. Fail the test out here, naming the provider.
  if (failure != null) fail(failure!);
  return frames;
}

/// The leftmost (or rightmost) painted x of all four transformed corners —
/// a rotated card's painted extent, not its unrotated layout rect.
double _paintedEdgeX(WidgetTester tester, Finder finder, {required bool left}) {
  final box = tester.renderObject<RenderBox>(finder);
  final xs = [
    for (final (fx, fy) in const [
      (0.0, 0.0),
      (1.0, 0.0),
      (0.0, 1.0),
      (1.0, 1.0),
    ])
      box.localToGlobal(Offset(box.size.width * fx, box.size.height * fy)).dx,
  ];
  return left ? xs.reduce(math.min) : xs.reduce(math.max);
}

/// The codex paragraph assertion over the whole flare view: no RichText is
/// cut off (an ellipsis the layout harness would not notice) or leaves the
/// screen. The layout test only throws on overflow; this reads the paint.
void expectNoCutParagraphs(WidgetTester tester, String at) {
  final screen = tester.view.physicalSize.width;
  for (final element
      in find
          .descendant(
            of: find.byType(FlareView),
            matching: find.byType(RichText),
          )
          .evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '"$text" is cut off at $at',
    );
    final left = paragraph.localToGlobal(Offset.zero).dx;
    final right = paragraph.localToGlobal(Offset(paragraph.size.width, 0)).dx;
    expect(
      left >= -0.5 && right <= screen + 0.5,
      isTrue,
      reason: '"$text" leaves the screen at $at ($left..$right)',
    );
  }
}

/// Every paragraph painted inside a result card stays inside that card's
/// painted bounds and paints its whole text — no `maxLines` truncation or
/// ellipsis. The cards clip their children, so a caption that outgrew the
/// card would be cut rather than painted outside; a `maxLines`/ellipsis
/// caption could stay inside while dropping its tail. Both would defeat
/// "never cut" silently — this reads the paint, which the layout harness
/// would not notice.
void _expectCaptionsInsideCards(WidgetTester tester, String at) {
  final heroes = find
      .byWidgetPredicate(
        (widget) => widget.key?.toString().contains('flare-hero-') ?? false,
      )
      .evaluate();
  expect(heroes, isNotEmpty, reason: 'a result card to check at $at');
  for (final hero in heroes) {
    final cardBox = hero.renderObject! as RenderBox;
    final card = cardBox.localToGlobal(Offset.zero) & cardBox.size;
    for (final text
        in find
            .descendant(
              of: find.byWidget(hero.widget),
              matching: find.byType(RichText),
            )
            .evaluate()) {
      final box = text.renderObject! as RenderParagraph;
      expect(
        box.didExceedMaxLines,
        isFalse,
        reason:
            '"${box.text.toPlainText()}" is truncated at $at — a caption '
            'may wrap inside its card, never be cut',
      );
      final rect = Rect.fromPoints(
        box.localToGlobal(Offset.zero),
        box.localToGlobal(Offset(box.size.width, box.size.height)),
      );
      final grown = rect.inflate(0.5);
      expect(
        grown.left >= card.left - 0.5 &&
            grown.top >= card.top - 0.5 &&
            grown.right <= card.right + 0.5 &&
            grown.bottom <= card.bottom + 0.5,
        isTrue,
        reason:
            '"${box.text.toPlainText()}" paints $rect outside its card '
            '$card at $at — a wrapping caption must grow the card, never '
            'be clipped by it',
      );
    }
  }
}

/// Every word of every recruit-card caption paints on one line: the
/// selection boxes one word produces must share a top. RenderParagraph
/// exposes no public line metrics on this Flutter; max-height selection
/// boxes per word do — a word broken across lines paints boxes with
/// distinct tops (the house line-counting pattern).
void _expectHeroWordsWhole(WidgetTester tester, String at) {
  final heroes = find
      .byWidgetPredicate(
        (widget) => widget.key?.toString().contains('flare-hero-') ?? false,
      )
      .evaluate();
  expect(heroes, isNotEmpty, reason: 'a recruit card to check at $at');
  for (final hero in heroes) {
    final member = (hero.widget.key! as ValueKey<String>).value;
    for (final element
        in find
            .descendant(
              of: find.byWidget(hero.widget),
              matching: find.byType(RichText),
            )
            .evaluate()) {
      final paragraph = element.renderObject! as RenderParagraph;
      final text = paragraph.text.toPlainText();
      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason:
            '"$text" is truncated at $at — $member\'s caption may wrap, '
            'never be cut',
      );
      var start = 0;
      while (start < text.length) {
        while (start < text.length &&
            (text[start] == ' ' || text[start] == '\n')) {
          start += 1;
        }
        if (start >= text.length) break;
        var end = start;
        while (end < text.length && text[end] != ' ' && text[end] != '\n') {
          end += 1;
        }
        final tops = paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: start, extentOffset: end),
              boxHeightStyle: ui.BoxHeightStyle.max,
            )
            .map((box) => box.top)
            .toSet();
        expect(
          tops,
          isNotEmpty,
          reason:
              '"${text.substring(start, end)}" paints no selection boxes '
              'in "$text" — $member, $at: a whole word must paint',
        );
        for (final top in tops) {
          expect(
            (top - tops.first).abs() < 0.5,
            isTrue,
            reason:
                '"${text.substring(start, end)}" breaks mid-word in '
                '"$text" — R5, $member, $at',
          );
        }
        start = end;
      }
    }
  }
}

/// The 150 px whole-word boundary scale, derived from the recruit
/// row's own measured minimum: seeded at 150 / minAt1x, then refined
/// against live measurements — the minimum is affine in the scale
/// (glyph widths scale, the outcome's letterSpacing and the caption
/// padding do not) — in 0.02-down / 0.01-up steps until the measured
/// minimum crosses the cap. Returns the greatest scale whose measured
/// minimum still fits 150 px.
double _deriveWholeWordBoundaryScale(
  double Function(TextScaler scaler) minCardWidthAt,
) {
  final minAt1x = minCardWidthAt(TextScaler.noScaling);
  expect(minAt1x, greaterThan(0), reason: 'the measured minimum at 1x');
  // The search is bounded: changed metrics could keep the measured
  // minimum below 150 at every sampled scale (or above it everywhere
  // below the seed) — 64 probes and a positive scale floor bound both
  // refinement directions, and the explicit failures tell the next
  // reader the seed, the last scale tried and its measurement instead
  // of hanging or tripping TextScaler's own non-positive assertion.
  const maxProbes = 64;
  const minScale = 0.05;
  final seed = 150 / minAt1x;
  // Invariant through both loops: `measured` is the minimum at `sFit`,
  // and every next scale is floor- and budget-checked before it is
  // measured — so a failure always pairs a scale with its own
  // measurement, never with the next scale's.
  var probes = 0;
  var sFit = seed;
  var measured = minCardWidthAt(TextScaler.linear(sFit));
  while (measured > 150) {
    final next = sFit - 0.02;
    if (next < minScale) {
      fail(
        'boundary search did not converge: the measured minimum never '
        'reached 150 px — seeded at ${seed}x, the last scale tried '
        'was ${sFit}x measuring $measured px, and the next step '
        '${next}x would fall below the $minScale floor',
      );
    }
    if (probes >= maxProbes) {
      fail(
        'boundary search did not converge: the measured minimum never '
        'reached 150 px within $maxProbes probes — seeded at ${seed}x, '
        'the last scale tried was ${sFit}x measuring $measured px',
      );
    }
    probes += 1;
    sFit = next;
    measured = minCardWidthAt(TextScaler.linear(sFit));
  }
  while (true) {
    final next = sFit + 0.01;
    if (next < minScale) {
      fail(
        'boundary search did not converge: the measured minimum never '
        'rose past 150 px — seeded at ${seed}x, the last scale tried '
        'was ${sFit}x measuring $measured px, and the next step '
        '${next}x would fall below the $minScale floor',
      );
    }
    if (probes >= maxProbes) {
      fail(
        'boundary search did not converge: the measured minimum never '
        'rose past 150 px within $maxProbes probes — seeded at '
        '${seed}x, the last scale tried was ${sFit}x measuring '
        '$measured px',
      );
    }
    probes += 1;
    final nextMeasured = minCardWidthAt(TextScaler.linear(next));
    if (nextMeasured > 150) {
      break;
    }
    sFit = next;
    measured = nextMeasured;
  }
  return sFit;
}

/// The settled style the hero row paints with: the state's own context
/// sits above the Material and would under-measure (see
/// [FlareView.build]).
DefaultTextStyle _ambientUnderMaterial(WidgetTester tester) {
  return DefaultTextStyle.of(
    tester.element(
      find.descendant(
        of: find.byType(FlareView),
        matching: find.byType(SafeArea),
      ),
    ),
  );
}

/// The widest word of [text] the break iterator draws at [style],
/// measured the way a single line measures (painter width, before the
/// row's ceil + 1 guard): the engine draws the words, the painter
/// measures the widest one alone.
double _widestWordWidth(
  String text,
  TextStyle style,
  DefaultTextStyle ambient,
  TextScaler textScaler,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: ambient.style.merge(style)),
    textDirection: ui.TextDirection.ltr,
    textScaler: textScaler,
  )..layout();
  final measured = <int>{};
  var widest = 0.0;
  for (var offset = 0; offset <= text.length; offset += 1) {
    final range = painter.getWordBoundary(TextPosition(offset: offset));
    if (range.start == range.end || !measured.add(range.start)) continue;
    final word = TextPainter(
      text: TextSpan(
        text: text.substring(range.start, range.end),
        style: ambient.style.merge(style),
      ),
      textDirection: ui.TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    widest = math.max(widest, word.width);
    word.dispose();
  }
  painter.dispose();
  return widest;
}

/// The widest whole (unwrapped) caption width painted in the hero
/// cards — the engine's intrinsic measure of each caption as one
/// full-width line.
double _widestHeroCaptionWhole(WidgetTester tester) {
  var widest = 0.0;
  for (final element
      in find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget.key?.toString().contains('flare-hero-') ?? false,
            ),
            matching: find.byType(RichText),
          )
          .evaluate()) {
    widest = math.max(
      widest,
      (element.renderObject! as RenderParagraph).getMaxIntrinsicWidth(0),
    );
  }
  return widest;
}

/// Pumps the three-recruit ten-pack in the real 320x568 shell once and
/// returns the closure measuring the recruit row's minimum card width at
/// any scale — the exact measurement `_buildHeroRow` reflows on. The
/// ambient style comes from under the Material (the state's own context
/// would under-measure, see [FlareView.build]); measuring needs no
/// further pumping. Pass [locale]/[theme] to measure in Japanese or
/// Traditional Chinese.
Future<double Function(TextScaler scaler)> _pumpHeroRowMeasure(
  WidgetTester tester, {
  Locale? locale,
  ThemeData? theme,
}) async {
  final recruits = _threeRecruitBatch().draws
      .where((draw) => draw.isNew)
      .toList();
  await _pumpFlare(
    tester,
    scrip: 2105,
    result: _threeRecruitBatch(),
    viewport: const Size(320, 568),
    realShell: true,
    locale: locale,
    theme: theme,
  );
  return (TextScaler scaler) => tester
      .state<FlareViewState>(find.byType(FlareView))
      .debugHeroMinCardWidth(
        recruits,
        ambient: _ambientUnderMaterial(tester),
        textScaler: scaler,
      );
}

/// Pumps the three-recruit ten-pack in the real 320x568 shell once at
/// 1x and derives the recruit row's 150 px whole-word boundary scale
/// from its own measured minimum. The ambient style comes from under
/// the Material (the state's own context would under-measure, see
/// [FlareView.build]); the returned closure measures the row's
/// minimum at any scale without pumping.
Future<({double sFit, double Function(TextScaler scaler) minCardWidthAt})>
_pumpBoundaryScale(WidgetTester tester) async {
  final minCardWidthAt = await _pumpHeroRowMeasure(tester);
  return (
    sFit: _deriveWholeWordBoundaryScale(minCardWidthAt),
    minCardWidthAt: minCardWidthAt,
  );
}

/// The live-region nodes in the screen's whole semantics tree — the
/// saving state's announcement must be the only one (or, for a write
/// this screen did not start, there must be none).
int _liveRegionCount(WidgetTester tester) {
  final root = tester
      .renderObject<RenderObject>(find.byType(FlareView))
      .owner!
      .semanticsOwner!
      .rootSemanticsNode!;
  return _semanticsNodes(root)
      .where((node) => node.getSemanticsData().flagsCollection.isLiveRegion)
      .length;
}

Iterable<SemanticsNode> _semanticsNodes(SemanticsNode root) sync* {
  yield root;
  final children = <SemanticsNode>[];
  root.visitChildren((child) {
    children.add(child);
    return true;
  });
  for (final child in children) {
    yield* _semanticsNodes(child);
  }
}

void main() {
  testWidgets('fire screen shows the six GameBalance rank rates, the refund '
      'range and the priced packs', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) => true);

    // The standalone header, banner copy and beacon are gone.
    expect(findOrionTitle('Signal Flare'), findsNothing);
    expect(find.text('WHO ANSWERS'), findsNothing);

    // Six columns, S to E, each value straight from the shared table.
    var previousLeft = -1.0;
    for (final rank in _rarenessOrder) {
      final label = _rateLabel(rank);
      final rateFinder = find.text(label);
      expect(rateFinder, findsOneWidget, reason: 'rate $label');
      final left = tester.getRect(rateFinder).left;
      expect(left, greaterThan(previousLeft), reason: '$rank column order');
      previousLeft = left;
    }

    // The refund line quotes the duplicate table's bounds.
    final refunds = GameBalance.flareDuplicateScripRefund.values;
    final refundMin = grouped(refunds.reduce(math.min));
    final refundMax = grouped(refunds.reduce(math.max));
    expect(
      find.text(_en.flareRefundRange(refundMin, refundMax)),
      findsOneWidget,
    );

    // Pack names above their price lines: the Scrip icon plus the grouped
    // amount — no currency word on the painted line.
    expect(find.text(_en.flareFireOneName), findsOneWidget);
    expect(
      find.descendant(
        of: _fireButton(1),
        matching: find.text(grouped(GameBalance.flareCost)),
      ),
      findsOneWidget,
    );
    expect(find.text(_en.flareFirePackName), findsOneWidget);
    expect(
      find.descendant(
        of: _fireButton(10),
        matching: find.text(
          grouped(FlareRules.guaranteedPackCount * GameBalance.flareCost),
        ),
      ),
      findsOneWidget,
    );

    // Spoken labels keep the priced forms.
    final semantics = tester.ensureSemantics();
    try {
      expect(
        find.bySemanticsLabel(_en.flareFireOne(grouped(GameBalance.flareCost))),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          _en.flareFirePack(
            FlareRules.guaranteedPackCount,
            grouped(FlareRules.guaranteedPackCount * GameBalance.flareCost),
          ),
        ),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('both fire buttons report their pack size', (tester) async {
    final fired = <int>[];
    var saving = false;
    late StateSetter setBusy;
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: StatefulBuilder(
          builder: (context, setState) {
            setBusy = setState;
            return FlareView(
              scrip: 5000,
              isSavingProgress: saving,
              onFire: (count) {
                fired.add(count);
                return true;
              },
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(_fireButton(1));
    expect(fired, [1]);
    // The fired pack holds the saving state until the write drains — a
    // same-frame tap on the other pack is ignored (the held-save test
    // pins that); only the drained write releases the claim, and the
    // other pack then reports its own size.
    setBusy(() => saving = true);
    await tester.pump();
    setBusy(() => saving = false);
    await tester.pump();
    await tester.tap(_fireButton(10));
    expect(fired, [1, 10]);
  });

  testWidgets('the guarantee line shows only while eligible, even when '
      'Fire 10 is unaffordable or a save is in flight', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) => true);
    expect(_guaranteeLine, findsNothing);

    // Profile state, not an enabled action: visible with no pack affordable.
    await _pumpFlare(
      tester,
      scrip: 30,
      onFire: (_) => true,
      firstTenFlareEligible: true,
    );
    expect(_guaranteeLine, findsOneWidget);
    expect(find.text(_en.flareGuaranteeLine), findsOneWidget);
    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
      isNull,
    );

    await _pumpFlare(
      tester,
      scrip: 5000,
      isSavingProgress: true,
      onFire: (_) => true,
      firstTenFlareEligible: true,
    );
    expect(_guaranteeLine, findsOneWidget);

    await _pumpFlare(
      tester,
      scrip: 1240,
      result: _tenDrawBatch(),
      firstTenFlareEligible: true,
    );
    expect(_guaranteeLine, findsNothing);
  });

  testWidgets("akane's chip and name paint right of hikari's card at both "
      'shell sizes in every language', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    // The shell leaves 705 px at 844 and 429 at 568 (spec §3) — the real
    // geometry, where the fan is smaller than in a bare full-screen view.
    const shells = <(Size, double)>[
      (_productViewport, 705),
      (Size(320, 568), 429),
    ];
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      final akaneName = Character.akane.displayName(l10n);
      for (final (viewport, shellHeight) in shells) {
        await _pumpFlare(
          tester,
          scrip: 1240,
          onFire: (_) => true,
          viewport: viewport,
          shellViewportHeight: shellHeight,
          locale: locale,
          theme: locale == const Locale('en') ? null : _cjkTheme(),
        );
        expect(tester.takeException(), isNull, reason: '$locale $viewport');
        final hikariRight = _paintedEdgeX(
          tester,
          _fanCard('hikari'),
          left: false,
        );
        final chip = find.descendant(
          of: _fanCard('akane'),
          matching: find.byType(CharacterRankChip),
        );
        final name = find.descendant(
          of: _fanCard('akane'),
          matching: find.text(akaneName),
        );
        // The fan card paints the short display name, not the plain name.
        expect(
          find.descendant(
            of: _fanCard('akane'),
            matching: find.text(Character.akane.nameWithoutEpithet(l10n)),
          ),
          findsNothing,
          reason: 'the fan paints the display name at $locale $viewport',
        );
        expect(
          _paintedEdgeX(tester, chip, left: true),
          greaterThan(hikariRight),
          reason: 'akane chip clear of hikari at $locale $viewport',
        );
        expect(
          _paintedEdgeX(tester, name, left: true),
          greaterThan(hikariRight),
          reason: 'akane name clear of hikari at $locale $viewport',
        );
      }
    }
  });

  testWidgets('fan names paint the short display name at a readable size '
      'at both viewports in every language', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    const shells = <(Size, double)>[
      (_productViewport, 705),
      (Size(320, 568), 429),
    ];
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      for (final (viewport, shellHeight) in shells) {
        await _pumpFlare(
          tester,
          scrip: 1240,
          onFire: (_) => true,
          viewport: viewport,
          shellViewportHeight: shellHeight,
          locale: locale,
          theme: theme,
        );
        final reason = '${locale.languageCode} ${viewport.width}';
        final members = {
          'jin': Character.jin,
          'hikari': Character.hikari,
          'akane': Character.akane,
        };
        for (final entry in members.entries) {
          final name = entry.value.displayName(l10n);
          final finder = find.descendant(
            of: _fanCard(entry.key),
            matching: find.text(name),
          );
          expect(finder, findsOneWidget, reason: '$name paints — $reason');
          // Painted at the mockup's readable 16px — one line, full size,
          // no scale-to-fit kick-in at either viewport.
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: name.length),
            boxHeightStyle: ui.BoxHeightStyle.max,
          );
          expect(boxes, isNotEmpty, reason: '$name painted — $reason');
          expect(
            boxes.map((box) => box.top.round()).toSet().length,
            1,
            reason: '$name stays on one line — $reason',
          );
          for (final box in boxes) {
            // getBoxesForSelection reports the paragraph's own
            // coordinates, before any ancestor FittedBox scaling — the
            // painted size must be measured through the paragraph's
            // global transform (the card tilt included).
            final top = paragraph.localToGlobal(Offset(box.left, box.top));
            final bottom = paragraph.localToGlobal(
              Offset(box.left, box.bottom),
            );
            expect(
              (bottom - top).distance,
              closeTo(16, 1),
              reason:
                  '$name paints at the readable 16px after any '
                  'transform — $reason',
            );
          }
        }
      }
    }
  });

  testWidgets('the fan spans the full viewport width and centres its '
      'cards', (tester) async {
    const shells = <(Size, double)>[
      (_productViewport, 705),
      (Size(320, 568), 429),
    ];
    for (final (viewport, shellHeight) in shells) {
      await _pumpFlare(
        tester,
        scrip: 1240,
        onFire: (_) => true,
        viewport: viewport,
        shellViewportHeight: shellHeight,
      );
      final reason = '${viewport.width} viewport';
      final fan = tester.getRect(_fan);
      expect(
        fan.left,
        0.0,
        reason: 'the fan starts at the viewport edge — $reason',
      );
      expect(
        fan.width,
        viewport.width,
        reason: 'the fan sizes on the full viewport width — $reason',
      );
      final hikari = tester.getRect(_fanCard('hikari'));
      expect(
        hikari.width,
        closeTo(viewport.width * .37, 1),
        reason: 'Hikari is 37% of the full width — $reason',
      );
      expect(
        hikari.top - fan.top,
        closeTo((fan.height - hikari.height) / 2, 1),
        reason: 'Hikari is centred in the fan — $reason',
      );
      // The sides are tilted: measure the unrotated layout rect through
      // the Transform ancestor, not the rotated paint bounds.
      final jinRect = tester.getRect(
        find
            .ancestor(of: _fanCard('jin'), matching: find.byType(Transform))
            .first,
      );
      expect(
        jinRect.width,
        closeTo(viewport.width * .31, 1),
        reason: 'Jin is 31% of the full width — $reason',
      );
      expect(
        jinRect.top - fan.top,
        closeTo((fan.height - jinRect.height) / 2, 1),
        reason: 'Jin is centred, not bottom-aligned — $reason',
      );
    }
  });

  testWidgets('the fan portraits stay painted while a new screen height '
      're-decodes them', (tester) async {
    final images = find.descendant(of: _fan, matching: find.byType(Image));
    final painted = find.descendant(of: _fan, matching: find.byType(RawImage));
    List<ImageProvider> providers() => [
      for (final image in tester.widgetList<Image>(images)) image.image,
    ];
    void expectPainted(String at) {
      expect(painted, findsNWidgets(3), reason: at);
      for (final raw in tester.widgetList<RawImage>(painted)) {
        expect(raw.image, isNotNull, reason: at);
      }
    }

    await _pumpFlare(tester, shellViewportHeight: 705);
    expect(await _awaitImageFrames(tester, images), 3);
    await tester.pump();
    expectPainted('before the resize');
    final before = providers();

    // The shell's feedback line takes a row: same screen, shorter view.
    await _pumpFlare(tester, shellViewportHeight: 675);
    final after = providers();
    for (var i = 0; i < 3; i += 1) {
      expect(after[i], isNot(before[i]), reason: 'the resize re-decodes');
    }
    expectPainted('right after the resize');
  });

  testWidgets('the odds panel is a plain bordered panel with plain '
      'rank-coloured letters above the rates', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) => true);
    // No sheet chrome: the cyan corner brackets belong to OrionSurface's
    // sheet role, and the panel is a plain bordered card now.
    expect(find.byType(OrionSurface), findsNothing);
    final panel = find.byKey(const ValueKey('flare-odds-panel'));
    expect(panel, findsOneWidget);
    final decoration =
        tester.widget<Container>(panel).decoration! as BoxDecoration;
    expect(
      decoration.border,
      isNotNull,
      reason: 'a plain border frames the panel',
    );
    // Plain letters in their rank colour — no chip plates inside the panel.
    expect(
      find.descendant(of: panel, matching: find.byType(CharacterRankChip)),
      findsNothing,
    );
    for (final rank in _rarenessOrder) {
      final letter = find.descendant(
        of: panel,
        matching: find.text(rank.label),
      );
      expect(letter, findsOneWidget, reason: '${rank.label} letter');
      final uiTheme = OrionUiTheme.of(tester.element(letter));
      expect(
        tester.widget<Text>(letter).style!.color,
        rank.orionColor(uiTheme),
        reason: '${rank.label} letter wears its rank colour, no plate',
      );
      final boxes = tester
          .renderObject<RenderParagraph>(letter)
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: rank.label.length),
            boxHeightStyle: ui.BoxHeightStyle.max,
          );
      for (final box in boxes) {
        // Painted size through the global transform: a FittedBox
        // squeeze leaves the paragraph's own boxes at full size.
        final top = tester
            .renderObject<RenderParagraph>(letter)
            .localToGlobal(Offset(box.left, box.top));
        final bottom = tester
            .renderObject<RenderParagraph>(letter)
            .localToGlobal(Offset(box.left, box.bottom));
        expect(
          (bottom - top).distance,
          closeTo(20, 1),
          reason: '${rank.label} letter paints at the readable 20px',
        );
      }
    }

    // Compact screens drop the letter to 18px, per the mockup.
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) => true,
      viewport: const Size(320, 568),
      shellViewportHeight: 429,
    );
    final compactLetter = find.descendant(
      of: find.byKey(const ValueKey('flare-odds-panel')),
      matching: find.text('S'),
    );
    final compactBoxes = tester
        .renderObject<RenderParagraph>(compactLetter)
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
          boxHeightStyle: ui.BoxHeightStyle.max,
        );
    for (final box in compactBoxes) {
      // Painted size through the global transform, as above.
      final top = tester
          .renderObject<RenderParagraph>(compactLetter)
          .localToGlobal(Offset(box.left, box.top));
      final bottom = tester
          .renderObject<RenderParagraph>(compactLetter)
          .localToGlobal(Offset(box.left, box.bottom));
      expect(
        (bottom - top).distance,
        closeTo(18, 1),
        reason: 'compact letter paints at 18px',
      );
    }
  });

  testWidgets('the refund line carries its Scrip icon before the text', (
    tester,
  ) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) => true);
    final panel = find.byKey(const ValueKey('flare-odds-panel'));
    final icon = find.descendant(
      of: panel,
      matching: find.byIcon(Icons.payments_rounded),
    );
    expect(icon, findsOneWidget);
    final refunds = GameBalance.flareDuplicateScripRefund.values;
    final text = find.descendant(
      of: panel,
      matching: find.text(
        _en.flareRefundRange(
          grouped(refunds.reduce(math.min)),
          grouped(refunds.reduce(math.max)),
        ),
      ),
    );
    expect(text, findsOneWidget);
    expect(
      tester.getCenter(icon).dy,
      closeTo(tester.getCenter(text).dy, 2),
      reason: 'the icon rides on the refund line',
    );
    expect(
      tester.getCenter(icon).dx,
      lessThan(tester.getRect(text).left),
      reason: 'the icon precedes the text',
    );
  });

  testWidgets('the guarantee line is centred white text with a cyan '
      'sparkle', (tester) async {
    await _pumpFlare(
      tester,
      scrip: 30,
      onFire: (_) => true,
      firstTenFlareEligible: true,
    );
    final line = find.byKey(const ValueKey('flare-guarantee-line'));
    final icon = tester.widget<Icon>(
      find.descendant(of: line, matching: find.byIcon(Icons.auto_awesome)),
    );
    final uiTheme = OrionUiTheme.of(tester.element(line));
    expect(icon.color, uiTheme.systemCyan, reason: 'the sparkle is cyan');
    final text = tester.renderObject<RenderParagraph>(
      find.descendant(of: line, matching: find.text(_en.flareGuaranteeLine)),
    );
    expect(
      text.text.style!.color,
      uiTheme.textPrimary,
      reason: 'the guarantee text is white, not gold',
    );
    // Centred over the padded row, like the mockup (the fan is full-width,
    // so its centre is the viewport's). The painted trio is icon + gap +
    // text, so centre the span they cover.
    final fan = tester.getRect(_fan);
    final iconRect = tester.getRect(
      find.descendant(of: line, matching: find.byIcon(Icons.auto_awesome)),
    );
    final textLeft = text.localToGlobal(Offset.zero).dx;
    expect(
      (iconRect.left + textLeft + text.size.width) / 2,
      closeTo(fan.center.dx, 1),
      reason: 'the guarantee line is centred',
    );
  });

  testWidgets('pack prices paint the Scrip icon and the grouped amount in '
      'the 13px label style; reasons stay 11px prose', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) => true);
    final prices = <int, int>{
      1: GameBalance.flareCost,
      10: FlareRules.guaranteedPackCount * GameBalance.flareCost,
    };
    for (final entry in prices.entries) {
      final price = find.descendant(
        of: _fireButton(entry.key),
        matching: find.text(grouped(entry.value)),
      );
      expect(
        price,
        findsOneWidget,
        reason: 'pack ${entry.key} paints icon + amount',
      );
      expect(
        find.descendant(
          of: _fireButton(entry.key),
          matching: find.byIcon(Icons.payments_rounded),
        ),
        findsOneWidget,
        reason: 'pack ${entry.key} keeps the Scrip icon on its price line',
      );
      final style = tester.renderObject<RenderParagraph>(price).text.style!;
      expect(style.fontSize, 13, reason: 'pack ${entry.key} price at 13px');
      expect(
        style.letterSpacing,
        closeTo(1.3, 0.01),
        reason: 'pack ${entry.key} price in the label style',
      );
    }
    // No currency word on the painted price line.
    expect(
      find.text(_en.commonScripSemantics(grouped(GameBalance.flareCost))),
      findsNothing,
    );

    // A disabled reason keeps the 11px prose style.
    await _pumpFlare(tester, scrip: 30, onFire: (_) => true);
    final reason = find.descendant(
      of: _fireButton(10),
      matching: find.text(_en.commonNeedsScrip(grouped(1000))),
    );
    expect(reason, findsOneWidget);
    final reasonStyle = tester
        .renderObject<RenderParagraph>(reason)
        .text
        .style!;
    expect(reasonStyle.fontSize, 11, reason: 'the reason stays at 11px');
  });

  testWidgets('both packs take the taller height when a disabled reason '
      'wraps at larger text', (tester) async {
    const cases = <(Size, double, double)>[
      (Size(320, 568), 429, 1.3),
      (_productViewport, 705, 1.5),
    ];
    for (final (viewport, shellHeight, scale) in cases) {
      await _pumpFlare(
        tester,
        scrip: 30,
        onFire: (_) => true,
        viewport: viewport,
        shellViewportHeight: shellHeight,
        textScaler: TextScaler.linear(scale),
      );
      final reason = '$viewport at ${scale}x';
      final one = tester.getRect(_fireButton(1));
      final ten = tester.getRect(_fireButton(10));
      // Side by side: name and price still fit their halves...
      expect(
        one.right,
        lessThan(ten.left),
        reason: 'packs stay side by side — $reason',
      );
      // ...but the NEEDS reason wraps inside Fire 10.
      final reasonText = find.descendant(
        of: _fireButton(10),
        matching: find.text(_en.commonNeedsScrip(grouped(1000))),
      );
      expect(reasonText, findsOneWidget, reason: 'reason — $reason');
      final paragraph = tester.renderObject<RenderParagraph>(reasonText);
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: paragraph.text.toPlainText().length,
            ),
            boxHeightStyle: ui.BoxHeightStyle.max,
          )
          .map((box) => box.top.round())
          .toSet();
      expect(
        lines.length,
        greaterThan(1),
        reason: 'the reason wraps — $reason',
      );
      // And both packs share the taller height — Expanded alone equalizes
      // widths, so the row must stretch to the wrapped pack's height.
      expect(one.height, ten.height, reason: 'equal pack heights — $reason');
      expect(tester.takeException(), isNull, reason: reason);
    }
  });

  testWidgets('the Japanese and Chinese refund lines use the mockup\'s '
      'short copy and stay on one line at 320', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    const expected = <String, String>{
      'ja': '重複はランクに応じて{min}〜{max}スクリップ還元',
      'zh': '重複成員依評級退還 {min}–{max} 營券',
    };
    for (final locale in const [Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      expect(
        l10n.flareRefundRange('{min}', '{max}'),
        expected[locale.languageCode],
        reason: '${locale.languageCode} keeps the mockup\'s wording',
      );
      await _pumpFlare(
        tester,
        scrip: 30,
        onFire: (_) => true,
        viewport: const Size(320, 568),
        shellViewportHeight: 429,
        locale: locale,
        theme: _cjkTheme(),
      );
      final refunds = GameBalance.flareDuplicateScripRefund.values;
      final line = l10n.flareRefundRange(
        grouped(refunds.reduce(math.min)),
        grouped(refunds.reduce(math.max)),
      );
      final paragraph = tester.renderObject<RenderParagraph>(find.text(line));
      final tops = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: line.length),
            boxHeightStyle: ui.BoxHeightStyle.max,
          )
          .map((box) => box.top.round())
          .toSet();
      expect(
        tops.length,
        1,
        reason: '${locale.languageCode} refund line paints one line at 320',
      );
    }
  });

  testWidgets('the packs stack when the widest name or price misses the '
      'painted half-row, measured with the settled style', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);

    // The single-line width of a painted Text, at its live text scale and
    // merged style — what the stacking rule must compare against the cell.
    double paintedLineWidth(Finder finder) {
      final paragraph = tester.renderObject<RenderParagraph>(finder);
      final painter = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(tester.element(finder)),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      // At a wide viewport both packs sit side by side: measure the widest
      // stacking line the row paints — each name, and each price with its
      // Scrip icon beside it.
      await _pumpFlare(
        tester,
        scrip: 5000,
        onFire: (_) => true,
        viewport: const Size(600, 800),
        locale: locale,
        theme: theme,
      );
      final widest = [
        paintedLineWidth(find.text(l10n.flareFireOneName)),
        paintedLineWidth(find.text(l10n.flareFirePackName)),
        paintedLineWidth(find.text(grouped(GameBalance.flareCost))) + 20,
        paintedLineWidth(
              find.text(
                grouped(FlareRules.guaranteedPackCount * GameBalance.flareCost),
              ),
            ) +
            20,
      ].reduce(math.max);
      // The painted row loses 14px to the scroll padding; the buggy helper
      // that measures the full viewport sees a 14px wider cell. Land
      // mid-gap: the widest line must miss the painted half-cell but fit
      // the padded one, so the only correct answer is to stack.
      final viewport = Size(2 * (widest + 27), 800);
      await _pumpFlare(
        tester,
        scrip: 5000,
        onFire: (_) => true,
        viewport: viewport,
        locale: locale,
        theme: theme,
      );
      final one = tester.getRect(_fireButton(1));
      final ten = tester.getRect(_fireButton(10));
      expect(
        one.top,
        lessThan(ten.top),
        reason: '$locale stacks at ${viewport.width}px (widest line $widest)',
      );
    }
  });

  testWidgets('every fan card paints its rank-colour edge over the '
      'portrait art', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) => true);
    final members = {
      'jin': Character.jin,
      'hikari': Character.hikari,
      'akane': Character.akane,
    };
    for (final entry in members.entries) {
      final card = _fanCard(entry.key);
      final expectedColor = entry.value.rank
          .orionColor(OrionUiTheme.of(tester.element(card)))
          .withValues(alpha: .8);
      final stack = tester.widget<Stack>(
        find.descendant(of: card, matching: find.byType(Stack)),
      );
      final children = stack.children;
      final artIndex = children.indexWhere(
        (child) => child is OrionAtlasSprite,
      );
      expect(artIndex, isNot(-1), reason: '${entry.key} art in the stack');
      final edgeIndex = children.indexWhere((child) {
        if (child is! Positioned) return false;
        Widget? inner = child.child;
        if (inner is IgnorePointer) inner = inner.child;
        return inner is DecoratedBox && inner.decoration is ShapeDecoration;
      });
      expect(
        edgeIndex,
        greaterThan(artIndex),
        reason: '${entry.key} rank edge paints after the clipped art',
      );
      final edge =
          ((children[edgeIndex] as Positioned).child as IgnorePointer).child
              as DecoratedBox;
      final shape =
          (edge.decoration as ShapeDecoration).shape as BeveledRectangleBorder;
      expect(
        shape.side.color,
        expectedColor,
        reason: '${entry.key} edge wears its rank colour',
      );
      expect(
        shape.side.width,
        greaterThanOrEqualTo(1),
        reason: '${entry.key} edge is painted, not zero-width',
      );
    }
  });

  testWidgets('the rank edge lands on the painted pixels over the '
      'portrait art', (tester) async {
    // The order test above pins the widget tree; this one rasterizes the
    // scene and samples the bevelled edge itself — clipping or later
    // painting that hid the stroke would fail here, not there.
    final boundaryKey = GlobalKey();
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) => true,
      repaintBoundaryKey: boundaryKey,
    );
    // The fan paints resized Image.asset portraits, not the sprite
    // FutureBuilder — await each card's own decode, or the capture races the
    // frames' delivery and samples the cards' empty hull background.
    final fanImages = find.descendant(of: _fan, matching: find.byType(Image));
    expect(fanImages, findsNWidgets(3), reason: 'one portrait per card');
    final frames = await _awaitImageFrames(tester, fanImages);
    expect(
      frames,
      fanImages.evaluate().length,
      reason: 'every fan portrait decode delivered a frame before the capture',
    );
    await tester.pumpAndSettle();
    late ByteData pixels;
    late int width;
    await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      width = image.width;
      pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      image.dispose();
    });
    int channel(int x, int y, int c) =>
        pixels.getUint8((y * width + x) * 4 + c);

    // Only the edges the fan leaves visible: Hikari covers Jin's right
    // and Akane's left — the tucked 5% strip.
    const visibleEdges = <String, Set<_CardEdge>>{
      'jin': {_CardEdge.left, _CardEdge.top},
      'hikari': {_CardEdge.left, _CardEdge.right, _CardEdge.top},
      'akane': {_CardEdge.right, _CardEdge.top},
    };
    final members = {
      'jin': Character.jin,
      'hikari': Character.hikari,
      'akane': Character.akane,
    };
    for (final entry in members.entries) {
      final card = _fanCard(entry.key);
      final box = tester.renderObject<RenderBox>(card);
      final stroke = entry.value.rank
          .orionColor(OrionUiTheme.of(tester.element(card)))
          .withValues(alpha: .8);
      // The stroke is 80% rank colour over whatever it covers, so every
      // edge pixel sits in [0.8C, 0.8C + 0.2·255] per channel, with a
      // little antialiasing slack on both ends. A hidden, clipped or
      // unpainted edge samples as portrait art or the hull background —
      // far below that band.
      bool inRankBand(int x, int y) {
        final expected = [stroke.r * 255, stroke.g * 255, stroke.b * 255];
        for (var c = 0; c < 3; c++) {
          final value = channel(x, y, c);
          if (value < expected[c] * .8 - 8 || value > expected[c] * .8 + 53) {
            return false;
          }
        }
        return true;
      }

      for (final edge in visibleEdges[entry.key]!) {
        for (final along in const [0.3, 0.5, 0.7]) {
          final local = switch (edge) {
            _CardEdge.left => Offset(0.75, box.size.height * along),
            _CardEdge.right => Offset(
              box.size.width - 0.75,
              box.size.height * along,
            ),
            _CardEdge.top => Offset(box.size.width * along, 0.75),
          };
          final global = box.localToGlobal(local);
          final x = global.dx.round();
          final y = global.dy.round();
          expect(
            inRankBand(x, y),
            isTrue,
            reason:
                '${entry.key} $edge pixel ($x, $y) wears the rank stroke '
                'over the art',
          );
        }
      }

      // Just inside: the portrait art itself, not the edge stroke, not an
      // empty hull background and not a rank-coloured fill.
      final rankBase = entry.value.rank.orionColor(
        OrionUiTheme.of(tester.element(card)),
      );
      final hull = OrionUiTheme.of(tester.element(card)).hullBlack;
      final base = [rankBase.r * 255, rankBase.g * 255, rankBase.b * 255];
      final hullChannels = [hull.r * 255, hull.g * 255, hull.b * 255];
      for (final down in const [0.45, 0.6]) {
        final global = box.localToGlobal(
          Offset(box.size.width / 2, box.size.height * down),
        );
        final x = global.dx.round();
        final y = global.dy.round();
        final channels = [channel(x, y, 0), channel(x, y, 1), channel(x, y, 2)];
        expect(
          channels.indexed.any((e) => (e.$2 - hullChannels[e.$1]).abs() > 6),
          isTrue,
          reason:
              '${entry.key} interior at ($x, $y) paints the portrait, '
              'not an empty $hull card',
        );
        expect(
          channels.indexed.any((e) => (e.$2 - base[e.$1]).abs() > 10),
          isTrue,
          reason: '${entry.key} interior at ($x, $y) is not a rank fill',
        );
      }
    }
  });

  testWidgets('each fan portrait decodes at least its painted card width and '
      'two thirds of its height, times the pixel ratio', (tester) async {
    void checkSlots(Size fanSize, double pixelRatio, String reason) {
      final hikariSlot = (
        math.min(fanSize.height * .83, 390),
        fanSize.width * .37,
      );
      final sideSlot = (
        math.min(fanSize.height * .69, 340),
        fanSize.width * .31,
      );
      for (final entry in {
        'hikari': hikariSlot,
        'jin': sideSlot,
        'akane': sideSlot,
      }.entries) {
        final (slotHeight, slotWidth) = entry.value;
        // Hikari's unrotated card pins the slot to its painted rect; the
        // tilted sides only grow their painted bounding box.
        if (entry.key == 'hikari') {
          final cardRect = tester.getRect(_fanCard(entry.key));
          expect(cardRect.width, closeTo(slotWidth, 1), reason: reason);
          expect(cardRect.height, closeTo(slotHeight, 1), reason: reason);
        }
        final sprite = tester.widget<OrionAtlasSprite>(
          find.descendant(
            of: _fanCard(entry.key),
            matching: find.byType(OrionAtlasSprite),
          ),
        );
        expect(
          sprite.cacheWidth!,
          greaterThanOrEqualTo(
            (math.max(slotWidth, slotHeight * 2 / 3) * pixelRatio).ceil(),
          ),
          reason: '${entry.key} decode at $reason',
        );
      }
    }

    for (final viewport in const [Size(390, 844), Size(800, 844)]) {
      await _pumpFlare(
        tester,
        scrip: 1240,
        onFire: (_) => true,
        viewport: viewport,
      );
      checkSlots(tester.getRect(_fan).size, 1, '$viewport at dpr 1');
    }
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) => true,
      viewport: _productViewport,
      devicePixelRatio: 3,
    );
    checkSlots(tester.getRect(_fan).size, 3, '$_productViewport at dpr 3');
  });

  testWidgets('at 320 px the packs sit side by side at the same size at 999 '
      'and 1,000 scrip', (tester) async {
    const viewport = Size(320, 568);
    for (final scrip in [999, 1000]) {
      await _pumpFlare(
        tester,
        scrip: scrip,
        onFire: (_) => true,
        viewport: viewport,
      );
      final one = tester.getRect(_fireButton(1));
      final ten = tester.getRect(_fireButton(10));
      expect(one.width, ten.width, reason: 'scrip $scrip equal widths');
      expect(one.height, ten.height, reason: 'scrip $scrip equal heights');
      expect(one.top, ten.top, reason: 'scrip $scrip same row');
      expect(
        one.right,
        lessThan(ten.left),
        reason: 'scrip $scrip side by side',
      );
      expect(tester.takeException(), isNull, reason: 'scrip $scrip');
    }
  });

  testWidgets('the fire screen fits without scrolling at default text in '
      'every language, including an unaffordable Fire 10 with the guarantee '
      'showing', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    // The shell leaves 705 px at 844 and 429 at 568 (spec §3); the shell
    // cases replay that exact geometry — compactness still reads the full
    // screen, so 390×844 runs the non-compact packs in 705 px. Bare
    // viewports re-run the layout with more room.
    final cases = <(Size, double?)>[
      (const Size(390, 844), 705),
      (const Size(320, 568), 429),
      (const Size(390, 844), null),
      (const Size(320, 568), null),
    ];
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      for (final (viewport, shellHeight) in cases) {
        await _pumpFlare(
          tester,
          scrip: 30,
          onFire: (_) => true,
          firstTenFlareEligible: true,
          viewport: viewport,
          shellViewportHeight: shellHeight,
          locale: locale,
          theme: locale == const Locale('en') ? null : _cjkTheme(),
        );
        expect(tester.takeException(), isNull, reason: '$locale $viewport');
        final position = tester
            .state<ScrollableState>(_fireScrollable)
            .position;
        expect(
          position.maxScrollExtent,
          0.0,
          reason: '$locale $viewport shell=$shellHeight fits without scrolling',
        );
        expect(
          tester.getRect(_fan).height,
          greaterThanOrEqualTo(180),
          reason: '$locale $viewport keeps the fan above its floor',
        );
      }
    }
  });

  testWidgets('the tightest case leaves the reconciled fan height in the '
      '320x568 shell', (tester) async {
    await _pumpFlare(
      tester,
      scrip: 30,
      onFire: (_) => true,
      firstTenFlareEligible: true,
      viewport: const Size(320, 568),
      shellViewportHeight: 429,
    );
    // Reconciled with the spec, which derives "about 235" (§5): every
    // stated section size holds — the compact refund line paints one line
    // at 10px beside its Scrip icon, the compact packs paint exactly 65,
    // the guarantee row 16 — but the real shell leaves less than the
    // derivation assumed for the odds panel, so the fan lands at 210.
    // Pinned beside the >=180 and no-scroll assertions above so a
    // measurement that over- or under-counts a line moves the fan and is
    // caught here.
    expect(tester.getRect(_fan).height, closeTo(210, .5));
  });

  testWidgets('at 1.5x, 2x and 3x text, at both viewports, bare and with a '
      'shell message, nothing overflows and both packs scroll into the '
      "scroll viewport's own rect, in every language", (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    const viewports = [Size(390, 844), Size(320, 568)];
    const shellMessage = 'CAMPAIGN PROGRESS UNAVAILABLE';
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      for (final viewport in viewports) {
        for (final scale in const [1.5, 2.0, 3.0]) {
          for (final feedback in const [null, shellMessage]) {
            final reason =
                '$locale $viewport ${scale}x '
                'message=${feedback != null}';
            await _pumpFlare(
              tester,
              scrip: 30,
              onFire: (_) => true,
              firstTenFlareEligible: true,
              viewport: viewport,
              textScaler: TextScaler.linear(scale),
              locale: locale,
              theme: theme,
              shellFeedback: feedback,
            );
            expect(tester.takeException(), isNull, reason: reason);
            // Reachability is judged against the scroll region's own
            // clipped viewport — under a message strip that rect is far
            // smaller than the screen, which a full-screen-height
            // comparison could not see.
            final viewportRect = tester.getRect(_fireScrollable);
            for (final count in [1, 10]) {
              await tester.scrollUntilVisible(
                _fireButton(count),
                120,
                scrollable: _fireScrollable,
              );
              final packRect = tester.getRect(_fireButton(count));
              expect(
                packRect.left,
                greaterThanOrEqualTo(viewportRect.left - 0.5),
                reason: '$reason pack $count left inside the viewport',
              );
              expect(
                packRect.right,
                lessThanOrEqualTo(viewportRect.right + 0.5),
                reason: '$reason pack $count right inside the viewport',
              );
              expect(
                packRect.top,
                greaterThanOrEqualTo(viewportRect.top - 0.5),
                reason: '$reason pack $count top inside the viewport',
              );
              expect(
                packRect.bottom,
                lessThanOrEqualTo(viewportRect.bottom + 0.5),
                reason: '$reason pack $count bottom inside the viewport',
              );
            }
          }
        }
      }
    }
  });

  testWidgets('scrip of 99, 100, 999 and 1,000 enables exactly the affordable '
      'packs, shown and spoken', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      Future<void> expectPacks(
        int scrip, {
        required bool single,
        required bool ten,
      }) async {
        await _pumpFlare(tester, scrip: scrip, onFire: (_) => true);
        expect(
          tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed,
          single ? isNotNull : isNull,
          reason: 'scrip $scrip single pack',
        );
        expect(
          tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
          ten ? isNotNull : isNull,
          reason: 'scrip $scrip ten pack',
        );
      }

      await expectPacks(99, single: false, ten: false);
      await expectPacks(GameBalance.flareCost, single: true, ten: false);
      await expectPacks(
        GameBalance.flareCost * 10 - 1,
        single: true,
        ten: false,
      );
      await expectPacks(GameBalance.flareCost * 10, single: true, ten: true);

      // A disabled pack shows its reason inside the button and speaks its
      // name with that reason.
      await _pumpFlare(tester, scrip: 500, onFire: (_) => true);
      final reason = _en.commonNeedsScrip(
        grouped(FlareRules.guaranteedPackCount * GameBalance.flareCost),
      );
      expect(find.text(reason), findsOneWidget);
      expect(
        find.text(_en.commonNeedsScrip(grouped(GameBalance.flareCost))),
        findsNothing,
      );
      expect(
        find.bySemanticsLabel(
          _en.flarePackStateSemantics(_en.flareFirePackName, reason),
        ),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a missing fire callback renders both packs inert', (
    tester,
  ) async {
    await _pumpFlare(tester, scrip: 5000);

    expect(tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed, isNull);
    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
      isNull,
    );
  });

  testWidgets('a pending save disables both packs with a readable reason', (
    tester,
  ) async {
    final fired = <int>[];
    await _pumpFlare(
      tester,
      scrip: 5000,
      isSavingProgress: true,
      onFire: (count) {
        fired.add(count);
        return true;
      },
    );

    expect(tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed, isNull);
    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
      isNull,
    );
    // Both packs carry the shared saving reason in their second line.
    expect(find.text('SAVING…'), findsNWidgets(2));

    await tester.tap(_fireButton(1));
    await tester.tap(_fireButton(10));
    expect(fired, isEmpty);
  });

  testWidgets('the fired pack keeps its spinner while the save is in flight', (
    tester,
  ) async {
    var saving = false;
    late StateSetter setBusy;
    await loadRealFonts();
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: StatefulBuilder(
          builder: (context, setState) {
            setBusy = setState;
            return FlareView(
              scrip: 5000,
              isSavingProgress: saving,
              onFire: (_) => true,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(_fireButton(1));
    setBusy(() => saving = true);
    await tester.pump();

    final firedButton = tester.widget<OrionPrimaryButton>(_fireButton(1));
    expect(firedButton.loading, isTrue);
    expect(tester.widget<OrionPrimaryButton>(_fireButton(10)).loading, isFalse);
    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
      isNull,
    );

    // Once the write drains the buttons re-enable and the spinner clears.
    setBusy(() => saving = false);
    await tester.pump();
    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed,
      isNotNull,
    );
    expect(tester.widget<OrionPrimaryButton>(_fireButton(1)).loading, isFalse);
  });

  testWidgets('the tapped pack alone shows the spinner and SAVING…, speaks '
      'it, and is the only live region; a write Flare did not start shows '
      'it on both with none', (tester) async {
    final fired = <int>[];
    final semantics = tester.ensureSemantics();
    try {
      var saving = false;
      late StateSetter setBusy;
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          home: StatefulBuilder(
            builder: (context, setState) {
              setBusy = setState;
              return FlareView(
                scrip: 5000,
                isSavingProgress: saving,
                onFire: (count) {
                  fired.add(count);
                  return true;
                },
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The second tap lands the same frame — before the page rebuilds
      // and raises isSavingProgress — and must not steal the saving
      // state from the pack the player fired first.
      await tester.tap(_fireButton(1));
      await tester.tap(_fireButton(10));
      setBusy(() => saving = true);
      await tester.pump();
      await tester.pump();

      expect(fired, [1], reason: 'the second same-frame tap is ignored');
      final one = tester.widget<OrionPrimaryButton>(_fireButton(1));
      final ten = tester.widget<OrionPrimaryButton>(_fireButton(10));
      expect(one.loading, isTrue);
      expect(one.liveRegion, isTrue);
      expect(one.onPressed, isNull);
      expect(ten.loading, isFalse);
      expect(ten.liveRegion, isFalse);
      expect(ten.onPressed, isNull);

      // Painted: only the tapped pack reads SAVING…; the other keeps its
      // price line.
      expect(
        find.descendant(
          of: _fireButton(1),
          matching: find.text(_en.commonSaving),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _fireButton(10),
          matching: find.text(_en.commonSaving),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: _fireButton(10),
          matching: find.text(grouped(1000)),
        ),
        findsOneWidget,
      );

      // Spoken: the tapped pack speaks the saving state and is the
      // screen's only live region; the other speaks its painted price.
      expect(
        find.bySemanticsLabel(
          _en.flarePackStateSemantics(_en.flareFireOneName, _en.commonSaving),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(
              find.bySemanticsLabel(
                _en.flarePackStateSemantics(
                  _en.flareFireOneName,
                  _en.commonSaving,
                ),
              ),
            )
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(
        find.bySemanticsLabel(
          _en.flareFirePack(FlareRules.guaranteedPackCount, grouped(1000)),
        ),
        findsOneWidget,
        reason: 'the non-fired pack keeps its priced spoken label',
      );
      expect(
        _liveRegionCount(tester),
        1,
        reason: 'the fired pack is the only live region on screen',
      );

      // The write drains: the packs become available again and the
      // announcement goes quiet (the save-fails path keeps working).
      setBusy(() => saving = false);
      await tester.pump();
      expect(
        tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<OrionPrimaryButton>(_fireButton(1)).liveRegion,
        isFalse,
      );

      // A write this screen did not start — nothing fired — shows
      // SAVING… on both packs, spins neither, and announces nothing.
      setBusy(() => saving = true);
      await tester.pump();
      await tester.pump();

      expect(find.text(_en.commonSaving), findsNWidgets(2));
      final oneAgain = tester.widget<OrionPrimaryButton>(_fireButton(1));
      final tenAgain = tester.widget<OrionPrimaryButton>(_fireButton(10));
      expect(oneAgain.loading, isFalse);
      expect(oneAgain.liveRegion, isFalse);
      expect(tenAgain.loading, isFalse);
      expect(tenAgain.liveRegion, isFalse);
      expect(
        _liveRegionCount(tester),
        0,
        reason: 'neither pack announces a save it did not start',
      );
      expect(
        find.bySemanticsLabel(
          _en.flarePackStateSemantics(_en.flareFireOneName, _en.commonSaving),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          _en.flarePackStateSemantics(_en.flareFirePackName, _en.commonSaving),
        ),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a tap the page rejects owns nothing: an unrelated write '
      'shows quiet SAVING… on both packs, no spinner, no live region', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      var saving = false;
      var fireCalls = 0;
      late StateSetter setBusy;
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          home: StatefulBuilder(
            builder: (context, setState) {
              setBusy = setState;
              return FlareView(
                scrip: 5000,
                isSavingProgress: saving,
                // The page's real contract: false on every rejection
                // path — here, an unrelated write (a campaign reset) is
                // already busy, so the tap is refused.
                onFire: (_) {
                  fireCalls++;
                  return false;
                },
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // A stale enabled pack: isSavingProgress still reads false on this
      // frame's widget, but the page already refuses the purchase.
      await tester.tap(_fireButton(1));
      setBusy(() => saving = true);
      await tester.pump();
      await tester.pump();

      expect(
        fireCalls,
        1,
        reason: 'the stale tap reached the page, which rejected it',
      );
      // Both packs read the quiet shared saving state — neither spins,
      // neither announces, because no purchase was accepted here.
      expect(find.text(_en.commonSaving), findsNWidgets(2));
      final one = tester.widget<OrionPrimaryButton>(_fireButton(1));
      final ten = tester.widget<OrionPrimaryButton>(_fireButton(10));
      expect(one.loading, isFalse, reason: 'the rejected tap owns nothing');
      expect(one.liveRegion, isFalse);
      expect(ten.loading, isFalse);
      expect(ten.liveRegion, isFalse);
      expect(
        _liveRegionCount(tester),
        0,
        reason: 'a save Flare did not start announces nothing',
      );
      expect(
        find.bySemanticsLabel(
          _en.flarePackStateSemantics(_en.flareFireOneName, _en.commonSaving),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          _en.flarePackStateSemantics(_en.flareFirePackName, _en.commonSaving),
        ),
        findsOneWidget,
      );

      // The write drains: both packs re-enable — no claim to release.
      setBusy(() => saving = false);
      await tester.pump();
      expect(
        tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
        isNotNull,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('the held save captures at both shell sizes for AC4', (
    tester,
  ) async {
    await tester.runAsync(loadRealFonts);
    for (final viewport in const [_productViewport, Size(320, 568)]) {
      // Drop any sprite memo inherited from an earlier test in this
      // process: a decode started under another test's FakeAsync zone
      // never completes, and the backdrop FutureBuilder would stay on
      // its empty branch — void black — no matter how carefully the
      // cache is warmed later (see OrionArtDescriptor.resetSpriteCache).
      OrionArtDescriptor.resetSpriteCache();
      var saving = false;
      late StateSetter setBusy;
      final boundaryKey = GlobalKey();
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          // Evidence frame: hide the debug banner that would otherwise
          // stamp the top-right corner of the capture.
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: boundaryKey,
            child: StatefulBuilder(
              builder: (context, setState) {
                setBusy = setState;
                // The shell is the real host: the fan and the packs
                // must lay out inside its body box, the way the page
                // embeds the view — not against the full viewport.
                return OrionMenuShell(
                  destination: OrionMenuDestination.flare,
                  medalEarned: 0,
                  medalTotal: 0,
                  scrip: 5000,
                  onDestinationSelected: (_) {},
                  onOpenSettings: () {},
                  child: FlareView(
                    scrip: 5000,
                    // The supplementary mockup's saving state: Fire 10
                    // tapped while its first-ten guarantee still holds.
                    firstTenFlareEligible: true,
                    isSavingProgress: saving,
                    onFire: (_) => true,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The capture's premise: the screen lays out at the shell's
      // body height — 703 px at 844 and 427 px at 568 — not the full
      // viewport. A taller box would fatten the fan and drop the
      // packs lower than the real screen ever shows.
      expect(
        tester.getSize(find.byType(FlareView)).height,
        viewport.height < 740 ? 427 : 703,
        reason:
            '$viewport: the capture must use the shell\'s real '
            'constraints, not the full viewport',
      );

      // The capture's state, before the tap: the guarantee line is up
      // and Fire 10 is affordable — the mockup taps it while eligible.
      expect(_guaranteeLine, findsOneWidget);
      expect(
        tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
        isNotNull,
      );

      // The held save: Fire 10 fired, the write still draining. The
      // other pack keeps its price while the tapped one saves.
      await tester.tap(_fireButton(10));
      setBusy(() => saving = true);
      await tester.pump();
      await tester.pump();

      // Wait for the art the screen paints, the way the fan images are
      // awaited: resolve the real decodes inside runAsync, then require
      // the painted backdrop, so a capture can never silently regress
      // to the empty hull (void black). Each helper manages its own
      // runAsync — they must not nest.
      final backdrop = await tester.runAsync(
        () => OrionArt.scene(OrionSceneArt.camp).sprite,
      );
      expect(backdrop, isNotNull, reason: 'the backdrop sprite never resolved');
      await _awaitImageFrames(tester, find.byType(Image));
      // Pumps, not pumpAndSettle: the held save's spinner animates
      // forever, so settle would never return. Three frames rebuild the
      // backdrop FutureBuilder and paint its sprite — the last one
      // advances the fake clock by a fixed 400 ms, the spinner's
      // deterministic mid-rotation frame: the indeterminate arc's head
      // sweeps its first half-cycle in ≈667 ms, so 400 ms paints a wide
      // visible arc, never the first-frame dot. No sleeps: the captured
      // frame is identical on every run.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('flare-backdrop-art')),
          matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
        ),
        findsOneWidget,
        reason: 'the backdrop sprite never resolved into painted art',
      );

      // The captured state, pinned: Fire 10 carries the spinner and its
      // SAVING… line, Fire 1 keeps its 100 price, the guarantee line
      // still holds — the supplementary mockup's saving state.
      final savingTen = tester.widget<OrionPrimaryButton>(_fireButton(10));
      expect(savingTen.loading, isTrue);
      expect(savingTen.subline, _en.commonSaving);
      final pricedOne = tester.widget<OrionPrimaryButton>(_fireButton(1));
      expect(pricedOne.loading, isFalse);
      expect(pricedOne.subline, grouped(100));
      expect(_guaranteeLine, findsOneWidget);

      // No-op unless ORION_CAPTURE_DIR is set. runAsync: PNG encoding is
      // real async engine work and deadlocks the FakeAsync zone otherwise.
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'flare-saving-'
          '${viewport.width.toInt()}x${viewport.height.toInt()}.png',
        ),
      );
    }
  });

  testWidgets('a wrapping saving line is measured at the fired pack\'s '
      'spinner-narrowed width — no avoidable scroll, fan within the '
      'leftover', (tester) async {
    await tester.runAsync(loadRealFonts);
    await tester.runAsync(loadCjkMetricsFont);

    // The single-line width of a painted saving line, at its live text
    // scale and merged style.
    double lineWidth(Finder finder) {
      final paragraph = tester.renderObject<RenderParagraph>(finder);
      final painter = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(tester.element(finder)),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      // Measure the saving line's single-line width at 2.5x, then land
      // the viewport mid-window: the painted second line (inner width
      // minus the spinner slot) misses the line while an estimate without
      // the slot still fits it. The 1200px height keeps the fan off its
      // 180px floor, so the under-count would show as avoidable scroll.
      // At 2.5x the button's tapered padding is 4 a side, so the painted
      // line runs inner − 20 wide against the untapered estimate's inner:
      // the window is [width + 44, width + 56), mid + 50. (The packs sit
      // side by side or stacked here depending on where each language's
      // price lines land — the wrap and the width the estimate measures
      // it at are what is pinned, in either layout.)
      await _pumpFlare(
        tester,
        scrip: 5000,
        isSavingProgress: true,
        onFire: (_) => true,
        viewport: const Size(600, 1200),
        textScaler: const TextScaler.linear(2.5),
        locale: locale,
        theme: theme,
      );
      final savingWidth = lineWidth(
        find.descendant(
          of: _fireButton(1),
          matching: find.text(l10n.commonSaving),
        ),
      );
      final viewport = Size(savingWidth + 50, 1200);

      // The spinner claim only exists once a pack has been tapped, so the
      // save begins under the test's own StateSetter. Manual pumps after
      // the flip: the spinner never lets pumpAndSettle settle.
      var saving = false;
      late StateSetter setBusy;
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: theme ?? orionThemeData,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2.5)),
            child: child!,
          ),
          home: StatefulBuilder(
            builder: (context, setState) {
              setBusy = setState;
              return FlareView(
                scrip: 5000,
                isSavingProgress: saving,
                onFire: (_) => true,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(_fireButton(1));
      setBusy(() => saving = true);
      await tester.pump();
      await tester.pump();

      expect(
        tester.widget<OrionPrimaryButton>(_fireButton(1)).loading,
        isTrue,
        reason: '$locale fired pack holds the spinner',
      );
      // The scenario's premise, on screen: the constructed viewport makes
      // the painted saving line wrap. Without this the pins below could pass
      // with the wrapping case never actually on screen.
      final savingLine = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: _fireButton(1),
          matching: find.text(l10n.commonSaving),
        ),
      );
      // BoxHeightStyle.max stretches every box on a painted line to the
      // line's full height, so runs with different tight tops (mixed-font
      // fallback within one painted line) share one top — distinct tops
      // now count painted lines, not text runs. (RenderParagraph exposes
      // no public line metrics on this Flutter; the reviewer's sanctioned
      // alternative is max-height selection boxes.)
      final lineTops = savingLine
          .getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: l10n.commonSaving.length,
            ),
            boxHeightStyle: ui.BoxHeightStyle.max,
          )
          .map((box) => box.top)
          .toSet();
      expect(
        lineTops.length,
        greaterThanOrEqualTo(2),
        reason: '$locale saving line wraps in the constructed window',
      );
      expect(tester.takeException(), isNull, reason: '$locale');
      final position = tester.state<ScrollableState>(_fireScrollable).position;
      expect(
        position.maxScrollExtent,
        0.0,
        reason: '$locale no avoidable scroll at $viewport',
      );
      final fanRect = tester.getRect(_fan);
      final viewportHeight = tester.getRect(_fireScrollable).height;
      final paintedLower =
          tester.getRect(_fireButton(10)).bottom + 12 - fanRect.bottom;
      expect(
        fanRect.height,
        lessThanOrEqualTo(math.max(180.0, viewportHeight - paintedLower)),
        reason:
            '$locale fan within the real leftover '
            '(painted lower $paintedLower, viewport $viewportHeight)',
      );
      // Reconciliation pin (the finding-4 pattern): the estimate's
      // wrapped-line count moves the fan. Without the spinner slot the
      // estimate counts one saving line here and the fan lands visibly
      // taller — the pin catches that in every language.
      expect(
        fanRect.height,
        closeTo(_fanWithWrappedSaving[locale]!, 1),
        reason: '$locale fan reserves the wrapped saving line',
      );
    }
  });

  testWidgets('a single recruit and a single duplicate show the right name, '
      'outcome and balance', (tester) async {
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.sayo)]),
    );

    expect(find.text('1 FLARE FIRED'), findsOneWidget);
    expect(findOrionTitle('New recruit'), findsOneWidget);
    // One portrait, no separate draw tile for a lone pull.
    expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-draw-0')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-hero-sayo')),
        matching: find.text('NEW RECRUIT'),
      ),
      findsOneWidget,
    );
    // B2: the card paints the short display name the mockups show —
    // "Sayo", not the full "Sayo Kitami". The spoken label keeps the
    // full name (asserted below).
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-hero-sayo')),
        matching: find.text('Sayo'),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        _en.flareDrawNewSemantics(
          Character.sayo.fullName(_en),
          Character.sayo.rank.label,
        ),
      ),
      findsOneWidget,
    );
    // No duplicate, no refund block: the balance alone.
    expect(find.textContaining('SPARE DOG TAG'), findsNothing);
    expect(find.text('BALANCE'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    // The art fills the leftover height at the 2:3 ratio; at default
    // text the name and outcome ride the art inside the card — the card
    // is exactly the art box, nothing grows below it.
    final hero = tester.getRect(find.byKey(const ValueKey('flare-hero-sayo')));
    expect(hero.height, greaterThanOrEqualTo(400));
    final heroArt = tester.getRect(
      find
          .descendant(
            of: find.byKey(const ValueKey('flare-hero-sayo')),
            matching: find.byType(OrionAtlasSprite),
          )
          .first,
    );
    expect(heroArt.top, hero.top);
    expect(
      heroArt.height,
      closeTo(hero.height, 0.5),
      reason: 'B1: the caption overlays the art — the card equals its art box',
    );
    expect(heroArt.width / heroArt.height, closeTo(2 / 3, 0.01));
    // The caption rides the art's bottom half, fully inside the card.
    final heroName = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-hero-sayo')),
        matching: find.text('Sayo'),
      ),
    );
    expect(heroName.top, greaterThanOrEqualTo(hero.top + hero.height / 2));
    expect(heroName.bottom, lessThanOrEqualTo(hero.bottom + 0.5));

    await _pumpFlare(
      tester,
      scrip: 10,
      result: FlareBatch([_duplicateDraw(Character.haruto)]),
    );

    expect(find.text('1 FLARE FIRED'), findsOneWidget);
    expect(findOrionTitle('No new recruits'), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-haruto')), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-draw-0')), findsNothing);
    // The wide portrait carries the full refund line in the refund
    // colour, under the short display name.
    expect(find.text(_en.flareDrawRefund(grouped(10))), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-hero-haruto')),
        matching: find.text('Haruto'),
      ),
      findsOneWidget,
    );
    final outcome = tester.widget<Text>(
      find.text(_en.flareDrawRefund(grouped(10))),
    );
    final uiTheme = OrionUiTheme.of(
      tester.element(find.byKey(const ValueKey('flare-hero-haruto'))),
    );
    expect(outcome.style?.color, uiTheme.creditGold);
    expect(
      find.bySemanticsLabel(
        _en.flareDrawDuplicateSemantics(
          Character.haruto.fullName(_en),
          Character.haruto.rank.label,
          grouped(10),
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('1 SPARE DOG TAG TRADED'), findsOneWidget);
    expect(find.text(_en.flareRefundTotal(grouped(10))), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    expect(find.text('BALANCE'), findsOneWidget);
  });

  testWidgets('the result heading wraps at full size instead of shrinking', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await loadCjkMetricsFont();
      // The title style carries its own fallback family — the theme-level
      // metrics font never reaches it, so the title needs its own face.
      await loadCjkTitleMetrics();
    });
    const viewport = Size(320, 568);
    // The row the heading paints in: the scroll region's 14px padding
    // on each side.
    final rowWidth = viewport.width - 28;
    // Japanese and Chinese headings are one run-on word: the
    // fit-to-width default scales the whole line to the row at large
    // text; the wrapping mode must break it between glyphs at full size
    // instead. Painted breaks under the real 1em advances: at 3x the
    // title runs 77.76px per glyph (72px em + scaled tracking), so the
    // 292px row holds three — 新たな仲間なし (8 glyphs) paints 3 lines and
    // 沒有新成員 (5 glyphs) paints 2. The 0.59em notdef boxes the harness
    // paints without the metrics font fit 沒有新成員 on one line, which is
    // exactly the vacuous pass this test used to make.
    final cases = <(Locale, FlareBatch Function(), double, String, int)>[
      (const Locale('ja'), _allDuplicateBatch, 3.0, '新たな仲間なし', 3),
      (const Locale('zh'), _allDuplicateBatch, 3.0, '沒有新成員', 2),
    ];
    for (final (locale, batch, scale, heading, lines) in cases) {
      await _pumpFlare(
        tester,
        scrip: 2105,
        result: batch(),
        viewport: viewport,
        locale: locale,
        theme: _cjkTheme(),
        textScaler: TextScaler.linear(scale),
      );
      final reason = '${locale.languageCode} at ${scale}x';
      // No fit-to-width box around the heading — the title never scales.
      expect(
        find.ancestor(of: find.text(heading), matching: find.byType(FittedBox)),
        findsNothing,
        reason: '$reason heading must not scale to the row',
      );
      final headingFinder = find.text(heading);
      final paragraph = tester.renderObject<RenderParagraph>(headingFinder);
      // The wrap must be necessary under the real metrics: the heading's
      // own single-line run exceeds the row. Without the metrics font
      // (0.59em boxes) this guard cannot hold for 沒有新成員 — the vacuous
      // one-line pass this test replaces.
      final singleLine = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(tester.element(headingFinder)),
      )..layout();
      expect(
        singleLine.width,
        greaterThan(rowWidth),
        reason:
            '$reason heading would fit the row — the metrics font is '
            'not in effect',
      );
      singleLine.dispose();
      // Painted scale and line breaks: every line at the title's full
      // text size, broken into exactly [lines] painted lines.
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: heading.length),
        boxHeightStyle: ui.BoxHeightStyle.max,
      );
      final lineTops = boxes.map((box) => box.top.round()).toSet();
      expect(lineTops.length, lines, reason: '$reason line breaks');
      final fullLineHeight = 24 * scale;
      for (final box in boxes) {
        expect(
          box.bottom - box.top,
          closeTo(fullLineHeight, 0.5),
          reason: '$reason paints at full text size',
        );
      }
      // Uncut: the wrapped heading exceeds no max lines and stays inside
      // the viewport.
      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason: '$reason heading is cut off',
      );
      final left = paragraph.localToGlobal(Offset.zero).dx;
      expect(
        left >= -0.5 && left + paragraph.size.width <= viewport.width + 0.5,
        isTrue,
        reason:
            '$reason heading leaves the viewport ($left..${left + paragraph.size.width})',
      );
    }
    // English keeps its full-size word wrap (regression guard: the
    // multi-word path already wrapped before the wrapping mode).
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _tenDrawBatch(),
      viewport: viewport,
      textScaler: const TextScaler.linear(2),
    );
    const enHeading = '2 NEW RECRUITS';
    expect(
      find.ancestor(of: find.text(enHeading), matching: find.byType(FittedBox)),
      findsNothing,
      reason: 'english heading wraps words without scaling',
    );
    final enParagraph = tester.renderObject<RenderParagraph>(
      find.text(enHeading),
    );
    final enLineTops = enParagraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: enHeading.length),
          boxHeightStyle: ui.BoxHeightStyle.max,
        )
        .map((box) => box.top.round())
        .toSet();
    expect(
      enLineTops.length,
      2,
      reason: 'english heading wraps onto two lines',
    );
    expectNoCutParagraphs(tester, 'en heading at 2x');

    // English at 3x: the widest word alone misses the 292px row. The
    // wrapping mode must break that word between glyphs at full size —
    // the spec scales down only the odds percentages and the fan's
    // names, so a title may never shrink to squeeze into its row.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _tenDrawBatch(),
      viewport: viewport,
      textScaler: const TextScaler.linear(3),
    );
    // One wrapping run of text at full size — not the multi-word
    // default's scaled-down word boxes.
    expect(
      find.text(enHeading),
      findsOneWidget,
      reason: 'the english heading renders as one wrapping run of text',
    );
    expect(
      find.ancestor(of: find.text(enHeading), matching: find.byType(FittedBox)),
      findsNothing,
      reason: 'the english heading breaks its over-wide word, never scales',
    );
    final enWideParagraph = tester.renderObject<RenderParagraph>(
      find.text(enHeading),
    );
    final enWideBoxes = enWideParagraph.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: enHeading.length),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    // The exact line count is a font fact; what the spec pins is that
    // the over-wide word breaks at full size — more than one painted
    // line, every line at the 3x title height.
    expect(
      enWideBoxes.map((box) => box.top.round()).toSet().length,
      greaterThan(1),
      reason: 'the over-wide word breaks onto several lines',
    );
    for (final box in enWideBoxes) {
      expect(
        box.bottom - box.top,
        closeTo(72, 0.5),
        reason: 'every line paints at the full 3x title size',
      );
    }
    expectNoCutParagraphs(tester, 'en heading at 3x');
  });

  testWidgets('result portrait names paint the short display name at full '
      'size; the fan keeps its fit-to-width names', (tester) async {
    const viewport = Size(320, 568);
    // The single result portrait: "Haruto" at 3x misses its floor-card's
    // inner width (a 200px art is 133 wide) and must wrap at full size,
    // never scale.
    await _pumpFlare(
      tester,
      scrip: 10,
      result: FlareBatch([_duplicateDraw(Character.haruto)]),
      viewport: viewport,
      textScaler: const TextScaler.linear(3),
    );
    expect(
      find.ancestor(of: find.text('Haruto'), matching: find.byType(FittedBox)),
      findsNothing,
      reason: 'the result portrait name must not scale to fit',
    );
    final nameParagraph = tester.renderObject<RenderParagraph>(
      find.text('Haruto'),
    );
    final nameBoxes = nameParagraph.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 'Haruto'.length),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    final nameLineTops = nameBoxes.map((box) => box.top.round()).toSet();
    // The exact line count is a font fact, not a spec value: what the
    // spec pins is "wraps at full size, never shrinks" — more than one
    // line, every line at the 3x height.
    expect(
      nameLineTops.length,
      greaterThan(1),
      reason: 'the display name wraps at full size on the floor card',
    );
    for (final box in nameBoxes) {
      expect(
        box.bottom - box.top,
        closeTo(48, 0.5),
        reason: 'the name wraps at full size, never scales (16px at 3x)',
      );
    }
    expect(
      nameParagraph.size.height,
      closeTo(nameLineTops.length * 48, 1),
      reason: 'every line paints at the full 3x height',
    );

    // A recruit card in the ten-draw result: the short display name, no
    // fit-to-width box.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _tenDrawBatch(),
      viewport: viewport,
      textScaler: const TextScaler.linear(3),
    );
    expect(find.text('Kaito'), findsOneWidget);
    expect(find.text('Tetsuo'), findsOneWidget);
    expect(
      find.ancestor(of: find.text('Kaito'), matching: find.byType(FittedBox)),
      findsNothing,
      reason: 'a recruit card name must not scale to fit',
    );
    expectNoCutParagraphs(tester, 'ten-draw names at 3x');

    // The fan keeps today's fit-to-width names.
    await _pumpFlare(tester, scrip: 0);
    for (final name in [
      _en.characterHikariShortName,
      _en.characterJinShortName,
      _en.characterAkaneShortName,
    ]) {
      expect(
        find.ancestor(of: find.text(name), matching: find.byType(FittedBox)),
        findsOneWidget,
        reason: '$name keeps the fan\'s scale-down name',
      );
    }
  });

  testWidgets('result captions paint inside their cards at 3x text in '
      'every language', (tester) async {
    // The result cards lay the name and outcome caption below the art and
    // grow with the text. Their children clip to the card, so a caption
    // that outgrew a fixed-height card would be silently cut at the
    // card's top — every painted caption rectangle must stay inside the
    // card's painted bounds instead.
    const viewport = Size(320, 568);
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      final reason = 'single portrait, ${locale.languageCode}';
      await _pumpFlare(
        tester,
        scrip: 10,
        result: FlareBatch([_duplicateDraw(Character.sayo)]),
        viewport: viewport,
        locale: locale,
        theme: theme,
        textScaler: const TextScaler.linear(3),
      );
      // The caption grows the card past its art: the card is not a
      // fixed box over wrapping text.
      final heroKey = find.byKey(const ValueKey('flare-hero-sayo'));
      final art = tester.getRect(
        find
            .descendant(of: heroKey, matching: find.byType(OrionAtlasSprite))
            .first,
      );
      expect(
        tester.getRect(heroKey).bottom,
        greaterThan(art.bottom),
        reason: 'the name and outcome paint below the art — $reason',
      );
      _expectCaptionsInsideCards(tester, reason);

      await _pumpFlare(
        tester,
        scrip: 2105,
        result: _fiveRecruitBatch(),
        viewport: viewport,
        locale: locale,
        theme: theme,
        textScaler: const TextScaler.linear(3),
      );
      _expectCaptionsInsideCards(
        tester,
        'recruit cards, ${locale.languageCode}',
      );
    }
  });

  testWidgets('result recruit cards stay inside the 150 px cap at large '
      'text', (tester) async {
    // The spec caps a recruit card at 150 px; scaling the cap with the
    // text scale would let it double. Wider text wraps inside the card,
    // it never widens the card — and when a whole caption word would
    // not fit the shared row any more (R5), the row reflows into
    // fewer, wider columns so the word stays whole.
    for (final viewport in const [Size(320, 568), Size(390, 844)]) {
      for (final scale in const [2.0, 3.0]) {
        await _pumpFlare(
          tester,
          scrip: 2105,
          result: _fiveRecruitBatch(),
          viewport: viewport,
          textScaler: TextScaler.linear(scale),
        );
        final reason = '${viewport.width.toInt()} px at ${scale}x';
        for (final member in ['kaito', 'tetsuo', 'sayo']) {
          final hero = find.byKey(ValueKey('flare-hero-$member'));
          expect(
            hero,
            findsOneWidget,
            reason: 'the first three recruits lead — $reason',
          );
          expect(
            tester.getRect(hero).width,
            lessThanOrEqualTo(150.5),
            reason: 'a recruit card is capped at 150 px — $reason',
          );
        }
        expectNoCutParagraphs(tester, 'recruit cards at $reason');
      }
    }
  });

  testWidgets('at 2x text the three 320px recruits reflow to exactly two '
      '141px cards on the first row, the third below, words whole', (
    tester,
  ) async {
    // R5: the one-row rule gives three recruits 91px cards at 320 —
    // too narrow for "RECRUIT" at 2x, which used to wrap mid-word
    // inside the caption. The measured minimum card width at 2x is
    // 108px, so the row must reflow to exactly two columns — each
    // (292 − 10) / 2 = 141px wide, the third card on the second row.
    // Pinning the geometry keeps a regression that always stacks one
    // column from passing; the words are read off the painted line
    // boxes, not the widget tree.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _threeRecruitBatch(),
      viewport: const Size(320, 568),
      realShell: true,
      textScaler: const TextScaler.linear(2),
    );
    expectNoCutParagraphs(tester, 'recruit captions at 2x, 320');
    const members = ['kaito', 'tetsuo', 'sayo'];
    final heroes = [
      for (final member in members)
        tester.getRect(find.byKey(ValueKey('flare-hero-$member'))),
    ];
    expect(
      heroes[0].top,
      closeTo(heroes[1].top, 0.5),
      reason: 'the first two recruits share the first reflowed row',
    );
    expect(
      heroes[2].top,
      greaterThan(heroes[1].top + 0.5),
      reason:
          'the third recruit wraps to the second row — exactly two '
          'cards per row at 2x text',
    );
    for (final rect in heroes) {
      expect(
        rect.width,
        closeTo(141, 0.5),
        reason: 'a reflowed card is (292 − 10) / 2 = 141px wide',
      );
    }
    _expectHeroWordsWhole(tester, 'recruit captions at 2x, 320');
  });

  testWidgets('the whole-word boundary scale is derived from the row\'s own '
      'measured minimum — one column of capped cards, words whole up to '
      'sFit, wrapped capped cards past it', (tester) async {
    // The boundary scales must come from the measurement, not pinned
    // constants — the seeds, probes, floor and budget live in
    // _pumpBoundaryScale. A font-metrics change moves the boundary and
    // this test re-derives it, so it can stay green; the bracket
    // assertions are what name the new boundary with concrete numbers
    // when it stops being one. At sFit the three recruits stack into
    // one column of capped 150px cards and every caption word paints
    // whole and untruncated; at sFit × 1.03 the cap outranks whole
    // words — captions wrap inside the capped cards, never cut (no
    // whole-word assertion there). This test carries the whole
    // boundary since F2 folded the pinned 2.9x fit-side and 3x
    // past-boundary cases into it — these two legs are their
    // assertions, at derived scales.
    const members = ['kaito', 'tetsuo', 'sayo'];
    final (:sFit, :minCardWidthAt) = await _pumpBoundaryScale(tester);
    final minFit = minCardWidthAt(TextScaler.linear(sFit));
    final minOver = minCardWidthAt(TextScaler.linear(sFit * 1.02));
    expect(
      minFit,
      lessThanOrEqualTo(150),
      reason:
          'at the derived boundary scale $sFit the measured minimum is '
          '$minFit — it must keep the 150 px cap',
    );
    expect(
      minOver,
      greaterThan(150),
      reason:
          'the boundary is bracketed: at sFit × 1.02 (${sFit * 1.02}) the '
          'measured minimum $minOver must miss the 150 px cap — if the '
          'metrics moved, re-derive the scale instead of trusting pins',
    );

    // Up to the boundary: one column of capped 150px cards, words whole.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _threeRecruitBatch(),
      viewport: const Size(320, 568),
      realShell: true,
      textScaler: TextScaler.linear(sFit),
    );
    final heroes = [
      for (final member in members)
        tester.getRect(find.byKey(ValueKey('flare-hero-$member'))),
    ];
    for (final rect in heroes) {
      expect(
        rect.width,
        closeTo(150, 0.5),
        reason: 'at the boundary the row is one column of capped 150px cards',
      );
    }
    expect(
      heroes[1].top,
      greaterThan(heroes[0].top + 0.5),
      reason: 'one column — the second card paints below the first',
    );
    expect(
      heroes[2].top,
      greaterThan(heroes[1].top + 0.5),
      reason: 'one column — the third card paints below the second',
    );
    _expectHeroWordsWhole(
      tester,
      'recruit captions at the derived boundary scale',
    );
    _expectCaptionsInsideCards(
      tester,
      'recruit captions at the derived boundary scale',
    );

    // Past it: the cap outranks whole words — captions wrap inside the
    // capped cards and grow them below the art, never cut.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _threeRecruitBatch(),
      viewport: const Size(320, 568),
      realShell: true,
      textScaler: TextScaler.linear(sFit * 1.03),
    );
    final pastHeroes = [
      for (final member in members)
        tester.getRect(find.byKey(ValueKey('flare-hero-$member'))),
    ];
    for (final rect in pastHeroes) {
      expect(
        rect.width,
        closeTo(150, 0.5),
        reason: 'past the boundary the card stays at the capped 150px width',
      );
    }
    expect(
      pastHeroes[1].top,
      greaterThan(pastHeroes[0].top + 0.5),
      reason: 'one column — the second card paints below the first',
    );
    expect(
      pastHeroes[2].top,
      greaterThan(pastHeroes[1].top + 0.5),
      reason: 'one column — the third card paints below the second',
    );
    _expectCaptionsInsideCards(
      tester,
      'recruit cards past the derived boundary',
    );
  });

  testWidgets('the recruit row reflows exactly at the measured whole-word '
      'minimum at 1x', (tester) async {
    // The boundary viewports and expected widths derive from the row's
    // measured 1x minimum (read the way the derived-boundary test does,
    // via debugHeroMinCardWidth), so a font-metrics change moves them
    // with it instead of failing pins. Three recruits share one row at
    // (row − 2·gap) / 3 per card — row = viewport − the results scroll
    // padding (14 + 14), the row's gap 10, the card formula capped at
    // 150. A viewport whose one-row share is a third of a pixel below
    // the minimum reflows to two (row − gap) / 2 columns; one a third
    // of a pixel above keeps all three on one row. Words stay whole on
    // both sides of the threshold.
    final minCardWidthAt = await _pumpHeroRowMeasure(tester);
    final min1x = minCardWidthAt(TextScaler.noScaling);
    const scrollPad = 28.0; // the results scroll padding, 14 + 14
    const gap = 10.0;
    // The row's own card formula: min((row − gap·(n−1)) / n, 150).
    double cardWidthAt(Size viewport, int columns) => math.min(
      (viewport.width - scrollPad - gap * (columns - 1)) / columns,
      150.0,
    );
    final belowViewport = Size(3 * (min1x - 1 / 3) + 2 * gap + scrollPad, 568);
    final aboveViewport = Size(3 * (min1x + 1 / 3) + 2 * gap + scrollPad, 568);
    Future<void> pumpAt(Size viewport) {
      return _pumpFlare(
        tester,
        scrip: 2105,
        result: _threeRecruitBatch(),
        viewport: viewport,
        realShell: true,
      );
    }

    const members = ['kaito', 'tetsuo', 'sayo'];
    List<Rect> heroRects() => [
      for (final member in members)
        tester.getRect(find.byKey(ValueKey('flare-hero-$member'))),
    ];

    await pumpAt(belowViewport);
    var rects = heroRects();
    expect(
      rects[0].top,
      closeTo(rects[1].top, 0.5),
      reason:
          'just below the minimum, the first two recruits share the '
          'reflowed row',
    );
    expect(
      rects[2].top,
      greaterThan(rects[1].top + 0.5),
      reason:
          'just below the minimum, the third recruit wraps to the '
          'second row',
    );
    for (final rect in rects) {
      expect(
        rect.width,
        closeTo(cardWidthAt(belowViewport, 2), 0.5),
        reason:
            'a reflowed card is (row − 10) / 2 wide — the measured 1x '
            'minimum is $min1x px, so the two columns share '
            '${cardWidthAt(belowViewport, 2)} px',
      );
    }
    _expectHeroWordsWhole(
      tester,
      'recruit captions just below the 1x whole-word minimum',
    );

    await pumpAt(aboveViewport);
    rects = heroRects();
    for (final rect in rects) {
      expect(
        rect.top,
        closeTo(rects.first.top, 0.5),
        reason:
            'at or above the minimum, all three recruits share one '
            'row',
      );
      expect(
        rect.width,
        closeTo(cardWidthAt(aboveViewport, 3), 0.5),
        reason:
            'a one-row card is (row − 20) / 3 wide — the measured 1x '
            'minimum is $min1x px, so the share is '
            '${cardWidthAt(aboveViewport, 3)} px',
      );
    }
    _expectHeroWordsWhole(
      tester,
      'recruit captions just above the 1x whole-word minimum',
    );
  });

  testWidgets('Japanese captions wrap between glyphs: at 2x text the three '
      '320px recruits share one row, three columns, nothing cut', (
    tester,
  ) async {
    await tester.runAsync(loadCjkMetricsFont);
    // The engine breaks Japanese between glyphs, so the row's measured
    // minimum is one glyph wide — not the whole spaceless 新規加入 — and
    // the row keeps its three columns where treating the caption as one
    // unbreakable word reflowed it to two. The captions then wrap
    // between glyphs inside their cards, as CJK text normally does;
    // text is never cut and nothing is truncated.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _threeRecruitBatch(),
      viewport: const Size(320, 568),
      realShell: true,
      locale: const Locale('ja'),
      theme: _cjkTheme(),
      textScaler: const TextScaler.linear(2),
    );
    const members = ['kaito', 'tetsuo', 'sayo'];
    final heroes = [
      for (final member in members)
        tester.getRect(find.byKey(ValueKey('flare-hero-$member'))),
    ];
    for (final rect in heroes) {
      expect(
        rect.top,
        closeTo(heroes.first.top, 0.5),
        reason: 'all three recruits share one row at 2x text in Japanese',
      );
      expect(
        rect.width,
        lessThanOrEqualTo(150.5),
        reason: 'a recruit card stays inside the 150 px cap',
      );
    }
    for (var i = 1; i < heroes.length; i += 1) {
      expect(
        heroes[i].left,
        greaterThan(heroes[i - 1].left + 0.5),
        reason: 'three distinct columns at 2x text in Japanese',
      );
    }
    expectNoCutParagraphs(tester, 'Japanese recruits at 2x, 320');
    _expectCaptionsInsideCards(tester, 'Japanese recruits at 2x, 320');
  });

  testWidgets('Japanese Elena keeps three columns at the scale where her '
      'whole name misses the one-row share — the name wraps between '
      'glyphs, nothing cut', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    // エレナ is one katakana word to the engine's break iterator, but its
    // line breaker still wraps it between glyphs. Derive, from live
    // measurements only, the scale where the whole name plus the caption
    // padding misses the one-row share while one glyph still fits it:
    // there the row must keep its three columns and the name wraps
    // inside the card. Measuring the katakana name as one unbreakable
    // word reflows the row instead — the regression this test pins.
    const members = ['elena', 'kaito', 'tetsuo'];
    Rect heroRect(String member) =>
        tester.getRect(find.byKey(ValueKey('flare-hero-$member')));
    RenderParagraph elenaParagraph() =>
        find
                .descendant(
                  of: find.byWidgetPredicate(
                    (widget) =>
                        widget.key?.toString().contains('flare-hero-') ?? false,
                  ),
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is RichText &&
                        widget.text.toPlainText() ==
                            _ja.characterElenaShortName,
                  ),
                )
                .evaluate()
                .single
                .renderObject!
            as RenderParagraph;
    Future<void> pumpJa(double scale) => _pumpFlare(
      tester,
      scrip: 2105,
      result: FlareBatch([
        _newDraw(Character.elena),
        _duplicateDraw(Character.haruto),
        _newDraw(Character.kaito),
        _duplicateDraw(Character.mio),
        _newDraw(Character.tetsuo),
        _duplicateDraw(Character.mio),
        _duplicateDraw(Character.haruto),
        _duplicateDraw(Character.mio),
        _duplicateDraw(Character.haruto),
        _duplicateDraw(Character.mio),
      ]),
      viewport: const Size(320, 568),
      realShell: true,
      locale: const Locale('ja'),
      theme: _cjkTheme(),
      textScaler: TextScaler.linear(scale),
    );

    // One row's share at 320 in the real shell: the painted card width
    // at default text, where three uncapped columns split the row. The
    // whole (unwrapped) name width is affine in the scale — glyph
    // advances scale, letterSpacing does not.
    await pumpJa(1);
    final share = heroRect('elena').width;
    final whole1 = elenaParagraph().getMaxIntrinsicWidth(0);
    await pumpJa(2);
    final whole2 = elenaParagraph().getMaxIntrinsicWidth(0);
    final slope = whole2 - whole1;
    expect(slope, greaterThan(0), reason: 'the name grows with the scale');
    final sMiss =
        1 +
        (share - FlareViewState.debugCaptionHorizontalPad - whole1) / slope +
        0.05;
    expect(
      sMiss,
      greaterThan(1.0),
      reason: 'the default scale must not reflow the row in Japanese',
    );

    await pumpJa(sMiss);
    final heroes = [for (final member in members) heroRect(member)];
    for (final rect in heroes) {
      expect(
        rect.top,
        closeTo(heroes.first.top, 0.5),
        reason:
            'all three recruits share one row at ${sMiss.toStringAsFixed(2)}x '
            'in Japanese — エレナ is measured per glyph, never as one word',
      );
      expect(
        rect.width,
        lessThanOrEqualTo(150.5),
        reason: 'a recruit card stays inside the 150 px cap',
      );
    }
    for (var i = 1; i < heroes.length; i += 1) {
      expect(
        heroes[i].left,
        greaterThan(heroes[i - 1].left + 0.5),
        reason:
            'three distinct columns at ${sMiss.toStringAsFixed(2)}x in Japanese',
      );
    }
    // The name itself wrapped — counted from the paint, not from the
    // paragraph's height: height alone grows with the text scale, so a
    // forced single line at this scale would clear any 1x-height
    // comparison. Every glyph cluster's selection boxes must span at
    // least two distinct line tops. And wrapping is the only option:
    // one glyph's advance still fits the card's caption content width,
    // so the name wraps because the whole name misses the share, never
    // because a glyph is cut. A one-line name here is exactly the
    // regression this test pins — the measurement treating エレナ as one
    // unbreakable word.
    final paragraph = elenaParagraph();
    final lineTops = <double>{};
    for (var i = 0; i < _ja.characterElenaShortName.length; i += 1) {
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      )) {
        lineTops.add(box.top);
      }
    }
    expect(
      lineTops.length,
      greaterThanOrEqualTo(2),
      reason:
          'エレナ paints at least two distinct lines inside its card at '
          '${sMiss.toStringAsFixed(2)}x in Japanese — the name wrapped '
          'between glyphs, never as one unbreakable word',
    );
    final glyphBox = paragraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        )
        .single;
    expect(
      glyphBox.right - glyphBox.left,
      lessThanOrEqualTo(
        heroRect('elena').width - FlareViewState.debugCaptionHorizontalPad,
      ),
      reason:
          'one glyph still fits the card\'s caption content width at '
          '${sMiss.toStringAsFixed(2)}x in Japanese — the wrap cannot cut a glyph',
    );
    expectNoCutParagraphs(tester, 'Japanese Elena at the derived scale');
    _expectCaptionsInsideCards(tester, 'Japanese Elena at the derived scale');
  });

  testWidgets('Traditional Chinese keeps its three columns at the scale '
      'where the whole caption used to miss its one-row share', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    // Derive the smallest scale where the row reflowed while the
    // measurement treated the whole spaceless caption as one run: the
    // widest painted caption's whole (unwrapped) width crossing the
    // one-row share, everything measured live — no pinned font metric
    // (the whole width is affine in the scale: glyph advances scale,
    // the outcome's letterSpacing does not). Post-fix the engine's
    // runs there are per-glyph, so the row keeps its three columns and
    // the caption wraps between glyphs instead.
    const members = ['kaito', 'tetsuo', 'sayo'];
    Rect heroRect(String member) =>
        tester.getRect(find.byKey(ValueKey('flare-hero-$member')));
    Future<void> pumpZh(double scale) => _pumpFlare(
      tester,
      scrip: 2105,
      result: _threeRecruitBatch(),
      viewport: const Size(320, 568),
      realShell: true,
      locale: const Locale('zh'),
      theme: _cjkTheme(),
      textScaler: TextScaler.linear(scale),
    );

    // One row's share at 320 in the real shell: the painted card width
    // at default text, where three uncapped columns split the row.
    await pumpZh(1);
    final share = heroRect('kaito').width;
    final whole1 = _widestHeroCaptionWhole(tester);
    await pumpZh(2);
    final whole2 = _widestHeroCaptionWhole(tester);
    final slope = whole2 - whole1;
    expect(slope, greaterThan(0), reason: 'the caption grows with the scale');
    final sReflow =
        1 +
        (share - FlareViewState.debugCaptionHorizontalPad - whole1) / slope +
        0.05;
    expect(
      sReflow,
      greaterThan(1.0),
      reason: 'the default scale must not reflow the row in Chinese',
    );

    await pumpZh(sReflow);
    final heroes = [for (final member in members) heroRect(member)];
    for (final rect in heroes) {
      expect(
        rect.top,
        closeTo(heroes.first.top, 0.5),
        reason:
            'all three recruits share one row at ${sReflow.toStringAsFixed(2)}x '
            'in Chinese — the engine-measured runs are per-glyph there',
      );
    }
    for (var i = 1; i < heroes.length; i += 1) {
      expect(
        heroes[i].left,
        greaterThan(heroes[i - 1].left + 0.5),
        reason:
            'three distinct columns at ${sReflow.toStringAsFixed(2)}x in Chinese',
      );
    }
    expectNoCutParagraphs(tester, 'Chinese recruits at the derived scale');
    _expectCaptionsInsideCards(tester, 'Chinese recruits at the derived scale');
  });

  testWidgets('the caption oracle breaks where the engine breaks — CJK '
      'between glyphs, Latin words whole', (tester) async {
    // Soundness evidence for the measured minimum's runs: every
    // boundary the oracle reports was verified by a marker layout
    // ("\u200B" + text at a width fitting exactly up to the candidate)
    // whose first line ended at candidate + 1 — the engine's own
    // first-line ends. Katakana and kanji break between glyphs; the
    // break iterator's Latin words never split inside. These examples
    // run under the default English-locale tree (no `locale:` passed —
    // the per-glyph breaks are the engine's line-break decisions for
    // the strings, not a Japanese UI locale), and in `NEW RECRUIT`
    // offset 3 is the space run's start — the boundary after `NEW` —
    // while 4 is the opportunity after the space.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _threeRecruitBatch(),
      viewport: const Size(320, 568),
      realShell: true,
    );
    final state = tester.state<FlareViewState>(find.byType(FlareView));
    final ambient = _ambientUnderMaterial(tester);
    // The painted caption styles — the hero name's readout and the
    // outcome's micro label — read off the hero cards.
    TextStyle? nameStyle;
    TextStyle? outcomeStyle;
    for (final element
        in find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) =>
                    widget.key?.toString().contains('flare-hero-') ?? false,
              ),
              matching: find.byType(RichText),
            )
            .evaluate()) {
      final rich = element.widget as RichText;
      final style = (rich.text as TextSpan).style;
      if (rich.text.toPlainText() == _en.flareNewRecruit) {
        outcomeStyle = style;
      } else {
        nameStyle ??= style;
      }
    }
    expect(outcomeStyle, isNotNull, reason: 'the painted outcome style');
    expect(nameStyle, isNotNull, reason: 'the painted name style');
    List<int> boundaries(String text, TextStyle style) =>
        state.debugCaptionRunBoundaries(
          text,
          style,
          ambient,
          textScaler: TextScaler.noScaling,
        );
    // Katakana and kanji: every glyph boundary is a line break.
    expect(boundaries(_ja.characterElenaShortName, nameStyle!), [
      0,
      1,
      2,
      3,
    ], reason: 'エレナ wraps between glyphs');
    expect(boundaries('新規加入', outcomeStyle!), [
      0,
      1,
      2,
      3,
      4,
    ], reason: 'the kanji outcome wraps between glyphs');
    // Latin: no boundary inside a word — the outcome's own word
    // `RECRUIT` stands whole, and the only break sits between the
    // words.
    expect(boundaries('RECRUIT', outcomeStyle), [0, 7]);
    expect(boundaries(_en.flareNewRecruit, outcomeStyle), [
      0,
      3,
      4,
      11,
    ], reason: 'only the space breaks; both words stand whole');
  });

  testWidgets("the English minimum is the outcome's widest word, rounded "
      'the way a single line measures, plus the caption padding', (
    tester,
  ) async {
    final minCardWidthAt = await _pumpHeroRowMeasure(tester);
    final min1x = minCardWidthAt(TextScaler.noScaling);
    // The relation, not a pixel pin: let the engine draw the outcome's
    // words and measure `RECRUIT` — the widest one — the way a single
    // line measures, then expect the ceil + 1 guard the row adds on
    // top (the guard the pre-wave measurement carried).
    TextStyle? outcomeStyle;
    for (final element
        in find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) =>
                    widget.key?.toString().contains('flare-hero-') ?? false,
              ),
              matching: find.byType(RichText),
            )
            .evaluate()) {
      final rich = element.widget as RichText;
      if (rich.text.toPlainText() == _en.flareNewRecruit) {
        outcomeStyle = (rich.text as TextSpan).style;
        break;
      }
    }
    expect(outcomeStyle, isNotNull, reason: 'the painted outcome style');
    final widestWord = _widestWordWidth(
      _en.flareNewRecruit,
      outcomeStyle!,
      _ambientUnderMaterial(tester),
      TextScaler.noScaling,
    );
    expect(
      min1x,
      closeTo(
        widestWord.ceilToDouble() +
            1 +
            FlareViewState.debugCaptionHorizontalPad,
        0.01,
      ),
      reason:
          "the English minimum is RECRUIT's own width ($widestWord) rounded "
          'ceil + 1 (the old single-line guard) plus the caption padding — '
          'exactly the pre-wave measurement',
    );
  });

  testWidgets('the measured minimum splits CJK captions the way the engine '
      'does — at most half the whole caption plus the padding', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    // The engine breaks the spaceless captions between glyphs; the
    // row's minimum must follow it — never again treat a whole caption
    // as one unbreakable run (the property that fails while code
    // splits on spaces).
    final recruits = _threeRecruitBatch().draws
        .where((draw) => draw.isNew)
        .toList();
    for (final locale in const [Locale('ja'), Locale('zh')]) {
      for (final scale in [1.0, 2.0]) {
        await _pumpFlare(
          tester,
          scrip: 2105,
          result: _threeRecruitBatch(),
          viewport: const Size(320, 568),
          realShell: true,
          locale: locale,
          theme: _cjkTheme(),
          textScaler: TextScaler.linear(scale),
        );
        final whole = _widestHeroCaptionWhole(tester);
        final min = tester
            .state<FlareViewState>(find.byType(FlareView))
            .debugHeroMinCardWidth(
              recruits,
              ambient: _ambientUnderMaterial(tester),
              textScaler: TextScaler.linear(scale),
            );
        expect(
          min,
          lessThanOrEqualTo(
            whole / 2 + FlareViewState.debugCaptionHorizontalPad,
          ),
          reason:
              '${locale.languageCode} at ${scale}x: the measured minimum '
              '$min must not treat the whole caption ($whole px) as one '
              'run — the engine breaks it between glyphs',
        );
      }
    }
  });

  testWidgets('NEW RECRUIT paints one line on the default-text recruit '
      'cards at 320 and 390', (tester) async {
    // R5 keeps the default-scale one-row cards (91px at 320) — the
    // outcome line must still fit on one line there, the budget the
    // reflow exists to protect at larger text.
    for (final viewport in const [Size(320, 568), Size(390, 844)]) {
      await _pumpFlare(
        tester,
        scrip: 2105,
        result: _threeRecruitBatch(),
        viewport: viewport,
        realShell: true,
      );
      expect(find.text('NEW RECRUIT'), findsNWidgets(3));
      for (final element in find.text('NEW RECRUIT').evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        final text = paragraph.text.toPlainText();
        // Distinct max-height box tops count painted lines (the house
        // line-counting pattern; see the saving-line wrap test).
        final lineTops = paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: text.length),
              boxHeightStyle: ui.BoxHeightStyle.max,
            )
            .map((box) => box.top)
            .toSet();
        expect(
          lineTops.length,
          1,
          reason: 'NEW RECRUIT stays on one line at ${viewport.width} px',
        );
      }
    }
  });

  testWidgets('ten draws keep their pull order, ranks and outcomes in five '
      'columns at both sizes in every language', (tester) async {
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      for (final viewport in const [_productViewport, Size(320, 568)]) {
        await _pumpFlare(
          tester,
          scrip: 2105,
          result: _tenDrawBatch(),
          viewport: viewport,
          locale: locale,
          theme: theme,
        );
        final reason = '${locale.languageCode} at ${viewport.width.toInt()}';

        // The two recruits lead as portrait cards.
        expect(
          find.byKey(const ValueKey('flare-hero-kaito')),
          findsOneWidget,
          reason: reason,
        );
        expect(
          find.byKey(const ValueKey('flare-hero-tetsuo')),
          findsOneWidget,
          reason: reason,
        );
        expect(
          find.text(l10n.flareNewRecruit),
          findsNWidgets(2),
          reason: reason,
        );

        // All ten draws, five face tiles per row in pull order: 0–4
        // share the first row, 5–9 the second — both rows left-to-right
        // on the same five columns.
        final rects = [
          for (var i = 0; i < 10; i += 1)
            tester.getRect(find.byKey(ValueKey('flare-draw-$i'))),
        ];
        for (final row in [0, 5]) {
          for (var i = row; i < row + 4; i += 1) {
            expect(
              rects[i].top,
              closeTo(rects[i + 1].top, 0.5),
              reason: 'five across, row ${row == 0 ? 'one' : 'two'} — $reason',
            );
            expect(
              rects[i].left,
              lessThan(rects[i + 1].left),
              reason: 'pull order — $reason',
            );
          }
        }
        expect(
          rects[5].top,
          greaterThan(rects[0].top),
          reason: 'the second row holds draws 5–9 — $reason',
        );
        expect(
          rects[5].left,
          closeTo(rects[0].left, 0.5),
          reason: 'both rows align on the same five columns — $reason',
        );
        expect(
          rects[0].width,
          closeTo((viewport.width - 28 - 4 * 8) / 5, 1),
          reason: '52px tiles at 320, 66px at 390 — $reason',
        );

        // The tiles show the square face art inside its own border; a
        // duplicate is muted and a recruit carries its rank-colour
        // border. The outcome paints below the face, outside the border,
        // at the tile's full width — the mockup's .fc + small.
        final duplicateSprite = tester.widget<OrionAtlasSprite>(
          find
              .descendant(
                of: find.byKey(const ValueKey('flare-draw-0')),
                matching: find.byType(OrionAtlasSprite),
              )
              .first,
        );
        expect(
          identical(
            duplicateSprite.art,
            OrionArt.characterFace(Character.haruto),
          ),
          isTrue,
          reason: 'face art — $reason',
        );
        Finder drawFace(int index) =>
            find.byKey(ValueKey('flare-draw-face-$index'));
        final faceRect = tester.getRect(drawFace(0));
        expect(
          faceRect.width,
          closeTo(faceRect.height, 0.5),
          reason: 'the face is square — $reason',
        );
        expect(
          faceRect.width,
          closeTo(rects[0].width, 0.5),
          reason:
              'the border encloses the face only, at the tile width — $reason',
        );
        BoxDecoration tileDecoration(int index) =>
            tester.widget<Container>(drawFace(index)).decoration!
                as BoxDecoration;
        final uiTheme = OrionUiTheme.of(tester.element(drawFace(1)));
        expect(
          tileDecoration(0).border,
          Border.all(color: orionPanelEdge, width: 1.5),
          reason: 'a duplicate tile is muted — $reason',
        );
        expect(
          tileDecoration(1).border,
          Border.all(
            color: Character.kaito.rank.orionColor(uiTheme),
            width: 1.5,
          ),
          reason: 'a recruit tile carries its rank colour — $reason',
        );
        // Every outcome rides below its face, outside the border, and
        // spans the tile's full width: the caption rect starts under the
        // bordered face and is centred on the tile.
        for (var i = 0; i < 10; i += 1) {
          final face = tester.getRect(drawFace(i));
          final caption = tester.getRect(
            find
                .descendant(
                  of: find.byKey(ValueKey('flare-draw-$i')),
                  matching: find.byType(RichText),
                )
                .last,
          );
          expect(
            caption.top,
            greaterThanOrEqualTo(face.bottom - 0.5),
            reason:
                'draw $i: the outcome sits below the bordered face — $reason',
          );
          expect(
            caption.width,
            closeTo(rects[i].width, 0.5),
            reason:
                'draw $i: the outcome paints at the full tile width — $reason',
          );
          expect(
            caption.center.dx,
            closeTo(rects[i].center.dx, 0.5),
            reason: 'draw $i: the outcome is centred on its tile — $reason',
          );
        }

        // Every indexed tile paints its own draw in pull order: its face
        // art, rank chip, outcome caption and spoken label. Swapping two
        // later draws — or their contents — must not pass unnoticed, so
        // nothing here is counted batch-wide.
        const pullOrder = [
          (Character.haruto, false),
          (Character.kaito, true),
          (Character.mio, false),
          (Character.hikari, false),
          (Character.tetsuo, true),
          (Character.mio, false),
          (Character.haruto, false),
          (Character.mio, false),
          (Character.haruto, false),
          (Character.mio, false),
        ];
        for (var i = 0; i < pullOrder.length; i += 1) {
          final (character, isNew) = pullOrder[i];
          final refund = GameBalance.flareDuplicateScripRefund[character.rank]!;
          final caption = isNew ? l10n.flareDrawNew : '+${grouped(refund)}';
          final label = isNew
              ? l10n.flareDrawNewSemantics(
                  character.displayName(l10n),
                  character.rank.label,
                )
              : l10n.flareDrawDuplicateSemantics(
                  character.displayName(l10n),
                  character.rank.label,
                  grouped(refund),
                );
          final tile = find.byKey(ValueKey('flare-draw-$i'));
          expect(
            find.descendant(of: tile, matching: find.text(caption)),
            findsOneWidget,
            reason: 'draw $i shows its outcome in pull order — $reason',
          );
          expect(
            find.ancestor(of: tile, matching: find.bySemanticsLabel(label)),
            findsOneWidget,
            reason: 'draw $i speaks its member, rank and outcome — $reason',
          );
          expect(
            tester
                .widget<CharacterRankChip>(
                  find.descendant(
                    of: tile,
                    matching: find.byType(CharacterRankChip),
                  ),
                )
                .rank,
            character.rank,
            reason: 'draw $i keeps its rank — $reason',
          );
          expect(
            identical(
              tester
                  .widget<OrionAtlasSprite>(
                    find
                        .descendant(
                          of: tile,
                          matching: find.byType(OrionAtlasSprite),
                        )
                        .first,
                  )
                  .art,
              OrionArt.characterFace(character),
            ),
            isTrue,
            reason: 'draw $i shows its face — $reason',
          );
          // The caption paints one unclipped line at full size: a
          // constrained text box can measure fine while the painted
          // paragraph clips (didExceedMaxLines is what fails).
          final captionParagraph =
              find
                      .descendant(
                        of: tile,
                        matching: find.byWidgetPredicate(
                          (widget) =>
                              widget is RichText &&
                              widget.text.toPlainText() == caption,
                        ),
                      )
                      .evaluate()
                      .single
                      .renderObject!
                  as RenderParagraph;
          expect(
            captionParagraph.didExceedMaxLines,
            isFalse,
            reason: "draw $i's caption paints unclipped — $reason",
          );
        }

        // The widest caption fits its 320px tile at the tile's full
        // width: +2,000 never clips, and it paints under the bordered
        // face, not inside it.
        if (viewport.width == 320) {
          final tile = tester.getRect(
            find.byKey(const ValueKey('flare-draw-3')),
          );
          final caption = tester.getRect(
            find.descendant(
              of: find.byKey(const ValueKey('flare-draw-3')),
              matching: find.text('+2,000'),
            ),
          );
          expect(
            caption.width,
            lessThanOrEqualTo(tile.width + 0.5),
            reason: '+2,000 fits the full tile width — $reason',
          );
          expect(caption.left, greaterThanOrEqualTo(tile.left), reason: reason);
          expect(caption.right, lessThanOrEqualTo(tile.right), reason: reason);
        }
      }
    }
  });

  testWidgets('larger text drops face-grid columns instead of wrapping a '
      'refund', (tester) async {
    const viewport = Size(320, 568);
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _tenDrawBatch(),
      viewport: viewport,
      textScaler: const TextScaler.linear(2),
    );

    final rects = [
      for (var i = 0; i < 10; i += 1)
        tester.getRect(find.byKey(ValueKey('flare-draw-$i'))),
    ];
    final firstRowCount = rects
        .takeWhile((rect) => rect.top == rects[0].top)
        .length;
    expect(
      firstRowCount,
      lessThan(5),
      reason: '2x text drops columns instead of squeezing five across',
    );
    expect(firstRowCount, greaterThanOrEqualTo(1));
    // The dropped layout widens the tiles, and the widest caption still
    // paints one unwrapped, full-size line at the tile's full width.
    expect(rects[0].width, greaterThan(52));
    final tile = rects[3];
    final caption = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-draw-3')),
        matching: find.text('+2,000'),
      ),
    );
    expect(caption.width, lessThanOrEqualTo(tile.width + 0.5));
    // One microLabel line at 2x paints ~31px; two lines would be ~62.
    expect(caption.height, lessThan(32), reason: 'one caption line');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-draw-3')),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
      reason: 'the caption keeps its full size instead of shrinking',
    );
  });

  testWidgets('the result kicker is centred over its title and both '
      'actions use the bevelled frame', (tester) async {
    // The supplementary mockup centres the kicker ("1 FLARE FIRED") over
    // the centred title, and bevels FIRE AGAIN / TO ROSTER like the
    // packs.
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.sayo)]),
    );

    // The painted glyphs, not the stretched widget rect: the kicker's
    // Text fills the row by the Column's stretch, so a left-aligned
    // kicker would still centre that rectangle. Measure the painted
    // glyph box through the paragraph's global transform.
    final kickerParagraph = tester.renderObject<RenderParagraph>(
      find.text('1 FLARE FIRED'),
    );
    final kickerBoxes = kickerParagraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: '1 FLARE FIRED'.length),
    );
    expect(kickerBoxes, isNotEmpty);
    var glyphLeft = double.infinity;
    var glyphRight = double.negativeInfinity;
    for (final box in kickerBoxes) {
      glyphLeft = math.min(
        glyphLeft,
        kickerParagraph.localToGlobal(Offset(box.left, box.top)).dx,
      );
      glyphRight = math.max(
        glyphRight,
        kickerParagraph.localToGlobal(Offset(box.right, box.top)).dx,
      );
    }
    expect(
      (glyphLeft + glyphRight) / 2,
      closeTo(_productViewport.width / 2, 1),
      reason: 'the painted kicker glyphs are centred over the title',
    );
    for (final key in const [
      ValueKey('flare-again'),
      ValueKey('flare-to-roster'),
    ]) {
      expect(
        tester.widget<OrionPrimaryButton>(find.byKey(key)).bevelled,
        isTrue,
        reason: '$key bevels like the packs',
      );
    }
  });

  testWidgets('FIRE AGAIN dismisses the result; TO ROSTER asks for the '
      'roster', (tester) async {
    var done = 0;
    var roster = 0;
    await _pumpFlare(
      tester,
      scrip: 335,
      result: _tenDrawBatch(),
      onResultDone: () => done += 1,
      onOpenRoster: () => roster += 1,
    );

    await tester.tap(find.byKey(const ValueKey('flare-again')));
    expect(done, 1);
    await tester.tap(find.byKey(const ValueKey('flare-to-roster')));
    expect(roster, 1);
  });

  testWidgets('the result actions sit side by side at 320 px in every '
      'language', (tester) async {
    const viewport = Size(320, 568);
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      await _pumpFlare(
        tester,
        scrip: 2105,
        result: _tenDrawBatch(),
        viewport: viewport,
        locale: locale,
        theme: locale == const Locale('en') ? null : _cjkTheme(),
      );
      final reason = locale.languageCode;
      final again = tester.getRect(find.byKey(const ValueKey('flare-again')));
      final roster = tester.getRect(
        find.byKey(const ValueKey('flare-to-roster')),
      );
      expect(again.top, roster.top, reason: 'side by side — $reason');
      expect(again.right, lessThanOrEqualTo(roster.left), reason: reason);
      expect(again.left, greaterThanOrEqualTo(0), reason: reason);
      expect(roster.right, lessThanOrEqualTo(320), reason: reason);
      expect(
        again.width,
        closeTo(roster.width, 1),
        reason: 'equal halves — $reason',
      );
      // The labels ride alone, without icons.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('flare-again')),
          matching: find.byType(Icon),
        ),
        findsNothing,
        reason: reason,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('flare-to-roster')),
          matching: find.byType(Icon),
        ),
        findsNothing,
        reason: reason,
      );
      expect(find.text(l10n.flareFireAgain), findsOneWidget, reason: reason);
      expect(find.text(l10n.flareToRoster), findsOneWidget, reason: reason);
    }
  });

  testWidgets('compact 320x568 at 2x text keeps rates and packs reachable', (
    tester,
  ) async {
    const viewport = Size(320, 568);
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) => true,
      viewport: viewport,
      textScaler: const TextScaler.linear(2),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('0.1%'), findsOneWidget);
    for (final count in [1, 10]) {
      final rect = tester.getRect(_fireButton(count));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.bottom, lessThanOrEqualTo(568));
    }
  });

  testWidgets('the single portrait stays at least 200 high at 320x568 and '
      '3x text, and the middle scrolls', (tester) async {
    const viewport = Size(320, 568);
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.sayo)]),
      viewport: viewport,
      textScaler: const TextScaler.linear(3),
    );

    final hero = tester.getRect(find.byKey(const ValueKey('flare-hero-sayo')));
    final art = tester.getRect(
      find
          .descendant(
            of: find.byKey(const ValueKey('flare-hero-sayo')),
            matching: find.byType(OrionAtlasSprite),
          )
          .first,
    );
    expect(
      art.height,
      greaterThanOrEqualTo(200),
      reason: 'the art keeps its 200px floor under 3x text',
    );
    expect(art.width / art.height, closeTo(2 / 3, 0.01));
    expect(
      hero.height,
      greaterThan(art.height),
      reason: 'the caption grows the card below the art',
    );
    // The heading and summary outgrow the region, so the middle scrolls.
    final position = tester.state<ScrollableState>(_resultScrollable).position;
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.scrollUntilVisible(
      find.text('BALANCE'),
      120,
      scrollable: _resultScrollable,
    );
    expect(tester.getRect(find.text('BALANCE')).bottom, lessThanOrEqualTo(568));
  });

  testWidgets('the single result fits the real shell at 320x568 without a '
      'scroll — recruit and duplicate in every language', (tester) async {
    // B1/B8: at default text the name and outcome ride the art inside
    // the 2:3 box, so the lone pull fits the shell's body box (~427 px
    // at 568 — what the page actually constrains the view to) with no
    // scroll. This pumps the real OrionMenuShell the way the capture
    // test hosts the view, not a bare 568 px screen.
    const viewport = Size(320, 568);
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final l10n = lookupAppLocalizations(locale);
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      for (final (label, batch, member) in [
        ('a lone recruit', FlareBatch([_newDraw(Character.sayo)]), 'sayo'),
        (
          'a lone duplicate',
          FlareBatch([_duplicateDraw(Character.haruto)]),
          'haruto',
        ),
      ]) {
        await _pumpFlare(
          tester,
          scrip: 10,
          result: batch,
          viewport: viewport,
          locale: locale,
          theme: theme,
          realShell: true,
        );
        final reason = '$label, ${locale.languageCode}';
        final viewRect = tester.getRect(find.byType(FlareView));
        expect(
          viewRect.height,
          lessThan(viewport.height),
          reason: 'the shell constrains the view to its body box — $reason',
        );
        expect(
          viewRect.height,
          greaterThan(400),
          reason:
              'the shell body is the ~427 px the page hands the view '
              '— $reason',
        );
        final position = tester
            .state<ScrollableState>(_resultScrollable)
            .position;
        expect(
          position.maxScrollExtent,
          lessThan(0.5),
          reason: 'fits the shell without a scroll at default text — $reason',
        );
        final hero = tester.getRect(find.byKey(ValueKey('flare-hero-$member')));
        final art = tester.getRect(
          find
              .descendant(
                of: find.byKey(ValueKey('flare-hero-$member')),
                matching: find.byType(OrionAtlasSprite),
              )
              .first,
        );
        expect(
          art.height,
          closeTo(hero.height, 0.5),
          reason:
              'the caption rides the art — the card equals its box — $reason',
        );
        expect(
          hero.width / hero.height,
          closeTo(2 / 3, 0.01),
          reason: 'the art keeps its 2:3 ratio — $reason',
        );
        expect(
          hero.height,
          greaterThanOrEqualTo(200),
          reason: 'the portrait keeps its 200px floor — $reason',
        );
        // B4: the mockup's compact gap between the portrait and the
        // summary strip (14 px at 390, 8 here).
        final strip = tester.getRect(
          find
              .ancestor(
                of: find.text(l10n.flareBalance),
                matching: find.byWidgetPredicate(
                  (widget) => widget is Container && widget.decoration != null,
                ),
              )
              .first,
        );
        expect(
          strip.top - hero.bottom,
          closeTo(8, 4),
          reason:
              'the compact gap above the summary — $reason. The '
              'estimate carries a deliberate one-pixel guard per measured '
              'line, so a few px of slack remain.',
        );
        final regionRect = tester.getRect(_resultScrollable);
        expect(
          strip.bottom,
          closeTo(regionRect.bottom - 12, 8),
          reason:
              'the content fills the region — the portrait takes the '
              'height that is left — $reason',
        );
      }
    }
  });

  testWidgets('the ten-pack result content is centred in the scroll '
      'region at 390x844 when it fits — one and three recruits', (
    tester,
  ) async {
    // The mockup centres the fitting result content (.mid's
    // justify-content:center; the compact size keeps flex-start). The
    // scroll padding (8 top / 12 bottom) is fixed chrome the brief
    // keeps, so the centring equalizes the margins inside the padded
    // content box — CSS distributes the free space inside the padding
    // box the same way. Top-aligned, the whole slack sits below the
    // summary; that top-aligned layout is the RED this test was
    // written against.
    Future<void> expectCentred(FlareBatch batch, String label) async {
      await _pumpFlare(
        tester,
        scrip: 2105,
        result: batch,
        viewport: _productViewport,
        realShell: true,
      );
      final margins = _resultContentMargins(
        tester,
        find.text(_en.flareFiredCount(batch.draws.length)),
      );
      expect(
        margins.top,
        closeTo(margins.bottom, 0.5),
        reason:
            '$label: the fitting content is centred — equal margins '
            "inside the region's padded content box (top ${margins.top}, "
            'bottom ${margins.bottom})',
      );
      expect(
        margins.maxScrollExtent,
        lessThan(0.5),
        reason: '$label: the content fits — centring must not scroll',
      );
    }

    await expectCentred(_oneRecruitBatch(), 'one recruit');
    await expectCentred(_threeRecruitBatch(), 'three recruits');
  });

  testWidgets('the ten-pack result still starts at the top and scrolls '
      'at 320x568', (tester) async {
    // Compact keeps the mockup's flex-start: content taller than the
    // viewport has no free space to distribute, so it paints from the
    // top padding and the second row still scrolls, as today.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _tenDrawBatch(),
      viewport: const Size(320, 568),
      realShell: true,
    );
    final margins = _resultContentMargins(
      tester,
      find.text(_en.flareFiredCount(10)),
    );
    expect(
      margins.top,
      closeTo(0, 0.5),
      reason: "the content starts at the region's top padding",
    );
    expect(
      margins.maxScrollExtent,
      greaterThan(0),
      reason: 'the second row still needs the short scroll',
    );
  });

  testWidgets('the single result: centred at 390x844, unchanged where it '
      'fills its height at 320x568', (tester) async {
    // The brief's "the single fills its height" was an assumption, and
    // it is false at 390x844 default text: the portrait reaches the
    // spec's 440px cap and leaves ~49px of slack. The mockup centres
    // the middle region on both result screens, so the same centring
    // rule applies to the single result. What must be unchanged is the
    // portrait's size (the 2:3 box, capped at 440 here) and the
    // internal layout (heading -> portrait -> gap -> summary, same
    // gaps): only the block's vertical position moves by half the
    // slack. At 320x568 the content fills the viewport — the
    // estimate's few-px residual is all the slack there is, so the
    // geometry stays the pre-wave one and the block starts at the
    // scroll content's start within it.
    Future<Rect> pumpSingle(Size viewport) async {
      await _pumpFlare(
        tester,
        scrip: 2105,
        result: FlareBatch([_newDraw(Character.sayo)]),
        viewport: viewport,
        realShell: true,
      );
      return tester.getRect(find.byKey(const ValueKey('flare-hero-sayo')));
    }

    final heading = find.text(_en.flareFiredCount(1));
    // OrionTitle uppercases its data, and "NEW RECRUIT" also paints as
    // the card's outcome — match the heading's OrionTitle widget.
    final title = findOrionTitle(_en.flareNewRecruitsTitle(1));
    final summary = find.byKey(const ValueKey('flare-summary'));
    final hero390 = await pumpSingle(_productViewport);
    // The portrait's painted size is the top-aligned layout's: at 390
    // default text the estimate's leftover clears the spec's 440px
    // cap, so the art rides the cap on its 2:3 box (293⅓ x 440).
    expect(
      hero390.height,
      closeTo(440, 0.5),
      reason: 'the measured 440px cap at 390 default text',
    );
    expect(
      hero390.width,
      closeTo(hero390.height * 2 / 3, 0.5),
      reason: "the art's 2:3 box",
    );
    // The internal gaps are the layout's constants — the same values
    // the top-aligned layout painted.
    expect(
      tester.getRect(title).top - tester.getRect(heading).bottom,
      closeTo(2, 0.5),
      reason: 'kicker -> title',
    );
    expect(
      hero390.top - tester.getRect(title).bottom,
      closeTo(12, 0.5),
      reason: 'heading -> portrait',
    );
    expect(
      tester.getRect(summary).top - hero390.bottom,
      closeTo(14, 0.5),
      reason: 'portrait -> summary at the full-size section gap',
    );
    // Only the block's position moved: the ~49px of slack splits
    // equally around the content, like the ten-pack's.
    final margins = _resultContentMargins(tester, heading);
    expect(
      margins.top,
      closeTo(margins.bottom, 0.5),
      reason:
          'at 390x844 the single content is centred like the ten-pack '
          '(top ${margins.top}, bottom ${margins.bottom}) — the mockup '
          'centres the residual under the capped 440px art',
    );
    expect(
      margins.maxScrollExtent,
      lessThan(0.5),
      reason: 'the content still fits — centring must not scroll',
    );

    // Where the premise holds — the content fills the viewport — the
    // geometry is the pre-wave one: only the estimate's few-px
    // residual remains as slack, so the wrapper adds no slack, the
    // block starts at the scroll content's start within it and never
    // above it — both bounds are two-sided, so neither a compact-only
    // upward paint translation clipping the content above the
    // viewport (negative top margin) nor any downward shift can
    // pass — and the result stays scroll-free.
    final hero320 = await pumpSingle(const Size(320, 568));
    final margins320 = _resultContentMargins(tester, heading);
    expect(
      margins320.top + margins320.bottom,
      closeTo(0, 5),
      reason:
          'the content still fills the region — the wrapper adds '
          'no slack for the single result, and the residual is '
          'bounded by absolute value; a vertical translation keeps '
          'the sum, so the two-sided top margin below is what '
          'fails a shifted block',
    );
    expect(
      margins320.top,
      inInclusiveRange(-0.5, 5),
      reason:
          "the block starts at the scroll content's start — only the "
          "estimate's few-px residual sits above it; the bound is "
          'two-sided, so a compact-only upward translation that '
          'clips the content above the viewport fails too',
    );
    expect(
      margins320.maxScrollExtent,
      lessThan(0.5),
      reason: 'the single result stays scroll-free at 320x568',
    );
    // The pre-wave size guarantees hold, and the internal gaps are the
    // same constants as at 390 (compact section gap included).
    expect(
      hero320.height,
      closeTo(hero320.width * 3 / 2, 1),
      reason: "the art's 2:3 box at 320 too",
    );
    expect(
      hero320.height,
      greaterThan(200),
      reason: 'the art stays clear of the 200px floor',
    );
    expect(
      hero320.height,
      lessThan((320 - 28) * 3 / 2),
      reason: 'the art stays below the 438px width cap',
    );
    expect(
      tester.getRect(title).top - tester.getRect(heading).bottom,
      closeTo(2, 0.5),
      reason: 'kicker -> title',
    );
    expect(
      hero320.top - tester.getRect(title).bottom,
      closeTo(12, 0.5),
      reason: 'heading -> portrait',
    );
    expect(
      tester.getRect(summary).top - hero320.bottom,
      closeTo(8, 0.5),
      reason: 'portrait -> summary at the compact section gap',
    );
  });

  testWidgets('the ten-pack first tile row and its outcomes are visible '
      'at 320x568 in the shell; only the second row needs a scroll', (
    tester,
  ) async {
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _tenDrawBatch(),
      viewport: const Size(320, 568),
      realShell: true,
    );
    final regionRect = tester.getRect(_resultScrollable);
    // The two recruit cards lead at the mockup's hero box: the row's
    // halves at 320 (141px wide, the art at its 0.7 ratio) — the caption
    // rides the art, nothing grows below.
    for (final member in ['kaito', 'tetsuo']) {
      final hero = tester.getRect(find.byKey(ValueKey('flare-hero-$member')));
      expect(hero.width, lessThanOrEqualTo(150.5));
      expect(
        hero.height,
        closeTo(hero.width / 0.7, 1),
        reason: "the mockup's hero box — the art at its 0.7 ratio",
      );
      expect(
        hero.bottom,
        lessThanOrEqualTo(regionRect.bottom + 0.5),
        reason: 'the recruit cards are visible without a scroll',
      );
    }
    // The whole first tile row — faces and their outcomes — sits inside
    // the region without scrolling.
    for (var i = 0; i < 5; i += 1) {
      final face = tester.getRect(find.byKey(ValueKey('flare-draw-face-$i')));
      expect(
        face.bottom,
        lessThanOrEqualTo(regionRect.bottom + 0.5),
        reason: "draw $i's face is visible without a scroll",
      );
      final caption = tester.getRect(
        find
            .descendant(
              of: find.byKey(ValueKey('flare-draw-$i')),
              matching: find.byType(RichText),
            )
            .last,
      );
      expect(
        caption.bottom,
        lessThanOrEqualTo(regionRect.bottom + 0.5),
        reason: "draw $i's outcome is visible without a scroll",
      );
    }
    // The second row needs a short scroll, not a long one.
    final position = tester.state<ScrollableState>(_resultScrollable).position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(position.maxScrollExtent, lessThan(160), reason: 'a short scroll');
  });

  testWidgets('two and three recruits share one hero row: the first tile '
      'row stays visible at 320x568 and the batches fit at 390x844, in '
      'every language', (tester) async {
    // R1: up to three recruit cards share one row, each card min(150,
    // (row − gap·(n−1))/n) — a wrapped hero row must not push the first
    // tile row with its outcomes behind the compact shell's scroll.
    // Painted geometry only: card, tile, outcome and action rects.
    const compactViewport = Size(320, 568);
    // The real Japanese and Chinese advances: this test fits captions
    // and headings in ja/zh, so a focused run must measure what a
    // device paints — not the harness's ~0.6em notdef boxes (海斗
    // 17px instead of 30px). The title style carries its own fallback
    // family — the theme-level metrics font never reaches it, so the
    // heading needs its own face.
    await tester.runAsync(() async {
      await loadCjkMetricsFont();
      await loadCjkTitleMetrics();
    });
    final batches = [
      ('two recruits', _tenDrawBatch(), ['kaito', 'tetsuo']),
      ('three recruits', _threeRecruitBatch(), ['kaito', 'tetsuo', 'sayo']),
    ];
    // The painted row the shown cards share, per pump: the hero row's
    // own LayoutBuilder is stretched to the full row width by the
    // scroll content, and the space between the first two painted cards
    // is the row's gap — both measured, never guessed, so the R1
    // formula below is asserted against the row the cards really paint
    // in (292px at 320, 362px at 390).
    (double, double) paintedRow(List<Rect> rects, String firstMember) {
      final rowRect = tester.getRect(
        find
            .ancestor(
              of: find.byKey(ValueKey('flare-hero-$firstMember')),
              matching: find.byType(LayoutBuilder),
            )
            .first,
      );
      return (rowRect.width, rects[1].left - rects[0].right);
    }

    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      for (final (label, batch, members) in batches) {
        await _pumpFlare(
          tester,
          scrip: 2105,
          result: batch,
          viewport: compactViewport,
          locale: locale,
          theme: theme,
          realShell: true,
        );
        final reason = '$label, ${locale.languageCode}, 320x568';
        final regionRect = tester.getRect(_resultScrollable);
        // One hero row: equal tops, and every card exactly the R1
        // formula min(150, (rowWidth − gap·(n−1))/n) at the painted
        // row's width and gap — equal-width cards alone would let a
        // narrower row pass.
        final heroRects = [
          for (final member in members)
            tester.getRect(find.byKey(ValueKey('flare-hero-$member'))),
        ];
        final (rowWidth, gap) = paintedRow(heroRects, members.first);
        final expectedCardWidth = math.min(
          150.0,
          (rowWidth - gap * (members.length - 1)) / members.length,
        );
        for (final rect in heroRects) {
          expect(
            rect.top,
            closeTo(heroRects.first.top, 0.5),
            reason: 'the recruits share one row — $reason',
          );
          expect(
            rect.width,
            closeTo(expectedCardWidth, 0.5),
            reason:
                'each card is min(150, (rowWidth − gap·(n−1))/n) — '
                '$reason',
          );
          expect(
            rect.width,
            lessThanOrEqualTo(150.5),
            reason: 'a recruit card stays inside the 150 px cap — $reason',
          );
        }
        // The whole first tile row — faces and their outcomes — sits
        // inside the region without scrolling.
        for (var i = 0; i < 5; i += 1) {
          final face = tester.getRect(
            find.byKey(ValueKey('flare-draw-face-$i')),
          );
          expect(
            face.bottom,
            lessThanOrEqualTo(regionRect.bottom + 0.5),
            reason: "draw $i's face shows without a scroll — $reason",
          );
          final outcome = tester.getRect(
            find
                .descendant(
                  of: find.byKey(ValueKey('flare-draw-$i')),
                  matching: find.byType(RichText),
                )
                .last,
          );
          expect(
            outcome.top,
            greaterThanOrEqualTo(regionRect.top - 0.5),
            reason: "draw $i's outcome is fully inside the region — $reason",
          );
          expect(
            outcome.bottom,
            lessThanOrEqualTo(regionRect.bottom + 0.5),
            reason: "draw $i's outcome shows without a scroll — $reason",
          );
        }
        // The second tile row's position is pinned per batch — the
        // scroll extent must come from that row, not merely from
        // something. Two recruits (the mockup's batch, 201px hero art)
        // push it below the fold: their outcomes wait at 472px, well
        // below the region's 426px bottom, and only the scroll brings
        // them in. Three recruits shrink to 91px cards on the fixed
        // 150×214 ratio — the hero row is 129px tall, the grid lands
        // 72px higher, and the whole second row already shows; the
        // scroll is the summary tail alone. Asserting the fold for both
        // batches would demand the old wrapped hero row back.
        for (var i = 5; i < 10; i += 1) {
          final outcome = tester.getRect(
            find
                .descendant(
                  of: find.byKey(ValueKey('flare-draw-$i')),
                  matching: find.byType(RichText),
                )
                .last,
          );
          if (members.length == 2) {
            expect(
              outcome.top,
              greaterThanOrEqualTo(regionRect.bottom - 0.5),
              reason: "draw $i's outcome waits below the fold — $reason",
            );
          } else {
            expect(
              outcome.bottom,
              lessThanOrEqualTo(regionRect.bottom + 0.5),
              reason:
                  "draw $i's outcome already shows without a scroll — "
                  '$reason',
            );
          }
        }
        // Only the region's tail needs a scroll (the second row for
        // two recruits, the summary for three), and the fixed actions
        // stay below the region.
        final position = tester
            .state<ScrollableState>(_resultScrollable)
            .position;
        expect(
          position.maxScrollExtent,
          greaterThan(0),
          reason: 'the compact shell still needs a scroll — $reason',
        );
        final againBefore = tester.getRect(
          find.byKey(const ValueKey('flare-again')),
        );
        expect(
          againBefore.top,
          greaterThanOrEqualTo(regionRect.bottom),
          reason: 'the actions stay fixed below the region — $reason',
        );

        // Scrolling to the end brings the second row fully into view:
        // its outcomes and the summary paint inside the region while
        // both actions stay fixed on screen.
        await tester.drag(
          _resultScrollable,
          Offset(0, -position.maxScrollExtent),
        );
        await tester.pumpAndSettle();
        for (var i = 5; i < 10; i += 1) {
          final outcome = tester.getRect(
            find
                .descendant(
                  of: find.byKey(ValueKey('flare-draw-$i')),
                  matching: find.byType(RichText),
                )
                .last,
          );
          expect(
            outcome.top,
            greaterThanOrEqualTo(regionRect.top - 0.5),
            reason: "draw $i's outcome survives the scroll — $reason",
          );
          expect(
            outcome.bottom,
            lessThanOrEqualTo(regionRect.bottom + 0.5),
            reason: "draw $i's outcome survives the scroll — $reason",
          );
        }
        final summary = tester.getRect(
          find.byKey(const ValueKey('flare-summary')),
        );
        expect(
          summary.top,
          greaterThanOrEqualTo(regionRect.top - 0.5),
          reason: 'the summary shows with the second row — $reason',
        );
        expect(
          summary.bottom,
          lessThanOrEqualTo(regionRect.bottom + 0.5),
          reason: 'the summary shows with the second row — $reason',
        );
        final again = tester.getRect(find.byKey(const ValueKey('flare-again')));
        final roster = tester.getRect(
          find.byKey(const ValueKey('flare-to-roster')),
        );
        expect(
          again.top,
          greaterThanOrEqualTo(regionRect.bottom - 0.5),
          reason:
              'the actions stay fixed below the region after the scroll '
              '— $reason',
        );
        expect(
          roster.bottom,
          lessThanOrEqualTo(compactViewport.height + 0.5),
          reason: 'both actions stay on screen after the scroll — $reason',
        );

        // The same batches fit the full-size shell without a scroll —
        // and keep the same one-row geometry at the wider 362px row.
        await _pumpFlare(
          tester,
          scrip: 2105,
          result: batch,
          locale: locale,
          theme: theme,
          realShell: true,
        );
        final fullReason = '$label, ${locale.languageCode}, 390x844';
        final fullHeroRects = [
          for (final member in members)
            tester.getRect(find.byKey(ValueKey('flare-hero-$member'))),
        ];
        final (fullRowWidth, fullGap) = paintedRow(
          fullHeroRects,
          members.first,
        );
        final fullExpectedCardWidth = math.min(
          150.0,
          (fullRowWidth - fullGap * (members.length - 1)) / members.length,
        );
        for (final rect in fullHeroRects) {
          expect(
            rect.top,
            closeTo(fullHeroRects.first.top, 0.5),
            reason: 'the recruits share one row at 390 — $fullReason',
          );
          expect(
            rect.width,
            closeTo(fullExpectedCardWidth, 0.5),
            reason:
                'each card is min(150, (rowWidth − gap·(n−1))/n) at 390 '
                '— $fullReason',
          );
        }
        final fullPosition = tester
            .state<ScrollableState>(_resultScrollable)
            .position;
        expect(
          fullPosition.maxScrollExtent,
          lessThan(0.5),
          reason: 'everything fits at 390x844 — $fullReason',
        );
      }
    }

    // A single recruit keeps the 150 px cap at 390.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: FlareBatch([
        _newDraw(Character.sayo),
        _duplicateDraw(Character.haruto),
        _duplicateDraw(Character.mio),
        _duplicateDraw(Character.hikari),
        _duplicateDraw(Character.akane),
        _duplicateDraw(Character.jin),
        _duplicateDraw(Character.shiori),
        _duplicateDraw(Character.kaito),
        _duplicateDraw(Character.tetsuo),
        _duplicateDraw(Character.elena),
      ]),
      realShell: true,
    );
    final solo = tester.getRect(find.byKey(const ValueKey('flare-hero-sayo')));
    expect(
      solo.width,
      closeTo(150, 0.5),
      reason: 'a lone recruit stays at the 150 px cap at 390',
    );
  });

  testWidgets('the grown caption reserves what it paints; the forced '
      'bound falls back conservatively', (tester) async {
    // B1: at default text the caption rides the art and reserves nothing
    // (covered by the shell test). When the wrapped caption misses the
    // overlay budget — 3x text here — the card grows below the art and
    // the estimate must reserve at least what the card finally paints.
    const viewport = Size(320, 568);
    Future<double> pumpedReservation(double scale) async {
      await _pumpFlare(
        tester,
        scrip: 10,
        result: FlareBatch([_duplicateDraw(Character.haruto)]),
        viewport: viewport,
        textScaler: TextScaler.linear(scale),
      );
      final heroKey = find.byKey(const ValueKey('flare-hero-haruto'));
      final art = tester.getRect(
        find
            .descendant(of: heroKey, matching: find.byType(OrionAtlasSprite))
            .first,
      );
      final name = tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: heroKey,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is RichText && widget.text.toPlainText() == 'Haruto',
              ),
            ),
          )
          .size
          .height;
      final outcome = tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: heroKey,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is RichText &&
                    widget.text.toPlainText() ==
                        _en.flareDrawRefund(grouped(10)),
              ),
            ),
          )
          .size
          .height;
      // _PortraitCard's shared caption furniture: the gap between the
      // lines and the caption's vertical padding.
      const captionGap = 2.0;
      const captionPadVertical = 14.0;
      final painted = name + captionGap + outcome + captionPadVertical;
      expect(
        tester.getRect(heroKey).bottom,
        greaterThan(art.bottom),
        reason:
            'at ${scale}x the caption misses the overlay budget and '
            'grows below the art',
      );
      return tester
              .state<FlareViewState>(find.byType(FlareView))
              .lastCaptionReservation -
          painted;
    }

    expect(await pumpedReservation(3), greaterThanOrEqualTo(-1));
    _expectCaptionsInsideCards(tester, 'the grown caption at 3x');

    // The estimate's bound, forced to zero, takes the conservative
    // fallback: the reservation only grows, so the layout stays covered.
    FlareView.captionEstimateBound = 0;
    addTearDown(() => FlareView.captionEstimateBound = 16);
    expect(await pumpedReservation(3), greaterThanOrEqualTo(-1));
    _expectCaptionsInsideCards(tester, 'the forced-bound fallback at 3x');
  });

  testWidgets('the measured action block keeps the lone portrait '
      'scroll-free at huge text', (tester) async {
    // B7: the actions' `height` is only a floor — at 3.7x the stacked
    // result labels paint a far taller block (164px painted here) than
    // the old 52px-per-button constant assumed (134px), and a portrait
    // reserved on the constant rides the width cap no matter how tall
    // the actions really paint. The viewport below leaves the card
    // 450px: enough that the art settles strictly between the 200px
    // floor and the 438px row-width cap, where the action height is
    // what limits it — the old constant lands the art on the cap.
    const scale = 3.7;
    const rowWidth = 320.0 - 28;
    Future<(double, double)> contentAt(double viewportHeight) async {
      await _pumpFlare(
        tester,
        scrip: 10,
        result: FlareBatch([_duplicateDraw(Character.haruto)]),
        viewport: Size(320, viewportHeight),
        textScaler: const TextScaler.linear(scale),
      );
      final region = tester.getRect(_resultScrollable);
      final strip = tester.getRect(
        find
            .ancestor(
              of: find.text('BALANCE'),
              matching: find.byWidgetPredicate(
                (widget) => widget is Container && widget.decoration != null,
              ),
            )
            .first,
      );
      final hero = tester.getRect(
        find.byKey(const ValueKey('flare-hero-haruto')),
      );
      final heading = tester.getRect(find.text(_en.flareFiredCount(1)));
      // The painted content without the art (heading, gaps, summary,
      // scroll pads), and the painted actions block (buttons + their
      // fixed padding) below the region. Centring offsets the content's
      // painted position inside the region, so measure the content's
      // own extent — heading top to summary bottom, plus both scroll
      // pads (8 + 12) — instead of a region-relative position; the
      // extent is the same quantity the top-aligned layout measured.
      final contentNoArt = strip.bottom - heading.top + 20 - hero.height;
      final actionsBlock =
          tester.getRect(find.byType(FlareView)).bottom - region.bottom;
      return (contentNoArt, actionsBlock);
    }

    final (contentNoArt, actionsBlock) = await contentAt(1600);
    expect(
      actionsBlock,
      greaterThan(134),
      reason: 'the stacked actions paint past the old 52px constant',
    );

    // The viewport that leaves the card 450px — the art lands strictly
    // between the floor and the width cap, so the action height binds.
    final target = contentNoArt + actionsBlock + 450;
    await _pumpFlare(
      tester,
      scrip: 10,
      result: FlareBatch([_duplicateDraw(Character.haruto)]),
      viewport: Size(320, target),
      textScaler: const TextScaler.linear(scale),
    );
    final position = tester.state<ScrollableState>(_resultScrollable).position;
    expect(
      position.maxScrollExtent,
      lessThan(0.5),
      reason: 'the measured actions keep the constructed layout scroll-free',
    );
    final art = tester.getRect(
      find
          .descendant(
            of: find.byKey(const ValueKey('flare-hero-haruto')),
            matching: find.byType(OrionAtlasSprite),
          )
          .first,
    );
    expect(
      art.height,
      greaterThan(200),
      reason: 'the art stays clear of the floor',
    );
    expect(
      art.height,
      lessThan(rowWidth * 3 / 2),
      reason:
          'the art stays strictly below the width-derived cap — the '
          'measured action block, not the cap, limits it',
    );
  });

  testWidgets('a caption that misses its overlay budget is reserved away '
      'from the 200px floor', (tester) async {
    // The grown-caption reservation at a comfortable card height: at 6x
    // the duplicate caption wraps past the overlay budget even at the
    // settled art's width, so the card grows below the art — and the
    // viewport below (320x3200) leaves the settled art ~317px, well
    // clear of the 200px floor. The estimate must charge the wrapped
    // caption (no scroll, reservation covers the painted caption), the
    // way the deleted fix-wave sweep did.
    const scale = 6.0;
    await _pumpFlare(
      tester,
      scrip: 10,
      result: FlareBatch([_duplicateDraw(Character.haruto)]),
      viewport: const Size(320, 3200),
      textScaler: const TextScaler.linear(scale),
    );
    final heroKey = find.byKey(const ValueKey('flare-hero-haruto'));
    final hero = tester.getRect(heroKey);
    final art = tester.getRect(
      find
          .descendant(of: heroKey, matching: find.byType(OrionAtlasSprite))
          .first,
    );
    expect(
      hero.bottom,
      greaterThan(art.bottom + 0.5),
      reason: 'the caption misses the overlay budget and grows below the art',
    );
    expect(
      art.height,
      allOf(greaterThan(220), lessThan(292 * 3 / 2)),
      reason:
          'the settled art is away from the 200px floor and below the '
          'width cap — the reservation, not a clamp, sizes it',
    );
    expect(
      tester.state<ScrollableState>(_resultScrollable).position.maxScrollExtent,
      lessThan(0.5),
      reason: 'the grown caption is fully reserved — no scroll',
    );
    final paintedCaption = hero.height - art.height;
    expect(
      tester
          .state<FlareViewState>(find.byType(FlareView))
          .lastCaptionReservation,
      greaterThanOrEqualTo(paintedCaption - 1),
      reason: 'the estimate reserves at least the painted caption',
    );
    _expectCaptionsInsideCards(tester, 'the grown caption off the floor');
  });

  testWidgets('batches of zero, one, three and five recruits; with five the '
      'last two stay NEW in the grid', (tester) async {
    await _pumpFlare(tester, scrip: 2105, result: _allDuplicateBatch());
    expect(findOrionTitle('No new recruits'), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-haruto')), findsNothing);
    expect(find.textContaining('SPARE DOG TAG'), findsOneWidget);

    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.sayo)]),
    );
    expect(findOrionTitle('New recruit'), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);

    await _pumpFlare(tester, scrip: 40, result: _threeRecruitBatch());
    expect(findOrionTitle('3 new recruits'), findsOneWidget);
    for (final member in [Character.kaito, Character.tetsuo, Character.sayo]) {
      expect(find.byKey(ValueKey('flare-hero-${member.name}')), findsOneWidget);
    }

    await _pumpFlare(tester, scrip: 40, result: _fiveRecruitBatch());
    expect(findOrionTitle('5 new recruits'), findsOneWidget);
    // Up to three recruit cards; recruits four and five appear only in
    // the face grid — still marked NEW on their rank-bordered tiles.
    expect(find.byKey(const ValueKey('flare-hero-kaito')), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-tetsuo')), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-elena')), findsNothing);
    expect(find.byKey(const ValueKey('flare-hero-rin')), findsNothing);
    expect(find.text('NEW'), findsNWidgets(5));
    final uiTheme = OrionUiTheme.of(
      tester.element(find.byKey(const ValueKey('flare-draw-face-5'))),
    );
    final batch = _fiveRecruitBatch();
    for (final index in [5, 6]) {
      expect(
        (tester
                    .widget<Container>(
                      find.byKey(ValueKey('flare-draw-face-$index')),
                    )
                    .decoration!
                as BoxDecoration)
            .border,
        Border.all(
          color: batch.draws[index].rank.orionColor(uiTheme),
          width: 1.5,
        ),
        reason: 'draw $index is a rank-bordered recruit tile',
      );
    }
  });

  testWidgets('the refund total equals the sum of the draws and the block '
      'hides without duplicates', (tester) async {
    final batch = _tenDrawBatch();
    await _pumpFlare(tester, scrip: 2105, result: batch);
    expect(batch.totalScripRefund, 2070);
    expect(
      find.text(_en.flareRefundTotal(grouped(batch.totalScripRefund))),
      findsOneWidget,
    );
    expect(find.text('8 SPARE DOG TAGS TRADED'), findsOneWidget);
    expect(find.text('2,105'), findsOneWidget);
    expect(find.text('BALANCE'), findsOneWidget);
    // The broad strip keeps the balance beside the trade-in details: it
    // starts above the refund row the details stack beneath.
    expect(
      tester.getRect(find.text('BALANCE')).top,
      lessThan(
        tester.getRect(find.text(_en.flareRefundTotal(grouped(2070)))).top,
      ),
    );

    // Ten duplicates: the block shows with the full trade-in.
    await _pumpFlare(tester, scrip: 2105, result: _allDuplicateBatch());
    expect(find.textContaining('SPARE DOG TAG'), findsOneWidget);
    expect(find.text(_en.flareRefundTotal(grouped(100))), findsOneWidget);

    // A duplicate-free batch hides the block and keeps the balance.
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.sayo)]),
    );
    expect(find.textContaining('SPARE DOG TAG'), findsNothing);
    expect(find.text(_en.flareRefundTotal(grouped(0))), findsNothing);
    expect(find.text('BALANCE'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
  });

  testWidgets('no result text is cut at 1.5x, 2x and 3x text in any '
      'language', (tester) async {
    const viewport = Size(320, 568);
    final batches = <FlareBatch Function()>[
      _allDuplicateBatch,
      () => FlareBatch([_newDraw(Character.sayo)]),
      _tenDrawBatch,
    ];
    for (final scale in const [1.5, 2.0, 3.0]) {
      for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
        final theme = locale == const Locale('en') ? null : _cjkTheme();
        for (final (count, batch) in batches.indexed) {
          await _pumpFlare(
            tester,
            scrip: 2105,
            result: batch(),
            viewport: viewport,
            locale: locale,
            theme: theme,
            textScaler: TextScaler.linear(scale),
          );
          expectNoCutParagraphs(
            tester,
            '${locale.languageCode} at ${scale}x, batch $count',
          );
        }
      }
    }
  });

  testWidgets('at 320x568 and 3x text the last outcome and the balance '
      'scroll into view and both actions stay on screen', (tester) async {
    // The fixed actions occupy the bottom of the screen, so "inside the
    // screen" is not "readable": the last outcome and the balance must
    // land fully inside the scroll viewport — the region above the
    // actions — after scrolling. The shell's reduced viewport (429 px at
    // 568, spec §3) constrains that region harder than the bare screen,
    // so both cases are exercised.
    const viewport = Size(320, 568);
    const shells = <(String, double?)>[
      ('the full screen', null),
      ('the shell-constrained screen', 429.0),
    ];
    for (final (label, shellViewportHeight) in shells) {
      await _pumpFlare(
        tester,
        scrip: 2105,
        result: _tenDrawBatch(),
        viewport: viewport,
        shellViewportHeight: shellViewportHeight,
        textScaler: const TextScaler.linear(3),
        onResultDone: () {},
        onOpenRoster: () {},
      );
      final reason = label;
      final viewportRect = tester.getRect(_resultScrollable);
      final shellRect = tester.getRect(find.byType(FlareView));

      void expectActionsFixed(String at) {
        for (final key in const [
          ValueKey('flare-again'),
          ValueKey('flare-to-roster'),
        ]) {
          final rect = tester.getRect(find.byKey(key));
          expect(
            rect.top,
            greaterThanOrEqualTo(viewportRect.bottom - 0.5),
            reason: 'the actions sit below the region $at — $reason',
          );
          expect(
            rect.bottom,
            lessThanOrEqualTo(shellRect.bottom + 0.5),
            reason: 'the actions stay on screen $at — $reason',
          );
        }
      }

      expectActionsFixed('before scrolling');

      final position = tester
          .state<ScrollableState>(_resultScrollable)
          .position;
      expect(
        position.maxScrollExtent,
        greaterThan(0),
        reason: 'the middle scrolls — $reason',
      );
      void expectInsideViewport(Finder finder, String what) {
        final rect = tester.getRect(finder);
        expect(
          rect.top,
          greaterThanOrEqualTo(viewportRect.top - 0.5),
          reason: '$what inside the scroll viewport — $reason',
        );
        expect(
          rect.bottom,
          lessThanOrEqualTo(viewportRect.bottom + 0.5),
          reason: '$what inside the scroll viewport — $reason',
        );
      }

      // Each is reachable on its own: the spec asks for the last
      // outcome and the balance to be scrollable into view, and at 3x
      // the trade-in strip alone outgrows the region, so they cannot
      // share the screen. Full containment, not a mere intersection —
      // a box that intersects the region can keep its outcome clipped
      // at the region's edge, where the fixed actions sit.
      await tester.ensureVisible(find.byKey(const ValueKey('flare-draw-9')));
      await tester.pumpAndSettle();
      expectInsideViewport(
        find.byKey(const ValueKey('flare-draw-9')),
        'the last outcome lands',
      );
      await tester.ensureVisible(find.text('BALANCE'));
      await tester.pumpAndSettle();
      expectInsideViewport(find.text('BALANCE'), 'the balance label lands');
      expectInsideViewport(find.text(grouped(2105)), 'the balance value lands');
      expectActionsFixed('after scrolling');
    }
  });

  testWidgets('the odds keep one semantics node over the six columns only; '
      'the refund line reads exactly once, in every language, with and '
      'without the guarantee', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final eligible in const [false, true]) {
        for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
          final l10n = lookupAppLocalizations(locale);
          final theme = locale == const Locale('en') ? null : _cjkTheme();
          await _pumpFlare(
            tester,
            scrip: 1240,
            onFire: (_) => true,
            firstTenFlareEligible: eligible,
            locale: locale,
            theme: theme,
          );
          final reason = '${locale.languageCode}, guarantee $eligible';

          // One odds node over the six columns; the raw rates are not
          // separately reachable.
          final rates = _rarenessOrder
              .map((rank) => '${rank.label} ${_rateLabel(rank)}')
              .join(l10n.commonListSeparator);
          expect(
            find.bySemanticsLabel(l10n.flareRatesSemantics(rates)),
            findsOneWidget,
            reason: 'odds node — $reason',
          );
          expect(
            find.bySemanticsLabel(_rateLabel(CharacterRank.s)),
            findsNothing,
            reason: 'no separate rate node — $reason',
          );

          // The refund line is plain text below the odds node — reachable
          // exactly once, never swallowed by the odds' exclusion.
          final refunds = GameBalance.flareDuplicateScripRefund.values;
          expect(
            find.bySemanticsLabel(
              l10n.flareRefundRange(
                grouped(refunds.reduce(math.min)),
                grouped(refunds.reduce(math.max)),
              ),
            ),
            findsOneWidget,
            reason: 'refund line once — $reason',
          );

          // The guarantee line reads once while it holds, and is gone
          // otherwise — its presence never duplicates either line above.
          expect(
            find.bySemanticsLabel(l10n.flareGuaranteeLine),
            eligible ? findsOneWidget : findsNothing,
            reason: 'guarantee line — $reason',
          );
        }
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('flare backdrop painted art covers the full viewport, no '
      'letterbox bands', (tester) async {
    await expectBackdropCoversViewport(
      tester,
      backdropKey: const ValueKey('flare-backdrop-art'),
      art: OrionArt.scene(OrionSceneArt.camp),
      viewports: const [Size(320, 568), Size(390, 844)],
      pump: (viewport) => _pumpFlare(tester, viewport: viewport),
    );
  });
}
