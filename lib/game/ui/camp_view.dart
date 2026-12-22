import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../models/game_models.dart';
import '../util/format.dart';
import 'character_detail_parts.dart';
import 'character_preview.dart';
import 'orion_atlas_sprite.dart';
import 'orion_menu_shell.dart';
import 'orion_primary_button.dart';
import 'orion_scroll_view.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

/// Camp roster destination (HPA-922) reached from the bottom navigation —
/// the character counterpart of the removed R&D lab, reusing its bay
/// backdrop until HPA-926 ships final Last Hearth art.
///
/// Artboard 10: a toolbar with the recruited count and a squad filter toggle
/// above a fixed three-column grid of every [Character] in roster order —
/// owned cards lead with face art, rank plate, squad marker, short name and
/// level while locked cards read as silhouettes; tapping a locked tile
/// explains recruitment in a dialog. Tapping an owned card opens the
/// character sheet (artboard 11) in place: a shell-chrome header, the
/// animated preview, the shared identity/stat/signature parts, and the
/// pinned gain row and Level Up purchase action (HPA-923 task 4, HPA-999).
class CampView extends StatefulWidget {
  const CampView({
    super.key,
    required this.ownedLevels,
    required this.squad,
    required this.scrip,
    this.isSavingProgress = false,
    this.onLevelUp,
    this.onSheetChanged,
    this.onBack,
    this.embeddedInMenuShell = false,
  });

  /// Owned characters mapped to their persistent level; absent entries are
  /// shown as locked.
  final Map<Character, int> ownedLevels;

  /// The saved squad roster — members carry the SQUAD marker.
  final List<Character> squad;

  /// The committed Scrip wallet — the sheet's balance chip and the Level
  /// Up affordability gate both read it.
  final int scrip;

  /// True while a campaign write — save or reset — is in flight: the
  /// Level Up action is single-flight, so the sheet holds its busy state
  /// until the page clears the flag.
  final bool isSavingProgress;

  /// Asks the owner to buy one persistent level for the character whose
  /// sheet is open, carrying the level this build displayed so the page can
  /// reject a request whose price went stale under a just-committed write;
  /// the game page routes it through the committed save queue. Null
  /// renders the action disabled (previews, read-only hosts).
  final void Function(Character character, int displayedLevel)? onLevelUp;

  /// Reports the member whose sheet is open, or null on the roster. Called
  /// from the selection handlers that change [_sheet], never from build or
  /// dispose.
  final ValueChanged<Character?>? onSheetChanged;

  final VoidCallback? onBack;
  final bool embeddedInMenuShell;

  @override
  State<CampView> createState() => _CampViewState();
}

class _CampViewState extends State<CampView> {
  /// The character whose sheet is open — null returns to the roster grid.
  Character? _sheet;

  /// Whether the roster shows only owned squad members. Not persisted;
  /// remounting Camp resets it.
  bool _squadOnly = false;

  void _setSheet(Character? sheet) {
    setState(() => _sheet = sheet);
    widget.onSheetChanged?.call(sheet);
  }

  void _toggleSquadOnly() => setState(() => _squadOnly = !_squadOnly);

  void _showLockedDialog() {
    showDialog<void>(
      context: context,
      builder: (context) {
        final uiTheme = OrionUiTheme.of(context);
        final l10n = context.l10n;
        return AlertDialog(
          scrollable: true,
          title: OrionTitle(
            l10n.campNotRecruited,
            size: 18,
            color: uiTheme.textPrimary,
          ),
          content: Text(
            l10n.campLockedBody,
            style: OrionTypography.prose(
              context,
              size: 11,
              color: uiTheme.textMuted,
            ),
          ),
          actions: const [CloseButton()],
        );
      },
    );
  }

