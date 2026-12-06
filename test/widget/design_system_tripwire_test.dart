import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/orion_typography.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

/// `File.path` uses the platform separator; every comparison below is
/// written against forward slashes, so normalise first or they silently
/// pass/fail off POSIX.
String _posixPath(File file) => file.path.replaceAll('\\', '/');

/// Every hand-written Dart file under lib/. The generated
/// `lib/l10n/app_localizations*.dart` files are skipped: their copy is
/// scanned at the source, in `lib/l10n/app_en.arb`.
Iterable<File> _libDartFiles() sync* {
  for (final e in Directory('lib').listSync(recursive: true)) {
    if (e is! File) continue;
    final path = _posixPath(e);
    if (path.endsWith('.dart') &&
        !path.startsWith('lib/l10n/app_localizations')) {
      yield e;
    }
  }
}

const _rawColorAllowlist = <String>{};

/// Banned pre-retheme vocabulary (HPA-926 spec §2), matched as whole words
/// inside lib/ string literals, case-insensitively. Aurora Gate keeps its
/// name, so it is deliberately absent. The old wordmark 'Orion' as a whole
/// standalone literal is checked separately below.
final RegExp _bannedWordmark = RegExp(r'^\s*Orion\s*$', caseSensitive: false);

final Map<String, RegExp> _bannedVocabulary = {
  'sector': RegExp(r'\bsectors?\b', caseSensitive: false),
  'drone': RegExp(r'\bdrones?\b', caseSensitive: false),
  'credits': RegExp(r'\bcredits?\b', caseSensitive: false),
  'salvage module': RegExp(r'\bsalvage modules?\b', caseSensitive: false),
  'base health': RegExp(r'\bbase health\b', caseSensitive: false),
  'star chart': RegExp(r'\bstar chart\b', caseSensitive: false),
  'world map': RegExp(r'\bworld map\b', caseSensitive: false),
  'R&D': RegExp(r'\bR\s*&\s*D\b', caseSensitive: false),
  'stage: Outpost Alpha': RegExp(r'\bOutpost Alpha\b', caseSensitive: false),
  'stage: Nebula Relay': RegExp(r'\bNebula Relay\b', caseSensitive: false),
  'stage: Salvage Rift': RegExp(r'\bSalvage Rift\b', caseSensitive: false),
  'stage: Asteroid Foundry': RegExp(
    r'\bAsteroid Foundry\b',
    caseSensitive: false,
  ),
  'stage: Void Bastion': RegExp(r'\bVoid Bastion\b', caseSensitive: false),
  'stage: Singularity Core': RegExp(
    r'\bSingularity Core\b',
    caseSensitive: false,
  ),
  'boss: Relay Breaker': RegExp(r'\bRelay Breaker\b', caseSensitive: false),
  'boss: Shield Matriarch': RegExp(
    r'\bShield Matriarch\b',
    caseSensitive: false,
  ),
  'boss: Swarm Queen': RegExp(r'\bSwarm Queen\b', caseSensitive: false),
  'boss: Armored Excavator': RegExp(
    r'\bArmored Excavator\b',
    caseSensitive: false,
  ),
  'boss: Regen Warden': RegExp(r'\bRegen Warden\b', caseSensitive: false),
  'boss: Siege Carrier': RegExp(r'\bSiege Carrier\b', caseSensitive: false),
  'old eyebrow': RegExp(r'\bSPACE TOWER DEFENSE\b', caseSensitive: false),
  'old tagline': RegExp(r'\bHOLD THE SECTOR\b', caseSensitive: false),
};

