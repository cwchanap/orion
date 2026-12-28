import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../assets/game_sprite_sheet.dart';
import '../assets/game_tower_variety_sheet.dart';
import '../models/game_models.dart';
import '../rules/attack_animation.dart';
import '../ui/orion_ui_theme.dart';
import 'board_passes.dart';
import 'combat_colors.dart';
import 'enemy_component.dart';

typedef TargetAcquirer = EnemyComponent? Function(TowerComponent tower);
typedef ProjectileLauncher =
    bool Function(TowerComponent tower, EnemyComponent target);
typedef TowerStatsProvider = TowerStats Function(PlacedTower tower);

/// Read-only wind-up capacity: whether the member's next launch could
/// succeed right now (HPA-1172 task 3b). Only a capped drone bay can say
/// no; the game builds the predicate on `allowedDroneLaunchesFor` and it
/// is re-evaluated every tick, never cached.
typedef LaunchCapacityPredicate = bool Function(TowerComponent tower);

bool _capacityAlwaysAvailable(TowerComponent _) => true;

class TowerComponent extends CircleComponent with BoardDrawing, StandingArt {
  TowerComponent({
    required PlacedTower tower,
    required Vector2 center,
    required this.resolveStats,
    required this.acquireTarget,
    required this.launchProjectile,
    this.hasLaunchCapacity = _capacityAlwaysAvailable,
    this.spriteSheet,
    this.towerVarietySheet,
    this.chibiSprite,
    this.attackFrames,
    double radius = 15,
    super.priority,
  }) : placedTower = tower,
       stats = resolveStats(tower),
       _facing = tower.character.facing,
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

  /// Whether the next launch could succeed right now — re-queried every
  /// tick for wind-up eligibility (a capped drone bay must never wind up).
  final LaunchCapacityPredicate hasLaunchCapacity;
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
  /// the grid was still in flight is backfilled like the chibi. Played
  /// back by this component during wind-up and recovery; the rest pose is
  /// always the chibi.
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
  final Paint _footShadowPaint = Paint()..color = footShadowColor;

  /// The chibi ships 512px; it renders at `radius * 4.2`, so keep a filtered
  /// downsample rather than aliasing the approved art.
  final Paint _chibiPaint = Paint()..filterQuality = FilterQuality.medium;

  final Paint _flashPaint = Paint();

  /// Draw size for the member art, in board units: the approved reference
  /// sheet pins the in-game chibi at 1.0-1.4 board cells (56/48/40px on the
  /// 40px cell), so the size scales WITH the board transform. A hard
  /// screen-space floor forced 2.3+ cells at the ~0.43 compact scale:
  /// vertically adjacent legal placements overlapped, sockets and
  /// spawn/Hearth markers were buried, and the enlarged sprites resolved
  /// taps to the cells above them.
  static const double _memberDrawSizeFactor = 4.2;
  static const double _ringRadiusFactor = 1.36;

  /// Board-unit draw size of the member art — the single owner of the 4.2
  /// factor, used by the chibi/attack-frame rendering, the weapon flash and
  /// the launch offset.
  double get drawSize => radius * _memberDrawSizeFactor;

  /// Share of the drawn square's width that counts as the member's body for
  /// taps. The chibi is narrower than its square art, and a tighter box keeps
  /// the empty cell beside a member's head tappable for placement.
  static const double _memberBodyWidthFactor = 0.6;

  /// The box a tap counts as touching this member's standing art, relative to
  /// its feet: the body and head the chibi draws above them, which is what
  /// spills over the cell above. The feet cell's own taps are resolved by the
  /// board grid, not by this box.
  Rect get artHitBounds {
    final halfWidth = drawSize * _memberBodyWidthFactor / 2;
    return Rect.fromLTRB(-halfWidth, -drawSize, halfWidth, 0);
  }

  /// Outer radius of the muzzle-flash glow as a share of the drawn art
  /// square — where the glow reaches zero; from the mockup's ~0.30 of the
  /// visible character height.
  static const double _flashRadiusFactor = 0.15;

  double _cooldownRemaining = 0;

  /// Committed strike facing (design §2): starts at the character's
  /// native facing and changes only on an eligible speculative wind-up or
  /// a successful launch; held through recovery, between shots and
  /// through build after a wave.
  AttackFacing get facing => _facing;
  AttackFacing _facing;

  /// Pure playback state for the attack animation — frame index, flash
  /// strength, wind-up/recovery clocks.
  final AttackPlayback _playback = AttackPlayback();

  /// Zero-based attack-grid frame currently displayed, or null at rest.
  int? get currentAttackFrame => _playback.currentFrame;

  /// Current muzzle-flash strength (1.0 at launch decaying to 0).
  double get attackFlashStrength => _playback.flashStrength;

  void updateTower(PlacedTower tower) {
    placedTower = tower;
    stats = resolveStats(tower);
    paint.color = _towerColor(tower.type);
    _ringPaint.color = tower.character.rank.orionColor(OrionUiTheme.dark);
  }

