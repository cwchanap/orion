import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/attack_animation.dart';
import 'package:orion/game/rules/run_module_rules.dart';

void main() {
  group('resolveAttackFacing', () {
    test('faces right when the target is to the right of the member', () {
      expect(
        resolveAttackFacing(targetX: 5, memberX: 2, current: AttackFacing.left),
        AttackFacing.right,
      );
    });

    test('faces left when the target is to the left of the member', () {
      expect(
        resolveAttackFacing(
          targetX: 2,
          memberX: 5,
          current: AttackFacing.right,
        ),
        AttackFacing.left,
      );
    });

    test('equal x retains the current facing', () {
      expect(
        resolveAttackFacing(targetX: 3, memberX: 3, current: AttackFacing.left),
        AttackFacing.left,
      );
      expect(
        resolveAttackFacing(
          targetX: -1,
          memberX: -1,
          current: AttackFacing.right,
        ),
        AttackFacing.right,
      );
    });
  });

  group('attackWeaponAnchor', () {
    test("uses the member's own strike-frame point on the facing side", () {
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      expect(anchor.dx, closeTo(0.361 * 63, 1e-9));
      expect(anchor.dy, closeTo(-0.649 * 63, 1e-9));
    });

    test('left-facing mirrors the dx sign only', () {
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.left,
        drawSize: 63,
      );
      expect(anchor.dx, closeTo(-0.361 * 63, 1e-9));
      expect(anchor.dy, closeTo(-0.649 * 63, 1e-9));
    });

    test('scales with the drawn art size', () {
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 40,
      );
      expect(anchor.dx, closeTo(14.44, 1e-9));
      expect(anchor.dy, closeTo(-25.96, 1e-9));
    });

    test('members differ: measured points, not one shared constant', () {
      final tetsuo = attackWeaponAnchor(
        character: Character.tetsuo,
        facing: AttackFacing.right,
        drawSize: 256,
      );
      expect(tetsuo.dx, closeTo(0.384 * 256, 1e-9));
      expect(tetsuo.dy, closeTo(-0.653 * 256, 1e-9));
      final akane = attackWeaponAnchor(
        character: Character.akane,
        facing: AttackFacing.left,
        drawSize: 256,
      );
      expect(akane.dx, closeTo(-0.243 * 256, 1e-9));
      expect(akane.dy, closeTo(-0.198 * 256, 1e-9));
    });

    test('every stored launch point lies on the strike side inside the '
        'drawn art square', () {
      for (final character in Character.values) {
        expect(
          character.attackAnchorForward,
          greaterThan(0),
          reason: character.name,
        );
        expect(
          character.attackAnchorForward,
          lessThanOrEqualTo(0.5),
          reason: character.name,
        );
        expect(
          character.attackAnchorUp,
          greaterThan(0),
          reason: character.name,
        );
        expect(
          character.attackAnchorUp,
          lessThanOrEqualTo(1),
          reason: character.name,
        );
      }
    });
  });

  group('AttackTimeline.resolve', () {
    test('returns no animation for invalid or nonfinite intervals', () {
      expect(AttackTimeline.resolve(0), isNull);
      expect(AttackTimeline.resolve(-0.2), isNull);
      expect(AttackTimeline.resolve(double.nan), isNull);
      expect(AttackTimeline.resolve(double.infinity), isNull);
      expect(AttackTimeline.resolve(double.negativeInfinity), isNull);
    });

    test('matches the design stride, W and P table', () {
      final cases = <double, (int, double, double)>{
        1.0: (1, 0.210, 0.350),
        0.560: (1, 0.210, 0.350),
        0.42: (2, 0.105, 0.175),
        0.280: (2, 0.105, 0.175),
        0.240: (3, 0.070, 0.140),
        0.210: (3, 0.070, 0.140),
        0.1651584: (6, 0.035, 0.070),
        0.105: (6, 0.035, 0.070),
      };
      cases.forEach((interval, expected) {
        final (stride, windUp, recovery) = expected;
        final timeline = AttackTimeline.resolve(interval)!;
        expect(timeline.stride, stride, reason: 'I=$interval');
        expect(timeline.strikeOnly, isFalse, reason: 'I=$interval');
        expect(
          timeline.windUpSeconds,
          closeTo(windUp, 1e-9),
          reason: 'I=$interval wind-up W',
        );
        expect(
          timeline.recoverySeconds,
          closeTo(recovery, 1e-9),
          reason: 'I=$interval post-launch P',
        );
        expect(
          timeline.windUpSeconds + timeline.recoverySeconds,
          lessThanOrEqualTo(interval + 1e-9),
          reason: 'I=$interval total budget must fit the interval',
        );
      });
    });

    test(
      'positive intervals below the tolerance still launch F7 with a full flash',
      () {
        for (final interval in [1e-9, 5e-10, 1e-12]) {
          final timeline = AttackTimeline.resolve(interval)!;
          expect(timeline.strikeOnly, isTrue, reason: 'I=$interval');
          expect(
            timeline.sampleRecovery(0),
            attackLaunchFrameIndex,
            reason: 'I=$interval launches F7 at elapsed zero',
          );
          expect(timeline.flashStrength(0), 1.0, reason: 'I=$interval');
          expect(
            timeline.sampleRecovery(interval),
            isNull,
            reason: 'I=$interval',
          );
          expect(timeline.flashStrength(interval), 0.0, reason: 'I=$interval');
        }
      },
    );

    test('tiny strike-only intervals play their full proportional window', () {
      // An absolute tolerance would swallow most of a 1.5 ns interval; a
      // relative precision tolerance plays it in full (design §3).
      final timeline = AttackTimeline.resolve(1.5e-9)!;
      expect(timeline.strikeOnly, isTrue);
      expect(timeline.recoverySeconds, 1.5e-9);
      expect(
        timeline.sampleRecovery(0.75e-9),
        attackLaunchFrameIndex,
        reason: 'halfway through I still shows F7',
      );
      expect(timeline.flashStrength(0.75e-9), closeTo(0.5, 1e-9));
      expect(
        timeline.sampleRecovery(1.5e-9),
        isNull,
        reason: 'elapsed == I rests',
      );
      expect(timeline.flashStrength(1.5e-9), 0.0);
    });

    test('drops one stride just below each fit threshold', () {
      final cases = <double, int>{0.5599: 2, 0.2799: 3, 0.2099: 6};
      cases.forEach((interval, stride) {
        final timeline = AttackTimeline.resolve(interval)!;
        expect(timeline.stride, stride, reason: 'I=$interval');
        expect(timeline.strikeOnly, isFalse, reason: 'I=$interval');
      });
      final strikeOnly = AttackTimeline.resolve(0.1049)!;
      expect(strikeOnly.strikeOnly, isTrue, reason: 'I=0.1049');
    });

    test('falls back to strike-only below .105, capped by the interval', () {
      for (final interval in [0.08, 0.02]) {
        final timeline = AttackTimeline.resolve(interval)!;
        expect(timeline.strikeOnly, isTrue, reason: 'I=$interval');
        expect(timeline.windUpSeconds, 0, reason: 'I=$interval');
        expect(
          timeline.recoverySeconds,
          closeTo(math.min(attackFrameSeconds, interval), 1e-9),
          reason: 'I=$interval P is capped by I',
        );
        expect(timeline.sampleWindUp(0), isNull, reason: 'I=$interval');
        expect(timeline.sampleWindUp(interval), isNull, reason: 'I=$interval');
        expect(
          timeline.sampleRecovery(0),
          attackLaunchFrameIndex,
          reason: 'I=$interval',
        );
        expect(
          timeline.sampleRecovery(math.min(attackFrameSeconds, interval) / 2),
          attackLaunchFrameIndex,
          reason: 'I=$interval',
        );
        expect(
          timeline.sampleRecovery(interval),
          isNull,
          reason: 'I=$interval rest after the capped strike',
        );
        expect(timeline.flashStrength(0), 1.0, reason: 'I=$interval');
        expect(timeline.flashStrength(interval), 0.0, reason: 'I=$interval');
      }
    });
  });

  group('AttackTimeline wind-up sampling', () {
    test('samples each slot boundary and rests outside the window', () {
      final cases = <double, List<int>>{
        1.0: [1, 2, 3, 4, 5, 6],
        0.42: [1, 3, 5],
        0.240: [1, 4],
        0.105: [1],
      };
      cases.forEach((interval, oneBasedFrames) {
        final timeline = AttackTimeline.resolve(interval)!;
        final windUp = timeline.windUpSeconds;
        for (var slot = 0; slot < oneBasedFrames.length; slot++) {
          final remaining = windUp - slot * attackFrameSeconds;
          expect(
            timeline.sampleWindUp(remaining),
            oneBasedFrames[slot] - 1,
            reason: 'I=$interval slot=$slot at boundary',
          );
          if (slot > 0) {
            expect(
              timeline.sampleWindUp(remaining - attackFrameSeconds / 2),
              oneBasedFrames[slot] - 1,
              reason: 'I=$interval slot=$slot mid-slot',
            );
          }
        }
        expect(
          timeline.sampleWindUp(windUp + 0.001),
          isNull,
          reason: 'I=$interval rests before the wind-up window',
        );
        expect(
          timeline.sampleWindUp(-0.001),
          isNull,
          reason: 'I=$interval rests once the cooldown has expired',
        );
        expect(
          timeline.sampleWindUp(3600),
          isNull,
          reason: 'I=$interval large remaining cooldown rests',
        );
      });
    });
  });

  group('AttackTimeline post-launch sampling', () {
    test('samples F7 at elapsed zero even when wind-up never ran', () {
      // The first ready shot may skip anticipation entirely and never
      // delay the launch to show F1-F6.
      for (final interval in [
        1.0,
        0.560,
        0.42,
        0.280,
        0.240,
        0.210,
        0.105,
        0.08,
      ]) {
        final timeline = AttackTimeline.resolve(interval)!;
        expect(
          timeline.sampleRecovery(0),
          attackLaunchFrameIndex,
          reason: 'I=$interval F7 at elapsed zero',
        );
        expect(timeline.flashStrength(0), 1.0, reason: 'I=$interval');
      }
    });

    test(
      'literal slot boundaries land on the next frame, not the preceding one',
      () {
        // Their quotient can land just below the integer in binary floating
        // point (e.g. .105 / .035 just below 3); the boundary correction must
        // still select the boundary's own frame on both windows.
        final stride1 = AttackTimeline.resolve(1.0)!;
        expect(
          stride1.sampleRecovery(0.105),
          9,
          reason: 'recovery 105 ms → F10',
        );
        expect(stride1.sampleRecovery(0.035), 7, reason: 'recovery 35 ms → F8');
        expect(
          stride1.sampleRecovery(0.245),
          13,
          reason: 'recovery 245 ms → F14',
        );
        expect(
          stride1.sampleWindUp(0.105),
          3,
          reason: 'wind-up 105 ms left → F4',
        );
        expect(
          stride1.sampleWindUp(0.175),
          1,
          reason: 'wind-up 175 ms left → F2',
        );
        final stride2 = AttackTimeline.resolve(0.42)!;
        expect(
          stride2.sampleRecovery(0.105),
          12,
          reason: 'stride 2 slot 3 → F13',
        );
        expect(stride2.sampleWindUp(0.07), 2, reason: 'stride 2 wind-up → F3');
      },
    );

    test(
      'half a nanosecond before a slot boundary stays on the preceding frame',
      () {
        // 5e-10 s is ~4300 ulps at .105 — a real sample, not float noise:
        // only an IEEE-754 precision tolerance may snap exact boundaries
        // (0.105/0.035 lands one ulp below 3 and must still reach F10).
        final stride1 = AttackTimeline.resolve(1.0)!;
        expect(
          stride1.sampleRecovery(0.105 - 5e-10),
          8,
          reason: 'recovery 0.5 ns before 105 ms stays on F9',
        );
        expect(stride1.sampleRecovery(0.105), 9, reason: 'exact 105 ms is F10');
        expect(
          stride1.sampleWindUp(stride1.windUpSeconds - 0.105 + 5e-10),
          2,
          reason: 'wind-up 0.5 ns before the slot 3 boundary stays on F3',
        );
        expect(
          stride1.sampleWindUp(stride1.windUpSeconds - 0.105),
          3,
          reason: 'exact wind-up slot boundary is F4',
        );
      },
    );

    test('walks every post-launch slot, then returns to rest', () {
      final cases = <double, List<int>>{
        1.0: [7, 8, 9, 10, 11, 12, 13, 14, 15, 16],
        0.42: [7, 9, 11, 13, 15],
        0.240: [7, 10, 13, 16],
        0.105: [7, 13],
        0.08: [7],
      };
      cases.forEach((interval, frames) {
        final timeline = AttackTimeline.resolve(interval)!;
        for (var slot = 0; slot < frames.length; slot++) {
          final elapsed = slot * attackFrameSeconds;
          expect(
            timeline.sampleRecovery(elapsed),
            frames[slot] - 1,
            reason: 'I=$interval slot=$slot at boundary',
          );
          if (slot + 1 < frames.length) {
            expect(
              timeline.sampleRecovery(elapsed + attackFrameSeconds * 0.999),
              frames[slot] - 1,
              reason: 'I=$interval slot=$slot just before next slot',
            );
          }
        }
        expect(
          timeline.sampleRecovery(timeline.recoverySeconds),
          isNull,
          reason: 'I=$interval rest once playback ends',
        );
        expect(
          timeline.sampleRecovery(timeline.recoverySeconds + 1.0),
          isNull,
          reason: 'I=$interval rest well after playback ends',
        );
        expect(
          timeline.sampleRecovery(3600),
          isNull,
          reason: 'I=$interval large dt samples safely',
        );
        expect(
          timeline.flashStrength(timeline.recoverySeconds + 1.0),
          0.0,
          reason: 'I=$interval no flash outside the strike slot',
        );
      });
    });
  });

  group('AttackTimeline flash', () {
    test('decays to zero within F7 displayed duration', () {
      final timeline = AttackTimeline.resolve(1.0)!;
      expect(timeline.flashStrength(0), 1.0);
      expect(
        timeline.flashStrength(attackFrameSeconds / 2),
        closeTo(0.5, 1e-9),
      );
      expect(timeline.flashStrength(attackFrameSeconds), 0.0);
      expect(timeline.flashStrength(0.2), 0.0);
      expect(timeline.flashStrength(-0.01), 0.0);
      final fast = AttackTimeline.resolve(0.02)!;
      expect(fast.flashStrength(0), 1.0);
      expect(fast.flashStrength(0.01), closeTo(0.5, 1e-9));
      expect(fast.flashStrength(0.02), 0.0);
    });
  });

  group('AttackTimeline behavior', () {
    test('samplers reject nonfinite cooldowns and elapsed safely', () {
      final timeline = AttackTimeline.resolve(1.0)!;
      expect(timeline.sampleWindUp(double.nan), isNull);
      expect(timeline.sampleWindUp(double.infinity), isNull);
      expect(timeline.sampleRecovery(double.nan), isNull);
      expect(timeline.sampleRecovery(double.infinity), isNull);
      expect(timeline.flashStrength(double.nan), 0.0);
    });

    test('interval changes never queue poses', () {
      final slow = AttackTimeline.resolve(1.0)!;
      final fast = AttackTimeline.resolve(0.105)!;
      expect(slow.sampleRecovery(0.1), 8, reason: 'stride 1 slot 2 = F9');
      expect(fast.sampleRecovery(0.1), isNull, reason: 'fast already rests');
      // Re-resolving for a new interval never mutates captured playbacks.
      final reResolved = AttackTimeline.resolve(1.0)!;
      expect(reResolved.sampleRecovery(0.1), 8);
      expect(identical(slow, reResolved), isFalse);
      expect(slow.stride, 1);
      expect(fast.stride, 6);
    });

    test('launch is never delayed to show frames', () {
      final intervals = [
        1.0,
        0.560,
        0.42,
        0.280,
        0.240,
        0.210,
        0.105,
        0.1651584,
        0.08,
        0.02,
      ];
      for (final interval in intervals) {
        final timeline = AttackTimeline.resolve(interval)!;
        expect(
          timeline.windUpSeconds,
          lessThan(interval),
          reason: 'I=$interval wind-up must end before the shot fires',
        );
        expect(
          timeline.windUpSeconds + timeline.recoverySeconds,
          lessThanOrEqualTo(interval + 1e-9),
          reason: 'I=$interval playback must fit inside the interval',
        );
      }
    });

    group('AttackPlayback behavior', () {
      test('a fresh playback is at rest', () {
        final playback = AttackPlayback();
        expect(playback.isRest, isTrue);
        expect(playback.currentFrame, isNull);
        expect(playback.flashStrength, 0.0);
        playback.update(3600);
        expect(playback.currentFrame, isNull, reason: 'rest ignores updates');
      });

      test(
        'first ready shot skips anticipation and lands on F7 immediately',
        () {
          for (final interval in [1.0, 0.240, 0.105, 0.08]) {
            final timeline = AttackTimeline.resolve(interval)!;
            final playback = AttackPlayback()..launch(timeline);
            expect(
              playback.currentFrame,
              attackLaunchFrameIndex,
              reason: 'I=$interval launches without ever sampling wind-up',
            );
            expect(playback.flashStrength, 1.0, reason: 'I=$interval');
            playback.update(3600);
            expect(playback.currentFrame, isNull, reason: 'I=$interval rests');
            expect(playback.flashStrength, 0.0, reason: 'I=$interval');
          }
        },
      );

      test(
        'wind-up advances through anticipation frames until launch overwrites',
        () {
          final timeline = AttackTimeline.resolve(1.0)!;
          final playback = AttackPlayback()
            ..beginWindUp(timeline, timeline.windUpSeconds);
          expect(playback.currentFrame, 0, reason: 'remaining = W shows F1');
          playback.update(0.1);
          expect(
            playback.currentFrame,
            2,
            reason: 'remaining ≈ .11 → slot 2 = F3',
          );
          playback.launch(timeline);
          expect(
            playback.currentFrame,
            attackLaunchFrameIndex,
            reason: 'F7 at once',
          );
          expect(playback.flashStrength, 1.0);
        },
      );

      test('re-launch under a changed interval overwrites without queuing', () {
        final slow = AttackTimeline.resolve(1.0)!;
        final fast = AttackTimeline.resolve(0.105)!;
        final playback = AttackPlayback()..launch(slow);
        playback.update(0.035);
        expect(playback.currentFrame, 7, reason: 'slow stride 1: F8');
        // The next shot fires under a shortened interval: the in-flight slow
        // playback is discarded, never queued behind the new one.
        playback.launch(fast);
        expect(
          playback.currentFrame,
          attackLaunchFrameIndex,
          reason: 'restarts on F7',
        );
        expect(playback.flashStrength, 1.0);
        playback.update(0.035);
        expect(playback.currentFrame, 12, reason: 'fast stride 6: F13');
        playback.update(0.070);
        expect(
          playback.currentFrame,
          isNull,
          reason: 'fast ends at P; no queued slow frames follow',
        );
        expect(playback.flashStrength, 0.0);
      });

      test('cancel snaps to rest from wind-up and mid-recovery', () {
        final timeline = AttackTimeline.resolve(1.0)!;
        final playback = AttackPlayback()
          ..beginWindUp(timeline, timeline.windUpSeconds);
        playback.update(0.1);
        expect(playback.currentFrame, 2, reason: 'wind-up slot 2 = F3');
        playback.cancel();
        expect(playback.isRest, isTrue);
        expect(playback.currentFrame, isNull);
        expect(playback.flashStrength, 0.0);
        playback.launch(timeline);
        playback.update(0.1);
        expect(playback.currentFrame, 8, reason: 'recovery slot 2 = F9');
        playback.cancel();
        expect(playback.isRest, isTrue);
        expect(playback.currentFrame, isNull);
        expect(playback.flashStrength, 0.0);
        playback.launch(timeline);
        expect(
          playback.currentFrame,
          attackLaunchFrameIndex,
          reason: 'rest launches again',
        );
      });

      test('recovery completion transitions to rest and frees wind-up', () {
        final timeline = AttackTimeline.resolve(1.0)!;
        final playback = AttackPlayback()..launch(timeline);
        expect(playback.isRest, isFalse);
        playback.update(timeline.recoverySeconds + 0.01);
        expect(
          playback.isRest,
          isTrue,
          reason: 'past P the playback must rest',
        );
        expect(playback.currentFrame, isNull);
        expect(playback.flashStrength, 0.0);
        playback.beginWindUp(timeline, timeline.windUpSeconds);
        expect(
          playback.currentFrame,
          0,
          reason: 'a later anticipation starts on F1',
        );
        playback.update(0.035);
        expect(playback.currentFrame, 1, reason: 'wind-up advances again: F2');
      });

      test(
        'beginWindUp clears a stale wind-up once the interval turns strike-only',
        () {
          final normal = AttackTimeline.resolve(1.0)!;
          final strikeOnly = AttackTimeline.resolve(0.08)!;
          final playback = AttackPlayback()
            ..beginWindUp(normal, normal.windUpSeconds);
          expect(playback.currentFrame, 0, reason: 'winding up on F1');
          playback.beginWindUp(strikeOnly, 0);
          expect(
            playback.isRest,
            isTrue,
            reason: 'strike-only has no anticipation',
          );
          expect(playback.currentFrame, isNull);
          expect(playback.flashStrength, 0.0);
        },
      );

      test(
        'beginWindUp clears a stale wind-up once the cooldown leaves [0, W]',
        () {
          final timeline = AttackTimeline.resolve(1.0)!;
          final playback = AttackPlayback()
            ..beginWindUp(timeline, timeline.windUpSeconds);
          expect(playback.currentFrame, 0);
          playback.beginWindUp(timeline, timeline.windUpSeconds + 0.001);
          expect(playback.isRest, isTrue, reason: 'stale pose must not linger');
          expect(playback.currentFrame, isNull);
        },
      );

      test('wind-up never replaces an active recovery', () {
        final timeline = AttackTimeline.resolve(1.0)!;
        final playback = AttackPlayback()..launch(timeline);
        playback.update(0.05);
        expect(playback.currentFrame, 7, reason: 'recovery slot 1 = F8');
        playback.beginWindUp(timeline, timeline.windUpSeconds);
        expect(
          playback.currentFrame,
          7,
          reason: 'recovery continues untouched',
        );
        playback.update(0.29);
        expect(playback.currentFrame, 15, reason: 'elapsed ≈ .34 → F16');
        playback.update(0.01);
        expect(
          playback.currentFrame,
          isNull,
          reason: 'elapsed reaches P → rest',
        );
      });
    });

    test('fastest stacked pulse laser (.1651584 s) resolves to stride 6', () {
      final stats = RunModuleRules.applyTowerStats(
        GameBalance.towerStats(
          TowerType.laser,
          level: 3,
          specialization: TowerSpecialization.pulseLaser,
        ),
        const [
          RunModuleId.overclockRelay,
          RunModuleId.relayCalibration,
          RunModuleId.auroraFocus,
        ],
      );
      expect(stats.fireInterval, closeTo(0.1651584, 1e-9));
      final timeline = AttackTimeline.resolve(stats.fireInterval)!;
      expect(timeline.stride, 6);
      expect(timeline.strikeOnly, isFalse);
      expect(timeline.windUpSeconds, closeTo(0.035, 1e-9));
      expect(timeline.recoverySeconds, closeTo(0.070, 1e-9));
      expect(timeline.sampleWindUp(0.035), 0, reason: 'wind-up slot 0 = F1');
      expect(timeline.sampleRecovery(0), attackLaunchFrameIndex);
      expect(timeline.sampleRecovery(0.035), 12, reason: 'slot 1 = F13');
    });

    test('stacked acceleration also speeds up a non-laser style', () {
      final stats = RunModuleRules.applyTowerStats(
        GameBalance.towerStats(
          TowerType.cryo,
          level: 3,
          specialization: TowerSpecialization.frostbite,
        ),
        const [RunModuleId.overclockRelay, RunModuleId.relayCalibration],
      );
      final expected = 0.68 * 0.85 * 0.92;
      expect(stats.fireInterval, closeTo(expected, 1e-9));
      expect(expected, inExclusiveRange(0.280, 0.560));
      final timeline = AttackTimeline.resolve(stats.fireInterval)!;
      expect(timeline.stride, 2);
      expect(timeline.windUpSeconds, closeTo(0.105, 1e-9));
      expect(timeline.recoverySeconds, closeTo(0.175, 1e-9));
    });
  });
}
