import 'package:material_ui/material_ui.dart';
import '../util/format.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

enum OrionButtonVariant { primary, secondary, danger }

typedef _VariantSpec = ({
  Gradient fill,
  Color? edge,
  Color lip,
  double lipHeight,
  Color ink,
  Color? glow,
  double glowBlur,
  Color? glint,
  Color? shade,
});

/// The export's solid cyan action, shared by full-screen scene actions.
class OrionPrimaryButton extends StatefulWidget {
  const OrionPrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.variant = OrionButtonVariant.primary,
    this.loading = false,
    this.height = 60,
    this.labelSize = 13,
    this.cost,
    this.semanticsLabel,
    this.liveRegion = false,
    this.bevelled = false,
  }) : assert(
         cost == null || semanticsLabel != null,
         'cost requires semanticsLabel so the spoken price can be localized',
       );

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final OrionButtonVariant variant;

  final bool loading;

  final double height;
  final double labelSize;

  /// When set, the label is followed by a divider, the Scrip icon and the
  /// grouped amount. A complete localized [semanticsLabel] is required so
  /// the spoken price is not assembled in code order.
  final int? cost;

  /// Replaces the button's spoken label when set.
  final String? semanticsLabel;

  /// Announces the button's node as a live region.
  final bool liveRegion;

  /// Uses a [BeveledRectangleBorder] for the frame, inset-edge clip and
  /// button shape. Independent of [cost].
  final bool bevelled;

  @override
  State<OrionPrimaryButton> createState() => _OrionPrimaryButtonState();
}

class _OrionPrimaryButtonState extends State<OrionPrimaryButton> {
  var _pressed = false;
  var _focused = false;

  final _statesController = WidgetStatesController();
  final _focusNode = FocusNode();
  // Lets the frame move between the disabled filter and Semantics wrappers
  // without remounting the button.
  final _frameKey = GlobalKey();

  static const _radius = 14.0;
  static const _disabledBrightness = .85;

