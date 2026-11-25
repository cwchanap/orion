import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/orion_typography.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

/// `File.path` uses the platform separator; every comparison below is
/// written against forward slashes, so normalise first or they silently
/// pass/fail off POSIX.
String _posixPath(File file) => file.path.replaceAll('\\', '/');

Iterable<File> _libDartFiles() sync* {
  for (final e in Directory('lib').listSync(recursive: true)) {
    if (e is File && _posixPath(e).endsWith('.dart')) yield e;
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
    'DRONES',
  ), // Camp secondary-metric label for the Scrap Drones bay
  (
    'lib/game/ui/codex_view.dart',
    'Drones',
  ), // Codex secondary-metric label for the Scrap Drones bay
  (
    'lib/game/codex/codex_data.dart',
    'drones',
  ), // Codex effect id for Tetsuo's Scrap Drones bay (stable id)
  (
    'lib/game/codex/codex_data.dart',
    'Scrap Drones',
  ), // Codex effect title for Tetsuo's Scrap Drones bay — kept mechanical term
  (
    'lib/game/codex/codex_data.dart',
    'The member launches autonomous drones that engage targets until they expire ',
  ), // Scrap Drones effect copy — Tetsuo's bay, kept mechanical term
  (
    'lib/game/models/game_models.dart',
    'Drone attacks deal \${percent(damageMultiplier - 1)} more damage.',
  ), // Scrap Workshop boosts the bay's drones — kept mechanical term
  (
    'lib/game/models/game_models.dart',
    'Scrap Drones',
  ), // the Drone Bay combat style's canonical display label
  (
    'lib/game/models/game_models.dart',
    'Drone bay handler',
  ), // Tetsuo's roster role — names his Scrap Drones bay
  (
    'lib/game/models/game_models.dart',
    'More, faster-firing drones for broad interception.',
  ), // Interceptor Bay role — Tetsuo's scrap drones, kept mechanical term
  (
    'lib/game/models/game_models.dart',
    'Fewer, harder-hitting drones that persist longer.',
  ), // Hunter Bay role — drone-bay mechanical copy (unfielded variant)
  (
    'lib/game/ui/orion_game_page.dart',
    '\${grouped(award)} Scrip credits after this result is saved.',
  ), // Scrip's explanatory ration-credit meaning is retained
};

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
/// multiline literals (escapes honoured so \' cannot close a literal), while
/// blanking // and /* */ comments into spaces. Import/part/export directive
/// literals are dropped. No analyzer dependency.
_DartScanResult _scanDartLiterals(String source) {
  final literals = <(int, String)>[];
  final code = StringBuffer();
  var i = 0;
  var line = 1;

  bool startsWith(String needle, int at) =>
      at + needle.length <= source.length && source.startsWith(needle, at);

  void blankChar(String c) {
    if (c == '\n') {
      line += 1;
      code.write('\n');
    } else {
      code.write(' ');
    }
  }

  while (i < source.length) {
    final c = source[i];
    if (c == '\n') {
      line += 1;
      code.write('\n');
      i += 1;
      continue;
    }
    // Line comments.
    if (c == '/' && startsWith('//', i)) {
      while (i < source.length && source[i] != '\n') {
        blankChar(source[i]);
        i += 1;
      }
      continue;
    }
    // Block comments.
    if (c == '/' && startsWith('/*', i)) {
      blankChar('/');
      blankChar('*');
      i += 2;
      while (i < source.length && !startsWith('*/', i)) {
        blankChar(source[i]);
        i += 1;
      }
      blankChar('*');
      blankChar('/');
      i += 2;
      continue;
    }
    // Raw strings.
    if ((c == 'r' || c == 'R') &&
        i + 1 < source.length &&
        (source[i + 1] == "'" || source[i + 1] == '"')) {
      code.write(' ');
      i += 1;
      continue;
    }
    if (c == "'" || c == '"') {
      final triple = startsWith(c * 3, i);
      final quote = triple ? c * 3 : c;
      // Skip literals in import/part/export directives.
      final tail = code.toString().split(RegExp(r'[;\n]')).last;
      final inDirective = RegExp(r'^\s*(import|export|part)\b').hasMatch(tail);
      for (var k = 0; k < quote.length; k++) {
        blankChar(c);
        i += 1;
      }
      final startLine = line;
      final content = StringBuffer();
      while (i < source.length && !startsWith(quote, i)) {
        if (source[i] == '\\' && i + 1 < source.length) {
          content.write(source[i]);
          blankChar(source[i + 1]);
          if (source[i + 1] == '\n') line += 1;
          content.write(source[i + 1]);
          i += 2;
          continue;
        }
        if (source[i] == '\n') line += 1;
        content.write(source[i]);
        i += 1;
      }
      for (var k = 0; k < quote.length; k++) {
        blankChar(c);
        i += 1;
      }
      if (!inDirective) literals.add((startLine, content.toString()));
      continue;
    }
    code.write(c);
    i += 1;
  }
  return _DartScanResult(literals, code.toString());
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

    test('escaped quotes do not end a literal', () {
      expectFlagged("const s = 'the drones\\'s march';", 'drone');
      expectClean("const s = 'clean string with \\'quotes\\' only';");
    });

    test('allowlist exempts exactly one path + literal pair', () {
      const source = "const a = 'Scrip credits'; const b = 'credits';";
      final hits = _vocabularyHits(
        source,
        allowlist: {('any.dart', 'Scrip credits')},
      );
      expect(hits, hasLength(1));
      expect(hits.single.$3, 'credits');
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
}
