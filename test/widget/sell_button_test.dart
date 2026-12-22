import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/orion_finders.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/module_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/ui/orion_game_page.dart';
import 'package:orion/game/util/format.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Recall control shows the refund for a level-1 member', (
    tester,
  ) async {
    final game = await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
    );

    expect(game!.snapshot.phase, GamePhase.build);
    expect(find.text('+35'), findsOneWidget);
  });

  testWidgets('Recall control is enabled during build phase', (tester) async {
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
    );

    final sellButton = tester.widget<Semantics>(
      find.byKey(const ValueKey('tower-sell-semantics')),
    );
    expect(sellButton.properties.enabled, isTrue);
  });

  testWidgets('Recall control is disabled during an active wave', (
    tester,
  ) async {
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
      phase: GamePhase.wave,
    );

    final sellButton = tester.widget<Semantics>(
      find.byKey(const ValueKey('tower-sell-semantics')),
    );
    expect(sellButton.properties.enabled, isFalse);
  });

  testWidgets('holding Recall invokes game.sellSelectedTower', (tester) async {
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
    );

    await tester.ensureVisible(find.byKey(const ValueKey('tower-sell')));
    final hold = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('tower-sell'))),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 900));
    await hold.up();
    await tester.pump();

    // The faked snapshot has a selectedTower but the real session has none, so
    // sellSelectedTower reports the no-selection feedback — proving the hold ran.
    expect(find.text('Select a member first.'), findsOneWidget);
  });

  testWidgets('Recall control renders without overflow on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
    );

    expect(find.text('+35'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Recall control renders without overflow on a narrow screen with a signature panel',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _pumpStageWithSelectedTower(
        tester,
        const PlacedTower(
          id: 1,
          character: Character.haruto,
          position: GridPosition(0, 0),
          level: 2,
        ),
      );

      expect(find.text('+84'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('selected drone bay shows resolved drone damage', (tester) async {
    final stats = GameBalance.towerStats(TowerType.droneBay, level: 1);
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.tetsuo,
        position: GridPosition(0, 0),
      ),
      selectedTowerStats: stats,
    );

    await tester.drag(
      find.byKey(const ValueKey('tower-inspector-scroll')),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-stat-secondary')),
        matching: find.text(number(stats.droneDamage)),
      ),
      findsOneWidget,
    );
  });

  testWidgets('selected laser shows resolved damage, fire, and range', (
    tester,
  ) async {
    final stats = GameBalance.towerStats(TowerType.laser, level: 1);
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
      selectedTowerStats: stats,
    );

    await tester.drag(
      find.byKey(const ValueKey('tower-inspector-scroll')),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-stat-damage')),
        matching: find.text(number(stats.damage)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-stat-fire')),
        matching: find.text('${cadence(stats.fireInterval)}s'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-stat-range')),
        matching: find.text(number(stats.range)),
      ),
      findsOneWidget,
    );
  });

  testWidgets('selected cryo shows slow duration secondary stat', (
    tester,
  ) async {
    final stats = GameBalance.towerStats(TowerType.cryo, level: 1);
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.jin,
        position: GridPosition(0, 0),
      ),
      selectedTowerStats: stats,
    );

    await tester.drag(
      find.byKey(const ValueKey('tower-inspector-scroll')),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-stat-secondary')),
        matching: find.text('${number(stats.slowDuration)}s'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('selected rocket shows splash radius secondary stat', (
    tester,
  ) async {
    final stats = GameBalance.towerStats(TowerType.rocket, level: 1);
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.mio,
        position: GridPosition(0, 0),
      ),
      selectedTowerStats: stats,
    );

    await tester.drag(
      find.byKey(const ValueKey('tower-inspector-scroll')),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-stat-secondary')),
        matching: find.text(number(stats.splashRadius)),
      ),
      findsOneWidget,
    );
  });

  testWidgets('selected nanite shows corrosion secondary stat', (tester) async {
    final stats = GameBalance.towerStats(TowerType.nanite, level: 1);
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.shiori,
        position: GridPosition(0, 0),
      ),
      selectedTowerStats: stats,
    );

    await tester.drag(
      find.byKey(const ValueKey('tower-inspector-scroll')),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-stat-secondary')),
        matching: find.text('${number(stats.corrosionDamagePerSecond)}/s'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('acquired run modules render in the HUD', (tester) async {
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
      acquiredRunModules: const [RunModuleId.heavyCaliber],
    );

    // The selection keeps the details collapsed to the count trigger.
    expect(
      find.byKey(const ValueKey('acquired-modules-collapsed')),
      findsOneWidget,
    );
    expect(find.text('Modules 1'), findsOneWidget);
  });

  testWidgets('pending module offer shows the draft panel overlay', (
    tester,
  ) async {
    final offer = RunModuleOffer(
      offerId: 1,
      draftNumber: 1,
      draftTotal: GameBalance.moduleDraftWaves.length,
      moduleIds: const [
        RunModuleId.heavyCaliber,
        RunModuleId.overclockRelay,
        RunModuleId.longSight,
      ],
    );
    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
      ),
      pendingRunModuleOffer: offer,
    );

    expect(findOrionTitle('Field Module 1 of 3'), findsOneWidget);
    for (final id in offer.moduleIds) {
      expect(
        find.text(runModuleDefinition(id).title(englishL10n)),
        findsOneWidget,
      );
    }

    await tester.tap(find.text('Heavy Caliber'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('inspector Recall stays fixed in the header while the body '
      'scrolls', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
        level: 2,
      ),
    );

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tower-inspector-scroll')),
        matching: find.byKey(const ValueKey('tower-sell')),
      ),
      findsNothing,
    );

    final before = tester.getRect(find.byKey(const ValueKey('tower-sell')));
    expect(before.top, greaterThanOrEqualTo(0));
    expect(before.bottom, lessThanOrEqualTo(640));

    await tester.drag(
      find.byKey(const ValueKey('tower-inspector-scroll')),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(
      tester.getRect(find.byKey(const ValueKey('tower-sell'))),
      before,
      reason: 'the header Recall control must not ride the scrolling body',
    );
  });

  testWidgets('header Recall completes the hold gesture without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pumpStageWithSelectedTower(
      tester,
      const PlacedTower(
        id: 1,
        character: Character.haruto,
        position: GridPosition(0, 0),
        level: 2,
      ),
    );

    final sellRect = tester.getRect(find.byKey(const ValueKey('tower-sell')));
    expect(sellRect.bottom, lessThanOrEqualTo(640));
    final hold = await tester.startGesture(sellRect.center);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 900));
    await hold.up();
    await tester.pump();

    expect(find.text('Select a member first.'), findsOneWidget);
  });
}

