import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/l10n.dart';

void main() {
  Future<AppLocalizations> readL10n(
    WidgetTester tester, {
    Locale? locale,
    bool withDelegates = true,
  }) async {
    late AppLocalizations found;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: withDelegates
            ? appLocalizationsDelegates
            : null,
        builder: (context, _) {
          found = context.l10n;
          return const SizedBox.shrink();
        },
      ),
    );
    return found;
  }

  testWidgets('falls back to English without our delegates', (tester) async {
    final l10n = await readL10n(tester, withDelegates: false);

    expect(l10n.settingsTitle, 'Settings');
    expect(l10n.localeName, 'en');
  });

  testWidgets('follows the app locale for each language', (tester) async {
    expect(
      (await readL10n(tester, locale: AppLanguage.en.locale)).settingsDone,
      'Done',
    );
    expect(
      (await readL10n(tester, locale: AppLanguage.ja.locale)).settingsDone,
      '完了',
    );
    final zh = await readL10n(tester, locale: AppLanguage.zhHant.locale);
    expect(zh.settingsDone, '完成');
    expect(zh.localeName, 'zh_Hant');
  });

  testWidgets('maps its strings back to the app locale', (tester) async {
    for (final language in AppLanguage.values) {
      final l10n = await readL10n(tester, locale: language.locale);
      expect(l10n.locale, language.locale);
    }
  });

  testWidgets('keeps the flare draw refund on one line', (tester) async {
    for (final language in AppLanguage.values) {
      final l10n = await readL10n(tester, locale: language.locale);
      expect(l10n.flareDrawRefund('0'), isNot(contains('\n')));
    }
  });

  test('englishL10n serves widget-free code', () {
    expect(englishL10n.settingsLanguage, 'Language');
    expect(englishL10n.localeName, 'en');
  });

  group('ARB files', () {
    Map<String, Object?> readArb(String name) =>
        jsonDecode(File('lib/l10n/$name.arb').readAsStringSync())
            as Map<String, Object?>;

    Map<String, String> messages(Map<String, Object?> arb) => {
      for (final entry in arb.entries)
        if (!entry.key.startsWith('@')) entry.key: entry.value! as String,
    };

    // Every translation is complete and shaped like its English source: the
    // same keys, the same arguments, and no English left behind. A PR that
    // adds or changes player-facing text must add Japanese and Traditional
    // Chinese in the same change (see lib/l10n/GLOSSARY.md).
    for (final file in const ['app_ja', 'app_zh']) {
      test('$file has every English key, shaped like English', () {
        final english = messages(readArb('app_en'));
        final translated = messages(readArb(file));
        expect(english, isNotEmpty);

        final problems = <String>[
          for (final key in english.keys)
            if (!translated.containsKey(key)) '$key: missing',
          for (final key in translated.keys)
            if (!english.containsKey(key)) '$key: not in app_en.arb',
        ];
        for (final entry in translated.entries) {
          final source = english[entry.key];
          if (source == null) continue;
          if (entry.value.trim().isEmpty) {
            problems.add('${entry.key}: empty');
            continue;
          }
          final IcuMessage expected;
          final IcuMessage actual;
          try {
            expected = IcuMessage.parse(source);
            actual = IcuMessage.parse(entry.value);
          } on FormatException catch (error) {
            problems.add('${entry.key}: ${error.message}');
            continue;
          }
          if (!mapEquals(expected.arguments, actual.arguments)) {
            problems.add(
              '${entry.key}: arguments ${actual.arguments} should be '
              '${expected.arguments}',
            );
          }
          final stray = _latinRun
              .allMatches(actual.text)
              .map((match) => match[0]!)
              .where((run) => !_allowedLatin.contains(run))
              .toSet();
          if (stray.isNotEmpty) {
            problems.add('${entry.key}: Latin text $stray');
          }
        }
        expect(problems, isEmpty);
      });
    }

    test('zh_Hant inherits everything from zh', () {
      expect(readArb('app_zh_Hant'), {'@@locale': 'zh_Hant'});
    });
  });

  group('IcuMessage', () {
    test('reads placeholders, plurals and selects without their keywords', () {
      final message = IcuMessage.parse(
        '{count, plural, one{{name} has {count} Gold} other{{name} have '
        '{count} Gold}} {state, select, a{A} other{B}}!',
      );

      expect(message.arguments, {
        'count': 'plural',
        'name': 'plain',
        'state': 'select:a,other',
      });
      expect(
        message.text.replaceAll('\u0000', '|'),
        '| has  Gold| have  Gold |A|B!',
      );
    });

    test('rejects broken or incomplete messages', () {
      expect(() => IcuMessage.parse('{open'), throwsFormatException);
      expect(() => IcuMessage.parse('close}'), throwsFormatException);
      expect(
        () => IcuMessage.parse('{n, plural, one{x}}'),
        throwsFormatException,
      );
      expect(() => IcuMessage.parse('{n, number}'), throwsFormatException);
    });
  });
}

/// Latin letters a translation may keep: the HP abbreviation and the level
/// prefix. Single letters (rank letters, the Codex "G") are never flagged.
const _allowedLatin = {'HP', 'Lv', 'LV'};
final _latinRun = RegExp('[A-Za-z]{2,}');

/// The arguments an ICU message declares, and its text with every argument
/// and ICU keyword removed (variants are separated by a NUL).
///
/// `arguments` maps each name to `plain`, `plural` or `select:<sorted
/// selectors>`, so a translation that renames a placeholder or a select
/// option fails the parity test rather than the player's screen.
class IcuMessage {
  IcuMessage._(this.arguments, this.text);

  factory IcuMessage.parse(String message) {
    final scanner = _IcuScanner(message)..body(nested: false);
    return IcuMessage._(scanner.arguments, scanner.text.toString());
  }

  final Map<String, String> arguments;
  final String text;
}

class _IcuScanner {
  _IcuScanner(this.source);

  final String source;
  final arguments = <String, String>{};
  final text = StringBuffer();
  var _i = 0;

  Never _fail(String why) => throw FormatException('$why at $_i of "$source"');

  String _readUntil(String stops) {
    final start = _i;
    while (_i < source.length && !stops.contains(source[_i])) {
      _i++;
    }
    if (_i >= source.length) _fail('unclosed {');
    return source.substring(start, _i).trim();
  }

  /// Literal text and arguments up to the `}` that closes the enclosing
  /// variant (when [nested]) or to the end of the message.
  void body({required bool nested}) {
    while (_i < source.length) {
      final char = source[_i];
      if (char == '}') {
        if (!nested) _fail('unmatched }');
        return;
      }
      _i++;
      if (char == '{') {
        _argument();
      } else {
        text.write(char);
      }
    }
    if (nested) _fail('unclosed {');
  }

  void _argument() {
    final name = _readUntil(',}');
    if (name.isEmpty) _fail('empty argument name');
    if (source[_i++] == '}') {
      arguments.putIfAbsent(name, () => 'plain');
      return;
    }
    final type = _readUntil(',');
    _i++;
    if (type != 'plural' && type != 'select') _fail('unsupported "$type"');
    final selectors = <String>[];
    while (true) {
      while (_i < source.length && source[_i] == ' ') {
        _i++;
      }
      if (_i < source.length && source[_i] == '}') break;
      selectors.add(_readUntil('{'));
      _i++;
      text.write('\u0000');
      body(nested: true);
      _i++;
    }
    _i++;
    if (!selectors.contains('other')) _fail('"$name" has no other{}');
    arguments[name] = type == 'plural'
        ? 'plural'
        : 'select:${(selectors..sort()).join(',')}';
  }
}
