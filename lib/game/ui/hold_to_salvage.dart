import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, computeHitSlop;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

class HoldToSalvage extends StatefulWidget {
  const HoldToSalvage({
    super.key,
    required this.refund,
    required this.onSell,
    this.onShortTap,
    this.compact = false,
  });
  final int refund;
  final VoidCallback? onSell;

  /// Called when the finger lifts before the hold completes, so the caller can
  /// tell the player a tap alone does not recall. Not called when the press
  /// is abandoned (slid off, scrolled or cancelled) or while [onSell] is null.
  final VoidCallback? onShortTap;
  final bool compact;
  @override
  State<HoldToSalvage> createState() => _HoldToSalvageState();
}

class _HoldToSalvageState extends State<HoldToSalvage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold =
      AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 800),
          // This duration authorizes a sale, so accessibility must not shorten it.
          animationBehavior: AnimationBehavior.preserve,
        )
        ..addListener(_verifyEnclosingViewportsUnchanged)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            _detachViewportObservers();
            _activePointer = null;
            _downPosition = null;
            _hold.reset();
            widget.onSell?.call();
          }
        });

  /// The one pointer holding the control; other touches are ignored and a
  /// second finger cannot restart or extend a hold.
  int? _activePointer;

  /// Global position where the holding pointer landed.
  Offset? _downPosition;

  /// Same source [Scrollable] feeds its drag recognizer, so both compute the
  /// identical hit slop below.
  DeviceGestureSettings? _gestureSettings;

  /// Scroll positions of every enclosing viewport, observed only while a
  /// hold is in progress (see [_observeEnclosingViewports]).
  final List<ScrollPosition> _viewportObservers = <ScrollPosition>[];

  /// Pixel offsets aligned with [_viewportObservers]. Layout can correct a
  /// position without notifying listeners, so identity alone cannot prove
  /// the control stayed under the finger.
  final List<double> _viewportPixels = <double>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
    if (_activePointer != null) {
      // Dependency changes can replace an enclosing ScrollPosition beneath
      // the pressing finger. Rebinding observers would validate a hold whose
      // surroundings changed, so abandon it; a fresh press costs little while
      // an unintended recall is a sale.
      _endHold();
    }
  }

  @override
  void deactivate() {
    // Listener removal only — safe even during build, and it guarantees no
    // observer outlives this element (a mid-hold reparent abandons the hold
    // observation; the holding pointer's own guards stay active).
    _detachViewportObservers();
    super.deactivate();
  }

  void _detachViewportObservers() {
    for (final position in _viewportObservers) {
      position.removeListener(_cancelHoldForViewportMove);
    }
    _viewportObservers.clear();
    _viewportPixels.clear();
  }

  /// A hold is only valid while the control stays put under the holding
  /// finger. The control can move without that finger moving: another finger
  /// can drag an enclosing viewport, and Android scrolls a viewport whose
  /// drag recognizer won the arena as its sole member without ever reaching
  /// hit slop. So while a hold is active, observe every ancestor scrollable
  /// position — the exact ones that can move this control — and abandon the
  /// hold as soon as any of them actually moves, regardless of which pointer
  /// moved it or by how far.
  bool _observeEnclosingViewports() {
    var complete = true;
    context.visitAncestorElements((element) {
      if (!complete) return false;
      final state = element is StatefulElement ? element.state : null;
      if (state is ScrollableState) {
        final position = state.position;
        if (!position.hasPixels) {
          complete = false;
          return false;
        }
        position.addListener(_cancelHoldForViewportMove);
        _viewportObservers.add(position);
        _viewportPixels.add(position.pixels);
      }
      return true;
    });
    return complete;
  }

  void _cancelHoldForViewportMove() => _endHold();

  /// Every animated frame of an active hold, re-derive the enclosing
  /// viewports and abandon the hold if they changed. Flutter can replace a
  /// scrollable's [ScrollPosition] without touching this control: for
  /// example a device-pixel-ratio change runs ScrollableState's
  /// didChangeDependencies, which recreates the position and absorbs the
  /// active drag into it, then disposes the old one — which no longer
  /// reports movement. didChangeDependencies does not fire here (Recall
  /// observes no dependency of the scrollable), so without this check the
  /// hold would stay armed on dead observers while the new position is
  /// dragged beneath the holding finger or by a second finger. The check is
  /// frame-locked to the hold's own ticker, so a replacement is caught on
  /// the hold's next tick — at most one frame after it happens, and never
  /// in the same frame when that frame's tick already ran before the build
  /// that replaced the position. The safe repair is to abandon rather than
  /// rebind: retrying a hold costs one press, an unintended recall is a
  /// sale.
  void _verifyEnclosingViewportsUnchanged() {
    if (_activePointer == null) return;
    var unchanged = true;
    var observed = 0;
    context.visitAncestorElements((element) {
      if (!unchanged) return false;
      final state = element is StatefulElement ? element.state : null;
      if (state is ScrollableState) {
        if (observed >= _viewportObservers.length ||
            !identical(state.position, _viewportObservers[observed]) ||
            !state.position.hasPixels ||
            state.position.pixels != _viewportPixels[observed]) {
          unchanged = false;
          return false;
        }
        observed++;
      }
      return true;
    });
    if (!unchanged || observed != _viewportObservers.length) {
      _endHold();
    }
  }

  void _endHold() {
    _detachViewportObservers();
    _activePointer = null;
    _downPosition = null;
    _hold.reset();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (widget.onSell == null || _activePointer != null) return;
    _activePointer = event.pointer;
    _downPosition = event.position;
    // Observe before arming: forward's from-value setter notifies listeners
    // even when the value does not change, which runs the frame check.
    if (!_observeEnclosingViewports()) {
      _endHold();
      return;
    }
    _hold.forward(from: 0);
  }

  /// A hold only counts while the finger stays on the control: sliding off
  /// abandons it, and re-entering does not resume it — only a fresh press
  /// can. A scroll drag also abandons it: the scroll recognizer claims the
  /// gesture without any raw pointer cancel, and the viewport then drags
  /// this control along beneath the pointer, defeating a bounds-only check.
  /// The recognizer can claim a drag once pointer travel passes hit slop, so
  /// cancel exactly there — small natural motion within slop still counts;
  /// viewport moves from other pointers or below slop are covered by the
  /// scroll-position observers instead.
  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    final down = _downPosition;
    if (down != null &&
        (event.position - down).distance >
            computeHitSlop(event.kind, _gestureSettings)) {
      _endHold();
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (box == null ||
        !box.paintBounds.contains(box.globalToLocal(event.position))) {
      _endHold();
    }
  }

  void _handlePointerEnd(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    _endHold();
  }

  /// A lift while the hold is still running is a short tap: the hold neither
  /// completed (which clears the pointer) nor was abandoned (which clears it
  /// too), so the pointer is still the active one.
  void _handlePointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _endHold();
    widget.onShortTap?.call();
  }

  @override
  void didUpdateWidget(covariant HoldToSalvage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onSell == null || oldWidget.refund != widget.refund) {
      _endHold();
    }
  }

  @override
  void dispose() {
    _detachViewportObservers();
    _hold.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.salvageDialogTitle),
        content: Text(context.l10n.salvageDialogBody(widget.refund)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.salvageRecall),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) widget.onSell?.call();
  }

  @override
  Widget build(BuildContext context) {
    final t = OrionUiTheme.of(context);
    final enabled = widget.onSell != null;
    return Semantics(
      key: const ValueKey('tower-sell-semantics'),
      button: true,
      enabled: enabled,
      label: context.l10n.salvageSemantics(widget.refund),
      hint: context.l10n.salvageHint,
      onTap: enabled ? _confirm : null,
      excludeSemantics: true,
      child: Tooltip(
        message: context.l10n.salvageTooltip(widget.refund),
        triggerMode: TooltipTriggerMode.manual,
        child: FocusableActionDetector(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                if (enabled) _confirm();
                return null;
              },
            ),
          },
          child: Listener(
            key: const ValueKey('tower-sell'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: _handlePointerDown,
            onPointerMove: _handlePointerMove,
            onPointerUp: _handlePointerUp,
            onPointerCancel: _handlePointerEnd,
            child: AnimatedBuilder(
              animation: _hold,
              builder: (context, _) => Container(
                constraints: BoxConstraints(
                  minHeight: widget.compact ? 56 : 54,
                  minWidth: widget.compact ? 64 : 0,
                ),
                width: widget.compact ? null : double.infinity,
                padding: widget.compact
                    ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
                    : EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: t.hullBlack.withValues(alpha: .88),
                  borderRadius: BorderRadius.circular(widget.compact ? 16 : 14),
                  border: Border.all(
                    width: 1.5,
                    color: enabled
                        ? t.dangerRed.withValues(alpha: .8)
                        : t.frameSteel.withValues(alpha: .7),
                  ),
                  boxShadow: [
                    BoxShadow(color: t.voidBlack, offset: const Offset(0, 3)),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: _hold.value,
                        child: ColoredBox(
                          color: t.dangerRed.withValues(alpha: .35),
                        ),
                      ),
                    ),
                    Center(
                      widthFactor: widget.compact ? 1 : null,
                      heightFactor: 1,
                      child: widget.compact
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.delete_outline,
                                  color: enabled ? t.dangerRed : t.textMuted,
                                  size: 20,
                                ),
                                Text(
                                  '+${widget.refund}',
                                  style: OrionTypography.readout(
                                    size: 11,
                                    color: t.creditGold,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.delete_outline,
                                  color: enabled ? t.dangerRed : t.textMuted,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: OrionText.micro(
                                    context.l10n.salvageHoldToRecall,
                                    color: t.dangerRed,
                                    size: 10,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '+${widget.refund}',
                                  style: OrionTypography.readout(
                                    size: 18,
                                    color: t.creditGold,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