/// Explicit (normalized file path, exact literal) exemptions. A whole-file
/// exemption is impossible by construction. Every entry carries a reason:
/// internal keys/asset paths that must stay stable, diagnostics, and the
/// legitimate scrap-drone / Scrip ration-credit copy the spec protects.
const _vocabularyAllowlist = <(String, String)>{
  (
    'lib/game/ui/mission_command_hud.dart',
    'mission-status-credits',
  ), // stable widget key of the Gold anchor
  (
    'lib/game/ui/world_map_view.dart',
    'sector-route-layer',
  ), // stable widget key of the route layer
  (
    'lib/game/ui/world_map_view.dart',
    'sector-stage-\${stage.id}',
  ), // stable widget key per route stage node
  (
    'lib/game/ui/world_map_view.dart',
    'sector-caption-\${stage.id}',
  ), // stable widget key per route stage caption
  (
    'lib/game/ui/tower_inspector.dart',
    'Drones',
  ), // Scrap Drones bay drone-count stat (kept mechanical term)
  (
    'lib/game/ui/tower_inspector.dart',
    'Drone dmg',
  ), // Scrap Drones bay per-drone damage stat (kept mechanical term)
  (
    'lib/game/ui/tower_inspector.dart',
    'Drone life',
  ), // Scrap Drones bay drone-lifetime stat (kept mechanical term)
  (
    'lib/game/ui/tower_inspector.dart',
    'Drone fire',
  ), // Scrap Drones bay drone attack-interval stat (kept mechanical term)
  (
    'lib/game/ui/tower_inspector.dart',
    'Max drones',
  ), // Scrap Drones bay active-cap stat (kept mechanical term)
  (
    'lib/game/ui/camp_view.dart',
    'DRONE DMG',
  ), // Camp secondary-metric label for the Scrap Drones bay
  (
    'lib/game/ui/codex_view.dart',
    'Drone dmg',
  ), // Codex secondary-metric label for the Scrap Drones bay
  (
    'lib/game/ui/codex_view.dart',
    'Drones',
  ), // Codex Scrap Drones specialty line (drone count, cap and stats)
};

/// ARB keys exempt from the banned vocabulary: the legitimate scrap-drone
/// copy the spec protects (Tetsuo's Scrap Drones bay). Keyed by the ARB key
/// in `lib/l10n/app_en.arb`, never by value, so a reworded string is still
/// scanned.
const _arbVocabularyAllowlist = <String>{
  'towerTypeDroneBay', // the Drone Bay combat style's canonical label
  'specializationInterceptorBayRole', // Tetsuo's scrap drones, mechanical term
  'specializationHunterBayRole', // drone-bay mechanical copy (unfielded)
  'characterTetsuoRole', // names his Scrap Drones bay
  'moduleSalvagedDronesEffect', // Scrap Workshop boosts the bay's drones
  'codexEffectDronesTitle', // Codex Scrap Drones effect title
  'codexEffectDronesDescription', // Codex Scrap Drones effect copy
};

/// Every player-facing value in the English ARB (placeholders metadata and
/// `@key` entries excluded), by key.
Map<String, String> _arbValues() {
  final arb =
      jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
          as Map<String, Object?>;
  return {
    for (final entry in arb.entries)
      if (!entry.key.startsWith('@') && entry.value is String)
        entry.key: entry.value as String,
  };
}

/// Banned-vocabulary hits across the English ARB as `key [term]` strings,
/// honouring [_arbVocabularyAllowlist].
List<String> _arbVocabularyHits(Map<String, String> values) => [
  for (final entry in values.entries)
    if (!_arbVocabularyAllowlist.contains(entry.key))
      for (final term in _bannedVocabulary.entries)
        if (term.value.hasMatch(entry.value)) '${entry.key} [${term.key}]',
  for (final entry in values.entries)
    if (!_arbVocabularyAllowlist.contains(entry.key) &&
        _bannedWordmark.hasMatch(entry.value))
      '${entry.key} [old wordmark]',
];

/// The result of one source scan: every string literal with its 1-based
/// start line, plus the source with comments blanked (for import/part
/// detection the literal text is kept out of [code]).
final class _DartScanResult {
  _DartScanResult(this.literals, this.code);

  final List<(int, String)> literals;
  final String code;
}

/// Lightweight Dart string-literal extractor: walks the source character by
/// character, collecting the contents of ', "', r'', triple-quoted and
/// multiline literals, honouring the rules that decide where Dart literals
/// actually end — escapes in non-raw strings, no escapes in raw strings,
/// quotes inside `${…}` interpolation, nested /* */ block comments, and
/// Dart's adjacent-strings concatenation. Import/export/part directive URIs
/// are dropped (including URIs on continuation lines and conditional
/// `if (…) 'uri'` variants). No analyzer dependency.
_DartScanResult _scanDartLiterals(String source) =>
    _DartLiteralScanner(source).scan();

final class _DartLiteralScanner {
  _DartLiteralScanner(this.source);

  final String source;
  final literals = <(int, String)>[];
  final code = StringBuffer();

  /// Code text since the last statement boundary (`;`, `{`, `}`): the
  /// context used to recognise a directive's keyword before its first URI.
  final _tail = StringBuffer();
  var i = 0;
  var line = 1;

