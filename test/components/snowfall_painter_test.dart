import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/snowfall_painter.dart';

const _area = Size(390, 844);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('paints about 60 small white flakes inside the area', () {
    final painter = SnowfallPainter();
    for (final time in const [0.0, 0.3, 7.5, 123.4]) {
      final canvas = TestRecordingCanvas();
      painter.paint(canvas, area: _area, time: time);
      final circles = [
        for (final call in canvas.invocations)
          if (call.invocation.memberName == #drawCircle) call.invocation,
      ];
      expect(circles, hasLength(60), reason: 'time $time');
      for (final call in circles) {
        final centre = call.positionalArguments[0] as Offset;
        final radius = call.positionalArguments[1] as double;
        final paint = call.positionalArguments[2] as Paint;
        expect(_area.contains(centre), isTrue, reason: '$centre at $time');
        expect(radius, inInclusiveRange(0.9, 2.0));
        expect(paint.color.toARGB32(), SnowfallPainter.flakeColor.toARGB32());
      }
    }
    expect(SnowfallPainter.flakeColor.a, closeTo(0.7, 0.01));
    expect(SnowfallPainter.flakeColor.r, 1.0);
    expect(SnowfallPainter.flakeColor.g, 1.0);
    expect(SnowfallPainter.flakeColor.b, 1.0);
  });

  test('placement is a pure function of index and time', () {
    for (final i in const [0, 1, 17, 59]) {
      expect(
        SnowfallPainter.snowflakePosition(i, 3.25, _area),
        SnowfallPainter.snowflakePosition(i, 3.25, _area),
      );
      expect(
        SnowfallPainter.snowflakePosition(i, 0, _area),
        isNot(SnowfallPainter.snowflakePosition(i, 0.5, _area)),
        reason: 'flake $i moves over half a second',
      );
    }
    final starts = {
      for (var i = 0; i < 60; i += 1)
        SnowfallPainter.snowflakePosition(i, 0, _area),
    };
    expect(starts.length, greaterThan(50), reason: 'flakes start apart');
  });

  test('a flake wraps from the bottom back to the top and repeats', () {
    const dt = 1 / 60;
    for (final i in const [0, 17, 59]) {
      final period = SnowfallPainter.fallPeriod(i, _area);
      final speed = _area.height / period;
      expect(period, greaterThan(10));
      expect(
        SnowfallPainter.snowflakePosition(i, period, _area),
        SnowfallPainter.snowflakePosition(i, 0, _area),
        reason: 'flake $i repeats after one fall',
      );
      expect(
        (SnowfallPainter.snowflakePosition(i, 2 * period + 1.3, _area) -
                SnowfallPainter.snowflakePosition(i, 1.3, _area))
            .distance,
        lessThan(1e-6),
      );

      var wraps = 0;
      for (var t = 0.0; t < period; t += dt) {
        final current = SnowfallPainter.snowflakePosition(i, t, _area);
        final next = SnowfallPainter.snowflakePosition(i, t + dt, _area);
        if (next.dy >= current.dy) continue;
        wraps += 1;
        expect(
          current.dy,
          greaterThan(_area.height - speed * dt - 1e-6),
          reason: 'flake $i leaves at the bottom',
        );
        expect(
          next.dy,
          lessThan(speed * dt + 1e-6),
          reason: 'flake $i enters at the top',
        );
        expect(
          (next.dx - current.dx).abs(),
          lessThan(speed * dt + 1),
          reason: 'flake $i wraps without a sideways jump',
        );
      }
      expect(wraps, 1, reason: 'one wrap per fall period for flake $i');
    }
  });

  test('reduced motion and an empty area draw nothing', () {
    final reduced = TestRecordingCanvas();
    SnowfallPainter().paint(reduced, area: _area, time: 5, reduceMotion: true);
    expect(reduced.invocations, isEmpty);

    final empty = TestRecordingCanvas();
    SnowfallPainter().paint(empty, area: Size.zero, time: 5);
    expect(empty.invocations, isEmpty);
  });
}
