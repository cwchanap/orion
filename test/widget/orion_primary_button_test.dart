import 'dart:ui' as ui;

import 'package:flutter/material.dart';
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
  String? semanticsLabel,
  bool liveRegion = false,
  bool bevelled = false,
  double? width,
  double textScale = 1,
}) {
  final button = OrionPrimaryButton(
    label: label,
    icon: Icons.play_arrow,
    onPressed: onPressed,
    variant: variant,
    loading: loading,
    cost: cost,
    semanticsLabel: semanticsLabel,
    liveRegion: liveRegion,
    bevelled: bevelled,
  );
  return MaterialApp(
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
    await t.pumpWidget(host(onPressed: () {}, label: 'LEVEL UP', cost: 1340));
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

  testWidgets('liveRegion without semanticsLabel keeps the cost in the label', (
    t,
  ) async {
    await t.pumpWidget(
      host(onPressed: () {}, label: 'LEVEL UP', cost: 1340, liveRegion: true),
    );
    final handle = t.ensureSemantics();
    try {
      final data = t
          .getSemantics(find.byType(OrionPrimaryButton))
          .getSemanticsData();
      expect(data.flagsCollection.isLiveRegion, isTrue);
      expect(data.label, 'LEVEL UP 1,340');
    } finally {
      handle.dispose();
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
        expect(shape, same(decoration.shape), reason: 'gated=$gated');

        // Paint the real button's painter and verify the bevel clip is
        // applied: the top-left corner pixel is outside the bevel line
        // (x + y = 14) but inside a rounded or rectangular clip, while the
        // top band at the center is painted inside the clip.
        late ByteData pixels;
        await t.runAsync(() async {
          const probe = Size(80, 48);
          final recorder = ui.PictureRecorder();
          painter.paint(Canvas(recorder), probe);
          final image = await recorder.endRecording().toImage(80, 48);
          pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          image.dispose();
        });
        int alphaAt(int x, int y) => pixels.getUint8((y * 80 + x) * 4 + 3);
        expect(
          alphaAt(10, 0),
          0,
          reason: 'bevel clip must cut the corner (gated=$gated)',
        );
        expect(
          alphaAt(40, 0),
          greaterThan(0),
          reason: 'top band must paint inside the bevel clip (gated=$gated)',
        );
      }
    },
  );
}
