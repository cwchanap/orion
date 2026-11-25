import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, computeHitSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

class HoldToSalvage extends StatefulWidget {
  const HoldToSalvage({
    super.key,
    required this.refund,
    required this.onSell,
    this.compact = false,
  });
  final int refund;
  final VoidCallback? onSell;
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
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _activePointer = null;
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
  }

  void _endHold() {
    _activePointer = null;
    _downPosition = null;
    _hold.reset();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (widget.onSell == null || _activePointer != null) return;
    _activePointer = event.pointer;
    _downPosition = event.position;
    _hold.forward(from: 0);
  }

  /// A hold only counts while the finger stays on the control: sliding off
  /// abandons it, and re-entering does not resume it — only a fresh press can.
  /// A scroll drag also abandons it: the scroll recognizer claims the gesture
  /// without any raw pointer cancel, and the viewport then drags this control
  /// along beneath the pointer, defeating a bounds-only check. It can only
  /// claim the gesture once pointer travel passes the same hit slop, so
  /// cancel exactly there — small natural motion within slop still counts,
  /// and every pointer kind uses the recognizer's own threshold.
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

  @override
  void didUpdateWidget(covariant HoldToSalvage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onSell == null || oldWidget.refund != widget.refund) {
      _endHold();
    }
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Recall member?'),
        content: Text('Recover ${widget.refund} gold.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Recall'),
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
      label: 'Recall for ${widget.refund}',
      hint: 'Hold to recall, or activate to confirm',
      onTap: enabled ? _confirm : null,
      excludeSemantics: true,
      child: Tooltip(
        message: 'Hold to recall +${widget.refund}',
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
            onPointerUp: _handlePointerEnd,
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
                                    'HOLD TO RECALL',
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
