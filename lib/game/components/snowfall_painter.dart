import 'dart:math' as math;
import 'dart:ui';

/// Draws falling snow fixed to the screen for a given ambient time.
///
/// Each flake's place is a pure function of its index and the time, so there
/// is no particle state to create, track or clear. The game draws snowfall
/// last, in screen coordinates, under the Flutter HUD and dock.
class SnowfallPainter {
  SnowfallPainter({this.flakeCount = 60});

  /// How many flakes fall over the whole screen.
  final int flakeCount;

  /// Flake colour: white at a modest opacity, over whatever lies behind.
  static const Color flakeColor = Color(0xB3FFFFFF);

  final Paint _paint = Paint()
    ..color = flakeColor
    ..isAntiAlias = true;

  /// Seconds for flake [index] to fall the height of [area].
  static double fallPeriod(int index, Size area) {
    if (area.height <= 0) return 0;
    return area.height / _fallSpeed(index);
  }

  /// Screen position of flake [index] at [time] seconds, wrapped into [area].
  ///
  /// The fall wraps from the bottom back to the top. The sideways sway is a
  /// function of the same fall progress, so the whole path repeats every
  /// [fallPeriod].
  static Offset snowflakePosition(int index, double time, Size area) {
    if (area.isEmpty) return Offset.zero;
    final progress = (_unit(index, 1) + time / fallPeriod(index, area)) % 1.0;
    final swayPhase = _unit(index, 2) * 2 * math.pi;
    final swayAmplitude = 4 + _unit(index, 3) * 8;
    final x =
        _unit(index, 0) * area.width +
        math.sin(progress * 2 * math.pi + swayPhase) * swayAmplitude;
    return Offset(x % area.width, progress * area.height);
  }

  /// Draws every flake for [time] (seconds) across [area], in screen pixels.
  ///
  /// Draws nothing when reduced motion is on.
  void paint(
    Canvas canvas, {
    required Size area,
    required double time,
    bool reduceMotion = false,
  }) {
    if (reduceMotion || area.isEmpty) return;
    for (var i = 0; i < flakeCount; i += 1) {
      canvas.drawCircle(
        snowflakePosition(i, time, area),
        0.9 + 1.1 * _unit(i, 5),
        _paint,
      );
    }
  }

  /// Pixels per second the flake falls; calm, between 22 and 46.
  static double _fallSpeed(int index) => 22 + 24 * _unit(index, 4);

  /// A stable [0, 1) value for flake [index]'s [property].
  static double _unit(int index, int property) =>
      _hashUnit(index * 8 + property + 1);

  static double _hashUnit(int seed) {
    var h = (seed * 0x9e3779b1) & 0xffffffff;
    h ^= h >> 15;
    h = (h * 0x85ebca6b) & 0xffffffff;
    h ^= h >> 13;
    h = (h * 0xc2b2ae35) & 0xffffffff;
    h ^= h >> 16;
    return h / 0x100000000;
  }
}