  void _showProfileDialog(Character character) {
    showDialog<void>(
      context: context,
      builder: (context) {
        final uiTheme = OrionUiTheme.of(context);
        final l10n = context.l10n;
        final media = MediaQuery.of(context);
        final portraitHeight = media.size.height * 0.46;
        final availableWidth = math.max(0.0, media.size.width - 80 - 48);
        final portraitWidth = math.min(
          portraitHeight * 1024 / 1536,
          availableWidth,
        );
        final cacheWidth = math.max(
          1,
          (portraitWidth * media.devicePixelRatio).round(),
        );
        return AlertDialog(
          key: const ValueKey('camp-profile-dialog'),
          scrollable: true,
          title: OrionTitle(
            character.fullName(l10n),
            size: 18,
            color: uiTheme.textPrimary,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              OrionAtlasSprite(
                key: const ValueKey('camp-profile-portrait'),
                art: OrionArt.characterPortrait(character),
                size: Size(portraitWidth, portraitWidth * 1536 / 1024),
                cacheWidth: cacheWidth,
              ),
              const SizedBox(height: 12),
              Text(
                character.bio(l10n),
                style: OrionTypography.prose(
                  context,
                  size: 11,
                  color: uiTheme.textMuted,
                ),
              ),
            ],
          ),
          actions: const [CloseButton()],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final sheet = _sheet;
    // A sheet can only be open for an owned member — guard against the roster
    // shrinking underneath an open sheet.
    final sheetLevel = sheet == null ? null : widget.ownedLevels[sheet];
    final sheetOpen = sheet != null && sheetLevel != null;
    return PopScope(
      canPop: !sheetOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && mounted) {
          _setSheet(null);
        }
      },
      child: Material(
        color: uiTheme.voidBlack,
        child: Stack(
          children: [
            const Positioned.fill(child: _CampBackdrop()),
            SafeArea(
              child: sheetOpen
                  ? _buildSheet(sheet, sheetLevel)
                  : _buildRoster(uiTheme),
            ),
          ],
        ),
      ),
    );
  }

  /// Owned members visible under the current filter, in roster order — the
  /// set the detail's previous/next arrows cycle through.
  List<Character> _visibleOwnedMembers() => [
    for (final character in Character.values)
      if (widget.ownedLevels.containsKey(character) &&
          (!_squadOnly || widget.squad.contains(character)))
        character,
  ];

  Widget _buildSheet(Character sheet, int sheetLevel) {
    final visible = _visibleOwnedMembers();
    final index = visible.indexOf(sheet);
    final canCycle = visible.length > 1 && index >= 0;
    final previous = canCycle ? visible[(index - 1) % visible.length] : null;
    final next = canCycle ? visible[(index + 1) % visible.length] : null;
    final levelUp = widget.onLevelUp;
    return _CharacterSheet(
      character: sheet,
      level: sheetLevel,
      scrip: widget.scrip,
      levelUpBusy: widget.isSavingProgress,
      onLevelUp: levelUp == null ? null : () => levelUp(sheet, sheetLevel),
      onBack: () => _setSheet(null),
      onProfile: () => _showProfileDialog(sheet),
      onPrevious: previous == null ? null : () => _setSheet(previous),
      onNext: next == null ? null : () => _setSheet(next),
    );
  }

