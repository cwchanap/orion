import 'dart:ui' show Tristate;

import 'package:flame/flame.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/codex/codex_data.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/character_preview.dart';
import 'package:orion/game/ui/codex_view.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_menu_shell.dart';
import 'package:orion/game/ui/orion_surface.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/game/util/format.dart';
import 'package:orion/l10n/app_localizations.dart';

import '../support/orion_finders.dart';
import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/codex_text.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';

void main() {
  testWidgets(
    'renders the four section chips and Characters content by default',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CodexView(progress: CampaignProgress(), onBack: () {}),
        ),
      );

      for (final chip in const ['Characters', 'Enemies', 'Effects', 'Stages']) {
        expect(find.text(chip), findsWidgets);
      }
      // Default section is Characters: the first member's tile appears.
      expect(find.text('Hikari'), findsWidgets);
    },
  );

  testWidgets('tapping Enemies shows the enemy section', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );
    await tester.tap(find.text('Enemies'));
    await tester.pumpAndSettle();
    // Assert the basic drone's role description — authored prose rendered only
    // on the enemy card. The enemy label ('Walkers') collides with the Drone
    // Bay stat-row key in the Towers section, so it can't distinguish sections.
    final basicDrone = CodexData.enemies.firstWhere(
      (e) => e.archetype == EnemyArchetype.basicDrone,
    );
    expect(find.text(basicDrone.roleDescription(englishL10n)), findsOneWidget);
  });

  testWidgets('tapping Effects shows the effects section', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );
    await tester.tap(find.text('Effects'));
    await tester.pumpAndSettle();
    // 'Armor Shred' (capital S) is unique to the effects glossary; the
    // specialty-line stat key is 'Armor shred' (lowercase).
    expect(find.text('Armor Shred'), findsOneWidget);
  });

  testWidgets('tapping Stages shows the stages section', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );
    await tester.tap(find.text('Stages'));
    await tester.pumpAndSettle();
    // The first stage card title is '<name> (<mapLabel>)'.
    expect(find.textContaining('Ember Road'), findsOneWidget);
  });

  // Regression: switching chips must not carry one section's scroll offset
  // into another, and returning to a section must restore its prior offset.
  // The offset is read via the section ListView's own controller, looked up
  // by PageStorageKey (never find.byType(Scrollable) — once search lands, the
  // TextField's EditableText adds another Scrollable).
  testWidgets('retains each section scroll offset when switching chips', (
    tester,
  ) async {
    // Short viewport so the gallery overflows and can actually scroll.
    tester.view.physicalSize = const Size(360, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );

    // Scroll Characters (section 0) to a nonzero offset.
    await tester.drag(
      find.byKey(const PageStorageKey<int>(0)),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    final charactersOffset = tester
        .widget<ListView>(find.byKey(const PageStorageKey<int>(0)))
        .controller!
        .offset;
    expect(charactersOffset, greaterThan(0));

    // Enemies (section 1) begins at zero despite Characters' nonzero offset.
    await tester.tap(find.text('Enemies'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ListView>(find.byKey(const PageStorageKey<int>(1)))
          .controller!
          .offset,
      0,
    );

    // Returning to Characters restores its prior offset.
    await tester.tap(find.text('Characters'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ListView>(find.byKey(const PageStorageKey<int>(0)))
          .controller!
          .offset,
      charactersOffset,
    );
  });

  testWidgets('back button invokes onBack', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(
          progress: CampaignProgress(),
          onBack: () => pressed = true,
        ),
      ),
    );
    await tester.tap(findOrionTooltip('Back'));
    expect(pressed, isTrue);
  });

  testWidgets('the shared shell shows a Codex tab that reports selection', (
    tester,
  ) async {
    final selected = <OrionMenuDestination>[];
    await tester.pumpWidget(
      MaterialApp(
        home: OrionMenuShell(
          destination: OrionMenuDestination.sectors,
          medalEarned: 0,
          medalTotal: 15,
          scrip: 0,
          onDestinationSelected: selected.add,
          onOpenSettings: () {},
          child: const SizedBox.expand(),
        ),
      ),
    );
    expect(findOrionTooltip('Codex'), findsOneWidget);
    await tester.tap(findOrionTooltip('Codex'));
    expect(selected, [OrionMenuDestination.codex]);
  });

  testWidgets('renders every section without overflow on a narrow surface', (
    tester,
  ) async {
    // 360 x 640 logical surface (spec §10.3).
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );

    for (final chip in const ['Characters', 'Enemies', 'Effects', 'Stages']) {
      await tester.tap(find.text(chip));
      await tester.pumpAndSettle();
    }

    expect(tester.takeException(), isNull);
  });

  // Regression: StageDefinition.rewardLabel already prefixes uncleared rewards with
  // "Reward: "; the codex must not also key the row with "Reward" and produce
  // "Reward Reward: +30 Gold".
  testWidgets(
    'uncleared side stage reward renders without duplicated Reward wording',
    (tester) async {
      final progress = CampaignProgress(); // salvage-rift locked + uncleared
      await tester.pumpWidget(
        MaterialApp(
          home: CodexView(progress: progress, onBack: () {}),
        ),
      );
      await tester.tap(find.text('Stages'));
      await tester.pumpAndSettle();

      final salvageRift = OrionCampaign.stages.firstWhere(
        (s) => s.id == 'salvage-rift',
      );
      final expected = salvageRift.rewardLabel(englishL10n, isCleared: false);
      expect(expected, 'Reward: +${GameBalance.salvageRiftGoldBonus} Gold');
      expect(find.text(expected!), findsOneWidget);
      // No keyed-row duplication.
      expect(find.textContaining('Reward Reward'), findsNothing);
    },
  );

  // Pin the three status badge labels specified by the feature contract.
  testWidgets('status badges render Locked / Unlocked / Cleared', (
    tester,
  ) async {
    // outpost-alpha cleared => Cleared; nebula-relay (dep cleared, not cleared
    // itself) => Unlocked; aurora-gate (dep asteroid-foundry not cleared) =>
    // Locked. All three badges appear in one Stages view.
    final progress = CampaignProgress(
      bestResultsByStageId: {
        OrionCampaign.stageOneId: const StageResult(
          medal: StageMedal.clear,
          bestBaseHealth: 0,
        ),
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: progress, onBack: () {}),
      ),
    );
    await tester.tap(find.text('Stages'));
    await tester.pumpAndSettle();

    expect(find.text('Cleared'), findsOneWidget);
    expect(find.text('Unlocked'), findsOneWidget);
    expect(find.text('Locked'), findsWidgets);
    // The old non-contract label must be gone.
    expect(find.text('Open'), findsNothing);
  });

  // ---------------------------------------------------------------------
  // Search (HPA-753). Helpers and new-behavior tests.
  // ---------------------------------------------------------------------

  Widget codexHost({TextScaler? textScaler}) => MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: textScaler == null
        ? null
        : (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
    home: CodexView(progress: CampaignProgress(), onBack: () {}),
  );

  // Tall surface so every lazy list card is built and negative assertions
  // only inspect entries that are visible without filtering.
  Future<void> pumpCodex(
    WidgetTester tester, {
    Size size = const Size(800, 10000),
    TextScaler? textScaler,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(codexHost(textScaler: textScaler));
    await tester.pumpAndSettle();
  }

  final searchField = find.byType(TextField);

  String queryText(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).controller.text;

  bool searchFocused(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

  ScrollController sectionController(WidgetTester tester, int section) => tester
      .widget<ListView>(find.byKey(PageStorageKey<int>(section)))
      .controller!;

  double maxExtent(WidgetTester tester, int section) =>
      sectionController(tester, section).position.maxScrollExtent;

  // Fixed pumps instead of pumpAndSettle: a focused field's blinking caret
  // schedules frames forever, and iOS overscroll needs time to decay.
  Future<void> dragResultList(WidgetTester tester, int section) async {
    await tester.drag(
      find.byKey(PageStorageKey<int>(section)),
      const Offset(0, -40),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('searching members filters to matching tiles only', (
    tester,
  ) async {
    await pumpCodex(tester);
    // Precondition: Hikari's tile is visible without filtering.
    expect(find.text('Hikari'), findsOneWidget);

    await tester.enterText(searchField, 'gravity');
    await tester.pump();

    expect(find.text('Hikari'), findsNothing);
    expect(find.text('Ren'), findsOneWidget);
  });

  testWidgets('query matching ignores case and surrounding whitespace', (
    tester,
  ) async {
    await pumpCodex(tester);
    await tester.enterText(searchField, '  GRAVITY  ');
    await tester.pump();

    expect(find.text('Ren'), findsOneWidget);
    expect(find.text('Hikari'), findsNothing);
  });

  testWidgets('a signature match surfaces the owning member card', (
    tester,
  ) async {
    await pumpCodex(tester);
    expect(find.text('Ren'), findsOneWidget);

    await tester.enterText(searchField, 'pulse');
    await tester.pump();

    // Haruto (owner of the Steady Volley signature) is the single result.
    expect(find.text('Haruto'), findsOneWidget);
    expect(find.text('Ren'), findsNothing);
  });

  testWidgets('the trait glossary sits on a panel like the rest of the Codex', (
    tester,
  ) async {
    await pumpCodex(tester);
    await tester.tap(find.text('Enemies'));
    await tester.pumpAndSettle();

    final glossary = find.byKey(const ValueKey('codex-trait-glossary'));
    expect(glossary, findsOneWidget);
    expect(tester.widget(glossary), isA<OrionSurface>());
    expect(
      find.descendant(
        of: glossary,
        matching: find.text(EnemyTrait.swarm.label(englishL10n)),
      ),
      findsOneWidget,
    );

    // No trait matches: the panel goes with its lines instead of staying empty.
    await tester.enterText(searchField, 'bruiser');
    await tester.pump();
    expect(
      find.descendant(
        of: glossary,
        matching: find.text(EnemyTrait.armored.label(englishL10n)),
      ),
      findsNothing,
    );
    await tester.enterText(searchField, 'zzz-no-such-entry');
    await tester.pump();
    expect(glossary, findsNothing);
  });

  testWidgets('enemies search filters trait glossary and cards independently', (
    tester,
  ) async {
    await pumpCodex(tester);
    await tester.tap(find.text('Enemies'));
    await tester.pumpAndSettle();
    expect(find.text('Walkers'), findsOneWidget); // visible without filtering

    // Trait-only hit: the glossary line stays, enemy cards and divider go.
    await tester.enterText(searchField, 'large numbers');
    await tester.pump();
    expect(find.text(EnemyTrait.swarm.label(englishL10n)), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
    expect(find.text('Walkers'), findsNothing);

    // Enemy-only hit: the card stays, glossary and divider go.
    await tester.tap(findOrionTooltip('Clear'));
    await tester.pump();
    await tester.enterText(searchField, 'bruiser');
    await tester.pump();
    expect(find.text(EnemyTrait.heavy.label(englishL10n)), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
    expect(find.text(EnemyTrait.armored.label(englishL10n)), findsNothing);

    // Both groups hit: the divider shows iff both sets are nonempty.
    await tester.tap(findOrionTooltip('Clear'));
    await tester.pump();
    await tester.enterText(searchField, 'plated');
    await tester.pump();
    expect(find.byType(Divider), findsOneWidget);
    expect(
      find.text(EnemyArchetype.armoredDrone.label(englishL10n)),
      findsOneWidget,
    );
    expect(find.text(EnemyTrait.armored.label(englishL10n)), findsWidgets);
  });

  testWidgets('effects Used-by lines name playable members and signatures', (
    tester,
  ) async {
    await pumpCodex(tester);
    await tester.tap(find.text('Effects'));
    await tester.pumpAndSettle();
    for (final effect in CodexData.effects) {
      if (effect.relatedCharacters.isEmpty) continue;
      final usedBy =
          'Used by: ${effect.relatedCharacters.map((m) => '${m.displayName(englishL10n)} (${m.signatureName(englishL10n)})').join(', ')}';
      expect(
        find.text(usedBy),
        findsWidgets,
        reason: '${effect.effect.name} must name its members and signatures',
      );
    }
    // Unplayable combat variants must never surface as an owner.
    for (final unused in [
      'Hunter Bay',
      'Overload Relay',
      'Replicator Nanites',
      'Crush Well',
    ]) {
      expect(find.textContaining(unused), findsNothing);
    }
  });

  testWidgets('effects search filters the effect glossary', (tester) async {
    await pumpCodex(tester);
    await tester.tap(find.text('Effects'));
    await tester.pumpAndSettle();
    expect(find.text('Slow'), findsOneWidget); // visible without filtering

    await tester.enterText(searchField, 'chain');
    await tester.pump();

    expect(find.text('Chain Lightning'), findsOneWidget);
    expect(find.text('Slow'), findsNothing);
  });

  testWidgets('stages search filters stage cards', (tester) async {
    await pumpCodex(tester);
    await tester.tap(find.text('Stages'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ember Road'), findsOneWidget);

    await tester.enterText(searchField, 'rail yard');
    await tester.pump();

    expect(find.textContaining('Frozen Rail Yard'), findsOneWidget);
    expect(find.textContaining('Ember Road'), findsNothing);
  });

  testWidgets('zero results render an in-list no-matches message', (
    tester,
  ) async {
    await pumpCodex(tester);
    await tester.enterText(searchField, 'zzzz');
    await tester.pump();

    expect(find.text('No matches in Characters'), findsOneWidget);
    // The section ListView is retained (not swapped for a Center), so the
    // zero-result list keeps its key, controller and drag behavior.
    expect(find.byKey(const PageStorageKey<int>(0)), findsOneWidget);

    await tester.tap(find.text('Effects'));
    await tester.pumpAndSettle();
    await tester.enterText(searchField, 'zzzz');
    await tester.pump();
    expect(find.text('No matches in Effects'), findsOneWidget);
  });

  testWidgets('no-matches message is centered in the results area', (
    tester,
  ) async {
    await pumpCodex(tester);
    await tester.enterText(searchField, 'zzzz');
    await tester.pump();

    // Centered, the message shrink-wraps its glyphs inside the list slot;
    // left-aligned, its Text box is stretched to the full slot width.
    final messageWidth = tester
        .getSize(find.text('No matches in Characters'))
        .width;
    final listWidth = tester
        .getSize(find.byKey(const PageStorageKey<int>(0)))
        .width;
    expect(messageWidth, lessThan(listWidth / 2));
    expect(
      tester.getCenter(find.text('No matches in Characters')).dx,
      closeTo(
        tester.getCenter(find.byKey(const PageStorageKey<int>(0))).dx,
        0.1,
      ),
    );
  });

  testWidgets('clear action restores the full list', (tester) async {
    await pumpCodex(tester);
    await tester.enterText(searchField, 'gravity');
    await tester.pump();
    expect(find.text('Hikari'), findsNothing);

    await tester.tap(findOrionTooltip('Clear'));
    await tester.pump();

    expect(queryText(tester), '');
    expect(find.text('Hikari'), findsOneWidget);
    // The optional Clear action disappears once the field is empty.
    expect(findOrionTooltip('Clear'), findsNothing);
  });

  testWidgets('changing the query resets the active section scroll offset', (
    tester,
  ) async {
    await pumpCodex(tester, size: const Size(800, 600));
    await tester.drag(
      find.byKey(const PageStorageKey<int>(0)),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(sectionController(tester, 0).offset, greaterThan(0));

    await tester.enterText(searchField, 'gravity');
    await tester.pump();

    expect(sectionController(tester, 0).offset, 0);
  });

  // The shell hosts the Codex by in-place view swap (no Navigator), so a
  // bare PageStorageKey would park offsets in the app-long root route bucket.
  // Reopening the Codex must start each section from the top again, like the
  // pre-search view did, while offsets still survive chip switches within a
  // visit (previous test).
  testWidgets('reopening the codex resets section scroll offsets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var showCodex = true;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => showCodex
              ? CodexView(
                  progress: CampaignProgress(),
                  onBack: () => setState(() => showCodex = false),
                )
              : TextButton(
                  onPressed: () => setState(() => showCodex = true),
                  child: const Text('Open Codex'),
                ),
        ),
      ),
    );

    // Scroll Characters (section 0) down, then leave and reopen the Codex.
    await tester.drag(
      find.byKey(const PageStorageKey<int>(0)),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(sectionController(tester, 0).offset, greaterThan(0));

    await tester.tap(findOrionTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Codex'));
    await tester.pumpAndSettle();

    // A fresh visit begins at the top, not at the stored route-bucket offset.
    expect(sectionController(tester, 0).offset, 0);
  });

  testWidgets(
    "switching tabs with an active query keeps other sections' offsets",
    (tester) async {
      await pumpCodex(tester, size: const Size(800, 600));
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const PageStorageKey<int>(1)),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      final enemiesOffset = sectionController(tester, 1).offset;
      expect(enemiesOffset, greaterThan(0));

      // Filtering on Characters resets only that section's scroll.
      await tester.tap(find.text('Characters'));
      await tester.pumpAndSettle();
      await tester.enterText(searchField, 'gravity');
      await tester.pump();
      expect(sectionController(tester, 0).offset, 0);

      // Returning to Enemies clears the query but restores its prior offset.
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();
      expect(queryText(tester), '');
      expect(sectionController(tester, 1).offset, enemiesOffset);
    },
  );

  testWidgets(
    'switching tabs with an active query resets the searched section scroll offset on return',
    (tester) async {
      await pumpCodex(tester, size: const Size(360, 420));

      // Search and scroll within the filtered results. A broad query keeps
      // enough tiles for the short list to scroll.
      await tester.enterText(searchField, 'a');
      await tester.pump();
      expect(maxExtent(tester, 0), greaterThan(0));
      await tester.drag(
        find.byKey(const PageStorageKey<int>(0)),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(sectionController(tester, 0).offset, greaterThan(0));

      // Switching away clears the query.
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();
      expect(queryText(tester), '');

      // Returning to Characters shows the full list reset to the top.
      await tester.tap(find.text('Characters'));
      await tester.pumpAndSettle();
      expect(sectionController(tester, 0).offset, 0);
    },
  );

  testWidgets(
    're-tapping the selected chip keeps the query; a different chip clears it',
    (tester) async {
      await pumpCodex(tester);
      await tester.tap(searchField);
      await tester.pump();
      await tester.enterText(searchField, 'gravity');
      await tester.pump();
      expect(searchFocused(tester), isTrue);

      // Re-tap the already-selected Characters chip: query and focus survive.
      await tester.tap(find.text('Characters'));
      await tester.pump();
      expect(queryText(tester), 'gravity');
      expect(searchFocused(tester), isTrue);
      expect(find.text('Ren'), findsOneWidget);

      // A different chip clears the query and shows the full enemy list.
      await tester.tap(find.text('Enemies'));
      await tester.pump();
      expect(queryText(tester), '');
      expect(searchFocused(tester), isFalse);
      final basicDrone = CodexData.enemies.firstWhere(
        (e) => e.archetype == EnemyArchetype.basicDrone,
      );
      expect(
        find.text(basicDrone.roleDescription(englishL10n)),
        findsOneWidget,
      );

      // The query filters only the active section's own data.
      await tester.enterText(searchField, 'brute');
      await tester.pump();
      expect(find.text('Drone Bay'), findsNothing); // member, other section
      expect(
        find.text(EnemyArchetype.heavyDrone.label(englishL10n)),
        findsOneWidget,
      );
      expect(find.text('Walkers'), findsNothing); // basic drone filtered out
      expect(find.byType(Divider), findsOneWidget); // trait + cards both hit
    },
  );

  // Mouse (and web touch) taps outside the field unfocus it on pointer-down
  // through EditableText's tap-outside default action, before _selectSection's
  // re-tap guard runs. The chips must sit inside the field's tap region so a
  // re-tap of the selected chip cannot steal focus on those devices.
  testWidgets('mouse re-tap of the selected chip keeps query and focus', (
    tester,
  ) async {
    await pumpCodex(tester);
    await tester.tap(searchField);
    await tester.pump();
    await tester.enterText(searchField, 'gravity');
    await tester.pump();
    expect(searchFocused(tester), isTrue);

    // One long-lived mouse pointer for every tap below (a fresh pointer with
    // the same id trips MouseTracker while the previous one is connected).
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    Future<void> mouseTap(Finder target) async {
      await mouse.down(tester.getCenter(target));
      await mouse.up();
      await tester.pump();
    }

    // Re-tap the already-selected Characters chip: query and focus survive.
    await mouseTap(find.text('Characters'));
    expect(queryText(tester), 'gravity');
    expect(searchFocused(tester), isTrue);

    // A different chip still clears the query and drops focus explicitly.
    await mouseTap(find.text('Enemies'));
    expect(queryText(tester), '');
    expect(searchFocused(tester), isFalse);
  });

  // Short surface with a faked software keyboard: the search
  // chrome must stay clamped and usable at large text scales.
  testWidgets('keyboard-open short surface stays usable at 2x and 3x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.reset);
    // Widget finders cannot see the semantics tree: assert the search label
    // and the no-results message are actually exposed (exactly once) to
    // assistive technology, not merely rendered. Disposed in the body: the
    // binding verifies handles before addTearDown callbacks run.
    final semantics = tester.ensureSemantics();

    for (final scaler in const [TextScaler.linear(2), TextScaler.linear(3)]) {
      // The previous iteration ended on another chip; state survives the
      // repump, so return to a known section (and empty query) first.
      if (scaler != const TextScaler.linear(2)) {
        await tester.tap(find.text('Characters'));
        await tester.pump();
      }
      await tester.pumpWidget(codexHost(textScaler: scaler));
      await tester.pump();

      // Exactly one accessible search label, reflecting the section.
      expect(find.bySemanticsLabel('Search characters'), findsOneWidget);

      // No-results message is announced while the keyboard is up.
      await tester.enterText(searchField, 'zzzz');
      await tester.pump();
      expect(find.bySemanticsLabel('No matches in Characters'), findsOneWidget);

      // The Clear tooltip is usable and restores the list.
      await tester.tap(findOrionTooltip('Clear'));
      await tester.pump();
      expect(find.text('Hikari'), findsOneWidget);

      // Switching tabs keeps the compact chrome overflow-free.
      await tester.tap(find.text('Enemies'));
      await tester.pump();
      expect(find.bySemanticsLabel('Search enemies'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    semantics.dispose();
  });

  // Landscape phone with the keyboard up leaves ~160dp — the shell chrome
  // must not push the tab bar off screen while search has focus.
  testWidgets('keyboard-open landscape keeps the shell tab bar reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 360);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    addTearDown(tester.view.reset);
    final selected = <OrionMenuDestination>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: OrionMenuShell(
          destination: OrionMenuDestination.codex,
          medalEarned: 0,
          medalTotal: 21,
          scrip: 0,
          onDestinationSelected: selected.add,
          onOpenSettings: () {},
          child: CodexView(
            progress: CampaignProgress(),
            embeddedInMenuShell: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();

    // The ~90dp body leaves no room for a results row, but the field keeps
    // the query and the shell must not error while it is focused.
    expect(queryText(tester), 'zzzz');
    // Re-tapping the focused field is the real-user path that displays the
    // collapsed caret handle (SelectionChangedCause.tap); settling lets its
    // fade-in finish so the overlay is fully displayed.
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    expect(editable.selectionOverlay!.handlesAreVisible, isTrue);

    // The handle must be genuinely displayed — a real, non-empty gesture
    // target — yet sit entirely above the shell's tab bar.
    final tabs = tester.getRect(findOrionTooltip('Patrol Map'));
    final handleRects = [
      for (final target in tester.widgetList<RawGestureDetector>(
        find.descendant(
          of: find.byType(CompositedTransformFollower),
          matching: find.byType(RawGestureDetector),
        ),
      ))
        tester.getRect(find.byWidget(target)),
    ];
    final visibleHandles = handleRects.where((rect) => !rect.isEmpty).toList();
    expect(
      visibleHandles,
      isNotEmpty,
      reason: 'a displayed selection handle must keep its hit target',
    );
    for (final rect in visibleHandles) {
      expect(
        rect.bottom,
        lessThanOrEqualTo(tabs.top),
        reason:
            'a visible selection handle must not overlap the tab bar: '
            '$rect vs $tabs',
      );
    }

    // And it must still work: dragging the caret handle left moves the
    // caret — real touch selection adjustment, not a visual prop.
    final caretBefore = editable.textEditingValue.selection.baseOffset;
    await tester.dragFrom(visibleHandles.first.center, const Offset(-36, 0));
    await tester.pumpAndSettle();
    expect(
      editable.textEditingValue.selection.baseOffset,
      lessThan(caretBefore),
      reason: 'dragging the caret handle must adjust the selection',
    );

    expect(
      tabs.bottom,
      lessThanOrEqualTo(360 - 200),
      reason:
          'the tab bar must remain above the keyboard, not overflow '
          'below it: $tabs',
    );
    await tester.tap(findOrionTooltip('Patrol Map'));
    expect(selected, [OrionMenuDestination.sectors]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('result cards keep full text scale outside the clamped chrome', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final cardLabel = find.text('Hikari');
    final chromeLabel = find.text('Search characters');

    await tester.pumpWidget(codexHost());
    await tester.pump();
    final cardAt1x = tester.getSize(cardLabel).height;
    final chromeAt1x = tester.getSize(chromeLabel).height;

    await tester.pumpWidget(codexHost(textScaler: const TextScaler.linear(3)));
    await tester.pump();
    final cardAt3x = tester.getSize(cardLabel).height;
    final chromeAt3x = tester.getSize(chromeLabel).height;

    // The scrolling card body scales fully (3x)...
    expect(cardAt3x, greaterThan(cardAt1x * 2.5));
    // ...while the header/chips/search chrome stays clamped near 1.15x.
    expect(chromeAt3x, lessThan(chromeAt1x * 1.35));
  });

  // A user drag on the results must dismiss the keyboard even when the list
  // cannot scroll (Android clamps, iOS bounces); a programmatic scroll start
  // must not. Parametrized per platform.
  Future<void> dragDismissScenarios(WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    // The faked keyboard stays up for every populated drag below: unfocus
    // must not depend on the (never-shrinking) fake viewInsets.
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.reset);

    // Empty zero-scroll-extent result list: drag start must unfocus.
    await tester.pumpWidget(codexHost());
    await tester.pump();
    await tester.enterText(searchField, 'zzzz');
    await tester.pump();
    expect(maxExtent(tester, 0), 0); // precondition: cannot scroll
    expect(searchFocused(tester), isTrue);
    await dragResultList(tester, 0);
    expect(searchFocused(tester), isFalse);

    // Short populated result list on the keyboard-open surface. The single
    // 'pierce' card may overflow the inset viewport — only the user-drag
    // unfocus matters here, not the scroll extent.
    await tester.tap(find.text('Effects'));
    await tester.pump();
    await tester.enterText(searchField, 'pierce');
    await tester.pump();
    expect(find.text('Pierce'), findsOneWidget); // precondition: one card
    expect(searchFocused(tester), isTrue);
    await dragResultList(tester, 2);
    expect(searchFocused(tester), isFalse);

    // Ordinary scrollable result list, still with the keyboard up.
    await tester.tap(findOrionTooltip('Clear'));
    await tester.pump();
    expect(maxExtent(tester, 2), greaterThan(0));
    await tester.tap(searchField);
    await tester.pump();
    expect(searchFocused(tester), isTrue);
    await dragResultList(tester, 2);
    expect(searchFocused(tester), isFalse);

    // A programmatic scroll start (no dragDetails) keeps focus.
    await tester.tap(searchField);
    await tester.pump();
    expect(searchFocused(tester), isTrue);
    sectionController(tester, 2).jumpTo(10);
    await tester.pump();
    expect(searchFocused(tester), isTrue);

    // Empty-list drag also unfocuses at a large text scale, where the tiny
    // inset viewport may even scroll the no-matches message itself.
    await tester.pumpWidget(codexHost(textScaler: const TextScaler.linear(3)));
    await tester.pump();
    await tester.tap(find.text('Characters'));
    await tester.pump();
    await tester.enterText(searchField, 'zzzz');
    await tester.pump();
    expect(searchFocused(tester), isTrue);
    await dragResultList(tester, 0);
    expect(searchFocused(tester), isFalse);

    // Additional coverage without the fake inset: a short populated list and
    // an empty no-matches list that genuinely cannot scroll, at 1x and 3x.
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpWidget(codexHost());
    await tester.pump();
    await tester.tap(find.text('Effects'));
    await tester.pump();
    await tester.enterText(searchField, 'pierce');
    await tester.pump();
    expect(maxExtent(tester, 2), 0); // precondition: single short card
    expect(searchFocused(tester), isTrue);
    await dragResultList(tester, 2);
    expect(searchFocused(tester), isFalse);

    await tester.tap(find.text('Characters'));
    await tester.pump();
    await tester.pumpWidget(codexHost(textScaler: const TextScaler.linear(3)));
    await tester.pump();
    await tester.enterText(searchField, 'zzzz');
    await tester.pump();
    expect(maxExtent(tester, 0), 0); // precondition: cannot scroll
    expect(searchFocused(tester), isTrue);
    await dragResultList(tester, 0);
    expect(searchFocused(tester), isFalse);
  }

  Future<void> verifyDragDismissesKeyboard(
    WidgetTester tester,
    TargetPlatform platform,
  ) async {
    debugDefaultTargetPlatformOverride = platform;
    // Reset inside the body: the binding checks debug variables before
    // addTearDown callbacks would run.
    try {
      await dragDismissScenarios(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('drag on results dismisses the keyboard on android', (
    tester,
  ) async {
    await verifyDragDismissesKeyboard(tester, TargetPlatform.android);
  });

  testWidgets('drag on results dismisses the keyboard on ios', (tester) async {
    await verifyDragDismissesKeyboard(tester, TargetPlatform.iOS);
  });

  group('command-deck tabs, tiles and detail (HPA-699)', () {
    Finder tabText(String label) => find.text(label);

    Rect tabRect(WidgetTester tester, String label) => tester.getRect(
      find.ancestor(of: tabText(label), matching: find.byType(InkWell)),
    );

    testWidgets('the four tabs form a single segmented row', (tester) async {
      await pumpCodex(tester, size: const Size(390, 844));
      const labels = ['Characters', 'Enemies', 'Effects', 'Stages'];

      final top = tabRect(tester, labels.first).top;
      for (final label in labels) {
        expect(
          tabRect(tester, label).top,
          closeTo(top, 1),
          reason: '$label must sit on the single tab row',
        );
      }

      expect(
        find.ancestor(of: tabText('Characters'), matching: find.byType(Wrap)),
        findsNothing,
        reason: 'the seg row keeps tabs on one line; Wrap may wrap them',
      );
      for (final label in labels) {
        expect(
          find.ancestor(
            of: tabText(label),
            matching: find.byWidgetPredicate(
              (widget) => widget is Expanded || widget is Flexible,
            ),
          ),
          findsWidgets,
          reason: 'each seg cell takes an equal flex share (flex: 1)',
        );
      }
    });

    testWidgets('the tab row stays a single line at 360x640', (tester) async {
      await pumpCodex(tester, size: const Size(360, 640));
      const labels = ['Characters', 'Enemies', 'Effects', 'Stages'];
      final top = tabRect(tester, labels.first).top;
      for (final label in labels) {
        expect(
          tabRect(tester, label).top,
          closeTo(top, 1),
          reason: 'the seg row must not fold to a second line at 360 wide',
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('tiles live inside the retained section list', (tester) async {
      await pumpCodex(tester, size: const Size(390, 844));
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('codex-tile-hikari')),
          matching: find.byKey(const PageStorageKey<int>(0)),
        ),
        findsOneWidget,
      );
    });

    testWidgets('searching filters tiles, not just cards', (tester) async {
      await pumpCodex(tester, size: const Size(390, 844));
      await tester.enterText(searchField, 'gravity');
      await tester.pump();
      expect(find.byKey(const ValueKey('codex-tile-ren')), findsOneWidget);
      expect(find.byKey(const ValueKey('codex-tile-hikari')), findsNothing);
    });
  });

  group('command-deck fix round 1 (HPA-699)', () {
    Finder tileFinder(Character member) =>
        find.byKey(ValueKey('codex-tile-${member.name}'));

    Finder enemyTileFinder(EnemyArchetype archetype) =>
        find.byKey(ValueKey('codex-enemy-tile-${archetype.name}'));

    bool breaksInsideWord(
      WidgetTester tester,
      Finder textFinder,
      TextScaler scaler,
    ) {
      final widget = tester.widget<Text>(textFinder);
      final painter = TextPainter(
        text: TextSpan(text: widget.data ?? '', style: widget.style),
        textAlign: widget.textAlign ?? TextAlign.start,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: widget.maxLines,
        ellipsis: widget.overflow == TextOverflow.ellipsis ? '…' : null,
        locale: widget.locale,
        strutStyle: widget.strutStyle,
        textHeightBehavior: widget.textHeightBehavior,
        textWidthBasis: widget.textWidthBasis ?? TextWidthBasis.parent,
      )..layout(maxWidth: tester.getSize(textFinder).width);
      final text = painter.text!.toPlainText();
      var offset = 0;
      while (offset < text.length) {
        final line = painter.getLineBoundary(TextPosition(offset: offset));
        if (line.isCollapsed || line.end >= text.length) {
          return false;
        }
        final endsCleanly = text[line.end - 1] == ' ' || text[line.end] == ' ';
        if (!endsCleanly) {
          return true;
        }
        offset = line.end;
      }
      return false;
    }

    Set<String> paintSignature(WidgetTester tester, Finder scope) {
      final signature = <String>{};
      final decorated = find.descendant(
        of: scope,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox ||
              widget is Container ||
              widget is Material ||
              widget is PhysicalModel ||
              widget is PhysicalShape ||
              widget is Ink ||
              widget is CustomPaint ||
              widget is Opacity ||
              widget is AnimatedOpacity,
        ),
      );
      for (final element in decorated.evaluate()) {
        final widget = element.widget;
        if (widget is DecoratedBox) {
          signature.add('DecoratedBox:${widget.decoration}');
        } else if (widget is Container) {
          signature.add('Container:${widget.decoration}:${widget.color}');
        } else if (widget is Material) {
          signature.add(
            'Material:${widget.type}:${widget.color}:${widget.elevation}:'
            '${widget.borderRadius}:${widget.shape}',
          );
        } else if (widget is PhysicalModel) {
          signature.add(
            'PhysicalModel:${widget.color}:${widget.elevation}:${widget.shape}',
          );
        } else if (widget is PhysicalShape) {
          signature.add('PhysicalShape:${widget.color}:${widget.elevation}');
        } else if (widget is Ink) {
          signature.add('Ink:${widget.decoration}');
        } else if (widget is CustomPaint) {
          signature.add(
            'CustomPaint:${widget.painter?.runtimeType}:'
            '${widget.foregroundPainter?.runtimeType}',
          );
        } else if (widget is Opacity) {
          signature.add('Opacity:${widget.opacity}');
        } else if (widget is AnimatedOpacity) {
          signature.add('AnimatedOpacity');
        }
      }
      return signature;
    }

    for (final (scale, enemy) in [
      (1.0, EnemyArchetype.armoredDrone),
      (3.0, EnemyArchetype.armoredDrone),
      (3.0, EnemyArchetype.regenHeavyDrone),
    ]) {
      testWidgets(
        'enemy selection reveals ${enemy.label(englishL10n)} at ${scale}x',
        (tester) async {
          await loadRealFonts();
          await pumpCodex(
            tester,
            size: const Size(360, 640),
            textScaler: TextScaler.linear(scale),
          );
          await tester.tap(find.text('Enemies'));
          await tester.pumpAndSettle();
          final list = find.byKey(const PageStorageKey<int>(1));
          final scrollable = find.descendant(
            of: list,
            matching: find.byType(Scrollable),
          );
          final target = enemyTileFinder(enemy);
          await tester.scrollUntilVisible(
            target,
            200,
            scrollable: scrollable,
            maxScrolls: 100,
          );
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
          final heading = find.descendant(
            of: find.byKey(const ValueKey('codex-enemy-detail')),
            matching: find.text(enemy.label(englishL10n).toUpperCase()),
          );
          expect(heading, findsOneWidget);
          expect(
            tester.getRect(heading).top,
            greaterThanOrEqualTo(tester.getRect(list).top),
          );
          expect(
            tester.getRect(heading).bottom,
            lessThanOrEqualTo(tester.getRect(list).bottom),
          );
        },
      );
    }

    testWidgets('enemy list exposes its scroll position at 3x', (tester) async {
      await loadRealFonts();
      await pumpCodex(
        tester,
        size: const Size(360, 640),
        textScaler: const TextScaler.linear(3),
      );
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();
      final list = find.byKey(const PageStorageKey<int>(1));
      final state = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      expect(state.position.maxScrollExtent, greaterThan(0));
      final scrollbar = find.ancestor(
        of: list,
        matching: find.byWidgetPredicate(
          (widget) => widget is Scrollbar && widget.thumbVisibility == true,
        ),
      );
      expect(scrollbar, findsOneWidget);
    });

    testWidgets('enemy glossary labels stay readable at 3x', (tester) async {
      await loadRealFonts();
      await pumpCodex(
        tester,
        size: const Size(360, 640),
        textScaler: const TextScaler.linear(3),
      );
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();
      final armored = find.text('Scrap-plated').first;
      expect(
        breaksInsideWord(tester, armored, const TextScaler.linear(3)),
        isFalse,
        reason: 'The trait name should not break in the middle of a word.',
      );
    });

    for (final size in const [Size(390, 844), Size(360, 640)]) {
      for (final scaler in const [TextScaler.linear(1), TextScaler.linear(3)]) {
        testWidgets('every tile paints its full label at ${size.width.toInt()}x'
            '${size.height.toInt()} text x${scaler.scale(1).round()}', (
          tester,
        ) async {
          await loadRealFonts();
          await pumpCodex(tester, size: size, textScaler: scaler);
          for (final entry in CodexData.characters) {
            final tile = tileFinder(entry.character);
            await tester.ensureVisible(tile);
            final label = find.descendant(
              of: tile,
              matching: find.text(entry.label(englishL10n)),
            );
            expect(
              label,
              findsOneWidget,
              reason: '${entry.character.name} tile must show its label',
            );
            final paragraph = tester.renderObject<RenderParagraph>(label);
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason:
                  '${entry.label(englishL10n)} truncates inside its fixed-column tile '
                  'at $size text x${scaler.scale(1).round()} — the full '
                  'member name must paint',
            );
            expect(
              breaksInsideWord(tester, label, scaler),
              isFalse,
              reason:
                  '${entry.label(englishL10n)} breaks mid-word inside its tile at $size '
                  'text x${scaler.scale(1).round()} — the name may wrap at '
                  'spaces or grow the tile, never split a word',
            );
          }
        });

        testWidgets('the rank chip never covers the name at '
            '${size.width.toInt()}x${size.height.toInt()} text '
            'x${scaler.scale(1).round()}', (tester) async {
          await loadRealFonts();
          await pumpCodex(tester, size: size, textScaler: scaler);
          for (final entry in CodexData.characters) {
            final tile = tileFinder(entry.character);
            await tester.ensureVisible(tile);
            final badge = find.descendant(
              of: tile,
              matching: find.text(entry.character.rank.label),
            );
            expect(badge, findsOneWidget);
            final chip = tester.getRect(
              find.ancestor(of: badge, matching: find.byType(Container)).first,
            );
            final tileRect = tester.getRect(tile);
            expect(
              tileRect.contains(chip.topLeft) &&
                  tileRect.contains(chip.bottomRight),
              isTrue,
              reason: 'the rank chip must stay inside the tile',
            );
            final band = tester.getRect(
              find.descendant(
                of: tile,
                matching: find.byKey(const ValueKey('codex-tile-band')),
              ),
            );
            expect(
              band.top,
              greaterThanOrEqualTo(chip.bottom),
              reason: '${entry.character.name}: the name band reaches the chip',
            );
          }
        });
      }

      testWidgets('every tab keeps a 48dp target at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpCodex(tester, size: size);
          for (final label in const [
            'Characters',
            'Enemies',
            'Effects',
            'Stages',
          ]) {
            final rect = tester.getRect(find.bySemanticsLabel(label));
            expect(
              rect.width,
              greaterThanOrEqualTo(48),
              reason:
                  '$label is ${rect.width.toStringAsFixed(1)}dp wide — '
                  'below the 48dp touch floor at $size',
            );
            expect(
              rect.height,
              greaterThanOrEqualTo(48),
              reason:
                  '$label is ${rect.height.toStringAsFixed(1)}dp tall — '
                  'below the 48dp touch floor at $size',
            );
          }
        } finally {
          handle.dispose();
        }
      });
    }

    testWidgets('the tabs announce selection, grouping and focus support', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpCodex(tester, size: const Size(390, 844));
        final missing = <String>[];
        for (final label in const [
          'Characters',
          'Enemies',
          'Effects',
          'Stages',
        ]) {
          final node = tester.getSemantics(find.bySemanticsLabel(label));
          final data = node.getSemanticsData();
          if (data.flagsCollection.isButton != true) {
            missing.add('$label: button flag');
          }
          if (data.flagsCollection.isInMutuallyExclusiveGroup != true) {
            missing.add('$label: mutually-exclusive-group flag');
          }
          if (data.flagsCollection.isFocused == Tristate.none) {
            missing.add('$label: focus state');
          }
          if (data.actions & SemanticsAction.tap.index == 0) {
            missing.add('$label: tap action');
          }
        }
        if (tester
                .getSemantics(find.bySemanticsLabel('Characters'))
                .getSemanticsData()
                .flagsCollection
                .isSelected !=
            Tristate.isTrue) {
          missing.add('Characters: selected state (active tab)');
        }
        if (tester
                .getSemantics(find.bySemanticsLabel('Enemies'))
                .getSemanticsData()
                .flagsCollection
                .isSelected !=
            Tristate.isFalse) {
          missing.add('Enemies: unselected state (inactive tab)');
        }
        expect(
          missing,
          isEmpty,
          reason:
              'each tab is one cell of a segmented control — it must '
              'announce as a button, publish focus and selection state, '
              'declare the mutually-exclusive group and offer a tap '
              'action: $missing',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('semantics activation switches each tab section', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpCodex(tester, size: const Size(390, 844));
        final sectionChecks = <String, Pattern>{
          'Characters': 'Hikari',
          'Enemies': 'Standard fodder',
          'Effects': 'Chain Lightning',
          'Stages': 'Ember Road',
        };
        for (final entry in sectionChecks.entries) {
          final node = tester.getSemantics(find.bySemanticsLabel(entry.key));
          node.owner!.performAction(node.id, SemanticsAction.tap);
          await tester.pump();
          expect(
            find.textContaining(entry.value),
            findsWidgets,
            reason:
                'semantics-activating the ${entry.key} tab must show the '
                '${entry.key} section',
          );
        }
      } finally {
        handle.dispose();
      }
    });

    testWidgets('keyboard focus and activation reach the tabs', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpCodex(tester, size: const Size(390, 844));

        Future<void> tabTo(String label) async {
          for (var i = 0; i < 10; i += 1) {
            final focused =
                tester
                    .getSemantics(find.bySemanticsLabel(label))
                    .getSemanticsData()
                    .flagsCollection
                    .isFocused ==
                Tristate.isTrue;
            if (focused) return;
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
          }
          fail('$label never received keyboard focus within 10 Tab presses');
        }

        await tabTo('Enemies');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(
          find.byKey(const PageStorageKey<int>(1)),
          findsOneWidget,
          reason: 'Enter must activate the focused Enemies tab',
        );

        await tabTo('Effects');
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          find.byKey(const PageStorageKey<int>(2)),
          findsOneWidget,
          reason: 'Space must activate the focused Effects tab',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('a focused tab paints a visible treatment', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpCodex(tester, size: const Size(390, 844));
        final tabScope = find.ancestor(
          of: find.text('Enemies'),
          matching: find.byType(InkWell),
        );
        expect(tabScope, findsOneWidget);
        final before = paintSignature(tester, tabScope);
        for (var i = 0; i < 10; i += 1) {
          final focused =
              tester
                  .getSemantics(find.bySemanticsLabel('Enemies'))
                  .getSemanticsData()
                  .flagsCollection
                  .isFocused ==
              Tristate.isTrue;
          if (focused) break;
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(
          tester
              .getSemantics(find.bySemanticsLabel('Enemies'))
              .getSemanticsData()
              .flagsCollection
              .isFocused,
          Tristate.isTrue,
          reason: 'the Enemies tab must hold keyboard focus for this check',
        );
        await tester.pump();
        expect(
          paintSignature(tester, tabScope),
          isNot(equals(before)),
          reason:
              'keyboard focus changes nothing the eye can see — the tab '
              'needs a focus-driven border, overlay or tint INSIDE its own '
              'paint, since InkWell ink hides behind the opaque rail fill',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('a focused tile paints a visible treatment', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpCodex(tester, size: const Size(390, 844));
        final tile = tileFinder(Character.akane);
        final before = paintSignature(tester, tile);
        var focused = false;
        for (var i = 0; i < 14; i += 1) {
          focused =
              tester
                  .getSemantics(
                    find.byWidgetPredicate(
                      (widget) =>
                          widget is Semantics &&
                          widget.properties.label == 'Akane, rank A',
                    ),
                  )
                  .getSemanticsData()
                  .flagsCollection
                  .isFocused ==
              Tristate.isTrue;
          if (focused) break;
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(
          focused,
          isTrue,
          reason:
              'the Akane tile never received keyboard focus within 14 '
              'Tab presses — tiles must be focusable targets',
        );
        await tester.pump();
        expect(
          paintSignature(tester, tile),
          isNot(equals(before)),
          reason:
              'keyboard focus changes nothing the eye can see on the '
              'Akane tile — it needs a focus-driven border, overlay or '
              'tint INSIDE its own paint, since InkWell ink hides behind '
              'the opaque tile surface',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('enemy entries render as sprite tiles backed by existing art', (
      tester,
    ) async {
      await pumpCodex(tester);
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();
      for (final entry in CodexData.enemies) {
        final tile = enemyTileFinder(entry.archetype);
        expect(
          tile,
          findsOneWidget,
          reason: 'the ${entry.archetype.name} enemy tile is missing',
        );
        expect(
          find.descendant(
            of: tile,
            matching: find.text(entry.label(englishL10n)),
          ),
          findsOneWidget,
          reason: 'the ${entry.label(englishL10n)} tile must show its label',
        );
        final expectedArt = entry.traits.contains(EnemyTrait.heavy)
            ? 'Threat: ${EnemyArchetype.heavyDrone.label(englishL10n)}'
            : 'Threat: ${EnemyArchetype.basicDrone.label(englishL10n)}';
        expect(
          find.descendant(
            of: tile,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is OrionAtlasSprite &&
                  widget.art.semanticLabel(englishL10n) == expectedArt,
            ),
          ),
          findsWidgets,
          reason:
              'the ${entry.label(englishL10n)} tile must present the existing '
              '"$expectedArt" sprite — no enemy art was added, so reuse the '
              'drone atlas sprites already in OrionArt',
        );
        for (final trait in entry.traits) {
          final traitArt = OrionArt.trait(trait);
          if (traitArt == null) continue;
          expect(
            find.descendant(
              of: tile,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is OrionAtlasSprite &&
                    widget.art.semanticLabel(englishL10n) ==
                        traitArt.semanticLabel(englishL10n),
              ),
            ),
            findsWidgets,
            reason:
                'the ${entry.label(englishL10n)} tile must show the existing '
                '"${traitArt.semanticLabel(englishL10n)}" indicator art',
          );
        }
      }
    });

    testWidgets('tapping an enemy tile shows its detail with real stats', (
      tester,
    ) async {
      await pumpCodex(tester);
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();
      final enemyDetail = find.byKey(const ValueKey('codex-enemy-detail'));
      for (final archetype in [
        EnemyArchetype.swarmDrone,
        EnemyArchetype.armoredHeavyDrone,
      ]) {
        final entry = CodexData.enemies.firstWhere(
          (e) => e.archetype == archetype,
        );
        await tester.tap(enemyTileFinder(archetype));
        await tester.pump();
        expect(
          enemyDetail,
          findsOneWidget,
          reason:
              'selecting ${entry.label(englishL10n)} must open an enemy detail',
        );
        expect(
          find.descendant(
            of: enemyDetail,
            matching: find.text(entry.roleDescription(englishL10n)),
          ),
          findsOneWidget,
        );
        for (final (key, value) in <(String, String)>[
          ('Health', number(entry.stats.health)),
          ('Speed', number(entry.stats.speed)),
          ('Base damage', '${entry.stats.baseDamage}'),
          ('Reward', '${entry.stats.goldReward}g'),
          if (entry.stats.shieldHealth > 0)
            ('Shield', number(entry.stats.shieldHealth)),
          if (entry.stats.armorReduction > 0)
            ('Armor', percent(entry.stats.armorReduction)),
          if (entry.stats.regenPerSecond > 0)
            ('Regen', '${number(entry.stats.regenPerSecond)}/s'),
        ]) {
          expect(
            find.descendant(of: enemyDetail, matching: find.text(key)),
            findsWidgets,
            reason:
                'the ${entry.label(englishL10n)} detail lost its "$key" row',
          );
          expect(
            find.descendant(of: enemyDetail, matching: find.text(value)),
            findsWidgets,
            reason:
                'the ${entry.label(englishL10n)} detail must report the live "$key" '
                'value "$value" from GameBalance',
          );
        }
        for (final trait in entry.traits) {
          expect(
            find.descendant(
              of: enemyDetail,
              matching: find.text(trait.label(englishL10n)),
            ),
            findsWidgets,
            reason:
                'the ${entry.label(englishL10n)} detail must keep its '
                '"${trait.label(englishL10n)}" trait badge',
          );
        }
      }
    });

    testWidgets('searching filters enemy tiles and keeps the trait glossary', (
      tester,
    ) async {
      await pumpCodex(tester);
      await tester.tap(find.text('Enemies'));
      await tester.pumpAndSettle();

      await tester.enterText(searchField, 'bruiser');
      await tester.pump();
      expect(
        enemyTileFinder(EnemyArchetype.heavyDrone),
        findsOneWidget,
        reason: 'a role-sentence match must surface the enemy tile',
      );
      expect(
        enemyTileFinder(EnemyArchetype.basicDrone),
        findsNothing,
        reason: 'non-matching enemy tiles must filter out',
      );
      expect(
        find.text(EnemyTrait.swarm.label(englishL10n)),
        findsNothing,
        reason: 'the trait glossary filters with the same query',
      );

      await tester.enterText(searchField, 'large numbers');
      await tester.pump();
      expect(
        find.text(EnemyTrait.swarm.label(englishL10n)),
        findsOneWidget,
        reason: 'a trait-effect match must keep the trait glossary row',
      );
      expect(
        find.text(EnemyTrait.heavy.label(englishL10n)),
        findsNothing,
        reason: 'non-matching trait glossary rows filter out',
      );
      expect(
        enemyTileFinder(EnemyArchetype.swarmDrone),
        findsNothing,
        reason:
            'a trait-only match must not resurrect enemy tiles — the '
            'glossary and the tiles filter independently',
      );
    });

    testWidgets(
      'enemy tiles and detail live inside the retained section list',
      (tester) async {
        await pumpCodex(tester);
        await tester.tap(find.text('Enemies'));
        await tester.pumpAndSettle();
        await tester.tap(enemyTileFinder(EnemyArchetype.basicDrone));
        await tester.pump();
        final enemyDetail = find.byKey(const ValueKey('codex-enemy-detail'));
        expect(
          find.ancestor(
            of: enemyTileFinder(EnemyArchetype.basicDrone),
            matching: find.byKey(const PageStorageKey<int>(1)),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(
            of: enemyDetail,
            matching: find.byKey(const PageStorageKey<int>(1)),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('gallery and member detail (HPA-998)', () {
    List<(String, String)> expectedSpecialtyLines(TowerStats s) {
      final out = <(String, String)>[];
      if (s.splashRadius > 0) {
        out.add(('Splash radius', number(s.splashRadius)));
      }
      if (s.slowMultiplier < 1) {
        out.add((
          'Slow',
          '${percent(1 - s.slowMultiplier)} for ${number(s.slowDuration)}s',
        ));
      }
      if (s.pierceCount > 0) out.add(('Pierce', '${s.pierceCount}'));
      if (s.chainCount > 0) {
        out.add(('Chain', '${s.chainCount} (range ${number(s.chainRange)})'));
      }
      if (s.corrosionDamagePerSecond > 0) {
        out.add((
          'Corrosion',
          '${number(s.corrosionDamagePerSecond)}/s for ${number(s.corrosionDuration)}s',
        ));
      }
      if (s.armorShred > 0) out.add(('Armor shred', percent(s.armorShred)));
      if (s.fieldRadius > 0) {
        out.add((
          'Field',
          'r ${number(s.fieldRadius)}, ${number(s.fieldDuration)}s, tick ${cadence(s.fieldTickInterval)}s',
        ));
      }
      if (s.droneCount > 0) {
        out.add((
          'Drones',
          '${s.droneCount} (cap ${s.maxActiveDrones}), ${number(s.droneDamage)} dmg / ${cadence(s.droneAttackInterval)}s, ${number(s.droneLifetime)}s life',
        ));
      }
      if (s.shieldDamageMultiplier != 1) {
        out.add(('vs Shield', 'x${decimal(s.shieldDamageMultiplier)}'));
      }
      if (s.armorDamageMultiplier != 1) {
        out.add(('vs Scrap-plated', 'x${decimal(s.armorDamageMultiplier)}'));
      }
      if (s.slowedDamageMultiplier != 1) {
        out.add(('vs Slowed', 'x${number(s.slowedDamageMultiplier)}'));
      }
      return out;
    }

    final detail = find.byKey(const ValueKey('codex-detail'));
    final signatureTile = find.byKey(
      const ValueKey('character-signature-tile'),
    );
    final profileTile = find.byKey(const ValueKey('codex-profile-tile'));

    Finder tile(Character member) =>
        find.byKey(ValueKey('codex-tile-${member.name}'));

    Finder within(Finder scope, Finder matching) =>
        find.descendant(of: scope, matching: matching);

    Character shown(WidgetTester tester) => tester
        .widget<CharacterPreview>(within(detail, find.byType(CharacterPreview)))
        .character;

    Future<void> pumpShell(
      WidgetTester tester, {
      required Size size,
      AppLanguage language = AppLanguage.en,
      double textScale = 1,
      bool reducedMotion = false,
      ValueChanged<Character?>? onDetailChanged,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: language.locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: orionThemeData.copyWith(
            textTheme: orionThemeData.textTheme.apply(
              fontFamilyFallback: const [cjkMetricsFamily],
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reducedMotion,
            ),
            child: child!,
          ),
          home: OrionMenuShell(
            destination: OrionMenuDestination.codex,
            medalEarned: 0,
            medalTotal: 21,
            scrip: 1240,
            onDestinationSelected: (_) {},
            onOpenSettings: () {},
            child: CodexView(
              progress: CampaignProgress(),
              embeddedInMenuShell: true,
              onDetailChanged: onDetailChanged,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tapShown(WidgetTester tester, Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester, Character member) =>
        tapShown(tester, tile(member));

    Future<void> goBack(WidgetTester tester, [String tooltip = 'Back']) =>
        tapShown(tester, findOrionTooltip(tooltip));

    Future<void> expand(WidgetTester tester, Finder panel, String title) =>
        tapShown(tester, within(panel, find.text(title)));

    /// No paragraph under [scope] is cut off, leaves the screen or splits a
    /// Latin word.
    void expectWholeText(WidgetTester tester, Finder scope, String at) {
      final screen = tester.view.physicalSize.width;
      final latinWord = RegExp(r'[A-Za-z][A-Za-z.]+');
      for (final element in within(scope, find.byType(RichText)).evaluate()) {
        final paragraph = element.renderObject! as RenderParagraph;
        final text = paragraph.text.toPlainText();
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: '"$text" is cut off at $at',
        );
        final left = paragraph.localToGlobal(Offset.zero).dx;
        final right = paragraph
            .localToGlobal(Offset(paragraph.size.width, 0))
            .dx;
        expect(
          left >= -0.5 && right <= screen + 0.5,
          isTrue,
          reason: '"$text" leaves the screen at $at ($left..$right)',
        );
        for (final match in latinWord.allMatches(text)) {
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: match.start, extentOffset: match.end),
          );
          expect(
            boxes.map((box) => box.top.round()).toSet().length,
            lessThanOrEqualTo(1),
            reason: '"${match[0]}" in "$text" breaks at $at',
          );
        }
      }
    }

    testWidgets('tiles stop growing on wide windows', (tester) async {
      await pumpShell(tester, size: const Size(844, 390));

      expect(tester.getSize(tile(Character.hikari)).height, 240);
    });

    testWidgets('assistive technology can focus a gallery tile', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpShell(tester, size: const Size(390, 844));
        final akane = find.semantics.byLabel('Akane, rank A');

        tester.semantics.performAction(akane, SemanticsAction.focus);
        await tester.pumpAndSettle();

        expect(
          akane.evaluate().single.flagsCollection.isFocused,
          Tristate.isTrue,
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('all twelve members show as four columns of face tiles', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        for (final language in AppLanguage.values) {
          for (final size in const [Size(390, 844), Size(320, 568)]) {
            await tester.pumpWidget(const SizedBox.shrink());
            await pumpShell(tester, size: size, language: language);
            final l10n = lookupAppLocalizations(language.locale);
            final at = '${language.name} ${size.width.toInt()}';
            final rects = <Rect>[];
            for (final member in Character.values) {
              expect(tile(member), findsOneWidget, reason: '$member at $at');
              rects.add(tester.getRect(tile(member)));
              expect(
                find.bySemanticsLabel(
                  l10n.codexTileSemantics(
                    member.displayName(l10n),
                    member.rank.label,
                  ),
                ),
                findsOneWidget,
                reason: '$member at $at',
              );
            }
            // Four to a row, in roster order.
            for (var i = 0; i < rects.length; i++) {
              expect(rects[i].top, rects[i - i % 4].top, reason: at);
              if (i % 4 > 0) {
                expect(rects[i].left, greaterThan(rects[i - 1].right));
              }
              if (i >= 4) {
                expect(rects[i].top, greaterThan(rects[i - 4].bottom));
              }
            }
            expect(
              rects.first.width / rects.first.height,
              closeTo(size.height < 740 ? 0.58 : 0.46, 0.01),
              reason: at,
            );
            expect(find.textContaining('Lv'), findsNothing);
            expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
            expect(detail, findsNothing, reason: 'nothing is preselected');
          }
        }
      } finally {
        semantics.dispose();
      }
    });

    for (final language in AppLanguage.values) {
      for (final size in const [Size(390, 844), Size(320, 568)]) {
        testWidgets('${language.name} gallery names stay whole at large text '
            'on ${size.width.toInt()}', (tester) async {
          await loadRealFonts();
          await loadCjkMetricsFont();
          final l10n = lookupAppLocalizations(language.locale);
          for (final scale in const [1.5, 2.0, 3.0]) {
            await tester.pumpWidget(const SizedBox.shrink());
            await pumpShell(
              tester,
              size: size,
              language: language,
              textScale: scale,
            );
            for (final member in Character.values) {
              final name = member.displayName(l10n);
              final label = within(tile(member), find.text(name));
              final paragraph = tester.renderObject<RenderParagraph>(label);
              final boxes = paragraph.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: name.length),
              );
              expect(paragraph.didExceedMaxLines, isFalse, reason: name);
              expect(
                boxes.map((box) => box.top.round()).toSet(),
                hasLength(1),
                reason: '$name is split at x$scale',
              );
              final band = tester.getRect(
                within(
                  tile(member),
                  find.byKey(const ValueKey('codex-tile-band')),
                ),
              );
              expect(band.height, greaterThanOrEqualTo(30));
              expect(
                tester.getRect(label).bottom,
                lessThanOrEqualTo(band.bottom),
                reason: '$name leaves its band at x$scale',
              );
            }
          }
        });
      }

      testWidgets('${language.name} tabs keep whole labels and a 48 px row at '
          '320 wide', (tester) async {
        await loadRealFonts();
        await loadCjkMetricsFont();
        final l10n = lookupAppLocalizations(language.locale);
        await pumpShell(
          tester,
          size: const Size(320, 568),
          language: language,
          textScale: 1.15,
        );
        for (final label in [
          l10n.codexTabCharacters,
          l10n.codexTabEnemies,
          l10n.codexTabEffects,
          l10n.codexTabStages,
        ]) {
          final text = find.text(label);
          final card = find.ancestor(of: text, matching: find.byType(InkWell));
          final paragraph = tester.renderObject<RenderParagraph>(text);
          expect(paragraph.didExceedMaxLines, isFalse, reason: label);
          final cardRect = tester.getRect(card);
          final textRect = tester.getRect(text);
          expect(cardRect.height, 48, reason: label);
          expect(textRect.left, greaterThanOrEqualTo(cardRect.left));
          expect(textRect.right, lessThanOrEqualTo(cardRect.right));
        }
        for (final icon in const [
          Icons.people_outline_rounded,
          Icons.pest_control_rounded,
          Icons.auto_awesome_outlined,
          Icons.map_outlined,
        ]) {
          expect(find.byIcon(icon), findsOneWidget);
        }
      });
    }

    testWidgets('the last gallery row scrolls clear of the tab bar', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(320, 568));
      final list = find.byKey(const PageStorageKey<int>(0));
      final controller = tester.widget<ListView>(list).controller!;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(tile(Character.mio)).bottom,
        lessThan(tester.getRect(list).bottom),
      );
      expect(
        tester.getRect(list).bottom,
        lessThanOrEqualTo(tester.getRect(findOrionTooltip('Camp')).top),
      );
    });

    testWidgets('tapping a tile closes the keyboard and opens the detail', (
      tester,
    ) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await pumpShell(tester, size: const Size(320, 568));
      await tester.enterText(find.byType(TextField), 'gunner');
      await tester.pumpAndSettle();
      expect(searchFocused(tester), isTrue);

      final target = tile(Character.kaito);
      await tester.ensureVisible(target);
      await tester.pump();
      await tester.tap(target);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      expect(shown(tester), Character.kaito);
      expect(tile(Character.kaito), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('the detail leads with the preview and reads at level one', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await pumpShell(tester, size: const Size(390, 844));
        await open(tester, Character.hikari);

        final preview = within(
          detail,
          find.byKey(const ValueKey('character-preview')),
        );
        expect(preview, findsOneWidget);
        expect(
          tester
              .widget<CharacterPreview>(
                within(detail, find.byType(CharacterPreview)),
              )
              .accent,
          OrionUiTheme.of(tester.element(detail)).systemCyan,
        );
        final name = within(
          detail,
          findOrionTitle(Character.hikari.fullName(englishL10n)),
        );
        expect(
          tester.getRect(name).top,
          greaterThanOrEqualTo(tester.getRect(preview).bottom),
        );
        expect(
          within(detail, find.text(Character.hikari.role(englishL10n))),
          findsOneWidget,
        );
        expect(within(detail, findOrionTitle('Codex')), findsOneWidget);
        expect(within(detail, find.text('Lv 1')), findsOneWidget);
        expect(find.bySemanticsLabel('Level 1 values'), findsOneWidget);
        expect(find.byKey(const ValueKey('level-up-button')), findsNothing);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('costs and stats come from CodexData', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await pumpShell(tester, size: const Size(390, 844));
        for (final member in [
          Character.hikari, // direct damage
          Character.tetsuo, // drones
          Character.ren, // gravity field
        ]) {
          await open(tester, member);
          final entry = CodexData.characterFor(member);
          final stats = entry.baseStats;
          final damageKey = stats.damage > 0 ? 'damage' : 'droneDamage';
          String value(String key) => tester
              .widget<Text>(
                within(detail, find.byKey(ValueKey('character-stat-$key'))),
              )
              .data!;
          expect(
            value(damageKey),
            number(stats.damage > 0 ? stats.damage : stats.droneDamage),
          );
          expect(value('interval'), '${cadence(stats.fireInterval)}s');
          expect(value('range'), number(stats.range));
          for (final (key, label, amount) in [
            ('deploy', 'Deploy', entry.deployCost),
            ('tier2', 'Tier 2', entry.upgradeCost),
            ('tier3', 'Tier 3', entry.signatureCost),
          ]) {
            final cell = find.byKey(ValueKey('codex-cost-$key'));
            expect(within(cell, find.text('$amount')), findsOneWidget);
            expect(within(cell, find.byIcon(Icons.hexagon)), findsOneWidget);
            expect(
              find.bySemanticsLabel('$label: $amount gold'),
              findsOneWidget,
            );
          }
          await goBack(tester);
        }
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('every profile shows the bio and level-one specials', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(390, 844));
      for (final entry in CodexData.characters) {
        final member = entry.character;
        await open(tester, member);
        await expand(tester, profileTile, 'Profile');
        expect(
          within(profileTile, find.text(member.bio(englishL10n))),
          findsOneWidget,
          reason: '$member',
        );
        for (final (key, value) in expectedSpecialtyLines(entry.baseStats)) {
          expect(
            within(profileTile, find.text(key)),
            findsOneWidget,
            reason: '$member $key',
          );
          expect(
            within(profileTile, find.text(value)),
            findsWidgets,
            reason: '$member $key $value',
          );
        }
        await goBack(tester);
      }
    });

    testWidgets('signatures expand to their effect and tier-three stats', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(390, 844));
      Future<void> check(Character member, List<Pattern> expected) async {
        await open(tester, member);
        expect(within(signatureTile, find.text('TIER 3')), findsOneWidget);
        expect(
          within(signatureTile, find.text(member.signature.role(englishL10n))),
          findsNothing,
          reason: '$member signature starts collapsed',
        );
        await expand(tester, signatureTile, member.signatureName(englishL10n));
        expect(
          within(signatureTile, find.text(member.signature.role(englishL10n))),
          findsOneWidget,
        );
        for (final value in expected) {
          expect(
            within(signatureTile, find.textContaining(value)),
            findsWidgets,
            reason: '$member $value',
          );
        }
        await goBack(tester);
      }

      await check(Character.haruto, ['0.24s']);
      await check(Character.ren, ['0.45s']);
      await check(Character.elena, ['x1.55', 'vs Scrap-plated']);

      // x1.65 was Overload Relay's shield multiplier. The variant has no
      // playable member, so it must not surface on Kaito's page.
      await open(tester, Character.kaito);
      await expand(
        tester,
        signatureTile,
        Character.kaito.signatureName(englishL10n),
      );
      await expand(tester, profileTile, 'Profile');
      expect(find.textContaining('Live Wire'), findsWidgets);
      expect(find.textContaining('x1.65'), findsNothing);
    });

    testWidgets('View portrait opens the shared portrait dialog', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(390, 844));
      await open(tester, Character.hikari);
      await expand(tester, profileTile, 'Profile');
      await tapShown(tester, find.text('View portrait'));
      expect(
        find.byKey(const ValueKey('character-portrait-dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('character-portrait-dialog')),
        findsNothing,
      );
      expect(shown(tester), Character.hikari);
    });

    testWidgets('arrows cycle the search results and report the open member', (
      tester,
    ) async {
      final opened = <Character?>[];
      await pumpShell(
        tester,
        size: const Size(390, 844),
        onDetailChanged: opened.add,
      );
      await tester.enterText(find.byType(TextField), 'gunner');
      await tester.pumpAndSettle();
      expect(
        [
          for (final member in Character.values)
            if (tile(member).evaluate().isNotEmpty) member,
        ],
        [Character.elena, Character.kaito, Character.sayo, Character.haruto],
      );

      await open(tester, Character.elena);
      for (final (arrow, expected) in [
        ('Next character', Character.kaito),
        ('Next character', Character.sayo),
        ('Next character', Character.haruto),
        ('Next character', Character.elena), // wraps forward
        ('Previous character', Character.haruto), // wraps backward
      ]) {
        await tapShown(tester, findOrionTooltip(arrow));
        expect(shown(tester), expected);
      }
      await goBack(tester);
      expect(opened, [
        Character.elena,
        Character.kaito,
        Character.sayo,
        Character.haruto,
        Character.elena,
        Character.haruto,
        null,
      ]);

      // One result: no arrows, but the pause control stays.
      await tester.enterText(find.byType(TextField), 'gravity');
      await tester.pumpAndSettle();
      await open(tester, Character.ren);
      expect(findOrionTooltip('Previous character'), findsNothing);
      expect(findOrionTooltip('Next character'), findsNothing);
      expect(findOrionTooltip('Pause animation'), findsOneWidget);
    });

    testWidgets('Back and system back restore the query, results and scroll', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(320, 480));
      await tester.enterText(find.byType(TextField), 'a');
      await tester.pumpAndSettle();
      List<Character> results() => [
        for (final member in Character.values)
          if (tile(member).evaluate().isNotEmpty) member,
      ];
      final expected = results();
      final list = find.byKey(const PageStorageKey<int>(0));
      var controller = tester.widget<ListView>(list).controller!;
      expect(controller.position.maxScrollExtent, greaterThan(0));
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final offset = controller.offset;

      Future<void> expectRestored() async {
        expect(detail, findsNothing);
        expect(queryText(tester), 'a');
        expect(searchFocused(tester), isFalse);
        expect(results(), expected);
        controller = tester.widget<ListView>(list).controller!;
        expect(controller.offset, offset);
      }

      await tester.tap(tile(expected.last));
      await tester.pumpAndSettle();
      expect(shown(tester), expected.last);
      await tester.tap(findOrionTooltip('Back'));
      await tester.pumpAndSettle();
      await expectRestored();

      await tester.tap(tile(expected.last));
      await tester.pumpAndSettle();
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      await expectRestored();
    });

    testWidgets('Back returns keyboard focus to the tile that opened the '
        'detail', (tester) async {
      await pumpShell(tester, size: const Size(390, 844));

      bool holdsFocus(Finder target) {
        final focused = FocusManager.instance.primaryFocus?.context;
        return focused != null &&
            find
                .ancestor(
                  of: find.byElementPredicate((e) => e == focused),
                  matching: target,
                )
                .evaluate()
                .isNotEmpty;
      }

      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      Future<void> tabTo(Finder target) async {
        for (var i = 0; i < 40 && !holdsFocus(target); i += 1) {
          await press(LogicalKeyboardKey.tab);
        }
        expect(holdsFocus(target), isTrue);
      }

      final opener = Character.values.last;
      await tabTo(tile(opener));
      await press(LogicalKeyboardKey.enter);
      expect(shown(tester), opener);

      // Browsing on with the arrows keeps the opening tile as the way back.
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(shown(tester), isNot(opener));

      await tabTo(findOrionTooltip('Back'));
      await press(LogicalKeyboardKey.enter);
      expect(detail, findsNothing);
      expect(holdsFocus(tile(opener)), isTrue);

      await press(LogicalKeyboardKey.enter);
      expect(shown(tester), opener);
    });

    testWidgets('gallery Back still leaves a standalone Codex', (tester) async {
      var left = 0;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: CodexView(progress: CampaignProgress(), onBack: () => left++),
        ),
      );
      await tester.tap(tile(Character.hikari));
      await tester.pumpAndSettle();
      await tester.tap(findOrionTooltip('Back'));
      await tester.pumpAndSettle();
      expect(left, 0, reason: 'detail Back returns to the gallery');
      expect(detail, findsNothing);
      await tester.tap(findOrionTooltip('Back'));
      expect(left, 1);
    });

    testWidgets('reduced motion opens the preview paused', (tester) async {
      await pumpShell(tester, size: const Size(390, 844), reducedMotion: true);
      await open(tester, Character.hikari);
      expect(findOrionTooltip('Play animation'), findsOneWidget);
    });

    for (final language in AppLanguage.values) {
      testWidgets('${language.name} detail text stays whole at 320x568 with '
          'both tiles open', (tester) async {
        await loadRealFonts();
        await loadCjkMetricsFont();
        final l10n = lookupAppLocalizations(language.locale);
        for (final scale in const [1.5, 2.0, 3.0]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await pumpShell(
            tester,
            size: const Size(320, 568),
            language: language,
            textScale: scale,
          );
          await open(tester, Character.hikari);
          await expand(
            tester,
            signatureTile,
            Character.hikari.signatureName(l10n),
          );
          await expand(tester, profileTile, l10n.codexProfile);
          for (final member in Character.values) {
            expect(shown(tester), member);
            expect(
              within(profileTile, find.text(member.bio(l10n))),
              findsOneWidget,
              reason: 'the tiles stay open across members',
            );
            expectWholeText(tester, detail, '${language.name} $member x$scale');
            await tapShown(tester, findOrionTooltip(l10n.characterPreviewNext));
          }
        }
      });
    }
  });

  testWidgets('capture codex command-deck fixtures', (tester) async {
    await loadRealFonts();
    OrionArtDescriptor.resetSpriteCache();
    await tester.runAsync(() async {
      await Flame.images.load('orion_sprite_sheet.png');
      await Flame.images.load('orion_tower_variety_sheet.png');
      // The Codex detail mounts the character preview, which resolves these
      // through Flame's cache before its capture.
      await Flame.images.load('reactor_rim_ui/backdrops/winter-clearing.png');
      await Flame.images.load('characters/hikari/chibi.png');
      await Flame.images.load('characters/hikari/attack.png');
    });

    final boundaryKey = GlobalKey();
    var detailOpen = false;

    Future<void> pumpScene(Size size, {TextScaler? textScaler}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: orionThemeData,
            builder: textScaler == null
                ? null
                : (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: textScaler),
                    child: child!,
                  ),
            home: StatefulBuilder(
              builder: (context, setState) => OrionMenuShell(
                destination: OrionMenuDestination.codex,
                medalEarned: 0,
                medalTotal: 21,
                scrip: 0,
                showTopBar: !detailOpen,
                onDestinationSelected: (_) {},
                onOpenSettings: () {},
                child: CodexView(
                  progress: CampaignProgress(),
                  embeddedInMenuShell: true,
                  onDetailChanged: (member) =>
                      setState(() => detailOpen = member != null),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The Codex state survives a repump: leave an open member so the next
      // scene starts on the gallery.
      final back = findOrionTooltip('Back');
      if (back.evaluate().isNotEmpty) {
        await tester.tap(back);
        await tester.pumpAndSettle();
      }
      await tester.runAsync(
        () => warmSceneImages(tester.element(find.byType(CodexView)), [
          'reactor_rim_ui/backdrops/map-room.png',
        ]),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tapTile(Key key) async {
      await tester.ensureVisible(find.byKey(key));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    for (final (size, textScaler, suffix) in const [
      (Size(390, 844), null, ''),
      (Size(360, 640), null, '-compact'),
      (Size(360, 640), TextScaler.linear(3), '-large-text'),
    ]) {
      await pumpScene(size, textScaler: textScaler);
      // Tile faces decode through the bounded cacheWidth path, so there is no
      // SpriteWidget to await: prime each tile's Image provider and require
      // its decoded image before the capture.
      final codexContext = tester.element(find.byType(CodexView));
      for (final member in Character.values) {
        final tile = find.byKey(ValueKey('codex-tile-${member.name}'));
        final image = tester.widget<Image>(
          find.descendant(of: tile, matching: find.byType(Image)),
        );
        await tester.runAsync(() => precacheImage(image.image, codexContext));
        await tester.pumpAndSettle();
        final faces = tester.widgetList<RawImage>(
          find.descendant(of: tile, matching: find.byType(RawImage)),
        );
        expect(
          faces.isNotEmpty && faces.every((face) => face.image != null),
          isTrue,
          reason: '${member.name} face must decode before the capture',
        );
      }
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'fixture-codex-gallery$suffix.png',
        ),
      );

      await tapTile(const ValueKey('codex-tile-hikari'));
      expect(find.byKey(const ValueKey('codex-detail')), findsOneWidget);
      await tester.runAsync(
        () => captureReactorRimFixture(
          boundaryKey,
          'fixture-codex-characters$suffix.png',
        ),
      );
    }

    await pumpScene(const Size(390, 844));
    await tester.tap(find.text('Enemies'));
    await tester.pumpAndSettle();
    await tapTile(const ValueKey('codex-enemy-tile-armoredDrone'));
    expect(find.byKey(const ValueKey('codex-enemy-detail')), findsOneWidget);
    await tester.runAsync(
      () => captureReactorRimFixture(boundaryKey, 'fixture-codex-enemies.png'),
    );

    await pumpScene(const Size(360, 640));
    await tester.tap(find.text('Enemies'));
    await tester.pumpAndSettle();
    await tapTile(const ValueKey('codex-enemy-tile-armoredDrone'));
    await tester.runAsync(
      () => captureReactorRimFixture(
        boundaryKey,
        'fixture-codex-enemies-compact.png',
      ),
    );
  });
}
