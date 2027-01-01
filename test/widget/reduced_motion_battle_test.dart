import 'package:flame/flame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orion/game/components/board_endpoint_component.dart';
import 'package:orion/game/components/snowfall_painter.dart';
import 'package:orion/game/feedback/game_feedback.dart';
import 'package:orion/game/onboarding/first_mission_guide_store.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/ui/feedback_settings_sheet.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/battle_image_files.dart';
import '../support/orion_finders.dart';
import '../support/real_fonts.dart';

Widget _host(ValueChanged<OrionDefenseGame> onGameCreated) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: orionThemeData,
    home: OrionGamePage(
      startOnWorldMap: true,
      firstMissionGuideStore: InMemoryFirstMissionGuideStore(completed: true),
      onGameCreated: onGameCreated,
      gameFeedback: const NoOpGameFeedback(),
    ),
  );
}

Future<void> _expectSettingsReducedMotion(
  WidgetTester tester,
  String status,
) async {
  await tester.tap(findOrionTooltip('Settings'));
  await tester.pumpAndSettle();
  expect(find.text(status), findsOneWidget);
  await tester.ensureVisible(find.text('Done'));
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

/// The snowflake centres the game's last draw pass paints right now.
List<Offset> _snowflakes(OrionDefenseGame game) {
  final canvas = TestRecordingCanvas();
  game.renderTree(canvas);
  return [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawCircle &&
          (call.invocation.positionalArguments[2] as Paint).color.toARGB32() ==
              SnowfallPainter.flakeColor.toARGB32())
        call.invocation.positionalArguments[0] as Offset,
  ];
}

