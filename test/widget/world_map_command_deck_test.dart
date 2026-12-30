import 'dart:ui' show Tristate;

import 'package:flame/flame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart'
    show SemanticsAction, SemanticsData, SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/stage_text.dart';
import 'package:orion/game/rules/stage_modifier_rules.dart';
import 'package:orion/l10n/app_localizations.dart' show lookupAppLocalizations;
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_menu_shell.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/game/ui/sector_map_layout.dart';
import 'package:orion/game/ui/world_map_view.dart';

import '../support/reactor_rim_visual_capture.dart';
import '../support/real_fonts.dart';

final AppLocalizations en = lookupAppLocalizations(const Locale('en'));

AppLocalizations l10nFor(Locale locale) => lookupAppLocalizations(locale);

/// Clears [ids] at [medal]; every other stage stays untouched.
CampaignProgress progressClearing(
  Set<String> ids, {
  StageMedal medal = StageMedal.clear,
}) => CampaignProgress(
  bestResultsByStageId: {
    for (final id in ids) id: StageResult(medal: medal, bestBaseHealth: 20),
  },
);

/// The Hearth health the panel must announce for [stage] under the
/// modifiers [progress] derives — the same formula production runs.
int expectedHull(CampaignProgress progress, StageDefinition stage) {
  final modifiers = CampaignModifiers.fromProgress(
    progress,
    OrionCampaign.stages,
  );
  return StageModifierRules.effectiveStartingBaseHealth(
    campaignAdjustedBaseHealth: modifiers.adjustedStartingBaseHealth,
    stageModifiers: stage.modifiers,
  );
}

Finder nodeFinder(String stageId) =>
    find.byKey(ValueKey('sector-stage-$stageId'));

Finder deployFinder() => find.byKey(const ValueKey('map-deploy-button'));

Finder panelFinder() => find.byKey(const ValueKey('map-selected-panel'));

OrionPrimaryButton deployButton(WidgetTester tester) =>
    tester.widget<OrionPrimaryButton>(deployFinder());

SemanticsData deploySemantics(WidgetTester tester) =>
    tester.getSemantics(deployFinder()).getSemanticsData();

SemanticsData nodeSemantics(WidgetTester tester, String stageId) =>
    tester.getSemantics(nodeFinder(stageId)).getSemanticsData();

/// The saving spinner animates forever, so busy states never let
/// `pumpAndSettle` come to rest; pump a fixed run of frames instead.
Future<void> settleBusy(WidgetTester tester) async {
  for (var i = 0; i < 6; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The panel's one-sentence semantics label for [stage] under [progress].
String panelLabel(
  AppLocalizations l10n,
  StageDefinition stage,
  CampaignProgress progress,
) => l10n.mapPanelSemantics(
  stage.name(l10n),
  stage.waves.length,
  expectedHull(progress, stage),
);

/// The theme with the generated CJK metrics font installed the way the
/// l10n layout tests do it: the text theme's fallback covers
/// ChakraPetch-family styles, while [loadCjkTitleMetrics] covers the
/// readout/title styles whose `fontFamilyFallback` is hard-coded to
/// ChakraPetch. Latin copy never reaches either fallback, so English
/// fixtures measure identically under it.
ThemeData cjkTheme() => orionThemeData.copyWith(
  textTheme: orionThemeData.textTheme.apply(
    fontFamilyFallback: const [cjkMetricsFamily],
  ),
);

Widget buildMap({
  required CampaignProgress progress,
  List<StageDefinition>? stages,
  CampaignModifiers? campaignModifiers,
  bool isBusy = false,
  ValueChanged<StageDefinition>? onDeploy,
  Locale? locale,
  TextScaler? textScaler,
  bool inShell = false,
  String? shellFeedback,
  ThemeData? theme,
}) {
  final resolvedStages = stages ?? OrionCampaign.stages;
  final map = WorldMapView(
    stages: resolvedStages,
    progress: progress,
    // Production always derives modifiers from progress; default to the
    // same derivation so fixture headers (e.g. the Challenge Badge) match
    // what players see. Explicit modifiers still override this default.
    campaignModifiers:
        campaignModifiers ??
        CampaignModifiers.fromProgress(progress, resolvedStages),
    isBusy: isBusy,
    onDeploy: onDeploy ?? (_) {},
  );
  return MaterialApp(
    // The product app hides this banner; a fixture host must too, or the
    // parity evidence carries a stripe the shipped game never shows.
    debugShowCheckedModeBanner: false,
    theme: theme ?? orionThemeData,
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    builder: textScaler == null
        ? null
        : (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
    home: inShell
        ? OrionMenuShell(
            destination: OrionMenuDestination.sectors,
            medalEarned: progress.totalMedalRank,
            medalTotal: resolvedStages.length * 3,
            scrip: 0,
            feedback: shellFeedback,
            navigationEnabled: !isBusy,
            onDestinationSelected: (_) {},
            onOpenSettings: () {},
            child: map,
          )
        : Scaffold(body: map),
  );
}

/// Every stage-art sprite on the map (nodes plus the selected-route
/// panel); the backdrop is scene art and never matches this filter.
List<OrionAtlasSprite> stageArtSprites(WidgetTester tester) => tester
    .widgetList<OrionAtlasSprite>(
      find.descendant(
        of: find.byType(WorldMapView),
        matching: find.byType(OrionAtlasSprite),
      ),
    )
    .where((sprite) => sprite.art.fileName.startsWith('reactor_rim_ui/stages/'))
    .toList();

/// Warms the exact `ResizeImage` cache entries the map's `Image.asset`
/// branch decodes, at the same `cacheWidth` the view computes. Finding
/// the `Image` widgets or loading Flame's sprite cache is not enough —
/// a capture taken before these futures resolve paints placeholders.
Future<void> warmStageArt(WidgetTester tester) async {
  await tester.runAsync(() async {
    final cacheWidth = (80 * tester.view.devicePixelRatio).round();
    for (final stage in OrionCampaign.stages) {
      await precacheImage(
        ResizeImage.resizeIfNeeded(
          cacheWidth,
          null,
          AssetImage('assets/images/reactor_rim_ui/stages/${stage.id}.png'),
        ),
        tester.element(find.byType(WorldMapView)),
      );
    }
  });
}

/// The map column's scroll position, for the no-scroll layout proofs.
ScrollableState mapScrollable(WidgetTester tester) =>
    tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(WorldMapView),
        matching: find.byType(Scrollable),
      ),
    );

/// A semantics node's rect composed up to the root view. [SemanticsNode
/// .rect] is in the node's own coordinate space, so ancestor transforms
/// must be applied before comparing with a widget-space rect. The result
/// is in physical pixels — widget-space rects must be scaled by the view's
/// device pixel ratio first.
Rect semanticsGlobalRect(SemanticsNode node) {
  var rect = node.rect;
  SemanticsNode? current = node;
  while (current != null) {
    final transform = current.transform;
    if (transform != null) {
      rect = MatrixUtils.transformRect(transform, rect);
    }
    current = current.parent;
  }
  return rect;
}

/// Every node in the semantics tree, for counting how many times a
/// string is announced.
Iterable<SemanticsNode> semanticsNodes(SemanticsNode root) sync* {
  yield root;
  final children = <SemanticsNode>[];
  root.visitChildren((child) {
    children.add(child);
    return true;
  });
  for (final child in children) {
    yield* semanticsNodes(child);
  }
}

/// Tabs until the Deploy button holds focus, like a keyboard user
/// reaches it; returns whether it ever did. A disabled Deploy is skipped
/// by traversal, so this also proves unreachability when it returns
/// false.
Future<bool> focusDeployButton(WidgetTester tester) async {
  for (var i = 0; i < 60; i += 1) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    if (deployHasFocus(tester)) return true;
  }
  return false;
}

