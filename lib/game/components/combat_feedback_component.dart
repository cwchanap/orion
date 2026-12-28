import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../rules/board_projection.dart';
import 'board_passes.dart';
import 'combat_colors.dart';

/// Kind of transient combat feedback cue.
enum CombatFeedbackKind {
  splash,
  chain,
  pierce,
  enemyDestroyed,
  coreImpact,
  levelUp,

  /// Where a shot or a drone's hit landed. Silent.
  impact,
}

/// Callback contract for handing a resolved feedback cue to its owner.
typedef CombatFeedbackCallback =
    void Function(CombatFeedbackComponent feedback);

/// Presentation-only combat feedback drawn from already-resolved geometry.
///
/// The component never owns enemy references, target selectors, or damage
/// logic; callers pass it positions captured during the existing damage
/// loops. The private constructor clones whatever it stores, so callers may
/// hand over live vectors (the pierce, kill, and leak cues do; splash and
/// chain clone on their side). Rendering is stationary Canvas primitives
/// with opacity decay only — no travelling particles or animation state
/// machine. Paints and static paths are built once and reused across frames;
/// only the alpha-dependent color is refreshed per render.
///
/// Positions are flat board points. A `lift` is how far above its point a cue
/// is drawn on screen, such as the middle of a body.
class CombatFeedbackComponent extends Component with BoardDrawing {
  CombatFeedbackComponent.splash({
    required Vector2 origin,
    required double radius,
    required List<Vector2> positions,
    required Color color,
  }) : this._(
         kind: CombatFeedbackKind.splash,
         origin: origin,
         radius: radius,
         positions: positions,
         color: color,
         lifetime: _splashLifetime,
       );

  CombatFeedbackComponent.chain({
    required List<Vector2> positions,
    List<double> lifts = const [],
    required Color color,
  }) : this._(
         kind: CombatFeedbackKind.chain,
         origin: positions.isEmpty ? Vector2.zero() : positions.first,
         radius: 0,
         positions: positions,
         lifts: lifts,
         color: color,
         lifetime: _chainLifetime,
       );

  CombatFeedbackComponent.pierce({
    required Vector2 origin,
    Offset weaponOffset = Offset.zero,
    required Vector2 beamTarget,
    double beamTargetLift = 0,
    required List<Vector2> positions,
    List<double> lifts = const [],
    required Color color,
  }) : this._(
         kind: CombatFeedbackKind.pierce,
         origin: origin,
         weaponOffset: weaponOffset,
         beamTarget: beamTarget,
         lift: beamTargetLift,
         radius: 0,
         positions: positions,
         lifts: lifts,
         color: color,
         lifetime: _pierceLifetime,
       );

  CombatFeedbackComponent.enemyDestroyed({
    required Vector2 origin,
    required double radius,
    double lift = 0,
  }) : this._(
         kind: CombatFeedbackKind.enemyDestroyed,
         origin: origin,
         lift: lift,
         radius: radius,
         positions: const [],
         color: CombatColors.enemyBody,
         lifetime: _destroyedLifetime,
       );

  CombatFeedbackComponent.coreImpact({
    required Vector2 origin,
    required double radius,
    double lift = 0,
  }) : this._(
         kind: CombatFeedbackKind.coreImpact,
         origin: origin,
         lift: lift,
         radius: radius,
         positions: const [],
         color: CombatColors.shield,
         lifetime: _coreImpactLifetime,
       );

  /// Short gold ring at a member's feet for a purchased profile level.
  /// Reuses the splash stroke setup and splash render branch with no accent
  /// positions — shapes only, never the mockup's LEVEL UP text.
  CombatFeedbackComponent.levelUp({
    required Vector2 origin,
    required double radius,
  }) : this._(
         kind: CombatFeedbackKind.levelUp,
         origin: origin,
         radius: radius,
         positions: const [],
         color: CombatColors.levelUpGold,
         lifetime: _splashLifetime,
       );

  /// A brief flash at the mid-body of an enemy that was just hit.
  CombatFeedbackComponent.impact({
    required Vector2 origin,
    required double lift,
    required Color color,
  }) : this._(
         kind: CombatFeedbackKind.impact,
         origin: origin,
         lift: lift,
         radius: _impactRadius,
         positions: const [],
         color: color,
         lifetime: _impactLifetime,
       );

