import 'dart:ui' show SemanticsAction;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/game_session.dart';
import 'package:orion/game/rules/stage_modifier_rules.dart';
import 'package:orion/game/ui/mission_chrome.dart';
import 'package:orion/game/ui/mission_command_dock.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/orion_finders.dart';
import '../support/command_deck_fixtures.dart';
import '../support/real_fonts.dart';
import '../widget_test.dart' as fixtures;
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/l10n.dart';

const _testSquad = [
  Character.haruto,
  Character.mio,
  Character.jin,
  Character.ren,
  Character.elena,
  Character.tetsuo,
];

Widget railHost({
  int gold = 9999,
  List<Character>? squad,
  Set<Character> deployedMembers = const {},
  ValueChanged<Character>? onPlaceTower,
  ValueChanged<TowerPlacementPreviewEvent>? onPlacementPreviewEvent,
}) {
  return MaterialApp(
    home: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: 375,
        height: 104,
        child: TowerBuildRail(
          phase: GamePhase.build,
          gold: gold,
          // One member per legacy style first (the old rail order) so the
          // cards tests reach for by key stay onscreen at 375dp.
          squad: squad ?? _testSquad,
          squadLevels: const {},
          deployedCharacters: deployedMembers,
          onPlaceTower: onPlaceTower ?? (_) {},
          onPlacementPreviewEvent: onPlacementPreviewEvent,
        ),
      ),
    ),
  );
}