/// Whether primary focus currently sits inside the Deploy button's
/// subtree.
bool deployHasFocus(WidgetTester tester) {
  final primary = FocusManager.instance.primaryFocus?.context;
  if (primary == null) return false;
  return find
      .ancestor(
        of: find.byElementPredicate((element) => element == primary),
        matching: deployFinder(),
      )
      .evaluate()
      .isNotEmpty;
}

void main() {
  group('selection', () {
    testWidgets('the recommended route is selected first', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(buildMap(progress: CampaignProgress()));
        await tester.pumpAndSettle();

        // Empty progress: the first unfinished unlocked main stage.
        expect(
          nodeSemantics(
            tester,
            OrionCampaign.stageOneId,
          ).flagsCollection.isSelected,
          Tristate.isTrue,
        );
        expect(
          find.bySemanticsLabel(
            panelLabel(en, OrionCampaign.stageOne, CampaignProgress()),
          ),
          findsOneWidget,
        );

        // Clearing stage one moves the recommendation to stage two.
        await tester.pumpWidget(
          buildMap(progress: progressClearing({OrionCampaign.stageOneId})),
        );
        await tester.pumpAndSettle();
        expect(
          nodeSemantics(tester, 'nebula-relay').flagsCollection.isSelected,
          Tristate.isTrue,
        );
        expect(
          nodeSemantics(
            tester,
            OrionCampaign.stageOneId,
          ).flagsCollection.isSelected,
          Tristate.isFalse,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('tapping a route selects only it and opens nothing', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final progress = progressClearing({
          OrionCampaign.stageOneId,
          'nebula-relay',
        });
        final deployed = <StageDefinition>[];
        await tester.pumpWidget(
          buildMap(progress: progress, onDeploy: deployed.add),
        );
        await tester.pumpAndSettle();

        for (final stage in OrionCampaign.stages) {
          await tester.tap(nodeFinder(stage.id));
          await tester.pumpAndSettle();

          expect(deployed, isEmpty, reason: '${stage.id} tap must not deploy');
          for (final other in OrionCampaign.stages) {
            expect(
              nodeSemantics(tester, other.id).flagsCollection.isSelected,
              other.id == stage.id ? Tristate.isTrue : Tristate.isFalse,
              reason: '${other.id} selected state under ${stage.id}',
            );
          }
          // The panel re-reads name, wave count and Hearth health.
          expect(
            find.bySemanticsLabel(panelLabel(en, stage, progress)),
            findsOneWidget,
            reason: '${stage.id} panel sentence',
          );
          // The panel picture is this route's square-cropped key art.
          final panelSprite = tester.widget<OrionAtlasSprite>(
            find.descendant(
              of: panelFinder(),
              matching: find.byType(OrionAtlasSprite),
            ),
          );
          expect(
            panelSprite.art.fileName,
            'reactor_rim_ui/stages/${stage.id}.png',
          );
        }
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('selection survives a same-progress rebuild and resets when '
        'the recommendation moves', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final progress = progressClearing({
          OrionCampaign.stageOneId,
          'nebula-relay',
        });
        await tester.pumpWidget(buildMap(progress: progress));
        await tester.pumpAndSettle();

        await tester.tap(nodeFinder('salvage-rift'));
        await tester.pumpAndSettle();
        expect(
          nodeSemantics(tester, 'salvage-rift').flagsCollection.isSelected,
          Tristate.isTrue,
        );

        // Same progress, fresh progress object: selection is kept.
        await tester.pumpWidget(
          buildMap(
            progress: CampaignProgress(
              bestResultsByStageId: Map.of(progress.bestResultsByStageId),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          nodeSemantics(tester, 'salvage-rift').flagsCollection.isSelected,
          Tristate.isTrue,
        );

        // The recommendation moves to Aurora Gate once Dead Foundry clears;
        // the stale selection resets to it.
        await tester.pumpWidget(
          buildMap(
            progress: progressClearing({
              OrionCampaign.stageOneId,
              'nebula-relay',
              'asteroid-foundry',
            }),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          nodeSemantics(tester, 'salvage-rift').flagsCollection.isSelected,
          Tristate.isFalse,
        );
        expect(
          nodeSemantics(tester, 'aurora-gate').flagsCollection.isSelected,
          Tristate.isTrue,
        );
      } finally {
        semantics.dispose();
      }
    });
  });

  group('panel and Deploy', () {
    testWidgets('Hearth health follows campaign and stage modifiers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        // No bonus: 20 everywhere except White Bastion's -5 penalty.
        var progress = CampaignProgress();
        await tester.pumpWidget(buildMap(progress: progress));
        await tester.pumpAndSettle();

        // The expected sentence is built from the literal required hull —
        // the test must not recompute production's modifier formula, or a
        // formula regression would move both sides together.
        Future<void> expectHull(StageDefinition stage, int hull) async {
          await tester.tap(nodeFinder(stage.id));
          await tester.pumpAndSettle();
          expect(
            find.bySemanticsLabel(
              en.mapPanelSemantics(stage.name(en), stage.waves.length, hull),
            ),
            findsOneWidget,
            reason: '${stage.id} should announce $hull Hearth health',
          );
        }

        await expectHull(OrionCampaign.stageOne, 20);
        await expectHull(OrionCampaign.stageById('void-bastion'), 15);

        // Clearing White Bastion banks +5 campaign health: 25, and the
        // Bastion's own penalty lands on 20.
        progress = progressClearing({'void-bastion'});
        await tester.pumpWidget(buildMap(progress: progress));
        await tester.pumpAndSettle();
        await expectHull(OrionCampaign.stageOne, 25);
        await expectHull(OrionCampaign.stageById('void-bastion'), 20);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('Deploy calls back once with the selected route', (
      tester,
    ) async {
      final progress = progressClearing({
        OrionCampaign.stageOneId,
        'nebula-relay',
      });
      final deployed = <StageDefinition>[];
      await tester.pumpWidget(
        buildMap(progress: progress, onDeploy: deployed.add),
      );
      await tester.pumpAndSettle();

      // The recommendation is Dead Foundry; deploy it directly.
      await tester.tap(deployFinder());
      await tester.pumpAndSettle();
      expect(deployed.map((stage) => stage.id), ['asteroid-foundry']);

      // Select Sunken Depot, then deploy: only it dispatches.
      await tester.tap(nodeFinder('salvage-rift'));
      await tester.pumpAndSettle();
      await tester.tap(deployFinder());
      await tester.pumpAndSettle();
      expect(deployed.map((stage) => stage.id), [
        'asteroid-foundry',
        'salvage-rift',
      ]);
    });

    testWidgets('locked Deploy is disabled and names the unlocking route', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final deployed = <StageDefinition>[];
        await tester.pumpWidget(
          buildMap(progress: CampaignProgress(), onDeploy: deployed.add),
        );
        await tester.pumpAndSettle();

        // Singularity Core is locked behind Aurora Gate.
        await tester.tap(nodeFinder('singularity-core'));
        await tester.pumpAndSettle();

        final unlocker = OrionCampaign.stageById('aurora-gate');
        final reason = en.mapUnlockReason(unlocker.name(en));
        final lockedLabel = en.commonStatusLocked.toUpperCase();
        expect(deployButton(tester).label, lockedLabel);
        expect(deployButton(tester).subline, reason);
        expect(deployButton(tester).loading, isFalse);
        expect(deployButton(tester).onPressed, isNull);

        final data = deploySemantics(tester);
        expect(data.label, en.flarePackStateSemantics(lockedLabel, reason));
        expect(data.flagsCollection.isEnabled, Tristate.isFalse);
        expect(data.actions & SemanticsAction.tap.index, 0);

        // Pointer, keyboard and screen-reader activation all stay inert:
        // the control reports no tap action at all.
        await tester.tap(deployFinder());
        await tester.pumpAndSettle();
        expect(deployed, isEmpty);
        final node = tester.getSemantics(deployFinder());
        expect(node.getSemanticsData().actions & SemanticsAction.tap.index, 0);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('busy Deploy shows the saving spinner and stays inert', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final deployed = <StageDefinition>[];
        await tester.pumpWidget(
          buildMap(
            progress: CampaignProgress(),
            isBusy: true,
            onDeploy: deployed.add,
          ),
        );
        await settleBusy(tester);

        expect(deployButton(tester).label, en.mapDeploy);
        expect(deployButton(tester).subline, en.commonSaving);
        expect(deployButton(tester).loading, isTrue);
        expect(
          find.descendant(
            of: deployFinder(),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );

        final data = deploySemantics(tester);
        expect(data.flagsCollection.isEnabled, Tristate.isFalse);
        expect(data.actions & SemanticsAction.tap.index, 0);

        await tester.tap(deployFinder());
        await tester.pump();
        expect(deployed, isEmpty);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('keyboard activation deploys the selected route once', (
      tester,
    ) async {
      final progress = progressClearing({OrionCampaign.stageOneId});
      final deployed = <StageDefinition>[];
      await tester.pumpWidget(
        buildMap(progress: progress, onDeploy: deployed.add),
      );
      await tester.pumpAndSettle();

      // Tab until the Deploy button holds focus, then press Enter.
      expect(
        await focusDeployButton(tester),
        isTrue,
        reason: 'Deploy never received keyboard focus',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(deployed.map((stage) => stage.id), ['nebula-relay']);
    });

    testWidgets('locked and busy Deploy stay inert for the keyboard', (
      tester,
    ) async {
      final progress = progressClearing({OrionCampaign.stageOneId});
      final deployed = <StageDefinition>[];
      await tester.pumpWidget(
        buildMap(progress: progress, onDeploy: deployed.add),
      );
      await tester.pumpAndSettle();
      expect(
        await focusDeployButton(tester),
        isTrue,
        reason: 'Deploy never received keyboard focus',
      );

      // Busy: loading flips the same OrionPrimaryButton element's
      // enabled flag off. InkWell's canRequestFocus follows enabled, and
      // FocusNode unfocuses when it flips false — assert that framework
      // state, prove traversal cannot reach the disabled control either,
      // then Enter must dispatch nothing.
      await tester.pumpWidget(
        buildMap(progress: progress, isBusy: true, onDeploy: deployed.add),
      );
      await settleBusy(tester);
      expect(deployButton(tester).loading, isTrue);
      expect(
        deployHasFocus(tester),
        isFalse,
        reason: 'disabled Deploy must not hold focus',
      );
      expect(
        await focusDeployButton(tester),
        isFalse,
        reason: 'Tab traversal must skip the busy Deploy',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(deployed, isEmpty, reason: 'busy Deploy fired on Enter');

      // Locked: isolate the scenario with a fresh mount — the busy
      // phase's bounded Tab probe leaves focus on an arbitrary control
      // and its Enter can select a route, neither of which may leak
      // into the enabled-to-locked transition proven here. On the fresh
      // mount the recommended route is selected again, so prove Deploy
      // is enabled and focused before selecting a locked node.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        buildMap(progress: progress, onDeploy: deployed.add),
      );
      await tester.pumpAndSettle();
      expect(
        deployButton(tester).onPressed,
        isNotNull,
        reason: 'locked phase must start from an enabled Deploy',
      );
      expect(
        await focusDeployButton(tester),
        isTrue,
        reason: 'Deploy never received keyboard focus',
      );
      await tester.tap(nodeFinder('singularity-core'));
      await tester.pumpAndSettle();
      // A locked selection draws the disabled button under the
      // forwarding gesture — a remount, so focus is gone for certain.
      // Assert the drawn state, prove Tab still cannot reach it, and
      // Enter dispatches nothing.
      expect(deployButton(tester).onPressed, isNull);
      expect(
        deployHasFocus(tester),
        isFalse,
        reason: 'locked Deploy must not hold focus',
      );
      expect(
        await focusDeployButton(tester),
        isFalse,
        reason: 'Tab traversal must skip the locked Deploy',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(deployed, isEmpty, reason: 'locked Deploy fired on Enter');
    });

    testWidgets('screen-reader activation deploys the selected route', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final deployed = <StageDefinition>[];
        await tester.pumpWidget(
          buildMap(
            progress: progressClearing({OrionCampaign.stageOneId}),
            onDeploy: deployed.add,
          ),
        );
        await tester.pumpAndSettle();

        final data = deploySemantics(tester);
        expect(data.label, en.mapDeploySemantics('Frozen Rail Yard'));
        expect(data.actions & SemanticsAction.tap.index, isNot(0));

        final node = tester.getSemantics(deployFinder());
        node.owner!.performAction(node.id, SemanticsAction.tap);
        await tester.pumpAndSettle();
        expect(deployed.map((stage) => stage.id), ['nebula-relay']);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('two taps in one frame read the fire-time selection', (
      tester,
    ) async {
      // Dead Foundry cleared leaves Sunken Depot and Aurora Gate open while
      // White Bastion and The Cold Heart stay locked.
      final progress = progressClearing({
        OrionCampaign.stageOneId,
        'nebula-relay',
        'asteroid-foundry',
      });
      final deployed = <StageDefinition>[];
      await tester.pumpWidget(
        buildMap(progress: progress, onDeploy: deployed.add),
      );
      await tester.pumpAndSettle();

      // Open -> locked -> Deploy, all before a frame: nothing dispatches.
      await tester.tap(nodeFinder('salvage-rift'));
      await tester.tap(nodeFinder('singularity-core'));
      await tester.tap(deployFinder());
      await tester.pumpAndSettle();
      expect(deployed, isEmpty);
      expect(
        nodeSemantics(tester, 'singularity-core').flagsCollection.isSelected,
        Tristate.isTrue,
      );

      // Open -> another open -> Deploy dispatches only the second route.
      // Settle on an open selection first so the drawn Deploy is enabled;
      // the same-frame taps then exercise the fire-time read.
      await tester.tap(nodeFinder('aurora-gate'));
      await tester.pumpAndSettle();
      deployed.clear();
      await tester.tap(nodeFinder('salvage-rift'));
      await tester.tap(deployFinder());
      await tester.pumpAndSettle();
      expect(deployed.map((stage) => stage.id), ['salvage-rift']);
    });

    testWidgets('a drawn-locked Deploy still reaches the fire-time guard', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        // Dead Foundry cleared: Sunken Depot and Aurora Gate open, the
        // Bastion and the Core still locked.
        final progress = progressClearing({
          OrionCampaign.stageOneId,
          'nebula-relay',
          'asteroid-foundry',
        });
        final deployed = <StageDefinition>[];
        await tester.pumpWidget(
          buildMap(progress: progress, onDeploy: deployed.add),
        );
        await tester.pumpAndSettle();

        // Draw the locked state — disabled for pointer, keyboard and
        // screen reader alike — then re-select an open route and press
        // Deploy before the next frame. The tap must still reach the
        // fire-time guard, which launches the now-open route.
        await tester.tap(nodeFinder('singularity-core'));
        await tester.pumpAndSettle();
        expect(deployButton(tester).onPressed, isNull);
        final drawnLocked = deploySemantics(tester);
        expect(drawnLocked.flagsCollection.isEnabled, Tristate.isFalse);
        expect(drawnLocked.actions & SemanticsAction.tap.index, 0);
        // The disabled button keeps its own announced label.
        expect(
          drawnLocked.label,
          en.flarePackStateSemantics(
            en.commonStatusLocked.toUpperCase(),
            en.mapUnlockReason(OrionCampaign.stageById('aurora-gate').name(en)),
          ),
        );
        // The forwarding gesture must not leak an unlabeled actionable
        // semantics node over the disabled button. Ancestor rects are in
        // each node's own coordinate space and semantics geometry is in
        // physical pixels, so compose transforms and scale the widget
        // rect into the same space before comparing.
        final pixelRatio = tester.view.devicePixelRatio;
        final deployRectLogical = tester.getRect(deployFinder());
        final deployRect = Rect.fromLTRB(
          deployRectLogical.left * pixelRatio,
          deployRectLogical.top * pixelRatio,
          deployRectLogical.right * pixelRatio,
          deployRectLogical.bottom * pixelRatio,
        );
        var ancestor = tester.getSemantics(deployFinder()).parent;
        var leakedActionable = false;
        while (ancestor != null) {
          final data = ancestor.getSemanticsData();
          if (data.label.isEmpty &&
              data.hasAction(SemanticsAction.tap) &&
              semanticsGlobalRect(ancestor).overlaps(deployRect)) {
            leakedActionable = true;
            break;
          }
          ancestor = ancestor.parent;
        }
        expect(
          leakedActionable,
          isFalse,
          reason: 'unlabeled actionable semantics node overlaps Deploy',
        );

        await tester.tap(nodeFinder('salvage-rift'));
        await tester.tap(deployFinder());
        await tester.pumpAndSettle();
        expect(deployed.map((stage) => stage.id), ['salvage-rift']);

        // Drawn locked once more: a same-frame locked selection reaches
        // the handler but dispatches nothing.
        deployed.clear();
        await tester.tap(nodeFinder('singularity-core'));
        await tester.pumpAndSettle();
        expect(deployButton(tester).onPressed, isNull);
        await tester.tap(nodeFinder('void-bastion'));
        await tester.tap(deployFinder());
        await tester.pumpAndSettle();
        expect(deployed, isEmpty);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('locked wins over busy and locked routes stay selectable '
        'while busy', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final progress = progressClearing({OrionCampaign.stageOneId});
        final deployed = <StageDefinition>[];
        await tester.pumpWidget(
          buildMap(progress: progress, isBusy: true, onDeploy: deployed.add),
        );
        await settleBusy(tester);

        Rect rectOf(String id) => tester.getRect(nodeFinder(id));
        final resting = {
          for (final stage in OrionCampaign.stages) stage.id: rectOf(stage.id),
        };

        // Aurora Gate is locked; its panel/button show the lock, not
        // SAVING, even though a save is in flight.
        await tester.tap(nodeFinder('aurora-gate'));
        await settleBusy(tester);
        final reason = en.mapUnlockReason(
          OrionCampaign.stageById('asteroid-foundry').name(en),
        );
        expect(deployButton(tester).label, en.commonStatusLocked.toUpperCase());
        expect(deployButton(tester).subline, reason);
        expect(deployButton(tester).loading, isFalse);
        expect(deployButton(tester).onPressed, isNull);

        // And an open route still selects and shows the saving state —
        // the spinner itself, not just the flag — while every node keeps
        // its painted position.
        await tester.tap(nodeFinder('nebula-relay'));
        await settleBusy(tester);
        expect(deployButton(tester).loading, isTrue);
        expect(deployButton(tester).subline, en.commonSaving);
        expect(
          find.descendant(
            of: deployFinder(),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        for (final stage in OrionCampaign.stages) {
          expect(
            rectOf(stage.id),
            resting[stage.id],
            reason: '${stage.id} moved while busy',
          );
        }
      } finally {
        semantics.dispose();
      }
    });
  });

  group('locked unlock reasons', () {
    // Every locked route names the route whose clear opens it. With empty
    // progress six routes are locked; each names its single dependency.
    const expectedUnlockers = {
      'nebula-relay': 'outpost-alpha',
      'salvage-rift': 'nebula-relay',
      'asteroid-foundry': 'nebula-relay',
      'aurora-gate': 'asteroid-foundry',
      'void-bastion': 'aurora-gate',
      'singularity-core': 'aurora-gate',
    };

    for (final locale in [
      const Locale('en'),
      AppLanguage.ja.locale,
      AppLanguage.zhHant.locale,
    ]) {
      testWidgets('locked routes name their unlocker in $locale', (
        tester,
      ) async {
        final l10n = l10nFor(locale);
        await tester.pumpWidget(
          buildMap(progress: CampaignProgress(), locale: locale),
        );
        await tester.pumpAndSettle();

        for (final entry in expectedUnlockers.entries) {
          await tester.tap(nodeFinder(entry.key));
          await tester.pumpAndSettle();
          final unlocker = OrionCampaign.stages.firstWhere(
            (stage) => stage.id == entry.value,
          );
          expect(
            deployButton(tester).subline,
            l10n.mapUnlockReason(unlocker.name(l10n)),
            reason: '${entry.key} unlock reason in $locale',
          );
        }
      });
    }
  });

  group('node states', () {
    testWidgets('badge icons distinguish locked, open and clear/silver/gold', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildMap(
          progress: CampaignProgress(
            bestResultsByStageId: const {
              'outpost-alpha': StageResult(
                medal: StageMedal.gold,
                bestBaseHealth: 20,
              ),
              'nebula-relay': StageResult(
                medal: StageMedal.silver,
                bestBaseHealth: 15,
              ),
              'salvage-rift': StageResult(
                medal: StageMedal.clear,
                bestBaseHealth: 12,
              ),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      IconData? badgeIcon(String stageId) {
        final icons = tester.widgetList<Icon>(
          find.descendant(of: nodeFinder(stageId), matching: find.byType(Icon)),
        );
        expect(icons, hasLength(1), reason: '$stageId badge count');
        return icons.single.icon;
      }

      expect(badgeIcon('outpost-alpha'), Icons.emoji_events);
      expect(badgeIcon('nebula-relay'), Icons.military_tech);
      expect(badgeIcon('salvage-rift'), Icons.check_circle);
      // asteroid-foundry is unlocked (nebula-relay cleared) but uncleared.
      expect(badgeIcon('asteroid-foundry'), Icons.place_rounded);
      // aurora-gate waits on asteroid-foundry.
      expect(badgeIcon('aurora-gate'), Icons.lock_rounded);
      expect(badgeIcon('singularity-core'), Icons.lock_rounded);
    });

    testWidgets('open unselected nodes keep the mockup pale border', (
      tester,
    ) async {
      await tester.pumpWidget(buildMap(progress: CampaignProgress()));
      await tester.pumpAndSettle();

      // Select locked Dead Foundry so Frozen Rail Yard is open but
      // unselected — the case where cyan borders read as two selections.
      await tester.tap(nodeFinder('asteroid-foundry'));
      await tester.pumpAndSettle();

      final discs = tester
          .widgetList<Container>(
            find.descendant(
              of: nodeFinder(OrionCampaign.stageOneId),
              matching: find.byType(Container),
            ),
          )
          .where((container) {
            final decoration = container.decoration;
            if (decoration is! BoxDecoration) return false;
            final border = decoration.border;
            return decoration.shape == BoxShape.circle &&
                border is Border &&
                border.top.width == 2.5;
          })
          .toList();
      expect(discs, hasLength(1), reason: 'exactly one node disc container');
      final decoration = discs.single.decoration! as BoxDecoration;
      final border = decoration.border! as Border;
      expect(border.top.color, const Color(0xFFC3DAF3));
      expect(border.top.color, isNot(OrionUiTheme.dark.systemCyan));
    });

    testWidgets('route nodes expose focus and paint a visible focus ring', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final progress = progressClearing({
          OrionCampaign.stageOneId,
          'nebula-relay',
        });
        await tester.pumpWidget(buildMap(progress: progress));
        await tester.pumpAndSettle();

        // Sunken Depot is open and unselected: Dead Foundry is the
        // recommended route after Nebula Relay clears.
        const stageId = 'salvage-rift';
        final focusFinder = find.byKey(ValueKey('route-stage-$stageId-focus'));
        expect(focusFinder, findsNothing);
        var data = nodeSemantics(tester, stageId);
        expect(data.flagsCollection.isFocused, Tristate.isFalse);
        expect(data.hasAction(SemanticsAction.focus), isTrue);

        var tabReachedNode = false;
        for (var i = 0; i < 12; i += 1) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          if (nodeSemantics(tester, stageId).flagsCollection.isFocused ==
              Tristate.isTrue) {
            tabReachedNode = true;
            break;
          }
        }
        expect(
          tabReachedNode,
          isTrue,
          reason: 'Tab traversal never reached the route node',
        );
        expect(focusFinder, findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(
          nodeSemantics(tester, stageId).flagsCollection.isFocused,
          Tristate.isFalse,
        );
        expect(focusFinder, findsNothing);

        final node = tester.getSemantics(nodeFinder(stageId));
        node.owner!.performAction(node.id, SemanticsAction.focus);
        // The focus change is delivered in a microtask; the first pump runs
        // it and schedules the frame, the second paints the ring/semantics.
        await tester.pump();
        await tester.pump();

        data = nodeSemantics(tester, stageId);
        expect(data.flagsCollection.isFocused, Tristate.isTrue);
        expect(focusFinder, findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(
          nodeSemantics(tester, stageId).flagsCollection.isSelected,
          Tristate.isTrue,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('Challenge Badge star appears only when earned', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        // Both side stages cleared -> badge earned.
        await tester.pumpWidget(
          buildMap(
            progress: progressClearing({'salvage-rift', 'void-bastion'}),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.stars_rounded), findsOneWidget);

        // The badge string has exactly one semantics owner: a second
        // copy — e.g. the Tooltip's own semantics — would announce it
        // twice to a screen reader.
        final badgeText = en.mapChallengeBadgeEarned;
        final root = tester
            .renderObject<RenderObject>(
              find.byKey(const ValueKey('world-map-plot')),
            )
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!;
        var occurrences = 0;
        for (final node in semanticsNodes(root)) {
          final data = node.getSemanticsData();
          occurrences +=
              '${data.label}|${data.tooltip}'.split(badgeText).length - 1;
        }
        expect(
          occurrences,
          1,
          reason: 'badge text must be announced exactly once',
        );

        // Only one side stage cleared -> no star anywhere on the map.
        await tester.pumpWidget(
          buildMap(progress: progressClearing({'salvage-rift'})),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.stars_rounded), findsNothing);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('node semantics keep the full label and expose selection', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final progress = progressClearing({
          OrionCampaign.stageOneId,
        }, medal: StageMedal.gold);
        await tester.pumpWidget(buildMap(progress: progress));
        await tester.pumpAndSettle();

        final cleared = OrionCampaign.stageOne;
        final expectedCleared = [
          cleared.name(en),
          en.mapNodeMainMission,
          en.mapNodeMedal(en.medalGold),
          // outpost-alpha has a blueprint and no reward.
          en.mapNodeBlueprintRecovered,
        ].join(' • ');
        final data = nodeSemantics(tester, cleared.id);
        expect(data.label, expectedCleared);
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.flagsCollection.isEnabled, Tristate.isTrue);
        expect(data.actions & SemanticsAction.tap.index, isNot(0));

        // A locked optional route announces mission kind, status, reward
        // and its locked blueprint.
        final locked = OrionCampaign.stageById('void-bastion');
        final expectedLocked = [
          locked.name(en),
          en.mapNodeOptionalMission,
          en.commonStatusLocked,
          locked.rewardLabel(en, isCleared: false),
          en.mapNodeBlueprintLocked,
        ].whereType<String>().join(' • ');
        expect(nodeSemantics(tester, locked.id).label, expectedLocked);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('panel semantics are announced exactly once', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final progress = progressClearing({OrionCampaign.stageOneId});
        await tester.pumpWidget(buildMap(progress: progress));
        await tester.pumpAndSettle();

        final stage = OrionCampaign.stageById('nebula-relay');
        final sentence = panelLabel(en, stage, progress);
        expect(find.bySemanticsLabel(sentence), findsOneWidget);

        // The picture's own art label must not leak a second announcement.
        expect(
          find.bySemanticsLabel(en.artStageKeyArt(stage.name(en))),
          findsNothing,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('tapping a badge\'s lower edge still selects its node', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final progress = progressClearing({OrionCampaign.stageOneId});
        await tester.pumpWidget(buildMap(progress: progress));
        await tester.pumpAndSettle();

        // The badge hangs below the tap square; its bottom tip is outside
        // tapRect but inside hitRect. Tap it for every route.
        final plotFinder = find.byKey(const ValueKey('world-map-plot'));
        final plotRect = tester.getRect(plotFinder);
        final layout = SectorMapLayout.fromStages(
          stages: OrionCampaign.stages,
          size: tester.getSize(plotFinder),
          progress: progress,
        );
        for (final stage in OrionCampaign.stages) {
          final badge = layout.nodesById[stage.id]!.badgeRect;
          final tip =
              plotRect.topLeft + Offset(badge.center.dx, badge.bottom - 1);
          await tester.tapAt(tip);
          await tester.pumpAndSettle();
          expect(
            nodeSemantics(tester, stage.id).flagsCollection.isSelected,
            Tristate.isTrue,
            reason: '${stage.id} badge tip must select the node',
          );
        }
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('the selection glow fills the layout\'s glow reservation '
        'inside the plot', (tester) async {
      final progress = progressClearing({OrionCampaign.stageOneId});
      await tester.pumpWidget(buildMap(progress: progress));
      await tester.pumpAndSettle();

      // nebula-relay is the recommended route, so its glow is already up.
      const stageId = 'nebula-relay';
      final glowFinder = find.byKey(ValueKey('sector-stage-$stageId-glow'));
      expect(glowFinder, findsOneWidget);

      final plotFinder = find.byKey(const ValueKey('world-map-plot'));
      final plotRect = tester.getRect(plotFinder);
      final layout = SectorMapLayout.fromStages(
        stages: OrionCampaign.stages,
        size: tester.getSize(plotFinder),
        progress: progress,
      );
      final glowRect = layout.nodesById[stageId]!.glowRect;
      final expected = Rect.fromLTWH(
        plotRect.left + glowRect.left,
        plotRect.top + glowRect.top,
        glowRect.width,
        glowRect.height,
      );
      // The glow widget is exactly the shared reservation translated into
      // global space — no hand-tuned inflate — and it sits inside the plot.
      expect(tester.getRect(glowFinder), expected);
      expect(plotRect.contains(expected.topLeft), isTrue);
      expect(
        plotRect.contains(expected.bottomRight - const Offset(1, 1)),
        isTrue,
      );
    });
  });

  group('layout', () {
    testWidgets('Deploy is 56px at default text and selecting, saving or '
        'a two-line shell message moves no node', (tester) async {
      const feedbackA =
          'Campaign progress could not be saved. Try again when the '
          'connection returns.';
      const feedbackB =
          'The campaign could not be loaded. Check your connection and '
          'try again.';
      await loadRealFonts();
      await loadCjkMetricsFont();
      await loadCjkTitleMetrics();
      for (final size in [const Size(390, 844), const Size(320, 568)]) {
        for (final locale in [
          const Locale('en'),
          AppLanguage.ja.locale,
          AppLanguage.zhHant.locale,
        ]) {
          // pumpWidget reuses WorldMapView's State, so the previous
          // iteration's salvage-rift selection would make the open-route
          // tap below a no-op — unmount the fixture first.
          await tester.pumpWidget(const SizedBox.shrink());
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          // Dead Foundry cleared: Sunken Depot is open but not the
          // recommendation, so tapping it is a real selection change and
          // its unlocked Deploy exercises the saving spinner.
          final progress = progressClearing({
            OrionCampaign.stageOneId,
            'nebula-relay',
          });
          Widget map({bool busy = false, String? feedback}) => buildMap(
            progress: progress,
            locale: locale,
            isBusy: busy,
            inShell: true,
            shellFeedback: feedback,
            theme: cjkTheme(),
          );

          // Baseline: no shell message, default text.
          await tester.pumpWidget(map());
          await tester.pumpAndSettle();
          expect(
            tester.getSize(deployFinder()).height,
            56,
            reason: 'Deploy height at $size $locale',
          );
          expect(
            tester.getSize(find.byKey(const ValueKey('world-map-plot'))).height,
            greaterThanOrEqualTo(240),
            reason: 'plot floor at $size $locale',
          );

          Rect rectOf(String id) => tester.getRect(nodeFinder(id));
          Map<String, Rect> nodeRects() => {
            for (final stage in OrionCampaign.stages)
              stage.id: rectOf(stage.id),
          };
          final scrollable = mapScrollable(tester);
          expect(scrollable.position.pixels, 0);
          // The compact contract: the whole column fits at both test
          // sizes — zero scroll extent with or without the shell
          // message, in every language.
          expect(scrollable.position.maxScrollExtent, 0);

          // The two-line message appears: no exception, no scroll-jump,
          // and the map still does not scroll at all.
          await tester.pumpWidget(map(feedback: feedbackA));
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'feedback appearance at $size $locale',
          );
          expect(scrollable.position.pixels, 0);
          expect(scrollable.position.maxScrollExtent, 0);
          expect(
            tester.getSize(deployFinder()).height,
            56,
            reason: 'Deploy height with message at $size $locale',
          );

          // A different two-line message is the same layout: nothing moves.
          final withMessage = nodeRects();
          await tester.pumpWidget(map(feedback: feedbackB));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(scrollable.position.maxScrollExtent, 0);
          for (final stage in OrionCampaign.stages) {
            expect(
              rectOf(stage.id),
              withMessage[stage.id],
              reason:
                  '${stage.id} moved at $size $locale when feedback changed',
            );
          }

          // A real selection change — an open route first, then a
          // locked one — must not move a single node either. Prove the
          // open tap actually re-selects: Deploy must not already speak
          // for Sunken Depot, and must speak for it afterwards.
          final salvageDeployLabel = l10nFor(locale).mapDeploySemantics(
            OrionCampaign.stageById('salvage-rift').name(l10nFor(locale)),
          );
          expect(
            deployButton(tester).semanticsLabel,
            isNot(salvageDeployLabel),
            reason:
                'precondition: salvage-rift already selected at $size $locale',
          );
          await tester.tap(nodeFinder('salvage-rift'));
          await tester.pumpAndSettle();
          expect(
            deployButton(tester).semanticsLabel,
            salvageDeployLabel,
            reason:
                'open-selection tap must select Sunken Depot at $size $locale',
          );
          for (final stage in OrionCampaign.stages) {
            expect(
              rectOf(stage.id),
              withMessage[stage.id],
              reason: '${stage.id} moved at $size $locale on open selection',
            );
          }
          await tester.tap(nodeFinder('aurora-gate'));
          await tester.pumpAndSettle();
          for (final stage in OrionCampaign.stages) {
            expect(
              rectOf(stage.id),
              withMessage[stage.id],
              reason: '${stage.id} moved at $size $locale on locked selection',
            );
          }

          // Back on the open route, then saving: the spinner runs while
          // every node keeps its painted position.
          await tester.tap(nodeFinder('salvage-rift'));
          await tester.pumpAndSettle();
          final beforeBusy = nodeRects();
          await tester.pumpWidget(map(busy: true, feedback: feedbackB));
          await settleBusy(tester);
          expect(tester.takeException(), isNull);
          expect(scrollable.position.maxScrollExtent, 0);
          expect(deployButton(tester).loading, isTrue);
          expect(deployButton(tester).subline, l10nFor(locale).commonSaving);
          expect(
            find.descendant(
              of: deployFinder(),
              matching: find.byType(CircularProgressIndicator),
            ),
            findsOneWidget,
          );
          for (final stage in OrionCampaign.stages) {
            expect(
              rectOf(stage.id),
              beforeBusy[stage.id],
              reason: '${stage.id} moved at $size $locale under saving',
            );
          }
        }
      }
      addTearDown(tester.view.reset);
    });

    testWidgets('large text and narrow screens never overflow and Deploy '
        'scrolls into view', (tester) async {
      const sizes = [Size(390, 844), Size(320, 568), Size(568, 320)];
      const scales = [1.5, 2.0, 3.0];
      final locales = [
        const Locale('en'),
        AppLanguage.ja.locale,
        AppLanguage.zhHant.locale,
      ];
      await loadRealFonts();
      await loadCjkMetricsFont();
      await loadCjkTitleMetrics();

      /// The map's real visible slot: the CustomScrollView's own rect,
      /// already clipped by the shell's ClipRect — not the device screen,
      /// which is taller than the slot the column actually gets.
      Rect viewportRect() => tester.getRect(
        find.descendant(
          of: find.byType(WorldMapView),
          matching: find.byType(CustomScrollView),
        ),
      );

      /// The plot keeps its 240 px floor and a real, on-screen presence
      /// at the top of the column: the delegate reports the floor for the
      /// sliver's intrinsic probe, so even a scrolling column leaves the
      /// plot at least that tall.
      void expectPlotVisible(String reason) {
        final plotRect = tester.getRect(
          find.byKey(const ValueKey('world-map-plot')),
        );
        expect(plotRect.height, greaterThanOrEqualTo(240), reason: reason);
        expect(
          plotRect.overlaps(viewportRect()),
          isTrue,
          reason: 'plot not visible: $reason',
        );
      }

      /// After scrolling Deploy into view it must overlap the clipped map
      /// slot — fully whenever the slot can hold it. The panel is checked
      /// only where panel and Deploy can be simultaneously visible: at
      /// degenerate slots (568x320 @3x leaves ~66 px for a ~107 px
      /// button) the spec's fallback is that the whole column scrolls, so
      /// simultaneity there is physically impossible and not asserted.
      void expectDeployReachable(String reason) {
        final viewport = viewportRect();
        final deployRect = tester.getRect(deployFinder());
        expect(
          viewport.overlaps(deployRect),
          isTrue,
          reason: 'Deploy not visible in the map slot: $reason',
        );
        if (deployRect.height <= viewport.height) {
          expect(
            deployRect.top >= viewport.top - 0.01 &&
                deployRect.bottom <= viewport.bottom + 0.01,
            isTrue,
            reason: 'Deploy not fully visible though it fits: $reason',
          );
        }
        final panelRect = tester.getRect(panelFinder());
        if (panelRect.height + deployRect.height <= viewport.height) {
          expect(
            viewport.overlaps(panelRect),
            isTrue,
            reason: 'panel not visible beside Deploy: $reason',
          );
          final panelText = tester.getRect(
            find
                .descendant(of: panelFinder(), matching: find.byType(Text))
                .first,
          );
          expect(
            viewport.overlaps(panelText),
            isTrue,
            reason: 'panel text not visible beside Deploy: $reason',
          );
        }
      }

      final semantics = tester.ensureSemantics();
      try {
        for (final size in sizes) {
          for (final scale in scales) {
            for (final locale in locales) {
              // pumpWidget reuses WorldMapView's State, so a selection
              // or scroll left by the previous combination would leak
              // into this one — unmount the fixture first.
              await tester.pumpWidget(const SizedBox.shrink());
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1;
              final l10n = l10nFor(locale);
              final deployed = <StageDefinition>[];
              // Long shell message: exercises the two-line feedback slot.
              await tester.pumpWidget(
                buildMap(
                  progress: CampaignProgress(),
                  locale: locale,
                  inShell: true,
                  shellFeedback:
                      'Campaign progress could not be saved. Try again when '
                      'the connection returns.',
                  textScaler: TextScaler.linear(scale),
                  theme: cjkTheme(),
                  onDeploy: deployed.add,
                ),
              );
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: 'overflow at $size scale $scale $locale',
              );

              // Fresh mount: the recommended route — Ember Road under
              // fresh progress — is selected and Deploy is enabled.
              // Assert the state actually measured before measuring it.
              expect(
                nodeSemantics(
                  tester,
                  OrionCampaign.stageOneId,
                ).flagsCollection.isSelected,
                Tristate.isTrue,
                reason: 'recommended route at $size scale $scale $locale',
              );
              final enabledDeploy = deploySemantics(tester);
              expect(
                enabledDeploy.label,
                l10n.mapDeploySemantics(OrionCampaign.stageOne.name(l10n)),
                reason: 'enabled Deploy label at $size scale $scale $locale',
              );
              expect(enabledDeploy.flagsCollection.isEnabled, Tristate.isTrue);
              expect(
                enabledDeploy.actions & SemanticsAction.tap.index,
                isNot(0),
              );
              expect(deployButton(tester).loading, isFalse);
              expect(deployButton(tester).subline, isNull);

              mapScrollable(tester).position.jumpTo(0);
              await tester.pump();
              expectPlotVisible('enabled at $size scale $scale $locale');

              // Enabled state: Deploy reachable by scrolling — and the
              // measurement is real: tapping it dispatches the route.
              await tester.ensureVisible(deployFinder());
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              expectDeployReachable('enabled at $size scale $scale $locale');
              // Centered so the tap lands on the button even where the
              // slot is shorter than it.
              await Scrollable.ensureVisible(
                tester.element(deployFinder()),
                alignment: 0.5,
              );
              await tester.pumpAndSettle();
              await tester.tap(deployFinder());
              await tester.pumpAndSettle();
              expect(deployed.map((stage) => stage.id), [
                OrionCampaign.stageOneId,
              ], reason: 'enabled Deploy at $size scale $scale $locale');
              deployed.clear();

              // Saving state — same mount, so the enabled measurement
              // above covered the same selection.
              await tester.pumpWidget(
                buildMap(
                  progress: CampaignProgress(),
                  locale: locale,
                  isBusy: true,
                  inShell: true,
                  shellFeedback:
                      'Campaign progress could not be saved. Try again when '
                      'the connection returns.',
                  textScaler: TextScaler.linear(scale),
                  theme: cjkTheme(),
                  onDeploy: deployed.add,
                ),
              );
              await settleBusy(tester);
              expect(tester.takeException(), isNull);
              // The measured state is really the saving one: spinner,
              // SAVING subline, and a disabled/inert button.
              expect(deployButton(tester).loading, isTrue);
              expect(deployButton(tester).subline, l10n.commonSaving);
              expect(
                find.descendant(
                  of: deployFinder(),
                  matching: find.byType(CircularProgressIndicator),
                ),
                findsOneWidget,
              );
              final busyDeploy = deploySemantics(tester);
              expect(busyDeploy.flagsCollection.isEnabled, Tristate.isFalse);
              expect(busyDeploy.actions & SemanticsAction.tap.index, 0);

              mapScrollable(tester).position.jumpTo(0);
              await tester.pump();
              expectPlotVisible('busy at $size scale $scale $locale');
              await tester.ensureVisible(deployFinder());
              await settleBusy(tester);
              expect(tester.takeException(), isNull);
              expectDeployReachable('busy at $size scale $scale $locale');
              // Centered so the tap lands on the button even where the
              // slot is shorter than it; the disabled button must stay
              // inert.
              await Scrollable.ensureVisible(
                tester.element(deployFinder()),
                alignment: 0.5,
              );
              await settleBusy(tester);
              await tester.tap(deployFinder());
              await tester.pump();
              expect(
                deployed,
                isEmpty,
                reason:
                    'busy Deploy must stay inert at $size scale $scale $locale',
              );

              // Longest locked state: Dead Foundry's unlock reason names
              // Frozen Rail Yard — the longest dependency name — so its
              // subline is the length case. Ensure the node is on screen
              // before tapping it.
              await tester.pumpWidget(
                buildMap(
                  progress: CampaignProgress(),
                  locale: locale,
                  inShell: true,
                  shellFeedback:
                      'Campaign progress could not be saved. Try again when '
                      'the connection returns.',
                  textScaler: TextScaler.linear(scale),
                  theme: cjkTheme(),
                  onDeploy: deployed.add,
                ),
              );
              await tester.pumpAndSettle();
              mapScrollable(tester).position.jumpTo(0);
              await tester.pump();
              await tester.ensureVisible(nodeFinder('asteroid-foundry'));
              await tester.pumpAndSettle();
              await tester.tap(nodeFinder('asteroid-foundry'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              // Assert the locked state actually measured.
              expect(
                deployButton(tester).label,
                l10n.commonStatusLocked.toUpperCase(),
                reason: 'locked Deploy label at $size scale $scale $locale',
              );
              expect(
                deployButton(tester).subline,
                l10n.mapUnlockReason(
                  OrionCampaign.stageById('nebula-relay').name(l10n),
                ),
                reason: 'locked Deploy reason at $size scale $scale $locale',
              );
              final lockedDeploy = deploySemantics(tester);
              expect(lockedDeploy.flagsCollection.isEnabled, Tristate.isFalse);
              expect(lockedDeploy.actions & SemanticsAction.tap.index, 0);
              // The locked state's own floor: the reason subline makes
              // Deploy taller, leaving the plot the least room. The node
              // tap may have scrolled the column — reset to the top
              // before measuring.
              mapScrollable(tester).position.jumpTo(0);
              await tester.pump();
              expectPlotVisible('locked at $size scale $scale $locale');
              await tester.ensureVisible(deployFinder());
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              expectDeployReachable('locked at $size scale $scale $locale');
              // The forwarding gesture under the drawn-locked button must
              // reach only the fire-time guard — a real tap dispatches
              // nothing.
              await Scrollable.ensureVisible(
                tester.element(deployFinder()),
                alignment: 0.5,
              );
              await tester.pumpAndSettle();
              await tester.tap(deployFinder());
              await tester.pump();
              expect(
                deployed,
                isEmpty,
                reason:
                    'locked Deploy must stay inert at $size scale $scale $locale',
              );
            }
          }
        }
        addTearDown(tester.view.reset);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('every stage picture shares one cacheWidth before and after '
        'the plot resizes', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await loadRealFonts();
      await tester.pumpWidget(
        buildMap(progress: progressClearing({OrionCampaign.stageOneId})),
      );
      await tester.pumpAndSettle();

      int expectedCacheWidth() => (80 * tester.view.devicePixelRatio).round();

      void expectUniformCacheWidth() {
        final sprites = stageArtSprites(tester);
        // Seven nodes plus the selected-route panel.
        expect(sprites, hasLength(OrionCampaign.stages.length + 1));
        for (final sprite in sprites) {
          expect(
            sprite.cacheWidth,
            expectedCacheWidth(),
            reason: sprite.art.fileName,
          );
        }
      }

      expectUniformCacheWidth();

      // Shrink the viewport so the plot lays out shorter; the decode width
      // must not drift per node.
      tester.view.physicalSize = const Size(390, 568);
      await tester.pumpAndSettle();
      expectUniformCacheWidth();
    });
  });

  group('backdrop and panel styling', () {
    testWidgets('the backdrop fills the whole map slot behind the footer', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(buildMap(progress: CampaignProgress()));
      await tester.pumpAndSettle();

      final backdropRect = tester.getRect(
        find.byKey(const ValueKey('world-map-backdrop')),
      );
      final plotRect = tester.getRect(
        find.byKey(const ValueKey('world-map-plot')),
      );
      // Regression: the backdrop used to be a plot child, so the snowy
      // art stopped at the plot's bottom edge and the panel and Deploy
      // sat on bare shell black. It must reach the bottom of the map
      // slot instead.
      expect(backdropRect.bottom, greaterThan(plotRect.bottom));
      expect(
        backdropRect,
        tester.getRect(
          find.descendant(
            of: find.byType(WorldMapView),
            matching: find.byType(CustomScrollView),
          ),
        ),
      );
    });

    testWidgets('panel title and metrics follow the compact breakpoint', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(buildMap(progress: CampaignProgress()));
      await tester.pumpAndSettle();

      Finder panelText() =>
          find.descendant(of: panelFinder(), matching: find.byType(Text));
      TextStyle? styleAt(int index) =>
          tester.widget<Text>(panelText().at(index)).style;

      // Title, waves and Hearth health, in order.
      expect(panelText(), findsNWidgets(3));
      // Regular height: the reference's 20 px name over 14 px light
      // metrics, both metric icons in ice.
      expect(styleAt(0)?.fontSize, 20);
      expect(styleAt(1)?.fontSize, 14);
      expect(styleAt(2)?.fontSize, 14);
      expect(styleAt(1)?.color, OrionUiTheme.dark.textPrimary);
      expect(styleAt(2)?.color, OrionUiTheme.dark.textPrimary);
      for (final icon in [Icons.waves, Icons.shield_outlined]) {
        expect(
          tester
              .widget<Icon>(
                find.descendant(of: panelFinder(), matching: find.byIcon(icon)),
              )
              .color,
          OrionUiTheme.dark.systemCyan,
          reason: '$icon keeps the reference ice',
        );
      }

      // Compact height: only the title drops, to 16.
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      expect(styleAt(0)?.fontSize, 16);
    });
  });

  group('captures', () {
    testWidgets('capture scene 1f fixture', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // Representative scene 1f state: Outpost Alpha cleared with a gold
      // medal, Nebula Relay open and recommended, the rest locked, over the
      // approved world-map backdrop. Real Roboto + Material icons so the
      // evidence shows true text metrics.
      await loadRealFonts();
      // The memo can hold a pending future from an earlier cold-cache test
      // in this process; clear it so this fixture's warmed cache is used.
      OrionArtDescriptor.resetSpriteCache();
      // The backdrop still resolves through the Flame sprite cache; the
      // stage pictures use the bounded Image.asset branch instead.
      await tester.runAsync(() async {
        await Flame.images.load('reactor_rim_ui/backdrops/world-map.png');
      });

      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: buildMap(
            progress: progressClearing({
              OrionCampaign.stageOneId,
            }, medal: StageMedal.gold),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Warm every stage picture at the same cacheWidth the view decodes
      // (80 logical px at dpr 1) so the capture shows real art.
      await warmStageArt(tester);
      await tester.pump();

      expect(find.byKey(const ValueKey('world-map-backdrop')), findsOneWidget);
      expect(find.byKey(const ValueKey('world-map-scrim')), findsOneWidget);
      for (final stage in OrionCampaign.stages) {
        expect(
          find.byKey(ValueKey('sector-stage-${stage.id}')),
          findsOneWidget,
        );
      }
      expect(panelFinder(), findsOneWidget);
      expect(deployFinder(), findsOneWidget);
      // Gold medal badge on the cleared stage, lock badges on locked ones.
      expect(
        find.descendant(
          of: nodeFinder(OrionCampaign.stageOneId),
          matching: find.byIcon(Icons.emoji_events),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: nodeFinder('singularity-core'),
          matching: find.byIcon(Icons.lock_rounded),
        ),
        findsOneWidget,
      );

      // No-op unless ORION_CAPTURE_DIR is set. runAsync: PNG encoding is
      // real async engine work and deadlocks the FakeAsync zone otherwise.
      await tester.runAsync(
        () => captureReactorRimFixture(boundaryKey, 'fixture-1f.png'),
      );
    });

    for (final size in [const Size(390, 844), const Size(360, 640)]) {
      testWidgets('shell map capture loads its artwork at $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await loadRealFonts();
        await tester.runAsync(() async {
          await Flame.images.load('reactor_rim_ui/backdrops/world-map.png');
        });
        OrionArtDescriptor.resetSpriteCache();
        final progress = progressClearing({
          OrionCampaign.stageOneId,
          'nebula-relay',
        }, medal: StageMedal.gold);
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: buildMap(progress: progress, inShell: true),
          ),
        );
        await tester.pumpAndSettle();
        // Warm the exact ResizeImage entries the stage art decodes through
        // or the capture paints placeholders.
        await warmStageArt(tester);
        await tester.pump();

        // The bounded image branch paints stage art inside every node and
        // the selected-route panel; nothing falls back to Flame sprites.
        for (final stage in OrionCampaign.stages) {
          expect(
            find.descendant(
              of: nodeFinder(stage.id),
              matching: find.byWidgetPredicate(
                (widget) => widget is Image && widget.image is ResizeImage,
              ),
            ),
            findsWidgets,
            reason: '${stage.name(en)} must paint its key art.',
          );
        }
        expect(
          find.descendant(
            of: panelFinder(),
            matching: find.byWidgetPredicate(
              (widget) => widget is Image && widget.image is ResizeImage,
            ),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.runAsync(
          () => captureReactorRimFixture(
            boundaryKey,
            'world-map-shell-${size.width.toInt()}x${size.height.toInt()}.png',
          ),
        );
      });
    }
  });
}
