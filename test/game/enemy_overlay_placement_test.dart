import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/rules/enemy_overlay_placement.dart';
import 'package:orion/game/rules/enemy_overlay_state.dart';

void main() {
  EnemyOverlayLayout emptyLayout() => EnemyOverlayLayout.compute(
    EnemyOverlayState(
      shouldRender: true,
      isExpanded: false,
      isSlowed: false,
      isCorroded: false,
      healthRatio: 1,
      shieldRatio: 0,
      showHealthBar: false,
      showShieldBar: false,
      badges: const [],
    ),
    20,
  );

  EnemyOverlayLabelPlacement compute({
    double? floor,
    double? ceiling,
    double scale = 1,
    double translationY = 0,
  }) => EnemyOverlayLabelPlacement.compute(
    radius: 20,
    layout: emptyLayout(),
    labelHeight: 12,
    scale: scale,
    translationY: translationY,
    minTopScreenY: floor,
    maxBottomScreenY: ceiling,
  );

  test('unbounded placement keeps the natural above-sprite position', () {
    final placement = compute();

    expect(placement.clearance, closeTo(3, 0.001));
    expect(placement.labelTop, closeTo(-40, 0.001));
    expect(placement.stackShift, 0);
  });

  test('a small top-floor deficit uses the smallest downward correction', () {
    final placement = compute(floor: -38);

    expect(placement.stackShift, closeTo(4, 0.001));
  });

  test('a floor that would cross the sprite moves the stack below it', () {
    final placement = compute(floor: 0);

    expect(placement.stackShift, closeTo(98, 0.001));
  });

  test('a bottom ceiling can pull the stack upward', () {
    final placement = compute(ceiling: -30);

    expect(placement.stackShift, closeTo(-5, 0.001));
  });

  test('a top-floor correction converts through scale and translation', () {
    final placement = compute(floor: 80, scale: 0.5, translationY: 100);

    expect(placement.clearance, closeTo(5, 0.001));
    expect(placement.labelTop, closeTo(-42, 0.001));
    expect(placement.stackShift, closeTo(6, 0.001));
  });

  test(
    'a bottom-ceiling correction converts through scale and translation',
    () {
      final placement = compute(ceiling: 80, scale: 0.5, translationY: 100);

      expect(placement.stackShift, closeTo(-15, 0.001));
    },
  );

  test(
    'a band that cannot clear the sprite uses the bounds-only compromise',
    () {
      final placement = compute(floor: -32, ceiling: -5);

      expect(placement.stackShift, closeTo(10, 0.001));
    },
  );

  test('an impossible band keeps the combat stack inside the ceiling', () {
    final placement = compute(floor: 0, ceiling: 0);

    expect(placement.stackShift, closeTo(25, 0.001));
  });

  group('spriteIntersectsViewport', () {
    // Viewport x 0..200, y 100..300. Radius 20 at scale 1 has a sprite
    // half-extent of 35px, so centers below are placed against each edge.
    const viewport = Rect.fromLTWH(0, 100, 200, 200);

    bool intersects(Offset center, {double scale = 1}) =>
        spriteIntersectsViewport(
          viewport: viewport,
          screenCenter: center,
          scale: scale,
          radius: 20,
        );

    test('fully inside and partly straddling each edge intersect', () {
      expect(intersects(const Offset(100, 200)), isTrue);
      expect(intersects(const Offset(100, 80)), isTrue, reason: 'top');
      expect(intersects(const Offset(100, 320)), isTrue, reason: 'bottom');
      expect(intersects(const Offset(-20, 200)), isTrue, reason: 'left');
      expect(intersects(const Offset(220, 200)), isTrue, reason: 'right');
    });

    test('fully outside each edge does not intersect', () {
      expect(intersects(const Offset(100, 60)), isFalse, reason: 'above');
      expect(intersects(const Offset(100, 340)), isFalse, reason: 'below');
      expect(intersects(const Offset(-40, 200)), isFalse, reason: 'left');
      expect(intersects(const Offset(240, 200)), isFalse, reason: 'right');
    });

    test('a sprite merely touching an edge shows no pixels', () {
      // Bottom edge at y=100 exactly (center 65 + half-extent 35).
      expect(intersects(const Offset(100, 65)), isFalse);
    });

    test('the half-extent scales with the effective board scale', () {
      // At scale 2 the half-extent is 70: center y=40 reaches y=110, into
      // the viewport, but at scale 1 the same center ends at y=75, above it.
      expect(intersects(const Offset(100, 40), scale: 2), isTrue);
      expect(intersects(const Offset(100, 40)), isFalse);
    });
  });
}
