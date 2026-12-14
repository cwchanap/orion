import 'dart:ui';

import 'package:flame/components.dart';

import '../assets/game_sprite_sheet.dart';
import '../assets/game_tower_variety_sheet.dart';
import '../models/game_models.dart';
import '../ui/orion_ui_theme.dart';
import 'enemy_component.dart';

typedef TargetAcquirer = EnemyComponent? Function(TowerComponent tower);
typedef ProjectileLauncher =
    void Function(TowerComponent tower, EnemyComponent target);
typedef TowerStatsProvider = TowerStats Function(PlacedTower tower);

class TowerComponent extends CircleComponent {
  TowerComponent({
    required PlacedTower tower,
    required Vector2 center,
    required this.resolveStats,
    required this.acquireTarget,
    required this.launchProjectile,
    this.spriteSheet,
    this.towerVarietySheet,
    this.chibiSprite,
    this.attackFrames,
    double radius = 15,
    super.priority,
  }) : placedTower = tower,
       stats = resolveStats(tower),
       super(
         radius: radius,
         anchor: Anchor.center,
         position: center.clone(),
         paint: Paint()..color = _towerColor(tower.type),
       ) {
    _ringPaint.color = tower.character.rank.orionColor(OrionUiTheme.dark);
  }

  PlacedTower placedTower;
  TowerStats stats;
  final TowerStatsProvider resolveStats;
  final TargetAcquirer acquireTarget;
  final ProjectileLauncher launchProjectile;
  final GameSpriteSheet? spriteSheet;
  final GameTowerVarietySheet? towerVarietySheet;

  /// The member's approved HPA-924 full-body chibi, preloaded for the active
  /// squad at game onLoad. `null` keeps the legacy socket/sheet rendering.
  /// Mutable: a placement committed while the chibi was still in flight is
  /// backfilled by the game once the sprite resolves.
  Sprite? chibiSprite;

  /// The member's 16-frame HPA-1172 attack grid, preloaded and sliced at
  /// game onLoad alongside the chibi. `null` (failed load or wrong-size
  /// grid) keeps the static chibi; mutable so a placement committed while
  /// the grid was still in flight is backfilled like the chibi. Storage
  /// only — playback and rendering arrive with the animation task.
  List<Sprite>? attackFrames;

  final Paint _strokePaint = Paint()
    ..color = const Color(0xCCFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  /// Rank-colored deployment ring under the chibi's feet.
  final Paint _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2;

  final Paint _ringGlowPaint = Paint()..style = PaintingStyle.fill;

  /// The chibi ships 512px; it renders at `radius * 4.2`, so keep a filtered
  /// downsample rather than aliasing the approved art.
  final Paint _chibiPaint = Paint()..filterQuality = FilterQuality.medium;

  /// Draw size for the member art, in board units: the approved reference
  /// sheet pins the in-game chibi at 1.0-1.4 board cells (56/48/40px on the
  /// 40px cell), so the size scales WITH the board transform. A hard
  /// screen-space floor forced 2.3+ cells at the ~0.43 compact scale:
  /// vertically adjacent legal placements overlapped, sockets and
  /// spawn/Hearth markers were buried, and the enlarged sprites resolved
  /// taps to the cells above them.
  static const double _memberDrawSizeFactor = 4.2;

  /// Share of the drawn square's width that counts as the member's body for
  /// taps. The chibi is narrower than its square art, and a tighter box keeps
  /// the empty cell beside a member's head tappable for placement.
  static const double _memberBodyWidthFactor = 0.6;

  /// Board-space box a tap counts as touching this member's standing art: the
  /// body and head the chibi draws above its feet. Feet sit on the socket
  /// point, so the box runs from there up the full draw height, which is what
  /// spills the head over the cell above. The feet cell's own taps are
  /// resolved by the board grid, not by this box.
  Rect get artHitBounds {
    final drawSize = radius * _memberDrawSizeFactor;
    final halfWidth = drawSize * _memberBodyWidthFactor / 2;
    return Rect.fromLTRB(
      position.x - halfWidth,
      position.y - drawSize,
      position.x + halfWidth,
      position.y,
    );
  }

  double _cooldownRemaining = 0;

  void updateTower(PlacedTower tower) {
    placedTower = tower;
    stats = resolveStats(tower);
    paint.color = _towerColor(tower.type);
    _ringPaint.color = tower.character.rank.orionColor(OrionUiTheme.dark);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_cooldownRemaining > 0) {
      _cooldownRemaining -= dt;
      return;
    }

    final target = acquireTarget(this);
    if (target == null || !target.isAlive) {
      return;
    }

    launchProjectile(this, target);
    _cooldownRemaining = stats.fireInterval;
  }

  @override
  void render(Canvas canvas) {
    final chibi = chibiSprite;
    if (chibi != null) {
      // The member stands centered on a squashed platform ring; its feet sit
      // on the socket point so the ring's lower arc reads as ground.
      final ring = Rect.fromCenter(
        center: Offset(radius, radius),
        width: radius * 2.6,
        height: radius * 1.3,
      );
      _ringGlowPaint.color = _ringPaint.color.withValues(alpha: 0.22);
      canvas.drawOval(ring, _ringGlowPaint);
      canvas.drawOval(ring, _ringPaint);
      chibi.render(
        canvas,
        position: Vector2(radius, radius),
        // Art can overhang the socket; targeting and placement keep their original geometry.
        size: Vector2.all(radius * _memberDrawSizeFactor),
        anchor: Anchor.bottomCenter,
        overridePaint: _chibiPaint,
      );
      return;
    }

    final sprite = _towerSprite();
    if (sprite == null) {
      super.render(canvas);
    } else {
      sprite.render(
        canvas,
        position: Vector2(radius, radius),
        // Art can overhang the socket; targeting and placement keep their original geometry.
        size: Vector2.all(radius * _memberDrawSizeFactor),
        anchor: Anchor.center,
      );
    }
    if (sprite == null) {
      canvas.drawCircle(Offset(radius, radius), radius - 1, _strokePaint);
    }
  }

  Sprite? _towerSprite() {
    if (GameTowerVarietySheet.hasTowerSprite(placedTower.type)) {
      final towerVarietySheet = this.towerVarietySheet;
      if (towerVarietySheet == null) {
        return null;
      }
      return towerVarietySheet.sprite(
        GameTowerVarietySheet.spriteForTower(placedTower.type),
      );
    }

    final spriteSheet = this.spriteSheet;
    if (spriteSheet == null) {
      return null;
    }
    return spriteSheet.sprite(GameSpriteSheet.spriteForTower(placedTower.type));
  }

  static Color _towerColor(TowerType type) {
    return switch (type) {
      TowerType.laser => const Color(0xFF2FBF71),
      TowerType.rocket => const Color(0xFFE07A2D),
      TowerType.cryo => const Color(0xFF4AA8D8),
      TowerType.railgun => const Color(0xFFC9D6E8),
      TowerType.ionChain => const Color(0xFFB476FF),
      TowerType.nanite => const Color(0xFF67D46E),
      TowerType.gravityWell => const Color(0xFF6E7BFF),
      TowerType.droneBay => const Color(0xFFFFD166),
    };
  }
}
