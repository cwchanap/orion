import 'dart:ui';

import 'package:flame/components.dart';

import '../assets/game_boss_sheet.dart';
import '../assets/game_enemy_sprites.dart';
import '../assets/game_sprite_sheet.dart';
import '../assets/game_tower_variety_sheet.dart';
import '../models/game_models.dart';
import '../rules/enemy_logic.dart';
import '../rules/enemy_overlay_state.dart';
import '../rules/tower_targeting.dart';
import 'board_passes.dart';
import 'combat_colors.dart';
import 'enemy_overlay.dart';

typedef EnemyKilledCallback = void Function(EnemyComponent enemy);
typedef EnemyReachedBaseCallback = void Function(EnemyComponent enemy);

/// An enemy standing on the lane with its feet on [position].
///
/// [radius] is its simulated size: when a shot hits, and how big its bars and
/// rings are. The drawn size is [bodyBox], in cells.
class EnemyComponent extends CircleComponent with BoardDrawing, StandingArt {
  EnemyComponent({
    required this.enemyId,
    required this.stats,
    required this.logic,
    required this.onKilled,
    required this.onReachedBase,
    this.enemySprites,
    this.spriteSheet,
    this.towerVarietySheet,
    this.bossSheet,
    this.bossName,
    this.bossNameLocale,
    this.minionOf,
    double radius = 11,
    this.cellSize = 45,
    super.priority,
  }) : super(
         radius: radius,
         anchor: Anchor.center,
         position: Vector2(logic.position.dx, logic.position.dy),
         paint: Paint()..color = CombatColors.enemyBody,
       );

  final int enemyId;
  final EnemyStats stats;
  final EnemyLogic logic;
  final EnemyKilledCallback onKilled;
  final EnemyReachedBaseCallback onReachedBase;
  final GameEnemySprites? enemySprites;

  /// The old sheet, used only when an enemy's own sprite failed to load.
  final GameSpriteSheet? spriteSheet;
  final GameTowerVarietySheet? towerVarietySheet;
  final GameBossSheet? bossSheet;

  /// The boss's localized name for its plate; null for ordinary enemies.
  final String? bossName;

  /// The locale [bossName] is set in, so its glyphs take that language's
  /// shapes. Fixed with the name when the boss spawns.
  final Locale? bossNameLocale;
  final int? minionOf;

  /// Side of a board cell, which the drawn size is measured in.
  final double cellSize;

  bool _isInspected = false;
  bool _resolutionDispatched = false;
  EnemyOverlayState? _cachedOverlayState;
  bool _overlayDirty = true;

  /// Screen-space board viewport (GameWidget-local) the boss overlay must
  /// stay inside: the mission HUD/Modules chip and command dock overlay the
  /// canvas edges, so the name plate clamps to the viewport's top/bottom
  /// and a boss whose sprite lies fully outside is not drawn at all. Null
  /// leaves the boss overlay unbounded (sprite-clearance placement only).
  Rect? screenViewport;

  static final EnemyOverlayRenderer _overlayRenderer = EnemyOverlayRenderer();

  static const double _fallbackSpriteFactor = 3.5;

  late final EnemyBody _body = GameBalance.enemyBodyFor(stats);
  late final double _artSize = _body.size * cellSize;

  /// The body as it is drawn, relative to the feet. Bars, boss names, the
  /// off-screen check and taps all use this one box.
  late final Rect bodyBox = Rect.fromLTRB(
    -_artSize * _body.widthShare / 2,
    -_artSize * (_body.feetLine - _body.headLine),
    _artSize * _body.widthShare / 2,
    0,
  );

  /// How far above the feet a shot lands.
  double get midBodyLift => bodyBox.height / 2;

  final Paint _spritePaint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _footShadowPaint = Paint()..color = footShadowColor;

  // read-through getters to logic
  double get health => logic.health;
  double get shield => logic.shield;
  double get maxHealth => logic.maxHealth;
  double get maxShield => logic.maxShield;
  bool get isAlive => logic.isAlive;
  bool get isResolved => logic.isResolved;
  bool get isInspected => _isInspected;
  bool get isCorroded => logic.isCorroded;
  bool get isSlowed => logic.isSlowed;
  double get armorReduction => logic.armorReduction;
  double get pathProgress => logic.pathProgress;

