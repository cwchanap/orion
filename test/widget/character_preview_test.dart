import 'dart:async';
import 'dart:ui' as ui;

import 'package:flame/cache.dart';
import 'package:flame/flame.dart';
// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderCustomPaint;
import 'package:flutter/semantics.dart' show SemanticsAction, SemanticsData;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemMouseCursors;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/attack_animation.dart';
import 'package:orion/game/ui/character_preview.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import '../support/orion_finders.dart';

/// HPA-1000 character preview regression suite.
///
/// Warms the real chibi, attack grid and backdrop decodes through
/// [WidgetTester.runAsync] so every rendered frame is driven only by
/// `tester.pump(duration)`. The gated/failing image seams mirror
/// `test/game/orion_defense_game_test.dart` (`_GatedImages` /
/// `_FailingImages`), but prime the gated cache so the post-gate resolve is
/// pure microtasks under FakeAsync.

const _restKey = ValueKey('preview-rest');
const _previewKey = ValueKey('character-preview');
const _accent = Color(0xFFFFC857);
const _entryDelay = Duration(milliseconds: 420);
const _loopDelay = Duration(milliseconds: 2900);

int get _frameMs => (attackFrameSeconds * 1000).round();

Finder _rest({bool skipOffstage = true}) =>
    find.byKey(_restKey, skipOffstage: skipOffstage);

ValueKey<String> _frameKey(int frame) => ValueKey('preview-frame-$frame');

Finder _anyFrame() => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('preview-frame-'),
);

Finder _control(String label) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == label,
);

void _expectRest(WidgetTester tester, {String? reason}) {
  expect(_rest(), findsOneWidget, reason: reason ?? 'rest pose should show');
  expect(_anyFrame(), findsNothing, reason: reason ?? 'no frame at rest');
}

/// Verifies the visible frame layer paints resolved attack-cell data on the
/// pump it appears, so a newly mounted widget cannot show an empty box while
/// the rest layer is hidden.
void _expectPaintedFrame(WidgetTester tester, int frame, {String? reason}) {
  final layer = find.byKey(_frameKey(frame));
  expect(layer, findsOneWidget, reason: reason ?? 'expected F$frame');
  final paintFinder = find.descendant(
    of: layer,
    matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
  );
  expect(
    paintFinder,
    findsOneWidget,
    reason:
        '${reason ?? 'F$frame'}: the attack frame never resolved into a '
        'painted CustomPaint',
  );
  final painterBox = tester.renderObject<RenderCustomPaint>(paintFinder);
  expect(
    painterBox.painter,
    isNotNull,
    reason: '${reason ?? 'F$frame'}: the attack frame has no sprite painter',
  );
  expect(
    painterBox.preferredSize,
    const Size(256, 256),
    reason:
        '${reason ?? 'F$frame'}: painted child must be a resolved 256px '
        'attack cell',
  );
}

void _expectFrame(WidgetTester tester, int frame, {String? reason}) {
  _expectPaintedFrame(tester, frame, reason: reason);
  expect(
    _anyFrame(),
    findsOneWidget,
    reason: reason ?? 'only F$frame should show',
  );
  expect(
    _rest(),
    findsNothing,
    reason: reason ?? 'rest must hide during F$frame',
  );
}

/// Verifies the visible rest layer paints a resolved sprite instead of an
/// empty `FutureBuilder` box, using the painted-child check from
/// `test/support/backdrop_cover_probe.dart`.
void _expectPaintedRest(WidgetTester tester, {String? reason}) {
  final rest = _rest();
  expect(rest, findsOneWidget, reason: reason ?? 'rest pose should show');
  final paintFinder = find.descendant(
    of: rest,
    matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
  );
  expect(
    paintFinder,
    findsOneWidget,
    reason:
        '${reason ?? 'rest'}: the chibi sprite never resolved into a '
        'painted CustomPaint',
  );
  final painterBox = tester.renderObject<RenderCustomPaint>(paintFinder);
  expect(
    painterBox.preferredSize,
    const Size(512, 512),
    reason: '${reason ?? 'rest'}: painted child must be the resolved chibi',
  );
}

/// Loads the raw images into `Flame.images` under real async, then drops the
/// descriptor memo so each widget's `FutureBuilder` and grid load create their
/// futures inside the widget-test zone and resolve under `pump`.
Future<void> _warm(
  WidgetTester tester, {
  List<Character> characters = const [Character.mio],
}) async {
  await tester.runAsync(() async {
    await Flame.images.load(
      OrionArt.scene(OrionSceneArt.winterClearing).fileName,
    );
    for (final character in characters) {
      await Flame.images.load(OrionArt.characterChibi(character).fileName);
      await Flame.images.load(OrionArt.characterAttack(character).fileName);
    }
  });
  OrionArtDescriptor.resetSpriteCache();
}

Widget _host({
  Character character = Character.mio,
  VoidCallback? onPrevious,
  VoidCallback? onNext,
  double width = 390,
  bool disableAnimations = false,
}) {
  final preview = CharacterPreview(
    character: character,
    accent: _accent,
    onPrevious: onPrevious,
    onNext: onNext,
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: disableAnimations),
      child: child!,
    ),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(width: width, child: preview),
      ),
    ),
  );
}

