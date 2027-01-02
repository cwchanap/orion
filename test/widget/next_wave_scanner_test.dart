import 'package:flame/flame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/assets/game_tower_variety_sheet.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_modifier_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/game_session.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/next_wave_scanner.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/util/format.dart';

import '../support/orion_finders.dart';
import '../support/command_deck_fixtures.dart';
import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';

/// Covers every style the fixture previews recommend, in a stable order.
const _squad = [
  Character.haruto,
  Character.mio,
  Character.rin,
  Character.elena,
];

Widget scannerHost(
  WavePreview preview, {
  bool disableAnimations = false,
  bool collapseRequested = false,
  List<String> modifierTitles = const ['Standard Conditions'],
  List<Character> squad = _squad,
}) {
  return MaterialApp(
    // The product app hides this banner; a fixture host must too, or the
    // parity evidence carries a stripe the shipped game never shows.
    debugShowCheckedModeBanner: false,
    theme: orionThemeData,
    // A Material ancestor: without one Flutter stamps its debug
    // underlines on every label, which is what made the 1c fixture
    // look like a styling bug. transparency paints nothing and adds
    // no layout.
    builder: (context, child) =>
        Material(type: MaterialType.transparency, child: child!),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Align(
        alignment: Alignment.topRight,
        child: NextWaveScanner(
          preview: preview,
          squad: squad,
          modifierTitles: modifierTitles,
          collapseRequested: collapseRequested,
          onStartWave: () {},
        ),
      ),
    ),
  );
}

/// Representative scene 1c preview: a multi-group convoy with traits, a
/// clear bonus, tower recommendations, and a stage modifier.
WavePreview representativePreview() {
  return WavePreview(
    waveNumber: 4,
    missionWaveTotal: 8,
    groups: [
      WavePreviewGroup(
        enemyCount: 12,
        archetype: EnemyArchetype.armoredDrone,
        traits: {EnemyTrait.armored, EnemyTrait.shielded},
      ),
      WavePreviewGroup(
        enemyCount: 4,
        archetype: EnemyArchetype.heavyDrone,
        traits: {EnemyTrait.heavy},
      ),
      WavePreviewGroup(
        enemyCount: 6,
        archetype: EnemyArchetype.basicDrone,
        traits: const {},
      ),
    ],
    traits: {EnemyTrait.armored, EnemyTrait.shielded, EnemyTrait.heavy},
    clearBonus: 45,
    recommendedTowerTypes: const [TowerType.railgun, TowerType.cryo],
  );
}

/// A real session on the shipped [stageId] at [waveIndex], earlier waves
/// completed and their module drafts resolved as a played battle reaches it.
GameSession sessionAtWave(String stageId, int waveIndex) {
  final session = GameSession.initial(
    stage: OrionCampaign.stageById(stageId),
    squad: {for (final member in _squad) member: 1},
  );
  for (var wave = 0; wave < waveIndex; wave += 1) {
    expect(session.startWave(), isTrue);
    session.finishActiveWave();
    final offer = session.pendingRunModuleOffer;
    if (offer != null) {
      expect(
        session.selectRunModule(
          offerId: offer.offerId,
          moduleId: offer.moduleIds.first,
        ),
        isTrue,
      );
    }
  }
  return session;
}