  EnemyOverlayState get overlayState {
    final cached = _cachedOverlayState;
    if (cached != null && !_overlayDirty) {
      return cached;
    }
    final state = EnemyOverlayState.fromData(
      EnemyOverlayData(
        isResolved: isResolved,
        isInspected: isInspected,
        health: health,
        maxHealth: maxHealth,
        shield: shield,
        maxShield: maxShield,
        traits: stats.traits,
        isSlowed: isSlowed,
        isCorroded: isCorroded,
        isBoss: stats is BossDefinition,
      ),
    );
    _cachedOverlayState = state;
    _overlayDirty = false;
    return state;
  }

  void setInspected(bool value) {
    if (_isInspected == value) return;
    _isInspected = value;
    _overlayDirty = true;
  }

  void applyDamage(
    double amount, {
    double shieldDamageMultiplier = 1,
    double armorDamageMultiplier = 1,
    double armorShred = 0,
    bool bypassArmor = false,
  }) {
    if (!isAlive || amount <= 0) return;
    final outcome = logic.applyDamage(
      amount,
      shieldDamageMultiplier: shieldDamageMultiplier,
      armorDamageMultiplier: armorDamageMultiplier,
      armorShred: armorShred,
      bypassArmor: bypassArmor,
    );
    _overlayDirty = true;
    if (outcome.died) _resolve(onKilled);
  }

  void applySlow({required double multiplier, required double duration}) {
    if (!isAlive) return;
    logic.applySlow(multiplier: multiplier, duration: duration);
    _overlayDirty = true;
  }

  void applyCorrosion({
    required double damagePerSecond,
    required double duration,
    required double armorShred,
  }) {
    if (!isAlive) return;
    logic.applyCorrosion(
      damagePerSecond: damagePerSecond,
      duration: duration,
      armorShred: armorShred,
    );
    _overlayDirty = true;
  }

  TargetCandidate get targetCandidate => TargetCandidate(
    id: enemyId,
    x: position.x,
    y: position.y,
    pathProgress: pathProgress,
    isAlive: isAlive,
    currentHealth: health,
    currentShield: shield,
    isShielded: stats.traits.contains(EnemyTrait.shielded),
    isArmored: stats.traits.contains(EnemyTrait.armored),
  );

  void resolveKilled() => _resolve(onKilled);
  void resolveReachedBase() => _resolve(onReachedBase);

  void _resolve(void Function(EnemyComponent enemy) callback) {
    if (_resolutionDispatched) return;
    _resolutionDispatched = true;
    _overlayDirty = true;
    callback(this);
    removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    renderLaneMarks(canvas);
    renderUpright(canvas);
    renderReadouts(canvas);
  }

  @override
  void renderLaneMarks(Canvas canvas) {
    canvas.drawCircle(
      Offset(radius + cellSize * 0.06, radius),
      bodyBox.width * 0.3,
      _footShadowPaint,
    );
    _overlayRenderer.renderStatusRings(
      canvas,
      state: overlayState,
      radius: radius,
    );
  }

  @override
  void renderUpright(Canvas canvas, {double opacity = 1}) {
    _spritePaint.color = Color.fromRGBO(255, 255, 255, opacity);
    final stats = this.stats;
    final sprite = stats is BossDefinition
        ? bossSheet?.sprite(stats.sprite)
        : enemySprites?.sprite(GameBalance.drawnArchetypeFor(stats));
    if (sprite != null) {
      sprite.renderRect(
        canvas,
        Rect.fromLTWH(
          radius - _artSize / 2,
          radius - _artSize * _body.feetLine,
          _artSize,
          _artSize,
        ),
        overridePaint: _spritePaint,
      );
      return;
    }
    final fallback = spriteSheet?.sprite(GameSpriteSheet.spriteForEnemy(stats));
    if (fallback != null) {
      fallback.render(
        canvas,
        position: Vector2(radius, radius),
        size: Vector2.all(radius * _fallbackSpriteFactor),
        anchor: Anchor.bottomCenter,
        overridePaint: _spritePaint,
      );
      return;
    }
    canvas.drawCircle(
      Offset(radius, 0),
      radius,
      Paint()..color = paint.color.withValues(alpha: opacity),
    );
  }

  /// Bars, badges and a boss's name, above everything on the board.
  void renderReadouts(Canvas canvas) {
    _overlayRenderer.render(
      canvas,
      state: overlayState,
      radius: radius,
      body: bodyBox,
      towerVarietySheet: towerVarietySheet,
      name: bossName,
      nameLocale: bossNameLocale,
      screenViewport: screenViewport,
    );
  }

  void syncRender() {
    position.setValues(logic.position.dx, logic.position.dy);
  }

  void markOverlayDirty() => _overlayDirty = true;
}
