import '../models/game_models.dart';

/// Zero-based grid index of the one-based strike/launch frame F7 in every
/// 16-frame attack grid (HPA-1172 design §2).
const int attackLaunchFrameIndex = 6;

/// Fixed 35 ms display step of the attack grids (design §3).
const double attackFrameSeconds = 0.035;

/// Numeric tolerance used only to absorb floating-point error at exact
/// duration boundaries — never a visible extra animation window (design §3).
const double _epsilon = 1e-9;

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
    required this.intervalSeconds,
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
      if (frames * attackFrameSeconds <= fireIntervalSeconds + _epsilon) {
        final slots = 6 ~/ stride;
        return AttackTimeline._(
          intervalSeconds: fireIntervalSeconds,
          stride: stride,
          strikeOnly: false,
          windUpSeconds: slots * attackFrameSeconds,
          recoverySeconds: (frames - slots) * attackFrameSeconds,
        );
      }
    }
    // 0 < I < .105: strike-only — F7 alone, its duration capped by I.
    return AttackTimeline._(
      intervalSeconds: fireIntervalSeconds,
      stride: 6,
      strikeOnly: true,
      windUpSeconds: 0,
      recoverySeconds: attackFrameSeconds > fireIntervalSeconds
          ? fireIntervalSeconds
          : attackFrameSeconds,
    );
  }

  /// The resolved interval this timeline was built from.
  final double intervalSeconds;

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
        remainingCooldown > windUpSeconds + _epsilon) {
      return null;
    }
    final slots = 6 ~/ stride;
    // The boundary correction keeps exact slot boundaries (their quotient
    // can land just below the integer in binary floating point) on their
    // own frame instead of the preceding one; it is precision-sized, far
    // below any mid-slot sample.
    final slot =
        ((windUpSeconds - remainingCooldown + _epsilon) / attackFrameSeconds)
            .floor()
            .clamp(0, slots - 1);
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
    var slot = ((elapsedSeconds + _epsilon) / attackFrameSeconds).floor();
    final maxSlot = (recoverySeconds / attackFrameSeconds).round() - 1;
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

/// Whether [t] has reached or passed the window end [end]. Durations at or
/// below [_epsilon] — a positive interval smaller than the tolerance, e.g.
/// `I = 5e-10 s` — compare directly, so elapsed zero still plays F7 with a
/// full flash and the tolerance never swallows the launch frame (design §3).
bool _atOrPastEnd(double t, double end) =>
    end <= _epsilon ? t >= end : t >= end - _epsilon;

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
  /// one — and for strike-only timelines, which have no anticipation
  /// window. The guards of [AttackTimeline.sampleWindUp] decide rest
  /// outside `[0, W]`.
  void beginWindUp(AttackTimeline timeline, double remainingCooldown) {
    if (_phase == _PlaybackPhase.recovery || timeline.strikeOnly) return;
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
  /// steps change nothing. Large steps simply end the playback (rest).
  void update(double dt) {
    if (_phase == _PlaybackPhase.rest || dt.isNaN || dt <= 0) return;
    if (_phase == _PlaybackPhase.windUp) {
      _clock -= dt;
      if (_clock < 0) _clock = 0;
    } else {
      _clock += dt;
    }
  }
}
