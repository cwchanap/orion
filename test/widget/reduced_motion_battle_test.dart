import 'package:flame/flame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orion/game/components/board_endpoint_component.dart';
import 'package:orion/game/feedback/game_feedback.dart';
import 'package:orion/game/onboarding/first_mission_guide_store.dart';
import 'package:orion/game/orion_defense_game.dart';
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
  await tester.pump(const Duration(milliseconds: 500));
  expect(game.ambientTime, greaterThan(resumed));
}

void main() {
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
}
