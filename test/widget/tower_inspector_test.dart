import 'dart:math' as math;
import 'dart:ui' show CheckedState, Tristate;

import 'package:flame/flame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/assets/game_sprite_sheet.dart';
import 'package:orion/game/assets/game_tower_variety_sheet.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/game/ui/tower_inspector.dart';
import 'package:orion/game/ui/tower_stat_scale.dart';
import 'package:orion/game/util/format.dart';

import '../support/command_deck_fixtures.dart';
import '../support/orion_finders.dart';
import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';

double? _statBarFill(WidgetTester tester, ValueKey<String> rowKey) {
  final row = find.byKey(rowKey);
  final linear = tester
      .widgetList<LinearProgressIndicator>(
        find.descendant(
          of: row,
          matching: find.byType(LinearProgressIndicator),
        ),
      )
      .toList();
  if (linear.isNotEmpty) return linear.single.value;
  final fractional = tester
      .widgetList<FractionallySizedBox>(
        find.descendant(of: row, matching: find.byType(FractionallySizedBox)),
      )
      .toList();
  if (fractional.isNotEmpty) return fractional.single.widthFactor;
  return null;
}

void main() {
  testWidgets('inspector uses resolved costs and invokes public callbacks', (
    tester,
  ) async {
    const tower = PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
    );
    final resolved = GameBalance.towerStats(TowerType.laser, level: 1);
    var upgrades = 0;
    var sells = 0;
    TowerTargetingMode? targeting;

    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: TowerInspector(
          snapshot: commandDeckSnapshot(
            gold: 9999,
            selectedTower: tower,
            selectedTowerStats: resolved,
          ),
          onUpgrade: () => upgrades++,
          onTargetingChanged: (mode) => targeting = mode,
          onSell: () => sells++,
          sellRefund: 41,
        ),
      ),
    );

    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      expect(
        find.bySemanticsLabel('Damage ${number(resolved.damage)}'),
        findsOneWidget,
      );
      expect(find.text('Upgrade ${resolved.upgradeCost}'), findsOneWidget);
      expect(
        tester
            .widget<OrionPrimaryButton>(
              find.descendant(
                of: find.byKey(const ValueKey('tower-upgrade')),
                matching: find.byType(OrionPrimaryButton),
              ),
            )
            .variant,
        OrionButtonVariant.primary,
      );
      expect(find.text('+41'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tower-upgrade')));
      await tester.tap(find.byKey(const ValueKey('tower-target-strongest')));
      await tester.ensureVisible(find.byKey(const ValueKey('tower-sell')));
      final hold = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-sell'))),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 900));
      await hold.up();
      expect(upgrades, 1);
      expect(targeting, TowerTargetingMode.strongest);
      expect(sells, 1);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('inspector renders every resolved stat and secondary value', (
    tester,
  ) async {
    final stats = GameBalance.towerStats(
      TowerType.cryo,
      level: 1,
    ).copyWith(damage: 9.5, fireInterval: 0.57, range: 151, slowDuration: 2.7);
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: TowerInspector(
          snapshot: commandDeckSnapshot(
            selectedTower: const PlacedTower(
              id: 7,
              character: Character.jin,
              position: GridPosition(2, 3),
            ),
            selectedTowerStats: stats,
          ),
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
          sellRefund: 41,
        ),
      ),
    );

    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      expect(
        find.bySemanticsLabel('Damage ${number(stats.damage)}'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Fire ${cadence(stats.fireInterval)}s'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Range ${number(stats.range)}'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Slow ${number(stats.slowDuration)}s'),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('active-wave selection disables every mutation action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final tower in [
        const PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
        ),
        const PlacedTower(
          id: 8,
          character: Character.haruto,
          position: GridPosition(2, 3),
          level: 2,
        ),
      ]) {
        var upgrades = 0;
        var targets = 0;
        var sells = 0;
        final stats = GameBalance.towerStats(tower.type, level: tower.level);
        await tester.pumpWidget(
          MaterialApp(
            theme: orionThemeData,
            home: TowerInspector(
              snapshot: commandDeckSnapshot(
                phase: GamePhase.wave,
                gold: 9999,
                selectedTower: tower,
                selectedTowerStats: stats,
              ),
              onUpgrade: () => upgrades++,
              onTargetingChanged: (_) => targets++,
              onSell: () => sells++,
              sellRefund: 41,
            ),
          ),
        );

        final actionKeys = <String>[
          if (tower.canUpgrade) 'tower-upgrade',
          // One merged upgrade action; the tier-3 signature is applied by
          // the same 'tower-upgrade' action, never a second control.
          'tower-target-strongest',
          'tower-sell',
        ];
        for (final key in actionKeys) {
          final action = find.byKey(ValueKey(key));
          expect(action, findsOneWidget, reason: key);
          final flags = tester
              .getSemantics(action)
              .getSemanticsData()
              .flagsCollection;
          expect(flags.isEnabled, Tristate.isFalse, reason: key);
          await tester.ensureVisible(action);
          await tester.tap(action);
        }

        expect((upgrades, targets, sells), (0, 0, 0));
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('null resolved stats omit bars and disable progression', (
    tester,
  ) async {
    final tower = const PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: TowerInspector(
          snapshot: commandDeckSnapshot(
            selectedTower: tower,
            selectedTowerStats: null,
          ),
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
          sellRefund: 41,
        ),
      ),
    );

    expect(find.byKey(const ValueKey('tower-stat-damage')), findsNothing);
    expect(find.byKey(const ValueKey('tower-stat-fire')), findsNothing);
    expect(find.byKey(const ValueKey('tower-stat-range')), findsNothing);
    final semantics = tester.ensureSemantics();
    try {
      final flags = tester
          .getSemantics(find.byKey(const ValueKey('tower-upgrade')))
          .getSemanticsData()
          .flagsCollection;
      expect(flags.isEnabled, Tristate.isFalse);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('max-level inspector shows Max instead of progression actions', (
    tester,
  ) async {
    final tower = const PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
      level: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: TowerInspector(
          snapshot: commandDeckSnapshot(
            selectedTower: tower,
            selectedTowerStats: GameBalance.towerStats(
              tower.type,
              level: tower.level,
              specialization: tower.specialization,
            ),
          ),
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
          sellRefund: 41,
        ),
      ),
    );

    expect(find.text('Max'), findsOneWidget);
    expect(find.byKey(const ValueKey('tower-upgrade')), findsNothing);
    // The tier-3 header names the member's canonical signature, not the
    // legacy specialization label.
    expect(
      find.textContaining(
        'Tier 3 • ${tower.character.signatureName(englishL10n)}',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(tower.character.signature.label(englishL10n)),
      findsNothing,
    );
    for (final specialization in GameBalance.specializationsFor(tower.type)) {
      expect(
        find.byKey(ValueKey('tower-specialization-${specialization.name}')),
        findsNothing,
      );
    }
  });

  testWidgets('L2 inspector: dominant hero art, fixed signature panel', (
    tester,
  ) async {
    // Representative scene 1d state: a level-2 member whose fixed signature
    // preview is visible next to the tier-2→3 upgrade action.
    final tower = const PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
      level: 2,
    );
    final stats = GameBalance.towerStats(tower.type, level: tower.level);
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: TowerInspector(
          snapshot: commandDeckSnapshot(
            gold: 9999,
            selectedTower: tower,
            selectedTowerStats: stats,
          ),
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
          sellRefund: 84,
        ),
      ),
    );

    // Tower art dominates the header instead of sitting inline at icon size.
    final heroArt = tester.getSize(
      find
          .descendant(
            of: find.byKey(const ValueKey('tower-inspector-hero')),
            matching: find.byType(OrionAtlasSprite),
          )
          .first,
    );
    expect(heroArt.shortestSide, greaterThanOrEqualTo(56));
    // The avatar resolves the member's face at its unchanged 56x56 slot.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-inspector-hero')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is OrionAtlasSprite &&
              identical(widget.art, OrionArt.characterFace(tower.character)) &&
              widget.size == const Size(56, 56),
        ),
      ),
      findsOneWidget,
      reason: 'the inspector avatar must show the member face at 56x56',
    );

    // The fixed signature surfaces under its own section label — there is
    // no free choice, only the member's signature applied at tier 3.
    expect(find.text('SIGNATURE - TIER 3'), findsOneWidget);

    // The signature panel names the member's one fixed signature by its
    // canonical character signature name — never the legacy specialization
    // label — and keeps the role sentence.
    final panel = find.byKey(
      ValueKey('tower-signature-${tower.character.signature.name}'),
    );
    expect(panel, findsOneWidget);
    expect(
      find.descendant(
        of: panel,
        matching: find.text(
          tower.character.signatureName(englishL10n).toUpperCase(),
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(tower.character.signature.label(englishL10n)),
      findsNothing,
      reason: 'the legacy specialization label must stay off the panel',
    );

    // The tier-2->3 upgrade action carries the signature price.
    await tester.ensureVisible(find.byKey(const ValueKey('tower-upgrade')));
    expect(find.text('Upgrade ${stats.specializationCost}'), findsOneWidget);

    // Existing gauge pipeline stays TowerStatScale-driven, restyled with
    // per-stat accents and a readable gauge height.
    final scale = TowerStatScale.forType(tower.type);
    final damageBar = _statBarFill(tester, const ValueKey('tower-stat-damage'));
    expect(damageBar, scale.damageFill(stats));
  });

  testWidgets('capture scene 1d fixture', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Representative scene 1d state: L2 member with the signature preview
    // affordable. Real Roboto so the evidence shows true metrics.
    await loadRealFonts();
    // The memo can hold a pending future from an earlier cold-cache test
    // in this process; clear it so this fixture's warmed cache is used.
    OrionArtDescriptor.resetSpriteCache();
    // Image decode is real async engine work that cannot complete under the
    // test FakeAsync zone; pre-warm the Flame cache (keyed by file name, the
    // same keys the OrionArt descriptors use) so tower art renders.
    await tester.runAsync(() async {
      await Flame.images.load(GameSpriteSheet.fileName);
      await Flame.images.load(GameTowerVarietySheet.fileName);
    });
    final tower = const PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
      level: 2,
    );
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          theme: orionThemeData,
          // Evidence frame: hide the debug CheckedModeBanner that would
          // otherwise stamp the top-right corner of the capture.
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: OrionUiTheme.dark.voidBlack,
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TowerInspector(
                  snapshot: commandDeckSnapshot(
                    gold: 9999,
                    selectedTower: tower,
                    selectedTowerStats: GameBalance.towerStats(
                      tower.type,
                      level: tower.level,
                    ),
                  ),
                  onUpgrade: () {},
                  onTargetingChanged: (_) {},
                  onSell: () {},
                  sellRefund: 84,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('tower-inspector'))).top,
      greaterThanOrEqualTo(300),
      reason: 'The inspector should leave the upper battlefield visible.',
    );

    // No-op unless ORION_CAPTURE_DIR is set. runAsync: PNG encoding is
    // real async engine work and deadlocks the FakeAsync zone otherwise.
    await tester.runAsync(
      () => captureReactorRimFixture(boundaryKey, 'fixture-1d.png'),
    );
  });

  testWidgets('inspector is a scene-covering sheet surface', (tester) async {
    const tower = PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: TowerInspector(
          snapshot: commandDeckSnapshot(
            selectedTower: tower,
            selectedTowerStats: GameBalance.towerStats(
              tower.type,
              level: tower.level,
            ),
          ),
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
          sellRefund: 41,
        ),
      ),
    );

    expect(
      tester.widget<OrionSurface>(find.byType(OrionSurface)).role,
      OrionSurfaceRole.sheet,
    );
    expect(find.byKey(const ValueKey('tower-inspector')), findsOneWidget);
  });

  testWidgets('inspector caps height and scrolls internally on a phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tower = const PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
      level: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: TowerInspector(
          snapshot: commandDeckSnapshot(
            selectedTower: tower,
            selectedTowerStats: GameBalance.towerStats(
              tower.type,
              level: tower.level,
            ),
          ),
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
          sellRefund: 84,
        ),
      ),
    );

    final inspector = tester.getRect(
      find.byKey(const ValueKey('tower-inspector')),
    );
    expect(inspector.height, lessThanOrEqualTo(600));
    expect(find.byType(Scrollable), findsWidgets);

    for (final mode in TowerTargetingMode.values) {
      final chip = tester.getRect(
        find.byKey(ValueKey('tower-target-${mode.name}')),
      );
      expect(chip.width, greaterThanOrEqualTo(48), reason: mode.name);
      expect(chip.height, greaterThanOrEqualTo(48), reason: mode.name);
    }
  });
  group('progression previews', () {
    Future<void> pumpInspector(
      WidgetTester tester, {
      required PlacedTower tower,
      required TowerStats stats,
      TowerStats? upgradeStats,
      int? levelCost,
      TowerStats? levelStats,
      int gold = 9999,
      VoidCallback? onUpgrade,
      VoidCallback? onLevelUp,
      Locale? locale,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: TowerInspector(
            snapshot: commandDeckSnapshot(
              gold: gold,
              selectedTower: tower,
              selectedTowerStats: stats,
              selectedTowerUpgradeStats: upgradeStats,
              selectedTowerLevelUpCost: levelCost,
              selectedTowerLevelStats: levelStats,
            ),
            onUpgrade: onUpgrade ?? () {},
            onLevelUp: onLevelUp,
            onTargetingChanged: (_) {},
            onSell: () {},
            sellRefund: 41,
          ),
        ),
      );
    }

    Finder inPreview(String key, String text) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.textContaining(text, findRichText: true),
    );

    testWidgets('compact level-one upgrade preview is not cut off', (
      tester,
    ) async {
      await loadRealFonts();
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
      );
      await pumpInspector(
        tester,
        tower: tower,
        stats: GameBalance.towerStats(TowerType.laser, level: 1),
        upgradeStats: GameBalance.towerStats(TowerType.laser, level: 2),
      );
      await tester.pumpAndSettle();
      final viewport = tester.getRect(
        find.byKey(const ValueKey('tower-inspector-scroll')),
      );
      final lastStatFinder = inPreview(
        'tower-upgrade-preview',
        'SHOT SPEED 420 → 460',
      );
      // The upgrade preview must fit the initial fold: on opening, the
      // whole sheet — targeting grid, stat row and preview — reads without
      // scrolling at compact width.
      final lastStat = tester.getRect(lastStatFinder);
      expect(lastStat.bottom, lessThanOrEqualTo(viewport.bottom));
      expect(find.byKey(const ValueKey('tower-upgrade')), findsOneWidget);
    });

    testWidgets('level-up stays disabled below profile level 1 despite a '
        'price', (tester) async {
      await loadRealFonts();
      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
        characterLevel: 0,
      );
      var levels = 0;
      final stats = GameBalance.towerStats(TowerType.laser, level: 1);
      await pumpInspector(
        tester,
        tower: tower,
        stats: stats,
        levelCost: 100,
        levelStats: stats.scaleDamageChannels(1.05),
        onLevelUp: () => levels++,
      );
      await tester.pumpAndSettle();
      final semantics = tester.widget<Semantics>(
        find.byKey(const ValueKey('tower-level-up')),
      );
      expect(
        semantics.properties.enabled,
        isFalse,
        reason: 'out-of-band characterLevel < 1 must match the radial gate',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('tower-level-up')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tower-level-up')));
      await tester.pump();
      expect(levels, 0);
    });

    testWidgets('overflowing inspector exposes a persistent scroll indicator', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const tower = PlacedTower(
        id: 7,
        character: Character.tetsuo,
        position: GridPosition(2, 3),
        level: 2,
      );
      await pumpInspector(
        tester,
        tower: tower,
        stats: GameBalance.towerStats(TowerType.droneBay, level: 2),
        upgradeStats: GameBalance.towerStats(
          TowerType.droneBay,
          level: 3,
          specialization: Character.tetsuo.signature,
        ),
      );
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('tower-inspector-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      final scrollbar = tester.widget<Scrollbar>(find.byType(Scrollbar));
      expect(scrollbar.thumbVisibility, isTrue);
    });

    testWidgets('level 1 shows changed stats beside the upgrade action', (
      tester,
    ) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
      );
      final current = GameBalance.towerStats(TowerType.laser, level: 1);
      final next = GameBalance.towerStats(TowerType.laser, level: 2);
      var upgrades = 0;
      await pumpInspector(
        tester,
        tower: tower,
        stats: current,
        upgradeStats: next,
        onUpgrade: () => upgrades++,
      );

      expect(find.text('UPGRADE - TIER 2'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tower-upgrade-preview')),
        findsOneWidget,
      );
      expect(inPreview('tower-upgrade-preview', 'DAMAGE'), findsOneWidget);
      expect(inPreview('tower-upgrade-preview', '12 → 18'), findsOneWidget);
      expect(
        inPreview('tower-upgrade-preview', '0.42s → 0.34s'),
        findsOneWidget,
      );
      expect(inPreview('tower-upgrade-preview', '145 → 160'), findsOneWidget);
      expect(
        inPreview('tower-upgrade-preview', 'SHOT SPEED 420 → 460'),
        findsOneWidget,
      );
      expect(find.text('Upgrade ${current.upgradeCost}'), findsOneWidget);

      final semantics = tester.ensureSemantics();
      try {
        expect(
          find.bySemanticsLabel(
            'Upgrade preview. Damage 12 to 18. '
            'Fire 0.42 seconds to 0.34 seconds. Range 145 to 160. '
            'Shot speed 420 to 460',
          ),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }

      await tester.ensureVisible(find.byKey(const ValueKey('tower-upgrade')));
      await tester.tap(find.byKey(const ValueKey('tower-upgrade')));
      expect(upgrades, 1);
    });

    testWidgets(
      'the spoken preview joins its rows with the language separator',
      (tester) async {
        const tower = PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
        );
        await pumpInspector(
          tester,
          tower: tower,
          stats: GameBalance.towerStats(TowerType.laser, level: 1),
          upgradeStats: GameBalance.towerStats(TowerType.laser, level: 2),
          locale: AppLanguage.ja.locale,
        );

        final semantics = tester.ensureSemantics();
        try {
          // Japanese ends each row with its own full stop, not an English one.
          expect(
            find.bySemanticsLabel(
              RegExp(r'^強化のプレビュー。.+、12から18。.+、0\.42秒から0\.34秒。.+、145から160。'),
            ),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel(RegExp(r'\. ')), findsNothing);
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets('upgrade preview includes tower-specific mechanics', (
      tester,
    ) async {
      const expected = {
        TowerType.gravityWell: ['FIELD 72 → 86', 'FIELD TIME 2s → 2.5s'],
        TowerType.droneBay: [
          'DRONES 2 → 3',
          'MAX DRONES 4 → 6',
          'DRONE LIFE 4s → 4.5s',
          'DRONE FIRE 0.65s → 0.58s',
        ],
        TowerType.cryo: ['SLOW 1.4s → 2s', 'SLOW POWER 38% → 52%'],
        TowerType.ionChain: ['CHAIN RANGE 85 → 95', 'CHAIN DMG 72% → 76%'],
        TowerType.nanite: ['CORRODE TIME 2.5s → 3.2s', 'SHRED 12% → 18%'],
      };
      for (final MapEntry(key: type, value: rows) in expected.entries) {
        await pumpInspector(
          tester,
          tower: PlacedTower(
            id: 7,
            character: Character.values.firstWhere(
              (member) => member.style == type,
            ),
            position: const GridPosition(2, 3),
          ),
          stats: GameBalance.towerStats(type, level: 1),
          upgradeStats: GameBalance.towerStats(type, level: 2),
        );
        for (final row in rows) {
          expect(
            inPreview('tower-upgrade-preview', row),
            findsOneWidget,
            reason: '${type.name}: $row',
          );
        }
      }

      final semantics = tester.ensureSemantics();
      try {
        // The last pumped tower is the Nanite one.
        expect(
          find.bySemanticsLabel(
            RegExp(
              r'^Upgrade preview\. .*Corrode time 2\.5 seconds to '
              r'3\.2 seconds\. Shred 12% to 18%$',
            ),
          ),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('signature preview keeps the inspector metrics', (
      tester,
    ) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.tetsuo,
        position: GridPosition(2, 3),
        level: 2,
      );
      await pumpInspector(
        tester,
        tower: tower,
        stats: GameBalance.towerStats(TowerType.droneBay, level: 2),
        upgradeStats: GameBalance.towerStats(
          TowerType.droneBay,
          level: 3,
          specialization: Character.tetsuo.signature,
        ),
      );

      expect(inPreview('tower-upgrade-preview', 'DRONE DMG'), findsOneWidget);
    });

    testWidgets('unchanged values are hidden from the comparison', (
      tester,
    ) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.jin,
        position: GridPosition(2, 3),
      );
      final current = GameBalance.towerStats(TowerType.cryo, level: 1);
      await pumpInspector(
        tester,
        tower: tower,
        stats: current,
        upgradeStats: current.copyWith(damage: current.damage + 3),
      );

      expect(inPreview('tower-upgrade-preview', 'DAMAGE'), findsOneWidget);
      for (final label in ['FIRE', 'RANGE', 'SLOW']) {
        expect(inPreview('tower-upgrade-preview', label), findsNothing);
      }
    });

    testWidgets('missing upgrade preview leaves the action unchanged', (
      tester,
    ) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
      );
      final current = GameBalance.towerStats(TowerType.laser, level: 1);
      await pumpInspector(tester, tower: tower, stats: current);

      expect(find.byKey(const ValueKey('tower-upgrade-preview')), findsNothing);
      expect(find.text('Upgrade ${current.upgradeCost}'), findsOneWidget);
    });

    testWidgets('signature panel explains role and payoff', (tester) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.jin,
        position: GridPosition(2, 3),
        level: 2,
      );
      final current = GameBalance.towerStats(TowerType.cryo, level: 2);
      await pumpInspector(
        tester,
        tower: tower,
        stats: current,
        upgradeStats: GameBalance.towerStats(
          TowerType.cryo,
          level: 3,
          specialization: Character.jin.signature,
        ),
      );

      // The one fixed signature: name + role sentence, read-only.
      final panel = find.byKey(
        ValueKey('tower-signature-${Character.jin.signature.name}'),
      );
      expect(panel, findsOneWidget);
      expect(
        find.textContaining(Character.jin.signature.role(englishL10n)),
        findsOneWidget,
      );
      final nameOccurrences = tester
          .widgetList<Text>(
            find.descendant(of: panel, matching: find.byType(Text)),
          )
          .where(
            (text) => (text.data ?? '').toUpperCase().contains(
              Character.jin.signatureName(englishL10n).toUpperCase(),
            ),
          )
          .toList();
      expect(
        nameOccurrences,
        hasLength(1),
        reason:
            'the panel heading already names the signature; the role '
            'sentence must not repeat it',
      );

      final semantics = tester.ensureSemantics();
      try {
        expect(
          find.bySemanticsLabel(
            RegExp(
              "^Jin's signature: "
              '${RegExp.escape(Character.jin.signatureName(englishL10n))} — '
              '${RegExp.escape(Character.jin.signature.role(englishL10n))}\$',
            ),
          ),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('missing upgrade stats still keeps the signature panel', (
      tester,
    ) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
        level: 2,
      );
      await pumpInspector(
        tester,
        tower: tower,
        stats: GameBalance.towerStats(TowerType.laser, level: 2),
      );

      // No resolved upgrade stats: the fixed signature still reads its
      // name and role; only the numeric preview is absent.
      expect(find.text('SIGNATURE - TIER 3'), findsOneWidget);
      expect(
        find.byKey(
          ValueKey('tower-signature-${Character.haruto.signature.name}'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(Character.haruto.signature.role(englishL10n)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tower-upgrade-preview')), findsNothing);
    });

    for (final size in const [Size(360, 640), Size(390, 844)]) {
      testWidgets(
        'every tower type fits at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          for (final type in TowerType.values) {
            for (final level in const [1, 2]) {
              final member = Character.values.firstWhere(
                (member) => member.style == type,
              );
              final tower = PlacedTower(
                id: 7,
                character: member,
                position: const GridPosition(2, 3),
                level: level,
              );
              await pumpInspector(
                tester,
                tower: tower,
                stats: GameBalance.towerStats(type, level: level),
                upgradeStats: level == 1
                    ? GameBalance.towerStats(type, level: 2)
                    : GameBalance.towerStats(
                        type,
                        level: 3,
                        specialization: member.signature,
                      ),
              );
              expect(
                tester.takeException(),
                isNull,
                reason: '${type.name} L$level',
              );
            }
          }
        },
      );
    }
  });

  group('permanent level footer (HPA-1174)', () {
    TowerStats leveledStats(TowerStats stats) =>
        stats.scaleDamageChannels(1.05);

    Future<void> pumpLevelFooter(
      WidgetTester tester, {
      PlacedTower tower = const PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
      ),
      int gold = 9999,
      VoidCallback? onLevelUp,
      Size screen = const Size(390, 844),
      TextScaler textScaler = TextScaler.noScaling,
    }) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stats = tower.level == 3
          ? GameBalance.towerStats(
              tower.type,
              level: 3,
              specialization: tower.character.signature,
            )
          : GameBalance.towerStats(tower.type, level: tower.level);
      await tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
          home: TowerInspector(
            snapshot: commandDeckSnapshot(
              gold: gold,
              selectedTower: tower,
              selectedTowerStats: stats,
              selectedTowerUpgradeStats: !tower.canUpgrade
                  ? null
                  : tower.level == 2
                  ? GameBalance.towerStats(
                      tower.type,
                      level: 3,
                      specialization: tower.character.signature,
                    )
                  : GameBalance.towerStats(tower.type, level: tower.level + 1),
              selectedTowerLevelUpCost: tower.canLevelUp
                  ? GameBalance.battleLevelUpCost(tower.characterLevel)
                  : null,
              selectedTowerLevelStats: tower.canLevelUp
                  ? leveledStats(stats)
                  : null,
            ),
            onUpgrade: () {},
            onLevelUp: onLevelUp,
            onTargetingChanged: (_) {},
            onSell: () {},
            sellRefund: 41,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    testWidgets('side-by-side buttons with preview at 390x844', (tester) async {
      var levels = 0;
      await pumpLevelFooter(tester, onLevelUp: () => levels++);
      expect(find.byKey(const ValueKey('tower-upgrade')), findsOneWidget);
      expect(find.byKey(const ValueKey('tower-level-up')), findsOneWidget);

      // The two buttons share one row: same vertical band, side by side.
      final upgradeRect = tester.getRect(
        find.byKey(const ValueKey('tower-upgrade')),
      );
      final levelRect = tester.getRect(
        find.byKey(const ValueKey('tower-level-up')),
      );
      expect(
        upgradeRect.center.dy,
        moreOrLessEquals(levelRect.center.dy, epsilon: 4),
      );
      expect(upgradeRect.right, lessThanOrEqualTo(levelRect.left));

      // Permanence copy and damage preview render immediately above.
      expect(find.textContaining('Permanent'), findsOneWidget);
      expect(find.textContaining('LEVEL UP - LV 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('tower-level-preview')), findsOneWidget);

      // Both buttons keep 48dp targets and fire with real taps.
      expect(upgradeRect.height, greaterThanOrEqualTo(48));
      expect(levelRect.height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(const ValueKey('tower-level-up')));
      expect(levels, 1);
    });

    testWidgets('stacks full-width buttons when constrained', (tester) async {
      var levels = 0;
      await pumpLevelFooter(
        tester,
        onLevelUp: () => levels++,
        screen: const Size(320, 568),
      );
      final upgradeRect = tester.getRect(
        find.byKey(const ValueKey('tower-upgrade')),
      );
      final levelRect = tester.getRect(
        find.byKey(const ValueKey('tower-level-up')),
      );
      // Stacked: same left edge, one below the other, still 48dp targets.
      expect(levelRect.left, moreOrLessEquals(upgradeRect.left, epsilon: 1));
      expect(levelRect.top, greaterThanOrEqualTo(upgradeRect.bottom));
      expect(levelRect.height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(find.byKey(const ValueKey('tower-level-up')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tower-level-up')));
      expect(levels, 1);
    });

    testWidgets('tier 3 and profile 40 caps stay independent', (tester) async {
      // Tier-3 tower below the profile cap: tier MAX, level live.
      await pumpLevelFooter(
        tester,
        tower: const PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
          level: 3,
        ),
        onLevelUp: () {},
      );
      expect(find.text('Max'), findsWidgets);
      expect(find.text('LV+ 100'), findsOneWidget);

      // Profile-40 tower at tier 1: level MAX, tier live.
      await pumpLevelFooter(
        tester,
        tower: const PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
          characterLevel: 40,
        ),
        onLevelUp: () {},
      );
      expect(find.text('Max'), findsWidgets);
      expect(find.text('Upgrade 70'), findsOneWidget);
      final levelSemantics = tester.widget<Semantics>(
        find.byKey(const ValueKey('tower-level-up')),
      );
      expect(
        levelSemantics.properties.label,
        contains('Haruto'),
        reason: 'the profile cap names its member',
      );
    });

    testWidgets('below-cap states without price or action disable plainly', (
      tester,
    ) async {
      await pumpLevelFooter(tester);
      // Priced but no callback: ordinary label, disabled, never MAX.
      expect(find.text('LV+ 100'), findsOneWidget);
      expect(find.text('Max'), findsNothing);
      final semantics = tester.widget<Semantics>(
        find.byKey(const ValueKey('tower-level-up')),
      );
      expect(semantics.properties.enabled, isFalse);
    });
  });

  group('command deck header, targeting grid and stat bars (HPA-699)', () {
    Future<void> pumpSheet(
      WidgetTester tester, {
      required PlacedTower tower,
      GamePhase phase = GamePhase.build,
      int gold = 9999,
      TowerStats? stats,
      TextScaler textScaler = TextScaler.noScaling,
      VoidCallback? onSell,
      VoidCallback? onClose,
      ValueChanged<TowerTargetingMode>? onTargetingChanged,
      VoidCallback? onUpgrade,
      VoidCallback? onLevelUp,
    }) {
      final resolvedStats =
          stats ??
          GameBalance.towerStats(
            tower.type,
            level: tower.level,
            specialization: tower.specialization,
          );
      // Level fields ride only with a real callback, so legacy fixtures
      // keep the compact footer fold.
      final withLevelInfo = onLevelUp != null && tower.canLevelUp;
      return tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
          home: TowerInspector(
            snapshot: commandDeckSnapshot(
              phase: phase,
              gold: gold,
              selectedTower: tower,
              selectedTowerStats: resolvedStats,
              selectedTowerUpgradeStats: tower.canUpgrade
                  ? GameBalance.towerStats(
                      tower.type,
                      level: tower.level + 1,
                      specialization: tower.level + 1 == 3
                          ? tower.character.signature
                          : null,
                    )
                  : null,
              selectedTowerLevelUpCost: withLevelInfo
                  ? GameBalance.battleLevelUpCost(tower.characterLevel)
                  : null,
              selectedTowerLevelStats: withLevelInfo
                  ? resolvedStats.scaleDamageChannels(1.05)
                  : null,
            ),
            onUpgrade: onUpgrade ?? () {},
            onLevelUp: onLevelUp,
            onTargetingChanged: onTargetingChanged ?? (_) {},
            onSell: onSell ?? () {},
            sellRefund: 84,
            onClose: onClose,
          ),
        ),
      );
    }

    testWidgets('scrollbar does not cover level-two stat values', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadRealFonts();
      await pumpSheet(
        tester,
        tower: const PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
          level: 2,
        ),
      );
      await tester.pumpAndSettle();
      final viewport = tester.getRect(
        find.byKey(const ValueKey('tower-inspector-scroll')),
      );
      for (final value in ['18', '0.34s', '160']) {
        final stat = find.descendant(
          of: find.byKey(
            ValueKey(
              'tower-stat-${value == '18'
                  ? 'damage'
                  : value == '0.34s'
                  ? 'fire'
                  : 'range'}',
            ),
          ),
          matching: find.text(value),
        );
        expect(
          tester.getRect(stat).right,
          lessThanOrEqualTo(viewport.right - 8),
        );
      }
    });

    testWidgets('sell and close stay fixed in the header band at 360x640', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
        level: 2,
      );
      var sells = 0;
      var closes = 0;
      await pumpSheet(
        tester,
        tower: tower,

        onSell: () => sells++,
        onClose: () => closes++,
      );

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tower-inspector-scroll')),
          matching: find.byKey(const ValueKey('tower-sell')),
        ),
        findsNothing,
      );

      final sellRect = tester.getRect(find.byKey(const ValueKey('tower-sell')));
      final closeRect = tester.getRect(findOrionTooltip('Close inspector'));
      for (final rect in [sellRect, closeRect]) {
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        expect(rect.bottom, lessThanOrEqualTo(640));
      }
      expect(
        (sellRect.center.dy - closeRect.center.dy).abs(),
        lessThanOrEqualTo(48),
        reason: 'Sell must share the fixed header band with Close',
      );

      final hold = await tester.startGesture(sellRect.center);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 900));
      await hold.up();
      expect(sells, 1);

      await tester.tap(findOrionTooltip('Close inspector'));
      expect(closes, 1);
    });

    testWidgets('the sell action does not move while the body scrolls', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
        level: 2,
      );
      await pumpSheet(tester, tower: tower);

      final before = tester.getRect(find.byKey(const ValueKey('tower-sell')));
      await tester.drag(
        find.byKey(const ValueKey('tower-inspector-scroll')),
        const Offset(0, -200),
      );
      await tester.pump();
      final after = tester.getRect(find.byKey(const ValueKey('tower-sell')));
      expect(
        after,
        before,
        reason: 'the header Sell must not ride the scrolling body',
      );
    });

    testWidgets('targeting tooltips and semantics use the canonical traits', (
      tester,
    ) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
      );
      await pumpSheet(tester, tower: tower);

      // The trait classes are Ice-shelled / Scrap-plated; the tooltips and
      // semantics must carry the canonical labels, never 'shielded' or
      // 'armored'.
      expect(
        findOrionTooltip('Target Ice-shelled enemies first'),
        findsOneWidget,
      );
      expect(
        findOrionTooltip('Target Scrap-plated enemies first'),
        findsOneWidget,
      );
      expect(findOrionTooltip('Target shielded enemies first'), findsNothing);
      expect(findOrionTooltip('Target armored enemies first'), findsNothing);
      expect(find.bySemanticsLabel('Ice-shelled'), findsOneWidget);
      expect(find.bySemanticsLabel('Scrap-plated'), findsOneWidget);
    });

    testWidgets('all six targeting modes form a visible three-by-two grid', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadRealFonts();

      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
      );
      final calls = <TowerTargetingMode>[];
      await pumpSheet(tester, tower: tower, onTargetingChanged: calls.add);

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tower-inspector')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SingleChildScrollView &&
                widget.scrollDirection == Axis.horizontal,
          ),
        ),
        findsNothing,
      );

      final inspectorRect = tester.getRect(
        find.byKey(const ValueKey('tower-inspector')),
      );
      final chipRects = <TowerTargetingMode, Rect>{
        for (final mode in TowerTargetingMode.values)
          mode: tester.getRect(
            find.byKey(ValueKey('tower-target-${mode.name}')),
          ),
      };
      for (final MapEntry(key: mode, value: rect) in chipRects.entries) {
        expect(
          rect.left,
          greaterThanOrEqualTo(inspectorRect.left),
          reason: mode.name,
        );
        expect(
          rect.right,
          lessThanOrEqualTo(inspectorRect.right),
          reason: mode.name,
        );
      }

      final rows = <List<MapEntry<TowerTargetingMode, Rect>>>[];
      final byTop = chipRects.entries.toList()
        ..sort((a, b) => a.value.top.compareTo(b.value.top));
      for (final entry in byTop) {
        if (rows.isEmpty ||
            (entry.value.top - rows.last.first.value.top).abs() > 4) {
          rows.add([entry]);
        } else {
          rows.last.add(entry);
        }
      }
      // The canonical trait labels fit the original compact geometry: the
      // six modes still form a 3-by-2 grid in enum reading order.
      expect(rows, hasLength(2), reason: 'a 3-by-2 grid has two rows');
      final ordered = <TowerTargetingMode>[];
      for (final row in rows) {
        expect(row, hasLength(3), reason: 'each grid row has three cells');
        row.sort((a, b) => a.value.left.compareTo(b.value.left));
        ordered.addAll(row.map((entry) => entry.key));
      }
      expect(ordered, TowerTargetingMode.values);

      for (final mode in TowerTargetingMode.values) {
        await tester.tap(find.byKey(ValueKey('tower-target-${mode.name}')));
      }
      expect(calls, TowerTargetingMode.values);
    });

    testWidgets(
      'targeting marks the active mode and disables every mode in wave phase',
      (tester) async {
        const tower = PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
          targetingMode: TowerTargetingMode.closest,
        );
        await pumpSheet(tester, tower: tower);

        var handle = tester.ensureSemantics();
        try {
          await tester.pump();
          final active = tester
              .getSemantics(find.byKey(const ValueKey('tower-target-closest')))
              .getSemanticsData()
              .flagsCollection;
          expect(
            active.isChecked == CheckedState.isTrue ||
                active.isSelected == Tristate.isTrue,
            isTrue,
          );
          final inactive = tester
              .getSemantics(find.byKey(const ValueKey('tower-target-first')))
              .getSemanticsData()
              .flagsCollection;
          expect(
            inactive.isChecked == CheckedState.isFalse ||
                inactive.isSelected == Tristate.isFalse,
            isTrue,
          );
        } finally {
          handle.dispose();
        }

        var calls = 0;
        await pumpSheet(
          tester,
          tower: tower,
          phase: GamePhase.wave,
          onTargetingChanged: (_) => calls++,
        );
        handle = tester.ensureSemantics();
        try {
          await tester.pump();
          for (final mode in TowerTargetingMode.values) {
            final flags = tester
                .getSemantics(find.byKey(ValueKey('tower-target-${mode.name}')))
                .getSemanticsData()
                .flagsCollection;
            expect(flags.isEnabled, Tristate.isFalse, reason: mode.name);
          }
        } finally {
          handle.dispose();
        }
        for (final mode in TowerTargetingMode.values) {
          await tester.tap(
            find.byKey(ValueKey('tower-target-${mode.name}')),
            warnIfMissed: false,
          );
        }
        expect(calls, 0);
      },
    );

    group('selected target label paints at its requested size', () {
      // Pumps the sheet at 360x640 with Scrap-plated (the widest canonical
      // label) selected, then asserts what is actually PAINTED: the label's
      // transform scale to the root exposes any FittedBox scale-down or
      // fixed-cell cap that layout metrics would hide.
      Future<void> pumpSelectedScrapPlated(
        WidgetTester tester, {
        required TextScaler textScaler,
        Size screen = const Size(360, 640),
        bool compactLayout = false,
      }) async {
        tester.view.physicalSize = screen;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await loadRealFonts();

        const tower = PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
          targetingMode: TowerTargetingMode.armored,
        );
        await pumpSheet(tester, tower: tower, textScaler: textScaler);
        expect(
          tester.takeException(),
          isNull,
          reason: 'the sheet must not overflow',
        );

        final cell = find.byKey(const ValueKey('tower-target-armored'));
        final label = find.descendant(
          of: cell,
          matching: find.text('Scrap-plated'),
        );
        expect(
          label,
          findsOneWidget,
          reason: 'the canonical label stays visible',
        );

        final paragraph = tester.renderObject<RenderParagraph>(label);
        final m = paragraph.getTransformTo(null);
        final scale = math.sqrt(
          m.storage[0] * m.storage[0] +
              m.storage[1] * m.storage[1] +
              m.storage[2] * m.storage[2],
        );
        const requested = 11.0;
        final span = paragraph.text;
        expect(
          span,
          isA<TextSpan>(),
          reason: 'the label resolves to a single measurable text span',
        );
        final resolvedSize = (span as TextSpan).style?.fontSize ?? 0;
        expect(
          resolvedSize,
          requested,
          reason: 'the label span resolves at its unscaled requested size',
        );
        final requestedScaled = requested * textScaler.scale(1);
        final painted = paragraph.textScaler.scale(resolvedSize) * scale;
        final floor = compactLayout ? 10.0 : requestedScaled * 0.99;
        expect(
          painted,
          greaterThanOrEqualTo(floor),
          reason:
              'requested ${requestedScaled}px type paints '
              '${painted.toStringAsFixed(1)}px; the selected label must not '
              'be scaled below the ${compactLayout ? '10px kit floor' : 'requested size'}',
        );

        // The full label paints inside its cell: no clipping, no ellipsis.
        final cellRect = tester.getRect(cell);
        final labelRect = tester.getRect(label);
        expect(
          labelRect.left,
          greaterThanOrEqualTo(cellRect.left),
          reason: 'label clipped on the left',
        );
        expect(
          labelRect.right,
          lessThanOrEqualTo(cellRect.right),
          reason: 'label clipped on the right',
        );
        expect(
          labelRect.top,
          greaterThanOrEqualTo(cellRect.top),
          reason: 'label clipped above',
        );
        expect(
          labelRect.bottom,
          lessThanOrEqualTo(cellRect.bottom),
          reason: 'label clipped below',
        );
        // The selected check never occludes the label at any size.
        final checkRect = tester.getRect(
          find.descendant(of: cell, matching: find.byIcon(Icons.check)),
        );
        expect(
          checkRect.overlaps(labelRect),
          isFalse,
          reason:
              'the selected check at $checkRect occludes the label at $labelRect',
        );
        if (compactLayout) {
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
            ),
            reason: 'Scrap-plated must not truncate',
          );
        }

        // Selection affordance and semantics survive.
        expect(
          find.descendant(of: cell, matching: find.byIcon(Icons.check)),
          findsOneWidget,
        );
        final handle = tester.ensureSemantics();
        try {
          final flags = tester
              .getSemantics(cell)
              .getSemanticsData()
              .flagsCollection;
          expect(
            flags.isSelected,
            Tristate.isTrue,
            reason: 'armored is the selected mode',
          );
        } finally {
          handle.dispose();
        }

        // The cell keeps at least a 48px tappable target.
        expect(
          cellRect.width,
          greaterThanOrEqualTo(48),
          reason: 'tap target too narrow',
        );
        expect(
          cellRect.height,
          greaterThanOrEqualTo(48),
          reason: 'tap target too short',
        );

        if (!compactLayout) return;
        // The restored compact geometry holds: three columns, two rows…
        final chipRects = <TowerTargetingMode, Rect>{
          for (final mode in TowerTargetingMode.values)
            mode: tester.getRect(
              find.byKey(ValueKey('tower-target-${mode.name}')),
            ),
        };
        final rows = <List<MapEntry<TowerTargetingMode, Rect>>>[];
        final byTop = chipRects.entries.toList()
          ..sort((a, b) => a.value.top.compareTo(b.value.top));
        for (final entry in byTop) {
          if (rows.isEmpty ||
              (entry.value.top - rows.last.first.value.top).abs() > 4) {
            rows.add([entry]);
          } else {
            rows.last.add(entry);
          }
        }
        expect(rows, hasLength(2), reason: 'the compact grid keeps two rows');
        for (final row in rows) {
          expect(
            row,
            hasLength(3),
            reason: 'the compact grid keeps three columns',
          );
        }
        // …and the upgrade preview stays inside the initial fold.
        final viewport = tester.getRect(
          find.byKey(const ValueKey('tower-inspector-scroll')),
        );
        final preview = tester.getRect(
          find.byKey(const ValueKey('tower-upgrade-preview')),
        );
        expect(preview.bottom, lessThanOrEqualTo(viewport.bottom));
      }

      testWidgets('selected Scrap-plated paints at or above the 10px floor '
          'at 360x640 normal text', (tester) async {
        await pumpSelectedScrapPlated(
          tester,
          textScaler: TextScaler.noScaling,
          compactLayout: true,
        );
      });

      testWidgets(
        'selected target label grows with 4x text instead of being capped '
        'by its cell',
        (tester) async {
          await pumpSelectedScrapPlated(
            tester,
            textScaler: const TextScaler.linear(4),
          );
        },
      );

      testWidgets('selected label paints at its requested size at 320x568 '
          'with 4x text', (tester) async {
        await pumpSelectedScrapPlated(
          tester,
          textScaler: const TextScaler.linear(4),
          screen: const Size(320, 568),
        );
      });

      testWidgets('the selected check reserves layout space clear of the '
          'label at 360x640 normal text', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await loadRealFonts();

        const tower = PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
          targetingMode: TowerTargetingMode.armored,
        );
        await pumpSheet(tester, tower: tower);
        expect(tester.takeException(), isNull);

        final cell = find.byKey(const ValueKey('tower-target-armored'));
        final checkRect = tester.getRect(
          find.descendant(of: cell, matching: find.byIcon(Icons.check)),
        );
        final labelRect = tester.getRect(
          find.descendant(of: cell, matching: find.text('Scrap-plated')),
        );
        expect(
          checkRect.overlaps(labelRect),
          isFalse,
          reason:
              'check $checkRect paints over label $labelRect: the check '
              'must occupy its own layout space instead of obscuring any '
              'part of the rendered label',
        );
      });
    });

    group(
      'selected targeting control is reachable in the visible viewport',
      () {
        Rect globalRect(WidgetTester tester, Finder finder) {
          final box = tester.renderObject<RenderBox>(finder);
          return box.localToGlobal(Offset.zero) & box.size;
        }

        // Scrolls the target fully inside every vertical viewport it rides,
        // so the assertions below see real on-screen geometry rather than
        // coordinates that merely exist in the laid-out content.
        Future<void> scrollFullyIntoView(
          WidgetTester tester,
          Finder finder,
        ) async {
          for (var pass = 0; pass < 3; pass++) {
            var moved = false;
            final scrollables = tester
                .widgetList<Scrollable>(
                  find.descendant(
                    of: find.byKey(const ValueKey('tower-inspector')),
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is Scrollable && widget.axis == Axis.vertical,
                    ),
                  ),
                )
                .toList();
            for (final scrollable in scrollables) {
              final state = tester.state<ScrollableState>(
                find.byWidgetPredicate((widget) => widget == scrollable),
              );
              final viewportBox =
                  state.context.findRenderObject()! as RenderBox;
              final viewport =
                  viewportBox.localToGlobal(Offset.zero) & viewportBox.size;
              final target = globalRect(tester, finder);
              if (target.top < viewport.top) {
                state.position.jumpTo(
                  state.position.pixels + target.top - viewport.top,
                );
                moved = true;
              } else if (target.bottom > viewport.bottom) {
                state.position.jumpTo(
                  state.position.pixels + target.bottom - viewport.bottom,
                );
                moved = true;
              }
            }
            await tester.pump();
            if (!moved) break;
          }
          await tester.pumpAndSettle();
        }

        void expectInside(Rect rect, Rect viewport, String description) {
          expect(
            rect.left,
            greaterThanOrEqualTo(viewport.left),
            reason: '$description is clipped on the left',
          );
          expect(
            rect.right,
            lessThanOrEqualTo(viewport.right),
            reason: '$description is clipped on the right',
          );
          expect(
            rect.top,
            greaterThanOrEqualTo(viewport.top),
            reason: '$description is clipped above the viewport',
          );
          expect(
            rect.bottom,
            lessThanOrEqualTo(viewport.bottom),
            reason: '$description is clipped below the viewport',
          );
        }

        Future<void> runReachabilityChecks(
          WidgetTester tester, {
          required Size screen,
          required List<TowerTargetingMode> targetingCalls,
          required List<int> upgrades,
          required List<int> levels,
          TextScaler textScaler = const TextScaler.linear(4),
        }) async {
          final scaleLabel = '${textScaler.scale(1)}x text';
          tester.view.physicalSize = screen;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
            targetingMode: TowerTargetingMode.armored,
          );
          final closes = <int>[];
          final sells = <int>[];
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: textScaler,
            onTargetingChanged: targetingCalls.add,
            onUpgrade: () => upgrades.add(1),
            onLevelUp: () => levels.add(1),
            onClose: () => closes.add(1),
            onSell: () => sells.add(1),
          );
          expect(
            tester.takeException(),
            isNull,
            reason:
                'the sheet must lay out ${screen.width.toInt()}x'
                '${screen.height.toInt()} at $scaleLabel without a RenderFlex '
                'overflow',
          );

          final viewport = tester.getRect(
            find.byKey(const ValueKey('tower-inspector-scroll')),
          );

          // At <=1.5x text the header/footer chrome is pinned (fully on
          // screen, outside the body viewport); past 1.5x — where the
          // progression footer stacks full-width — or on compact sheets
          // under 320dp of content width, e.g. 320x568 — it rides the
          // scroll viewport so the stacked buttons and level info never
          // squeeze the usable body below 96dp.
          final chromeScrolls =
              textScaler.scale(1) > 1.5 || screen.width - 32 < 320;
          void expectChromeVisible(Rect rect, String description) {
            if (chromeScrolls) {
              expectInside(rect, viewport, description);
              return;
            }
            expect(
              rect.left,
              greaterThanOrEqualTo(0),
              reason: 'pinned $description is clipped on the left',
            );
            expect(
              rect.right,
              lessThanOrEqualTo(screen.width),
              reason: 'pinned $description is clipped on the right',
            );
            expect(
              rect.top,
              greaterThanOrEqualTo(0),
              reason: 'pinned $description is clipped above the screen',
            );
            expect(
              rect.bottom,
              lessThanOrEqualTo(screen.height),
              reason: 'pinned $description is clipped below the screen',
            );
          }

          expect(
            viewport.height,
            greaterThanOrEqualTo(96),
            reason:
                'the body viewport is only '
                '${viewport.height.toStringAsFixed(1)}px high at '
                '${screen.width.toInt()}x${screen.height.toInt()} with '
                '$scaleLabel: too short for the 48px tap target plus the '
                'full label',
          );

          final cell = find.byKey(const ValueKey('tower-target-armored'));
          final label = find.descendant(
            of: cell,
            matching: find.text('Scrap-plated'),
          );
          expect(label, findsOneWidget);
          await scrollFullyIntoView(tester, cell);

          final cellRect = tester.getRect(cell);
          final labelRect = tester.getRect(label);
          expectInside(labelRect, viewport, 'the full selected label');
          final visibleCell =
              math.min(cellRect.bottom, viewport.bottom) -
              math.max(cellRect.top, viewport.top);
          expect(
            visibleCell,
            greaterThanOrEqualTo(48),
            reason:
                'only ${visibleCell.toStringAsFixed(1)}px of the selected '
                'cell is inside the visible viewport: less than the 48px tap '
                'target',
          );

          await tester.tap(cell);
          await tester.pump();
          expect(targetingCalls, [TowerTargetingMode.armored]);

          final close = findOrionTooltip('Close inspector');
          final sell = find.byKey(const ValueKey('tower-sell'));
          final upgrade = find.byKey(const ValueKey('tower-upgrade'));
          if (!chromeScrolls) {
            for (final (control, description) in [
              (close, 'Close'),
              (sell, 'Recall'),
              (upgrade, 'Upgrade'),
            ]) {
              expect(
                find.descendant(
                  of: find.byKey(const ValueKey('tower-inspector-scroll')),
                  matching: control,
                ),
                findsNothing,
                reason:
                    '$description must stay pinned outside the body '
                    'scrollable at $scaleLabel',
              );
            }
          }

          for (final header in [sell, close]) {
            await scrollFullyIntoView(tester, header);
            expectChromeVisible(tester.getRect(header), 'header action');
          }

          await scrollFullyIntoView(tester, upgrade);
          expectChromeVisible(tester.getRect(upgrade), 'footer upgrade');
          await tester.tap(upgrade);
          await tester.pump();
          expect(upgrades, [1]);

          final levelUp = find.byKey(const ValueKey('tower-level-up'));
          expect(levelUp, findsOneWidget);
          await scrollFullyIntoView(tester, levelUp);
          expectChromeVisible(tester.getRect(levelUp), 'footer level-up');
          await tester.tap(levelUp);
          await tester.pump();
          expect(levels, [1]);

          // Activate both header callbacks, not just their visibility: the
          // enabled Close fires on tap, and the enabled Recall fires once on
          // a genuine stationary hold — pinned on screen at <=2x, riding the
          // scroll viewport past 2x.
          await scrollFullyIntoView(tester, close);
          await tester.tap(close);
          await tester.pump();
          expect(
            closes,
            hasLength(1),
            reason: 'the enabled Close action must fire at $scaleLabel',
          );

          await scrollFullyIntoView(tester, sell);
          final hold = await tester.startGesture(tester.getCenter(sell));
          await tester.pump(const Duration(milliseconds: 150));
          await tester.pump(const Duration(milliseconds: 900));
          expect(
            sells,
            hasLength(1),
            reason:
                'the enabled Recall hold must fire exactly once at '
                '$scaleLabel while the viewport stays still',
          );
          await hold.up();
          await tester.pump();
          expect(sells, hasLength(1));
        }

        testWidgets('the selected targeting control scrolls fully into the '
            'visible viewport at 320x568 with 4x text', (tester) async {
          await runReachabilityChecks(
            tester,
            screen: const Size(320, 568),
            targetingCalls: [],
            upgrades: [],
            levels: [],
          );
        });

        testWidgets('the selected targeting control scrolls fully into the '
            'visible viewport at 360x640 with 4x text', (tester) async {
          await runReachabilityChecks(
            tester,
            screen: const Size(360, 640),
            targetingCalls: [],
            upgrades: [],
            levels: [],
          );
        });

        testWidgets('every control stays reachable at 320x568 with exactly '
            '2x text', (tester) async {
          await runReachabilityChecks(
            tester,
            screen: const Size(320, 568),
            textScaler: const TextScaler.linear(2),
            targetingCalls: [],
            upgrades: [],
            levels: [],
          );
        });

        testWidgets('every control stays reachable at 320x568 just above the '
            '2x threshold with 2.1x text', (tester) async {
          await runReachabilityChecks(
            tester,
            screen: const Size(320, 568),
            textScaler: const TextScaler.linear(2.1),
            targetingCalls: [],
            upgrades: [],
            levels: [],
          );
        });

        testWidgets('every control stays reachable at 360x640 with 1.6x text', (
          tester,
        ) async {
          await runReachabilityChecks(
            tester,
            screen: const Size(360, 640),
            textScaler: const TextScaler.linear(1.6),
            targetingCalls: [],
            upgrades: [],
            levels: [],
          );
        });

        testWidgets('every control stays reachable at 360x640 with 2x text', (
          tester,
        ) async {
          await runReachabilityChecks(
            tester,
            screen: const Size(360, 640),
            textScaler: const TextScaler.linear(2),
            targetingCalls: [],
            upgrades: [],
            levels: [],
          );
        });

        testWidgets('every control stays reachable at 390x844 with 2x text', (
          tester,
        ) async {
          await runReachabilityChecks(
            tester,
            screen: const Size(390, 844),
            textScaler: const TextScaler.linear(2),
            targetingCalls: [],
            upgrades: [],
            levels: [],
          );
        });

        testWidgets('a genuine stationary hold inside the scroll viewport '
            'still recalls exactly once at 320x568 with 4x text', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
          );
          var sells = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: const TextScaler.linear(4),
            onSell: () => sells++,
          );
          expect(tester.takeException(), isNull);

          final sell = find.byKey(const ValueKey('tower-sell'));
          final held = await tester.startGesture(tester.getCenter(sell));
          await tester.pump(const Duration(milliseconds: 150));
          await tester.pump(const Duration(milliseconds: 900));
          expect(
            sells,
            1,
            reason:
                'a motionless hold inside the scroll viewport must still '
                'recall the member',
          );
          await held.up();
          await tester.pump();
          expect(sells, 1);
        });

        testWidgets('the enabled Close action fires from the scrolled header '
            'at 320x568 with 4x text', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
          );
          var closes = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: const TextScaler.linear(4),
            onClose: () => closes++,
          );
          expect(tester.takeException(), isNull);

          final viewport = tester.getRect(
            find.byKey(const ValueKey('tower-inspector-scroll')),
          );
          final close = findOrionTooltip('Close inspector');
          await scrollFullyIntoView(tester, close);
          expectInside(tester.getRect(close), viewport, 'the close action');
          await tester.tap(close);
          await tester.pump();
          expect(closes, 1);
        });

        testWidgets('a slow scroll drag starting on Recall never recalls '
            'the member at 320x568 with 4x text', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
            targetingMode: TowerTargetingMode.armored,
          );
          var sells = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: const TextScaler.linear(4),
            onSell: () => sells++,
          );
          expect(tester.takeException(), isNull);

          final scrollState = tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('tower-inspector-scroll')),
              matching: find.byType(Scrollable),
            ),
          );
          expect(scrollState.position.pixels, 0);

          final sell = find.byKey(const ValueKey('tower-sell'));
          final drag = await tester.startGesture(tester.getCenter(sell));
          // Slow upward drag: the viewport tracks the finger 1:1, so Recall
          // moves along beneath the pointer while the sheet scrolls.
          for (var step = 0; step < 4; step++) {
            await drag.moveBy(const Offset(0, -10));
            await tester.pump(const Duration(milliseconds: 60));
          }
          await tester.pump(const Duration(milliseconds: 900));
          expect(
            scrollState.position.pixels,
            greaterThan(0),
            reason: 'the viewport must truly scroll under the pointer',
          );
          expect(
            sells,
            0,
            reason: 'a scroll drag that starts on Recall must never recall',
          );
          await drag.up();
          await tester.pump();
          expect(sells, 0);
        });

        testWidgets('a below-slop scroll drag starting on Recall never '
            'recalls the member at 320x568 with 4x text', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
          );
          var sells = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: const TextScaler.linear(4),
            onSell: () => sells++,
          );
          expect(tester.takeException(), isNull);

          final scrollState = tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('tower-inspector-scroll')),
              matching: find.byType(Scrollable),
            ),
          );
          expect(scrollState.position.pixels, 0);

          final sell = find.byKey(const ValueKey('tower-sell'));
          final holdTop = tester.getTopLeft(sell);
          final drag = await tester.startGesture(tester.getCenter(sell));
          // The arena settles with the viewport's drag recognizer as the
          // sole member: it wins at pointer-down and scrolls every delta,
          // so even this 10px move — below touch hit slop — must cancel.
          await tester.pump(const Duration(milliseconds: 100));
          await drag.moveBy(const Offset(0, -10));
          await tester.pump(const Duration(milliseconds: 60));
          // The hold's ticker starts on the first pumped frame, so these
          // pumps give it ~960ms — well past the 800ms completion.
          await tester.pump(const Duration(milliseconds: 900));
          expect(
            scrollState.position.pixels,
            greaterThan(0),
            reason: 'the viewport must truly scroll below the touch hit slop',
          );
          expect(
            tester.getTopLeft(sell).dy,
            lessThan(holdTop.dy),
            reason: 'Recall rides the viewport beneath the stationary pointer',
          );
          expect(
            sells,
            0,
            reason: 'a below-slop viewport move must cancel the hold',
          );
          await drag.up();
          await tester.pump();
          expect(sells, 0);
        });

        testWidgets('another finger scrolling the sheet away never recalls '
            'the member at 320x568 with 4x text', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
          );
          var sells = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: const TextScaler.linear(4),
            onSell: () => sells++,
          );
          expect(tester.takeException(), isNull);

          final scrollState = tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('tower-inspector-scroll')),
              matching: find.byType(Scrollable),
            ),
          );
          expect(scrollState.position.pixels, 0);

          final sell = find.byKey(const ValueKey('tower-sell'));
          final holder = await tester.startGesture(tester.getCenter(sell));
          await tester.pump(const Duration(milliseconds: 100));
          final holdTop = tester.getTopLeft(sell);
          // Finger B starts inside the viewport above the header content and
          // scrolls the sheet until Recall moves out from under the
          // stationary finger A; no pointer event ever reaches A.
          final viewportRect = tester.getRect(
            find.byKey(const ValueKey('tower-inspector-scroll')),
          );
          final scroller = await tester.startGesture(
            Offset(viewportRect.center.dx, viewportRect.top + 40),
          );
          for (var step = 0; step < 3; step++) {
            await scroller.moveBy(const Offset(0, -60));
            await tester.pump(const Duration(milliseconds: 60));
          }
          await tester.pump(const Duration(milliseconds: 900));
          expect(
            scrollState.position.pixels,
            greaterThan(0),
            reason: 'finger B must truly scroll the sheet viewport',
          );
          expect(
            tester.getTopLeft(sell).dy,
            lessThan(holdTop.dy),
            reason: 'Recall must move away from the stationary holding finger',
          );
          expect(
            sells,
            0,
            reason: 'a viewport moved by another finger must cancel the hold',
          );
          await holder.up();
          await tester.pump();
          await scroller.up();
          await tester.pump();
          expect(sells, 0);
        });

        testWidgets('a DPR change replacing the scroll position mid-hold '
            'cannot recall the member below hit slop', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
          );
          var sells = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: const TextScaler.linear(4),
            onSell: () => sells++,
          );
          expect(tester.takeException(), isNull);

          final scrollState = tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('tower-inspector-scroll')),
              matching: find.byType(Scrollable),
            ),
          );
          expect(scrollState.position.pixels, 0);

          final sell = find.byKey(const ValueKey('tower-sell'));
          final drag = await tester.startGesture(tester.getCenter(sell));
          await tester.pump(const Duration(milliseconds: 100));
          final holdTop = tester.getTopLeft(sell);
          final positionBefore = scrollState.position;

          // Physical size scales with the ratio so the logical viewport and
          // layout are untouched: only the device-pixel-ratio dependency
          // changes. ScrollableState recreates its ScrollPosition on that
          // dependency, transferring the active drag to the new position.
          tester.view.physicalSize = const Size(960, 1704);
          tester.view.devicePixelRatio = 3;
          await tester.pump();
          expect(
            identical(scrollState.position, positionBefore),
            isFalse,
            reason: 'the DPR change must really replace the scroll position',
          );

          // The new position must be the one that scrolls: drive it with a
          // below-hit-slop move of the still-holding pointer and prove the
          // viewport really moved under the finger before the 800ms hold
          // expires.
          await drag.moveBy(const Offset(0, -10));
          await tester.pump(const Duration(milliseconds: 60));
          expect(
            scrollState.position.pixels,
            greaterThan(0),
            reason: 'the replaced position must truly scroll below hit slop',
          );
          expect(
            tester.getTopLeft(sell).dy,
            lessThan(holdTop.dy),
            reason: 'Recall rides the replaced viewport under the pointer',
          );
          // Hold stays armed past the 800ms completion.
          await tester.pump(const Duration(milliseconds: 900));
          expect(
            sells,
            0,
            reason:
                'a hold observing a replaced scroll position must not recall',
          );
          await drag.up();
          await tester.pump();
          expect(sells, 0);
        });

        testWidgets('a DPR change replacing the scroll position mid-hold '
            'cannot recall the member via a second finger', (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
          );
          var sells = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: const TextScaler.linear(4),
            onSell: () => sells++,
          );
          expect(tester.takeException(), isNull);

          final scrollState = tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('tower-inspector-scroll')),
              matching: find.byType(Scrollable),
            ),
          );
          expect(scrollState.position.pixels, 0);

          final sell = find.byKey(const ValueKey('tower-sell'));
          final holder = await tester.startGesture(tester.getCenter(sell));
          await tester.pump(const Duration(milliseconds: 100));
          final holdTop = tester.getTopLeft(sell);
          final positionBefore = scrollState.position;

          tester.view.physicalSize = const Size(960, 1704);
          tester.view.devicePixelRatio = 3;
          await tester.pump();
          expect(
            identical(scrollState.position, positionBefore),
            isFalse,
            reason: 'the DPR change must really replace the scroll position',
          );

          // Finger B lands inside the viewport above the header content and
          // scrolls the replaced position until Recall moves out from under
          // the stationary finger A; no pointer event ever reaches A.
          final viewportRect = tester.getRect(
            find.byKey(const ValueKey('tower-inspector-scroll')),
          );
          final scroller = await tester.startGesture(
            Offset(viewportRect.center.dx, viewportRect.top + 40),
          );
          for (var step = 0; step < 3; step++) {
            await scroller.moveBy(const Offset(0, -60));
            await tester.pump(const Duration(milliseconds: 60));
          }
          await tester.pump(const Duration(milliseconds: 900));
          expect(
            scrollState.position.pixels,
            greaterThan(0),
            reason: 'finger B must truly scroll the replaced viewport',
          );
          expect(
            tester.getTopLeft(sell).dy,
            lessThan(holdTop.dy),
            reason: 'Recall must move away from the stationary holding finger',
          );
          expect(
            sells,
            0,
            reason:
                'a hold observing a replaced scroll position must not recall',
          );
          await holder.up();
          await tester.pump();
          await scroller.up();
          await tester.pump();
          expect(sells, 0);
        });
      },
    );

    testWidgets('stats render as stacked label-bar-value rows with '
        'scale-derived fills', (tester) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.jin,
        position: GridPosition(2, 3),
      );
      final stats = GameBalance.towerStats(TowerType.cryo, level: 1);
      await pumpSheet(tester, tower: tower, stats: stats);

      final damageRect = tester.getRect(
        find.byKey(const ValueKey('tower-stat-damage')),
      );
      final fireRect = tester.getRect(
        find.byKey(const ValueKey('tower-stat-fire')),
      );
      final rangeRect = tester.getRect(
        find.byKey(const ValueKey('tower-stat-range')),
      );
      expect(damageRect.top, lessThan(fireRect.top));
      expect(fireRect.top, lessThan(rangeRect.top));
      expect(
        {damageRect.left, fireRect.left, rangeRect.left},
        hasLength(1),
        reason: 'stacked stat rows share one left edge',
      );

      final scale = TowerStatScale.forType(tower.type);
      expect(
        _statBarFill(tester, const ValueKey('tower-stat-damage')),
        scale.damageFill(stats),
      );
      expect(
        _statBarFill(tester, const ValueKey('tower-stat-fire')),
        scale.fireFill(stats),
      );
      expect(
        _statBarFill(tester, const ValueKey('tower-stat-range')),
        scale.rangeFill(stats),
      );
      expect(
        _statBarFill(tester, const ValueKey('tower-stat-secondary')),
        scale.secondaryFill(stats),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('the damage bar carries the danger accent and every gauge is '
        'at least 10dp thick', (tester) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.jin,
        position: GridPosition(2, 3),
      );
      final stats = GameBalance.towerStats(TowerType.cryo, level: 1);
      await pumpSheet(tester, tower: tower, stats: stats);

      LinearProgressIndicator barOf(String key) =>
          tester.widget<LinearProgressIndicator>(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(LinearProgressIndicator),
            ),
          );

      final damage = barOf('tower-stat-damage');
      expect(
        damage.color,
        OrionUiTheme.dark.dangerRed,
        reason: 'the damage gauge lost its danger accent',
      );
      for (final key in const [
        'tower-stat-damage',
        'tower-stat-fire',
        'tower-stat-range',
        'tower-stat-secondary',
      ]) {
        final bar = barOf(key);
        expect(
          bar.minHeight,
          greaterThanOrEqualTo(10),
          reason: '$key gauge is thinner than the 10dp floor',
        );
        expect(
          tester
              .getSize(
                find.descendant(
                  of: find.byKey(ValueKey(key)),
                  matching: find.byType(LinearProgressIndicator),
                ),
              )
              .height,
          greaterThanOrEqualTo(10),
        );
      }
    });

    testWidgets('bounded inspector keeps header actions reachable at 360x640 '
        'with 1.5x text', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
        level: 2,
      );
      var sells = 0;
      await pumpSheet(
        tester,
        tower: tower,

        textScaler: const TextScaler.linear(1.5),
        onSell: () => sells++,
      );

      expect(tester.takeException(), isNull);
      final inspectorRect = tester.getRect(
        find.byKey(const ValueKey('tower-inspector')),
      );
      expect(inspectorRect.height, lessThanOrEqualTo(640));
      expect(inspectorRect.top, greaterThanOrEqualTo(0));
      expect(inspectorRect.bottom, lessThanOrEqualTo(640));
      expect(
        find.byKey(const ValueKey('tower-inspector-scroll')),
        findsOneWidget,
      );
      for (final finder in [
        findOrionTooltip('Close inspector'),
        find.byKey(const ValueKey('tower-sell')),
      ]) {
        final rect = tester.getRect(finder);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        expect(rect.bottom, lessThanOrEqualTo(640));
      }

      final scrollState = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('tower-inspector-scroll')),
          matching: find.byWidgetPredicate(
            (widget) => widget is Scrollable && widget.axis == Axis.vertical,
          ),
        ),
      );
      expect(scrollState.position.maxScrollExtent, greaterThan(0));
    });

    testWidgets('the last scrollable item clears at max scroll extent', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
        level: 2,
      );
      await pumpSheet(tester, tower: tower);

      final scrollState = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('tower-inspector-scroll')),
          matching: find.byWidgetPredicate(
            (widget) => widget is Scrollable && widget.axis == Axis.vertical,
          ),
        ),
      );
      scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
      await tester.pump();

      final viewport = tester.getRect(
        find.byKey(const ValueKey('tower-inspector-scroll')),
      );
      final footer = tester.getRect(
        find.byKey(const ValueKey('tower-upgrade-preview')),
      );
      expect(footer.bottom, lessThanOrEqualTo(viewport.bottom));
    });

    for (final textScaler in const [
      TextScaler.noScaling,
      TextScaler.linear(1.5),
    ]) {
      testWidgets('every targeting label renders in full at 360x640 '
          '${textScaler == TextScaler.noScaling ? '' : 'with 1.5x text'}', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await loadRealFonts();

        const tower = PlacedTower(
          id: 7,
          character: Character.haruto,
          position: GridPosition(2, 3),
          targetingMode: TowerTargetingMode.strongest,
        );
        await pumpSheet(tester, tower: tower, textScaler: textScaler);

        for (final mode in TowerTargetingMode.values) {
          final cell = find.byKey(ValueKey('tower-target-${mode.name}'));
          final label = find.descendant(
            of: cell,
            matching: find.text(mode.label(englishL10n)),
          );
          expect(label, findsOneWidget, reason: mode.name);
          final cellRect = tester.getRect(cell);
          final labelRect = tester.getRect(label);
          expect(
            labelRect.left,
            greaterThanOrEqualTo(cellRect.left),
            reason: '${mode.name} label clipped on the left',
          );
          expect(
            labelRect.right,
            lessThanOrEqualTo(cellRect.right),
            reason: '${mode.name} label clipped on the right',
          );
          final paragraph = tester.renderObject<RenderParagraph>(label);
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5,
            ),
            reason:
                '${mode.name} label truncates instead of '
                'rendering in full',
          );
        }
      });

      testWidgets(
        'the upgrade action stays fixed outside the scroll at 360x640 '
        '${textScaler == TextScaler.noScaling ? '' : 'with 1.5x text'}',
        (tester) async {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts();

          const tower = PlacedTower(
            id: 7,
            character: Character.haruto,
            position: GridPosition(2, 3),
          );
          var upgrades = 0;
          await pumpSheet(
            tester,
            tower: tower,
            textScaler: textScaler,
            onUpgrade: () => upgrades++,
          );

          final upgrade = find.byKey(const ValueKey('tower-upgrade'));
          expect(upgrade, findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('tower-inspector-scroll')),
              matching: upgrade,
            ),
            findsNothing,
            reason: 'the upgrade action must not ride the scrolling body',
          );

          final inspectorRect = tester.getRect(
            find.byKey(const ValueKey('tower-inspector')),
          );
          final upgradeRect = tester.getRect(upgrade);
          expect(
            upgradeRect.bottom,
            lessThanOrEqualTo(640),
            reason: 'the upgrade action must be visible without scrolling',
          );
          expect(upgradeRect.bottom, lessThanOrEqualTo(inspectorRect.bottom));

          final scrollable = find.descendant(
            of: find.byKey(const ValueKey('tower-inspector-scroll')),
            matching: find.byWidgetPredicate(
              (widget) => widget is Scrollable && widget.axis == Axis.vertical,
            ),
          );
          final scrollState = tester.state<ScrollableState>(scrollable);
          scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
          await tester.pump();
          expect(
            tester.getRect(upgrade),
            upgradeRect,
            reason: 'the upgrade action must not move while the body scrolls',
          );

          await tester.tap(upgrade);
          expect(upgrades, 1);
        },
      );
    }

    testWidgets('upgrade stays disabled when gold cannot cover the '
        'resolved cost', (tester) async {
      const tower = PlacedTower(
        id: 7,
        character: Character.haruto,
        position: GridPosition(2, 3),
      );
      final stats = GameBalance.towerStats(TowerType.laser, level: 1);
      await pumpSheet(
        tester,
        tower: tower,
        stats: stats,
        gold: stats.upgradeCost - 1,
      );

      expect(find.text('Upgrade ${stats.upgradeCost}'), findsOneWidget);
      final handle = tester.ensureSemantics();
      try {
        final flags = tester
            .getSemantics(find.byKey(const ValueKey('tower-upgrade')))
            .getSemanticsData()
            .flagsCollection;
        expect(flags.isEnabled, Tristate.isFalse);
      } finally {
        handle.dispose();
      }
    });
  });
}
