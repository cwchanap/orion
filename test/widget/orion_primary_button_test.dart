import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

Widget host({
  required VoidCallback? onPressed,
  OrionButtonVariant variant = OrionButtonVariant.primary,
  bool loading = false,
  bool disableAnimations = false,
  String label = 'Deploy',
  int? cost,
  String? subline,
  bool sublineScrip = false,
  bool sublineLabelStyle = false,
  String? semanticsLabel,
  bool liveRegion = false,
  bool bevelled = false,
  double? width,
  double textScale = 1,
  double height = 60,
  double horizontalPadding = 12,
  ThemeData? theme,
  IconData? icon = Icons.play_arrow,
}) {
  final button = OrionPrimaryButton(
    label: label,
    icon: icon,
    onPressed: onPressed,
    variant: variant,
    loading: loading,
    cost: cost,
    subline: subline,
    sublineScrip: sublineScrip,
    sublineLabelStyle: sublineLabelStyle,
    semanticsLabel: semanticsLabel,
    liveRegion: liveRegion,
    bevelled: bevelled,
    height: height,
    horizontalPadding: horizontalPadding,
  );
  return MaterialApp(
    theme: theme,
    home: MediaQuery(
      data: MediaQueryData(
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: Center(
          child: width == null ? button : SizedBox(width: width, child: button),
        ),
      ),
    ),
  );
}

Container buttonFrame(WidgetTester tester) {
  return tester
      .widgetList<Container>(
        find.descendant(
          of: find.byType(OrionPrimaryButton),
          matching: find.byType(Container),
        ),
      )
      .firstWhere((c) => c.decoration is BoxDecoration);
}

OrionInsetEdgePainter buttonEdgePainter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(OrionPrimaryButton),
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is OrionInsetEdgePainter,
      ),
    ),
  );
  return paint.foregroundPainter! as OrionInsetEdgePainter;
}

OutlinedBorder buttonShape(WidgetTester tester) {
  final button = tester.widget<TextButton>(find.byType(TextButton));
  return button.style!.shape!.resolve({})!;
}

