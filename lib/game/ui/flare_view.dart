import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../models/game_models.dart';
import '../rules/flare_rules.dart';
import '../util/format.dart';
import 'character_detail_parts.dart';
import 'orion_atlas_sprite.dart';
import 'orion_primary_button.dart';
import 'orion_scroll_view.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';

/// Signal-flare recruitment destination (HPA-996): the fire screen leads
/// with the three-portrait fan, then the rank odds, what a duplicate pays
/// back, the first-ten guarantee while it holds, and two gold packs side
/// by side — everything before spending, on one screen.
///
/// The view is deliberately wallet-honest: pack affordability reads the
/// committed [scrip] only, never speculative refunds this batch might pay.
/// A fired pack's spinner lives in local state so the shared pending-save
/// flag keeps every purchase single-flight without leaking which pack went
/// first to the owner.
///
/// When [result] is set the same widget reveals the committed batch
/// (artboard 13): new-recruit hero cards, every draw tile in pull order
/// with its NEW/duplicate outcome and refund, the aggregate trade-in and
/// the resulting balance.
class FlareView extends StatefulWidget {
  const FlareView({
    super.key,
    required this.scrip,
    this.firstTenFlareEligible = false,
    this.result,
    this.isSavingProgress = false,
    this.onFire,
    this.onResultDone,
    this.onOpenRoster,
  });

  /// The committed Scrip wallet — pack affordability and the standalone
  /// balance chip read it verbatim.
  final int scrip;

  /// Whether the profile's first committed ten-pull still guarantees a new
  /// recruit (HPA-1284). The promise pill shows only while this is true and
  /// the fire screen is up; a full roster or a used guarantee hides it.
  /// Display only — `withFlareBatch` is the transaction authority.
  final bool firstTenFlareEligible;

  /// The committed batch to reveal; null renders the fire screen. The page
  /// only sets this after the flare write has persisted.
  final FlareBatch? result;

  /// True while a campaign write — save or reset — is in flight: both
  /// packs are single-flight, so they hold disabled (the fired one with a
  /// spinner) until the page clears the flag.
  final bool isSavingProgress;

  /// Asks the owner to buy a pack of 1 or 10 flares; the page routes it
  /// through the committed save queue and reports synchronously whether
  /// the purchase was accepted — false on every rejection path (another
  /// write already in flight, a committed batch awaiting reveal). Null
  /// renders both packs disabled (previews, read-only hosts).
  final bool Function(int)? onFire;

  /// Dismisses the result back to the fire screen (FIRE AGAIN).
  final VoidCallback? onResultDone;

  /// Dismisses the result and asks for the Camp roster (TO ROSTER).
  final VoidCallback? onOpenRoster;

  @override
  State<FlareView> createState() => _FlareViewState();
}

class _FlareViewState extends State<FlareView> {
  /// The pack size the player last fired — which button carries the
  /// spinner, the `SAVING…` line and the announcement while the save
  /// drains, and whose tap alone may start it. Cleared when the write
  /// resolves, so a later unrelated busy state cannot revive it.
  int? _firedCount;

  static const _rarenessOrder = [
    CharacterRank.s,
    CharacterRank.a,
    CharacterRank.b,
    CharacterRank.c,
    CharacterRank.d,
    CharacterRank.e,
  ];

  @override
  void didUpdateWidget(FlareView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The write drained or a result arrived — release the fired pack's
    // spinner claim so a later unrelated busy state cannot revive it.
    if (_firedCount != null &&
        (!widget.isSavingProgress || widget.result != null)) {
      _firedCount = null;
    }
  }

