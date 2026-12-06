import 'dart:math' as math;

import 'package:flame/flame.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/l10n/app_language.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/orion_defense_game.dart';
import 'package:orion/game/rules/board_layout.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/real_fonts.dart';
import '../widget_test.dart' as fixtures;

/// Every main screen in Japanese and Traditional Chinese at 390x844.
///
/// The screens are pumped through the real localization delegates and the
/// real page, and a layout exception (an overflowing Row or Column, an
/// unbounded constraint) on any of them fails the test and names the screen.
/// Text that merely ellipsizes does not throw; the screenshots cover that.
///
/// The host test harness has no CJK font, so the theme falls back to a
/// generated font that gives every CJK character its real 1em advance (see
/// `loadCjkMetricsFont`); without it Japanese would measure 40% narrower than
/// on a device. Titles and numerals name `ChakraPetch` as their own fallback
/// and keep the narrow stand-in widths, which they tolerate by scaling down.
void main() {
  const viewport = Size(390, 844);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the CJK stand-in font gives every character a 1em advance', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await loadRealFonts();
      await loadCjkMetricsFont();
    });
    final painter = TextPainter(
      text: const TextSpan(
        text: '仲間の爐火、「完了」ー：',
        style: TextStyle(
          fontFamily: 'ChakraPetch',
          fontFamilyFallback: [cjkMetricsFamily],
          fontSize: 10,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(painter.dispose);

    expect(painter.width, closeTo(12 * 10, 0.01));
  });

  for (final language in [AppLanguage.ja, AppLanguage.zhHant]) {
    group(language.label, () {
      late _Screens screens;

      setUp(() => screens = _Screens(language));

      Future<void> prepare(WidgetTester tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          await loadRealFonts();
          await loadCjkMetricsFont();
          for (final name in _gameImages) {
            await Flame.images.load(name);
          }
        });
        OrionArtDescriptor.resetSpriteCache();
        addTearDown(Flame.images.clearCache);
      }

      Future<void> pumpHost(
        WidgetTester tester, {
        bool startOnWorldMap = true,
        CampaignProgressStore? store,
        math.Random? flareRandom,
        ValueChanged<OrionDefenseGame>? onGameCreated,
      }) async {
        await tester.pumpWidget(
          fixtures.languageHostPage(
            <AppLanguage>[],
            initialLanguage: language,
            theme: orionThemeData.copyWith(
              textTheme: orionThemeData.textTheme.apply(
                fontFamilyFallback: const [cjkMetricsFamily],
              ),
            ),
            progressStore: store ?? screens.richStore(),
            startOnWorldMap: startOnWorldMap,
            flareRandom: flareRandom,
            onGameCreated: onGameCreated,
          ),
        );
        await tester.pumpAndSettle();
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 100));
        });
      }

      testWidgets('title, patrol map and stage briefing', (tester) async {
        await prepare(tester);
        await pumpHost(tester, startOnWorldMap: false);
        await screens.check(
          tester,
          'title',
          find.byKey(const ValueKey('title-primary-cta')),
        );

        await tester.tap(find.text(screens.l10n.commonRoutes));
        await screens.check(
          tester,
          'patrol map',
          find.byKey(const ValueKey('world-map-plot')),
        );

        await tester.tap(find.byKey(screens.emberNode));
        await screens.check(
          tester,
          'stage briefing',
          find.byKey(const ValueKey('stage-briefing')),
        );

        final edit = find.byKey(const ValueKey('briefing-squad-edit'));
        await tester.ensureVisible(edit);
        await tester.tap(edit);
        await screens.check(
          tester,
          'briefing squad editor',
          find.byKey(const ValueKey('briefing-squad-pick-haruto')),
        );

        screens.expectNoProblems();
      });

      testWidgets('camp, character sheet, flare and settings', (tester) async {
        await prepare(tester);
        await pumpHost(tester, flareRandom: math.Random(7));
        final l10n = screens.l10n;

        await tester.tap(find.byTooltip(l10n.commonCamp));
        await screens.check(
          tester,
          'camp roster',
          find.byKey(const ValueKey('camp-card-hikari')),
        );

        await tester.tap(find.byKey(const ValueKey('camp-card-hikari')));
        await screens.check(
          tester,
          'character sheet',
          find.byKey(const ValueKey('character-sheet')),
        );

        await tester.tap(find.byTooltip(l10n.menuTabFlare));
        await screens.check(
          tester,
          'signal flare',
          find.byKey(const ValueKey('flare-fire-10')),
        );

        await tester.tap(find.byKey(const ValueKey('flare-fire-10')));
        await screens.check(
          tester,
          'ten-pull result',
          find.byKey(const ValueKey('flare-draw-9')),
        );

        await tester.tap(find.byTooltip(l10n.settingsTitle));
        await screens.check(
          tester,
          'settings sheet',
          find.text(l10n.settingsDone),
        );
        await tester.tap(find.text(l10n.settingsResetCampaign));
        await screens.check(
          tester,
          'reset campaign dialog',
          find.byKey(const ValueKey('reset-campaign-dialog')),
        );

        screens.expectNoProblems();
      });

      testWidgets('codex tabs and details', (tester) async {
        await prepare(tester);
        await pumpHost(tester);
        final l10n = screens.l10n;

        await tester.tap(find.byTooltip(l10n.commonCodex));
        await screens.check(
          tester,
          'codex characters',
          find.byKey(const ValueKey('codex-tile-hikari')),
        );

        await tester.tap(find.byKey(const ValueKey('codex-tile-hikari')));
        await screens.check(
          tester,
          'codex character detail',
          find.byKey(const ValueKey('codex-detail')),
        );

        await tester.tap(find.text(l10n.codexTabEnemies));
        await screens.check(
          tester,
          'codex enemies',
          find.byKey(const ValueKey('codex-enemy-tile-heavyDrone')),
        );
        await tester.tap(
          find.byKey(const ValueKey('codex-enemy-tile-heavyDrone')),
        );
        await screens.check(
          tester,
          'codex enemy detail',
          find.byKey(const ValueKey('codex-enemy-detail')),
        );

        await tester.tap(find.text(l10n.codexTabEffects));
        await screens.check(
          tester,
          'codex effects',
          find.text(l10n.codexTabEffects),
        );

        await tester.tap(find.text(l10n.codexTabStages));
        await screens.check(
          tester,
          'codex stages',
          find.text(l10n.codexTabStages),
        );

        screens.expectNoProblems();
      });

      testWidgets('battle in build phase, in a wave and its defeat report', (
        tester,
      ) async {
        await prepare(tester);
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          store: screens.richStore(emberCleared: false),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();
        await screens.check(
          tester,
          'battle, empty board',
          find.byKey(const ValueKey('command-dock-idle')),
          settle: false,
        );

        final cells = _openCells(game!);
        await fixtures.tapBoardCell(tester, game!, cells.first);
        await screens.check(
          tester,
          'battle, cell selected',
          find.byKey(const ValueKey('tower-card-haruto')),
          settle: false,
        );
        game!.placeTower(Character.haruto);
        await tester.pump();
        await fixtures.tapBoardCell(tester, game!, cells.last);
        game!.placeTower(Character.mio);
        await tester.pump();
        await screens.check(
          tester,
          'battle, members deployed',
          find.byKey(const ValueKey('command-dock-idle')),
          settle: false,
        );

        await fixtures.tapBoardCell(tester, game!, cells.first);
        await tester.tap(find.byTooltip(screens.l10n.chromeInspectMember));
        await screens.check(
          tester,
          'member inspector',
          find.byKey(const ValueKey('tower-inspector')),
          settle: false,
        );
        await tester.tap(find.byTooltip(screens.l10n.inspectorClose));
        await tester.pump();

        game!.startWave();
        for (var tick = 0; tick < 24; tick++) {
          game!.update(0.5);
          await tester.pump();
        }
        await screens.check(
          tester,
          'battle, during a wave',
          find.byKey(const ValueKey('mission-hostiles-remaining')),
          settle: false,
        );

        await fixtures.publishLoss(tester, game!);
        await screens.check(
          tester,
          'defeat report',
          find.byKey(const ValueKey('mission-report-result-art')),
          settle: false,
        );

        screens.expectNoProblems();
      });

      testWidgets('victory report', (tester) async {
        await prepare(tester);
        OrionDefenseGame? game;
        await pumpHost(
          tester,
          store: screens.richStore(emberCleared: false),
          onGameCreated: (value) => game = value,
        );
        await screens.startEmber(tester);
        await tester.pump();
        await tester.pump();

        await fixtures.publishVictory(
          tester,
          game!,
          result: const StageResult(
            medal: StageMedal.silver,
            bestBaseHealth: 15,
          ),
          detailsLabel: screens.l10n.reportDetails,
        );
        await screens.check(
          tester,
          'victory report',
          find.byKey(const ValueKey('mission-report-result-art')),
          settle: false,
        );

        screens.expectNoProblems();
      });
    });
  }
}

