import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress_store.dart';
import 'package:orion/game/ui/camp_view.dart';
import 'package:orion/game/ui/orion_menu_shell.dart';
import 'package:orion/game/ui/orion_theme_data.dart';
import 'package:orion/game/ui/orion_ui_theme.dart';

import '../support/orion_finders.dart';

Widget buildShell({
  OrionMenuDestination destination = OrionMenuDestination.sectors,
  int medalEarned = 4,
  int medalTotal = 15,
  int scrip = 0,
  ValueChanged<OrionMenuDestination>? onDestinationSelected,
  VoidCallback? onOpenSettings,
  bool navigationEnabled = true,
  bool settingsEnabled = true,
  bool showTopBar = true,
  String? feedback,
  Widget child = const SizedBox.expand(),
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: orionThemeData,
    home: OrionMenuShell(
      destination: destination,
      medalEarned: medalEarned,
      medalTotal: medalTotal,
      scrip: scrip,
      onDestinationSelected: onDestinationSelected ?? (_) {},
      onOpenSettings: onOpenSettings ?? () {},
      navigationEnabled: navigationEnabled,
      settingsEnabled: settingsEnabled,
      showTopBar: showTopBar,
      feedback: feedback,
      child: child,
    ),
  );
}

void main() {
  testWidgets('menu destinations identify the current scene beside resources', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (destination, kicker, title) in [
      (OrionMenuDestination.sectors, 'CAMP ORION', 'MAP'),
      (OrionMenuDestination.camp, 'CHARACTER ROSTER', 'CAMP'),
      (OrionMenuDestination.flare, 'RECRUIT SURVIVORS', 'SIGNAL FLARE'),
      (OrionMenuDestination.codex, 'FIELD MANUAL', 'CODEX'),
    ]) {
      await tester.pumpWidget(buildShell(destination: destination));
      expect(find.text(kicker), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      final titleRect = tester.getRect(find.text(title));
      final medalsRect = tester.getRect(find.text('4/15'));
      expect(titleRect.right, lessThanOrEqualTo(medalsRect.left));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the map title reads MAP but speaks Patrol Map', (tester) async {
    await tester.pumpWidget(
      buildShell(destination: OrionMenuDestination.sectors),
    );

    // The compact title shows 'MAP'; its Semantics label keeps the full
    // destination name, matching the tab's spoken copy.
    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('PATROL MAP'), findsNothing);
    final spoken = tester.widget<Semantics>(
      find.ancestor(
        of: find.text('MAP'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == 'Patrol Map',
        ),
      ),
    );
    expect(spoken.properties.label, 'Patrol Map');
  });

  testWidgets('active camp tab uses the camp accent', (tester) async {
    await tester.pumpWidget(buildShell(destination: OrionMenuDestination.camp));
    final icon = tester.widget<Icon>(
      find.descendant(
        of: findOrionTooltip('Camp'),
        matching: find.byIcon(Icons.groups_rounded),
      ),
    );
    expect(icon.color, OrionUiTheme.dark.systemViolet);
  });

  testWidgets('active flare tab uses the flare accent', (tester) async {
    await tester.pumpWidget(
      buildShell(destination: OrionMenuDestination.flare),
    );
    final icon = tester.widget<Icon>(
      find.descendant(
        of: findOrionTooltip('Flare'),
        matching: find.byIcon(Icons.local_fire_department_rounded),
      ),
    );
    expect(icon.color, OrionUiTheme.dark.warningOrange);
  });

  testWidgets('top bar carries the medal chip and the Settings gear', (
    tester,
  ) async {
    var settingsTaps = 0;
    await tester.pumpWidget(
      buildShell(
        medalEarned: 4,
        medalTotal: 15,
        onOpenSettings: () => settingsTaps += 1,
      ),
    );

    expect(find.text('4/15'), findsOneWidget);
    expect(find.bySemanticsLabel('4 of 15 campaign medals'), findsOneWidget);
    expect(find.bySemanticsLabel('7 research points'), findsNothing);

    await tester.tap(findOrionTooltip('Settings'));
    expect(settingsTaps, 1);
  });

  testWidgets('top bar carries the committed Scrip chip on every '
      'destination', (tester) async {
    for (final destination in OrionMenuDestination.values) {
      await tester.pumpWidget(
        buildShell(destination: destination, scrip: 1240),
      );

      expect(
        find.bySemanticsLabel('1,240 Scrip'),
        findsOneWidget,
        reason: 'scrip chip on $destination',
      );
      expect(find.text('1,240'), findsOneWidget);
    }
  });

  testWidgets('the Settings gear keeps a 48x48 interaction region that fires '
      'from its edges', (tester) async {
    var settingsTaps = 0;
    await tester.pumpWidget(
      buildShell(onOpenSettings: () => settingsTaps += 1),
    );

    final inkWell = find.descendant(
      of: findOrionTooltip('Settings'),
      matching: find.byType(InkWell),
    );
    final rect = tester.getRect(inkWell);
    expect(rect.width >= 48 && rect.height >= 48, isTrue, reason: '$rect');

    await tester.tapAt(Offset(rect.right - 1, rect.center.dy));
    await tester.tapAt(Offset(rect.left + 1, rect.center.dy));
    await tester.tapAt(Offset(rect.center.dx, rect.top + 1));
    await tester.tapAt(Offset(rect.right - 5, rect.bottom - 5));
    expect(settingsTaps, 4);
  });

  testWidgets('the disabled Settings gear does not fire from its edges', (
    tester,
  ) async {
    var settingsTaps = 0;
    await tester.pumpWidget(
      buildShell(
        settingsEnabled: false,
        onOpenSettings: () => settingsTaps += 1,
      ),
    );

    final rect = tester.getRect(
      find.descendant(
        of: findOrionTooltip('Settings'),
        matching: find.byType(InkWell),
      ),
    );
    await tester.tapAt(Offset(rect.right - 1, rect.center.dy));
    await tester.tapAt(Offset(rect.center.dx, rect.bottom - 1));
    expect(settingsTaps, 0);
  });

  testWidgets('the Settings gear stays in bounds at 360x640 without crowding '
      'the chips', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildShell());

    expect(tester.takeException(), isNull);
    final rect = tester.getRect(
      find.descendant(
        of: findOrionTooltip('Settings'),
        matching: find.byType(InkWell),
      ),
    );
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(360));
    final chip = tester.getRect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == '4 of 15 campaign medals',
      ),
    );
    expect(
      rect.left,
      greaterThanOrEqualTo(chip.right),
      reason: 'the 48dp region overlaps the medal chip at $rect vs $chip',
    );
  });

  testWidgets('bottom tabs report every destination and mark the active one', (
    tester,
  ) async {
    final selected = <OrionMenuDestination>[];
    await tester.pumpWidget(
      buildShell(
        destination: OrionMenuDestination.sectors,
        onDestinationSelected: selected.add,
      ),
    );

    for (final tab in const ['Patrol Map', 'Camp', 'Flare', 'Codex']) {
      expect(findOrionTooltip(tab), findsOneWidget);
    }

    // The approved tab order is Map / Camp / Flare / Codex left to right.
    var previousLeft = -1.0;
    for (final tab in const ['Patrol Map', 'Camp', 'Flare', 'Codex']) {
      final left = tester.getRect(findOrionTooltip(tab)).left;
      expect(left, greaterThan(previousLeft), reason: 'tab $tab order');
      previousLeft = left;
    }

    await tester.tap(findOrionTooltip('Codex'));
    await tester.tap(findOrionTooltip('Flare'));
    await tester.tap(findOrionTooltip('Camp'));
    await tester.tap(findOrionTooltip('Patrol Map'));
    expect(selected, [
      OrionMenuDestination.codex,
      OrionMenuDestination.flare,
      OrionMenuDestination.camp,
      OrionMenuDestination.sectors,
    ]);

    expect(
      tester
          .widget<Semantics>(
            find.ancestor(
              of: findOrionTooltip('Patrol Map'),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Semantics && widget.properties.selected != null,
              ),
            ),
          )
          .properties
          .selected,
      isTrue,
    );
  });

  testWidgets('navigationEnabled false leaves the tabs inert', (tester) async {
    final selected = <OrionMenuDestination>[];
    var settingsTaps = 0;
    await tester.pumpWidget(
      buildShell(
        navigationEnabled: false,
        onDestinationSelected: selected.add,
        onOpenSettings: () => settingsTaps += 1,
      ),
    );

    for (final tab in const ['Patrol Map', 'Camp', 'Flare', 'Codex']) {
      await tester.tap(findOrionTooltip(tab));
      final semantics = tester.widget<Semantics>(
        find.ancestor(
          of: findOrionTooltip(tab),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.selected != null,
          ),
        ),
      );
      expect(semantics.properties.enabled, isFalse);
    }
    expect(selected, isEmpty);

    await tester.tap(findOrionTooltip('Settings'));
    expect(settingsTaps, 1);
  });

  testWidgets('the map tab speaks the full Patrol Map destination', (
    tester,
  ) async {
    await tester.pumpWidget(buildShell(destination: OrionMenuDestination.camp));

    // The compact tab reads 'Map'; its Tooltip and Semantics carry the
    // full destination name used by every return action, so spoken and
    // hover copy cannot drift from the visible destination titles.
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Patrol Map'), findsNothing);
    expect(findOrionTooltip('Patrol Map'), findsOneWidget);
    final semantics = tester
        .widget<Semantics>(
          find.ancestor(
            of: findOrionTooltip('Patrol Map'),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.label != null,
            ),
          ),
        )
        .properties;
    expect(semantics.label, 'Patrol Map');
    // The other tabs keep label == tooltip == visible text.
    expect(findOrionTooltip('Camp'), findsOneWidget);
    expect(findOrionTooltip('Flare'), findsOneWidget);
    expect(findOrionTooltip('Codex'), findsOneWidget);
  });

  testWidgets('settingsEnabled false disables only the gear', (tester) async {
    final selected = <OrionMenuDestination>[];
    var settingsTaps = 0;
    await tester.pumpWidget(
      buildShell(
        settingsEnabled: false,
        onDestinationSelected: selected.add,
        onOpenSettings: () => settingsTaps += 1,
      ),
    );

    await tester.tap(findOrionTooltip('Settings'));
    expect(settingsTaps, 0);

    await tester.tap(findOrionTooltip('Codex'));
    expect(selected, [OrionMenuDestination.codex]);
  });

  testWidgets('four tabs and both resource chips stay in bounds at '
      '320x568', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      buildShell(destination: OrionMenuDestination.flare, scrip: 1240),
    );

    expect(tester.takeException(), isNull);
    for (final tab in const ['Patrol Map', 'Camp', 'Flare', 'Codex']) {
      final rect = tester.getRect(findOrionTooltip(tab));
      expect(rect.left, greaterThanOrEqualTo(0), reason: 'tab $tab');
      expect(rect.right, lessThanOrEqualTo(320), reason: 'tab $tab');
    }
    for (final label in ['4 of 15 campaign medals', '1,240 Scrip']) {
      final chip = find.bySemanticsLabel(label);
      expect(chip, findsOneWidget, reason: label);
      final rect = tester.getRect(chip);
      expect(rect.left, greaterThanOrEqualTo(0), reason: label);
      expect(rect.right, lessThanOrEqualTo(320), reason: label);
    }
  });

  testWidgets('embedded Camp renders the starter profile through the lazy '
      'grid', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The page always embeds Camp in the shell, so the standalone header —
    // including the recruited-count chip — never renders in the app; the
    // roster state is carried by each card's semantics instead.
    await tester.pumpWidget(
      buildShell(
        destination: OrionMenuDestination.camp,
        child: const CampView(
          ownedLevels: CampaignSave.starterOwnedLevels,
          squad: CampaignSave.starterSquad,
          scrip: 0,
          embeddedInMenuShell: true,
        ),
      ),
    );

    expect(find.text('CAMP'), findsOneWidget);
    expect(find.bySemanticsLabel('2 of 12 characters recruited'), findsNothing);
    // Card labels merge with their inner text in the semantics tree, so
    // match the authored label as the leading run of the node's label.
    expect(
      find.bySemanticsLabel('Locked character, rank S, not recruited'),
      findsNWidgets(2),
    );
    expect(find.bySemanticsLabel(RegExp('Hikari')), findsNothing);

    // Haruto and Mio close the roster order; on a compact screen their
    // cards only exist once the grid builds them lazily. The shell's tab
    // bar is itself a Scrollable, so scroll the grid's own Scrollable.
    final scrollable = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('camp-card-haruto')),
      250,
      scrollable: scrollable,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('camp-card-mio')),
      250,
      scrollable: scrollable,
    );

    expect(
      find.bySemanticsLabel(RegExp('^Haruto, rank E, level 1, squad member')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('^Mio, rank E, level 1, squad member')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('camp-card-squad-haruto')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('camp-card-squad-mio')), findsOneWidget);
    expect(find.text('Lv 1'), findsNWidgets(2));
  });

  testWidgets('landscape side insets reach the embedded destination view', (
    tester,
  ) async {
    EdgeInsets? bodyPadding;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          padding: EdgeInsets.only(left: 40, right: 20, top: 24),
          viewPadding: EdgeInsets.only(left: 40, right: 20, top: 24),
        ),
        child: buildShell(
          child: Builder(
            builder: (context) {
              bodyPadding = MediaQuery.paddingOf(context);
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    expect(bodyPadding, isNotNull);
    expect(bodyPadding!.left, 40);
    expect(bodyPadding!.right, 20);
  });

  testWidgets('the shared breadcrumb line renders between chrome and child', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildShell(
        feedback: 'Saving campaign progress…',
        child: const ColoredBox(
          key: ValueKey('shell-child'),
          color: Colors.black,
        ),
      ),
    );

    expect(find.text('Saving campaign progress…'), findsOneWidget);
    final feedbackRect = tester.getRect(find.text('Saving campaign progress…'));
    final gearRect = tester.getRect(findOrionTooltip('Settings'));
    final tabRect = tester.getRect(findOrionTooltip('Patrol Map'));
    final childRect = tester.getRect(find.byKey(const ValueKey('shell-child')));

    expect(feedbackRect.top, greaterThanOrEqualTo(gearRect.bottom));
    expect(childRect.top, greaterThanOrEqualTo(feedbackRect.bottom));
    expect(tabRect.top, greaterThanOrEqualTo(childRect.bottom));
  });

  testWidgets('keyboard open keeps the top safe-area inset for the child', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          padding: EdgeInsets.only(top: 44, bottom: 34),
          viewPadding: EdgeInsets.only(top: 44, bottom: 34),
          viewInsets: EdgeInsets.only(bottom: 260),
        ),
        child: buildShell(
          feedback: 'Saving campaign progress…',
          child: const ColoredBox(
            key: ValueKey('shell-child'),
            color: Colors.black,
          ),
        ),
      ),
    );

    expect(findOrionTooltip('Settings'), findsNothing);
    final feedbackRect = tester.getRect(find.text('Saving campaign progress…'));
    final childRect = tester.getRect(find.byKey(const ValueKey('shell-child')));
    expect(feedbackRect.top, greaterThanOrEqualTo(44));
    expect(childRect.top, greaterThanOrEqualTo(feedbackRect.bottom));
  });

  testWidgets('showTopBar false keeps the inset spacer, feedback line and '
      'tab bar without the top chrome', (tester) async {
    EdgeInsets? childPadding;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          padding: EdgeInsets.only(top: 24, bottom: 34),
          viewPadding: EdgeInsets.only(top: 24, bottom: 34),
        ),
        child: buildShell(
          showTopBar: false,
          scrip: 1240,
          feedback: 'Saving campaign progress…',
          child: Builder(
            builder: (context) {
              childPadding = MediaQuery.paddingOf(context);
              return const ColoredBox(
                key: ValueKey('shell-child'),
                color: Colors.black,
              );
            },
          ),
        ),
      ),
    );

    expect(findOrionTooltip('Settings'), findsNothing);
    expect(find.text('4/15'), findsNothing);
    expect(find.bySemanticsLabel('4 of 15 campaign medals'), findsNothing);
    expect(find.text('1,240'), findsNothing);

    final feedbackRect = tester.getRect(find.text('Saving campaign progress…'));
    final childRect = tester.getRect(find.byKey(const ValueKey('shell-child')));
    expect(feedbackRect.top, greaterThanOrEqualTo(24));
    expect(childRect.top, greaterThanOrEqualTo(feedbackRect.bottom));
    expect(childPadding!.top, 0);

    for (final tab in const ['Patrol Map', 'Camp', 'Flare', 'Codex']) {
      expect(findOrionTooltip(tab), findsOneWidget);
    }
  });

  testWidgets('top bar fits a 7+ digit Scrip chip at 320px and 1.3x text scale '
      'without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 568),
          textScaler: TextScaler.linear(1.3),
        ),
        child: buildShell(
          destination: OrionMenuDestination.sectors,
          medalEarned: 24,
          medalTotal: 24,
          scrip: 12345678,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('12,345,678'), findsOneWidget);
    expect(find.bySemanticsLabel('12,345,678 Scrip'), findsOneWidget);
    final chipRect = tester.getRect(find.bySemanticsLabel('12,345,678 Scrip'));
    final gearRect = tester.getRect(findOrionTooltip('Settings'));
    expect(chipRect.right, lessThanOrEqualTo(gearRect.left));
    expect(gearRect.right, lessThanOrEqualTo(320));
  });
}
