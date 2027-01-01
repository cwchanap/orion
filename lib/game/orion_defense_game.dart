import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'assets/game_board_skin.dart';
import 'assets/game_boss_sheet.dart';
import 'assets/game_enemy_sprites.dart';
import 'assets/game_path_tiles.dart';
import 'assets/game_scenery_sprites.dart';
import 'assets/game_sprite_sheet.dart';
import 'assets/game_tower_variety_sheet.dart';
import 'campaign/campaign_progress.dart';
import 'campaign/orion_campaign.dart';
import 'campaign/stage_definition.dart';
import 'components/board_backdrop_component.dart';
import 'components/board_component.dart';
import 'components/board_endpoint_component.dart';
import 'components/board_passes.dart';
import 'components/board_scenery_painter.dart';
import 'components/combat_feedback_component.dart';
import 'components/drone_component.dart';
import 'components/enemy_component.dart';
import 'components/gravity_field_component.dart';
import 'components/projectile_component.dart';
import 'components/snowfall_painter.dart';
import 'components/tower_component.dart';
import 'feedback/game_feedback.dart';
import 'l10n/enemy_text.dart';
import 'l10n/l10n.dart';
import 'models/game_models.dart';
import 'rules/attack_animation.dart';
import 'rules/board_camera.dart';
import 'rules/board_layout.dart';
import 'rules/board_projection.dart';
import 'rules/board_scenery.dart';
import 'rules/combat_effects.dart';
import 'rules/enemy_logic.dart';
import 'rules/enemy_overlay_placement.dart';
import 'rules/game_session.dart';
import 'rules/module_offer_picker.dart';
import 'rules/stage_modifier_rules.dart';
import 'rules/tower_targeting.dart';
import 'ui/orion_atlas_sprite.dart';

/// A toast message and the tone it is shown in, picked where it is raised.
typedef _Feedback = ({String text, FeedbackTone tone});

/// One published camera frame: the camera value plus the measured board
/// viewport and the derived effective transform it currently resolves to.
/// Camera listeners rebuild only when this frame actually changes; camera
/// motion alone never publishes a [GameSnapshot].
typedef BoardCameraFrame = ({
  BoardCamera camera,
  Rect? viewport,
  double scale,
  Offset translation,
});

class StageCompletion {
  const StageCompletion({
    required this.stage,
    required this.result,
    required this.finalGold,
  });

  final StageDefinition stage;
  final StageResult result;

  /// Session gold after the final wave's clear bonus, captured at victory so
  /// the page pays the leftover-gold bonus without reading live state later.
  final int finalGold;
}

class OrionDefenseGame extends FlameGame with TapCallbacks, HasTimeScale {
  OrionDefenseGame({
    StageDefinition? stage,
    RunMode mode = RunMode.mission,
    CampaignModifiers campaignModifiers = CampaignModifiers.empty,
    Iterable<RunModuleId>? availableRunModules,
    ModuleOfferPicker? moduleOfferPicker,
    Map<Character, int>? squad,
    this.onStageWon,
    this.onEndlessWaveCleared,
    this.onReturnToMap,
    this.gameFeedback = const NoOpGameFeedback(),
    this.reduceMotion = false,
    AppLocalizations? l10n,
  }) : l10n = l10n ?? englishL10n,
       stage = stage ?? OrionCampaign.stageOne,
       _session = GameSession.initial(
         stage: stage ?? OrionCampaign.stageOne,
         mode: mode,
         campaignModifiers: campaignModifiers,
         availableRunModules: availableRunModules,
         offerPicker: moduleOfferPicker,
         squad: squad,
       ) {
    _resetPacing();
  }

  final StageDefinition stage;
  RunMode get mode => _session.mode;
  final ValueChanged<StageCompletion>? onStageWon;
  final ValueChanged<int>? onEndlessWaveCleared;
  final VoidCallback? onReturnToMap;
  final GameFeedback gameFeedback;

  /// The strings the game itself raises: boss name plates drawn on the board
  /// and the toast messages published through the snapshot. The page keeps
  /// this in step with the active language; a toast already published keeps
  /// the language it was raised in.
  AppLocalizations l10n;
  final GameSession _session;

  CampaignModifiers get campaignModifiers => _session.campaignModifiers;

  @visibleForTesting
  Set<RunModuleId> get availableRunModules => _session.availableRunModules;

  late final ValueNotifier<GameSnapshot> stateNotifier = ValueNotifier(
    _session.snapshot(),
  );

  /// Presentation-only camera state (zoom/pan plus its derived transform).
  /// Read-only to listeners: mutations go through [panBoardCamera],
  /// [zoomBoardCameraAt] and [resetBoardCamera] so clamping, member-menu
  /// dismissal and notification coalescing stay in one place.
  late final ValueNotifier<BoardCameraFrame> _cameraNotifier =
      ValueNotifier<BoardCameraFrame>((
        camera: BoardCamera.identity,
        viewport: null,
        scale: 1,
        translation: Offset.zero,
      ));

  /// The camera frame listenable for presentation listeners (Fit chip,
  /// radial anchor, board-cell callouts). Read-only: there is deliberately
  /// no setter, so only the game's own mutation methods publish frames.
  ValueListenable<BoardCameraFrame> get cameraNotifier => _cameraNotifier;

  BoardCamera _camera = BoardCamera.identity;
  bool _cameraNotificationPending = false;

  BoardComponent? _board;
  List<BoardEndpointComponent> _endpoints = const [];
  GridPosition? _selectedCell;
  PlacedTower? _selectedTower;
  // Transient placement-preview presentation state (scene 1e). Never part of
  // GameSnapshot and never published by pointer moves; GameSession stays the
  // only validity/mutation authority.
  Character? _previewCharacter;
  // True only while a dock drag is actually in flight (the page raises it
  // on the drag's begin event; commit/cancel and every internal preview
  // cleanup clear it with the preview). A leftover preview whose drag has
  // ended — the rail vanished mid-drag without a commit/cancel — leaves
  // this false, so board taps recover and clear it instead of being
  // ignored forever.
  bool _towerPlacementDragActive = false;
  // Set by the page while a multi-pointer camera sequence is in flight
  // (a second board pointer joined): releases inside such a sequence are
  // pinch/pan attempts, never board taps, even when the scale recognizer
  // has not won the arena yet. The page clears it at the next sequence's
  // initial down, so the final pointer's own release stays suppressed.
  bool _suppressBoardTapUp = false;
  GridPosition? _previewCell;
  bool _previewAllowed = false;
  double _previewRange = 0;
  double _cellSize = 0;
  Offset _boardOrigin = Offset.zero;

  /// Maps flat board points to the tilted board the camera and taps work on.
  /// Null until the first layout.
  BoardProjection? _projection;
  Rect? _boardViewport;
  // The last viewport MissionChrome reported, before canvas containment.
  // The effective [_boardViewport] is derived from it on every resize, so
  // a canvas that shrinks and regrows restores the reported rect instead
  // of keeping the clamped one forever.
  Rect? _reportedBoardViewport;
  Vector2 _canvasSize = Vector2.zero();
  // False when the reported viewport does not intersect the canvas at all
  // (chrome taller than the canvas): rendering falls back to the canvas
  // rect, but no camera input is admitted against it.
  bool _boardViewportExposed = true;
  double _boardScale = 1;
  Offset _boardTranslation = Offset.zero;
  BoardCameraTransform? _boardCameraTransform;
  double _spawnTimer = 0;
  int _spawnedCount = 0;
  int _activeGroupIndex = 0;
  int _spawnedInGroup = 0;
  int _summonedCount = 0;
  int _nextEnemyId = 1;
  static const double defaultSpeedMultiplier = 1;
  static final Set<double> supportedSpeedMultipliers = Set.unmodifiable({
    1.0,
    2.0,
    3.0,
  });
  static const double autoStartCountdownSeconds = 3;

  /// Whether the device asks for reduced motion; stops the ambient clock and
  /// the Hearth's flicker.
  bool reduceMotion;
  double _ambientTime = 0;
  bool _isPaused = false;
  double _speedMultiplier = defaultSpeedMultiplier;
  bool _autoStartEnabled = false;
  double? _autoStartCountdownRemaining;

  GamePathTiles? _pathTiles;
  GameSpriteSheet? _spriteSheet;
  GameTowerVarietySheet? _towerVarietySheet;
  GameBossSheet? _bossSheet;
  GameEnemySprites? _enemySprites;
  GameScenerySprites? _scenerySprites;
  late final BoardSceneryPainter _sceneryPainter = BoardSceneryPainter(
    spriteFor: (kind) => _scenerySprites?.sprite(kind),
  );
  final SnowfallPainter _snowfallPainter = SnowfallPainter();
  List<SceneryPiece> _sceneryPieces = const [];
  Image? _boardImage;
  BoardBackdropComponent? _boardBackdrop;
  // Active-squad chibi sprites resolved at onLoad through the shared
  // OrionArtDescriptor path; a member absent here falls back to the legacy
  // socket rendering on the board.
  final Map<Character, Sprite> _chibiSprites = {};
  // Active-squad attack grids sliced at onLoad beside the chibis; a member
  // absent here keeps the static chibi once animation rendering lands.
  final Map<Character, List<Sprite>> _attackFrames = {};
  final Map<int, TowerComponent> _towerComponents = {};
  final Map<int, EnemyComponent> _activeEnemyComponents = {};
  int? _inspectedEnemyId;
  final Map<int, int> _activeDronesByTower = {};
  // Feedback cues and combat entities (projectiles, drones, gravity fields)
  // are added during combat callbacks where add() only enqueues the mount;
  // they are not in `children` until the next lifecycle pass. Tracking them
  // lets _clearCombatComponents cancel pending adds that a children sweep
  // would miss (e.g. the losing leak's coreImpact or a same-frame field).
  final Set<CombatFeedbackComponent> _combatFeedbackComponents = {};
  final Set<Component> _combatEntityComponents = {};
  int _emittedFeedbackCues = 0;