void main() {
  group('scene 1e long-press drag placement preview', () {
    testWidgets('normal physical tap places exactly once, never previews', (
      tester,
    ) async {
      final placed = <Character>[];
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(
        railHost(onPlaceTower: placed.add, onPlacementPreviewEvent: events.add),
      );

      await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));

      expect(placed, [Character.haruto]);
      expect(events, isEmpty);
    });

    testWidgets('semantics tap places exactly once, never previews', (
      tester,
    ) async {
      final placed = <Character>[];
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(
        railHost(onPlaceTower: placed.add, onPlacementPreviewEvent: events.add),
      );
      final handle = tester.ensureSemantics();
      try {
        await tester.pump();
        final data = tester.getSemantics(
          find.bySemanticsLabel(
            RegExp(r'Haruto, rank E, level \d+, ready, cost \d+, affordable'),
          ),
        );
        // ignore: deprecated_member_use
        tester.binding.pipelineOwner.semanticsOwner!.performAction(
          data.id,
          SemanticsAction.tap,
        );
        await tester.pump();

        expect(placed, [Character.haruto]);
        expect(events, isEmpty);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('short press below the long-press threshold never previews', (
      tester,
    ) async {
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
      );
      await tester.pump(kLongPressTimeout - const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pump();

      expect(events, isEmpty);
    });

    testWidgets('horizontal swipe scrolls the rail and never previews', (
      tester,
    ) async {
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

      await tester.drag(
        find.byKey(const ValueKey('tower-card-haruto')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();

      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scrollable.position.pixels, greaterThan(0));
      expect(events, isEmpty);
    });

    testWidgets('long press begins the preview exactly once', (tester) async {
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

      expect(events, hasLength(1));
      expect(events.single, isA<TowerPlacementPreviewBegin>());
      expect(
        (events.single as TowerPlacementPreviewBegin).character,
        Character.haruto,
      );

      // Releasing with no pointer position ever recorded cancels — never a
      // commit at a guessed position.
      await gesture.up();
      await tester.pump();
      expect(events, hasLength(2));
      expect(events.last, isA<TowerPlacementPreviewCancel>());
    });

    testWidgets(
      'long-press drag streams updates, then commits once with the latest '
      'global pointer',
      (tester) async {
        final events = <TowerPlacementPreviewEvent>[];
        await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

        final start = tester.getCenter(
          find.byKey(const ValueKey('tower-card-haruto')),
        );
        final gesture = await tester.startGesture(start);
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await gesture.moveBy(const Offset(40, -30));
        await tester.pump();
        await gesture.moveBy(const Offset(40, -30));
        await tester.pump();
        await gesture.up();
        await tester.pump();

        expect(events.first, isA<TowerPlacementPreviewBegin>());
        final updates = events
            .whereType<TowerPlacementPreviewUpdate>()
            .toList();
        expect(updates, hasLength(2));
        expect(updates.first.globalPosition, start + const Offset(40, -30));
        expect(updates.last.globalPosition, start + const Offset(80, -60));
        expect(events.last, isA<TowerPlacementPreviewCommit>());
        expect(
          (events.last as TowerPlacementPreviewCommit).globalPosition,
          start + const Offset(80, -60),
        );
        expect(events.whereType<TowerPlacementPreviewCommit>(), hasLength(1));
      },
    );

    testWidgets('recognizer cancel clears the preview and never commits', (
      tester,
    ) async {
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      // Stream an update so a later drag end would commit at the last
      // pointer — the exact failure a recognizer cancel must never cause.
      await gesture.moveBy(const Offset(40, -30));
      await tester.pump();

      expect(events.first, isA<TowerPlacementPreviewBegin>());
      expect(events.whereType<TowerPlacementPreviewUpdate>(), isNotEmpty);
      expect(find.text('DROP TO DEPLOY'), findsOneWidget);
      expect(find.text('LIFTED'), findsOneWidget);

      // OS pointer interruption (incoming call, notification shade, app
      // switcher) surfaces as a recognizer cancel, not a drag end.
      await gesture.cancel();
      await tester.pump();

      expect(events.whereType<TowerPlacementPreviewCancel>(), hasLength(1));
      expect(events.whereType<TowerPlacementPreviewCommit>(), isEmpty);
      expect(find.text('DROP TO DEPLOY'), findsNothing);
      expect(find.text('LIFTED'), findsNothing);
    });

    testWidgets(
      'commit lands at the release coordinate, not the last streamed update',
      (tester) async {
        final events = <TowerPlacementPreviewEvent>[];
        await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

        final start = tester.getCenter(
          find.byKey(const ValueKey('tower-card-haruto')),
        );
        final gesture = await tester.startGesture(start, pointer: 7);
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await gesture.moveBy(const Offset(40, -30));
        await tester.pump();

        // A release between drag updates must still commit where the finger
        // lifted, not where the last update happened to land. TestGesture.up
        // has no location, so dispatch the up at a point no update visited.
        final release = start + const Offset(40, -30) + const Offset(5, -5);
        await gesture.updateWithCustomEvent(
          PointerUpEvent(pointer: 7, position: release),
        );
        await tester.pump();

        final commit = events.whereType<TowerPlacementPreviewCommit>().single;
        expect(commit.globalPosition, release);
      },
    );

    testWidgets(
      'a second card dragging concurrently emits nothing and cannot steal '
      'the airborne preview',
      (tester) async {
        final events = <TowerPlacementPreviewEvent>[];
        await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

        final startA = tester.getCenter(
          find.byKey(const ValueKey('tower-card-haruto')),
        );
        final gestureA = await tester.startGesture(startA);
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await gestureA.moveBy(const Offset(40, -30));
        await tester.pump();
        expect(events.whereType<TowerPlacementPreviewBegin>(), hasLength(1));

        // maxSimultaneousDrags is per-card: a second finger on another card
        // still starts a drag. Its events must never reach the preview.
        final gestureB = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('tower-card-elena'))),
          pointer: 2,
        );
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
        await gestureB.moveBy(const Offset(-60, -20));
        await tester.pump();

        // Both drags are genuinely airborne — B's recognizer fired — yet the
        // rail emitted only A's Begin and A's single update.
        expect(find.text('LIFTED'), findsNWidgets(2));
        expect(events.whereType<TowerPlacementPreviewBegin>(), hasLength(1));
        expect(events.whereType<TowerPlacementPreviewUpdate>(), hasLength(1));

        // The source card's key is lifted away while dragging, so release
        // expectations must come from the recorded start position.
        final releaseA = startA + const Offset(40, -30);
        await gestureB.up();
        await gestureA.up();
        await tester.pump();

        // B's release produced no commit; A still commits at its own release.
        final commits = events
            .whereType<TowerPlacementPreviewCommit>()
            .toList();
        expect(commits, hasLength(1));
        expect(commits.single.globalPosition, releaseA);
      },
    );

    testWidgets('deployed member card cannot begin a preview', (tester) async {
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(
        railHost(
          squad: const [Character.haruto],
          deployedMembers: const {Character.haruto},
          onPlacementPreviewEvent: events.add,
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pump();

      expect(events, isEmpty);
    });

    testWidgets('active-wave card cannot begin a preview', (tester) async {
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 375,
              height: 104,
              child: TowerBuildRail(
                phase: GamePhase.wave,
                gold: 9999,
                squad: _testSquad,
                squadLevels: const {},
                deployedCharacters: const {},
                onPlaceTower: (_) {},
                onPlacementPreviewEvent: events.add,
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pump();

      expect(events, isEmpty);
    });

    testWidgets(
      'unaffordable unlocked card may preview; the game authority reports '
      'insufficientGold on validate',
      (tester) async {
        // Affordability is authority-driven: the drag begins and the game's
        // validatePlacement (pinned in orion_defense_game_test.dart) denies
        // with insufficientGold. The UI never reimplements the rule.
        final events = <TowerPlacementPreviewEvent>[];
        await tester.pumpWidget(
          railHost(gold: 0, onPlacementPreviewEvent: events.add),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
        );
        await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

        expect(events, hasLength(1));
        expect(events.single, isA<TowerPlacementPreviewBegin>());

        // The unaffordable feedback states the real need, not fake success.
        expect(find.text('need 50 more'), findsOneWidget);

        await gesture.up();
        await tester.pump();
      },
    );

    testWidgets('LIFTED source and DROP TO DEPLOY appear only while dragging', (
      tester,
    ) async {
      final events = <TowerPlacementPreviewEvent>[];
      await tester.pumpWidget(railHost(onPlacementPreviewEvent: events.add));

      expect(find.text('LIFTED'), findsNothing);
      expect(find.text('DROP TO DEPLOY'), findsNothing);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();

      expect(find.text('LIFTED'), findsOneWidget);
      expect(find.text('DROP TO DEPLOY'), findsOneWidget);

      await gesture.up();
      await tester.pump();

      expect(find.text('LIFTED'), findsNothing);
      expect(find.text('DROP TO DEPLOY'), findsNothing);
    });

    testWidgets('affordable drag feedback shows cost delta to remaining gold', (
      tester,
    ) async {
      await tester.pumpWidget(railHost(gold: 150));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tower-card-haruto'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();

      // Laser costs 50: −50 → 100 remaining.
      expect(find.text('−50 → 100'), findsOneWidget);

      await gesture.up();
      await tester.pump();
    });
  });

  group('squad member cards (HPA-922 task 7)', () {
    List<Character> orderedSquad() => [
      Character.mio,
      Character.haruto,
      Character.hikari,
    ];

    Iterable<OrionAtlasSprite> spritesIn(WidgetTester tester, Key cardKey) {
      return tester
          .widgetList<OrionAtlasSprite>(
            find.descendant(
              of: find.byKey(cardKey),
              matching: find.byType(OrionAtlasSprite),
            ),
          )
          .toList();
    }

    testWidgets('renders one card per squad member in squad order', (
      tester,
    ) async {
      final squad = orderedSquad();
      await tester.pumpWidget(railHost(squad: squad));

      final centers = [
        for (final member in squad)
          tester.getCenter(find.byKey(ValueKey('tower-card-${member.name}'))),
      ];
      for (var i = 1; i < centers.length; i++) {
        expect(
          centers[i].dx,
          greaterThan(centers[i - 1].dx),
          reason: '${squad[i].name} must follow ${squad[i - 1].name}',
        );
      }
      // Exactly one card per member — no style cards or extras exist.
      expect(find.byType(TowerBuildRail), findsOneWidget);
      for (final member in squad) {
        expect(
          find.byKey(ValueKey('tower-card-${member.name}')),
          findsOneWidget,
        );
      }
    });

    testWidgets('each card shows the member face, never the style icon', (
      tester,
    ) async {
      await tester.pumpWidget(railHost(squad: orderedSquad()));

      for (final member in orderedSquad()) {
        final sprites = spritesIn(
          tester,
          ValueKey('tower-card-${member.name}'),
        );
        expect(sprites, isNotEmpty, reason: member.name);
        expect(
          sprites.map((sprite) => sprite.art),
          contains(OrionArt.characterFace(member)),
          reason:
              '${member.name} must paint its own face descriptor '
              '(characters/${member.name}/face.png)',
        );
        expect(
          sprites.map((sprite) => sprite.art),
          isNot(contains(OrionArt.tower(member.style))),
          reason: '${member.name} must not fall back to the style sprite',
        );
      }
    });

    testWidgets('two same-style members map to distinct approved assets', (
      tester,
    ) async {
      // Haruto and Hikari are both Laser style: the shared 512x512 check
      // alone cannot tell their art apart — the cards must resolve the
      // members' own per-ID face descriptors.
      expect(Character.haruto.style, Character.hikari.style);
      await tester.pumpWidget(
        railHost(squad: const [Character.haruto, Character.hikari]),
      );

      final harutoArt = spritesIn(
        tester,
        const ValueKey('tower-card-haruto'),
      ).map((sprite) => sprite.art);
      final hikariArt = spritesIn(
        tester,
        const ValueKey('tower-card-hikari'),
      ).map((sprite) => sprite.art);
      expect(
        OrionArt.characterFace(Character.haruto),
        isNot(same(OrionArt.characterFace(Character.hikari))),
      );
      expect(harutoArt, contains(OrionArt.characterFace(Character.haruto)));
      expect(hikariArt, contains(OrionArt.characterFace(Character.hikari)));
      expect(
        harutoArt,
        isNot(contains(OrionArt.characterFace(Character.hikari))),
      );
    });

    testWidgets('each card carries its rank badge', (tester) async {
      await tester.pumpWidget(railHost(squad: orderedSquad()));

      for (final member in orderedSquad()) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('tower-card-${member.name}')),
            matching: find.text(member.rank.label),
          ),
          findsOneWidget,
          reason: '${member.name} rank ${member.rank.label} must be visible',
        );
      }
    });

    testWidgets('a deployed member reads ON FIELD and places nothing', (
      tester,
    ) async {
      final placed = <Character>[];
      await tester.pumpWidget(
        railHost(
          squad: const [Character.haruto, Character.mio],
          deployedMembers: const {Character.haruto},
          onPlaceTower: placed.add,
        ),
      );

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tower-card-haruto')),
          matching: find.text('ON FIELD'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
      expect(placed, isEmpty);
    });

    testWidgets(
      'compact deployed label is never clipped at 320x568 / 2x text',
      (tester) async {
        // Bundled fonts for real metrics: at 2x the 'ON FIELD' micro label
        // (~96px) is far wider than the name/cost the compact card sized
        // its label slot from (~45px for 'MIO'/'80') — the card must size
        // for whichever label it shows, including on short-name members.
        await loadRealFonts(withMaterialIcons: false);
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomLeft,
                child: SizedBox(
                  width: 320,
                  child: TowerBuildRail(
                    phase: GamePhase.build,
                    gold: 999,
                    squad: const [Character.mio, Character.haruto],
                    squadLevels: const {},
                    deployedCharacters: const {Character.mio, Character.haruto},
                    onPlaceTower: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final onField = find.text('ON FIELD');
        expect(onField, findsNWidgets(2));
        for (final element in onField.evaluate()) {
          final paragraph = element.renderObject! as RenderParagraph;
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: 'ON FIELD must fit its compact card at 2x text',
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets(
    'build rail shows every tower and preserves lock/affordability callbacks',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final placed = <Character>[];
        await tester.pumpWidget(
          MaterialApp(
            home: TowerBuildRail(
              phase: GamePhase.build,
              gold: 0,
              squad: _testSquad,
              squadLevels: const {},
              deployedCharacters: const {},
              onPlaceTower: placed.add,
            ),
          ),
        );

        for (final member in _testSquad) {
          expect(
            find.byKey(ValueKey('tower-card-${member.name}')),
            findsOneWidget,
          );
        }

        await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
        expect(placed, [Character.haruto]);

        await tester.tap(find.byKey(const ValueKey('tower-card-elena')));
        // Elena is in the squad, so her card also reports back — only the
        // game-side validator would reject an unaffordable attempt.
        expect(placed, [Character.haruto, Character.elena]);
        expect(
          find.bySemanticsLabel(
            RegExp(r'Elena, rank B, level \d+, ready, cost \d+, unaffordable'),
          ),
          findsOneWidget,
        );
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets('the rail renders its tiles as solid cards', (tester) async {
    await tester.pumpWidget(railHost());

    expect(find.byType(BackdropFilter), findsNothing);
    final tile = find.descendant(
      of: find.byKey(const ValueKey('tower-card-haruto')),
      matching: find.byType(OrionSurface),
    );
    expect(tile, findsOneWidget);
    expect(tester.widget<OrionSurface>(tile).role, OrionSurfaceRole.card);
  });

  testWidgets('idle dock surfaces carry no frame chrome', (tester) async {
    Future<void> pumpIdle(GameSnapshot snapshot) => tester.pumpWidget(
      MaterialApp(
        home: MissionCommandDock(
          snapshot: snapshot,
          onTogglePause: () {},
          onSpeedSelected: (_) {},
          onToggleAutoStart: () {},
          onStartWave: () {},
          onPlaceTower: (_) {},
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
        ),
      ),
    );

    Finder surfaces() => find.descendant(
      of: find.byType(MissionCommandDock),
      matching: find.byType(OrionSurface),
    );

    // Artboard 1a's dock is two rows during build -- pacing controls, then
    // the tower rail -- so two surfaces, not one.
    await pumpIdle(commandDeckSnapshot());
    final shelf = surfaces()
        .evaluate()
        .map((e) => e.widget as OrionSurface)
        .singleWhere((s) => s.role == OrionSurfaceRole.shelf);
    expect(shelf.topBorderOnly, isTrue);
    expect(shelf.radius, 0);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(
      find.byKey(const ValueKey('command-dock-persistent-rail')),
      findsOneWidget,
    );

    // Once the wave is running there is nothing to build, and the dock
    // collapses back to the single control row.
    await pumpIdle(commandDeckSnapshot(phase: GamePhase.wave));
    expect(surfaces(), findsOneWidget);
    expect(
      find.byKey(const ValueKey('command-dock-persistent-rail')),
      findsNothing,
    );

    // The invariant this test exists for: the reactor button carries its own
    // internal octagon frames, so no OrionSurface chrome may wrap a dock
    // surface in either state.
    expect(
      find.descendant(
        of: find.byType(IdleCommandBar),
        matching: find.byType(OrionSurface),
      ),
      findsNothing,
    );
  });

  testWidgets('rail cards put the cost above the name', (tester) async {
    // The artboard's card template is icon, cost, name -- the cost is the
    // decision, so it outranks the name. Ours had the name above a
    // bolt-prefixed cost.
    await tester.pumpWidget(railHost());

    final card = find.byKey(const ValueKey('tower-card-haruto'));
    final cost = find.descendant(
      of: card,
      matching: find.text(
        '${GameBalance.towerStats(TowerType.laser, level: 1).cost}',
      ),
    );
    final name = find.descendant(
      of: card,
      matching: find.text(
        Character.haruto.displayName(englishL10n).toUpperCase(),
      ),
    );

    expect(
      tester.getCenter(cost).dy,
      lessThan(tester.getCenter(name).dy),
      reason: 'the cost does not sit above the name',
    );
  });

  testWidgets('five art cards fit or peek at 375dp and the rail scrolls', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(railHost());

    final first = tester.getRect(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    final fifth = tester.getRect(
      find.byKey(const ValueKey('tower-card-elena')),
    );
    expect(first.width, 70); // artboard 1a's rail card
    expect(fifth.left, lessThan(375));
    expect(find.byType(Scrollable), findsWidgets);
  });

  testWidgets('build rail cards grow with text scale up to 1.3x', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: railHost(),
      ),
    );

    // The standard vertical card grows with text up to 1.3x.
    final first = tester.getRect(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    expect(first.width, closeTo(70 * 1.3, 0.01));
    expect(find.byType(TowerBuildRail), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large tower cards grow vertically for very large text', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(4)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: SizedBox(
              width: 250,
              child: TowerBuildRail(
                phase: GamePhase.build,
                gold: 999,
                squad: _testSquad,
                squadLevels: const {},
                deployedCharacters: const {},
                onPlaceTower: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final card = tester.getRect(
      find.byKey(const ValueKey('tower-card-haruto')),
    );
    for (final text in [
      'HARUTO',
      '${GameBalance.towerStats(TowerType.laser, level: 1).cost}',
    ]) {
      final bounds = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('tower-card-haruto')),
          matching: find.text(text),
        ),
      );
      expect(bounds.top, greaterThanOrEqualTo(card.top), reason: text);
      expect(bounds.bottom, lessThanOrEqualTo(card.bottom), reason: text);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact card badges never overlap the name at 3x text scale', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(3)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: TowerBuildRail(
              phase: GamePhase.build,
              gold: 999,
              squad: const [Character.haruto, Character.mio],
              squadLevels: const {Character.haruto: 40, Character.mio: 1},
              deployedCharacters: const {},
              onPlaceTower: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardFinder = find.byKey(const ValueKey('tower-card-haruto'));
    final card = tester.getRect(cardFinder);
    final rank = tester.getRect(
      find.descendant(of: cardFinder, matching: find.text('E')),
    );
    final level = tester.getRect(
      find.descendant(of: cardFinder, matching: find.text('LV.40')),
    );
    final name = tester.getRect(
      find.descendant(of: cardFinder, matching: find.text('HARUTO')),
    );
    final price = tester.getRect(
      find.descendant(
        of: cardFinder,
        matching: find.text(
          '${GameBalance.towerStats(TowerType.laser, level: 1).cost}',
        ),
      ),
    );
    expect(rank.overlaps(name), isFalse);
    expect(rank.overlaps(price), isFalse);
    expect(level.overlaps(name), isFalse);
    expect(level.overlaps(price), isFalse);
    expect(rank.right, lessThanOrEqualTo(name.left));
    expect(price.right, lessThanOrEqualTo(level.left));
    expect(rank.top, greaterThanOrEqualTo(card.top));
    expect(level.right, lessThanOrEqualTo(card.right));
    expect(level.bottom, lessThanOrEqualTo(card.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tower prices do not shrink when text scale increases', (
    tester,
  ) async {
    await loadRealFonts(withMaterialIcons: false);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    double previousHeight = 0;
    for (final scale in [1.3, 1.4, 2.0, 3.0]) {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomLeft,
              child: SizedBox(
                width: 250,
                child: TowerBuildRail(
                  phase: GamePhase.build,
                  gold: 999,
                  squad: _testSquad,
                  squadLevels: const {},
                  deployedCharacters: const {},
                  onPlaceTower: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final price = find.descendant(
        of: find.byKey(const ValueKey('tower-card-haruto')),
        matching: find.text('50'),
      );
      final height = tester.getRect(price).height;
      expect(height, greaterThanOrEqualTo(previousHeight), reason: '$scale x');
      previousHeight = height;
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('card semantics distinguish affordable and unaffordable towers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: TowerBuildRail(
            phase: GamePhase.build,
            gold: 50,
            squad: const [Character.haruto, Character.mio],
            squadLevels: const {},
            deployedCharacters: const {},
            onPlaceTower: (_) {},
          ),
        ),
      );

      expect(
        find.bySemanticsLabel(
          RegExp(
            r'Haruto, rank E, level \d+, ready, cost 50, affordable, '
            r'place on selected cell',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'Mio, rank E, level \d+, ready, cost 80, unaffordable, '
            r'place on selected cell',
          ),
        ),
        findsOneWidget,
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'deployed member cards never call placement even with enough gold',
    (tester) async {
      final placed = <Character>[];
      await tester.pumpWidget(
        MaterialApp(
          home: TowerBuildRail(
            phase: GamePhase.build,
            gold: 9999,
            squad: const [Character.haruto],
            squadLevels: const {},
            deployedCharacters: const {Character.haruto},
            onPlaceTower: placed.add,
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
      expect(placed, isEmpty);
    },
  );

  testWidgets('active-wave phase prevents every build callback', (
    tester,
  ) async {
    final placed = <Character>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TowerBuildRail(
          phase: GamePhase.wave,
          gold: 9999,
          squad: _testSquad,
          squadLevels: const {},
          deployedCharacters: const {},
          onPlaceTower: placed.add,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
    await tester.tap(find.byKey(const ValueKey('tower-card-tetsuo')));
    expect(placed, isEmpty);
  });

  testWidgets('idle dock hosts pacing controls and the primary action', (
    tester,
  ) async {
    var pauseTaps = 0;
    var autoTaps = 0;
    var startWaveTaps = 0;
    double? speed;
    await tester.pumpWidget(
      MaterialApp(
        home: MissionCommandDock(
          snapshot: commandDeckSnapshot(),
          onTogglePause: () => pauseTaps += 1,
          onSpeedSelected: (value) => speed = value,
          onToggleAutoStart: () => autoTaps += 1,
          onStartWave: () => startWaveTaps += 1,
          onPlaceTower: (_) {},
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
        ),
      ),
    );

    expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
    expect(findOrionTooltip('Pause'), findsOneWidget);
    // One speed button showing the current speed, not three segments.
    expect(findOrionTooltip('Game speed'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(findOrionTooltip('Auto-start waves'), findsOneWidget);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);
    // World Map left the dock contract; the chrome layer owns it now.
    expect(find.text('Patrol Map'), findsNothing);

    await tester.tap(findOrionTooltip('Game speed'));
    await tester.tap(findOrionTooltip('Auto-start waves'));
    await tester.tap(findOrionTooltip('Start Wave'));
    // Pause is gated off during a plain build phase (no countdown, not
    // paused); the paused variant below proves the callback wiring.
    await tester.tap(findOrionTooltip('Pause'));
    expect((pauseTaps, speed, autoTaps, startWaveTaps), (0, 2.0, 1, 1));
  });

  testWidgets('the Start Wave action is the shared amber OrionPrimaryButton', (
    tester,
  ) async {
    var startWaveTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MissionCommandDock(
          snapshot: commandDeckSnapshot(),
          onTogglePause: () {},
          onSpeedSelected: (_) {},
          onToggleAutoStart: () {},
          onStartWave: () => startWaveTaps += 1,
          onPlaceTower: (_) {},
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
        ),
      ),
    );

    final action = find.descendant(
      of: find.byType(MissionCommandDock),
      matching: find.byType(OrionPrimaryButton),
    );
    expect(
      action,
      findsOneWidget,
      reason:
          'the kit uses one shared amber primary action for Start Wave, '
          'not a bespoke pill',
    );
    expect(
      tester.widget<OrionPrimaryButton>(action).variant,
      OrionButtonVariant.primary,
    );

    final rect = tester.getRect(action);
    expect(rect.height, greaterThanOrEqualTo(48));
    expect(findOrionTooltip('Start Wave'), findsOneWidget);

    final handle = tester.ensureSemantics();
    try {
      expect(
        find.bySemanticsLabel('Start Wave'),
        findsOneWidget,
        reason: 'the shared button keeps the Start Wave accessible label',
      );
    } finally {
      handle.dispose();
    }

    await tester.tap(findOrionTooltip('Start Wave'));
    expect(startWaveTaps, 1);
  });

  testWidgets('idle dock shows Resume while paused', (tester) async {
    var pauseTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: IdleCommandBar(
          snapshot: commandDeckSnapshot(isPaused: true),
          onTogglePause: () => pauseTaps += 1,
          onSpeedSelected: (_) {},
          onToggleAutoStart: () {},
          onStartWave: () {},
        ),
      ),
    );

    expect(findOrionTooltip('Pause'), findsNothing);
    expect(findOrionTooltip('Resume'), findsOneWidget);
    await tester.tap(findOrionTooltip('Resume'));
    expect(pauseTaps, 1);
  });

  testWidgets('World Map action obeys its build-phase gate', (tester) async {
    var mapTaps = 0;
    Widget host({required bool enabled}) => MaterialApp(
      home: Center(
        child: WorldMapAction(enabled: enabled, onWorldMap: () => mapTaps += 1),
      ),
    );

    await tester.pumpWidget(host(enabled: true));
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);
    await tester.tap(findOrionTooltip('Patrol Map'));
    expect(mapTaps, 1);

    await tester.pumpWidget(host(enabled: false));
    await tester.tap(findOrionTooltip('Patrol Map'));
    expect(mapTaps, 1);
  });

  testWidgets('idle dock keeps Start Now visible during the countdown', (
    tester,
  ) async {
    var startWaveTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: IdleCommandBar(
          snapshot: commandDeckSnapshot(
            autoStartEnabled: true,
            autoStartCountdownRemaining: 2.2,
          ),
          onTogglePause: () {},
          onSpeedSelected: (_) {},
          onToggleAutoStart: () {},
          onStartWave: () => startWaveTaps += 1,
        ),
      ),
    );

    expect(findOrionTooltip('Start Wave'), findsNothing);
    expect(findOrionTooltip('Start Now'), findsOneWidget);
    final handle = tester.ensureSemantics();
    try {
      expect(
        find.bySemanticsLabel('Auto-start waves, 3 seconds'),
        findsOneWidget,
      );
    } finally {
      handle.dispose();
    }
    await tester.tap(findOrionTooltip('Start Now'));
    expect(startWaveTaps, 1);
  });

  for (final size in [const Size(390, 844), const Size(360, 640)]) {
    testWidgets('active wave pacing stays on one row at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var autoTaps = 0;
      var pauseTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.bottomCenter,
            child: IdleCommandBar(
              snapshot: commandDeckSnapshot(
                phase: GamePhase.wave,
                waveNumber: 12,
                missionWaveTotal: null,
              ),
              onTogglePause: () => pauseTaps++,
              onSpeedSelected: (_) {},
              onToggleAutoStart: () => autoTaps++,
              onStartWave: () => fail('Active wave cannot be started again'),
            ),
          ),
        ),
      );
      final pause = tester.getRect(findOrionTooltip('Pause'));
      final auto = tester.getRect(findOrionTooltip('Auto-start waves'));
      expect((pause.center.dy - auto.center.dy).abs(), lessThan(4));
      expect(auto.width, greaterThanOrEqualTo(48));
      expect(findOrionTooltip('Wave 12'), findsNothing);
      expect(findOrionTooltip('Start Wave'), findsNothing);
      await tester.tap(findOrionTooltip('Pause'));
      await tester.tap(findOrionTooltip('Auto-start waves'));
      expect((pauseTaps, autoTaps), (1, 1));
    });
  }

  testWidgets('attaching or detaching the wave guide anchor runs no reactor '
      'transition, while a label change still does', (tester) async {
    final guideKey = GlobalKey();
    Widget host(Key? anchorKey, {GameSnapshot? snapshot}) => MaterialApp(
      home: IdleCommandBar(
        snapshot: snapshot ?? commandDeckSnapshot(),
        onTogglePause: () {},
        onSpeedSelected: (_) {},
        onToggleAutoStart: () {},
        onStartWave: () {},
        waveGuideAnchorKey: anchorKey,
      ),
    );

    await tester.pumpWidget(host(null));
    await tester.pumpAndSettle();

    // The switcher child's type AND key stay stable across the guide
    // toggle, so neither direction schedules a transition.
    await tester.pumpWidget(host(guideKey));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(host(null));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);

    // Control: a real label change still animates — the outer keyed
    // wrapper carries the reactor label key, not the pill itself.
    await tester.pumpWidget(
      host(null, snapshot: commandDeckSnapshot(phase: GamePhase.wave)),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
  });

  testWidgets('reduced motion sets the idle reactor transition to zero', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: IdleCommandBar(
            snapshot: commandDeckSnapshot(),
            onTogglePause: () {},
            onSpeedSelected: (_) {},
            onToggleAutoStart: () {},
            onStartWave: () {},
          ),
        ),
      ),
    );

    final switcher = tester.widget<AnimatedSwitcher>(
      find.byKey(const ValueKey('idle-command-reactor-transition')),
    );
    expect(switcher.duration, Duration.zero);
  });

  testWidgets(
    'primary and World Map actions keep 48dp targets and invoke once',
    (tester) async {
      var startWaveTaps = 0;
      var mapTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IdleCommandBar(
                snapshot: commandDeckSnapshot(),
                onTogglePause: () {},
                onSpeedSelected: (_) {},
                onToggleAutoStart: () {},
                onStartWave: () => startWaveTaps += 1,
              ),
              WorldMapAction(enabled: true, onWorldMap: () => mapTaps += 1),
            ],
          ),
        ),
      );

      final startRect = tester.getRect(findOrionTooltip('Start Wave'));
      expect(startRect.width, greaterThanOrEqualTo(48));
      expect(startRect.height, greaterThanOrEqualTo(48));
      await tester.tap(findOrionTooltip('Start Wave'));
      expect(startWaveTaps, 1);

      final mapRect = tester.getRect(findOrionTooltip('Patrol Map'));
      expect(mapRect.width, greaterThanOrEqualTo(48));
      expect(mapRect.height, greaterThanOrEqualTo(48));
      await tester.tap(findOrionTooltip('Patrol Map'));
      expect(mapTaps, 1);
    },
  );

  testWidgets('primary and World Map semantics tap fires each callback once', (
    tester,
  ) async {
    var startWaveTaps = 0;
    var mapTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IdleCommandBar(
              snapshot: commandDeckSnapshot(),
              onTogglePause: () {},
              onSpeedSelected: (_) {},
              onToggleAutoStart: () {},
              onStartWave: () => startWaveTaps += 1,
            ),
            WorldMapAction(enabled: true, onWorldMap: () => mapTaps += 1),
          ],
        ),
      ),
    );

    final handle = tester.ensureSemantics();
    try {
      await tester.pump();
      final startData = tester.getSemantics(
        find.bySemanticsLabel('Start Wave'),
      );
      // ignore: deprecated_member_use
      tester.binding.pipelineOwner.semanticsOwner!.performAction(
        startData.id,
        SemanticsAction.tap,
      );
      expect(startWaveTaps, 1);

      final mapData = tester.getSemantics(find.bySemanticsLabel('Patrol Map'));
      // ignore: deprecated_member_use
      tester.binding.pipelineOwner.semanticsOwner!.performAction(
        mapData.id,
        SemanticsAction.tap,
      );
      expect(mapTaps, 1);
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'active waves omit the duplicate action and disable World Map semantics',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IdleCommandBar(
                snapshot: commandDeckSnapshot(phase: GamePhase.wave),
                onTogglePause: () {},
                onSpeedSelected: (_) {},
                onToggleAutoStart: () {},
                onStartWave: () {},
              ),
              WorldMapAction(enabled: false, onWorldMap: () {}),
            ],
          ),
        ),
      );

      final handle = tester.ensureSemantics();
      try {
        await tester.pump();
        expect(find.bySemanticsLabel('Wave 1 of 8'), findsNothing);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Patrol Map')),
          matchesSemantics(
            label: 'Patrol Map',
            tooltip: '',
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
        );
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets('primary and World Map labels survive text scale 3.0', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(3.0)),
          child: child!,
        ),
        home: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IdleCommandBar(
              snapshot: commandDeckSnapshot(),
              onTogglePause: () {},
              onSpeedSelected: (_) {},
              onToggleAutoStart: () {},
              onStartWave: () {},
            ),
            WorldMapAction(enabled: true, onWorldMap: () {}),
          ],
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(findOrionTooltip('Start Wave'), findsOneWidget);
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);
  });

  testWidgets('dock prioritizes selected tower over selected cell and idle', (
    tester,
  ) async {
    const tower = PlacedTower(
      id: 7,
      character: Character.haruto,
      position: GridPosition(2, 3),
    );
    final callbacks = <String, VoidCallback>{
      'startWave': () {},
      'placeTower': () {},
      'upgrade': () {},
      'specialize': () {},
      'targeting': () {},
      'sell': () {},
    };

    Widget dock(GameSnapshot snapshot) {
      return MaterialApp(
        home: MissionCommandDock(
          snapshot: snapshot,
          onTogglePause: () {},
          onSpeedSelected: (_) {},
          onToggleAutoStart: () {},
          onStartWave: callbacks['startWave']!,
          onPlaceTower: (_) => callbacks['placeTower']!(),
          onUpgrade: callbacks['upgrade']!,
          onTargetingChanged: (_) => callbacks['targeting']!(),
          onSell: callbacks['sell']!,
        ),
      );
    }

    await tester.pumpWidget(
      dock(
        commandDeckSnapshot(
          selectedCell: const GridPosition(1, 1),
          selectedTower: tower,
          selectedTowerStats: GameBalance.towerStats(
            tower.type,
            level: tower.level,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);

    await tester.pumpWidget(
      dock(commandDeckSnapshot(selectedCell: const GridPosition(1, 1))),
    );
    expect(find.byKey(const ValueKey('command-dock-build')), findsOneWidget);

    await tester.pumpWidget(dock(commandDeckSnapshot()));
    expect(find.byKey(const ValueKey('command-dock-idle')), findsOneWidget);
  });

  testWidgets('dock transition honors reduced motion', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MissionCommandDock(
            snapshot: commandDeckSnapshot(),
            onTogglePause: () {},
            onSpeedSelected: (_) {},
            onToggleAutoStart: () {},
            onStartWave: () {},
            onPlaceTower: (_) {},
            onUpgrade: () {},
            onTargetingChanged: (_) {},
            onSell: () {},
          ),
        ),
      ),
    );

    final switcher = tester.widget<AnimatedSwitcher>(
      find.byKey(const ValueKey('mission-command-dock-transition')),
    );
    expect(switcher.duration, Duration.zero);
  });

  testWidgets(
    'idle dock is compact and quiet while the primary action is a wide '
    'filled pill',
    (tester) async {
      await loadRealFonts(withMaterialIcons: false);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 390,
              child: IdleCommandBar(
                snapshot: commandDeckSnapshot(),
                onTogglePause: () {},
                onSpeedSelected: (_) {},
                onToggleAutoStart: () {},
                onStartWave: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final dockRect = tester.getRect(find.byType(IdleCommandBar));
      expect(dockRect.height, lessThanOrEqualTo(80));
      expect(
        find.descendant(
          of: find.byType(IdleCommandBar),
          matching: find.byType(OrionSurface),
        ),
        findsNothing,
      );

      // Start Wave is the dominant, wide, filled action: 48-56dp tall,
      // clearly wider than a quarter of the dock, filled cyan with dark
      // content.
      final startRect = tester.getRect(findOrionTooltip('Start Wave'));
      expect(
        startRect.height,
        inInclusiveRange(48, 56),
        reason:
            'Start Wave is ${startRect.height}px tall; the primary action '
            'must be a 48-56dp control.',
      );
      expect(
        startRect.width,
        // The dock's own horizontal chrome (deck margins, surface padding,
        // border) is not part of the action row; the pill must dominate the
        // row's content width.
        greaterThanOrEqualTo((dockRect.width - 40) / 4),
        reason:
            'Start Wave width ${startRect.width} must dominate the dock '
            'action row.',
      );
      final fill = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: findOrionTooltip('Start Wave'),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final gradient =
          (fill.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors, orionPrimaryFill.colors);
    },
  );

  group('tower card guide anchor (HPA-413 unlock tips)', () {
    testWidgets('wraps exactly the requested card and keeps taps working', (
      tester,
    ) async {
      final anchorKey = GlobalKey();
      final placed = <Character>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 375,
              height: 104,
              child: TowerBuildRail(
                phase: GamePhase.build,
                gold: 9999,
                squad: _testSquad,
                squadLevels: const {},
                deployedCharacters: const {},
                onPlaceTower: placed.add,
                towerCardGuideAnchor: (
                  character: Character.haruto,
                  anchorKey: anchorKey,
                ),
              ),
            ),
          ),
        ),
      );

      // The anchor is an ancestor of the Haruto card — and of no other.
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('tower-card-haruto')),
          matching: find.byKey(anchorKey),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('tower-card-mio')),
          matching: find.byKey(anchorKey),
        ),
        findsNothing,
      );
      // The wrapper never swallows the card's own tap.
      await tester.tap(find.byKey(const ValueKey('tower-card-haruto')));
      expect(placed, [Character.haruto]);
    });

    testWidgets('persistent idle rail never carries the anchor key', (
      tester,
    ) async {
      final anchorKey = GlobalKey();
      Widget dock(GameSnapshot snapshot) => MaterialApp(
        home: MissionCommandDock(
          snapshot: snapshot,
          onTogglePause: () {},
          onSpeedSelected: (_) {},
          onToggleAutoStart: () {},
          onStartWave: () {},
          onPlaceTower: (_) {},
          onUpgrade: () {},
          onTargetingChanged: (_) {},
          onSell: () {},
          towerCardGuideAnchor: (
            character: Character.elena,
            anchorKey: anchorKey,
          ),
        ),
      );

      // Idle dock: the persistent rail is present, the anchor is not.
      await tester.pumpWidget(dock(commandDeckSnapshot()));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('command-dock-persistent-rail')),
        findsOneWidget,
      );
      expect(find.byKey(anchorKey), findsNothing);

      // Selected-cell branch mounts with the anchor...
      await tester.pumpWidget(
        dock(
          commandDeckSnapshot(
            selectedCell: const GridPosition(1, 1),
            squad: const [Character.haruto, Character.mio, Character.elena],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(anchorKey), findsOneWidget);

      // ...and the AnimatedSwitcher transition back to the idle branch
      // must never mount the same GlobalKey on both branches.
      await tester.pumpWidget(dock(commandDeckSnapshot()));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(anchorKey), findsNothing);
    });

    testWidgets('all eight cards build eagerly in one scrollable row', (
      tester,
    ) async {
      await tester.pumpWidget(railHost());

      // CustomScrollView carries the semanticChildCount the replaced
      // ListView inferred, so screen readers still announce "of 8" — a
      // bare SingleChildScrollView cannot report the collection size.
      final scroll = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(scroll.semanticChildCount, _testSquad.length);
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(find.byType(ListView), findsNothing);
      // At 375 logical pixels the last card is offscreen — yet every one
      // of the eight cards is already built, so the guide can anchor and
      // reveal any of them.
      for (final member in _testSquad) {
        expect(
          find.byKey(ValueKey('tower-card-${member.name}')),
          findsOneWidget,
          reason: member.name,
        );
      }
    });

    testWidgets('each card restores indexed semantics and repaint '
        'isolation', (tester) async {
      await tester.pumpWidget(railHost());

      // The eager Row replaced ListView for guide anchoring; these
      // wrappers restore the per-card behavior it provided for free —
      // "item N of 8" announcements and repaint isolation.
      for (final (index, member) in _testSquad.indexed) {
        final indexed = find.byWidgetPredicate(
          (widget) => widget is IndexedSemantics && widget.index == index,
        );
        expect(
          find.ancestor(
            of: find.byKey(ValueKey('tower-card-${member.name}')),
            matching: indexed,
          ),
          findsOneWidget,
          reason: member.name,
        );
        expect(
          find
              .ancestor(of: indexed, matching: find.byType(RepaintBoundary))
              .first,
          findsOneWidget,
          reason: member.name,
        );
      }
    });

    testWidgets('a drag in the edge padding strip still scrolls the rail', (
      tester,
    ) async {
      await tester.pumpWidget(railHost());

      // The padding belongs to the scrollable, so its 14px lead-in is
      // part of the gesture area — when it wrapped the scrollable the
      // strip was a dead zone and the first card clipped.
      final railOrigin = tester.getTopLeft(find.byType(TowerBuildRail));
      await tester.dragFrom(
        railOrigin + const Offset(7, 52),
        const Offset(-160, 0),
      );
      await tester.pumpAndSettle();

      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scrollable.position.pixels, greaterThan(0));
    });

    testWidgets(
      'reveals the anchored offscreen card once and never fights the user',
      (tester) async {
        final anchorKey = GlobalKey();
        Widget host(({Character character, Key anchorKey})? anchor) =>
            MaterialApp(
              home: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: 375,
                  height: 104,
                  child: TowerBuildRail(
                    phase: GamePhase.build,
                    gold: 9999,
                    squad: _testSquad,
                    squadLevels: const {},
                    deployedCharacters: const {},
                    onPlaceTower: (_) {},
                    towerCardGuideAnchor: anchor == null
                        ? null
                        : (character: anchor.character, anchorKey: anchorKey),
                  ),
                ),
              ),
            );

        double pixels() => tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels;

        // Mounting with an offscreen Drone Bay anchor scrolls it into view.
        await tester.pumpWidget(
          host((character: Character.tetsuo, anchorKey: anchorKey)),
        );
        await tester.pumpAndSettle();
        final revealedPixels = pixels();
        expect(revealedPixels, greaterThan(0));
        final railTop = tester
            .getTopLeft(find.byKey(const ValueKey('tower-card-tetsuo')))
            .dy;
        expect(railTop, greaterThanOrEqualTo(0));

        // The user scrolls back: a parent rebuild with the SAME activation
        // must never re-scroll (no fighting the player).
        await tester.drag(
          find.byKey(const ValueKey('tower-card-tetsuo')),
          const Offset(400, 0),
        );
        await tester.pumpAndSettle();
        final afterUserScroll = pixels();
        expect(afterUserScroll, lessThan(revealedPixels));
        await tester.pumpWidget(
          host((character: Character.tetsuo, anchorKey: anchorKey)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(pixels(), afterUserScroll);
      },
    );
  });

  group('wave-phase status readouts', () {
    Widget dockHost(GameSnapshot snapshot) => MaterialApp(
      home: MissionCommandDock(
        snapshot: snapshot,
        onTogglePause: () {},
        onSpeedSelected: (_) {},
        onToggleAutoStart: () {},
        onStartWave: () {},
        onPlaceTower: (_) {},
        onUpgrade: () {},
        onTargetingChanged: (_) {},
        onSell: () {},
      ),
    );

    GameSnapshot waveSnapshot({String stageId = 'outpost-alpha'}) {
      final session = GameSession.initial(
        stage: OrionCampaign.stageById(stageId),
      );
      session.startWave();
      return session.snapshot();
    }

    testWidgets(
      'an active wave exposes progress, hostiles-remaining and clear-bonus '
      'readouts with live values',
      (tester) async {
        final wave = OrionCampaign.stageOne.waves.first;
        await tester.pumpWidget(dockHost(waveSnapshot()));
        await tester.pump();

        expect(
          find.byKey(const ValueKey('mission-wave-progress')),
          findsOneWidget,
          reason: 'the wave presentation must carry a live progress readout',
        );
        final hostiles = find.byKey(
          const ValueKey('mission-hostiles-remaining'),
        );
        expect(hostiles, findsOneWidget);
        expect(
          find.descendant(
            of: hostiles,
            matching: find.textContaining('${wave.enemyCount}'),
          ),
          findsOneWidget,
          reason:
              'a fresh wave must show every hostile still unresolved, not '
              'an invented count',
        );

        final bonus = find.byKey(const ValueKey('mission-clear-bonus'));
        expect(bonus, findsOneWidget);
        expect(
          find.descendant(
            of: bonus,
            matching: find.textContaining('${wave.clearBonus}'),
          ),
          findsOneWidget,
          reason:
              'Ember Road wave 1 clears for ${wave.clearBonus} gold and '
              'the dock must show that reward while the wave runs',
        );
      },
    );

    testWidgets(
      'the clear-bonus readout shows the effective modifier-adjusted reward',
      (tester) async {
        final stage = OrionCampaign.stageById('void-bastion');
        final expected = StageModifierRules.effectiveClearBonus(
          baseClearBonus: stage.waves.first.clearBonus,
          stageModifiers: stage.modifiers,
        );
        expect(
          stage.modifiers,
          contains(StageModifier.enhancedClearBonus),
          reason: 'fixture drift: this stage must keep the bonus modifier',
        );
        expect(
          expected,
          isNot(stage.waves.first.clearBonus),
          reason: 'fixture drift: the modifier must change the reward',
        );

        await tester.pumpWidget(dockHost(waveSnapshot(stageId: stage.id)));
        await tester.pump();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('mission-clear-bonus')),
            matching: find.textContaining('$expected'),
          ),
          findsOneWidget,
          reason:
              'enhancedClearBonus lifts wave 1 to $expected; the readout '
              'must show the effective reward, not the script value',
        );
      },
    );

    testWidgets('the progress readout carries a semantic value', (
      tester,
    ) async {
      await tester.pumpWidget(dockHost(waveSnapshot()));
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mission-wave-progress')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                (widget.properties.value?.isNotEmpty ?? false),
          ),
        ),
        findsOneWidget,
        reason:
            'a bare gradient bar is unreadable to semantics; the progress '
            'readout must expose its value',
      );
    });

    testWidgets('endless waves keep all three readouts', (tester) async {
      final session = GameSession.initial(mode: RunMode.endless);
      session.startWave();
      await tester.pumpWidget(dockHost(session.snapshot()));
      await tester.pump();

      for (final key in [
        'mission-wave-progress',
        'mission-hostiles-remaining',
        'mission-clear-bonus',
      ]) {
        expect(
          find.byKey(ValueKey(key)),
          findsOneWidget,
          reason:
              'endless waves still have progress, unresolved hostiles and '
              'a clear reward — $key must render',
        );
      }

      expect(
        find.descendant(
          of: find.byType(MissionCommandDock),
          matching: find.textContaining(RegExp(r'/\s*\d')),
        ),
        findsNothing,
        reason:
            'endless has no scripted wave total; a finite "/N" denominator '
            'would recycle stage-one pacing that does not exist here',
      );
      expect(
        find.text('Wave ${session.snapshot().waveNumber}'),
        findsOneWidget,
        reason: 'the strip must still label the running endless wave',
      );
    });

    testWidgets('the readouts stay out of the build-phase dock', (
      tester,
    ) async {
      await tester.pumpWidget(dockHost(commandDeckSnapshot()));
      await tester.pump();

      for (final key in [
        'mission-wave-progress',
        'mission-hostiles-remaining',
        'mission-clear-bonus',
      ]) {
        expect(
          find.byKey(ValueKey(key)),
          findsNothing,
          reason: '$key is wave-phase information, not build intel',
        );
      }
    });

    for (final (label, cell) in [
      ('an empty buildable cell', const GridPosition(4, 5)),
      ('a path cell', const GridPosition(7, 10)),
    ]) {
      testWidgets(
        'selecting $label during an active wave keeps the wave readouts',
        (tester) async {
          final session = GameSession.initial(stage: OrionCampaign.stageOne);
          session.startWave();
          final snapshot = session.snapshot(selectedCell: cell);
          expect(
            snapshot.waveHostilesTotal,
            isNotNull,
            reason: 'fixture sanity: the wave must still be running',
          );

          await tester.pumpWidget(dockHost(snapshot));
          await tester.pump();

          for (final key in [
            'mission-wave-progress',
            'mission-hostiles-remaining',
            'mission-clear-bonus',
          ]) {
            expect(
              find.byKey(ValueKey(key)),
              findsOneWidget,
              reason:
                  'wave readouts are status, not build actions — selecting '
                  '$label mid-wave must not hide $key behind the build rail',
            );
          }
        },
      );
    }

    testWidgets('a wave snapshot with no selection still exposes the readouts '
        '(control for the selection variants)', (tester) async {
      final session = GameSession.initial(stage: OrionCampaign.stageOne);
      session.startWave();
      await tester.pumpWidget(dockHost(session.snapshot()));
      await tester.pump();

      for (final key in [
        'mission-wave-progress',
        'mission-hostiles-remaining',
        'mission-clear-bonus',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
    });

    testWidgets(
      'board taps through the page keep wave readouts while a cell is '
      'selected mid-wave, and restore them after deselect',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        OrionDefenseGame? game;
        await tester.pumpWidget(
          fixtures.testGamePage(onGameCreated: (created) => game = created),
        );
        await tester.pumpAndSettle();
        await fixtures.startStageFromBriefing(tester);
        await tester.pump();
        await tester.pump();

        const readoutKeys = [
          'mission-wave-progress',
          'mission-hostiles-remaining',
          'mission-clear-bonus',
        ];

        game!.startWave();
        await tester.pump();
        await tester.pump();
        for (final key in readoutKeys) {
          expect(
            find.byKey(ValueKey(key)),
            findsOneWidget,
            reason: 'fixture sanity: a running wave must show $key',
          );
        }

        game!.handleBoardTap(game!.boardCellCenter(const GridPosition(4, 5)));
        await tester.pump();
        await tester.pump();
        expect(
          game!.snapshot.selectedCell,
          const GridPosition(4, 5),
          reason: 'fixture sanity: the board tap must select the cell',
        );
        for (final key in readoutKeys) {
          expect(
            find.byKey(ValueKey(key)),
            findsOneWidget,
            reason:
                'selecting a build cell swaps the dock to the rail; the '
                'wave readouts must survive — $key vanished',
          );
        }

        game!.handleBoardTap(game!.boardCellCenter(const GridPosition(7, 10)));
        await tester.pump();
        await tester.pump();
        expect(
          game!.snapshot.selectedCell,
          const GridPosition(7, 10),
          reason: 'fixture sanity: the path-cell tap must select the cell',
        );
        for (final key in readoutKeys) {
          expect(
            find.byKey(ValueKey(key)),
            findsOneWidget,
            reason:
                'selecting a path cell swaps the dock the same way; the '
                'wave readouts must survive — $key vanished',
          );
        }

        game!.handleBoardTap(const Offset(-1000, -1000));
        await tester.pump();
        await tester.pump();
        expect(
          game!.snapshot.selectedCell,
          isNull,
          reason: 'fixture sanity: tapping off-board must deselect',
        );
        for (final key in readoutKeys) {
          expect(
            find.byKey(ValueKey(key)),
            findsOneWidget,
            reason: '$key must be back once the selection clears',
          );
        }
      },
    );
  });
}
