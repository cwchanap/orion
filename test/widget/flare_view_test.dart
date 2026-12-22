import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/flare_rules.dart';
import 'package:orion/game/ui/flare_view.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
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

Future<void> _pumpFlare(
  WidgetTester tester, {
  int scrip = 0,
  bool firstTenFlareEligible = false,
  FlareBatch? result,
  bool isSavingProgress = false,
  ValueChanged<int>? onFire,
  VoidCallback? onResultDone,
  VoidCallback? onOpenRoster,
  bool embeddedInMenuShell = false,
  Size viewport = _productViewport,
  TextScaler textScaler = TextScaler.noScaling,
  Locale? locale,
  ThemeData? theme,
}) async {
  await loadRealFonts();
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
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: FlareView(
        scrip: scrip,
        firstTenFlareEligible: firstTenFlareEligible,
        result: result,
        isSavingProgress: isSavingProgress,
        onFire: onFire,
        onResultDone: onResultDone,
        onOpenRoster: onOpenRoster,
        embeddedInMenuShell: embeddedInMenuShell,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _fireButton(int count) => find.byKey(ValueKey('flare-fire-$count'));

void main() {
  testWidgets('fire screen shows the fixed six rank rates, prices and '
      'balance', (tester) async {
    await _pumpFlare(tester, scrip: 1240, onFire: (_) {});

    expect(findOrionTitle('Signal Flare'), findsOneWidget);
    expect(
      find.text(
        'Fire a flare over the snow. Whoever sees it walks in to join the '
        'camp.',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('1,240 Scrip'), findsOneWidget);

    expect(find.text('WHO ANSWERS'), findsOneWidget);
    // The fixed owner table, rarest first: S A B C D E.
    const rates = ['0.1%', '0.5%', '2%', '10%', '20%', '67.4%'];
    var previousLeft = -1.0;
    for (final rate in rates) {
      final rateFinder = find.text(rate);
      expect(rateFinder, findsOneWidget, reason: 'rate $rate');
      final left = tester.getRect(rateFinder).left;
      expect(left, greaterThan(previousLeft), reason: 'rate $rate order');
      previousLeft = left;
    }

    expect(find.text('FIRE FLARE · 100'), findsOneWidget);
    expect(find.text('FIRE 10 · 1,000'), findsOneWidget);
  });

  testWidgets('both fire buttons report their pack size', (tester) async {
    final fired = <int>[];
    await _pumpFlare(tester, scrip: 5000, onFire: fired.add);

    await tester.tap(_fireButton(1));
    await tester.tap(_fireButton(10));
    expect(fired, [1, 10]);
  });

  testWidgets('the first-ten guarantee pill rides Fire 10 without covering '
      'its label or touch target', (tester) async {
    final semantics = tester.ensureSemantics();
    final fired = <int>[];
    try {
      await _pumpFlare(
        tester,
        scrip: 1240,
        onFire: fired.add,
        firstTenFlareEligible: true,
      );

      final badge = find.byKey(const ValueKey('flare-first-ten-badge'));
      expect(badge, findsOneWidget);
      expect(find.text('1 NEW GUARANTEED'), findsOneWidget);
      expect(find.bySemanticsLabel('1 NEW GUARANTEED'), findsOneWidget);

      final badgeRect = tester.getRect(badge);
      final buttonRect = tester.getRect(_fireButton(10));
      final labelRect = tester.getRect(find.text('FIRE 10 · 1,000'));

      // Gold, and hanging over the top-right edge: above the button's top
      // while still crossing it, inset from the right edge.
      final pill = tester.widget<Container>(
        find.descendant(of: badge, matching: find.byType(Container)).first,
      );
      expect(
        (pill.decoration! as BoxDecoration).color,
        OrionUiTheme.of(tester.element(badge)).creditGold,
      );
      expect(badgeRect.top, lessThan(buttonRect.top));
      expect(badgeRect.bottom, greaterThan(buttonRect.top));
      expect(badgeRect.right, lessThanOrEqualTo(buttonRect.right - 16 + 0.5));

      // The overlap never reaches the visible pack label.
      expect(badgeRect.bottom, lessThanOrEqualTo(labelRect.top));

      // The pill is chrome: the button under it still takes the tap.
      await tester.tapAt(Offset(buttonRect.right - 20, buttonRect.top + 2));
      expect(fired, [10]);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('the guarantee pill stays up while unaffordable or saving, '
      'and leaves the gate reasons readable', (tester) async {
    await _pumpFlare(
      tester,
      scrip: 500,
      onFire: (_) {},
      firstTenFlareEligible: true,
    );
    final badge = find.byKey(const ValueKey('flare-first-ten-badge'));
    final gate = find.text('NEEDS 1,000 SCRIP');
    expect(badge, findsOneWidget);
    expect(gate, findsOneWidget);
    // Reserved below the gate reason, never over it.
    expect(
      tester.getRect(badge).top,
      greaterThanOrEqualTo(tester.getRect(gate).bottom),
    );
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
    expect(badge, findsOneWidget);
    expect(find.text('SAVING…'), findsOneWidget);
  });

  testWidgets('the pill hides without eligibility and on the result screen', (
    tester,
  ) async {
    final badge = find.byKey(const ValueKey('flare-first-ten-badge'));

    await _pumpFlare(tester, scrip: 1240, onFire: (_) {});
    expect(badge, findsNothing);

    await _pumpFlare(
      tester,
      scrip: 1240,
      result: _tenDrawBatch(),
      firstTenFlareEligible: true,
    );
    expect(badge, findsNothing);
  });

  testWidgets('compact 320x568 at 3x text keeps the whole guarantee pill on '
      'screen', (tester) async {
    const viewport = Size(320, 568);
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) {},
      firstTenFlareEligible: true,
      viewport: viewport,
      textScaler: const TextScaler.linear(3),
    );

    expect(tester.takeException(), isNull);
    final badgeTextSize = tester.getSize(find.text('1 NEW GUARANTEED'));
    // At 3x the badge must wrap inside the padded 260dp strip instead of
    // scaling its single-line text down: one unwrapped line is 30dp tall.
    expect(badgeTextSize.width, lessThanOrEqualTo(242));
    expect(badgeTextSize.height, greaterThan(30));
    final badgeRect = tester.getRect(
      find.byKey(const ValueKey('flare-first-ten-badge')),
    );
    // The large-text button label already fills the button, so a wrapped
    // badge must reflow fully above it rather than keep the normal overlap.
    expect(badgeRect.left, greaterThanOrEqualTo(0));
    expect(badgeRect.right, lessThanOrEqualTo(viewport.width));
    expect(badgeRect.top, greaterThanOrEqualTo(0));
    expect(
      badgeRect.bottom,
      lessThanOrEqualTo(tester.getRect(find.text('FIRE 10 · 1,000')).top),
    );
    expect(
      tester.getRect(_fireButton(10)).bottom,
      lessThanOrEqualTo(viewport.height),
    );
  });

  testWidgets('compact 320x568 at 2x text keeps the guarantee pill on screen '
      'and clear of the pack label', (tester) async {
    const viewport = Size(320, 568);
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) {},
      firstTenFlareEligible: true,
      viewport: viewport,
      textScaler: const TextScaler.linear(2),
    );

    expect(tester.takeException(), isNull);
    final badgeRect = tester.getRect(
      find.byKey(const ValueKey('flare-first-ten-badge')),
    );
    expect(badgeRect.left, greaterThanOrEqualTo(0));
    expect(badgeRect.right, lessThanOrEqualTo(viewport.width));
    expect(
      badgeRect.bottom,
      lessThanOrEqualTo(tester.getRect(find.text('FIRE 10 · 1,000')).top),
    );
    expect(
      tester.getRect(_fireButton(10)).bottom,
      lessThanOrEqualTo(viewport.height),
    );
  });

  testWidgets('non-wrapping Japanese guarantee pill stays clear of the Fire 10 '
      'label at 3x text', (tester) async {
    await tester.runAsync(loadCjkMetricsFont);
    const locale = Locale('ja');
    final l10n = lookupAppLocalizations(locale);
    final cjkTheme = orionThemeData.copyWith(
      textTheme: orionThemeData.textTheme.apply(
        fontFamilyFallback: const [cjkMetricsFamily],
      ),
    );
    final buttonLabel = l10n.flareFirePack(10, grouped(1000));

    for (final viewport in const [Size(320, 568), _productViewport]) {
      await _pumpFlare(
        tester,
        scrip: 1240,
        onFire: (_) {},
        firstTenFlareEligible: true,
        viewport: viewport,
        textScaler: const TextScaler.linear(3),
        locale: locale,
        theme: cjkTheme,
      );

      expect(tester.takeException(), isNull, reason: '$viewport');
      final badgeRect = tester.getRect(
        find.byKey(const ValueKey('flare-first-ten-badge')),
      );
      final labelRect = tester.getRect(find.text(buttonLabel));
      expect(badgeRect.left, greaterThanOrEqualTo(0), reason: '$viewport');
      expect(
        badgeRect.right,
        lessThanOrEqualTo(viewport.width),
        reason: '$viewport',
      );
      expect(badgeRect.top, greaterThanOrEqualTo(0), reason: '$viewport');
      expect(
        badgeRect.bottom,
        lessThanOrEqualTo(labelRect.top),
        reason:
            'single-line Japanese pill must not overlap the scaled Fire 10 '
            'label on $viewport',
      );
      expect(
        tester.getRect(_fireButton(10)).bottom,
        lessThanOrEqualTo(viewport.height),
        reason: '$viewport',
      );
    }
  });

  testWidgets('English guarantee pill stays clear of the Fire 10 label at '
      '2.5x text on 390x844', (tester) async {
    await _pumpFlare(
      tester,
      scrip: 1240,
      onFire: (_) {},
      firstTenFlareEligible: true,
      viewport: _productViewport,
      textScaler: const TextScaler.linear(2.5),
    );

    expect(tester.takeException(), isNull);
    final badgeRect = tester.getRect(
      find.byKey(const ValueKey('flare-first-ten-badge')),
    );
    final labelRect = tester.getRect(find.text('FIRE 10 · 1,000'));
    expect(badgeRect.bottom, lessThanOrEqualTo(labelRect.top));
  });

  testWidgets('insufficient funds disable the matching pack with a readable '
      'reason', (tester) async {
    await _pumpFlare(tester, scrip: 500, onFire: (_) {});

    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed,
      isNotNull,
    );
    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
      isNull,
    );
    expect(find.text('NEEDS 1,000 SCRIP'), findsOneWidget);
    expect(find.text('NEEDS 100 SCRIP'), findsNothing);

    // Below even a single flare: both packs stay off with their reasons.
    await _pumpFlare(tester, scrip: 30, onFire: (_) {});
    expect(tester.widget<OrionPrimaryButton>(_fireButton(1)).onPressed, isNull);
    expect(
      tester.widget<OrionPrimaryButton>(_fireButton(10)).onPressed,
      isNull,
    );
    expect(find.text('NEEDS 100 SCRIP'), findsOneWidget);
    expect(find.text('NEEDS 1,000 SCRIP'), findsOneWidget);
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
    expect(find.text('SAVING…'), findsOneWidget);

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
    expect(find.text('WHO ANSWERS'), findsOneWidget);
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

  testWidgets('drop-rate panel exposes a single summary semantics node without '
      'duplicating rows', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pumpFlare(tester, scrip: 1240, onFire: (_) {});

      expect(
        find.bySemanticsLabel(RegExp(r'^Drop rates: S 0\.1%')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('WHO ANSWERS'), findsNothing);
      expect(find.bySemanticsLabel('0.1%'), findsNothing);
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
