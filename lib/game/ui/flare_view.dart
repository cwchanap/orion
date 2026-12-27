import 'dart:math' as math;
import 'dart:ui' show BoxWidthStyle;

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
  /// The caption-estimate loop's round bound. Production never writes
  /// this; a test forces it down (to 0, 1 or 2) to reach the
  /// bound-exhausted fallback deterministically instead of constructing
  /// a layout that would exhaust 16 rounds.
  @visibleForTesting
  static int captionEstimateBound = 16;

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

  /// The committed Scrip wallet — pack affordability and the result
  /// summary's balance read it verbatim.
  final int scrip;

  /// Whether the profile's first committed ten-pull still guarantees a new
  /// recruit (HPA-1284). The guarantee line above the packs shows only
  /// while this is true and the fire screen is up; a full roster or a used
  /// guarantee hides it. Display only — `withFlareBatch` is the
  /// transaction authority.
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
  State<FlareView> createState() => FlareViewState();
}

/// The [FlareView]'s state. Public so a test can read the single-portrait
/// estimate's own caption reservation off it.
class FlareViewState extends State<FlareView> {
  /// The caption reservation the single portrait's estimate last settled
  /// on — written during the result build; production never reads it.
  double _lastCaptionReservation = 0;

  /// The reservation behind the painted single portrait — the estimate's
  /// own value, against which a test asserts the painted caption.
  @visibleForTesting
  double get lastCaptionReservation => _lastCaptionReservation;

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
                    : _buildResultScreen(
                        uiTheme,
                        result,
                        fitContext: context,
                        ambient: ambient,
                      );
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
        // The lower sections take 14px of side padding; the fan is sized
        // on the full viewport width, as the mockups draw it. Measure —
        // and stack — the sections against the row that is actually
        // painted, not the viewport.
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
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PortraitFan(width: constraints.maxWidth, height: fanHeight),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    _buildRatesPanel(uiTheme, compact: compact),
                    if (widget.firstTenFlareEligible) ...[
                      const SizedBox(height: 8),
                      _buildGuaranteeLine(uiTheme, compact: compact),
                    ],
                    const SizedBox(height: 8),
                    _buildPacks(compact: compact, stacked: stacked),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  double _textHeight(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, {
    double? maxWidth,
  }) {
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

  double _textWidth(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, {
    TextScaler? textScaler,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: ambient.style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: textScaler ?? MediaQuery.textScalerOf(context),
      textHeightBehavior: ambient.textHeightBehavior,
    )..layout();
    // The same one-pixel rounding guard as [_textHeight].
    final width = painter.width.ceilToDouble() + 1;
    painter.dispose();
    return width;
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
    // Odds panel: letter above rate, divider, refund line with its Scrip
    // icon, and the panel's own padding and border guard.
    final letterHeight = _textHeight(
      'S',
      OrionTypography.readout(
        size: compact ? 18 : 20,
        color: uiTheme.textPrimary,
      ),
      ambient,
    );
    final oddsHeight =
        10 +
        letterHeight +
        5 +
        _textHeight(
          _rateLabel(CharacterRank.s),
          OrionTypography.readout(
            size: compact ? 12 : 13,
            color: uiTheme.textPrimary,
          ),
          ambient,
        ) +
        13 +
        math.max(
          _refundIconSize,
          _textHeight(
            _refundLine(),
            OrionTypography.prose(
              context,
              size: compact ? 10 : 11,
              color: uiTheme.textMuted,
            ),
            ambient,
            // The refund row paints the icon and its gap beside the text.
            maxWidth: contentWidth - 24 - 3 - _refundIconRowWidth,
          ),
        ) +
        10 +
        3;

    final guaranteeHeight = widget.firstTenFlareEligible
        ? math.max(
            16.0,
            _textHeight(
              context.l10n.flareGuaranteeLine,
              // The line paints as a white label over the muted style —
              // measure the same merged style it paints.
              OrionTypography.prose(
                context,
                size: compact ? 12 : 13,
                color: uiTheme.textMuted,
              ).copyWith(color: uiTheme.textPrimary),
              ambient,
              // The line paints in the row beside the sparkle icon and
              // its gap — measure it there, or a wrapped line is counted
              // as one.
              maxWidth: contentWidth - 16 - _guaranteeIconGap,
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
      final nameHeight = _textHeight(
        _packName(count),
        OrionTypography.microLabel(size: 13, color: uiTheme.textMuted),
        ambient,
        maxWidth: innerWidth,
      );
      final (subline, iconSlot, priceStyle) = _packSubline(count);
      final sublineHeight = _textHeight(
        subline,
        priceStyle
            ? OrionTypography.microLabel(size: 13, color: uiTheme.textMuted)
            : OrionTypography.prose(
                context,
                size: 11,
                color: uiTheme.textMuted,
              ),
        ambient,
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

  /// The refund row's Scrip icon and its gap — the text paints beside
  /// them, so width-measuring callers subtract [_refundIconRowWidth].
  static const _refundIconSize = 14.0;
  static const _refundIconGap = 6.0;
  static const _refundIconRowWidth = _refundIconSize + _refundIconGap;

  /// The guarantee row's icon gap (the icon itself is 16).
  static const _guaranteeIconGap = 6.0;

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

  /// The second line a pack paints — its price (icon + amount, 13px label
  /// style) when affordable, otherwise the disabled or saving reason at
  /// 11px prose — and whether a leading icon slot rides beside it: the
  /// Scrip icon, or the fired pack's spinner in its place. Painting and
  /// measuring must agree here, or the lower section estimate under-counts
  /// a wrapped line.
  (String, bool, bool) _packSubline(int count) {
    final price = grouped(count * GameBalance.flareCost);
    // The pack that fired the save shows SAVING… (the spinner rides its
    // icon slot), and so does a write this screen did not start — both
    // packs, no spinner. A write another pack fired leaves this pack its
    // own line: the tapped pack alone shows SAVING… (spec §2).
    final saving =
        widget.isSavingProgress &&
        (_firedCount == null || _firedCount == count);
    if (saving) {
      return (context.l10n.commonSaving, _firedCount == count, false);
    }
    if (widget.scrip >= count * GameBalance.flareCost) {
      return (price, true, true);
    }
    return (context.l10n.commonNeedsScrip(price), false, false);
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
            grouped(count * GameBalance.flareCost),
            OrionTypography.microLabel(size: 13),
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
    // A plain bordered panel — no sheet brackets — with plain rank-coloured
    // letters above the rates, as the mockups draw it.
    return Container(
      key: const ValueKey('flare-odds-panel'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        gradient: orionPanelFill,
        borderRadius: BorderRadius.circular(10),
        border: Border.fromBorderSide(
          BorderSide(color: orionPanelEdge, width: 1.5),
        ),
      ),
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
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            rank.label,
                            maxLines: 1,
                            style: OrionTypography.readout(
                              size: compact ? 18 : 20,
                              color: rank.orionColor(uiTheme),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _rateLabel(rank),
                            maxLines: 1,
                            style: OrionTypography.readout(
                              size: compact ? 12 : 13,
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
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.payments_rounded,
                size: _refundIconSize,
                color: uiTheme.creditGold,
              ),
              const SizedBox(width: _refundIconGap),
              Flexible(
                child: Text(
                  _refundLine(),
                  textAlign: TextAlign.center,
                  style: OrionTypography.prose(
                    context,
                    size: compact ? 10 : 11,
                    color: uiTheme.textMuted,
                  ),
                ),
              ),
            ],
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

  Widget _buildGuaranteeLine(OrionUiTheme uiTheme, {required bool compact}) {
    return Row(
      key: const ValueKey('flare-guarantee-line'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.auto_awesome, size: 16, color: uiTheme.systemCyan),
        const SizedBox(width: _guaranteeIconGap),
        Flexible(
          child: Text(
            context.l10n.flareGuaranteeLine,
            textAlign: TextAlign.center,
            // The mockup draws the promise in white; the label style is
            // muted by construction, so the colour rides on top of it.
            style: OrionTypography.prose(
              context,
              size: compact ? 12 : 13,
              color: uiTheme.textMuted,
            ).copyWith(color: uiTheme.textPrimary),
          ),
        ),
      ],
    );
  }

  /// Two equal gold bevelled packs — single at the full 100, the ten at
  /// 1,000 with no discount. An affordable pack shows its price on the
  /// second line; an unaffordable one its NEEDS… reason; a save this
  /// screen fired shows SAVING… on the fired pack alone (its spinner in
  /// the price's icon slot) while the other keeps its price, and a write
  /// the screen did not start shows SAVING… on both, spinning neither.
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
    // Side by side the packs share the row's taller height: Expanded alone
    // equalizes widths, so the row stretches to whichever pack is taller
    // (a wrapped reason, say) — crossing 1,000 Scrip can never move the
    // layout by resizing only one pack.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, pack) in packs.indexed) ...[
            if (index > 0) const SizedBox(width: _packGap),
            Expanded(child: pack),
          ],
        ],
      ),
    );
  }

  Widget _buildPack(int count, {required bool compact}) {
    final cost = count * GameBalance.flareCost;
    final busy = widget.isSavingProgress;
    final affordable = widget.scrip >= cost;
    final enabled = widget.onFire != null && !busy && affordable;
    final price = grouped(cost);
    final (subline, iconSlot, priceStyle) = _packSubline(count);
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
      sublineLabelStyle: priceStyle,
      // A pack reads its name with its price, or its name with the reason
      // it is disabled or saving (spec §2) — the priced spoken labels stay
      // exactly what the affordable idle packs have always spoken.
      semanticsLabel: priceStyle
          ? (count == 1
                ? context.l10n.flareFireOne(price)
                : context.l10n.flareFirePack(count, price))
          : context.l10n.flarePackStateSemantics(_packName(count), subline),
    );
  }

