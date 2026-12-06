import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/orion_finders.dart';
import 'package:orion/game/feedback/feedback_preferences.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/ui/feedback_settings_sheet.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

void main() {
  Future<void> pumpSheet(
    WidgetTester tester, {
    FeedbackPreferences initial = const FeedbackPreferences(),
    bool reduceMotion = false,
    Future<void> Function()? onReplayTutorial,
  }) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedbackSettingsSheet(
            initialPreferences: initial,
            reduceMotion: reduceMotion,
            onReplayTutorial: onReplayTutorial,
          ),
        ),
      ),
    );
  }

  group('command-deck kit adoption (HPA-699)', () {
    testWidgets('the sheet content sits on a shared OrionSurface', (
      tester,
    ) async {
      await pumpSheet(tester);
      expect(
        find.ancestor(
          of: findOrionTitle('Settings'),
          matching: find.byType(OrionSurface),
        ),
        findsOneWidget,
        reason: 'settings rows must live on an OrionSurface sheet',
      );
      expect(
        find.ancestor(
          of: find.widgetWithText(SwitchListTile, 'Music'),
          matching: find.byType(OrionSurface),
        ),
        findsWidgets,
      );
    });

    testWidgets('Done is the shared primary action, Reset the danger one', (
      tester,
    ) async {
      await pumpSheet(tester);
      final done = find.ancestor(
        of: find.text('Done'),
        matching: find.byType(OrionPrimaryButton),
      );
      expect(done, findsOneWidget);
      expect(
        tester.widget<OrionPrimaryButton>(done).variant,
        OrionButtonVariant.primary,
      );

      final reset = find.ancestor(
        of: find.text('Reset Campaign'),
        matching: find.byType(OrionPrimaryButton),
      );
      expect(reset, findsOneWidget);
      expect(
        tester.widget<OrionPrimaryButton>(reset).variant,
        OrionButtonVariant.danger,
      );
    });
  });

  testWidgets('renders all labels', (tester) async {
    await pumpSheet(tester);
    expect(findOrionTitle('Settings'), findsOneWidget);
    expect(find.text('Sound Effects'), findsOneWidget);
    expect(find.text('Haptics'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('Reduced Motion'), findsOneWidget);
    expect(find.text('Replay Tutorial'), findsOneWidget);
    expect(find.text('Reset Campaign'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Done and Reset stay inside the modal at 360x640', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                isScrollControlled: true,
                builder: (context) => FeedbackSettingsSheet(
                  initialPreferences: const FeedbackPreferences(),
                  reduceMotion: false,
                  onReplayTutorial: () async {},
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replay Tutorial'));
    await tester.pumpAndSettle();

    // Preferences only commit through Done, so the action must be reachable
    // without scrolling in the production bottom-sheet presentation.
    for (final label in ['Reset Campaign', 'Done']) {
      final rect = tester.getRect(find.text(label));
      expect(
        rect.top,
        greaterThanOrEqualTo(0),
        reason: '$label is clipped above',
      );
      expect(
        rect.bottom,
        lessThanOrEqualTo(640),
        reason: '$label requires scrolling at 360x640',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset warning spells out the full profile wipe', (tester) async {
    await pumpSheet(tester);
    // The reset replaces the whole persisted save — the warning must name
    // every category it destroys, not only campaign progress.
    final warning = find.textContaining('recruited members');
    expect(warning, findsOneWidget);
    final text = tester.widget<Text>(warning).data!;
    expect(text, englishL10n.resetCampaignWarning);
    for (final category in [
      'levels',
      'squad',
      'route results',
      'medals',
      'blueprints',
      'Endless records',
      'Scrip',
    ]) {
      expect(text, contains(category), reason: 'warning must name $category');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('large-text settings keeps its save action visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(3)),
          child: child!,
        ),
        home: const Scaffold(
          body: FeedbackSettingsSheet(
            initialPreferences: FeedbackPreferences(),
            reduceMotion: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final done = tester.getRect(find.text('Done'));
    expect(done.top, greaterThanOrEqualTo(0));
    expect(done.bottom, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Replay Tutorial awaits the callback once, then confirms', (
    tester,
  ) async {
    var calls = 0;
    final replay = Completer<void>();
    await pumpSheet(
      tester,
      onReplayTutorial: () {
        calls++;
        return replay.future;
      },
    );

    await tester.tap(find.text('Replay Tutorial'));
    await tester.pump();
    expect(calls, 1);

    // Duplicate requests are disabled while the replay is in flight.
    await tester.tap(find.text('Replay Tutorial'), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);

    replay.complete();
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(
      find.text('Tutorial will replay on your next Ember Road run.'),
      findsOneWidget,
    );

    // Duplicate requests stay disabled after success.
    await tester.tap(find.text('Replay Tutorial'), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Replay Tutorial is disabled when no callback is supplied', (
    tester,
  ) async {
    await pumpSheet(tester, onReplayTutorial: null);

    // A live closure that only early-returns would still look tappable;
    // the row must read disabled instead.
    final tile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Replay Tutorial'),
    );
    expect(tile.enabled, isFalse);
    expect(tile.onTap, isNull);

    await tester.tap(find.text('Replay Tutorial'), warnIfMissed: false);
    await tester.pump();
    expect(
      find.text('Tutorial will replay on your next Ember Road run.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('switches reflect the provided preferences independently', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      initial: const FeedbackPreferences(
        soundEffectsEnabled: false,
        hapticsEnabled: true,
        musicEnabled: false,
      ),
    );
    final soundSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Sound Effects'),
    );
    final hapticsSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Haptics'),
    );
    final musicSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Music'),
    );
    expect(soundSwitch.value, isFalse);
    expect(hapticsSwitch.value, isTrue);
    expect(musicSwitch.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduceMotion true shows Follows system On', (tester) async {
    await pumpSheet(tester, reduceMotion: true);
    expect(find.text('Follows system • On'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduceMotion false shows Follows system Off', (tester) async {
    await pumpSheet(tester, reduceMotion: false);
    expect(find.text('Follows system • Off'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toggling one switch changes only the local draft', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      initial: const FeedbackPreferences(
        soundEffectsEnabled: true,
        hapticsEnabled: true,
        musicEnabled: true,
      ),
    );
    await tester.tap(find.widgetWithText(SwitchListTile, 'Music'));
    await tester.pump();

    final soundSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Sound Effects'),
    );
    final hapticsSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Haptics'),
    );
    final musicSwitch = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Music'),
    );
    expect(soundSwitch.value, isTrue);
    expect(hapticsSwitch.value, isTrue);
    expect(musicSwitch.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping Done pops the typed result with the final draft', (
    tester,
  ) async {
    FeedbackSettingsResult? popped;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  popped = await showModalBottomSheet<FeedbackSettingsResult>(
                    context: context,
                    builder: (context) => const FeedbackSettingsSheet(
                      initialPreferences: FeedbackPreferences(),
                      reduceMotion: false,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Toggle Music off, then confirm Done pops the independent draft value.
    await tester.ensureVisible(find.widgetWithText(SwitchListTile, 'Music'));
    await tester.tap(find.widgetWithText(SwitchListTile, 'Music'));
    await tester.pump();
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(
      popped?.preferences,
      const FeedbackPreferences(
        soundEffectsEnabled: true,
        hapticsEnabled: true,
        musicEnabled: false,
      ),
    );
    expect(popped?.resetCampaignRequested, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tapping Reset Campaign pops the typed reset intent without saving',
    (tester) async {
      FeedbackSettingsResult? popped;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    popped = await showModalBottomSheet<FeedbackSettingsResult>(
                      context: context,
                      builder: (context) => const FeedbackSettingsSheet(
                        initialPreferences: FeedbackPreferences(
                          musicEnabled: false,
                        ),
                        reduceMotion: false,
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.widgetWithText(SwitchListTile, 'Haptics'),
      );
      await tester.tap(find.widgetWithText(SwitchListTile, 'Haptics'));
      await tester.pump();
      await tester.ensureVisible(find.text('Reset Campaign'));
      await tester.tap(find.text('Reset Campaign'));
      await tester.pumpAndSettle();

      expect(popped?.resetCampaignRequested, isTrue);
      expect(
        popped?.preferences,
        const FeedbackPreferences(
          soundEffectsEnabled: true,
          hapticsEnabled: false,
          musicEnabled: false,
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dismissing via the barrier returns null (draft not persisted)', (
    tester,
  ) async {
    FeedbackSettingsResult? popped;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  popped = await showModalBottomSheet<FeedbackSettingsResult>(
                    context: context,
                    builder: (context) => const FeedbackSettingsSheet(
                      initialPreferences: FeedbackPreferences(),
                      reduceMotion: false,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Toggle Music off in the draft, then dismiss without Done.
    await tester.ensureVisible(find.widgetWithText(SwitchListTile, 'Music'));
    await tester.tap(find.widgetWithText(SwitchListTile, 'Music'));
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(popped, isNull);
    expect(tester.takeException(), isNull);
  });

  group('Language row (HPA-1093)', () {
    Future<void> pumpLanguageSheet(
      WidgetTester tester, {
      ValueChanged<AppLanguage>? onLanguageChanged,
      Locale? locale,
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: FeedbackSettingsSheet(
              initialPreferences: const FeedbackPreferences(),
              reduceMotion: false,
              onLanguageChanged: onLanguageChanged,
            ),
          ),
        ),
      );
    }

    Finder chip(String label) => find
        .ancestor(of: find.text(label), matching: find.byType(Material))
        .first;

    ShapeBorder chipShape(WidgetTester tester, String label) =>
        tester.widget<Material>(chip(label)).shape!;

    testWidgets('the Language row sits under the title, above Sound Effects', (
      tester,
    ) async {
      await pumpLanguageSheet(tester);

      expect(find.text('Language'), findsOneWidget);
      expect(find.byIcon(Icons.translate_rounded), findsOneWidget);
      for (final label in ['English', '日本語', '繁體中文']) {
        expect(find.text(label), findsOneWidget);
      }
      final title = tester.getTopLeft(find.bySemanticsLabel('Settings')).dy;
      final language = tester.getTopLeft(find.text('Language')).dy;
      final chips = tester.getTopLeft(find.text('English')).dy;
      final sound = tester.getTopLeft(find.text('Sound Effects')).dy;
      expect(title, lessThan(language));
      expect(language, lessThan(chips));
      expect(chips, lessThan(sound));
    });

    testWidgets('three equal 42 px chips share the row', (tester) async {
      await pumpLanguageSheet(tester);

      final rects = [
        for (final label in ['English', '日本語', '繁體中文'])
          tester.getRect(chip(label)),
      ];
      for (final rect in rects) {
        expect(rect.height, 42);
        expect(rect.width, closeTo(rects.first.width, 0.01));
        expect(rect.top, rects.first.top);
      }
      expect(rects[0].right, lessThan(rects[1].left));
      expect(rects[1].right, lessThan(rects[2].left));
    });

    testWidgets('the selected chip is outlined in cyan, the others are quiet', (
      tester,
    ) async {
      await pumpLanguageSheet(tester, locale: AppLanguage.ja.locale);
      final theme = OrionUiTheme.dark;

      final selected = chipShape(tester, '日本語') as RoundedRectangleBorder;
      expect(selected.side.width, 2);
      expect(selected.side.color, theme.systemCyan);
      expect(selected.borderRadius, BorderRadius.circular(10));
      expect(
        tester.widget<Text>(find.text('日本語')).style!.color,
        theme.systemCyan,
      );

      for (final label in ['English', '繁體中文']) {
        final shape = chipShape(tester, label) as RoundedRectangleBorder;
        expect(shape.side.width, 1, reason: label);
        expect(shape.side.color, isNot(theme.systemCyan), reason: label);
        expect(
          tester.widget<Text>(find.text(label)).style!.color,
          theme.textPrimary,
          reason: label,
        );
      }
    });

    testWidgets('each chip sets its own locale for glyph selection', (
      tester,
    ) async {
      await pumpLanguageSheet(tester);

      expect(
        tester.widget<Text>(find.text('English')).locale,
        const Locale('en'),
      );
      expect(tester.widget<Text>(find.text('日本語')).locale, const Locale('ja'));
      expect(
        tester.widget<Text>(find.text('繁體中文')).locale,
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      );
    });

    testWidgets('chips are buttons that expose which one is selected', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpLanguageSheet(tester, locale: AppLanguage.zhHant.locale);

      for (final language in AppLanguage.values) {
        expect(
          tester.getSemantics(find.text(language.label)),
          matchesSemantics(
            label: language.label,
            isButton: true,
            isSelected: language == AppLanguage.zhHant,
            hasSelectedState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
          reason: language.label,
        );
      }
      semantics.dispose();
    });

    testWidgets('the highlight is the locale the sheet is shown in', (
      tester,
    ) async {
      // No locale given: the English fallback is the active language.
      await pumpLanguageSheet(tester);
      expect(
        (chipShape(tester, 'English') as RoundedRectangleBorder).side.width,
        2,
      );

      // A regional locale of a shipped language still highlights its chip.
      await pumpLanguageSheet(tester, locale: const Locale('ja', 'JP'));
      expect(
        (chipShape(tester, '日本語') as RoundedRectangleBorder).side.width,
        2,
      );
      expect(
        (chipShape(tester, 'English') as RoundedRectangleBorder).side.width,
        1,
      );
    });

    testWidgets('a tap calls back and the highlight follows the new locale', (
      tester,
    ) async {
      final locale = ValueNotifier<Locale>(AppLanguage.en.locale);
      addTearDown(locale.dispose);
      final changes = <AppLanguage>[];
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ValueListenableBuilder<Locale>(
          valueListenable: locale,
          builder: (context, value, _) => MaterialApp(
            locale: value,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: FeedbackSettingsSheet(
                initialPreferences: const FeedbackPreferences(),
                reduceMotion: false,
                // What the app does: switch the locale it runs under.
                onLanguageChanged: (language) {
                  changes.add(language);
                  locale.value = language.locale;
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('日本語'));
      await tester.pump();

      expect(changes, [AppLanguage.ja]);
      expect(
        (chipShape(tester, '日本語') as RoundedRectangleBorder).side.width,
        2,
      );
      expect(
        (chipShape(tester, 'English') as RoundedRectangleBorder).side.width,
        1,
      );

      await tester.tap(find.text('繁體中文'));
      await tester.pump();

      expect(changes, [AppLanguage.ja, AppLanguage.zhHant]);
      expect(
        (chipShape(tester, '繁體中文') as RoundedRectangleBorder).side.width,
        2,
      );
      expect(
        (chipShape(tester, '日本語') as RoundedRectangleBorder).side.width,
        1,
      );
    });

    testWidgets('a tap does not move the highlight until the locale changes', (
      tester,
    ) async {
      final changes = <AppLanguage>[];
      await pumpLanguageSheet(tester, onLanguageChanged: changes.add);

      await tester.tap(find.text('繁體中文'));
      await tester.pump();

      expect(changes, [AppLanguage.zhHant]);
      expect(
        (chipShape(tester, 'English') as RoundedRectangleBorder).side.width,
        2,
      );
      expect(
        (chipShape(tester, '繁體中文') as RoundedRectangleBorder).side.width,
        1,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the sheet does not close or touch the feedback draft', (
      tester,
    ) async {
      await pumpLanguageSheet(tester, onLanguageChanged: (_) {});

      await tester.tap(find.text('日本語'));
      await tester.pump();

      expect(find.byType(FeedbackSettingsSheet), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, 'Music'),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('the whole sheet renders in Japanese under a ja locale', (
      tester,
    ) async {
      await pumpLanguageSheet(tester, locale: const Locale('ja'));

      expect(find.text('言語'), findsOneWidget);
      expect(find.text('効果音'), findsOneWidget);
      expect(find.text('音楽'), findsOneWidget);
      expect(find.text('振動'), findsOneWidget);
      expect(find.text('動きを減らす'), findsOneWidget);
      expect(find.text('端末の設定に従う • オフ'), findsOneWidget);
      expect(find.text('チュートリアルをもう一度'), findsOneWidget);
      expect(find.text('キャンペーンをリセット'), findsOneWidget);
      expect(find.text('完了'), findsOneWidget);
      expect(find.text('Language'), findsNothing);
      // The language names never translate.
      expect(find.text('English'), findsOneWidget);
      expect(find.text('日本語'), findsOneWidget);
      expect(find.text('繁體中文'), findsOneWidget);
    });

    testWidgets('the whole sheet renders in Traditional Chinese', (
      tester,
    ) async {
      await pumpLanguageSheet(tester, locale: AppLanguage.zhHant.locale);

      expect(find.text('語言'), findsOneWidget);
      expect(find.text('音效'), findsOneWidget);
      expect(find.text('減少動態效果'), findsOneWidget);
      expect(find.text('跟隨系統 • 關閉'), findsOneWidget);
      expect(find.text('重玩教學'), findsOneWidget);
      expect(find.text('重置戰役'), findsOneWidget);
      expect(find.text('完成'), findsOneWidget);
    });

    testWidgets('the sheet follows a live locale change while it stays open', (
      tester,
    ) async {
      final locale = ValueNotifier<Locale>(const Locale('en'));
      addTearDown(locale.dispose);
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ValueListenableBuilder<Locale>(
          valueListenable: locale,
          builder: (context, value, _) => MaterialApp(
            locale: value,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Scaffold(
              body: FeedbackSettingsSheet(
                initialPreferences: FeedbackPreferences(),
                reduceMotion: false,
              ),
            ),
          ),
        ),
      );
      expect(
        find.text('Settings'),
        findsNothing,
      ); // OrionTitle is semantics-only
      expect(find.text('Sound Effects'), findsOneWidget);

      locale.value = AppLanguage.zhHant.locale;
      await tester.pump();

      expect(find.text('Sound Effects'), findsNothing);
      expect(find.text('音效'), findsOneWidget);
    });

    testWidgets('English strings stay byte-identical when no delegates exist', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FeedbackSettingsSheet(
              initialPreferences: FeedbackPreferences(),
              reduceMotion: true,
            ),
          ),
        ),
      );

      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Follows system • On'), findsOneWidget);
      expect(find.text('Reset Campaign'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });
  });
}
