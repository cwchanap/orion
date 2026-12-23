import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/character_detail_parts.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/game/ui/tower_stat_scale.dart';
import 'package:orion/game/util/format.dart';
import 'package:orion/l10n/app_localizations.dart';

import '../support/orion_finders.dart';
import '../support/real_fonts.dart';

const _productViewport = Size(390, 844);
final _gold = OrionUiTheme.dark.creditGold;
const _compactViewport = Size(320, 568);

/// One member per combat style, so every style's strip and primary channel
/// are exercised without duplicating a style.
const _representatives = <TowerType, Character>{
  TowerType.laser: Character.hikari,
  TowerType.rocket: Character.mio,
  TowerType.cryo: Character.jin,
  TowerType.railgun: Character.elena,
  TowerType.ionChain: Character.kaito,
  TowerType.nanite: Character.shiori,
  TowerType.gravityWell: Character.ren,
  TowerType.droneBay: Character.tetsuo,
};

TowerStats _scaledStats(Character character, int level) =>
    GameBalance.towerStats(character.style, level: 1).scaleDamageChannels(
      GameBalance.characterScalingFactor(character.rank, level),
    );

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size viewport = _productViewport,
  TextScaler textScaler = TextScaler.noScaling,
  Locale? locale,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      theme: orionThemeData,
      builder: (context, content) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: content!,
      ),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  );
  await tester.pump();
}

String _secondaryLabel(AppLocalizations l10n, TowerSecondaryMetric metric) =>
    switch (metric) {
      TowerSecondaryMetric.chainCount => l10n.inspectorStatChain,
      TowerSecondaryMetric.pierceCount => l10n.inspectorStatPierce,
      TowerSecondaryMetric.slowDuration => l10n.inspectorStatSlow,
      TowerSecondaryMetric.splashRadius => l10n.inspectorStatSplash,
      TowerSecondaryMetric.corrosionDamagePerSecond =>
        l10n.inspectorStatCorrosion,
      TowerSecondaryMetric.droneDamage => l10n.inspectorStatDroneDamage,
    };

String _secondaryValue(
  AppLocalizations l10n,
  TowerSecondaryMetric metric,
  TowerStats stats,
) {
  final value = number(metric.valueOf(stats));
  return switch (metric) {
    TowerSecondaryMetric.slowDuration => l10n.inspectorValueSeconds(value),
    TowerSecondaryMetric.chainCount ||
    TowerSecondaryMetric.pierceCount ||
    TowerSecondaryMetric.splashRadius => value,
    TowerSecondaryMetric.corrosionDamagePerSecond =>
      l10n.inspectorValuePerSecond(value),
    TowerSecondaryMetric.droneDamage => value,
  };
}

IconData _secondaryIcon(TowerSecondaryMetric metric) => switch (metric) {
  TowerSecondaryMetric.slowDuration => Icons.ac_unit_rounded,
  TowerSecondaryMetric.splashRadius => Icons.flare_rounded,
  TowerSecondaryMetric.pierceCount => Icons.north_east_rounded,
  TowerSecondaryMetric.corrosionDamagePerSecond => Icons.science_outlined,
  TowerSecondaryMetric.chainCount => Icons.bolt_rounded,
  TowerSecondaryMetric.droneDamage => Icons.rss_feed_rounded,
};

