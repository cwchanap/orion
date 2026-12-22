import 'package:material_ui/material_ui.dart';

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../l10n/stage_modifier_text.dart';
import '../l10n/tower_text.dart';
import '../models/game_models.dart';
import 'acquired_run_module_control.dart';
import 'command_toast.dart';
import 'mission_command_dock.dart';
import 'mission_command_hud.dart';
import 'next_wave_scanner.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'orion_surface.dart';
import 'hold_to_salvage.dart';

/// Horizontal padding for the top mission overlay band.
const double _commandDeckPadding = 12;

/// Vertical band the Fit chip occupies at the viewport's bottom-right:
/// the 48dp chip plus its 12dp inset. The radial clamps above this band
/// while Fit is visible, so the two never share hit area.
const double _boardFitBand = 48 + 12;

/// The mission's full-screen chrome: the status band, next-wave scanner,
/// toast, and command dock composed over the board. Presentation only — it
/// owns no game reference; every interaction is forwarded through the
/// constructor callbacks.
///
/// The root is a layout-only [LayoutBuilder]/[Stack]: it paints nothing and
/// never hit-tests outside the positioned control bands, so taps on empty
/// chrome space fall through to the board beneath.
class MissionChrome extends StatefulWidget {
  const MissionChrome({
    super.key,
    required this.snapshot,
    required this.onBoardTapIntercept,
    required this.onWorldMap,
    required this.onStartWave,
    required this.onTogglePause,
    required this.onSpeedSelected,
    required this.onToggleAutoStart,
    required this.onPlaceTower,
    required this.onUpgrade,
    required this.onTargetingChanged,
    required this.onSell,
    this.onLevelUp,
    this.hideToast = false,
    this.onRecallHint,
    this.onPlacementPreviewEvent,
    this.towerAnchor,
    this.onInspectTower,
    this.onBoardViewportChanged,
    this.cameraListenable,
    this.isBoardZoomed,
    this.onResetBoardCamera,
    this.selectedTowerAnchor,
    this.towerCardGuideAnchor,
    this.waveGuideAnchorKey,
    this.upgradeGuideAnchorKey,
    this.targetingGuideAnchorKey,
    this.scannerGuideAnchorKey,
  });

  final GameSnapshot snapshot;
  final ValueChanged<Rect>? onBoardViewportChanged;
  final Offset? towerAnchor;
  final VoidCallback? onInspectTower;

  /// Camera presentation listenable. Only the Fit chip and the radial
  /// layout subscribe to it (scoped [ListenableBuilder]s below), so a
  /// camera tick never rebuilds this chrome wholesale — HUD, toast, dock
  /// and viewport measurement stay untouched. Null in static fixtures.
  final Listenable? cameraListenable;

  /// Live zoomed flag for the Fit chip; read inside its scoped builder so
  /// it follows camera ticks without a snapshot rebuild. Null keeps Fit
  /// hidden.
  final bool Function()? isBoardZoomed;

  /// Resets the board camera exactly to fit. Null hides the Fit chip.
  final VoidCallback? onResetBoardCamera;

  /// Live anchor for the selected member's radial. When supplied it wins
  /// over the static [towerAnchor] (the preserved fixture input) and may
  /// return null mid-dismissal, which hides the radial for that frame.
  final Offset? Function()? selectedTowerAnchor;

  /// Arbiter for taps over board cells: the collapsed scanner band and the
  /// idle dock forward board-area taps here so the board handles them.
  final bool Function(Offset globalPosition) onBoardTapIntercept;
  final VoidCallback onWorldMap;
  final VoidCallback onStartWave;
  final VoidCallback onTogglePause;
  final ValueChanged<double> onSpeedSelected;
  final VoidCallback onToggleAutoStart;
  final ValueChanged<Character> onPlaceTower;
  final VoidCallback onUpgrade;
  final ValueChanged<TowerTargetingMode> onTargetingChanged;
  final VoidCallback onSell;

  /// Buys one permanent profile level for the selected member. Null (or a
  /// denied gate inside) leaves the action disabled below the profile cap —
  /// never a second MAX. The page passes a closure over the rendered
  /// selection; the game revalidates the displayed level before charging.
  final VoidCallback? onLevelUp;

  /// Hides the chrome toast while the member inspector is open: the modal
  /// shows the same snapshot feedback above its own sheet instead, so one
  /// message never appears twice.
  final bool hideToast;

