import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../l10n/tower_text.dart';
import '../models/game_models.dart';
import '../util/format.dart';
import 'character_detail_parts.dart';
import 'character_preview.dart';
import 'orion_atlas_sprite.dart';
import 'orion_menu_shell.dart';
import 'orion_primary_button.dart';
import 'orion_scroll_view.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'tower_stat_scale.dart';

/// Camp roster destination (HPA-922) reached from the bottom navigation —
/// the character counterpart of the removed R&D lab, reusing its bay
/// backdrop until HPA-926 ships final art.
///
/// Task-6 view (artboard 10): a toolbar with the recruited count and a squad
/// filter toggle above a fixed three-column grid of every [Character] in
/// roster order — owned cards lead with face art, rank plate, squad marker,
/// short name and level while locked cards read as silhouettes; tapping a
/// locked tile explains recruitment in a dialog. Tapping an owned card opens
/// the character sheet (artboard 11) in place; the sheet carries the
/// committed Scrip wallet, a next-level stat preview and the single Level Up
/// purchase action (HPA-923 task 4).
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
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.campNotRecruited),
        content: Text(l10n.campLockedBody),
        actions: const [CloseButton()],
      ),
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

  Widget _buildSheet(Character sheet, int sheetLevel) {
    final owned = [
      for (final character in Character.values)
        if (widget.ownedLevels.containsKey(character)) character,
    ];
    final index = owned.indexOf(sheet);
    final previous = owned.length > 1
        ? owned[(index - 1) % owned.length]
        : null;
    final next = owned.length > 1 ? owned[(index + 1) % owned.length] : null;
    final levelUp = widget.onLevelUp;
    return _CharacterSheet(
      character: sheet,
      level: sheetLevel,
      scrip: widget.scrip,
      levelUpBusy: widget.isSavingProgress,
      onLevelUp: levelUp == null ? null : () => levelUp(sheet, sheetLevel),
      onBack: () => _setSheet(null),
      onPrevious: previous == null ? null : () => _setSheet(previous),
      onNext: next == null ? null : () => _setSheet(next),
    );
  }

  Widget _buildRoster(OrionUiTheme uiTheme) {
    final l10n = context.l10n;
    final roster = [
      for (final character in Character.values)
        if (widget.ownedLevels.containsKey(character) &&
            (!_squadOnly || widget.squad.contains(character)))
          character,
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.groups_rounded,
                          size: 18,
                          color: uiTheme.systemViolet,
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
                        onTap: _toggleSquadOnly,
                        excludeSemantics: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _toggleSquadOnly,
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
                                    color: _squadOnly
                                        ? uiTheme.creditGold
                                        : uiTheme.textMuted,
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
                ],
              ),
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
              final tileHeight = tileWidth / aspectRatio;
              final faceCacheWidth = math.max(
                1,
                (math.max(tileWidth, tileHeight) *
                        MediaQuery.devicePixelRatioOf(context))
                    .round(),
              );
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(inset, 10, inset, 18),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  childAspectRatio: aspectRatio,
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
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OrionTypography.readout(
                                    size: 13,
                                    color: uiTheme.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Lv $level',
                                maxLines: 1,
                                style: OrionTypography.microLabel(
                                  size: 10,
                                  color: uiTheme.creditGold,
                                ),
                              ),
                            ],
                          ),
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