  // The kit's grayscale stays, but .55 put dark ink below WCAG 4.5:1 over
  // the ramps' darkest stops; .85 keeps disabled readable without recoloring.
  static const _disabledFilter = ColorFilter.matrix([
    .2126 * _disabledBrightness,
    .7152 * _disabledBrightness,
    .0722 * _disabledBrightness,
    0,
    0,
    .2126 * _disabledBrightness,
    .7152 * _disabledBrightness,
    .0722 * _disabledBrightness,
    0,
    0,
    .2126 * _disabledBrightness,
    .7152 * _disabledBrightness,
    .0722 * _disabledBrightness,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  void initState() {
    super.initState();
    _statesController.addListener(_syncPressed);
    _focusNode.addListener(_syncFocused);
  }

  @override
  void dispose() {
    _statesController.removeListener(_syncPressed);
    _statesController.dispose();
    _focusNode.removeListener(_syncFocused);
    _focusNode.dispose();
    super.dispose();
  }

  void _syncPressed() {
    final pressed = _statesController.value.contains(WidgetState.pressed);
    if (pressed != _pressed) {
      setState(() => _pressed = pressed);
    }
  }

  void _syncFocused() {
    final focused = _focusNode.hasPrimaryFocus;
    if (focused != _focused) {
      setState(() => _focused = focused);
    }
  }

  _VariantSpec _spec() => switch (widget.variant) {
    OrionButtonVariant.primary => (
      fill: orionPrimaryFill,
      edge: null,
      lip: orionPrimaryLip,
      lipHeight: 5,
      ink: orionPrimaryInk,
      glow: orionPrimaryGlow,
      glowBlur: 24,
      glint: orionPrimaryGlint,
      shade: orionPrimaryShade,
    ),
    OrionButtonVariant.secondary => (
      fill: orionSecondaryFill,
      edge: null,
      lip: orionSecondaryLip,
      lipHeight: 5,
      ink: orionSecondaryInk,
      glow: orionSecondaryGlow,
      glowBlur: 22,
      glint: orionSecondaryGlint,
      shade: null,
    ),
    OrionButtonVariant.danger => (
      fill: orionDangerFill,
      edge: orionDangerEdge,
      lip: orionDangerLip,
      lipHeight: 4,
      ink: orionDangerInk,
      glow: null,
      glowBlur: 0,
      glint: orionDangerGlint,
      shade: null,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final spec = _spec();
    final enabled = widget.onPressed != null && !widget.loading;
    final cost = widget.cost;
    final borderRadius = BorderRadius.circular(_radius);
    final bevelShape = widget.bevelled
        ? BeveledRectangleBorder(
            borderRadius: borderRadius,
            side: spec.edge == null
                ? BorderSide.none
                : BorderSide(color: spec.edge!, width: 1.5),
          )
        : null;
    final pressed = enabled && _pressed;
    final sink = pressed ? 4.0 : 0.0;
    final lipHeight = enabled ? (pressed ? 1.0 : spec.lipHeight) : 5.0;
    final lipColor = enabled ? spec.lip : orionDisabledLip;
    final shadows = [
      BoxShadow(color: lipColor, offset: Offset(0, lipHeight)),
      if (enabled && !pressed && spec.glow != null)
        BoxShadow(
          color: spec.glow!,
          offset: const Offset(0, 10),
          blurRadius: spec.glowBlur,
        ),
    ];
    final labelStyle =
        OrionTypography.microLabel(
          size: widget.labelSize,
          color: spec.ink,
        ).copyWith(
          shadows: widget.variant == OrionButtonVariant.danger
              ? null
              : const [],
        );
    final button = TextButton.icon(
      onPressed: enabled ? widget.onPressed : null,
      focusNode: _focusNode,
      statesController: _statesController,
      style: TextButton.styleFrom(
        minimumSize: Size.fromHeight(widget.height),
        // Keep the requested height and 48 dp tap floor on desktop/web,
        // where ThemeData defaults to compact density and shrinkWrap.
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
        foregroundColor: spec.ink,
        disabledForegroundColor: spec.ink,
        // The frame already paints the edge.
        shape:
            bevelShape?.copyWith(side: BorderSide.none) ??
            RoundedRectangleBorder(borderRadius: borderRadius),
      ),
      icon: widget.loading
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: spec.ink,
              ),
            )
          : Icon(widget.icon, size: 24),
      label: cost == null
          ? Text(widget.label, textAlign: TextAlign.center, style: labelStyle)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.label, style: labelStyle),
                  const SizedBox(width: 8),
                  Container(
                    width: 1,
                    height: 16,
                    color: spec.ink.withValues(alpha: .4),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.payments_rounded, size: 16, color: spec.ink),
                  const SizedBox(width: 4),
                  Text(grouped(cost), style: labelStyle),
                ],
              ),
            ),
    );
    // ButtonStyleButton retries a missed child hit at its centre, so a
    // bevel's cut corners would still fire unless the hit surface itself is
    // clipped to the bevel. The frame's lip and glow paint outside this clip.
    final interaction = bevelShape == null
        ? button
        : ClipPath(
            clipper: ShapeBorderClipper(
              shape: bevelShape,
              textDirection: Directionality.maybeOf(context),
            ),
            child: button,
          );
    Widget frame = AnimatedContainer(
      key: _frameKey,
      duration: orionMotionDuration(context, orionPressDuration),
      transform: Matrix4.translationValues(0, sink, 0),
      transformAlignment: Alignment.center,
      decoration: bevelShape != null
          ? ShapeDecoration(
              shape: bevelShape,
              gradient: spec.fill,
              shadows: shadows,
            )
          : BoxDecoration(
              borderRadius: borderRadius,
              gradient: spec.fill,
              border: spec.edge == null
                  ? null
                  : Border.fromBorderSide(
                      BorderSide(color: spec.edge!, width: 1.5),
                    ),
              boxShadow: shadows,
            ),
      child: CustomPaint(
        foregroundPainter: OrionInsetEdgePainter(
          borderRadius: borderRadius,
          shape: bevelShape,
          inset: spec.edge == null ? 0 : 1.5,
          topColor: spec.glint,
          topWidth: spec.glint == null ? 0 : 1.5,
          bottomColor: pressed && spec.shade == orionPrimaryShade
              ? orionPrimaryShadePressed
              : spec.shade,
          bottomWidth: spec.shade == null ? 0 : (pressed ? 4 : 2),
        ),
        child: interaction,
      ),
    );
    if (!enabled) {
      frame = ColorFiltered(colorFilter: _disabledFilter, child: frame);
    }
    if (widget.semanticsLabel == null && !widget.liveRegion) {
      return frame;
    }
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      focusable: enabled,
      focused: enabled ? _focused : null,
      label: widget.semanticsLabel ?? widget.label,
      liveRegion: widget.liveRegion,
      onTap: enabled ? widget.onPressed : null,
      onFocus: enabled ? _focusNode.requestFocus : null,
      excludeSemantics: true,
      child: frame,
    );
  }
}
