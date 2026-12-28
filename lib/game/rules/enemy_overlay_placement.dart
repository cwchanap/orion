import 'dart:math' as math;
import 'dart:ui';

import 'enemy_overlay_state.dart';

/// Whether any of an enemy's drawn [body] shows inside the board [viewport].
/// The body is relative to the enemy's position, in board units;
/// [screenAnchor] is that position on screen.
bool bodyIntersectsViewport({
  required Rect viewport,
  required Offset screenAnchor,
  required double scale,
  required Rect body,
}) => bodyOnScreen(
  body: body,
  screenAnchor: screenAnchor,
  scale: scale,
).overlaps(viewport);

Rect bodyOnScreen({
  required Rect body,
  required Offset screenAnchor,
  required double scale,
}) => Rect.fromLTRB(
  body.left * scale,
  body.top * scale,
  body.right * scale,
  body.bottom * scale,
).shift(screenAnchor);

/// Pure viewport placement for a boss overlay's name plate and combat stack.
///
/// All coordinates are in the component's local board units except the
/// viewport and [translation], which are screen-space GameWidget
/// coordinates. [scale] is the uniform board-to-screen scale.
class EnemyOverlayLabelPlacement {
  const EnemyOverlayLabelPlacement({
    required this.clearance,
    required this.labelTop,
    required this.stackShift,
    required this.sideShift,
  });

  /// Gap between the label and the overlay stack, in board units.
  final double clearance;

  /// Unshifted label top in component-local board units.
  final double labelTop;

  /// Vertical correction shared by the label plate and combat stack.
  final double stackShift;

  /// Sideways correction shared by the label plate and combat stack: a boss's
  /// body may run off the side of the board area, its readouts may not.
  final double sideShift;

  /// The enemy's position is at local ([radius], [radius]); [body] is
  /// relative to it.
  static EnemyOverlayLabelPlacement compute({
    required double radius,
    required Rect body,
    required EnemyOverlayLayout layout,
    required Size labelSize,
    required double scale,
    required Offset translation,
    Rect? viewport,
  }) {
    assert(scale > 0, 'board scale must be positive');

    // The plate inflates by 2 SCREEN px = 2/scale BOARD units, so the
    // label's clearance above the overlay origin must grow as the board
    // scales down: a fixed 2-unit gap let the inflated plate overlap the
    // badge row (and its 1-unit stroke) at compact scales.
    final clearance = 2 / scale + 1;
    final labelTop = radius + layout.originY - labelSize.height - clearance;
    final labelScreenTop = scale * labelTop + translation.dy;
    final stackBottomScreen =
        scale * (radius + layout.originY + layout.height) + translation.dy;

    // Bounds form a shift interval in board units: the inflated plate top
    // must not cross the floor, and the combat stack bottom must not cross
    // the ceiling. Pick the smallest correction from the natural position
    // when both bounds can hold. When the band is too short for plate +
    // stack, keep the combat stack inside and let the plate cross the floor
    // (the documented physical limit); the bottom bound applies even when
    // there is no top-floor deficit, so it can be negative (upward).
    final bounds = viewport ?? Rect.largest;
    final lowerShift = (bounds.top - (labelScreenTop - 2)) / scale;
    final upperShift = (bounds.bottom - stackBottomScreen) / scale;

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
    final aboveMaxShift = radius + body.top - spriteGap - stackBottomLocal;
    final belowMinShift = radius + body.bottom + spriteGap - plateTopLocal;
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

    final halfWidth = math.max(
      scale * labelSize.width / 2 + 2,
      scale * layout.width / 2,
    );
    final centerScreen = scale * radius + translation.dx;
    final fromLeft = (bounds.left - (centerScreen - halfWidth)) / scale;
    final fromRight = (bounds.right - (centerScreen + halfWidth)) / scale;

    return EnemyOverlayLabelPlacement(
      clearance: clearance,
      labelTop: labelTop,
      stackShift: stackShift,
      sideShift: fromLeft <= fromRight
          ? closestShift(fromLeft, fromRight)
          : (fromLeft + fromRight) / 2,
    );
  }
}
