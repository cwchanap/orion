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
import 'package:orion/game/ui/tower_stat_scale.dart';
import 'package:orion/game/util/format.dart';

import '../support/orion_finders.dart';
import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/codex_text.dart';
import 'package:orion/game/l10n/enemy_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';

void main() {
  testWidgets('large-text member selection reveals its detail heading', (
    tester,
  ) async {
    await loadRealFonts();
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(3)),
          child: child!,
        ),
        home: OrionMenuShell(
          destination: OrionMenuDestination.codex,
          medalEarned: 0,
          medalTotal: 21,
          scrip: 0,
          onDestinationSelected: (_) {},
          onOpenSettings: () {},
          child: CodexView(
            progress: CampaignProgress(),
            embeddedInMenuShell: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mioTile = find.byKey(const ValueKey('codex-tile-mio'));
    await tester.ensureVisible(mioTile);
    await tester.pumpAndSettle();
    await tester.tap(mioTile);
    await tester.pumpAndSettle();
    final heading = find.descendant(
      of: find.byKey(const ValueKey('codex-detail')),
      matching: find.text('MIO'),
    );
    expect(heading, findsOneWidget);
    final visibleList = tester.getRect(
      find.byKey(const PageStorageKey<int>(0)),
    );
    expect(tester.getRect(heading).top, greaterThanOrEqualTo(visibleList.top));
    expect(
      tester.getRect(heading).bottom,
      lessThanOrEqualTo(visibleList.bottom),
    );
    final damage = tester.renderObject<RenderParagraph>(
      find
          .descendant(
            of: find.byKey(const ValueKey('codex-detail')),
            matching: find.text('Damage'),
          )
          .first,
    );
    expect(
      damage.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 6),
      ),
      hasLength(1),
      reason: 'The visible stat must not split a word at large text sizes.',
    );
  });

  testWidgets('signature descriptions have breathing room beside cost', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadRealFonts();
    await tester.pumpWidget(
      MaterialApp(home: CodexView(progress: CampaignProgress())),
    );
    await tester.pumpAndSettle();
    final description = find.text(Character.hikari.signature.role(englishL10n));
    final row = find
        .ancestor(of: description, matching: find.byType(Row))
        .first;
    final cost = find.descendant(of: row, matching: find.text('120g'));
    expect(
      tester.getRect(description).right + 8,
      lessThanOrEqualTo(tester.getRect(cost).left),
    );
  });

  testWidgets('member detail leads with the animated preview, not a chibi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: CodexView(progress: CampaignProgress())),
    );
    await tester.pumpAndSettle();
    final detail = find.byKey(const ValueKey('codex-detail'));
    final preview = find.descendant(
      of: detail,
      matching: find.byKey(const ValueKey('character-preview')),
    );
    expect(preview, findsOneWidget);
    expect(
      tester
          .widget<CharacterPreview>(
            find.descendant(
              of: detail,
              matching: find.byType(CharacterPreview),
            ),
          )
          .character,
      Character.hikari,
    );
    expect(
      find.descendant(
        of: detail,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is OrionAtlasSprite &&
              identical(
                widget.art,
                OrionArt.characterChibi(Character.hikari),
              ) &&
              widget.size == const Size.square(56),
        ),
      ),
      findsNothing,
      reason: 'the animated preview replaces the 56 px header chibi',
    );
    final heading = find.descendant(of: detail, matching: find.text('HIKARI'));
    expect(heading, findsOneWidget);
    expect(
      tester.getRect(heading).top,
      greaterThanOrEqualTo(tester.getRect(preview).bottom),
    );
  });

  testWidgets('shell tile selection reveals the preview band and arrows cycle '
      'the filtered order', (tester) async {
    await loadRealFonts();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: OrionMenuShell(
          destination: OrionMenuDestination.codex,
          medalEarned: 0,
          medalTotal: 21,
          scrip: 0,
          onDestinationSelected: (_) {},
          onOpenSettings: () {},
          child: CodexView(
            progress: CampaignProgress(),
            embeddedInMenuShell: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final detail = find.byKey(const ValueKey('codex-detail'));
    final list = find.byKey(const PageStorageKey<int>(0));
    final controller = tester.widget<ListView>(list).controller!;
    CharacterPreview preview() => tester.widget<CharacterPreview>(
      find.descendant(of: detail, matching: find.byType(CharacterPreview)),
    );

    expect(
      find.descendant(
        of: detail,
        matching: find.byKey(const ValueKey('character-preview')),
      ),
      findsOneWidget,
    );
    expect(preview().character, Character.hikari);

    // Scroll so the detail is only partly visible: its top is inside the
    // viewport while the preview band runs past the bottom edge.
    controller.jumpTo(80);
    await tester.pump();
    final partialViewport = tester.getRect(list);
    final partialDetail = tester.getRect(detail);
    expect(partialDetail.top, greaterThan(partialViewport.top));
    expect(partialDetail.top, lessThan(partialViewport.bottom));
    expect(partialDetail.bottom, greaterThan(partialViewport.bottom));
    final partialHeading = tester.getRect(
      find.descendant(of: detail, matching: find.text('HIKARI')),
    );
    expect(
      partialHeading.bottom,
      greaterThan(partialViewport.bottom),
      reason: 'the heading must lie outside the list viewport before selection',
    );

    await tester.tap(find.byKey(const ValueKey('codex-tile-mio')));
    await tester.pumpAndSettle();

    expect(preview().character, Character.mio);
    final heading = find.descendant(of: detail, matching: find.text('MIO'));
    expect(heading, findsOneWidget);
    final revealedViewport = tester.getRect(list);
    for (final target in [
      findOrionTooltip('Previous character'),
      findOrionTooltip('Next character'),
      findOrionTooltip('Pause animation'),
      heading,
    ]) {
      expect(target, findsOneWidget);
      final rect = tester.getRect(target);
      expect(
        rect.top,
        greaterThanOrEqualTo(revealedViewport.top),
        reason: '$target must sit inside the list viewport',
      );
      expect(
        rect.bottom,
        lessThanOrEqualTo(revealedViewport.bottom),
        reason: '$target must sit inside the list viewport',
      );
      expect(
        rect.left,
        greaterThanOrEqualTo(revealedViewport.left),
        reason: '$target must sit inside the list viewport',
      );
      expect(
        rect.right,
        lessThanOrEqualTo(revealedViewport.right),
        reason: '$target must sit inside the list viewport',
      );
    }

    // Tapping next with the whole band already visible must not scroll; Mio
    // is last in roster order, so next wraps to Hikari.
    final offsetBefore = controller.offset;
    await tester.tap(findOrionTooltip('Next character'));
    await tester.pumpAndSettle();
    expect(controller.offset, offsetBefore);
    expect(preview().character, Character.hikari);
    expect(
      find.descendant(of: detail, matching: find.text('HIKARI')),
      findsOneWidget,
    );

    // Tapping another tile switches the preview to that member.
    controller.jumpTo(0);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('codex-tile-akane')));
    await tester.pumpAndSettle();
    expect(preview().character, Character.akane);
    expect(
      find.descendant(of: detail, matching: find.text('AKANE')),
      findsOneWidget,
    );

    // A search query narrows next/previous to the filtered roster order.
    await tester.enterText(find.byType(TextField), 'gunner');
    await tester.pump();
    expect(
      [
        for (final member in Character.values)
          if (find
              .byKey(ValueKey('codex-tile-${member.name}'))
              .evaluate()
              .isNotEmpty)
            member,
      ],
      [Character.elena, Character.kaito, Character.sayo, Character.haruto],
    );
    expect(preview().character, Character.elena);
    for (final expected in [
      Character.kaito,
      Character.sayo,
      Character.haruto,
      Character.elena, // wraps forward
    ]) {
      await tester.tap(findOrionTooltip('Next character'));
      await tester.pump();
      expect(preview().character, expected);
    }
    for (final expected in [
      Character.haruto, // wraps backward
      Character.sayo,
    ]) {
      await tester.tap(findOrionTooltip('Previous character'));
      await tester.pump();
      expect(preview().character, expected);
    }

    // A search leaving one result hides both arrows but keeps pause.
    await tester.enterText(find.byType(TextField), 'gravity');
    await tester.pump();
    expect(preview().character, Character.ren);
    expect(findOrionTooltip('Previous character'), findsNothing);
    expect(findOrionTooltip('Next character'), findsNothing);
    expect(findOrionTooltip('Pause animation'), findsOneWidget);
  });

  testWidgets('explicit Pause survives the detail being disposed and rebuilt', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final anyFrame = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('preview-frame-'),
    );
    await tester.pumpWidget(
      MaterialApp(home: CodexView(progress: CampaignProgress())),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('character-preview')), findsOneWidget);
    expect(findOrionTooltip('Pause animation'), findsOneWidget);
    await tester.tap(findOrionTooltip('Pause animation'));
    await tester.pump();
    expect(findOrionTooltip('Play animation'), findsOneWidget);

    // Scrolling through the signature index disposes the offscreen detail.
    final list = find.byKey(const PageStorageKey<int>(0));
    final controller = tester.widget<ListView>(list).controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('codex-detail'), skipOffstage: false),
      findsNothing,
      reason: 'precondition: the detail left the lazy list',
    );
    controller.jumpTo(0);
    await tester.pump();
    expect(find.byKey(const ValueKey('character-preview')), findsOneWidget);
    expect(findOrionTooltip('Play animation'), findsOneWidget);
    expect(findOrionTooltip('Pause animation'), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('preview-rest')), findsOneWidget);
    expect(
      anyFrame,
      findsNothing,
      reason: 'the rebuilt preview must stay paused',
    );
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('preview-rest')), findsOneWidget);
    expect(anyFrame, findsNothing);

    // A no-matches search discards the detail and Clear rebuilds it again.
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    expect(find.byKey(const ValueKey('codex-detail')), findsNothing);
    await tester.tap(findOrionTooltip('Clear'));
    await tester.pump();
    expect(find.byKey(const ValueKey('character-preview')), findsOneWidget);
    expect(findOrionTooltip('Play animation'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('preview-rest')), findsOneWidget);
    expect(
      anyFrame,
      findsNothing,
      reason: 'clearing the search must not resume the paused preview',
    );
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('preview-rest')), findsOneWidget);
    expect(anyFrame, findsNothing);

    // Leaving the section resets the preview choice to the OS default.
    await tester.tap(find.text('Enemies'));
    await tester.pump();
    await tester.tap(find.text('Characters'));
    await tester.pump();
    expect(find.byKey(const ValueKey('character-preview')), findsOneWidget);
    expect(findOrionTooltip('Pause animation'), findsOneWidget);
    expect(findOrionTooltip('Play animation'), findsNothing);
  });

  testWidgets('no explicit preview choice keeps the reduced-motion default', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: CodexView(progress: CampaignProgress()),
      ),
    );
    await tester.pump();
    expect(findOrionTooltip('Play animation'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    await tester.tap(findOrionTooltip('Clear'));
    await tester.pump();
    expect(find.byKey(const ValueKey('character-preview')), findsOneWidget);
    expect(findOrionTooltip('Play animation'), findsOneWidget);
  });

  testWidgets(
    'filtered tile selection dismisses the keyboard and reveals the band',
    (tester) async {
      await loadRealFonts();
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: orionThemeData,
          home: OrionMenuShell(
            destination: OrionMenuDestination.codex,
            medalEarned: 0,
            medalTotal: 21,
            scrip: 0,
            onDestinationSelected: (_) {},
            onOpenSettings: () {},
            child: CodexView(
              progress: CampaignProgress(),
              embeddedInMenuShell: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final list = find.byKey(const PageStorageKey<int>(0));
      final search = find.byType(TextField);
      bool searchFocused() => tester
          .widget<EditableText>(find.byType(EditableText))
          .focusNode
          .hasFocus;
      await tester.enterText(search, 'gunner');
      await tester.pump();
      expect(searchFocused(), isTrue);
      expect(find.byKey(const ValueKey('codex-tile-kaito')), findsOneWidget);
      final compactViewport = tester.getRect(list);
      final requiredBand =
          14 +
          CharacterPreview.stageHeight(tester.element(find.byType(CodexView))) +
          12 +
          MediaQuery.textScalerOf(
            tester.element(find.byType(CodexView)),
          ).scale(20) +
          28;
      expect(
        compactViewport.height,
        lessThan(requiredBand),
        reason:
            'precondition: the keyboard-reduced viewport cannot fit the band',
      );

      await tester.tap(find.byKey(const ValueKey('codex-tile-kaito')));
      await tester.pump();
      expect(searchFocused(), isFalse);

      // The platform hides the keyboard once the field loses focus.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      final revealedViewport = tester.getRect(list);
      expect(
        revealedViewport.height,
        greaterThanOrEqualTo(requiredBand),
        reason: 'the cleared inset leaves room for the whole preview band',
      );
      final detail = find.byKey(const ValueKey('codex-detail'));
      expect(
        tester
            .widget<CharacterPreview>(
              find.descendant(
                of: detail,
                matching: find.byType(CharacterPreview),
              ),
            )
            .character,
        Character.kaito,
      );
      final heading = find.descendant(of: detail, matching: find.text('KAITO'));
      expect(heading, findsOneWidget);
      final stage = find.byKey(const ValueKey('character-preview'));
      expect(
        tester.getRect(stage).top,
        greaterThanOrEqualTo(revealedViewport.top),
      );
      expect(
        tester.getRect(stage).bottom,
        lessThanOrEqualTo(revealedViewport.bottom),
      );
      for (final target in [
        findOrionTooltip('Previous character'),
        findOrionTooltip('Next character'),
        findOrionTooltip('Pause animation'),
        heading,
      ]) {
        expect(target, findsOneWidget);
        final rect = tester.getRect(target);
        expect(
          rect.top,
          greaterThanOrEqualTo(revealedViewport.top),
          reason: '$target must lie inside the revealed viewport',
        );
        expect(
          rect.bottom,
          lessThanOrEqualTo(revealedViewport.bottom),
          reason: '$target must lie inside the revealed viewport',
        );
        expect(
          rect.left,
          greaterThanOrEqualTo(revealedViewport.left),
          reason: '$target must lie inside the revealed viewport',
        );
        expect(
          rect.right,
          lessThanOrEqualTo(revealedViewport.right),
          reason: '$target must lie inside the revealed viewport',
        );
      }
    },
  );

  testWidgets('signature cards carry their owner face icon, not a chibi', (
    tester,
  ) async {
    // Tall surface so the lazily-built "All signatures" cards come online.
    tester.view.physicalSize = const Size(800, 10000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: CodexView(progress: CampaignProgress())),
    );
    await tester.pumpAndSettle();

    // The default detail is Hikari, so the "All signatures" index lists the
    // eleven other members — each card pins its owner's face at the
    // unchanged 34x34 geometry (Jin's icon appears exactly once; the grid
    // tile uses the 46x46 face).
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is OrionAtlasSprite &&
            identical(widget.art, OrionArt.characterFace(Character.jin)) &&
            widget.size == const Size.square(34),
      ),
      findsOneWidget,
      reason: 'the signature index must show the owner face icon at 34x34',
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is OrionAtlasSprite &&
            identical(widget.art, OrionArt.characterChibi(Character.jin)) &&
            widget.size == const Size.square(34),
      ),
      findsNothing,
      reason: 'signature owner icons must not fall back to chibis',
    );
  });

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
    // Short viewport so the Towers list overflows and can actually scroll.
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );

    // Scroll Towers (section 0) to a nonzero offset.
    await tester.drag(
      find.byKey(const PageStorageKey<int>(0)),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    final towersOffset = tester
        .widget<ListView>(find.byKey(const PageStorageKey<int>(0)))
        .controller!
        .offset;
    expect(towersOffset, greaterThan(0));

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
      towersOffset,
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

  // Regression: the cadence formatter must preserve two-decimal precision for
  // fire / field-tick / drone-attack intervals instead of collapsing them via
  // number()'s one-decimal rounding.
  testWidgets(
    'Steady Volley exposes its 0.24s fire interval (not prose-only)',
    (tester) async {
      // Tall surface so the lazy Characters ListView builds every signature
      // card, including Haruto's Steady Volley rows near the bottom.
      tester.view.physicalSize = const Size(800, 10000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: CodexView(progress: CampaignProgress(), onBack: () {}),
        ),
      );
      await tester.pumpAndSettle();
      // Steady Volley's core lines (fire interval) only render on Haruto's
      // detail signature card, so isolate him via search first.
      await tester.enterText(find.byType(TextField), 'haruto');
      await tester.pump();
      // The defining benefit is the 0.24s fire interval; it must render as a
      // numeric row, not be hidden.
      expect(find.text('0.24s'), findsOneWidget);
      expect(find.textContaining('Steady Volley'), findsWidgets);
    },
  );

  testWidgets('Crushing Field tick interval renders at 0.45s', (tester) async {
    tester.view.physicalSize = const Size(800, 10000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );
    await tester.pumpAndSettle();
    // Ren's Crushing Field signature ticks at 0.45s; the Field row is a
    // single composite value string, so match by substring. number() would
    // have rendered 0.5s here.
    expect(find.textContaining('0.45s'), findsWidgets);
  });

  // Regression: shield/armor damage multipliers must preserve two-decimal
  // precision (e.g. 1.55, 1.65) instead of collapsing to one decimal via
  // number()'s toStringAsFixed(1) rounding. The counter label follows the
  // canonical Scrap-plated trait vocabulary (HPA-926).
  testWidgets('Heat Sight vs Scrap-plated multiplier renders at x1.55', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 10000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );
    await tester.pumpAndSettle();
    // Elena's Heat Sight signature armorDamageMultiplier is 1.55;
    // number() would have rendered x1.6.
    expect(find.text('x1.55'), findsWidgets);
    // The trait counter uses the canonical trait label, not 'Armored'.
    expect(find.text('vs Scrap-plated'), findsWidgets);
  });

  testWidgets('unplayable Overload Relay stats never leak into the codex', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 10000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: CodexView(progress: CampaignProgress(), onBack: () {}),
      ),
    );
    await tester.pumpAndSettle();
    // x1.65 was Overload Relay's shieldDamageMultiplier; the variant has no
    // playable member, so its numbers must not render anywhere.
    expect(find.text('x1.65'), findsNothing);
    // Kaito's playable signature is Live Wire (storm relay), which surfaces.
    expect(find.textContaining('Live Wire'), findsWidgets);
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

    // Haruto's card (owner of the Steady Volley signature) is the single
    // result.
    expect(find.text('Haruto'), findsOneWidget);
    expect(find.textContaining('Steady Volley'), findsWidgets);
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

  testWidgets('member detail shows rank, role, upgrade cost and fixed '
      'signature', (tester) async {
    await pumpCodex(tester);
    final detail = find.byKey(const ValueKey('codex-detail'));
    final hikari = CodexData.characterFor(Character.hikari);

    expect(
      find.descendant(of: detail, matching: find.text('HIKARI')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: detail,
        matching: find.text('RANK ${Character.hikari.rank.label}'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: detail,
        matching: find.text(Character.hikari.role(englishL10n)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: detail, matching: find.text('Upgrade cost')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: detail, matching: find.text('${hikari.upgradeCost}')),
      findsOneWidget,
    );
    // The fixed signature card names the signature and its price — no
    // specialization picker may remain.
    expect(
      find.descendant(
        of: detail,
        matching: find.text(Character.hikari.signatureName(englishL10n)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: detail,
        matching: find.text('${hikari.signatureCost}g'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('signature index cards name the owning member and cost', (
    tester,
  ) async {
    await pumpCodex(tester);
    // Default detail is Hikari; every other member's signature renders in the
    // index as "<signatureName> — <memberName>" priced at the signature cost.
    expect(find.text('All signatures'), findsOneWidget);
    for (final member in Character.values.skip(1)) {
      final entry = CodexData.characterFor(member);
      expect(
        find.text(
          '${member.signatureName(englishL10n)} — ${member.displayName(englishL10n)}',
        ),
        findsOneWidget,
        reason: '${member.name} signature card must name its owner',
      );
      expect(
        find.text('${entry.signatureCost}g'),
        findsWidgets,
        reason: '${member.name} signature card must show the signature cost',
      );
    }
    // The four unplayable combat variants never appear as signature cards.
    for (final unused in [
      'Hunter Bay',
      'Overload Relay',
      'Replicator Nanites',
      'Crush Well',
    ]) {
      expect(find.textContaining(unused), findsNothing);
    }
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
    tester.view.physicalSize = const Size(360, 640);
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
      await pumpCodex(tester, size: const Size(800, 600));

      // Search and scroll within the filtered results.
      await tester.enterText(searchField, 'armor');
      await tester.pump();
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

    Rect tabRect(WidgetTester tester, String label) =>
        tester.getRect(tabText(label));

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

    testWidgets('member entries render as face tiles in a grid', (
      tester,
    ) async {
      await pumpCodex(tester, size: const Size(390, 844));

      for (final member in Character.values) {
        final tile = find.byKey(ValueKey('codex-tile-${member.name}'));
        expect(tile, findsOneWidget, reason: '${member.name} tile missing');
        // The square grid tile resolves the member's own face descriptor at
        // its unchanged 46x46 geometry.
        expect(
          find.descendant(
            of: tile,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is OrionAtlasSprite &&
                  identical(widget.art, OrionArt.characterFace(member)) &&
                  widget.size == const Size.square(46),
            ),
          ),
          findsOneWidget,
          reason: '${member.name} tile must show its face sprite at 46x46',
        );
      }

      Rect labelRect(Character member) =>
          tester.getRect(find.text(member.displayName(englishL10n)));
      final firstRow = [
        Character.hikari,
        Character.jin,
        Character.akane,
        Character.ren,
      ];
      final rowTop = labelRect(firstRow.first).top;
      for (final member in firstRow) {
        expect(labelRect(member).top, closeTo(rowTop, 4));
      }
      expect(
        labelRect(Character.elena).top,
        greaterThan(rowTop),
        reason: 'the fifth tile belongs to the second grid row',
      );

      for (final member in Character.values) {
        final tile = find.byKey(ValueKey('codex-tile-${member.name}'));
        expect(
          find.descendant(of: tile, matching: find.text(member.rank.label)),
          findsOneWidget,
          reason: '${member.name} tile needs its rank badge',
        );
      }

      expect(find.text('Range').evaluate().length, lessThanOrEqualTo(4));
      expect(find.text('Damage').evaluate().length, lessThanOrEqualTo(4));
    });

    testWidgets('tapping a tile swaps the detail panel to that member', (
      tester,
    ) async {
      await pumpCodex(tester, size: const Size(390, 844));
      final detail = find.byKey(const ValueKey('codex-detail'));
      expect(detail, findsOneWidget);

      for (final probe in ['Damage', 'Range']) {
        expect(
          find.descendant(of: detail, matching: find.text(probe)),
          findsWidgets,
        );
      }
      expect(
        find.descendant(of: detail, matching: find.textContaining('Dawnbreak')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: detail,
          matching: find.textContaining('Kitchen Fire'),
        ),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('codex-tile-mio')));
      await tester.pump();
      expect(
        find.descendant(of: detail, matching: find.textContaining('Dawnbreak')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: detail,
          matching: find.textContaining('Kitchen Fire'),
        ),
        findsOneWidget,
      );
      expect(find.text('Hikari'), findsOneWidget);
    });

    testWidgets('the selected tile reports selected: true in semantics', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await pumpCodex(tester, size: const Size(390, 844));
        bool selected(String name) => find
            .byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  widget.properties.selected == true &&
                  (widget.properties.label ?? '').contains(name),
            )
            .evaluate()
            .isNotEmpty;

        expect(selected('Hikari'), isTrue);
        expect(selected('Mio'), isFalse);

        await tester.tap(find.byKey(const ValueKey('codex-tile-mio')));
        await tester.pump();
        expect(selected('Mio'), isTrue);
        expect(selected('Hikari'), isFalse);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('the detail stat rows carry scale-derived bar fills', (
      tester,
    ) async {
      await pumpCodex(tester, size: const Size(390, 844));
      final detail = find.byKey(const ValueKey('codex-detail'));

      List<double> barFills() {
        final fills = <double>[];
        final bars = find.descendant(
          of: detail,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is LinearProgressIndicator ||
                widget is FractionallySizedBox,
          ),
        );
        for (final element in bars.evaluate()) {
          final widget = element.widget;
          if (widget is LinearProgressIndicator && widget.value != null) {
            fills.add(widget.value!);
          }
          if (widget is FractionallySizedBox && widget.widthFactor != null) {
            fills.add(widget.widthFactor!);
          }
        }
        return fills;
      }

      // The default detail is Hikari (first in Character.values): her
      // catalog stats already carry S-rank damage-channel scaling, so the
      // fills must come from the entry's resolved baseline, not raw
      // style stats.
      final stats = CodexData.characters
          .firstWhere((c) => c.character == Character.hikari)
          .baseStats;
      final scale = TowerStatScale.forType(TowerType.laser);
      final fills = barFills();
      expect(
        fills.length,
        greaterThanOrEqualTo(3),
        reason: 'Damage, Fire rate and Range each carry a bar',
      );
      expect(
        fills,
        contains(closeTo(scale.damageFill(stats), 0.02)),
        reason: 'damage bar fill must come from TowerStatScale',
      );
      expect(fills, contains(closeTo(scale.rangeFill(stats), 0.02)));
    });

    testWidgets('tiles and detail live inside the retained section list', (
      tester,
    ) async {
      await pumpCodex(tester, size: const Size(390, 844));
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('codex-tile-hikari')),
          matching: find.byKey(const PageStorageKey<int>(0)),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('codex-detail')),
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
    final detail = find.byKey(const ValueKey('codex-detail'));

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

    testWidgets('member upgrade labels stay readable at 3x', (tester) async {
      await loadRealFonts();
      await pumpCodex(
        tester,
        size: const Size(360, 640),
        textScaler: const TextScaler.linear(3),
      );
      await tester.enterText(searchField, 'Mio');
      await tester.pumpAndSettle();
      final cost = find.descendant(
        of: detail,
        matching: find.text('Upgrade cost'),
      );
      expect(cost, findsOneWidget);
      expect(
        breaksInsideWord(tester, cost, const TextScaler.linear(3)),
        isFalse,
        reason: 'The upgrade cost label should not break inside a word.',
      );
    });

    testWidgets('signature names and descriptions stay readable at 3x', (
      tester,
    ) async {
      await loadRealFonts();
      await pumpCodex(
        tester,
        size: const Size(360, 640),
        textScaler: const TextScaler.linear(3),
      );
      await tester.enterText(searchField, 'Akane');
      await tester.pumpAndSettle();
      final title = find.descendant(
        of: detail,
        matching: find.text('Hearthfire'),
      );
      final description = find.descendant(
        of: detail,
        matching: find.text(Character.akane.signature.role(englishL10n)),
      );
      for (final text in [title, description]) {
        expect(text, findsOneWidget);
        expect(
          breaksInsideWord(tester, text, const TextScaler.linear(3)),
          isFalse,
          reason: 'Signature text should wrap only at word boundaries.',
        );
      }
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

        testWidgets('the rank badge never overlaps tile art or label at '
            '${size.width.toInt()}x${size.height.toInt()} text '
            'x${scaler.scale(1).round()}', (tester) async {
          await loadRealFonts();
          await pumpCodex(tester, size: size, textScaler: scaler);
          for (final entry in CodexData.characters) {
            final tile = tileFinder(entry.character);
            await tester.ensureVisible(tile);
            final tileRect = tester.getRect(tile);
            final badge = find.descendant(
              of: tile,
              matching: find.text(entry.character.rank.label),
            );
            expect(
              badge,
              findsOneWidget,
              reason: '${entry.character.name} tile must show its rank badge',
            );
            final badgeRect = tester.getRect(badge);
            expect(
              tileRect.contains(badgeRect.topLeft) &&
                  tileRect.contains(badgeRect.bottomRight),
              isTrue,
              reason:
                  'the rank badge must stay inside the '
                  '${entry.character.name} tile bounds',
            );
            final sprites = find.descendant(
              of: tile,
              matching: find.byType(OrionAtlasSprite),
            );
            expect(sprites, findsWidgets);
            for (final element in sprites.evaluate()) {
              final spriteRect = tester.getRect(find.byWidget(element.widget));
              expect(
                badgeRect.overlaps(spriteRect),
                isFalse,
                reason:
                    'the rank badge overlays sprite space on '
                    '${entry.character.name} '
                    'at $size text x${scaler.scale(1).round()}',
              );
            }
            final label = find.descendant(
              of: tile,
              matching: find.text(entry.label(englishL10n)),
            );
            expect(label, findsOneWidget);
            expect(
              badgeRect.overlaps(tester.getRect(label)),
              isFalse,
              reason:
                  'the rank badge overlaps the ${entry.label(englishL10n)} tile label',
            );
          }
        });
      }

      testWidgets('the detail header keeps its title and cost whole at '
          '${size.width.toInt()}x${size.height.toInt()} 3x text', (
        tester,
      ) async {
        await loadRealFonts();
        await pumpCodex(
          tester,
          size: size,
          textScaler: const TextScaler.linear(3),
        );
        for (final entry in CodexData.characters) {
          // Query the fullName: a bare displayName like "Rin" is a substring
          // of Hikari's "Dawnbringer" epithet and would not isolate her tile.
          await tester.enterText(
            searchField,
            entry.character.fullName(englishL10n),
          );
          await tester.pump();
          expect(
            tileFinder(entry.character),
            findsOneWidget,
            reason: 'search must isolate the ${entry.character.name} tile',
          );
          expect(detail, findsOneWidget);
          final title = find.descendant(
            of: detail,
            matching: find.text(entry.label(englishL10n).toUpperCase()),
          );
          expect(
            title,
            findsOneWidget,
            reason: 'the detail must headline ${entry.label(englishL10n)}',
          );
          expect(
            tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
            isFalse,
            reason:
                'the ${entry.label(englishL10n)} detail title truncates at $size 3x',
          );
          expect(
            breaksInsideWord(tester, title, const TextScaler.linear(3)),
            isFalse,
            reason:
                'the ${entry.label(englishL10n)} detail header splits the name '
                'mid-word at $size 3x — wrap at spaces only',
          );
          final cost = find.descendant(
            of: detail,
            matching: find.text('${entry.baseStats.cost}g'),
          );
          expect(
            cost,
            findsOneWidget,
            reason:
                'the detail must show the real ${entry.label(englishL10n)} cost',
          );
          expect(
            tester.renderObject<RenderParagraph>(cost).didExceedMaxLines,
            isFalse,
            reason:
                'the ${entry.label(englishL10n)} detail cost truncates at $size 3x',
          );
        }
        expect(tester.takeException(), isNull);
      });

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
          'Characters': 'Dawnbreak',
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
                          widget.properties.label == 'Akane',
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

    testWidgets('the detail reports upgrade cost and every base specialty '
        'metric', (tester) async {
      await pumpCodex(tester);
      final missing = <String>[];
      for (final entry in CodexData.characters) {
        // Query the fullName for the same Dawnbringer/Rin substring reason.
        await tester.enterText(
          searchField,
          entry.character.fullName(englishL10n),
        );
        await tester.pump();
        expect(
          tileFinder(entry.character),
          findsOneWidget,
          reason: 'search must isolate the ${entry.character.name} tile',
        );
        expect(detail, findsOneWidget);
        if (find
            .descendant(of: detail, matching: find.text('Upgrade cost'))
            .evaluate()
            .isEmpty) {
          missing.add('${entry.label(englishL10n)}: "Upgrade cost" label');
        }
        if (find
            .descendant(of: detail, matching: find.text('${entry.upgradeCost}'))
            .evaluate()
            .isEmpty) {
          missing.add(
            '${entry.label(englishL10n)}: "${entry.upgradeCost}" upgrade cost value',
          );
        }
        for (final (key, value) in expectedSpecialtyLines(entry.baseStats)) {
          if (find
              .descendant(of: detail, matching: find.text(key))
              .evaluate()
              .isEmpty) {
            missing.add('${entry.label(englishL10n)}: "$key" metric label');
          }
          if (find
              .descendant(of: detail, matching: find.text(value))
              .evaluate()
              .isEmpty) {
            missing.add(
              '${entry.label(englishL10n)}: "$value" ($key) metric value',
            );
          }
        }
      }
      expect(
        missing,
        isEmpty,
        reason:
            'the member detail dropped metrics the codex card showed — '
            'upgradeCost and the live _specialtyLines values from '
            'GameBalance: $missing',
      );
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
            home: OrionMenuShell(
              destination: OrionMenuDestination.codex,
              medalEarned: 0,
              medalTotal: 21,
              scrip: 0,
              onDestinationSelected: (_) {},
              onOpenSettings: () {},
              child: CodexView(
                progress: CampaignProgress(),
                embeddedInMenuShell: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // A prior Characters selection leaves that list scrolled to the revealed
      // detail; return it to the top so the next scene can tap a tile. The
      // Enemies list keeps its offset so its trailing grid stays built in the
      // compact captures.
      final charactersList = find.byKey(const PageStorageKey<int>(0));
      if (charactersList.evaluate().isNotEmpty) {
        tester.widget<ListView>(charactersList).controller?.jumpTo(0);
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

    await pumpScene(const Size(390, 844));
    // Grid tiles decode through the bounded cacheWidth path, so there is no
    // SpriteWidget to await — prime each tile's own Image provider, then
    // confirm the tile renders its Image before the capture. Do this before
    // selecting a tile, because the reveal scrolls the grid offscreen.
    final codexContext = tester.element(find.byType(CodexView));
    for (final member in Character.values) {
      final tile = find.byKey(ValueKey('codex-tile-${member.name}'));
      final image = tester.widget<Image>(
        find.descendant(of: tile, matching: find.byType(Image)),
      );
      await tester.runAsync(() => precacheImage(image.image, codexContext));
    }
    await tester.pumpAndSettle();
    // Flutter builds each tile Image's RawImage with a null image before the
    // decode completes — the Image widget existing proves nothing; require
    // every tile's decoded face image before the capture.
    for (final member in Character.values) {
      final tileFaces = find.descendant(
        of: find.byKey(ValueKey('codex-tile-${member.name}')),
        matching: find.byType(RawImage),
      );
      for (var attempt = 0; attempt < 20; attempt += 1) {
        final faces = tester.widgetList<RawImage>(tileFaces);
        if (faces.isNotEmpty && faces.every((face) => face.image != null)) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
      }
      final faces = tester.widgetList<RawImage>(tileFaces);
      expect(
        faces,
        isNotEmpty,
        reason:
            '${member.displayName(englishL10n)} face must render before the capture.',
      );
      expect(
        faces.every((face) => face.image != null),
        isTrue,
        reason:
            '${member.displayName(englishL10n)} face must decode before the capture.',
      );
    }
    await tapTile(const ValueKey('codex-tile-hikari'));
    expect(find.byKey(const ValueKey('codex-detail')), findsOneWidget);
    await tester.runAsync(
      () =>
          captureReactorRimFixture(boundaryKey, 'fixture-codex-characters.png'),
    );

    await pumpScene(const Size(360, 640));
    await tapTile(const ValueKey('codex-tile-hikari'));
    await tester.runAsync(
      () => captureReactorRimFixture(
        boundaryKey,
        'fixture-codex-characters-compact.png',
      ),
    );

    await pumpScene(
      const Size(360, 640),
      textScaler: const TextScaler.linear(3),
    );
    await tapTile(const ValueKey('codex-tile-hikari'));
    await tester.runAsync(
      () => captureReactorRimFixture(
        boundaryKey,
        'fixture-codex-characters-large-text.png',
      ),
    );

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