  /// True while consuming an import/export/part directive's strings —
  /// carries across line breaks and conditional `if (…)` URIs until the
  /// directive's terminating `;`.
  var _inDirective = false;

  /// Directive status of the literal currently being read (nested
  /// interpolation literals inherit it).
  var _currentDirective = false;

  /// The content sinks of literals currently open; the top receives the
  /// body text. A nested interpolation literal pushes its own sink, which
  /// removes its text from the enclosing literal's content.
  final _contentStack = <StringBuffer>[StringBuffer()];

  StringBuffer get _content => _contentStack.last;

  /// After an `import`/`export`/`part` keyword, a directive tail may only
  /// contain `of`/`as`/`show`/`hide`/`deferred`/conditional-`if(…)` tokens
  /// (and leading metadata) before its first URI — never `=` or call
  /// syntax, so `part = 'x'` or `part.foo('x')` stay ordinary literals.
  static final _directiveTail = RegExp(
    r'^\s*(?:@\w+(?:\([^()]*\))?\s*)*(?:import|export|part)\b'
    r'(?:\s+(?:of|as|show|hide|deferred|if\s*\([a-zA-Z0-9_.]*\)))*\s*$',
  );

  bool startsWith(String needle, int at) =>
      at + needle.length <= source.length && source.startsWith(needle, at);

  void _blankChar(String c) {
    if (c == '\n') {
      line += 1;
      code.write('\n');
    } else {
      code.write(' ');
    }
  }

  /// Consumes one non-string code character, feeding the directive tail.
  void _writeCode(String c) {
    if (c == '\n') line += 1;
    _tail.write(c);
    if (c == ';' || c == '{' || c == '}') {
      _inDirective = false;
      _tail.clear();
    } else if (_tail.length > 400) {
      final kept = _tail.toString().substring(_tail.length - 200);
      _tail
        ..clear()
        ..write(kept);
    }
    code.write(c);
  }

  void _skipLineComment() {
    while (i < source.length && source[i] != '\n') {
      _blankChar(source[i]);
      i += 1;
    }
  }

  /// Blanks a block comment, honouring Dart's nested block comments: the
  /// comment only ends at the `*/` matching the opening `/*`'s depth. One
  /// space enters the directive tail: comments are token separators, so
  /// `part/* c */of` still reads as the `part of` keyword pair.
  void _skipBlockComment() {
    _tail.write(' ');
    var depth = 1;
    _blankChar('/');
    _blankChar('*');
    i += 2;
    while (i < source.length && depth > 0) {
      if (startsWith('/*', i)) {
        depth += 1;
        _blankChar('/');
        _blankChar('*');
        i += 2;
      } else if (startsWith('*/', i)) {
        depth -= 1;
        _blankChar('*');
        _blankChar('/');
        i += 2;
      } else {
        _blankChar(source[i]);
        i += 1;
      }
    }
  }

  /// Blanks whitespace and comments, stopping on the next significant
  /// character (consumed characters are gone; the caller re-reads `i`).
  void _skipTrivia() {
    while (i < source.length) {
      final c = source[i];
      if (c == '\n' || c == ' ' || c == '\t' || c == '\r') {
        _blankChar(c);
        i += 1;
      } else if (c == '/' && startsWith('//', i)) {
        _skipLineComment();
      } else if (c == '/' && startsWith('/*', i)) {
        _skipBlockComment();
      } else {
        return;
      }
    }
  }

  _DartScanResult scan() {
    while (i < source.length) {
      final c = source[i];
      if (c == '\n' || c == ' ' || c == '\t' || c == '\r') {
        _writeCode(c);
        i += 1;
      } else if (c == '/' && startsWith('//', i)) {
        _skipLineComment();
      } else if (c == '/' && startsWith('/*', i)) {
        _skipBlockComment();
      } else if (c == "'" || c == '"') {
        _readLiteral(raw: false);
      } else if ((c == 'r' || c == 'R') &&
          i + 1 < source.length &&
          (source[i + 1] == "'" || source[i + 1] == '"')) {
        _blankChar(c);
        i += 1;
        _readLiteral(raw: true);
      } else {
        _writeCode(c);
        i += 1;
      }
    }
    return _DartScanResult(literals, code.toString());
  }

  bool _rawPrefixFollows() =>
      (source[i] == 'r' || source[i] == 'R') &&
      i + 1 < source.length &&
      (source[i + 1] == "'" || source[i + 1] == '"');