Future<void> _pumpPreview(
  WidgetTester tester, {
  Character character = Character.mio,
  VoidCallback? onPrevious,
  VoidCallback? onNext,
  double width = 390,
  bool disableAnimations = false,
  Size viewport = const Size(390, 844),
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _host(
      character: character,
      onPrevious: onPrevious,
      onNext: onNext,
      width: width,
      disableAnimations: disableAnimations,
    ),
  );
}

/// Delays `load` for [delayed] until [gate] completes.
class _GatedImages extends Images {
  _GatedImages({required this.gate, required this.delayed});

  final Future<void> gate;
  final Set<String> delayed;

  /// Loads [fileName] into this instance's cache immediately, bypassing
  /// [gate], so the post-gate resolve needs no real engine decode under
  /// FakeAsync.
  Future<ui.Image> prime(String fileName) => super.load(fileName);

  @override
  Future<ui.Image> load(String fileName, {String? key, String? package}) async {
    if (delayed.contains(fileName)) {
      await gate;
    }
    return super.load(fileName, key: key, package: package);
  }
}

/// Fails `load` for exactly [failing].
class _FailingImages extends Images {
  _FailingImages(this.failing);

  final Set<String> failing;

  @override
  Future<ui.Image> load(String fileName, {String? key, String? package}) {
    if (failing.contains(fileName)) {
      return Future.error(StateError('simulated load failure: $fileName'));
    }
    return super.load(fileName, key: key, package: package);
  }
}

/// A 512x512 image, which is not a valid 1024x1024 attack grid.
Future<ui.Image> _wrongSizeGrid(WidgetTester tester) async {
  return (await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      const ui.Rect.fromLTWH(0, 0, 512, 512),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(512, 512);
    picture.dispose();
    return image;
  }))!;
}

/// Installs a gated [Flame.images] that holds Mio's attack grid open until
/// the returned gate completes; the chibi and backdrop resolve normally.
Future<Completer<void>> _installGatedAttackLoad(WidgetTester tester) async {
  final realImages = Flame.images;
  final gate = Completer<void>();
  final gated = _GatedImages(
    gate: gate.future,
    delayed: {OrionArt.characterAttack(Character.mio).fileName},
  );
  Flame.images = gated;
  addTearDown(() => Flame.images = realImages);
  await tester.runAsync(() async {
    await gated.prime(OrionArt.characterAttack(Character.mio).fileName);
    await gated.prime(OrionArt.scene(OrionSceneArt.winterClearing).fileName);
    await gated.prime(OrionArt.characterChibi(Character.mio).fileName);
  });
  OrionArtDescriptor.resetSpriteCache();
  return gate;
}

