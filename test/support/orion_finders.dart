import 'package:flutter/widgets.dart' show RawTooltip, Widget;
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