  /// Tells the player that Recall needs a hold, after a short tap on it.
  final VoidCallback? onRecallHint;

  /// Closed scene-1e drag-preview event family, forwarded from the dock to
  /// the page. Presentation only — the page maps events onto the game.
  final ValueChanged<TowerPlacementPreviewEvent>? onPlacementPreviewEvent;

  /// Optional first-mission guide anchors, forwarded to the dock/radial/
  /// scanner owners. Anchor keys WRAP existing surfaces — they never replace
  /// gameplay ValueKeys — and stay null unless the page supplies them.
  final TowerCardGuideAnchor? towerCardGuideAnchor;
  final Key? waveGuideAnchorKey;
  final Key? upgradeGuideAnchorKey;

  /// Optional contextual-tip anchor on the radial targeting button, passed
  /// through to [TowerRadialActions].
  final Key? targetingGuideAnchorKey;
  final Key? scannerGuideAnchorKey;

  @override
  State<MissionChrome> createState() => _MissionChromeState();
}

class _MissionChromeState extends State<MissionChrome> {
  final _hudKey = GlobalKey();
  final _dockKey = GlobalKey();
  final _modulesKey = GlobalKey();
  Size? _measuredSize;
  double? _measuredTextScale;
  double _topReserve = 0;
  double _bottomReserve = 0;
  double _modulesReserve = 0;
  Rect? _lastViewport;

