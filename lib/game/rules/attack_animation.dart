import '../models/game_models.dart';

/// Zero-based grid index of the one-based strike/launch frame F7 in every
/// 16-frame attack grid (HPA-1172 design §2).
const int attackLaunchFrameIndex = 6;

/// Fixed 35 ms display step of the attack grids (design §3).
const double attackFrameSeconds = 0.035;

/// Relative IEEE-754 precision tolerance used only to absorb floating-point
/// error at exact duration/slot boundaries — never a visible extra animation
/// window (design §3). One ulp is ~2.2e-16 relative, so 1e-12 sits far above
/// rounding noise yet ~4000× below any real sample offset (e.g. 0.5 ns before
/// a 105 ms boundary is a 4.8e-9 relative deviation and stays outside).
const double _precision = 1e-12;

/// Floors a slot quotient with the [_precision] correction: exact slot
/// boundaries can land one ulp below the integer in binary floating point
/// (`0.105 / 0.035 = 2.9999999999999996`) and must select their own slot,
/// while any real pre-boundary sample (a 4.8e-9 relative gap at worst here)
/// stays on the preceding one.
int _precisionFloor(double quotient) {
  final nearest = quotient.roundToDouble();
  if ((quotient - nearest).abs() <= _precision * quotient.abs()) {
    return nearest.toInt();
  }
  return quotient.floor();
}

/// Whether [t] has reached or passed the window end [end], compared with the
/// relative [_precision] tolerance so tiny intervals (e.g. `I = 1.5e-9 s`)
/// keep their full playback while `t == end` still ends exactly on time.
bool _atOrPastEnd(double t, double end) => t >= end * (1 - _precision);

/// Chooses the strike facing for an attack without side effects: the target
/// to the member's right faces right, to the left faces left, and equal x
/// retains [current]. Callers commit the result only on an eligible wind-up
/// or a successful launch; the member's native [AttackFacing] initialises it.
AttackFacing resolveAttackFacing({
  required double targetX,
  required double memberX,
  required AttackFacing current,
}) {
  if (targetX == memberX) return current;
  return targetX > memberX ? AttackFacing.right : AttackFacing.left;
}

/// Weapon-side anchor offset, in board units, relative to the member's feet
/// point (the tower component position): the muzzle height and the weapon
/// side of the facing used to compute it (design §4). The ONE anchor both
/// the tower's muzzle flash (task 3b) and the projectile/drone launch
/// offset (task 4) derive from.
typedef AttackAnchor = ({double dx, double dy});

/// Side-effect-free weapon anchor for [character] attacking on [facing]
/// over a drawn art square of [drawSize] board units: the member's own
/// frame-7 launch point, stored on [Character] as shares of the art square
/// (`attackAnchorForward` toward the native strike side, `attackAnchorUp`
/// above the art's bottom edge), mirrored horizontally by [facing].
AttackAnchor attackWeaponAnchor({
  required Character character,
  required AttackFacing facing,
  required double drawSize,
}) {
  return (
    dx:
        (facing == AttackFacing.right ? 1 : -1) *
        character.attackAnchorForward *
        drawSize,
    dy: -character.attackAnchorUp * drawSize,
  );
}

/// Pure playback timeline for one character attack, resolved from the
/// member's resolved `fireInterval` `I` (signature and run modules included,
/// never a per-character rule). The stride is the smallest `s` in
/// `{1, 2, 3, 6}` whose frame list `1, 1+s, … <= 16` fits `I` at
/// [attackFrameSeconds] per displayed frame; every stride divides six so F7
/// is always included. Wind-up `W = (6 / s) * 35 ms`, post-launch
/// `P = (N - 6 / s) * 35 ms` with `N = floor(15 / s) + 1`; below `0.105 s`
/// the playback is strike-only with `P = min(35 ms, I)`.
///
/// Instances are immutable: capture one at a successful launch, re-resolve
/// for future wind-ups, and nothing queues overlapping animations.
class AttackTimeline {
  const AttackTimeline._({
    required this.stride,
    required this.strikeOnly,
    required this.windUpSeconds,
    required this.recoverySeconds,
  });

