import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../assets/game_tower_variety_sheet.dart';
import '../rules/enemy_overlay_placement.dart';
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

  /// The slow and corrosion rings, which lie on the ground around the feet.
  void renderStatusRings(
    Canvas canvas, {
    required EnemyOverlayState state,
    required double radius,
  }) {
    final layout = EnemyOverlayLayout.compute(state, radius, bodyTop: 0);
    final center = Offset(radius, radius);
    if (layout.corrodedRingRadius > 0) {
      canvas.drawCircle(center, layout.corrodedRingRadius, _corrodedRingPaint);
    }
    if (layout.slowedRingRadius > 0) {
      canvas.drawCircle(center, layout.slowedRingRadius, _slowRingPaint);
    }
  }

  /// The bars, badges and boss name above [body], which is relative to the
  /// enemy's position at local ([radius], [radius]).
  void render(
    Canvas canvas, {
    required EnemyOverlayState state,
    required double radius,
    required Rect body,
    GameTowerVarietySheet? towerVarietySheet,
    String? name,
    Locale? nameLocale,
    Rect? screenViewport,
  }) {
    if (!state.shouldRender) {
      return;
    }

    final layout = EnemyOverlayLayout.compute(state, radius, bodyTop: body.top);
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
    EnemyOverlayLabelPlacement? labelPlacement;
    var shift = Offset.zero;
    var labelScale = 1.0;
    try {
      final label = name;
      if (label != null) {
        // The board transform is only read for named (boss) enemies — plain
        // overlays never clamp, and test recording canvases generally do not
        // implement getTransform.
        final transform = canvas.getTransform();
        final rawScale = math.sqrt(
          transform[0] * transform[0] + transform[1] * transform[1],
        );
        labelScale = rawScale > 0 ? rawScale : 1.0;
        final scale = labelScale;
        // A boss panned fully off-view must not pin its plate (or stack)
        // into the viewport via the clamp below, nor detach into view at
        // its natural position: omit the overlay entirely. No zoom flag —
        // at fit the path lies inside the viewport, so this only fires
        // when the sprite really is outside it.
        final viewport = screenViewport;
        if (viewport != null &&
            !bodyIntersectsViewport(
              viewport: viewport,
              screenAnchor: Offset(
                transform[12] + scale * radius,
                transform[13] + scale * radius,
              ),
              scale: scale,
              body: body,
            )) {
          return;
        }
        labelPainter = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: const Color(0xFFFFFFFF),
              fontFamily: 'ChakraPetch',
              fontWeight: FontWeight.w700,
              fontSize: 12 / scale,
              // The in-game language, not the device's: Han glyphs take the
              // regional shapes of the locale they are set in.
              locale: nameLocale,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final placement = EnemyOverlayLabelPlacement.compute(
          radius: radius,
          body: body,
          layout: layout,
          labelSize: labelPainter.size,
          scale: scale,
          translation: Offset(transform[12], transform[13]),
          viewport: viewport,
        );
        labelPlacement = placement;
        shift = Offset(placement.sideShift, placement.stackShift);
      }

      _renderContent(
        canvas,
        state: state,
        layout: layout,
        radius: radius,
        shift: shift,
        towerVarietySheet: towerVarietySheet,
        labelPainter: labelPainter,
        labelPlacement: labelPlacement,
        labelScale: labelScale,
      );
    } finally {
      labelPainter?.dispose();
    }
  }

  void _renderContent(
    Canvas canvas, {
    required EnemyOverlayState state,
    required EnemyOverlayLayout layout,
    required double radius,
    required Offset shift,
    required GameTowerVarietySheet? towerVarietySheet,
    required TextPainter? labelPainter,
    required EnemyOverlayLabelPlacement? labelPlacement,
    required double labelScale,
  }) {
    final centerX = radius + shift.dx;
    final yBase = radius + shift.dy;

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
    final placement = labelPlacement;
    if (painter != null && placement != null) {
      // Layout coordinates are relative to the center, while the canvas is
      // local to the component's top-left corner. The label sits just above
      // the stack top; when a viewport bound clamps it, the shift keeps the
      // label and the combat stack together.
      final position = Offset(
        centerX - painter.width / 2,
        placement.labelTop + shift.dy,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (position & painter.size).inflate(2 / labelScale),
          Radius.circular(3 / labelScale),
        ),
        _badgeBackgroundPaint,
      );
      painter.paint(canvas, position);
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
