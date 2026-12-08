import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/flare_rules.dart';

void main() {
  /// Ten trivial E-rank duplicate draws: Haruto, Mio, Haruto, Mio, … against
  /// the starter roster.
  List<int> duplicateTenScript() => [
    for (var index = 0; index < 10; index += 1) ...[0, index.isEven ? 0 : 1],
  ];

  group('FlareRules.roll', () {
    test('accepts only pack counts of 1 or 10', () {
      expect(FlareRules.guaranteedPackCount, 10);
      expect(FlareRules.allowedPackCounts, [1, 10]);
      for (final count in [-1, 0, 2, 9, 11, 100]) {
        final random = _ScriptedRandom(const []);
        expect(
          () => FlareRules.roll(const {}, count, random, guaranteeNew: true),
          throwsArgumentError,
          reason: 'count $count must be rejected',
        );
        expect(random.requestedBounds, isEmpty, reason: 'count $count');
      }
    });

    test('rank weights sum to ten thousand basis points', () {
      expect(GameBalance.flareRankWeights.keys.toSet(), {
        ...CharacterRank.values,
      });
      expect(
        GameBalance.flareRankWeights.values.fold<int>(
          0,
          (sum, weight) => sum + weight,
        ),
        10000,
      );
    });

    test('rolls each rank inside its approved basis-point bucket', () {
      const boundaries = <(int, CharacterRank)>[
        (0, CharacterRank.e),
        (6739, CharacterRank.e),
        (6740, CharacterRank.d),
        (8739, CharacterRank.d),
        (8740, CharacterRank.c),
        (9739, CharacterRank.c),
        (9740, CharacterRank.b),
        (9939, CharacterRank.b),
        (9940, CharacterRank.a),
        (9989, CharacterRank.a),
        (9990, CharacterRank.s),
        (9999, CharacterRank.s),
      ];

      for (final (rankRoll, expectedRank) in boundaries) {
        final batch = FlareRules.roll(
          const {},
          1,
          _ScriptedRandom([rankRoll, 0]),
        );
        expect(
          batch.draws.single.character.rank,
          expectedRank,
          reason: 'rank roll $rankRoll',
        );
      }
    });

    test('picks uniformly among the characters of the rolled rank', () {
      final sRankCount = Character.values
          .where((character) => character.rank == CharacterRank.s)
          .length;
      final firstRandom = _ScriptedRandom([9990, 0]);
      final secondRandom = _ScriptedRandom([9990, 1]);

      final firstPick = FlareRules.roll(const {}, 1, firstRandom);
      final secondPick = FlareRules.roll(const {}, 1, secondRandom);

      // The pick must request exactly one ticket per candidate — a wider
      // bound could still script both characters while weighting them
      // unevenly.
      expect(firstRandom.requestedBounds, [10000, sRankCount]);
      expect(secondRandom.requestedBounds, [10000, sRankCount]);
      expect(firstPick.draws.single.character, Character.hikari);
      expect(secondPick.draws.single.character, Character.jin);
    });

    test(
      'a fully owned roster classifies every draw as a refunded duplicate',
      () {
        final batch = FlareRules.roll(
          Character.values,
          10,
          _ScriptedRandom(const [
            0,
            0,
            6740,
            0,
            8740,
            0,
            9740,
            0,
            9940,
            0,
            9990,
            0,
            0,
            0,
            6740,
            0,
            8740,
            0,
            9740,
            0,
          ]),
        );

        expect(batch.draws, hasLength(10));
        const expectedRefunds = <(CharacterRank, int)>[
          (CharacterRank.e, 10),
          (CharacterRank.d, 25),
          (CharacterRank.c, 60),
          (CharacterRank.b, 200),
          (CharacterRank.a, 600),
          (CharacterRank.s, 2000),
          (CharacterRank.e, 10),
          (CharacterRank.d, 25),
          (CharacterRank.c, 60),
          (CharacterRank.b, 200),
        ];
        for (final (index, expected) in expectedRefunds.indexed) {
          final draw = batch.draws[index];
          expect(draw.isNew, isFalse, reason: 'draw $index');
          expect(draw.rank, expected.$1, reason: 'draw $index');
          expect(
            draw.scripRefund,
            expected.$2,
            reason: 'draw $index ${draw.character.name}',
          );
        }
        expect(batch.totalScripRefund, 3190);
      },
    );

    test('classifies earlier in-batch recruits as owned for later draws', () {
      final batch = FlareRules.roll(
        const {Character.haruto},
        10,
        _ScriptedRandom(const [
          0,
          0, // haruto — already owned duplicate
          0,
          1, // mio — first copy, new
          0,
          1, // mio — second copy in the same batch, duplicate
          9990,
          0, // hikari — new
          9990,
          1, // jin — new
          6740,
          0, // sayo — new
          6740,
          1, // tetsuo — new
          8740,
          0, // rin — new
          8740,
          1, // kaito — new
          9940,
          0, // akane — new
        ]),
      );

      expect(batch.draws, hasLength(10));
      expect(batch.draws[0].character, Character.haruto);
      expect(batch.draws[0].isNew, isFalse);
      expect(batch.draws[0].scripRefund, 10);
      expect(batch.draws[1].character, Character.mio);
      expect(batch.draws[1].isNew, isTrue);
      expect(batch.draws[1].scripRefund, 0);
      expect(batch.draws[2].character, Character.mio);
      expect(batch.draws[2].isNew, isFalse);
      expect(batch.draws[2].scripRefund, 10);
      expect(batch.draws[3].character, Character.hikari);
      expect(batch.draws[3].isNew, isTrue);
      expect(batch.draws[4].character, Character.jin);
      expect(batch.draws[4].isNew, isTrue);
      for (final index in [5, 6, 7, 8, 9]) {
        expect(batch.draws[index].isNew, isTrue, reason: 'draw $index');
      }
      expect(batch.totalScripRefund, 20);
    });

    test('fixed seeds produce identical ordered batches', () {
      const owned = {Character.haruto, Character.mio};

      final first = FlareRules.roll(owned, 10, math.Random(42));
      final second = FlareRules.roll(owned, 10, math.Random(42));

      expect(first.draws, second.draws);
      expect(first.draws, hasLength(10));
      expect(first.totalScripRefund, second.totalScripRefund);
    });

    test('a single pull costs one flare and a ten-pull costs ten', () {
      expect(
        FlareRules.roll(const {}, 1, math.Random(0)).cost,
        GameBalance.flareCost,
      );
      expect(
        FlareRules.roll(const {}, 10, math.Random(0)).cost,
        10 * GameBalance.flareCost,
      );
    });

    test('does not mutate the owned roster and exposes unmodifiable draws', () {
      final owned = {Character.haruto};

      final batch = FlareRules.roll(owned, 10, math.Random(1));

      expect(owned, {Character.haruto});
      expect(() => batch.draws.add(batch.draws.first), throwsUnsupportedError);
    });

    test('the first ten replaces the last all-duplicate draw with a new '
        'recruit', () {
      const owned = {Character.haruto, Character.mio};
      final random = _ScriptedRandom([...duplicateTenScript(), 0, 0]);

      final batch = FlareRules.roll(owned, 10, random, guaranteeNew: true);

      expect(batch.draws, hasLength(10));
      for (var index = 0; index < 9; index += 1) {
        final draw = batch.draws[index];
        expect(draw.isNew, isFalse, reason: 'draw $index');
        expect(
          draw.character,
          index.isEven ? Character.haruto : Character.mio,
          reason: 'draw $index',
        );
        expect(draw.scripRefund, 10, reason: 'draw $index');
      }
      expect(batch.draws.last.character, Character.sayo);
      expect(batch.draws.last.isNew, isTrue);
      expect(batch.draws.last.scripRefund, 0);
      expect(batch.totalScripRefund, 90);
      expect(batch.cost, 10 * GameBalance.flareCost);
      // The replacement never mutates the caller's roster.
      expect(owned, {Character.haruto, Character.mio});
      // Ten ordinary rank+member pairs on the 10,000-point basis, then the
      // eligible-only replacement: D 2000 + C 1000 + B 200 + A 50 + S 10 =
      // 3,260, one ticket per eligible D member.
      expect(random.requestedBounds, [
        for (var index = 0; index < 10; index += 1) ...[10000, 2],
        3260,
        2,
      ]);
    });

    test('the replacement rolls only ranks that still have an unowned '
        'member, in canonical order and at their full weights', () {
      const boundaries = <(int, CharacterRank)>[
        (0, CharacterRank.d),
        (1999, CharacterRank.d),
        (2000, CharacterRank.c),
        (2999, CharacterRank.c),
        (3000, CharacterRank.b),
        (3199, CharacterRank.b),
        (3200, CharacterRank.a),
        (3249, CharacterRank.a),
        (3250, CharacterRank.s),
        (3259, CharacterRank.s),
      ];

      for (final (rankRoll, expectedRank) in boundaries) {
        final batch = FlareRules.roll(
          const {Character.haruto, Character.mio},
          10,
          _ScriptedRandom([...duplicateTenScript(), rankRoll, 0]),
          guaranteeNew: true,
        );

        final replacement = batch.draws.last;
        expect(replacement.rank, expectedRank, reason: 'rank roll $rankRoll');
        expect(replacement.isNew, isTrue, reason: 'rank roll $rankRoll');
        expect(replacement.scripRefund, 0, reason: 'rank roll $rankRoll');
      }
    });

    test('a rank with only one unowned member keeps its full weight and picks '
        'that member', () {
      final owned = {
        for (final character in Character.values)
          if (character != Character.tetsuo) character,
      };
      final random = _ScriptedRandom([
        for (var index = 0; index < 10; index += 1) ...[0, 0],
        1999,
        0,
      ]);

      final batch = FlareRules.roll(owned, 10, random, guaranteeNew: true);

      // Only rank D is still eligible: Sayo is owned, Tetsuo is not, and the
      // rank keeps its full 2,000-point weight rather than being scaled by
      // the number of unowned members.
      expect(batch.draws.last.character, Character.tetsuo);
      expect(batch.draws.last.isNew, isTrue);
      expect(random.requestedBounds.sublist(20), [2000, 1]);
    });

    test('a naturally successful ten is left exactly as rolled', () {
      List<int> script() => [
        8740,
        0, // rin — new on the second draw
        for (var index = 0; index < 9; index += 1) ...[0, index.isEven ? 0 : 1],
      ];
      final guaranteed = _ScriptedRandom(script());
      final ordinary = _ScriptedRandom(script());

      final withGuarantee = FlareRules.roll(
        const {Character.haruto, Character.mio},
        10,
        guaranteed,
        guaranteeNew: true,
      );
      final without = FlareRules.roll(
        const {Character.haruto, Character.mio},
        10,
        ordinary,
      );

      expect(withGuarantee.draws, without.draws);
      expect(withGuarantee.draws[0].character, Character.rin);
      expect(withGuarantee.draws[0].isNew, isTrue);
      expect(guaranteed.requestedBounds, ordinary.requestedBounds);
      expect(guaranteed.requestedBounds, hasLength(20));
    });

    test('a full roster draws ten ordinary duplicates with no extra random '
        'calls', () {
      final random = _ScriptedRandom(duplicateTenScript());

      final batch = FlareRules.roll(
        Character.values,
        10,
        random,
        guaranteeNew: true,
      );

      expect(batch.draws, hasLength(10));
      expect(batch.draws.every((draw) => !draw.isNew), isTrue);
      expect(random.requestedBounds, hasLength(20));
    });

    test('a single pull never triggers the guarantee', () {
      final random = _ScriptedRandom([0, 0]);

      final batch = FlareRules.roll(
        const {Character.haruto},
        1,
        random,
        guaranteeNew: true,
      );

      expect(batch.draws.single.character, Character.haruto);
      expect(batch.draws.single.isNew, isFalse);
      expect(random.requestedBounds, [10000, 2]);
    });

    test('an ordinary all-duplicate ten keeps its original last draw', () {
      final batch = FlareRules.roll(
        const {Character.haruto, Character.mio},
        10,
        _ScriptedRandom(duplicateTenScript()),
      );

      // The guarantee is opt-in: without it a later ten may duplicate every
      // draw even while unowned members remain.
      expect(batch.draws.last.character, Character.mio);
      expect(batch.draws.last.isNew, isFalse);
      expect(batch.totalScripRefund, 100);
    });
  });
}

/// Deterministic `Random` seam: each `nextInt` call returns the next scripted
/// value (which must satisfy the requested bound), letting tests target exact
/// rank buckets and same-rank picks without seed hunting.
class _ScriptedRandom implements math.Random {
  _ScriptedRandom(List<int> values) : _values = List.of(values);

  final List<int> _values;

  /// Every bound passed to `nextInt`, in call order — lets a test prove a
  /// pick draws one ticket per candidate, not just that scripted tickets
  /// resolve to the expected characters.
  final requestedBounds = <int>[];
  var _nextIndex = 0;

  @override
  int nextInt(int max) {
    requestedBounds.add(max);
    if (_nextIndex >= _values.length) {
      throw StateError('ScriptedRandom ran out of values.');
    }
    final value = _values[_nextIndex++];
    if (value < 0 || value >= max) {
      throw ArgumentError('Scripted value $value outside [0, $max).');
    }
    return value;
  }

  @override
  double nextDouble() => throw UnimplementedError('nextDouble is unused');

  @override
  bool nextBool() => throw UnimplementedError('nextBool is unused');
}