  /// Resolves the timeline for `fireIntervalSeconds`; returns null for
  /// invalid or nonfinite intervals (`<= 0`, NaN, infinity) — no animation.
  static AttackTimeline? resolve(double fireIntervalSeconds) {
    if (fireIntervalSeconds.isNaN ||
        fireIntervalSeconds <= 0 ||
        fireIntervalSeconds == double.infinity) {
      return null;
    }
    for (final stride in const [1, 2, 3, 6]) {
      final frames = (15 ~/ stride) + 1;
      if (frames * attackFrameSeconds <=
          fireIntervalSeconds * (1 + _precision)) {
        final slots = 6 ~/ stride;
        return AttackTimeline._(
          stride: stride,
          strikeOnly: false,
          windUpSeconds: slots * attackFrameSeconds,
          recoverySeconds: (frames - slots) * attackFrameSeconds,
        );
      }
    }
    // 0 < I < .105: strike-only — F7 alone, its duration capped by I.
    return AttackTimeline._(
      stride: 6,
      strikeOnly: true,
      windUpSeconds: 0,
      recoverySeconds: attackFrameSeconds > fireIntervalSeconds
          ? fireIntervalSeconds
          : attackFrameSeconds,
    );
  }

  /// The chosen stride (1, 2, 3 or 6; 6 for strike-only, where sampling
  /// never advances past the single strike frame).
  final int stride;

  /// Whether the playback shows only the strike frame, capped by the
  /// interval itself.
  final bool strikeOnly;

  /// Wind-up window `W` in seconds — anticipation frames shown while a
  /// target is eligible and the remaining cooldown is inside `[0, W]`.
  final double windUpSeconds;

  /// Post-launch window `P` in seconds — recovery frames after F7.
  final double recoverySeconds;

  /// Zero-based frame index to display while winding up with
  /// [remainingCooldown] seconds left, or null (rest) when it lies outside
  /// `[0, W]`. One-based frame = `1 + stride * slot`.
  int? sampleWindUp(double remainingCooldown) {
    if (strikeOnly ||
        remainingCooldown.isNaN ||
        remainingCooldown < 0 ||
        remainingCooldown > windUpSeconds * (1 + _precision)) {
      return null;
    }
    final slots = 6 ~/ stride;
    final slot = _precisionFloor(
      (windUpSeconds - remainingCooldown) / attackFrameSeconds,
    ).clamp(0, slots - 1);
    return stride * slot;
  }

  /// Zero-based frame index to display [elapsedSeconds] after a successful
  /// launch — F7 at elapsed zero — or null (rest) once playback ends. For
  /// elapsed in `[0, P)`: one-based frame = `7 + stride * floor(elapsed / 35ms)`.
  int? sampleRecovery(double elapsedSeconds) {
    if (elapsedSeconds.isNaN ||
        elapsedSeconds < 0 ||
        _atOrPastEnd(elapsedSeconds, recoverySeconds)) {
      return null;
    }
    if (strikeOnly) return attackLaunchFrameIndex;
    final maxSlot = (recoverySeconds / attackFrameSeconds).round() - 1;
    var slot = _precisionFloor(elapsedSeconds / attackFrameSeconds);
    if (slot > maxSlot) slot = maxSlot;
    if (slot < 0) slot = 0;
    return attackLaunchFrameIndex + stride * slot;
  }

  /// Muzzle-flash strength [elapsedSeconds] after launch: 1.0 at zero,
  /// linear decay to 0.0 at the end of F7's displayed duration, 0.0 outside
  /// F7, during wind-up and at rest.
  double flashStrength(double elapsedSeconds) {
    final displayed = strikeOnly ? recoverySeconds : attackFrameSeconds;
    if (elapsedSeconds.isNaN ||
        elapsedSeconds < 0 ||
        _atOrPastEnd(elapsedSeconds, displayed)) {
      return 0;
    }
    return (1.0 - elapsedSeconds / displayed).clamp(0.0, 1.0);
  }
}

