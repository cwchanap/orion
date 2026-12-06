import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/app_language_store.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:orion/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    // The page opens its default SharedPreferences-backed stores.
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }

  // MaterialApp builds one WidgetsApp that carries its locale settings.
  WidgetsApp widgetsApp(WidgetTester tester) =>
      tester.widget<WidgetsApp>(find.byType(WidgetsApp));

  testWidgets('opens in the stored language', (tester) async {
    await tester.pumpWidget(
      OrionApp(
        languageStore: InMemoryAppLanguageStore(value: AppLanguage.ja),
        initialLanguage: AppLanguage.ja,
      ),
    );

    expect(widgetsApp(tester).locale, AppLanguage.ja.locale);
    expect(
      tester.widget<OrionGamePage>(find.byType(OrionGamePage)).language,
      AppLanguage.ja,
    );
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });

  testWidgets('wires our delegates and keeps the English app name', (
    tester,
  ) async {
    await tester.pumpWidget(const OrionApp());

    final app = widgetsApp(tester);
    expect(app.title, 'Last Hearth');
    expect(app.supportedLocales, AppLocalizations.supportedLocales);
    expect(
      app.localizationsDelegates,
      containsAll(AppLocalizations.localizationsDelegates),
    );
    await disposeApp(tester);
  });

  testWidgets('without a stored choice it follows the device locales', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const OrionApp());

    expect(widgetsApp(tester).locale, AppLanguage.ja.locale);

    tester.platformDispatcher.localesTestValue = const [Locale('zh', 'TW')];
    await tester.pump();
    expect(widgetsApp(tester).locale, AppLanguage.zhHant.locale);

    tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
    await tester.pump();
    expect(widgetsApp(tester).locale, AppLanguage.en.locale);
    await disposeApp(tester);
  });

  testWidgets('a stored choice beats the device locale', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const OrionApp(initialLanguage: AppLanguage.en));

    expect(widgetsApp(tester).locale, AppLanguage.en.locale);

    tester.platformDispatcher.localesTestValue = const [Locale('zh', 'TW')];
    await tester.pump();
    expect(widgetsApp(tester).locale, AppLanguage.en.locale);
    await disposeApp(tester);
  });

  testWidgets('a language change applies at once and is saved', (tester) async {
    final store = InMemoryAppLanguageStore();
    await tester.pumpWidget(OrionApp(languageStore: store));
    final onChanged = tester
        .widget<OrionGamePage>(find.byType(OrionGamePage))
        .onLanguageChanged!;

    onChanged(AppLanguage.zhHant);
    await tester.pump();

    expect(widgetsApp(tester).locale, AppLanguage.zhHant.locale);
    expect(
      tester.widget<OrionGamePage>(find.byType(OrionGamePage)).language,
      AppLanguage.zhHant,
    );
    expect(await store.load(), AppLanguage.zhHant);
    await disposeApp(tester);
  });

  testWidgets('a failing save keeps the choice for this session', (
    tester,
  ) async {
    await tester.pumpWidget(OrionApp(languageStore: _ThrowingStore()));
    tester.widget<OrionGamePage>(find.byType(OrionGamePage)).onLanguageChanged!(
      AppLanguage.ja,
    );
    await tester.pump();

    expect(widgetsApp(tester).locale, AppLanguage.ja.locale);
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });
}

class _ThrowingStore implements AppLanguageStore {
  @override
  Future<AppLanguage?> load() async => null;

  @override
  Future<void> save(AppLanguage language) async =>
      throw StateError('disk full');
}
