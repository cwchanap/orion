import 'dart:ui' show BoxHeightStyle;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/orion_typography.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

import '../support/real_fonts.dart';

void main() {
  test('sheetBlack sits between voidBlack and hullBlack', () {
    const t = OrionUiTheme.dark;
    expect(t.sheetBlack, const Color(0xFF080D13));
    expect(t.sheetBlack.r, greaterThan(t.voidBlack.r));
    expect(t.sheetBlack.r, lessThan(t.hullBlack.r));
  });

  test('sheetBlack survives copyWith and lerp', () {
    const t = OrionUiTheme.dark;
    expect(t.copyWith().sheetBlack, t.sheetBlack);
    expect(t.lerp(t, 0.5).sheetBlack, t.sheetBlack);
  });

  test('the shared text shadow lives in the theme tokens', () {
    expect(
      OrionTypography.shadow,
      const Shadow(
        color: Color(0xE605080D),
        offset: Offset(0, 1),
        blurRadius: 4,
      ),
    );
    expect(OrionTypography.shadow, orionTextShadow);
  });

  test(
    'readout is Oxanium at variable weight 800 with Chakra Petch fallback',
    () {
      final s = OrionTypography.readout(color: const Color(0xFFFFC857));
      expect(s.fontFamily, 'Oxanium');
      expect(s.fontVariations, contains(const FontVariation('wght', 800)));
      expect(s.fontSize, 24);
      expect(s.shadows, isNotEmpty);
      expect(s.fontFamilyFallback, ['ChakraPetch']);
    },
  );

  test('title is tracked caps-oriented Oxanium with Chakra Petch fallback', () {
    final s = OrionTypography.title(color: const Color(0xFFF4F8FB));
    expect(s.fontFamily, 'Oxanium');
    expect(s.fontSize, 15);
    expect(s.letterSpacing, greaterThan(0));
    expect(s.fontFamilyFallback, ['ChakraPetch']);
  });

  test('microLabel defaults to the 10px floor with design tracking', () {
    final s = OrionTypography.microLabel();
    expect(s.fontFamily, 'ChakraPetch');
    expect(s.fontWeight, FontWeight.w700);
    expect(s.fontSize, 10);
    expect(s.letterSpacing! / s.fontSize!, inInclusiveRange(0.08, 0.12));
  });

  group('prose', () {
    Future<TextStyle> proseIn(WidgetTester tester, Locale? locale) async {
      late TextStyle style;
      await tester.pumpWidget(
        Localizations(
          locale: locale ?? const Locale('en'),
          delegates: const [
            DefaultWidgetsLocalizations.delegate,
            DefaultMaterialLocalizations.delegate,
          ],
          child: Builder(
            builder: (context) {
              style = OrionTypography.prose(context, size: 11);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return style;
    }

    testWidgets('is the label style in English', (tester) async {
      expect(
        await proseIn(tester, const Locale('en')),
        OrionTypography.microLabel(size: 11),
      );
    });

    testWidgets('drops the tracking for Japanese and Chinese only', (
      tester,
    ) async {
      final label = OrionTypography.microLabel(size: 11);
      for (final locale in const [
        Locale('ja'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ]) {
        final style = await proseIn(tester, locale);
        expect(style.letterSpacing, 0, reason: '$locale');
        expect(style, label.copyWith(letterSpacing: 0), reason: '$locale');
      }
    });

    testWidgets('isCjk is true for Japanese and Chinese only', (tester) async {
      late bool en, ja, zh;
      Widget at(Locale locale, void Function(bool) out) => Localizations(
        locale: locale,
        delegates: const [
          DefaultWidgetsLocalizations.delegate,
          DefaultMaterialLocalizations.delegate,
        ],
        child: Builder(
          builder: (context) {
            out(OrionTypography.isCjk(context));
            return const SizedBox.shrink();
          },
        ),
      );
      await tester.pumpWidget(at(const Locale('en'), (v) => en = v));
      await tester.pumpWidget(at(const Locale('ja'), (v) => ja = v));
      await tester.pumpWidget(at(const Locale('zh', 'TW'), (v) => zh = v));
      expect([en, ja, zh], [false, true, true]);
    });

    testWidgets('OrionText.prose reads the language like the style', (
      tester,
    ) async {
      await tester.pumpWidget(
        Localizations(
          locale: const Locale('ja'),
          delegates: const [
            DefaultWidgetsLocalizations.delegate,
            DefaultMaterialLocalizations.delegate,
          ],
          child: const OrionText.prose('本文', size: 11),
        ),
      );
      expect(tester.widget<Text>(find.text('本文')).style?.letterSpacing, 0);
    });
  });

  test('microLabel asserts explicit sizes stay at or above the floor', () {
    expect(() => OrionTypography.microLabel(size: 9), throwsA(anything));
    expect(() => OrionTypography.microLabel(size: 8), throwsA(anything));
    expect(() => OrionTypography.microLabel(size: 9.9), throwsA(anything));
    expect(OrionTypography.microLabel(size: 10).fontSize, 10);
  });

  test('OrionText.micro shares the floor', () {
    const label = OrionText.micro('x');
    expect(label.size, 10);
    const explicit = OrionText.micro('x', size: 11);
    expect(explicit.size, 11);
  });

  test('microLabel refuses textPrimary', () {
    expect(
      () => OrionTypography.microLabel(color: OrionUiTheme.dark.textPrimary),
      throwsArgumentError,
    );
  });

  testWidgets('OrionReadout renders a muted, smaller denominator', (t) async {
    await loadRealFonts();
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: OrionReadout(
            value: '03',
            denominator: '12',
            color: Color(0xFF46E6FF),
          ),
        ),
      ),
    );
    final value = t.widget<Text>(find.text('03'));
    final denom = t.widget<Text>(find.text('/12'));
    // The denominator is subordinate but still legible: 0.45 of the value's
    // resolved size, not the illegible 0.45 the sheet's earlier ratio gave
    // at in-use sizes.
    expect(
      denom.style!.fontSize,
      closeTo(value.style!.fontSize! * 0.45, 0.001),
    );
    expect(denom.style!.color, isNot(value.style!.color));
  });

  testWidgets('readout renders the U+2192 arrow through the Chakra Petch '
      'fallback', (t) async {
    await loadRealFonts();

    double widthOf(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: '\u2192', style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      return painter.width;
    }

    final readoutArrow = widthOf(
      OrionTypography.readout(size: 24, color: const Color(0xFFF4F8FB)),
    );
    final chakraArrow = widthOf(
      const TextStyle(
        fontFamily: 'ChakraPetch',
        fontWeight: FontWeight.w700,
        fontSize: 24,
        height: 1,
      ),
    );
    expect(chakraArrow, greaterThan(0));
    expect(readoutArrow, closeTo(chakraArrow, 0.01));

    final titleArrow = widthOf(
      OrionTypography.title(size: 20, color: const Color(0xFFF4F8FB)),
    );
    final chakraTitleArrow = widthOf(
      const TextStyle(
        fontFamily: 'ChakraPetch',
        fontWeight: FontWeight.w700,
        fontSize: 20,
        height: 1,
        letterSpacing: 20 * 0.08,
      ),
    );
    expect(titleArrow, closeTo(chakraTitleArrow, 0.01));
  });

  testWidgets('OrionTitle supports intrinsic width and height queries', (
    tester,
  ) async {
    await loadRealFonts();

    for (final titleText in ['ORION', 'OUTPOST ALPHA', 'ASTEROID FOUNDRY']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: IntrinsicWidth(
                child: IntrinsicHeight(
                  child: OrionTitle(
                    titleText,
                    color: const Color(0xFFF4F8FB),
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final size = tester.getSize(find.byType(OrionTitle));
      expect(size.width, greaterThan(0));
      expect(size.height, greaterThan(0));
    }
  });

  testWidgets('OrionTitle wraps run-on copy at full size in wrapping mode', (
    tester,
  ) async {
    await loadRealFonts();

    Widget heading({required bool wraps}) => MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(3)),
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 292,
              child: OrionTitle(
                '新たな仲間なし',
                color: const Color(0xFFF4F8FB),
                size: 24,
                wraps: wraps,
              ),
            ),
          ),
        ),
      ),
    );

    Future<int> lineCount() async {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text('新たな仲間なし'),
      );
      return paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 7),
            boxHeightStyle: BoxHeightStyle.max,
          )
          .map((box) => box.top.round())
          .toSet()
          .length;
    }

    // The default keeps today's fit-to-width behaviour: the run-on line
    // scales down inside a FittedBox instead of breaking.
    await tester.pumpWidget(heading(wraps: false));
    await tester.pump();
    expect(
      find.ancestor(of: find.text('新たな仲間なし'), matching: find.byType(FittedBox)),
      findsOneWidget,
      reason: 'the default still fits the row',
    );
    expect(await lineCount(), 1);

    // The wrapping mode breaks the run-on line between glyphs at full
    // size — two 72px lines at 3x, no fit-to-width box.
    await tester.pumpWidget(heading(wraps: true));
    await tester.pump();
    expect(
      find.ancestor(of: find.text('新たな仲間なし'), matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(await lineCount(), 2);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text('新たな仲間なし'),
    );
    for (final box in paragraph.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 7),
      boxHeightStyle: BoxHeightStyle.max,
    )) {
      expect(box.bottom - box.top, closeTo(72, 0.5));
    }
  });

  testWidgets('OrionTitle wrapping mode breaks a multi-word title\'s '
      'over-wide word at full size too', (tester) async {
    await loadRealFonts();

    Widget heading({required bool wraps}) => MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(3)),
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 292,
              child: OrionTitle(
                'Recruits everywhere',
                color: const Color(0xFFF4F8FB),
                size: 24,
                wraps: wraps,
              ),
            ),
          ),
        ),
      ),
    );

    // The default keeps the multi-word fit-to-width behaviour: the
    // widest word scales down inside its own FittedBox.
    await tester.pumpWidget(heading(wraps: false));
    await tester.pump();
    expect(
      find.text('RECRUITS EVERYWHERE'),
      findsNothing,
      reason: 'the default splits the title into words',
    );
    expect(
      find.ancestor(
        of: find.text('RECRUITS'),
        matching: find.byType(FittedBox),
      ),
      findsOneWidget,
      reason: 'the default scales the over-wide word down',
    );

    // The wrapping mode keeps one full-size run of text: the over-wide
    // word breaks between glyphs instead of shrinking.
    await tester.pumpWidget(heading(wraps: true));
    await tester.pump();
    expect(find.text('RECRUITS EVERYWHERE'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('RECRUITS EVERYWHERE'),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
      reason: 'the wrapping mode never scales down',
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text('RECRUITS EVERYWHERE'),
    );
    final boxes = paragraph.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 19),
      boxHeightStyle: BoxHeightStyle.max,
    );
    expect(
      boxes.map((box) => box.top.round()).toSet().length,
      greaterThan(1),
      reason: 'the over-wide word breaks onto several lines',
    );
    for (final box in boxes) {
      expect(box.bottom - box.top, closeTo(72, 0.5));
    }
  });
}
