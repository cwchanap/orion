import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/orion_finders.dart';
import 'package:orion/game/feedback/feedback_preferences.dart';
import 'package:orion/game/ui/feedback_settings_sheet.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_surface.dart';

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
    expect(text, resetCampaignWarning);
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
    await tester.tap(find.widgetWithText(SwitchListTile, 'Music'));
    await tester.pump();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(popped, isNull);
    expect(tester.takeException(), isNull);
  });
}
