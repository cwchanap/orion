import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/command_toast.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

Widget toastHost(
  String? feedback, {
  FeedbackTone tone = FeedbackTone.neutral,
  int revision = 0,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Semantics(
        label: 'toast-host-$revision',
        child: CommandToast(
          key: const ValueKey('test-command-toast'),
          feedback: feedback,
          tone: tone,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('toast stays latched through null and exits only on its timer', (
    tester,
  ) async {
    await tester.pumpWidget(toastHost('Not enough gold.'));

    expect(find.text('Not enough gold.'), findsOneWidget);
    await tester.pumpWidget(toastHost(null, revision: 1));
    expect(find.text('Not enough gold.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2399));
    expect(find.text('Not enough gold.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 140));
    expect(find.text('Not enough gold.'), findsNothing);
  });

  testWidgets(
    'null rearms the same text and different text restarts the timer',
    (tester) async {
      await tester.pumpWidget(toastHost('First'));
      await tester.pump(const Duration(seconds: 1));

      await tester.pumpWidget(toastHost('Second', revision: 1));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.text('Second'), findsOneWidget);

      await tester.pumpWidget(toastHost(null, revision: 2));
      await tester.pumpWidget(toastHost('Second', revision: 3));
      await tester.pump(const Duration(milliseconds: 2399));
      expect(find.text('Second'), findsOneWidget);
    },
  );

  testWidgets('duplicate input restarts the timer and re-shows the toast', (
    tester,
  ) async {
    await tester.pumpWidget(toastHost('Hold'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(toastHost('Hold', revision: 1));
    await tester.pump(const Duration(milliseconds: 2399));
    expect(find.text('Hold'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 140));
    expect(find.text('Hold'), findsNothing);
  });

  testWidgets('a repeated identical message re-shows after expiry', (
    tester,
  ) async {
    await tester.pumpWidget(toastHost('Not enough gold.'));
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pump(const Duration(milliseconds: 140));
    expect(find.text('Not enough gold.'), findsNothing);

    await tester.pumpWidget(toastHost('Not enough gold.', revision: 1));
    expect(find.text('Not enough gold.'), findsOneWidget);
  });

  testWidgets('a shorter visibleDuration reschedules the live toast', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Semantics(
          label: 'toast-host',
          child: CommandToast(
            key: const ValueKey('test-command-toast'),
            feedback: 'Hold',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    await tester.pumpWidget(
      MaterialApp(
        home: Semantics(
          label: 'toast-host',
          child: CommandToast(
            key: const ValueKey('test-command-toast'),
            feedback: 'Hold',
            visibleDuration: const Duration(milliseconds: 1200),
          ),
        ),
      ),
    );
    // Same message, new duration: the timer restarts on the 1.2s schedule.
    await tester.pump(const Duration(milliseconds: 1199));
    expect(find.text('Hold'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 140));
    expect(find.text('Hold'), findsNothing);
  });

  testWidgets(
    'expired copy does not reappear when a replacement arrives during exit',
    (tester) async {
      await tester.pumpWidget(toastHost('Expired'));
      await tester.pump(const Duration(milliseconds: 2399));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 70));

      await tester.pumpWidget(toastHost('Replacement', revision: 1));

      expect(find.text('Expired'), findsNothing);
      expect(find.text('Replacement'), findsOneWidget);
    },
  );

  testWidgets('different feedback replaces the latched copy', (tester) async {
    await tester.pumpWidget(toastHost('First'));
    await tester.pumpWidget(toastHost('Second', revision: 1));

    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('active timer is canceled when the toast is disposed', (
    tester,
  ) async {
    await tester.pumpWidget(toastHost('Dispose me'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));

    expect(tester.takeException(), isNull);
  });

  testWidgets('toast message is exposed as a live-region semantics node', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(toastHost('Not enough gold.'));

      final data = tester
          .getSemantics(find.text('Not enough gold.'))
          .getSemanticsData();
      expect(data.flagsCollection.isLiveRegion, isTrue);
      expect(data.label, 'Not enough gold.');
    } finally {
      handle.dispose();
    }
  });

  testWidgets('the raised tone picks the text color, whatever the wording', (
    tester,
  ) async {
    final cases = <({String feedback, FeedbackTone tone, Color color})>[
      (
        feedback: 'Wave failed.',
        tone: FeedbackTone.danger,
        color: OrionUiTheme.dark.dangerRed,
      ),
      (
        feedback: 'Could not save campaign progress.',
        tone: FeedbackTone.danger,
        color: OrionUiTheme.dark.dangerRed,
      ),
      (
        feedback: 'Not enough gold.',
        tone: FeedbackTone.warning,
        color: OrionUiTheme.dark.warningOrange,
      ),
      (
        feedback: 'Wave cannot start right now.',
        tone: FeedbackTone.warning,
        color: OrionUiTheme.dark.warningOrange,
      ),
      (
        feedback: 'Tower placed.',
        tone: FeedbackTone.neutral,
        color: OrionUiTheme.dark.systemCyan,
      ),
      // Wording never decides: danger-sounding copy raised neutral stays
      // neutral, which is what keeps the toast right in every language.
      (
        feedback: 'Could not do that.',
        tone: FeedbackTone.neutral,
        color: OrionUiTheme.dark.systemCyan,
      ),
      (
        feedback: '足りません',
        tone: FeedbackTone.warning,
        color: OrionUiTheme.dark.warningOrange,
      ),
    ];

    for (final testCase in cases) {
      await tester.pumpWidget(
        toastHost(testCase.feedback, tone: testCase.tone),
      );
      // The toast's chrome is a fixed emphasized tier now (no per-instance
      // border tint); tone still reaches the player through the message's
      // text color.
      final text = tester.widget<Text>(find.text(testCase.feedback));
      expect(text.style?.color, testCase.color, reason: testCase.feedback);
    }
  });

  testWidgets('a new message takes its own tone, not the previous one', (
    tester,
  ) async {
    await tester.pumpWidget(toastHost('Oops', tone: FeedbackTone.danger));
    expect(
      tester.widget<Text>(find.text('Oops')).style?.color,
      OrionUiTheme.dark.dangerRed,
    );

    await tester.pumpWidget(toastHost('Fine', revision: 1));
    expect(
      tester.widget<Text>(find.text('Fine')).style?.color,
      OrionUiTheme.dark.systemCyan,
    );
  });

  testWidgets('feedback text is limited to two lines', (tester) async {
    const feedback =
        'This is a deliberately long mission feedback message that should remain readable.';
    await tester.pumpWidget(toastHost(feedback));

    final text = tester.widget<Text>(find.text(feedback));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('toast width is capped to viewport minus 32dp', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const feedback =
        'This deliberately long feedback copy must wrap within the safe portrait viewport width.';
    await tester.pumpWidget(toastHost(feedback));

    final frameRect = tester.getRect(
      find.byKey(const ValueKey('command-toast')),
    );
    expect(frameRect.width, lessThanOrEqualTo(328));
  });

  testWidgets('toast chrome stays on the shared floating surface', (
    tester,
  ) async {
    await tester.pumpWidget(toastHost('Not enough gold.'));
    final surface = find.ancestor(
      of: find.text('Not enough gold.'),
      matching: find.byType(OrionSurface),
    );
    expect(surface, findsOneWidget);
    expect(
      tester.widget<OrionSurface>(surface).role,
      OrionSurfaceRole.floating,
    );
  });

  testWidgets('reduced motion removes toast transitions', (tester) async {
    await tester.pumpWidget(
      toastHost('Reduced motion', disableAnimations: true),
    );

    final switcher = tester.widget<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    );
    expect(switcher.duration, Duration.zero);
    expect(switcher.reverseDuration, Duration.zero);
  });
}
