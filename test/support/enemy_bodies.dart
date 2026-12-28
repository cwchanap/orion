import 'dart:ui';

/// A square body around an enemy's position, for overlay tests that only need
/// some body to hang the readouts on.
Rect squareBody(double radius) =>
    Rect.fromCircle(center: Offset.zero, radius: radius * 1.75);