/// The character sheet (artboard 11): portrait hero, rank + full name +
/// role, persistent level against the 40-level cap, the fixed signature
/// panel, bio, and combat stat bars derived from the shared balance/stat
/// scale — plus the committed Scrip balance, a next-level preview on the
/// scaling channels and the single Level Up purchase action (HPA-923
/// task 4). Mutation lives in `CampaignSave.withLevelUp`; the sheet only
/// previews, gates and fires [onLevelUp].
class _CharacterSheet extends StatelessWidget {
  const _CharacterSheet({
    required this.character,
    required this.level,
    required this.scrip,
    required this.levelUpBusy,
    required this.onLevelUp,
    required this.onBack,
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

  /// Cycles to the previous/next owned member; null hides the arrow.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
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
    final scale = TowerStatScale.forType(character.style);
    final rankColor = character.rank.orionColor(uiTheme);
    final levelFill = (level / GameBalance.characterMaxLevel).clamp(0.0, 1.0);
    // The action is reachable only when the committed wallet covers the
    // price and a write isn't already in flight; `levelUpBusy` holds the
    // button in its loading state so a second press can't enqueue.
    final canBuy =
        onLevelUp != null && cost != null && scrip >= cost && !levelUpBusy;
    final l10n = context.l10n;
    final gate = switch (cost) {
      null => _LevelUpGate.maxLevel,
      final price when scrip < price => _LevelUpGate.needsScrip,
      // An affordable press that is in flight must say so in text — the
      // button's loading spinner alone never announced the pending write.
      _ when levelUpBusy => _LevelUpGate.saving,
      _ => null,
    };
    final String? disabledReason = switch (gate) {
      null => null,
      _LevelUpGate.maxLevel => l10n.campMaxLevelReached,
      _LevelUpGate.needsScrip => l10n.commonNeedsScrip(grouped(cost!)),
      _LevelUpGate.saving => l10n.commonSaving,
    };

    return KeyedSubtree(
      key: const ValueKey('character-sheet'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: l10n.commonBack,
                  onPressed: onBack,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    l10n.campSheetTitle,
                    textAlign: TextAlign.right,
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
                ),
                const SizedBox(width: 8),
                // The committed wallet — same chip the menu shell uses for
                // medals, reading the aggregate the page publishes.
                OrionResourceChip(
                  icon: Icons.payments_rounded,
                  iconColor: uiTheme.creditGold,
                  count: grouped(scrip),
                  semanticsLabel: l10n.commonScripSemantics(grouped(scrip)),
                ),
              ],
            ),
          ),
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: rankColor.withValues(alpha: .18),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: rankColor.withValues(alpha: .7),
                              width: 1.4,
                            ),
                          ),
                          child: Text(
                            character.rank.label,
                            style: OrionTypography.readout(
                              size: 15,
                              color: rankColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OrionTitle(
                                character.fullName(context.l10n),
                                size: 17,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                color: uiTheme.textPrimary,
                              ),
                              Text(
                                character.role(context.l10n),
                                maxLines: 2,
                                style: OrionTypography.prose(
                                  context,
                                  size: 10,
                                  color: uiTheme.systemCyan,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        'LV $level / ${GameBalance.characterMaxLevel}',
                        style: OrionTypography.readout(
                          size: 12,
                          color: uiTheme.creditGold,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 6,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: orionPipEmpty,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: levelFill,
                                heightFactor: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: uiTheme.creditGold,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Drone members deal no direct damage; their power shows in
                  // the drone-damage row below, so a zero row would only
                  // read as a useless member.
                  if (stats.damage > 0)
                    _SheetStatBar(
                      statKey: 'DAMAGE',
                      label: l10n.inspectorStatDamage.toUpperCase(),
                      value: number(stats.damage),
                      next: _levelNext(stats.damage, nextStats?.damage, number),
                      fill: scale.damageFill(stats),
                      barFill: orionBarDamage,
                    ),
                  _SheetStatBar(
                    statKey: 'FIRE',
                    label: l10n.inspectorStatFire.toUpperCase(),
                    value: l10n.inspectorValueSeconds(
                      cadence(stats.fireInterval),
                    ),
                    fill: scale.fireFill(stats),
                    barFill: orionBarFire,
                  ),
                  _SheetStatBar(
                    statKey: 'RANGE',
                    label: l10n.inspectorStatRange.toUpperCase(),
                    value: number(stats.range),
                    fill: scale.rangeFill(stats),
                    barFill: orionBarRange,
                  ),
                  if (scale.secondaryMetric case final metric?)
                    _SheetStatBar(
                      statKey: _sheetSecondaryKey(metric),
                      label: _sheetSecondaryLabel(l10n, metric),
                      value: _sheetSecondaryValue(
                        l10n,
                        metric,
                        metric.valueOf(stats),
                      ),
                      next: _levelNext(
                        metric.valueOf(stats),
                        nextStats == null ? null : metric.valueOf(nextStats),
                        (value) => _sheetSecondaryValue(l10n, metric, value),
                      ),
                      fill: scale.secondaryFill(stats) ?? 0,
                      barFill: orionBarSecondary,
                    ),
                  const SizedBox(height: 14),
                  OrionSurface(
                    role: OrionSurfaceRole.card,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Builder(
                          builder: (context) {
                            final heading = Text(
                              l10n.campSignatureSkill,
                              style: OrionTypography.microLabel(
                                size: 10,
                                color: uiTheme.systemViolet,
                              ),
                            );
                            final chip = DecoratedBox(
                              decoration: BoxDecoration(
                                color: uiTheme.systemViolet.withValues(
                                  alpha: .18,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: uiTheme.systemViolet.withValues(
                                    alpha: .7,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                child: Text(
                                  l10n.campBattleTier3,
                                  maxLines: 1,
                                  style: OrionTypography.microLabel(
                                    size: 10,
                                    color: uiTheme.systemViolet,
                                  ),
                                ),
                              ),
                            );
                            if (MediaQuery.textScalerOf(context).scale(1) >
                                1.5) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  heading,
                                  const SizedBox(height: 4),
                                  chip,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: heading),
                                chip,
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          character.signatureName(context.l10n),
                          style: OrionTypography.readout(
                            size: 14,
                            color: uiTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          character.signature.role(context.l10n),
                          style: OrionTypography.prose(
                            context,
                            size: 10,
                            color: uiTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    character.bio(context.l10n),
                    style: OrionTypography.prose(
                      context,
                      size: 11,
                      color: uiTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Pinned purchase strip (artboard 11): the price rides on the
          // button label; a readable reason sits above it whenever the
          // action is gated, and the loading state keeps presses
          // single-flight.
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (disabledReason != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      // A pending write is an in-flight debit, not static
                      // copy — announce its arrival while focus sits on the
                      // now-disabled button.
                      liveRegion: gate == _LevelUpGate.saving,
                      child: Text(
                        disabledReason,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: OrionTypography.prose(
                          context,
                          size: 10,
                          // A pending write is progress, not a problem —
                          // only the unaffordable reason takes warning
                          // colour.
                          color: cost == null || gate == _LevelUpGate.saving
                              ? uiTheme.textMuted
                              : uiTheme.warningOrange,
                        ),
                      ),
                    ),
                  ),
                OrionPrimaryButton(
                  key: const ValueKey('level-up-button'),
                  label: cost == null
                      ? l10n.campLevelUp
                      : l10n.campLevelUpCost(grouped(cost)),
                  icon: Icons.upgrade_rounded,
                  onPressed: canBuy ? onLevelUp : null,
                  loading: levelUpBusy && cost != null && scrip >= cost,
                  height: 52,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Why the Level Up action is gated, when it is. Chosen from the numbers, so
/// the wording and the colour both follow this rather than the displayed text.
enum _LevelUpGate { maxLevel, needsScrip, saving }

/// The next-level value for one channel as a '→ N' readout paired with
/// the row's current value; null when the channel doesn't scale with
/// persistent level (fire cadence, range, pierce/chain/slow/splash all
/// ride at style base) or when there is no next level.
String? _levelNext(
  double current,
  double? next,
  String Function(double) format,
) {
  if (next == null || next <= current) return null;
  return '→ ${format(next)}';
}

/// One combat stat row on the sheet, mirroring the Codex/inspector bars so a
/// character's numbers read on the same scale as its deployed tower.
class _SheetStatBar extends StatelessWidget {
  const _SheetStatBar({
    required this.statKey,
    required this.label,
    required this.value,
    this.next,
    required this.fill,
    required this.barFill,
  });

  /// Stable English id used only to key the row's widgets (tests find them
  /// by it); [label] is the localized text.
  final String statKey;
  final String label;
  final String value;

  /// The level+1 value ('→ 94') rendered under the current [value] — the
  /// before→after pair the sheet previews; only channels the persistent
  /// level factor scales carry one.
  final String? next;
  final double fill;
  final Gradient barFill;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final labelWidget = Text(
      label,
      style: OrionTypography.microLabel(size: 10, color: uiTheme.textMuted),
    );
    final valueWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          textAlign: TextAlign.end,
          style: OrionTypography.readout(size: 12, color: uiTheme.textPrimary),
        ),
        if (next case final next?)
          Text(
            next,
            key: ValueKey('sheet-stat-next-$statKey'),
            textAlign: TextAlign.end,
            maxLines: 1,
            style: OrionTypography.microLabel(
              size: 10,
              color: uiTheme.naniteGreen,
            ),
          ),
      ],
    );
    final bar = SizedBox(
      height: 8,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: orionPipEmpty,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            key: ValueKey('sheet-stat-fill-$statKey'),
            widthFactor: fill,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: barFill,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.5) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: labelWidget),
                const SizedBox(width: 8),
                valueWidget,
              ],
            ),
            const SizedBox(height: 4),
            bar,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 78, child: labelWidget),
          Expanded(child: bar),
          const SizedBox(width: 10),
          // 56 keeps the common single-value column aligned; the box may
          // grow so a longer '→ 11.8/s' readout at intermediate a11y
          // scales is never truncated under the 1.5x stacked threshold.
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56),
            child: valueWidget,
          ),
        ],
      ),
    );
  }
}

