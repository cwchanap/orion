import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/ui/world_map_view.dart';

import '../support/orion_finders.dart';
import '../widget_test.dart' as harness;

/// Regression for the patrol-map briefing helper's scroll contract
/// (ORION-43 task-4 fix): `openStageBriefingFromMap` scrolls the node and
/// Deploy into view with `ensureVisible`, which moves the scroll offset
/// synchronously while the moved geometry only lands on the next frame —
/// so each scroll must be followed by a pump before its tap.
///
/// This file deliberately never calls `loadRealFonts`: the placeholder
/// test-font metrics are what make the 2x-text map column overflow its
/// slot at 320x568 (real Roboto metrics fit it almost exactly, leaving no
/// scroll for the race to cover). Each test file runs in its own isolate,
/// so the metrics stay deterministic no matter what other files load.
void main() {
  testWidgets('the briefing helper reaches a scrolled-away node and Deploy at '
      '320x568 with 2x text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    const cleared = StageResult(medal: StageMedal.clear, bestBaseHealth: 20);
    await tester.pumpWidget(
      harness.testGamePage(
        // Every stage but the White Bastion cleared: the Bastion is the
        // recommendation, so only a landed node tap + Deploy opens the
        // Cold Heart's briefing — a missed node tap would surface the
        // Bastion's title instead.
        progressStore: await harness.storeWithResults({
          'outpost-alpha': cleared,
          'nebula-relay': cleared,
          'salvage-rift': cleared,
          'asteroid-foundry': cleared,
          'aurora-gate': cleared,
          'singularity-core': cleared,
        }),
      ),
    );
    await tester.pumpAndSettle();

    // Park the map column at its end: the topmost node — the Cold Heart —
    // sits above the map slot, so both ensureVisible scrolls in the helper
    // have real distance to cover before their taps.
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(WorldMapView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    final mapSlot = tester.getRect(
      find.descendant(
        of: find.byType(WorldMapView),
        matching: find.byType(CustomScrollView),
      ),
    );
    final nodeRect = tester.getRect(
      find.byKey(const ValueKey('sector-stage-singularity-core')),
    );
    expect(
      mapSlot.contains(nodeRect.center),
      isFalse,
      reason: 'the target node must start scrolled out of the map slot',
    );

    await openStageBriefingFromMap(tester, stageId: 'singularity-core');
    expect(findOrionTitle('The Cold Heart'), findsOneWidget);
  });
}
