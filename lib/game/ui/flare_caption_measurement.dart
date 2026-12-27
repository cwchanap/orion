import 'dart:math' as math;
import 'dart:ui' show BoxWidthStyle;

import 'package:material_ui/material_ui.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../rules/flare_rules.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

/// The portrait caption's side and vertical padding, shared by the card and
/// the measurements that reserve exactly what it paints.
const flarePortraitCaptionPad = EdgeInsets.fromLTRB(6, 6, 6, 8);

/// The caption-estimate loop's production round bound — far past the few
/// line-count steps a narrowing caption can take.
const _flareCaptionEstimateRounds = 16;

/// Text measurement in one settled UI context: direction, scale and locale.
/// The locale selects the same CJK glyph variants and font fallbacks as the
/// painted [RichText], so measurements read the glyphs the caption paints.
class FlareCaptionMeasurement {
  const FlareCaptionMeasurement({
    required this.textDirection,
    required this.textScaler,
    required this.locale,
  });

  factory FlareCaptionMeasurement.of(BuildContext context) {
    return FlareCaptionMeasurement(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
  }

  final TextDirection textDirection;
  final TextScaler textScaler;
  final Locale? locale;

  TextPainter _painter(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, [
    TextScaler? textScaler,
  ]) {
    return TextPainter(
      text: TextSpan(text: text, style: ambient.style.merge(style)),
      textDirection: textDirection,
      textScaler: textScaler ?? this.textScaler,
      textHeightBehavior: ambient.textHeightBehavior,
      locale: locale,
    );
  }

  /// The wrapped height of [text] at [maxWidth]. The render paragraph can
  /// paint a line a pixel taller than [TextPainter] reports, so every line
  /// carries a one-pixel rounding guard on top of the ceil — an estimate
  /// must never land under the real layout.
  double height(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, {
    double? maxWidth,
  }) {
    final painter = _painter(text, style, ambient)
      ..layout(maxWidth: maxWidth ?? double.infinity);
    final height = painter.height.ceilToDouble() + 1;
    painter.dispose();
    return height;
  }

  /// The single-line width of [text], with [height]'s one-pixel guard.
  double width(String text, TextStyle style, DefaultTextStyle ambient) {
    final painter = _painter(text, style, ambient)..layout();
    final width = painter.width.ceilToDouble() + 1;
    painter.dispose();
    return width;
  }

  /// The run boundaries the caption measurement splits [text] into: the
  /// engine's line-break decisions (the break iterator's word runs in
  /// English; probed first-line ends, normally per glyph, inside CJK runs).
  /// Start and end of [text] are always included.
  List<int> captionRunBoundaries(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, {
    TextScaler? textScaler,
  }) {
    if (text.isEmpty) return const [0];
    final scaler = textScaler ?? this.textScaler;
    final painter = _painter(text, style, ambient, scaler);
    final boundaries = {0, text.length};
    try {
      painter.layout();
      for (final (start, end) in _captionRuns(
        text,
        painter,
        style,
        ambient,
        scaler,
      )) {
        boundaries
          ..add(start)
          ..add(end);
      }
    } finally {
      painter.dispose();
    }
    return boundaries.toList()..sort();
  }

  /// The widest run of [text] the text engine's line breaker cannot break
  /// at [style] — the width a caption needs even when it wraps. The engine
  /// decides the breaks; the same painter measures each run's box at full
  /// width, where every run lays out whole. Display text is never split on
  /// spaces to find the runs.
  double _widestUnbreakableRunWidth(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, {
    TextScaler? textScaler,
  }) {
    if (text.isEmpty) return 0;
    final scaler = textScaler ?? this.textScaler;
    final painter = _painter(text, style, ambient, scaler);
    var widest = 0.0;
    try {
      painter.layout();
      for (final (start, end) in _captionRuns(
        text,
        painter,
        style,
        ambient,
        scaler,
      )) {
        widest = math.max(widest, _runBoxWidth(painter, start, end));
      }
    } finally {
      painter.dispose();
    }
    return widest;
  }

  /// The widest box of the run [start]..[end) inside [painter]'s laid out
  /// text, measured at full width where every run lays out whole.
  double _runBoxWidth(TextPainter painter, int start, int end) {
    var widest = 0.0;
    for (final box in painter.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
      boxWidthStyle: BoxWidthStyle.max,
    )) {
      widest = math.max(widest, box.right - box.left);
    }
    return widest;
  }

  /// The code-unit runs [text]'s caption measurement breaks into — the
  /// engine break iterator's word runs, with runs of the CJK characters
  /// that line-break between glyphs subdivided at the engine's real
  /// line-break opportunities (normally one glyph), so a spaceless Japanese
  /// or Chinese caption is never one unbreakable run. Contiguous, ordered,
  /// covering [text]. [painter] must have laid [text] out at infinite width.
  List<(int, int)> _captionRuns(
    String text,
    TextPainter painter,
    TextStyle style,
    DefaultTextStyle ambient,
    TextScaler textScaler,
  ) {
    final runs = <(int, int)>[];
    var cursor = 0;
    final seen = <int>{};
    for (var offset = 0; offset <= text.length; offset += 1) {
      final range = painter.getWordBoundary(TextPosition(offset: offset));
      if (range.start == range.end || !seen.add(range.start)) continue;
      if (range.end <= cursor) continue;
      // Word ranges normally partition the text. If one ever starts after
      // the cursor, measure the skipped span as its own run instead of
      // absorbing it into the next word or glyph-breakable run.
      if (range.start > cursor) {
        runs.add((cursor, range.start));
        cursor = range.start;
      }
      var start = math.max(cursor, range.start);
      if (_isGlyphBreakableRun(text, start, range.end)) {
        for (final k in _probedLineBreaks(
          text,
          start,
          range.end,
          style,
          ambient,
          textScaler,
        )) {
          runs.add((start, k));
          start = k;
        }
      }
      runs.add((start, range.end));
      cursor = range.end;
    }
    if (cursor < text.length) {
      runs.add((cursor, text.length));
    }
    return runs;
  }