/// The sheets the mounted game's onLoad resolves from Flame's image cache,
/// plus the chibis of the squad [_Screens.richStore] launches with.
const _gameImages = [
  'reactor_rim_ui/boards/nebula.png',
  'orion_path_tiles.png',
  'orion_sprite_sheet.png',
  'orion_tower_variety_sheet.png',
  'orion_boss_sheet.png',
  'characters/haruto/chibi.png',
  'characters/mio/chibi.png',
  'characters/hikari/chibi.png',
  'characters/jin/chibi.png',
];

/// Open deploy cells of the running stage, nearest the top of the board first.
List<GridPosition> _openCells(OrionDefenseGame game) => [
  for (var row = 0; row < BoardLayout.rows; row++)
    for (var column = 0; column < BoardLayout.columns; column++)
      if (BoardLayout.isBuildableCell(
        GridPosition(column, row),
        pathCells: game.stage.pathCells,
      ))
        GridPosition(column, row),
];

/// One language's run through the screens: the strings it looks up and the
/// layout problems found so far.
class _Screens {
  _Screens(this.language) : l10n = lookupAppLocalizations(language.locale);

  final AppLanguage language;
  final AppLocalizations l10n;
  final List<String> problems = [];

  /// The Ember Road node on the patrol map.
  Key get emberNode =>
      ValueKey('sector-stage-${OrionCampaign.stages.first.id}');

