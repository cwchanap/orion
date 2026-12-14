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