void main() {
  test('three action variants exist', () {
    expect(OrionButtonVariant.values, [
      OrionButtonVariant.primary,
      OrionButtonVariant.secondary,
      OrionButtonVariant.danger,
    ]);
  });

  testWidgets('primary renders the amber ramp on its 5px lip', (t) async {
    await t.pumpWidget(host(onPressed: () {}));
    final decoration = buttonFrame(t).decoration! as BoxDecoration;
    expect(
      (decoration.gradient! as LinearGradient).colors,
      orionPrimaryFill.colors,
    );
    expect(
      decoration.boxShadow,
      contains(
        isA<BoxShadow>()
            .having((s) => s.color, 'color', orionPrimaryLip)
            .having((s) => s.offset, 'offset', const Offset(0, 5))
            .having((s) => s.blurRadius, 'blurRadius', 0),
      ),
    );
  });

  testWidgets('secondary renders the cyan ramp on its own lip', (t) async {
    await t.pumpWidget(
      host(onPressed: () {}, variant: OrionButtonVariant.secondary),
    );
    final decoration = buttonFrame(t).decoration! as BoxDecoration;
    expect(
      (decoration.gradient! as LinearGradient).colors,
      orionSecondaryFill.colors,
    );
    expect(
      decoration.boxShadow,
      contains(
        isA<BoxShadow>()
            .having((s) => s.color, 'color', orionSecondaryLip)
            .having((s) => s.offset, 'offset', const Offset(0, 5)),
      ),
    );
  });

  testWidgets('danger renders the destructive edge and lip', (t) async {
    await t.pumpWidget(
      host(onPressed: () {}, variant: OrionButtonVariant.danger),
    );
    final decoration = buttonFrame(t).decoration! as BoxDecoration;
    expect(
      (decoration.gradient! as LinearGradient).colors,
      orionDangerFill.colors,
    );
    final border = decoration.border! as Border;
    expect(border.top.color, orionDangerEdge);
    expect(
      decoration.boxShadow,
      contains(
        isA<BoxShadow>()
            .having((s) => s.color, 'color', orionDangerLip)
            .having((s) => s.offset, 'offset', const Offset(0, 4)),
      ),
    );
  });

  testWidgets('light action surfaces keep their dark labels crisp', (t) async {
    for (final variant in [
      OrionButtonVariant.primary,
      OrionButtonVariant.secondary,
    ]) {
      await t.pumpWidget(host(onPressed: () {}, variant: variant));
      final label = t.widget<Text>(find.text('Deploy'));
      expect(label.style!.shadows, isEmpty);
    }
  });

  testWidgets('danger paints its lit top edge inside the frame', (t) async {
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: OrionPrimaryButton(
              label: 'Purge',
              icon: Icons.delete,
              onPressed: () {},
              variant: OrionButtonVariant.danger,
            ),
          ),
        ),
      ),
    );
    late ByteData bytes;
    late int width;
    await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      width = image.width;
      bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      image.dispose();
    });
    int channel(int x, int y, int c) => bytes.getUint8((y * width + x) * 4 + c);
    final x = width ~/ 2;
    expect(
      channel(x, 3, 0) - channel(x, 6, 0),
      greaterThan(4),
      reason: 'the .danger top glint must land inside the 1.5px frame',
    );
  });

  testWidgets('fires onPressed', (t) async {
    var taps = 0;
    await t.pumpWidget(host(onPressed: () => taps++));
    await t.tap(find.byType(OrionPrimaryButton));
    expect(taps, 1);
  });

  testWidgets('press sinks the whole button onto a 1px lip', (t) async {
    await t.pumpWidget(host(onPressed: () {}));
    final center = t.getCenter(find.byType(OrionPrimaryButton));
    final gesture = await t.startGesture(center);
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));

    final frame = buttonFrame(t);
    expect(frame.transform!.getTranslation().y, 4);
    final decoration = frame.decoration! as BoxDecoration;
    expect(
      decoration.boxShadow,
      contains(
        isA<BoxShadow>()
            .having((s) => s.color, 'color', orionPrimaryLip)
            .having((s) => s.offset, 'offset', const Offset(0, 1)),
      ),
    );

    await gesture.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(buttonFrame(t).transform!.getTranslation().y, 0);
  });

  testWidgets('press snaps when animations are disabled', (t) async {
    await t.pumpWidget(host(onPressed: () {}, disableAnimations: true));
    final center = t.getCenter(find.byType(OrionPrimaryButton));
    final gesture = await t.startGesture(center);
    await t.pump();
    expect(buttonFrame(t).transform!.getTranslation().y, 4);
    await gesture.up();
    await t.pump();
    expect(buttonFrame(t).transform!.getTranslation().y, 0);
  });

  testWidgets('a keyboard press sinks the button and releasing fires it', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(host(onPressed: () => taps++));
    Focus.of(
      t.element(
        find.descendant(
          of: find.byType(TextButton),
          matching: find.byType(Icon),
        ),
      ),
    ).requestFocus();
    await t.pump();

    await t.sendKeyDownEvent(LogicalKeyboardKey.space);
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(
      buttonFrame(t).transform!.getTranslation().y,
      4,
      reason: 'a held keyboard press must sink the button like a pointer',
    );

    await t.sendKeyUpEvent(LogicalKeyboardKey.space);
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(buttonFrame(t).transform!.getTranslation().y, 0);
    expect(taps, 1);
  });

  testWidgets('a pointer that loses its gesture releases the pressed visual '
      'without firing', (t) async {
    var taps = 0;
    await t.pumpWidget(host(onPressed: () => taps++));
    final center = t.getCenter(find.byType(OrionPrimaryButton));
    final gesture = await t.startGesture(center);
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(buttonFrame(t).transform!.getTranslation().y, 4);

    await gesture.moveBy(const Offset(0, 80));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(
      buttonFrame(t).transform!.getTranslation().y,
      0,
      reason:
          'the tap is dead once the pointer leaves, so the press chrome must '
          'release while the pointer is still down',
    );

    await gesture.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(buttonFrame(t).transform!.getTranslation().y, 0);
    expect(taps, 0);
  });

  testWidgets('disabled renders the grayscale rule and cannot fire', (t) async {
    var taps = 0;
    await t.pumpWidget(host(onPressed: null));
    expect(
      find.descendant(
        of: find.byType(OrionPrimaryButton),
        matching: find.byType(ColorFiltered),
      ),
      findsOneWidget,
    );
    final decoration = buttonFrame(t).decoration! as BoxDecoration;
    expect(
      decoration.boxShadow,
      contains(
        isA<BoxShadow>()
            .having((s) => s.color, 'color', orionDisabledLip)
            .having((s) => s.offset, 'offset', const Offset(0, 5)),
      ),
    );
    expect(t.widget<TextButton>(find.byType(TextButton)).onPressed, isNull);
    await t.tap(find.byType(OrionPrimaryButton), warnIfMissed: false);
    expect(taps, 0);
  });

  testWidgets('loading shows the busy glyph and does not fire', (t) async {
    var taps = 0;
    await t.pumpWidget(host(onPressed: () => taps++, loading: true));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsNothing);
    expect(
      t.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
      reason: 'a loading action is in flight, not tappable',
    );
    await t.tap(find.byType(OrionPrimaryButton), warnIfMissed: false);
    expect(taps, 0);
  });

  testWidgets('keeps button semantics and a 48dp+ target', (t) async {
    await t.pumpWidget(host(onPressed: () {}));
    expect(
      find.descendant(
        of: find.byType(OrionPrimaryButton),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.enabled == true,
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('Deploy'), findsOneWidget);
    expect(
      t.getSize(find.byType(OrionPrimaryButton)).height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('requested height holds under compact desktop/web density', (
    t,
  ) async {
    for (final (height, floor) in [(54.0, 54.0), (48.0, 48.0)]) {
      await t.pumpWidget(
        host(
          onPressed: () {},
          height: height,
          theme: ThemeData(
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );
      expect(
        t.getSize(find.byType(OrionPrimaryButton)).height,
        greaterThanOrEqualTo(floor),
        reason: 'height=$height under compact density',
      );
    }
  });

  test('cost requires a complete spoken label', () {
    expect(
      () => OrionPrimaryButton(
        label: 'LEVEL UP',
        icon: Icons.play_arrow,
        onPressed: () {},
        cost: 340,
      ),
      throwsAssertionError,
    );
  });

  testWidgets('cost slot paints the label, Scrip icon and grouped amount', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        onPressed: () {},
        label: 'LEVEL UP',
        cost: 340,
        semanticsLabel: 'Level up for 340 Scrip',
      ),
    );
    expect(find.text('LEVEL UP'), findsOneWidget);
    expect(find.byIcon(Icons.payments_rounded), findsOneWidget);
    expect(find.text('340'), findsOneWidget);

    final handle = t.ensureSemantics();
    try {
      expect(find.bySemanticsLabel('Level up for 340 Scrip'), findsOneWidget);
      final data = t
          .getSemantics(find.byType(OrionPrimaryButton))
          .getSemanticsData();
      expect(data.label, 'Level up for 340 Scrip');
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isEnabled, ui.Tristate.isTrue);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('cost slot groups thousands', (t) async {
    await t.pumpWidget(
      host(
        onPressed: () {},
        label: 'LEVEL UP',
        cost: 1340,
        semanticsLabel: 'Level up for 1,340 Scrip',
      ),
    );
    expect(find.text('1,340'), findsOneWidget);
  });

  testWidgets('liveRegion exposes a live region on the button node', (t) async {
    await t.pumpWidget(
      host(onPressed: () {}, label: 'SAVING…', liveRegion: true),
    );
    final handle = t.ensureSemantics();
    try {
      final data = t
          .getSemantics(find.byType(OrionPrimaryButton))
          .getSemanticsData();
      expect(data.flagsCollection.isLiveRegion, isTrue);
      expect(data.label, 'SAVING…');
    } finally {
      handle.dispose();
    }
  });

  testWidgets('liveRegion announces the supplied cost label', (t) async {
    await t.pumpWidget(
      host(
        onPressed: () {},
        label: 'LEVEL UP',
        cost: 1340,
        semanticsLabel: 'Level up for 1,340 Scrip',
        liveRegion: true,
      ),
    );
    final handle = t.ensureSemantics();
    try {
      final data = t
          .getSemantics(find.byType(OrionPrimaryButton))
          .getSemanticsData();
      expect(data.flagsCollection.isLiveRegion, isTrue);
      expect(data.label, 'Level up for 1,340 Scrip');
    } finally {
      handle.dispose();
    }
  });

  testWidgets('plain labels wrap at large text instead of shrinking', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        onPressed: () {},
        label: 'RETURN TO ROUTES',
        width: 180,
        textScale: 2,
      ),
    );

    expect(t.takeException(), isNull);
    final label = find.text('RETURN TO ROUTES');
    expect(label, findsOneWidget);
    expect(
      t.widget<Text>(label).textAlign,
      TextAlign.center,
      reason: 'plain labels keep the button copy centered in their slot',
    );
    expect(
      find.ancestor(of: label, matching: find.byType(FittedBox)),
      findsNothing,
      reason: 'a cost-free action must keep its full text size and wrap',
    );
    expect(
      t.getSize(find.byType(OrionPrimaryButton)).height,
      greaterThan(60),
      reason: 'the wrapped label must grow the button rather than scale down',
    );
  });

  testWidgets('cost labels keep one scaled line at large text', (t) async {
    await t.pumpWidget(
      host(
        onPressed: () {},
        label: 'LEVEL UP',
        cost: 1340,
        semanticsLabel: 'Level up for 1,340 Scrip',
        width: 320,
        textScale: 2,
      ),
    );

    expect(t.takeException(), isNull);
    expect(
      find.ancestor(
        of: find.text('LEVEL UP'),
        matching: find.byType(FittedBox),
      ),
      findsOneWidget,
      reason: 'the price row stays one line so its cost cannot wrap away',
    );
    expect(t.getSize(find.byType(OrionPrimaryButton)).height, 60);
  });

  testWidgets('cost semantics keep focus state, focus action and keyboard '
      'activation', (t) async {
    var taps = 0;
    await t.pumpWidget(
      host(
        onPressed: () => taps++,
        label: 'LEVEL UP',
        cost: 340,
        semanticsLabel: 'Level up for 340 Scrip',
      ),
    );
    final handle = t.ensureSemantics();
    try {
      const spokenLabel = 'Level up for 340 Scrip';
      var data = t
          .getSemantics(find.bySemanticsLabel(spokenLabel))
          .getSemanticsData();
      expect(data.label, spokenLabel);
      expect(
        data.flagsCollection.isFocused,
        ui.Tristate.isFalse,
        reason: 'the merged button node must remain focusable',
      );
      expect(
        data.hasAction(SemanticsAction.focus),
        isTrue,
        reason: 'screen readers must be able to move input focus here',
      );

      t.semantics.performAction(
        find.semantics.byLabel(spokenLabel),
        SemanticsAction.focus,
      );
      await t.pump();
      await t.pump();
      data = t
          .getSemantics(find.bySemanticsLabel(spokenLabel))
          .getSemanticsData();
      expect(data.flagsCollection.isFocused, ui.Tristate.isTrue);

      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(taps, 1);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('disabled ink clears 4.5:1 over the filtered ramps', (t) async {
    const brightness = .85;
    const red = .2126;
    const green = .7152;
    const blue = .0722;
    final expectedFilter = ColorFilter.matrix([
      red * brightness,
      green * brightness,
      blue * brightness,
      0,
      0,
      red * brightness,
      green * brightness,
      blue * brightness,
      0,
      0,
      red * brightness,
      green * brightness,
      blue * brightness,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]);

    ui.Color filtered(Color color) {
      final channel =
          ((red * color.r * 255 +
                      green * color.g * 255 +
                      blue * color.b * 255) *
                  brightness)
              .round();
      return ui.Color.fromARGB(255, channel, channel, channel);
    }

    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final lighter = la > lb ? la : lb;
      final darker = la > lb ? lb : la;
      return (lighter + .05) / (darker + .05);
    }

    for (final (variant, ink, fill) in [
      (OrionButtonVariant.primary, orionPrimaryInk, orionPrimaryFill),
      (OrionButtonVariant.secondary, orionSecondaryInk, orionSecondaryFill),
      (OrionButtonVariant.danger, orionDangerInk, orionDangerFill),
    ]) {
      await t.pumpWidget(host(onPressed: null, variant: variant));
      final colorFiltered = t.widget<ColorFiltered>(
        find.descendant(
          of: find.byType(OrionPrimaryButton),
          matching: find.byType(ColorFiltered),
        ),
      );
      expect(
        colorFiltered.colorFilter,
        expectedFilter,
        reason: '${variant.name} disabled filter brightness',
      );
      for (final stop in fill.colors) {
        expect(
          contrast(filtered(ink), filtered(stop)),
          greaterThanOrEqualTo(4.5),
          reason: '${variant.name} ink over filtered ramp stop $stop',
        );
      }
    }
  });

  testWidgets('cost button fits 320 px at 2x text and with Japanese', (
    t,
  ) async {
    for (final (label, scale) in [
      ('LEVEL UP', 2.0),
      ('レベルアップ', 1.0),
      ('レベルアップ', 2.0),
    ]) {
      await t.pumpWidget(
        host(
          onPressed: () {},
          label: label,
          cost: 1340,
          semanticsLabel: 'Level up for 1,340 Scrip',
          width: 320,
          textScale: scale,
        ),
      );
      expect(t.takeException(), isNull, reason: '$label at ${scale}x');
      expect(
        t.getSize(find.byType(OrionPrimaryButton)).height,
        greaterThanOrEqualTo(48),
        reason: '$label at ${scale}x',
      );
    }
  });

  testWidgets('bevelled cut corners do not fire onPressed; centre does', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(
      host(
        onPressed: () => taps++,
        label: 'LEVEL UP',
        cost: 340,
        semanticsLabel: 'Level up for 340 Scrip',
        bevelled: true,
        width: 320,
      ),
    );
    final button = find.byType(OrionPrimaryButton);
    final rect = t.getRect(button);
    // The corner is inside the rectangular hit area but outside the radius-14
    // bevel path (the cut runs from (0, 14) to (14, 0)).
    final corner = rect.topLeft + const Offset(2, 2);
    expect(rect.contains(corner), isTrue);
    await t.tapAt(corner);
    await t.pumpAndSettle();
    expect(taps, 0, reason: 'a tap on the bevel cut must not fire');

    await t.tap(button);
    await t.pumpAndSettle();
    expect(taps, 1, reason: 'the centre still fires exactly once');
  });

  testWidgets('no cost keeps the default rounded button and size', (t) async {
    await t.pumpWidget(host(onPressed: () {}, label: 'Deploy'));
    expect(find.text('Deploy'), findsOneWidget);
    expect(find.byIcon(Icons.payments_rounded), findsNothing);
    final borderRadius = BorderRadius.circular(14);
    final decoration = buttonFrame(t).decoration! as BoxDecoration;
    expect(decoration.borderRadius, borderRadius);
    expect(
      (decoration.gradient! as LinearGradient).colors,
      orionPrimaryFill.colors,
    );
    expect(buttonEdgePainter(t).shape, isNull);
    expect(buttonShape(t), RoundedRectangleBorder(borderRadius: borderRadius));
    expect(
      find.descendant(
        of: find.byType(OrionPrimaryButton),
        matching: find.byType(ClipPath),
      ),
      findsNothing,
      reason: 'the rounded path does not add a bevel hit clip',
    );
    expect(t.getSize(find.byType(OrionPrimaryButton)).height, 60);
  });

  testWidgets(
    'bevelled uses one BeveledRectangleBorder for frame, clip and shape',
    (t) async {
      const expectedShape = BeveledRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      );
      for (final gated in [false, true]) {
        await t.pumpWidget(
          host(
            onPressed: gated ? null : () {},
            label: gated ? 'MAX LEVEL REACHED' : 'LEVEL UP',
            cost: gated ? null : 340,
            semanticsLabel: gated ? null : 'Level up for 340 Scrip',
            bevelled: true,
          ),
        );
        final frame = t.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(OrionPrimaryButton),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final decoration = frame.decoration! as ShapeDecoration;
        expect(decoration.shape, expectedShape, reason: 'gated=$gated');
        expect(
          (decoration.gradient! as LinearGradient).colors,
          orionPrimaryFill.colors,
          reason: 'gated=$gated',
        );

        final painter = buttonEdgePainter(t);
        final shape = buttonShape(t);
        final material = t.widget<Material>(
          find
              .descendant(
                of: find.byType(TextButton),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(painter.shape, expectedShape, reason: 'gated=$gated');
        expect(shape, expectedShape, reason: 'gated=$gated');
        expect(material.shape, expectedShape, reason: 'gated=$gated');
        expect(painter.shape, same(decoration.shape), reason: 'gated=$gated');

        // The interaction surface is clipped to the bevel so cut-corner taps
        // cannot fall through to ButtonStyleButton's centre-hit retry.
        final clip = t.widget<ClipPath>(
          find.descendant(
            of: find.byType(OrionPrimaryButton),
            matching: find.byType(ClipPath),
          ),
        );
        expect(clip.clipper, isA<ShapeBorderClipper>(), reason: 'gated=$gated');
        expect(
          (clip.clipper! as ShapeBorderClipper).shape,
          expectedShape,
          reason: 'gated=$gated',
        );
        // The shadows stay on the outer frame, outside the hit clip.
        expect(
          decoration.shadows,
          contains(
            isA<BoxShadow>().having(
              (s) => s.offset,
              'offset',
              const Offset(0, 5),
            ),
          ),
          reason: 'gated=$gated',
        );

        // Record the real button painter's canvas clip and compare it with
        // the expected radius-14 bevel path deflated by the painter's inset.
        const probe = Size(80, 48);
        final canvas = _RecordingCanvas();
        painter.paint(canvas, probe);
        expect(canvas.clippedRRect, isNull, reason: 'gated=$gated');
        expect(canvas.clippedPath, isNotNull, reason: 'gated=$gated');
        expect(painter.inset, 0, reason: 'primary has no edge inset');
        expectSamePath(
          canvas.clippedPath!,
          expectedShape.getOuterPath(
            (Offset.zero & probe).deflate(painter.inset),
          ),
        );
      }
    },
  );

  testWidgets('a bordered bevel paints its edge on the frame only', (t) async {
    await t.pumpWidget(
      host(
        onPressed: () {},
        variant: OrionButtonVariant.danger,
        bevelled: true,
      ),
    );
    expect((buttonShape(t) as BeveledRectangleBorder).side, BorderSide.none);
  });

  testWidgets('gating and labelling keep the same inner button', (t) async {
    await t.pumpWidget(host(onPressed: () {}));
    final state = t.state(find.bySubtype<TextButton>());
    await t.pumpWidget(host(onPressed: null, liveRegion: true));
    expect(t.state(find.bySubtype<TextButton>()), same(state));
    await t.pumpWidget(host(onPressed: null));
    expect(t.state(find.bySubtype<TextButton>()), same(state));
  });

  test('bevel clip deflates the shape path by its inset', () {
    const probe = Size(80, 48);
    const inset = 4.0;
    const shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    );
    final canvas = _RecordingCanvas();
    OrionInsetEdgePainter(
      borderRadius: BorderRadius.circular(14),
      shape: shape,
      inset: inset,
      topColor: const Color(0xFF000000),
      topWidth: 20,
    ).paint(canvas, probe);
    expect(canvas.clippedRRect, isNull);
    final clipped = canvas.clippedPath!;
    expectSamePath(
      clipped,
      shape.getOuterPath((Offset.zero & probe).deflate(inset)),
    );
    // (16, 10) is inside the radius-14 path deflated by 4 (x + y = 22) but
    // outside a radius-20 path (x + y = 28). (6, 10) is outside the deflated
    // path but inside an undeflated radius-14 path (x + y = 14).
    expect(clipped.contains(const Offset(16, 10)), isTrue);
    expect(clipped.contains(const Offset(6, 10)), isFalse);
  });

  group('second line', () {
    const scripIcon = Icons.payments_rounded;

    testWidgets('a button without an icon renders and fires', (t) async {
      var taps = 0;
      await t.pumpWidget(host(onPressed: () => taps++, icon: null));
      expect(
        find.descendant(
          of: find.byType(OrionPrimaryButton),
          matching: find.byType(Icon),
        ),
        findsNothing,
        reason: 'an icon-free action draws no leading glyph',
      );
      await t.tap(find.byType(OrionPrimaryButton));
      expect(taps, 1);
    });

    testWidgets('sits under the label with its Scrip icon', (t) async {
      await t.pumpWidget(
        host(
          onPressed: () {},
          label: 'FIRE 10',
          subline: '1,000',
          sublineScrip: true,
          icon: null,
          semanticsLabel: 'Fire 10 for 1,000 Scrip',
          width: 240,
        ),
      );
      expect(find.text('FIRE 10'), findsOneWidget);
      expect(find.text('1,000'), findsOneWidget);
      expect(find.byIcon(scripIcon), findsOneWidget);
      final labelY = t.getCenter(find.text('FIRE 10')).dy;
      expect(
        t.getCenter(find.text('1,000')).dy,
        greaterThan(labelY),
        reason: 'the label sits above the second line',
      );
      expect(
        t.getCenter(find.byIcon(scripIcon)).dy,
        greaterThan(labelY),
        reason: 'the Scrip icon rides on the second line',
      );
    });

    testWidgets('sublineLabelStyle paints the price line in the 13px label '
        'style; the default stays the 11px reason style', (t) async {
      await t.pumpWidget(
        host(
          onPressed: () {},
          label: 'FIRE 10',
          subline: '1,000',
          sublineLabelStyle: true,
          semanticsLabel: 'Fire 10 · 1,000',
          width: 240,
        ),
      );
      final priceStyle = t
          .renderObject<RenderParagraph>(find.text('1,000'))
          .text
          .style!;
      expect(priceStyle.fontSize, 13, reason: 'the price line at 13px');
      expect(
        priceStyle.letterSpacing,
        closeTo(1.3, 0.01),
        reason: 'the label style keeps its tracking',
      );

      // The default subline stays the 11px prose style for reasons.
      await t.pumpWidget(
        host(
          onPressed: null,
          subline: 'NEEDS 1,000 SCRIP',
          semanticsLabel: 'Fire 10, needs 1,000 Scrip',
          width: 240,
        ),
      );
      final reasonStyle = t
          .renderObject<RenderParagraph>(find.text('NEEDS 1,000 SCRIP'))
          .text
          .style!;
      expect(reasonStyle.fontSize, 11, reason: 'the reason stays at 11px');
    });

    testWidgets('draws without the Scrip icon when not asked', (t) async {
      await t.pumpWidget(
        host(
          onPressed: null,
          subline: 'NEEDS 1,000 SCRIP',
          semanticsLabel: 'Fire 10, needs 1,000 Scrip',
        ),
      );
      expect(find.text('NEEDS 1,000 SCRIP'), findsOneWidget);
      expect(find.byIcon(scripIcon), findsNothing);
    });

    testWidgets('loading swaps the Scrip icon for the spinner on that line', (
      t,
    ) async {
      await t.pumpWidget(
        host(
          onPressed: null,
          subline: 'SAVING…',
          sublineScrip: true,
          loading: true,
          icon: null,
          semanticsLabel: 'Fire 10, saving',
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(scripIcon), findsNothing);
      expect(find.text('SAVING…'), findsOneWidget);
    });

    testWidgets('speaks only the whole semanticsLabel', (t) async {
      await t.pumpWidget(
        host(
          onPressed: () {},
          label: 'FIRE 10',
          subline: '1,000',
          sublineScrip: true,
          semanticsLabel: 'Fire 10 for 1,000 Scrip',
        ),
      );
      final handle = t.ensureSemantics();
      try {
        final data = t
            .getSemantics(find.byType(OrionPrimaryButton))
            .getSemanticsData();
        expect(data.label, 'Fire 10 for 1,000 Scrip');
        expect(data.flagsCollection.isButton, isTrue);
        expect(
          find.bySemanticsLabel('1,000'),
          findsNothing,
          reason:
              'the button excludes its children, so the second line is '
              'not spoken separately',
        );
      } finally {
        handle.dispose();
      }
    });

    test('rejects a second line beside the inline cost', () {
      expect(
        () => OrionPrimaryButton(
          label: 'LEVEL UP',
          icon: Icons.play_arrow,
          onPressed: () {},
          cost: 340,
          subline: '1,000',
          semanticsLabel: 'Level up for 340 Scrip',
        ),
        throwsAssertionError,
      );
    });

    test('rejects a second line without a semanticsLabel', () {
      expect(
        () => OrionPrimaryButton(
          label: 'FIRE 10',
          icon: Icons.play_arrow,
          onPressed: () {},
          subline: '1,000',
        ),
        throwsAssertionError,
      );
    });

    testWidgets('a long second line wraps at 3x text', (t) async {
      const reason = 'NEEDS 1,000 MORE SCRIP TO FIRE THIS PACK';
      await t.pumpWidget(
        host(
          onPressed: null,
          label: 'FIRE 10',
          subline: reason,
          semanticsLabel: 'Fire 10, needs 1,000 more Scrip',
          width: 200,
          textScale: 3,
        ),
      );
      expect(t.takeException(), isNull);
      final paragraph = t.renderObject<RenderParagraph>(find.text(reason));
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: reason.length),
          )
          .map((box) => box.top.round())
          .toSet();
      expect(
        lines.length,
        greaterThan(1),
        reason: 'the second line wraps instead of overflowing',
      );
      expect(
        t.getSize(find.byType(OrionPrimaryButton)).height,
        greaterThan(60),
        reason: 'the wrapped line grows the button',
      );
    });

    testWidgets('horizontalPadding shrinks the side inset to the packs\' 8px', (
      t,
    ) async {
      await t.pumpWidget(
        host(
          onPressed: () {},
          label: 'FIRE 10',
          subline: '1,000 Scrip',
          semanticsLabel: 'FIRE 10 · 1,000',
          width: 200,
          horizontalPadding: 8,
        ),
      );
      final padding =
          t
                  .widget<TextButton>(find.byType(TextButton))
                  .style!
                  .padding!
                  .resolve({})
              as EdgeInsets;
      expect(padding.left, 8);
      expect(padding.right, 8);

      // The default keeps Material's own accessibility taper untouched.
      await t.pumpWidget(host(onPressed: () {}));
      expect(
        t.widget<TextButton>(find.byType(TextButton)).style!.padding,
        isNull,
      );
    });

    test('the subline icon slot and scaled inset are the numbers the fire '
        'screen measures against', () {
      // flare_view subtracts these from the inner width when measuring
      // the packs' second lines; they must stay in step with what the
      // button paints (a 16px Scrip icon or spinner plus its 4px gap,
      // and Material's padding taper).
      expect(OrionPrimaryButton.sublineIconSize, 16.0);
      expect(OrionPrimaryButton.sublineIconGap, 4.0);
      expect(OrionPrimaryButton.sublineIconSlot, 20.0);
      expect(
        OrionPrimaryButton.scaledHorizontalInset(8, TextScaler.noScaling),
        8.0,
      );
      expect(
        OrionPrimaryButton.scaledHorizontalInset(8, const TextScaler.linear(2)),
        closeTo(16 / 3, 0.001),
      );
      expect(
        OrionPrimaryButton.scaledHorizontalInset(8, const TextScaler.linear(3)),
        closeTo(8 / 3, 0.001),
      );
    });
  });
}

class _RecordingCanvas implements Canvas {
  Path? clippedPath;
  RRect? clippedRRect;

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) {
    clippedPath = path;
  }

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) {
    clippedRRect = rrect;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void expectSamePath(Path actual, Path expected) {
  for (final (a, b) in [(actual, expected), (expected, actual)]) {
    final difference = Path.combine(PathOperation.difference, a, b);
    expect(
      difference.computeMetrics().isEmpty,
      isTrue,
      reason: '$actual must match $expected',
    );
  }
}