enum _PlaybackPhase { rest, windUp, recovery }

/// Pure playback state for one member's attack animation. A successful
/// launch always overwrites the active playback — nothing queues — the
/// [AttackTimeline] is captured at that launch, anticipation never replaces
/// an in-flight recovery (design §3: wind-up requires no active recovery),
/// and cancelling snaps straight to rest. The rendering layer drives
/// [update] and reads [currentFrame] and [flashStrength]; every decision
/// here stays pure Dart.
class AttackPlayback {
  _PlaybackPhase _phase = _PlaybackPhase.rest;
  AttackTimeline? _timeline;

  /// Wind-up: remaining cooldown counting down; recovery: elapsed since
  /// launch counting up; rest: unused.
  double _clock = 0;

  /// Whether no animation is playing.
  bool get isRest => _phase == _PlaybackPhase.rest;

  /// Whether a post-launch recovery is in flight (design §3: only a new
  /// successful launch may end one — never a lost target or a wind-up
  /// sample).
  bool get isRecovering => _phase == _PlaybackPhase.recovery;

  /// Zero-based frame currently displayed, or null (rest) when nothing
  /// plays, the wind-up window has been left, or recovery has ended.
  int? get currentFrame {
    final timeline = _timeline;
    if (timeline == null) return null;
    return switch (_phase) {
      _PlaybackPhase.windUp => timeline.sampleWindUp(_clock),
      _PlaybackPhase.recovery => timeline.sampleRecovery(_clock),
      _PlaybackPhase.rest => null,
    };
  }

  /// Muzzle-flash strength of an in-flight recovery; 0 during wind-up
  /// and at rest.
  double get flashStrength => _phase == _PlaybackPhase.recovery
      ? (_timeline?.flashStrength(_clock) ?? 0)
      : 0;

  /// Begins anticipation with [remainingCooldown] seconds left on the
  /// cooldown ([timeline] resolved for the current interval). Ignored while
  /// a recovery is in flight — only the caller's successful launch may end
  /// one. When the new timeline is ineligible for anticipation (strike-only,
  /// or the remaining cooldown outside `[0, W]`), any stale wind-up pose
  /// clears to rest instead of lingering on screen.
  void beginWindUp(AttackTimeline timeline, double remainingCooldown) {
    if (_phase == _PlaybackPhase.recovery) return;
    if (timeline.sampleWindUp(remainingCooldown) == null) {
      _phase = _PlaybackPhase.rest;
      _timeline = null;
      _clock = 0;
      return;
    }
    _phase = _PlaybackPhase.windUp;
    _timeline = timeline;
    _clock = remainingCooldown;
  }

  /// Successful launch: overwrites any active playback (never queues) and
  /// captures [timeline] as resolved at this launch, elapsed zero.
  void launch(AttackTimeline timeline) {
    _phase = _PlaybackPhase.recovery;
    _timeline = timeline;
    _clock = 0;
  }

  /// Cancels immediately: rest.
  void cancel() {
    _phase = _PlaybackPhase.rest;
    _timeline = null;
    _clock = 0;
  }

  /// Advances the active playback by [dt] seconds; nonpositive or nonfinite
  /// steps change nothing. A recovery that reaches [AttackTimeline.recoverySeconds]
  /// — however large [dt] was — ends into rest, so later anticipations can
  /// begin again.
  void update(double dt) {
    if (_phase == _PlaybackPhase.rest || dt.isNaN || dt <= 0) return;
    if (_phase == _PlaybackPhase.windUp) {
      _clock -= dt;
      if (_clock < 0) _clock = 0;
      return;
    }
    _clock += dt;
    final timeline = _timeline;
    if (timeline != null && _atOrPastEnd(_clock, timeline.recoverySeconds)) {
      _phase = _PlaybackPhase.rest;
      _timeline = null;
      _clock = 0;
    }
  }
}