/// Pumps [OrionGamePage], enters the first stage, and drives the panel with a
/// faked snapshot carrying [selectedTower]. Returns the captured game.
Future<OrionDefenseGame?> _pumpStageWithSelectedTower(
  WidgetTester tester,
  PlacedTower selectedTower, {
  GamePhase phase = GamePhase.build,
  TowerStats? selectedTowerStats,
  RunModuleOffer? pendingRunModuleOffer,
  List<RunModuleId> acquiredRunModules = const [],
}) async {
  OrionDefenseGame? game;

  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    MaterialApp(
      home: OrionGamePage(
        startOnWorldMap: true,
        onGameCreated: (created) => game = created,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ember'));
  await tester.pumpAndSettle();
  expect(findOrionTooltip('Start Mission'), findsOneWidget);
  await tester.tap(findOrionTooltip('Start Mission'));
  await tester.pump();

  final snapshot = game!.stateNotifier.value;
  game!.stateNotifier.value = GameSnapshot(
    phase: phase,
    gold: snapshot.gold,
    baseHealth: snapshot.baseHealth,
    startingBaseHealth: snapshot.startingBaseHealth,
    waveNumber: snapshot.waveNumber,
    missionWaveTotal: snapshot.missionWaveTotal,
    wavesCleared: snapshot.wavesCleared,
    stageId: snapshot.stageId,
    unlockedTowerTypes: snapshot.unlockedTowerTypes,
    squad: snapshot.squad,
    squadLevels: snapshot.squadLevels,
    stageModifiers: const [],
    nextWavePreview: snapshot.nextWavePreview,
    selectedCell: snapshot.selectedCell,
    selectedTower: selectedTower,
    feedback: snapshot.feedback,
    isPaused: snapshot.isPaused,
    speedMultiplier: snapshot.speedMultiplier,
    autoStartEnabled: snapshot.autoStartEnabled,
    autoStartCountdownRemaining: snapshot.autoStartCountdownRemaining,
    pendingRunModuleOffer: pendingRunModuleOffer,
    acquiredRunModules: acquiredRunModules,
    selectedTowerStats: selectedTowerStats,
  );
  await tester.pump();

  if (pendingRunModuleOffer == null) {
    await tester.tap(findOrionTooltip('Inspect member'));
    await tester.pump();
  }
  return game;
}