  double _measuredRosterTileHeight({
    required BuildContext measurementContext,
    required List<Character> roster,
    required double tileWidth,
    required double baseTileHeight,
    required OrionUiTheme uiTheme,
  }) {
    final l10n = measurementContext.l10n;
    final scaler = MediaQuery.textScalerOf(measurementContext);
    final textDirection = Directionality.of(measurementContext);
    final defaultStyle = DefaultTextStyle.of(measurementContext).style;
    Size measure(String text, TextStyle style) => _measureSingleLineText(
      text,
      style,
      defaultStyle: defaultStyle,
      textScaler: scaler,
      textDirection: textDirection,
    );

    var rankHeight = 22.0;
    for (final character in roster) {
      final rankSize = measure(
        character.rank.label,
        OrionTypography.microLabel(
          size: 11,
          color: character.rank.orionColor(uiTheme),
        ),
      );
      rankHeight = math.max(rankHeight, rankSize.height);
    }

    var captionHeight = 0.0;
    final nameStyle = OrionTypography.readout(
      size: 13,
      color: uiTheme.textPrimary,
    );
    final levelStyle = OrionTypography.microLabel(
      size: 10,
      color: uiTheme.creditGold,
    );
    const gap = 4.0;
    for (final character in roster) {
      final level = widget.ownedLevels[character];
      if (level == null) continue;
      final nameSize = measure(character.displayName(l10n), nameStyle);
      final levelSize = measure('Lv $level', levelStyle);
      final stacked = nameSize.width + gap + levelSize.width > tileWidth - 16;
      final contentHeight = stacked
          ? nameSize.height + 2 + levelSize.height
          : math.max(nameSize.height, levelSize.height);
      captionHeight = math.max(captionHeight, contentHeight + 12);
    }
    if (captionHeight == 0) {
      return baseTileHeight;
    }
    return math.max(baseTileHeight, 6 + rankHeight + 4 + captionHeight);
  }