  // Only the private constructor clones its inputs; the public constructors
  // hand vectors straight through so the component always owns its own
  // copies. Splash and chain callers already clone on their side; pierce and
  // the kill/leak cues pass live vectors.
  CombatFeedbackComponent._({
    required this.kind,
    required Vector2 origin,
    this.weaponOffset = Offset.zero,
    Vector2? beamTarget,
    this.lift = 0,
    required double radius,
    required List<Vector2> positions,
    this.lifts = const [],
    required Color color,
    required double lifetime,
  }) : _origin = origin.clone(),
       _beamTarget = (beamTarget ?? origin).clone(),
       // These three would be initializing formals if the field names matched
       // the public parameter names; they don't, so silence the lint here.
       // ignore: prefer_initializing_formals
       _radius = radius,
       _positions = List.unmodifiable(positions.map((p) => p.clone())),
       // ignore: prefer_initializing_formals
       _color = color,
       // ignore: prefer_initializing_formals
       _lifetime = lifetime,
       super(
         priority:
             kind == CombatFeedbackKind.splash ||
                 kind == CombatFeedbackKind.chain ||
                 kind == CombatFeedbackKind.pierce ||
                 kind == CombatFeedbackKind.levelUp ||
                 kind == CombatFeedbackKind.impact
             ? _liveCuePriority
             : _resolutionCuePriority,
       ) {
    switch (kind) {
      case CombatFeedbackKind.splash:
      case CombatFeedbackKind.levelUp:
        _strokePaint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
      case CombatFeedbackKind.chain:
      case CombatFeedbackKind.pierce:
        _strokePaint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round;
      case CombatFeedbackKind.enemyDestroyed:
        _strokePaint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
      case CombatFeedbackKind.coreImpact:
        _strokePaint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5;
        // Doubles as the diamond-mark paint below.
        _accentPaint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round;
      case CombatFeedbackKind.impact:
        _strokePaint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
    }
  }

  static const int _liveCuePriority = 26;
  static const int _resolutionCuePriority = 15;
  static const double _splashLifetime = 0.45;
  static const double _chainLifetime = 0.4;
  static const double _pierceLifetime = 0.35;
  static const double _destroyedLifetime = 0.5;
  static const double _coreImpactLifetime = 0.6;
  static const double _impactLifetime = 0.18;
  static const double _impactRadius = 6;
  static const double _pierceBeamOvershoot = 8;

  final CombatFeedbackKind kind;
  final Vector2 _origin;
  final Vector2 _beamTarget;
  final double _radius;
  final List<Vector2> _positions;
  final Color _color;
  final double _lifetime;

  // Reused every frame; only the alpha-dependent color changes per render.
  final Paint _strokePaint = Paint()..isAntiAlias = true;
  final Paint _accentPaint = Paint()..isAntiAlias = true;

  double _elapsed = 0;
  bool _hasRendered = false;

  /// Splash center, first chain point, firing origin, or resolution center.
  /// Returns a defensive copy.
  Vector2 get origin => _origin.clone();

  /// Cloned resolved target positions; empty for death/core cues.
  List<Vector2> get positions => [for (final p in _positions) p.clone()];

  /// Primary-target point the pierce beam fires toward; origin when unused.
  /// Returns a defensive copy.
  Vector2 get beamTarget => _beamTarget.clone();

  /// How far above [origin] (or, for a beam, above [beamTarget]) to draw.
  final double lift;

  /// The same for each of [positions]; missing entries stay on the ground.
  final List<double> lifts;

  /// Where a beam leaves the weapon, from the shooter's feet as drawn.
  final Offset weaponOffset;

  /// Splash area or enemy radius; 0 when unused.
  double get radius => _radius;

  Color get color => _color;

  double get lifetime => _lifetime;

  // --- Static geometry around the cue's own centre --------------------------

  late final Path _burstPath = _buildBurstPath();

  late final Path _coreMarkPath = _buildCoreMarkPath();

  Path _buildBurstPath() {
    // Stationary geometry: only opacity decays, per the spec.
    final path = Path();
    const burstSegments = 6;
    final inner = _radius * 0.5;
    final outer = _radius * 1.15;
    for (var segment = 0; segment < burstSegments; segment++) {
      final angle = segment * (2 * math.pi / burstSegments);
      path.moveTo(inner * math.cos(angle), inner * math.sin(angle));
      path.lineTo(outer * math.cos(angle), outer * math.sin(angle));
    }
    return path;
  }

  Path _buildCoreMarkPath() {
    // Four-point diamond distinguishing the core impact from enemy death.
    final diamond = _radius * 0.6;
    return Path()
      ..moveTo(0, -diamond)
      ..lineTo(diamond, 0)
      ..lineTo(0, diamond)
      ..lineTo(-diamond, 0)
      ..close();
  }

  /// Where the beam ends on the lane, or null without a direction.
  ///
  /// Pierce selects targets within pierceWidth of the firing line and sorts
  /// them by projection, so the nearest resolved center can sit off-axis. The
  /// beam follows the recorded origin -> primary-target ray past the farthest
  /// hit; accents stay at the actual resolved positions.
  Vector2? get _pierceEnd {
    final direction = _beamTarget - _origin;
    if (direction.length == 0) return null;
    direction.normalize();
    var reach = 0.0;
    for (final position in _positions) {
      reach = math.max(reach, direction.dot(position - _origin));
    }
    return _origin + direction * (reach + _pierceBeamOvershoot);
  }

  // --- Lifecycle ------------------------------------------------------------

  @override
  void update(double dt) {
    super.update(dt);
    // A queued cue receives its first update before its first render. Hold
    // elapsed at zero until then so a cue is drawn at full opacity for at
    // least one frame — even when a single frame outlasts the lifetime.
    // Defeat teardown can still cancel a cue that has never rendered.
    if (!_hasRendered) {
      return;
    }
    _elapsed += dt;
    if (_elapsed >= _lifetime) {
      removeFromParent();
    }
  }