  GameSnapshot get snapshot => stateNotifier.value;

  /// The current board camera (zoom relative to fit plus pan offset).
  BoardCamera get boardCamera => _camera;

  /// Current zoom relative to the fitted view (1.0 at fit, up to 2.5).
  double get boardZoom => _camera.zoom;

  /// Whether the board is currently zoomed beyond the fitted view.
  bool get isBoardZoomed => !_camera.isFitted;

  /// The measured board viewport in GameWidget-local coordinates, if the
  /// mission chrome has reported one yet.
  Rect? get boardViewportRect => _boardViewport;

  /// Whether [canvasPosition] (GameWidget-local) lies inside the measured
  /// board viewport. False before any viewport is reported, and false
  /// while the reported viewport exposes no board area on the canvas.
  bool boardViewportContains(Offset canvasPosition) =>
      _boardViewportExposed &&
      (_boardViewport?.contains(canvasPosition) ?? false);

  /// The tilted board's outline, before the camera.
  Rect? get _boardRect => _projection?.bounds;

  BoardCameraFrame get _cameraFrame => (
    camera: _camera,
    viewport: _boardViewport,
    scale: _boardScale,
    translation: _boardTranslation,
  );

  /// Pans the board by [delta] GameWidget-local pixels. A no-op at fit (a
  /// one-finger drag there selects nothing and dismisses nothing); at zoom
  /// the first recognized pan dismisses an open member menu while an empty
  /// cell selection survives. Publishes no snapshot unless a member menu
  /// was dismissed.
  void panBoardCamera(Offset delta) {
    if (_camera.isFitted) return;
    final board = _boardRect;
    final viewport = _boardViewport;
    if (board == null || viewport == null) return;
    _camera = _camera.panBy(delta, board: board, viewport: viewport);
    _dismissSelectedMemberMenu();
    _updateBoardTransform();
  }

  /// One incremental pinch/wheel step: zoom by [scaleFactor] (a per-event
  /// ratio, never a cumulative gesture scale) anchored so the board point
  /// under [oldFocalPoint] lands on [newFocalPoint], then clamp. An admitted
  /// pinch or wheel zoom dismisses an open member menu once, even when the
  /// zoom is clamped; a pure pan at fit via this entry point (factor 1)
  /// changes nothing and dismisses nothing.
  void zoomBoardCameraAt({
    required Offset oldFocalPoint,
    required Offset newFocalPoint,
    required double scaleFactor,
  }) {
    if (!scaleFactor.isFinite || scaleFactor <= 0) return;
    final board = _boardRect;
    final viewport = _boardViewport;
    if (board == null || viewport == null) return;
    final wasZoomed = !_camera.isFitted;
    _camera = _camera.zoomAt(
      board: board,
      viewport: viewport,
      oldFocalPoint: oldFocalPoint,
      newFocalPoint: newFocalPoint,
      scaleFactor: scaleFactor,
    );
    if (wasZoomed || scaleFactor != 1.0 || !_camera.isFitted) {
      _dismissSelectedMemberMenu();
    }
    _updateBoardTransform();
  }

  /// Returns exactly to the fitted view. Selections (empty cell or member)
  /// survive a Fit; only the camera resets.
  void resetBoardCamera() {
    _camera = BoardCamera.identity;
    _updateBoardTransform();
    _notifyCameraChanged();
  }

  /// Closes an open member menu through the existing selection machinery
  /// (which also clears the board highlight). Empty-cell selections are
  /// untouched by construction: the two are mutually exclusive.
  void _dismissSelectedMemberMenu() {
    if (_selectedTower == null) return;
    _clearSelection();
    _publishSnapshot();
  }

  /// Whether a dock placement-drag preview currently owns board input.
  /// The page's camera admission reads this to keep board gestures from
  /// stealing a dock drag.
  bool get hasTowerPlacementPreview => _previewCharacter != null;

  /// Whether a dock drag is actually in flight (as opposed to a leftover
  /// preview whose drag already ended). The page raises it on drag begin;
  /// commit/cancel and internal preview cleanup clear it. Board taps are
  /// blocked only while this is true.
  bool get hasTowerPlacementDrag => _towerPlacementDragActive;

  void setTowerPlacementDragActive(bool active) =>
      _towerPlacementDragActive = active;

  /// Whether a multi-pointer camera sequence currently suppresses board
  /// tap-up handling. The page reads it before treating a short scale
  /// gesture's end as a drifted tap.
  bool get isBoardTapUpSuppressed => _suppressBoardTapUp;

  /// Current transient placement-preview presentation state.
  @visibleForTesting
  ({Character? character, GridPosition? cell, bool allowed, double range})
  get placementPreview => (
    character: _previewCharacter,
    cell: _previewCell,
    allowed: _previewAllowed,
    range: _previewRange,
  );

  /// Pending/live combat feedback cues currently tracked for teardown.
  @visibleForTesting
  int get trackedFeedbackCueCount => _combatFeedbackComponents.length;

  /// Total feedback cues emitted since this game instance was created.
  /// Survives defeat teardown — and `restart()`, which does not reset it —
  /// so tests can confirm a cue existed before cleanup swept it.
  @visibleForTesting
  int get emittedFeedbackCueCount => _emittedFeedbackCues;

  /// The loaded ORION-59 scenery art, drawn on the ground before the lane.
  @visibleForTesting
  GameScenerySprites? get scenerySprites => _scenerySprites;

  @visibleForTesting
  void debugSetScenerySprites(GameScenerySprites? sprites) {
    _scenerySprites = sprites;
  }

  @visibleForTesting
  void debugSetSceneryPieces(List<SceneryPiece> pieces) {
    _sceneryPieces = pieces;
  }

  /// Unscaled real seconds the battle has run, for scenery, light and snow.
  /// It keeps running across resizes and restarts and stops while paused or
  /// Reduced Motion is on.
  double get ambientTime => _ambientTime;

