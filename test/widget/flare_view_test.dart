import 'dart:math' as math;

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
import 'package:orion/game/ui/orion_scroll_view.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/game/util/format.dart';
import 'package:orion/l10n/app_localizations.dart';
import 'package:orion/l10n/app_localizations_delegates.dart';

import '../support/orion_finders.dart';
import '../support/backdrop_cover_probe.dart';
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
/// eight refunded duplicates interleaved in pull order.
FlareBatch _tenDrawBatch() => FlareBatch([
  _duplicateDraw(Character.haruto),
  _newDraw(Character.kaito),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _newDraw(Character.tetsuo),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
  _duplicateDraw(Character.haruto),
  _duplicateDraw(Character.mio),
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

AppLocalizations get _en => lookupAppLocalizations(const Locale('en'));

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

Future<void> _pumpFlare(
  WidgetTester tester, {
  int scrip = 0,
  bool firstTenFlareEligible = false,
  FlareBatch? result,
  bool isSavingProgress = false,
  ValueChanged<int>? onFire,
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

void main() {
  testWidgets('fire screen shows the six GameBalance rank rates, the refund '
      'range and the priced packs', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) {});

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

    // Pack names above their visible Scrip price lines.
    expect(find.text(_en.flareFireOneName), findsOneWidget);
    expect(
      find.text(_en.commonScripSemantics(grouped(GameBalance.flareCost))),
      findsOneWidget,
    );
    expect(find.text(_en.flareFirePackName), findsOneWidget);
    expect(
      find.text(
        _en.commonScripSemantics(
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
    await _pumpFlare(tester, scrip: 5000, onFire: fired.add);

    await tester.tap(_fireButton(1));
    await tester.tap(_fireButton(10));
    expect(fired, [1, 10]);
  });

  testWidgets('the guarantee line shows only while eligible, even when '
      'Fire 10 is unaffordable or a save is in flight', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) {});
    expect(_guaranteeLine, findsNothing);

    // Profile state, not an enabled action: visible with no pack affordable.
    await _pumpFlare(
      tester,
      scrip: 30,
      onFire: (_) {},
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
      onFire: (_) {},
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
      final akaneName = Character.akane.nameWithoutEpithet(l10n);
      for (final (viewport, shellHeight) in shells) {
        await _pumpFlare(
          tester,
          scrip: 1240,
          onFire: (_) {},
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
        onFire: (_) {},
        viewport: const Size(600, 800),
        locale: locale,
        theme: theme,
      );
      final widest = [
        paintedLineWidth(find.text(l10n.flareFireOneName)),
        paintedLineWidth(find.text(l10n.flareFirePackName)),
        paintedLineWidth(
              find.text(
                l10n.commonScripSemantics(grouped(GameBalance.flareCost)),
              ),
            ) +
            20,
        paintedLineWidth(
              find.text(
                l10n.commonScripSemantics(
                  grouped(
                    FlareRules.guaranteedPackCount * GameBalance.flareCost,
                  ),
                ),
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
        onFire: (_) {},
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
    await _pumpFlare(tester, scrip: 1240, onFire: (_) {});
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
      await _pumpFlare(tester, scrip: 1240, onFire: (_) {}, viewport: viewport);
      checkSlots(tester.getRect(_fan).size, 1, '$viewport at dpr 1');
    }
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) {},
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
        onFire: (_) {},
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
          onFire: (_) {},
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
      onFire: (_) {},
      firstTenFlareEligible: true,
      viewport: const Size(320, 568),
      shellViewportHeight: 429,
    );
    // Reconciled with the spec, which derives "about 235" (§5): every
    // stated section size holds — the compact refund line paints one line
    // at 10px, the compact packs paint exactly 65, the guarantee row 16 —
    // but the real shell leaves less than the derivation assumed for the
    // odds panel (89 painted), so the fan lands at 208. Pinned beside the
    // >=180 and no-scroll assertions above so a measurement that over- or
    // under-counts a line moves the fan and is caught here.
    expect(tester.getRect(_fan).height, closeTo(208, .5));
  });

  testWidgets('at 1.5x, 2x and 3x text, and with a shell message showing, '
      'nothing overflows and both packs scroll into view, in every language', (
    tester,
  ) async {
    await tester.runAsync(loadCjkMetricsFont);
    const viewport = Size(320, 568);
    const shellMessage = 'CAMPAIGN PROGRESS UNAVAILABLE';
    for (final locale in const [Locale('en'), Locale('ja'), Locale('zh')]) {
      final theme = locale == const Locale('en') ? null : _cjkTheme();
      for (final scale in const [1.5, 2.0, 3.0]) {
        await _pumpFlare(
          tester,
          scrip: 30,
          onFire: (_) {},
          firstTenFlareEligible: true,
          viewport: viewport,
          textScaler: TextScaler.linear(scale),
          locale: locale,
          theme: theme,
        );
        expect(tester.takeException(), isNull, reason: '$locale ${scale}x');
        for (final count in [1, 10]) {
          await tester.scrollUntilVisible(
            _fireButton(count),
            120,
            scrollable: _fireScrollable,
          );
          expect(
            tester.getRect(_fireButton(count)).top,
            lessThan(viewport.height),
            reason: '$locale ${scale}x pack $count reachable',
          );
        }

        // A real shell message strip eats into the slot the page gives the
        // screen; the screen scrolls instead of overflowing.
        await _pumpFlare(
          tester,
          scrip: 30,
          onFire: (_) {},
          firstTenFlareEligible: true,
          viewport: viewport,
          textScaler: TextScaler.linear(scale),
          locale: locale,
          theme: theme,
          shellFeedback: shellMessage,
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '$locale ${scale}x message',
        );
        for (final count in [1, 10]) {
          await tester.scrollUntilVisible(
            _fireButton(count),
            120,
            scrollable: _fireScrollable,
          );
          expect(
            tester.getRect(_fireButton(count)).top,
            lessThan(viewport.height),
            reason: '$locale ${scale}x pack $count reachable with the message',
          );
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
        await _pumpFlare(tester, scrip: scrip, onFire: (_) {});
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
      await _pumpFlare(tester, scrip: 500, onFire: (_) {});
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
      onFire: fired.add,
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
              onFire: (_) {},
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

  testWidgets('the result screen lists every draw in order with its '
      'outcome', (tester) async {
    await _pumpFlare(tester, scrip: 335, result: _tenDrawBatch());

    expect(find.text('10 FLARES FIRED'), findsOneWidget);
    expect(findOrionTitle('2 new recruits'), findsOneWidget);

    // Hero cards highlight the two new recruits ahead of the draw grid.
    expect(find.byKey(const ValueKey('flare-hero-kaito')), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-tetsuo')), findsOneWidget);
    expect(find.text('NEW RECRUIT'), findsNWidgets(2));

    // The cards keep the plan's 150px width cap and share one row — they
    // must not expand to the whole Wrap width, and the decode slot (the
    // card's slotWidth/slotHeight) must be the box actually painted.
    final heroRects = [
      tester.getRect(find.byKey(const ValueKey('flare-hero-kaito'))),
      tester.getRect(find.byKey(const ValueKey('flare-hero-tetsuo'))),
    ];
    expect(heroRects[0].width, closeTo(150, 1), reason: 'hero width cap');
    expect(heroRects[1].width, closeTo(heroRects[0].width, .1));
    expect(heroRects[1].top, heroRects[0].top, reason: 'heroes share a row');

    // All ten tiles exist; duplicates quote their rank refund.
    for (var index = 0; index < 10; index += 1) {
      expect(
        find.byKey(ValueKey('flare-draw-$index')),
        findsOneWidget,
        reason: 'draw $index',
      );
    }
    expect(find.text('+10 SCRIP'), findsNWidgets(8));
    // The two new tiles carry NEW marks inside the grid as well as heroes.
    expect(find.text('NEW'), findsNWidgets(2));

    // Draw-order check: tile 0 is haruto's duplicate, tile 1 the kaito
    // recruit, tile 4 the tetsuo recruit. Haruto's four duplicate tiles
    // share one semantics label — the keys above pin their positions.
    expect(
      find.bySemanticsLabel('Haruto, rank E, duplicate, +10 Scrip refund'),
      findsNWidgets(4),
    );
    expect(find.bySemanticsLabel('Kaito, rank C, new recruit'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Tetsuo, rank D, new recruit'),
      findsOneWidget,
    );

    expect(find.text('8 SPARE DOG TAGS TRADED'), findsOneWidget);
    expect(find.text('+${grouped(80)} Scrip'), findsOneWidget);
    expect(find.text('335'), findsOneWidget);
    expect(find.text('BALANCE'), findsOneWidget);
    // At normal width the strip stays side-by-side: the balance column
    // sits beside the caption, not stacked beneath the refund row.
    expect(
      tester.getRect(find.text('BALANCE')).top,
      lessThan(tester.getRect(find.text('+${grouped(80)} Scrip')).top),
      reason: 'the broad layout keeps the balance beside the details',
    );
  });

  testWidgets('new and duplicate draw tiles keep their portrait art in '
      'full color', (tester) async {
    await _pumpFlare(tester, scrip: 335, result: _tenDrawBatch());

    // Tile 0 is Haruto's duplicate: the full-color portrait of the member
    // the player owns, never a dark silhouette that reads as a failed
    // pull. Tile 1 is Kaito's new recruit: the same portrait descriptor.
    // Both keep the 0.64-aspect tile and cacheWidth — square faces would
    // letterbox these portrait tiles.
    OrionAtlasSprite tileSprite(int index) => tester.widget<OrionAtlasSprite>(
      find
          .descendant(
            of: find.byKey(ValueKey('flare-draw-$index')),
            matching: find.byType(OrionAtlasSprite),
          )
          .first,
    );

    final duplicate = tileSprite(0);
    expect(
      identical(duplicate.art, OrionArt.characterPortrait(Character.haruto)),
      isTrue,
      reason: 'duplicate tiles must keep the full portrait descriptor',
    );
    expect(duplicate.cacheWidth, 140);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-draw-0')),
        matching: find.byType(ColorFiltered),
      ),
      findsNothing,
      reason:
          'duplicates show the owned member in full color, not a silhouette',
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-draw-0')),
        matching: find.text('+10 SCRIP'),
      ),
      findsOneWidget,
      reason: 'the Scrip tag is what marks a duplicate',
    );

    final recruit = tileSprite(1);
    expect(
      identical(recruit.art, OrionArt.characterPortrait(Character.kaito)),
      isTrue,
      reason: 'new-recruit tiles must keep the full portrait descriptor',
    );
    expect(recruit.cacheWidth, 140);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-draw-1')),
        matching: find.byType(ColorFiltered),
      ),
      findsNothing,
      reason: 'new recruits must not be tinted either',
    );

    // Geometry and fit: the result tile keeps its 0.64 portrait aspect and
    // the portrait decodes contain — a square face, a cover crop or a
    // stretch fit would distort or letterbox these portrait tiles.
    double tileAspect(int index) {
      final tileRect = tester.getRect(
        find.byKey(ValueKey('flare-draw-$index')),
      );
      return tileRect.width / tileRect.height;
    }

    BoxFit? tileFit(int index) => tester
        .widget<Image>(
          find
              .descendant(
                of: find.byKey(ValueKey('flare-draw-$index')),
                matching: find.byType(Image),
              )
              .first,
        )
        .fit;

    expect(
      tileAspect(0),
      closeTo(0.64, 0.01),
      reason: 'the duplicate tile keeps the 0.64 portrait aspect',
    );
    expect(
      tileAspect(1),
      closeTo(0.64, 0.01),
      reason: 'the new-recruit tile keeps the 0.64 portrait aspect',
    );
    expect(
      tileFit(0),
      BoxFit.contain,
      reason: 'the duplicate portrait must letterbox, never crop or stretch',
    );
    expect(
      tileFit(1),
      BoxFit.contain,
      reason: 'the recruit portrait must letterbox, never crop or stretch',
    );
  });

  testWidgets('a single-pull duplicate fits the same result layout', (
    tester,
  ) async {
    await _pumpFlare(
      tester,
      scrip: 10,
      result: FlareBatch([_duplicateDraw(Character.haruto)]),
    );

    expect(find.text('1 FLARE FIRED'), findsOneWidget);
    expect(findOrionTitle('No new recruits'), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-draw-0')), findsOneWidget);
    expect(find.text('+10 SCRIP'), findsOneWidget);
    expect(find.text('1 SPARE DOG TAG TRADED'), findsOneWidget);
    expect(find.text('+10 Scrip'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
  });

  testWidgets('a single-pull recruit reads singular', (tester) async {
    await _pumpFlare(
      tester,
      scrip: 40,
      result: FlareBatch([_newDraw(Character.sayo)]),
    );

    expect(find.text('1 FLARE FIRED'), findsOneWidget);
    expect(findOrionTitle('New recruit'), findsOneWidget);
    expect(find.byKey(const ValueKey('flare-hero-sayo')), findsOneWidget);
    expect(find.text('0 SPARE DOG TAGS TRADED'), findsOneWidget);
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

  testWidgets('compact 320x568 at 2x text keeps rates, packs and results '
      'reachable', (tester) async {
    const viewport = Size(320, 568);
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) {},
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

    // The result state at the same compact settings keeps the summary and
    // both actions on screen.
    await _pumpFlare(
      tester,
      scrip: 335,
      result: _tenDrawBatch(),
      onResultDone: () {},
      onOpenRoster: () {},
      viewport: viewport,
      textScaler: const TextScaler.linear(2),
    );
    expect(tester.takeException(), isNull);
    for (final key in ['flare-again', 'flare-to-roster']) {
      final rect = tester.getRect(find.byKey(ValueKey(key)));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.bottom, lessThanOrEqualTo(568));
    }
    await tester.scrollUntilVisible(find.text('8 SPARE DOG TAGS TRADED'), 200);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact result summary shows the complete refund and '
      'balance', (tester) async {
    const viewport = Size(320, 568);
    await _pumpFlare(
      tester,
      scrip: 335,
      result: _tenDrawBatch(),
      viewport: viewport,
      textScaler: const TextScaler.linear(2),
    );
    await tester.scrollUntilVisible(find.text('BALANCE'), 120);

    // Every summary string must paint its full content inside the width it
    // was given — replaying the widget's own style at its measured width
    // flags any line that ellipsis-truncated (didExceedMaxLines).
    for (final label in [
      '8 SPARE DOG TAGS TRADED',
      '+${grouped(80)} Scrip',
      'BALANCE',
      '335',
    ]) {
      final finder = find.text(label);
      final widget = tester.widget<Text>(finder);
      final width = tester.getSize(finder).width;
      final painter = TextPainter(
        text: TextSpan(text: widget.data, style: widget.style),
        maxLines: widget.maxLines,
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(2),
      )..layout(maxWidth: width);
      expect(
        painter.didExceedMaxLines,
        isFalse,
        reason:
            '"$label" must render completely inside its ${width}px slot, '
            'not ellipsize',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact results reflow into readable tiles and hero cards', (
    tester,
  ) async {
    const viewport = Size(320, 568);

    // At 1x the fixed five-across grid would squeeze tiles to ~52px; the
    // result must reflow so captions stay readable.
    await _pumpFlare(
      tester,
      scrip: 335,
      result: _tenDrawBatch(),
      viewport: viewport,
    );
    final tile0 = tester.getRect(find.byKey(const ValueKey('flare-draw-0')));
    expect(
      tile0.width,
      greaterThan(64),
      reason: 'result tiles must not squeeze below a readable width',
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('flare-draw-4'))).top,
      greaterThan(tile0.top),
      reason: 'the grid must wrap to extra rows instead of forcing five across',
    );
    // Outcome captions must render at full scale inside their tile — a
    // FittedBox shrink would paint only ~9px of the ~15px line.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('flare-draw-0')),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
      reason: 'outcome captions must wrap, not shrink to fit',
    );
    expect(
      tester.getRect(find.text('+10 SCRIP').first).height,
      greaterThanOrEqualTo(13),
      reason: 'the refund caption must paint at full microLabel size',
    );

    // At 2x text the grid collapses toward a single column and hero cards
    // stack, keeping every caption at full scale.
    await _pumpFlare(
      tester,
      scrip: 335,
      result: _tenDrawBatch(),
      viewport: viewport,
      textScaler: const TextScaler.linear(2),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('flare-draw-1'))).top,
      greaterThan(
        tester.getRect(find.byKey(const ValueKey('flare-draw-0'))).top,
      ),
      reason: '2x text must reflow the grid instead of five-across',
    );
    expect(
      tester.getRect(find.text('+10 SCRIP').first).height,
      greaterThanOrEqualTo(24),
      reason: 'the refund caption must paint at the doubled scale',
    );
    final heroKaito = tester.getRect(
      find.byKey(const ValueKey('flare-hero-kaito')),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('flare-hero-tetsuo'))).top,
      greaterThan(heroKaito.top),
      reason: 'hero cards must stack at 2x text instead of squeezing',
    );
    expect(
      tester.getRect(find.text('NEW RECRUIT').first).width,
      lessThanOrEqualTo(heroKaito.width - 16),
      reason: 'NEW RECRUIT must fit inside its hero card, not clip',
    );
  });

  testWidgets('the odds keep one semantics node over the six columns only; '
      'the refund and guarantee lines read as plain text', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pumpFlare(
        tester,
        scrip: 1240,
        onFire: (_) {},
        firstTenFlareEligible: true,
      );

      expect(
        find.bySemanticsLabel(RegExp(r'^Drop rates: S 0\.1%')),
        findsOneWidget,
      );
      // The old heading no longer exists anywhere in the tree.
      expect(find.bySemanticsLabel('WHO ANSWERS'), findsNothing);
      expect(find.bySemanticsLabel('0.1%'), findsNothing);

      // Below the odds node, the refund and guarantee lines are plain
      // text — reachable, not swallowed by the odds' exclusion.
      final refunds = GameBalance.flareDuplicateScripRefund.values;
      expect(
        find.bySemanticsLabel(
          _en.flareRefundRange(
            grouped(refunds.reduce(math.min)),
            grouped(refunds.reduce(math.max)),
          ),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(_en.flareGuaranteeLine), findsOneWidget);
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
