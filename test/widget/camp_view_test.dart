import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/util/format.dart';
import 'package:orion/game/ui/camp_view.dart';
import 'package:orion/game/ui/character_detail_parts.dart';
import 'package:orion/game/ui/character_preview.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';
import 'package:orion/game/ui/orion_primary_button.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';
import 'package:orion/game/ui/tower_stat_scale.dart';

import '../support/orion_finders.dart';
import '../support/backdrop_cover_probe.dart';
import '../support/real_fonts.dart';
import 'package:orion/game/l10n/character_text.dart';
import 'package:orion/game/l10n/l10n.dart';
import 'package:orion/game/l10n/tower_text.dart';

const _productViewport = Size(390, 844);

/// Test [AssetBundle] that can fail or stub specific asset paths while
/// delegating everything else to [rootBundle].
final class _TestAssetBundle extends CachingAssetBundle {
  _TestAssetBundle({this.failures = const {}, this.stubs = const {}});

  final Set<String> failures;
  final Map<String, ByteData> stubs;

  @override
  Future<ByteData> load(String key) {
    if (failures.contains(key)) {
      return Future.error(StateError('missing $key'));
    }
    final stub = stubs[key];
    if (stub != null) {
      return Future.value(stub);
    }
    return rootBundle.load(key);
  }
}

/// A fully opaque face stand-in with four vertical bands: bright,
/// saturated amber, mid gray and near-black. The shipped faces are opaque
/// RGB with no alpha channel, which is exactly what defeated the old srcIn
/// silhouette — synthetic bands make the rendered luminance spread,
/// desaturation and midtone crush measurable. 64 px keeps the band edges
/// crisp after the face tile's cacheWidth upscaling.
Future<ByteData> _bandedPortraitPng(WidgetTester tester) async {
  const side = 64;
  const bands = [
    [0xF0, 0xF0, 0xF0], // bright neutral
    [0xFF, 0xD0, 0x40], // saturated amber (high luma, high chroma)
    [0x80, 0x80, 0x80], // midtone
    [0x10, 0x10, 0x10], // dark
  ];
  final pixels = Uint8List(side * side * 4);
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final offset = (y * side + x) * 4;
      final band = bands[x * bands.length ~/ side];
      pixels[offset] = band[0];
      pixels[offset + 1] = band[1];
      pixels[offset + 2] = band[2];
      pixels[offset + 3] = 0xFF;
    }
  }
  return (await tester.runAsync(() async {
    final decoded = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      side,
      side,
      ui.PixelFormat.rgba8888,
      decoded.complete,
    );
    final image = await decoded.future;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return png;
  }))!;
}

