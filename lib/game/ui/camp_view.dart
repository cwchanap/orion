import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../l10n/tower_text.dart';
import '../models/game_models.dart';
import '../util/format.dart';
import 'orion_atlas_sprite.dart';
import 'orion_menu_shell.dart';
import 'orion_primary_button.dart';
import 'orion_scroll_view.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'tower_stat_scale.dart';

/// Width of [data] laid out in [style] under the ambient text scaler. The
/// badge strip and the roster grid use it so SQUAD-tag placement follows
/// real font metrics at every text scale instead of a hard-coded width.
double _measureLabel(BuildContext context, String data, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: data, style: style),
    maxLines: 1,
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// Camp roster destination (HPA-922) reached from the bottom navigation —
/// the character counterpart of the removed R&D lab, reusing its bay
/// backdrop until HPA-926 ships final art.
///
/// Task-6 view (artboard 10): all twelve [Character] entries in roster order
/// as portrait cards — owned cards show rank, level and the SQUAD tag while
/// locked cards read as silhouettes. Tapping an owned card opens the
/// character sheet (artboard 11) in place; the sheet carries the committed
/// Scrip wallet, a next-level stat preview and the single Level Up
/// purchase action (HPA-923 task 4).
class CampView extends StatefulWidget {
  const CampView({
    super.key,
    required this.ownedLevels,
    required this.squad,
    required this.scrip,
    this.isSavingProgress = false,
    this.onLevelUp,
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

  final VoidCallback? onBack;
  final bool embeddedInMenuShell;

  @override
  State<CampView> createState() => _CampViewState();
}

class _CampViewState extends State<CampView> {
  /// The character whose sheet is open — null returns to the roster grid.
  Character? _sheet;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final sheet = _sheet;
    // A sheet can only be open for an owned member — guard against the roster
    // shrinking underneath an open sheet.
    final sheetLevel = sheet == null ? null : widget.ownedLevels[sheet];
    final sheetOpen = sheet != null && sheetLevel != null;
    final levelUp = widget.onLevelUp;
    return PopScope(
      canPop: !sheetOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && mounted) {
          setState(() => _sheet = null);
        }
      },
      child: Material(
        color: uiTheme.voidBlack,
        child: Stack(
          children: [
            const Positioned.fill(child: _CampBackdrop()),
            SafeArea(
              child: sheetOpen
                  ? _CharacterSheet(
                      character: sheet,
                      level: sheetLevel,
                      scrip: widget.scrip,
                      levelUpBusy: widget.isSavingProgress,
                      onLevelUp: levelUp == null
                          ? null
                          : () => levelUp(sheet, sheetLevel),
                      onBack: () => setState(() => _sheet = null),
                    )
                  : _buildRoster(uiTheme),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoster(OrionUiTheme uiTheme) {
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
                    tooltip: context.l10n.commonBack,
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.menuKickerCamp,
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
                        context.l10n.commonCamp,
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
                  semanticsLabel: context.l10n.campRecruitedChipSemantics(
                    widget.ownedLevels.length,
                    Character.values.length,
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.campRecruitedCount(
                    widget.ownedLevels.length,
                    Character.values.length,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OrionTypography.microLabel(
                    size: 10,
                    color: uiTheme.textMuted,
                  ),
                ),
              ),
              Text(
                context.l10n.campSquadCount(
                  widget.squad.length,
                  GameBalance.squadMaxSize,
                ),
                maxLines: 1,
                style: OrionTypography.microLabel(
                  size: 10,
                  color: uiTheme.systemViolet,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Three columns at the 390 product width, matching artboard 10
              // — but only while a card can still host the SQUAD pill. Under
              // large text the pill can outgrow a ~91px card, so the grid
              // drops columns (e.g. two at 320 with 2x text) rather than
              // shrinking accessible text or clipping the tag.
              final pillWidth =
                  _measureLabel(
                    context,
                    context.l10n.campSquadTag,
                    OrionTypography.microLabel(
                      size: 10,
                      color: uiTheme.systemViolet,
                    ),
                  ) +
                  10;
              final crossAxis = math.max(0.0, constraints.maxWidth - 28);
              final relaxed = math.max(1, (crossAxis / 128).ceil());
              final columns = ((crossAxis + 10) / (pillWidth + 24))
                  .floor()
                  .clamp(1, relaxed);
              final tileWidth = (crossAxis - (columns - 1) * 10) / columns;
              final portraitCacheWidth = math.max(
                1,
                (tileWidth * MediaQuery.devicePixelRatioOf(context)).round(),
              );
              // Recruited members first, in roster order, then the locked
              // silhouettes: a new player's few members should not sit
              // below a screen of "???" cards.
              final roster = [
                for (final character in Character.values)
                  if (widget.ownedLevels.containsKey(character)) character,
                for (final character in Character.values)
                  if (!widget.ownedLevels.containsKey(character)) character,
              ];
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.68,
                ),
                itemCount: roster.length,
                itemBuilder: (context, index) {
                  final character = roster[index];
                  final level = widget.ownedLevels[character];
                  return _CharacterCard(
                    character: character,
                    level: level,
                    inSquad: widget.squad.contains(character),
                    portraitCacheWidth: portraitCacheWidth,
                    onTap: level == null
                        ? null
                        : () => setState(() => _sheet = character),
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

/// One roster card (artboard 10): portrait art under a bottom scrim, rank
/// badge top-left, SQUAD tag top-right for drafted members, and name + level
/// (or ??? + NOT RECRUITED) pinned to the bottom. Owned cards are tappable
/// and open the character sheet.
class _CharacterCard extends StatelessWidget {
  const _CharacterCard({
    required this.character,
    required this.level,
    required this.inSquad,
    required this.portraitCacheWidth,
    required this.onTap,
  });

  final Character character;
  final int? level;
  final bool inSquad;
  final int portraitCacheWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final owned = level != null;
    final rankColor = character.rank.orionColor(uiTheme);
    final nameLine = Text(
      owned ? character.displayName(context.l10n) : '???',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: OrionTypography.readout(
        size: 13,
        // Light ink for locked cards too: textMuted cannot reach WCAG
        // 4.5:1 over the brightest portrait pixels even on the card scrim.
        color: uiTheme.textPrimary,
      ),
    );
    final levelLine = Text(
      owned ? 'Lv $level' : context.l10n.campNotRecruited,
      maxLines: 2,
      style: OrionTypography.microLabel(
        size: 10,
        color: owned ? uiTheme.creditGold : uiTheme.textMuted,
      ),
    );
    return Semantics(
      label: !owned
          ? context.l10n.campCardLockedSemantics(character.rank.label)
          : inSquad
          ? context.l10n.campCardSquadSemantics(
              character.displayName(context.l10n),
              character.rank.label,
              level!,
            )
          : context.l10n.campCardSemantics(
              character.displayName(context.l10n),
              character.rank.label,
              level!,
            ),
      button: owned,
      onTap: onTap,
      excludeSemantics: true,
      child: OrionSurface(
        key: ValueKey('camp-card-${character.name}'),
        role: OrionSurfaceRole.card,
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Locked members read as muted silhouettes: the shared
              // filter keeps the art's luminance so shapes stay
              // discernible — srcIn instead flattened these opaque
              // portraits into an invisible black slab. The lock dimming
              // belongs to the art only: badges and copy render at full
              // strength (under a card-level opacity even the best
              // chip/letter pair compresses below WCAG 4.5:1).
              Positioned.fill(
                child: Opacity(
                  opacity: owned ? 1 : 0.55,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: owned
                        ? OrionAtlasSprite(
                            art: OrionArt.characterPortrait(character),
                            cacheWidth: portraitCacheWidth,
                          )
                        : ColorFiltered(
                            colorFilter: orionLockedPortraitFilter,
                            child: OrionAtlasSprite(
                              art: OrionArt.characterPortrait(character),
                              cacheWidth: portraitCacheWidth,
                            ),
                          ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 54,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(12),
                      ),
                      // Near-opaque over the whole band: the wrapped
                      // NOT RECRUITED copy rides high enough to reach
                      // the top of the band, over the brightest
                      // portrait pixels — and micro labels are
                      // muted-only by the kit, so the base must carry
                      // the contrast.
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          uiTheme.voidBlack.withValues(alpha: 0.95),
                          uiTheme.voidBlack,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 6,
                left: 6,
                right: 6,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Rank badge grows with the ambient text scaler so the
                    // glyph stays painted at 2x instead of clipping inside
                    // a fixed 20px box.
                    final rankStyle = OrionTypography.microLabel(
                      size: 11,
                      // Solid rank chip like the approved reference;
                      // every rank color is light, so the dark letter
                      // clears WCAG 4.5:1 on any of them and any art.
                      color: uiTheme.voidBlack,
                    );
                    final rankBadge = Container(
                      constraints: const BoxConstraints(
                        minWidth: 20,
                        minHeight: 20,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: rankColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(character.rank.label, style: rankStyle),
                    );
                    if (!inSquad) {
                      return Row(children: [rankBadge]);
                    }
                    final squadStyle = OrionTypography.microLabel(
                      size: 10,
                      color: uiTheme.voidBlack,
                    );
                    final squadBadge = DecoratedBox(
                      decoration: BoxDecoration(
                        color: uiTheme.systemViolet,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        // Inherits the ambient text scaler: large-text
                        // users get a larger tag.
                        child: Text(
                          context.l10n.campSquadTag,
                          maxLines: 1,
                          style: squadStyle,
                        ),
                      ),
                    );
                    // Rank + pill sit side by side only while the row can
                    // hold both at their real measured widths; below that
                    // the pill drops to its own right-aligned row instead
                    // of clipping or ellipsizing.
                    final rankGlyphWidth = _measureLabel(
                      context,
                      character.rank.label,
                      rankStyle,
                    );
                    final rankWidth = rankGlyphWidth + 6 < 20
                        ? 20.0
                        : rankGlyphWidth + 6;
                    final pillWidth =
                        _measureLabel(
                          context,
                          context.l10n.campSquadTag,
                          squadStyle,
                        ) +
                        10;
                    if (constraints.maxWidth >= rankWidth + pillWidth + 4) {
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [rankBadge, squadBadge],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: rankBadge,
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: squadBadge,
                        ),
                      ],
                    );
                  },
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 7,
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [nameLine, levelLine],
                  ),
                ),
              ),
            ],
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
                  SizedBox(
                    height: 220,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          OrionAtlasSprite(
                            art: OrionArt.characterPortrait(character),
                            cacheWidth: math.max(
                              1,
                              (220 *
                                      (2 / 3) *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 90,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      uiTheme.voidBlack.withValues(alpha: 0),
                                      uiTheme.voidBlack.withValues(alpha: 0.85),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 10,
                            bottom: 10,
                            right: 10,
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                        ],
                      ),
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
