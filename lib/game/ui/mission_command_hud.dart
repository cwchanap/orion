import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../l10n/stage_text.dart';
import '../models/game_models.dart';
import 'orion_atlas_sprite.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

Color baseHealthColor(GameSnapshot snapshot, OrionUiTheme uiTheme) {
  final fraction = snapshot.startingBaseHealth == 0
      ? 0.0
      : snapshot.baseHealth / snapshot.startingBaseHealth;
  if (fraction > 0.50) return uiTheme.systemCyan;
  if (fraction > 0.25) return uiTheme.warningOrange;
  return uiTheme.dangerRed;
}

/// Single source for the visible (and semantic) mission phase label, so the
/// HUD's semantics carry the same Build/Wave Active/Paused/Won/Lost state the
/// player sees.
/// The phase pair's colour. naniteGreen while building, per artboard 1a;
/// muted once the wave runs; warning orange while paused.
Color _phaseAccent(GameSnapshot snapshot, OrionUiTheme uiTheme) {
  if (snapshot.isPaused) return uiTheme.warningOrange;
  if (snapshot.phase == GamePhase.build) return uiTheme.naniteGreen;
  return uiTheme.textMuted;
}

String _missionPhaseLabel(AppLocalizations l10n, GameSnapshot snapshot) =>
    snapshot.isPaused
    ? l10n.hudPhasePaused
    : switch (snapshot.phase) {
        GamePhase.build => l10n.hudPhaseBuild,
        GamePhase.wave => l10n.hudPhaseWaveActive,
        GamePhase.won => l10n.hudPhaseWon,
        GamePhase.lost => l10n.hudPhaseLost,
      };

class MissionStatusHud extends StatelessWidget {
  const MissionStatusHud({super.key, required this.snapshot});

  final GameSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final requestedScaler = MediaQuery.textScalerOf(context);
    final largeText = requestedScaler.scale(1) > 1.15;
    final textScaler = requestedScaler;
    final missionWaveTotal = snapshot.missionWaveTotal;
    final l10n = context.l10n;
    final waveLabel = missionWaveTotal == null
        ? l10n.hudWaveEndless(snapshot.waveNumber)
        : l10n.hudWaveOf(snapshot.waveNumber, missionWaveTotal);