  void _fire(int count) {
    if (widget.onFire == null ||
        widget.isSavingProgress ||
        // A tap whose write the page has not acknowledged yet holds the
        // saving state: a second same-frame tap must not steal it.
        _firedCount != null) {
      return;
    }
    // Only an accepted purchase owns the claim: a tap the page rejects
    // (an unrelated write is already in flight) leaves the saving state
    // exactly as the spec draws it — both packs quiet, nothing announces.
    if (!widget.onFire!(count)) {
      return;
    }
    setState(() => _firedCount = count);
  }

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final result = widget.result;
    return Material(
      color: uiTheme.voidBlack,
      child: Stack(
        children: [
          const Positioned.fill(child: _FlareBackdrop()),
          SafeArea(
            child: Builder(
              builder: (context) {
                // A plain Builder under Material reads the settled ambient
                // with a tracked dependency. The LayoutBuilder further down
                // must not repeat the lookup: its layout-phase builder lands
                // on the pre-Material style, which under-measures heights
                // and CJK widths against what the content paints.
                final ambient = DefaultTextStyle.of(context);
                return result == null
                    ? _buildFireScreen(
                        uiTheme,
                        fitContext: context,
                        ambient: ambient,
                      )
                    : _buildResultScreen(uiTheme, result);
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- Fire screen ---------------------------------------------------------

  static const _fanMinHeight = 180.0;
  static const _packGap = 8.0;

  /// The packs' button side padding — the spec's 8 instead of the
  /// button's usual 12. The lower-section estimate measures the buttons'
  /// second lines through the same value, narrowed by the button's own
  /// scaled inset, so painting and measuring agree.
  static const _packSideInset = 8.0;

  /// The whole fire screen is one scroll region: fan, odds, guarantee and
  /// packs. The lower sections are fixed at a given text scale and
  /// compactness, so they are measured once here and the fan takes the
  /// height that is left — nothing inside the fan may use a LayoutBuilder,
  /// which Flutter cannot size by intrinsic height.
  Widget _buildFireScreen(
    OrionUiTheme uiTheme, {
    required BuildContext fitContext,
    required DefaultTextStyle ambient,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = MediaQuery.sizeOf(context).height < 740;
        // The scroll padding takes 14px on each side: measure — and stack
        // — against the row that is actually painted, not the viewport.
        final rowWidth = constraints.maxWidth - 28;
        final stacked = _packsMustStack(fitContext, rowWidth);
        final lowerHeight = _measureLowerSections(
          uiTheme,
          ambient: ambient,
          contentWidth: rowWidth,
          compact: compact,
          packsStacked: stacked,
        );
        final fanHeight = constraints.maxHeight.isFinite
            ? math.max(_fanMinHeight, constraints.maxHeight - lowerHeight)
            : _fanMinHeight;
        return OrionScrollView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PortraitFan(width: rowWidth, height: fanHeight),
              const SizedBox(height: 12),
              _buildRatesPanel(uiTheme, compact: compact),
              if (widget.firstTenFlareEligible) ...[
                const SizedBox(height: 8),
                _buildGuaranteeLine(uiTheme),
              ],
              const SizedBox(height: 8),
              _buildPacks(compact: compact, stacked: stacked),
            ],
          ),
        );
      },
    );
  }

  /// The lower sections' height at the live text scale: the odds panel,
  /// the guarantee line and the packs, plus the scroll padding and the
  /// gaps between sections. TextButton chrome is overestimated by a few
  /// pixels — a fan a hair short is invisible, a scroll at default text
  /// is not.
  double _measureLowerSections(
    OrionUiTheme uiTheme, {
    required DefaultTextStyle ambient,
    required double contentWidth,
    required bool compact,
    required bool packsStacked,
  }) {
    double textHeight(String text, TextStyle style, {double? maxWidth}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: ambient.style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        textHeightBehavior: ambient.textHeightBehavior,
      )..layout(maxWidth: maxWidth ?? double.infinity);
      // The render paragraph can paint a line a pixel taller than
      // TextPainter reports (a 10px prose line measures 13.0 and paints
      // 14.0), so every line carries a one-pixel rounding guard on top of
      // the ceil — the estimate must never land under the real layout.
      final height = painter.height.ceilToDouble() + 1;
      painter.dispose();
      return height;
    }

    // Odds panel: 10 top pad, chip above rate, divider, refund line, 10 pad.
    final chipHeight = math.max(
      22.0,
      textHeight('S', OrionTypography.microLabel(size: 11)),
    );
    // 20 is the panel's own padding, 3 the sheet border's extra inset.
    final oddsHeight =
        10 +
        1.5 +
        chipHeight +
        5 +
        textHeight(
          _rateLabel(CharacterRank.s),
          OrionTypography.readout(size: 12, color: uiTheme.textPrimary),
        ) +
        13 +
        textHeight(
          _refundLine(),
          OrionTypography.prose(
            context,
            size: compact ? 10 : 11,
            color: uiTheme.textMuted,
          ),
          maxWidth: contentWidth - 24 - 3,
        ) +
        1.5 +
        10;

    final guaranteeHeight = widget.firstTenFlareEligible
        ? math.max(
            16.0,
            textHeight(
              context.l10n.flareGuaranteeLine,
              OrionTypography.prose(
                context,
                size: 11,
                color: uiTheme.creditGold,
              ),
              // The line paints in the row beside the sparkle icon and
              // its gap — measure it there, or a wrapped line is counted
              // as one.
              maxWidth: contentWidth - 16 - 8,
            ),
          )
        : 0.0;

    // Side by side each button splits the row; stacked each takes the
    // whole row. Inner widths are the button's own scaled padding, so
    // lines are measured where they actually wrap.
    final buttonWidth = packsStacked
        ? contentWidth
        : (contentWidth - _packGap) / 2;
    final innerWidth =
        buttonWidth -
        2 *
            OrionPrimaryButton.scaledHorizontalInset(
              _packSideInset,
              MediaQuery.textScalerOf(context),
            );

    double packHeight(int count) {
      final nameHeight = textHeight(
        _packName(count),
        OrionTypography.microLabel(size: 13, color: uiTheme.textMuted),
        maxWidth: innerWidth,
      );
      final (subline, iconSlot) = _packSubline(count);
      final sublineHeight = textHeight(
        subline,
        OrionTypography.prose(context, size: 11, color: uiTheme.textMuted),
        maxWidth:
            innerWidth - (iconSlot ? OrionPrimaryButton.sublineIconSlot : 0),
      );
      // Label gap, the icon line's height, and TextButton's own vertical
      // chrome.
      return math.max(
        compact ? 65.0 : 78.0,
        nameHeight +
            4 +
            math.max(OrionPrimaryButton.sublineIconSize, sublineHeight) +
            16,
      );
    }

    final packsHeight = packsStacked
        ? packHeight(1) + _packGap + packHeight(FlareRules.guaranteedPackCount)
        : math.max(packHeight(1), packHeight(FlareRules.guaranteedPackCount));

    return 8 + 12 + oddsHeight + 8 + guaranteeHeight + 8 + packsHeight + 12;
  }

  /// The refund bounds, straight from the shared duplicate table.
  String _refundLine() {
    final refunds = GameBalance.flareDuplicateScripRefund.values;
    return context.l10n.flareRefundRange(
      grouped(refunds.reduce(math.min)),
      grouped(refunds.reduce(math.max)),
    );
  }

  String _packName(int count) => count == 1
      ? context.l10n.flareFireOneName
      : context.l10n.flareFirePackName;

  /// The second line a pack paints — its price when affordable, otherwise
  /// the disabled or saving reason — and whether a leading icon slot rides
  /// beside it: the Scrip icon, or the fired pack's spinner in its place.
  /// Painting and measuring must agree here, or the lower section
  /// estimate under-counts a wrapped line.
  (String, bool) _packSubline(int count) {
    final price = grouped(count * GameBalance.flareCost);
    // The pack that fired the save shows SAVING… (the spinner rides its
    // icon slot), and so does a write this screen did not start — both
    // packs, no spinner. A write another pack fired leaves this pack its
    // own line: the tapped pack alone shows SAVING… (spec §2).
    final saving =
        widget.isSavingProgress &&
        (_firedCount == null || _firedCount == count);
    if (saving) {
      return (context.l10n.commonSaving, _firedCount == count);
    }
    if (widget.scrip >= count * GameBalance.flareCost) {
      return (context.l10n.commonScripSemantics(price), true);
    }
    return (context.l10n.commonNeedsScrip(price), false);
  }

  /// The packs stack only when a pack's name or its price cannot fit half
  /// the row at the live text scale — a disabled reason never decides it,
  /// so crossing 1,000 Scrip cannot move the layout. [fitContext] is the
  /// settled ambient under Material: the State's own context resolves the
  /// pre-Material style, which measures CJK lines narrower than painted.
  bool _packsMustStack(BuildContext fitContext, double rowWidth) {
    final cellWidth =
        (rowWidth - _packGap) / 2 -
        2 *
            OrionPrimaryButton.scaledHorizontalInset(
              _packSideInset,
              MediaQuery.textScalerOf(fitContext),
            );
    for (final count in FlareRules.allowedPackCounts) {
      final fits = characterCellLinesFit(
        fitContext,
        [
          (_packName(count), OrionTypography.microLabel(size: 13), 0.0),
          (
            context.l10n.commonScripSemantics(
              grouped(count * GameBalance.flareCost),
            ),
            OrionTypography.prose(context, size: 11),
            OrionPrimaryButton.sublineIconSlot, // Scrip icon + gap
          ),
        ],
        cellWidth: cellWidth,
        padding: 0,
      );
      if (!fits) {
        return true;
      }
    }
    return false;
  }

  Widget _buildRatesPanel(OrionUiTheme uiTheme, {required bool compact}) {
    return OrionSurface(
      role: OrionSurfaceRole.sheet,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // One odds node over the six columns only — the refund line below
          // stays plain text.
          Semantics(
            label: context.l10n.flareRatesSemantics(
              _rarenessOrder
                  .map((rank) => '${rank.label} ${_rateLabel(rank)}')
                  .join(context.l10n.commonListSeparator),
            ),
            excludeSemantics: true,
            child: Row(
              children: [
                for (final rank in _rarenessOrder)
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CharacterRankChip(rank: rank, size: 22),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _rateLabel(rank),
                            maxLines: 1,
                            style: OrionTypography.readout(
                              size: 12,
                              color: uiTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Divider(
            height: 13,
            thickness: 1,
            color: uiTheme.textMuted.withValues(alpha: .3),
          ),
          Text(
            _refundLine(),
            textAlign: TextAlign.center,
            style: OrionTypography.prose(
              context,
              size: compact ? 10 : 11,
              color: uiTheme.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  /// Rank odds straight from the shared 10,000-basis-point table — '0.1%',
  /// '2%', '67.4%' — with whole percents trimmed.
  static String _rateLabel(CharacterRank rank) {
    final percent = GameBalance.flareRankWeights[rank]! / 100;
    return percent % 1 == 0 ? '${percent.toInt()}%' : '$percent%';
  }

  Widget _buildGuaranteeLine(OrionUiTheme uiTheme) {
    return Row(
      key: const ValueKey('flare-guarantee-line'),
      children: [
        Icon(Icons.auto_awesome, size: 16, color: uiTheme.creditGold),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            context.l10n.flareGuaranteeLine,
            style: OrionTypography.prose(
              context,
              size: 11,
              color: uiTheme.creditGold,
            ),
          ),
        ),
      ],
    );
  }

  /// Two equal gold bevelled packs — single at the full 100, the ten at
  /// 1,000 with no discount. An affordable pack shows its price on the
  /// second line; an unaffordable one its NEEDS… reason; while a save is
  /// in flight both read SAVING… and the fired one carries the spinner.
  Widget _buildPacks({required bool compact, required bool stacked}) {
    final packs = [
      for (final count in FlareRules.allowedPackCounts)
        _buildPack(count, compact: compact),
    ];
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, pack) in packs.indexed) ...[
            if (index > 0) const SizedBox(height: _packGap),
            pack,
          ],
        ],
      );
    }
    return Row(
      children: [
        for (final (index, pack) in packs.indexed) ...[
          if (index > 0) const SizedBox(width: _packGap),
          Expanded(child: pack),
        ],
      ],
    );
  }

  Widget _buildPack(int count, {required bool compact}) {
    final cost = count * GameBalance.flareCost;
    final busy = widget.isSavingProgress;
    final affordable = widget.scrip >= cost;
    final enabled = widget.onFire != null && !busy && affordable;
    final price = grouped(cost);
    final (subline, iconSlot) = _packSubline(count);
    return OrionPrimaryButton(
      key: ValueKey('flare-fire-$count'),
      label: _packName(count),
      onPressed: enabled ? () => _fire(count) : null,
      loading: busy && _firedCount == count,
      liveRegion: busy && _firedCount == count,
      variant: OrionButtonVariant.primary,
      bevelled: true,
      height: compact ? 65 : 78,
      horizontalPadding: _packSideInset,
      subline: subline,
      sublineScrip: iconSlot,
      semanticsLabel: affordable && !busy
          ? (count == 1
                ? context.l10n.flareFireOne(price)
                : context.l10n.flareFirePack(count, price))
          : context.l10n.flarePackStateSemantics(_packName(count), subline),
    );
  }

  // --- Result screen (artboard 13) ----------------------------------------

  Widget _buildResultScreen(OrionUiTheme uiTheme, FlareBatch batch) {
    final draws = batch.draws;
    final recruits = [
      for (final draw in draws)
        if (draw.isNew) draw,
    ];
    final duplicates = draws.length - recruits.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.flareFiredCount(draws.length),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.3),
                style: OrionTypography.microLabel(
                  size: 10,
                  color: uiTheme.warningOrange,
                ).copyWith(letterSpacing: 1.2),
              ),
              const SizedBox(height: 2),
              OrionTitle(
                context.l10n.flareNewRecruitsTitle(recruits.length),
                size: 24,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                color: uiTheme.textPrimary,
              ),
            ],
          ),
        ),
        Expanded(
          child: OrionScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (recruits.isNotEmpty) ...[
                  _buildHeroRow(uiTheme, recruits),
                  const SizedBox(height: 14),
                ],
                _buildDrawGrid(uiTheme, draws),
                const SizedBox(height: 14),
                _buildSummary(uiTheme, batch, duplicates),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              OrionPrimaryButton(
                key: const ValueKey('flare-again'),
                label: context.l10n.flareFireAgain,
                icon: Icons.replay_rounded,
                onPressed: widget.onResultDone,
                variant: OrionButtonVariant.secondary,
                height: 52,
              ),
              const SizedBox(height: 8),
              OrionPrimaryButton(
                key: const ValueKey('flare-to-roster'),
                label: context.l10n.flareToRoster,
                icon: Icons.groups_rounded,
                onPressed: widget.onOpenRoster,
                height: 52,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The new recruits get hero cards above the grid — up to the first three
  /// in pull order, matching the artboard's showcase row. The row gives up
  /// columns rather than shrinking type: each card must stay wide enough
  /// for its name and NEW RECRUIT line at the user's text scale.
  Widget _buildHeroRow(OrionUiTheme uiTheme, List<FlareDraw> recruits) {
    final shown = recruits.take(3).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(11) / 11;
        const gap = 10.0;
        final minCardWidth = 104 * textScale;
        final maxCardWidth = 150 * textScale;
        final columns = math
            .min(
              shown.length,
              ((constraints.maxWidth + gap) / (minCardWidth + gap)).floor(),
            )
            .clamp(1, 3);
        final cardWidth = math.min(
          (constraints.maxWidth - (columns - 1) * gap) / columns,
          maxCardWidth,
        );
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            // The width cap keeps the card at the box its decode was sized
            // for: an unconstrained AspectRatio would expand to the whole
            // Wrap width and paint a soft, full-row portrait.
            for (final draw in shown)
              SizedBox(
                width: cardWidth,
                child: AspectRatio(
                  aspectRatio: 0.7,
                  child: _PortraitCard(
                    key: ValueKey('flare-hero-${draw.character.name}'),
                    character: draw.character,
                    slotWidth: cardWidth,
                    slotHeight: cardWidth / 0.7,
                    semanticsLabel: context.l10n.flareDrawNewSemantics(
                      draw.character.fullName(context.l10n),
                      draw.rank.label,
                    ),
                    outcome: context.l10n.flareNewRecruit,
                    outcomeColor: uiTheme.naniteGreen,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Every draw in pull order: up to five across for the ten-pull grid,
  /// reflowing to fewer columns (or a single column at large text scales)
  /// so the wrapped outcome caption stays at its full font size. A lone
  /// pull keeps a centred card-sized tile.
  Widget _buildDrawGrid(OrionUiTheme uiTheme, List<FlareDraw> draws) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(11) / 11;
        if (draws.length == 1) {
          return Center(
            child: SizedBox(
              width: math.min(120 * textScale, constraints.maxWidth),
              child: AspectRatio(
                aspectRatio: 0.64,
                child: _DrawTile(draw: draws.single, index: 0),
              ),
            ),
          );
        }
        const gap = 8.0;
        // ~72px leaves room for a wrapped "+1,500 SCRIP" caption segment;
        // the floor scales with the user's text scale.
        final minTileWidth = 72 * textScale;
        final maxTileWidth = 130 * textScale;
        final columns = math
            .min(
              math.min(5, draws.length),
              ((constraints.maxWidth + gap) / (minTileWidth + gap)).floor(),
            )
            .clamp(1, 5);
        final tileWidth = math.min(
          (constraints.maxWidth - (columns - 1) * gap) / columns,
          maxTileWidth,
        );
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (index, draw) in draws.indexed)
              SizedBox(
                width: tileWidth,
                child: AspectRatio(
                  aspectRatio: 0.64,
                  child: _DrawTile(draw: draw, index: index),
                ),
              ),
          ],
        );
      },
    );
  }

  /// The gold-rimmed trade-in strip: how many duplicates converted, the
  /// aggregate refund, and the committed post-pack balance. When the strip
  /// is too narrow (or the text scale too large) for the side-by-side
  /// layout, the balance drops beneath the refund details instead of
  /// letting either block ellipsize.
  Widget _buildSummary(OrionUiTheme uiTheme, FlareBatch batch, int duplicates) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: uiTheme.hullBlack.withValues(alpha: .88),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: uiTheme.creditGold, width: 1.5),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // ~240px at 1x covers a wrapped caption, the "+N Scrip" refund
          // and the balance readout; anything less stacks vertically.
          final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
          final stacked = constraints.maxWidth < 240 * textScale;
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.flareDogTagsTraded(duplicates),
                maxLines: 2,
                softWrap: true,
                overflow: TextOverflow.ellipsis,
                style: OrionTypography.prose(
                  context,
                  size: 10,
                  color: uiTheme.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.payments_rounded,
                    size: 18,
                    color: uiTheme.creditGold,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      context.l10n.flareRefundTotal(
                        grouped(batch.totalScripRefund),
                      ),
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: OrionTypography.readout(
                        size: 17,
                        color: uiTheme.creditGold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
          final balance = Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.flareBalance,
                maxLines: 1,
                style: OrionTypography.microLabel(
                  size: 10,
                  color: uiTheme.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                grouped(widget.scrip),
                maxLines: 1,
                style: OrionTypography.readout(
                  size: 17,
                  color: uiTheme.textPrimary,
                ),
              ),
            ],
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [details, const SizedBox(height: 8), balance],
            );
          }
          return Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 12),
              balance,
            ],
          );
        },
      ),
    );
  }
}