void main() {
  setUp(OrionArtDescriptor.resetSpriteCache);
  tearDown(OrionArtDescriptor.resetSpriteCache);

  testWidgets('mount shows the rest pose and paints the warmed chibi', (
    tester,
  ) async {
    await _warm(tester);
    await _pumpPreview(tester);
    expect(find.byKey(_previewKey), findsOneWidget);
    _expectRest(tester);
    // The chibi FutureBuilder resolves on the first pump and Flame's
    // SpriteWidget (an async-initialised inner FutureBuilder) paints on the
    // second; zero-duration pumps leave the entry timer untouched.
    await tester.pump();
    await tester.pump();
    _expectPaintedRest(tester);
  });

  testWidgets('narrow widths clamp the sprite square to zero', (tester) async {
    await _pumpPreview(tester, width: 80, viewport: const Size(80, 568));
    expect(tester.takeException(), isNull);
    _expectRest(tester);
    final square = tester.getRect(_rest());
    expect(square.width, 0);
    expect(square.height, 0);
  });

  testWidgets('pointer controls use the click mouse cursor', (tester) async {
    await _pumpPreview(tester, onPrevious: () {}, onNext: () {});
    for (final label in const [
      'Replay Mio attack',
      'Previous character',
      'Next character',
      'Pause animation',
    ]) {
      final detector = tester.widget<FocusableActionDetector>(
        find.descendant(
          of: _control(label),
          matching: find.byType(FocusableActionDetector),
        ),
      );
      expect(
        detector.mouseCursor,
        SystemMouseCursors.click,
        reason: '$label must show the interactive pointer cursor',
      );
    }
  });

  testWidgets('every attack frame boundary lands at 420 + k * 35 ms', (
    tester,
  ) async {
    await _warm(tester);
    await _pumpPreview(tester);
    await tester.pump();
    _expectRest(tester);

    // k = 0: just before the entry delay is still rest; at 420 ms F1 shows.
    await tester.pump(_entryDelay - const Duration(milliseconds: 1));
    _expectRest(tester, reason: '1 ms before 420 ms must still show rest');
    await tester.pump(const Duration(milliseconds: 1));
    _expectFrame(tester, 1, reason: 'F1 at 420 ms');

    for (var k = 1; k <= 16; k++) {
      final boundary = _entryDelay.inMilliseconds + k * _frameMs;
      await tester.pump(Duration(milliseconds: _frameMs - 1));
      _expectFrame(
        tester,
        k,
        reason: '1 ms before $boundary ms must still show F$k',
      );
      await tester.pump(const Duration(milliseconds: 1));
      if (k == 16) {
        _expectRest(tester, reason: 'F16 ends at $boundary ms');
      } else {
        _expectFrame(tester, k + 1, reason: 'F${k + 1} at $boundary ms');
      }
    }
  });

  testWidgets('the first pump after F16 and after Pause paints the rest art', (
    tester,
  ) async {
    await _warm(tester);
    await _pumpPreview(tester);
    await tester.pump();
    await tester.pump();
    _expectPaintedRest(tester);

    await tester.pump(_entryDelay);
    _expectFrame(tester, 1);
    await tester.pump(Duration(milliseconds: 15 * _frameMs));
    _expectFrame(tester, 16);
    await tester.pump(Duration(milliseconds: _frameMs));
    _expectRest(tester, reason: 'F16 ends on rest');
    _expectPaintedRest(tester, reason: 'first pump after F16');

    // Replay and pause mid-attack: the first pump after Pause paints rest.
    await tester.tapAt(tester.getCenter(_rest()));
    await tester.pump();
    _expectFrame(tester, 1);
    await tester.pump(Duration(milliseconds: 4 * _frameMs));
    _expectFrame(tester, 5);
    await tester.tap(findOrionTooltip('Pause animation'));
    await tester.pump();
    _expectRest(tester, reason: 'Pause returns to rest');
    _expectPaintedRest(tester, reason: 'first pump after Pause');
  });

  testWidgets('the rest layer stays mounted and hidden through an attack', (
    tester,
  ) async {
    await _warm(tester);
    await _pumpPreview(tester);
    await tester.pump();
    final restBefore = tester.element(_rest());

    await tester.pump(_entryDelay);
    _expectFrame(tester, 1);
    expect(_rest(skipOffstage: false), findsOneWidget);
    final hidden = tester.element(_rest(skipOffstage: false));
    expect(
      identical(hidden, restBefore),
      isTrue,
      reason: 'the rest layer must stay mounted (same element) during a frame',
    );
    final hiddenVisibility = tester.widget<Visibility>(
      find.descendant(
        of: find.byKey(const ValueKey(Character.mio)),
        matching: find.byType(Visibility),
      ),
    );
    expect(
      hiddenVisibility.visible,
      isFalse,
      reason: 'the rest layer must be hidden while a frame shows',
    );

    await tester.pump(Duration(milliseconds: 16 * _frameMs));
    _expectRest(tester);
    final restAfter = tester.element(_rest());
    expect(
      identical(restAfter, restBefore),
      isTrue,
      reason: 'the rest layer must be the same element after the attack',
    );
    final visible = tester.widget<Visibility>(
      find.descendant(
        of: find.byKey(const ValueKey(Character.mio)),
        matching: find.byType(Visibility),
      ),
    );
    expect(visible.visible, isTrue);
  });

  testWidgets('the next attack starts 2900 ms after F16 ends', (tester) async {
    await _warm(tester);
    await _pumpPreview(tester);
    await tester.pump(_entryDelay);
    _expectFrame(tester, 1);
    await tester.pump(Duration(milliseconds: 16 * _frameMs));
    _expectRest(tester);

    await tester.pump(_loopDelay - const Duration(milliseconds: 1));
    _expectRest(tester, reason: '1 ms before the loop delay must stay at rest');
    await tester.pump(const Duration(milliseconds: 1));
    _expectFrame(tester, 1, reason: 'the loop restarts with F1');
  });

  testWidgets('a tap during the rest wait or mid-attack restarts at F1', (
    tester,
  ) async {
    await _warm(tester);
    await _pumpPreview(tester);
    await tester.pump();
    await tester.pump(_entryDelay);
    _expectFrame(tester, 1);
    await tester.pump(Duration(milliseconds: 16 * _frameMs));
    _expectRest(tester);

    // Tap during the rest wait: F1 in the same pump, cancelling the loop timer.
    await tester.tapAt(tester.getCenter(_rest()));
    await tester.pump();
    _expectFrame(
      tester,
      1,
      reason: 'a tap during the rest wait plays F1 in the same pump',
    );

    await tester.pump(Duration(milliseconds: 7 * _frameMs));
    _expectFrame(tester, 8);
    await tester.tapAt(tester.getCenter(find.byKey(_frameKey(8))));
    await tester.pump();
    _expectFrame(
      tester,
      1,
      reason: 'a tap on F8 restarts at F1 in the same pump',
    );

    // F16 is index 15; from the tap frame elapsed 0 it lands at 15 * 35 ms.
    await tester.pump(Duration(milliseconds: 15 * _frameMs - 1));
    _expectFrame(tester, 15, reason: '1 ms before F16');
    await tester.pump(const Duration(milliseconds: 1));
    _expectFrame(tester, 16, reason: 'F16 lands 15 * 35 ms after the tap');
  });

  testWidgets('Pause shows rest and stops, Play shows F1 immediately', (
    tester,
  ) async {
    await _warm(tester);
    await _pumpPreview(tester);
    await tester.pump();
    await tester.pump(_entryDelay);
    _expectFrame(tester, 1);
    await tester.pump(Duration(milliseconds: 2 * _frameMs));
    _expectFrame(tester, 3);

    await tester.tap(findOrionTooltip('Pause animation'));
    await tester.pump();
    _expectRest(tester, reason: 'Pause shows rest');
    expect(findOrionTooltip('Play animation'), findsOneWidget);
    expect(findOrionTooltip('Pause animation'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    _expectRest(tester, reason: 'paused preview shows no frame for 5 s');

    await tester.tap(findOrionTooltip('Play animation'));
    await tester.pump();
    _expectFrame(tester, 1, reason: 'Play shows F1 immediately');
    expect(findOrionTooltip('Pause animation'), findsOneWidget);
    await tester.pump(Duration(milliseconds: 16 * _frameMs));
    _expectRest(tester);
    await tester.pump(_loopDelay);
    _expectFrame(tester, 1, reason: 'Play continues the loop');
  });

  testWidgets('reduced motion starts paused with no timer and taps play once', (
    tester,
  ) async {
    await _warm(tester);
    final scheduled = <Duration>[];
    await runZoned(
      () => _pumpPreview(tester, disableAnimations: true),
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, f) {
          scheduled.add(duration);
          return parent.createTimer(zone, duration, f);
        },
      ),
    );
    expect(
      scheduled,
      isEmpty,
      reason: 'a reduced-motion mount must not schedule a timer',
    );
    expect(findOrionTooltip('Play animation'), findsOneWidget);
    await tester.pump();
    await tester.pump();
    _expectRest(tester);
    _expectPaintedRest(tester);
    await tester.pump(const Duration(seconds: 5));
    _expectRest(tester, reason: 'reduced motion stays at rest for 5 s');

    // Tap-to-replay plays one full pass even while paused, then rests.
    await tester.tapAt(tester.getCenter(_rest()));
    await tester.pump();
    _expectFrame(tester, 1, reason: 'a tap plays from F1 while paused');
    expect(findOrionTooltip('Play animation'), findsOneWidget);
    await tester.pump(Duration(milliseconds: 15 * _frameMs));
    _expectFrame(tester, 16);
    await tester.pump(Duration(milliseconds: _frameMs));
    _expectRest(tester, reason: 'the one pass returns to rest');
    await tester.pump(const Duration(seconds: 3));
    _expectRest(tester, reason: 'one pass does not loop while paused');
    expect(findOrionTooltip('Play animation'), findsOneWidget);
  });

  group('cold grid load', () {
    testWidgets('holds rest for 2 s, then F1 lands 420 ms after the decode', (
      tester,
    ) async {
      final gate = await _installGatedAttackLoad(tester);
      await _pumpPreview(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      _expectRest(tester, reason: 'gated grid: rest while the load is held');
      _expectPaintedRest(tester);

      gate.complete();
      await tester.pump();
      _expectRest(tester, reason: 'the entry delay starts once the grid loads');
      await tester.pump(_entryDelay - const Duration(milliseconds: 1));
      _expectRest(tester, reason: '1 ms before the post-load entry delay');
      await tester.pump(const Duration(milliseconds: 1));
      _expectFrame(tester, 1, reason: 'F1 appears 420 ms after the grid loads');
    });

    testWidgets('a tap before load plays F1 as soon as the grid loads', (
      tester,
    ) async {
      final gate = await _installGatedAttackLoad(tester);
      await _pumpPreview(tester);
      await tester.pump();
      _expectRest(tester);

      await tester.tapAt(tester.getCenter(_rest()));
      await tester.pump();
      _expectRest(tester, reason: 'a tap before load waits for the grid');
      gate.complete();
      await tester.pump();
      await tester.pump();
      _expectFrame(tester, 1, reason: 'the remembered tap plays on load');
    });

    testWidgets('tap then Pause before load leaves rest after the load', (
      tester,
    ) async {
      final gate = await _installGatedAttackLoad(tester);
      await _pumpPreview(tester);
      await tester.pump();
      _expectRest(tester);

      await tester.tapAt(tester.getCenter(_rest()));
      await tester.pump();
      await tester.tap(findOrionTooltip('Pause animation'));
      await tester.pump();
      expect(findOrionTooltip('Play animation'), findsOneWidget);

      gate.complete();
      await tester.pump();
      await tester.pump();
      _expectRest(
        tester,
        reason: 'Pause clears a replay requested before the load completed',
      );
      await tester.pump(_entryDelay + Duration(milliseconds: 2 * _frameMs));
      _expectRest(
        tester,
        reason: 'no attack plays during the would-be post-load window',
      );
      await tester.pump(const Duration(seconds: 5));
      _expectRest(
        tester,
        reason: 'Pause clears a replay requested before the load completed',
      );
      expect(findOrionTooltip('Play animation'), findsOneWidget);
    });

    testWidgets('Pause then tap before load plays one pass and stays paused', (
      tester,
    ) async {
      final gate = await _installGatedAttackLoad(tester);
      await _pumpPreview(tester);
      await tester.pump();
      await tester.tap(findOrionTooltip('Pause animation'));
      await tester.pump();
      expect(findOrionTooltip('Play animation'), findsOneWidget);

      await tester.tapAt(tester.getCenter(_rest()));
      await tester.pump();
      _expectRest(tester);

      gate.complete();
      await tester.pump();
      await tester.pump();
      _expectFrame(tester, 1, reason: 'the paused tap plays as soon as loaded');
      expect(findOrionTooltip('Play animation'), findsOneWidget);
      await tester.pump(Duration(milliseconds: 15 * _frameMs));
      _expectFrame(tester, 16);
      await tester.pump(Duration(milliseconds: _frameMs));
      _expectRest(tester, reason: 'the one pass returns to rest');
      await tester.pump(const Duration(seconds: 3));
      _expectRest(tester, reason: 'still paused: no loop timer');
      expect(findOrionTooltip('Play animation'), findsOneWidget);
    });

    testWidgets('Play while paused before load plays F1 as soon as it loads', (
      tester,
    ) async {
      final gate = await _installGatedAttackLoad(tester);
      await _pumpPreview(tester);
      await tester.pump();
      await tester.tap(findOrionTooltip('Pause animation'));
      await tester.pump();
      expect(findOrionTooltip('Play animation'), findsOneWidget);

      await tester.tap(findOrionTooltip('Play animation'));
      await tester.pump();
      expect(findOrionTooltip('Pause animation'), findsOneWidget);
      _expectRest(tester, reason: 'Play before load waits for the grid');

      gate.complete();
      await tester.pump();
      await tester.pump();
      _expectFrame(tester, 1, reason: 'the remembered Play starts on load');
    });
  });

  testWidgets('an explicit Pause persists across a character switch', (
    tester,
  ) async {
    await _warm(tester, characters: const [Character.mio, Character.haruto]);
    await _pumpPreview(tester);
    await tester.pump();
    await tester.pump(_entryDelay);
    _expectFrame(tester, 1);
    await tester.tap(findOrionTooltip('Pause animation'));
    await tester.pump();
    _expectRest(tester, reason: 'Pause shows rest');
    expect(findOrionTooltip('Play animation'), findsOneWidget);

    await tester.pumpWidget(_host(character: Character.haruto));
    await tester.pump();
    _expectRest(tester, reason: 'the switch keeps the paused rest pose');
    expect(findOrionTooltip('Play animation'), findsOneWidget);
    expect(findOrionTooltip('Pause animation'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    _expectRest(
      tester,
      reason: 'the paused state is kept while the view stays mounted',
    );
    expect(findOrionTooltip('Play animation'), findsOneWidget);
  });

  testWidgets('changing character mid-attack shows the new rest, then F1', (
    tester,
  ) async {
    await _warm(tester, characters: const [Character.mio, Character.haruto]);
    await _pumpPreview(tester);
    await tester.pump();
    final mioRest = tester.element(_rest());
    await tester.pump(_entryDelay);
    await tester.pump(Duration(milliseconds: 4 * _frameMs));
    _expectFrame(tester, 5);

    await tester.pumpWidget(_host(character: Character.haruto));
    _expectRest(
      tester,
      reason: 'the new member rest shows in the switch frame',
    );
    expect(
      tester.widget<OrionAtlasSprite>(_rest()).art,
      OrionArt.characterChibi(Character.haruto),
      reason: 'the switch frame must show the new member chibi',
    );
    expect(
      find.byKey(_frameKey(5)),
      findsNothing,
      reason: 'the old member frame must not survive the switch',
    );
    final harutoRest = tester.element(_rest());
    expect(
      identical(harutoRest, mioRest),
      isFalse,
      reason: 'the rest layer must remount for the new member',
    );
    await tester.pump();
    await tester.pump();
    _expectPaintedRest(tester, reason: 'new member rest after switch');
    await tester.pump(_entryDelay - const Duration(milliseconds: 1));
    _expectRest(
      tester,
      reason: 'no old-member frame reappears before the new entry delay',
    );
    await tester.pump(const Duration(milliseconds: 1));
    _expectFrame(tester, 1, reason: 'the new member F1 lands after 420 ms');
  });

  testWidgets('a stale attack grid load after a character switch never plays', (
    tester,
  ) async {
    final realImages = Flame.images;
    final gate = Completer<void>();
    final gated = _GatedImages(
      gate: gate.future,
      delayed: {OrionArt.characterAttack(Character.mio).fileName},
    );
    gated.add(
      OrionArt.characterAttack(Character.haruto).fileName,
      await _wrongSizeGrid(tester),
    );
    Flame.images = gated;
    addTearDown(() => Flame.images = realImages);
    await tester.runAsync(() async {
      await gated.prime(OrionArt.characterAttack(Character.mio).fileName);
      await gated.prime(OrionArt.scene(OrionSceneArt.winterClearing).fileName);
      await gated.prime(OrionArt.characterChibi(Character.mio).fileName);
      await gated.prime(OrionArt.characterChibi(Character.haruto).fileName);
    });
    OrionArtDescriptor.resetSpriteCache();
    await _pumpPreview(tester);
    await tester.pump();
    _expectRest(tester);

    await tester.pumpWidget(_host(character: Character.haruto));
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<OrionAtlasSprite>(_rest()).art,
      OrionArt.characterChibi(Character.haruto),
    );
    _expectRest(tester, reason: "B's invalid grid must not animate");

    gate.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(_entryDelay + const Duration(milliseconds: 1));
    expect(tester.takeException(), isNull);
    _expectRest(
      tester,
      reason: "A's stale grid must not overwrite B's failed load or play",
    );
    await tester.pump(const Duration(seconds: 1));
    _expectRest(tester, reason: 'no stale loop may continue under B');
  });

  testWidgets('switching member while B chibi loads never shows A chibi art', (
    tester,
  ) async {
    final realImages = Flame.images;
    final gate = Completer<void>();
    final gated = _GatedImages(
      gate: gate.future,
      delayed: {OrionArt.characterChibi(Character.haruto).fileName},
    );
    Flame.images = gated;
    addTearDown(() => Flame.images = realImages);
    await tester.runAsync(() async {
      await gated.prime(OrionArt.scene(OrionSceneArt.winterClearing).fileName);
      await gated.prime(OrionArt.characterChibi(Character.mio).fileName);
      await gated.prime(OrionArt.characterAttack(Character.mio).fileName);
      await gated.prime(OrionArt.characterAttack(Character.haruto).fileName);
    });
    OrionArtDescriptor.resetSpriteCache();
    await _pumpPreview(tester);
    await tester.pump();
    await tester.pump();
    _expectPaintedRest(tester);

    await tester.pumpWidget(_host(character: Character.haruto));
    _expectRest(tester, reason: 'B rest layer mounts in its loading state');
    final paint = find.descendant(
      of: _rest(),
      matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
    );
    expect(
      paint,
      findsNothing,
      reason: "A's chibi sprite must be gone while B's chibi is still loading",
    );
  });

  testWidgets('unmounting mid-attack disposes the ticker and pending timers', (
    tester,
  ) async {
    await _warm(tester);
    await _pumpPreview(tester);
    await tester.pump(_entryDelay);
    _expectFrame(tester, 1);
    await tester.pump(Duration(milliseconds: 2 * _frameMs));
    _expectFrame(tester, 3);
    await tester.pumpWidget(const SizedBox());
    expect(find.byType(CharacterPreview), findsNothing);
    expect(
      tester.binding.transientCallbackCount,
      0,
      reason: 'dispose must stop the running ticker',
    );

    // Also leave a pending loop timer at rest and unmount it.
    await _pumpPreview(tester);
    await tester.pump(_entryDelay);
    await tester.pump(Duration(milliseconds: 16 * _frameMs));
    _expectRest(tester);
    await tester.pumpWidget(const SizedBox());
    expect(find.byType(CharacterPreview), findsNothing);
  });

  testWidgets(
    'a failing attack grid keeps the chibi and makes replay a no-op',
    (tester) async {
      final realImages = Flame.images;
      final failing = _FailingImages({
        OrionArt.characterAttack(Character.mio).fileName,
      });
      Flame.images = failing;
      addTearDown(() => Flame.images = realImages);
      await tester.runAsync(() async {
        await failing.load(
          OrionArt.scene(OrionSceneArt.winterClearing).fileName,
        );
        await failing.load(OrionArt.characterChibi(Character.mio).fileName);
      });
      OrionArtDescriptor.resetSpriteCache();
      await _pumpPreview(tester);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      _expectRest(tester, reason: 'a failed grid load stays on the chibi');
      _expectPaintedRest(tester);

      await tester.tapAt(tester.getCenter(_rest()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      _expectRest(tester, reason: 'replay is a no-op after a failed load');
      expect(findOrionTooltip('Pause animation'), findsOneWidget);
    },
  );

  testWidgets(
    'a wrong-size attack grid stays on the chibi and replays nothing',
    (tester) async {
      final realImages = Flame.images;
      final wrong = Images();
      wrong.add(
        OrionArt.characterAttack(Character.mio).fileName,
        await _wrongSizeGrid(tester),
      );
      Flame.images = wrong;
      addTearDown(() {
        Flame.images = realImages;
        wrong.clearCache();
      });
      await tester.runAsync(() async {
        await wrong.load(OrionArt.scene(OrionSceneArt.winterClearing).fileName);
        await wrong.load(OrionArt.characterChibi(Character.mio).fileName);
      });
      OrionArtDescriptor.resetSpriteCache();
      await _pumpPreview(tester);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      _expectRest(tester, reason: 'a wrong-size grid stays on the chibi');
      _expectPaintedRest(tester);

      await tester.tapAt(tester.getCenter(_rest()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      _expectRest(tester, reason: 'replay is a no-op after a wrong-size grid');
    },
  );

  testWidgets('semantics exposes replay, pause/play and conditional arrows', (
    tester,
  ) async {
    await _warm(tester);
    var previousTaps = 0;
    var nextTaps = 0;
    final semantics = tester.ensureSemantics();
    try {
      await _pumpPreview(
        tester,
        onPrevious: () => previousTaps++,
        onNext: () => nextTaps++,
      );
      await tester.pump();

      expect(find.bySemanticsLabel('Replay Mio attack'), findsOneWidget);
      expect(find.bySemanticsLabel('Previous character'), findsOneWidget);
      expect(find.bySemanticsLabel('Next character'), findsOneWidget);
      expect(find.bySemanticsLabel('Pause animation'), findsOneWidget);

      await tester.tap(findOrionTooltip('Previous character'));
      await tester.tap(findOrionTooltip('Next character'));
      await tester.pump();
      expect(previousTaps, 1);
      expect(nextTaps, 1);

      await tester.tap(findOrionTooltip('Pause animation'));
      await tester.pump();
      expect(find.bySemanticsLabel('Play animation'), findsOneWidget);
      expect(find.bySemanticsLabel('Pause animation'), findsNothing);
      await tester.tap(findOrionTooltip('Play animation'));
      await tester.pump();
      expect(find.bySemanticsLabel('Pause animation'), findsOneWidget);
      expect(find.bySemanticsLabel('Play animation'), findsNothing);

      await tester.pumpWidget(_host(onPrevious: null, onNext: null));
      await tester.pump();
      expect(find.bySemanticsLabel('Replay Mio attack'), findsOneWidget);
      expect(find.bySemanticsLabel('Pause animation'), findsOneWidget);
      expect(find.bySemanticsLabel('Previous character'), findsNothing);
      expect(find.bySemanticsLabel('Next character'), findsNothing);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'keyboard Tab focuses every control and Enter/Space activate them',
    (tester) async {
      await _warm(tester);
      var previousTaps = 0;
      var nextTaps = 0;
      final semantics = tester.ensureSemantics();
      try {
        await _pumpPreview(
          tester,
          onPrevious: () => previousTaps++,
          onNext: () => nextTaps++,
        );
        await tester.pump();

        Future<void> tabTo(String label) async {
          for (var i = 0; i < 8; i += 1) {
            final focused =
                tester
                    .getSemantics(find.bySemanticsLabel(label))
                    .getSemanticsData()
                    .flagsCollection
                    .isFocused ==
                ui.Tristate.isTrue;
            if (focused) return;
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
          }
          fail('$label never received keyboard focus within 8 Tab presses');
        }

        BoxDecoration decorationOf(String label) {
          final box = tester.widget<DecoratedBox>(
            find.descendant(
              of: _control(label),
              matching: find.byType(DecoratedBox),
            ),
          );
          return box.decoration as BoxDecoration;
        }

        for (final label in const [
          'Replay Mio attack',
          'Previous character',
          'Next character',
          'Pause animation',
        ]) {
          expect(
            tester
                .getSemantics(find.bySemanticsLabel(label))
                .getSemanticsData()
                .flagsCollection
                .isFocused,
            isNot(ui.Tristate.none),
            reason: '$label must be a focusable keyboard target',
          );
        }
        expect(decorationOf('Replay Mio attack').border, isNull);
        expect(
          (decorationOf('Previous character').border! as Border).top.width,
          1,
        );

        await tabTo('Previous character');
        expect(
          (decorationOf('Previous character').border! as Border).top.width,
          2,
          reason: 'the focused control paints a visible focus ring',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(previousTaps, 1, reason: 'Enter activates Previous');

        await tabTo('Next character');
        expect(
          (decorationOf('Next character').border! as Border).top.width,
          2,
          reason: 'focus moves visibly to the next control',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(nextTaps, 1, reason: 'Space activates Next');

        await tabTo('Pause animation');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(
          find.bySemanticsLabel('Play animation'),
          findsOneWidget,
          reason: 'Enter pauses the animation',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          find.bySemanticsLabel('Pause animation'),
          findsOneWidget,
          reason: 'Space plays again while the pause button keeps focus',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(find.bySemanticsLabel('Play animation'), findsOneWidget);

        await tabTo('Replay Mio attack');
        expect(
          (decorationOf('Replay Mio attack').border! as Border).top.width,
          2,
          reason: 'the focused replay sprite paints a visible focus ring',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        _expectFrame(
          tester,
          1,
          reason: 'Enter on the focused replay sprite plays F1',
        );
        await tester.pump(Duration(milliseconds: 2 * _frameMs));
        _expectFrame(tester, 3);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        _expectFrame(
          tester,
          1,
          reason: 'Space on the focused replay sprite restarts F1',
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'a semantics focus action focuses each control and enables keyboard activation',
    (tester) async {
      await _warm(tester);
      var previousTaps = 0;
      final semantics = tester.ensureSemantics();
      try {
        await _pumpPreview(
          tester,
          onPrevious: () => previousTaps++,
          onNext: () {},
        );
        await tester.pump();

        SemanticsData dataOf(String label) => tester
            .getSemantics(find.bySemanticsLabel(label))
            .getSemanticsData();

        Border borderOf(String label) {
          final box = tester.widget<DecoratedBox>(
            find.descendant(
              of: _control(label),
              matching: find.byType(DecoratedBox),
            ),
          );
          return (box.decoration as BoxDecoration).border! as Border;
        }

        void expectFocused(String label, {String? reason}) {
          expect(
            dataOf(label).flagsCollection.isFocused,
            ui.Tristate.isTrue,
            reason:
                reason ?? 'semantics focus must move Flutter focus to $label',
          );
        }

        for (final label in const [
          'Replay Mio attack',
          'Previous character',
          'Next character',
          'Pause animation',
        ]) {
          final data = dataOf(label);
          expect(data.label, label);
          expect(data.hasAction(SemanticsAction.tap), isTrue);
          expect(
            data.hasAction(SemanticsAction.focus),
            isTrue,
            reason: '$label must expose the semantics focus action',
          );
        }

        tester.semantics.performAction(
          find.semantics.byLabel('Previous character'),
          SemanticsAction.focus,
        );
        // The focus change is delivered in a microtask; the first pump runs
        // it and schedules the frame, the second paints the ring/semantics.
        await tester.pump();
        await tester.pump();
        expectFocused('Previous character');
        expect(
          borderOf('Previous character').top.width,
          2,
          reason: 'the focus indicator appears on a semantics-focused control',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(
          previousTaps,
          1,
          reason: 'Enter activates the semantics-focused control',
        );

        tester.semantics.performAction(
          find.semantics.byLabel('Replay Mio attack'),
          SemanticsAction.focus,
        );
        await tester.pump();
        await tester.pump();
        expectFocused('Replay Mio attack');
        expect(
          borderOf('Replay Mio attack').top.width,
          2,
          reason: 'the focus indicator appears on the semantics-focused sprite',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        _expectFrame(
          tester,
          1,
          reason: 'Enter plays F1 after semantics focus on the replay sprite',
        );

        tester.semantics.performAction(
          find.semantics.byLabel('Pause animation'),
          SemanticsAction.focus,
        );
        await tester.pump();
        await tester.pump();
        expectFocused('Pause animation');
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(find.bySemanticsLabel('Play animation'), findsOneWidget);
        expectFocused(
          'Play animation',
          reason: 'focus stays on the control after its label toggles',
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  for (final scenario in [
    (
      name: '390x844 full bleed',
      viewport: const Size(390, 844),
      hostWidth: 390.0,
      stageHeight: 338.76,
    ),
    (
      name: '390x844 Codex detail width',
      viewport: const Size(390, 844),
      hostWidth: 335.0,
      stageHeight: 338.76,
    ),
    (
      name: '390x844 Camp sheet width',
      viewport: const Size(390, 844),
      hostWidth: 362.0,
      stageHeight: 338.76,
    ),
    (
      name: '320x568 full bleed',
      viewport: const Size(320, 568),
      hostWidth: 320.0,
      stageHeight: 189.72,
    ),
    (
      name: '320x568 Codex detail width',
      viewport: const Size(320, 568),
      hostWidth: 265.0,
      stageHeight: 189.72,
    ),
    (
      name: '320x568 Camp sheet width',
      viewport: const Size(320, 568),
      hostWidth: 292.0,
      stageHeight: 189.72,
    ),
  ]) {
    testWidgets('sprite square stays inside the stage and clear of controls at '
        '${scenario.name}', (tester) async {
      await _pumpPreview(
        tester,
        width: scenario.hostWidth,
        viewport: scenario.viewport,
        onPrevious: () {},
        onNext: () {},
      );
      _expectRest(tester);
      final stage = tester.getRect(find.byKey(_previewKey));
      expect(stage.width, closeTo(scenario.hostWidth, 0.01));
      final expectedHeight = CharacterPreview.stageHeight(
        tester.element(find.byType(CharacterPreview)),
      );
      expect(
        stage.height,
        closeTo(expectedHeight, 1.0),
        reason: 'stage height must match CharacterPreview.stageHeight',
      );
      expect(
        stage.height,
        closeTo(scenario.stageHeight, 0.01),
        reason: 'stage height must match the tuned formula at this viewport',
      );

      final square = tester.getRect(_rest());
      expect(
        square.width,
        closeTo(square.height, 0.001),
        reason: 'the pose layer must fill the sprite square',
      );
      expect(square.left, greaterThanOrEqualTo(stage.left - 0.001));
      expect(square.top, greaterThanOrEqualTo(stage.top - 0.001));
      expect(square.right, lessThanOrEqualTo(stage.right + 0.001));
      expect(square.bottom, lessThanOrEqualTo(stage.bottom + 0.001));

      for (final label in const [
        'Previous character',
        'Next character',
        'Pause animation',
      ]) {
        final control = tester.getRect(_control(label));
        expect(control.width, closeTo(44, 0.001), reason: '$label width');
        expect(control.height, closeTo(44, 0.001), reason: '$label height');
        expect(
          square.overlaps(control),
          isFalse,
          reason: '$label must not overlap the square at ${scenario.name}',
        );
      }
    });
  }
}