  Widget _buildRoster(OrionUiTheme uiTheme) {
    final l10n = context.l10n;
    final roster = [
      ..._visibleOwnedMembers(),
      if (!_squadOnly)
        for (final character in Character.values)
          if (!widget.ownedLevels.containsKey(character)) character,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embeddedInMenuShell)
          Padding(
            padding: EdgeInsets.fromLTRB(
              widget.onBack == null ? 12 : 4,
              4,
              12,
              0,
            ),
            child: Row(
              children: [
                if (widget.onBack != null)
                  IconButton(
                    tooltip: l10n.commonBack,
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.menuKickerCamp,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: MediaQuery.textScalerOf(
                          context,
                        ).clamp(maxScaleFactor: 1.3),
                        style: OrionTypography.microLabel(
                          size: 10,
                          color: uiTheme.systemViolet,
                        ),
                      ),
                      OrionTitle(
                        l10n.commonCamp,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        color: uiTheme.textPrimary,
                      ),
                    ],
                  ),
                ),
                OrionResourceChip(
                  icon: Icons.groups_rounded,
                  iconColor: uiTheme.systemViolet,
                  count:
                      '${widget.ownedLevels.length}/${Character.values.length}',
                  semanticsLabel: l10n.campRecruitedChipSemantics(
                    widget.ownedLevels.length,
                    Character.values.length,
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: SizedBox(
            key: const ValueKey('camp-roster-toolbar'),
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.groups_rounded,
                        size: 18,
                        color: uiTheme.creditGold,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.campRecruitedCount(
                            widget.ownedLevels.length,
                            Character.values.length,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OrionTypography.readout(
                            size: 12,
                            color: uiTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Semantics(
                      key: const ValueKey('camp-squad-filter'),
                      button: true,
                      toggled: _squadOnly,
                      label: l10n.campSquadFilterLabel,
                      value: l10n.campSquadCount(
                        widget.squad.length,
                        GameBalance.squadMaxSize,
                      ),
                      onTap: _toggleSquadOnly,
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: _toggleSquadOnly,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: _squadOnly
                                  ? uiTheme.orionTileRankPlate
                                  : null,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _squadOnly
                                    ? uiTheme.creditGold
                                    : orionCardEdge,
                                width: 1.3,
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.filter_list_rounded,
                                    size: 16,
                                    color: uiTheme.creditGold,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    l10n.campSquadCount(
                                      widget.squad.length,
                                      GameBalance.squadMaxSize,
                                    ),
                                    maxLines: 1,
                                    style: OrionTypography.microLabel(
                                      size: 12,
                                      color: _squadOnly
                                          ? uiTheme.creditGold
                                          : uiTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const inset = 14.0;
              const gap = 10.0;
              const columns = 3;
              const aspectRatio = 0.79;
              final gridWidth = math.max(0.0, constraints.maxWidth - inset * 2);
              final tileWidth = math.max(
                0.0,
                (gridWidth - gap * (columns - 1)) / columns,
              );
              final baseTileHeight = tileWidth / aspectRatio;
              final tileHeight = tileWidth == 0
                  ? baseTileHeight
                  : _measuredRosterTileHeight(
                      measurementContext: context,
                      roster: roster,
                      tileWidth: tileWidth,
                      baseTileHeight: baseTileHeight,
                      uiTheme: uiTheme,
                    );
              final faceCacheWidth = math.max(
                1,
                (math.max(tileWidth, tileHeight) *
                        MediaQuery.devicePixelRatioOf(context))
                    .round(),
              );
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(inset, 10, inset, 18),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  childAspectRatio: tileWidth == 0
                      ? aspectRatio
                      : tileWidth / tileHeight,
                ),
                itemCount: roster.length,
                itemBuilder: (context, index) {
                  final character = roster[index];
                  final level = widget.ownedLevels[character];
                  return _CharacterCard(
                    character: character,
                    level: level,
                    inSquad: widget.squad.contains(character),
                    faceCacheWidth: faceCacheWidth,
                    onTap: level == null
                        ? _showLockedDialog
                        : () => _setSheet(character),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

Size _measureSingleLineText(
  String text,
  TextStyle style, {
  required TextStyle defaultStyle,
  required TextScaler textScaler,
  required TextDirection textDirection,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: defaultStyle.merge(style)),
    textDirection: textDirection,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
  final size = painter.size;
  painter.dispose();
  return size;
}

/// One roster tile (HPA-999): bevelled face-art card with a rank-colour
/// edge, rank chip, squad marker, and bottom name + level row over a scrim.
/// Locked cards show the muted face silhouette, a centred lock and the rank
/// chip without a name; tapping them opens the not-recruited dialog.
class _CharacterCard extends StatelessWidget {
  const _CharacterCard({
    required this.character,
    required this.level,
    required this.inSquad,
    required this.faceCacheWidth,
    required this.onTap,
  });

  final Character character;
  final int? level;
  final bool inSquad;
  final int faceCacheWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final owned = level != null;
    final rankColor = character.rank.orionColor(uiTheme);
    final bevel = BeveledRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    final face = OrionAtlasSprite(
      art: OrionArt.characterFace(character),
      cacheWidth: faceCacheWidth,
      fit: BoxFit.cover,
      alignment: Alignment(2 * characterFaceFocusX(character) - 1, -0.2),
    );
    final name = character.displayName(l10n);
    final label = !owned
        ? l10n.campCardLockedSemantics(character.rank.label)
        : inSquad
        ? l10n.campCardSquadSemantics(name, character.rank.label, level!)
        : l10n.campCardSemantics(name, character.rank.label, level!);
    return Semantics(
      label: label,
      button: true,
      onTap: onTap,
      excludeSemantics: true,
      child: DecoratedBox(
        key: ValueKey('camp-card-${character.name}'),
        decoration: ShapeDecoration(color: uiTheme.sheetBlack, shape: bevel),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: bevel),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (owned)
                    face
                  else
                    Opacity(
                      opacity: 0.55,
                      child: ColorFiltered(
                        colorFilter: orionLockedPortraitFilter,
                        child: face,
                      ),
                    ),
                  if (!owned)
                    Center(
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 30,
                        color: uiTheme.textMuted,
                      ),
                    ),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 22,
                        minHeight: 22,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: ShapeDecoration(
                        color: uiTheme.orionTileRankPlate,
                        shape: BeveledRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          character.rank.label,
                          style: OrionTypography.microLabel(
                            size: 11,
                            color: rankColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (owned && inSquad)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        key: ValueKey('camp-card-squad-${character.name}'),
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: ShapeDecoration(
                          color: uiTheme.orionSquadMarker,
                          shape: BeveledRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Icon(
                          Icons.groups_rounded,
                          size: 14,
                          color: uiTheme.voidBlack,
                        ),
                      ),
                    ),
                  if (owned)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              uiTheme.voidBlack.withValues(alpha: 0.95),
                              uiTheme.voidBlack,
                            ],
                          ),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final levelText = 'Lv $level';
                            final nameStyle = OrionTypography.readout(
                              size: 13,
                              color: uiTheme.textPrimary,
                            );
                            final levelStyle = OrionTypography.microLabel(
                              size: 10,
                              color: uiTheme.creditGold,
                            );
                            final nameWidget = Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: nameStyle,
                            );
                            final levelWidget = Text(
                              levelText,
                              maxLines: 1,
                              style: levelStyle,
                            );
                            final scaler = MediaQuery.textScalerOf(context);
                            final textDirection = Directionality.of(context);
                            final defaultStyle = DefaultTextStyle.of(
                              context,
                            ).style;
                            Size measure(String text, TextStyle style) =>
                                _measureSingleLineText(
                                  text,
                                  style,
                                  defaultStyle: defaultStyle,
                                  textScaler: scaler,
                                  textDirection: textDirection,
                                );

                            final nameWidth = measure(name, nameStyle).width;
                            final levelWidth = measure(
                              levelText,
                              levelStyle,
                            ).width;
                            const gap = 4.0;
                            final stacked =
                                nameWidth + gap + levelWidth >
                                constraints.maxWidth - 16;
                            if (stacked) {
                              return Padding(
                                padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    nameWidget,
                                    const SizedBox(height: 2),
                                    levelWidget,
                                  ],
                                ),
                              );
                            }
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                              child: Row(
                                children: [
                                  Expanded(child: nameWidget),
                                  const SizedBox(width: gap),
                                  levelWidget,
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: BeveledRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(color: rankColor, width: 1.3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The character sheet (artboard 11): a shell-chrome header, the animated
/// preview and shared identity/stat/signature parts in the scroll region,
/// and the pinned gain row plus the single Level Up purchase action.
/// Mutation lives in `CampaignSave.withLevelUp`; the sheet only previews,
/// gates and fires [onLevelUp].
class _CharacterSheet extends StatelessWidget {
  const _CharacterSheet({
    required this.character,
    required this.level,
    required this.scrip,
    required this.levelUpBusy,
    required this.onLevelUp,
    required this.onBack,
    required this.onProfile,
    required this.onPrevious,
    required this.onNext,
  });

  final Character character;
  final int level;

  /// The committed Scrip balance — shown in the header chip and compared
  /// against the next-level cost.
  final int scrip;

  /// True while the page's save queue holds an in-flight write; the
  /// purchase action stays single-flight.
  final bool levelUpBusy;

  /// Fires the level purchase for [character]; null disables the action.
  final VoidCallback? onLevelUp;

  final VoidCallback onBack;
  final VoidCallback onProfile;

  /// Cycles to the previous/next visible owned member; null hides the arrow.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final compact = MediaQuery.sizeOf(context).height < 740;
    final gap = compact ? 8.0 : 12.0;
    final stats = GameBalance.towerStats(character.style, level: 1)
        .scaleDamageChannels(
          GameBalance.characterScalingFactor(character.rank, level),
        );
    // The next-level preview rides the exact scaling path the purchase
    // produces: [levelUpCost] returns null at the cap, so `nextStats` and
    // the action's price retire together.
    final cost = GameBalance.levelUpCost(level);
    final nextStats = cost == null
        ? null
        : GameBalance.towerStats(character.style, level: 1).scaleDamageChannels(
            GameBalance.characterScalingFactor(character.rank, level + 1),
          );
    // The action is reachable only when the committed wallet covers the
    // price and a write isn't already in flight; `levelUpBusy` holds the
    // button in its loading state so a second press can't enqueue.
    final canBuy =
        onLevelUp != null && cost != null && scrip >= cost && !levelUpBusy;
    final gate = switch (cost) {
      null => _LevelUpGate.maxLevel,
      final price when scrip < price => _LevelUpGate.needsScrip,
      // An affordable press that is in flight must say so in text — the
      // button's loading spinner alone never announced the pending write.
      _ when levelUpBusy => _LevelUpGate.saving,
      _ => null,
    };
    final buttonLabel = switch (gate) {
      null => l10n.campLevelUp,
      _LevelUpGate.maxLevel => l10n.campMaxLevelReached,
      _LevelUpGate.needsScrip => l10n.commonNeedsScrip(grouped(cost!)),
      _LevelUpGate.saving => l10n.commonSaving,
    };
    final (primaryMetric, primaryValue) = characterPrimaryStat(stats);
    final nextPrimaryValue = nextStats == null
        ? null
        : characterPrimaryStat(nextStats).$2;
    final statLabel = characterPrimaryStatLabel(l10n, primaryMetric);
    final currentText = characterPrimaryStatValue(
      l10n,
      primaryMetric,
      primaryValue,
    );
    final nextText = nextPrimaryValue == null
        ? null
        : characterPrimaryStatValue(l10n, primaryMetric, nextPrimaryValue);

    return KeyedSubtree(
      key: const ValueKey('character-sheet'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetHeader(scrip: scrip, onBack: onBack, onProfile: onProfile),
          Expanded(
            child: DecoratedBox(
              key: const ValueKey('camp-sheet-info-panel'),
              decoration: const BoxDecoration(gradient: orionCampInfoFill),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: OrionScrollView(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          CharacterPreview(
                            character: character,
                            accent: uiTheme.creditGold,
                            onPrevious: onPrevious,
                            onNext: onNext,
                          ),
                          SizedBox(height: gap),
                          CharacterIdentityHeader(character: character),
                          SizedBox(height: gap),
                          CharacterStatStrip(
                            character: character,
                            stats: stats,
                            valueColor: uiTheme.textPrimary,
                          ),
                          SizedBox(height: gap),
                          CharacterSignatureTile(character: character),
                        ],
                      ),
                    ),
                  ),
                  // Pinned purchase strip (artboard 11): the next-level gain
                  // and the gold action stay reachable at any scroll position
                  // and text scale.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _LevelGainRow(
                          level: level,
                          nextLevel: cost == null ? null : level + 1,
                          statLabel: statLabel,
                          currentText: currentText,
                          nextText: nextText,
                        ),
                        const SizedBox(height: 8),
                        OrionPrimaryButton(
                          key: const ValueKey('level-up-button'),
                          label: buttonLabel,
                          icon: Icons.keyboard_double_arrow_up_rounded,
                          cost: gate == null ? cost : null,
                          semanticsLabel: gate == null
                              ? l10n.campLevelUpCost(grouped(cost!))
                              : null,
                          onPressed: canBuy ? onLevelUp : null,
                          loading: gate == _LevelUpGate.saving,
                          liveRegion: gate == _LevelUpGate.saving,
                          bevelled: true,
                          height: compact ? 48 : 54,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Detail header in the shell chrome plate style: Back, the Camp title, the
/// committed Scrip chip and the Profile dialog action.
class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.scrip,
    required this.onBack,
    required this.onProfile,
  });

  final int scrip;
  final VoidCallback onBack;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final textScaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 1.15);
    return Container(
      key: const ValueKey('camp-detail-header'),
      decoration: const BoxDecoration(
        gradient: orionChromePlate,
        border: Border(bottom: BorderSide(color: orionPanelEdge)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.commonBack,
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_rounded, color: uiTheme.textPrimary),
          ),
          Expanded(
            child: OrionTitle(
              l10n.commonCamp,
              size: 15,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: textScaler,
              color: uiTheme.textPrimary,
            ),
          ),
          OrionResourceChip(
            icon: Icons.payments_rounded,
            iconColor: uiTheme.creditGold,
            count: grouped(scrip),
            semanticsLabel: l10n.commonScripSemantics(grouped(scrip)),
          ),
          IconButton(
            tooltip: l10n.campProfileButton,
            onPressed: onProfile,
            icon: Icon(Icons.person_outline_rounded, color: uiTheme.textMuted),
          ),
        ],
      ),
    );
  }
}

/// The pinned next-level gain row: `Lv 8 → 9 │ Damage 35.1 → 36.4`, or
/// `Lv 40 / 40` at the cap. Separate widgets keep the numbers language-neutral
/// while the stat label stays one whole ARB string; the whole row is one
/// merged semantics node.
class _LevelGainRow extends StatelessWidget {
  const _LevelGainRow({
    required this.level,
    required this.nextLevel,
    required this.statLabel,
    required this.currentText,
    required this.nextText,
  });

  final int level;
  final int? nextLevel;
  final String statLabel;
  final String currentText;
  final String? nextText;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final hasGain = nextLevel != null && nextText != null;
    final semanticsLabel = hasGain
        ? l10n.campLevelGainSemantics(
            '$level',
            '$nextLevel',
            statLabel,
            currentText,
            nextText!,
          )
        : l10n.campMaxLevelReached;
    final labelStyle = OrionTypography.microLabel(
      size: 11,
      color: uiTheme.textMuted,
    );
    final valueStyle = OrionTypography.readout(
      size: 13,
      color: uiTheme.textPrimary,
    );
    final nextStyle = OrionTypography.readout(
      size: 13,
      color: uiTheme.naniteGreen,
    );
    Widget arrow() =>
        Icon(Icons.arrow_forward_rounded, size: 15, color: uiTheme.textMuted);
    final levelGroup = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Lv', style: labelStyle),
        const SizedBox(width: 4),
        Text('$level', style: valueStyle),
        if (hasGain) ...[
          const SizedBox(width: 5),
          arrow(),
          const SizedBox(width: 5),
          Text('$nextLevel', style: nextStyle),
        ] else ...[
          const SizedBox(width: 4),
          Text('/', style: labelStyle),
          const SizedBox(width: 4),
          Text('${GameBalance.characterMaxLevel}', style: valueStyle),
        ],
      ],
    );
    final statGroup = hasGain
        ? Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 5,
            runSpacing: 4,
            children: [
              Text(statLabel, style: labelStyle),
              Text(currentText, style: valueStyle),
              arrow(),
              Text(nextText!, style: nextStyle),
            ],
          )
        : null;
    return Semantics(
      key: const ValueKey('camp-gain-row'),
      container: true,
      excludeSemantics: true,
      label: semanticsLabel,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          levelGroup,
          if (statGroup != null) ...[
            Container(width: 1, height: 14, color: orionCardEdge),
            statGroup,
          ],
        ],
      ),
    );
  }
}

/// Why the Level Up action is gated, when it is. Chosen from the numbers, so
/// the wording follows this rather than the displayed text.
enum _LevelUpGate { maxLevel, needsScrip, saving }

/// The former R&D bay backdrop (artboard 1g) is intentionally reused as the
/// Camp backdrop until HPA-926 ships final Last Hearth art.
class _CampBackdrop extends StatelessWidget {
  const _CampBackdrop();

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: uiTheme.voidBlack),
        FittedBox(
          key: const ValueKey('camp-backdrop-art'),
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: OrionAtlasSprite(
            art: OrionArt.scene(OrionSceneArt.camp),
            size: OrionArt.campBackdropSize,
          ),
        ),
        const DecoratedBox(
          key: ValueKey('camp-scrim'),
          decoration: BoxDecoration(gradient: orionCampScrim),
        ),
      ],
    );
  }
}