  /// Cancels a speculative wind-up without touching an in-flight recovery
  /// — a lost target or rejected launch must never cut a strike short.
  void _cancelAnticipation() {
    if (!_playback.isRecovering) {
      _playback.cancel();
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_cooldownRemaining > 0) {
      _cooldownRemaining -= dt;
      _playback.update(dt);
      if (_playback.isRecovering) {
        return;
      }
      // Near expiry, sample the speculative wind-up against the CURRENT
      // interval; eligibility (live target + capacity) is re-checked every
      // tick. The crossing tick clamps the remaining cooldown to 0 so the
      // last wind-up frame holds instead of blinking to rest — but a
      // strike-only timeline (W == 0) is never an eligible wind-up: it
      // displays nothing here and simply rests until the launch tick.
      final timeline = AttackTimeline.resolve(stats.fireInterval);
      final remaining = math.max(0.0, _cooldownRemaining);
      final inWindow = timeline?.sampleWindUp(remaining) != null;
      final target = inWindow && hasLaunchCapacity(this)
          ? acquireTarget(this)
          : null;
      final eligible = target != null && target.isAlive;
      if (eligible) {
        _facing = resolveAttackFacing(
          targetX: target.position.x,
          memberX: position.x,
          current: _facing,
        );
        _playback.beginWindUp(timeline!, remaining);
      } else {
        _playback.cancel();
      }
      return;
    }

    final target = acquireTarget(this);
    if (target == null || !target.isAlive) {
      _cancelAnticipation();
      return;
    }

    final candidate = resolveAttackFacing(
      targetX: target.position.x,
      memberX: position.x,
      current: _facing,
    );
    final launched = launchProjectile(this, target);
    _cooldownRemaining = stats.fireInterval;
    if (!launched) {
      // Rejected: no strike, no flash, no turn.
      _cancelAnticipation();
      return;
    }
    _facing = candidate;
    final timeline = AttackTimeline.resolve(stats.fireInterval);
    if (timeline != null) {
      _playback.launch(timeline); // F7 at elapsed 0 — not advanced by dt
    } else {
      // The interval turned invalid during anticipation: a successful
      // launch means no animation at all — clear the stale wind-up pose.
      _playback.cancel();
    }
  }

  @override
  bool get standsOnSnow => true;

  @override
  void render(Canvas canvas) {
    renderSnowMarks(canvas);
    renderUpright(canvas);
  }

  /// The member's shadow and rank ring, around the feet.
  @override
  void renderSnowMarks(Canvas canvas) {
    if (chibiSprite == null) return;
    final feet = Offset(radius, radius);
    canvas.drawCircle(
      feet.translate(radius * 0.2, radius * 0.1),
      radius * 1.07,
      _footShadowPaint,
    );
    _ringGlowPaint.color = _ringPaint.color.withValues(alpha: 0.22);
    canvas
      ..drawCircle(feet, radius * _ringRadiusFactor, _ringGlowPaint)
      ..drawCircle(feet, radius * _ringRadiusFactor, _ringPaint);
  }

  @override
  void renderUpright(Canvas canvas) {
    final chibi = chibiSprite;
    if (chibi != null) {
      final frameIndex = _playback.currentFrame;
      final frames = attackFrames;
      final art = frames != null && frameIndex != null
          ? frames[frameIndex]
          : chibi;
      void drawArt() {
        art.render(
          canvas,
          position: Vector2(radius, radius),
          // Art can overhang the socket; targeting and placement keep their original geometry.
          size: Vector2.all(drawSize),
          anchor: Anchor.bottomCenter,
          overridePaint: _chibiPaint,
        );
      }

      // Mirror only the art about the vertical line through the feet
      // (local x = radius); the ring, hit bounds and flash stay put.
      if (_facing != placedTower.character.facing) {
        canvas.save();
        canvas.translate(radius * 2, 0);
        canvas.scale(-1, 1);
        drawArt();
        canvas.restore();
      } else {
        drawArt();
      }
      _renderFlash(canvas);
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
        size: Vector2.all(drawSize),
        anchor: Anchor.center,
      );
    }
    if (sprite == null) {
      canvas.drawCircle(Offset(radius, radius), radius - 1, _strokePaint);
    }
  }

  /// The muzzle flash: a soft radial glow in the tower's projectile color
  /// at the shared weapon-side anchor, computed from the COMMITTED
  /// facing — drawn after the (possibly mirrored) art, outside its
  /// transform. Solid at the centre, faded to 55 % at 87 % of the glow
  /// radius, gone at its edge. Only during the strike frame's display
  /// window.
  void _renderFlash(Canvas canvas) {
    final strength = _playback.flashStrength;
    if (strength <= 0) {
      return;
    }
    final anchor = attackWeaponAnchor(
      character: placedTower.character,
      facing: _facing,
      drawSize: drawSize,
    );
    final flashRadius = _flashRadiusFactor * drawSize;
    final centre = Offset(radius + anchor.dx, radius + anchor.dy);
    final color = CombatColors.projectile(stats.type);
    _flashPaint.shader = Gradient.radial(
      centre,
      flashRadius,
      [
        color.withValues(alpha: strength),
        color.withValues(alpha: 0.55 * strength),
        color.withValues(alpha: 0),
      ],
      [0, 0.87, 1.0],
    );
    canvas.drawCircle(centre, flashRadius, _flashPaint);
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
