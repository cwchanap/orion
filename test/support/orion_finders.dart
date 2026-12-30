import 'package:flutter/widgets.dart' show RawTooltip, ValueKey, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:orion/game/ui/orion_typography.dart';
import 'package:orion/game/ui/stage_briefing_sheet.dart';

/// Finds an [OrionTitle] by the copy it was given, not the caps it renders.
///
/// [OrionTitle] uppercases for display only, so `find.text` against real copy
/// misses it. Matching the widget's own [OrionTitle.data] keeps these tests
/// asserting intent, and survives a future change to how titles are cased.
Finder findOrionTitle(String data) => find.byWidgetPredicate(
  (widget) => widget is OrionTitle && widget.data == data,
  description: 'OrionTitle("$data")',
);

/// `find.byTooltip` matches the SDK material [Tooltip] type, which material_ui
/// widgets no longer use, and only sees [RawTooltip] semantics — absent when a
/// tooltip sets `excludeFromSemantics`. This mirrors `byTooltip` against the
/// material_ui [Tooltip] so excluded tooltips still match by message.
Finder findOrionTooltip(Pattern message, {bool skipOffstage = true}) {
  return find.byWidgetPredicate((Widget widget) {
    if (widget is Tooltip) {
      final String tooltipMessage =
          widget.message ?? widget.richMessage?.toPlainText() ?? '';
      if ((widget.excludeFromSemantics ?? false) || tooltipMessage.isEmpty) {
        return message is RegExp
            ? message.hasMatch(tooltipMessage)
            : tooltipMessage == message;
      }
    }
    return widget is RawTooltip &&
        (message is RegExp
            ? message.hasMatch(widget.semanticsTooltip ?? '')
            : widget.semanticsTooltip == message);
  }, skipOffstage: skipOffstage);
}

/// Opens a route's briefing from the patrol map with the route-map
/// select-then-deploy flow (ORION-43): the node keyed
/// `sector-stage-<stageId>` is scrolled into view and tapped to select the
/// route, one pump commits the selection, the map Deploy button is then
/// scrolled into view and tapped, and that route's briefing sheet is
/// confirmed open.
///
/// `ensureVisible` moves the scroll offset synchronously but the moved
/// geometry only lands on the next frame, so each scroll is followed by a
/// pump before its tap — otherwise the tap hit-tests stale coordinates.
///
/// Pass `settle: false` to take exactly one pump after the Deploy tap
/// instead of settling — for tests that assert first-frame visibility,
/// such as the reduced-motion sheet check. Selection setup may pump
/// before that.
Future<void> openStageBriefingFromMap(
  WidgetTester tester, {
  String stageId = 'outpost-alpha',
  bool settle = true,
}) async {
  final node = find.byKey(ValueKey('sector-stage-$stageId'));
  await tester.ensureVisible(node);
  await tester.pump();
  await tester.tap(node);
  // Commit the selection before Deploy reads it at fire time.
  await tester.pump();
  final deploy = find.byKey(const ValueKey('map-deploy-button'));
  await tester.ensureVisible(deploy);
  await tester.pump();
  await tester.tap(deploy);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  expect(
    find.byKey(const ValueKey('stage-briefing')),
    findsOneWidget,
    reason:
        'selecting $stageId on the patrol map and tapping Deploy opens '
        'its briefing',
  );
  expect(
    tester.widget<StageBriefingSheet>(find.byType(StageBriefingSheet)).stage.id,
    stageId,
    reason: 'the open briefing is for the requested route',
  );
}
