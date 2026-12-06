import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/l10n.dart';

void main() {
  Future<AppLocalizations> readL10n(
    WidgetTester tester, {
    Locale? locale,
    bool withDelegates = true,
  }) async {
    late AppLocalizations found;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: withDelegates
            ? AppLocalizations.localizationsDelegates
            : null,
        builder: (context, _) {
          found = context.l10n;
          return const SizedBox.shrink();
        },
      ),
    );
    return found;
  }

  testWidgets('falls back to English without our delegates', (tester) async {
    final l10n = await readL10n(tester, withDelegates: false);

    expect(l10n.settingsTitle, 'Settings');
    expect(l10n.localeName, 'en');
  });

  testWidgets('follows the app locale for each language', (tester) async {
    expect(
      (await readL10n(tester, locale: AppLanguage.en.locale)).settingsDone,
      'Done',
    );
    expect(
      (await readL10n(tester, locale: AppLanguage.ja.locale)).settingsDone,
      '完了',
    );
    final zh = await readL10n(tester, locale: AppLanguage.zhHant.locale);
    expect(zh.settingsDone, '完成');
    expect(zh.localeName, 'zh_Hant');
  });

  test('englishL10n serves widget-free code', () {
    expect(englishL10n.settingsLanguage, 'Language');
    expect(englishL10n.localeName, 'en');
  });

  group('ARB files', () {
    Map<String, Object?> readArb(String name) =>
        jsonDecode(File('lib/l10n/$name.arb').readAsStringSync())
            as Map<String, Object?>;

    Set<String> messageKeys(Map<String, Object?> arb) =>
        arb.keys.where((key) => !key.startsWith('@')).toSet();

    test('Japanese and Traditional Chinese translate every English key', () {
      final english = messageKeys(readArb('app_en'));
      expect(english, isNotEmpty);
      expect(messageKeys(readArb('app_ja')), english);
      expect(messageKeys(readArb('app_zh')), english);
    });

    test('zh_Hant inherits everything from zh', () {
      expect(readArb('app_zh_Hant'), {'@@locale': 'zh_Hant'});
    });
  });
}