/// Every paragraph under [within] is drawn in full: no line cap is hit, no
/// word is split over two lines, and nothing runs past the screen edge.
void _expectWholeText(WidgetTester tester, Finder within) {
  final screen = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final paragraphs = tester.renderObjectList<RenderParagraph>(
    find.descendant(of: within, matching: find.byType(RichText)),
  );
  expect(paragraphs, isNotEmpty);
  for (final paragraph in paragraphs) {
    final text = paragraph.text.toPlainText();
    expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    for (final word in RegExp(r'\S+').allMatches(text)) {
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          )
          .map((box) => box.top.round())
          .toSet();
      expect(lines, hasLength(1), reason: '"${word[0]}" in "$text" breaks');
    }
    final rect = MatrixUtils.transformRect(
      paragraph.getTransformTo(null),
      Offset.zero & paragraph.size,
    );
    expect(rect.left, greaterThanOrEqualTo(-.01), reason: text);
    expect(rect.right, lessThanOrEqualTo(screen + .01), reason: text);
  }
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
  test('representative table covers every combat style', () {
    expect(_representatives.keys.toSet(), TowerType.values.toSet());
  });

  group('characterPrimaryStat', () {
    test('names direct damage when the style deals any', () {
      for (final MapEntry(key: style, value: character)
          in _representatives.entries) {
        if (style == TowerType.droneBay) continue;
        final stats = _scaledStats(character, 8);
        final (metric, value) = characterPrimaryStat(stats);
        expect(stats.damage, greaterThan(0), reason: character.name);
        expect(metric, isNull, reason: character.name);
        expect(value, stats.damage, reason: character.name);
      }
    });

    test('names the drone-damage metric for Tetsuo', () {
      final stats = _scaledStats(Character.tetsuo, 8);
      expect(Character.tetsuo.style, TowerType.droneBay);
      expect(stats.damage, 0);
      expect(stats.droneDamage, greaterThan(0));
      final (metric, value) = characterPrimaryStat(stats);
      expect(metric, TowerSecondaryMetric.droneDamage);
      expect(value, stats.droneDamage);
    });
  });

  group('characterFaceFocusX', () {
    test('holds the mockup focus values in Character.values order', () {
      const expected = [
        0.69,
        0.48,
        0.40,
        0.49,
        0.57,
        0.78,
        0.80,
        0.49,
        0.78,
        0.61,
        0.50,
        0.43,
      ];
      expect(Character.values, hasLength(expected.length));
      for (final (index, character) in Character.values.indexed) {
        expect(
          characterFaceFocusX(character),
          closeTo(expected[index], 1e-9),
          reason: character.name,
        );
      }
      expect(characterFaceFocusX(Character.hikari), 0.69);
      expect(characterFaceFocusX(Character.mio), 0.43);
    });
  });

  group('CharacterIdentityHeader', () {
    testWidgets('paints the rank letter in rank colour on a bevel', (
      tester,
    ) async {
      const character = Character.hikari;
      await _pump(tester, const CharacterIdentityHeader(character: character));
      final theme = OrionUiTheme.dark;
      final rankColor = character.rank.orionColor(theme);
      final badge = find.byKey(const ValueKey('character-rank-badge'));
      expect(badge, findsOneWidget);
      final container = tester.widget<Container>(badge);
      final decoration = container.decoration! as ShapeDecoration;
      expect(decoration.shape, isA<BeveledRectangleBorder>());
      final shape = decoration.shape as BeveledRectangleBorder;
      expect(shape.side.color, rankColor.withValues(alpha: .7));
      final letter = tester.widget<Text>(
        find.descendant(of: badge, matching: find.byType(Text)),
      );
      expect(letter.data, character.rank.label);
      expect(letter.style!.color, rankColor);

      expect(findOrionTitle(character.fullName(englishL10n)), findsOneWidget);
      final role = tester.widget<Text>(find.text(character.role(englishL10n)));
      expect(role.style!.color, theme.systemCyan);
    });

    testWidgets('badge grows to hold the rank glyph at 3x text', (
      tester,
    ) async {
      await _pump(
        tester,
        const CharacterIdentityHeader(character: Character.mio),
        textScaler: const TextScaler.linear(3),
      );
      final badge = find.byKey(const ValueKey('character-rank-badge'));
      final glyph = tester.getSize(
        find.descendant(of: badge, matching: find.byType(Text)),
      );
      expect(tester.getSize(badge).height, greaterThanOrEqualTo(glyph.height));
      expect(glyph.height, greaterThan(51));
    });

    testWidgets('badge is 53x51 normally and 44x43 when compact', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      Future<void> pumpAt(Size viewport) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            theme: orionThemeData,
            home: const Scaffold(
              body: CharacterIdentityHeader(character: Character.mio),
            ),
          ),
        );
        await tester.pump();
      }

      final badge = find.byKey(const ValueKey('character-rank-badge'));
      await pumpAt(const Size(390, 844));
      expect(tester.getSize(badge), const Size(53, 51));
      await pumpAt(const Size(390, 740));
      expect(
        tester.getSize(badge),
        const Size(53, 51),
        reason: '740 is not below the compact breakpoint',
      );
      await pumpAt(const Size(390, 739));
      expect(
        tester.getSize(badge),
        const Size(44, 43),
        reason: 'below 740 is compact',
      );
    });

    testWidgets('an unspaced Chinese name wraps instead of shrinking', (
      tester,
    ) async {
      await loadRealFonts();
      const character = Character.elena;
      final locale = AppLanguage.zhHant.locale;
      final name = character.fullName(lookupAppLocalizations(locale));
      await _pump(
        tester,
        const CharacterIdentityHeader(character: character),
        viewport: _compactViewport,
        textScaler: const TextScaler.linear(3),
        locale: locale,
      );

      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(name), matching: find.byType(RichText)),
      );
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: name.length),
          )
          .map((box) => box.top.round())
          .toSet();
      expect(lines.length, greaterThan(1));
      expect(
        find.ancestor(of: find.text(name), matching: find.byType(FittedBox)),
        findsNothing,
      );
    });
  });

  group('CharacterStatStrip', () {
    testWidgets('cells, icons, labels and values follow the spec table', (
      tester,
    ) async {
      const level = 8;
      const threeCellStyles = {
        TowerType.laser,
        TowerType.gravityWell,
        TowerType.droneBay,
      };
      final l10n = englishL10n;
      final valueColor = OrionUiTheme.dark.textPrimary;

      for (final MapEntry(key: style, value: character)
          in _representatives.entries) {
        final stats = _scaledStats(character, level);
        final (primaryMetric, primaryValue) = characterPrimaryStat(stats);
        final expected =
            <({String key, String label, IconData icon, String value})>[
              if (primaryMetric == null)
                (
                  key: 'damage',
                  label: l10n.inspectorStatDamage.toUpperCase(),
                  icon: Icons.whatshot_rounded,
                  value: number(primaryValue),
                )
              else
                (
                  key: primaryMetric.name,
                  label: _secondaryLabel(l10n, primaryMetric).toUpperCase(),
                  icon: _secondaryIcon(primaryMetric),
                  value: _secondaryValue(l10n, primaryMetric, stats),
                ),
              (
                key: 'interval',
                label: l10n.characterStatInterval.toUpperCase(),
                icon: Icons.timer_outlined,
                value: l10n.inspectorValueSeconds(cadence(stats.fireInterval)),
              ),
              (
                key: 'range',
                label: l10n.inspectorStatRange.toUpperCase(),
                icon: Icons.gps_fixed_rounded,
                value: number(stats.range),
              ),
              if (primaryMetric == null)
                if (TowerStatScale.forType(style).secondaryMetric
                    case final metric?)
                  (
                    key: metric.name,
                    label: _secondaryLabel(l10n, metric).toUpperCase(),
                    icon: _secondaryIcon(metric),
                    value: _secondaryValue(l10n, metric, stats),
                  ),
            ];
        expect(
          expected.length,
          threeCellStyles.contains(style) ? 3 : 4,
          reason: '${style.name} cell count',
        );

        await _pump(
          tester,
          CharacterStatStrip(
            character: character,
            stats: stats,
            accent: OrionUiTheme.dark.creditGold,
          ),
        );
        expect(
          find.byKey(const ValueKey('character-stat-strip')),
          findsOneWidget,
          reason: character.name,
        );

        final valueTexts = tester
            .widgetList<Text>(find.byType(Text))
            .where(
              (text) =>
                  text.key is ValueKey<String> &&
                  (text.key! as ValueKey<String>).value.startsWith(
                    'character-stat-',
                  ),
            )
            .toList();
        expect(
          valueTexts,
          hasLength(expected.length),
          reason: '${character.name} rendered cell count',
        );

        for (final cell in expected) {
          expect(
            find.text(cell.label),
            findsOneWidget,
            reason: '${character.name} ${cell.key} label',
          );
          final iconFinder = find.byIcon(cell.icon);
          expect(
            iconFinder,
            findsOneWidget,
            reason: '${character.name} ${cell.key} icon',
          );
          final icon = tester.widget<Icon>(iconFinder);
          expect(
            icon.color,
            OrionUiTheme.dark.creditGold,
            reason: '${character.name} ${cell.key} gold icon',
          );
          expect(icon.size, 24, reason: '${character.name} ${cell.key} size');
          final value = tester.widget<Text>(
            find.byKey(ValueKey('character-stat-${cell.key}')),
          );
          expect(
            value.data,
            cell.value,
            reason: '${character.name} ${cell.key} value',
          );
          expect(
            value.style!.color,
            valueColor,
            reason: '${character.name} ${cell.key} colour',
          );
        }

        if (character == Character.mio) {
          expect(
            tester
                .widget<Text>(
                  find.byKey(const ValueKey('character-stat-damage')),
                )
                .data,
            '35.1',
          );
          expect(
            tester
                .widget<Text>(
                  find.byKey(const ValueKey('character-stat-interval')),
                )
                .data,
            '1.15s',
          );
          expect(
            tester
                .widget<Text>(
                  find.byKey(const ValueKey('character-stat-range')),
                )
                .data,
            '165',
          );
          expect(
            tester
                .widget<Text>(
                  find.byKey(const ValueKey('character-stat-splashRadius')),
                )
                .data,
            '58',
          );
        }
      }
    });

    testWidgets('icons take the accent and values stay primary', (
      tester,
    ) async {
      const character = Character.mio;
      final stats = _scaledStats(character, 8);
      for (final accent in [
        OrionUiTheme.dark.systemCyan,
        OrionUiTheme.dark.creditGold,
      ]) {
        await _pump(
          tester,
          CharacterStatStrip(
            character: character,
            stats: stats,
            accent: accent,
          ),
        );
        final strip = find.byKey(const ValueKey('character-stat-strip'));
        for (final icon in tester.widgetList<Icon>(
          find.descendant(of: strip, matching: find.byType(Icon)),
        )) {
          expect(icon.color, accent);
        }
        final value = tester.widget<Text>(
          find.byKey(const ValueKey('character-stat-damage')),
        );
        expect(value.style!.color, OrionUiTheme.dark.textPrimary);
      }
    });

    testWidgets('uses gold icons and larger readouts, compact and normal', (
      tester,
    ) async {
      const character = Character.mio;
      final stats = _scaledStats(character, 8);
      for (final (viewport, iconSize, valueSize) in const [
        (_productViewport, 24.0, 20.0),
        (_compactViewport, 19.0, 17.0),
      ]) {
        await _pump(
          tester,
          CharacterStatStrip(
            character: character,
            stats: stats,
            accent: OrionUiTheme.dark.creditGold,
          ),
          viewport: viewport,
        );
        final icon = tester.widget<Icon>(find.byIcon(Icons.whatshot_rounded));
        expect(icon.color, OrionUiTheme.dark.creditGold, reason: '$viewport');
        expect(icon.size, iconSize, reason: '$viewport');
        final value = tester.widget<Text>(
          find.byKey(const ValueKey('character-stat-damage')),
        );
        expect(value.style!.fontSize, valueSize, reason: '$viewport');
      }
    });

    testWidgets('each stat cell announces its label and value together in '
        'reading order', (tester) async {
      const character = Character.mio;
      final stats = _scaledStats(character, 8);
      const keys = ['damage', 'interval', 'range', 'splashRadius'];
      for (final locale in const [
        Locale('en'),
        Locale('ja'),
        Locale('zh', 'Hant'),
      ]) {
        final l10n = lookupAppLocalizations(locale);
        final interval = l10n.inspectorValueSeconds(
          cadence(stats.fireInterval),
        );
        final expected = switch (locale.languageCode) {
          'ja' => [
            'ダメージ、${number(stats.damage)}',
            '発射間隔、$interval',
            '射程、${number(stats.range)}',
            '爆風、${number(stats.splashRadius)}',
          ],
          'zh' => [
            '傷害：${number(stats.damage)}',
            '射擊間隔：$interval',
            '射程：${number(stats.range)}',
            '濺射：${number(stats.splashRadius)}',
          ],
          _ => [
            'Damage ${number(stats.damage)}',
            'Interval $interval',
            'Range ${number(stats.range)}',
            'Splash ${number(stats.splashRadius)}',
          ],
        };
        final handle = tester.ensureSemantics();
        try {
          await _pump(
            tester,
            CharacterStatStrip(
              character: character,
              stats: stats,
              accent: OrionUiTheme.dark.creditGold,
            ),
            locale: locale,
          );
          for (final (index, key) in keys.indexed) {
            final data = tester
                .getSemantics(find.byKey(ValueKey('character-stat-cell-$key')))
                .getSemanticsData();
            expect(
              data.label,
              expected[index],
              reason: '${locale.toLanguageTag()} $key',
            );
          }
          final strip = find.byKey(const ValueKey('character-stat-strip'));
          final root = tester
              .renderObject<RenderObject>(strip)
              .owner!
              .semanticsOwner!
              .rootSemanticsNode!;
          final labels = _semanticsNodes(root)
              .map((node) => node.getSemanticsData().label)
              .where(expected.contains)
              .toList();
          expect(
            labels,
            expected,
            reason: '${locale.toLanguageTag()} cell reading order',
          );
        } finally {
          handle.dispose();
        }
      }
    });

    testWidgets(
      'keeps labels and values at the requested 2x text size at narrow and '
      'normal widths',
      (tester) async {
        const character = Character.shiori;
        final stats = _scaledStats(character, 8);
        final labelFinder = find.text(
          englishL10n.inspectorStatCorrosion.toUpperCase(),
        );
        for (final viewport in const [_compactViewport, _productViewport]) {
          final compact = viewport.height < 740;
          final expectedLabelSize = compact ? 10.0 : 11.0;
          final expectedValueSize = compact ? 17.0 : 20.0;
          await _pump(
            tester,
            CharacterStatStrip(
              character: character,
              stats: stats,
              accent: OrionUiTheme.dark.creditGold,
            ),
            viewport: viewport,
            textScaler: const TextScaler.linear(2),
          );
          expect(tester.takeException(), isNull, reason: '$viewport');
          expect(labelFinder, findsOneWidget, reason: '$viewport');

          final valueTexts = tester
              .widgetList<Text>(find.byType(Text))
              .where(
                (text) =>
                    text.key is ValueKey<String> &&
                    (text.key! as ValueKey<String>).value.startsWith(
                      'character-stat-',
                    ),
              )
              .toList();
          expect(
            valueTexts,
            hasLength(4),
            reason: '$viewport keeps all four cells',
          );

          expect(
            find.ancestor(of: labelFinder, matching: find.byType(FittedBox)),
            findsNothing,
            reason: '$viewport label must not be scaled down to fit',
          );
          final label = tester.widget<Text>(labelFinder);
          expect(label.style!.fontSize, expectedLabelSize);
          final labelParagraph = tester.renderObject<RenderParagraph>(
            labelFinder,
          );
          expect(labelParagraph.textScaler.scale(1), 2);
          expect(
            labelParagraph.textScaler.scale(expectedLabelSize),
            expectedLabelSize * 2,
          );

          final expectedLabel = TextPainter(
            text: labelParagraph.text,
            textDirection: TextDirection.ltr,
            textScaler: const TextScaler.linear(2),
          )..layout();
          addTearDown(expectedLabel.dispose);
          expect(
            labelParagraph.size.width,
            closeTo(expectedLabel.width, 0.01),
            reason: '$viewport label renders at its 2x width',
          );
          expect(
            labelParagraph.size.height,
            closeTo(expectedLabel.height, 0.01),
            reason: '$viewport label renders at its 2x height',
          );
          final unscaledLabel = TextPainter(
            text: labelParagraph.text,
            textDirection: TextDirection.ltr,
          )..layout();
          addTearDown(unscaledLabel.dispose);
          expect(
            expectedLabel.height,
            greaterThanOrEqualTo(unscaledLabel.height * 1.9),
            reason: '$viewport label height doubles with the requested scale',
          );

          final valueFinder = find.byKey(
            const ValueKey('character-stat-corrosionDamagePerSecond'),
          );
          expect(valueFinder, findsOneWidget, reason: '$viewport');
          expect(
            find.ancestor(of: valueFinder, matching: find.byType(FittedBox)),
            findsNothing,
            reason: '$viewport value must not be scaled down to fit',
          );
          final value = tester.widget<Text>(valueFinder);
          expect(value.style!.fontSize, expectedValueSize);
          final valueParagraph = tester.renderObject<RenderParagraph>(
            valueFinder,
          );
          expect(valueParagraph.textScaler.scale(1), 2);
          expect(
            valueParagraph.textScaler.scale(expectedValueSize),
            expectedValueSize * 2,
          );
          final expectedValue = TextPainter(
            text: valueParagraph.text,
            textDirection: TextDirection.ltr,
            textScaler: const TextScaler.linear(2),
          )..layout();
          addTearDown(expectedValue.dispose);
          expect(
            valueParagraph.size.height,
            closeTo(expectedValue.height, 0.01),
            reason: '$viewport value renders at its 2x height',
          );
        }
      },
    );

    testWidgets('switches row and column from measured label widths at '
        'normal text size', (tester) async {
      await loadRealFonts();
      const character = Character.shiori;
      for (final (viewport, reflows) in const [
        (_compactViewport, true),
        (Size(360, 844), true),
        (_productViewport, false),
      ]) {
        await _pump(
          tester,
          CharacterStatStrip(
            character: character,
            stats: _scaledStats(character, 8),
            accent: OrionUiTheme.dark.creditGold,
          ),
          viewport: viewport,
        );

        expect(tester.takeException(), isNull, reason: '$viewport');
        final strip = find.byKey(const ValueKey('character-stat-strip'));
        expect(
          find.descendant(of: strip, matching: find.byType(VerticalDivider)),
          reflows ? findsNothing : findsNWidgets(3),
          reason: '$viewport measured row layout',
        );
        expect(
          find.descendant(of: strip, matching: find.byType(Divider)),
          reflows ? findsNWidgets(3) : findsNothing,
          reason: '$viewport measured column layout',
        );

        final labelFinder = find.text(
          englishL10n.inspectorStatCorrosion.toUpperCase(),
        );
        expect(labelFinder, findsOneWidget, reason: '$viewport');
        final paragraph = tester.renderObject<RenderParagraph>(labelFinder);
        final unconstrained = TextPainter(
          text: paragraph.text,
          textDirection: TextDirection.ltr,
          textScaler: paragraph.textScaler,
          maxLines: 1,
        )..layout();
        addTearDown(unconstrained.dispose);
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(unconstrained.width - 0.01),
          reason:
              '$viewport CORROSION must render at its measured single-line '
              'width',
        );
        expect(
          paragraph.size.height,
          closeTo(unconstrained.height, 0.01),
          reason: '$viewport CORROSION must not split onto a second line',
        );
      }
    });
  });

  group('CharacterSignatureTile', () {
    testWidgets('starts collapsed with the illustrated icon, name and TIER 3', (
      tester,
    ) async {
      const character = Character.haruto;
      await _pump(
        tester,
        CharacterSignatureTile(character: character, accent: _gold),
      );
      final tile = find.byKey(const ValueKey('character-signature-tile'));
      expect(tile, findsOneWidget);
      expect(find.text(character.signatureName(englishL10n)), findsOneWidget);
      expect(find.text(englishL10n.characterSignatureTier3), findsOneWidget);
      expect(find.text(character.signature.role(englishL10n)), findsNothing);
      final icon = tester.widget<OrionAtlasSprite>(
        find.descendant(of: tile, matching: find.byType(OrionAtlasSprite)),
      );
      expect(icon.art, same(OrionArt.characterSignature(character)));
      expect(icon.size, const Size.square(40));

      final tier = find.byKey(const ValueKey('character-signature-tier'));
      final tierDecoration =
          tester.widget<DecoratedBox>(tier).decoration as BoxDecoration;
      final theme = OrionUiTheme.dark;
      expect(tierDecoration.color, theme.creditGold.withValues(alpha: .18));
      expect(
        (tierDecoration.border! as Border).top.color,
        theme.creditGold.withValues(alpha: .7),
      );
      final tierText = tester.widget<Text>(
        find.text(englishL10n.characterSignatureTier3),
      );
      expect(tierText.style!.color, theme.creditGold);
      expect(tierText.style!.color, isNot(theme.systemViolet));
    });

    testWidgets('tapping expands to show the signature effect', (tester) async {
      const character = Character.haruto;
      await _pump(
        tester,
        CharacterSignatureTile(character: character, accent: _gold),
      );
      await tester.tap(find.text(character.signatureName(englishL10n)));
      await tester.pumpAndSettle();
      expect(find.text(character.signature.role(englishL10n)), findsOneWidget);
    });

    testWidgets('semantics report collapsed then expanded and skip the icon', (
      tester,
    ) async {
      const character = Character.haruto;
      final name = character.signatureName(englishL10n);
      final handle = tester.ensureSemantics();
      try {
        await _pump(
          tester,
          CharacterSignatureTile(character: character, accent: _gold),
        );
        final collapsed = tester
            .getSemantics(find.text(name))
            .getSemanticsData();
        expect(collapsed.label, contains(name));
        expect(collapsed.hint, contains('Collapsed'));

        final tile = find.byKey(const ValueKey('character-signature-tile'));
        final renderObject = tester.renderObject<RenderObject>(tile);
        final root = renderObject.owner!.semanticsOwner!.rootSemanticsNode!;
        final iconNodes = _semanticsNodes(root)
            .map((node) => node.getSemanticsData())
            .where((data) => data.flagsCollection.isImage)
            .toList();
        expect(
          iconNodes,
          isEmpty,
          reason:
              'the signature icon is decorative and excluded from semantics',
        );

        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        final expanded = tester
            .getSemantics(find.text(name))
            .getSemanticsData();
        expect(expanded.hint, contains('Expanded'));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('a long signature name wraps to two readable lines', (
      tester,
    ) async {
      await loadRealFonts();
      const character = Character.shiori;
      await _pump(
        tester,
        CharacterSignatureTile(character: character, accent: _gold),
        viewport: _compactViewport,
      );

      final nameFinder = find.text(character.signatureName(englishL10n));
      expect(nameFinder, findsOneWidget);
      expect(tester.widget<Text>(nameFinder).maxLines, isNull);
      final paragraph = tester.renderObject<RenderParagraph>(nameFinder);
      final singleLine = TextPainter(
        text: paragraph.text,
        textDirection: TextDirection.ltr,
        textScaler: paragraph.textScaler,
        maxLines: 1,
      )..layout();
      addTearDown(singleLine.dispose);
      expect(
        paragraph.size.height,
        greaterThan(singleLine.height * 1.5),
        reason: 'Dissolving Serum must use the second line instead of ellipsis',
      );
      _expectWholeText(tester, find.byType(CharacterSignatureTile));
    });

    testWidgets('tints the TIER 3 tag with the accent', (tester) async {
      final cyan = OrionUiTheme.dark.systemCyan;
      await _pump(
        tester,
        CharacterSignatureTile(character: Character.haruto, accent: cyan),
      );
      final tier = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('character-signature-tier')),
      );
      expect(
        (tier.decoration as BoxDecoration).color,
        cyan.withValues(alpha: .18),
      );
      final text = tester.widget<Text>(
        find.text(englishL10n.characterSignatureTier3),
      );
      expect(text.style!.color, cyan);
    });

    testWidgets('shows the extra details under the effect', (tester) async {
      const character = Character.haruto;
      await _pump(
        tester,
        CharacterSignatureTile(
          character: character,
          accent: _gold,
          details: const [Text('detail line')],
        ),
      );
      expect(find.text('detail line'), findsNothing);
      await tester.tap(find.text(character.signatureName(englishL10n)));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('detail line')).top,
        greaterThanOrEqualTo(
          tester
              .getRect(find.text(character.signature.role(englishL10n)))
              .bottom,
        ),
      );
    });

    testWidgets('no word of a name splits as the tile narrows', (tester) async {
      await loadRealFonts();
      for (var width = 260.0; width <= 300; width += 1) {
        await _pump(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: CharacterSignatureTile(
                key: ValueKey(width),
                character: Character.hikari,
                accent: _gold,
              ),
            ),
          ),
          textScaler: const TextScaler.linear(2),
        );
        _expectWholeText(tester, find.byType(CharacterSignatureTile));
      }
    });

    testWidgets('a name that cannot sit beside the icon takes a full row', (
      tester,
    ) async {
      await loadRealFonts();
      const character = Character.shiori;
      await _pump(
        tester,
        CharacterSignatureTile(character: character, accent: _gold),
        viewport: _compactViewport,
        textScaler: const TextScaler.linear(3),
      );
      final tile = find.byType(CharacterSignatureTile);
      final icon = tester.getRect(
        find.descendant(of: tile, matching: find.byType(OrionAtlasSprite)),
      );
      final name = tester.getRect(
        find.text(character.signatureName(englishL10n)),
      );
      expect(name.top, greaterThanOrEqualTo(icon.bottom));
      expect(name.left, lessThanOrEqualTo(icon.left + .5));
      _expectWholeText(tester, tile);
      await tester.tap(find.text(character.signatureName(englishL10n)));
      await tester.pumpAndSettle();
      expect(find.text(character.signature.role(englishL10n)), findsOneWidget);
    });

    testWidgets('TIER 3 drops under the name at 3x text', (tester) async {
      const character = Character.shiori;
      await _pump(
        tester,
        CharacterSignatureTile(character: character, accent: _gold),
        viewport: _compactViewport,
        textScaler: const TextScaler.linear(3),
      );
      final name = tester.getRect(
        find.text(character.signatureName(englishL10n)),
      );
      final tier = tester.getRect(
        find.byKey(const ValueKey('character-signature-tier')),
      );
      expect(tier.top, greaterThanOrEqualTo(name.bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a word wider than the tile shrinks to fit one line', (
      tester,
    ) async {
      await loadRealFonts();
      await _pump(
        tester,
        CharacterExpandableTile(
          iconBuilder: (size) => SizedBox.square(dimension: size),
          title: 'Supercalifragilisticexpialidocious',
          children: const [],
        ),
        viewport: _compactViewport,
        textScaler: const TextScaler.linear(3),
      );
      _expectWholeText(tester, find.byType(CharacterExpandableTile));
    });

    testWidgets('a sliver of a tile never asks for a negative font size', (
      tester,
    ) async {
      final errors = <String>[];
      final onError = FlutterError.onError;
      FlutterError.onError = (details) =>
          errors.add(details.exceptionAsString());
      await _pump(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 20,
            child: CharacterExpandableTile(
              iconBuilder: (size) => SizedBox.square(dimension: size),
              title: 'Signature',
              children: const [],
            ),
          ),
        ),
      );
      FlutterError.onError = onError;

      // The icon and chevron cannot fit in 20 px, so overflow is expected.
      expect(errors, everyElement(contains('overflowed')));
    });

    testWidgets('icon is 34 px when compact', (tester) async {
      const character = Character.haruto;
      await _pump(
        tester,
        CharacterSignatureTile(character: character, accent: _gold),
        viewport: _compactViewport,
      );
      final icon = tester.widget<OrionAtlasSprite>(
        find.descendant(
          of: find.byKey(const ValueKey('character-signature-tile')),
          matching: find.byType(OrionAtlasSprite),
        ),
      );
      expect(icon.size, const Size.square(34));
    });
  });

  testWidgets(
    'stat strip and signature tile localize in Japanese and Traditional Chinese',
    (tester) async {
      for (final locale in const [Locale('ja'), Locale('zh', 'Hant')]) {
        final l10n = lookupAppLocalizations(locale);
        const character = Character.shiori;
        final stats = _scaledStats(character, 8);
        await _pump(
          tester,
          SingleChildScrollView(
            key: ValueKey(locale.toLanguageTag()),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CharacterStatStrip(
                  character: character,
                  stats: stats,
                  accent: OrionUiTheme.dark.creditGold,
                ),
                const SizedBox(height: 12),
                CharacterSignatureTile(character: character, accent: _gold),
              ],
            ),
          ),
          viewport: _compactViewport,
          locale: locale,
        );
        expect(tester.takeException(), isNull, reason: locale.toLanguageTag());
        expect(
          find.text(l10n.characterStatInterval.toUpperCase()),
          findsOneWidget,
          reason: locale.toLanguageTag(),
        );
        expect(
          find.text(l10n.inspectorStatCorrosion.toUpperCase()),
          findsOneWidget,
          reason: locale.toLanguageTag(),
        );
        expect(
          find.text(l10n.characterSignatureTier3),
          findsOneWidget,
          reason: locale.toLanguageTag(),
        );
        expect(
          find.text(character.signatureName(l10n)),
          findsOneWidget,
          reason: locale.toLanguageTag(),
        );
        await tester.tap(find.text(character.signatureName(l10n)));
        await tester.pumpAndSettle();
        expect(
          find.text(character.signature.role(l10n)),
          findsOneWidget,
          reason: locale.toLanguageTag(),
        );
      }
    },
  );

  testWidgets('detail parts fit a compact 320-wide viewport at 2x text', (
    tester,
  ) async {
    for (final character in const [
      Character.hikari,
      Character.mio,
      Character.tetsuo,
      Character.shiori,
    ]) {
      final stats = _scaledStats(character, 8);
      await _pump(
        tester,
        SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CharacterIdentityHeader(character: character),
              const SizedBox(height: 12),
              CharacterStatStrip(
                character: character,
                stats: stats,
                accent: OrionUiTheme.dark.creditGold,
              ),
              const SizedBox(height: 12),
              CharacterSignatureTile(character: character, accent: _gold),
            ],
          ),
        ),
        viewport: _compactViewport,
        textScaler: const TextScaler.linear(2),
      );
      expect(tester.takeException(), isNull, reason: character.name);
    }
  });

  testWidgets('long names, roles and signatures are never cut at 320 wide', (
    tester,
  ) async {
    await loadRealFonts();
    for (final scale in const [1.0, 1.5, 2.0, 3.0]) {
      for (final (character, child) in [
        (Character.hikari, 'identity'),
        (Character.jin, 'identity'),
        (Character.shiori, 'signature'),
        (Character.hikari, 'signature'),
      ]) {
        await _pump(
          tester,
          SingleChildScrollView(
            key: ValueKey('$scale ${character.name} $child'),
            child: child == 'identity'
                ? CharacterIdentityHeader(character: character)
                : CharacterSignatureTile(character: character, accent: _gold),
          ),
          viewport: _compactViewport,
          textScaler: TextScaler.linear(scale),
        );
        expect(tester.takeException(), isNull);
        _expectWholeText(tester, find.byType(SingleChildScrollView));
      }
    }
  });

  group('CharacterFaceTile', () {
    Widget tile({
      Widget? footer,
      List<Widget> overlays = const [],
      bool dimmed = false,
      double faceAlignmentY = -0.2,
      VoidCallback? onTap,
    }) => Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 80,
        height: 180,
        child: CharacterFaceTile(
          character: Character.hikari,
          semanticsLabel: 'Hikari tile',
          onTap: onTap ?? () {},
          footer: footer,
          overlays: overlays,
          dimmed: dimmed,
          faceAlignmentY: faceAlignmentY,
        ),
      ),
    );

    testWidgets('decodes the face at the longer side and crops by focus', (
      tester,
    ) async {
      await _pump(tester, tile(faceAlignmentY: -0.3));
      final face = tester.widget<OrionAtlasSprite>(
        find.byType(OrionAtlasSprite),
      );
      expect(face.art, same(OrionArt.characterFace(Character.hikari)));
      expect(face.cacheWidth, 180);
      expect(face.fit, BoxFit.cover);
      expect(
        face.alignment,
        Alignment(2 * characterFaceFocusX(Character.hikari) - 1, -0.3),
      );
      expect(find.text(Character.hikari.rank.label), findsOneWidget);
    });

    testWidgets('keeps the face above a footer', (tester) async {
      await _pump(
        tester,
        tile(footer: const SizedBox(key: ValueKey('footer'), height: 40)),
      );
      expect(
        tester.getRect(find.byType(OrionAtlasSprite)).bottom,
        tester.getRect(find.byKey(const ValueKey('footer'))).top,
      );
    });

    testWidgets('draws overlays over the full face and dims on request', (
      tester,
    ) async {
      await _pump(
        tester,
        tile(
          dimmed: true,
          overlays: const [Center(child: Icon(Icons.lock_outline_rounded))],
        ),
      );
      expect(
        tester.getSize(find.byType(OrionAtlasSprite)),
        tester.getSize(find.byType(CharacterFaceTile)),
      );
      expect(find.byType(ColorFiltered), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    });

    testWidgets('is one labelled button that paints a focus border', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await _pump(tester, tile(onTap: () => taps++));
      final data = tester
          .getSemantics(find.byType(CharacterFaceTile))
          .getSemanticsData();
      expect(data.label, 'Hikari tile');
      expect(data.flagsCollection.isButton, isTrue);
      handle.dispose();

      const border = ValueKey('character-face-tile-focus');
      expect(find.byKey(border), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.byKey(border), findsOneWidget);
      // Painted after the face, so the art cannot hide it.
      final order = tester
          .widgetList(
            find.descendant(
              of: find.byType(CharacterFaceTile),
              matching: find.byWidgetPredicate(
                (widget) => widget is OrionAtlasSprite || widget.key == border,
              ),
            ),
          )
          .toList();
      expect(order.first, isA<OrionAtlasSprite>());
      expect(order.last.key, border);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('draws the shared rank chip in its top-left corner', (
      tester,
    ) async {
      await _pump(tester, tile());
      final chip = find.byType(CharacterRankChip);
      expect(chip, findsOneWidget);
      expect(
        tester.widget<CharacterRankChip>(chip).rank,
        Character.hikari.rank,
      );
      expect(tester.widget<CharacterRankChip>(chip).size, 22);
      expect(
        tester.getTopLeft(chip) -
            tester.getTopLeft(find.byType(CharacterFaceTile)),
        const Offset(6, 6),
        reason: 'the tile keeps its chip in the outer top corner',
      );
    });
  });

  group('CharacterRankChip', () {
    Future<void> pumpChip(
      WidgetTester tester,
      Character character,
      double size,
    ) => _pump(
      tester,
      Center(
        child: CharacterRankChip(rank: character.rank, size: size),
      ),
    );

    testWidgets('draws the 22px tile plate with an 11px rank letter', (
      tester,
    ) async {
      await pumpChip(tester, Character.hikari, 22);
      const theme = OrionUiTheme.dark;
      final color = Character.hikari.rank.orionColor(theme);
      expect(
        tester.getSize(find.byType(CharacterRankChip)),
        const Size(22, 22),
      );
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(CharacterRankChip),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration! as ShapeDecoration;
      expect(decoration.color, theme.orionTileRankPlate);
      final shape = decoration.shape as BeveledRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(4));
      expect(container.padding, const EdgeInsets.symmetric(horizontal: 4));
      final letter = tester.widget<Text>(
        find.descendant(
          of: find.byType(CharacterRankChip),
          matching: find.byType(Text),
        ),
      );
      expect(letter.data, Character.hikari.rank.label);
      expect(letter.style!.fontSize, 11);
      expect(letter.style!.color, color);
    });

    testWidgets('draws a 16px compact plate with a 10px letter', (
      tester,
    ) async {
      await pumpChip(tester, Character.akane, 16);
      const theme = OrionUiTheme.dark;
      final color = Character.akane.rank.orionColor(theme);
      expect(
        tester.getSize(find.byType(CharacterRankChip)),
        const Size(16, 16),
      );
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(CharacterRankChip),
          matching: find.byType(Container),
        ),
      );
      expect(container.padding, const EdgeInsets.symmetric(horizontal: 3));
      final letter = tester.widget<Text>(
        find.descendant(
          of: find.byType(CharacterRankChip),
          matching: find.byType(Text),
        ),
      );
      expect(letter.data, Character.akane.rank.label);
      expect(letter.style!.fontSize, 10);
      expect(letter.style!.color, color);
    });
  });

  group('characterCellLinesFit', () {
    testWidgets('holds the widest line against the padded cell', (
      tester,
    ) async {
      const line = (
        'TARGETING',
        TextStyle(fontSize: 11, letterSpacing: 1.1),
        0.0,
      );
      double? width;
      final fits = <String, bool>{};
      await _pump(
        tester,
        Builder(
          builder: (context) {
            // The same ambient-merge rule the helper applies, measured here
            // to pin the boundary exactly.
            final painter = TextPainter(
              textDirection: Directionality.of(context),
              maxLines: 1,
            );
            painter.text = TextSpan(
              text: line.$1,
              style: DefaultTextStyle.of(context).style.merge(line.$2),
            );
            painter.layout();
            width = painter.width;
            painter.dispose();
            fits['exact'] = characterCellLinesFit(context, const [
              line,
            ], cellWidth: width! + 12);
            fits['tight'] = characterCellLinesFit(context, const [
              line,
            ], cellWidth: width! + 12 - .01);
            fits['padding'] = characterCellLinesFit(
              context,
              const [line],
              cellWidth: width! + 12,
              padding: 7,
            );
            return const SizedBox.shrink();
          },
        ),
      );
      expect(
        fits['exact'],
        isTrue,
        reason: 'the line clears the default 6px side padding',
      );
      expect(fits['tight'], isFalse, reason: 'a hair under stacks the cells');
      expect(
        fits['padding'],
        isFalse,
        reason: 'a wider padding shrinks the slot the line must fit',
      );
    });

    testWidgets('counts width beside the line and follows the text scale', (
      tester,
    ) async {
      bool? besideFits;
      bool? besideOverflows;
      await _pump(
        tester,
        Builder(
          builder: (context) {
            besideFits = characterCellLinesFit(context, const [
              ('OUTCOME', TextStyle(fontSize: 11), 0.0),
            ], cellWidth: 100);
            besideOverflows = characterCellLinesFit(context, const [
              ('OUTCOME', TextStyle(fontSize: 11), 40.0),
            ], cellWidth: 100);
            return const SizedBox.shrink();
          },
        ),
      );
      expect(besideFits, isTrue);
      expect(
        besideOverflows,
        isFalse,
        reason: 'width beside the text counts against the cell',
      );

      bool? scaled;
      await _pump(
        tester,
        Builder(
          builder: (context) {
            scaled = characterCellLinesFit(context, const [
              ('OUTCOME', TextStyle(fontSize: 11), 0.0),
            ], cellWidth: 100);
            return const SizedBox.shrink();
          },
        ),
        textScaler: const TextScaler.linear(3),
      );
      expect(
        scaled,
        isFalse,
        reason: 'the line is measured at the live text scale',
      );
    });
  });

  testWidgets('detail header holds Back, a title and trailing widgets', (
    tester,
  ) async {
    var backs = 0;
    await _pump(
      tester,
      CharacterDetailHeader(
        title: 'Codex',
        onBack: () => backs++,
        actions: const [Text('Lv 1')],
      ),
    );
    expect(findOrionTitle('Codex'), findsOneWidget);
    expect(find.text('Lv 1'), findsOneWidget);
    await tester.tap(findOrionTooltip('Back'));
    expect(backs, 1);
  });

  testWidgets('the portrait dialog shows the full name, portrait and bio', (
    tester,
  ) async {
    const character = Character.haruto;
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showCharacterPortraitDialog(context, character),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final dialog = find.byKey(const ValueKey('character-portrait-dialog'));
    expect(dialog, findsOneWidget);
    expect(
      find.descendant(
        of: dialog,
        matching: findOrionTitle(character.fullName(englishL10n)),
      ),
      findsOneWidget,
    );
    expect(find.text(character.bio(englishL10n)), findsOneWidget);
    final portrait = tester.getSize(
      find.byKey(const ValueKey('character-portrait-image')),
    );
    expect(portrait.height, closeTo(portrait.width * 1536 / 1024, .5));
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
  });

  testWidgets('the portrait dialog wraps an unspaced Chinese name', (
    tester,
  ) async {
    await loadRealFonts();
    const character = Character.elena;
    final locale = AppLanguage.zhHant.locale;
    final name = character.fullName(lookupAppLocalizations(locale));
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showCharacterPortraitDialog(context, character),
          child: const Text('open'),
        ),
      ),
      viewport: _compactViewport,
      textScaler: const TextScaler.linear(3),
      locale: locale,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final title = find.descendant(
      of: find.byKey(const ValueKey('character-portrait-dialog')),
      matching: find.text(name),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: title, matching: find.byType(RichText)),
    );
    final lines = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: name.length),
        )
        .map((box) => box.top.round())
        .toSet();
    expect(lines.length, greaterThan(1));
    expect(
      find.ancestor(of: title, matching: find.byType(FittedBox)),
      findsNothing,
    );
  });
}