Future<OrionDefenseGame> _mountStage(
  WidgetTester tester, {
  Future<void> Function()? beforeStart,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(loadRealFonts);
  await tester.runAsync(() async {
    for (final name in [
      ...battleImageFiles,
      'characters/haruto/chibi.png',
      'characters/mio/chibi.png',
      'characters/haruto/attack.png',
      'characters/mio/attack.png',
    ]) {
      await Flame.images.load(name);
    }
  });
  OrionArtDescriptor.resetSpriteCache();
  addTearDown(Flame.images.clearCache);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
  });

  OrionDefenseGame? game;
  await tester.pumpWidget(_host((created) => game = created));
  await tester.pumpAndSettle();
  if (beforeStart != null) {
    await beforeStart();
  }
  await openStageBriefingFromMap(tester);
  expect(findOrionTooltip('Start Mission'), findsOneWidget);
  await tester.tap(findOrionTooltip('Start Mission'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  expect(game!.isMounted, isTrue);
  for (var i = 0; i < 5 && game!.boardViewportRect == null; i += 1) {
    await tester.pump();
  }
  return game!;
}

Future<void> _expectReducedMotionBattle(
  WidgetTester tester, {
  required FakeAccessibilityFeatures onlySignal,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue = onlySignal;
  final clear =
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue;
  addTearDown(clear);

  final game = await _mountStage(
    tester,
    beforeStart: () =>
        _expectSettingsReducedMotion(tester, 'Follows system • On'),
  );
  expect(game.reduceMotion, isTrue);
  expect(_snowflakes(game), isEmpty, reason: 'no flakes while reduced');
  final hearth = game.children.whereType<BoardEndpointComponent>().singleWhere(
    (end) => end.endpoint == BoardEndpoint.hearth,
  );
  final base = 3.6 * hearth.cellSize;

  for (final step in const [300, 500]) {
    await tester.pump(Duration(milliseconds: step));
    expect(game.ambientTime, 0);
    expect(hearth.reduceMotion, isTrue);
    expect(hearth.ambientTime, 0);
    expect(hearth.glowRadius, closeTo(base, 1e-9));
    expect(_snowflakes(game), isEmpty);
  }

  clear();
  await tester.pump();
  expect(game.reduceMotion, isFalse);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
  final resumed = game.ambientTime;
  expect(resumed, greaterThan(0));
  expect(hearth.reduceMotion, isFalse);
  expect(hearth.ambientTime, closeTo(resumed, 1e-9));
  expect(
    hearth.glowRadius,
    closeTo(base * BoardEndpointComponent.glowFlicker(resumed), 1e-9),
  );
  final area = Size(game.size.x, game.size.y);
  final flakes = _snowflakes(game);
  expect(flakes, hasLength(60), reason: 'snow resumes with reduced off');
  for (var i = 0; i < flakes.length; i += 1) {
    expect(
      flakes[i],
      SnowfallPainter.snowflakePosition(i, game.ambientTime, area),
    );
  }
  await tester.pump(const Duration(milliseconds: 500));
  expect(game.ambientTime, greaterThan(resumed));
  expect(_snowflakes(game), hasLength(60));
  expect(_snowflakes(game), isNot(flakes));

  // Turning reduced motion back on mid-battle removes every flake again and
  // freezes the ambient clock; turning it off resumes both.
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue = onlySignal;
  await tester.pump();
  expect(game.reduceMotion, isTrue);
  final frozen = game.ambientTime;
  expect(_snowflakes(game), isEmpty);
  await tester.pump(const Duration(milliseconds: 400));
  expect(game.ambientTime, closeTo(frozen, 1e-9));
  expect(_snowflakes(game), isEmpty);

  clear();
  await tester.pump();
  expect(game.reduceMotion, isFalse);
  await tester.pump(const Duration(milliseconds: 300));
  expect(game.ambientTime, greaterThan(frozen));
  expect(_snowflakes(game), hasLength(60));
}

void main() {
  testWidgets('a deferred sync re-reads accessibility flags after the frame', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const on = FakeAccessibilityFeatures(reduceMotion: true);
    const off = FakeAccessibilityFeatures();
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = on;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);

    // Inserting the page from this builder mounts it during the persistent-
    // callback phase; the callback registered here then runs before the page's
    // own deferred sync.
    final insertPage = ValueNotifier(false);
    addTearDown(insertPage.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder<bool>(
        valueListenable: insertPage,
        builder: (context, inserted, _) {
          if (!inserted) return const SizedBox.shrink();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            dispatcher.accessibilityFeaturesTestValue = off;
          });
          return _host((_) {});
        },
      ),
    );
    insertPage.value = true;
    await tester.pump();
    await tester.pumpAndSettle();

    await _expectSettingsReducedMotion(tester, 'Follows system • Off');
  });

  testWidgets('iOS reduce motion: page flag, steady Hearth glow, resume', (
    tester,
  ) async {
    await _expectReducedMotionBattle(
      tester,
      onlySignal: const FakeAccessibilityFeatures(reduceMotion: true),
    );
  });

  testWidgets('disable animations: page flag, steady Hearth glow, resume', (
    tester,
  ) async {
    await _expectReducedMotionBattle(
      tester,
      onlySignal: const FakeAccessibilityFeatures(disableAnimations: true),
    );
  });

  testWidgets('an open Settings sheet follows each signal live', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const off = FakeAccessibilityFeatures();
    const iosOn = FakeAccessibilityFeatures(reduceMotion: true);
    const androidOn = FakeAccessibilityFeatures(disableAnimations: true);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue = off;
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );

    await _mountStage(tester);
    // The stage view has no Settings entry: return to the patrol map after
    // creating the battle, then open Settings once and leave it open.
    await tester.tap(find.byKey(const ValueKey('world-map-action')));
    await tester.pumpAndSettle();
    await tester.tap(findOrionTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.byType(FeedbackSettingsSheet), findsOneWidget);
    expect(find.text('Follows system • Off'), findsOneWidget);

    for (final on in const [iosOn, androidOn]) {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue = on;
      await tester.pump();
      await tester.pump();
      expect(find.byType(FeedbackSettingsSheet), findsOneWidget);
      expect(find.text('Follows system • On'), findsOneWidget);

      tester.binding.platformDispatcher.accessibilityFeaturesTestValue = off;
      await tester.pump();
      await tester.pump();
      expect(find.byType(FeedbackSettingsSheet), findsOneWidget);
      expect(find.text('Follows system • Off'), findsOneWidget);
    }
  });
}