    // Unboxed and spread, per artboard 1a: the status readouts float on the
    // live board rather than each sitting in its own pill. Every
    // OrionTypography role carries a shadow for exactly this — "contrast
    // never depends on a surface fill" — and dropping three pills' padding
    // buys back the width the hero-scale numerals need.
    //
    // At large text sizes, fit each scaled readout separately in a stable
    // single-row band. The fixed-size status icons remain recognizable while
    // the phase's complete wording stays in the semantics label.
    final anchors = <Widget>[
      Semantics(
        container: true,
        excludeSemantics: true,
        label: l10n.hudHearthSemantics(
          snapshot.baseHealth,
          snapshot.startingBaseHealth,
        ),
        child: _BaseHealthAnchor(
          key: const ValueKey('mission-status-base'),
          snapshot: snapshot,
          uiTheme: uiTheme,
          textScaler: textScaler,
          compact: largeText,
        ),
      ),
      Semantics(
        container: true,
        excludeSemantics: true,
        label: l10n.hudStatusSemantics(
          snapshot.stageName(l10n),
          waveLabel,
          _missionPhaseLabel(l10n, snapshot),
        ),
        child: _MissionStatusAnchor(
          key: const ValueKey('mission-status-stage'),
          snapshot: snapshot,
          uiTheme: uiTheme,
          textScaler: textScaler,
          compact: largeText,
        ),
      ),
      Semantics(
        container: true,
        excludeSemantics: true,
        label: l10n.hudGoldSemantics(snapshot.gold),
        child: _CreditsAnchor(
          key: const ValueKey('mission-status-credits'),
          snapshot: snapshot,
          uiTheme: uiTheme,
          textScaler: textScaler,
          compact: largeText,
        ),
      ),
    ];
    return OrionSurface(
      role: OrionSurfaceRole.sheet,
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: largeText
          ? SizedBox(
              key: const ValueKey('mission-status-hud'),
              height: 43,
              child: Row(
                children: [
                  for (final (index, anchor) in anchors.indexed)
                    Expanded(flex: index == 1 ? 2 : 3, child: anchor),
                ],
              ),
            )
          : SizedBox(
              key: const ValueKey('mission-status-hud'),
              height: 43,
              child: Row(
                children: [
                  for (final (index, anchor) in anchors.indexed)
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: switch (index) {
                          0 => Alignment.centerLeft,
                          2 => Alignment.centerRight,
                          _ => Alignment.center,
                        },
                        child: anchor,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _BaseHealthAnchor extends StatelessWidget {
  const _BaseHealthAnchor({
    super.key,
    required this.snapshot,
    required this.uiTheme,
    required this.textScaler,
    this.compact = false,
  });

  final GameSnapshot snapshot;
  final OrionUiTheme uiTheme;
  final TextScaler textScaler;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final fraction = snapshot.startingBaseHealth == 0
        ? 0.0
        : (snapshot.baseHealth / snapshot.startingBaseHealth)
              .clamp(0.0, 1.0)
              .toDouble();

    final readout = OrionReadout(
      value: '${snapshot.baseHealth}',
      denominator: '${snapshot.startingBaseHealth}',
      color: uiTheme.textPrimary,
      size: 26,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textScaler: textScaler,
    );
    final track = SizedBox(
      key: const ValueKey('base-health-fill-track'),
      height: 6,
      width: 76,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: CustomPaint(
          foregroundPainter: _HullSegmentsPainter(uiTheme.voidBlack),
          child: ColoredBox(
            color: uiTheme.panelRaised,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                heightFactor: 1,
                child: ColoredBox(
                  key: const ValueKey('base-health-fill'),
                  color: baseHealthColor(snapshot, uiTheme),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final icon = OrionAtlasSprite(
      art: OrionArt.trait(EnemyTrait.shielded)!,
      size: Size.square(compact ? 20 : 34),
    );
    if (compact) {
      return Row(
        children: [
          icon,
          const SizedBox(width: 4),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [readout, const SizedBox(height: 3), track],
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 4),
            Flexible(child: readout),
          ],
        ),
        const SizedBox(height: 3),
        track,
      ],
    );
  }
}

class _HullSegmentsPainter extends CustomPainter {
  const _HullSegmentsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var index = 1; index < 10; index++) {
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(size.width * index / 10, size.height / 2),
          width: 2,
          height: size.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HullSegmentsPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MissionStatusAnchor extends StatelessWidget {
  const _MissionStatusAnchor({
    super.key,
    required this.snapshot,
    required this.uiTheme,
    required this.textScaler,
    this.compact = false,
  });

  final GameSnapshot snapshot;
  final OrionUiTheme uiTheme;
  final TextScaler textScaler;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final phaseLabel = _missionPhaseLabel(context.l10n, snapshot);

    final readout = OrionReadout(
      value: '${snapshot.waveNumber}',
      denominator: snapshot.missionWaveTotal == null
          ? null
          : '${snapshot.missionWaveTotal}',
      color: uiTheme.systemCyan,
      size: 22,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textScaler: textScaler,
    );
    return Tooltip(
      message: snapshot.stageName(context.l10n),
      excludeFromSemantics: true,
      // Artboard 1a stacks the wave group: the count on top, the phase
      // centred beneath it. The stage name is not in the band at all there —
      // the band carries three numbers, not prose — so it stays in this
      // widget's tooltip and in the Semantics label its parent supplies.
      child: compact
          ? Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: readout,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  snapshot.isPaused
                      ? Icons.pause
                      : switch (snapshot.phase) {
                          GamePhase.build => Icons.build,
                          GamePhase.wave => Icons.play_arrow,
                          GamePhase.won => Icons.check,
                          GamePhase.lost => Icons.close,
                        },
                  size: 18,
                  color: _phaseAccent(snapshot, uiTheme),
                ),
              ],
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                readout,
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // The artboard colours this pair by phase, not by chrome:
                    // `BUILD` is naniteGreen with a green dot -- it is the state
                    // that invites action -- and a running wave goes muted. Paused
                    // keeps our warning orange, which the artboard has no state for.
                    SizedBox.square(
                      dimension: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _phaseAccent(snapshot, uiTheme),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        // Caps, as the artboard sets it. The anchor's Semantics
                        // and Tooltip carry the readable copy.
                        phaseLabel.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: textScaler,
                        style: OrionTypography.microLabel(
                          color: _phaseAccent(snapshot, uiTheme),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _CreditsAnchor extends StatelessWidget {
  const _CreditsAnchor({
    super.key,
    required this.snapshot,
    required this.uiTheme,
    required this.textScaler,
    this.compact = false,
  });

  final GameSnapshot snapshot;
  final OrionUiTheme uiTheme;
  final TextScaler textScaler;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    // Artboard order: the figure, then the credit mark -- "410 (hex)". The
    // number is what the player reads, so it leads.
    final value = Text(
      '${snapshot.gold}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textScaler: textScaler,
      textAlign: TextAlign.end,
      style: OrionTypography.readout(size: 26, color: uiTheme.creditGold),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: compact
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: value,
                )
              : value,
        ),
        const SizedBox(width: 5),
        Icon(Icons.hexagon, color: uiTheme.creditGold, size: 19),
      ],
    );
  }
}

/// Pause + visible 1x/2x/3x speeds + auto-start. Frameless by design: the
/// idle command dock owns the painted surface, so the controls shrink-wrap
/// inside it and the dock keeps the tap-arbiter contract.
class MissionPacingControls extends StatelessWidget {
  const MissionPacingControls({
    super.key,
    required this.snapshot,
    required this.onTogglePause,
    required this.onSpeedSelected,
    required this.onToggleAutoStart,
  });

  final GameSnapshot snapshot;
  final VoidCallback onTogglePause;
  final ValueChanged<double> onSpeedSelected;
  final VoidCallback onToggleAutoStart;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final canUsePacing = !snapshot.isEnded;
    final canTogglePause =
        canUsePacing &&
        (snapshot.phase == GamePhase.wave ||
            snapshot.autoStartCountdownRemaining != null ||
            snapshot.isPaused);
    final countdown = snapshot.autoStartCountdownRemaining;
    final l10n = context.l10n;
    final autoSemanticsLabel = countdown == null
        ? l10n.hudAutoStartWaves
        : l10n.hudAutoStartCountdown(countdown.ceil());

    return Material(
      type: MaterialType.transparency,
      // Artboard 1a's dock leads with three chips of one shape and size,
      // told apart by their accent rather than by their outline.
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          _PacingChip(
            semanticsLabel: snapshot.isPaused ? l10n.hudResume : l10n.hudPause,
            tooltip: snapshot.isPaused ? l10n.hudResume : l10n.hudPause,
            icon: snapshot.isPaused ? Icons.play_arrow : Icons.pause,
            accent: uiTheme.systemCyan,
            active: snapshot.isPaused,
            onPressed: canTogglePause ? onTogglePause : null,
          ),
          snapshot.phase == GamePhase.wave
              ? _SpeedSegments(
                  speed: snapshot.speedMultiplier,
                  onSelected: canUsePacing ? onSpeedSelected : null,
                )
              : _SpeedCycleButton(
                  speed: snapshot.speedMultiplier,
                  onSelected: canUsePacing ? onSpeedSelected : null,
                ),
          AnimatedSwitcher(
            duration: orionMotionDuration(
              context,
              const Duration(milliseconds: 160),
            ),
            child: _PacingChip(
              key: ValueKey(autoSemanticsLabel),
              semanticsLabel: autoSemanticsLabel,
              tooltip: l10n.hudAutoStartWaves,
              icon: Icons.timer_outlined,
              label: countdown == null
                  ? l10n.hudAuto
                  : l10n.hudAutoCountdownShort(countdown.ceil()),
              accent: uiTheme.warningOrange,
              active: snapshot.autoStartEnabled,
              onPressed: canUsePacing ? onToggleAutoStart : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mission speed as one button that cycles 1x -> 2x -> 3x -> 1x.
///
/// A three-segment control costs three 48dp touch targets (144px). At the
/// product width the idle dock has 248px for pacing and needs 249.5 with the
/// segments, so it wrapped onto a second row over the board — and the
/// auto-start countdown label ("Auto 5s") widens that further. Segments
/// cannot shrink below the touch floor, so the control had to stop costing
/// three of them. One button costs 48px and leaves real headroom.
///
/// Every speed stays reachable, and the artboard shows a single speed button
/// rather than a segmented control, so this also moves toward the sheet.
/// One dock pacing control, shaped as artboard 1a shapes all three: a 44dp
/// rounded square (radius 14) with a translucent hull fill and a 1px border
/// in the control's own accent — cyan for pacing, orange for auto-start.
/// The active control takes a tinted fill instead of a dark one.
///
/// Ours used to be three different Material widgets — a filled circular
/// IconButton, a stadium OutlinedButton and a rounded FilterChip — so the row
/// read as three unrelated controls. The visual square is 44dp per the
/// artboard; the tappable box stays 48dp.
class _PacingChip extends StatelessWidget {
  const _PacingChip({
    super.key,
    required this.semanticsLabel,
    required this.tooltip,
    required this.icon,
    required this.accent,
    required this.onPressed,
    this.label,
    this.active = false,
  });

  final String semanticsLabel;
  final String tooltip;
  final IconData icon;
  final Color accent;
  final VoidCallback? onPressed;
  final String? label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final enabled = onPressed != null;
    final tint = enabled ? accent : uiTheme.frameSteel;
    // An active chip is lit: a solid accent fill with dark ink, like the
    // selected speed segment, so on and off read apart at a glance. A faint
    // tint over the dark dock was too close to the off state.
    final lit = active && enabled;
    final ink = lit ? uiTheme.voidBlack : tint;
    final label = this.label;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: Tooltip(
          message: tooltip,
          excludeFromSemantics: true,
          // 44dp square is the artboard's shape and this chip's minimum; the
          // auto-start chip widens while it counts down rather than clipping
          // its own label. The tappable box stays 48dp tall.
          // The artboard's 44dp is the visual; the tappable box holds a 48dp
          // minimum in both axes, and grows past it only for a long label.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            // widthFactor: a bare Center expands to the incoming maxWidth,
            // which made every chip claim the whole pacing row and stack the
            // three into their own Wrap runs.
            child: Center(
              widthFactor: 1,
              child: Material(
                color: lit ? tint : uiTheme.hullBlack.withValues(alpha: 0.55),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: tint.withValues(alpha: lit ? 1 : 0.3),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkResponse(
                  onTap: onPressed,
                  containedInkWell: true,
                  highlightShape: BoxShape.rectangle,
                  splashColor: ink.withValues(alpha: 0.18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: label == null ? 19 : 15, color: ink),
                        if (label != null)
                          Text(
                            label,
                            maxLines: 1,
                            style: OrionTypography.microLabel(
                              color: ink,
                            ).copyWith(shadows: lit ? const [] : null),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedCycleButton extends StatelessWidget {
  const _SpeedCycleButton({required this.speed, required this.onSelected});

  final double speed;

  /// Null while pacing is unavailable, which disables the button.
  final ValueChanged<double>? onSelected;

  static const List<double> _cycle = [1, 2, 3];

  double get _next {
    final index = _cycle.indexOf(speed);
    // An unrecognised speed restarts the cycle rather than throwing.
    return index == -1 ? _cycle.first : _cycle[(index + 1) % _cycle.length];
  }

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final onSelected = this.onSelected;
    final label = '${speed.toStringAsFixed(0)}x';
    final next = '${_next.toStringAsFixed(0)}x';
    // The artboard pairs a fast-forward glyph with the multiplier and tints
    // the chip while the speed is raised.
    return _PacingChip(
      // The bare label would announce "2x" with no hint that it changes, so
      // the semantics say what the control is and what a tap does.
      semanticsLabel: context.l10n.hudGameSpeedSemantics(label, next),
      tooltip: context.l10n.hudGameSpeed,
      icon: Icons.fast_forward_rounded,
      label: label,
      accent: uiTheme.systemCyan,
      active: speed > 1,
      onPressed: onSelected == null ? null : () => onSelected(_next),
    );
  }
}

class _SpeedSegments extends StatelessWidget {
  const _SpeedSegments({required this.speed, required this.onSelected});

  final double speed;
  final ValueChanged<double>? onSelected;

  static const List<double> _speeds = [1, 2, 3];

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final enabled = onSelected != null;
    return Tooltip(
      message: context.l10n.hudGameSpeed,
      excludeFromSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Material(
          color: uiTheme.hullBlack.withValues(alpha: 0.55),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: uiTheme.systemCyan.withValues(alpha: 0.3)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final value in _speeds)
                  _SpeedSegment(
                    value: value,
                    selected: speed == value,
                    enabled: enabled,
                    onSelected: onSelected,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedSegment extends StatefulWidget {
  const _SpeedSegment({
    required this.value,
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final double value;
  final bool selected;
  final bool enabled;
  final ValueChanged<double>? onSelected;

  @override
  State<_SpeedSegment> createState() => _SpeedSegmentState();
}

class _SpeedSegmentState extends State<_SpeedSegment> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final label = '${widget.value.toStringAsFixed(0)}x';
    final onSelected = widget.onSelected;
    final activate = widget.enabled && onSelected != null
        ? () => onSelected(widget.value)
        : null;
    return Semantics(
      container: true,
      button: true,
      enabled: widget.enabled,
      selected: widget.selected,
      inMutuallyExclusiveGroup: true,
      focused: _focused,
      label: context.l10n.hudSpeedSemantics(label),
      onTap: activate,
      child: ExcludeSemantics(
        child: InkResponse(
          onFocusChange: (focused) => setState(() => _focused = focused),
          onTap: activate,
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          splashColor: uiTheme.systemCyan.withValues(alpha: 0.18),
          focusColor: uiTheme.systemCyan.withValues(alpha: 0.22),
          child: Container(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: _focused
                  ? Border.all(color: uiTheme.systemCyan, width: 1.5)
                  : null,
              gradient: widget.selected ? orionSecondaryFill : null,
              color: widget.selected ? null : Colors.transparent,
            ),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                style:
                    OrionTypography.microLabel(
                      color: !widget.enabled
                          ? uiTheme.textDim
                          : widget.selected
                          ? orionSecondaryInk
                          : uiTheme.textMuted,
                    ).copyWith(
                      shadows: widget.enabled && widget.selected
                          ? const []
                          : null,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
