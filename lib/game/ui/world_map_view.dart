import 'package:material_ui/material_ui.dart';

import '../campaign/campaign_progress.dart';
import '../campaign/stage_definition.dart';
import '../l10n/l10n.dart';
import '../l10n/stage_text.dart';
import '../rules/stage_modifier_rules.dart';
import 'campaign_presentation.dart';
import 'character_detail_parts.dart';
import 'orion_atlas_sprite.dart';
import 'orion_primary_button.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'sector_map_layout.dart';

/// The shortest the plot may render: when the panel and Deploy leave less
/// than this, the whole column scrolls instead of squeezing the map.
const double _plotFloorHeight = 240;

/// A star chart that bounces (iOS) or stretches (Android) reads as broken
/// chrome when nothing overflows — and even when it does, the clipped
/// nodes already signal "there is more". Edge drags stay inert.
class _NoOverscrollBehavior extends ScrollBehavior {
  const _NoOverscrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// The route map: a plot of the campaign's stages, a panel for the selected
/// route and the Deploy action. Tapping a node only selects it — Deploy
/// opens the briefing, and reads the selection, busy flag and lock when it
/// fires rather than when it was drawn.
class WorldMapView extends StatefulWidget {
  const WorldMapView({
    super.key,
    required this.stages,
    required this.progress,
    this.campaignModifiers,
    required this.isBusy,
    required this.onDeploy,
  });

  final List<StageDefinition> stages;
  final CampaignProgress progress;
  final CampaignModifiers? campaignModifiers;

  /// A campaign save or reset in flight: Deploy shows its saving state and
  /// stays inert, while nodes remain selectable.
  final bool isBusy;

  /// Opens the selected route's briefing. Called only for an unlocked
  /// route while not busy.
  final ValueChanged<StageDefinition> onDeploy;

  @override
  State<WorldMapView> createState() => _WorldMapViewState();
}

class _WorldMapViewState extends State<WorldMapView> {
  String? _selectedStageId;
  String? _recommendedStageId;

  /// The route Deploy would launch: the tapped selection while it still
  /// exists and the recommended route has not moved; otherwise the
  /// recommended route itself. Called from build and from the Deploy
  /// handler, so both resolve identically at fire time.
  StageDefinition? _resolveSelection() {
    final recommended = widget.progress.recommendedStage(widget.stages);
    final recommendedId = recommended?.id;
    final byId = {for (final stage in widget.stages) stage.id: stage};
    var selected = _selectedStageId == null ? null : byId[_selectedStageId];
    if (selected == null || _recommendedStageId != recommendedId) {
      selected = recommended;
      _selectedStageId = recommendedId;
    }
    _recommendedStageId = recommendedId;
    return selected;
  }

  void _select(StageDefinition stage) {
    if (_selectedStageId == stage.id) return;
    setState(() => _selectedStageId = stage.id);
  }