  double _alpha() {
    _hasRendered = true;
    return (1 - _elapsed / _lifetime).clamp(0.0, 1.0);
  }

  @override
  void renderLaneMarks(Canvas canvas) {
    if (kind == CombatFeedbackKind.splash) _renderSplash(canvas, _alpha());
  }

  @override
  void renderSnowMarks(Canvas canvas) {
    if (kind == CombatFeedbackKind.levelUp) _renderSplash(canvas, _alpha());
  }

  @override
  void renderAir(Canvas canvas, BoardProjection projection) {
    void atOrigin(void Function(Canvas canvas, double alpha) draw) {
      final center = _drawnAt(projection, _origin, lift);
      canvas
        ..save()
        ..translate(center.dx, center.dy);
      draw(canvas, _alpha());
      canvas.restore();
    }

    switch (kind) {
      case CombatFeedbackKind.splash:
      case CombatFeedbackKind.levelUp:
        break;
      case CombatFeedbackKind.chain:
        _renderChain(canvas, projection, _alpha());
      case CombatFeedbackKind.pierce:
        _renderPierce(canvas, projection, _alpha());
      case CombatFeedbackKind.enemyDestroyed:
        atOrigin(_renderDestroyed);
      case CombatFeedbackKind.coreImpact:
        atOrigin(_renderCoreImpact);
      case CombatFeedbackKind.impact:
        atOrigin(_renderImpact);
    }
  }

  static Offset _drawnAt(BoardProjection projection, Vector2 flat, double up) =>
      projection.project(flat.toOffset()) - Offset(0, up);

  List<Offset> _drawnHits(BoardProjection projection) => [
    for (final (index, position) in _positions.indexed)
      _drawnAt(projection, position, index < lifts.length ? lifts[index] : 0),
  ];

  void _renderSplash(Canvas canvas, double alpha) {
    _strokePaint.color = _color.withValues(alpha: alpha);
    canvas.drawCircle(_origin.toOffset(), _radius, _strokePaint);
    // Restrained resolved-hit accent at each recorded position.
    _accentPaint.color = _color.withValues(alpha: alpha * 0.35);
    for (final position in _positions) {
      canvas.drawCircle(position.toOffset(), 3, _accentPaint);
    }
  }

  void _renderChain(Canvas canvas, BoardProjection projection, double alpha) {
    if (_positions.isEmpty) {
      return;
    }
    final hits = _drawnHits(projection);
    _strokePaint.color = _color.withValues(alpha: alpha);
    canvas.drawPath(Path()..addPolygon(hits, false), _strokePaint);
    _renderAccents(canvas, hits, alpha);
  }

  void _renderPierce(Canvas canvas, BoardProjection projection, double alpha) {
    if (_positions.isEmpty) {
      return;
    }
    final end = _pierceEnd;
    if (end != null) {
      final weapon =
          projection.project(
            _origin.toOffset(),
            height: projection.snowHeight,
          ) +
          weaponOffset;
      final target = _drawnAt(projection, _beamTarget, lift);
      // The weapon sits off the firing line, so aim through the target and run
      // on for as long as the lane between the target and the end is drawn.
      final aim = target - weapon;
      final beyond =
          projection.project(end.toOffset()) -
          projection.project(_beamTarget.toOffset());
      // A target drawn right on the weapon leaves no line to aim along.
      if (aim.distance > 0) {
        _strokePaint.color = _color.withValues(alpha: alpha);
        canvas.drawLine(
          weapon,
          target + aim * (beyond.distance / aim.distance),
          _strokePaint,
        );
      }
    }
    _renderAccents(canvas, _drawnHits(projection), alpha);
  }

  void _renderAccents(Canvas canvas, List<Offset> hits, double alpha) {
    _accentPaint.color = _color.withValues(alpha: alpha * 0.35);
    for (final hit in hits) {
      canvas.drawCircle(hit, 2.5, _accentPaint);
    }
  }

  void _renderDestroyed(Canvas canvas, double alpha) {
    _strokePaint.color = _color.withValues(alpha: alpha);
    canvas.drawPath(_burstPath, _strokePaint);
  }

  void _renderCoreImpact(Canvas canvas, double alpha) {
    _strokePaint.color = _color.withValues(alpha: alpha);
    canvas.drawCircle(Offset.zero, _radius, _strokePaint);
    _accentPaint.color = _color.withValues(alpha: alpha);
    canvas.drawPath(_coreMarkPath, _accentPaint);
  }

  void _renderImpact(Canvas canvas, double alpha) {
    _accentPaint.color = _color.withValues(alpha: alpha * 0.6);
    canvas.drawCircle(Offset.zero, _radius * 0.55, _accentPaint);
    _strokePaint.color = _color.withValues(alpha: alpha);
    canvas.drawCircle(Offset.zero, _radius, _strokePaint);
  }
}