  /// Whether the run's characters include the CJK ones the line breaker
  /// may split between glyphs — kana, ideographs, Hangul and their
  /// punctuation and fullwidth forms.
  // shortcut: kinsoku punctuation and astral ideographs are neither probed
  // nor tested — no shipped caption has either; revisit when one does.
  bool _isGlyphBreakableRun(String text, int start, int end) {
    for (var i = start; i < end; i += 1) {
      final unit = text.codeUnitAt(i);
      if ((unit >= 0x2E80 && unit <= 0x9FFF) ||
          (unit >= 0xAC00 && unit <= 0xD7FF) ||
          (unit >= 0xF900 && unit <= 0xFAFF) ||
          (unit >= 0xFF00 && unit <= 0xFFEF)) {
        return true;
      }
    }
    return false;
  }

  /// The offsets in [start]..[end) where the engine's line breaker breaks
  /// [text] here, measured the way the engine breaks a line: "\u200B" +
  /// [text] (the marker is a UAX-14 line-break opportunity of its own) laid
  /// out once at infinite width — each prefix's width reads off that layout
  /// as the caret x at offset 1 + k, and a probe of the same marked text at
  /// a width fitting exactly that prefix plus half the next glyph ends its
  /// first line at k + 1 iff the engine breaks there. Display text is never
  /// sliced: prefix widths come from caret positions in the one full
  /// layout, never from substring painters.
  List<int> _probedLineBreaks(
    String text,
    int start,
    int end,
    TextStyle style,
    DefaultTextStyle ambient,
    TextScaler textScaler,
  ) {
    final marked = _painter('\u200B$text', style, ambient, textScaler)
      ..layout();
    double caretX(int offset) =>
        marked.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dx;
    final probe = _painter('\u200B$text', style, ambient, textScaler);
    final breaks = <int>[];
    try {
      for (var k = start + 1; k < end; k += 1) {
        final fitsUpTo = caretX(1 + k) + (caretX(k + 2) - caretX(k + 1)) / 2;
        probe.layout(maxWidth: fitsUpTo);
        if (probe.getLineBoundary(const TextPosition(offset: 0)).end == 1 + k) {
          breaks.add(k);
        }
      }
    } finally {
      marked.dispose();
      probe.dispose();
    }
    return breaks;
  }
}

/// The narrowest recruit-card width that keeps every engine-unbreakable
/// caption run whole — the first three recruits' widest name run at the
/// hero cards' 14px readout, or the outcome's widest run at its 10px micro
/// label — rounded with the single-line guard plus the caption padding.
double measureFlareHeroMinCardWidth({
  required FlareCaptionMeasurement measurement,
  required AppLocalizations l10n,
  required OrionUiTheme uiTheme,
  required List<FlareDraw> recruits,
  required DefaultTextStyle ambient,
  TextScaler? textScaler,
}) {
  var widest = 0.0;
  for (final draw in recruits.take(3)) {
    widest = math.max(
      widest,
      measurement._widestUnbreakableRunWidth(
        draw.character.displayName(l10n),
        OrionTypography.readout(size: 14, color: uiTheme.textPrimary),
        ambient,
        textScaler: textScaler,
      ),
    );
  }
  widest = math.max(
    widest,
    measurement._widestUnbreakableRunWidth(
      l10n.flareNewRecruit,
      OrionTypography.microLabel(
        size: 10,
        color: uiTheme.naniteGreen,
      ).copyWith(letterSpacing: 1.1),
      ambient,
      textScaler: textScaler,
    ),
  );
  return widest.ceilToDouble() + 1 + flarePortraitCaptionPad.horizontal;
}

/// Settles a caption reservation whose measure can grow as the width it
/// reserves narrows the card. Each round measures at the width the current
/// reservation produces and adopts the larger height; because a narrower
/// measure wraps no shorter, the reservation only grows. If the round bound
/// runs out anyway, measure at the narrowest width the card can ever paint,
/// which dominates every width the clamp and cap can produce.
double settleFlareCaptionReservation({
  required double initial,
  required double Function(double reservation) measureAtReservation,
  required double Function() measureAtNarrowest,
  int roundBound = _flareCaptionEstimateRounds,
}) {
  var reserved = initial;
  var settled = false;
  for (var round = 0; round < roundBound; round += 1) {
    final painted = measureAtReservation(reserved);
    if (painted <= reserved) {
      settled = true;
      break;
    }
    reserved = painted;
  }
  return settled ? reserved : measureAtNarrowest();
}