  /// Reads one (possibly adjacent-concatenated) string literal starting at
  /// its opening quote and records it unless it belongs to a directive.
  /// Shared by top-level literals and literals nested inside `${…}`, so a
  /// nested run joins and matches exactly like a top-level one. (The
  /// directive probe below is inert for nested calls: `_tail` is only fed
  /// at top level and was already evaluated when the enclosing literal
  /// began.)
  void _readLiteral({required bool raw}) {
    var isRaw = raw;
    final startsDirective =
        !_inDirective && _directiveTail.hasMatch(_tail.toString());
    if (startsDirective) _inDirective = true;
    _currentDirective = _inDirective;
    final startLine = line;
    final content = StringBuffer();
    _contentStack.add(content);
    while (true) {
      final quoteChar = source[i];
      final triple = startsWith(quoteChar * 3, i);
      final quote = triple ? quoteChar * 3 : quoteChar;
      for (var k = 0; k < quote.length; k++) {
        _blankChar(quoteChar);
        i += 1;
      }
      _readStringBody(quote, raw: isRaw, triple: triple);
      if (!startsWith(quote, i)) break; // unterminated (or EOF)
      for (var k = 0; k < quote.length; k++) {
        _blankChar(quoteChar);
        i += 1;
      }
      // Dart concatenates neighbouring string literals; keep reading into
      // the same literal when only trivia separates the next quote.
      _skipTrivia();
      if (i >= source.length) break;
      final nextRaw = _rawPrefixFollows();
      final nextQuoteChar = source[i];
      if (nextQuoteChar != "'" && nextQuoteChar != '"' && !nextRaw) break;
      isRaw = nextRaw;
      if (nextRaw) {
        _blankChar(source[i]);
        i += 1;
      }
    }
    _contentStack.removeLast();
    if (!_currentDirective) literals.add((startLine, content.toString()));
  }

  /// Reads a string body (quotes already consumed) into the active content
  /// sink: escapes in non-raw strings, `${…}` interpolation opening nested
  /// literals, and multi-line bodies in triple-quoted literals.
  void _readStringBody(
    String quote, {
    required bool raw,
    required bool triple,
  }) {
    while (i < source.length && !startsWith(quote, i)) {
      final c = source[i];
      if (!raw && c == '\\' && i + 1 < source.length) {
        _content
          ..write(c)
          ..write(source[i + 1]);
        _blankChar(c);
        _blankChar(source[i + 1]);
        i += 2;
        continue;
      }
      // A newline cannot appear in a single-line literal; stop before it so
      // a malformed literal cannot swallow the rest of the file.
      if (c == '\n' && !triple) return;
      if (!raw && c == r'$' && startsWith('\${', i)) {
        _readInterpolation();
        continue;
      }
      _content.write(c);
      _blankChar(c);
      i += 1;
    }
  }

  /// Consumes a `${ … }` expression: its text stays part of the enclosing
  /// literal's content, but string literals inside it are read through
  /// their own sinks and recorded as separate literals.
  void _readInterpolation() {
    _content.write('\${');
    _blankChar(r'$');
    _blankChar('{');
    i += 2;
    var braceDepth = 0;
    while (i < source.length) {
      final c = source[i];
      if (c == "'" || c == '"') {
        _readLiteral(raw: false);
        continue;
      }
      if (_rawPrefixFollows()) {
        _blankChar(c);
        i += 1;
        _readLiteral(raw: true);
        continue;
      }
      if (c == '/' && startsWith('//', i)) {
        _skipLineComment();
        continue;
      }
      if (c == '/' && startsWith('/*', i)) {
        _skipBlockComment();
        continue;
      }
      if (c == '{') braceDepth += 1;
      if (c == '}') {
        if (braceDepth == 0) {
          _content.write(c);
          _blankChar(c);
          i += 1;
          return;
        }
        braceDepth -= 1;
      }
      _content.write(c);
      _blankChar(c);
      i += 1;
    }
  }
}

