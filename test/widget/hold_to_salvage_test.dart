import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/hold_to_salvage.dart';

void main() {
  testWidgets('reduced motion does not shorten salvage confirmation', (
    tester,
  ) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HoldToSalvage(refund: 35, onSell: () => sells++)),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('tower-sell'))),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    expect(
      sells,
      0,
      reason: 'A 250 ms press must not satisfy an 800 ms salvage hold.',
    );
  });
  testWidgets(
    'short press and cancelled hold never sell; complete hold sells once',
    (tester) async {
      var sells = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HoldToSalvage(refund: 35, onSell: () => sells++),
          ),
        ),
      );
      final target = find.byKey(const ValueKey('tower-sell'));
      await tester.tap(target);
      await tester.pump();
      expect(sells, 0);
      final cancelled = await tester.startGesture(tester.getCenter(target));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 400));
      await cancelled.cancel();
      await tester.pump(const Duration(seconds: 1));
      expect(sells, 0);
      final held = await tester.startGesture(tester.getCenter(target));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 900));
      expect(sells, 1);
      await tester.pump(const Duration(seconds: 2));
      await held.up();
      expect(sells, 1);
    },
  );

  testWidgets('a short tap reports onShortTap; a finished or abandoned hold '
      'does not', (tester) async {
    var sells = 0;
    var shortTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HoldToSalvage(
            refund: 35,
            onSell: () => sells++,
            onShortTap: () => shortTaps++,
          ),
        ),
      ),
    );
    final target = find.byKey(const ValueKey('tower-sell'));

    await tester.tap(target);
    await tester.pump();
    expect((sells, shortTaps), (0, 1), reason: 'a quick tap says "hold"');

    final cancelled = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 400));
    await cancelled.cancel();
    await tester.pump();
    expect(
      (sells, shortTaps),
      (0, 1),
      reason: 'a cancelled press stays silent',
    );

    final slidOff = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 100));
    await slidOff.moveTo(tester.getBottomRight(target) + const Offset(80, 80));
    await tester.pump();
    await slidOff.up();
    await tester.pump();
    expect((sells, shortTaps), (0, 1), reason: 'sliding off abandons the hold');

    final held = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 900));
    await held.up();
    await tester.pump();
    expect((sells, shortTaps), (1, 1), reason: 'a full hold recalls, no hint');
  });

  testWidgets('no short-tap hint while Recall is disabled', (tester) async {
    var shortTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HoldToSalvage(
            refund: 35,
            onSell: null,
            onShortTap: () => shortTaps++,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('tower-sell')));
    await tester.pump();

    expect(shortTaps, 0);
  });

  testWidgets('a scroll drag that starts on the control cancels the hold', (
    tester,
  ) async {
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 24),
                HoldToSalvage(refund: 35, onSell: () => sells++),
                const SizedBox(height: 800),
              ],
            ),
          ),
        ),
      ),
    );
    final target = find.byKey(const ValueKey('tower-sell'));
    final drag = await tester.startGesture(tester.getCenter(target));
    // Drag slowly upward: the viewport tracks the finger 1:1, so the moving
    // control stays beneath the pointer for the whole drag, and no raw
    // pointer cancel is delivered when the scroll recognizer claims it.
    for (var step = 0; step < 4; step++) {
      await drag.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 900));
    final scrollOffset = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    expect(
      scrollOffset,
      greaterThan(0),
      reason: 'the viewport must truly scroll under the pointer',
    );
    expect(
      sells,
      0,
      reason: 'a scroll drag must never complete the salvage hold',
    );
    await drag.up();
    await tester.pump();
    expect(sells, 0);
  });

  testWidgets('a below-slop viewport move under the pointer cancels the hold', (
    tester,
  ) async {
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 24),
                HoldToSalvage(refund: 35, onSell: () => sells++),
                const SizedBox(height: 800),
              ],
            ),
          ),
        ),
      ),
    );
    final target = find.byKey(const ValueKey('tower-sell'));
    final holdTop = tester.getTopLeft(target);
    final drag = await tester.startGesture(tester.getCenter(target));
    // Let the arena settle: the viewport's vertical drag recognizer is the
    // only arena member, so the arena awards it at pointer-down and Android
    // then scrolls every incoming delta without needing to reach hit slop.
    await tester.pump(const Duration(milliseconds: 100));
    // 10px total — below the 18px touch hit slop the old guard mirrored.
    await drag.moveBy(const Offset(0, -10));
    await tester.pump(const Duration(milliseconds: 60));
    // The hold's ticker starts on the first pumped frame, so these pumps
    // give it ~960ms — well past the 800ms completion.
    await tester.pump(const Duration(milliseconds: 900));
    final scrollOffset = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    expect(
      scrollOffset,
      greaterThan(0),
      reason: 'the viewport must truly scroll below the touch hit slop',
    );
    expect(
      tester.getTopLeft(target).dy,
      lessThan(holdTop.dy),
      reason:
          'the control rides the viewport away beneath the stationary pointer',
    );
    expect(
      sells,
      0,
      reason: 'a viewport move under the holding pointer must cancel the hold',
    );
    await drag.up();
    await tester.pump();
    expect(sells, 0);
  });

  testWidgets('another finger scrolling the viewport away cancels the hold', (
    tester,
  ) async {
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 24),
                HoldToSalvage(refund: 35, onSell: () => sells++),
                const SizedBox(height: 800),
              ],
            ),
          ),
        ),
      ),
    );
    final target = find.byKey(const ValueKey('tower-sell'));
    final holder = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 100));
    final holdTop = tester.getTopLeft(target);
    // Finger B lands on non-interactive scroll content above the control and
    // drags the viewport until the control moves out from under the
    // stationary finger A; no pointer event ever reaches A.
    final scroller = await tester.startGesture(
      Offset(tester.getCenter(target).dx, holdTop.dy - 12),
    );
    for (var step = 0; step < 3; step++) {
      await scroller.moveBy(const Offset(0, -60));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 900));
    final scrollOffset = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    expect(
      scrollOffset,
      greaterThan(0),
      reason: 'finger B must truly scroll the viewport',
    );
    expect(
      tester.getTopLeft(target).dy,
      lessThan(holdTop.dy),
      reason: 'the control must move away from the stationary holding finger',
    );
    expect(
      sells,
      0,
      reason: 'a viewport moved by another finger must cancel the hold',
    );
    await holder.up();
    await tester.pump();
    await scroller.up();
    await tester.pump();
    expect(sells, 0);
  });

  testWidgets('a silent viewport correction cancels the hold', (tester) async {
    var sells = 0;
    Widget host(double tailHeight) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 240),
              HoldToSalvage(refund: 35, onSell: () => sells++),
              SizedBox(height: tailHeight),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(host(800));
    final target = find.byKey(const ValueKey('tower-sell'));
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    final position = scrollable.position;
    position.jumpTo(100);
    await tester.pump();
    final hold = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(host(200));
    await tester.pump();

    expect(
      identical(scrollable.position, position),
      isTrue,
      reason: 'the regression is a silent correction on the same position',
    );
    expect(
      position.pixels,
      lessThan(100),
      reason: 'shrinking the content must correct the scroll offset down',
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(
      sells,
      0,
      reason: 'a layout-time viewport correction must cancel the hold',
    );
    await hold.up();
    await tester.pump();
    expect(sells, 0);
  });

  testWidgets('a dependency change cancels an in-progress hold', (
    tester,
  ) async {
    var sells = 0;
    Widget host(double touchSlop) => MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            gestureSettings: DeviceGestureSettings(touchSlop: touchSlop),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 24),
                  HoldToSalvage(refund: 35, onSell: () => sells++),
                  const SizedBox(height: 800),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(host(18));
    final target = find.byKey(const ValueKey('tower-sell'));
    final hold = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(host(24));
    await tester.pump(const Duration(milliseconds: 900));

    expect(
      sells,
      0,
      reason:
          'the safe repair for a dependency change is to abandon the hold, '
          'not rebind viewport observers beneath the pressing finger',
    );
    await hold.up();
    await tester.pump();
    expect(sells, 0);
  });

  testWidgets('small natural motion within touch slop still sells', (
    tester,
  ) async {
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HoldToSalvage(refund: 35, onSell: () => sells++)),
      ),
    );
    final target = find.byKey(const ValueKey('tower-sell'));
    final held = await tester.startGesture(tester.getCenter(target));
    // ~14px of jitter — under the 18px touch slop a scroll drag needs.
    for (var step = 0; step < 4; step++) {
      await held.moveBy(const Offset(2, -3));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 900));
    expect(sells, 1);
    await held.up();
    await tester.pump();
    expect(sells, 1);
  });

  testWidgets('a second finger dragging never cancels the active hold', (
    tester,
  ) async {
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HoldToSalvage(refund: 35, onSell: () => sells++)),
      ),
    );
    final target = find.byKey(const ValueKey('tower-sell'));
    final first = await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds: 100));
    final second = await tester.startGesture(
      tester.getTopLeft(target) + const Offset(10, 10),
    );
    await second.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 100));
    await second.up();
    await tester.pump(const Duration(milliseconds: 900));
    expect(sells, 1, reason: 'the untouched first hold must complete once');
    await first.up();
    await tester.pump();
    expect(sells, 1);
  });

  testWidgets('a mouse drag past its precise slop cancels the hold', (
    tester,
  ) async {
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HoldToSalvage(refund: 35, onSell: () => sells++)),
      ),
    );
    final target = find.byKey(const ValueKey('tower-sell'));
    final drag = await tester.startGesture(
      tester.getCenter(target),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, -12));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 900));
    expect(sells, 0, reason: 'mouse slop is 1px; a 12px drag must cancel');
    await drag.up();
    await tester.pump();
    expect(sells, 0);
  });

  testWidgets('phase change cancels an in-progress salvage', (tester) async {
    var sells = 0;
    Widget host(bool enabled) => MaterialApp(
      home: Scaffold(
        body: HoldToSalvage(refund: 35, onSell: enabled ? () => sells++ : null),
      ),
    );
    await tester.pumpWidget(host(true));
    final held = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('tower-sell'))),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(host(false));
    await tester.pump(const Duration(seconds: 1));
    await held.up();
    expect(sells, 0);
  });

  testWidgets('a viewport position without pixels cannot arm the hold', (
    tester,
  ) async {
    var sells = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scrollable(
          controller: _NoPixelsScrollController(),
          viewportBuilder: (context, position) =>
              HoldToSalvage(refund: 35, onSell: () => sells++),
        ),
      ),
    );

    final held = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('tower-sell'))),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(
      tester.takeException(),
      isNull,
      reason: 'a dimensionless scroll position must not throw mid-hold',
    );
    expect(sells, 0);
    await held.up();
    await tester.pump();
    expect(sells, 0);
  });
}

class _NoPixelsScrollController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return ScrollPositionWithSingleContext(
      physics: physics,
      context: context,
      initialPixels: null,
      oldPosition: oldPosition,
    );
  }
}
