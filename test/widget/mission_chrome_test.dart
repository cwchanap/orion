import 'package:flame/flame.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/assets/game_tower_variety_sheet.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/acquired_run_module_control.dart';
import 'package:orion/game/ui/mission_chrome.dart';
import 'package:orion/game/ui/mission_command_dock.dart';
import 'package:orion/game/ui/mission_command_hud.dart';
import 'package:orion/game/ui/next_wave_scanner.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

import '../support/orion_finders.dart';
import '../support/command_deck_fixtures.dart';
import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/l10n/app_localizations.dart';

const _productViewport = Size(390, 844);

Widget chromeHost(
  GameSnapshot snapshot, {
  VoidCallback? onBackgroundTap,
  VoidCallback? onWorldMap,
  TextScaler textScaler = TextScaler.noScaling,
  Color? backgroundColor,
  ValueChanged<TowerPlacementPreviewEvent>? onPlacementPreviewEvent,
  ValueChanged<Rect>? onBoardViewportChanged,
  Offset? towerAnchor,
  VoidCallback? onInspectTower,
  VoidCallback? onUpgrade,
  VoidCallback? onLevelUp,
  VoidCallback? onSell,
  ValueChanged<TowerTargetingMode>? onTargetingChanged,
  Listenable? cameraListenable,
  bool Function()? isBoardZoomed,
  VoidCallback? onResetBoardCamera,
  Offset? Function()? selectedTowerAnchor,
  bool hideToast = false,
  Locale? locale,
}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: locale == null ? null : appLocalizationsDelegates,
    supportedLocales: locale == null
        ? const [Locale('en')]
        : AppLocalizations.supportedLocales,
    // The product app hides this banner; a fixture host must too, or the
    // parity evidence carries a stripe the shipped game never shows.
    debugShowCheckedModeBanner: false,
    // The app's real theme: Material components (the pacing segments, the
    // auto-start chip) take their face from it. Without it they render in
    // Roboto, which is narrower than ChakraPetch — and a wrap guard that
    // measures the wrong face cannot see a wrap.
    theme: orionThemeData,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: child!,
    ),
    home: Scaffold(
      backgroundColor: backgroundColor,
      body: Stack(
        children: [
          // Tappable stand-in for the board beneath the chrome.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBackgroundTap,
            ),
          ),
          Positioned.fill(
            child: MissionChrome(
              snapshot: snapshot,
              onBoardTapIntercept: (_) => false,
              onWorldMap: onWorldMap ?? () {},
              onStartWave: () {},
              onTogglePause: () {},
              onSpeedSelected: (_) {},
              onToggleAutoStart: () {},
              onPlaceTower: (_) {},
              onUpgrade: onUpgrade ?? () {},
              onLevelUp: onLevelUp,
              onTargetingChanged: onTargetingChanged ?? (_) {},
              onSell: onSell ?? () {},
              towerAnchor: towerAnchor,
              cameraListenable: cameraListenable,
              isBoardZoomed: isBoardZoomed,
              onResetBoardCamera: onResetBoardCamera,
              selectedTowerAnchor: selectedTowerAnchor,
              hideToast: hideToast,
              onInspectTower: onInspectTower,
              onPlacementPreviewEvent: onPlacementPreviewEvent,
              onBoardViewportChanged: onBoardViewportChanged,
            ),
          ),
        ],
      ),
    ),
  );
}

void _expectWithinViewport(WidgetTester tester, Finder finder, Size viewport) {
  final rect = tester.getRect(finder);
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(viewport.width));
  expect(rect.bottom, lessThanOrEqualTo(viewport.height));
}

void _expectIdlePacingAbsent(WidgetTester tester) {
  // A selection replaces the idle dock entirely: no pacing, no reactor.
  expect(findOrionTooltip('Pause'), findsNothing);
  expect(findOrionTooltip('Resume'), findsNothing);
  expect(findOrionTooltip('Game speed'), findsNothing);
  expect(findOrionTooltip('Auto-start waves'), findsNothing);
  expect(findOrionTooltip('Start Wave'), findsNothing);
}