  bool get isPaused => _isPaused;
  double get speedMultiplier => _speedMultiplier;
  bool get autoStartEnabled => _autoStartEnabled;
  double? get autoStartCountdownRemaining => _autoStartCountdownRemaining;
  int? get inspectedEnemyId => _inspectedEnemyId;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _boardImage = await images.load(GameBoardSkin.fileName);
    _pathTiles = await GamePathTiles.load(images);
    _spriteSheet = await GameSpriteSheet.load(images);
    _towerVarietySheet = await GameTowerVarietySheet.load(images);
    _bossSheet = await GameBossSheet.load(images);
    _enemySprites = await GameEnemySprites.load(images);
    _scenerySprites = await GameScenerySprites.load(images);
    // Only the active squad's chibis and attack grids are battle art;
    // portraits stay lazy for the Camp/roster UI and off-squad members are
    // never touched.
    await Future.wait([
      for (final member in _session.squad) ...[
        OrionArt.characterChibi(member).sprite.then<void>(
          (sprite) {
            _chibiSprites[member] = sprite;
          },
          onError: (Object _, StackTrace _) {
            // Missing art must not stall the battle: the member deploys with
            // the legacy socket rendering instead.
            debugPrint('chibi preload failed for ${member.name}');
          },
        ),
        OrionArt.characterAttack(member).sprite
            .then<List<Sprite>>(OrionArt.sliceAttackFrames)
            .then<void>(
              (frames) {
                _attackFrames[member] = frames;
              },
              onError: (Object _, StackTrace _) {
                // A failed grid (load or wrong-size slice) must not stall
                // the battle either: the member stays on its static chibi.
                debugPrint('attack preload failed for ${member.name}');
              },
            ),
      ],
    ]);
    // The dock allows placements while the awaits above are in flight; any
    // component built in that window captured a null chibi, so hand it the
    // resolved sprite. Members whose load failed keep the socket render.
    for (final component in _towerComponents.values) {
      component.chibiSprite ??= _chibiSprites[component.placedTower.character];
      component.attackFrames ??= _attackFrames[component.placedTower.character];
    }
    _layoutBoard(size);
    _publishSnapshot();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _canvasSize = size.clone();
    // The backdrop is presentation-only, so it still tracks the viewport
    // while combat geometry stays frozen below.
    _boardBackdrop?.size = size.clone();
    // The chrome reports the new measured viewport only post-paint, so
    // until then resolve the effective viewport from the last reported
    // rect intersected with the new canvas (a viewport extending past a
    // shrunk canvas would break the contained-viewport clamp that keeps
    // the ground covering it), and push it to live enemies before this
    // frame renders or camera listeners are notified.
    _applyReportedBoardViewport();
    // Enemy paths are immutable after spawn, so keep active-wave coordinates stable.
    if (_session.phase == GamePhase.wave) {
      // Presentation only: _applyReportedBoardViewport already re-derived
      // the transform from the frozen board geometry — never _layoutBoard,
      // which would change cellSize and shift live enemy coordinates.
      return;
    }
    _layoutBoard(size);
  }

  @override
  void onRemove() {
    stateNotifier.dispose();
    _cameraNotifier.dispose();
    super.onRemove();
  }

  /// Fits presentation between the measured HUD and dock without changing
  /// the simulation's cell size, paths, ranges, or movement speeds.
  bool setBoardViewport(Rect viewport) {
    if (viewport.isEmpty || viewport == _reportedBoardViewport) return false;
    _reportedBoardViewport = viewport;
    _applyReportedBoardViewport();
    return true;
  }

  /// Derives the effective viewport from the last reported rect and the
  /// current canvas, pushes it to live enemies, then re-derives the board
  /// transform. Boss name labels clamp to the viewport's top edge (the
  /// chrome boundary above the board) and the overlay stack caps at its
  /// bottom edge (the dock boundary); live enemies must follow chip/HUD
  /// expansion, collapse and canvas resizes mid-wave — enemies are
  /// updated before the transform notifies camera listeners, so the
  /// first frame after a resize already renders with the new bounds.
  /// A report with no intersection with the canvas falls back to the
  /// canvas rect for rendering (keeping the ground-coverage proof
  /// contained) and admits no camera input against it.
  void _applyReportedBoardViewport() {
    final reported = _reportedBoardViewport;
    if (reported == null) return;
    final canvas = Rect.fromLTWH(0, 0, _canvasSize.x, _canvasSize.y);
    if (canvas.isEmpty) {
      _boardViewport = reported;
      _boardViewportExposed = true;
    } else {
      final contained = reported.intersect(canvas);
      if (contained.isEmpty) {
        _boardViewport = canvas;
        _boardViewportExposed = false;
      } else {
        _boardViewport = contained;
        _boardViewportExposed = true;
      }
    }
    for (final enemy in _activeEnemyComponents.values) {
      enemy.screenViewport = _boardViewport;
    }
    _updateBoardTransform();
  }

  void _updateBoardTransform() {
    final viewport = _boardViewport;
    final board = _boardRect;
    if (viewport == null || board == null) return;
    // Re-clamp for the new geometry first (retaining zoom), then derive the
    // one effective transform every consumer shares. At fit this is exactly
    // the previous fitted arithmetic.
    _camera = _camera.reclamp(board: board, viewport: viewport);
    final transform = _camera.resolve(board: board, viewport: viewport);
    _boardCameraTransform = transform;
    _boardScale = transform.scale;
    _boardTranslation = transform.translation;
    _notifyCameraChanged();
  }

  /// Publishes the latest camera frame, coalescing repeats that land during
  /// GameRenderBox layout (`SchedulerPhase.persistentCallbacks`): the math
  /// above already updated immediately, listeners get the newest frame once
  /// post-frame, and an immediate publish invalidates any queued one.
  void _notifyCameraChanged() {
    if (isRemoved) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (!_cameraNotificationPending) {
        _cameraNotificationPending = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (!_cameraNotificationPending) {
            return;
          }
          _cameraNotificationPending = false;
          if (!isRemoved) {
            _cameraNotifier.value = _cameraFrame;
          }
        });
      }
      return;
    }
    _cameraNotificationPending = false;
    _cameraNotifier.value = _cameraFrame;
  }

  /// Maps a canvas point to the tilted board, or null when zoomed and the
  /// point lies outside the visible board viewport (a hidden board position
  /// can neither be selected nor deployed into). At fit the mapping is the
  /// previous unconditional one, so art overhang and 1× miss/dismiss parity
  /// are preserved.
  Offset? _canvasToBoard(Offset point) {
    final viewport = _boardViewport;
    // boardViewportContains also rejects the unexposed fallback (viewport
    // set to the full canvas while chrome reported no on-canvas area):
    // a raw rect check would map points under the chrome onto hidden cells.
    if (!_camera.isFitted &&
        viewport != null &&
        !boardViewportContains(point)) {
      return null;
    }
    return (point - _boardTranslation) / _boardScale;
  }

  @override
  void renderTree(Canvas canvas) {
    // Keep the backdrop full-bleed: the ground is drawn once, unclipped,
    // under the fitted-relative camera delta (inside renderGround), then the
    // scenery under the board's camera transform (unclipped, so trees run on
    // under the chrome), then the fixed screen vignette. Every combat
    // component stays in flat board coordinates and is drawn through the
    // projection and the camera.
    final backdrops = children.whereType<BoardBackdropComponent>().toList(
      growable: false,
    );
    for (final component in backdrops) {
      component.renderGround(canvas, cameraTransform: _boardCameraTransform);
    }
    final projection = _projection;
    if (projection != null) {
      _renderScenery(canvas, projection);
    }
    for (final component in backdrops) {
      component.renderVignette(canvas);
    }
    if (projection == null) return;
    canvas.save();
    // Zoomed combat rendering stays between the HUD and the dock, where it
    // is also tappable (see _canvasToBoard). It spans the full width, because
    // the lane runs off the left edge of the screen.
    final viewport = _boardViewport;
    if (!_camera.isFitted && viewport != null) {
      canvas.clipRect(
        Rect.fromLTRB(0, viewport.top, _canvasSize.x, viewport.bottom),
      );
    }
    canvas.translate(_boardTranslation.dx, _boardTranslation.dy);
    canvas.scale(_boardScale);
    for (final endpoint in _endpoints) {
      endpoint
        ..ambientTime = _ambientTime
        ..reduceMotion = reduceMotion;
    }
    renderBattle(
      canvas,
      components: children,
      projection: projection,
      westEdge: -_boardTranslation.dx / _boardScale,
    );
    canvas.restore();
    // Snow is screen-fixed and falls over the whole canvas, last of the
    // game's own drawing, so zoom, pan and the board clip never touch it.
    _snowfallPainter.paint(
      canvas,
      area: Size(_canvasSize.x, _canvasSize.y),
      time: _ambientTime,
      reduceMotion: reduceMotion,
    );
  }

  /// Scenery is drawn in board coordinates under the board's full camera
  /// transform (the same mapping as renderBattle, unclipped), so it follows
  /// zoom and pan with the ground and runs on under the chrome.
  void _renderScenery(Canvas canvas, BoardProjection projection) {
    if (_sceneryPieces.isEmpty) return;
    canvas.save();
    canvas.translate(_boardTranslation.dx, _boardTranslation.dy);
    canvas.scale(_boardScale);
    _sceneryPainter.paint(
      canvas,
      projection: projection,
      pieces: _sceneryPieces,
    );
    canvas.restore();
  }

  /// Suppresses [onTapUp] board handling while set. The page raises it
  /// once a second board pointer joins a gesture sequence and clears it
  /// at the next sequence's initial down.
  void setBoardTapUpSuppressed(bool suppressed) =>
      _suppressBoardTapUp = suppressed;

  @override
  void onTapUp(TapUpEvent event) {
    // A dock placement drag owns board input while it is actually in
    // flight: a separate finger's board release must not clear the
    // selection or cancel the preview out from under the drag. A
    // leftover preview with no drag in progress does not block the tap —
    // the tap clears the selection (and the preview with it) as it did
    // before. Multi-pointer camera attempts are suppressed the same way
    // (see [_suppressBoardTapUp]).
    if (_suppressBoardTapUp || _towerPlacementDragActive) return;
    handleBoardTap(event.canvasPosition.toOffset());
  }

  /// Maps [canvasPosition] (GameWidget-local) to the grid cell it lands on,
  /// or null when it misses the board. Path cells are included: during waves
  /// enemies travel on them and must stay tappable through overlay chrome.
  GridPosition? boardCellAt(Offset canvasPosition) {
    final boardPosition = _canvasToBoard(canvasPosition);
    if (boardPosition == null) return null;
    return _projection?.cellAt(boardPosition);
  }

  /// Canvas anchor for selection chrome; the board remains the geometry owner.
  Offset boardCellCenter(GridPosition position) => _boardToCanvas(
    _projection?.cellAnchor(position) ?? _cellCenter(position).toOffset(),
  );

  Offset _boardToCanvas(Offset tilted) =>
      tilted * _boardScale + _boardTranslation;

  /// Where a flat simulation point at [height] is on screen.
  @visibleForTesting
  Offset boardPointOnCanvas(Offset flat, {double height = 0}) =>
      _boardToCanvas(_projection!.project(flat, height: height));

  /// Routes a widget-layer tap to board handling when it lands on a board
  /// cell, returning whether the tap was consumed. Lets overlay chrome (e.g.
  /// the collapsed next-wave scanner) forward a tap that would otherwise be
  /// swallowed while it hovers over a board cell, without the caller needing
  /// to query board geometry directly. Taps that miss the board are left to
  /// the overlay's own handling.
  bool tryHandleBoardTap(Offset canvasPosition) {
    if (boardCellAt(canvasPosition) == null) {
      return false;
    }
    handleBoardTap(canvasPosition);
    return true;
  }

  /// Applies the same selection logic as a raw board tap. Lets widget-layer
  /// chrome (e.g. the collapsed next-wave scanner) forward a tap that would
  /// otherwise be swallowed while it hovers over a board cell.
  void handleBoardTap(Offset canvasPosition) {
    // A hidden position (zoomed, outside the viewport) exits before any
    // enemy/member-art lookup, so it cannot select, deploy, inspect, or
    // clear a live-wave inspection. At fit _canvasToBoard never returns
    // null and the previous miss/dismiss behavior is unchanged.
    final boardPosition = _canvasToBoard(canvasPosition);
    if (boardPosition == null) return;
    if (_session.phase == GamePhase.won || _session.phase == GamePhase.lost) {
      return;
    }
    if (_session.pendingRunModuleOffer != null) {
      return;
    }

    if (_session.phase == GamePhase.wave) {
      final enemy = _enemyAt(boardPosition);
      if (enemy != null) {
        _setInspectedEnemy(enemy.enemyId);
        _publishSnapshot();
        return;
      }
      _setInspectedEnemy(null);
    }

    final tappedCell = _projection?.cellAt(boardPosition);

    // A member opens from its feet cell. Its head also spills over the cell
    // above, and a tap on that art counts as a tap on the member, unless the
    // cell under the tap is an open deploy target: players aim at the middle
    // of the cell they want to deploy on, so an open cell stays fully
    // tappable and only path ground or the area off the board falls through
    // to the art.
    var tower = tappedCell == null ? null : _session.towerAt(tappedCell);
    if (tower == null &&
        (tappedCell == null ||
            !BoardLayout.isBuildableCell(
              tappedCell,
              pathCells: stage.pathCells,
            ))) {
      tower = _memberArtAt(boardPosition);
    }
    if (tower != null) {
      _selectedCell = null;
      _selectedTower = tower;
      _board?.selectedCell = tower.position;
      _publishSnapshot();
      return;
    }

    // A tap on bare board while a member's menu is open only dismisses it.
    // Selecting the tapped cell as well would swap the Start button for the
    // squad dock, so the next tap meant for Start would miss.
    if (tappedCell == null || _selectedTower != null) {
      _clearSelection();
      _publishSnapshot();
      return;
    }

    _selectedCell = tappedCell;
    _selectedTower = null;
    _board?.selectedCell = tappedCell;
    _publishSnapshot();
  }

  /// The deployed member whose drawn art covers [boardPosition], if any. Two
  /// members' art only overlaps inside a feet cell, which the grid resolves
  /// before this runs, so at most one member can match here.
  PlacedTower? _memberArtAt(Offset boardPosition) {
    for (final component in _towerComponents.values) {
      final cell = component.placedTower.position;
      final feet = _projection!.cellAnchor(cell);
      if (component.artHitBounds.shift(feet).contains(boardPosition)) {
        return _session.towerAt(cell);
      }
    }
    return null;
  }

  void placeTower(Character character) {
    final position = _selectedCell;
    if (position == null) {
      _publishSnapshot(
        feedback: _draftBlock() ?? _neutral(l10n.toastSelectOpenCell),
      );
      return;
    }
    _placeTowerAt(position, character);
  }

  /// Shared placement mutation for the tap path and the drag-commit path.
  /// GameSession.placeTower stays the only mutation authority.
  void _placeTowerAt(GridPosition position, Character character) {
    final result = _session.placeTower(position, character);
    if (!result.isAllowed) {
      _publishSnapshot(feedback: _placementFeedback(result.failure));
      return;
    }

    final tower = _session.towerAt(position);
    if (tower != null) {
      _addTowerComponent(tower);
    }
    _clearSelection();
    gameFeedback.towerConfirmed();
    _publishSnapshot();
  }

  /// Begins a drag placement preview. Stores the character only; validity is
  /// resolved per-pointer-update through GameSession.validatePlacement.
  void beginTowerPlacementPreview(Character character) {
    _previewCharacter = character;
    _previewCell = null;
    _previewAllowed = false;
    _previewRange = 0;
    _syncBoardPreview();
  }

  /// Maps a GameWidget-local pointer position through boardCellAt and
  /// validates the candidate cell through the session. Publishes no snapshot.
  void updateTowerPlacementPreview(Offset canvasPosition) {
    final character = _previewCharacter;
    if (character == null) {
      return;
    }
    final cell = boardCellAt(canvasPosition);
    if (cell == null) {
      _previewCell = null;
      _previewAllowed = false;
      _previewRange = 0;
      _syncBoardPreview();
      return;
    }
    final result = _session.validatePlacement(cell, character);
    final double range = result.isAllowed
        ? _session
              .resolveTowerStats(
                PlacedTower(
                  id: -1,
                  character: character,
                  characterLevel: _session.squadLevel(character) ?? 1,
                  position: cell,
                ),
              )
              .range
        : 0;
    _previewCell = cell;
    _previewAllowed = result.isAllowed;
    _previewRange = range;
    _syncBoardPreview();
  }

  /// Commits the drag at the provided final position. An off-board final
  /// position always cancels — it never falls back to the last candidate or
  /// the selected cell.
  void commitTowerPlacementPreview(Offset canvasPosition) {
    final character = _previewCharacter;
    if (character == null) {
      return;
    }
    final cell = boardCellAt(canvasPosition);
    cancelTowerPlacementPreview();
    if (cell == null) {
      return;
    }
    _placeTowerAt(cell, character);
  }

  void cancelTowerPlacementPreview() {
    _towerPlacementDragActive = false;
    _previewCharacter = null;
    _previewCell = null;
    _previewAllowed = false;
    _previewRange = 0;
    _syncBoardPreview();
  }

  void _syncBoardPreview() {
    final board = _board;
    if (board == null) {
      return;
    }
    board.previewActive = _previewCharacter != null;
    board.previewBuildableCells = {
      if (_previewCharacter case final character?)
        for (var row = 0; row < BoardLayout.rows; row++)
          for (var column = 0; column < BoardLayout.columns; column++)
            if (_session
                .validatePlacement(GridPosition(column, row), character)
                .isAllowed)
              GridPosition(column, row),
    };
    board.previewCandidate = _previewCell;
    board.previewAllowed = _previewAllowed;
    board.previewRange = _previewRange;
  }

  void upgradeSelectedTower() {
    final tower = _selectedTower;
    if (tower == null) {
      _publishSnapshot(
        feedback: _draftBlock() ?? _neutral(l10n.toastSelectMember),
      );
      return;
    }

    if (!_session.upgradeTower(tower.id)) {
      _publishSnapshot(feedback: _draftBlock() ?? _upgradeFeedback(tower));
      return;
    }

    _replaceSelectedTower(tower.position);
    gameFeedback.towerConfirmed();
    _publishSnapshot();
  }

  /// Reads the updated session tower back into the selection and its
  /// component. The selection refreshes even when the component has not
  /// mounted; the component update applies only when present. No
  /// recreation, so cooldowns and targeting survive.
  void _replaceSelectedTower(GridPosition position) {
    final updated = _session.towerAt(position);
    if (updated == null) {
      return;
    }
    _selectedTower = updated;
    _towerComponents[updated.id]?.updateTower(updated);
  }

  /// Tells the player that Recall needs a press and hold, after a short tap on
  /// it that recalled nothing.
  void showRecallHint() =>
      _publishSnapshot(feedback: _neutral(l10n.toastHoldToRecall));

  void sellSelectedTower() {
    final tower = _selectedTower;
    if (tower == null) {
      _publishSnapshot(
        feedback: _draftBlock() ?? _neutral(l10n.toastSelectMember),
      );
      return;
    }

    final refund = _session.sellTower(tower.id);
    if (refund == null) {
      _publishSnapshot(
        feedback: _draftBlock() ?? _neutral(l10n.toastRecallBetweenWaves),
      );
      return;
    }

    final component = _towerComponents.remove(tower.id);
    component?.removeFromParent();
    // Sweep the tracked set, not children: a drone/field queued in the same
    // update that ended the wave is not in children until the next lifecycle
    // pass, and removeFromParent cancels that pending mount.
    for (final entity in _combatEntityComponents.toList()) {
      if ((entity is DroneComponent && entity.ownerTowerId == tower.id) ||
          (entity is GravityFieldComponent &&
              entity.ownerTowerId == tower.id)) {
        entity.removeFromParent();
        _combatEntityComponents.remove(entity);
      }
    }
    _activeDronesByTower.remove(tower.id);
    _clearSelection();
    gameFeedback.towerSold();
    _publishSnapshot(feedback: _neutral(l10n.toastRecalled(refund)));
  }

  void setTargetingMode(TowerTargetingMode mode) {
    final tower = _selectedTower;
    if (tower == null) {
      _publishSnapshot(
        feedback: _draftBlock() ?? _neutral(l10n.toastSelectMember),
      );
      return;
    }

    if (!_session.setTargetingMode(tower.id, mode)) {
      _publishSnapshot(
        feedback: _draftBlock() ?? _neutral(l10n.toastTargetingBuildOnly),
      );
      return;
    }

    _replaceSelectedTower(tower.position);
    _publishSnapshot();
  }

  /// Spends battle gold to raise the selected member's persistent level by
  /// one. [expectedTowerId] guards a stale selection and [expectedLevel]
  /// guards a stale displayed price — either mismatch (or any denied
  /// session gate) returns null with no mutation. On success the snapshot
  /// publishes synchronously before returning, a gold ring tracks the
  /// member, and the returned record carries the purchase identity for the
  /// page's save queue. No sound is emitted here; the page plays the
  /// existing level-up cue once the save is queued.
  ({Character character, int level})? buySelectedMemberLevel(
    int expectedTowerId,
    int expectedLevel,
  ) {
    final selected = _selectedTower;
    if (selected == null || selected.id != expectedTowerId) {
      return null;
    }
    final bought = _session.buyMemberLevel(expectedTowerId, expectedLevel);
    if (bought == null) {
      return null;
    }
    _replaceSelectedTower(bought.position);
    final component = _towerComponents[bought.id];
    // Surviving drones/fields keep the stats they were launched with;
    // refresh the bought member's tracked entities (the selectRunModule
    // seam) so every damage channel reflects the purchase next wave.
    if (component != null) {
      for (final entity in _combatEntityComponents.toList()) {
        if (entity is DroneComponent && entity.ownerTowerId == bought.id) {
          entity.updateStats(component.stats);
        } else if (entity is GravityFieldComponent &&
            entity.ownerTowerId == bought.id) {
          entity.updateStats(component.stats);
        }
      }
    }
    _addCombatFeedback(
      CombatFeedbackComponent.levelUp(
        origin: component?.position.clone() ?? _cellCenter(bought.position),
        radius: component?.radius ?? _towerRadius,
      ),
    );
    _publishSnapshot();
    return (character: bought.character, level: bought.characterLevel);
  }

  void startWave() {
    if (!_session.startWave()) {
      _publishSnapshot(
        feedback: _draftBlock() ?? _warning(l10n.toastWaveCannotStart),
      );
      return;
    }

    gameFeedback.waveStarted();
    _autoStartCountdownRemaining = null;
    _resetWaveSpawnState();
    _clearSelection();
    _publishSnapshot();
  }

  void selectRunModule(int offerId, RunModuleId moduleId) {
    if (!_session.selectRunModule(offerId: offerId, moduleId: moduleId)) {
      return;
    }

    for (final component in _towerComponents.values) {
      component.updateTower(component.placedTower);
    }
    for (final drone in children.whereType<DroneComponent>()) {
      final ownerTower = _towerComponents[drone.ownerTowerId];
      if (ownerTower != null) {
        drone.updateStats(ownerTower.stats);
      }
    }
    for (final field in children.whereType<GravityFieldComponent>()) {
      final ownerTower = _towerComponents[field.ownerTowerId];
      if (ownerTower != null) {
        field.updateStats(ownerTower.stats);
      }
    }
    _startAutoStartCountdownIfNeeded();
    gameFeedback.moduleSelected();
    _publishSnapshot();
  }

  void restart({
    CampaignModifiers? campaignModifiers,
    Iterable<RunModuleId>? availableRunModules,
  }) {
    _clearCombatComponents(removeTowers: true);
    _resetWaveSpawnState();
    _nextEnemyId = 1;
    _clearSelection();
    // A restarted battle starts fitted; waves, pause, pacing and the module
    // draft never touch the camera.
    resetBoardCamera();
    _session.restart(
      campaignModifiers: campaignModifiers,
      availableRunModules: availableRunModules,
    );
    _resetPacing();
    _layoutBoardIfReady();
    _publishSnapshot();
  }

  /// Publishes [message] as the current snapshot feedback without mutating
  /// any other game state. Used by the UI to surface campaign-persistence
  /// failures on top of the live game snapshot.
  void overrideFeedback(
    String message, {
    FeedbackTone tone = FeedbackTone.neutral,
  }) {
    _publishSnapshot(feedback: (text: message, tone: tone));
  }

  void returnToMap() {
    if (_session.phase == GamePhase.wave) {
      _publishSnapshot(feedback: _neutral(l10n.toastFinishWaveBeforeReturning));
      return;
    }
    _clearSelection();
    onReturnToMap?.call();
  }

  void togglePause() {
    if (_session.phase == GamePhase.won || _session.phase == GamePhase.lost) {
      return;
    }

    _isPaused = !_isPaused;
    _applyTimeScale();
    _publishSnapshot();
  }

  void setSpeedMultiplier(double multiplier) {
    if (_session.phase == GamePhase.won || _session.phase == GamePhase.lost) {
      return;
    }
    if (!supportedSpeedMultipliers.contains(multiplier)) {
      return;
    }

    _speedMultiplier = multiplier;
    _applyTimeScale();
    _publishSnapshot();
  }

  void toggleAutoStart() {
    if (_session.phase == GamePhase.won || _session.phase == GamePhase.lost) {
      return;
    }

    _autoStartEnabled = !_autoStartEnabled;
    if (!_autoStartEnabled) {
      _autoStartCountdownRemaining = null;
    } else {
      _startAutoStartCountdownIfNeeded();
    }
    _publishSnapshot();
  }

  bool _postFrameUpdatePending = false;

  @override
  void update(double dt) {
    if (_isPaused) {
      processLifecycleEvents();
      _removeInactiveEnemyReferences();
      return;
    }
    // Flame's GameWidget calls update(0) from inside its LayoutBuilder's
    // layout pass, i.e. while the framework is in persistent callbacks.
    // Settling gameplay there lets combat callbacks — a resolved kill, a
    // leak, a finished wave — publish snapshots and fire win/loss
    // callbacks while Flutter is building, which it forbids. Lifecycle
    // still settles inline so pending mounts keep their timing; the
    // gameplay tick reruns on the frame's post-frame slot where those
    // side effects are legal. Repeated build passes share the one
    // deferred settle, and a removed game skips it entirely.
    if (dt == 0 &&
        SchedulerBinding.instance.schedulerPhase ==
            SchedulerPhase.persistentCallbacks) {
      processLifecycleEvents();
      _removeInactiveEnemyReferences();
      if (!_postFrameUpdatePending) {
        _postFrameUpdatePending = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _postFrameUpdatePending = false;
          if (!isRemoved) {
            update(0);
          }
        });
      }
      return;
    }
    if (!reduceMotion) {
      _ambientTime += dt;
    }
    final scaledDt = dt * _speedMultiplier;

    super.update(dt);
    _removeInactiveEnemyReferences();

    if (scaledDt > 0 && _tickAutoStartCountdown(scaledDt)) return;
    if (_session.phase != GamePhase.wave) return;

    if (scaledDt > 0) {
      _tickEnemyLogic(scaledDt);
    }
    _removeInactiveEnemyReferences();
    // A reach-base defeat or combat-triggered loss inside _tickEnemyLogic can
    // flip the phase out of wave. Don't spawn or finish-wave after that —
    // _handleEnemyReachedBase already cleaned up combat components and reset
    // spawn state. Spawning here would repopulate the board post-defeat.
    if (_session.phase != GamePhase.wave) return;
    if (scaledDt > 0) {
      _spawnWaveEnemies(scaledDt);
    }
    _finishWaveIfComplete();
  }

  void _tickEnemyLogic(double dt) {
    for (final enemy in _activeEnemyComponents.values.toList()) {
      if (_session.phase != GamePhase.wave) break; // defeat/win ended combat
      if (!_activeEnemyComponents.containsKey(enemy.enemyId)) {
        continue; // cleared this loop
      }
      final logic = enemy.logic;
      if (!logic.isAlive) continue;
      final result = logic.tick(dt);
      enemy.syncRender();
      if (result.overlayDirty) enemy.markOverlayDirty();
      if (result.reachedBase) {
        enemy.resolveReachedBase();
      } else if (result.diedByCorrosion) {
        enemy.resolveKilled();
      } else {
        final bossDef = logic.stats is BossDefinition
            ? logic.stats as BossDefinition
            : null;
        final mechanic = bossDef?.summonMechanic;
        if (mechanic != null) {
          for (var i = 0; i < result.summonsDue; i++) {
            _handleSummonMinions(enemy, mechanic.count);
          }
        }
      }
    }
  }

  void _layoutBoard(Vector2 gameSize) {
    if (gameSize.x <= 0 || gameSize.y <= 0) {
      return;
    }

    final cellSize = (gameSize.x / BoardLayout.columns)
        .clamp(0, gameSize.y / BoardLayout.rows)
        .toDouble();
    final boardWidth = BoardLayout.columns * cellSize;
    final boardHeight = BoardLayout.rows * cellSize;
    final boardOrigin = Offset(
      (gameSize.x - boardWidth) / 2,
      ((gameSize.y - boardHeight - 176) / 2).clamp(0, double.infinity),
    );

    _cellSize = cellSize;
    _boardOrigin = boardOrigin;
    _projection = BoardProjection(
      cellSize: cellSize,
      origin: boardOrigin,
      pathCells: stage.pathCells,
    );
    _sceneryPieces = BoardScenery.piecesFor(_projection!, stage.pathCells);
    _updateBoardTransform();
    // The skin fills the viewport; the grid sits above the command dock.
    final existingBackdrop = _boardBackdrop;
    if (existingBackdrop != null &&
        identical(existingBackdrop.image, _boardImage)) {
      existingBackdrop.size = gameSize.clone();
      if (existingBackdrop.parent == null) {
        add(existingBackdrop);
      }
    } else {
      existingBackdrop?.removeFromParent();
      _boardBackdrop = BoardBackdropComponent(
        image: _boardImage,
        size: gameSize.clone(),
        priority: -1,
      );
      add(_boardBackdrop!);
    }

    final selectedCell = _selectedTower?.position ?? _selectedCell;
    final selectedRange = _selectedTower == null
        ? 0.0
        : _session.resolveTowerStats(_selectedTower!).range;
    final existingBoard = _board;
    if (existingBoard != null &&
        existingBoard.cellSize == _cellSize &&
        identical(existingBoard.pathTiles, _pathTiles) &&
        _samePathCells(existingBoard.pathCells, stage.pathCells)) {
      existingBoard
        ..position = Vector2(_boardOrigin.dx, _boardOrigin.dy)
        ..selectedCell = selectedCell
        ..selectedRange = selectedRange;
      if (existingBoard.parent == null) {
        add(existingBoard);
      }
    } else {
      existingBoard?.removeFromParent();
      _board = BoardComponent(
        cellSize: _cellSize,
        pathCells: stage.pathCells,
        bankRise: _projection!.bankRise,
        selectedCell: selectedCell,
        pathTiles: _pathTiles,
        position: Vector2(_boardOrigin.dx, _boardOrigin.dy),
        priority: 0,
      )..selectedRange = selectedRange;
      add(_board!);
    }
    _syncBoardPreview();
    _layoutEndpoints();

    for (final tower in _towerComponents.values) {
      tower.position = _cellCenter(tower.placedTower.position);
      tower.radius = _towerRadius;
    }
  }

  /// Stands the gate and the Hearth on the ends of the route.
  void _layoutEndpoints() {
    final reusable =
        _endpoints.isNotEmpty &&
        _endpoints.every(
          (endpoint) =>
              endpoint.cellSize == _cellSize &&
              identical(endpoint.spriteSheet, _spriteSheet),
        );
    if (!reusable) {
      for (final endpoint in _endpoints) {
        endpoint.removeFromParent();
      }
      _endpoints = [
        for (final end in BoardEndpoint.values)
          BoardEndpointComponent(
            endpoint: end,
            cellSize: _cellSize,
            spriteSheet: _spriteSheet,
            priority: 5,
          ),
      ];
      addAll(_endpoints);
    }
    for (final endpoint in _endpoints) {
      endpoint.position = _cellCenter(switch (endpoint.endpoint) {
        BoardEndpoint.gate => stage.pathCells.first,
        BoardEndpoint.hearth => stage.pathCells.last,
      });
    }
  }

  static bool _samePathCells(List<GridPosition> a, List<GridPosition> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i += 1) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _addTowerComponent(PlacedTower tower) {
    final component = TowerComponent(
      tower: tower,
      center: _cellCenter(tower.position),
      radius: _towerRadius,
      resolveStats: _session.resolveTowerStats,
      acquireTarget: _selectTargetForTower,
      launchProjectile: _launchProjectile,
      hasLaunchCapacity: _memberHasLaunchCapacity,
      spriteSheet: _spriteSheet,
      towerVarietySheet: _towerVarietySheet,
      chibiSprite: _chibiSprites[tower.character],
      attackFrames: _attackFrames[tower.character],
      priority: 10,
    );
    _towerComponents[tower.id] = component;
    add(component);
  }

  /// Wind-up capacity predicate for the attack animation (HPA-1172 task
  /// 3b): non-drone styles can never be rejected, while a drone bay is
  /// eligible only while its launch capacity (per-tower and session cap,
  /// recomputed per call) is non-zero.
  bool _memberHasLaunchCapacity(TowerComponent tower) {
    return tower.stats.droneCount <= 0 || allowedDroneLaunchesFor(tower) > 0;
  }

  EnemyComponent? _selectTargetForTower(TowerComponent tower) {
    final candidates = _activeEnemyComponents.values
        .where((enemy) => enemy.isAlive)
        .map((enemy) => enemy.targetCandidate);
    final selected = TowerTargeting.selectTarget(
      tower: TargetPoint(x: tower.position.x, y: tower.position.y),
      range: tower.stats.range,
      candidates: candidates,
      mode: tower.placedTower.targetingMode,
    );
    if (selected == null) {
      return null;
    }
    return _activeEnemyComponents[selected.id];
  }

  bool _launchProjectile(TowerComponent tower, EnemyComponent target) {
    if (tower.stats.fieldRadius > 0 && tower.stats.fieldDuration > 0) {
      _trackCombatEntity(
        GravityFieldComponent(
          ownerTowerId: tower.placedTower.id,
          stats: tower.stats,
          center: target.position,
          enemiesProvider: () => _activeEnemyComponents.values,
          priority: 25,
        ),
      );
      gameFeedback.towerFired(tower.stats.type);
      return true;
    }

    // Where the weapon is drawn from the feet: derived from the same
    // candidate facing the tower commits on success, read-only here, never
    // assigned. Physics ignores it. Without the bottom-anchored chibi the
    // visible fallback is centered instead.
    final candidate = resolveAttackFacing(
      targetX: target.position.x,
      memberX: tower.position.x,
      current: tower.facing,
    );
    final anchor = attackWeaponAnchor(
      character: tower.placedTower.character,
      facing: candidate,
      drawSize: tower.drawSize,
    );
    final weaponOffset = tower.chibiSprite == null
        ? Offset.zero
        : Offset(anchor.dx, anchor.dy);

    if (tower.stats.droneCount > 0) {
      return _launchDrones(
        tower,
        initialRenderOffset: Vector2(weaponOffset.dx, weaponOffset.dy),
        renderOffsetSeconds: _renderOffsetSeconds(
          tower.position.distanceTo(target.position),
          DroneComponent.speed, // the bay's fixed board-units-per-second cruise
        ),
      );
    }

    _trackCombatEntity(
      ProjectileComponent(
        stats: tower.stats,
        target: target,
        startPosition: tower.position,
        enemiesProvider: () => _activeEnemyComponents.values,
        spriteSheet: _spriteSheet,
        towerVarietySheet: _towerVarietySheet,
        onCombatFeedback: _addCombatFeedback,
        priority: 30,
        weaponOffset: weaponOffset,
      ),
    );
    gameFeedback.towerFired(tower.stats.type);
    return true;
  }

  /// Decay budget T for a drone's cosmetic launch glide: min(0.12 s, launch
  /// distance / speed). A nonpositive speed or a zero distance gives 0 —
  /// no drawn offset at all.
  double _renderOffsetSeconds(double distance, double speed) {
    if (distance <= 0 || speed <= 0) {
      return 0;
    }
    return math.min(0.12, distance / speed);
  }

  /// Adds a transient combat entity (projectile, drone, gravity field),
  /// tracking it so _clearCombatComponents can cancel a still-queued mount.
  void _trackCombatEntity(Component entity) {
    // Expired entities self-remove; pruning keeps the set to pending/live
    // entities instead of retaining everything launched since the last
    // teardown.
    _combatEntityComponents.removeWhere(
      (entity) => entity.isRemoved || entity.isRemoving,
    );
    _combatEntityComponents.add(entity);
    add(entity);
  }

  /// Read-only launch capacity for [tower]: the drone batch the bay may
  /// launch right now (0 for non-drone styles), honoring both the per-tower
  /// and the session cap. Side-effect free and recomputed on every call —
  /// the wind-up eligibility check (HPA-1172 task 3b) reuses this.
  int allowedDroneLaunchesFor(TowerComponent tower) {
    return CombatEffects.allowedDroneLaunches(
      requested: tower.stats.droneCount,
      active: _activeDronesByTower[tower.placedTower.id] ?? 0,
      maxActive: tower.stats.maxActiveDrones,
      sessionActive: _activeDroneCount,
      maxSessionActive: _maxActiveDronesInSession,
    );
  }

  bool _launchDrones(
    TowerComponent tower, {
    required Vector2 initialRenderOffset,
    required double renderOffsetSeconds,
  }) {
    final allowed = allowedDroneLaunchesFor(tower);
    if (allowed <= 0) {
      return false;
    }

    _activeDronesByTower[tower.placedTower.id] =
        (_activeDronesByTower[tower.placedTower.id] ?? 0) + allowed;
    for (var index = 0; index < allowed; index += 1) {
      _trackCombatEntity(
        DroneComponent(
          ownerTowerId: tower.placedTower.id,
          stats: tower.stats,
          startPosition: tower.position,
          acquireTarget: _selectNearestEnemyForDrone,
          onExpired: _handleDroneExpired,
          onCombatFeedback: _addCombatFeedback,
          priority: 35,
          initialRenderOffset: initialRenderOffset,
          renderOffsetSeconds: renderOffsetSeconds,
        ),
      );
    }
    // One firing sound per successful launch batch, never at capacity.
    gameFeedback.towerFired(tower.stats.type);
    return true;
  }

  int get _activeDroneCount =>
      _activeDronesByTower.values.fold(0, (total, active) => total + active);

  int get _maxActiveDronesInSession {
    var maxActive = 0;
    for (final tower in _towerComponents.values) {
      maxActive = math.max(maxActive, tower.stats.maxActiveDrones);
    }
    return maxActive;
  }

  EnemyComponent? _selectNearestEnemyForDrone(Vector2 position) {
    EnemyComponent? selected;
    var selectedDistance = double.infinity;

    for (final enemy in _activeEnemyComponents.values) {
      if (!enemy.isAlive) {
        continue;
      }

      final distance = enemy.position.distanceTo(position);
      if (distance < selectedDistance) {
        selected = enemy;
        selectedDistance = distance;
      }
    }

    return selected;
  }

  /// The enemy drawn under [tilted], the one in front when several are. A tap
  /// that misses every body goes to the nearest one within touch size.
  EnemyComponent? _enemyAt(Offset tilted) {
    final viewport = _boardViewport;
    // List.sort is not stable; among equal rows the later one is in front.
    final frontToBack =
        _activeEnemyComponents.values
            .where((enemy) => enemy.isAlive && enemy.parent != null)
            .indexed
            .toList()
          ..sort((a, b) {
            final byDepth = b.$2.depth.compareTo(a.$2.depth);
            return byDepth != 0 ? byDepth : b.$1.compareTo(a.$1);
          });
    EnemyComponent? nearest;
    var nearestDistance = double.infinity;
    for (final (_, enemy) in frontToBack) {
      final feet = _projection!.project(enemy.position.toOffset());

      // At zoom a fully clipped sprite is invisible, so it must not
      // answer taps merely because its touch radius reaches into the
      // viewport; the tap belongs to board-cell handling. Fitted hit
      // behavior (and the minimum touch radius for visible enemies) is
      // unchanged.
      if (!_camera.isFitted &&
          viewport != null &&
          !bodyIntersectsViewport(
            viewport: viewport,
            screenAnchor: _boardToCanvas(feet),
            scale: _boardScale,
            body: enemy.bodyBox,
          )) {
        continue;
      }

      final body = enemy.bodyBox.shift(feet);
      if (body.contains(tilted)) return enemy;
      final touchRadius = math.max(enemy.radius * 1.8, 24 / _boardScale);
      final distance = (body.center - tilted).distance;
      if (distance <= touchRadius && distance < nearestDistance) {
        nearest = enemy;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  void _setInspectedEnemy(int? enemyId) {
    if (_inspectedEnemyId == enemyId) {
      return;
    }

    final previous = _inspectedEnemyId;
    if (previous != null) {
      _activeEnemyComponents[previous]?.setInspected(false);
    }

    _inspectedEnemyId = enemyId;
    if (enemyId != null) {
      _activeEnemyComponents[enemyId]?.setInspected(true);
    }
  }

  void _handleDroneExpired(DroneComponent drone) {
    final current = _activeDronesByTower[drone.ownerTowerId] ?? 0;
    _activeDronesByTower[drone.ownerTowerId] = math.max(0, current - 1);
  }

  void _resetWaveSpawnState() {
    _spawnTimer = 0;
    _spawnedCount = 0;
    _activeGroupIndex = 0;
    _spawnedInGroup = 0;
    _summonedCount = 0;
  }

  bool _tickAutoStartCountdown(double dt) {
    if (_session.pendingRunModuleOffer != null) {
      _autoStartCountdownRemaining = null;
      return false;
    }

    final remaining = _autoStartCountdownRemaining;
    if (remaining == null) {
      return false;
    }
    if (_session.phase != GamePhase.build) {
      _autoStartCountdownRemaining = null;
      _publishSnapshot();
      return false;
    }

    final nextRemaining = remaining - dt;
    if (nextRemaining > 0) {
      _autoStartCountdownRemaining = nextRemaining;
      _publishSnapshot();
      return false;
    }

    _autoStartCountdownRemaining = null;
    startWave();
    return true;
  }

  void _startAutoStartCountdownIfNeeded() {
    if (_autoStartEnabled &&
        _autoStartCountdownRemaining == null &&
        _session.pendingRunModuleOffer == null &&
        _session.phase == GamePhase.build &&
        _session.clearedWaveCount > 0 &&
        _session.activeWave != null) {
      _autoStartCountdownRemaining = autoStartCountdownSeconds;
    }
  }

  void _spawnWaveEnemies(double dt) {
    final wave = _session.activeWave;
    if (wave == null || _spawnedCount >= wave.enemyCount) {
      return;
    }

    _spawnTimer -= dt;
    while (_spawnTimer <= 0 && _spawnedCount < wave.enemyCount) {
      final group = wave.groups[_activeGroupIndex];
      _spawnedCount += 1;
      _spawnedInGroup += 1;
      _spawnEnemy(group.enemyStats);

      if (_spawnedInGroup >= group.enemyCount) {
        _activeGroupIndex += 1;
        _spawnedInGroup = 0;
        if (_activeGroupIndex >= wave.groups.length) {
          _spawnTimer = 0;
          return;
        }
        _spawnTimer += wave.groups[_activeGroupIndex].initialDelay;
      } else {
        _spawnTimer += StageModifierRules.nextSpawnDelay(
          stats: group.enemyStats,
          spawnedInGroup: _spawnedInGroup,
          baseSpawnInterval: group.spawnInterval,
          stageModifiers: stage.modifiers,
        );
      }
    }
  }

  List<Offset> _offsetWaypoints(List<Vector2> v) => [
    for (final p in v) Offset(p.x, p.y),
  ];

  EnemyModifierProfile _enemyModifierProfile(EnemyStats stats) {
    return StageModifierRules.enemyProfile(
      stats: stats,
      stageModifiers: stage.modifiers,
      healthMultiplier: _session.enemyHealthMultiplier,
    );
  }

  void _spawnEnemy(EnemyStats stats) {
    final bossDef = stats is BossDefinition ? stats : null;
    final waypoints = _pathWaypoints();
    final logic = EnemyLogic(
      enemyId: _nextEnemyId,
      stats: stats,
      waypoints: _offsetWaypoints(waypoints),
      modifierProfile: _enemyModifierProfile(stats),
    );
    final enemy = EnemyComponent(
      enemyId: _nextEnemyId,
      stats: stats,
      logic: logic,
      cellSize: _cellSize,
      enemySprites: _enemySprites,
      spriteSheet: _spriteSheet,
      towerVarietySheet: _towerVarietySheet,
      bossSheet: _bossSheet,
      bossName: bossDef?.name(l10n),
      bossNameLocale: l10n.locale,
      onKilled: _handleEnemyKilled,
      onReachedBase: _handleEnemyReachedBase,
      radius: bossDef == null ? 11 : 20,
      priority: 20,
    );
    enemy.screenViewport = _boardViewport;
    _nextEnemyId += 1;
    _activeEnemyComponents[enemy.enemyId] = enemy;
    add(enemy);
    if (bossDef != null) {
      gameFeedback.bossArrived();
      _publishSnapshot();
    }
  }

  void _handleSummonMinions(EnemyComponent source, int count) {
    // Defensive: the boss may have been resolved (reached base / killed) on
    // the same frame its summon timer expired, or the wave may have ended
    // already. Do not repopulate the board in those cases.
    if (!source.isAlive) return;
    if (_session.phase != GamePhase.wave) return;
    final mechanic = (source.stats as BossDefinition).summonMechanic;
    if (mechanic == null) return;
    final active = _activeEnemyComponents.values
        .where((e) => e.minionOf == source.enemyId && e.isAlive)
        .length;
    final toSpawn = math.max(0, math.min(count, mechanic.maxActive - active));
    for (var i = 0; i < toSpawn; i++) {
      _spawnMinion(source, mechanic.minionStats);
    }
  }

  void _spawnMinion(EnemyComponent boss, EnemyStats stats) {
    final residualOffsets = boss.logic.residualWaypointsFromHere();
    if (residualOffsets.length < 2) return; // boss effectively at base; skip
    final logic = EnemyLogic(
      enemyId: _nextEnemyId,
      stats: stats,
      waypoints: residualOffsets,
      initialCompletedDistance: boss.logic.pathProgress,
      modifierProfile: _enemyModifierProfile(stats),
    );
    final enemy = EnemyComponent(
      enemyId: _nextEnemyId,
      stats: stats,
      logic: logic,
      cellSize: _cellSize,
      enemySprites: _enemySprites,
      spriteSheet: _spriteSheet,
      towerVarietySheet: _towerVarietySheet,
      minionOf: boss.enemyId,
      onKilled: _handleEnemyKilled,
      onReachedBase: _handleEnemyReachedBase,
      priority: 20,
    );
    enemy.screenViewport = _boardViewport;
    _nextEnemyId += 1;
    _activeEnemyComponents[enemy.enemyId] = enemy;
    add(enemy);
    _summonedCount += 1;
    _publishSnapshot();
  }

  void _addCombatFeedback(CombatFeedbackComponent feedback) {
    _emittedFeedbackCues += 1;
    // One audio request per resolved feedback component, regardless of how
    // many target positions it carries. enemyDestroyed/coreImpact cues are
    // visual-only here; kill and leak audio is emitted by their handlers.
    switch (feedback.kind) {
      case CombatFeedbackKind.splash:
        gameFeedback.splashImpact();
      case CombatFeedbackKind.chain:
        gameFeedback.chainImpact();
      case CombatFeedbackKind.pierce:
        gameFeedback.pierceImpact();
      case CombatFeedbackKind.enemyDestroyed:
      case CombatFeedbackKind.coreImpact:
      case CombatFeedbackKind.levelUp:
      case CombatFeedbackKind.impact:
        break;
    }
    // Expired cues self-remove; pruning keeps the set to pending/live cues
    // instead of retaining everything emitted since the last teardown.
    _combatFeedbackComponents.removeWhere(
      (cue) => cue.isRemoved || cue.isRemoving,
    );
    _combatFeedbackComponents.add(feedback);
    add(feedback);
  }

  void _handleEnemyKilled(EnemyComponent enemy) {
    _addCombatFeedback(
      CombatFeedbackComponent.enemyDestroyed(
        origin: enemy.position,
        radius: enemy.radius,
        lift: enemy.midBodyLift,
      ),
    );
    if (_inspectedEnemyId == enemy.enemyId) {
      _setInspectedEnemy(null);
    }
    _activeEnemyComponents.remove(enemy.enemyId);
    _session.rewardKill(
      StageModifierRules.effectiveKillReward(
        stats: enemy.stats,
        stageModifiers: stage.modifiers,
      ),
    );
    if (enemy.stats is BossDefinition) {
      gameFeedback.bossDefeated();
    } else if (_session.phase == GamePhase.wave) {
      gameFeedback.enemyDestroyed();
    }
    _publishSnapshot();
  }

  void _handleEnemyReachedBase(EnemyComponent enemy) {
    _addCombatFeedback(
      CombatFeedbackComponent.coreImpact(
        origin: enemy.position,
        radius: enemy.radius,
        lift: enemy.midBodyLift,
      ),
    );
    if (_inspectedEnemyId == enemy.enemyId) {
      _setInspectedEnemy(null);
    }
    _activeEnemyComponents.remove(enemy.enemyId);
    final phaseBeforeDamage = _session.phase;
    _session.damageBase(enemy.stats.baseDamage);
    final didLose =
        phaseBeforeDamage == GamePhase.wave && _session.phase == GamePhase.lost;

    if (didLose) {
      gameFeedback.baseDefeated();
      _clearCombatComponents(removeTowers: false);
      _resetWaveSpawnState();
      _resetPacing();
      _layoutBoardIfReady();
    } else if (phaseBeforeDamage == GamePhase.wave && !didLose) {
      gameFeedback.coreHit();
    }
    _publishSnapshot();
  }

  void _finishWaveIfComplete() {
    final wave = _session.activeWave;
    if (wave == null) {
      return;
    }
    if (_spawnedCount < wave.enemyCount || _activeEnemyComponents.isNotEmpty) {
      return;
    }

    _session.finishActiveWave();
    final didWin = _session.phase == GamePhase.won;
    if (didWin) {
      gameFeedback.missionVictory();
    } else {
      gameFeedback.waveCleared();
    }
    final hasPendingDraft = _session.pendingRunModuleOffer != null;
    _resetWaveSpawnState();
    if (didWin) {
      _resetPacing();
    } else if (hasPendingDraft) {
      _autoStartCountdownRemaining = null;
    } else {
      _startAutoStartCountdownIfNeeded();
    }
    StageCompletion? completion;
    if (didWin) {
      completion = StageCompletion(
        stage: stage,
        result: StageResult.fromVictoryBaseHealth(
          _session.baseHealth,
          startingBaseHealth: _session.startingBaseHealth,
        ),
        finalGold: _session.gold,
      );
    }
    _layoutBoardIfReady();
    _publishSnapshot();
    if (completion != null) {
      onStageWon?.call(completion);
    }
    if (mode == RunMode.endless) {
      onEndlessWaveCleared?.call(_session.clearedWaveCount);
    }
  }

  void _removeInactiveEnemyReferences() {
    final inspectedEnemyId = _inspectedEnemyId;
    if (inspectedEnemyId != null) {
      final inspectedEnemy = _activeEnemyComponents[inspectedEnemyId];
      if (inspectedEnemy == null || inspectedEnemy.isResolved) {
        _setInspectedEnemy(null);
      }
    }

    _activeEnemyComponents.removeWhere((_, enemy) => enemy.isResolved);
  }

  void _clearCombatComponents({required bool removeTowers}) {
    _setInspectedEnemy(null);
    for (final enemy in _activeEnemyComponents.values.toList()) {
      enemy.removeFromParent();
    }
    // removeFromParent cancels a still-queued add, so the tracked sets catch
    // entities and cues a children sweep cannot see yet.
    for (final entity in _combatEntityComponents.toList()) {
      entity.removeFromParent();
    }
    _combatEntityComponents.clear();
    for (final feedback in _combatFeedbackComponents.toList()) {
      feedback.removeFromParent();
    }
    _combatFeedbackComponents.clear();
    if (removeTowers) {
      for (final tower in _towerComponents.values.toList()) {
        tower.removeFromParent();
      }
      _towerComponents.clear();
    }
    _activeEnemyComponents.clear();
    _activeDronesByTower.clear();
  }

  Vector2 _cellCenter(GridPosition position) {
    final center = BoardLayout.cellCenter(
      position,
      cellSize: _cellSize,
      boardOrigin: _boardOrigin,
    );
    return Vector2(center.dx, center.dy);
  }

  List<Vector2> _pathWaypoints() {
    return stage.pathCells.map(_cellCenter).toList(growable: false);
  }

  /// Single transient board-interaction cleanup path: clears the selection
  /// and any active placement preview together.
  void _clearSelection() {
    _selectedCell = null;
    _selectedTower = null;
    _board?.selectedCell = null;
    cancelTowerPlacementPreview();
  }

  void _layoutBoardIfReady() {
    if (hasLayout) {
      _layoutBoard(size);
    }
  }

  void _applyTimeScale() {
    timeScale = _isPaused ? 0 : _speedMultiplier;
  }

  void _resetPacing() {
    _isPaused = false;
    _speedMultiplier = defaultSpeedMultiplier;
    _autoStartEnabled = false;
    _autoStartCountdownRemaining = null;
    _applyTimeScale();
  }

  bool _postFrameSnapshotPending = false;
  _Feedback? _deferredSnapshotFeedback;

  void _publishSnapshot({_Feedback? feedback}) {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (feedback != null) {
        _deferredSnapshotFeedback = feedback;
      }
      if (!_postFrameSnapshotPending) {
        _postFrameSnapshotPending = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (!_postFrameSnapshotPending) {
            return;
          }
          _postFrameSnapshotPending = false;
          final deferredFeedback = _deferredSnapshotFeedback;
          _deferredSnapshotFeedback = null;
          if (!isRemoved) {
            _publishSnapshotNow(feedback: deferredFeedback);
          }
        });
      }
      return;
    }
    _postFrameSnapshotPending = false;
    _deferredSnapshotFeedback = null;
    _publishSnapshotNow(feedback: feedback);
  }

  void _publishSnapshotNow({_Feedback? feedback}) {
    _board?.selectedRange = _selectedTower == null
        ? 0
        : _session.resolveTowerStats(_selectedTower!).range;
    var unresolvedActive = 0;
    for (final enemy in _activeEnemyComponents.values) {
      if (!enemy.isResolved) unresolvedActive += 1;
    }
    stateNotifier.value = _session.snapshot(
      selectedCell: _selectedCell,
      selectedTower: _selectedTower,
      feedback: feedback?.text,
      feedbackTone: feedback?.tone ?? FeedbackTone.neutral,
      isPaused: _isPaused,
      bossActive: _activeEnemyComponents.values.any(
        (enemy) => enemy.stats is BossDefinition,
      ),
      speedMultiplier: _speedMultiplier,
      autoStartEnabled: _autoStartEnabled,
      autoStartCountdownRemaining: _autoStartCountdownRemaining,
      waveEnemiesResolved: _spawnedCount + _summonedCount - unresolvedActive,
      waveEnemiesSummoned: _summonedCount,
    );
  }

  _Feedback _placementFeedback(PlacementFailure? failure) {
    return switch (failure) {
      PlacementFailure.invalidPhase => _neutral(l10n.toastDeployBetweenWaves),
      PlacementFailure.pendingModuleDraft => _neutral(
        l10n.toastChooseFieldModule,
      ),
      PlacementFailure.offBoard => _neutral(l10n.toastSelectBoardCell),
      PlacementFailure.pathBlocked => _warning(l10n.toastCannotDeployOnPath),
      PlacementFailure.occupied => _neutral(l10n.toastCellOccupied),
      PlacementFailure.insufficientGold => _warning(
        l10n.toastNotEnoughGoldToDeploy,
      ),
      PlacementFailure.notInSquad => _neutral(l10n.toastNotInSquad),
      PlacementFailure.alreadyDeployed => _neutral(l10n.toastAlreadyDeployed),
      null => _warning(l10n.toastCannotPlace),
    };
  }

  _Feedback? _draftBlock() => _session.pendingRunModuleOffer == null
      ? null
      : _neutral(l10n.toastChooseFieldModule);

  _Feedback _upgradeFeedback(PlacedTower tower) {
    if (_session.phase != GamePhase.build) {
      return _neutral(l10n.toastUpgradeBetweenWaves);
    }
    if (!tower.canUpgrade) {
      return _neutral(l10n.toastSignatureReached);
    }
    return _warning(l10n.toastNotEnoughGoldToUpgrade);
  }

  static _Feedback _neutral(String text) =>
      (text: text, tone: FeedbackTone.neutral);

  static _Feedback _warning(String text) =>
      (text: text, tone: FeedbackTone.warning);

  double get _towerRadius => (_cellSize * 0.28).clamp(8, 18).toDouble();
}
