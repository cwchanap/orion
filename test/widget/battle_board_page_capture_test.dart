import 'dart:async';
import 'dart:io';

import 'package:flame/flame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orion/game/components/board_endpoint_component.dart';
import 'package:orion/game/feedback/game_feedback.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/onboarding/first_mission_guide_store.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/battle_image_files.dart';
import '../support/orion_finders.dart';
import '../support/reactor_rim_visual_capture.dart';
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

Future<void> _pumpUntilDecoded(
  WidgetTester tester,
  Finder finder,
  String reason,
) async {
  bool decoded() {
    final images = tester.widgetList<RawImage>(finder);
    return images.isNotEmpty && images.every((image) => image.image != null);
  }

  for (var attempt = 0; attempt < 40; attempt += 1) {
    if (decoded()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  if (!decoded()) {
    fail('$reason (RawImage.image stayed null after the decode wait)');
  }
}

Future<void> _waitForHalos(WidgetTester tester, OrionDefenseGame game) async {
  game.processLifecycleEvents();
  final ends = game.children.whereType<BoardEndpointComponent>().toList();
  for (final end in ends) {
    unawaited(end.ensureHalo());
  }
  for (
    var attempt = 0;
    attempt < 100 && ends.any((end) => !end.hasHalo);
    attempt += 1
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  expect(ends, isNotEmpty);
  for (final end in ends) {
    expect(
      end.hasHalo,
      isTrue,
      reason: '${end.endpoint.name} halo did not bake',
    );
  }
  await tester.pump();
}

/// Ember Road with the real HUD and dock, at both reviewed sizes, in build
/// and during a wave. With `ORION_CAPTURE_DIR` set the running page is written
/// as a PNG for the visual check against the mockups.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final size in const [Size(390, 844), Size(320, 568)]) {
    testWidgets(
      'capture Ember Road with the real HUD and dock ${size.width.toInt()} wide',
      (tester) async {
        if (Platform.environment['ORION_CAPTURE_DIR']?.isNotEmpty != true) {
          return;
        }
        final width = size.width.toInt();
        tester.view.physicalSize = size;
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

        final boundaryKey = GlobalKey();
        OrionDefenseGame? created;
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _host((game) => created = game),
          ),
        );
        await tester.pumpAndSettle();
        await openStageBriefingFromMap(tester);
        expect(findOrionTooltip('Start Mission'), findsOneWidget);
        await tester.tap(findOrionTooltip('Start Mission'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        final game = created!;
        expect(game.isMounted, isTrue);
        expect(game.snapshot.stageId, 'outpost-alpha');
        for (var i = 0; i < 10 && game.boardViewportRect == null; i += 1) {
          await tester.pump();
        }
        expect(game.boardViewportRect, isNotNull);

        // The dock cards paint blank boxes until their avatars decode.
        for (final member in game.snapshot.squad) {
          await _pumpUntilDecoded(
            tester,
            find.descendant(
              of: find.byKey(ValueKey('tower-card-${member.name}')),
              matching: find.byType(RawImage),
            ),
            'the dock avatar for ${member.name} did not decode',
          );
        }
        await _waitForHalos(tester, game);
        await tester.runAsync(
          () => captureReactorRimFixture(
            boundaryKey,
            'page-outpost-alpha-$width-build.png',
            pixelRatio: 2,
          ),
        );

        game.startWave();
        for (var i = 0; i < 85; i += 1) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(game.snapshot.phase, GamePhase.wave);
        await _waitForHalos(tester, game);
        await tester.runAsync(
          () => captureReactorRimFixture(
            boundaryKey,
            'page-outpost-alpha-$width-wave.png',
            pixelRatio: 2,
          ),
        );
      },
    );
  }
}