/// Every banned-vocabulary hit in [source], reported as (line, term,
/// literal). Entries in [allowlist] are (path, literal) pairs; only exact
/// matches for [path] are exempt. Used directly by the detector self-tests
/// below.
List<(int, String, String)> _vocabularyHits(
  String source, {
  String path = 'any.dart',
  Set<(String, String)> allowlist = const {},
}) {
  final scan = _scanDartLiterals(source);
  final hits = <(int, String, String)>[];
  for (final (line, literal) in scan.literals) {
    for (final entry in _bannedVocabulary.entries) {
      if (entry.value.hasMatch(literal) &&
          !allowlist.contains((path, literal))) {
        hits.add((line, entry.key, literal));
      }
    }
    if (_bannedWordmark.hasMatch(literal) &&
        !allowlist.contains((path, literal))) {
      hits.add((line, 'old wordmark', literal));
    }
  }
  return hits;
}

void main() {
  test('no game UI file blurs a backdrop', () {
    final offenders = [
      for (final file in _libDartFiles())
        if (file.readAsStringSync().contains('BackdropFilter') ||
            file.readAsStringSync().contains('ImageFilter.blur'))
          _posixPath(file),
    ];
    expect(
      offenders,
      isEmpty,
      reason:
          'the arcade command deck renders solid panels only; the blur tier '
          'is retired, so neither BackdropFilter nor ImageFilter.blur may '
          'appear anywhere in lib/',
    );
  });

  test('the retired surface APIs are gone', () {
    final offenders = [
      for (final file in _libDartFiles())
        if (file.readAsStringSync().contains('OrionSurfaceTier') ||
            file.readAsStringSync().contains('OrionInnerSurface') ||
            file.readAsStringSync().contains('MissionSurface'))
          _posixPath(file),
    ];
    expect(
      offenders,
      isEmpty,
      reason:
          'one surface API remains: OrionSurface with a semantic role. The '
          'blur-tier enum and both adapters were removed in the foundation '
          'change; do not reintroduce them',
    );
  });

  test('raw colors stay inside orion_ui_theme.dart in game UI', () {
    final rawColor = RegExp(r'Color\(0x');
    final offenders = <String>[
      for (final file in _libDartFiles())
        if (_posixPath(file).contains('/game/ui/') &&
            !_posixPath(file).endsWith('orion_ui_theme.dart') &&
            rawColor.hasMatch(file.readAsStringSync()))
          _posixPath(file),
    ]..sort();
    expect(
      offenders.toSet(),
      _rawColorAllowlist,
      reason:
          'game UI consumes theme roles; a raw Color(0x...) literal belongs '
          'in orion_ui_theme.dart. Files awaiting their restyle task sit in '
          '_rawColorAllowlist, which only shrinks until Task 5 empties it',
    );
  });

  test('named palette literals stay inside orion_ui_theme.dart in game UI', () {
    final namedLiteral = RegExp(r'\bColors\.(\w+)\b');
    const allowed = {'transparent'};
    final offenders = <String>[
      for (final file in _libDartFiles())
        if (_posixPath(file).contains('/game/ui/') &&
            !_posixPath(file).endsWith('orion_ui_theme.dart'))
          for (final literal
              in namedLiteral
                  .allMatches(file.readAsStringSync())
                  .map((m) => m.group(1)!)
                  .toSet()
                  .difference(allowed))
            '${_posixPath(file)}: Colors.$literal',
    ]..sort();
    expect(
      offenders,
      isEmpty,
      reason:
          'game UI consumes theme roles; a named Colors.* literal belongs '
          'in orion_ui_theme.dart like any other raw color. Only '
          'Colors.transparent is structural and allowed',
    );
  });

  test('no game UI label dips below the 10px floor', () {
    final tiny = RegExp(r'(fontSize|size):\s*[89][.\s,);]');
    final offenders = <String>[
      for (final file in _libDartFiles())
        if (_posixPath(file).contains('/game/ui/') &&
            tiny.hasMatch(file.readAsStringSync()))
          _posixPath(file),
    ]..sort();
    expect(
      offenders,
      isEmpty,
      reason:
          'the kit scale has no legible label below 10px; route text '
          'through OrionTypography roles at the 10px floor or above',
    );
  });

  test('every allowlisted file still needs the exception', () {
    final rawColor = RegExp(r'Color\(0x');
    final stale = [
      for (final path in _rawColorAllowlist)
        if (!File(path).existsSync() ||
            !rawColor.hasMatch(File(path).readAsStringSync()))
          path,
    ];
    expect(
      stale,
      isEmpty,
      reason:
          'an allowlist entry whose file no longer holds raw colors is '
          'stale; remove it so the list keeps shrinking to zero',
    );
  });

  test('the chamfered CommandFrame primitive is gone', () {
    final offenders = [
      for (final file in _libDartFiles())
        if (file.readAsStringSync().contains('commandFramePath') ||
            file.readAsStringSync().contains('CommandFrame'))
          _posixPath(file),
    ];
    expect(
      offenders,
      isEmpty,
      reason: 'surfaces are rounded only: no chamfer, no bevelled plate',
    );
  });

  test('game UI does not read Material TextTheme', () {
    final offenders = [
      for (final file in _libDartFiles())
        if (_posixPath(file).contains('/ui/') &&
            file.readAsStringSync().contains('textTheme'))
          _posixPath(file),
    ];
    expect(
      offenders,
      isEmpty,
      reason: 'type comes from OrionTypography, not Material roles',
    );
  });

  test('screen titles go through OrionTitle', () {
    // OrionTitle carries the caps and keeps the real copy as the semantics
    // label. A bare Text styled with the title role renders sentence case and
    // drifts the screen back off the sheet, so the role's only caller is the
    // widget that owns it.
    final offenders = [
      for (final file in _libDartFiles())
        if (!_posixPath(file).endsWith('orion_typography.dart') &&
            file.readAsStringSync().contains('OrionTypography.title'))
          _posixPath(file),
    ];
    expect(
      offenders,
      isEmpty,
      reason: 'use OrionTitle; it owns the caps and the semantics label',
    );
  });

  test('OrionTitle is handed real copy, never a shouted literal', () {
    // Passing an already-uppercased string would double-apply the rule and
    // leave assistive tech spelling out the shout. An acronym has no
    // mixed-case form — 'R & D' *is* the real copy — so the check only
    // fires on a shouted run of two or more letters.
    final offenders = <String>[];
    final call = RegExp(r"OrionTitle\(\s*'([^']*)'");
    final shouted = RegExp(r'[A-Z]{2,}');
    for (final file in _libDartFiles()) {
      for (final match in call.allMatches(file.readAsStringSync())) {
        final literal = match.group(1)!;
        if (literal.toUpperCase() == literal &&
            literal.toLowerCase() != literal &&
            shouted.hasMatch(literal)) {
          offenders.add('${_posixPath(file)}: $literal');
        }
      }
    }
    expect(offenders, isEmpty, reason: 'OrionTitle uppercases for display');
  });

  test('Material components take Orion colours, not a generated seed', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(
      main.contains('ColorScheme.fromSeed'),
      isFalse,
      reason: 'a seeded scheme colours Material widgets off palette',
    );
  });

  test('microLabel cannot be white', () {
    expect(
      () => OrionTypography.microLabel(color: OrionUiTheme.dark.textPrimary),
      throwsArgumentError,
    );
  });

  group('vocabulary tripwire detector', () {
    void expectFlagged(String source, String termFragment) {
      final hits = _vocabularyHits(source);
      expect(hits, isNotEmpty, reason: 'should flag: $source');
      expect(
        hits.map((h) => h.$2).join(' ').toLowerCase(),
        contains(termFragment.toLowerCase()),
        reason: 'should flag "$source" as $termFragment',
      );
    }

    void expectClean(String source) {
      expect(
        _vocabularyHits(source),
        isEmpty,
        reason: 'should ignore: $source',
      );
    }

    test('flags mixed-case and plural vocabulary words', () {
      expectFlagged("const s = 'Sectors';", 'sector');
      expectFlagged("const s = 'all sectors cleared';", 'sector');
      expectFlagged("const s = 'SECTOR 01';", 'sector');
      expectFlagged("const s = 'sector key art';", 'sector');
      expectFlagged("const s = 'World Map';", 'world map');
      expectFlagged("const s = 'World Map (Unsaved)';", 'world map');
      expectFlagged("const s = 'Sector Map';", 'sector');
      expectFlagged("const s = 'Return to the world map';", 'world map');
      expectFlagged("const s = 'Clear bonus 45 credits';", 'credits');
      expectFlagged("'Credits \${gold}';", 'credits');
      expectFlagged("'Total \${n} credits earned';", 'credits');
      expectFlagged("const s = '20 base health';", 'base health');
      expectFlagged("const s = 'a drone';", 'drone');
      expectFlagged("const s = 'DrOnEs incoming';", 'drone');
      expectFlagged("const s = 'Salvage Module 1 of 3';", 'salvage module');
      expectFlagged(
        "const s = 'No Salvage Modules acquired';",
        'salvage module',
      );
      expectFlagged("const s = 'Star chart backdrop';", 'star chart');
      expectFlagged("const s = 'R&D bay';", 'R&D');
      expectFlagged("const s = 'R & D lab';", 'R&D');
      expectFlagged("const s = 'Outpost Alpha';", 'Outpost Alpha');
      expectFlagged("const s = 'OUTPOST ALPHA run';", 'Outpost Alpha');
      expectFlagged("const s = 'Nebula Relay';", 'Nebula Relay');
      expectFlagged("const s = 'Salvage Rift';", 'Salvage Rift');
      expectFlagged("const s = 'Asteroid Foundry';", 'Asteroid Foundry');
      expectFlagged("const s = 'Void Bastion';", 'Void Bastion');
      expectFlagged("const s = 'Singularity Core';", 'Singularity Core');
      expectFlagged("const s = 'Relay Breaker';", 'Relay Breaker');
      expectFlagged("const s = 'Shield Matriarch';", 'Shield Matriarch');
      expectFlagged("const s = 'Swarm Queen';", 'Swarm Queen');
      expectFlagged("const s = 'Armored Excavator';", 'Armored Excavator');
      expectFlagged("const s = 'Regen Warden';", 'Regen Warden');
      expectFlagged("const s = 'Siege Carrier';", 'Siege Carrier');
      expectFlagged("const s = 'HOLD THE SECTOR';", 'old tagline');
      expectFlagged("const s = 'SPACE TOWER DEFENSE';", 'old eyebrow');
      expectFlagged("const s = 'Orion';", 'old wordmark');
    });

    test('ignores identifiers, internal ids, paths, comments and imports', () {
      expectClean('final x = basicDrone.index;');
      expectClean('final x = _sectorIndex + 1;');
      expectClean('enum Foo { droneBay }');
      expectClean("OrionArt.stage(stage); // paints the old sector tile");
      expectClean('/* sectors and drones */ final x = 1;');
      expectClean("import 'package:orion/game/ui/world_map_view.dart';");
      expectClean("part 'sector_map_layout.g.dart';");
      expectClean(
        "final p = 'assets/images/reactor_rim_ui/stages/outpost-alpha.png';",
      );
      expectClean("final p = 'reactor_rim_ui/boards/nebula.png';");
      expectClean("const id = 'salvage-rift';");
      expectClean("const id = 'singularity-core';");
      expectClean("const s = 'Aurora Gate';");
      expectClean("const s = 'Camp Orion';");
      expectClean("const s = 'ORION // THE WATCH';");
      expectClean("const s = 'The Frost Heart';");
    });

    test('reports the literal start line across multiline strings', () {
      final source =
          "final a = '''\n"
          "clean\n"
          "''';\n"
          "final b = '''\n"
          "\${1 +\n"
          "2}''';\n"
          "const s = 'World Map';";
      final hits = _vocabularyHits(source);
      expect(hits, hasLength(1));
      expect(hits.single.$1, 7);
    });

    test('escaped quotes do not end a literal', () {
      expectFlagged("const s = 'the drones\\'s march';", 'drone');
      expectClean("const s = 'clean string with \\'quotes\\' only';");
    });

    test('quoted strings inside interpolation are still literals', () {
      // Text('${ready ? 'World Map' : 'Back'}') — the quotes inside the
      // ${…} expression do not close the outer literal, and the nested
      // copy is real player-facing text.
      expectFlagged("Text('\${ready ? 'World Map' : 'Back'}');", 'world map');
      expectFlagged(
        "label: '\${chosen == null ? 'credits' : 'gold'}';",
        'credits',
      );
    });

    test('raw strings do not treat a backslash as an escape', () {
      // r'path\' is a complete raw string (Dart honours no escapes in raw
      // literals); the literal after it must still be scanned.
      expectFlagged(r"final p = r'path\'; final s = 'World Map';", 'world map');
      expectClean(r"final p = r'assets/images/world-map.png';");
    });

    test('nested block comments close at the matching depth', () {
      // Dart block comments nest: the outer comment only ends after the
      // inner one closes, so everything before the final */ is comment.
      expectFlagged(
        "/* outer /* inner */\nstill commented ' here */\nfinal s = 'World Map';",
        'world map',
      );
      expectClean("/* a /* b */ 'World Map' */ void f() {}");
    });

    test('directives split across lines are still skipped', () {
      // A conditional URI on its own continuation line is still part of
      // the import, and a part URI split off the keyword stays a URI.
      expectClean("import 'a.dart'\n    if (dart.library.io) 'orion';");
      expectClean("part\n    'orion';");
    });

    test('adjacent concatenated strings join before matching', () {
      // Dart concatenates neighbouring string literals; the phrase check
      // must see the joined value, not the split halves.
      expectFlagged("Text('World ' 'Map');", 'world map');
      expectFlagged("final s = 'World '\n    'Map';", 'world map');
    });

    test('adjacent literals inside an interpolation join before matching', () {
      // Text('${ready ? 'World ' 'Map' : 'Back'}') — adjacency applies
      // inside ${…} too, so the interpolated run is one literal and the
      // split halves must not hide the phrase from the matcher.
      expectFlagged(
        "Text('\${ready ? 'World ' 'Map' : 'Back'}');",
        'world map',
      );
    });

    test('comments between directive tokens still separate them', () {
      // part/* comment */of 'orion'; — a block comment is trivia between
      // the part and of tokens, so the URI stays a directive URI and must
      // not surface as a literal (the old Orion wordmark).
      expectClean("part/* comment */of 'orion';");
    });

    test('allowlist exempts exactly one path + literal pair', () {
      const source = "const a = 'Scrip credits'; const b = 'credits';";
      final hits = _vocabularyHits(
        source,
        allowlist: {('any.dart', 'Scrip credits')},
      );
      expect(hits, hasLength(1));
      expect(hits.single.$3, 'credits');
      // The same literal at a different path is not exempt: allowlist
      // entries pin (path, literal) pairs, never the literal alone.
      final elsewhere = _vocabularyHits(
        source,
        path: 'lib/other/place.dart',
        allowlist: {('any.dart', 'Scrip credits')},
      );
      expect(elsewhere, hasLength(2));
      expect(elsewhere.map((h) => h.$3), contains('Scrip credits'));
    });

    test('every vocabulary allowlist entry is still needed', () {
      final stale = [
        for (final (path, literal) in _vocabularyAllowlist)
          if (!File(path).existsSync() ||
              !_scanDartLiterals(
                File(path).readAsStringSync(),
              ).literals.any((entry) => entry.$2 == literal))
            '$path: "$literal"',
      ];
      expect(
        stale,
        isEmpty,
        reason:
            'A vocabulary allowlist entry no longer matches lib/ source. '
            'Delete it — exceptions must stay narrow and real',
      );
    });
  });

  test('lib copy uses Last Hearth vocabulary only', () {
    final offenders = <String>[
      for (final file in _libDartFiles())
        for (final (line, term, literal) in _vocabularyHits(
          file.readAsStringSync(),
          path: _posixPath(file),
          allowlist: _vocabularyAllowlist,
        ))
          '${_posixPath(file)}:$line: [$term] "${literal.length > 80 ? '${literal.substring(0, 80)}…' : literal}"',
    ]..sort();
    expect(
      offenders,
      isEmpty,
      reason:
          'lib/ still carries pre-retheme copy. Correct the copy in the '
          'canonical owner (or, for stable internal keys/paths and the '
          'spec-protected scrap-drone/Scrip wording, add a narrow '
          '(path, literal) allowlist entry with a reason). Do not silence '
          'player-facing old labels here',
    );
  });

  test('English ARB copy uses Last Hearth vocabulary only', () {
    final offenders = _arbVocabularyHits(_arbValues())..sort();
    expect(
      offenders,
      isEmpty,
      reason:
          'lib/l10n/app_en.arb still carries pre-retheme copy. Correct the '
          'string at its key (or, for the spec-protected scrap-drone '
          'wording, add a narrow key to _arbVocabularyAllowlist with a '
          'reason). Do not silence player-facing old labels here',
    );
  });

  test('every ARB vocabulary allowlist key is still needed', () {
    final values = _arbValues();
    final stale = [
      for (final key in _arbVocabularyAllowlist)
        if (!values.containsKey(key) ||
            !_bannedVocabulary.values.any((rx) => rx.hasMatch(values[key]!)))
          key,
    ];
    expect(
      stale,
      isEmpty,
      reason:
          'An ARB allowlist key no longer exists or no longer trips the '
          'banned vocabulary. Delete it — exceptions must stay narrow',
    );
  });
}