/// Pumps the standalone Camp (with its own header) inside a plain MaterialApp.
Future<void> _pumpCamp(
  WidgetTester tester, {
  Map<Character, int> ownedLevels = CampaignSave.starterOwnedLevels,
  List<Character> squad = CampaignSave.starterSquad,
  int scrip = 0,
  bool isSavingProgress = false,
  void Function(Character character, int displayedLevel)? onLevelUp,
  ValueChanged<Character?>? onSheetChanged,
  Size viewport = _productViewport,
  TextScaler textScaler = TextScaler.noScaling,
  AssetBundle? assetBundle,
}) async {
  await loadRealFonts();
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(PaintingBinding.instance.imageCache.clear);
  Widget home = CampView(
    ownedLevels: ownedLevels,
    squad: squad,
    scrip: scrip,
    isSavingProgress: isSavingProgress,
    onLevelUp: onLevelUp,
    onSheetChanged: onSheetChanged,
  );
  if (assetBundle != null) {
    home = DefaultAssetBundle(bundle: assetBundle, child: home);
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: orionThemeData,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

Finder _card(Character character) =>
    find.byKey(ValueKey('camp-card-${character.name}'));

Finder _squadMarker(Character character) =>
    find.byKey(ValueKey('camp-card-squad-${character.name}'));

Future<void> _showCard(WidgetTester tester, Character character) async {
  await tester.scrollUntilVisible(
    _card(character),
    250,
    scrollable: find.descendant(
      of: find.byType(GridView),
      matching: find.byType(Scrollable),
    ),
  );
  // scrollUntilVisible may leave the card's center below the fold; bring it
  // fully into the viewport so a later tap() actually lands on the card, and
  // settle so its render box reflects the final scroll offset.
  await tester.ensureVisible(_card(character));
  await tester.pumpAndSettle();
}

void main() {
  _campCardContrastTests();

  testWidgets('roster lists owned members first, then locked in enum order', (
    tester,
  ) async {
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 1, Character.mio: 1},
    );

    // The player's own members lead the grid in roster order, then the
    // locked silhouettes follow in roster order.
    final expected = [
      Character.haruto,
      Character.mio,
      for (final character in Character.values)
        if (character != Character.haruto && character != Character.mio)
          character,
    ];
    final first = tester.getRect(_card(expected.first));
    for (var i = 0; i < expected.length; i++) {
      final rect = tester.getRect(_card(expected[i]));
      expect(
        rect.top,
        closeTo(first.top + (i ~/ 3) * (first.height + 10), 0.1),
        reason: '${expected[i].name} row',
      );
      expect(
        rect.left,
        closeTo(first.left + (i % 3) * (first.width + 10), 0.1),
        reason: '${expected[i].name} column',
      );
    }

    for (final character in Character.values) {
      await _showCard(tester, character);
      expect(
        _card(character),
        findsOneWidget,
        reason: 'roster is missing ${character.name}',
      );
    }
  });

  testWidgets(
    'owned cards show short name, level and squad marker; locked cards hide '
    'their name',
    (tester) async {
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.haruto: 7, Character.shiori: 2},
        squad: const [Character.haruto],
      );

      await _showCard(tester, Character.shiori);
      final shioriCard = _card(Character.shiori);
      expect(
        find.descendant(of: shioriCard, matching: find.text('Shiori')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: shioriCard,
          matching: find.text('Dr. Shiori Kusanagi'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: shioriCard, matching: find.text('Lv 2')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: shioriCard,
          matching: _squadMarker(Character.shiori),
        ),
        findsNothing,
      );

      await _showCard(tester, Character.haruto);
      final harutoCard = _card(Character.haruto);
      expect(
        find.descendant(of: harutoCard, matching: find.text('Haruto')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: harutoCard, matching: find.text('Lv 7')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: harutoCard,
          matching: _squadMarker(Character.haruto),
        ),
        findsOneWidget,
      );

      await _showCard(tester, Character.mio);
      final mioCard = _card(Character.mio);
      expect(
        find.descendant(of: mioCard, matching: find.text('Mio')),
        findsNothing,
      );
      expect(
        find.descendant(of: mioCard, matching: find.text('Lv 1')),
        findsNothing,
      );
      expect(
        find.descendant(of: mioCard, matching: find.text('???')),
        findsNothing,
      );
      expect(
        find.descendant(of: mioCard, matching: find.text('NOT RECRUITED')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: mioCard,
          matching: find.byIcon(Icons.lock_outline_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: mioCard,
          matching: find.text(Character.mio.rank.label),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: mioCard, matching: _squadMarker(Character.mio)),
        findsNothing,
      );

      final semantics = tester.ensureSemantics();
      try {
        expect(
          find.bySemanticsLabel(
            RegExp('^Haruto, rank E, level 7, squad member'),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('^Shiori, rank .+, level 2')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Locked character, rank E, not recruited'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp('^Mio')), findsNothing);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('roster toolbar shows recruited count and squad filter toggle', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.haruto: 1, Character.mio: 1},
        squad: const [Character.haruto],
      );
      final toolbar = find.byKey(const ValueKey('camp-roster-toolbar'));
      expect(toolbar, findsOneWidget);
      expect(tester.getSize(toolbar).height, 48);
      expect(
        find.descendant(
          of: toolbar,
          matching: find.byIcon(Icons.groups_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: toolbar, matching: find.text('2 / 12 recruited')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: toolbar,
          matching: find.byIcon(Icons.filter_list_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: toolbar, matching: find.text('Squad 1/6')),
        findsOneWidget,
      );
      final toggleRect = tester.getRect(
        find.byKey(const ValueKey('camp-squad-filter')),
      );
      expect(toggleRect.height, 36);
      expect(toggleRect.right, closeTo(390 - 14 - 8, 0.01));
      // Standalone mode keeps its recruited-count chip semantics.
      expect(
        find.bySemanticsLabel('2 of 12 characters recruited'),
        findsOneWidget,
      );
      final toggle = find.bySemanticsLabel('Show only squad members');
      expect(toggle, findsOneWidget);
      final data = tester.getSemantics(toggle).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isToggled, ui.Tristate.isFalse);
      expect(data.actions & SemanticsAction.tap.index, isNot(0));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('squad filter toggle publishes toggled state and a gold on '
      'style', (tester) async {
    final theme = OrionUiTheme.dark;
    final semantics = tester.ensureSemantics();
    try {
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.haruto: 1, Character.mio: 1},
        squad: const [Character.haruto],
      );
      final count = find.text('Squad 1/6');
      BoxDecoration chipDecoration() =>
          _nearestDecoration(tester, count) as BoxDecoration;
      Color textColor() => tester.widget<Text>(count).style!.color!;
      expect(
        (chipDecoration().border! as Border).top.color,
        isNot(theme.creditGold),
      );
      expect(textColor(), isNot(theme.creditGold));
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Show only squad members'))
            .getSemanticsData()
            .flagsCollection
            .isToggled,
        ui.Tristate.isFalse,
      );

      await tester.tap(find.byKey(const ValueKey('camp-squad-filter')));
      await tester.pumpAndSettle();

      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Show only squad members'))
            .getSemanticsData()
            .flagsCollection
            .isToggled,
        ui.Tristate.isTrue,
      );
      expect((chipDecoration().border! as Border).top.color, theme.creditGold);
      expect(textColor(), theme.creditGold);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('roster cards announce tappable buttons to screen readers', (
    tester,
  ) async {
    // excludeSemantics strips the InkWell's own action, so each card's
    // Semantics node must carry the tap itself — otherwise assistive tech
    // announces a dead button that can never open the sheet or the locked
    // dialog.
    await _pumpCamp(tester, ownedLevels: const {Character.haruto: 7});

    final semantics = tester.ensureSemantics();
    try {
      final ownedNode = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Haruto, rank E, level 7')),
      );
      final ownedData = ownedNode.getSemanticsData();
      expect(ownedData.flagsCollection.isButton, isTrue);
      expect(ownedData.actions & SemanticsAction.tap.index, isNot(0));
      ownedNode.owner!.performAction(ownedNode.id, SemanticsAction.tap);

      final lockedData = tester
          .getSemantics(
            find.bySemanticsLabel('Locked character, rank E, not recruited'),
          )
          .getSemanticsData();
      expect(lockedData.flagsCollection.isButton, isTrue);
      expect(lockedData.actions & SemanticsAction.tap.index, isNot(0));
    } finally {
      semantics.dispose();
    }

    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
  });

  testWidgets('tapping an owned card opens the character sheet', (
    tester,
  ) async {
    await _pumpCamp(tester);

    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pumpAndSettle();

    final sheet = find.byKey(const ValueKey('character-sheet'));
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(
        of: sheet,
        matching: find.byKey(const ValueKey('character-preview')),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<CharacterPreview>(
            find.descendant(of: sheet, matching: find.byType(CharacterPreview)),
          )
          .character,
      Character.haruto,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is OrionAtlasSprite &&
              widget.art == OrionArt.characterPortrait(Character.haruto),
        ),
      ),
      findsNothing,
      reason: 'the animated preview replaces the static portrait hero',
    );
    // Identity: rank badge, full name, role, persistent level.
    expect(find.text('E'), findsWidgets);
    expect(findOrionTitle('Haruto Sakaki'), findsOneWidget);
    expect(find.text('Pulse laser gunner'), findsOneWidget);
    expect(find.text('LV 1 / 40'), findsOneWidget);

    // Signature panel: working name, battle-tier tag, role sentence.
    expect(find.text('SIGNATURE SKILL'), findsOneWidget);
    expect(find.text('BATTLE TIER 3'), findsOneWidget);
    expect(find.text('Steady Volley'), findsOneWidget);
    expect(
      find.text(Character.haruto.signature.role(englishL10n)),
      findsOneWidget,
    );

    // Bio and the combat stat bars.
    expect(find.text(Character.haruto.bio(englishL10n)), findsOneWidget);
    expect(find.text('DAMAGE'), findsOneWidget);
    expect(find.text('FIRE'), findsOneWidget);
    expect(find.text('RANGE'), findsOneWidget);

    // The economy strip: committed wallet chip and the Level Up action.
    // With no purchase callback the action renders disabled — a read-only
    // host keeps its layout without implying a working purchase.
    expect(find.bySemanticsLabel('0 Scrip'), findsOneWidget);
    final levelUp = tester.widget<OrionPrimaryButton>(
      find.byKey(const ValueKey('level-up-button')),
    );
    expect(levelUp.onPressed, isNull);

    expect(find.byTooltip('Back'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(_card(Character.haruto), findsOneWidget);
  });

  testWidgets(
    'sheet preview cycles owned members in roster order and wraps, updating '
    'level and Level Up price',
    (tester) async {
      // Owned Shiori, Haruto and Mio with Rin/Kaito/Sayo/Tetsuo locked between
      // them in Character.values order: the arrows skip locked members.
      const owned = {
        Character.haruto: 1,
        Character.mio: 4,
        Character.shiori: 7,
      };
      final bought = <(Character, int)>[];
      await _pumpCamp(
        tester,
        ownedLevels: owned,
        squad: const [Character.shiori],
        scrip: 500,
        onLevelUp: (c, l) => bought.add((c, l)),
      );
      await _showCard(tester, Character.shiori);
      await tester.tap(_card(Character.shiori));
      await tester.pumpAndSettle();

      final sheet = find.byKey(const ValueKey('character-sheet'));
      CharacterPreview preview() => tester.widget<CharacterPreview>(
        find.descendant(of: sheet, matching: find.byType(CharacterPreview)),
      );
      void expectMember(Character character) {
        expect(preview().character, character);
        expect(
          findOrionTitle(character.fullName(englishL10n)),
          findsOneWidget,
          reason: 'sheet title follows ${character.name}',
        );
        expect(
          find.text(character.role(englishL10n)),
          findsOneWidget,
          reason: 'sheet role follows ${character.name}',
        );
        final level = owned[character]!;
        expect(
          find.text('LV $level / ${GameBalance.characterMaxLevel}'),
          findsOneWidget,
        );
        expect(
          find.text('LEVEL UP · ${GameBalance.levelUpCost(level)}'),
          findsOneWidget,
        );
      }

      expectMember(Character.shiori);
      await tester.tap(find.byTooltip('Next character'));
      await tester.pumpAndSettle();
      expectMember(Character.haruto);
      await tester.tap(find.byKey(const ValueKey('level-up-button')));
      await tester.pump();
      expect(bought, [(Character.haruto, 1)]);
      await tester.tap(find.byTooltip('Next character'));
      await tester.pumpAndSettle();
      expectMember(Character.mio);
      await tester.tap(find.byTooltip('Next character'));
      await tester.pumpAndSettle();
      expectMember(Character.shiori);
      await tester.tap(find.byTooltip('Previous character'));
      await tester.pumpAndSettle();
      expectMember(Character.mio);
      await tester.tap(find.byTooltip('Previous character'));
      await tester.pumpAndSettle();
      expectMember(Character.haruto);
    },
  );

  testWidgets('onSheetChanged reports each selection change from the '
      'handlers, never from build or dispose', (tester) async {
    final changes = <Character?>[];
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 1, Character.mio: 1},
      onSheetChanged: changes.add,
    );
    expect(changes, isEmpty);

    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pumpAndSettle();
    expect(changes, [Character.haruto]);

    await tester.tap(find.byTooltip('Next character'));
    await tester.pumpAndSettle();
    expect(changes, [Character.haruto, Character.mio]);

    await tester.tap(find.byTooltip('Previous character'));
    await tester.pumpAndSettle();
    expect(changes, [Character.haruto, Character.mio, Character.haruto]);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(changes, [Character.haruto, Character.mio, Character.haruto, null]);

    await _showCard(tester, Character.mio);
    await tester.tap(_card(Character.mio));
    await tester.pumpAndSettle();
    expect(changes.last, Character.mio);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(changes, [
      Character.haruto,
      Character.mio,
      Character.haruto,
      null,
      Character.mio,
      null,
    ]);
    expect(_card(Character.mio), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(changes, hasLength(6));
  });

  testWidgets(
    'sheet hides previous and next arrows for a single owned member',
    (tester) async {
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.haruto: 7},
        squad: const [Character.haruto],
      );
      await _showCard(tester, Character.haruto);
      await tester.tap(_card(Character.haruto));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('character-preview')), findsOneWidget);
      expect(find.byTooltip('Previous character'), findsNothing);
      expect(find.byTooltip('Next character'), findsNothing);
      expect(find.byTooltip('Pause animation'), findsOneWidget);
    },
  );

  testWidgets('locked tile opens the not-recruited dialog with no sheet or '
      'purchase control', (tester) async {
    await _pumpCamp(tester);
    final semantics = tester.ensureSemantics();
    try {
      final lockedData = tester
          .getSemantics(
            find
                .bySemanticsLabel('Locked character, rank S, not recruited')
                .first,
          )
          .getSemanticsData();
      expect(lockedData.flagsCollection.isButton, isTrue);
      expect(lockedData.actions & SemanticsAction.tap.index, isNot(0));
    } finally {
      semantics.dispose();
    }

    await _showCard(tester, Character.hikari);
    expect(find.text('NOT RECRUITED'), findsNothing);
    await tester.tap(_card(Character.hikari));
    await tester.pumpAndSettle();

    expect(find.text('NOT RECRUITED'), findsOneWidget);
    expect(
      find.text('Use a signal flare to recruit more characters.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('character-sheet')), findsNothing);
    expect(find.byKey(const ValueKey('level-up-button')), findsNothing);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('NOT RECRUITED'), findsNothing);
    expect(
      find.text('Use a signal flare to recruit more characters.'),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('character-sheet')), findsNothing);
    expect(_card(Character.hikari), findsOneWidget);
  });

  testWidgets(
    'a drone member\'s sheet shows drone damage, not a zero Damage row',
    (tester) async {
      // HPA-1282: Tetsuo read DAMAGE 0 beside a DRONES row that is really
      // drone damage, so a level-up looked like "+0.2 drones".
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.tetsuo: 1},
        squad: const [Character.tetsuo],
      );
      await _showCard(tester, Character.tetsuo);
      await tester.tap(_card(Character.tetsuo));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
      expect(find.text('DAMAGE'), findsNothing);
      expect(find.text('DRONE DMG'), findsOneWidget);
      expect(find.text('DRONES'), findsNothing);
      expect(find.text('FIRE'), findsOneWidget);
      expect(find.text('RANGE'), findsOneWidget);
    },
  );

  testWidgets(
    'sheet stat bars render the shared-scale fractions from rank and level',
    (tester) async {
      // Two same-style members at different rank+level: one shared scale
      // object (railgun) while the fills differ through the real deploy
      // pipeline — style tier-1 stats scaled by the persistent factor.
      const owned = {Character.elena: 10, Character.sayo: 2};
      expect(
        Character.elena.style,
        Character.sayo.style,
        reason: 'the pair must exercise one shared TowerStatScale',
      );
      double expectedFill(Character character, String label) {
        final stats = GameBalance.towerStats(character.style, level: 1)
            .scaleDamageChannels(
              GameBalance.characterScalingFactor(
                character.rank,
                owned[character]!,
              ),
            );
        final scale = TowerStatScale.forType(character.style);
        return switch (label) {
          'DAMAGE' => scale.damageFill(stats),
          'FIRE' => scale.fireFill(stats),
          'RANGE' => scale.rangeFill(stats),
          _ => scale.secondaryFill(stats)!,
        };
      }

      for (final character in owned.keys) {
        await _pumpCamp(tester, ownedLevels: owned, squad: [character]);
        await _showCard(tester, character);
        await tester.tap(_card(character));
        await tester.pumpAndSettle();

        for (final label in const ['DAMAGE', 'FIRE', 'RANGE', 'PIERCE']) {
          final bar = tester.widget<FractionallySizedBox>(
            find.byKey(ValueKey('sheet-stat-fill-$label')),
          );
          expect(
            bar.widthFactor,
            closeTo(expectedFill(character, label), 1e-9),
            reason: '${character.name} $label',
          );
        }

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
      }
    },
  );

  // --- HPA-923 task 4: the sheet's Level Up economy strip ---

  /// The exact preview pipeline the sheet renders: tier-1 style stats
  /// scaled by the persistent rank+level factor at [level].
  TowerStats scaledStats(Character character, int level) =>
      GameBalance.towerStats(character.style, level: 1).scaleDamageChannels(
        GameBalance.characterScalingFactor(character.rank, level),
      );

  /// The '→ N' next-value readout the sheet renders for a metric that
  /// scales with persistent level — formatted exactly like the current
  /// value, units included.
  String nextValueText(TowerSecondaryMetric metric, double value) =>
      switch (metric) {
        TowerSecondaryMetric.slowDuration => '→ ${number(value)}s',
        TowerSecondaryMetric.corrosionDamagePerSecond => '→ ${number(value)}/s',
        _ => '→ ${number(value)}',
      };

  OrionPrimaryButton levelUpButton(WidgetTester tester) =>
      tester.widget<OrionPrimaryButton>(
        find.byKey(const ValueKey('level-up-button')),
      );

  testWidgets('sheet shows wallet, cost and before→after stat values', (
    tester,
  ) async {
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 4, Character.mio: 1},
      squad: const [Character.haruto],
      scrip: 500,
      onLevelUp: (_, _) {},
    );
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pumpAndSettle();

    // The committed balance, the 4→5 price and the LV line.
    expect(find.bySemanticsLabel('500 Scrip'), findsOneWidget);
    expect(find.text('LV 4 / 40'), findsOneWidget);
    final cost = GameBalance.levelUpCost(4)!;
    expect(find.text('LEVEL UP · $cost'), findsOneWidget);
    expect(levelUpButton(tester).onPressed, isNotNull);

    // The preview names both sides: the current value plus the value at
    // level 5. Cadence and range never scale so they carry no next value.
    final damageNext = find.byKey(const ValueKey('sheet-stat-next-DAMAGE'));
    expect(damageNext, findsOneWidget);
    expect(
      tester.widget<Text>(damageNext).data,
      '→ ${number(scaledStats(Character.haruto, 5).damage)}',
    );
    expect(find.byKey(const ValueKey('sheet-stat-next-FIRE')), findsNothing);
    expect(find.byKey(const ValueKey('sheet-stat-next-RANGE')), findsNothing);
  });

  testWidgets(
    'damage-type secondary channels preview a next value; fixed channels do not',
    (tester) async {
      // corrosion/drone ride the damage channel through the character
      // factor; pierce/chain/slow/splash never scale.
      for (final (character, label, scales) in [
        (Character.shiori, 'CORROSION', true),
        (Character.tetsuo, 'DRONE DMG', true),
        (Character.sayo, 'PIERCE', false),
        (Character.kaito, 'CHAIN', false),
      ]) {
        await _pumpCamp(
          tester,
          ownedLevels: {character: 9},
          squad: [character],
          scrip: 9999,
          onLevelUp: (_, _) {},
        );
        await _showCard(tester, character);
        await tester.tap(_card(character));
        await tester.pumpAndSettle();

        final metric = TowerStatScale.forType(character.style).secondaryMetric;
        expect(metric, isNotNull, reason: character.name);
        final next = metric!.valueOf(scaledStats(character, 10));
        final delta = next - metric.valueOf(scaledStats(character, 9));
        final nextFinder = find.byKey(ValueKey('sheet-stat-next-$label'));
        if (scales) {
          expect(nextFinder, findsOneWidget, reason: character.name);
          expect(
            tester.widget<Text>(nextFinder).data,
            nextValueText(metric, next),
            reason: character.name,
          );
        } else {
          expect(
            delta,
            0,
            reason: '$label must not scale with persistent level',
          );
          expect(nextFinder, findsNothing, reason: character.name);
        }

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'sheet next values paint in full at the 1.5x accessibility boundary',
    (tester) async {
      // Review round 2: at exactly 1.5x the stacked layout is inactive
      // (it only engages above 1.5) and the fixed value column truncated
      // '→ 11.8/s' for Shiori's corrosion preview — the 2x coverage above
      // never exercises the single-line row at this scale.
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.shiori: 9},
        squad: const [Character.shiori],
        scrip: 9999,
        textScaler: const TextScaler.linear(1.5),
        onLevelUp: (_, _) {},
      );
      await _showCard(tester, Character.shiori);
      await tester.tap(_card(Character.shiori));
      await tester.pumpAndSettle();

      final nextFinder = find.byKey(
        const ValueKey('sheet-stat-next-CORROSION'),
      );
      expect(nextFinder, findsOneWidget);
      final nextText = tester.widget<Text>(nextFinder).data!;
      expect(nextText, endsWith('/s'));

      // Clip detection, not presence: the rendered paragraph must be at
      // least as wide as the single-line text laid out without bounds — a
      // narrower box means the readout wrapped or clipped in the column.
      final paragraph = tester.renderObject<RenderParagraph>(nextFinder);
      final unconstrained = TextPainter(
        text: paragraph.text,
        textDirection: paragraph.textDirection,
        textScaler: paragraph.textScaler,
        maxLines: 1,
      )..layout();
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(unconstrained.width - 0.01),
        reason: "'$nextText' does not fit its value column at 1.5x",
      );

      // The closing glyph must paint inside the paragraph bounds — a glyph
      // pushed onto a wrapped, unpainted second line or past the clip edge
      // reports a box outside them.
      final lastGlyph = paragraph.getBoxesForSelection(
        TextSelection(
          baseOffset: nextText.length - 1,
          extentOffset: nextText.length,
        ),
      );
      expect(lastGlyph, isNotEmpty, reason: "'$nextText' lost its last glyph");
      expect(
        lastGlyph.last.top,
        lessThan(paragraph.size.height),
        reason: "'$nextText' wrapped onto an unpainted line",
      );
      // Glyph bearings may paint a fraction past the line's advance width;
      // real truncation is measured in whole pixels, not sub-pixel
      // overhang, so the bound carries a one-pixel tolerance.
      expect(
        lastGlyph.last.right,
        lessThanOrEqualTo(paragraph.size.width + 1),
        reason: "'$nextText' clips past the value column",
      );

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Level Up fires the purchase callback once per press', (
    tester,
  ) async {
    final bought = <(Character, int)>[];
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 2, Character.mio: 1},
      squad: const [Character.haruto],
      scrip: 200,
      onLevelUp: (c, l) => bought.add((c, l)),
    );
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pumpAndSettle();

    expect(levelUpButton(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('level-up-button')));
    await tester.pump();
    expect(bought, [(Character.haruto, 2)]);
  });

  testWidgets('insufficient Scrip disables Level Up with a readable reason', (
    tester,
  ) async {
    var presses = 0;
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 1},
      squad: const [Character.haruto],
      scrip: 30,
      onLevelUp: (_, _) => presses++,
    );
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pumpAndSettle();

    expect(levelUpButton(tester).onPressed, isNull);
    expect(
      find.text('NEEDS ${GameBalance.levelUpCost(1)} SCRIP'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('level-up-button')));
    await tester.pumpAndSettle();
    expect(presses, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the level cap disables Level Up with a readable reason', (
    tester,
  ) async {
    var presses = 0;
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: GameBalance.characterMaxLevel},
      squad: const [Character.haruto],
      scrip: 99999,
      onLevelUp: (_, _) => presses++,
    );
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pumpAndSettle();

    expect(levelUpButton(tester).onPressed, isNull);
    expect(find.text('MAX LEVEL REACHED'), findsOneWidget);
    // At the cap no price is offered and no next-level value renders.
    expect(find.text('LEVEL UP'), findsOneWidget);
    expect(find.textContaining('LEVEL UP ·'), findsNothing);
    expect(find.byKey(const ValueKey('sheet-stat-next-DAMAGE')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('level-up-button')));
    await tester.pumpAndSettle();
    expect(presses, 0);
  });

  testWidgets('a write in flight holds Level Up busy and single-flight', (
    tester,
  ) async {
    var presses = 0;
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 3},
      squad: const [Character.haruto],
      scrip: 500,
      isSavingProgress: true,
      onLevelUp: (_, _) => presses++,
    );
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    // The busy button's spinner never settles — pump frames explicitly.
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
    expect(levelUpButton(tester).loading, isTrue);
    await tester.tap(find.byKey(const ValueKey('level-up-button')));
    await tester.pump();
    expect(presses, 0);
  });

  testWidgets('a pending affordable purchase reads SAVING, not just a '
      'spinner', (tester) async {
    // HPA-923 task 6 (deferred task-4 minor): an in-flight level-up must
    // carry a visible, announced reason — an unlabeled spinner alone leaves
    // the player guessing whether the press even registered.
    var presses = 0;
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 3},
      squad: const [Character.haruto],
      scrip: 500,
      isSavingProgress: true,
      onLevelUp: (_, _) => presses++,
    );
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    // The busy button's spinner never settles — pump frames explicitly.
    await tester.pump();
    await tester.pump();

    expect(levelUpButton(tester).loading, isTrue);
    expect(find.text('SAVING…'), findsOneWidget);
    expect(find.bySemanticsLabel('SAVING…'), findsOneWidget);
    expect(levelUpButton(tester).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('level-up-button')));
    await tester.pump();
    expect(presses, 0);
  });

  testWidgets('an underfunded wallet keeps its reason over SAVING while a '
      'write is in flight', (tester) async {
    await _pumpCamp(
      tester,
      ownedLevels: const {Character.haruto: 3},
      squad: const [Character.haruto],
      scrip: 30,
      isSavingProgress: true,
      onLevelUp: (_, _) {},
    );
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pump();
    await tester.pump();

    // The unaffordable reason is the more useful read while a write runs.
    expect(
      find.text('NEEDS ${GameBalance.levelUpCost(3)} SCRIP'),
      findsOneWidget,
    );
    expect(find.text('SAVING…'), findsNothing);
    expect(levelUpButton(tester).loading, isFalse);
  });

  testWidgets(
    'level 40 keeps MAX LEVEL REACHED and no spinner while a write is in '
    'flight',
    (tester) async {
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.haruto: GameBalance.characterMaxLevel},
        squad: const [Character.haruto],
        scrip: 99999,
        isSavingProgress: true,
        onLevelUp: (_, _) {},
      );
      await _showCard(tester, Character.haruto);
      await tester.tap(_card(Character.haruto));
      await tester.pump();
      await tester.pump();

      expect(find.text('MAX LEVEL REACHED'), findsOneWidget);
      expect(find.text('SAVING…'), findsNothing);
      expect(levelUpButton(tester).loading, isFalse);
    },
  );

  testWidgets('face descriptors declare the roster fallback contract', (
    tester,
  ) async {
    // Every character face and chibi declares a fallback icon plus its
    // semantics label, so an unresolvable load never strands a card without
    // a placeholder.
    for (final character in Character.values) {
      final face = OrionArt.characterFace(character);
      expect(
        face.fileName,
        'characters/${character.name}/face.png',
        reason: character.name,
      );
      expect(face.fallbackIcon, Icons.face_outlined, reason: character.name);
      expect(
        face.semanticLabel(englishL10n),
        '${character.displayName(englishL10n)} face',
        reason: character.name,
      );
      final chibi = OrionArt.characterChibi(character);
      expect(
        chibi.fileName,
        'characters/${character.name}/chibi.png',
        reason: character.name,
      );
      expect(chibi.fallbackIcon, Icons.person_outline, reason: character.name);
    }
  });

  testWidgets(
    'a failed face load renders the roster fallback icon on the card and '
    'keeps the sheet usable',
    (tester) async {
      final harutoAsset =
          'assets/images/${OrionArt.characterFace(Character.haruto).fileName}';
      final bundle = _TestAssetBundle(failures: {harutoAsset});

      await _pumpCamp(tester, assetBundle: bundle);
      await _showCard(tester, Character.haruto);

      // The failed card face paints the descriptor's fallback icon.
      final harutoCard = _card(Character.haruto);
      expect(
        find.descendant(
          of: harutoCard,
          matching: find.byIcon(Icons.face_outlined),
        ),
        findsOneWidget,
      );
      final semantics = tester.ensureSemantics();
      try {
        expect(
          find.bySemanticsLabel(RegExp('^Haruto, rank E, level 1')),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }

      // The sheet stays fully usable over the same failed face: the
      // animated preview replaces the static art, and identity, signature
      // and stats all render.
      await tester.tap(harutoCard);
      await tester.pumpAndSettle();
      final sheet = find.byKey(const ValueKey('character-sheet'));
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(
          of: sheet,
          matching: find.byKey(const ValueKey('character-preview')),
        ),
        findsOneWidget,
      );
      expect(findOrionTitle('Haruto Sakaki'), findsOneWidget);
      expect(find.text('Steady Volley'), findsOneWidget);
      expect(find.text('DAMAGE'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('camp stays usable at 320x568 with 2x text', (tester) async {
    await _pumpCamp(
      tester,
      viewport: const Size(320, 568),
      textScaler: const TextScaler.linear(2),
    );
    await _showCard(tester, Character.mio);
    expect(tester.takeException(), isNull);

    await tester.tap(_card(Character.mio));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);
    // The pinned purchase footer stays fully on the compact surface.
    final footerRect = tester.getRect(
      find.byKey(const ValueKey('level-up-button')),
    );
    expect(footerRect.right, lessThanOrEqualTo(320));
    expect(footerRect.bottom, lessThanOrEqualTo(568));
    expect(tester.takeException(), isNull);
  });

  // --- HPA-999: fixed three-column roster, face tiles and squad filter ---

  testWidgets(
    'roster grid stays three columns at 390x844 and 320x568 including 2x '
    'text',
    (tester) async {
      for (final (viewport, scale) in [
        (const Size(390, 844), 1.0),
        (const Size(320, 568), 1.0),
        (const Size(390, 844), 2.0),
        (const Size(320, 568), 2.0),
      ]) {
        await _pumpCamp(
          tester,
          ownedLevels: const {Character.haruto: 7},
          squad: const [Character.haruto],
          viewport: viewport,
          textScaler: TextScaler.linear(scale),
        );
        final first = tester.getRect(_card(Character.haruto));
        final second = tester.getRect(_card(Character.hikari));
        final third = tester.getRect(_card(Character.jin));
        final fourth = tester.getRect(_card(Character.akane));
        expect(
          second.left,
          greaterThan(first.right),
          reason: '$viewport x$scale column 2',
        );
        expect(
          third.left,
          greaterThan(second.right),
          reason: '$viewport x$scale column 3',
        );
        expect(
          second.top,
          closeTo(first.top, 0.1),
          reason: '$viewport x$scale first row',
        );
        expect(
          third.top,
          closeTo(first.top, 0.1),
          reason: '$viewport x$scale first row',
        );
        expect(
          fourth.top,
          greaterThan(first.bottom),
          reason: '$viewport x$scale wraps to the second row',
        );
        expect(
          fourth.left,
          closeTo(first.left, 0.1),
          reason: '$viewport x$scale second row starts in column 1',
        );
        expect(tester.takeException(), isNull, reason: '$viewport x$scale');
      }
    },
  );

  testWidgets(
    'every roster tile draws the shared face descriptor with cover crop, '
    'focus alignment and max-dimension cacheWidth',
    (tester) async {
      await _pumpCamp(tester);
      final dpr = tester.view.devicePixelRatio;
      for (final character in Character.values) {
        final card = _card(character);
        expect(card, findsOneWidget, reason: character.name);
        final sprite = tester.widget<OrionAtlasSprite>(
          find.descendant(of: card, matching: find.byType(OrionAtlasSprite)),
        );
        expect(
          sprite.art,
          same(OrionArt.characterFace(character)),
          reason: character.name,
        );
        expect(
          sprite.fit,
          BoxFit.cover,
          reason: '${character.name} face art must cover the portrait tile',
        );
        expect(
          sprite.alignment,
          Alignment(2 * characterFaceFocusX(character) - 1, -0.2),
          reason: character.name,
        );
        final tile = tester.getSize(card);
        expect(
          sprite.cacheWidth,
          (math.max(tile.width, tile.height) * dpr).round(),
          reason:
              '${character.name} must decode from the tile max dimension, '
              'not its width',
        );
      }
    },
  );

  testWidgets(
    'squad filter shows only owned squad members in roster order and restores '
    'the full grid',
    (tester) async {
      await _pumpCamp(
        tester,
        ownedLevels: const {
          Character.haruto: 1,
          Character.mio: 2,
          Character.sayo: 3,
        },
        squad: const [Character.sayo, Character.haruto],
      );

      expect(_card(Character.sayo), findsOneWidget);
      expect(_card(Character.haruto), findsOneWidget);
      expect(_card(Character.mio), findsOneWidget);
      expect(_card(Character.hikari), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('camp-squad-filter')));
      await tester.pumpAndSettle();

      // Roster order follows Character.values: Sayo precedes Haruto.
      expect(_card(Character.sayo), findsOneWidget);
      expect(_card(Character.haruto), findsOneWidget);
      for (final character in Character.values) {
        if (character == Character.sayo || character == Character.haruto) {
          continue;
        }
        expect(
          _card(character),
          findsNothing,
          reason: '${character.name} must be hidden by the squad filter',
        );
      }
      final sayoRect = tester.getRect(_card(Character.sayo));
      final harutoRect = tester.getRect(_card(Character.haruto));
      expect(harutoRect.top, closeTo(sayoRect.top, 0.1));
      expect(harutoRect.left, greaterThan(sayoRect.left));

      await tester.tap(find.byKey(const ValueKey('camp-squad-filter')));
      await tester.pumpAndSettle();
      for (final character in Character.values) {
        expect(
          _card(character),
          findsOneWidget,
          reason: '${character.name} must return when the filter is off',
        );
      }
    },
  );

  testWidgets(
    'final roster row scrolls fully above the bottom edge at 320x568 with '
    'filter off',
    (tester) async {
      await _pumpCamp(tester, viewport: const Size(320, 568));
      await tester.drag(find.byType(GridView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      for (final character in [
        Character.kaito,
        Character.sayo,
        Character.tetsuo,
      ]) {
        final rect = tester.getRect(_card(character));
        expect(
          rect.bottom,
          lessThanOrEqualTo(568),
          reason: '${character.name} bottom edge',
        );
        expect(
          rect.top,
          greaterThanOrEqualTo(0),
          reason: '${character.name} top edge',
        );
        expect(
          rect.right,
          lessThanOrEqualTo(320),
          reason: '${character.name} right edge',
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('locked cards silhouette the shared face descriptor', (
    tester,
  ) async {
    await _pumpCamp(tester, ownedLevels: const {}, squad: const []);
    final hikari = _card(Character.hikari);
    final sprite = tester.widget<OrionAtlasSprite>(
      find.descendant(of: hikari, matching: find.byType(OrionAtlasSprite)),
    );
    expect(
      sprite.art,
      same(OrionArt.characterFace(Character.hikari)),
      reason: 'locked cards must keep the shared face descriptor',
    );
    expect(sprite.fit, BoxFit.cover);
    expect(
      sprite.alignment,
      Alignment(2 * characterFaceFocusX(Character.hikari) - 1, -0.2),
    );
    expect(
      find.descendant(
        of: hikari,
        matching: find.byIcon(Icons.lock_outline_rounded),
      ),
      findsOneWidget,
    );

    final filter = tester.widget<ColorFiltered>(
      find.descendant(of: hikari, matching: find.byType(ColorFiltered)),
    );
    expect(
      filter.colorFilter,
      same(orionLockedPortraitFilter),
      reason:
          'locked portraits must use the shared muted-silhouette filter — '
          'srcIn flattens opaque art to a black slab',
    );
  });

  testWidgets('locked silhouette mutes chroma, crushes midtones, keeps shape', (
    tester,
  ) async {
    final facePng = await _bandedPortraitPng(tester);
    final hikariAsset =
        'assets/images/${OrionArt.characterFace(Character.hikari).fileName}';
    final bundle = _TestAssetBundle(stubs: {hikariAsset: facePng});

    await _pumpCamp(
      tester,
      ownedLevels: const {},
      squad: const [],
      viewport: const Size(320, 568),
      assetBundle: bundle,
    );
    final hikariCard = _card(Character.hikari);
    final hikariImage = tester.widget<Image>(
      find.descendant(of: hikariCard, matching: find.byType(Image)),
    );
    await tester.runAsync(
      () => precacheImage(hikariImage.image, tester.element(hikariCard)),
    );
    await tester.pumpAndSettle();

    // Grid items are repaint-boundary wrapped, so the card's composited
    // pixels (silhouette filter + locked opacity over the card fill) can
    // be sampled directly.
    final cardRect = tester.getRect(hikariCard);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find
          .ancestor(of: hikariCard, matching: find.byType(RepaintBoundary))
          .first,
    );
    late ui.Image shot;
    late ByteData bytes;
    await tester.runAsync(() async {
      shot = await boundary.toImage();
      bytes = (await shot.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });
    expect(
      shot.width,
      closeTo(cardRect.width, 2),
      reason: 'expected the card repaint boundary, not an ancestor',
    );

    // The square face art covers the portrait tile by height and the focus
    // alignment shifts the horizontal crop. Map source bands to tile x so
    // every sample sits inside the crop after that alignment.
    final tileWidth = cardRect.width;
    final tileHeight = cardRect.height;
    final visibleLeft =
        (1 - tileWidth / tileHeight) * characterFaceFocusX(Character.hikari);
    final visibleWidth = tileWidth / tileHeight;
    double tileX(double sourceU) => (sourceU - visibleLeft) / visibleWidth;
    final brightBand = (0.0, tileX(0.25));
    final amberBand = (tileX(0.25), tileX(0.5));
    final midBand = (tileX(0.5), tileX(0.75));
    final darkBand = (tileX(0.75), 1.0);

    // Sample above the centred lock icon and below the top-left rank chip.
    final lockRect = tester.getRect(
      find.descendant(
        of: hikariCard,
        matching: find.byIcon(Icons.lock_outline_rounded),
      ),
    );
    final rankRect = tester.getRect(
      find.descendant(
        of: hikariCard,
        matching: find.text(Character.hikari.rank.label),
      ),
    );
    final lockLeft = (lockRect.left - cardRect.left) / cardRect.width;
    final lockRight = (lockRect.right - cardRect.left) / cardRect.width;
    final yFrom = ((rankRect.bottom - cardRect.top) / cardRect.height + 0.03)
        .clamp(0.0, 1.0);
    final yTo = ((lockRect.top - cardRect.top) / cardRect.height - 0.03).clamp(
      yFrom,
      1.0,
    );
    expect(yTo, greaterThan(yFrom + 0.02), reason: 'sample band height');

    double meanChannel(int channel, double xFrom, double xTo) {
      var sum = 0.0;
      var count = 0;
      final yFromPx = (shot.height * yFrom).round();
      final yToPx = (shot.height * yTo).round();
      for (var y = yFromPx; y < yToPx; y++) {
        for (
          var x = (shot.width * xFrom).round();
          x < (shot.width * xTo).round();
          x++
        ) {
          sum += bytes.getUint8((y * shot.width + x) * 4 + channel);
          count++;
        }
      }
      return sum / count;
    }

    double luma(double xFrom, double xTo) =>
        0.2126 * meanChannel(0, xFrom, xTo) +
        0.7152 * meanChannel(1, xFrom, xTo) +
        0.0722 * meanChannel(2, xFrom, xTo);

    final brightX = (0.03, brightBand.$2 - 0.01);
    final amberX = (amberBand.$1 + 0.02, amberBand.$1 + 0.12);
    final midX = (math.max(midBand.$1, lockRight + 0.02), midBand.$2 - 0.015);
    final darkX = (darkBand.$1 + 0.03, 0.95);
    expect(brightX.$2, greaterThan(brightX.$1));
    expect(amberX.$2, greaterThan(amberX.$1));
    expect(midX.$2, greaterThan(midX.$1));
    expect(midX.$1, greaterThan(lockLeft));
    expect(lockRight, lessThan(lockLeft + 1));
    expect(darkX.$2, greaterThan(darkX.$1));

    final bright = luma(brightX.$1, brightX.$2);
    final amber = luma(amberX.$1, amberX.$2);
    final mid = luma(midX.$1, midX.$2);
    final dark = luma(darkX.$1, darkX.$2);

    // Shape: the bright band must separate clearly from the dark band.
    expect(
      bright - dark,
      greaterThanOrEqualTo(28),
      reason:
          'locked portrait lost its shape: bright $bright vs dark $dark '
          '(srcIn flattened the opaque art)',
    );
    expect(
      bright,
      greaterThanOrEqualTo(40),
      reason: 'silhouette is near-invisible against the dark card',
    );
    expect(
      bright,
      lessThan(176),
      reason: 'locked art is not muted — it reads as owned',
    );

    // No color: the saturated amber band must render near-neutral —
    // costume/palette hues are part of the hidden identity.
    final r = meanChannel(0, amberX.$1, amberX.$2);
    final g = meanChannel(1, amberX.$1, amberX.$2);
    final b = meanChannel(2, amberX.$1, amberX.$2);
    expect(
      (r - g).abs() < 8 && (g - b).abs() < 8,
      isTrue,
      reason: 'silhouette leaks color: r=$r g=$g b=$b',
    );

    // Contrast crush: a 50% midtone must land well below a linear share
    // of the bright band — that is what turns costume/facial detail into
    // a flat shadow instead of a readable portrait.
    expect(
      mid,
      lessThan(bright * 0.45),
      reason:
          'midtone detail survives: mid $mid vs bright $bright — '
          'the treatment must crush midtones, not just dim uniformly',
    );
    expect(amber, greaterThan(dark + 20), reason: 'amber band vanished');
  });

  testWidgets('camp handles zero-size first frame without crashing', (
    tester,
  ) async {
    await _pumpCamp(tester, viewport: Size.zero);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system back closes character sheet without popping route', (
    tester,
  ) async {
    await loadRealFonts();
    tester.view.physicalSize = _productViewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var routePopped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: orionThemeData,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context)
                      .push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CampView(
                            ownedLevels: CampaignSave.starterOwnedLevels,
                            squad: CampaignSave.starterSquad,
                            scrip: 0,
                          ),
                        ),
                      )
                      .then((_) => routePopped = true);
                },
                child: const Text('Open Camp'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Camp'));
    await tester.pumpAndSettle();
    await _showCard(tester, Character.haruto);
    await tester.tap(_card(Character.haruto));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('character-sheet')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('character-sheet')), findsNothing);
    expect(_card(Character.haruto), findsOneWidget);
    expect(routePopped, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(routePopped, isTrue);
  });

  testWidgets(
    'high-rank and max-level damage bars stay below full on character sheet',
    (tester) async {
      const owned = {
        Character.hikari: 1,
        Character.akane: 1,
        Character.haruto: GameBalance.characterMaxLevel,
      };
      for (final character in owned.keys) {
        await _pumpCamp(tester, ownedLevels: owned, squad: [character]);
        await _showCard(tester, character);
        await tester.tap(_card(character));
        await tester.pumpAndSettle();

        final bar = tester.widget<FractionallySizedBox>(
          find.byKey(const ValueKey('sheet-stat-fill-DAMAGE')),
        );
        expect(bar.widthFactor, lessThan(1.0), reason: character.name);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('camp face tiles decode at display size via ResizeImage', (
    tester,
  ) async {
    await _pumpCamp(tester);
    final hikariImage = tester.widget<Image>(
      find
          .descendant(of: _card(Character.hikari), matching: find.byType(Image))
          .first,
    );
    expect(hikariImage.image, isA<ResizeImage>());
    final resized = hikariImage.image as ResizeImage;
    expect(resized.width, isNotNull);
    expect(resized.width!, lessThan(400));
  });

  testWidgets('camp backdrop painted art covers the full viewport, no '
      'letterbox bands', (tester) async {
    await expectBackdropCoversViewport(
      tester,
      backdropKey: const ValueKey('camp-backdrop-art'),
      art: OrionArt.scene(OrionSceneArt.camp),
      viewports: const [Size(320, 568), Size(390, 844)],
      pump: (viewport) => _pumpCamp(tester, viewport: viewport),
    );
  });
}

/// WCAG 2.x contrast ratio between two opaque colors.
double _contrastRatio(ui.Color a, ui.Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// Composites [foreground] at [alpha] over an opaque [backdrop] — the
/// worst-case art pixel behind a scrim layer.
ui.Color _composite(ui.Color foreground, double alpha, ui.Color backdrop) {
  int comp(ui.Color color, int channel) => switch (channel) {
    0 => (color.r * 255.0).round(),
    1 => (color.g * 255.0).round(),
    _ => (color.b * 255.0).round(),
  };
  return ui.Color.fromARGB(
    255,
    (comp(foreground, 0) * alpha + comp(backdrop, 0) * (1 - alpha)).round(),
    (comp(foreground, 1) * alpha + comp(backdrop, 1) * (1 - alpha)).round(),
    (comp(foreground, 2) * alpha + comp(backdrop, 2) * (1 - alpha)).round(),
  );
}

Decoration? _nearestDecoration(WidgetTester tester, Finder finder) {
  Decoration? found;
  void check(Widget widget) {
    if (found != null) return;
    if (widget is Container) {
      found = widget.decoration;
    } else if (widget is DecoratedBox) {
      found = widget.decoration;
    }
  }

  final start = tester.element(finder);
  // The start widget itself, then its ancestors, nearest first.
  check(start.widget);
  if (found != null) return found;
  start.visitAncestorElements((element) {
    check(element.widget);
    return found == null;
  });
  return found;
}

Color? _decorationColor(WidgetTester tester, Finder finder) {
  final decoration = _nearestDecoration(tester, finder);
  return switch (decoration) {
    BoxDecoration(:final color) => color,
    ShapeDecoration(:final color) => color,
    _ => null,
  };
}

void _campCardContrastTests() {
  group('camp card readability on bright art (HPA-999)', () {
    // Pure white stands in for the worst-case portrait pixel behind the
    // badges and text: the shipped art includes snow-white coats.
    final white = const ui.Color(0xFFFFFFFF);
    final theme = OrionUiTheme.dark;

    testWidgets('rank plate clears 4.5:1 for every rank colour and stays at '
        'full strength on owned and locked cards', (tester) async {
      for (final rank in Character.values.map((c) => c.rank).toSet()) {
        expect(
          _contrastRatio(rank.orionColor(theme), theme.orionTileRankPlate),
          greaterThanOrEqualTo(4.5),
          reason: 'rank ${rank.label} ink on the dark rank plate',
        );
      }

      for (final (owned, character, squad) in [
        (false, Character.hikari, <Character>[]),
        (true, Character.haruto, [Character.haruto]),
      ]) {
        final cardKind = owned ? 'owned' : 'locked';
        await _pumpCamp(
          tester,
          ownedLevels: owned
              ? const {Character.haruto: 7}
              : const <Character, int>{},
          squad: squad,
          viewport: const Size(320, 568),
        );
        await _showCard(tester, character);

        final rankColor = character.rank.orionColor(theme);
        final badgeText = find.descendant(
          of: _card(character),
          matching: find.text(character.rank.label),
        );
        expect(badgeText, findsOneWidget);

        // The rank letter sits in the rank colour on the solid dark plate,
        // so bright portrait pixels never sit behind the glyph.
        final letterStyle = tester.widget<Text>(badgeText).style!;
        expect(letterStyle.color, rankColor);
        expect(_decorationColor(tester, badgeText), theme.orionTileRankPlate);

        // The badge must render at full strength even on a locked card:
        // the lock dimming belongs to the art, not to identity chrome.
        var dimmingOpacity = 1.0;
        tester.element(badgeText).visitAncestorElements((element) {
          final widget = element.widget;
          if (widget is Opacity && widget.opacity < dimmingOpacity) {
            dimmingOpacity = widget.opacity;
          }
          return true;
        });
        expect(
          dimmingOpacity,
          1.0,
          reason:
              '$cardKind card rank chip must not sit under a lock-dim '
              'Opacity',
        );
      }
    });

    testWidgets('squad marker paints a dark groups icon on the gold badge', (
      tester,
    ) async {
      await _pumpCamp(
        tester,
        ownedLevels: const {Character.haruto: 7},
        squad: const [Character.haruto],
        viewport: const Size(320, 568),
      );
      await _showCard(tester, Character.haruto);

      final marker = _squadMarker(Character.haruto);
      expect(marker, findsOneWidget);
      final iconFinder = find.descendant(
        of: marker,
        matching: find.byType(Icon),
      );
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.icon, Icons.groups_rounded);
      expect(icon.color, theme.voidBlack);
      expect(_decorationColor(tester, marker), theme.orionSquadMarker);
      expect(
        _contrastRatio(theme.voidBlack, theme.orionSquadMarker),
        greaterThanOrEqualTo(4.5),
      );

      var dimmingOpacity = 1.0;
      tester.element(marker).visitAncestorElements((element) {
        final widget = element.widget;
        if (widget is Opacity && widget.opacity < dimmingOpacity) {
          dimmingOpacity = widget.opacity;
        }
        return true;
      });
      expect(
        dimmingOpacity,
        1.0,
        reason: 'squad marker must not sit under a lock-dim Opacity',
      );
    });

    testWidgets(
      'owned card name and Lv read over the near-opaque scrim above white '
      'portrait pixels',
      (tester) async {
        await _pumpCamp(
          tester,
          ownedLevels: const {Character.haruto: 7},
          squad: const <Character>[],
          viewport: const Size(320, 568),
        );
        await _showCard(tester, Character.haruto);

        final card = _card(Character.haruto);
        final nameText = find.descendant(
          of: card,
          matching: find.text('Haruto'),
        );
        expect(nameText, findsOneWidget);
        expect(tester.widget<Text>(nameText).style!.color, theme.textPrimary);
        final levelText = find.descendant(
          of: card,
          matching: find.text('Lv 7'),
        );
        expect(levelText, findsOneWidget);
        expect(tester.widget<Text>(levelText).style!.color, theme.creditGold);

        // The bottom scrim must be near-opaque over its whole height so
        // the brightest portrait pixels never reach the single-line row.
        final scrimDecoration = _nearestDecoration(tester, nameText);
        final gradient =
            (scrimDecoration as BoxDecoration?)?.gradient as LinearGradient?;
        expect(gradient, isNotNull);
        expect(gradient!.colors.first, theme.voidBlack.withValues(alpha: 0.95));
        expect(gradient.colors.last, theme.voidBlack);
        final backdrop = _composite(
          theme.voidBlack,
          gradient.colors.first.a,
          white,
        );
        expect(
          _contrastRatio(theme.textPrimary, backdrop),
          greaterThanOrEqualTo(4.5),
          reason: 'name must clear WCAG 4.5:1 over the worst-case art',
        );
        expect(
          _contrastRatio(theme.creditGold, backdrop),
          greaterThanOrEqualTo(4.5),
          reason: 'Lv must clear WCAG 4.5:1 over the worst-case art',
        );
      },
    );
  });
}
