import 'dart:math' as math;
import 'dart:ui';

import 'enemy_overlay_state.dart';

/// Whether the enemy sprite, mapped to screen space, intersects the board
/// [viewport] on either axis. The sprite half-extent follows the shared
/// overlay convention (`radius * EnemyOverlayLayout.spriteExtentFactor`,
/// in board units, scaled to screen).
bool spriteIntersectsViewport({
  required Rect viewport,
  required Offset screenCenter,
  required double scale,
  required double radius,
}) {
  final halfExtent = scale * radius * EnemyOverlayLayout.spriteExtentFactor;
  return Rect.fromCenter(
    center: screenCenter,
    width: halfExtent * 2,
    height: halfExtent * 2,
  ).overlaps(viewport);
}

/// Pure viewport placement for a boss overlay's name plate and combat stack.
///
/// All coordinates are in the component's local board units except the two
/// viewport bounds and [translationY], which are screen-space GameWidget
/// coordinates. [scale] is the uniform board-to-screen scale.
class EnemyOverlayLabelPlacement {
  const EnemyOverlayLabelPlacement({
    required this.clearance,
    required this.labelTop,
    required this.stackShift,
  });

  /// Gap between the label and the overlay stack, in board units.
  final double clearance;

  /// Unshifted label top in component-local board units.
  final double labelTop;

  /// Vertical correction shared by the label plate and combat stack.
  final double stackShift;

  static EnemyOverlayLabelPlacement compute({
    required double radius,
    required EnemyOverlayLayout layout,
    required double labelHeight,
    required double scale,
    required double translationY,
    double? minTopScreenY,
    double? maxBottomScreenY,
  }) {
    assert(scale > 0, 'board scale must be positive');

    // The plate inflates by 2 SCREEN px = 2/scale BOARD units, so the
    // label's clearance above the overlay origin must grow as the board
    // scales down: a fixed 2-unit gap let the inflated plate overlap the
    // badge row (and its 1-unit stroke) at compact scales.
    final clearance = 2 / scale + 1;
    final labelTop = radius + layout.originY - labelHeight - clearance;
    final labelScreenTop = scale * labelTop + translationY;
    final stackBottomScreen =
        scale * (radius + layout.originY + layout.height) + translationY;

    // Bounds form a shift interval in board units: the inflated plate top
    // must not cross the floor, and the combat stack bottom must not cross
    // the ceiling. Pick the smallest correction from the natural position
    // when both bounds can hold. When the band is too short for plate +
    // stack, keep the combat stack inside and let the plate cross the floor
    // (the documented physical limit); the bottom bound applies even when
    // there is no top-floor deficit, so it can be negative (upward).
    var lowerShift = double.negativeInfinity;
    final floor = minTopScreenY;
    if (floor != null) {
      lowerShift = (floor - (labelScreenTop - 2)) / scale;
    }
    var upperShift = double.infinity;
    final ceiling = maxBottomScreenY;
    if (ceiling != null) {
      upperShift = (ceiling - stackBottomScreen) / scale;
    }

    double closestShift(double lower, double upper) {
      return 0.0.clamp(lower, upper).toDouble();
    }

    // Prefer the natural above-sprite stack, but do not let a viewport
    // correction push the combat stack into the sprite. If the required
    // downward shift would cross the sprite, move the whole plate + stack
    // below the sprite when that placement fits inside the same viewport
    // bounds. One screen pixel of clearance keeps antialiased ink distinct.
    final plateTopLocal = labelTop - 2 / scale;
    final stackBottomLocal = radius + layout.originY + layout.height;
    final spriteGap = 1 / scale;
    final spriteTopLocal =
        radius - radius * EnemyOverlayLayout.spriteExtentFactor;
    final spriteBottomLocal =
        radius + radius * EnemyOverlayLayout.spriteExtentFactor;
    final aboveMaxShift = spriteTopLocal - spriteGap - stackBottomLocal;
    final belowMinShift = spriteBottomLocal + spriteGap - plateTopLocal;
    double? spriteClearShift;
    final aboveUpper = math.min(upperShift, aboveMaxShift);
    if (lowerShift <= aboveUpper) {
      spriteClearShift = closestShift(lowerShift, aboveUpper);
    } else {
      final belowLower = math.max(lowerShift, belowMinShift);
      if (belowLower <= upperShift) {
        spriteClearShift = closestShift(belowLower, upperShift);
      }
    }

    final stackShift = switch (spriteClearShift) {
      final shift? => shift,
      _ when lowerShift <= upperShift =>
        // Physically impossible to clear the sprite inside this band (for
        // example an extremely short viewport). Keep the bounds-only
        // compromise rather than pushing the stack off-screen.
        closestShift(lowerShift, upperShift),
      _ => upperShift,
    };

    return EnemyOverlayLabelPlacement(
      clearance: clearance,
      labelTop: labelTop,
      stackShift: stackShift,
    );
  }
}