  // --- Result screen (artboard 13) ----------------------------------------

  static const _portraitMinHeight = 200.0;
  static const _portraitMaxHeight = 440.0;

  /// One portrait for a single flare; recruit cards and the 5 × 2 face
  /// grid for ten. The heading lives in the scroll region and wraps (an
  /// ellipsis would cut large text), the actions stay fixed.
  Widget _buildResultScreen(
    OrionUiTheme uiTheme,
    FlareBatch batch, {
    required BuildContext fitContext,
    required DefaultTextStyle ambient,
  }) {
    final draws = batch.draws;
    final recruits = [
      for (final draw in draws)
        if (draw.isNew) draw,
    ];
    final duplicates = draws.length - recruits.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        // The scroll padding takes 14px on each side — measure against
        // the row that is actually painted, as the fire screen does.
        final rowWidth = constraints.maxWidth - 28;
        final actionsStacked = _actionsMustStack(fitContext, rowWidth);
        // The mockup's section gap: 14, or 8 on a compact screen.
        final compact = MediaQuery.sizeOf(context).height < 740;
        final sectionGap = compact ? 8.0 : 14.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, viewport) {
                  // The mockup centres the result content in the scroll
                  // region when it fits (.mid's justify-content:center)
                  // and starts it at the top when it scrolls (compact
                  // flex-start): forcing the column to at least the
                  // viewport's inner height and centring its children
                  // gives both — a taller column has no free space and
                  // keeps today's top-aligned scroll. The viewport
                  // height is taken once here, outside the recruit row
                  // and the grid.
                  const scrollPadding = EdgeInsets.fromLTRB(14, 8, 14, 12);
                  return OrionScrollView(
                    padding: scrollPadding,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: math.max(
                          0.0,
                          viewport.maxHeight - scrollPadding.vertical,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildResultHeading(uiTheme, draws, recruits.length),
                          const SizedBox(height: 12),
                          if (draws.length == 1) ...[
                            _buildSinglePortrait(
                              uiTheme,
                              batch,
                              ambient,
                              rowWidth: rowWidth,
                              viewportHeight: constraints.maxHeight,
                              actionsStacked: actionsStacked,
                              duplicates: duplicates,
                              compact: compact,
                            ),
                            SizedBox(height: sectionGap),
                          ] else ...[
                            if (recruits.isNotEmpty) ...[
                              _buildHeroRow(
                                uiTheme,
                                recruits,
                                ambient: ambient,
                              ),
                              SizedBox(height: sectionGap),
                            ],
                            _buildFaceGrid(fitContext, draws, rowWidth),
                            SizedBox(height: sectionGap),
                          ],
                          _buildSummary(uiTheme, batch, duplicates),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: _buildActions(stacked: actionsStacked),
            ),
          ],
        );
      },
    );
  }

  /// The result heading — in the scroll region so large text wraps
  /// instead of squeezing the fixed actions out, and never ellipsizes.
  Widget _buildResultHeading(
    OrionUiTheme uiTheme,
    List<FlareDraw> draws,
    int recruits,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.flareFiredCount(draws.length),
          // The mockup centres the kicker over the centred title.
          textAlign: TextAlign.center,
          style: OrionTypography.microLabel(
            size: 10,
            color: uiTheme.warningOrange,
          ).copyWith(letterSpacing: 1.2),
        ),
        const SizedBox(height: 2),
        OrionTitle(
          context.l10n.flareNewRecruitsTitle(recruits),
          size: 24,
          textAlign: TextAlign.center,
          color: uiTheme.textPrimary,
          // Run-on Japanese and Chinese headings wrap between glyphs at
          // full size instead of scaling to the row.
          wraps: true,
        ),
      ],
    );
  }

  /// The lone pull's one portrait at the art's 2:3 ratio, taking the
  /// height that is left under the heading and summary between the 200
  /// floor and the 440 cap. When less than 200 is left the region scrolls
  /// under the floor — there is no separate draw tile to repeat the same
  /// member.
  Widget _buildSinglePortrait(
    OrionUiTheme uiTheme,
    FlareBatch batch,
    DefaultTextStyle ambient, {
    required double rowWidth,
    required double viewportHeight,
    required bool actionsStacked,
    required int duplicates,
    required bool compact,
  }) {
    final draw = batch.draws.single;
    // B7: the actions block is measured at the live text scale — the
    // buttons' `height` is only a floor, and a large label paints a far
    // taller block than any constant assumes.
    final actionsHeight =
        _measureResultActionsHeight(actionsStacked, rowWidth, ambient) + 18;
    final chrome = _measureResultChrome(
      uiTheme,
      batch,
      ambient: ambient,
      rowWidth: rowWidth,
      duplicates: duplicates,
      compact: compact,
    );
    double artHeightFor(double captionHeight) {
      final leftover =
          viewportHeight - actionsHeight - 20 - chrome - captionHeight;
      return math.min(
        leftover.clamp(_portraitMinHeight, _portraitMaxHeight),
        rowWidth * 3 / 2,
      );
    }

    // B1: the caption first rides the art inside the 2:3 box — the
    // mockup's overlay — when it fits the overlay budget at the width
    // the overlay-mode card paints; only then does the card grow below
    // the art and the estimate charge the caption. The overlay-mode art
    // is the largest the screen can give, so a caption that misses its
    // budget there never fits a smaller one: the decision is ordered,
    // never oscillates.
    final overlayArt = artHeightFor(0);
    final overlayCaption = _portraitCaptionHeight(
      uiTheme,
      batch,
      ambient,
      maxWidth: overlayArt * 2 / 3 - _PortraitCard.captionPad.horizontal,
    );
    if (overlayCaption <= overlayArt * _PortraitCard.captionOverlayBudget) {
      _lastCaptionReservation = 0;
      return _singlePortraitCard(
        uiTheme,
        draw,
        overlayArt,
        captionBelow: false,
      );
    }
    // The grown card lays its caption (name + outcome) below the art and
    // grows with it, so the art reserves the caption's wrapped height.
    // Each round measures the caption at the width its own reservation
    // produces — the painted width or narrower — and adopts it when it
    // grows: a narrower measure wraps no shorter, so the reservation
    // only grows and the loop settles in a step or two. The floor and
    // the caps pin the width, and the bound runs far past the few steps
    // a line-count change can take. Running out anyway, the reservation
    // falls back to the caption at the narrowest width the card can
    // ever paint — min(200, rowWidth·3/2)·⅔ minus the caption's side
    // padding — which dominates every width the clamp and cap can
    // produce, because a wrapped caption is never shorter at a narrower
    // width. There is no measure past the bound or the fallback: both
    // exits already dominate the width the card will paint.
    var reserved = _portraitCaptionHeight(
      uiTheme,
      batch,
      ambient,
      maxWidth: rowWidth - _PortraitCard.captionPad.horizontal,
    );
    var settled = false;
    for (var round = 0; round < FlareView.captionEstimateBound; round += 1) {
      final painted = _portraitCaptionHeight(
        uiTheme,
        batch,
        ambient,
        maxWidth:
            artHeightFor(reserved) * 2 / 3 -
            _PortraitCard.captionPad.horizontal,
      );
      if (painted <= reserved) {
        settled = true;
        break;
      }
      reserved = painted;
    }
    // The narrowest width the card can ever paint: the art height is
    // min(clamp(…, 200, 440), rowWidth·3/2), so the smallest art height
    // is min(200, rowWidth·3/2) — the cap cuts under the floor exactly
    // when the row is narrower than the floor's two-thirds.
    final paintFloor = math.min(_portraitMinHeight, rowWidth * 3 / 2);
    if (!settled) {
      // The bound ran out with the reservation still growing: the last
      // iterate was measured above the width that is about to paint. A
      // wrapped caption is never shorter at a narrower width, so reserve
      // the caption at [paintFloor]'s two-thirds minus the caption's
      // side padding — the narrowest width the card can ever paint — and
      // take the height left under it, exactly as the loop would have.
      // Measuring at the 200px floor alone would miss the row-width cap:
      // when the row is narrower than 133⅓ the cap pins the art below
      // the floor and the card paints narrower still. The 1px floor
      // keeps the measure meaningful on a degenerate row.
      reserved = _portraitCaptionHeight(
        uiTheme,
        batch,
        ambient,
        maxWidth: math.max(
          paintFloor * 2 / 3 - _PortraitCard.captionPad.horizontal,
          1,
        ),
      );
    }
    final height = artHeightFor(reserved);
    // No re-measure beyond this point: both exits above reserve at
    // least what any width the card can paint wraps — the settled round
    // adopted a measure taken at its width or narrower, and the
    // fallback is measured at the narrowest width the card can ever
    // paint ([height] ≥ [paintFloor], so the painted width is never
    // narrower and a wrapped caption is never taller there). A caption
    // height is monotone in its measure width, so a re-measure here
    // could only ever return what is already reserved.
    _lastCaptionReservation = reserved;
    return _singlePortraitCard(uiTheme, draw, height, captionBelow: true);
  }

  /// The lone pull's portrait card at the given art height — the 2:3
  /// slot both branches share. [captionBelow] is the B1 overlay
  /// decision: false rides the art, true grows the card below it.
  Widget _singlePortraitCard(
    OrionUiTheme uiTheme,
    FlareDraw draw,
    double height, {
    required bool captionBelow,
  }) {
    final width = height * 2 / 3;
    return Center(
      child: SizedBox(
        width: width,
        child: _PortraitCard(
          key: ValueKey('flare-hero-${draw.character.name}'),
          character: draw.character,
          slotWidth: width,
          slotHeight: height,
          semanticsLabel: draw.isNew
              ? context.l10n.flareDrawNewSemantics(
                  draw.character.fullName(context.l10n),
                  draw.rank.label,
                )
              : context.l10n.flareDrawDuplicateSemantics(
                  draw.character.fullName(context.l10n),
                  draw.rank.label,
                  grouped(draw.scripRefund),
                ),
          outcome: draw.isNew
              ? context.l10n.flareNewRecruit
              : context.l10n.flareDrawRefund(grouped(draw.scripRefund)),
          outcomeColor: draw.isNew ? uiTheme.naniteGreen : uiTheme.creditGold,
          nameWraps: true,
          captionBelow: captionBelow,
        ),
      ),
    );
  }

  /// The heading, gaps and summary heights at the live text scale — the
  /// height the single portrait's leftover is measured against. Mirrors
  /// the fire screen's lower-section estimate: it errs tall, because a
  /// hair-short portrait is invisible while a scroll at default text is
  /// not. The adaptive title wraps words when they miss the row; the
  /// plain painter counts the same lines or more, so it never lands
  /// under the painted height. The summary measures the branch
  /// [_buildSummary] actually paints on this width, and only the gaps
  /// the single-result branch paints.
  double _measureResultChrome(
    OrionUiTheme uiTheme,
    FlareBatch batch, {
    required DefaultTextStyle ambient,
    required double rowWidth,
    required int duplicates,
    required bool compact,
  }) {
    final kicker = _textHeight(
      context.l10n.flareFiredCount(1),
      OrionTypography.microLabel(
        size: 10,
        color: uiTheme.warningOrange,
      ).copyWith(letterSpacing: 1.2),
      ambient,
      maxWidth: rowWidth,
    );
    final title = _textHeight(
      context.l10n.flareNewRecruitsTitle(duplicates > 0 ? 0 : 1).toUpperCase(),
      // Measuring only — the painted title is an OrionTitle.
      OrionTypography.measuredTitle(color: uiTheme.textPrimary, size: 24),
      ambient,
      maxWidth: rowWidth,
    );
    final balanceContent =
        _textHeight(
          context.l10n.flareBalance,
          OrionTypography.microLabel(size: 10, color: uiTheme.textMuted),
          ambient,
        ) +
        4 +
        _textHeight(
          grouped(widget.scrip),
          OrionTypography.readout(size: 17, color: uiTheme.textPrimary),
          ambient,
        );
    // 20 container padding + 3 border.
    const summaryChrome = 23.0;
    double summary;
    if (duplicates == 0) {
      summary = balanceContent;
    } else {
      // Mirror [_buildSummary]'s own branch decision on its inner width
      // (container padding 28 + border 3): the details measure at the
      // width that branch actually paints — stacked they take the inner
      // width above the balance, side by side they share the row with
      // the balance and measure narrower. Charging the taller branch
      // when the strip paints side by side would leave the portrait
      // short of the height the spec hands it.
      final innerWidth = rowWidth - 31;
      final stacked =
          innerWidth < 240 * MediaQuery.textScalerOf(context).scale(10) / 10;
      final details = _summaryDetailsHeight(
        uiTheme,
        ambient,
        batch,
        duplicates,
        detailsWidth: stacked
            ? innerWidth
            : innerWidth - 12 - _balanceWidth(uiTheme, ambient),
      );
      summary = stacked
          ? details + 8 + balanceContent
          : math.max(details, balanceContent);
    }
    // B4: the mockup's gap between the portrait and the summary —
    // 14px, 8 compact — which the single branch paints.
    final sectionGap = compact ? 8.0 : 14.0;
    return kicker + 2 + title + 12 + sectionGap + summaryChrome + summary;
  }

  /// The result actions' painted height at the live text scale. B7: the
  /// buttons' `height` is only a floor, and a large label paints a far
  /// taller block, so the single portrait's leftover is measured against
  /// what the actions actually paint — the packs' measurement pattern,
  /// one line at the width the label wraps, with the label's own guard
  /// so the estimate never lands under the painted block.
  double _measureResultActionsHeight(
    bool stacked,
    double rowWidth,
    DefaultTextStyle ambient,
  ) {
    double buttonHeight(String label, double innerWidth) => math.max(
      52.0,
      _textHeight(
            label,
            OrionTypography.microLabel(size: 13),
            ambient,
            maxWidth: innerWidth,
          ) +
          16,
    );
    final inset = OrionPrimaryButton.scaledHorizontalInset(
      12,
      MediaQuery.textScalerOf(context),
    );
    if (stacked) {
      final inner = rowWidth - 2 * inset;
      return buttonHeight(context.l10n.flareFireAgain, inner) +
          _packGap +
          buttonHeight(context.l10n.flareToRoster, inner);
    }
    final inner = (rowWidth - _packGap) / 2 - 2 * inset;
    return math.max(
      buttonHeight(context.l10n.flareFireAgain, inner),
      buttonHeight(context.l10n.flareToRoster, inner),
    );
  }

  /// The painted balance column's width — its wider line — so the
  /// side-by-side strip's details measure at the width they actually
  /// keep. Carries [_textHeight]'s one-pixel guard: a hair-short balance
  /// measure would widen the details' measure past what paints.
  double _balanceWidth(OrionUiTheme uiTheme, DefaultTextStyle ambient) {
    return math.max(
      _textWidth(
        context.l10n.flareBalance,
        OrionTypography.microLabel(size: 10, color: uiTheme.textMuted),
        ambient,
      ),
      _textWidth(
        grouped(widget.scrip),
        OrionTypography.readout(size: 17, color: uiTheme.textPrimary),
        ambient,
      ),
    );
  }

  /// The wrapped caption (name + outcome) a result card paints, at
  /// [maxWidth] — the card's inner width. Shared by the single
  /// portrait's overlay decision and reservation and the hero row's
  /// overlay decision, which must agree with what [_PortraitCard]
  /// paints: the displayName at the card's [nameSize], the outcome at
  /// its micro label, plus the caption's own furniture.
  double _portraitCaptionHeight(
    OrionUiTheme uiTheme,
    FlareBatch batch,
    DefaultTextStyle ambient, {
    required double maxWidth,
    double nameSize = 16,
    String? outcomeText,
    Character? character,
  }) {
    final draw = batch.draws.single;
    final outcome =
        outcomeText ??
        (draw.isNew
            ? context.l10n.flareNewRecruit
            : context.l10n.flareDrawRefund(grouped(draw.scripRefund)));
    return _PortraitCard.captionPad.vertical +
        _PortraitCard.captionGap +
        _textHeight(
          (character ?? draw.character).displayName(context.l10n),
          OrionTypography.readout(size: nameSize, color: uiTheme.textPrimary),
          ambient,
          maxWidth: maxWidth,
        ) +
        _textHeight(
          outcome,
          OrionTypography.microLabel(
            size: 10,
            color: draw.isNew ? uiTheme.naniteGreen : uiTheme.creditGold,
          ).copyWith(letterSpacing: 1.1),
          ambient,
          maxWidth: maxWidth,
        );
  }

  /// The caption's measuring painter — the same merged style,
  /// direction, text scale, height behavior and locale the painted
  /// caption lays out with. The locale is the one [RichText] falls
  /// back to from its own context; it selects CJK glyph variants and
  /// font fallbacks, so the measurement reads the glyphs the caption
  /// actually paints.
  TextPainter _captionPainter(
    String text,
    TextStyle style,
    DefaultTextStyle ambient,
    TextScaler textScaler,
  ) {
    return TextPainter(
      text: TextSpan(text: text, style: ambient.style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      textHeightBehavior: ambient.textHeightBehavior,
      locale: Localizations.maybeLocaleOf(context),
    );
  }

  /// The widest run of [text] the text engine's line breaker cannot
  /// break at [style] — the width a caption needs for [text] even when
  /// it wraps. The engine decides the breaks (see [_captionRuns]); the
  /// same painter measures each run's box at full width, where every
  /// run lays out whole. Display text is never split on spaces to find
  /// the runs.
  double _widestUnbreakableRunWidth(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, {
    TextScaler? textScaler,
  }) {
    if (text.isEmpty) return 0;
    final scaler = textScaler ?? MediaQuery.textScalerOf(context);
    final painter = _captionPainter(text, style, ambient, scaler);
    var widest = 0.0;
    try {
      painter.layout();
      for (final (start, end) in _captionRuns(
        text,
        painter,
        style,
        ambient,
        scaler,
      )) {
        widest = math.max(widest, _runBoxWidth(painter, start, end));
      }
    } finally {
      painter.dispose();
    }
    return widest;
  }

  /// The widest box of the run [start]..[end) inside [painter]'s laid
  /// out text, measured at full width where every run lays out whole.
  double _runBoxWidth(TextPainter painter, int start, int end) {
    var widest = 0.0;
    for (final box in painter.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
      boxWidthStyle: BoxWidthStyle.max,
    )) {
      widest = math.max(widest, box.right - box.left);
    }
    return widest;
  }

  /// The code-unit runs [text]'s caption measurement breaks into —
  /// the engine break iterator's word runs (words in English), with
  /// runs of the CJK characters that line-break between glyphs
  /// subdivided at the engine's real line-break opportunities
  /// (normally one glyph — see [_probedLineBreaks]), so a spaceless
  /// Japanese or Chinese caption is never one unbreakable run.
  /// Contiguous, ordered, covering [text]. [painter] must have laid
  /// [text] out at infinite width; the rest of the arguments rebuild
  /// the probe painters the subdivision probes with.
  List<(int, int)> _captionRuns(
    String text,
    TextPainter painter,
    TextStyle style,
    DefaultTextStyle ambient,
    TextScaler textScaler,
  ) {
    final runs = <(int, int)>[];
    var start = 0;
    final seen = <int>{};
    for (var offset = 0; offset <= text.length; offset += 1) {
      final range = painter.getWordBoundary(TextPosition(offset: offset));
      if (range.start == range.end || !seen.add(range.start)) continue;
      if (_isGlyphBreakableRun(text, range.start, range.end)) {
        for (final k in _probedLineBreaks(
          text,
          range.start,
          range.end,
          style,
          ambient,
          textScaler,
        )) {
          runs.add((start, k));
          start = k;
        }
      }
      runs.add((start, range.end));
      start = range.end;
    }
    return runs;
  }

  /// Whether the run's characters include the CJK ones the line
  /// breaker may split between glyphs — kana, ideographs, Hangul and
  /// their punctuation and fullwidth forms, the spaceless text the
  /// shipped captions draw (astral-plane ideographs aside).
  // shortcut: kinsoku punctuation and astral ideographs are neither
  // probed nor tested — no shipped caption has either; revisit when
  // one does.
  bool _isGlyphBreakableRun(String text, int start, int end) {
    for (var i = start; i < end; i += 1) {
      final unit = text.codeUnitAt(i);
      if ((unit >= 0x2E80 && unit <= 0x9FFF) ||
          (unit >= 0xAC00 && unit <= 0xD7FF) ||
          (unit >= 0xF900 && unit <= 0xFAFF) ||
          (unit >= 0xFF00 && unit <= 0xFFEF)) {
        return true;
      }
    }
    return false;
  }

  /// The offsets in [start]..[end) where the engine's line breaker
  /// breaks [text] here, measured the way the engine breaks a line:
  /// "\u200B" + [text] (the marker is a UAX-14 line-break opportunity
  /// of its own) laid out once at infinite width — each prefix's
  /// width reads off that layout as the caret x at offset 1 + k, and
  /// a probe of the same marked text at a width fitting exactly that
  /// prefix plus half the next glyph ends its first line at k + 1 iff
  /// the engine breaks there; when it does not, the first line stops
  /// at an earlier opportunity (at worst the marker), short of the
  /// candidate. Only CJK runs are probed — for their glyph boundaries
  /// every candidate here is a genuine opportunity (kinsoku
  /// punctuation aside; no shipped caption carries it), so each
  /// reported offset is a probed first-line end. The engine's
  /// emergency fill can land on a non-opportunity and mimic a break
  /// (observed on Latin words), which is why runs the break iterator
  /// calls words stand whole unless they are CJK. Display text is
  /// never sliced: prefix widths come from caret positions in the one
  /// full layout, never from substring painters.
  /// Exposed only through [debugCaptionRunBoundaries].
  List<int> _probedLineBreaks(
    String text,
    int start,
    int end,
    TextStyle style,
    DefaultTextStyle ambient,
    TextScaler textScaler,
  ) {
    final marked = _captionPainter('\u200B$text', style, ambient, textScaler)
      ..layout();
    double caretX(int offset) =>
        marked.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dx;
    final probe = _captionPainter('\u200B$text', style, ambient, textScaler);
    final breaks = <int>[];
    try {
      for (var k = start + 1; k < end; k += 1) {
        final fitsUpTo = caretX(1 + k) + (caretX(k + 2) - caretX(k + 1)) / 2;
        probe.layout(maxWidth: fitsUpTo);
        if (probe.getLineBoundary(const TextPosition(offset: 0)).end == 1 + k) {
          breaks.add(k);
        }
      }
    } finally {
      marked.dispose();
      probe.dispose();
    }
    return breaks;
  }

  /// R5: the narrowest recruit-card width that keeps every caption run
  /// the text engine cannot break whole — the shown recruits' widest
  /// name run at the hero cards' 14px readout, or the outcome's widest
  /// run (`RECRUIT`) at its 10px micro label, rounded the way
  /// [_textWidth] rounds a single line (ceil + the one-pixel guard, so
  /// the estimate never lands under the real layout), plus the
  /// caption's horizontal padding. Measured at the live text scale, so
  /// it replaces the old scaled constant. Japanese and Chinese
  /// captions carry no spaces, and their engine-measured runs are
  /// line-break runs — per glyph — so the row no longer reflows merely
  /// because a spaceless caption is wider than its share; the caption
  /// then wraps between glyphs inside the card, as CJK text normally
  /// does.
  double _heroMinCardWidth(
    OrionUiTheme uiTheme,
    List<FlareDraw> recruits,
    DefaultTextStyle ambient, {
    TextScaler? textScaler,
  }) {
    var widest = 0.0;
    for (final draw in recruits) {
      widest = math.max(
        widest,
        _widestUnbreakableRunWidth(
          draw.character.displayName(context.l10n),
          OrionTypography.readout(size: 14, color: uiTheme.textPrimary),
          ambient,
          textScaler: textScaler,
        ),
      );
    }
    widest = math.max(
      widest,
      _widestUnbreakableRunWidth(
        context.l10n.flareNewRecruit,
        OrionTypography.microLabel(
          size: 10,
          color: uiTheme.naniteGreen,
        ).copyWith(letterSpacing: 1.1),
        ambient,
        textScaler: textScaler,
      ),
    );
    return widest.ceilToDouble() + 1 + _PortraitCard.captionPad.horizontal;
  }

  /// The recruit caption's horizontal padding — exposed so tests
  /// derive the measured minimum's relation (widest engine run plus
  /// this) without pinning the padding.
  @visibleForTesting
  static double get debugCaptionHorizontalPad =>
      _PortraitCard.captionPad.horizontal;

  /// The run boundaries the caption measurement splits [text] into at
  /// [style] — the engine's line-break decisions (the break iterator's
  /// word runs in English; probed first-line ends, normally per glyph,
  /// inside CJK runs — see [_probedLineBreaks]) the hero row's minimum
  /// is built from. Start and end of [text] are always included.
  /// Exposed so tests assert the decisions on real caption strings.
  @visibleForTesting
  List<int> debugCaptionRunBoundaries(
    String text,
    TextStyle style,
    DefaultTextStyle ambient, {
    TextScaler? textScaler,
  }) {
    if (text.isEmpty) return const [0];
    final scaler = textScaler ?? MediaQuery.textScalerOf(context);
    final painter = _captionPainter(text, style, ambient, scaler);
    final boundaries = {0, text.length};
    try {
      painter.layout();
      for (final (start, end) in _captionRuns(
        text,
        painter,
        style,
        ambient,
        scaler,
      )) {
        boundaries
          ..add(start)
          ..add(end);
      }
    } finally {
      painter.dispose();
    }
    return boundaries.toList()..sort();
  }

  /// The hero row's measured minimum card width for [recruits] at
  /// [textScaler] — the exact measurement [_buildHeroRow] reflows on,
  /// exposed so tests derive the 150 px whole-word boundary from the
  /// measurement instead of pinned constants. [ambient] must be the
  /// settled style the row paints with (read it from under the
  /// Material; this state's own context would under-measure, see
  /// [build]).
  @visibleForTesting
  double debugHeroMinCardWidth(
    List<FlareDraw> recruits, {
    required DefaultTextStyle ambient,
    TextScaler? textScaler,
  }) {
    return _heroMinCardWidth(
      OrionUiTheme.of(context),
      recruits.take(3).toList(),
      ambient,
      textScaler: textScaler,
    );
  }

  /// The trade-in details' height (dog tags line + refund total) at the
  /// live text scale, measured at [detailsWidth] — the width the painted
  /// strip's selected branch gives them.
  double _summaryDetailsHeight(
    OrionUiTheme uiTheme,
    DefaultTextStyle ambient,
    FlareBatch batch,
    int duplicates, {
    required double detailsWidth,
  }) {
    final dogTags = _textHeight(
      context.l10n.flareDogTagsTraded(duplicates),
      OrionTypography.prose(context, size: 10, color: uiTheme.textMuted),
      ambient,
      maxWidth: detailsWidth,
    );
    // Icon 18 + its 6 gap eat the row the refund paints on.
    final refund = _textHeight(
      context.l10n.flareRefundTotal(grouped(batch.totalScripRefund)),
      OrionTypography.readout(size: 17, color: uiTheme.creditGold),
      ambient,
      maxWidth: detailsWidth - 24,
    );
    return dogTags + 4 + math.max(18.0, refund);
  }

  /// The new recruits get hero cards above the grid — up to the first
  /// three in pull order, each card min(150, (row − gap·(n−1))/n) with
  /// gap 10 (R1). R5: when even the widest run of caption text the
  /// engine cannot break — the name at its size, `RECRUIT` at its own
  /// — misses that shared width together with the caption's padding,
  /// the row reflows to as many equal columns as fit the measured
  /// minimum, so within the row's width and the 150 px cap a caption
  /// run never breaks mid-run on a recruit card (past both, the
  /// one-column fallback below may break a run mid-run — the card
  /// grows below the art, never cut). Japanese and Chinese captions
  /// carry no spaces, so their engine-measured runs are per-glyph and
  /// the row keeps its columns at large text; the caption wraps
  /// between glyphs inside the card, as CJK text normally does. The
  /// caption rides the art (the mockup's 150x214 box) when it fits
  /// the overlay budget at the card's width; a wrapped caption past
  /// it grows the card below the art instead.
  Widget _buildHeroRow(
    OrionUiTheme uiTheme,
    List<FlareDraw> recruits, {
    required DefaultTextStyle ambient,
  }) {
    final shown = recruits.take(3).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        // The spec caps the card at 150 px in logical pixels — wider
        // text wraps inside the card (the name and outcome wrap), it
        // never widens the card.
        const gap = 10.0;
        const maxCardWidth = 150.0;
        // R5: reflow the row when the one-row width would break a
        // caption run the engine cannot split (words in English,
        // between glyphs in Japanese and Chinese): the loop picks the
        // greatest column count whose equal-share card width is at
        // least the measured minimum and at most the 150 px cap; Wrap
        // then lays out as many of those cards per run as the row
        // holds (past the whole-run boundary a 362px row still holds
        // two capped 150px cards). If no count satisfies the measured
        // minimum the loop falls back to one column — cards as wide
        // as the row allows, capped at 150 — and the caption then
        // wraps inside the capped card: runs may break only in that
        // fallback, and the card grows below the art, never cut.
        final minCardWidth = _heroMinCardWidth(uiTheme, shown, ambient);
        final rowWidth = constraints.maxWidth;
        var columns = shown.length;
        while (columns > 1 &&
            math.min((rowWidth - gap * (columns - 1)) / columns, maxCardWidth) <
                minCardWidth) {
          columns -= 1;
        }
        final cardWidth = math.min(
          (rowWidth - gap * (columns - 1)) / columns,
          maxCardWidth,
        );
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            // The card sizes itself: the art keeps the 0.7 box its decode
            // was sized for, and at large text the caption grows below
            // it — the card grows taller, never wider or soft.
            for (final draw in shown)
              _PortraitCard(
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
                nameWraps: true,
                captionBelow:
                    _portraitCaptionHeight(
                      uiTheme,
                      FlareBatch([draw]),
                      ambient,
                      maxWidth: cardWidth - _PortraitCard.captionPad.horizontal,
                      nameSize: 14,
                      outcomeText: context.l10n.flareNewRecruit,
                      character: draw.character,
                    ) >
                    (cardWidth / 0.7) * _PortraitCard.captionOverlayBudget,
                nameSize: 14,
              ),
          ],
        );
      },
    );
  }

  /// Every draw in pull order: square face tiles, five per row at both
  /// sizes, each with its outcome caption below at the tile's full width.
  /// At larger text scales the grid drops one column at a time so the
  /// caption never wraps — see [_faceGridColumns].
  Widget _buildFaceGrid(
    BuildContext fitContext,
    List<FlareDraw> draws,
    double rowWidth,
  ) {
    const gap = 8.0;
    final columns = _faceGridColumns(fitContext, draws, rowWidth);
    final tileWidth = (rowWidth - (columns - 1) * gap) / columns;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final (index, draw) in draws.indexed)
          SizedBox(
            width: tileWidth,
            child: _DrawTile(draw: draw, index: index, tileWidth: tileWidth),
          ),
      ],
    );
  }

  /// Starts at five columns and drops one at a time until the widest
  /// outcome in the batch fits its tile at the tile's full width — the
  /// caption paints outside the face's border, so nothing insets it.
  /// Replaces the old fixed 72px minimum, which gave three columns at
  /// 320px.
  int _faceGridColumns(
    BuildContext fitContext,
    List<FlareDraw> draws,
    double rowWidth,
  ) {
    const gap = 8.0;
    for (var columns = math.min(5, draws.length); columns > 1; columns -= 1) {
      final tileWidth = (rowWidth - (columns - 1) * gap) / columns;
      final fits = characterCellLinesFit(
        fitContext,
        [
          for (final draw in draws)
            (
              draw.isNew
                  ? context.l10n.flareDrawNew
                  : '+${grouped(draw.scripRefund)}',
              OrionTypography.microLabel(size: 11),
              0.0,
            ),
        ],
        cellWidth: tileWidth,
        padding: 0,
      );
      if (fits) {
        return columns;
      }
    }
    return 1;
  }

  /// FIRE AGAIN in cyan beside TO ROSTER in gold, without icons — with
  /// one, the Japanese label would not fit half of a 320px screen. They
  /// stack only when a label misses its half at the live text scale,
  /// exactly like the packs.
  Widget _buildActions({required bool stacked}) {
    final again = OrionPrimaryButton(
      key: const ValueKey('flare-again'),
      label: context.l10n.flareFireAgain,
      onPressed: widget.onResultDone,
      variant: OrionButtonVariant.secondary,
      height: 52,
      // The mockup bevels the result actions like the packs.
      bevelled: true,
    );
    final roster = OrionPrimaryButton(
      key: const ValueKey('flare-to-roster'),
      label: context.l10n.flareToRoster,
      onPressed: widget.onOpenRoster,
      height: 52,
      bevelled: true,
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          again,
          const SizedBox(height: _packGap),
          roster,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: again),
        const SizedBox(width: _packGap),
        Expanded(child: roster),
      ],
    );
  }

  /// Whether either result label misses its half of the row at the live
  /// text scale. [fitContext] is the settled ambient under Material, as
  /// in [_packsMustStack]; the actions use the button's default 12px
  /// inset.
  bool _actionsMustStack(BuildContext fitContext, double rowWidth) {
    final cellWidth =
        (rowWidth - _packGap) / 2 -
        2 *
            OrionPrimaryButton.scaledHorizontalInset(
              12,
              MediaQuery.textScalerOf(fitContext),
            );
    return !characterCellLinesFit(
      fitContext,
      [
        (
          context.l10n.flareFireAgain,
          OrionTypography.microLabel(size: 13),
          0.0,
        ),
        (context.l10n.flareToRoster, OrionTypography.microLabel(size: 13), 0.0),
      ],
      cellWidth: cellWidth,
      padding: 0,
    );
  }

  /// The trade-in strip: how many duplicates converted and the aggregate
  /// refund on the left — only when the batch has one — and the committed
  /// post-pack balance on the right, always. When the strip is too narrow
  /// (or the text scale too large) for the side-by-side layout, the
  /// balance drops beneath the refund details instead of letting either
  /// block ellipsize.
  Widget _buildSummary(OrionUiTheme uiTheme, FlareBatch batch, int duplicates) {
    BoxDecoration decoration() => BoxDecoration(
      color: uiTheme.hullBlack.withValues(alpha: .88),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: uiTheme.creditGold, width: 1.5),
    );
    if (duplicates == 0) {
      // No duplicate, no trade-in: today's "0 spare dog tags traded" line
      // goes away and the balance stands alone on the right.
      return Container(
        key: const ValueKey('flare-summary'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: decoration(),
        child: Row(children: [Expanded(child: _buildBalanceColumn(uiTheme))]),
      );
    }
    return Container(
      key: const ValueKey('flare-summary'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: decoration(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // ~240px at 1x covers a wrapped caption, the "+N Scrip" refund
          // and the balance readout; anything less stacks vertically.
          final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.flareDogTagsTraded(duplicates),
                softWrap: true,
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
                      softWrap: true,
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
          final balance = _buildBalanceColumn(uiTheme);
          if (constraints.maxWidth < 240 * textScale) {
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

  Widget _buildBalanceColumn(OrionUiTheme uiTheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.l10n.flareBalance,
          maxLines: 1,
          style: OrionTypography.microLabel(size: 10, color: uiTheme.textMuted),
        ),
        const SizedBox(height: 4),
        Text(
          grouped(widget.scrip),
          maxLines: 1,
          style: OrionTypography.readout(size: 17, color: uiTheme.textPrimary),
        ),
      ],
    );
  }
}

/// One draw tile in the result grid: the bordered square face art with
/// the rank chip over it, and the outcome caption below the border at
/// the tile's full width — a plain `+10`-style refund for a duplicate
/// (the summary below names the currency), `NEW` for a recruit. A
/// recruit's face carries the rank-colour border; a duplicate's is
/// muted.
class _DrawTile extends StatelessWidget {
  const _DrawTile({
    required this.draw,
    required this.index,
    required this.tileWidth,
  });

  /// The face's border width. The column rule measures the caption at
  /// the full tile width — the border no longer insets it.
  static const tileBorder = 1.5;

  final FlareDraw draw;
  final int index;

  /// The tile's painted width — the face decodes at exactly the box it
  /// paints, the largest it can have.
  final double tileWidth;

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
        child: Column(
          key: ValueKey('flare-draw-$index'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The mockup's .fc: the border encloses the square face only.
            Container(
              key: ValueKey('flare-draw-face-$index'),
              width: tileWidth,
              height: tileWidth,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: draw.isNew ? rankColor : orionPanelEdge,
                  width: tileBorder,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6.5),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    OrionAtlasSprite(
                      art: OrionArt.characterFace(character),
                      cacheWidth:
                          (tileWidth * MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                      fit: BoxFit.cover,
                    ),
                    Positioned(
                      top: 4,
                      left: 4,
                      child: CharacterRankChip(rank: draw.rank, size: 16),
                    ),
                  ],
                ),
              ),
            ),
            // The outcome rides below the face, outside the border, at
            // the tile's full width — the mockup's .dr small.
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                draw.isNew
                    ? context.l10n.flareDrawNew
                    : '+${grouped(draw.scripRefund)}',
                maxLines: 1,
                textAlign: TextAlign.center,
                style: OrionTypography.microLabel(
                  size: 11,
                  color: draw.isNew ? uiTheme.naniteGreen : uiTheme.creditGold,
                ),
              ),
            ),
          ],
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
    // The mockups centre the three cards vertically in the fan — the
    // shorter tilted sides are centred, not bottom-aligned.
    final sideTop = (height - sideHeight) / 2;
    final frontTop = (height - frontHeight) / 2;

    return SizedBox(
      key: const ValueKey('flare-fan'),
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: jinLeft,
            top: sideTop,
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
            top: sideTop,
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
            top: frontTop,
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
    this.nameWraps = false,
    this.captionBelow = false,
    this.nameSize = 16,
  }) : assert(slotWidth > 0 && slotHeight > 0);

  final Character character;

  /// The art's box, in logical pixels: the card paints the portrait in
  /// it — and, on the nameWraps result cards, the caption below grows
  /// the card past it.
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

  /// The result cards opt in: the name and outcome lay out as a caption
  /// and the name wraps at full size, so wrapping text is never clipped
  /// by the card. The fan keeps the default — the name scales to fit
  /// over the art.
  final bool nameWraps;

  /// Where the result caption paints: over the bottom of the art inside
  /// the slot box (the mockup's overlay — the default), or below the art
  /// with the card growing past it, for a wrapped caption the caller
  /// measured past the overlay budget.
  final bool captionBelow;

  /// The name's size on the result cards — the mockup's 16px solo
  /// portrait, 14px recruit cards. The fan scales its own name.
  final double nameSize;

  /// The caption's furniture below the art — its padding and the gap
  /// between the name and the outcome — shared with the callers'
  /// caption measure, which reserves exactly what paints.
  static const captionPad = EdgeInsets.fromLTRB(6, 6, 6, 8);
  static const captionGap = 2.0;

  /// The share of the art box the overlay caption may cover before the
  /// caller grows the card below the art: the mockup's caption rides the
  /// art's bottom, so a wrapped caption taller than this budget paints
  /// under the card instead of blanketing the portrait.
  static const captionOverlayBudget = 0.40;

  /// The overlay caption's bottom inset — the mockup's 8px.
  static const overlayBottomPad = 8.0;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final rankColor = character.rank.orionColor(uiTheme);
    final bevel = BeveledRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: rankColor.withValues(alpha: .8), width: 1.5),
    );
    final clipper = ShapeBorderClipper(
      shape: bevel,
      textDirection: Directionality.maybeOf(context),
    );
    // Decoded for the art box's largest coverage: the larger of the slot
    // width and 2/3 of its height covers the top-cropped art at the
    // device's pixel density.
    final art = OrionAtlasSprite(
      art: OrionArt.characterPortrait(character),
      cacheWidth:
          (math.max(slotWidth, slotHeight * 2 / 3) *
                  MediaQuery.devicePixelRatioOf(context))
              .ceil(),
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
    );
    final chip = Positioned(
      top: 4,
      left: chipCorner == _ChipCorner.topLeft ? 4 : null,
      right: chipCorner == _ChipCorner.topRight ? 4 : null,
      child: CharacterRankChip(rank: character.rank, size: 22),
    );
    if (!nameWraps) {
      // The fan's overlay: the name scales to fit over the art.
      final textScale = MediaQuery.textScalerOf(context).scale(11) / 11;
      return Semantics(
        label: semanticsLabel,
        child: ExcludeSemantics(
          child: SizedBox(
            width: slotWidth,
            height: slotHeight,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: uiTheme.hullBlack,
                shape: bevel,
              ),
              child: ClipPath(
                clipper: clipper,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    art,
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 44.0 * textScale,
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
                    chip,
                    Positioned(
                      left: nameInsets.left,
                      right: nameInsets.right,
                      bottom: 6,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          character.displayName(context.l10n),
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: OrionTypography.readout(
                            size: 16,
                            color: uiTheme.textPrimary,
                          ),
                        ),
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
    // The result cards' caption: at default text it rides the art's
    // bottom inside the slot box over a scrim — the mockup's overlay —
    // with the name wrapping at full size. The caller grows the card
    // (captionBelow) only when the wrapped text misses the overlay
    // budget, and the caption then paints below the art with the rank
    // edge wrapping art and caption alike — again painted last, over
    // the opaque sprite. Either way the text is never clipped by a
    // fixed box.
    final caption = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          character.displayName(context.l10n),
          softWrap: true,
          textAlign: TextAlign.center,
          style: OrionTypography.readout(
            size: nameSize,
            color: uiTheme.textPrimary,
          ),
        ),
        if (outcome != null) ...[
          const SizedBox(height: captionGap),
          // Wraps freely — text is never cut, and at the default scale
          // it is one line under the name.
          Text(
            outcome!,
            softWrap: true,
            textAlign: TextAlign.center,
            style: OrionTypography.microLabel(
              size: 10,
              color: outcomeColor ?? uiTheme.naniteGreen,
            ).copyWith(letterSpacing: 1.1),
          ),
        ],
      ],
    );
    if (!captionBelow) {
      return Semantics(
        label: semanticsLabel,
        child: ExcludeSemantics(
          child: SizedBox(
            width: slotWidth,
            height: slotHeight,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: uiTheme.hullBlack,
                shape: bevel,
              ),
              child: ClipPath(
                clipper: clipper,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    art,
                    // The scrim behind the caption — the budget-sized
                    // region the caption was measured to stay inside.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: slotHeight * captionOverlayBudget,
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
                    chip,
                    Positioned(
                      left: captionPad.left,
                      right: captionPad.right,
                      bottom: overlayBottomPad,
                      child: IgnorePointer(child: caption),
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
    // The grown card: the caption paints below the art and the card
    // grows with it.
    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          width: slotWidth,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(shape: bevel),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: uiTheme.hullBlack,
                shape: bevel,
              ),
              child: ClipPath(
                clipper: clipper,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: slotHeight,
                      child: Stack(fit: StackFit.expand, children: [art, chip]),
                    ),
                    Padding(padding: captionPad, child: caption),
                  ],
                ),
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
