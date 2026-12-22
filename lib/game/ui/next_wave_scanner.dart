import 'package:material_ui/material_ui.dart';

import '../l10n/character_text.dart';
import '../l10n/enemy_text.dart';
import '../l10n/l10n.dart';
import '../models/game_models.dart';
import '../util/format.dart';
import 'orion_atlas_sprite.dart';
import 'orion_surface.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'orion_primary_button.dart';

class NextWaveScanner extends StatefulWidget {
  const NextWaveScanner({
    super.key,
    required this.preview,
    required this.modifierTitles,
    required this.collapseRequested,
    required this.squad,
    this.onCollapsedTapIntercept,
    this.onExpandedChanged,
    this.onStartWave,
    this.collapsedGuideAnchorKey,
  });
  final WavePreview preview;

  /// The launched squad, in order — recommended counters render as the
  /// members who carry the recommended combat style, never as bare styles.
  final List<Character> squad;
  final List<String> modifierTitles;
  final bool collapseRequested;
  final bool Function(Offset globalPosition)? onCollapsedTapIntercept;
  final ValueChanged<bool>? onExpandedChanged;
  final VoidCallback? onStartWave;

  /// Optional first-mission guide anchor wrapped around the collapsed 48dp
  /// control; anchor keys wrap — `next-wave-scanner-collapsed` stays put.
  final Key? collapsedGuideAnchorKey;
  @override
  State<NextWaveScanner> createState() => _NextWaveScannerState();
}

class _NextWaveScannerState extends State<NextWaveScanner> {
  static const double _radarInset = 3;
  final _overlay = OverlayPortalController();
  bool _hasUnreadPreview = true;
  bool _tapIntercepted = false;
  bool _expanded = false;

