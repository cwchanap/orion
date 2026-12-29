import 'package:flutter/widgets.dart' show RawTooltip, ValueKey, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:orion/game/ui/orion_typography.dart';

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

/// Opens a route's briefing from the patrol map with today's one-tap
/// behavior: [mapLabel] is the stage's short map caption, scrolled into
/// view and tapped, then the briefing sheet is confirmed open. The
/// route-map redesign (ORION-43) changes this one helper to select the
/// route and then tap Deploy, instead of every call site.
///
/// Pass `settle: false` to take exactly one pump after the tap instead of
/// settling — for tests that assert first-frame visibility, such as the
/// reduced-motion sheet check.
Future<void> openStageBriefingFromMap(
  WidgetTester tester, {
  String mapLabel = 'Ember',
  bool settle = true,
}) async {
  await tester.ensureVisible(find.text(mapLabel));
  await tester.tap(find.text(mapLabel));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  expect(
    find.byKey(const ValueKey('stage-briefing')),
    findsOneWidget,
    reason: 'tapping $mapLabel on the patrol map opens its briefing',
  );
}