/// Opens the scanner on a preview from a real shipped session and captures it.
Future<void> captureOpenScanner(
  WidgetTester tester, {
  required String stageId,
  required int waveIndex,
  required int waveNumber,
  required double multiplier,
  required Size size,
  required String fileName,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await loadRealFonts();
  OrionArtDescriptor.resetSpriteCache();
  await tester.runAsync(() async {
    await Flame.images.load(GameSpriteSheet.fileName);
    await Flame.images.load(GameTowerVarietySheet.fileName);
    await Flame.images.load('orion_boss_sheet.png');
  });

  final session = sessionAtWave(stageId, waveIndex);
  final preview = session.snapshot().nextWavePreview!;
  expect(preview.waveNumber, waveNumber);
  expect(session.enemyHealthMultiplier, multiplier);
  expect(preview.enemyHealthMultiplier, multiplier);

  final boundaryKey = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: scannerHost(
        preview,
        squad: session.squad,
        modifierTitles: [
          for (final row in modifierRows(englishL10n, session.stage.modifiers))
            row.title,
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(findOrionTooltip('Expand next-wave scanner'));
  await tester.pumpAndSettle();
  final sceneContext = tester.element(find.byType(WaveScannerScene));
  await tester.runAsync(() async {
    await warmSceneImages(sceneContext, [
      'reactor_rim_ui/backdrops/command-center.png',
    ]);
    for (final member in session.squad) {
      await precacheImage(
        ResizeImage(
          AssetImage(
            'assets/images/${OrionArt.characterFace(member).fileName}',
          ),
          width: 112,
        ),
        sceneContext,
      );
    }
  });
  await tester.pump();

  if (multiplier > 1) {
    expect(
      find.text(englishL10n.scannerEnemyHealth(percent(multiplier - 1))),
      findsOneWidget,
    );
  } else {
    expect(find.textContaining('HEALTH'), findsNothing);
  }

  await tester.runAsync(() => captureReactorRimFixture(boundaryKey, fileName));
}

void main() {
  testWidgets(
    'scanner starts collapsed and a new preview resets it to collapsed',
    (tester) async {
      final first = commandDeckPreview(waveNumber: 1);
      await tester.pumpWidget(scannerHost(first));
      expect(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
        findsOneWidget,
      );
      expect(
        tester.getSize(
          find.byKey(const ValueKey('next-wave-scanner-collapsed')),
        ),
        const Size(48, 48),
      );
      expect(
        find.bySemanticsLabel(RegExp('New wave preview available')),
        findsOneWidget,
      );

      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
        findsOneWidget,
      );

      await tester.pumpWidget(scannerHost(first));
      expect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
        findsOneWidget,
      );

      await tester.pumpWidget(scannerHost(commandDeckPreview(waveNumber: 2)));
      expect(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'collapsed radar center expands even when the intercept hook claims',
    (tester) async {
      var interceptedPositions = <Offset>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          // A Material ancestor: without one Flutter stamps its debug
          // underlines on every label, which is what made the 1c fixture
          // look like a styling bug. transparency paints nothing and adds
          // no layout.
          builder: (context, child) =>
              Material(type: MaterialType.transparency, child: child!),
          home: Align(
            alignment: Alignment.topRight,
            child: NextWaveScanner(
              preview: commandDeckPreview(),
              squad: _squad,
              modifierTitles: const ['Standard Conditions'],
              collapseRequested: false,
              onCollapsedTapIntercept: (position) {
                interceptedPositions.add(position);
                return true;
              },
            ),
          ),
        ),
      );

      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();
      expect(interceptedPositions, isEmpty);
      expect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
        findsOneWidget,
      );
    },
  );

  testWidgets('collapsed tap expands when the intercept hook declines', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        // A Material ancestor: without one Flutter stamps its debug
        // underlines on every label, which is what made the 1c fixture
        // look like a styling bug. transparency paints nothing and adds
        // no layout.
        builder: (context, child) =>
            Material(type: MaterialType.transparency, child: child!),
        home: Align(
          alignment: Alignment.topRight,
          child: NextWaveScanner(
            preview: commandDeckPreview(),
            squad: _squad,
            modifierTitles: const ['Standard Conditions'],
            collapseRequested: false,
            onCollapsedTapIntercept: (_) => false,
          ),
        ),
      ),
    );

    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );
  });

  testWidgets(
    'collapsed control answers taps across its full bounds, not just the icon',
    (tester) async {
      var intercepted = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          // A Material ancestor: without one Flutter stamps its debug
          // underlines on every label, which is what made the 1c fixture
          // look like a styling bug. transparency paints nothing and adds
          // no layout.
          builder: (context, child) =>
              Material(type: MaterialType.transparency, child: child!),
          home: Align(
            alignment: Alignment.topRight,
            child: NextWaveScanner(
              preview: commandDeckPreview(),
              squad: _squad,
              modifierTitles: const ['Standard Conditions'],
              collapseRequested: false,
              onCollapsedTapIntercept: (_) {
                intercepted += 1;
                return true;
              },
            ),
          ),
        ),
      );

      // The bottom border band sits inside the 48dp control but outside the
      // painted radar icon; before the opaque gesture surface it joined no
      // gesture arena and silently blocked the board cell underneath.
      final rect = tester.getRect(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      );
      await tester.tapAt(Offset(rect.left + rect.width / 2, rect.bottom - 2));
      await tester.pumpAndSettle();

      expect(intercepted, 1);
      expect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
        findsNothing,
      );
    },
  );

  testWidgets('selection request collapses an explicitly opened scanner', (
    tester,
  ) async {
    final preview = commandDeckPreview();
    await tester.pumpWidget(scannerHost(preview));
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );

    await tester.pumpWidget(scannerHost(preview, collapseRequested: true));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );
  });

  testWidgets(
    'selection collapse releases the former expanded hit area immediately',
    (tester) async {
      var backgroundTaps = 0;
      final preview = commandDeckPreview();
      Widget host({required bool collapseRequested}) {
        return MaterialApp(
          // The product app hides this banner; a fixture host must too, or the
          // parity evidence carries a stripe the shipped game never shows.
          debugShowCheckedModeBanner: false,
          theme: orionThemeData,
          // A Material ancestor: without one Flutter stamps its debug
          // underlines on every label, which is what made the 1c fixture
          // look like a styling bug. transparency paints nothing and adds
          // no layout.
          builder: (context, child) =>
              Material(type: MaterialType.transparency, child: child!),
          home: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => backgroundTaps += 1,
                ),
              ),
              Align(
                alignment: Alignment.topRight,
                child: NextWaveScanner(
                  preview: preview,
                  squad: _squad,
                  modifierTitles: const ['Standard Conditions'],
                  collapseRequested: collapseRequested,
                ),
              ),
            ],
          ),
        );
      }

      await tester.pumpWidget(host(collapseRequested: false));
      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();
      final formerExpandedRect = tester.getRect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
      );

      await tester.pumpWidget(host(collapseRequested: true));
      await tester.pump(const Duration(milliseconds: 1));
      expect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('next-wave-scanner-collapsed')),
        findsOneWidget,
      );

      await tester.tapAt(formerExpandedRect.center);
      expect(backgroundTaps, 1);
    },
  );

  testWidgets('selection collapse releases the collapsed scanner hit area', (
    tester,
  ) async {
    var backgroundTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        // A Material ancestor: without one Flutter stamps its debug
        // underlines on every label, which is what made the 1c fixture
        // look like a styling bug. transparency paints nothing and adds
        // no layout.
        builder: (context, child) =>
            Material(type: MaterialType.transparency, child: child!),
        home: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => backgroundTaps += 1,
              ),
            ),
            Align(
              alignment: Alignment.topRight,
              child: NextWaveScanner(
                preview: commandDeckPreview(),
                squad: _squad,
                modifierTitles: const ['Standard Conditions'],
                collapseRequested: true,
              ),
            ),
          ],
        ),
      ),
    );

    final collapsedRect = tester.getRect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
    );
    await tester.tapAt(collapsedRect.center);

    expect(backgroundTaps, 1);
  });

  testWidgets('Brood Mother group renders an art-led preview row', (
    tester,
  ) async {
    final bossPreview = commandDeckPreview(
      groups: [
        WavePreviewGroup(
          enemyCount: 1,
          traits: {EnemyTrait.swarm},
          boss: GameBalance.swarmQueen,
        ),
      ],
    );
    await tester.pumpWidget(scannerHost(bossPreview));
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Brood Mother'), findsOneWidget);
    // The boss card renders because the previewed wave itself is inbound.
    expect(find.text('WAVE 1 · BOSS'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('preview-group-0')),
        matching: find.byType(OrionAtlasSprite),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(WaveScannerScene),
        matching: find.byIcon(Icons.change_history),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an earlier preview does not leak the final-wave boss', (
    tester,
  ) async {
    // The boss card must stay scoped to what the previewed wave actually
    // brings — the Gatebreaker belongs to the stage finale, not wave 4.
    await tester.pumpWidget(scannerHost(representativePreview()));
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('12 Scrap-plated Walkers'), findsOneWidget);
    expect(find.textContaining('BOSS'), findsNothing);
    expect(find.bySemanticsLabel('Gatebreaker'), findsNothing);
  });

  testWidgets('mapped trait badges render their atlas descriptors', (
    tester,
  ) async {
    final armoredPreview = commandDeckPreview(
      groups: [
        WavePreviewGroup(
          enemyCount: 4,
          archetype: EnemyArchetype.armoredDrone,
          traits: {EnemyTrait.armored},
        ),
      ],
    );
    await tester.pumpWidget(scannerHost(armoredPreview));
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();

    final mappedTrait = find.bySemanticsLabel('Scrap-plated trait');
    expect(mappedTrait, findsOneWidget);
    expect(
      find.descendant(of: mappedTrait, matching: find.byType(OrionAtlasSprite)),
      findsOneWidget,
    );
  });

  testWidgets('expanded preview exposes its details within the scanner frame', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      final preview = commandDeckPreview(
        waveNumber: 3,
        groups: [
          WavePreviewGroup(
            enemyCount: 8,
            archetype: EnemyArchetype.armoredDrone,
            traits: {
              EnemyTrait.armored,
              EnemyTrait.shielded,
              EnemyTrait.regen,
              EnemyTrait.heavy,
              EnemyTrait.swarm,
            },
          ),
          WavePreviewGroup(
            enemyCount: 2,
            archetype: EnemyArchetype.basicDrone,
            traits: const {},
          ),
        ],
        traits: {
          EnemyTrait.armored,
          EnemyTrait.shielded,
          EnemyTrait.regen,
          EnemyTrait.heavy,
          EnemyTrait.swarm,
        },
        clearBonus: 45,
        recommendedTowerTypes: const [TowerType.laser, TowerType.rocket],
      );
      await tester.pumpWidget(scannerHost(preview));
      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();

      final frame = tester.getRect(
        find.byKey(const ValueKey('next-wave-scanner-expanded')),
      );
      expect(frame.width, equals(800));
      expect(frame.height, equals(600));
      // Details scroll vertically; the convoy has its own horizontal scroll.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is SingleChildScrollView &&
              widget.scrollDirection == Axis.vertical,
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('8 Scrap-plated Walkers'), findsOneWidget);
      expect(find.bySemanticsLabel('2 Walkers'), findsOneWidget);
      expect(find.bySemanticsLabel('Scrap-plated trait'), findsOneWidget);
      expect(find.bySemanticsLabel('Ice-shelled trait'), findsOneWidget);
      expect(find.bySemanticsLabel('Regrowing trait'), findsOneWidget);
      expect(find.bySemanticsLabel('Crawlers trait'), findsOneWidget);
      expect(find.bySemanticsLabel('Brute trait'), findsOneWidget);
      expect(find.bySemanticsLabel('Clear bonus 45 gold'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Recommended members: Haruto, Mio'),
        findsOneWidget,
      );
      expect(find.text('Standard Conditions'), findsOneWidget);
      expect(find.bySemanticsLabel('Haruto face'), findsOneWidget);
      expect(find.bySemanticsLabel('Mio face'), findsOneWidget);
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'convoy preview keeps identifiable group rows, adjacent counts, prominent art',
    (tester) async {
      await tester.pumpWidget(
        scannerHost(
          representativePreview(),
          modifierTitles: const ['Ion Storm'],
        ),
      );
      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();

      // Group rows stay individually identifiable.
      for (var index = 0; index < 3; index++) {
        expect(find.byKey(ValueKey('preview-group-$index')), findsOneWidget);
      }

      // The count stays adjacent to its own group row.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('preview-group-0')),
          matching: find.text('×12'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('preview-group-1')),
          matching: find.text('×4'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('preview-group-2')),
          matching: find.text('×6'),
        ),
        findsOneWidget,
      );

      // Enemy art leads each row prominently.
      final groupArt = tester.getSize(
        find
            .descendant(
              of: find.byKey(const ValueKey('preview-group-0')),
              matching: find.byType(OrionAtlasSprite),
            )
            .first,
      );
      expect(groupArt.shortestSide, greaterThanOrEqualTo(40));

      // Recommendation/modifier sections stay discoverable by label.
      expect(find.text('RECOMMENDED COUNTERS'), findsOneWidget);
      expect(find.text('Ion Storm'), findsOneWidget);

      // Recommended counters stay art-led with an affirmative mark each —
      // resolved to squad members in squad order (Rin is cryo, Elena
      // railgun).
      final counters = find.bySemanticsLabel('Recommended members: Rin, Elena');
      expect(counters, findsOneWidget);
      final counterArt = tester.getSize(
        find
            .descendant(of: counters, matching: find.byType(OrionAtlasSprite))
            .first,
      );
      expect(counterArt.shortestSide, greaterThanOrEqualTo(24));
      // Each recommended member card resolves its own face descriptor at
      // the unchanged 56x56 slot.
      for (final member in [Character.rin, Character.elena]) {
        expect(
          find.descendant(
            of: counters,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is OrionAtlasSprite &&
                  identical(widget.art, OrionArt.characterFace(member)) &&
                  widget.size == const Size.square(56),
            ),
          ),
          findsOneWidget,
          reason: '${member.name} must show its face at 56x56',
        );
      }
      expect(
        find.descendant(of: counters, matching: find.byIcon(Icons.check)),
        findsNWidgets(2),
      );
    },
  );

  testWidgets('group trait badges render as readable chips', (tester) async {
    final armoredPreview = commandDeckPreview(
      groups: [
        WavePreviewGroup(
          enemyCount: 4,
          archetype: EnemyArchetype.armoredDrone,
          traits: {EnemyTrait.armored},
        ),
      ],
    );
    await tester.pumpWidget(scannerHost(armoredPreview));
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();

    final badge = find.bySemanticsLabel('Scrap-plated trait');
    expect(badge, findsOneWidget);
    expect(tester.getSize(badge).height, greaterThanOrEqualTo(20));
  });

  testWidgets('capture scene 1c fixture', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Representative scene 1c state: expanded scanner over a multi-group
    // convoy with traits, clear bonus, recommendations, and a modifier.
    // Real Roboto so the evidence shows true text metrics.
    await loadRealFonts();
    // The memo can hold a pending future from an earlier cold-cache test
    // in this process; clear it so this fixture's warmed cache is used.
    OrionArtDescriptor.resetSpriteCache();
    // Image decode is real async engine work that cannot complete under the
    // test FakeAsync zone; pre-warm the Flame cache (keyed by file name, the
    // same keys the OrionArt descriptors use) so enemy/tower art renders.
    await tester.runAsync(() async {
      await Flame.images.load(GameSpriteSheet.fileName);
      await Flame.images.load(GameTowerVarietySheet.fileName);
      await Flame.images.load('orion_boss_sheet.png');
    });
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: scannerHost(
          representativePreview(),
          modifierTitles: const ['Ion Storm'],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pumpAndSettle();

    await tester.runAsync(
      () => warmSceneImages(tester.element(find.byType(WaveScannerScene)), [
        'reactor_rim_ui/backdrops/command-center.png',
      ]),
    );
    await tester.pump();
    // No-op unless ORION_CAPTURE_DIR is set. runAsync: PNG encoding is
    // real async engine work and deadlocks the FakeAsync zone otherwise.
    await tester.runAsync(
      () => captureReactorRimFixture(boundaryKey, 'fixture-1c.png'),
    );
  });

  testWidgets('collapsed semantics include next wave and total enemy count', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        scannerHost(commandDeckPreview(waveNumber: 3, missionWaveTotal: 8)),
      );
      expect(
        find.bySemanticsLabel(
          RegExp(r'Next wave 3 of 8.*8 enemies', caseSensitive: false),
        ),
        findsOneWidget,
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'collapsed and expanded endless scanners announce the wave without a total',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          scannerHost(
            commandDeckPreview(waveNumber: 12, missionWaveTotal: null),
          ),
        );
        expect(
          find.bySemanticsLabel(
            'New wave preview available. Next wave 12. 8 enemies.',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp(r'of \d+', caseSensitive: false)),
          findsNothing,
        );

        await tester.tap(findOrionTooltip('Expand next-wave scanner'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Next wave 12'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'of \d+', caseSensitive: false)),
          findsNothing,
        );
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'scanner calls out scaled enemy health only above the base multiplier',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        // A preview at the base 1x multiplier shows no scaling callout. The
        // wave number stays fixed across both pumps so a preview change does
        // not collapse the expanded scene between assertions.
        await tester.pumpWidget(
          scannerHost(
            commandDeckPreview(missionWaveTotal: null, waveNumber: 12),
          ),
        );
        await tester.tap(findOrionTooltip('Expand next-wave scanner'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(RegExp('Enemies.*health')), findsNothing);

        // Loop 1's exact 1.6 multiplier rounds to +60%.
        await tester.pumpWidget(
          scannerHost(
            commandDeckPreview(
              waveNumber: 12,
              missionWaveTotal: null,
              enemyHealthMultiplier: 1.6,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Enemies +60% health'), findsOneWidget);
        expect(find.text('ENEMIES +60% HEALTH'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'scanner opens a full scene and keeps its close action available',
    (tester) async {
      await tester.pumpWidget(scannerHost(commandDeckPreview()));
      expect(find.byType(OrionSurface), findsWidgets);
      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();
      expect(find.byType(WaveScannerScene), findsOneWidget);
      expect(find.byType(OrionSurface), findsWidgets);
      await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
      await tester.pump();
      expect(find.byType(WaveScannerScene), findsNothing);
    },
  );
  testWidgets('reduced motion expands and collapses after one pump', (
    tester,
  ) async {
    await tester.pumpWidget(
      scannerHost(commandDeckPreview(), disableAnimations: true),
    );
    await tester.tap(findOrionTooltip('Expand next-wave scanner'));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-expanded')),
      findsOneWidget,
    );

    await tester.tap(findOrionTooltip('Collapse next-wave scanner'));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('next-wave-scanner-collapsed')),
      findsOneWidget,
    );
  });

  testWidgets('endless intel past the scripted count shows scaling, not a '
      'denominator', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        scannerHost(
          commandDeckPreview(
            waveNumber: 9,
            missionWaveTotal: null,
            enemyHealthMultiplier: 1.6,
          ),
        ),
      );
      await tester.tap(findOrionTooltip('Expand next-wave scanner'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel(RegExp('of 8')), findsNothing);
      expect(find.bySemanticsLabel('Enemies +60% health'), findsOneWidget);
      expect(find.text('ENEMIES +60% HEALTH'), findsOneWidget);
    } finally {
      handle.dispose();
    }
  });

  // Captures the open scanner from real shipped sessions: The Cold Heart wave
  // 8 shows the climb's +600% line, Frozen Rail Yard wave 3 shows a mixed
  // convoy at the climb's +86% line, Ember Road wave 2 shows no health line.
  // No-op unless ORION_CAPTURE_DIR is set.
  for (final route in const [
    (
      stageId: 'singularity-core',
      waveIndex: 7,
      waveNumber: 8,
      multiplier: 7.0,
      slug: 'singularity-core-wave8',
    ),
    (
      stageId: 'nebula-relay',
      waveIndex: 2,
      waveNumber: 3,
      multiplier: 13 / 7,
      slug: 'nebula-relay-wave3',
    ),
    (
      stageId: 'outpost-alpha',
      waveIndex: 1,
      waveNumber: 2,
      multiplier: 1.0,
      slug: 'outpost-alpha-wave2',
    ),
  ]) {
    for (final size in const [Size(390, 844), Size(320, 568)]) {
      final width = size.width.toInt();
      final height = size.height.toInt();
      testWidgets(
        'capture open scanner for ${route.slug} at ${width}x$height',
        (tester) async {
          await captureOpenScanner(
            tester,
            stageId: route.stageId,
            waveIndex: route.waveIndex,
            waveNumber: route.waveNumber,
            multiplier: route.multiplier,
            size: size,
            fileName: 'scanner-${route.slug}-${width}x$height.png',
          );
        },
      );
    }
  }
}
