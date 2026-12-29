import 'dart:ui' show Tristate;

import 'package:flame/flame.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show SemanticsAction, SemanticsData;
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
    theme: orionThemeData,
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

        Future<void> expectHull(StageDefinition stage, int hull) async {
          await tester.tap(nodeFinder(stage.id));
          await tester.pumpAndSettle();
          expect(
            find.bySemanticsLabel(panelLabel(en, stage, progress)),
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
      final deployElement = tester.element(deployFinder());
      var focused = false;
      for (var i = 0; i < 60 && !focused; i += 1) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final primary = FocusManager.instance.primaryFocus?.context;
        focused =
            primary != null &&
            find
                .ancestor(
                  of: find.byElementPredicate((e) => e == primary),
                  matching: find.byWidget(deployElement.widget),
                )
                .evaluate()
                .isNotEmpty;
      }
      expect(focused, isTrue, reason: 'Deploy never received keyboard focus');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(deployed.map((stage) => stage.id), ['nebula-relay']);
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

        // And an open route still selects and shows the saving state.
        await tester.tap(nodeFinder('nebula-relay'));
        await settleBusy(tester);
        expect(deployButton(tester).loading, isTrue);
        expect(deployButton(tester).subline, en.commonSaving);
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

    testWidgets('Challenge Badge star appears only when earned', (
      tester,
    ) async {
      // Both side stages cleared -> badge earned.
      await tester.pumpWidget(
        buildMap(progress: progressClearing({'salvage-rift', 'void-bastion'})),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.stars_rounded), findsOneWidget);

      // Only one side stage cleared -> no star anywhere on the map.
      await tester.pumpWidget(
        buildMap(progress: progressClearing({'salvage-rift'})),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.stars_rounded), findsNothing);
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
  });

  group('layout', () {
    testWidgets('Deploy is 56px at default text and selecting or saving '
        'moves no node', (tester) async {
      for (final size in [const Size(390, 844), const Size(320, 568)]) {
        for (final locale in [
          const Locale('en'),
          AppLanguage.ja.locale,
          AppLanguage.zhHant.locale,
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          await loadRealFonts();
          final progress = progressClearing({OrionCampaign.stageOneId});
          await tester.pumpWidget(
            buildMap(progress: progress, locale: locale, inShell: true),
          );
          await tester.pumpAndSettle();

          expect(
            tester.getSize(deployFinder()).height,
            56,
            reason: 'Deploy height at $size $locale',
          );

          Rect rectOf(String id) => tester.getRect(nodeFinder(id));
          final before = {
            for (final stage in OrionCampaign.stages)
              stage.id: rectOf(stage.id),
          };

          // Selecting another route and toggling the busy flag repaint the
          // chrome only; every node keeps its painted position.
          await tester.tap(nodeFinder('salvage-rift'));
          await tester.pumpAndSettle();
          await tester.pumpWidget(
            buildMap(
              progress: progress,
              locale: locale,
              isBusy: true,
              inShell: true,
            ),
          );
          await tester.pumpAndSettle();

          for (final stage in OrionCampaign.stages) {
            expect(
              rectOf(stage.id),
              before[stage.id],
              reason: '${stage.id} moved at $size $locale after select+busy',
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

      for (final size in sizes) {
        for (final scale in scales) {
          for (final locale in locales) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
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
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'overflow at $size scale $scale $locale',
            );

            // Enabled state: Deploy reachable by scrolling.
            await tester.ensureVisible(deployFinder());
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            // Saving state: the spinner never settles, so pump frames.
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
              ),
            );
            await settleBusy(tester);
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(deployFinder());
            await settleBusy(tester);
            expect(tester.takeException(), isNull);

            // Longest locked state: the unlock reason is the length case.
            await tester.pumpWidget(
              buildMap(
                progress: CampaignProgress(),
                locale: locale,
                inShell: true,
                shellFeedback:
                    'Campaign progress could not be saved. Try again when '
                    'the connection returns.',
                textScaler: TextScaler.linear(scale),
              ),
            );
            await tester.pumpAndSettle();
            // The earlier ensureVisible calls leave the column scrolled
            // down; the plot must be back at the top before node taps.
            tester
                .state<ScrollableState>(
                  find.descendant(
                    of: find.byType(WorldMapView),
                    matching: find.byType(Scrollable),
                  ),
                )
                .position
                .jumpTo(0);
            await tester.pumpAndSettle();
            await tester.tap(nodeFinder('singularity-core'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(deployFinder());
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }
      }
      addTearDown(tester.view.reset);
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
      await tester.runAsync(() async {
        for (final stage in OrionCampaign.stages) {
          await precacheImage(
            ResizeImage.resizeIfNeeded(
              80,
              null,
              AssetImage('assets/images/reactor_rim_ui/stages/${stage.id}.png'),
            ),
            tester.element(find.byType(WorldMapView)),
          );
        }
      });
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