  void _toggle() {
    if (widget.collapseRequested && !_expanded) return;
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _hasUnreadPreview = false;
      _overlay.show();
    } else {
      _overlay.hide();
    }
    widget.onExpandedChanged?.call(_expanded);
  }

  @override
  void didUpdateWidget(covariant NextWaveScanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = oldWidget.preview.waveNumber != widget.preview.waveNumber;
    if (changed) _hasUnreadPreview = true;
    if (_expanded && (changed || widget.collapseRequested)) {
      _expanded = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_expanded) _overlay.hide();
      });
    }
  }

  void _handleCollapsedTapUp(TapUpDetails details) {
    final box = context.findRenderObject()! as RenderBox;
    final local = box.globalToLocal(details.globalPosition);
    final onRadar =
        local.dx >= _radarInset &&
        local.dy >= _radarInset &&
        local.dx <= box.size.width - _radarInset &&
        local.dy <= box.size.height - _radarInset;
    if (!onRadar) {
      _tapIntercepted =
          widget.onCollapsedTapIntercept?.call(details.globalPosition) ?? false;
    }
  }

  void _handleCollapsedTap(VoidCallback toggle) {
    final intercepted = _tapIntercepted;
    _tapIntercepted = false;
    if (!intercepted && !widget.collapseRequested) toggle();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_expanded,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _expanded) _toggle();
    },
    child: OverlayPortal(
      overlayLocation: OverlayChildLocation.rootOverlay,
      controller: _overlay,
      overlayChildBuilder: (context) => !_expanded
          ? const SizedBox.shrink()
          : Positioned.fill(
              child: BlockSemantics(
                child: FocusScope(
                  autofocus: true,
                  child: WaveScannerScene(
                    preview: widget.preview,
                    squad: widget.squad,
                    modifierTitles: widget.modifierTitles,
                    onClose: _toggle,
                    onStartWave: widget.onStartWave == null
                        ? null
                        : () {
                            _toggle();
                            widget.onStartWave!();
                          },
                  ),
                ),
              ),
            ),
      child: IgnorePointer(
        ignoring: widget.collapseRequested,
        child: _expanded
            ? const SizedBox.square(dimension: 48)
            // First-mission guide anchor wraps the collapsed control (same
            // 48dp rect); the expanded placeholder carries no anchor.
            : _withGuideAnchor(_buildCollapsed(context, _toggle)),
      ),
    ),
  );

  /// Wraps the collapsed control with the optional first-mission guide
  /// anchor; null until the page supplies it, so behavior is unchanged.
  Widget _withGuideAnchor(Widget collapsed) =>
      widget.collapsedGuideAnchorKey == null
      ? collapsed
      : KeyedSubtree(key: widget.collapsedGuideAnchorKey, child: collapsed);

  Widget _buildCollapsed(BuildContext context, VoidCallback toggle) {
    final uiTheme = OrionUiTheme.of(context);
    final totalEnemyCount = widget.preview.groups.fold<int>(
      0,
      (total, group) => total + group.enemyCount,
    );
    final previewWaveTotal = widget.preview.missionWaveTotal;
    final l10n = context.l10n;
    final nextWaveLabel = previewWaveTotal == null
        ? l10n.scannerNextWave(widget.preview.waveNumber)
        : l10n.scannerNextWaveOf(widget.preview.waveNumber, previewWaveTotal);
    final unreadLabel = _hasUnreadPreview
        ? l10n.scannerCollapsedUnreadSemantics(nextWaveLabel, totalEnemyCount)
        : l10n.scannerCollapsedSemantics(nextWaveLabel, totalEnemyCount);

    return Semantics(
      key: const ValueKey('next-wave-scanner-collapsed-semantics'),
      container: true,
      button: true,
      enabled: !widget.collapseRequested,
      label: unreadLabel,
      onTap: widget.collapseRequested ? null : toggle,
      child: Tooltip(
        message: l10n.scannerExpand,
        excludeFromSemantics: true,
        child: ExcludeSemantics(
          // The gesture detector owns the full 48dp control (opaque), not just
          // the painted radar pixels: InkResponse's deferToChild behavior left
          // dead corners and border bands where a tap joined no gesture arena
          // at all — silently blocking the board cell underneath instead of
          // reaching either the scanner or, via the tap arbiter, the game.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _handleCollapsedTapUp,
            onTapCancel: () => _tapIntercepted = false,
            onTap: () => _handleCollapsedTap(toggle),
            child: SizedBox.square(
              key: const ValueKey('next-wave-scanner-collapsed'),
              dimension: 48,
              child: OrionSurface(
                role: OrionSurfaceRole.floating,
                padding: const EdgeInsets.all(_radarInset),
                radius: 12,
                child: OrionSurface(
                  role: OrionSurfaceRole.card,
                  padding: EdgeInsets.zero,
                  radius: 8,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.radar,
                        color: widget.collapseRequested
                            ? uiTheme.textMuted
                            : uiTheme.systemCyan,
                        size: 27,
                      ),
                      if (_hasUnreadPreview)
                        Positioned(
                          top: 5,
                          right: 5,
                          child: _UnreadBeacon(color: uiTheme.warningOrange),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnreadBeacon extends StatelessWidget {
  const _UnreadBeacon({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: .65), blurRadius: 5),
      ],
    ),
    child: const SizedBox.square(dimension: 7),
  );
}

/// Same preview and start-wave callback as the HUD, presented as scene 1c.
class WaveScannerScene extends StatelessWidget {
  const WaveScannerScene({
    super.key,
    required this.preview,
    required this.squad,
    required this.modifierTitles,
    required this.onClose,
    this.onStartWave,
  });
  final WavePreview preview;

  /// The launched squad — recommended counters render as members.
  final List<Character> squad;
  final List<String> modifierTitles;
  final VoidCallback onClose;
  final VoidCallback? onStartWave;

  @override
  Widget build(BuildContext context) {
    final t = OrionUiTheme.of(context);
    final largest = preview.groups.fold<int>(
      1,
      (n, g) => g.enemyCount > n ? g.enemyCount : n,
    );
    final bosses = preview.bossGroups;
    final previewWaveTotal = preview.missionWaveTotal;
    final traits = {
      ...preview.traits,
      for (final group in preview.groups) ...group.traits,
    };
    // Recommendations arrive as combat styles; the squad owns the identity,
    // so every recommended style expands to the member(s) carrying it.
    final recommendedMembers = [
      for (final member in squad)
        if (preview.recommendedTowerTypes.contains(member.style)) member,
    ];
    return Material(
      key: const ValueKey('next-wave-scanner-expanded'),
      color: t.voidBlack,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/reactor_rim_ui/backdrops/command-center.png',
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            errorBuilder: (context, error, stackTrace) =>
                const SizedBox.shrink(),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(gradient: orionScannerScrim),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 24, 16, 14),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: context.l10n.scannerCollapse,
                        autofocus: true,
                        onPressed: onClose,
                        icon: const Icon(Icons.close),
                      ),
                      Expanded(
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          children: [
                            OrionText.micro(
                              context.l10n.scannerInbound,
                              color: t.warningOrange,
                              size: 10,
                            ),
                            Semantics(
                              label: previewWaveTotal == null
                                  ? context.l10n.scannerNextWave(
                                      preview.waveNumber,
                                    )
                                  : context.l10n.scannerNextWaveSlash(
                                      preview.waveNumber,
                                      previewWaveTotal,
                                    ),
                              excludeSemantics: true,
                              child: OrionReadout(
                                value: '${preview.waveNumber}'.padLeft(2, '0'),
                                color: t.textPrimary,
                                denominator: previewWaveTotal == null
                                    ? null
                                    : '$previewWaveTotal',
                                size: 34,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OrionSurface(
                          role: OrionSurfaceRole.card,
                          padding: EdgeInsets.zero,
                          radius: 20,
                          child: Column(
                            children: [
                              Container(
                                width: double.infinity,
                                constraints: const BoxConstraints(
                                  minHeight: 148,
                                ),
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    18,
                                    14,
                                    10,
                                  ),
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      for (final (i, g)
                                          in preview.groups.indexed) ...[
                                        if (i > 0) const SizedBox(width: 10),
                                        Semantics(
                                          key: ValueKey('preview-group-$i'),
                                          label: context.l10n
                                              .previewGroupSemantics(
                                                g.enemyCount,
                                                g.label(context.l10n),
                                              ),
                                          excludeSemantics: true,
                                          child: Tooltip(
                                            message: g.label(context.l10n),
                                            child: ConstrainedBox(
                                              constraints: BoxConstraints(
                                                minWidth:
                                                    48 +
                                                    36 * g.enemyCount / largest,
                                              ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  OrionAtlasSprite(
                                                    art: OrionArt.previewGroup(
                                                      g,
                                                    ),
                                                    size: Size.square(
                                                      42 +
                                                          36 *
                                                              g.enemyCount /
                                                              largest,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  OrionReadout(
                                                    value: '×${g.enemyCount}',
                                                    color: t.textPrimary,
                                                    size: 17,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(height: 1),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: [
                                    for (final trait in traits)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _TraitBadge(trait: trait),
                                          const SizedBox(width: 4),
                                          OrionReadout(
                                            value:
                                                '×${preview.groups.where((g) => g.traits.contains(trait)).fold<int>(0, (n, g) => n + g.enemyCount)}',
                                            color: t.textPrimary,
                                            size: 12,
                                          ),
                                        ],
                                      ),
                                    if (preview.clearBonus > 0)
                                      Semantics(
                                        label: context.l10n
                                            .previewClearBonusSemantics(
                                              preview.clearBonus,
                                            ),
                                        excludeSemantics: true,
                                        child: OrionText.micro(
                                          context.l10n.scannerClear(
                                            preview.clearBonus,
                                          ),
                                          color: t.creditGold,
                                          size: 10,
                                        ),
                                      ),
                                    if (preview.enemyHealthMultiplier > 1)
                                      Semantics(
                                        label: context.l10n
                                            .scannerEnemyHealthSemantics(
                                              percent(
                                                preview.enemyHealthMultiplier -
                                                    1,
                                              ),
                                            ),
                                        excludeSemantics: true,
                                        child: OrionText.micro(
                                          context.l10n.scannerEnemyHealth(
                                            percent(
                                              preview.enemyHealthMultiplier - 1,
                                            ),
                                          ),
                                          color: t.warningOrange,
                                          size: 10,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final boss in bosses)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: OrionSurface(
                              role: OrionSurfaceRole.card,
                              child: Row(
                                children: [
                                  OrionAtlasSprite(
                                    art: OrionArt.previewGroup(boss),
                                    size: const Size.square(120),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        OrionText.micro(
                                          context.l10n.scannerBossHeading(
                                            preview.waveNumber,
                                          ),
                                          color: t.systemViolet,
                                          size: 10,
                                        ),
                                        OrionTitle(
                                          boss.label(context.l10n),
                                          color: t.textPrimary,
                                          size: 22,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (recommendedMembers.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          OrionText.micro(
                            context.l10n.scannerRecommendedCounters,
                            size: 10,
                            color: t.textMuted,
                          ),
                          const SizedBox(height: 10),
                          Semantics(
                            container: true,
                            explicitChildNodes: true,
                            label: context.l10n.scannerRecommendedSemantics(
                              recommendedMembers
                                  .map((m) => m.displayName(context.l10n))
                                  .join(context.l10n.commonListSeparator),
                            ),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final member in recommendedMembers)
                                  SizedBox(
                                    width: 108,
                                    child: OrionSurface(
                                      role: OrionSurfaceRole.card,
                                      padding: const EdgeInsets.all(8),
                                      child: Column(
                                        children: [
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: Icon(
                                              Icons.check,
                                              size: 18,
                                              color: t.naniteGreen,
                                            ),
                                          ),
                                          OrionAtlasSprite(
                                            art: OrionArt.characterFace(member),
                                            size: const Size.square(56),
                                            cacheWidth: 112,
                                          ),
                                          OrionText.micro(
                                            member.displayName(context.l10n),
                                            color: t.textMuted,
                                            size: 10,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        if (modifierTitles.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Semantics(
                              label: context.l10n.scannerModifiersSemantics(
                                modifierTitles.join(
                                  context.l10n.commonListSeparator,
                                ),
                              ),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final title in modifierTitles)
                                    OrionText.micro(
                                      title,
                                      color: t.warningOrange,
                                      size: 10,
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: OrionPrimaryButton(
                    label: context.l10n.scannerStartWave,
                    icon: Icons.play_arrow,
                    onPressed: onStartWave,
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

String _traitSemanticLabel(AppLocalizations l10n, EnemyTrait trait) =>
    l10n.scannerTraitSemantics(trait.label(l10n));

class _TraitBadge extends StatelessWidget {
  const _TraitBadge({required this.trait});

  final EnemyTrait trait;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    final art = OrionArt.trait(trait);
    return Semantics(
      image: true,
      label:
          art?.semanticLabel(context.l10n) ??
          _traitSemanticLabel(context.l10n, trait),
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: uiTheme.panelRaised,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: uiTheme.frameSteel),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2.5),
            child: art != null
                ? OrionAtlasSprite(art: art, size: const Size.square(17))
                : Icon(
                    switch (trait) {
                      EnemyTrait.swarm => Icons.change_history,
                      EnemyTrait.heavy => Icons.square,
                      EnemyTrait.armored ||
                      EnemyTrait.shielded ||
                      EnemyTrait.regen => Icons.help_outline,
                    },
                    size: 17,
                    color: uiTheme.warningOrange,
                  ),
          ),
        ),
      ),
    );
  }
}