/// One draw tile in the result grid: portrait, rank badge top-left and the
/// outcome label pinned underneath — NEW for a recruit, the rank's Scrip
/// refund for a duplicate.
class _DrawTile extends StatelessWidget {
  const _DrawTile({required this.draw, required this.index});

  final FlareDraw draw;
  final int index;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final rankColor = draw.rank.orionColor(uiTheme);
    final character = draw.character;
    return Semantics(
      label: draw.isNew
          ? context.l10n.flareDrawNewSemantics(
              character.displayName(context.l10n),
              character.rank.label,
            )
          : context.l10n.flareDrawDuplicateSemantics(
              character.displayName(context.l10n),
              character.rank.label,
              grouped(draw.scripRefund),
            ),
      child: ExcludeSemantics(
        child: Container(
          key: ValueKey('flare-draw-$index'),
          decoration: BoxDecoration(
            color: uiTheme.hullBlack,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: draw.isNew ? rankColor : orionPanelEdge,
              width: 1.5,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // A duplicate shows the member the player already owns in full
                // color; the muted border and the Scrip tag mark it as a
                // trade-in. A dark silhouette here read as a failed pull.
                Positioned.fill(
                  child: OrionAtlasSprite(
                    art: OrionArt.characterPortrait(character),
                    cacheWidth: 140,
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  // The scrim covers up to two caption lines so wrapped
                  // refunds keep their contrast at large text scales.
                  height:
                      34 * (MediaQuery.textScalerOf(context).scale(11) / 11),
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            uiTheme.voidBlack.withValues(alpha: 0),
                            uiTheme.voidBlack.withValues(alpha: .9),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  left: 4,
                  child: CharacterRankChip(rank: draw.rank, size: 16),
                ),
                Positioned(
                  left: 4,
                  right: 4,
                  bottom: 4,
                  child: Text(
                    draw.isNew
                        ? context.l10n.flareDrawNew
                        : context.l10n.flareDrawRefund(
                            grouped(draw.scripRefund),
                          ),
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: OrionTypography.microLabel(
                      size: 11,
                      color: draw.isNew
                          ? uiTheme.naniteGreen
                          : uiTheme.creditGold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The fire screen's three fixed splash picks: Hikari in front, Jin and
/// Akane behind, tilted outward and tucked under her card. The caller hands
/// the fan its exact box — nothing inside measures the layout, so the
/// scroll region above can size it without an intrinsic-height pass.
class _PortraitFan extends StatelessWidget {
  const _PortraitFan({required this.width, required this.height});

  final double width;
  final double height;

  // The front card takes 37% of the width and 83% of the fan height (at
  // most 390 high); the sides 31% and 69% (at most 340), tilted 6° outward
  // and tucked 5% of the width under the front card.
  static const _frontWidth = .37;
  static const _frontHeight = .83;
  static const _frontMaxHeight = 390.0;
  static const _sideWidth = .31;
  static const _sideHeight = .69;
  static const _sideMaxHeight = 340.0;
  static const _tuck = .05;
  static final double _tilt = 6 * math.pi / 180;

  @override
  Widget build(BuildContext context) {
    final frontWidth = width * _frontWidth;
    final frontHeight = math.min(height * _frontHeight, _frontMaxHeight);
    final sideWidth = width * _sideWidth;
    final sideHeight = math.min(height * _sideHeight, _sideMaxHeight);
    final tuck = width * _tuck;
    final frontLeft = (width - frontWidth) / 2;
    final jinLeft = math.max(0.0, frontLeft + tuck - sideWidth);
    final akaneLeft = math.min(
      width - sideWidth,
      frontLeft + frontWidth - tuck,
    );
    final jinOverlap = math.max(0.0, jinLeft + sideWidth - frontLeft);
    final akaneOverlap = math.max(0.0, frontLeft + frontWidth - akaneLeft);
    // The tilt slides each side card's bottom edge toward Hikari by up to
    // half its height times sin(6°); the name rides that low edge, so its
    // under-Hikari inset buys back the shift on top of the 10px clearance
    // (worst case at the card's bottom, so the estimate errs outward).
    final tiltShift = (sideHeight / 2) * math.sin(_tilt);

    return SizedBox(
      key: const ValueKey('flare-fan'),
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: jinLeft,
            bottom: 0,
            width: sideWidth,
            height: sideHeight,
            child: Transform.rotate(
              angle: -_tilt,
              child: _PortraitCard(
                key: const ValueKey('flare-fan-jin'),
                character: Character.jin,
                slotWidth: sideWidth,
                slotHeight: sideHeight,
                semanticsLabel: context.l10n.flareMarqueeSemantics(
                  Character.jin.fullName(context.l10n),
                  Character.jin.rank.label,
                ),
                nameInsets: EdgeInsets.fromLTRB(
                  6,
                  0,
                  jinOverlap + 10 + tiltShift,
                  0,
                ),
              ),
            ),
          ),
          Positioned(
            left: akaneLeft,
            bottom: 0,
            width: sideWidth,
            height: sideHeight,
            child: Transform.rotate(
              angle: _tilt,
              child: _PortraitCard(
                key: const ValueKey('flare-fan-akane'),
                character: Character.akane,
                slotWidth: sideWidth,
                slotHeight: sideHeight,
                semanticsLabel: context.l10n.flareMarqueeSemantics(
                  Character.akane.fullName(context.l10n),
                  Character.akane.rank.label,
                ),
                chipCorner: _ChipCorner.topRight,
                nameInsets: EdgeInsets.fromLTRB(
                  akaneOverlap + 10 + tiltShift,
                  0,
                  6,
                  0,
                ),
              ),
            ),
          ),
          Positioned(
            left: frontLeft,
            bottom: 0,
            width: frontWidth,
            height: frontHeight,
            child: _PortraitCard(
              key: const ValueKey('flare-fan-hikari'),
              character: Character.hikari,
              slotWidth: frontWidth,
              slotHeight: frontHeight,
              semanticsLabel: context.l10n.flareMarqueeSemantics(
                Character.hikari.fullName(context.l10n),
                Character.hikari.rank.label,
              ),
              nameInsets: const EdgeInsets.symmetric(horizontal: 6),
            ),
          ),
        ],
      ),
    );
  }
}

/// Which outer top corner carries the rank chip.
enum _ChipCorner { topLeft, topRight }

/// The shared portrait card: full-bleed character art cropped from the top
/// centre under a bevelled rank-colour edge, the rank chip in an outer top
/// corner and the short name — with an optional outcome line under it for
/// the result screens. The caller passes the largest box the slot can
/// have; the card decodes the portrait once at that box's cover width and
/// owns no LayoutBuilder, so it is safe inside the fan.
class _PortraitCard extends StatelessWidget {
  const _PortraitCard({
    super.key,
    required this.character,
    required this.slotWidth,
    required this.slotHeight,
    required this.semanticsLabel,
    this.chipCorner = _ChipCorner.topLeft,
    this.nameInsets = const EdgeInsets.symmetric(horizontal: 6),
    this.outcome,
    this.outcomeColor,
  }) : assert(slotWidth > 0 && slotHeight > 0);

  final Character character;

  /// The largest width and height the slot can have, in logical pixels.
  final double slotWidth;
  final double slotHeight;
  final String semanticsLabel;
  final _ChipCorner chipCorner;

  /// Keeps the name centred in the part of the card the front portrait
  /// does not cover (the fan tucks its sides under Hikari).
  final EdgeInsets nameInsets;

  /// An optional line under the name — NEW RECRUIT on the result screens.
  final String? outcome;
  final Color? outcomeColor;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final rankColor = character.rank.orionColor(uiTheme);
    final bevel = BeveledRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: rankColor.withValues(alpha: .8), width: 1.5),
    );
    final textScale = MediaQuery.textScalerOf(context).scale(11) / 11;
    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          width: slotWidth,
          height: slotHeight,
          child: DecoratedBox(
            decoration: ShapeDecoration(color: uiTheme.hullBlack, shape: bevel),
            child: ClipPath(
              clipper: ShapeBorderClipper(
                shape: bevel,
                textDirection: Directionality.maybeOf(context),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Decoded for the slot's largest box: the larger of the
                  // slot width and 2/3 of its height covers the top-cropped
                  // art at the device's pixel density.
                  OrionAtlasSprite(
                    art: OrionArt.characterPortrait(character),
                    cacheWidth:
                        (math.max(slotWidth, slotHeight * 2 / 3) *
                                MediaQuery.devicePixelRatioOf(context))
                            .ceil(),
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: (outcome == null ? 40.0 : 74.0) * textScale,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              uiTheme.voidBlack.withValues(alpha: 0),
                              uiTheme.voidBlack.withValues(alpha: .9),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    left: chipCorner == _ChipCorner.topLeft ? 4 : null,
                    right: chipCorner == _ChipCorner.topRight ? 4 : null,
                    child: CharacterRankChip(rank: character.rank, size: 22),
                  ),
                  Positioned(
                    left: nameInsets.left,
                    right: nameInsets.right,
                    bottom: 6,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            character.nameWithoutEpithet(context.l10n),
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: OrionTypography.readout(
                              size: 13,
                              color: uiTheme.textPrimary,
                            ),
                          ),
                        ),
                        if (outcome != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            outcome!,
                            maxLines: 2,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: OrionTypography.microLabel(
                              size: 10,
                              color: outcomeColor ?? uiTheme.naniteGreen,
                            ).copyWith(letterSpacing: 1.1),
                          ),
                        ],
                      ],
                    ),
                  ),
                  // The rank edge paints last, over the art: a border on
                  // the background box sits behind the full-size clipped
                  // sprite and never shows over opaque portraits. This is
                  // CharacterFaceTile's foreground-edge pattern.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: ShapeDecoration(shape: bevel),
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

/// The shared Last Hearth backdrop — the camp scene the flare is fired
/// over, identical to the Camp destination's until final art lands.
class _FlareBackdrop extends StatelessWidget {
  const _FlareBackdrop();

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: uiTheme.voidBlack),
        FittedBox(
          key: const ValueKey('flare-backdrop-art'),
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: OrionAtlasSprite(
            art: OrionArt.scene(OrionSceneArt.camp),
            size: OrionArt.campBackdropSize,
          ),
        ),
        const DecoratedBox(
          key: ValueKey('flare-scrim'),
          decoration: BoxDecoration(gradient: orionCampScrim),
        ),
      ],
    );
  }
}