  void _scheduleViewportMeasure() {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _measureBoardViewport(),
    );
  }

  void _measureBoardViewport() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final hud = _hudKey.currentContext?.findRenderObject() as RenderBox?;
    final dock = _dockKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || hud == null || dock == null) return;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    if (_measuredSize != box.size || _measuredTextScale != textScale) {
      _measuredSize = box.size;
      _measuredTextScale = textScale;
      _topReserve = 0;
      _bottomReserve = 0;
    }
    // Keep the field stable when selecting a cell or starting a wave makes
    // the dock shorter. Text scaling and viewport changes still get measured.
    final modules =
        _modulesKey.currentContext?.findRenderObject() as RenderBox?;
    // Reserve below the lowest top-band control (HUD or expanded modules
    // panel) so the board viewport never starts under top chrome.
    var top = 8.0;
    final hudEdge =
        box.globalToLocal(hud.localToGlobal(Offset(0, hud.size.height))).dy + 8;
    if (hudEdge > top) top = hudEdge;
    if (top > _topReserve) _topReserve = top;
    // The modules panel expands in place on its own setState (which reaches
    // here through onExpandedChanged), so its edge is a transient reserve
    // that tracks the control's current height and releases on collapse —
    // folding it into the monotonic baseline would keep the board compressed
    // after the panel closes.
    _modulesReserve = modules == null
        ? 0
        : box
                  .globalToLocal(
                    modules.localToGlobal(Offset(0, modules.size.height)),
                  )
                  .dy +
              8;
    final topEdge = _topReserve > _modulesReserve
        ? _topReserve
        : _modulesReserve;
    final bottom =
        box.size.height -
        box.globalToLocal(dock.localToGlobal(Offset.zero)).dy +
        8;
    if (bottom > _bottomReserve) _bottomReserve = bottom;
    final viewport = Rect.fromLTRB(
      8,
      topEdge,
      box.size.width - 8,
      (box.size.height - _bottomReserve).clamp(topEdge + 1, double.infinity),
    );
    if (viewport == _lastViewport) return;
    setState(() => _lastViewport = viewport);
    widget.onBoardViewportChanged?.call(viewport);
  }

  @override
  Widget build(BuildContext context) {
    _scheduleViewportMeasure();
    final isIdle =
        widget.snapshot.selectedCell == null &&
        widget.snapshot.selectedTower == null;
    final showScanner =
        widget.snapshot.phase == GamePhase.build &&
        widget.snapshot.nextWavePreview != null &&
        widget.snapshot.pendingRunModuleOffer == null &&
        !widget.snapshot.isEnded;
    NextWaveScanner buildScanner() => NextWaveScanner(
      preview: widget.snapshot.nextWavePreview!,
      squad: widget.snapshot.squad,
      onStartWave: widget.onStartWave,
      modifierTitles: [
        for (final row in modifierRows(
          context.l10n,
          widget.snapshot.stageModifiers,
        ))
          row.title,
      ],
      collapseRequested:
          widget.snapshot.selectedCell != null ||
          widget.snapshot.selectedTower != null,
      onCollapsedTapIntercept: widget.onBoardTapIntercept,
      collapsedGuideAnchorKey: widget.scannerGuideAnchorKey,
    );
    // The radial follows the live camera anchor inside a scoped builder:
    // a camera tick re-lays only this leaf, never the chrome around it.
    // A supplied live getter wins outright (its null hides the radial);
    // the static [towerAnchor] remains for fixtures with no camera.
    Offset? liveTowerAnchor() => widget.selectedTowerAnchor != null
        ? widget.selectedTowerAnchor!()
        : widget.towerAnchor;
    // Fit visibility gates both the chip and the radial's bottom reserve
    // below, so the two readouts can never drift apart.
    bool fitVisible() =>
        widget.isBoardZoomed?.call() == true &&
        widget.onResetBoardCamera != null &&
        _lastViewport != null &&
        !_lastViewport!.isEmpty &&
        !widget.snapshot.isEnded &&
        widget.snapshot.pendingRunModuleOffer == null &&
        // hideToast is the inspector-modal gate for Fit (sole caller passes inspectorOpen).
        !widget.hideToast;
    Widget buildRadialLayer() {
      Widget layer(Offset? anchor) {
        if (anchor == null || _lastViewport == null) {
          // Positioned even when hidden, like Fit below: a non-positioned
          // child sizes the Stack and can collapse a loose chrome to 0x0.
          return const Positioned.fill(child: SizedBox.shrink());
        }
        return Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _TowerRadialLayout(
              anchor,
              _lastViewport!,
              // While Fit shows, the radial clamps above its band so
              // neither control can cover the other's hit area, at any
              // text scale or locale.
              bottomReserve: fitVisible() ? _boardFitBand : 0,
            ),
            // The automatic desktop scrollbar intercepts the empty gaps.
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: SingleChildScrollView(
                hitTestBehavior: HitTestBehavior.deferToChild,
                child: TowerRadialActions(
                  snapshot: widget.snapshot,
                  onUpgrade: widget.onUpgrade,
                  onLevelUp: widget.onLevelUp,
                  onInspect: widget.onInspectTower!,
                  onSell: widget.onSell,
                  onRecallHint: widget.onRecallHint,
                  onTargetingChanged: widget.onTargetingChanged,
                  upgradeGuideAnchorKey: widget.upgradeGuideAnchorKey,
                  targetingGuideAnchorKey: widget.targetingGuideAnchorKey,
                ),
              ),
            ),
          ),
        );
      }

      final listenable = widget.cameraListenable;
      if (listenable == null) return layer(liveTowerAnchor());
      return ListenableBuilder(
        listenable: listenable,
        builder: (context, _) => layer(liveTowerAnchor()),
      );
    }

    // Fit: bottom-right inside the measured board rect, just above the
    // dock. Scoped to the camera listenable like the radial, and gated on
    // the modal/terminal states plus a valid measured viewport. It adds
    // no viewport reserve and never forwards its tap to the board.
    Widget buildFitLayer() {
      Widget layer() {
        // Positioned even when hidden: a non-positioned child sizes the
        // Stack, collapsing a loose-constraint chrome to 0x0.
        if (!fitVisible()) {
          return const Positioned.fill(child: SizedBox.shrink());
        }
        final viewport = _lastViewport!;
        return Positioned(
          left: viewport.right - 48 - 12,
          top: viewport.bottom - _boardFitBand,
          child: _BoardFitAction(onReset: widget.onResetBoardCamera!),
        );
      }

      final listenable = widget.cameraListenable;
      if (listenable == null) return layer();
      return ListenableBuilder(
        listenable: listenable,
        builder: (context, _) => layer(),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          // Readouts above the scanner and acquired-module controls.
          Positioned(
            top: _commandDeckPadding,
            left: _commandDeckPadding,
            right: _commandDeckPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IgnorePointer(
                  child: MissionStatusHud(
                    key: _hudKey,
                    snapshot: widget.snapshot,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.snapshot.acquiredRunModules.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: AcquiredRunModuleControl(
                          key: _modulesKey,
                          moduleIds: widget.snapshot.acquiredRunModules,
                          collapseRequested:
                              widget.snapshot.selectedCell != null ||
                              widget.snapshot.selectedTower != null,
                          // The panel toggles on its own setState, which does
                          // not rebuild this chrome — re-measure after the
                          // frame so the transient reserve follows it.
                          onExpandedChanged: (_) => _scheduleViewportMeasure(),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          // Fit paints below the radial. The radial's layout reserves
          // Fit's band while Fit is visible (see _TowerRadialLayout), so
          // their hit areas are disjoint by construction; the stack
          // order is only a backstop.
          buildFitLayer(),
          if (widget.snapshot.selectedTower != null &&
              (widget.selectedTowerAnchor != null ||
                  widget.towerAnchor != null) &&
              widget.onInspectTower != null &&
              _lastViewport != null)
            buildRadialLayer(),
          // Bottom overlay band: toast + command dock. The idle dock hosts
          // the pacing controls beside the primary action; a selection
          // replaces them with build or inspector controls so the taller dock
          // does not extend farther into the board. While idle, the dock
          // forwards taps over board cells to the board, mirroring the
          // scanner arbiter.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.hideToast)
                  const SizedBox.shrink(key: ValueKey('mission-command-toast'))
                else
                  CommandToast(
                    key: const ValueKey('mission-command-toast'),
                    feedback: widget.snapshot.feedback,
                    tone: widget.snapshot.feedbackTone,
                  ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTapUp: isIdle
                            ? (details) => widget.onBoardTapIntercept(
                                details.globalPosition,
                              )
                            : null,
                        child: MissionCommandDock(
                          key: _dockKey,
                          snapshot: widget.snapshot,
                          worldMapAction: WorldMapAction(
                            enabled: widget.snapshot.phase == GamePhase.build,
                            onWorldMap: widget.onWorldMap,
                          ),
                          nextWaveIntel: showScanner ? buildScanner() : null,
                          onTogglePause: widget.onTogglePause,
                          onSpeedSelected: widget.onSpeedSelected,
                          onToggleAutoStart: widget.onToggleAutoStart,
                          onStartWave: widget.onStartWave,
                          onPlaceTower: widget.onPlaceTower,
                          onUpgrade: widget.onUpgrade,
                          onTargetingChanged: widget.onTargetingChanged,
                          onSell: widget.onSell,
                          onPlacementPreviewEvent:
                              widget.onPlacementPreviewEvent,
                          towerCardGuideAnchor: widget.towerCardGuideAnchor,
                          waveGuideAnchorKey: widget.waveGuideAnchorKey,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chrome action for returning to the patrol map. Owned by the chrome
/// composition (not the dock contract); enabled only while the mission is in
/// its build phase.
///
/// The visible shell is a compact 48dp icon chip at the scanner's scale so
/// the map exit reads as a top-band utility, not a primary control; the full
/// "Patrol Map" label lives in the tooltip and semantics, unchanged.
class WorldMapAction extends StatelessWidget {
  const WorldMapAction({
    super.key,
    required this.enabled,
    required this.onWorldMap,
  });

  final bool enabled;
  final VoidCallback onWorldMap;

  @override
  Widget build(BuildContext context) {
    return _FloatingIconChip(
      chipKey: const ValueKey('world-map-action'),
      label: context.l10n.commonPatrolMap,
      icon: Icons.map_outlined,
      enabled: enabled,
      onTap: onWorldMap,
    );
  }
}

/// The board-camera Fit action: the same floating chip as the patrol-map
/// exit, shown only while the board is zoomed. Its label is localized in
/// the tooltip and semantics; the opaque surface never forwards to the
/// board beneath.
class _BoardFitAction extends StatelessWidget {
  const _BoardFitAction({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return _FloatingIconChip(
      chipKey: const ValueKey('mission-board-fit'),
      label: context.l10n.missionBoardFit,
      icon: Icons.fit_screen_outlined,
      enabled: true,
      onTap: onReset,
    );
  }
}

/// Shared 48dp floating icon chip for the map exit and board Fit: tooltip
/// and semantics carry the label, the opaque gesture surface owns the full
/// chip so taps in every corner reach the action.
class _FloatingIconChip extends StatelessWidget {
  const _FloatingIconChip({
    required this.chipKey,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final Key chipKey;
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final uiTheme = OrionUiTheme.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: label,
        onTap: enabled ? onTap : null,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: SizedBox.square(
            key: chipKey,
            dimension: 48,
            child: OrionSurface(
              role: OrionSurfaceRole.floating,
              padding: const EdgeInsets.all(10),
              radius: 12,
              child: Icon(
                icon,
                size: 24,
                color: enabled ? uiTheme.textPrimary : uiTheme.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TowerRadialLayout extends SingleChildLayoutDelegate {
  _TowerRadialLayout(this.anchor, this.viewport, {this.bottomReserve = 0});
  final Offset anchor;
  final Rect viewport;

  /// Extra inset above the viewport's bottom edge (the Fit band while
  /// the Fit chip shows), keeping the radial clear of the chip.
  final double bottomReserve;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: viewport.width,
        // Cap at the space above the bottom reserve (the Fit band while
        // Fit shows): a taller radial scrolls inside that height instead
        // of the top-edge fallback placing its lower part in the band.
        maxHeight: (viewport.height - bottomReserve).clamp(0, double.infinity),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxY = viewport.bottom - bottomReserve - childSize.height;
    return Offset(
      (anchor.dx - childSize.width / 2).clamp(
        viewport.left,
        viewport.right - childSize.width,
      ),
      (anchor.dy - 88).clamp(
        viewport.top,
        maxY < viewport.top ? viewport.top : maxY,
      ),
    );
  }

  @override
  bool shouldRelayout(_TowerRadialLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      viewport != oldDelegate.viewport ||
      bottomReserve != oldDelegate.bottomReserve;
}

class TowerRadialActions extends StatelessWidget {
  const TowerRadialActions({
    super.key,
    required this.snapshot,
    required this.onUpgrade,
    required this.onInspect,
    required this.onSell,
    required this.onTargetingChanged,
    this.onLevelUp,
    this.onRecallHint,
    this.upgradeGuideAnchorKey,
    this.targetingGuideAnchorKey,
  });
  final GameSnapshot snapshot;
  final VoidCallback onUpgrade;
  final VoidCallback onInspect;
  final VoidCallback? onLevelUp;
  final VoidCallback onSell;
  final ValueChanged<TowerTargetingMode> onTargetingChanged;

  /// Reports a short tap on Recall, which only recalls when held.
  final VoidCallback? onRecallHint;

  /// Optional first-mission guide anchor wrapped around the top
  /// Upgrade surface only.
  final Key? upgradeGuideAnchorKey;

  /// Optional contextual-tip anchor wrapped around the bottom targeting
  /// action only.
  final Key? targetingGuideAnchorKey;

  @override
  Widget build(BuildContext context) {
    final tower = snapshot.selectedTower!;
    final build = snapshot.phase == GamePhase.build;
    final t = OrionUiTheme.of(context);
    final labelStyle = OrionTypography.readout(size: 11, color: t.creditGold);
    return IntrinsicWidth(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 196),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Guide anchor wraps the top Upgrade surface only; the
            // surface itself (and its tooltip/semantics) is unchanged.
            // LV+ sits beside it in the same 56dp row: five controls total,
            // radial height and anchor offset unchanged.
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (upgradeGuideAnchorKey != null)
                  KeyedSubtree(
                    key: upgradeGuideAnchorKey,
                    child: _upgradeSurface(context, t, labelStyle),
                  )
                else
                  _upgradeSurface(context, t, labelStyle),
                const SizedBox(width: 8),
                _levelUpSurface(context, t, labelStyle),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _radialFab(
                  t,
                  SizedBox.square(
                    dimension: 56,
                    child: IconButton(
                      tooltip: context.l10n.chromeInspectMember,
                      onPressed: onInspect,
                      icon: const Icon(Icons.info_outline),
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: onInspect,
                  child: const SizedBox.square(dimension: 60),
                ),
                HoldToSalvage(
                  key: ValueKey('radial-salvage-${tower.id}'),
                  compact: true,
                  refund: GameBalance.refundValue(tower),
                  onSell: build ? onSell : null,
                  onShortTap: onRecallHint,
                ),
              ],
            ),
            const SizedBox(height: 2),
            if (targetingGuideAnchorKey != null)
              KeyedSubtree(
                key: targetingGuideAnchorKey,
                child: _targetingSurface(context, t, labelStyle),
              )
            else
              _targetingSurface(context, t, labelStyle),
          ],
        ),
      ),
    );
  }

  Widget _radialFab(OrionUiTheme t, Widget child) => Container(
    decoration: BoxDecoration(
      color: t.hullBlack.withValues(alpha: .88),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: t.frameSteel.withValues(alpha: .9), width: 1.5),
      boxShadow: [BoxShadow(color: t.voidBlack, offset: const Offset(0, 3))],
    ),
    child: child,
  );

  /// The LV+ surface beside tier Upgrade: one permanent profile level
  /// for the displayed gold price. Profile MAX shows the localized MAX in
  /// this control (never a second tier MAX); below the cap a missing price
  /// or callback disables the ordinary label instead of implying MAX.
  Widget _levelUpSurface(
    BuildContext context,
    OrionUiTheme t,
    TextStyle labelStyle,
  ) {
    final tower = snapshot.selectedTower!;
    final cost = snapshot.selectedTowerLevelUpCost;
    final canAct =
        snapshot.canStartWave &&
        tower.canLevelUp &&
        cost != null &&
        snapshot.gold >= cost &&
        onLevelUp != null;
    final member = tower.character.displayName(context.l10n);
    final String label;
    final String spoken;
    if (tower.isMaxCharacterLevel) {
      label = context.l10n.inspectorMax;
      spoken = context.l10n.levelMaxSemantics(member);
    } else if (cost == null) {
      label = context.l10n.chromeLevelUp;
      spoken = context.l10n.chromeLevelUp;
    } else {
      label = context.l10n.chromeLevelUpCost(cost);
      spoken = context.l10n.chromeLevelUpCost(cost);
    }
    return Semantics(
      key: const ValueKey('radial-level-up'),
      button: true,
      enabled: canAct,
      label: spoken,
      onTap: canAct ? onLevelUp : null,
      excludeSemantics: true,
      child: _radialFab(
        t,
        IconButton(
          constraints: const BoxConstraints(minWidth: 64, minHeight: 56),
          tooltip: spoken,
          onPressed: canAct ? onLevelUp : null,
          icon: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                tower.isMaxCharacterLevel ? Icons.check : Icons.arrow_upward,
                color: canAct ? t.creditGold : t.textMuted,
                size: 22,
              ),
              Text(
                label,
                style: labelStyle.copyWith(
                  color: canAct ? t.creditGold : t.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The bottom targeting action, unchanged; split out only so the
  /// optional contextual-tip anchor can wrap it.
  Widget _targetingSurface(
    BuildContext context,
    OrionUiTheme t,
    TextStyle labelStyle,
  ) {
    final tower = snapshot.selectedTower!;
    final build = snapshot.phase == GamePhase.build;
    final ink = build ? t.systemCyan : t.textMuted;
    return _radialFab(
      t,
      IconButton(
        constraints: const BoxConstraints(minWidth: 64, minHeight: 56),
        tooltip: context.l10n.chromeTargetingTooltip(
          tower.targetingMode.label(context.l10n),
        ),
        onPressed: build
            ? () => onTargetingChanged(
                TowerTargetingMode.values[(tower.targetingMode.index + 1) %
                    TowerTargetingMode.values.length],
              )
            : null,
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.my_location, color: ink, size: 22),
            Text(
              tower.targetingMode.label(context.l10n).toUpperCase(),
              style: labelStyle.copyWith(color: ink),
            ),
          ],
        ),
      ),
    );
  }

  /// The top Upgrade surface, unchanged; split out only so the
  /// optional guide anchor can wrap it. One action walks all three tiers;
  /// the tier-2→3 step applies the member's fixed signature.
  Widget _upgradeSurface(
    BuildContext context,
    OrionUiTheme t,
    TextStyle labelStyle,
  ) {
    final tower = snapshot.selectedTower!;
    final stats = snapshot.selectedTowerStats;
    final nextCost = stats?.nextUpgradeCost;
    final canUpgrade =
        snapshot.phase == GamePhase.build &&
        tower.canUpgrade &&
        nextCost != null &&
        snapshot.gold >= nextCost;
    return _radialFab(
      t,
      IconButton(
        constraints: const BoxConstraints(minWidth: 64, minHeight: 56),
        tooltip: !tower.canUpgrade
            ? context.l10n.chromeMaxLevel
            : nextCost == null
            ? context.l10n.chromeUpgrade
            : context.l10n.chromeUpgradeCost(nextCost),
        onPressed: tower.canUpgrade && canUpgrade ? onUpgrade : null,
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              tower.canUpgrade ? Icons.upgrade : Icons.check,
              color: canUpgrade ? t.systemCyan : t.textMuted,
              size: 22,
            ),
            if (tower.canUpgrade && nextCost != null)
              Text(
                '$nextCost',
                style: labelStyle.copyWith(
                  color: canUpgrade ? t.creditGold : t.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
