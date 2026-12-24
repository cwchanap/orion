import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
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
/// painted bounds. The cards clip their children, so a caption that
/// outgrows the card would be cut rather than painted outside — this
/// reads the paint, which the layout harness would not notice.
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
            expect(
              box.bottom - box.top,
              closeTo(16, 1),
              reason: '$name paints at the readable 16px — $reason',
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
        expect(
          box.bottom - box.top,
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
      expect(
        box.bottom - box.top,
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
      'ja': '重複はランクに応じて{min}～{max}スクリップ還元',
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

      // The held save: one fired pack, the write still draining.
      await tester.tap(_fireButton(1));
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
      // backdrop FutureBuilder and paint its sprite.
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('flare-backdrop-art')),
          matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
        ),
        findsOneWidget,
        reason: 'the backdrop sprite never resolved into painted art',
      );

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
    // The art fills the leftover height at the 2:3 ratio; the caption
    // paints below it and grows the card.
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
    expect(heroArt.width / heroArt.height, closeTo(2 / 3, 0.01));

    await _pumpFlare(
      tester,
      scrip: 10,
      result: FlareBatch([_duplicateDraw(Character.haruto)]),
    );

    expect(find.text('1 FLARE FIRED'), findsOneWidget);
    expect(findOrionTitle('No new recruits'), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-haruto')), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-draw-0')), findsNothing);
    // The wide portrait carries the full refund line in the refund colour.
    expect(find.text(_en.flareDrawRefund(grouped(10))), findsOneWidget);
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
    const viewport = Size(320, 568);
    // The row is 292 wide at 320. Japanese and Chinese headings are one
    // run-on word: the fit-to-width default scales the whole line to the
    // row at large text; the wrapping mode must break it between glyphs
    // at full size instead.
    final cases = <(Locale, FlareBatch Function(), double, String, int)>[
      // "新たな仲間なし" misses the row at 3x — two full-size lines.
      (const Locale('ja'), _allDuplicateBatch, 3.0, '新たな仲間なし', 2),
      // "沒有新成員" fits even at 3x — one line, never scaled.
      (const Locale('zh'), _allDuplicateBatch, 3.0, '沒有新成員', 1),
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
      // Painted scale and line breaks: every line at the title's full
      // text size, broken into exactly [lines] painted lines.
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(heading),
      );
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

  testWidgets('result portrait names wrap at full size; the fan keeps its '
      'fit-to-width names', (tester) async {
    const viewport = Size(320, 568);
    // The single result portrait: "Sayo Kitami" at 3x misses its card's
    // inner width and must wrap at full size, never scale.
    await _pumpFlare(
      tester,
      scrip: 10,
      result: FlareBatch([_duplicateDraw(Character.sayo)]),
      viewport: viewport,
      textScaler: const TextScaler.linear(3),
    );
    expect(
      find.ancestor(
        of: find.text('Sayo Kitami'),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
      reason: 'the result portrait name must not scale to fit',
    );
    final nameParagraph = tester.renderObject<RenderParagraph>(
      find.text('Sayo Kitami'),
    );
    final nameBoxes = nameParagraph.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 'Sayo Kitami'.length),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    final nameLineTops = nameBoxes.map((box) => box.top.round()).toSet();
    // The exact line count is a font fact, not a spec value: what the
    // spec pins is "wraps at full size, never shrinks" — more than one
    // line, every line at the 3x height.
    expect(
      nameLineTops.length,
      greaterThan(1),
      reason: 'the long name wraps at full size',
    );
    for (final box in nameBoxes) {
      expect(
        box.bottom - box.top,
        closeTo(39, 0.5),
        reason: 'the name wraps at full size, never scales',
      );
    }
    expect(
      nameParagraph.size.height,
      closeTo(nameLineTops.length * 39, 1),
      reason: 'every line paints at the full 3x height',
    );

    // A recruit card in the ten-draw result: same rule.
    await _pumpFlare(
      tester,
      scrip: 2105,
      result: _tenDrawBatch(),
      viewport: viewport,
      textScaler: const TextScaler.linear(3),
    );
    expect(
      find.ancestor(
        of: find.text('Kaito Narumi'),
        matching: find.byType(FittedBox),
      ),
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
    // text scale would let it double. The cards reflow instead — wider
    // text wraps inside the card, it never widens the card.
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
            lessThanOrEqualTo(rects[i].width + 0.5),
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

    final kicker = tester.getRect(find.text('1 FLARE FIRED'));
    expect(
      kicker.center.dx,
      closeTo(_productViewport.width / 2, 1),
      reason: 'the kicker is centred over the title, not left-aligned',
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

  testWidgets('the single portrait takes the height the painted layout '
      'leaves', (tester) async {
    // The leftover estimate must measure the summary branch that paints
    // (side by side at this width) and only the gaps the screen paints:
    // it charged a stacked duplicate summary plus a 14 px gap the single
    // result never paints, leaving the portrait tens of pixels short of
    // the space the spec gives it. At 320x568 and default text the
    // leftover sits between the 200 floor and the 440 cap, so it binds.
    const viewport = Size(320, 568);
    for (final batch in [
      FlareBatch([_duplicateDraw(Character.sayo)]),
      FlareBatch([_newDraw(Character.kaito)]),
    ]) {
      await _pumpFlare(tester, scrip: 10, result: batch, viewport: viewport);
      final reason = batch.draws.single.isNew
          ? 'a lone recruit'
          : 'a lone duplicate';
      final viewportRect = tester.getRect(_resultScrollable);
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
      // The content fills the region — no scroll — with the strip's
      // bottom on the region's own 12px pad and no gap above the strip:
      // the portrait takes exactly the height that is left.
      final position = tester
          .state<ScrollableState>(_resultScrollable)
          .position;
      expect(
        position.maxScrollExtent,
        lessThan(0.5),
        reason: 'fits without a scroll — $reason',
      );
      expect(
        strip.bottom,
        closeTo(viewportRect.bottom - 12, 8),
        reason:
            'the portrait takes the height that is left — $reason. The '
            'estimate carries a deliberate one-pixel guard per measured '
            'line, so a few px of slack remain; a gap or a wrong summary '
            'branch costs 14 px or more.',
      );
      expect(
        tester
            .getRect(
              find.byKey(
                ValueKey('flare-hero-${batch.draws.single.character.name}'),
              ),
            )
            .bottom,
        closeTo(strip.top, 5),
        reason:
            'no painted gap above the summary beyond the estimate\'s '
            'one-pixel guard per measured caption line — $reason. A wrong '
            'summary branch or a phantom gap costs 14 px or more.',
      );
    }
  });

  testWidgets('the exhausted estimate bound reserves at least what '
      'convergence reserves', (tester) async {
    // The round-3 finding's tail: when the caption-estimate loop runs out
    // of its bound, the last iterate can leave the reservation measured
    // a hair above the width that is about to paint, and the card then
    // grows a caption line that was never reserved. Production cannot
    // exhaust 16 rounds — every unsettled round adds a whole caption
    // line and the 200px art floor ends the cascade after a few — so the
    // test forces the bound down to 1 through the test-visible constant
    // and aims the painted width where the single measured round wraps:
    // there the fallback must reserve at least what full convergence
    // reserves, observable as the forced layout's art height never
    // exceeding the converged art height. Comparing the two layouts at
    // the same viewport also cancels the painted-fixed-chrome drift that
    // a large text scale brings, so the assertion stays about the
    // estimate alone.
    FlareView.captionEstimateBound = 1;
    addTearDown(() => FlareView.captionEstimateBound = 16);

    const heroKey = ValueKey('flare-hero-shiori');
    final nameText = Character.shiori.nameWithoutEpithet(_en);
    Finder heroName() => find.descendant(
      of: find.byKey(heroKey),
      matching: find.byWidgetPredicate(
        (widget) => widget is RichText && widget.text.toPlainText() == nameText,
      ),
    );
    Finder heroOutcome() => find.descendant(
      of: find.byKey(heroKey),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText() == _en.flareNewRecruit,
      ),
    );
    double artHeight() => tester
        .getRect(
          find.descendant(
            of: find.byKey(heroKey),
            matching: find.byType(OrionAtlasSprite),
          ),
        )
        .height;
    int paintedLines(Finder finder) {
      final paragraph = tester.renderObject<RenderParagraph>(finder);
      return paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: paragraph.text.toPlainText().length,
            ),
          )
          .length;
    }

    Future<double> pumpScaled(
      double width,
      double height, {
      double scale = 3,
    }) async {
      await _pumpFlare(
        tester,
        scrip: 40,
        result: FlareBatch([_newDraw(Character.shiori)]),
        viewport: Size(width, height),
        textScaler: TextScaler.linear(scale),
      );
      return artHeight();
    }

    // Control: with the bound forced to 1 the default layout still
    // settles in round 1 — it measures at the width the card already
    // paints — so nothing scrolls and no caption is cut.
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.shiori)]),
      viewport: const Size(320, 568),
    );
    expect(
      tester.state<ScrollableState>(_resultScrollable).position.maxScrollExtent,
      lessThan(0.5),
      reason: 'the forced bound changes nothing at default text',
    );
    _expectCaptionsInsideCards(tester, 'default text with the forced bound');

    // Reference pump: the art rides the row-width cap (292 x 3/2 = 438).
    // At 3x the name wraps to two lines at the full caption width while
    // the outcome stays one line there — the baseline the loop's first
    // measure reserves, which the aimed width must grow past.
    final cappedArt = await pumpScaled(320, 1600);
    expect(cappedArt, closeTo(438, 0.5), reason: 'the art rides the cap');
    final baselineNameLines = paintedLines(heroName());
    expect(
      baselineNameLines,
      lessThanOrEqualTo(2),
      reason: 'the name is a short wrapping run at the full caption width',
    );
    expect(
      paintedLines(heroOutcome()),
      1,
      reason: 'one outcome line at the full caption width',
    );
    final actionsBlock = 1600 - tester.getRect(_resultScrollable).height;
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
    final contentHeight = strip.bottom - region.top + 12;
    final nameLineBox =
        tester.renderObject<RenderParagraph>(heroName()).size.height /
        baselineNameLines;
    final outcomeLineBox = tester
        .renderObject<RenderParagraph>(heroOutcome())
        .size
        .height;

    // The name's wrap threshold in painted caption width. Probe pumps
    // settle round 1 at their own paint width — it measures exactly the
    // width the card paints — so the painted line count is the pure
    // width response.
    var wide = 320.0;
    var narrow = 165.0;
    await pumpScaled(narrow, 1600);
    expect(
      paintedLines(heroName()),
      greaterThanOrEqualTo(3),
      reason: 'the name wraps by a 125px caption width at 3x text',
    );
    while (wide - narrow > 1) {
      final mid = ((wide + narrow) / 2).floorToDouble();
      await pumpScaled(mid, 1600);
      if (paintedLines(heroName()) >= 3) {
        narrow = mid;
      } else {
        wide = mid;
      }
    }
    // The painted width where the name leaves two lines (within a pixel).
    final wrapWidth = wide - 40;

    // Aim the painted width between the unclamped-floor line (round 1's
    // art must stay above the 200px floor, or both layouts would clamp
    // to it and hide the difference) and the wrap threshold (bound-16's
    // second measure must cross it and grow, which is what the stale
    // reservation would have to cover). Both bounds tolerate the
    // estimate's few pixels of slack and the outcome line wrapping or
    // not — only the name's wrap is load-bearing.
    final artCostPerLine = (nameLineBox + outcomeLineBox) * 2 / 3;
    final windowLower = 121.33 + artCostPerLine + 3;
    final windowUpper = wrapWidth + nameLineBox * 2 / 3 - 2;
    expect(
      windowUpper - windowLower,
      greaterThan(6),
      reason:
          'the aiming window ($windowLower..$windowUpper) must clear the '
          "estimate's few pixels of slack",
    );
    final targetWidth = (windowLower + windowUpper) / 2;
    // Round 1 must measure a caption taller than the first measure: the
    // outcome wraps at the aimed width (the name there is never fewer
    // lines than at the full width — narrower only ever adds lines).
    await pumpScaled(targetWidth + 40, 1600);
    expect(
      paintedLines(heroOutcome()),
      greaterThanOrEqualTo(2),
      reason:
          'the outcome wraps at the aimed width, so round 1 reserves '
          "more than the loop's first measure and the forced bound runs "
          'out unsettled',
    );
    final targetArt = (targetWidth + 12) * 1.5;
    final viewportHeight = actionsBlock + contentHeight - cappedArt + targetArt;

    final boundArt = await pumpScaled(320, viewportHeight);
    _expectCaptionsInsideCards(tester, 'forced bound at the aimed width');
    FlareView.captionEstimateBound = 16;
    final convergedArt = await pumpScaled(320, viewportHeight);
    _expectCaptionsInsideCards(tester, 'converged at the aimed width');
    expect(
      boundArt,
      lessThanOrEqualTo(convergedArt + 0.5),
      reason:
          'the exhausted bound falls back to the floor-width caption, which '
          'reserves at least what convergence reserves, so its art '
          '(${boundArt}x) must not exceed the converged art '
          '(${convergedArt}x) — a taller art means the fallback kept a '
          'reservation measured above the width that finally paints',
    );

    // The cap interaction: the art height is
    // min(clamp(…, 200, 440), rowWidth·3/2), so a row narrower than
    // 133⅓ px pins the art BELOW the 200px floor, and the fallback must
    // then reserve at the width such an art paints — min(200,
    // rowWidth·3/2)·⅔ minus the caption's side padding — not at the
    // floor width. The bound goes to zero so the fallback is taken
    // unconditionally, and the crossing scale is tuned so the outcome
    // wraps strictly between the two widths: a floor-width reservation
    // then misses a line of the caption the capped art paints, and the
    // old correction grew the art to 200 — past the cap, wider than the
    // row itself.
    FlareView.captionEstimateBound = 0;
    const captionPadH = 12.0; // _PortraitCard.captionPad.horizontal
    const cappedRow = 120.0; // below 133⅓ — the cap cuts under the floor
    const cappedWidth =
        cappedRow - captionPadH; // 108 — what the capped art paints
    const floorWidth =
        200 * 2 / 3 - captionPadH; // 121.33… — what the floored art paints
    const crossingTarget = (cappedWidth + floorWidth) / 2;

    // The outcome's one-line painted width at 1x and 2x gives an affine
    // width(scale) fit, so the crossing scale is solved from the painted
    // paragraph without duplicating the caption's text style here.
    Future<double> outcomeWidth(double scale) async {
      await pumpScaled(320, 1600, scale: scale);
      expect(
        paintedLines(heroOutcome()),
        1,
        reason: 'the outcome is one line at the 280px caption at ${scale}x',
      );
      return tester.renderObject<RenderParagraph>(heroOutcome()).size.width;
    }

    final widthAt1x = await outcomeWidth(1);
    final widthAt2x = await outcomeWidth(2);
    expect(
      widthAt2x,
      greaterThan(widthAt1x),
      reason: 'the outcome widens with the scale',
    );
    final crossingScale =
        1 + (crossingTarget - widthAt1x) / (widthAt2x - widthAt1x);

    // The floor art must stay reachable: a 400-tall viewport leaves less
    // than 200 of leftover, so a 200px row pins the art at the floor and
    // paints exactly the floor width the old fallback measured.
    await pumpScaled(228, 400, scale: crossingScale);
    expect(
      paintedLines(heroOutcome()),
      1,
      reason:
          'one outcome line at the floor width — the wrap boundary '
          'sits strictly between the two widths',
    );

    // The narrow row itself: 148 wide leaves a 120px row, whose capped
    // art paints 108px of caption — where the outcome wraps.
    final narrowArt = await pumpScaled(
      cappedRow + 28,
      400,
      scale: crossingScale,
    );
    expect(
      narrowArt,
      closeTo(cappedRow * 3 / 2, 0.5),
      reason:
          'the row-width cap pins the art at ${cappedRow * 3 / 2}x — a '
          'correction that raises it to the 200px floor paints wider '
          'than the row',
    );
    expect(
      paintedLines(heroOutcome()),
      2,
      reason:
          'the outcome wraps at the width the capped art paints, so a '
          'caption measured at the floor width misses a line',
    );
    final narrowCard = tester.getRect(find.byKey(heroKey));
    expect(
      narrowCard.width,
      lessThanOrEqualTo(cappedRow + 0.5),
      reason:
          'the card stays inside its row — growing the art past the '
          'row-width cap widens the card past the row',
    );
    _expectCaptionsInsideCards(tester, 'the 120px row at the forced bound');
    expect(
      tester
          .state<FlareViewState>(find.byType(FlareView))
          .lastCaptionReservation,
      greaterThanOrEqualTo(narrowCard.height - narrowArt),
      reason:
          'the reservation the estimate settled on must cover the caption '
          'painted at the narrowest width the cap allows',
    );
  });

  testWidgets('the caption reservation is measured at the width that is '
      'finally painted', (tester) async {
    // The estimate's loop must never settle on a width it has not
    // measured: a reservation taken a hair above the painted width can
    // miss a wrap boundary the painted width crosses, and the card would
    // run one caption line past the estimate — an unintended scroll at a
    // size that fits. This builds that crossing through the text scale
    // (the available knob): the drawn name's one-line painted width is
    // tuned to sit a fraction of a pixel under the caption's full width,
    // and the viewport is walked down to where the art height lands a
    // fraction of a pixel under the row-width cap — there the painted
    // caption width is narrower than the width the loop's first measure
    // used, and the name wraps onto a line that was never reserved.
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.shiori)]),
      viewport: const Size(320, 568),
    );
    expect(
      tester.state<ScrollableState>(_resultScrollable).position.maxScrollExtent,
      lessThan(0.5),
      reason: 'default text fits 320x568 without a scroll',
    );
    _expectCaptionsInsideCards(tester, 'default text 320x568');

    const rowWidth = 320.0 - 28;
    const captionWidth = rowWidth - 12; // _PortraitCard.captionPad.horizontal
    final nameText = Character.shiori.nameWithoutEpithet(_en);
    Finder heroName() => find.descendant(
      of: find.byKey(const ValueKey('flare-hero-shiori')),
      matching: find.byWidgetPredicate(
        (widget) => widget is RichText && widget.text.toPlainText() == nameText,
      ),
    );

    // The name's one-line painted width at 1x and 2x gives an affine
    // width(scale) fit, so the crossing scale is solved from the painted
    // paragraphs without duplicating the caption's text style here.
    Future<double> nameWidth(double scale) async {
      await _pumpFlare(
        tester,
        scrip: 40,
        result: FlareBatch([_newDraw(Character.shiori)]),
        viewport: const Size(320, 1600),
        textScaler: TextScaler.linear(scale),
      );
      return tester.renderObject<RenderParagraph>(heroName()).size.width;
    }

    final atOne = await nameWidth(1.0);
    final atTwo = await nameWidth(2.0);
    expect(atTwo, lessThan(captionWidth));
    // width(scale) is affine in the scale: glyph advances scale with the
    // scaler, letter spacing (if any) stays constant — two painted points
    // pin the line, and a retry re-fits from the new point if the first
    // solve ever misses the window.
    var slope = atTwo - atOne;
    var intercept = atOne - slope;
    const target = captionWidth - 0.2;
    var scale = (target - intercept) / slope;
    var measured = 0.0;
    for (var attempt = 0; attempt < 4; attempt += 1) {
      measured = await nameWidth(scale);
      if (measured > captionWidth - 0.45 && measured < captionWidth - 0.05) {
        break;
      }
      slope = (measured - atOne) / (scale - 1);
      intercept = atOne - slope;
      scale = (target - intercept) / slope;
    }
    expect(
      measured,
      allOf(greaterThan(captionWidth - 0.45), lessThan(captionWidth - 0.05)),
      reason:
          'the name fits the full caption width but wraps a fraction of a '
          'pixel below it — the tuned crossing boundary (scale $scale)',
    );

    // Locate the cap's edge, then sweep its sub-pixel window. Above the
    // edge the art sits on the row-width cap and the painted caption
    // width is the full caption width; just under the edge the art is a
    // fraction of a pixel lower and the painted caption width crosses the
    // tuned boundary — the loop's stop-before-measuring window.
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.shiori)]),
      viewport: const Size(320, 1600),
      textScaler: TextScaler.linear(scale),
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
    // The content's full height, including the region's own 12px bottom
    // pad; the fixed-content cap edge sits where the region shrinks to it.
    final contentHeight = strip.bottom - region.top + 12;
    var height = 1600.0 - (region.height - contentHeight) + 16;

    // Walk down in 2px steps until the estimate uncaps — the art leaves
    // the row-width cap and the card starts re-fitting its height. The
    // step skips over the sub-pixel window; it only locates its lower
    // edge.
    var heroWidth = rowWidth;
    var downSteps = 0;
    while (heroWidth >= rowWidth - 1.5 && downSteps < 60) {
      await _pumpFlare(
        tester,
        scrip: 40,
        result: FlareBatch([_newDraw(Character.shiori)]),
        viewport: Size(320, height),
        textScaler: TextScaler.linear(scale),
      );
      heroWidth = tester
          .getRect(find.byKey(const ValueKey('flare-hero-shiori')))
          .width;
      height -= 2;
      downSteps += 1;
    }
    expect(
      heroWidth,
      lessThan(rowWidth - 1.5),
      reason: 'the walk found the cap edge (from 320x${height + 2})',
    );

    // Sweep back up in quarter-pixel steps across the sub-pixel window
    // under the cap's edge: there the painted caption width crosses the
    // tuned boundary, and the reservation must follow it. This is the
    // adaptive regime — the card re-fits its height — so the only scroll
    // a step can produce is a caption line the estimate never reserved.
    // At every step: no scroll, captions inside their cards.
    var sawCapBound = false;
    for (var step = 0; step < 16; step += 1) {
      height += 0.25;
      await _pumpFlare(
        tester,
        scrip: 40,
        result: FlareBatch([_newDraw(Character.shiori)]),
        viewport: Size(320, height),
        textScaler: TextScaler.linear(scale),
      );
      heroWidth = tester
          .getRect(find.byKey(const ValueKey('flare-hero-shiori')))
          .width;
      if (heroWidth >= rowWidth - 0.5) sawCapBound = true;
      final reason =
          '320x${height.toStringAsFixed(2)} at ${scale}x text '
          '(hero width ${heroWidth.toStringAsFixed(2)})';
      expect(
        tester
            .state<ScrollableState>(_resultScrollable)
            .position
            .maxScrollExtent,
        lessThan(0.5),
        reason:
            'no unintended scroll at $reason — the reservation must '
            'cover the caption at the width that finally paints',
      );
      _expectCaptionsInsideCards(tester, reason);
    }
    expect(sawCapBound, isTrue, reason: 'the sweep crossed the cap window');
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