String _sheetSecondaryKey(TowerSecondaryMetric metric) => switch (metric) {
  TowerSecondaryMetric.chainCount => 'CHAIN',
  TowerSecondaryMetric.pierceCount => 'PIERCE',
  TowerSecondaryMetric.slowDuration => 'SLOW',
  TowerSecondaryMetric.splashRadius => 'SPLASH',
  TowerSecondaryMetric.corrosionDamagePerSecond => 'CORROSION',
  TowerSecondaryMetric.droneDamage => 'DRONE DMG',
};

String _sheetSecondaryLabel(
  AppLocalizations l10n,
  TowerSecondaryMetric metric,
) => switch (metric) {
  TowerSecondaryMetric.chainCount => l10n.inspectorStatChain,
  TowerSecondaryMetric.pierceCount => l10n.inspectorStatPierce,
  TowerSecondaryMetric.slowDuration => l10n.inspectorStatSlow,
  TowerSecondaryMetric.splashRadius => l10n.inspectorStatSplash,
  TowerSecondaryMetric.corrosionDamagePerSecond => l10n.inspectorStatCorrosion,
  TowerSecondaryMetric.droneDamage => l10n.inspectorStatDroneDamage,
}.toUpperCase();

/// The metric readout for the sheet — current and next values share it so
/// the before→after pair always carries the same units.
String _sheetSecondaryValue(
  AppLocalizations l10n,
  TowerSecondaryMetric metric,
  double rawValue,
) {
  final value = number(rawValue);
  return switch (metric) {
    TowerSecondaryMetric.slowDuration => l10n.inspectorValueSeconds(value),
    TowerSecondaryMetric.chainCount ||
    TowerSecondaryMetric.pierceCount ||
    TowerSecondaryMetric.splashRadius => value,
    TowerSecondaryMetric.corrosionDamagePerSecond =>
      l10n.inspectorValuePerSecond(value),
    TowerSecondaryMetric.droneDamage => value,
  };
}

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
