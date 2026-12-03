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

  test('an impossible band keeps the combat stack inside the ceiling', () {
    final placement = compute(floor: 0, ceiling: 0);

    expect(placement.stackShift, closeTo(25, 0.001));
  });
}
