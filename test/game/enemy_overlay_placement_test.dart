import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/rules/enemy_overlay_placement.dart';
import 'package:orion/game/rules/enemy_overlay_state.dart';

void main() {
  // Relative to the enemy's position, which is at local (20, 20).
  const body = Rect.fromLTRB(-35, -35, 35, 35);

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
    bodyTop: body.top,
  );

  EnemyOverlayLabelPlacement compute({
    double floor = double.negativeInfinity,
    double ceiling = double.infinity,
    double left = double.negativeInfinity,
    double right = double.infinity,
    double scale = 1,
    Offset translation = Offset.zero,
  }) => EnemyOverlayLabelPlacement.compute(
    radius: 20,
    body: body,
    layout: emptyLayout(),
    labelSize: const Size(60, 12),
    scale: scale,
    translation: translation,
    viewport: Rect.fromLTRB(left, floor, right, ceiling),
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
    final placement = compute(
      floor: 80,
      scale: 0.5,
      translation: const Offset(0, 100),
    );

    expect(placement.clearance, closeTo(5, 0.001));
    expect(placement.labelTop, closeTo(-42, 0.001));
    expect(placement.stackShift, closeTo(6, 0.001));
  });

  test(
    'a bottom-ceiling correction converts through scale and translation',
    () {
      final placement = compute(
        ceiling: 80,
        scale: 0.5,
        translation: const Offset(0, 100),
      );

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

  group('sideways', () {
    // The plate is 60 wide plus 2px each side, centred on local x 20.
    test('a plate inside the board area stays centred', () {
      expect(compute(left: -12, right: 52).sideShift, 0);
    });

    test('a plate past the left or right edge moves back inside', () {
      expect(compute(left: 0, right: 200).sideShift, closeTo(12, 0.001));
      expect(compute(left: -200, right: 40).sideShift, closeTo(-12, 0.001));
    });

    test('the correction converts through scale and translation', () {
      final placement = compute(
        left: 100,
        right: 300,
        scale: 0.5,
        translation: const Offset(100, 0),
      );

      // Centre at 110, half plate 30 * 0.5 + 2: 7px short on screen.
      expect(placement.sideShift, closeTo(14, 0.001));
    });

    test('a plate wider than the board area is centred in it', () {
      expect(compute(left: 0, right: 50).sideShift, closeTo(5, 0.001));
    });
  });

  group('bodyIntersectsViewport', () {
    // Viewport x 0..200, y 100..300. The body reaches 35px each way at
    // scale 1, so centers below are placed against each edge.
    const viewport = Rect.fromLTWH(0, 100, 200, 200);

    bool intersects(Offset center, {double scale = 1}) =>
        bodyIntersectsViewport(
          viewport: viewport,
          screenAnchor: center,
          scale: scale,
          body: body,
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

    test('a body merely touching an edge shows no pixels', () {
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