  /// Opens the Ember Road briefing from the patrol map and launches it.
  Future<void> startEmber(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(emberNode));
    await tester.tap(find.byKey(emberNode));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l10n.briefingStartMission));
    await tester.pump();
    // The mounted game keeps a live ticker, so only fixed pumps from here.
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  /// A save with every member recruited, a full squad, a medal for Ember Road
  /// (unless [emberCleared] is false) and enough Scrip for a ten-pull, so the roster, flare and Codex are all populated.
  CampaignProgressStore richStore({bool emberCleared = true}) {
    final store = InMemoryCampaignProgressStore(
      knownStages: OrionCampaign.stages,
    );
    store.save(
      CampaignSave(
        progress: CampaignProgress(
          bestResultsByStageId: {
            if (emberCleared)
              OrionCampaign.stages.first.id: const StageResult(
                medal: StageMedal.gold,
                bestBaseHealth: 20,
              ),
          },
        ),
        ownedLevels: {
          for (final (index, character) in Character.values.indexed)
            character: 1 + index * 3,
        },
        squad: const [
          Character.haruto,
          Character.mio,
          Character.hikari,
          Character.jin,
        ],
        scrip: 1240,
      ),
    );
    return store;
  }

  /// Settles the screen and records the layout exception it threw, if any.
  ///
  /// [shows] is something only that screen has, so a flow that stopped short
  /// of it fails instead of passing on the wrong screen.
  Future<void> check(
    WidgetTester tester,
    String screen,
    Finder shows, {
    bool settle = true,
  }) async {
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 400));
    }
    if (shows.evaluate().isEmpty) {
      problems.add('${language.label} / $screen: not on screen');
    }
    final error = tester.takeException();
    if (error != null) {
      final summary = error.toString().split('\n').take(2).join(' ');
      problems.add('${language.label} / $screen: $summary');
    }
  }

  void expectNoProblems() => expect(problems, isEmpty);
}