void main() {
  testWidgets(
    'dock preview events pass through chrome; board taps recover after drag',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final events = <TowerPlacementPreviewEvent>[];
      var backgroundTaps = 0;
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(selectedCell: const GridPosition(1, 1)),
          onBackgroundTap: () => backgroundTaps++,
          onPlacementPreviewEvent: events.add,
        ),
      );
      await tester.pump();

      // One long-press drag passes its begin/update/commit family through
      // MissionChrome untouched.
      final start = tester.getCenter(
        find.byKey(const ValueKey('tower-card-haruto')),
      );
      final gesture = await tester.startGesture(start);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      expect(events, hasLength(1));
      expect(events.single, isA<TowerPlacementPreviewBegin>());

      await gesture.moveBy(const Offset(40, -120));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(events.last, isA<TowerPlacementPreviewCommit>());
      expect(
        (events.last as TowerPlacementPreviewCommit).globalPosition,
        start + const Offset(40, -120),
      );

      // The ended drag leaves no arena winner behind: normal board taps pass.
      await tester.tapAt(
        Offset(_productViewport.width / 2, _productViewport.height / 2),
      );
      await tester.pump();
      expect(backgroundTaps, 1);
    },
  );

  testWidgets('capture scene 1a band close-up', (tester) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // A close-up of the two chrome bands on a flat ground, for reading the
    // band layout without board art behind it. Scene 1a's own fixture is
    // captured from the real game page in test/widget_test.dart -- chrome
    // over a live board is what the artboard actually shows.
    await loadRealFonts();
    // The memo can hold a pending future from an earlier cold-cache test
    // in this process; clear it so this fixture's warmed cache is used.
    OrionArtDescriptor.resetSpriteCache();
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: chromeHost(
          commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
          // The scene's ground is the board's hull black; the chrome bands
          // are the parity subject, the dark ground keeps the fixture
          // readable against the mock.
          backgroundColor: OrionUiTheme.dark.hullBlack,
        ),
      ),
    );
    await tester.pump();

    // No-op unless ORION_CAPTURE_DIR is set. runAsync: PNG encoding is
    // real async engine work and deadlocks the FakeAsync zone otherwise.
    await tester.runAsync(
      () => captureReactorRimFixture(boundaryKey, 'fixture-1a-band.png'),
    );
  });

  for (final viewSize in [const Size(390, 844), const Size(360, 640)]) {
    testWidgets('capture boss-intel evidence fixture $viewSize', (
      tester,
    ) async {
      tester.view.physicalSize = viewSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await loadRealFonts();
      OrionArtDescriptor.resetSpriteCache();
      await tester.runAsync(() async {
        await Flame.images.load(GameSpriteSheet.fileName);
        await Flame.images.load(GameTowerVarietySheet.fileName);
        await Flame.images.load('orion_boss_sheet.png');
      });
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: chromeHost(
            commandDeckSnapshot(
              waveNumber: 8,
              wavesCleared: 7,
              nextWavePreview: commandDeckPreview(
                waveNumber: 8,
                groups: [
                  WavePreviewGroup(
                    enemyCount: 18,
                    archetype: EnemyArchetype.swarmDrone,
                    traits: {EnemyTrait.swarm},
                  ),
                  WavePreviewGroup(
                    enemyCount: 1,
                    traits: {
                      EnemyTrait.armored,
                      EnemyTrait.shielded,
                      EnemyTrait.heavy,
                    },
                    boss: GameBalance.relayBreaker,
                  ),
                ],
              ),
            ),
            backgroundColor: OrionUiTheme.dark.hullBlack,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();
      expect(find.textContaining('BOSS'), findsWidgets);
      await tester.runAsync(
        () => warmSceneImages(tester.element(find.byType(WaveScannerScene)), [
          'reactor_rim_ui/backdrops/command-center.png',
        ]),
      );
      await tester.pump();

      final suffix = viewSize.height < 700 ? '-compact' : '';
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'fixture-boss-intel$suffix.png',
        ),
      );
      for (final finder in [
        find.bySemanticsLabel('Gatebreaker'),
        find.textContaining('BOSS'),
      ]) {
        final rect = tester.getRect(finder.first);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(viewSize.width));
        expect(rect.bottom, lessThanOrEqualTo(viewSize.height));
      }
    });
  }

  testWidgets('compact expanded scanner lets the last counters scroll clear of '
      'START WAVE', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadRealFonts();
    OrionArtDescriptor.resetSpriteCache();
    await tester.runAsync(() async {
      await Flame.images.load(GameSpriteSheet.fileName);
      await Flame.images.load(GameTowerVarietySheet.fileName);
      await Flame.images.load('orion_boss_sheet.png');
    });

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          waveNumber: 8,
          wavesCleared: 7,
          squad: const [
            Character.haruto,
            Character.elena,
            Character.kaito,
            Character.ren,
          ],
          stageModifiers: const [StageModifier.reinforcedArmor],
          nextWavePreview: commandDeckPreview(
            waveNumber: 8,
            groups: [
              WavePreviewGroup(
                enemyCount: 18,
                archetype: EnemyArchetype.swarmDrone,
                traits: {EnemyTrait.swarm},
              ),
              WavePreviewGroup(
                enemyCount: 1,
                traits: {
                  EnemyTrait.armored,
                  EnemyTrait.shielded,
                  EnemyTrait.heavy,
                },
                boss: GameBalance.relayBreaker,
              ),
            ],
            recommendedTowerTypes: const [
              TowerType.laser,
              TowerType.railgun,
              TowerType.ionChain,
              TowerType.gravityWell,
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    expect(find.byType(WaveScannerScene), findsOneWidget);

    final verticalScroll = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.vertical,
    );
    final scrollState = tester.state<ScrollableState>(
      find.descendant(
        of: verticalScroll,
        matching: find.byWidgetPredicate(
          (widget) => widget is Scrollable && widget.axis == Axis.vertical,
        ),
      ),
    );
    scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
    await tester.pump();
    final cta = tester.getRect(find.text('START WAVE'));
    final lastChip = tester.getRect(find.text('Reinforced Plating'));
    // Recommended counters render as squad members: Ren carries the
    // gravity-well style and sits last in squad order.
    final lastCounter = tester.getRect(find.text('Ren'));
    expect(
      lastChip.bottom,
      lessThanOrEqualTo(cta.top),
      reason:
          'the last scrollable row must clear the START WAVE CTA; '
          'a card left half-hidden is unreadable intel',
    );
    expect(
      lastCounter.bottom,
      lessThanOrEqualTo(cta.top),
      reason:
          'the last recommended counter must scroll fully clear of '
          'the START WAVE CTA at compact height',
    );
    expect(
      lastCounter.bottom,
      greaterThanOrEqualTo(cta.top - 140),
      reason:
          'clearance should be tight: if the counter now sits far '
          'above the CTA the scroll overshot and hid content',
    );
  });

  for (final scale in [2.0, 3.0]) {
    testWidgets(
      'compact build controls keep Start readable at ${scale}x text',
      (tester) async {
        await loadRealFonts(withMaterialIcons: false);
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          chromeHost(
            commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
            textScaler: TextScaler.linear(scale),
          ),
        );
        await tester.pumpAndSettle();
        final label = tester.renderObject<RenderParagraph>(find.text('START'));
        expect(
          label.getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 5),
          ),
          hasLength(1),
        );
        expect(label.didExceedMaxLines, isFalse);
        final start = tester.getRect(findOrionTooltip('Start Wave'));
        expect(
          start.contains(tester.getRect(find.text('START')).topLeft),
          isTrue,
        );
        expect(
          start.contains(tester.getRect(find.text('START')).bottomRight),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final (size, scale) in [
    (const Size(320, 568), 1.2),
    (const Size(320, 568), 1.3),
    (const Size(360, 640), 1.2),
    (const Size(360, 640), 1.3),
    (const Size(390, 844), 1.2),
    (const Size(390, 844), 1.3),
  ]) {
    testWidgets('Start label stays on one line at $size and ${scale}x', (
      tester,
    ) async {
      await loadRealFonts();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
          textScaler: TextScaler.linear(scale),
        ),
      );
      await tester.pumpAndSettle();

      final label = tester.renderObject<RenderParagraph>(find.text('START'));
      expect(
        label.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 5),
        ),
        hasLength(1),
      );
      expect(label.didExceedMaxLines, isFalse);
      final action = tester.getRect(findOrionTooltip('Start Wave'));
      final labelRect = tester.getRect(find.text('START'));
      expect(action.contains(labelRect.topLeft), isTrue);
      expect(action.contains(labelRect.bottomRight), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('narrow build dock shows the incoming total', (tester) async {
    await loadRealFonts();
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final preview = commandDeckPreview(
      groups: [
        WavePreviewGroup(
          enemyCount: 8,
          archetype: EnemyArchetype.basicDrone,
          traits: const {},
        ),
        WavePreviewGroup(
          enemyCount: 8,
          archetype: EnemyArchetype.shieldedDrone,
          traits: const {},
        ),
        WavePreviewGroup(
          enemyCount: 12,
          archetype: EnemyArchetype.swarmDrone,
          traits: const {},
        ),
      ],
    );
    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(nextWavePreview: preview)),
    );
    await tester.pumpAndSettle();

    final summary = find.byKey(const ValueKey('incoming-wave-summary'));
    expect(summary, findsOneWidget);
    expect(
      find.descendant(of: summary, matching: find.text('28')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('FOES')),
      findsOneWidget,
    );
    _expectWithinViewport(tester, summary, const Size(320, 568));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'incoming total stays readable at 360 without shrinking the board',
    (tester) async {
      await loadRealFonts();
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final preview = commandDeckPreview(
        groups: [
          WavePreviewGroup(
            enemyCount: 8,
            archetype: EnemyArchetype.basicDrone,
            traits: const {},
          ),
          WavePreviewGroup(
            enemyCount: 8,
            archetype: EnemyArchetype.shieldedDrone,
            traits: const {},
          ),
          WavePreviewGroup(
            enemyCount: 12,
            archetype: EnemyArchetype.swarmDrone,
            traits: const {},
          ),
        ],
        traits: EnemyTrait.values.toSet(),
      );
      Rect? board;
      Future<double> show(double width) async {
        tester.view.physicalSize = Size(width, 640);
        await tester.pumpWidget(
          chromeHost(
            commandDeckSnapshot(nextWavePreview: preview),
            onBoardViewportChanged: (value) => board = value,
          ),
        );
        await tester.pumpAndSettle();
        final summary = find.byKey(const ValueKey('incoming-wave-summary'));
        final label = find.descendant(of: summary, matching: find.text('FOES'));
        expect(
          find.descendant(of: summary, matching: find.text('28')),
          findsOneWidget,
        );
        return tester.getRect(label).height;
      }

      final baseline = await show(320);
      final compact = await show(360);
      expect(compact, greaterThanOrEqualTo(baseline * .95));
      expect(board!.height, greaterThanOrEqualTo(330));
      final summary = find.byKey(const ValueKey('incoming-wave-summary'));
      final beforeScroll = tester.getRect(summary);
      final composition = find.byKey(
        ValueKey('incoming-composition-${preview.waveNumber}'),
      );
      final scroll = find.descendant(
        of: composition,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scroll).position;
      expect(position.maxScrollExtent, greaterThan(0));
      await tester.drag(scroll, const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
      expect(
        tester.getRect(summary).left,
        closeTo(beforeScroll.left, 0.1),
        reason: 'The total must stay visible while composition is scrolled.',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('foundry boss wave shows its composition before scanning', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stage = OrionCampaign.stageById('asteroid-foundry');
    final wave = stage.waves.last;
    final preview = GameBalance.wavePreview(
      wave: wave,
      waveNumber: stage.waves.length,
      missionWaveTotal: stage.waves.length,
      unlockedTowerTypes: TowerType.values,
      effectiveClearBonus: wave.clearBonus,
    );
    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(nextWavePreview: preview)),
    );
    await tester.pumpAndSettle();

    expect(find.text('BOSS'), findsOneWidget);
    expect(find.text('SCRAP-PLATED'), findsOneWidget);
    expect(find.text('x1'), findsOneWidget);
    expect(find.text('x7'), findsNWidgets(2));
    for (final finder in [
      find.text('BOSS'),
      find.text('SCRAP-PLATED'),
      find.text('x1'),
      find.text('x7').first,
      find.text('x7').at(1),
    ]) {
      final rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
    }
  });

  testWidgets(
    'narrow large-text boss preview shows a group and a spaced trait',
    (tester) async {
      await loadRealFonts(withMaterialIcons: false);
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stage = OrionCampaign.stageById('asteroid-foundry');
      final wave = stage.waves.last;
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: stage.waves.length,
        missionWaveTotal: stage.waves.length,
        unlockedTowerTypes: TowerType.values,
        effectiveClearBonus: wave.clearBonus,
      );
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(nextWavePreview: preview),
          textScaler: const TextScaler.linear(3),
        ),
      );
      await tester.pumpAndSettle();
      final intel = find.byKey(
        ValueKey('incoming-composition-${preview.waveNumber}'),
      );
      final scroll = find.descendant(
        of: intel,
        matching: find.byType(Scrollable),
      );
      final viewport = tester.getRect(scroll);
      bool isVisible(Finder finder) {
        final rect = tester.getRect(finder);
        return rect.left >= viewport.left &&
            rect.right <= viewport.right &&
            rect.top >= viewport.top &&
            rect.bottom <= viewport.bottom;
      }

      final group = find.descendant(of: intel, matching: find.text('x7')).first;
      final boss = find.descendant(of: intel, matching: find.text('BOSS'));
      final visibleTraits = preview.traits
          .map(
            (trait) => find.descendant(
              of: intel,
              matching: find.text(trait.label(englishL10n).toUpperCase()),
            ),
          )
          .where(isVisible)
          .toList();
      expect(isVisible(group), isTrue, reason: 'a group must be visible first');
      expect(isVisible(boss), isTrue);
      expect(visibleTraits, isNotEmpty);
      final labels = [tester.getRect(boss), tester.getRect(visibleTraits.first)]
        ..sort((a, b) => a.left.compareTo(b.left));
      expect(
        labels.last.left - labels.first.right,
        greaterThanOrEqualTo(8),
        reason: 'adjacent orange labels must not read as one word',
      );
      final laterTrait = preview.traits
          .map(
            (trait) => find.descendant(
              of: intel,
              matching: find.text(trait.label(englishL10n).toUpperCase()),
            ),
          )
          .firstWhere((finder) => !isVisible(finder));
      expect(
        tester.getRect(laterTrait).top -
            tester.getRect(visibleTraits.first).bottom,
        greaterThanOrEqualTo(8),
        reason: 'wrapped traits need a visible line gap',
      );
      await tester.ensureVisible(find.text('x1'));
      await tester.pumpAndSettle();
      expect(isVisible(find.text('x1')), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('active wave keeps the hostiles label readable at 3x', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          phase: GamePhase.wave,
          waveHostilesTotal: 47,
          waveHostilesRemaining: 47,
          waveClearBonus: 40,
        ),
        textScaler: const TextScaler.linear(3),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text('47 hostiles left');
    expect(label, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(label);
    expect(paragraph.didExceedMaxLines, isFalse);
    for (final word in ['47', 'hostiles', 'left']) {
      final start = '47 hostiles left'.indexOf(word);
      expect(
        paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + word.length),
        ),
        hasLength(1),
        reason: '$word must remain readable',
      );
    }
  });

  testWidgets('long normal-text wave shows a group before scrolling', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stage = OrionCampaign.stageById('outpost-alpha');
    final wave = stage.waves.last;
    final preview = GameBalance.wavePreview(
      wave: wave,
      waveNumber: stage.waves.length,
      missionWaveTotal: stage.waves.length,
      unlockedTowerTypes: TowerType.values,
      effectiveClearBonus: wave.clearBonus,
    );
    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(nextWavePreview: preview)),
    );
    await tester.pumpAndSettle();
    final intel = find.byKey(
      ValueKey('incoming-composition-${preview.waveNumber}'),
    );
    final scrollable = find.descendant(
      of: intel,
      matching: find.byType(Scrollable),
    );
    final firstGroup = find
        .descendant(
          of: intel,
          matching: find.text('x${preview.groups.first.enemyCount}'),
        )
        .first;
    final bounds = tester.getRect(firstGroup);
    final viewport = tester.getRect(scrollable);
    expect(bounds.left, greaterThanOrEqualTo(viewport.left));
    expect(bounds.right, lessThanOrEqualTo(viewport.right));
  });

  for (final scale in [1.0, 3.0]) {
    testWidgets('long wave exposes a trait at ${scale}x text', (tester) async {
      await loadRealFonts(withMaterialIcons: false);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stage = OrionCampaign.stageById('outpost-alpha');
      final wave = stage.waves.last;
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: stage.waves.length,
        missionWaveTotal: stage.waves.length,
        unlockedTowerTypes: TowerType.values,
        effectiveClearBonus: wave.clearBonus,
      );
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(nextWavePreview: preview),
          textScaler: TextScaler.linear(scale),
        ),
      );
      await tester.pumpAndSettle();
      final intel = find.byKey(
        ValueKey('incoming-composition-${preview.waveNumber}'),
      );
      final scroll = find.descendant(
        of: intel,
        matching: find.byType(Scrollable),
      );
      final viewport = tester.getRect(scroll);
      final visibleTraits = preview.traits.where((trait) {
        final label = find.descendant(
          of: intel,
          matching: find.text(trait.label(englishL10n).toUpperCase()),
        );
        final bounds = tester.getRect(label);
        return bounds.left >= viewport.left &&
            bounds.right <= viewport.right &&
            bounds.top >= viewport.top &&
            bounds.bottom <= viewport.bottom;
      });
      expect(visibleTraits, isNotEmpty);
    });
  }

  testWidgets('short boss wave preserves large-text board space', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stage = OrionCampaign.stageById('asteroid-foundry');
    final wave = stage.waves.last;
    final preview = GameBalance.wavePreview(
      wave: wave,
      waveNumber: stage.waves.length,
      missionWaveTotal: stage.waves.length,
      unlockedTowerTypes: TowerType.values,
      effectiveClearBonus: wave.clearBonus,
    );
    Rect? board;
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: preview),
        textScaler: const TextScaler.linear(3),
        onBoardViewportChanged: (rect) => board = rect,
      ),
    );
    await tester.pumpAndSettle();
    expect(board, isNotNull);
    // The compact squad rail is text-measured: at 3x each card must fit a
    // 43px name line plus a 43px "ON FIELD" line, so the rail is ~96px and
    // the board keeps ~248px of the 640px viewport.
    expect(board!.height, greaterThan(240));
  });

  testWidgets('narrow large-text board stays stable when the wave starts', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Rect? board;
    final preview = commandDeckPreview();
    Future<void> pump(GameSnapshot snapshot) async {
      await tester.pumpWidget(
        chromeHost(
          snapshot,
          textScaler: const TextScaler.linear(3),
          onBoardViewportChanged: (rect) => board = rect,
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(commandDeckSnapshot(nextWavePreview: preview));
    final buildBoard = board!;
    await pump(
      commandDeckSnapshot(
        phase: GamePhase.wave,
        waveHostilesTotal: 8,
        waveHostilesRemaining: 8,
        waveClearBonus: 30,
      ),
    );
    expect(board, buildBoard, reason: 'the grid must not jump mid-mission');
    expect(board!.height, greaterThanOrEqualTo(180));
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 1.15]) {
    testWidgets(
      'narrow board stays stable with four-digit credits at ${scale}x',
      (tester) async {
        await loadRealFonts();
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Rect? board;
        Future<void> pump(GameSnapshot snapshot) async {
          await tester.pumpWidget(
            chromeHost(
              snapshot,
              textScaler: TextScaler.linear(scale),
              onBoardViewportChanged: (rect) => board = rect,
            ),
          );
          await tester.pumpAndSettle();
        }

        await pump(
          commandDeckSnapshot(
            gold: 1250,
            nextWavePreview: commandDeckPreview(),
          ),
        );
        final buildBoard = board!;
        await pump(
          commandDeckSnapshot(
            gold: 1250,
            phase: GamePhase.wave,
            waveHostilesTotal: 8,
            waveHostilesRemaining: 8,
            waveClearBonus: 30,
          ),
        );
        expect(
          board,
          buildBoard,
          reason: 'starting a wave must not move the grid',
        );
        expect(find.text('WAVE ACTIVE'), findsOneWidget);
        expect(find.text('1250'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('narrow active-wave board stays stable as credits grow', (
    tester,
  ) async {
    await loadRealFonts();
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Rect? board;
    Future<void> pump(int gold) async {
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(
            gold: gold,
            phase: GamePhase.wave,
            waveHostilesTotal: 8,
            waveHostilesRemaining: 8,
            waveClearBonus: 30,
          ),
          onBoardViewportChanged: (rect) => board = rect,
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(999);
    final before = board!;
    await pump(1000);
    expect(board, before);
    expect(find.text('1000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow board stays stable for a high-bonus wave', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Rect? board;
    Future<void> pump(GameSnapshot snapshot) async {
      await tester.pumpWidget(
        chromeHost(
          snapshot,
          textScaler: const TextScaler.linear(3),
          onBoardViewportChanged: (rect) => board = rect,
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(
      commandDeckSnapshot(
        waveNumber: 7,
        nextWavePreview: commandDeckPreview(waveNumber: 7, clearBonus: 115),
      ),
    );
    final buildBoard = board!;
    await pump(
      commandDeckSnapshot(
        phase: GamePhase.wave,
        waveNumber: 7,
        waveHostilesTotal: 47,
        waveHostilesRemaining: 47,
        waveClearBonus: 115,
      ),
    );
    expect(board, buildBoard);
    expect(find.text('47 hostiles left'), findsOneWidget);
    expect(find.text('+115 clear'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HUD readouts honor intermediate text scaling', (tester) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        textScaler: const TextScaler.linear(1.3),
      ),
    );
    await tester.pumpAndSettle();
    final hull = find.descendant(
      of: find.byKey(const ValueKey('mission-status-base')),
      matching: find.text('20'),
    );
    expect(tester.widget<Text>(hull).textScaler!.scale(1), 1.3);
    expect(
      tester.renderObject<RenderParagraph>(hull).didExceedMaxLines,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('large-text battle readouts remain enlarged and whole', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final readouts = [
      ('mission-status-base', '20'),
      ('mission-status-stage', '1'),
      ('mission-status-credits', '150'),
    ];
    Finder readout(String anchor, String value) => find.descendant(
      of: find.byKey(ValueKey(anchor)),
      matching: find.text(value),
    );
    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
    );
    await tester.pumpAndSettle();
    final defaultHeights = {
      for (final (anchor, value) in readouts)
        anchor: tester.getRect(readout(anchor, value)).height,
    };
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        textScaler: const TextScaler.linear(3),
      ),
    );
    await tester.pumpAndSettle();
    for (final (anchor, value) in readouts) {
      final finder = readout(anchor, value);
      final label = tester.widget<Text>(finder);
      final effectiveSize = (label.textScaler ?? const TextScaler.linear(3))
          .scale(label.style!.fontSize!);
      expect(effectiveSize, greaterThanOrEqualTo(36), reason: anchor);
      expect(
        tester.renderObject<RenderParagraph>(finder).didExceedMaxLines,
        isFalse,
      );
      final bounds = tester.getRect(finder);
      expect(
        bounds.height,
        greaterThan(defaultHeights[anchor]! * 1.15),
        reason: '$anchor should actually paint larger after fitting',
      );
      final band = tester.getRect(
        find.byKey(const ValueKey('mission-status-hud')),
      );
      expect(bounds.left, greaterThanOrEqualTo(band.left));
      expect(bounds.top, greaterThanOrEqualTo(band.top));
      expect(bounds.right, lessThanOrEqualTo(band.right));
      expect(bounds.bottom, lessThanOrEqualTo(band.bottom));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('large-text HUD keeps its status icons recognizable', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        textScaler: const TextScaler.linear(3),
      ),
    );
    await tester.pumpAndSettle();
    final iconFinders = [
      find.descendant(
        of: find.byKey(const ValueKey('mission-status-base')),
        matching: find.byType(OrionAtlasSprite),
      ),
      find.descendant(
        of: find.byKey(const ValueKey('mission-status-stage')),
        matching: find.byIcon(Icons.build),
      ),
      find.descendant(
        of: find.byKey(const ValueKey('mission-status-credits')),
        matching: find.byIcon(Icons.hexagon),
      ),
    ];
    for (final icon in iconFinders) {
      expect(
        tester.getRect(icon).shortestSide,
        greaterThanOrEqualTo(16),
        reason: 'a status icon must not shrink along with fitted text',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('large-text tower cards show full names and prices', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        textScaler: const TextScaler.linear(3),
      ),
    );
    await tester.pumpAndSettle();
    final railViewport = find.descendant(
      of: find.byType(TowerBuildRail),
      matching: find.byType(Scrollable),
    );
    for (final member in const [Character.haruto, Character.mio]) {
      final card = find.byKey(ValueKey('tower-card-${member.name}'));
      final name = find.descendant(
        of: card,
        matching: find.text(member.displayName(englishL10n).toUpperCase()),
      );
      final price = find.descendant(
        of: card,
        matching: find.text(
          '${GameBalance.towerStats(member.style, level: 1).cost}',
        ),
      );
      for (final text in [name, price]) {
        final widget = tester.widget<Text>(text);
        expect((widget.textScaler ?? const TextScaler.linear(3)).scale(1), 3);
        expect(
          tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
          isFalse,
        );
      }
      await Scrollable.ensureVisible(tester.element(name), alignment: 1);
      await tester.pumpAndSettle();
      final bounds = tester.getRect(name);
      final viewport = tester.getRect(railViewport);
      expect(
        bounds.left,
        greaterThanOrEqualTo(viewport.left - 0.1),
        reason: member.name,
      );
      expect(
        bounds.right,
        lessThanOrEqualTo(viewport.right + 0.1),
        reason: member.name,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('lifting a large-text tower card does not shift the rail', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final events = <TowerPlacementPreviewEvent>[];
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        textScaler: const TextScaler.linear(3),
        onPlacementPreviewEvent: events.add,
      ),
    );
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('tower-card-mio'));
    final nextLeft = tester.getTopLeft(next).dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(events.single, isA<TowerPlacementPreviewBegin>());
    expect(tester.getTopLeft(next).dx, closeTo(nextLeft, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'large-text boss composition exposes the first group and trait and scrolls',
    (tester) async {
      await loadRealFonts(withMaterialIcons: false);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stage = OrionCampaign.stageById('asteroid-foundry');
      final wave = stage.waves.last;
      final preview = GameBalance.wavePreview(
        wave: wave,
        waveNumber: stage.waves.length,
        missionWaveTotal: stage.waves.length,
        unlockedTowerTypes: TowerType.values,
        effectiveClearBonus: wave.clearBonus,
      );
      Rect? board;
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(nextWavePreview: preview),
          textScaler: const TextScaler.linear(3),
          onBoardViewportChanged: (rect) => board = rect,
        ),
      );
      await tester.pumpAndSettle();
      final intel = find.byKey(
        ValueKey('incoming-composition-${preview.waveNumber}'),
      );
      final scrollable = find.descendant(
        of: intel,
        matching: find.byType(Scrollable),
      );
      final scrollbar = find.descendant(
        of: intel,
        matching: find.byType(Scrollbar),
      );
      expect(tester.widget<Scrollbar>(scrollbar).thumbVisibility, isTrue);
      expect(
        tester.state<ScrollableState>(scrollable).position.axisDirection,
        AxisDirection.down,
      );
      // At 3x the leading-trait picker front-loads the trait that fits
      // ('BRUTE'); 'SCRAP-PLATED' stays reachable one scroll away.
      expect(find.text('x7'), findsNWidgets(2));
      for (final finder in [
        find.text('BOSS'),
        find.text('x7').first,
        find.text('BRUTE'),
      ]) {
        expect(finder, findsOneWidget);
        _expectWithinViewport(tester, finder, const Size(360, 640));
        final bounds = tester.getRect(finder);
        final viewport = tester.getRect(scrollable);
        expect(bounds.top, greaterThanOrEqualTo(viewport.top));
        expect(bounds.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(bounds.left, greaterThanOrEqualTo(viewport.left));
        expect(bounds.right, lessThanOrEqualTo(viewport.right));
      }
      for (final finder in [
        find.text('x7').at(1),
        find.text('x1'),
        find.text('SCRAP-PLATED'),
      ]) {
        expect(finder, findsOneWidget);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        final bounds = tester.getRect(finder);
        final viewport = tester.getRect(scrollable);
        expect(bounds.top, greaterThanOrEqualTo(viewport.top));
        expect(bounds.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(bounds.left, greaterThanOrEqualTo(viewport.left));
        expect(bounds.right, lessThanOrEqualTo(viewport.right));
      }
      _expectWithinViewport(
        tester,
        findOrionTooltip('Start Wave'),
        const Size(360, 640),
      );
      expect(board, isNotNull);
      // Same 3x squad-rail floor as 'short boss wave': ~248px of 640.
      expect(board!.height, greaterThan(240));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('long large-text wave intel preserves the board and can scroll', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final stage = OrionCampaign.stageById('outpost-alpha');
    final wave = stage.waves.last;
    final preview = GameBalance.wavePreview(
      wave: wave,
      waveNumber: stage.waves.length,
      missionWaveTotal: stage.waves.length,
      unlockedTowerTypes: TowerType.values,
      effectiveClearBonus: wave.clearBonus,
    );
    Rect? board;
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: preview),
        textScaler: const TextScaler.linear(3),
        onBoardViewportChanged: (rect) => board = rect,
      ),
    );
    await tester.pumpAndSettle();
    expect(board, isNotNull);
    // Same 3x squad-rail floor as 'short boss wave': ~248px of 640.
    expect(board!.height, greaterThan(240));
    final intel = find.byKey(
      ValueKey('incoming-composition-${preview.waveNumber}'),
    );
    final scrollable = find.descendant(
      of: intel,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.axisDirection, AxisDirection.down);
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.ensureVisible(find.text('x1'));
    await tester.pumpAndSettle();
    final bossCount = tester.getRect(find.text('x1'));
    final viewport = tester.getRect(scrollable);
    expect(bossCount.top, greaterThanOrEqualTo(viewport.top));
    expect(bossCount.bottom, lessThanOrEqualTo(viewport.bottom));
    await tester.drag(scrollable, const Offset(0, -500));
    await tester.pumpAndSettle();
    final lastTrait = tester.getRect(
      find.text(preview.traits.last.label(englishL10n).toUpperCase()),
    );
    expect(lastTrait.top, greaterThanOrEqualTo(viewport.top));
    expect(lastTrait.bottom, lessThanOrEqualTo(viewport.bottom));
    _expectWithinViewport(
      tester,
      findOrionTooltip('Start Wave'),
      const Size(360, 640),
    );
  });

  testWidgets('mission actions render their labels fully at product width', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(),
          // A pending draft gates canStartWave off, so the dock's primary
          // action carries its longest label: 'START WAVE'.
          pendingRunModuleOffer: RunModuleOffer(
            offerId: 1,
            draftNumber: 1,
            draftTotal: 3,
            moduleIds: const [
              RunModuleId.heavyCaliber,
              RunModuleId.cryoReservoir,
              RunModuleId.overclockRelay,
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    // Roboto is marginally narrower than the device's SF Pro; the regenerated
    // fixture evidence covers the device metrics. The primary action label
    // must fit at 390px width and 1.0x text scale without ellipsis. (World
    // Map is an icon-scale chip now; its label lives in tooltip/semantics.)
    // The pill displays the label in caps, which is wider than the title
    // case it replaced -- so this fit check matters more, not less.
    final paragraph = tester.renderObject<RenderParagraph>(find.text('START'));
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason:
          '"START" ellipsizes at 390px width; the primary mission '
          'action must render its label without truncation.',
    );
  });

  testWidgets(
    'idle dock keeps pacing and the primary action on one row at product '
    'width with real fonts',
    (tester) async {
      // Placeholder test glyphs are wider than any real font and cannot
      // expose a real-font wrap. chromeHost carries the app's theme, so
      // Material labels here are ChakraPetch, the face the device uses.
      await loadRealFonts(withMaterialIcons: false);
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        chromeHost(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
      );
      await tester.pump();

      // A wrapped pacing row grows the dock taller, lifting its surface
      // over bottom-row board cells and swallowing their taps. Bound the
      // idle surface to its single-row height: one 48dp control run and
      // the 84px reactor, plus the surface's own 8px padding.
      final surfaceRect = tester.getRect(find.byType(IdleCommandBar));
      expect(
        surfaceRect.height,
        lessThanOrEqualTo(100.5),
        reason:
            'Idle dock surface grew to ${surfaceRect.height}px; the pacing '
            'controls wrapped into a second row at 390px with real fonts.',
      );

      // Every idle control shares the row: equal vertical centers.
      final centers = [
        findOrionTooltip('Pause'),
        findOrionTooltip('Game speed'),
        findOrionTooltip('Auto-start waves'),
        findOrionTooltip('Start Wave'),
      ].map(tester.getCenter).toList();
      for (final center in centers) {
        expect(
          (center.dy - centers.first.dy).abs(),
          lessThan(0.5),
          reason:
              'Idle control at $center is not on the same row as the first '
              'control (${centers.first}); the dock wrapped.',
        );
      }
    },
  );

  testWidgets(
    'the status readouts spread across the band rather than clustering left',
    (tester) async {
      // Real fonts: the arrangement is measured in laid-out pixels, so
      // placeholder glyph metrics would measure the wrong widths.
      await loadRealFonts(withMaterialIcons: false);
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        chromeHost(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
      );
      await tester.pump();

      final band = tester.getRect(
        find.byKey(const ValueKey('mission-status-hud')),
      );
      final hull = tester.getRect(
        find.byKey(const ValueKey('mission-status-base')),
      );
      final wave = tester.getRect(
        find.byKey(const ValueKey('mission-status-stage')),
      );
      final credits = tester.getRect(
        find.byKey(const ValueKey('mission-status-credits')),
      );

      // Artboard 1a pins hull left, centres the wave group and pins credits
      // right. Position is how the player finds each reading, so assert the
      // arrangement, not merely that all three are present.
      expect(
        hull.left - band.left,
        lessThan(1),
        reason: 'the hull readout is not pinned to the band\'s left edge',
      );
      expect(
        band.right - credits.right,
        lessThan(1),
        reason: 'the credits readout is not pinned to the band\'s right edge',
      );
      expect(
        (wave.center.dx - band.center.dx).abs(),
        lessThan(band.width * 0.1),
        reason: 'the wave group is not centred in the band',
      );

      // Clustered left, the two gaps would both sit at the Wrap's 10px
      // minimum; spread, each is far wider than that.
      expect(wave.left - hull.right, greaterThan(24));
      expect(credits.left - wave.right, greaterThan(24));
    },
  );

  testWidgets('the status readouts stay on one row', (tester) async {
    // Hero-scale numerals can wrap the credits behind the band buttons.
    // Use the real face because a narrower test font would miss it.
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The same snapshot the 1a fixture uses: a next-wave preview puts the
    // scanner in the band, which is the band's worst case for width.
    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
    );
    await tester.pump();

    final readouts = [
      'mission-status-base',
      'mission-status-stage',
      'mission-status-credits',
    ].map((key) => tester.getRect(find.byKey(ValueKey(key)))).toList();
    for (final readout in readouts.skip(1)) {
      expect(
        readout.top,
        lessThan(readouts.first.bottom),
        reason: 'a status readout wrapped off the band row',
      );
      expect(
        readout.bottom,
        greaterThan(readouts.first.top),
        reason: 'a status readout wrapped off the band row',
      );
    }

    // And the run must clear the band's trailing actions.
    final credits = tester.getRect(
      find.byKey(const ValueKey('mission-status-credits')),
    );
    final worldMap = tester.getRect(findOrionTooltip('Patrol Map'));
    expect(
      credits.bottom,
      lessThanOrEqualTo(worldMap.top),
      reason: 'the utility row must stay below the readouts',
    );
  });

  testWidgets('composes the mission overlay bands at the product viewport', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(),
          feedback: 'Not enough gold.',
          acquiredRunModules: const [RunModuleId.heavyCaliber],
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(MissionStatusHud), findsOneWidget);
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);
    expect(find.byType(AcquiredRunModuleControl), findsOneWidget);
    expect(find.byType(NextWaveScanner), findsOneWidget);

    // The toast band sits above the command dock, never beside or below it.
    final toastBottom = tester
        .getBottomRight(find.byKey(const ValueKey('mission-command-toast')))
        .dy;
    final dockTop = tester.getTopLeft(find.byType(MissionCommandDock)).dy;
    expect(toastBottom, lessThanOrEqualTo(dockTop));

    final worldMapTop = tester.getTopLeft(findOrionTooltip('Patrol Map')).dy;
    expect(worldMapTop, greaterThanOrEqualTo(dockTop));

    // The idle dock hosts pacing plus the primary action.
    expect(findOrionTooltip('Pause'), findsOneWidget);
    // One speed button, showing the current speed and cycling on tap.
    expect(findOrionTooltip('Game speed'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(findOrionTooltip('Auto-start waves'), findsOneWidget);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);

    // Board-first chrome carries no ORION branding.
    expect(find.textContaining('ORION'), findsNothing);
  });

  testWidgets('the toast takes its tone from the snapshot, not its wording', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          feedback: 'Not enough gold.',
          feedbackTone: FeedbackTone.neutral,
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.widget<Text>(find.text('Not enough gold.')).style?.color,
      OrionUiTheme.dark.systemCyan,
    );

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          feedback: 'Anything at all',
          feedbackTone: FeedbackTone.danger,
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.widget<Text>(find.text('Anything at all')).style?.color,
      OrionUiTheme.dark.dangerRed,
    );
  });

  testWidgets('acquired module control exists only when modules exist', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(chromeHost(commandDeckSnapshot()));
    await tester.pump();
    expect(find.byType(AcquiredRunModuleControl), findsNothing);

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          acquiredRunModules: const [RunModuleId.heavyCaliber],
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(AcquiredRunModuleControl), findsOneWidget);
  });

  testWidgets('next wave scanner exists under its visibility condition', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
    );
    await tester.pump();
    expect(find.byType(NextWaveScanner), findsOneWidget);

    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(phase: GamePhase.wave)),
    );
    await tester.pump();
    expect(find.byType(NextWaveScanner), findsNothing);
  });

  testWidgets(
    'board viewport reserves below the acquired-module control without a scanner',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Rect? viewport;
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(
            phase: GamePhase.wave,
            acquiredRunModules: const [RunModuleId.heavyCaliber],
          ),
          onBoardViewportChanged: (rect) => viewport = rect,
        ),
      );
      await tester.pump();
      await tester.pump();

      // The scanner is gone during a wave; the viewport must still clear the
      // module control, not just the HUD.
      expect(find.byType(NextWaveScanner), findsNothing);
      final modulesBottom = tester
          .getBottomLeft(find.byType(AcquiredRunModuleControl))
          .dy;
      expect(viewport, isNotNull);
      expect(viewport!.top, greaterThanOrEqualTo(modulesBottom));
    },
  );

  testWidgets(
    'board viewport tracks module expansion and recovers on collapse',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Rect? viewport;
      Widget host() => chromeHost(
        commandDeckSnapshot(
          phase: GamePhase.wave,
          acquiredRunModules: const [RunModuleId.heavyCaliber],
        ),
        onBoardViewportChanged: (rect) => viewport = rect,
      );
      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump();

      final collapsedTop = viewport!.top;
      final collapsedBottom = tester
          .getBottomLeft(find.byType(AcquiredRunModuleControl))
          .dy;
      expect(collapsedTop, greaterThanOrEqualTo(collapsedBottom));

      // Expanding toggles inside the control's own setState — MissionChrome
      // does not rebuild, but the viewport must still re-measure so the
      // board never starts under the expanded panel.
      await tester.tap(
        find.byKey(const ValueKey('acquired-modules-collapsed')),
      );
      await tester.pump();
      await tester.pump();
      final expandedBottom = tester
          .getBottomLeft(find.byType(AcquiredRunModuleControl))
          .dy;
      expect(viewport!.top, greaterThanOrEqualTo(expandedBottom));
      expect(viewport!.top, greaterThan(collapsedTop));

      // An unrelated snapshot rebuild while expanded must not bake the
      // expanded height into the baseline reserve…
      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump();
      expect(viewport!.top, greaterThanOrEqualTo(expandedBottom));

      // …so collapsing releases it again.
      await tester.tap(find.byKey(const ValueKey('acquired-modules-expanded')));
      await tester.pump();
      await tester.pump();
      expect(viewport!.top, collapsedTop);
    },
  );

  testWidgets(
    'selecting a cell keeps the board viewport identical and never lets '
    'the relocated scanner overlap it',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final viewports = <Rect>[];
      Widget host(GameSnapshot snapshot) =>
          chromeHost(snapshot, onBoardViewportChanged: viewports.add);

      final idle = commandDeckSnapshot(nextWavePreview: commandDeckPreview());
      await tester.pumpWidget(host(idle));
      await tester.pump();
      await tester.pump();
      final idleViewport = viewports.last;

      var scannerRect = tester.getRect(find.byType(NextWaveScanner));
      expect(
        scannerRect.overlaps(idleViewport),
        isFalse,
        reason: 'the dock-mounted scanner must stay clear of the board',
      );

      await tester.pumpWidget(
        host(
          commandDeckSnapshot(
            nextWavePreview: commandDeckPreview(),
            selectedCell: const GridPosition(4, 5),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(
        viewports.last,
        idleViewport,
        reason:
            'the board must hold its viewport while the scanner relocates; '
            'a reserve that grows the top edge shrinks the playfield',
      );
      scannerRect = tester.getRect(find.byType(NextWaveScanner));
      expect(
        scannerRect.overlaps(viewports.last),
        isFalse,
        reason:
            'wherever the scanner lands during selection it must not '
            'cover board cells',
      );

      await tester.pumpWidget(host(idle));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(
        viewports.last,
        idleViewport,
        reason:
            'idle → selected → idle must return the exact viewport '
            'rectangle',
      );
      scannerRect = tester.getRect(find.byType(NextWaveScanner));
      expect(
        scannerRect.overlaps(viewports.last),
        isFalse,
        reason:
            'the scanner back in the dock must not cover board cells '
            'either',
      );
    },
  );

  testWidgets('empty chrome space passes taps through; controls absorb them', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var backgroundTaps = 0;
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        onBackgroundTap: () => backgroundTaps++,
      ),
    );
    await tester.pump();

    // Screen center: empty chrome/root space outside every compact control,
    // contextual dock, and the root's control bands.
    await tester.tapAt(
      Offset(_productViewport.width / 2, _productViewport.height / 2),
    );
    await tester.pump();
    expect(backgroundTaps, 1);

    // A real control absorbs its tap; the background never sees it.
    await tester.tap(find.text('1x'));
    await tester.pump();
    expect(backgroundTaps, 1);
  });

  testWidgets('compact portrait: expanded overlays stay inside the viewport', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(),
          acquiredRunModules: const [
            RunModuleId.heavyCaliber,
            RunModuleId.cryoReservoir,
          ],
          feedback: 'Not enough gold.',
        ),
      ),
    );
    await tester.pump();

    // Warning toast remains within the viewport.
    expect(find.text('Not enough gold.'), findsOneWidget);
    _expectWithinViewport(
      tester,
      find.byKey(const ValueKey('command-toast')),
      _productViewport,
    );

    // Expanded scanner stays inside the viewport.
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    _expectWithinViewport(
      tester,
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      _productViewport,
    );
    await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
    await tester.pumpAndSettle();

    // Expanded acquired-module details stay inside the viewport.
    await tester.tap(find.text('Modules 2'));
    await tester.pumpAndSettle();
    _expectWithinViewport(
      tester,
      find.byKey(const ValueKey('acquired-modules-expanded')),
      _productViewport,
    );
  });

  testWidgets(
    'compact portrait: a selection collapses the scanner and module details',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      GameSnapshot snapshotWith({GridPosition? selectedCell}) {
        return commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(),
          acquiredRunModules: const [
            RunModuleId.heavyCaliber,
            RunModuleId.cryoReservoir,
          ],
          selectedCell: selectedCell,
        );
      }

      await tester.pumpWidget(chromeHost(snapshotWith()));
      await tester.pump();
      await tester.tap(find.text('Modules 2'));
      await tester.pumpAndSettle();
      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('acquired-modules-expanded')),
        findsOneWidget,
      );

      // Selecting a board cell collapses both expansions.
      await tester.pumpWidget(
        chromeHost(snapshotWith(selectedCell: const GridPosition(1, 1))),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('acquired-modules-collapsed')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('acquired-modules-expanded')),
        findsNothing,
      );

      // …and a tower selection keeps both collapsed.
      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(1, 1),
      );
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(
            nextWavePreview: commandDeckPreview(),
            acquiredRunModules: const [
              RunModuleId.heavyCaliber,
              RunModuleId.cryoReservoir,
            ],
            selectedTower: tower,
            selectedTowerStats: GameBalance.towerStats(
              tower.type,
              level: tower.level,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('acquired-modules-collapsed')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('acquired-modules-expanded')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'a selection disables the collapsed scanner and deselection restores it',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      try {
        final viewports = <Rect>[];
        Widget host(GameSnapshot snapshot) =>
            chromeHost(snapshot, onBoardViewportChanged: viewports.add);
        final idle = commandDeckSnapshot(nextWavePreview: commandDeckPreview());
        const scannerSemantics = ValueKey(
          'next-wave-scanner-collapsed-semantics',
        );

        Future<void> expectScannerEnabled(bool enabled) async {
          final node = find.byKey(scannerSemantics);
          expect(node, findsOneWidget);
          expect(
            tester.getSemantics(node),
            matchesSemantics(
              isButton: true,
              hasEnabledState: true,
              isEnabled: enabled,
              hasTapAction: enabled,
            ),
          );
        }

        await tester.pumpWidget(host(idle));
        await tester.pump();
        await tester.pump();
        final idleViewport = viewports.last;
        await expectScannerEnabled(true);

        await tester.tap(findOrionTooltip('Expand next-wave scanner'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('next-wave-scanner-expanded')),
          findsOneWidget,
        );
        await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('next-wave-scanner-expanded')),
          findsNothing,
        );

        Future<void> expectCollapsedAndDisabled() async {
          expect(
            find.byKey(const ValueKey('next-wave-scanner-collapsed')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('next-wave-scanner-expanded')),
            findsNothing,
          );
          await expectScannerEnabled(false);
          final scanner = find.byType(NextWaveScanner);
          final blocker = find.descendant(
            of: scanner,
            matching: find.byWidgetPredicate(
              (widget) => widget is IgnorePointer && widget.ignoring,
            ),
          );
          expect(
            blocker,
            findsOneWidget,
            reason: 'a selected cell must leave the scanner untappable',
          );
          await tester.tap(
            findOrionTooltip('Expand next-wave scanner'),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('next-wave-scanner-expanded')),
            findsNothing,
            reason: 'the disabled scanner must ignore expand taps',
          );
        }

        await tester.pumpWidget(
          host(
            commandDeckSnapshot(
              nextWavePreview: commandDeckPreview(),
              selectedCell: const GridPosition(4, 5),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        await expectCollapsedAndDisabled();
        expect(
          viewports.last,
          idleViewport,
          reason: 'selection must not move or resize the board viewport',
        );

        const tower = PlacedTower(
          id: 1,
          character: Character.haruto,
          position: GridPosition(4, 5),
        );
        await tester.pumpWidget(
          host(
            commandDeckSnapshot(
              nextWavePreview: commandDeckPreview(),
              selectedTower: tower,
              selectedTowerStats: GameBalance.towerStats(
                tower.type,
                level: tower.level,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        await expectCollapsedAndDisabled();
        expect(
          viewports.last,
          idleViewport,
          reason: 'tower selection must not move the viewport either',
        );

        await tester.pumpWidget(host(idle));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        await expectScannerEnabled(true);
        await tester.tap(findOrionTooltip('Expand next-wave scanner'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('next-wave-scanner-expanded')),
          findsOneWidget,
          reason: 'the scanner must expand again once selection clears',
        );
        expect(
          viewports.last,
          idleViewport,
          reason: 'idle → selected → idle must return the same viewport',
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('top panels leave the dock World Map action available', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(),
          acquiredRunModules: const [
            RunModuleId.heavyCaliber,
            RunModuleId.cryoReservoir,
          ],
        ),
      ),
    );
    await tester.pump();

    // Idle with no panel expanded: World Map is present.
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);

    // Expanding the scanner keeps the dock's World Map action available.
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);

    await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modules 2'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('acquired-modules-expanded')),
      findsOneWidget,
    );
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);

    await tester.tap(findOrionTooltip('Collapse acquired Field Modules'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('acquired-modules-expanded')),
      findsNothing,
    );
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);
  });

  testWidgets('a scanner-preview reset keeps the modules panel expanded', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Build phase with modules and a wave-1 preview.
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(waveNumber: 1),
          acquiredRunModules: const [
            RunModuleId.heavyCaliber,
            RunModuleId.cryoReservoir,
          ],
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Modules 2'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('acquired-modules-expanded')),
      findsOneWidget,
    );
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);

    // A new scanner preview must not collapse the modules panel.
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(waveNumber: 2),
          acquiredRunModules: const [
            RunModuleId.heavyCaliber,
            RunModuleId.cryoReservoir,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('acquired-modules-expanded')),
      findsOneWidget,
    );
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);
  });

  testWidgets('a module-list reset keeps the scanner panel expanded', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Build phase with modules and a wave-1 preview.
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(waveNumber: 1),
          acquiredRunModules: const [RunModuleId.heavyCaliber],
        ),
      ),
    );
    await tester.pump();

    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);

    // A changed module list must not collapse the scanner.
    await tester.pumpWidget(
      chromeHost(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(waveNumber: 1),
          acquiredRunModules: const [
            RunModuleId.heavyCaliber,
            RunModuleId.cryoReservoir,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);
  });

  testWidgets('landscape viewports render the same tree without overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const tower = PlacedTower(
      id: 1,
      character: Character.haruto,
      position: GridPosition(1, 1),
    );
    final idleSnapshot = commandDeckSnapshot(
      nextWavePreview: commandDeckPreview(),
      acquiredRunModules: const [
        RunModuleId.heavyCaliber,
        RunModuleId.cryoReservoir,
      ],
    );
    final cellSnapshot = commandDeckSnapshot(
      selectedCell: const GridPosition(1, 1),
      nextWavePreview: commandDeckPreview(),
    );
    final towerSnapshot = commandDeckSnapshot(
      selectedTower: tower,
      selectedTowerStats: GameBalance.towerStats(
        tower.type,
        level: tower.level,
      ),
      nextWavePreview: commandDeckPreview(),
    );

    for (final size in const [Size(844, 390), Size(932, 430)]) {
      tester.view.physicalSize = size;

      // Build idle: the module trigger and scanner must fit, not overflow.
      await tester.pumpWidget(chromeHost(idleSnapshot));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
      _expectWithinViewport(
        tester,
        find.byKey(const ValueKey('acquired-modules-collapsed')),
        size,
      );
      _expectWithinViewport(tester, find.byType(MissionStatusHud), size);

      // Selected cell: the build rail must fit or scroll, not overflow.
      await tester.pumpWidget(chromeHost(cellSnapshot));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);
      _expectWithinViewport(
        tester,
        find.byKey(const ValueKey('tower-card-haruto')),
        size,
      );
      _expectWithinViewport(tester, find.byType(MissionStatusHud), size);

      // Selected tower: the inspector must fit or scroll, not overflow.
      await tester.pumpWidget(chromeHost(towerSnapshot));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
      _expectWithinViewport(
        tester,
        find.byKey(const ValueKey('command-dock-persistent-rail')),
        size,
      );
      _expectWithinViewport(tester, find.byType(MissionStatusHud), size);
    }
  });

  testWidgets(
    'compact portrait: selected cell keeps the rail reachable and scrollable',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(selectedCell: const GridPosition(1, 1)),
          textScaler: const TextScaler.linear(1.3),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);
      _expectIdlePacingAbsent(tester);

      // The first card is on screen and the rail scrolls horizontally to
      // reveal the last one.
      _expectWithinViewport(
        tester,
        find.byKey(const ValueKey('tower-card-haruto')),
        _productViewport,
      );
      // Scroll until it is actually visible rather than by a fixed distance:
      // a -400 drag was calibrated to the old 64dp card and silently stopped
      // 22px short once the artboard's 70dp card widened the rail.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tower-card-mio')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      _expectWithinViewport(
        tester,
        find.byKey(const ValueKey('tower-card-mio')),
        _productViewport,
      );
    },
  );

  testWidgets(
    'compact portrait: selected Level 2 tower scrolls to every control',
    (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(1, 1),
        level: 2,
      );
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(
            selectedTower: tower,
            selectedTowerStats: GameBalance.towerStats(
              tower.type,
              level: tower.level,
            ),
          ),
          textScaler: const TextScaler.linear(1.3),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('command-dock-persistent-rail')),
        findsOneWidget,
      );
    },
  );

  testWidgets('World Map shell matches the scanner utility scale', (
    tester,
  ) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      chromeHost(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
    );
    await tester.pump();

    final mapRect = tester.getRect(findOrionTooltip('Patrol Map'));
    final scannerRect = tester.getRect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
    );
    expect(mapRect.width, inInclusiveRange(48, 60));
    expect(mapRect.height, inInclusiveRange(48, 60));
    expect(
      mapRect.top,
      greaterThan(scannerRect.bottom),
      reason: 'World Map belongs in the dock, clear of the top board cells.',
    );
    // The shell is icon-scale: no label text beside the map glyph.
    expect(find.text('Patrol Map'), findsNothing);
  });

  // Semantic contracts migrated from the deleted ReactorButton: the World
  // Map action chip is the production control implementing the same
  // Tooltip + explicit-Semantics pattern (per the HPA-14 migration rule).
  group(
    'World Map action chip semantics (migrated ReactorButton contracts)',
    () {
      testWidgets(
        'chip is at least 48dp and its tooltip merges into one label',
        (tester) async {
          var opens = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: WorldMapAction(
                    enabled: true,
                    onWorldMap: () => opens++,
                  ),
                ),
              ),
            ),
          );

          final rect = tester.getRect(findOrionTooltip('Patrol Map'));
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
          await tester.tap(findOrionTooltip('Patrol Map'));
          expect(opens, 1);

          // The Tooltip must not duplicate the explicit Semantics label, or
          // VoiceOver/TalkBack will announce "World Map" twice (once as the
          // label, once as the tooltip). With excludeFromSemantics on the
          // Tooltip, exactly one semantics node carries the label and its
          // tooltip is empty.
          final handle = tester.ensureSemantics();
          try {
            await tester.pump();
            expect(find.bySemanticsLabel('Patrol Map'), findsOneWidget);
            expect(
              tester.getSemantics(find.bySemanticsLabel('Patrol Map')),
              matchesSemantics(
                label: 'Patrol Map',
                tooltip: '',
                isButton: true,
                hasEnabledState: true,
                isEnabled: true,
                hasTapAction: true,
              ),
            );
          } finally {
            handle.dispose();
          }
        },
      );

      testWidgets('semantics tap action fires the World Map callback', (
        tester,
      ) async {
        // excludeSemantics: true on the chip replaces the gesture surface's
        // tap action, so the outer Semantics must carry its own onTap or
        // screen readers cannot activate it via the accessibility double-tap.
        var opens = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: WorldMapAction(enabled: true, onWorldMap: () => opens++),
              ),
            ),
          ),
        );

        final handle = tester.ensureSemantics();
        try {
          await tester.pump();
          final data = tester.getSemantics(find.bySemanticsLabel('Patrol Map'));
          // ignore: deprecated_member_use
          tester.binding.pipelineOwner.semanticsOwner!.performAction(
            data.id,
            SemanticsAction.tap,
          );
          expect(opens, 1);
        } finally {
          handle.dispose();
        }
      });

      testWidgets('disabled chip carries no tap action', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: WorldMapAction(enabled: false, onWorldMap: () {}),
              ),
            ),
          ),
        );

        final handle = tester.ensureSemantics();
        try {
          await tester.pump();
          expect(
            tester.getSemantics(find.bySemanticsLabel('Patrol Map')),
            matchesSemantics(
              label: 'Patrol Map',
              tooltip: '',
              isButton: true,
              hasEnabledState: true,
              isEnabled: false,
              hasTapAction: false,
            ),
          );
        } finally {
          handle.dispose();
        }
      });
    },
  );

  group('world map reachability (HPA-699)', () {
    Future<void> expectWorldMapEnabled(WidgetTester tester) async {
      expect(findOrionTooltip('Patrol Map'), findsOneWidget);
      final handle = tester.ensureSemantics();
      try {
        await tester.pump();
        expect(
          tester.getSemantics(find.bySemanticsLabel('Patrol Map')),
          matchesSemantics(
            label: 'Patrol Map',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );
      } finally {
        handle.dispose();
      }
    }

    Future<void> expectNoWorldMapExit(WidgetTester tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pump();
        final chip = find.bySemanticsLabel('Patrol Map');
        if (chip.evaluate().isEmpty) return;
        expect(
          tester.getSemantics(chip.first),
          matchesSemantics(
            label: 'Patrol Map',
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
          reason: 'an active wave must never offer an actionable map exit',
        );
      } finally {
        handle.dispose();
      }
    }

    testWidgets('build phase keeps World Map reachable with nothing selected', (
      tester,
    ) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var mapTaps = 0;
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
          onWorldMap: () => mapTaps += 1,
        ),
      );
      await tester.pump();

      await expectWorldMapEnabled(tester);
      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pump();
      expect(mapTaps, 1);
    });

    testWidgets(
      'build phase keeps World Map reachable with a build cell selected',
      (tester) async {
        tester.view.physicalSize = _productViewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        var mapTaps = 0;
        await tester.pumpWidget(
          chromeHost(
            commandDeckSnapshot(
              selectedCell: const GridPosition(2, 2),
              nextWavePreview: commandDeckPreview(),
            ),
            onWorldMap: () => mapTaps += 1,
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('command-dock-build')),
          findsOneWidget,
        );
        await expectWorldMapEnabled(tester);
        await tester.tap(findOrionTooltip('Patrol Map'));
        await tester.pump();
        expect(mapTaps, 1);
      },
    );

    testWidgets('build phase keeps World Map reachable with a tower selected', (
      tester,
    ) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const tower = PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(1, 1),
      );
      var mapTaps = 0;
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(
            selectedTower: tower,
            selectedTowerStats: GameBalance.towerStats(
              tower.type,
              level: tower.level,
            ),
            nextWavePreview: commandDeckPreview(),
          ),
          onWorldMap: () => mapTaps += 1,
        ),
      );
      await tester.pump();

      await expectWorldMapEnabled(tester);
      await tester.tap(findOrionTooltip('Patrol Map'));
      await tester.pump();
      expect(mapTaps, 1);
    });

    testWidgets('an active wave never exposes an actionable map exit', (
      tester,
    ) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var mapTaps = 0;
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(phase: GamePhase.wave),
          onWorldMap: () => mapTaps += 1,
        ),
      );
      await tester.pump();

      await expectNoWorldMapExit(tester);
      final chip = findOrionTooltip('Patrol Map');
      if (chip.evaluate().isNotEmpty) {
        await tester.tap(chip, warnIfMissed: false);
        await tester.pump();
      }
      expect(mapTaps, 0);
    });

    testWidgets('a paused wave never exposes an actionable map exit', (
      tester,
    ) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var mapTaps = 0;
      await tester.pumpWidget(
        chromeHost(
          commandDeckSnapshot(phase: GamePhase.wave, isPaused: true),
          onWorldMap: () => mapTaps += 1,
        ),
      );
      await tester.pump();

      await expectNoWorldMapExit(tester);
      final chip = findOrionTooltip('Patrol Map');
      if (chip.evaluate().isNotEmpty) {
        await tester.tap(chip, warnIfMissed: false);
        await tester.pump();
      }
      expect(mapTaps, 0);
    });

    testWidgets('pre-wave intel shares the Start Wave band', (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        chromeHost(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
      );
      await tester.pump();

      final intel = tester.getRect(find.byType(NextWaveScanner));
      final start = tester.getRect(findOrionTooltip('Start Wave'));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('incoming-wave-summary')),
          matching: find.text('8'),
        ),
        findsOneWidget,
      );
      expect(
        (intel.center.dy - start.center.dy).abs(),
        lessThan(40),
        reason:
            'the kit rows intel beside the Start action; the scanner still '
            'sits in the top band while Start anchors the dock',
      );
      expect(
        intel.right,
        lessThanOrEqualTo(start.left + 8),
        reason: 'the intel panel reads left of the Start action',
      );
    });
  });

  testWidgets('idle, selected, then idle again never moves the board '
      'viewport while the scanner stays dock-hosted', (tester) async {
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final viewports = <Rect>[];
    Widget host(GameSnapshot snapshot) =>
        chromeHost(snapshot, onBoardViewportChanged: viewports.add);

    await tester.pumpWidget(
      host(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
    );
    await tester.pump();
    await tester.pump();
    final idleViewport = viewports.last;

    await tester.pumpWidget(
      host(
        commandDeckSnapshot(
          nextWavePreview: commandDeckPreview(),
          selectedCell: const GridPosition(1, 1),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(NextWaveScanner), findsOneWidget);
    expect(
      viewports.last,
      idleViewport,
      reason:
          'the scanner stays dock-hosted through the selection now — '
          'the board viewport must not move at all',
    );

    await tester.pumpWidget(
      host(commandDeckSnapshot(nextWavePreview: commandDeckPreview())),
    );
    await tester.pump();
    await tester.pump();

    expect(
      viewports.last,
      idleViewport,
      reason:
          'selection moved the scanner back under the HUD but the '
          'top reserve never recovered: the board viewport stayed '
          'compressed after the selection cleared',
    );
  });

  group('tower radial actions (HPA-699 restyle contract)', () {
    GameSnapshot radialSnapshot({GamePhase phase = GamePhase.build}) =>
        commandDeckSnapshot(
          phase: phase,
          selectedTower: const PlacedTower(
            id: 8,
            character: Character.haruto,
            position: GridPosition(4, 5),
          ),
          selectedTowerStats: GameBalance.towerStats(TowerType.laser, level: 1),
        );

    testWidgets('mounted radial keeps its five actions wired inside the '
        'viewport', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var upgrades = 0;
      var inspects = 0;
      var sells = 0;
      final targeting = <TowerTargetingMode>[];
      await tester.pumpWidget(
        chromeHost(
          radialSnapshot(),
          towerAnchor: const Offset(180, 400),
          onInspectTower: () => inspects++,
          onUpgrade: () => upgrades++,
          onSell: () => sells++,
          onTargetingChanged: targeting.add,
        ),
      );
      await tester.pump();
      await tester.pump();

      final radial = find.byType(TowerRadialActions);
      expect(radial, findsOneWidget);
      final rect = tester.getRect(radial);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
      expect(rect.bottom, lessThanOrEqualTo(640));

      final upgradeCost = GameBalance.towerStats(
        TowerType.laser,
        level: 1,
      ).upgradeCost;
      await tester.tap(findOrionTooltip('Upgrade $upgradeCost'));
      await tester.tap(findOrionTooltip('Inspect member'));
      await tester.tap(findOrionTooltip('Targeting: First. Change targeting'));
      expect(upgrades, 1);
      expect(inspects, 1);
      expect(targeting, [TowerTargetingMode.strongest]);

      expect(find.byKey(const ValueKey('radial-salvage-8')), findsOneWidget);
      // The radial caller embeds Recall in a SingleChildScrollView; in this
      // layout its content fits, so the viewport cannot move under a held
      // finger. If content ever overflows here, the shared viewport-move
      // guard in HoldToSalvage observes this scroll position too.
      final radialScroll = tester.state<ScrollableState>(
        find.ancestor(
          of: find.byType(TowerRadialActions),
          matching: find.byType(Scrollable),
        ),
      );
      expect(
        radialScroll.position.maxScrollExtent,
        0,
        reason:
            'the radial content must fit its viewport so a motionless '
            'hold cannot be disturbed by the enclosing scroll view',
      );
      final hold = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-sell'))),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 900));
      await hold.up();
      expect(sells, 1);
    });

    testWidgets('radial mutations disable outside build phase while inspect '
        'stays live', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var sells = 0;
      final targeting = <TowerTargetingMode>[];
      await tester.pumpWidget(
        chromeHost(
          radialSnapshot(phase: GamePhase.wave),
          towerAnchor: const Offset(180, 400),
          onInspectTower: () {},
          onSell: () => sells++,
          onTargetingChanged: targeting.add,
        ),
      );
      await tester.pump();
      await tester.pump();

      IconButton buttonFor(String tooltip) => tester.widget<IconButton>(
        find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == tooltip,
        ),
      );

      final upgradeCost = GameBalance.towerStats(
        TowerType.laser,
        level: 1,
      ).upgradeCost;
      expect(buttonFor('Upgrade $upgradeCost').onPressed, isNull);
      expect(buttonFor('Targeting: First. Change targeting').onPressed, isNull);
      expect(buttonFor('Inspect member').onPressed, isNotNull);

      final salvage = tester.widget<Semantics>(
        find.byKey(const ValueKey('tower-sell-semantics')),
      );
      expect(salvage.properties.enabled, isFalse);

      final hold = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-sell'))),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 900));
      await hold.up();
      expect(sells, 0);
      expect(targeting, isEmpty);
    });
  });

  group('radial LV+ (HPA-1174)', () {
    GameSnapshot levelSnapshot({
      GamePhase phase = GamePhase.build,
      int gold = 500,
      PlacedTower tower = const PlacedTower(
        id: 8,
        character: Character.haruto,
        position: GridPosition(4, 5),
      ),
    }) => commandDeckSnapshot(
      phase: phase,
      gold: gold,
      selectedTower: tower,
      selectedTowerStats: GameBalance.towerStats(TowerType.laser, level: 1),
      selectedTowerLevelUpCost: GameBalance.battleLevelUpCost(
        tower.characterLevel,
      ),
    );

    GameSnapshot noPriceSnapshot() => commandDeckSnapshot(
      selectedTower: const PlacedTower(
        id: 8,
        character: Character.haruto,
        position: GridPosition(4, 5),
      ),
      selectedTowerStats: GameBalance.towerStats(TowerType.laser, level: 1),
    );

    Future<void> pumpRadial(
      WidgetTester tester,
      GameSnapshot snapshot, {
      VoidCallback? onLevelUp,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        chromeHost(
          snapshot,
          towerAnchor: const Offset(195, 500),
          onInspectTower: () {},
          onLevelUp: onLevelUp,
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('shows the price and fires once when enabled', (tester) async {
      var levels = 0;
      await pumpRadial(tester, levelSnapshot(), onLevelUp: () => levels++);
      await tester.tap(findOrionTooltip('LV+ 100'));
      expect(levels, 1);
      expect(find.byKey(const ValueKey('radial-level-up')), findsOneWidget);
    });

    testWidgets('tier 3 and profile 40 caps stay independent', (tester) async {
      // Tier-3 tower below the profile cap: upgrade maxes, LV+ stays live.
      await pumpRadial(
        tester,
        levelSnapshot(
          tower: const PlacedTower(
            id: 8,
            character: Character.haruto,
            position: GridPosition(4, 5),
            level: 3,
          ),
        ),
        onLevelUp: () {},
      );
      expect(findOrionTooltip('Max level'), findsOneWidget);
      expect(findOrionTooltip('LV+ 100'), findsOneWidget);

      // Profile-40 tower at tier 1: LV+ maxes, upgrade stays live.
      await pumpRadial(
        tester,
        levelSnapshot(
          tower: const PlacedTower(
            id: 8,
            character: Character.haruto,
            position: GridPosition(4, 5),
            characterLevel: 40,
          ),
        ),
        onLevelUp: () {},
      );
      expect(find.text('Max'), findsWidgets);
      expect(findOrionTooltip('Upgrade 70'), findsOneWidget);
    });

    testWidgets('below-cap states without price or callback disable plainly', (
      tester,
    ) async {
      // Missing price below the cap: ordinary label, never MAX.
      await pumpRadial(tester, noPriceSnapshot(), onLevelUp: () {});
      expect(findOrionTooltip('LV+'), findsOneWidget);
      expect(find.text('Max'), findsNothing);

      // Missing callback below the cap: priced ordinary label, no fire.
      await pumpRadial(tester, levelSnapshot());
      final button = tester.widget<IconButton>(
        find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == 'LV+ 100',
        ),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('disables in wave without implying MAX', (tester) async {
      await pumpRadial(tester, levelSnapshot(phase: GamePhase.wave));
      expect(findOrionTooltip('LV+ 100'), findsOneWidget);
      final button = tester.widget<IconButton>(
        find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == 'LV+ 100',
        ),
      );
      expect(button.onPressed, isNull);
      expect(find.text('Max'), findsNothing);
    });
  });

  group('board Fit action (HPA-1180)', () {
    const fitKey = ValueKey('mission-board-fit');

    testWidgets('hidden at fit, shown zoomed bottom-right, tap resets once and '
        'absorbs the tap, with no extra viewport reserve', (tester) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var zoomed = false;
      var resets = 0;
      var backgroundTaps = 0;
      final camera = ValueNotifier<int>(0);
      addTearDown(camera.dispose);
      Rect? board;
      Widget host() => chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        onBackgroundTap: () => backgroundTaps++,
        onBoardViewportChanged: (rect) => board = rect,
        cameraListenable: camera,
        isBoardZoomed: () => zoomed,
        onResetBoardCamera: () => resets++,
      );

      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump();
      expect(find.byKey(fitKey), findsNothing, reason: 'hidden at fit');
      final idleBoard = board!;

      zoomed = true;
      camera.value++;
      await tester.pump();
      await tester.pump();
      expect(find.byKey(fitKey), findsOneWidget);
      expect(findOrionTooltip('Fit'), findsOneWidget);
      expect(board, idleBoard, reason: 'Fit adds no viewport reserve');

      final fitRect = tester.getRect(find.byKey(fitKey));
      expect(fitRect.width, 48);
      expect(fitRect.height, 48);
      expect(
        fitRect.right,
        closeTo(idleBoard.right - 12, 0.01),
        reason: 'Fit sits 12dp inside the measured viewport right edge',
      );
      expect(
        fitRect.bottom,
        closeTo(idleBoard.bottom - 12, 0.01),
        reason: 'Fit sits 12dp above the dock-side viewport edge',
      );
      _expectWithinViewport(tester, find.byKey(fitKey), _productViewport);

      await tester.tap(find.byKey(fitKey));
      await tester.pump();
      expect(resets, 1);
      expect(backgroundTaps, 0, reason: 'Fit must not forward to board');
    });

    testWidgets(
      'radial clears the Fit band at the clamped bottom-right corner; '
      'both actions stay tappable at 2x text scale',
      (tester) async {
        tester.view.physicalSize = _productViewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var resets = 0;
        final targeting = <TowerTargetingMode>[];
        final camera = ValueNotifier<int>(0);
        addTearDown(camera.dispose);
        await tester.pumpWidget(
          chromeHost(
            commandDeckSnapshot(
              selectedTower: const PlacedTower(
                id: 8,
                character: Character.haruto,
                position: GridPosition(4, 5),
              ),
              selectedTowerStats: GameBalance.towerStats(
                TowerType.laser,
                level: 1,
              ),
            ),
            // A large text scale widens Targeting past the point where
            // its centered surface reaches the Fit chip's band.
            textScaler: TextScaler.linear(2),
            towerAnchor: const Offset(382, 820),
            onInspectTower: () {},
            onTargetingChanged: targeting.add,
            cameraListenable: camera,
            isBoardZoomed: () => true,
            onResetBoardCamera: () => resets++,
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(find.byKey(fitKey), findsOneWidget);
        final fitRect = tester.getRect(find.byKey(fitKey));
        final targetingRect = tester.getRect(
          findOrionTooltip('Targeting: First. Change targeting'),
        );
        final overlap = fitRect.intersect(targetingRect);
        expect(
          overlap.isEmpty,
          isTrue,
          reason:
              'the radial must clear the Fit band so neither control '
              'covers the other at any text scale',
        );
        expect(
          targetingRect.bottom,
          lessThanOrEqualTo(fitRect.top + 0.01),
          reason: 'Targeting ends where the Fit chip begins',
        );
        await tester.tapAt(targetingRect.center);
        await tester.pump();
        expect(targeting, [TowerTargetingMode.strongest]);
        expect(resets, 0, reason: 'Fit must not steal the radial tap');

        // Fit remains tappable with the radial open in the same corner.
        await tester.tapAt(fitRect.center);
        await tester.pump();
        expect(resets, 1, reason: 'the radial must not cover Fit');
        expect(targeting, [TowerTargetingMode.strongest]);
      },
    );

    testWidgets(
      'short viewport caps the radial above the Fit band; both actions '
      'stay tappable after scrolling the radial',
      (tester) async {
        tester.view.physicalSize = const Size(390, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var resets = 0;
        final targeting = <TowerTargetingMode>[];
        final camera = ValueNotifier<int>(0);
        addTearDown(camera.dispose);
        await tester.pumpWidget(
          chromeHost(
            commandDeckSnapshot(
              selectedTower: const PlacedTower(
                id: 8,
                character: Character.haruto,
                position: GridPosition(4, 5),
              ),
              selectedTowerStats: GameBalance.towerStats(
                TowerType.laser,
                level: 1,
              ),
            ),
            textScaler: TextScaler.linear(2),
            towerAnchor: const Offset(382, 470),
            onInspectTower: () {},
            onTargetingChanged: targeting.add,
            cameraListenable: camera,
            isBoardZoomed: () => true,
            onResetBoardCamera: () => resets++,
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(find.byKey(fitKey), findsOneWidget);
        final fitRect = tester.getRect(find.byKey(fitKey));
        final scrollRect = tester.getRect(find.byType(SingleChildScrollView));
        expect(
          scrollRect.intersect(fitRect).isEmpty,
          isTrue,
          reason:
              'the radial scroll view must end above the Fit band '
              'even when it is taller than the space above Fit',
        );
        expect(scrollRect.bottom, lessThanOrEqualTo(fitRect.top + 0.01));

        // Scroll the capped radial to its end so Targeting is fully
        // inside the capped height, then both actions must work. Jump
        // (not drag) to the end: drag-arena outcomes vary with the
        // font metrics active mid-file, the layout under test does not.
        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          ),
        );
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
        await tester.pump();
        final targetingRect = tester.getRect(
          findOrionTooltip('Targeting: First. Change targeting'),
        );
        expect(
          targetingRect.intersect(fitRect).isEmpty,
          isTrue,
          reason: 'Targeting must clear Fit once scrolled into view',
        );
        expect(targetingRect.bottom, lessThanOrEqualTo(fitRect.top + 0.01));
        await tester.tapAt(targetingRect.center);
        await tester.pump();
        expect(targeting, [TowerTargetingMode.strongest]);
        expect(resets, 0, reason: 'Fit must not steal the radial tap');

        await tester.tapAt(fitRect.center);
        await tester.pump();
        expect(resets, 1, reason: 'the radial must not cover Fit');
        expect(targeting, [TowerTargetingMode.strongest]);
      },
    );

    testWidgets('gated by modal draft, terminal state and inspector', (
      tester,
    ) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> pumpFit(
        GameSnapshot snapshot, {
        bool hideToast = false,
      }) async {
        await tester.pumpWidget(
          chromeHost(
            snapshot,
            hideToast: hideToast,
            isBoardZoomed: () => true,
            onResetBoardCamera: () {},
          ),
        );
        await tester.pump();
        await tester.pump();
      }

      await pumpFit(commandDeckSnapshot());
      expect(find.byKey(fitKey), findsOneWidget);

      await pumpFit(
        commandDeckSnapshot(
          pendingRunModuleOffer: RunModuleOffer(
            offerId: 1,
            draftNumber: 1,
            draftTotal: 3,
            moduleIds: const [RunModuleId.heavyCaliber],
          ),
        ),
      );
      expect(find.byKey(fitKey), findsNothing, reason: 'draft modal');

      await pumpFit(commandDeckSnapshot(phase: GamePhase.lost));
      expect(find.byKey(fitKey), findsNothing, reason: 'terminal');

      await pumpFit(commandDeckSnapshot(), hideToast: true);
      expect(find.byKey(fitKey), findsNothing, reason: 'inspector modal');
    });

    testWidgets('stays inside the measured viewport after a resize', (
      tester,
    ) async {
      tester.view.physicalSize = _productViewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Rect? board;
      Widget host() => chromeHost(
        commandDeckSnapshot(nextWavePreview: commandDeckPreview()),
        onBoardViewportChanged: (rect) => board = rect,
        isBoardZoomed: () => true,
        onResetBoardCamera: () {},
      );

      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump();
      expect(find.byKey(fitKey), findsOneWidget);

      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump();
      expect(find.byKey(fitKey), findsOneWidget);
      final fitRect = tester.getRect(find.byKey(fitKey));
      expect(board, isNotNull);
      expect(fitRect.right, closeTo(board!.right - 12, 0.01));
      expect(fitRect.bottom, closeTo(board!.bottom - 12, 0.01));
      _expectWithinViewport(tester, find.byKey(fitKey), const Size(320, 568));
    });

    for (final locale in [
      const Locale('en'),
      const Locale('ja'),
      const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ]) {
      testWidgets('localized Fit label in $locale', (tester) async {
        tester.view.physicalSize = _productViewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final label = lookupAppLocalizations(locale).missionBoardFit;
        await tester.pumpWidget(
          chromeHost(
            commandDeckSnapshot(),
            locale: locale,
            isBoardZoomed: () => true,
            onResetBoardCamera: () {},
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.byKey(fitKey), findsOneWidget);
        expect(findOrionTooltip(label), findsOneWidget);
        expect(find.bySemanticsLabel(label), findsOneWidget);
        // The Patrol Map chip keeps its own key/label/behavior alongside.
        expect(
          findOrionTooltip(lookupAppLocalizations(locale).commonPatrolMap),
          findsOneWidget,
        );
      });
    }
  });
}
