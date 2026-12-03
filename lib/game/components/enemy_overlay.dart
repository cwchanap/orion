import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../assets/game_tower_variety_sheet.dart';
import '../rules/enemy_overlay_state.dart';
import 'combat_colors.dart';

class EnemyOverlayRenderer {
  EnemyOverlayRenderer();

  final Paint _barBackgroundPaint = Paint()..color = const Color(0xCC101624);
  final Paint _healthPaint = Paint()..color = CombatColors.enemyBody;
  final Paint _shieldPaint = Paint()..color = CombatColors.shield;
  final Paint _badgeBackgroundPaint = Paint()..color = const Color(0xD9141B2B);
  final Paint _badgeStrokePaint = Paint()
    ..color = const Color(0xCCFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  final Paint _slowRingPaint = Paint()
    ..color = _fallbackColor(EnemyOverlayBadge.slowed).withValues(alpha: 0.85)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Paint _corrodedRingPaint = Paint()
    ..color = _fallbackColor(EnemyOverlayBadge.corroded).withValues(alpha: 0.85)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  static final Map<EnemyOverlayBadge, Paint> _fallbackPaints = {
    for (final badge in EnemyOverlayBadge.values)
      badge: Paint()..color = _fallbackColor(badge),
  };

  void render(
    Canvas canvas, {
    required EnemyOverlayState state,
    required double radius,
    GameTowerVarietySheet? towerVarietySheet,
    String? name,
    double? minTopScreenY,
    double? maxBottomScreenY,
  }) {
    if (!state.shouldRender) {
      return;
    }

    final layout = EnemyOverlayLayout.compute(state, radius);
    final centerX = radius;

    // The boss name label must stay inside the board viewport: the widget
    // chrome above it (mission HUD / Modules chip) paints over the
    // unclipped board canvas, so a label crossing the viewport's top edge
    // disappears — wave-8 bosses spawn on the top path row. Production
    // only ever applies translate + uniform scale (OrionDefenseGame
    // .renderTree), which is what this compensating read supports. When
    // the label is clamped down, the whole overlay stack (badges,
    // health/shield bars) shifts by the same amount so the label plate
    // never covers the enemy's own bars/badges, and the plate's 2-unit
    // inflation is included in the clamp so the plate itself stays inside
    // the viewport.
    TextPainter? labelPainter;
    var stackShift = 0.0;
    var labelScale = 1.0;
    final label = name;
    if (label != null) {
      // The board transform is only read for named (boss) enemies — plain
      // overlays never clamp, and the canvas may not support getTransform
      // (recording canvases in tests return null).
      final transform = canvas.getTransform();
      final rawScale = math.sqrt(
        transform[0] * transform[0] + transform[1] * transform[1],
      );
      labelScale = rawScale > 0 ? rawScale : 1.0;
      final scale = labelScale;
      // The plate inflates by 2 SCREEN px = 2/scale BOARD units, so the
      // label's clearance above the overlay origin must grow as the board
      // scales down: a fixed 2-unit gap let the inflated plate overlap the
      // badge row (and its 1-unit stroke) by ~1.1 screen px at the compact
      // ~0.43 scale. Inflation plus the full stroke keeps the plate clear
      // of the badges at every supported scale.
      final clearance = 2 / scale + 1;
      labelPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: const Color(0xFFFFFFFF),
            fontSize: 12 / scale,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelTop =
          radius + layout.originY - labelPainter.height - clearance;
      final labelScreenTop = transform[5] * labelTop + transform[13];
      final stackBottomScreen =
          transform[5] * (radius + layout.originY + layout.height) +
          transform[13];
      // Bounds form a shift interval in board units: the inflated plate top
      // must not cross the floor, and the combat stack bottom must not cross
      // the ceiling. Pick the smallest correction from the natural position
      // when both bounds can hold. When the band is too short for plate +
      // stack, keep the combat stack inside and let the plate cross the
      // floor (the documented physical limit); the bottom bound applies even
      // when there is no top-floor deficit, so it can be negative (upward).
      var lowerShift = double.negativeInfinity;
      final floor = minTopScreenY;
      if (floor != null) {
        lowerShift = (floor - (labelScreenTop - 2)) / scale;
      }
      var upperShift = double.infinity;
      final ceiling = maxBottomScreenY;
      if (ceiling != null) {
        upperShift = (ceiling - stackBottomScreen) / transform[5];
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
      if (spriteClearShift != null) {
        stackShift = spriteClearShift;
      } else if (lowerShift <= upperShift) {
        // Physically impossible to clear the sprite inside this band (for
        // example an extremely short viewport). Keep the pre-existing
        // bounds-only compromise rather than pushing the stack off-screen.
        stackShift = closestShift(lowerShift, upperShift);
      } else {
        stackShift = upperShift;
      }
    }

    final yBase = radius + stackShift;

    _renderStatusRings(canvas, layout: layout, centerX: centerX);

    final badgesY = layout.badgesY;
    if (badgesY != null && state.badges.isNotEmpty) {
      _renderBadges(
        canvas,
        badges: state.badges,
        centerX: centerX,
        y: yBase + badgesY,
        size: layout.badgeSize,
        gap: layout.badgeGap,
        cornerRadius: layout.badgeCornerRadius,
        heavyCornerRadius: layout.heavyBadgeCornerRadius,
        towerVarietySheet: towerVarietySheet,
      );
    }

    final healthBarY = layout.healthBarY;
    if (healthBarY != null) {
      _renderBar(
        canvas,
        centerX: centerX,
        y: yBase + healthBarY,
        width: layout.healthBarWidth,
        height: layout.healthBarHeight,
        ratio: state.healthRatio,
        fillPaint: _healthPaint,
      );
    }

    final shieldBarY = layout.shieldBarY;
    if (shieldBarY != null) {
      _renderBar(
        canvas,
        centerX: centerX,
        y: yBase + shieldBarY,
        width: layout.shieldBarWidth,
        height: layout.shieldBarHeight,
        ratio: state.shieldRatio,
        fillPaint: _shieldPaint,
      );
    }

    final painter = labelPainter;
    if (painter != null) {
      // Layout coordinates are relative to the center, while the canvas is
      // local to the component's top-left corner. The label sits just above
      // the stack top (clearing its own screen-space plate inflation and
      // the badges' stroke); when the floor clamps it down, stackShift
      // keeps the label and the stack together.
      final position = Offset(
        radius - painter.width / 2,
        radius +
            layout.originY -
            painter.height -
            (2 / labelScale + 1) +
            stackShift,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (position & painter.size).inflate(2 / labelScale),
          Radius.circular(3 / labelScale),
        ),
        _badgeBackgroundPaint,
      );
      painter.paint(canvas, position);
      painter.dispose();
    }
  }

  void _renderStatusRings(
    Canvas canvas, {
    required EnemyOverlayLayout layout,
    required double centerX,
  }) {
    final center = Offset(centerX, centerX);
    if (layout.corrodedRingRadius > 0) {
      canvas.drawCircle(center, layout.corrodedRingRadius, _corrodedRingPaint);
    }
    if (layout.slowedRingRadius > 0) {
      canvas.drawCircle(center, layout.slowedRingRadius, _slowRingPaint);
    }
  }

  void _renderBar(
    Canvas canvas, {
    required double centerX,
    required double y,
    required double width,
    required double height,
    required double ratio,
    required Paint fillPaint,
  }) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX - (width / 2), y, width, height),
      Radius.circular(height / 2),
    );
    canvas.drawRRect(rect, _barBackgroundPaint);

    if (ratio <= 0) {
      return;
    }

    final fillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX - (width / 2), y, width * ratio, height),
      Radius.circular(height / 2),
    );
    canvas.drawRRect(fillRect, fillPaint);
  }

  void _renderBadges(
    Canvas canvas, {
    required List<EnemyOverlayBadge> badges,
    required double centerX,
    required double y,
    required double size,
    required double gap,
    required double cornerRadius,
    required double heavyCornerRadius,
    required GameTowerVarietySheet? towerVarietySheet,
  }) {
    final totalWidth = (badges.length * size) + ((badges.length - 1) * gap);
    var x = centerX - (totalWidth / 2);

    for (final badge in badges) {
      final rect = Rect.fromLTWH(x, y, size, size);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius)),
        _badgeBackgroundPaint,
      );

      final sprite = _spriteForBadge(towerVarietySheet, badge);
      if (sprite == null) {
        _renderFallbackBadge(
          canvas,
          rect,
          badge,
          heavyCornerRadius: heavyCornerRadius,
        );
      } else {
        sprite.render(
          canvas,
          position: Vector2(rect.left, rect.top),
          size: Vector2.all(size),
        );
      }

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius)),
        _badgeStrokePaint,
      );
      x += size + gap;
    }
  }

  Sprite? _spriteForBadge(
    GameTowerVarietySheet? towerVarietySheet,
    EnemyOverlayBadge badge,
  ) {
    if (towerVarietySheet == null) {
      return null;
    }

    final sprite = switch (badge) {
      EnemyOverlayBadge.shielded => GameTowerVarietySprite.shieldIndicator,
      EnemyOverlayBadge.armored => GameTowerVarietySprite.armorIndicator,
      EnemyOverlayBadge.regen => GameTowerVarietySprite.regenIndicator,
      EnemyOverlayBadge.corroded => GameTowerVarietySprite.corrosionIndicator,
      EnemyOverlayBadge.slowed => null,
      EnemyOverlayBadge.heavy => null,
      EnemyOverlayBadge.swarm => null,
    };

    if (sprite == null) {
      return null;
    }
    return towerVarietySheet.sprite(sprite);
  }

  void _renderFallbackBadge(
    Canvas canvas,
    Rect rect,
    EnemyOverlayBadge badge, {
    required double heavyCornerRadius,
  }) {
    final paint = _fallbackPaints[badge]!;
    final center = rect.center;
    final insetRect = rect.deflate(rect.width * 0.22);

    switch (badge) {
      case EnemyOverlayBadge.slowed:
        canvas.drawCircle(center, insetRect.width / 2, paint);
        canvas.drawLine(
          Offset(insetRect.left, insetRect.bottom),
          Offset(insetRect.right, insetRect.top),
          _badgeStrokePaint,
        );
        return;
      case EnemyOverlayBadge.heavy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            insetRect,
            Radius.circular(heavyCornerRadius),
          ),
          paint,
        );
        return;
      case EnemyOverlayBadge.swarm:
        canvas.drawCircle(
          Offset(center.dx - rect.width * 0.16, center.dy),
          rect.width * 0.13,
          paint,
        );
        canvas.drawCircle(center, rect.width * 0.13, paint);
        canvas.drawCircle(
          Offset(center.dx + rect.width * 0.16, center.dy),
          rect.width * 0.13,
          paint,
        );
        return;
      case EnemyOverlayBadge.corroded:
      case EnemyOverlayBadge.shielded:
      case EnemyOverlayBadge.armored:
      case EnemyOverlayBadge.regen:
        canvas.drawCircle(center, insetRect.width / 2, paint);
        return;
    }
  }

  static Color _fallbackColor(EnemyOverlayBadge badge) {
    return switch (badge) {
      EnemyOverlayBadge.corroded => const Color(0xFF67D46E),
      EnemyOverlayBadge.slowed => const Color(0xFF78D8FF),
      EnemyOverlayBadge.shielded => CombatColors.shield,
      EnemyOverlayBadge.armored => const Color(0xFFC9D6E8),
      EnemyOverlayBadge.regen => const Color(0xFF67D46E),
      EnemyOverlayBadge.heavy => const Color(0xFFFFB84D),
      EnemyOverlayBadge.swarm => const Color(0xFFFFD166),
    };
  }
}
