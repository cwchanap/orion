import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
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
            valueColor: valueColor,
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

    testWidgets('applies the caller value colour', (tester) async {
      const character = Character.mio;
      final stats = _scaledStats(character, 8);
      final valueColor = OrionUiTheme.dark.systemCyan;
      await _pump(
        tester,
        CharacterStatStrip(
          character: character,
          stats: stats,
          valueColor: valueColor,
        ),
      );
      final value = tester.widget<Text>(
        find.byKey(const ValueKey('character-stat-damage')),
      );
      expect(value.style!.color, valueColor);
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
            valueColor: OrionUiTheme.dark.textPrimary,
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
              valueColor: OrionUiTheme.dark.textPrimary,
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
              valueColor: OrionUiTheme.dark.textPrimary,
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
            valueColor: OrionUiTheme.dark.textPrimary,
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
      await _pump(tester, const CharacterSignatureTile(character: character));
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
      await _pump(tester, const CharacterSignatureTile(character: character));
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
        await _pump(tester, const CharacterSignatureTile(character: character));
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
        const CharacterSignatureTile(character: character),
        viewport: _compactViewport,
      );

      final nameFinder = find.text(character.signatureName(englishL10n));
      expect(nameFinder, findsOneWidget);
      expect(tester.widget<Text>(nameFinder).maxLines, 2);
      final paragraph = tester.renderObject<RenderParagraph>(nameFinder);
      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason: 'the full signature name must stay readable',
      );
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
    });

    testWidgets('TIER 3 drops under the name at 3x text', (tester) async {
      const character = Character.shiori;
      await _pump(
        tester,
        const CharacterSignatureTile(character: character),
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

    testWidgets('icon is 34 px when compact', (tester) async {
      const character = Character.haruto;
      await _pump(
        tester,
        const CharacterSignatureTile(character: character),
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
                  valueColor: OrionUiTheme.dark.textPrimary,
                ),
                const SizedBox(height: 12),
                const CharacterSignatureTile(character: character),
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
                valueColor: OrionUiTheme.dark.textPrimary,
              ),
              const SizedBox(height: 12),
              CharacterSignatureTile(character: character),
            ],
          ),
        ),
        viewport: _compactViewport,
        textScaler: const TextScaler.linear(2),
      );
      expect(tester.takeException(), isNull, reason: character.name);
    }
  });
}
