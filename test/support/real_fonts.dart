import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the Flutter SDK's real Roboto — and by default the Material icon —
/// fonts so text uses production metrics. The host test harness otherwise
/// falls back to 1em-per-glyph placeholder glyphs, which cannot expose real
/// truncation.
Future<void> loadRealFonts({bool withMaterialIcons = true}) async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    fail('FLUTTER_ROOT is not set; cannot load real Roboto metrics.');
  }
  final loader = FontLoader('Roboto');
  for (final file in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]) {
    final fontFile = File('$root/bin/cache/artifacts/material_fonts/$file');
    if (!fontFile.existsSync()) fail('Missing SDK font: ${fontFile.path}');
    final bytes = fontFile.readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();

  for (final family in const {
    'Oxanium': ['Oxanium[wght].ttf'],
    'ChakraPetch': ['ChakraPetch-Bold.ttf'],
  }.entries) {
    final familyLoader = FontLoader(family.key);
    for (final fileName in family.value) {
      final file = File('assets/fonts/$fileName');
      if (!file.existsSync()) fail('Missing project font: ${file.path}');
      familyLoader.addFont(
        Future.value(ByteData.view(file.readAsBytesSync().buffer)),
      );
    }
    await familyLoader.load();
  }

  if (!withMaterialIcons) return;
  final iconFile = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (!iconFile.existsSync()) fail('Missing SDK font: ${iconFile.path}');
  final iconLoader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(iconFile.readAsBytesSync().buffer)));
  await iconLoader.load();
}

/// Family name of the CJK metrics font, for `fontFamilyFallback`.
const cjkMetricsFamily = 'OrionTestCjk';

/// Loads a generated font whose glyphs are empty but every Japanese kana,
/// Chinese character and CJK or full-width punctuation mark advances exactly
/// 1em, as real CJK fonts do.
///
/// Without it the host test harness has no CJK font at all: each character
/// falls back to a `.notdef` box about 0.59em wide, so a Japanese or Chinese
/// screen would measure 40% narrower than on a device and the layout checks
/// would pass for text that overflows. Put [cjkMetricsFamily] in the
/// `fontFamilyFallback` of the theme's text styles.
///
/// `test/support/fonts/cjk_metrics.ttf` was generated with fontTools'
/// `FontBuilder` (units per em 1000, an empty glyph advancing 1000) mapped
/// from U+3000-30FF, U+31F0-31FF, U+3400-4DBF, U+4E00-9FFF and U+FF00-FFEF.
Future<void> loadCjkMetricsFont() async {
  final file = File('test/support/fonts/cjk_metrics.ttf');
  if (!file.existsSync()) fail('Missing test font: ${file.path}');
  final loader = FontLoader(cjkMetricsFamily)
    ..addFont(Future.value(ByteData.view(file.readAsBytesSync().buffer)));
  await loader.load();
}

/// Registers the CJK metrics font as a second face of `ChakraPetch`.
/// [OrionTypography.readout]/[OrionTypography.title] hard-code
/// `fontFamilyFallback: ['ChakraPetch']`, so the theme-level fallback
/// ([cjkMetricsFamily] via `textTheme.apply`) never reaches them — without
/// this loader a CJK heading or numeral paints the harness's 0.59em
/// notdef boxes and layout is measured 40% narrower than on a device.
Future<void> loadCjkTitleMetrics() async {
  final file = File('test/support/fonts/cjk_metrics.ttf');
  if (!file.existsSync()) fail('Missing test font: ${file.path}');
  final loader = FontLoader('ChakraPetch')
    ..addFont(Future.value(ByteData.view(file.readAsBytesSync().buffer)));
  await loader.load();
}