  /// Re-reads the selection, busy flag and lock at fire time — never the
  /// values the button was last drawn with — so two taps inside one frame
  /// dispatch only the route selected when Deploy is pressed, and nothing
  /// when that route is locked or a save is in flight.
  void _deploySelected() {
    if (widget.isBusy) return;
    final stage = _resolveSelection();
    if (stage == null) return;
    if (widget.progress.statusFor(stage) == StageProgressStatus.locked) {
      return;
    }
    widget.onDeploy(stage);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stages.isEmpty) return const SizedBox.shrink();
    final selected = _resolveSelection();
    final cacheWidth = _stageArtCacheWidth(context);
    return SafeArea(
      child: Stack(
        children: [
          // The backdrop fills the whole map slot, not just the plot, so
          // the art stays continuous behind the panel and Deploy.
          const Positioned.fill(child: _MapBackdrop()),
          ScrollConfiguration(
            behavior: const _NoOverscrollBehavior(),
            child: CustomScrollView(
              physics: const ClampingScrollPhysics(),
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Column(
                    children: [
                      Expanded(
                        child: _MapPlot(
                          key: const ValueKey('world-map-plot'),
                          stages: widget.stages,
                          progress: widget.progress,
                          selectedStageId: selected?.id,
                          cacheWidth: cacheWidth,
                          hasChallengeBadge:
                              widget.campaignModifiers?.hasChallengeBadge ==
                              true,
                          onStageTap: _select,
                        ),
                      ),
                      if (selected != null) ...[
                        _SelectedRoutePanel(
                          stage: selected,
                          campaignModifiers:
                              widget.campaignModifiers ??
                              CampaignModifiers.empty,
                          cacheWidth: cacheWidth,
                        ),
                        _DeployButton(
                          stage: selected,
                          stages: widget.stages,
                          progress: widget.progress,
                          isBusy: widget.isBusy,
                          onDeploy: _deploySelected,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Every stage picture on the map — nodes and the panel — decodes at the
/// same width so each route is decoded once and a node that changes size
/// does not decode it again. The panel picture, the largest use, sets it:
/// 80 logical px times the device pixel ratio.
int _stageArtCacheWidth(BuildContext context) =>
    (80 * MediaQuery.devicePixelRatioOf(context)).round();

/// The plot's own scroll-free region: the map content gets the full plot.
/// The backdrop lives one level up, behind the whole column, so the art
/// stays continuous under the panel and Deploy. The delegate reports the
/// height it is given, or the 240 px floor while the sliver probes the
/// column's intrinsic height.
class _MapPlot extends StatelessWidget {
  const _MapPlot({
    super.key,
    required this.stages,
    required this.progress,
    required this.selectedStageId,
    required this.cacheWidth,
    required this.hasChallengeBadge,
    required this.onStageTap,
  });

  final List<StageDefinition> stages;
  final CampaignProgress progress;
  final String? selectedStageId;
  final int cacheWidth;
  final bool hasChallengeBadge;
  final ValueChanged<StageDefinition> onStageTap;

  static const _contentId = 'content';

  @override
  Widget build(BuildContext context) {
    // The sliver asks the column for its intrinsic height; the delegate
    // reports the 240 px floor for that unbounded probe, so the column
    // scrolls instead of squeezing the plot to nothing at large text.
    return CustomMultiChildLayout(
      delegate: _MapPlotDelegate(),
      children: [
        LayoutId(
          id: _contentId,
          child: _MapPlotContent(
            stages: stages,
            progress: progress,
            selectedStageId: selectedStageId,
            cacheWidth: cacheWidth,
            hasChallengeBadge: hasChallengeBadge,
            onStageTap: onStageTap,
          ),
        ),
      ],
    );
  }
}

class _MapPlotDelegate extends MultiChildLayoutDelegate {
  _MapPlotDelegate();

  @override
  Size getSize(BoxConstraints constraints) {
    // The sliver's intrinsic-height probe arrives with an unbounded
    // height; report the floor so the column keeps a finite minimum and
    // the plot never renders shorter than 240 px.
    final height = constraints.maxHeight.isFinite
        ? constraints.maxHeight
        : _plotFloorHeight;
    return Size(constraints.maxWidth, height);
  }

  @override
  void performLayout(Size size) {
    if (hasChild(_MapPlot._contentId)) {
      layoutChild(_MapPlot._contentId, BoxConstraints.tight(size));
      positionChild(_MapPlot._contentId, Offset.zero);
    }
  }

  @override
  bool shouldRelayout(covariant _MapPlotDelegate oldDelegate) => false;
}

/// The map art cover-fitted behind the whole map view under a lighter,
/// even scrim — the snow stays visible where the old bottom-heavy
/// gradient hid it.
class _MapBackdrop extends StatelessWidget {
  const _MapBackdrop();

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Stack(
      key: const ValueKey('world-map-backdrop'),
      fit: StackFit.expand,
      children: [
        ColoredBox(color: uiTheme.voidBlack),
        // ponytail: square art, so any square child size cover-fits correctly;
        // recompute from the decoded image if the asset ever stops being 1:1.
        FittedBox(
          key: const ValueKey('world-map-backdrop-art'),
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox.square(
            dimension: 640,
            child: OrionAtlasSprite(
              art: OrionArt.scene(OrionSceneArt.worldMap),
              size: const Size.square(640),
            ),
          ),
        ),
        DecoratedBox(
          key: const ValueKey('world-map-scrim'),
          decoration: BoxDecoration(
            color: uiTheme.voidBlack.withValues(alpha: 0.42),
          ),
        ),
      ],
    );
  }
}

/// Routes, stage nodes and the Challenge Badge star, all placed by
/// [SectorMapLayout] for the plot size the delegate hands down.
class _MapPlotContent extends StatelessWidget {
  const _MapPlotContent({
    required this.stages,
    required this.progress,
    required this.selectedStageId,
    required this.cacheWidth,
    required this.hasChallengeBadge,
    required this.onStageTap,
  });

  final List<StageDefinition> stages;
  final CampaignProgress progress;
  final String? selectedStageId;
  final int cacheWidth;
  final bool hasChallengeBadge;
  final ValueChanged<StageDefinition> onStageTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final layout = SectorMapLayout.fromStages(
          stages: stages,
          size: size,
          progress: progress,
        );
        return Stack(
          // Nothing may paint past the plot: node shadows, the selection
          // glow and the route dashes all live inside it by contract, and
          // this clip is the backstop that keeps stray paint off the panel.
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: CustomPaint(
                key: const ValueKey('sector-route-layer'),
                painter: SectorRoutePainter(
                  routes: SectorMapLayout.routes(stages),
                  nodes: layout.nodesById,
                ),
              ),
            ),
            for (final stage in stages)
              Positioned.fromRect(
                rect: layout.nodesById[stage.id]!.hitRect,
                child: _StageNode(
                  key: ValueKey('sector-stage-${stage.id}'),
                  node: layout.nodesById[stage.id]!,
                  status: progress.statusFor(stage),
                  result: progress.resultFor(stage.id),
                  isSelected: stage.id == selectedStageId,
                  cacheWidth: cacheWidth,
                  onTap: () => onStageTap(stage),
                ),
              ),
            if (hasChallengeBadge)
              const Positioned(
                top: 10,
                right: 10,
                child: _ChallengeBadgeStar(),
              ),
          ],
        );
      },
    );
  }
}

/// One route node: the stage's key art in a circle ringed by its status or
/// medal colour, a single bottom-edge badge, and the cyan selection ring
/// and glow when selected. The whole [SectorMapNode.hitRect] — the tap
/// square grown to the badge's bottom edge — is the tap target, locked
/// routes included.
class _StageNode extends StatefulWidget {
  const _StageNode({
    super.key,
    required this.node,
    required this.status,
    required this.result,
    required this.isSelected,
    required this.cacheWidth,
    required this.onTap,
  });

  final SectorMapNode node;
  final StageProgressStatus status;
  final StageResult? result;
  final bool isSelected;
  final int cacheWidth;
  final VoidCallback onTap;

  @override
  State<_StageNode> createState() => _StageNodeState();
}

class _StageNodeState extends State<_StageNode> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final node = widget.node;
    final status = widget.status;
    final result = widget.result;
    final stage = node.stage;
    final isLocked = status == StageProgressStatus.locked;
    final isCleared = status == StageProgressStatus.cleared;
    final rewardLabel = stage.rewardLabel(l10n, isCleared: isCleared);
    // A committed clear is the only path to owning the stage's blueprint,
    // so the node's own cleared status is the Recovered/Locked signal.
    final blueprintLabel = stage.blueprint == null
        ? null
        : isCleared
        ? l10n.mapNodeBlueprintRecovered
        : l10n.mapNodeBlueprintLocked;
    final semanticsLabel = [
      stage.name(l10n),
      stage.isMainPath ? l10n.mapNodeMainMission : l10n.mapNodeOptionalMission,
      if (isCleared && result != null)
        l10n.mapNodeMedal(result.medal.label(l10n))
      else
        _statusLabel(l10n, status),
      ?rewardLabel,
      ?blueprintLabel,
    ].join(' • ');

    final tapOrigin = node.tapRect.topLeft;
    return Semantics(
      button: true,
      enabled: true,
      selected: widget.isSelected,
      focusable: true,
      focused: _focused,
      label: semanticsLabel,
      onTap: widget.onTap,
      onFocus: _focusNode.requestFocus,
      excludeSemantics: true,
      child: Tooltip(
        message: semanticsLabel,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            focusNode: _focusNode,
            onTap: widget.onTap,
            onFocusChange: (focused) => setState(() => _focused = focused),
            borderRadius: BorderRadius.circular(node.tapRect.width / 2),
            splashColor: uiTheme.systemCyan.withValues(alpha: 0.20),
            highlightColor: uiTheme.systemCyan.withValues(alpha: 0.10),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (widget.isSelected)
                  Positioned.fromRect(
                    rect: node.glowRect.translate(-tapOrigin.dx, -tapOrigin.dy),
                    child: _SelectionGlow(
                      key: ValueKey('sector-stage-${stage.id}-glow'),
                      diameter: node.diameter,
                    ),
                  ),
                Positioned.fromRect(
                  rect: node.nodeRect.translate(-tapOrigin.dx, -tapOrigin.dy),
                  child: _StageDisc(
                    stage: stage,
                    diameter: node.diameter,
                    borderColor: _statusColor(uiTheme, status, result),
                    isLocked: isLocked,
                    cacheWidth: widget.cacheWidth,
                  ),
                ),
                if (_focused)
                  Positioned.fromRect(
                    rect: node.nodeRect
                        .translate(-tapOrigin.dx, -tapOrigin.dy)
                        .inflate(1.5),
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: ValueKey('sector-stage-${stage.id}-focus'),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: uiTheme.textPrimary,
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned.fromRect(
                  rect: node.badgeRect.translate(-tapOrigin.dx, -tapOrigin.dy),
                  child: _StageBadge(status: status, result: result),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The cyan ring and glow marking the selected route. It paints inside
/// [SectorMapNode.glowRect] — the node disc plus [SectorMapLayout
/// .glowPadding] on every side — so the reference's three-layer ring
/// (dark separator, ice ring, cyan falloff) is compressed into the 10 px
/// the layout reserves and can never spill past it or the plot.
class _SelectionGlow extends StatelessWidget {
  const _SelectionGlow({super.key, required this.diameter});

  /// The selected node's disc diameter; the glow rect is that disc plus
  /// the shared padding, so the node radius is half of [glowRect]'s
  /// inset.
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return CustomPaint(
      painter: _SelectionGlowPainter(
        nodeRadius: diameter / 2,
        ringColor: orionSelectionRing,
        glowColor: uiTheme.systemCyan,
      ),
    );
  }
}

class _SelectionGlowPainter extends CustomPainter {
  const _SelectionGlowPainter({
    required this.nodeRadius,
    required this.ringColor,
    required this.glowColor,
  });

  final double nodeRadius;
  final Color ringColor;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // glowRect is square: its radius is the node radius plus the padding,
    // and the falloff reaches zero exactly at the reservation's edge.
    final glowRadius = size.shortestSide / 2;
    canvas.drawCircle(
      center,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          // The fade starts at the node's own edge — nodeRadius over
          // glowRadius — so the glow spends the whole 10 px reservation,
          // then reaches zero exactly at the reservation's edge. The flat
          // inner region hides behind the node art drawn over it.
          colors: [
            glowColor.withValues(alpha: 0.5),
            glowColor.withValues(alpha: 0.0),
          ],
          stops: [nodeRadius / glowRadius, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // The dark separator just off the disc edge, then the ice ring —
    // the reference's 3 px / 5 px pair at the reservation's scale.
    canvas.drawCircle(
      center,
      nodeRadius + 2.2,
      ring
        ..strokeWidth = 1.6
        ..color = ringColor,
    );
    canvas.drawCircle(
      center,
      nodeRadius + 4.2,
      ring
        ..strokeWidth = 2
        ..color = glowColor,
    );
  }

  @override
  bool shouldRepaint(covariant _SelectionGlowPainter oldDelegate) {
    return oldDelegate.nodeRadius != nodeRadius ||
        oldDelegate.ringColor != ringColor ||
        oldDelegate.glowColor != glowColor;
  }
}

/// The circular stage portrait: key art cover-fit inside the status ring.
/// Locked art is desaturated and darkened.
class _StageDisc extends StatelessWidget {
  const _StageDisc({
    required this.stage,
    required this.diameter,
    required this.borderColor,
    required this.isLocked,
    required this.cacheWidth,
  });

  final StageDefinition stage;
  final double diameter;
  final Color borderColor;
  final bool isLocked;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    Widget art = OrionAtlasSprite(
      art: OrionArt.stage(stage, crop: OrionStageArtCrop.mapSquare),
      size: Size.square(diameter),
      cacheWidth: cacheWidth,
      fit: BoxFit.cover,
      alignment: Alignment.center,
    );
    if (isLocked) {
      art = Stack(
        fit: StackFit.expand,
        children: [
          ColorFiltered(colorFilter: orionLockDesaturate, child: art),
          ColoredBox(color: uiTheme.voidBlack.withValues(alpha: 0.55)),
        ],
      );
    }
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: uiTheme.hullBlack,
        border: Border.all(color: borderColor, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: uiTheme.voidBlack.withValues(alpha: 0.55),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(child: art),
    );
  }
}

/// The one badge pinned to a node's bottom edge: a lock while locked, a
/// map pin while open, the best medal once cleared.
class _StageBadge extends StatelessWidget {
  const _StageBadge({required this.status, required this.result});

  final StageProgressStatus status;
  final StageResult? result;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final (icon, color, edge) = switch (status) {
      StageProgressStatus.locked => (
        Icons.lock_rounded,
        uiTheme.textMuted,
        uiTheme.frameSteel,
      ),
      StageProgressStatus.cleared when result != null => (
        medalIcon(result!.medal),
        medalColor(uiTheme, result!.medal),
        medalColor(uiTheme, result!.medal),
      ),
      StageProgressStatus.cleared => (
        Icons.check_circle,
        uiTheme.naniteGreen,
        uiTheme.naniteGreen,
      ),
      StageProgressStatus.unlocked => (
        Icons.place_rounded,
        uiTheme.systemCyan,
        uiTheme.systemCyan,
      ),
    };
    return Container(
      width: SectorMapLayout.badgeDiameter,
      height: SectorMapLayout.badgeDiameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: uiTheme.hullBlack,
        border: Border.all(color: edge, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: uiTheme.voidBlack.withValues(alpha: 0.6),
            blurRadius: 6,
          ),
        ],
      ),
      child: Icon(icon, size: 13, color: color),
    );
  }
}

/// The earned Challenge Badge: a small star in the plot's empty top-right
/// corner, the only place it shows.
class _ChallengeBadgeStar extends StatelessWidget {
  const _ChallengeBadgeStar();

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final label = context.l10n.mapChallengeBadgeEarned;
    return Semantics(
      label: label,
      // The Tooltip's own semantics would announce the same string a
      // second time; the outer label is the single owner.
      child: ExcludeSemantics(
        child: Tooltip(
          message: label,
          child: Icon(
            Icons.stars_rounded,
            size: 18,
            color: uiTheme.systemViolet,
            shadows: [Shadow(color: uiTheme.voidBlack, blurRadius: 6)],
          ),
        ),
      ),
    );
  }
}

/// The selected route's panel: its key art, name, wave count and Hearth
/// health, read as one sentence by screen readers.
class _SelectedRoutePanel extends StatelessWidget {
  const _SelectedRoutePanel({
    required this.stage,
    required this.campaignModifiers,
    required this.cacheWidth,
  });

  final StageDefinition stage;
  final CampaignModifiers campaignModifiers;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final l10n = context.l10n;
    final compact = isCompactViewport(context);
    final pictureSize = compact ? const Size(54, 46) : const Size(80, 64);
    final startingHull = StageModifierRules.effectiveStartingBaseHealth(
      campaignAdjustedBaseHealth: campaignModifiers.adjustedStartingBaseHealth,
      stageModifiers: stage.modifiers,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: OrionSurface(
        key: const ValueKey('map-selected-panel'),
        role: OrionSurfaceRole.sheet,
        // Compact heights shave the sheet's vertical padding so the column
        // still fits without scrolling; the picture and text keep their
        // required sizes.
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
            : const EdgeInsets.all(12),
        child: Semantics(
          label: l10n.mapPanelSemantics(
            stage.name(l10n),
            stage.waves.length,
            startingHull,
          ),
          excludeSemantics: true,
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: pictureSize.width,
                  height: pictureSize.height,
                  decoration: BoxDecoration(
                    border: Border.all(color: orionArtFrame, width: 1.5),
                  ),
                  child: OrionAtlasSprite(
                    art: OrionArt.stage(
                      stage,
                      crop: OrionStageArtCrop.mapSquare,
                    ),
                    size: pictureSize,
                    cacheWidth: cacheWidth,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      stage.name(l10n).toUpperCase(),
                      style: OrionTypography.readout(
                        // The reference sets the name at 20 and drops to
                        // 16 only below the compact breakpoint.
                        size: compact ? 16 : 20,
                        color: uiTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        // Both metric icons take the reference's ice.
                        Icon(Icons.waves, size: 16, color: uiTheme.systemCyan),
                        const SizedBox(width: 4),
                        Text(
                          '${stage.waves.length}',
                          style: OrionTypography.readout(
                            size: 14,
                            color: uiTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          Icons.shield_outlined,
                          size: 16,
                          color: uiTheme.systemCyan,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$startingHull',
                          style: OrionTypography.readout(
                            size: 14,
                            color: uiTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Deploy for the selected route: the bevelled gold action in its enabled,
/// locked and saving states. The handler re-checks everything at fire
/// time, so the button only has to draw the state it was built with.
class _DeployButton extends StatelessWidget {
  const _DeployButton({
    required this.stage,
    required this.stages,
    required this.progress,
    required this.isBusy,
    required this.onDeploy,
  });

  final StageDefinition stage;
  final List<StageDefinition> stages;
  final CampaignProgress progress;
  final bool isBusy;
  final VoidCallback onDeploy;

  /// "Clear {stage} to unlock" naming the first dependency still unmet —
  /// the route whose clear opens this one. A locked stage always has one;
  /// the fallback only guards fixtures whose dependencies are not in
  /// [stages].
  String _unlockReason(AppLocalizations l10n) {
    final byId = {for (final candidate in stages) candidate.id: candidate};
    for (final dependency in stage.unlockDependencies) {
      final unlocker = byId[dependency];
      if (unlocker != null && !progress.isCleared(unlocker.id)) {
        return l10n.mapUnlockReason(unlocker.name(l10n));
      }
    }
    return l10n.campaignStageLocked(stage.name(l10n));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locked = progress.statusFor(stage) == StageProgressStatus.locked;
    if (locked) {
      final reason = _unlockReason(l10n);
      final lockedLabel = l10n.commonStatusLocked.toUpperCase();
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        // The drawn-locked button stays disabled for sight and semantics,
        // but a same-frame re-selection must still reach the fire-time
        // guard: tap an open node then this still-drawn-locked Deploy
        // before the next frame and the route must launch. The gesture
        // only forwards to that guard, which re-checks lock and busy
        // itself, so a still-locked selection dispatches nothing.
        // excludeFromSemantics keeps the forwarding pointer path from
        // adding an unlabeled actionable node on top of the disabled
        // button's own label.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onDeploy,
          child: OrionPrimaryButton(
            key: const ValueKey('map-deploy-button'),
            label: lockedLabel,
            icon: Icons.lock_rounded,
            height: 56,
            subline: reason,
            semanticsLabel: l10n.flarePackStateSemantics(lockedLabel, reason),
            onPressed: null,
            bevelled: true,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: OrionPrimaryButton(
        key: const ValueKey('map-deploy-button'),
        label: l10n.mapDeploy,
        icon: Icons.play_arrow_rounded,
        height: 56,
        loading: isBusy,
        subline: isBusy ? l10n.commonSaving : null,
        semanticsLabel: isBusy
            ? l10n.flarePackStateSemantics(l10n.mapDeploy, l10n.commonSaving)
            : l10n.mapDeploySemantics(stage.name(l10n)),
        onPressed: onDeploy,
        bevelled: true,
      ),
    );
  }
}

/// The painted connections between stages: every route gets the same pale
/// dashed line, each end trimmed just past its node's edge so the dashes
/// never touch the art.
class SectorRoutePainter extends CustomPainter {
  const SectorRoutePainter({required this.routes, required this.nodes});

  final List<SectorRoute> routes;
  final Map<String, SectorMapNode> nodes;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = orionRouteDash
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    for (final route in routes) {
      final from = nodes[route.from.id];
      final to = nodes[route.to.id];
      if (from == null || to == null) continue;
      final delta = to.center - from.center;
      final distance = delta.distance;
      if (distance == 0) continue;
      final direction = delta / distance;
      final start = from.center + direction * (from.diameter / 2 + 4);
      final end = to.center - direction * (to.diameter / 2 + 4);
      _drawDashedLine(canvas, start, end, line, dash: 7, gap: 6);
    }
  }

  @override
  bool shouldRepaint(covariant SectorRoutePainter oldDelegate) {
    if (oldDelegate.nodes.length != nodes.length) {
      return true;
    }
    for (final entry in nodes.entries) {
      final previous = oldDelegate.nodes[entry.key];
      if (previous == null ||
          previous.center != entry.value.center ||
          previous.diameter != entry.value.diameter) {
        return true;
      }
    }
    return false;
  }
}

void _drawDashedLine(
  Canvas canvas,
  Offset start,
  Offset end,
  Paint paint, {
  required double dash,
  required double gap,
}) {
  final delta = end - start;
  final distance = delta.distance;
  if (distance == 0) return;
  final direction = delta / distance;
  var travelled = 0.0;
  while (travelled < distance) {
    final segmentEnd = (travelled + dash).clamp(0.0, distance);
    canvas.drawLine(
      start + (direction * travelled),
      start + (direction * segmentEnd),
      paint,
    );
    travelled += dash + gap;
  }
}

Color _statusColor(
  OrionUiTheme uiTheme,
  StageProgressStatus status,
  StageResult? result,
) {
  if (status == StageProgressStatus.cleared && result != null) {
    return medalColor(uiTheme, result.medal);
  }
  return switch (status) {
    StageProgressStatus.cleared => uiTheme.naniteGreen,
    StageProgressStatus.unlocked => orionOpenNodeBorder,
    StageProgressStatus.locked => orionLockedNodeBorder,
  };
}

String _statusLabel(AppLocalizations l10n, StageProgressStatus status) {
  return switch (status) {
    StageProgressStatus.cleared => l10n.commonStatusCleared,
    StageProgressStatus.unlocked => l10n.mapStatusOpen,
    StageProgressStatus.locked => l10n.commonStatusLocked,
  };
}
