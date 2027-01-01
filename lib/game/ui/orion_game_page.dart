import 'dart:async';
import 'dart:math' as math;

import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        GestureDisposition,
        kPanSlop,
        kTouchSlop,
        LongPressDownDetails,
        LongPressEndDetails,
        LongPressGestureRecognizer,
        PointerCancelEvent,
        PointerDownEvent,
        PointerEvent,
        PointerPanZoomStartEvent,
        PointerSignalEvent,
        PointerScrollEvent,
        PointerUpEvent,
        ScaleEndDetails,
        ScaleGestureRecognizer,
        ScaleStartDetails,
        ScaleUpdateDetails;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../assets/game_boss_sheet.dart';
import '../assets/game_sprite_sheet.dart';
import '../assets/game_tower_variety_sheet.dart';
import '../campaign/campaign_progress.dart';
import '../campaign/campaign_progress_store.dart';
import '../campaign/orion_campaign.dart';
import '../campaign/stage_definition.dart';
import '../feedback/feedback_preferences.dart';
import '../feedback/game_feedback.dart';
import '../feedback/game_music.dart';
import '../l10n/app_language.dart';
import '../l10n/l10n.dart';
import '../l10n/module_text.dart';
import '../l10n/stage_text.dart';
import '../models/game_models.dart';
import '../onboarding/contextual_tips.dart';
import '../onboarding/first_mission_guide.dart';
import '../onboarding/first_mission_guide_store.dart';
import '../orion_defense_game.dart';
import '../rules/flare_rules.dart';
import '../rules/module_offer_picker.dart';
import '../rules/run_module_unlocks.dart';
import '../rules/stage_modifier_rules.dart';
import '../rules/stage_scrip_rules.dart';
import '../l10n/character_text.dart';
import '../util/format.dart';
import 'camp_view.dart';
import 'codex_view.dart';
import 'command_toast.dart';
import 'feedback_settings_sheet.dart';
import 'flare_view.dart';
import 'first_mission_guide_callout.dart';
import 'mission_chrome.dart';
import 'mission_command_dock.dart';
import 'mission_report_content.dart';
import 'mission_report_panel.dart';
import 'orion_menu_shell.dart';
import 'orion_primary_button.dart';
import 'orion_surface.dart';
import 'orion_title_view.dart';
import 'orion_typography.dart';
import 'orion_ui_theme.dart';
import 'run_module_draft_panel.dart';
import 'stage_briefing_sheet.dart';
import 'tower_inspector.dart';
import 'world_map_view.dart';

enum _ShellView { title, worldMap, codex, camp, flare, stage }

/// What a menu breadcrumb reports, so the page can recognise and clear one
/// without reading its (translated) text. [loadFailed] and [saveFailed] are
/// the campaign persistence failures surfaced on both the active view and the
/// world map; [feedbackSaveFailed] is the feedback-settings failure on the
/// world map; [purchaseRejected] is a refused level-up or flare.
enum _NoticeKind {
  loadFailed,
  saveFailed,
  feedbackSaveFailed,
  purchaseRejected,
  other,
}

/// A menu breadcrumb: the [kind] the page matches on and the [text] the
/// player reads. The text is resolved against the active language each time
/// it is built, so a breadcrumb already on screen follows a language switch.
typedef _NoticeText = String Function(AppLocalizations l10n);
typedef _Notice = ({_NoticeKind kind, _NoticeText text});

/// Opens a full-height modal bottom sheet (the stage briefing and Settings)
/// with the same look and behaviour as [showModalBottomSheet], except that the
/// dimmed area behind it keeps speaking the active language.
Future<T?> _showSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool enableDrag = true,
  Color? backgroundColor,
}) {
  final navigator = Navigator.of(context);
  return navigator.push(
    _LocalizedSheetRoute<T>(
      builder: builder,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      backgroundColor: backgroundColor,
      modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
      enableDrag: enableDrag,
      sheetAnimationStyle: orionSheetAnimationStyle(context),
    ),
  );
}

/// A bottom sheet route that resolves its barrier's screen-reader label and
/// tap hint each time the barrier builds, not once when the route is pushed.
///
/// [showModalBottomSheet] stores both strings in the route, and picking a
/// language inside the open Settings sheet does not rebuild the route, so the
/// barrier would keep announcing the language the sheet opened in. Reading
/// them from the navigator's context makes the navigator a dependent of the
/// localizations; a language switch then calls [changedExternalState], which
/// rebuilds the barrier. Flutter's Traditional Chinese bundle leaves its own
/// scrim label in English, so the label comes from our ARB files.
class _LocalizedSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _LocalizedSheetRoute({
    required super.builder,
    required super.capturedThemes,
    required super.backgroundColor,
    required super.modalBarrierColor,
    required super.enableDrag,
    required super.sheetAnimationStyle,
  }) : super(isScrollControlled: true, useSafeArea: true);

  @override
  String? get barrierLabel => navigator?.context.l10n.sheetScrimLabel;

  @override
  String? get barrierOnTapHint {
    final context = navigator?.context;
    if (context == null) {
      return null;
    }
    final material = MaterialLocalizations.of(context);
    return material.scrimOnTapHint(material.bottomSheetLabel);
  }
}

class OrionGamePage extends StatefulWidget {
  const OrionGamePage({
    super.key,
    this.progressStore,
    this.progressStoreLoader,
    this.feedbackPreferencesStore,
    this.firstMissionGuideStore,
    this.moduleOfferPicker,
    this.flareRandom,
    this.gameFeedback,
    this.gameMusicController,
    this.onGameCreated,
    this.onLanguageChanged,
    @visibleForTesting this.startOnWorldMap = false,
  });

  final CampaignProgressStore? progressStore;
  final Future<CampaignProgressStore> Function()? progressStoreLoader;
  final FeedbackPreferencesStore? feedbackPreferencesStore;

  /// Optional persistence for the first-mission tutorial completion flag.
  /// Defaults to a SharedPreferences-backed store (reusing the campaign's
  /// instance on the default load path).
  final FirstMissionGuideStore? firstMissionGuideStore;

  /// Optional deterministic seam for run-module draft offers; null keeps the
  /// game's built-in (random) picking.
  final ModuleOfferPicker? moduleOfferPicker;

  /// Optional deterministic seam for signal-flare draws — the same
  /// injection style as [moduleOfferPicker]; null uses a fresh
  /// [math.Random].
  final math.Random? flareRandom;

  final GameFeedback? gameFeedback;

  /// Optional music owner for tests or an embedding host. The page never
  /// disposes an injected controller.
  final GameMusicController? gameMusicController;

  final ValueChanged<OrionDefenseGame>? onGameCreated;

  /// The callback the settings sheet uses to change the language. The app
  /// owns both the choice and its persistence; without a callback the
  /// sheet's Language row has no effect.
  final ValueChanged<AppLanguage>? onLanguageChanged;

  @visibleForTesting
  final bool startOnWorldMap;

  @override
  State<OrionGamePage> createState() => _OrionGamePageState();
}

/// The result of reading the first-mission guide completion flag: [value]
/// is the stored record — null only when a working store confirmed the
/// record missing — and [failed] marks an unreadable or absent store. The
/// inference paths must keep that distinction: a failed read is not a
/// missing record, so it may neither infer completion nor freeze-write
/// over a stored flag it could not see.
typedef _FirstMissionGuideRead = ({bool? value, bool failed});

class _OrionGamePageState extends State<OrionGamePage>
    with WidgetsBindingObserver {
  OrionDefenseGame? _game;
  int? _inspectedTowerId;
  final GlobalKey _gameWidgetKey = GlobalKey();
  // The hold recognizer is owned per mounted _BoardGestureDetector (see
  // there): RawGestureDetector disposes it on unmount, so a page-level
  // instance reused after returning to battle could misread a held
  // pointer's state. Each mount gets a fresh recognizer instead.
  // The single profile aggregate (HPA-923): campaign progress, roster
  // levels, squad and the Scrip wallet in one immutable value. Queued
  // saves compose their payload from it, so a later transaction's mutation
  // cannot be persisted under an earlier save that subsequently fails
  // (round-4 review P1). Advanced inside the save queue only after a
  // successful write; every view reads through the getters below, so a
  // commit refreshes all of them at once and a failure advances nothing.
  CampaignSave _committed = CampaignSave.empty;

  CampaignProgress get _progress => _committed.progress;
  Map<Character, int> get _ownedLevels => _committed.ownedLevels;
  List<Character> get _squad => _committed.squad;
  CampaignProgressStore? _store;
  _Notice? _mapFeedback;
  _Notice? _shellFeedback;
  // The active language's strings for what this state words outside a build:
  // the mission reward facts, the in-stage toasts (the persistence failure
  // and the Endless-best saving override) and the game's own `l10n`. Kept in
  // step with the language in didChangeDependencies, so it is also safe to
  // read from save callbacks that outlive the widget. Breadcrumb notices
  // resolve their text at build time instead.
  AppLocalizations _l10n = englishL10n;
  FeedbackPreferences _feedbackPreferences = const FeedbackPreferences();
  FeedbackPreferencesStore? _feedbackPreferencesStore;
  bool _feedbackPreferencesLoaded = false;
  FirstMissionGuideStore? _firstMissionGuideStore;
  bool _firstMissionGuideCompleted = false;
  // True while the completion flag still owes an inference pass: the initial
  // read failed or ran before campaign progress could resolve a missing
  // (null) record — never set when Replay Tutorial or an explicit stored
  // bool already settled the flag. A pending flag gets one settle attempt
  // per Alpha mount, the only place its value is observed.
  bool _firstMissionGuideNeedsInference = false;
  // Single-flight guard for the deferred settle attempt above.
  bool _firstMissionGuideSettleInFlight = false;
  // Typed seen set for the HPA-413 contextual tips, loaded alongside the
  // guide flag before the loading gate clears; acknowledged in memory first,
  // then written through best-effort.
  Set<ContextualTip> _seenTips = const {};
  // The last board viewport MissionChrome measured — the free space between
  // the top chrome and the dock, in this Stack's coordinates. Contextual-tip
  // bubbles clamp to it so they can never land inside the idle bar.
  Rect? _boardViewport;
  // Board-camera gesture ownership, decided on the initial pointer down
  // (inside the measured viewport plus the modal/dock/terminal gates) and
  // retained across ScaleGestureRecognizer segment restarts and outward
  // movement until every tracked pointer lifts or cancels. A rejected
  // initial down can never become eligible mid-gesture.
  final Set<int> _cameraPointerIds = <int>{};
  bool? _cameraGestureAdmitted;
  double _cameraLastScale = 1;
  // Scale-segment record for the drifted-tap fallback: a tap whose drift
  // cancelled Flame's tap recognizer but was claimed by the scale
  // recognizer (a mouse click moving a few px, a touch tap rolling past
  // slop) ends near where it started and must still select. Recorded at
  // scale start and consumed at scale end — the pointer-up Listener may
  // run before the recognizers, so live pointer/admission state cannot
  // be trusted at end time.
  Offset? _cameraScaleStartFocalPoint;
  // The initial down's global position: "ends near where it started" is
  // measured from the down, not from the scale segment's start (which is
  // already past slop by the time the recognizer claims the gesture).
  Offset? _cameraPointerDownFocalPoint;
  // ScaleEndDetails carries no focal point, so the last update's focal
  // point stands in for the end position.
  Offset? _cameraScaleLastFocalPoint;
  bool _cameraScaleTapCandidate = false;
  // Native trackpad pan/zoom sequences are camera gestures, never taps:
  // they arrive without a pointer down and the scale recognizer reports
  // a single pointer, so candidacy is suppressible only via this flag.
  bool _cameraPanZoomSequence = false;
  // Set when hold-to-inspect already handled this gesture, so the
  // scale-end fallback does not handle the same press again. Reset on
  // the next sequence's initial down.
  bool _boardHoldFired = false;
  // Serializes seen-tip write-throughs: acknowledgements replace the whole
  // set, so an older write landing after a newer one would forget tips.
  Future<void> _seenTipsWrite = Future<void>.value();
  // Guide anchor keys wrap the existing gameplay surfaces (dock cards, wave
  // pill, radial Upgrade, collapsed scanner, draft frame) so the callout can
  // point at real widgets; they are only attached while their step is active.
  // The ONE card anchor key: HPA-412's Laser lesson and the HPA-413 unlock
  // tips are mutually exclusive (the old guide wins while eligible), so a
  // single GlobalKey serves exactly one active card at a time.
  final GlobalKey _towerCardGuideAnchorKey = GlobalKey();
  final GlobalKey _waveGuideAnchorKey = GlobalKey();
  final GlobalKey _upgradeGuideAnchorKey = GlobalKey();
  final GlobalKey _scannerGuideAnchorKey = GlobalKey();
  final GlobalKey _targetingGuideAnchorKey = GlobalKey();
  final GlobalKey _moduleDraftGuideAnchorKey = GlobalKey();
  bool _isSavingFeedback = false;
  late final GameFeedback _gameFeedback;
  late final GameMusicController _gameMusicController;
  GameMusicController? _ownedGameMusicController;
  late final AppLifecycleListener _appLifecycleListener;
  bool _appForeground = true;
  final ValueNotifier<bool> _reduceMotion = ValueNotifier(false);
  VoidCallback? _gameSnapshotListener;

  /// The feedback this page created, if any. Non-null only when no
  /// [OrionGamePage.gameFeedback] was injected; disposed in [dispose] —
  /// never an injected implementation.
  PlatformGameFeedback? _ownedGameFeedback;
  late _ShellView _activeView = widget.startOnWorldMap
      ? _ShellView.worldMap
      : _ShellView.title;
  // The member whose detail is open in Camp or the Codex, reported by that
  // view; cleared whenever _activeView changes so the shell bar always follows
  // the mounted view.
  Character? _openMember;
  // The injected draw seam (HPA-923 task 5): one instance per page so each
  // roll continues the sequence — a retry is always a fresh batch.
  late final math.Random _flareRandom = widget.flareRandom ?? math.Random();
  // The last committed flare batch awaiting reveal on the Flare screen;
  // cleared by FIRE AGAIN, TO ROSTER or any destination change.
  FlareBatch? _flareResult;
  bool _isLoading = true;
  int _progressGeneration = 0;
  Future<void> _saveQueue = Future<void>.value();
  int _pendingSaves = 0;
  bool _isSavingProgress = false;
  bool _isResetting = false;
  bool _isRetryingCampaign = false;
  bool _campaignRetryFailed = false;
  StageResult? _missionPriorResult;
  StageResult? _missionVictoryResult;
  // The exact Scrip reward captured once in _handleStageWon from the
  // completion and the launch-time prior result — the queued win transaction
  // and every Retry Save reuse these values; they are never recomputed
  // (HPA-923 task 3, HPA-1284). `finalGold` and `cap` are captured display
  // inputs for the leftover-gold detail, never live state.
  ({int total, int leftoverBonus, int finalGold, int cap})? _missionScripReward;
  String? _missionStageId;
  MissionSaveState? _missionSaveState;
  int _endlessSaveSequence = 0;
  int? _endlessPriorBest;
  bool _didPrecacheCommandDeckAssets = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _appForeground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _ownedGameMusicController = widget.gameMusicController == null
        ? GameMusicController()
        : null;
    _gameMusicController =
        widget.gameMusicController ?? _ownedGameMusicController!;
    _appLifecycleListener = AppLifecycleListener(
      onStateChange: _handleAppLifecycleStateChanged,
    );
    _ownedGameFeedback = widget.gameFeedback == null
        ? PlatformGameFeedback(
            // Suppress both channels until the persisted preference store has
            // resolved. _feedbackPreferences defaults to both-enabled, so
            // without this gate a delayed store load (e.g. a slow first
            // SharedPreferences read) would let cues fire against the default
            // true values during the window between _isLoading clearing and
            // _feedbackPreferencesLoaded flipping — violating a user's saved
            // soundEffectsEnabled:false / hapticsEnabled:false choice. Gameplay
            // itself is not blocked: only feedback is held until preferences
            // resolve (or fail and defaults are intentionally adopted).
            soundEffectsEnabled: () =>
                _feedbackPreferencesLoaded &&
                _feedbackPreferences.soundEffectsEnabled,
            hapticsEnabled: () =>
                _feedbackPreferencesLoaded &&
                _feedbackPreferences.hapticsEnabled,
          )
        : null;
    _gameFeedback = widget.gameFeedback ?? _ownedGameFeedback!;
    _loadProgress();
  }

  // Only the page-owned feedback is disposed here; map/stage transitions
  // never tear down the app's home page, so this fires once at real
  // teardown (widget unmount / app root disposal).
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appLifecycleListener.dispose();
    _appForeground = false;
    _listenToGame(null);
    _ownedGameMusicController?.dispose().ignore();
    _ownedGameFeedback?.dispose();
    _reduceMotion.dispose();
    super.dispose();
  }

  void _handleAppLifecycleStateChanged(AppLifecycleState state) {
    if (!mounted) return;
    _appForeground = state == AppLifecycleState.resumed;
    _syncMusic();
  }

  /// On when either device signal asks for reduced motion: Android/web's
  /// "disable animations" or iOS's "reduce motion".
  bool _readSystemReduceMotion() {
    final accessibility = View.of(
      context,
    ).platformDispatcher.accessibilityFeatures;
    return (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        accessibility.disableAnimations ||
        accessibility.reduceMotion;
  }

  void _syncReduceMotion() {
    final reduceMotion = _readSystemReduceMotion();
    _game?.reduceMotion = reduceMotion;
    if (_reduceMotion.value == reduceMotion) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // The open Settings sheet is a sibling route; notifying it during this
      // page's build would mark it dirty mid-build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reduceMotion.value = reduceMotion;
      });
      return;
    }
    _reduceMotion.value = reduceMotion;
  }

  @override
  void didChangeAccessibilityFeatures() {
    if (!mounted) return;
    _syncReduceMotion();
  }

  void _resetCameraGesture() {
    _cameraPointerIds.clear();
    _cameraGestureAdmitted = null;
    _cameraLastScale = 1;
    _cameraPanZoomSequence = false;
    _cameraPointerDownFocalPoint = null;
    // Board-tap suppression is deliberately NOT cleared here: the final
    // pointer's own release can still dispatch a tap-up after this
    // callback, and that release belongs to the suppressed sequence.
    // It clears at the next sequence's initial down (and on game
    // replacement in [_listenToGame]).
  }

  void _listenToGame(OrionDefenseGame? game) {
    final previous = _game;
    // A replaced (or removed) game discards any in-flight camera gesture:
    // pointers still down belong to the old surface and must not drive the
    // new game's camera when they move or lift.
    if (!identical(previous, game)) {
      _resetCameraGesture();
      previous?.setBoardTapUpSuppressed(false);
      previous?.setTowerPlacementDragActive(false);
    }
    final previousListener = _gameSnapshotListener;
    if (previous != null && previousListener != null) {
      previous.stateNotifier.removeListener(previousListener);
    }
    _gameSnapshotListener = null;
    _game = game;
    if (game != null) {
      void listener() {
        if (!mounted || !identical(_game, game)) return;
        _syncMusic();
      }

      _gameSnapshotListener = listener;
      game.stateNotifier.addListener(listener);
    }
    _syncMusic();
  }

  void _syncMusic() {
    _gameMusicController
        .set(
          desiredMusicTrack(
            prefsLoaded: _feedbackPreferencesLoaded,
            musicOn: _feedbackPreferences.musicEnabled,
            appForeground: _appForeground,
            stage: _game?.snapshot,
          ),
        )
        .ignore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The board draws boss name plates and raises its toasts itself, so it
    // follows the language too.
    _l10n = context.l10n;
    _game?.l10n = _l10n;
    _syncReduceMotion();
    if (_didPrecacheCommandDeckAssets) return;
    _didPrecacheCommandDeckAssets = true;
    for (final fileName in const [
      GameSpriteSheet.fileName,
      GameTowerVarietySheet.fileName,
      GameBossSheet.fileName,
    ]) {
      Flame.images.load(fileName).ignore();
    }
  }

  Future<void> _loadProgress() async {
    CampaignProgressStore? store = widget.progressStore;
    FeedbackPreferencesStore? feedbackStore = widget.feedbackPreferencesStore;
    // The first-mission guide flag must resolve (or fall back to false)
    // before the loading gate clears, so it loads alongside the campaign.
    FirstMissionGuideStore? guideStore = widget.firstMissionGuideStore;

    try {
      SharedPreferences? preferences;
      if (store == null && widget.progressStoreLoader == null) {
        // Campaign falls back to the default SharedPreferences-backed store.
        // When the feedback store is also defaulted, one SharedPreferences
        // instance backs both.
        preferences = await SharedPreferences.getInstance();
        store = SharedPreferencesCampaignProgressStore(
          preferences: preferences,
          knownStages: OrionCampaign.stages,
        );
        feedbackStore ??= SharedPreferencesFeedbackPreferencesStore(
          preferences: preferences,
        );
      }

      if (store == null) {
        final loader = widget.progressStoreLoader;
        store = await loader!();
      }

      // The default path reuses the already-acquired SharedPreferences; a
      // custom campaign store fetches an instance solely for the guide.
      guideStore ??= await _defaultFirstMissionGuideStore(preferences);
      final guideRead = await _loadFirstMissionGuideCompleted(guideStore);
      final seenTips = await _loadSeenTips(guideStore);

      final save = await store.load();

      if (!mounted) {
        return;
      }

      // A confirmed-missing guide record resolves through campaign
      // progress: a committed Alpha result means this player cleared the
      // tutorial's mission before the flag existed. A failed read is not a
      // missing record — it neither infers nor freeze-writes over a flag
      // it could not see.
      final freezeInferredCompletion =
          !guideRead.failed &&
          guideRead.value == null &&
          save.progress.resultFor(OrionCampaign.stageOneId) != null;

      setState(() {
        _store = store;
        _committed = save;
        _firstMissionGuideStore = guideStore;
        // A missing guide record resolves through campaign progress: a
        // committed Alpha result means this player cleared the tutorial's
        // mission before the flag existed, so the guide counts as done.
        // An explicit stored false — Replay Tutorial — is always honored,
        // so replay survives restarts. A failed read stays pending instead
        // of settling: the callout re-arms and the deferred settle retries
        // the read on the next Alpha mount.
        _firstMissionGuideCompleted =
            guideRead.value ?? freezeInferredCompletion;
        _firstMissionGuideNeedsInference = guideRead.failed;
        _seenTips = seenTips;
        _isLoading = false;
      });

      // Freeze an inferred completion: Reset Campaign wipes the campaign
      // evidence the inference reads, so only a persisted record keeps the
      // grandfathered player's tutorial suppressed on the next launch.
      // Best-effort — a write failure leaves the next load to infer again.
      if (freezeInferredCompletion) {
        guideStore?.setCompleted(true).catchError((_) {});
      }
    } catch (_) {
      if (!mounted) {
        return;
      }

      // The gate may clear on a campaign failure before a guide store could
      // be built; build the default store here so Skip/Got it still
      // persist, and keep the null-fallback if that fails too.
      guideStore ??= await _defaultFirstMissionGuideStore(null);
      if (!mounted) {
        return;
      }

      final guideRead = await _loadFirstMissionGuideCompleted(guideStore);
      if (!mounted) {
        return;
      }
      final seenTips = await _loadSeenTips(guideStore);
      if (!mounted) {
        return;
      }

      setState(() {
        // Leave _store null on any load failure so a later Launch or victory
        // save can never overwrite an unreadable profile with starter defaults.
        _store = null;
        _committed = CampaignSave.empty;
        _firstMissionGuideStore = guideStore;
        _firstMissionGuideCompleted = guideRead.value ?? false;
        _firstMissionGuideNeedsInference = guideRead.value == null;
        _seenTips = seenTips;
        _mapFeedback = _notice(
          _NoticeKind.loadFailed,
          (l10n) => l10n.campaignLoadFailed,
        );
        _isLoading = false;
      });
    }

    // Feedback preferences load independently of campaign progress: a
    // feedback failure (including default-store construction) falls back to
    // defaults and never erases (or is erased by) campaign loading.
    if (feedbackStore == null) {
      try {
        final preferences = await SharedPreferences.getInstance();
        feedbackStore = SharedPreferencesFeedbackPreferencesStore(
          preferences: preferences,
        );
      } catch (_) {
        feedbackStore = null;
      }
    }

    if (feedbackStore == null) {
      // No store could be constructed (both SharedPreferences attempts
      // failed). Honor the documented "falls back to defaults" contract:
      // adopt the default preferences and mark the preference state loaded
      // so the sound/haptic predicates can resolve. The store stays null,
      // so a later Settings change surfaces the save-failure breadcrumb
      // via _saveFeedbackPreferences' null-store branch.
      if (!mounted) {
        return;
      }
      setState(() {
        if (!_feedbackPreferencesLoaded) {
          _feedbackPreferences = const FeedbackPreferences();
        }
        _feedbackPreferencesLoaded = true;
      });
      _syncMusic();
      return;
    }

    try {
      final loaded = await feedbackStore.load();
      if (!mounted) {
        return;
      }
      setState(() {
        // A save that committed during the load window owns the
        // in-memory value; discard this stale result. The store and
        // loaded flag always advance so a later save can persist.
        if (!_feedbackPreferencesLoaded) {
          _feedbackPreferences = loaded;
        }
        _feedbackPreferencesStore = feedbackStore;
        _feedbackPreferencesLoaded = true;
      });
      _syncMusic();
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        if (!_feedbackPreferencesLoaded) {
          _feedbackPreferences = const FeedbackPreferences();
        }
        _feedbackPreferencesStore = feedbackStore;
        _feedbackPreferencesLoaded = true;
      });
      _syncMusic();
    }
  }

  /// Builds the default SharedPreferences-backed guide store, reusing an
  /// already-acquired instance when there is one. SharedPreferences problems
  /// (e.g. tests without mock initial values) leave the store null; the flag
  /// then reads as false for the process.
  Future<FirstMissionGuideStore?> _defaultFirstMissionGuideStore(
    SharedPreferences? preferences,
  ) async {
    try {
      return SharedPreferencesFirstMissionGuideStore(
        preferences: preferences ?? await SharedPreferences.getInstance(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Store failures never block the guide flag, but they must not read as
  /// a missing record either: a throw or an absent store reports `failed`
  /// so callers skip inference instead of overwriting a flag they could
  /// not see.
  Future<_FirstMissionGuideRead> _loadFirstMissionGuideCompleted(
    FirstMissionGuideStore? store,
  ) async {
    if (store == null) {
      return (value: null, failed: true);
    }
    try {
      return (value: await store.loadCompleted(), failed: false);
    } catch (_) {
      return (value: null, failed: true);
    }
  }

  /// The deferred settle for a still-pending inference, attempted once per
  /// Alpha mount (the only place the flag is read). Runs the same pass the
  /// startup and campaign-retry paths run: an explicit stored value wins, a
  /// confirmed-missing record falls through to the Alpha-result inference
  /// and freezes it, and a failed read leaves the flag pending for the next
  /// mount. A Skip, Got it or replay choice landing mid-read already
  /// cleared the pending flag, so the stale result is discarded.
  Future<void> _settleFirstMissionGuideInference() async {
    if (!_firstMissionGuideNeedsInference || _firstMissionGuideSettleInFlight) {
      return;
    }
    _firstMissionGuideSettleInFlight = true;
    try {
      var store = _firstMissionGuideStore;
      store ??= await _defaultFirstMissionGuideStore(null);
      final guideRead = await _loadFirstMissionGuideCompleted(store);
      if (!mounted || !_firstMissionGuideNeedsInference || guideRead.failed) {
        return;
      }
      final inferred =
          guideRead.value ??
          (_committed.progress.resultFor(OrionCampaign.stageOneId) != null);
      setState(() {
        _firstMissionGuideStore ??= store;
        _firstMissionGuideNeedsInference = false;
        _firstMissionGuideCompleted = inferred;
      });
      if (guideRead.value == null && inferred) {
        store?.setCompleted(true).catchError((_) {});
      }
    } finally {
      _firstMissionGuideSettleInFlight = false;
    }
  }

  /// Same failure convention as the guide flag: unreadable means empty.
  Future<Set<ContextualTip>> _loadSeenTips(
    FirstMissionGuideStore? store,
  ) async {
    if (store == null) {
      return const {};
    }
    try {
      return await store.loadSeenTips();
    } catch (_) {
      return const {};
    }
  }

  /// In-memory state wins immediately; the store write-through is best-effort
  /// and a failure never touches campaign or feedback breadcrumbs.
  void _setFirstMissionGuideCompleted(bool completed) {
    _firstMissionGuideNeedsInference = false;
    if (_firstMissionGuideCompleted == completed) {
      return;
    }
    setState(() {
      _firstMissionGuideCompleted = completed;
    });
    _firstMissionGuideStore?.setCompleted(completed).catchError((_) {});
  }

  /// Marks a contextual tip seen: in-memory flip first, then the HPA-412
  /// fire-and-forget write-through. Play never waits on the write.
  void _acknowledgeContextualTip(ContextualTip tip) =>
      _acknowledgeContextualTips([tip]);

  /// Marks several facts seen in ONE flip + ONE write: a multi-fact
  /// snapshot (e.g. a specialized and a retargeted tower together) must
  /// not issue N sequential store writes. Idempotent and best-effort,
  /// exactly like the single-tip path.
  void _acknowledgeContextualTips(Iterable<ContextualTip> tips) {
    final updated = Set.unmodifiable({..._seenTips, ...tips});
    if (updated.length == _seenTips.length) {
      return; // already acknowledged
    }
    setState(() {
      _seenTips = updated;
    });
    _writeSeenTips(updated).catchError((_) {});
  }

  /// Serializes seen-tip write-throughs behind [_seenTipsWrite] so an
  /// older replacement set can never land after a newer one. The chain
  /// head always resolves — failures are swallowed there, never
  /// propagated — so chaining the Replay Tutorial reset onto it drains
  /// every pending acknowledgement before the clear is issued.
  Future<void> _writeSeenTips(Set<ContextualTip> tips) {
    final store = _firstMissionGuideStore;
    if (store == null) {
      return _seenTipsWrite;
    }
    final write = _seenTipsWrite.then((_) => store.setSeenTips(tips));
    _seenTipsWrite = write.catchError((_) {});
    return write;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    switch (_activeView) {
      case _ShellView.title:
        return _buildTitleView();
      case _ShellView.worldMap:
      case _ShellView.camp:
      case _ShellView.codex:
      case _ShellView.flare:
        return _buildMenuShell();
      case _ShellView.stage:
        return _buildStageScaffold();
    }
  }

  Widget _buildTitleView() {
    final l10n = context.l10n;
    final recommended = _progress.recommendedStage(OrionCampaign.stages);
    final continueAvailable =
        recommended != null &&
        _progress.statusFor(recommended) == StageProgressStatus.unlocked;
    return OrionTitleView(
      recommendedStage: recommended,
      isContinueAvailable: continueAvailable,
      campaignComplete: _progress.isCampaignComplete(OrionCampaign.stages),
      medalEarned: _progress.totalMedalRank,
      medalTotal: _campaignMedalTotal,
      busy: _isBusy,
      feedback: _mapFeedback?.text(l10n),
      onContinue: continueAvailable
          ? () => _showStageBriefing(recommended)
          : null,
      onOpenSectors: () => _openMenuDestination(OrionMenuDestination.sectors),
      onOpenCamp: () => _openMenuDestination(OrionMenuDestination.camp),
      onOpenCodex: () => _openMenuDestination(OrionMenuDestination.codex),
      onOpenSettings:
          _feedbackPreferencesLoaded && !_isSavingFeedback && !_isBusy
          ? _openFeedbackSettings
          : null,
    );
  }

  Widget _buildMenuShell() {
    final l10n = context.l10n;
    final destination = switch (_activeView) {
      _ShellView.camp => OrionMenuDestination.camp,
      _ShellView.codex => OrionMenuDestination.codex,
      _ShellView.flare => OrionMenuDestination.flare,
      _ => OrionMenuDestination.sectors,
    };
    // A failed campaign load leaves _store null: the economy tabs read an
    // empty profile as 0 Scrip with every purchase dead and no way back.
    // Show an unavailable state with a retry instead of dead controls.
    final profileMissing =
        _store == null &&
        (_activeView == _ShellView.camp || _activeView == _ShellView.flare);
    // A member detail hides the shell bar. Camp applies the same ownership
    // guard as CampView: if the committed roster drops the open member, both
    // fall back to the roster and the bar returns together.
    final detailOpen =
        !profileMissing &&
        _openMember != null &&
        switch (_activeView) {
          _ShellView.camp => _ownedLevels.containsKey(_openMember),
          _ShellView.codex => true,
          _ => false,
        };
    final body = profileMissing
        ? _buildUnavailableProfile()
        : switch (_activeView) {
            _ShellView.camp => CampView(
              ownedLevels: _ownedLevels,
              squad: _squad,
              scrip: _committed.scrip,
              // Save OR reset in flight — the sheet's single purchase must stay
              // off the queue for both.
              isSavingProgress: _isBusy,
              onLevelUp: _levelUpCharacter,
              onSheetChanged: (character) =>
                  setState(() => _openMember = character),
              onBack: null,
              embeddedInMenuShell: true,
            ),
            _ShellView.codex => CodexView(
              progress: _progress,
              onBack: null,
              embeddedInMenuShell: true,
              onDetailChanged: (character) =>
                  setState(() => _openMember = character),
            ),
            _ShellView.flare => FlareView(
              scrip: _committed.scrip,
              // Display only: the committed aggregate decides eligibility;
              // the queued purchase re-reads the same committed flag.
              firstTenFlareEligible: _committed.firstTenFlareEligible,
              result: _flareResult,
              // Save OR reset in flight — the packs must stay off the queue for
              // both (a purchase queued behind a wipe would debit a wallet the
              // reset is about to zero).
              isSavingProgress: _isBusy,
              onFire: _fireFlare,
              onResultDone: () => setState(() => _flareResult = null),
              onOpenRoster: () {
                setState(() => _flareResult = null);
                _openMenuDestination(OrionMenuDestination.camp);
              },
            ),
            _ => WorldMapView(
              stages: OrionCampaign.stages,
              progress: _progress,
              campaignModifiers: CampaignModifiers.fromProgress(
                _progress,
                OrionCampaign.stages,
              ),
              isBusy: _isBusy,
              onDeploy: _showStageBriefing,
            ),
          };
    return OrionMenuShell(
      destination: destination,
      medalEarned: _progress.totalMedalRank,
      medalTotal: _campaignMedalTotal,
      scrip: _committed.scrip,
      navigationEnabled: !_isBusy,
      settingsEnabled:
          _feedbackPreferencesLoaded && !_isSavingFeedback && !_isBusy,
      showTopBar: !detailOpen,
      onDestinationSelected: _openMenuDestination,
      onOpenSettings: _feedbackPreferencesLoaded ? _openFeedbackSettings : null,
      // Campaign notices live on the map's shell message line; notices
      // raised on the other tabs stay there.
      feedback: _activeView == _ShellView.worldMap
          ? _mapFeedback?.text(l10n)
          : _shellFeedback?.text(l10n),
      child: body,
    );
  }

  /// The economy tabs' stand-in while the campaign profile is unreadable:
  /// purchases stay off entirely and RETRY re-runs the same load path
  /// Launch uses. A successful retry restores [_store] and [_committed],
  /// so the real view returns on the next frame.
  Widget _buildUnavailableProfile() {
    final uiTheme = OrionUiTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.campaignUnavailableTitle,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: OrionTypography.microLabel(
                size: 10,
                color: uiTheme.warningOrange,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.l10n.campaignUnavailableBody,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: OrionTypography.prose(
                context,
                size: 11,
                color: uiTheme.textMuted,
              ),
            ),
            const SizedBox(height: 14),
            OrionPrimaryButton(
              key: const ValueKey('campaign-load-retry'),
              label: context.l10n.campaignRetry,
              icon: Icons.refresh_rounded,
              onPressed: _isRetryingCampaign ? null : _retryCampaignFromShell,
              loading: _isRetryingCampaign,
              height: 52,
            ),
            if (_campaignRetryFailed) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  context.l10n.campaignRetryFailed,
                  key: const ValueKey('campaign-load-retry-error'),
                  textAlign: TextAlign.center,
                  style: OrionTypography.prose(
                    context,
                    size: 11,
                    color: uiTheme.warningOrange,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  int get _campaignMedalTotal => OrionCampaign.stages.length * 3;

  bool get _isBusy => _isSavingProgress || _isResetting || _isRetryingCampaign;

  void _openMenuDestination(OrionMenuDestination destination) {
    if (_isBusy) {
      return;
    }
    final target = switch (destination) {
      OrionMenuDestination.sectors => _ShellView.worldMap,
      OrionMenuDestination.camp => _ShellView.camp,
      OrionMenuDestination.flare => _ShellView.flare,
      OrionMenuDestination.codex => _ShellView.codex,
    };
    if (target == _activeView) {
      return;
    }
    setState(() {
      _shellFeedback = null;
      _campaignRetryFailed = false;
      // A revealed batch belongs to the Flare screen that committed it —
      // leaving the tab dismisses it.
      _flareResult = null;
      // A remounted Camp or Codex starts on its grid, so the open member never
      // outlives the view that owned it.
      _openMember = null;
      _activeView = target;
    });
  }

  /// Tap arbiter shared by floating chrome (collapsed next-wave scanner,
  /// pacing-strip frame): when the tapped point lands anywhere on the board,
  /// forward the tap to the game so normal board handling applies instead of
  /// being swallowed by the overlay. Path cells are included — enemies travel
  /// on them during waves and must stay inspectable. Taps that miss the board
  /// are left to the overlay's own handling.
  bool _routeTapToBoard(Offset globalPosition) {
    final game = _game;
    final box = _gameWidgetKey.currentContext?.findRenderObject() as RenderBox?;
    if (game == null || box == null || !box.attached) {
      return false;
    }
    final local = box.globalToLocal(globalPosition);
    return game.tryHandleBoardTap(local);
  }

  RenderBox? get _gameRenderBox =>
      _gameWidgetKey.currentContext?.findRenderObject() as RenderBox?;

  /// Maps scene-1e drag-preview events onto the game. Update/Commit convert
  /// the global pointer into GameWidget-local coordinates with the same
  /// [_gameWidgetKey] conversion the board-tap arbiter uses. A commit whose
  /// conversion is impossible cancels — never a blind placement.
  void _handlePlacementPreviewEvent(TowerPlacementPreviewEvent event) {
    final game = _game;
    if (game == null) {
      return;
    }
    switch (event) {
      case TowerPlacementPreviewBegin(:final character):
        game.beginTowerPlacementPreview(character);
        game.setTowerPlacementDragActive(true);
      case TowerPlacementPreviewUpdate(:final globalPosition):
        final box = _gameRenderBox;
        if (box != null && box.attached) {
          game.updateTowerPlacementPreview(box.globalToLocal(globalPosition));
        }
      case TowerPlacementPreviewCommit(:final globalPosition):
        game.setTowerPlacementDragActive(false);
        final box = _gameRenderBox;
        if (box == null || !box.attached) {
          game.cancelTowerPlacementPreview();
        } else {
          game.commitTowerPlacementPreview(box.globalToLocal(globalPosition));
        }
      case TowerPlacementPreviewCancel():
        game.setTowerPlacementDragActive(false);
        game.cancelTowerPlacementPreview();
    }
  }

  Offset? _gameLocalPosition(Offset globalPosition) {
    final box = _gameRenderBox;
    if (box == null || !box.attached) return null;
    return box.globalToLocal(globalPosition);
  }

  /// The modal/terminal/dock gates camera gestures must never steal input
  /// from: a pending module draft, a finished battle, the open tower
  /// inspector, or a dock placement drag that owns the pointer.
  bool _cameraInteractionAllowed(OrionDefenseGame game) {
    final snapshot = game.snapshot;
    if (snapshot.isEnded || snapshot.pendingRunModuleOffer != null) {
      return false;
    }
    if (_inspectedTowerId != null &&
        snapshot.selectedTower?.id == _inspectedTowerId) {
      return false;
    }
    // The game's own preview is the gate, not a page mirror of the dock
    // events: the game cancels its preview on wave start/restart/sell
    // even when the rail vanished mid-drag without a commit/cancel, so
    // the camera can never stay locked by a stale page flag.
    if (game.hasTowerPlacementPreview) return false;
    return true;
  }

  /// Decides camera ownership from the initial down's GameWidget-local
  /// position inside the measured board viewport plus the interaction
  /// gates — never from scale start, which fires only after slop.
  bool _isCameraGestureAdmitted(Offset globalPosition) {
    final game = _game;
    if (game == null) return false;
    final local = _gameLocalPosition(globalPosition);
    if (local == null) return false;
    return game.boardViewportContains(local) && _cameraInteractionAllowed(game);
  }

  void _handleCameraPointerDown(PointerEvent event) {
    final isInitialDown = _cameraPointerIds.isEmpty;
    _cameraPointerIds.add(event.pointer);
    if (isInitialDown) {
      _cameraGestureAdmitted = _isCameraGestureAdmitted(event.position);
      _cameraPointerDownFocalPoint = event.position;
      _cameraPanZoomSequence = false;
      _boardHoldFired = false;
      // A new sequence starts unsuppressed; any suppression still set
      // belongs to the previous sequence's final release (handled).
      _game?.setBoardTapUpSuppressed(false);
    } else {
      // A second board pointer joining makes this a camera attempt:
      // suppress board taps for the whole sequence, even if the scale
      // recognizer has not won the arena by the first release (the page
      // re-arms suppression at the next initial down — see
      // [_resetCameraGesture]).
      _game?.setBoardTapUpSuppressed(true);
    }
  }

  /// Native trackpad pan/zoom sequences arrive without a pointer down, so
  /// admission is decided on the pan/zoom start's position with the same
  /// gates as touch; the end reuses the touch release path.
  void _handleCameraPanZoomStart(PointerPanZoomStartEvent event) {
    final isInitialDown = _cameraPointerIds.isEmpty;
    _cameraPointerIds.add(event.pointer);
    if (isInitialDown) {
      _cameraGestureAdmitted = _isCameraGestureAdmitted(event.position);
      // Never a tap: clear the stale down focal from any previous touch
      // sequence and keep scale-start candidacy off for this sequence.
      _cameraPanZoomSequence = true;
      _cameraPointerDownFocalPoint = null;
      _cameraScaleTapCandidate = false;
    }
  }

  void _handleCameraPointerEnd(PointerEvent event) {
    _cameraPointerIds.remove(event.pointer);
    if (_cameraPointerIds.isEmpty) {
      _resetCameraGesture();
    }
  }

  /// Cancellation is not a release: the scale recognizer fires its end
  /// callback for a cancelled pointer too, so the drifted-tap fallback
  /// would synthesize a tap. The Listener runs before the recognizers,
  /// so clearing candidacy here lands first.
  void _handleCameraPointerCancel(PointerEvent event) {
    _cameraScaleTapCandidate = false;
    _handleCameraPointerEnd(event);
  }

  void _handleCameraScaleStart(
    OrionDefenseGame game,
    ScaleStartDetails details,
  ) {
    if (!identical(_game, game)) return;
    // Each recognizer segment (pointer-count changes restart segments)
    // re-seeds the incremental ratio; the admission decision is retained.
    _cameraLastScale = 1;
    // Snapshot the drifted-tap candidacy for this segment (see the field
    // comment): one admitted pointer, not a multi-pointer sequence.
    final startFocalPoint = _cameraPointerDownFocalPoint ?? details.focalPoint;
    _cameraScaleStartFocalPoint = startFocalPoint;
    _cameraScaleLastFocalPoint = details.focalPoint;
    _cameraScaleTapCandidate =
        details.pointerCount == 1 &&
        !_cameraPanZoomSequence &&
        _cameraGestureAdmitted == true &&
        !game.isBoardTapUpSuppressed &&
        // A jump straight past the excursion bound is a drag, not a drift.
        (details.focalPoint - startFocalPoint).distance <= kPanSlop;
  }

  void _handleCameraScaleUpdate(
    OrionDefenseGame game,
    ScaleUpdateDetails details,
  ) {
    if (!identical(_game, game)) return;
    _cameraScaleLastFocalPoint = details.focalPoint;
    // Bound the drifted-tap fallback by the maximum excursion from the
    // down, not just the net displacement at release: at fit a scale-1
    // drag keeps candidacy, so an out-and-back drag ending near its
    // start would otherwise select. kPanSlop preserves the intentional
    // small rolling-tap drift while rejecting a genuine drag.
    final startFocalPoint = _cameraScaleStartFocalPoint;
    if (startFocalPoint != null &&
        (details.focalPoint - startFocalPoint).distance > kPanSlop) {
      _cameraScaleTapCandidate = false;
    }
    if (_cameraGestureAdmitted != true) return;
    // A blocking state (module draft, inspector, ended battle, dock drag)
    // may have taken over since the initial down: revoke admission so the
    // rest of this gesture cannot pan/zoom under it. The false decision
    // is retained until every pointer lifts; a fresh down re-decides.
    if (!_cameraInteractionAllowed(game)) {
      _cameraGestureAdmitted = false;
      // Revoke drifted-tap candidacy with admission: if the blocker
      // clears before release, the end handler must not synthesize a
      // tap from this revoked sequence.
      _cameraScaleTapCandidate = false;
      return;
    }
    final scale = details.scale;
    final lastScale = _cameraLastScale;
    // Guard before dividing: an invalid sample-skip must not poison the
    // next ratio by overwriting the last good scale.
    if (!scale.isFinite ||
        scale <= 0 ||
        !lastScale.isFinite ||
        lastScale <= 0) {
      return;
    }
    final focalPoint = details.localFocalPoint;
    final oldFocalPoint = focalPoint - details.focalPointDelta;
    if (!focalPoint.dx.isFinite ||
        !focalPoint.dy.isFinite ||
        !oldFocalPoint.dx.isFinite ||
        !oldFocalPoint.dy.isFinite) {
      return;
    }
    // One combined incremental focal update per event (zoom + pan), then
    // remember the reported cumulative scale even when the camera clamped.
    final cameraBefore = game.boardCamera;
    final wasZoomed = game.isBoardZoomed;
    game.zoomBoardCameraAt(
      oldFocalPoint: oldFocalPoint,
      newFocalPoint: focalPoint,
      scaleFactor: scale / lastScale,
    );
    if (wasZoomed || game.boardCamera != cameraBefore || scale != lastScale) {
      // The update handled this as a camera pan/zoom, so the drifted-tap
      // fallback must not also fire on release — even when the gesture
      // ends near its start (a few-px mouse pan, or a touch pan that
      // returns). A clamped zoomed pan leaves the camera unchanged but
      // still dismisses the member menu, so wasZoomed clears candidacy
      // too; a scale change at fit (pinch-out already at minZoom) is a
      // pinch, not a drift. Only a scale-1 drag at fit keeps the fallback.
      _cameraScaleTapCandidate = false;
    }
    _cameraLastScale = scale;
  }

  void _handleCameraScaleEnd(OrionDefenseGame game, ScaleEndDetails _) {
    if (!identical(_game, game)) return;
    // A segment end with pointers remaining retains the admission decision;
    // only the final pointer release/cancel (or game replacement) clears
    // it, in _handleCameraPointerEnd/_listenToGame. A cancelled segment
    // reaches this same end callback, so its tap candidacy is cleared in
    // _handleCameraPointerCancel before the recognizer ends.
    final startFocalPoint = _cameraScaleStartFocalPoint;
    final endFocalPoint = _cameraScaleLastFocalPoint;
    final tapCandidate = _cameraScaleTapCandidate;
    _cameraScaleStartFocalPoint = null;
    _cameraScaleLastFocalPoint = null;
    _cameraScaleTapCandidate = false;
    if (startFocalPoint == null || endFocalPoint == null || !tapCandidate) {
      return;
    }
    if (_boardHoldFired) return;
    if (game.isBoardTapUpSuppressed) return;
    if (!_cameraInteractionAllowed(game)) return;
    // A drifted tap ends near where it started (the down position); a
    // pan does not. The platform tap slop is the boundary.
    if ((endFocalPoint - startFocalPoint).distance > kTouchSlop) return;
    final local = _gameLocalPosition(endFocalPoint);
    if (local == null) return;
    if (game.isBoardZoomed && !game.boardViewportContains(local)) return;
    game.handleBoardTap(local);
  }

  void _handleCameraPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final game = _game;
    if (game == null) return;
    final local = _gameLocalPosition(event.position);
    if (local == null || !game.boardViewportContains(local)) return;
    if (!_cameraInteractionAllowed(game)) return;
    final scrollDeltaDy = event.scrollDelta.dy;
    if (!scrollDeltaDy.isFinite || scrollDeltaDy == 0) return;
    // Only board-owned signals register (and therefore resolve) here, so
    // the wheel zooms toward the cursor anchored under it and never scrolls
    // or zooms over HUD/dock chrome.
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!identical(_game, game)) return;
      game.zoomBoardCameraAt(
        oldFocalPoint: local,
        newFocalPoint: local,
        scaleFactor: math.exp(-scrollDeltaDy * 0.002),
      );
    });
  }

  Widget _buildStageScaffold() {
    final game = _game;
    if (game == null) {
      // Defensive: _activeView == stage implies _game is set, but if state
      // ever drifts we fall back to the world map rather than crashing.
      return _buildMenuShell();
    }
    return Scaffold(
      body: SafeArea(
        child: ValueListenableBuilder<GameSnapshot>(
          valueListenable: game.stateNotifier,
          builder: (context, snapshot, _) {
            // Board-cell guide targets derive from the live board layout;
            // a resize re-lays the board without publishing a snapshot, so
            // this builder must also rebuild on size changes or the points
            // keep pointing at pre-rotation coordinates.
            MediaQuery.sizeOf(context);
            // First-mission guidance is a soft overlay on eligible Alpha
            // runs only: snapshot facts choose the step, the completion flag
            // and stage choose eligibility. Never a lock.
            final guideEligible =
                snapshot.stageId == OrionCampaign.stageOneId &&
                !snapshot.isEndless &&
                !_firstMissionGuideCompleted;
            final resolvedGuideStep = guideEligible
                ? firstMissionGuideStepFor(snapshot)
                : null;
            // A selected tower the player cannot afford to upgrade leaves
            // the Upgrade anchor pointing at a disabled button — suppress
            // the callout until they deselect (it then points at the tower
            // cell) or gold covers the cost. Mirrors the chrome's own
            // enable condition in MissionChrome._upgradeSurface.
            final upgradeAnchorDead =
                resolvedGuideStep == FirstMissionGuideStep.upgrade &&
                snapshot.selectedTower != null &&
                (snapshot.selectedTowerStats == null ||
                    snapshot.selectedTowerStats!.nextUpgradeCost == null ||
                    snapshot.gold <
                        snapshot.selectedTowerStats!.nextUpgradeCost!);
            final guideStep = upgradeAnchorDead ? null : resolvedGuideStep;

            // The old HPA-412 guide always wins: while it is eligible (a
            // not-yet-completed Alpha run) no contextual tip shows, even
            // between guide lessons. The modal tower inspector suppresses
            // too: its barrier covers the board, so a surviving bubble
            // would float over dimmed controls (anchor detachment already
            // hides radial-anchored tips; this gate makes it explicit for
            // every anchor kind).
            // The inspector overlay's exact render condition (selected
            // tower inspected, session live, no draft) — shared by the
            // overlay below so a stale _inspectedTowerId never suppresses
            // tips beyond the modal's lifetime, and the two can never
            // drift apart.
            final inspectorOpen =
                snapshot.selectedTower != null &&
                snapshot.selectedTower!.id == _inspectedTowerId &&
                !snapshot.isEnded &&
                snapshot.pendingRunModuleOffer == null;
            final contextualTip = guideEligible || inspectorOpen
                ? null
                : contextualTipFor(snapshot, _seenTips);

            // Placing a tower of an unlock family demonstrates its lesson:
            // union the learned facts post-frame (setState is illegal
            // mid-build). Idempotent, so steady-state snapshots add no work;
            // acknowledgements write through best-effort. Every learned
            // action (placing, specializing, retargeting) is build-gated, so
            // snapshots in other phases — including the countdown's
            // once-per-frame publishes — skip the board scan entirely.
            if (snapshot.phase == GamePhase.build) {
              final learned = learnedTipsIn(snapshot);
              if (learned.any((tip) => !_seenTips.contains(tip))) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _acknowledgeContextualTips(learned);
                });
              }
            }

            // Completion is a snapshot fact, not only a button fact: the
            // auto-start countdown calls game.startWave() directly, so the
            // wave leaving the build phase under the scanner lesson's
            // conditions retires the tutorial even when the chrome's
            // onStartWave never ran. setState inside build is illegal —
            // defer the flag flip to a post-frame callback.
            if (guideEligible &&
                snapshot.phase != GamePhase.build &&
                snapshot.waveNumber >= 3 &&
                snapshot.acquiredRunModules.isNotEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _setFirstMissionGuideCompleted(true);
                }
              });
            }

            // Exactly one active card anchor: the guide's member card step.
            // Prefer the first member still deployable (the callout teaches
            // placement), falling back to the first squad member.
            final undeployed = snapshot.squad
                .where((m) => !snapshot.deployedCharacters.contains(m))
                .toList();
            final Character? anchoredCardCharacter =
                guideStep == FirstMissionGuideStep.towerCard
                ? undeployed.firstOrNull ?? snapshot.squad.firstOrNull
                : null;

            GlobalKey? guideAnchorKey;
            GridPosition? guideTargetCell;
            switch (guideStep) {
              case null:
                break;
              case FirstMissionGuideStep.buildCell:
                guideTargetCell = const GridPosition(2, 2);
              case FirstMissionGuideStep.towerCard:
                guideAnchorKey = _towerCardGuideAnchorKey;
              case FirstMissionGuideStep.startWave:
                guideAnchorKey = _waveGuideAnchorKey;
              case FirstMissionGuideStep.upgrade:
                // The resolver guarantees a tower exists for the upgrade
                // step, so the unselected branch can always point at one.
                if (snapshot.selectedTower == null) {
                  guideTargetCell = snapshot.placedTowers.first.position;
                } else {
                  guideAnchorKey = _upgradeGuideAnchorKey;
                }
              case FirstMissionGuideStep.salvageModule:
                guideAnchorKey = _moduleDraftGuideAnchorKey;
              case FirstMissionGuideStep.scanner:
                guideAnchorKey = _scannerGuideAnchorKey;
            }

            // Contextual anchor targets: boss owns the collapsed scanner,
            // targeting the radial targeting button, and signature either
            // the selected member's radial progression surface or — while
            // idle — the qualifying member's board cell. The resolver
            // guarantees a qualifying member exists whenever it resolves
            // signature.
            GlobalKey? contextualAnchorKey;
            GridPosition? contextualTargetCell;
            switch (contextualTip) {
              case null:
                break;
              case ContextualTip.bossWave:
                contextualAnchorKey = _scannerGuideAnchorKey;
              case ContextualTip.signature:
                if (snapshot.selectedTower != null) {
                  contextualAnchorKey = _upgradeGuideAnchorKey;
                } else {
                  contextualTargetCell = signatureCandidateIn(
                    snapshot,
                  )!.position;
                }
              case ContextualTip.targeting:
                contextualAnchorKey = _targetingGuideAnchorKey;
              case ContextualTip.stageModifier:
                // Never resolved here — the stage briefing owns it.
                break;
            }
            return Stack(
              children: [
                // The GameWidget fills the entire SafeArea so the Flame
                // viewport (and therefore _cellSize) is identical to the
                // pre-command-deck layout. Enemy speed, tower range, and
                // projectile speed are all absolute game units — shrinking
                // the viewport would silently alter combat balance. The
                // mission chrome overlays the GameWidget as it did before the
                // in-flow reserve attempt.
                Positioned.fill(
                  child: KeyedSubtree(
                    key: _gameWidgetKey,
                    child: Listener(
                      // Translucent so board-area hit testing is unchanged
                      // for the GestureDetector/GameWidget below while this
                      // Listener still observes every pointer on the board
                      // surface (including initial downs the arena later
                      // gives to scale, tap, or long-press).
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: _handleCameraPointerDown,
                      onPointerUp: _handleCameraPointerEnd,
                      onPointerCancel: _handleCameraPointerCancel,
                      onPointerPanZoomStart: _handleCameraPanZoomStart,
                      onPointerPanZoomEnd: _handleCameraPointerEnd,
                      onPointerSignal: _handleCameraPointerSignal,
                      // RawGestureDetector (not GestureDetector) so the
                      // hold recognizer can yield to a second finger: the
                      // stock long-press accepts at its deadline whenever
                      // the first pointer is still within pan slop, which
                      // would steal the arena from a slow pinch spread.
                      child: _BoardGestureDetector(
                        secondPointerDown: () => _cameraPointerIds.length > 1,
                        onScaleStart: (details) =>
                            _handleCameraScaleStart(game, details),
                        onScaleUpdate: (details) =>
                            _handleCameraScaleUpdate(game, details),
                        onScaleEnd: (details) =>
                            _handleCameraScaleEnd(game, details),
                        onLongPressStart: (details) {
                          if (!identical(_game, game)) return;
                          // A second finger already down makes this a
                          // camera attempt, not a hold. The first finger
                          // may have moved past the hold recognizer's
                          // slop (stopping its tracking), which hands
                          // the second finger a fresh long-press timer
                          // that fires before the scale recognizer can
                          // claim a slow pinch.
                          if (_cameraPointerIds.length > 1) return;
                          final box = _gameRenderBox;
                          if (box == null) return;
                          final local = box.globalToLocal(
                            details.globalPosition,
                          );
                          // At zoom, hold-to-inspect requires the
                          // gesture to have begun as an admitted
                          // board gesture AND the actual hold
                          // point to still be inside the visible
                          // viewport; a rejected hit must not
                          // inspect a previously selected member.
                          // The fitted hold behavior is unchanged.
                          // A screen-reader invocation has no active
                          // pointer gesture; it is admitted by the
                          // hold point alone (the detector center).
                          if (game.isBoardZoomed &&
                              (!game.boardViewportContains(local) ||
                                  !_cameraInteractionAllowed(game) ||
                                  (_cameraPointerIds.isNotEmpty &&
                                      _cameraGestureAdmitted != true))) {
                            return;
                          }
                          // An active dock drag owns board input at both
                          // zoom levels (onTapUp is gated the same way):
                          // a fitted hold must not select or clear under
                          // it and unmount the rail the drag came from.
                          if (game.hasTowerPlacementDrag) return;
                          _boardHoldFired = true;
                          game.handleBoardTap(local);
                          setState(
                            () => _inspectedTowerId =
                                game.stateNotifier.value.selectedTower?.id,
                          );
                        },
                        child: GameWidget(game: game),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: MissionChrome(
                    snapshot: snapshot,
                    onBoardViewportChanged: (viewport) {
                      // The same rect bounds contextual-tip bubbles; an
                      // empty report is meaningless to both consumers. The
                      // game call must not hide behind || — short-circuit
                      // would skip its board-transform update entirely.
                      if (viewport.isEmpty) return;
                      final gameChanged = game.setBoardViewport(viewport);
                      final pageChanged = _boardViewport != viewport;
                      _boardViewport = viewport;
                      if (mounted && (pageChanged || gameChanged)) {
                        setState(() {});
                      }
                    },
                    // Camera wiring stays scoped inside the chrome: the
                    // listenable drives only Fit and the radial anchor,
                    // never this snapshot builder (toast/HUD/dock safe).
                    // The live getter reads the game's current selection
                    // board center at tick time, so a dismissal landing in
                    // the same frame hides the radial instead of throwing.
                    cameraListenable: game.cameraNotifier,
                    isBoardZoomed: () =>
                        identical(_game, game) && game.isBoardZoomed,
                    // Same gates as board gestures: a Fit tap landing
                    // mid dock-preview (or under a draft/inspector, or on
                    // a replaced game) must not shift the release mapping.
                    onResetBoardCamera: () {
                      if (!identical(_game, game) ||
                          !_cameraInteractionAllowed(game)) {
                        return;
                      }
                      game.resetBoardCamera();
                    },
                    selectedTowerAnchor: () {
                      if (!identical(_game, game)) return null;
                      final tower = game.snapshot.selectedTower;
                      return tower == null
                          ? null
                          : game.boardCellCenter(tower.position);
                    },
                    // Guide anchor keys are only attached for the active
                    // step, so gameplay surfaces stay untouched otherwise.
                    towerCardGuideAnchor: anchoredCardCharacter == null
                        ? null
                        : (
                            character: anchoredCardCharacter,
                            anchorKey: _towerCardGuideAnchorKey,
                          ),
                    waveGuideAnchorKey:
                        guideStep == FirstMissionGuideStep.startWave
                        ? _waveGuideAnchorKey
                        : null,
                    upgradeGuideAnchorKey:
                        snapshot.selectedTower != null &&
                            (guideStep == FirstMissionGuideStep.upgrade ||
                                contextualTip == ContextualTip.signature)
                        ? _upgradeGuideAnchorKey
                        : null,
                    targetingGuideAnchorKey:
                        contextualTip == ContextualTip.targeting
                        ? _targetingGuideAnchorKey
                        : null,
                    scannerGuideAnchorKey:
                        guideStep == FirstMissionGuideStep.scanner ||
                            contextualTip == ContextualTip.bossWave
                        ? _scannerGuideAnchorKey
                        : null,
                    onInspectTower:
                        _inspectedTowerId == snapshot.selectedTower?.id
                        ? null
                        : () => setState(
                            () =>
                                _inspectedTowerId = snapshot.selectedTower?.id,
                          ),
                    onBoardTapIntercept: _routeTapToBoard,
                    onWorldMap: game.returnToMap,
                    onStartWave: () {
                      // The scanner lesson completes the tutorial: flip the
                      // flag before the wave starts so no later snapshot
                      // still shows guidance.
                      if (guideStep == FirstMissionGuideStep.scanner) {
                        _setFirstMissionGuideCompleted(true);
                      }
                      // A PLAYER starting the wave while the boss tip is up
                      // acknowledges it — the spec's only start-channel; the
                      // auto-start countdown bypasses this callback and must
                      // NOT acknowledge (a player who never saw the tip gets
                      // it again on the next eligible boss preview). Other
                      // visible tips always stay unseen and may re-guide.
                      // Both flips are synchronous and the write-through is
                      // fire-and-forget, so game.startWave below is never
                      // blocked or delayed.
                      if (contextualTip == ContextualTip.bossWave) {
                        _acknowledgeContextualTip(contextualTip!);
                      }
                      game.startWave();
                    },
                    onTogglePause: game.togglePause,
                    onSpeedSelected: game.setSpeedMultiplier,
                    onToggleAutoStart: game.toggleAutoStart,
                    onPlaceTower: game.placeTower,
                    onUpgrade: game.upgradeSelectedTower,
                    onTargetingChanged: game.setTargetingMode,
                    onSell: game.sellSelectedTower,
                    onLevelUp: _levelUpActionFor(game, snapshot),
                    hideToast: inspectorOpen,
                    onRecallHint: game.showRecallHint,
                    onPlacementPreviewEvent: _handlePlacementPreviewEvent,
                  ),
                ),
                if (inspectorOpen)
                  Positioned.fill(
                    child: PopScope(
                      canPop: false,
                      onPopInvokedWithResult: (didPop, _) {
                        if (!didPop) setState(() => _inspectedTowerId = null);
                      },
                      child: Stack(
                        children: [
                          ModalBarrier(
                            color: OrionUiTheme.of(
                              context,
                            ).voidBlack.withValues(alpha: .54),
                            dismissible: true,
                            onDismiss: () =>
                                setState(() => _inspectedTowerId = null),
                          ),
                          Positioned.fill(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              mainAxisSize: MainAxisSize.max,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: CommandToast(
                                    key: const ValueKey(
                                      'inspector-command-toast',
                                    ),
                                    feedback: snapshot.feedback,
                                    tone: snapshot.feedbackTone,
                                  ),
                                ),
                                Flexible(
                                  child: TowerInspector(
                                    snapshot: snapshot,
                                    onUpgrade: game.upgradeSelectedTower,
                                    onTargetingChanged: game.setTargetingMode,
                                    onLevelUp: _levelUpActionFor(
                                      game,
                                      snapshot,
                                    ),
                                    onSell: game.sellSelectedTower,
                                    sellRefund: GameBalance.refundValue(
                                      snapshot.selectedTower!,
                                    ),
                                    onClose: () => setState(
                                      () => _inspectedTowerId = null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (snapshot.pendingRunModuleOffer case final offer?)
                  Positioned.fill(
                    child: RunModuleDraftPanel(
                      offer: offer,
                      beneficiaries: snapshot.pendingRunModuleBeneficiaries,
                      guideAnchorKey:
                          guideStep == FirstMissionGuideStep.salvageModule
                          ? _moduleDraftGuideAnchorKey
                          : null,
                      onSelected: (moduleId) =>
                          game.selectRunModule(offer.offerId, moduleId),
                    ),
                  ),
                if (snapshot.phase == GamePhase.lost)
                  Positioned.fill(
                    child: snapshot.isEndless
                        ? MissionReportPanel(
                            content: projectEndlessReport(
                              l10n: context.l10n,
                              snapshot: snapshot,
                              priorBest: _endlessPriorBest,
                              savedBest: _committed.progress.endlessBestFor(
                                snapshot.stageId,
                              ),
                              saveState:
                                  _missionSaveState ?? MissionSaveState.saved,
                            ),
                            onReplay:
                                _missionSaveState == MissionSaveState.saved
                                ? _restartFromMissionReport
                                : null,
                            onReturnToMap:
                                _missionSaveState == MissionSaveState.saving
                                ? null
                                : _returnFromMissionReport,
                            onRetrySave:
                                _missionSaveState == MissionSaveState.failed
                                ? _retryEndlessBestSave
                                : null,
                          )
                        : MissionReportPanel(
                            content: projectLossReport(
                              l10n: context.l10n,
                              snapshot: snapshot,
                            ),
                            onReplay: _restartFromMissionReport,
                            onReturnToMap: _returnFromMissionReport,
                          ),
                  ),
                if (snapshot.phase == GamePhase.won &&
                    _missionVictoryResult != null &&
                    _missionSaveState != null)
                  Positioned.fill(
                    child: MissionReportPanel(
                      content: projectVictoryReport(
                        l10n: context.l10n,
                        snapshot: snapshot,
                        result: _missionVictoryResult!,
                        priorSavedResult: _missionPriorResult,
                        saveState: _missionSaveState!,
                        rewards: _missionRewardFacts(),
                      ),
                      onReplay: _missionSaveState == MissionSaveState.saved
                          ? _restartFromMissionReport
                          : null,
                      onReturnToMap:
                          _missionSaveState == MissionSaveState.saving
                          ? null
                          : _returnFromMissionReport,
                      onRetrySave: _missionSaveState == MissionSaveState.failed
                          ? _saveMissionResult
                          : null,
                    ),
                  ),
                // Rendered last so it sits above the module panel/report
                // layers while remaining non-modal (no barrier, no lock).
                // Board-cell callouts resolve their point inside a scoped
                // camera builder (step/tip and acknowledgment stay on the
                // snapshot path above): a visible point follows pan/zoom, an
                // off-view cell unmounts entirely — never a null target,
                // which would draw the fallback ring at screen center — and
                // remounts on return without retiring the guide/tip.
                // Widget-anchored callouts mount on their existing anchor.
                if (guideStep case final step?)
                  Positioned.fill(
                    child: ListenableBuilder(
                      listenable: game.cameraNotifier,
                      builder: (context, _) {
                        if (!identical(_game, game)) {
                          return const SizedBox.shrink();
                        }
                        final point = guideTargetCell == null
                            ? null
                            : game.boardCellCenter(guideTargetCell);
                        // No measured viewport yet (the first fitted frame)
                        // keeps the legacy mount; once measured, an
                        // off-view cell unmounts until it returns.
                        if (guideAnchorKey == null &&
                            (point == null ||
                                (game.boardViewportRect != null &&
                                    !game.boardViewportContains(point)))) {
                          return const SizedBox.shrink();
                        }
                        return FirstMissionGuideCallout(
                          step: step,
                          anchorKey: guideAnchorKey,
                          targetPoint: point,
                          onSkip: () => _setFirstMissionGuideCompleted(true),
                          // "Got it" is scanner-only: the callout renders it
                          // iff onDone is non-null.
                          onDone: step == FirstMissionGuideStep.scanner
                              ? () => _setFirstMissionGuideCompleted(true)
                              : null,
                        );
                      },
                    ),
                  ),
                if (contextualTip case final ContextualTip tip)
                  Positioned.fill(
                    child: ListenableBuilder(
                      listenable: game.cameraNotifier,
                      builder: (context, _) {
                        if (!identical(_game, game)) {
                          return const SizedBox.shrink();
                        }
                        final point = contextualTargetCell == null
                            ? null
                            : game.boardCellCenter(contextualTargetCell);
                        if (contextualAnchorKey == null &&
                            (point == null ||
                                (game.boardViewportRect != null &&
                                    !game.boardViewportContains(point)))) {
                          return const SizedBox.shrink();
                        }
                        return ContextualTipCallout(
                          tip: tip,
                          anchorKey: contextualAnchorKey,
                          targetPoint: point,
                          boardViewport: _boardViewport,
                          onDone: () => _acknowledgeContextualTip(tip),
                          // The radial progression surface tops the radial
                          // menu: pin its bubble up so it never covers the
                          // Inspect/Salvage row beneath. The targeting anchor
                          // sits at the radial's bottom — below it is free
                          // space down to the board viewport edge, so it
                          // keeps the default below-first placement and only
                          // flips up when the dock leaves no room.
                          preferAbove:
                              contextualAnchorKey == _upgradeGuideAnchorKey,
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Recovers only the campaign store and committed profile after an initial
  /// load failure, without touching mid-session onboarding or feedback state
  /// unless the first-mission guide flag still waited on campaign progress.
  Future<CampaignSave?> _retryCampaignLoad() async {
    if (_store != null) {
      return _committed;
    }
    final generation = _progressGeneration;
    try {
      CampaignProgressStore? store = widget.progressStore;
      if (store == null && widget.progressStoreLoader == null) {
        final preferences = await SharedPreferences.getInstance();
        store = SharedPreferencesCampaignProgressStore(
          preferences: preferences,
          knownStages: OrionCampaign.stages,
        );
      }
      store ??= await widget.progressStoreLoader!();
      final save = await store.load();
      if (!mounted || generation != _progressGeneration) {
        return null;
      }
      // Another retry may have finished first and committed newer writes while
      // this load was in flight; never reset _committed backward.
      if (_store != null) {
        return _committed;
      }
      // A pending inference means the guide flag never read at startup —
      // the store may be reachable now (as on Replay Tutorial, which also
      // lazily builds it). A recovered explicit record — the stored false a
      // replay persists — always outranks the Alpha-result inference;
      // only a still-missing record falls through to campaign progress.
      // An already-settled flag (explicit load or this session's Skip,
      // Got it or replay choice) never re-reads.
      var guideStore = _firstMissionGuideStore;
      bool? guideCompleted;
      var guideReadFailed = false;
      if (_firstMissionGuideNeedsInference) {
        guideStore ??= await _defaultFirstMissionGuideStore(null);
        if (!mounted || generation != _progressGeneration) {
          return null;
        }
        final guideRead = await _loadFirstMissionGuideCompleted(guideStore);
        guideCompleted = guideRead.value;
        guideReadFailed = guideRead.failed;
        if (!mounted || generation != _progressGeneration) {
          return null;
        }
      }
      // Only a completed read may settle the flag: a failed or impossible
      // read leaves inference pending for a later retry — it must neither
      // infer nor freeze-write an unseen record, or a stored Replay
      // Tutorial false could still be overwritten with true.
      final guideSettled = _firstMissionGuideNeedsInference && !guideReadFailed;
      final freezeInferredCompletion =
          guideSettled &&
          guideCompleted == null &&
          save.progress.resultFor(OrionCampaign.stageOneId) != null;
      setState(() {
        _store = store;
        _committed = save;
        _campaignRetryFailed = false;
        _firstMissionGuideStore ??= guideStore;
        if (guideSettled) {
          _firstMissionGuideNeedsInference = false;
          _firstMissionGuideCompleted =
              guideCompleted ?? freezeInferredCompletion;
        }
        if (_mapFeedback?.kind == _NoticeKind.loadFailed) {
          _mapFeedback = null;
        }
      });
      if (freezeInferredCompletion) {
        _firstMissionGuideStore?.setCompleted(true).catchError((_) {});
      }
      return save;
    } catch (_) {
      return null;
    }
  }

  /// The menu shell's retry affordance after a failed campaign load:
  /// single-flight on [_isRetryingCampaign]; a failure keeps the unavailable
  /// state and surfaces an inline live-region message so the user and screen
  /// readers know the retry failed.
  Future<void> _retryCampaignFromShell() async {
    if (_isRetryingCampaign) {
      return;
    }
    setState(() {
      _isRetryingCampaign = true;
      _campaignRetryFailed = false;
    });
    try {
      final recovered = await _retryCampaignLoad();
      if (mounted && recovered == null) {
        setState(() => _campaignRetryFailed = true);
      }
    } finally {
      if (mounted) {
        setState(() => _isRetryingCampaign = false);
      }
    }
  }

  Future<void> _showStageBriefing(StageDefinition stage) async {
    // Run inputs derive from the last-known committed disk state, mirroring
    // what a stage launch would actually use; the sheet renders primitives.
    final openedSquad = _committed.squad;
    final openedOwnedLevels = _committed.ownedLevels;
    final openedResult = _committed.progress.resultFor(stage.id);
    final openedEndlessBest = _committed.progress.endlessBestFor(stage.id);
    final modifiers = _committedCampaignModifiers();
    // The once-only stage-modifier tip lives inside this modal route: a
    // parent setState never rebuilds an open route, so the route's own
    // StatefulBuilder owns visibility and clears it on Got it before the
    // page persists the acknowledgement. Seeded once from the seen set —
    // closing or launching the sheet without Got it leaves it unseen.
    final modifierTipAnchorKey = GlobalKey();
    var modifierTipVisible =
        stage.modifiers.isNotEmpty &&
        !_seenTips.contains(ContextualTip.stageModifier);
    final mode = await _showSheet<RunMode>(
      context: context,
      // The bottom-sheet drag path calls Navigator.pop imperatively — it
      // cannot consult the sheet's in-flight-save veto, so a downward fling
      // could strand the commit or the retry surface. Dismissal stays on
      // the sheet's own Dismiss/back affordances.
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => StageBriefingSheet(
          stage: stage,
          // Aligned with the rest of the committed-state pattern: the briefing
          // sheet's Start/Replay label, reward-earned flag, best-result line,
          // and HPA-528 blueprint-recovered signal are all first-clear facts
          // sourced from the committed aggregate captured at sheet open.
          result: openedResult,
          endlessBest: openedEndlessBest,
          startingGold: modifiers.adjustedStartingGold,
          startingBaseHealth: StageModifierRules.effectiveStartingBaseHealth(
            campaignAdjustedBaseHealth: modifiers.adjustedStartingBaseHealth,
            stageModifiers: stage.modifiers,
          ),
          modifierTip: modifierTipVisible
              ? (
                  anchorKey: modifierTipAnchorKey,
                  onDone: () {
                    setSheetState(() => modifierTipVisible = false);
                    _acknowledgeContextualTip(ContextualTip.stageModifier);
                  },
                )
              : null,
          // The launch draft seeds from committed state — the same values a
          // run would read — while the sheet edits its local copy and hands
          // the draft back through onLaunch.
          squad: openedSquad,
          ownedLevels: openedOwnedLevels,
          onLaunch: (mode, draft) => _persistSquadDraft(
            draft,
            stage: stage,
            mode: mode,
            openedSquad: openedSquad,
            openedOwnedLevels: openedOwnedLevels,
            openedModifiers: modifiers,
            openedResult: openedResult,
            openedEndlessBest: openedEndlessBest,
            sheetContext: sheetContext,
          ),
        ),
      ),
    );

    if (mode != null && mounted) {
      _startStage(stage, mode);
    }
  }

  /// The stage briefing's single write on Launch (HPA-922 task 6): the
  /// sheet's local draft is committed through the same committed-base queue
  /// as every other campaign write. The returned future settles only after
  /// the queued save's `finally` clears the pending flag, so the sheet pops
  /// — and this page's post-route continuation starts the stage — strictly
  /// after the write lands or is reported lost.
  Future<bool> _persistSquadDraft(
    List<Character> draft, {
    required StageDefinition stage,
    required RunMode mode,
    required List<Character> openedSquad,
    required Map<Character, int> openedOwnedLevels,
    required CampaignModifiers openedModifiers,
    required StageResult? openedResult,
    required int? openedEndlessBest,
    required BuildContext sheetContext,
  }) async {
    // A failed initial load leaves _store null and Launch would fail forever:
    // recover only the campaign store/profile before writing anything.
    if (_store == null && await _retryCampaignLoad() == null) {
      return false;
    }
    // Abort Launch whenever committed state no longer matches what the
    // briefing displayed — recovery can swap in a different roster, and a
    // sheet a covering route kept open through the first mismatch must not
    // lose the guard on retry.
    final committedModifiers = _committedCampaignModifiers();
    final briefingMatches =
        listEquals(_committed.squad, openedSquad) &&
        mapEquals(_committed.ownedLevels, openedOwnedLevels) &&
        committedModifiers.adjustedStartingGold ==
            openedModifiers.adjustedStartingGold &&
        committedModifiers.adjustedStartingBaseHealth ==
            openedModifiers.adjustedStartingBaseHealth &&
        _committed.progress.resultFor(stage.id) == openedResult &&
        _committed.progress.endlessBestFor(stage.id) == openedEndlessBest &&
        _committed.progress.isUnlocked(stage) &&
        (mode != RunMode.endless || _committed.progress.isCleared(stage.id));
    if (!briefingMatches) {
      if (mounted) {
        setState(() {
          _mapFeedback = _notice(
            _NoticeKind.other,
            (l10n) => l10n.campaignRecovered,
          );
        });
      }
      if (sheetContext.mounted) {
        final route = ModalRoute.of(sheetContext);
        if (route != null && route.isActive && route.isCurrent) {
          Navigator.of(sheetContext).pop();
        }
      }
      return false;
    }
    if (listEquals(draft, _committed.squad)) {
      return true;
    }
    return _persistSave(
      buildSave: (committed) => committed.withSquad(draft),
      // Failure feedback lives inside the still-mounted sheet (retryable); a
      // map breadcrumb would sit hidden under the modal route.
      onFailed: () {},
    );
  }

  /// The Camp sheet's one purchase (HPA-923 task 4): queue the atomic
  /// debit-and-increment on the committed aggregate. The request carries
  /// the level the sheet displayed when pressed; `withLevelUp` revalidates
  /// it — plus ownership, cap and funds — inside the queue, so a press
  /// whose price went stale under a just-committed write rejects without
  /// a debit instead of charging the next level's cost. That stale window
  /// is real: a save that commits and drains between two frames leaves the
  /// last rendered enabled button able to dispatch once more, at the OLD
  /// price. A new press after the republished sheet shows the updated
  /// price commits normally.
  /// Single-flight on the whole busy state: the sheet disables Level Up on
  /// `_isBusy` and this early return catches a press landing before that
  /// rebuild — including during a campaign reset, which must not queue a
  /// purchase behind the wipe.
  /// A failure leaves `_committed` untouched, keeps the sheet mounted and
  /// routes the shared breadcrumb to the shell slot so the action stays
  /// retryable without any navigation. A stale rejection reports nothing:
  /// the earlier purchase already committed and the republished price
  /// explains the state, so a phantom error would misreport a success.
  Future<bool> _levelUpCharacter(Character character, int displayedLevel) {
    if (_isBusy) {
      return Future<bool>.value(false);
    }
    return _persistSave(
      buildSave: (committed) =>
          committed.withLevelUp(character, expectedLevel: displayedLevel),
      onCommitted: (_) {
        _emitFeedbackBestEffort(_gameFeedback.characterLeveledUp);
        if (_isPurchaseFeedback(_shellFeedback)) {
          _shellFeedback = null;
        }
      },
      onRejected: (_) {
        // The committed level moved past what the sheet displayed — the
        // stale press already got its purchase and needs no message.
        if (!mounted || _committed.ownedLevels[character] != displayedLevel) {
          return;
        }
        setState(() {
          _setActiveDestinationFeedback(_levelUpRejection(character));
        });
      },
      onFailed: _setPersistenceFailureFeedback,
    );
  }

  /// The battle-gold purchase from the radial LV+ and inspector Level up
  /// buttons (HPA-1174): one page action serving both surfaces. [game] is
  /// the originating game and [towerId]/[displayedLevel] are the two ints
  /// the frame rendered — never the later live selection. A null game
  /// return leaves battle state untouched. On accept the freshly published
  /// squad floors are captured immutably at once, queued through the
  /// single save queue (every later purchase heals an earlier missed
  /// floor), and the existing level-up cue plays once without awaiting the
  /// save — a throwing cue never prevents persistence. The saved toast
  /// fires only from the commit, while the originating game is still
  /// mounted on the stage; a failed write keeps the battle mutation and
  /// routes the existing persistence failure warning instead.
  void _buySelectedMemberLevel(
    OrionDefenseGame game,
    int towerId,
    int displayedLevel,
  ) {
    final result = game.buySelectedMemberLevel(towerId, displayedLevel);
    if (result == null) {
      return;
    }
    final character = result.character;
    final purchasedLevel = result.level;
    final floors = Map<Character, int>.of(game.snapshot.squadLevels);
    final savedText = _l10n.toastMemberLeveledUp(
      character.displayName(_l10n),
      purchasedLevel,
    );
    unawaited(
      _persistSave(
        buildSave: (committed) => committed.withLevelsAtLeast(floors),
        onCommitted: (_) {
          // A level-only write cannot heal an Endless-best failure: that
          // progress is still unsaved while _missionSaveState is failed.
          if (_missionSaveState != MissionSaveState.failed &&
              _mapFeedback?.kind == _NoticeKind.saveFailed) {
            if (mounted) {
              setState(() => _mapFeedback = null);
            } else {
              _mapFeedback = null;
            }
          }
          if (!mounted ||
              !identical(_game, game) ||
              _activeView != _ShellView.stage) {
            return;
          }
          game.overrideFeedback(savedText);
        },
        onFailed: () {
          if (!mounted) return;
          _showCampaignPersistenceFailure();
        },
      ),
    );
    _emitFeedbackBestEffort(_gameFeedback.characterLeveledUp);
  }

  /// One closure per rendered frame for both purchase surfaces: the
  /// originating game plus the frame's selected tower id and profile level.
  /// Null while no tower is selected or the frame cannot buy (wave, draft,
  /// short gold) — the widgets disable those states and never imply MAX.
  VoidCallback? _levelUpActionFor(OrionDefenseGame game, GameSnapshot frame) {
    final tower = frame.selectedTower;
    final cost = frame.selectedTowerLevelUpCost;
    if (tower == null ||
        !frame.canStartWave ||
        cost == null ||
        frame.gold < cost) {
      return null;
    }
    final towerId = tower.id;
    final displayedLevel = tower.characterLevel;
    return () => _buySelectedMemberLevel(game, towerId, displayedLevel);
  }

  _Notice _levelUpRejection(Character character) {
    final level = _committed.ownedLevels[character];
    final cost = level == null ? null : GameBalance.levelUpCost(level);
    final _NoticeText text = level == null
        ? (l10n) => l10n.campaignLevelUpFailed
        : cost == null
        ? (l10n) => l10n.campaignMaxLevel
        : _committed.scrip < cost
        ? (l10n) => l10n.campaignNotEnoughScrip
        : (l10n) => l10n.campaignLevelUpFailed;
    return _notice(_NoticeKind.purchaseRejected, text);
  }

  _Notice _flareRejection(int count) {
    final cannotAfford =
        FlareRules.allowedPackCounts.contains(count) &&
        _committed.scrip < count * GameBalance.flareCost;
    return _notice(
      _NoticeKind.purchaseRejected,
      cannotAfford
          ? (l10n) => l10n.campaignNotEnoughScrip
          : (l10n) => l10n.campaignFlareFailed,
    );
  }

  static bool _isPurchaseFeedback(_Notice? notice) =>
      notice?.kind == _NoticeKind.saveFailed ||
      notice?.kind == _NoticeKind.purchaseRejected;

  static _Notice _notice(_NoticeKind kind, _NoticeText text) =>
      (kind: kind, text: text);

  /// The Flare screen's purchase (HPA-923 task 5): one atomic queued write
  /// that charges the full pack upfront, recruits each new draw at level 1
  /// and pays duplicate refunds — in a single `withFlareBatch` aggregate.
  /// The roll runs INSIDE the queued closure so it always classifies
  /// against the latest committed roster, and a retry rolls a fresh batch.
  /// Single-flight on the whole busy state and a committed batch awaiting
  /// reveal: the packs disable on `_isBusy` and this early return catches a
  /// press landing before that rebuild — including during a campaign reset,
  /// which must not queue a purchase behind the wipe. A batch that commits
  /// and drains the queue between two frames leaves the last rendered
  /// enabled button able to dispatch once more; the `_flareResult` gate is
  /// what rejects that stale press — FIRE AGAIN clears it to re-arm.
  /// The batch is captured and revealed only on commit: a failure leaves
  /// `_committed`, the wallet and the roster untouched, keeps the Flare
  /// screen in place and reports on the shell breadcrumb so the pack stays
  /// retryable without any navigation. `withFlareBatch` re-validates pack
  /// size, upfront affordability and every declared outcome inside the
  /// queue — an invalid roll reports through the same failure path.
  /// Reports synchronously whether the purchase was queued — false on
  /// every rejection path, including a missing store (where
  /// `_enqueueSave` declines before enqueueing anything) — so the view
  /// claims its saving state only for a purchase the page accepted.
  bool _fireFlare(int count) {
    if (_isBusy || _flareResult != null) {
      return false;
    }
    FlareBatch? batch;
    // `_enqueueSave`'s synchronous precheck is the only place that decides
    // whether the write entered the queue: true means exactly "queued".
    // Every later decline (stale generation, rejected roll, failed write)
    // happens inside the already-queued task and reports through its own
    // callbacks. The view needs the verdict this frame; the write itself
    // drains on the queue exactly as before.
    final write = _enqueueSave(
      buildSave: (committed) {
        batch = FlareRules.roll(
          committed.ownedLevels.keys,
          count,
          _flareRandom,
          // The committed aggregate is the transaction authority: the UI
          // flag above only chooses whether to advertise the promise.
          guaranteeNew: committed.firstTenFlareEligible,
        );
        final payload = committed.withFlareBatch(batch!);
        // The payload validated → accepted attempt cue. Emitted after
        // withFlareBatch so an invalid roll never launches; a store
        // failure from here on may leave the launch played with no
        // reveal — accepted layering, never the reverse.
        _emitFeedbackBestEffort(_gameFeedback.flareLaunched);
        return payload;
      },
      onCommitted: (_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _flareResult = batch;
          if (_isPurchaseFeedback(_shellFeedback)) {
            _shellFeedback = null;
          }
        });
        // Exactly one reveal per commit — duplicate-only batches reveal
        // too, and any A/S draw flips it to the rare variant. No
        // per-tile cues, and the duplicate refund stays silent.
        final rare = batch!.draws.any(
          (draw) =>
              draw.rank == CharacterRank.a || draw.rank == CharacterRank.s,
        );
        _emitFeedbackBestEffort(
          () => _gameFeedback.recruitRevealed(rare: rare),
        );
      },
      onRejected: (_) {
        if (!mounted) return;
        setState(() {
          _setActiveDestinationFeedback(_flareRejection(count));
        });
      },
      onFailed: _setPersistenceFailureFeedback,
    );
    unawaited(write.completion);
    return write.queued;
  }

  Future<void> _openFeedbackSettings() async {
    if (_isSavingFeedback || !_feedbackPreferencesLoaded || _isBusy) {
      return;
    }
    final result = await _showSheet<FeedbackSettingsResult>(
      context: context,
      builder: (context) => ValueListenableBuilder<bool>(
        valueListenable: _reduceMotion,
        builder: (context, reduceMotion, _) => FeedbackSettingsSheet(
          initialPreferences: _feedbackPreferences,
          reduceMotion: reduceMotion,
          onLanguageChanged: widget.onLanguageChanged,
          onReplayTutorial: () async {
            // The sheet confirms only after this future completes, so the flags
            // must be reset AND persisted here: a store problem throws back to
            // the sheet, which leaves the action enabled and shows no
            // confirmation. The writes are unconditional — an in-memory reset
            // over a stale persisted record must still rewrite both.
            var store = _firstMissionGuideStore;
            store ??= await _defaultFirstMissionGuideStore(null);
            if (store == null) {
              throw StateError('First-mission guide store is unavailable.');
            }
            _firstMissionGuideStore = store;
            // Chained behind every pending acknowledgement like the other
            // seen-tip writes — an in-flight ack lands BEFORE the reset and
            // can never repopulate the replayed set. The store makes the
            // pair transactional: if the completion write fails after the
            // clear, the prior record is restored verbatim, so a reported
            // failure persists nothing.
            final guideStore = store;
            final reset = _seenTipsWrite.then(
              (_) => guideStore.resetForReplay(),
            );
            _seenTipsWrite = reset.catchError((_) {});
            await reset;
            if (mounted) {
              setState(() {
                _seenTips = const {};
                _firstMissionGuideCompleted = false;
                _firstMissionGuideNeedsInference = false;
              });
            }
          },
        ),
      ),
    );

    if (result == null) {
      return;
    }

    if (result.preferences != _feedbackPreferences) {
      final saved = await _saveFeedbackPreferences(result.preferences);
      if (!saved) {
        return;
      }
    }
    if (result.resetCampaignRequested && mounted) {
      await _confirmResetCampaign();
    }
  }

  Future<bool> _saveFeedbackPreferences(FeedbackPreferences updated) async {
    _isSavingFeedback = true;
    if (mounted) {
      setState(() {});
    }

    final store = _feedbackPreferencesStore;
    if (store == null) {
      // No store: keep the prior effective value and surface a breadcrumb
      // like the campaign persistence failure path.
      _isSavingFeedback = false;
      if (!mounted) {
        return false;
      }
      setState(() {
        _setActiveDestinationFeedback(_feedbackSaveFailure());
      });
      return false;
    }
    var committed = false;
    try {
      await store.save(updated);
      committed = true;
      if (!mounted) {
        return true;
      }
      setState(() {
        _feedbackPreferences = updated;
        _feedbackPreferencesLoaded = true;
        if (_mapFeedback?.kind == _NoticeKind.feedbackSaveFailed) {
          _mapFeedback = null;
        }
        if (_shellFeedback?.kind == _NoticeKind.feedbackSaveFailed) {
          _shellFeedback = null;
        }
      });
      _syncMusic();
    } catch (_) {
      // Keep the prior effective value; surface a breadcrumb like the
      // campaign persistence failure path.
      if (!mounted) {
        return false;
      }
      setState(() {
        _setActiveDestinationFeedback(_feedbackSaveFailure());
      });
    } finally {
      _isSavingFeedback = false;
      if (mounted) {
        setState(() {});
      }
    }
    return committed;
  }

  // Run inputs (campaign modifiers and module eligibility) are derived from
  // the last-known committed disk state. One attempt freezes committed run
  // inputs; a same-object Replay refreshes ALL committed run inputs
  // together (HPA-528).
  CampaignModifiers _committedCampaignModifiers() =>
      CampaignModifiers.fromProgress(_committed.progress, OrionCampaign.stages);

  void _startStage(StageDefinition stage, RunMode mode) {
    if (_isSavingProgress || _isResetting) {
      setState(() {
        _mapFeedback = _notice(
          _NoticeKind.other,
          _isResetting
              ? (l10n) => l10n.campaignResetting
              : (l10n) => l10n.campaignSaving,
        );
      });
      return;
    }

    if (!_progress.isUnlocked(stage)) {
      _showLockedStageFeedback(stage);
      return;
    }

    if (mode == RunMode.endless && !_committed.progress.isCleared(stage.id)) {
      return;
    }

    final campaignModifiers = _committedCampaignModifiers();
    _endlessSaveSequence = 0;
    _missionPriorResult = _committed.progress.resultFor(stage.id);
    _missionVictoryResult = null;
    _missionScripReward = null;
    _missionStageId = stage.id;
    _missionSaveState = mode == RunMode.endless ? MissionSaveState.saved : null;
    _endlessPriorBest = mode == RunMode.endless
        ? _committed.progress.endlessBestFor(stage.id)
        : null;
    final game = OrionDefenseGame(
      stage: stage,
      mode: mode,
      campaignModifiers: campaignModifiers,
      availableRunModules: RunModuleUnlocks.availableFor(_committed.progress),
      moduleOfferPicker: widget.moduleOfferPicker,
      // The committed squad goes to battle in selection order, each member
      // carrying their persistent profile level (HPA-922).
      squad: {
        for (final member in _committed.squad)
          member: _committed.ownedLevels[member] ?? 1,
      },
      onStageWon: _handleStageWon,
      onEndlessWaveCleared: _saveEndlessBest,
      onReturnToMap: _returnFromMissionReport,
      gameFeedback: _gameFeedback,
      l10n: context.l10n,
      reduceMotion: _reduceMotion.value,
    );
    widget.onGameCreated?.call(game);

    setState(() {
      _mapFeedback = null;
      _shellFeedback = null;
      _listenToGame(game);
      _inspectedTowerId = null;
      _boardViewport = null;
      _openMember = null;
      _activeView = _ShellView.stage;
    });

    // The guide flag is observed only on an eligible Alpha run, so a
    // still-pending inference settles here rather than polling.
    if (stage.id == OrionCampaign.stageOneId && mode != RunMode.endless) {
      unawaited(_settleFirstMissionGuideInference());
    }
  }

  void _showLockedStageFeedback(StageDefinition stage) {
    setState(() {
      _mapFeedback = _notice(
        _NoticeKind.other,
        (l10n) => l10n.campaignStageLocked(stage.name(l10n)),
      );
    });
  }

  /// Starts one atomic campaign write after the single pre-enqueue check.
  /// [queued] is synchronous acceptance for callers such as Flare that must
  /// decide this frame whether they own a saving state; [completion] resolves
  /// `true` only once the queued task has committed (and [onCommitted] ran) —
  /// `false` on any failure, a missing store, or a reset that invalidated the
  /// write. The future awaits the queued task itself, so it settles strictly
  /// after its `finally` reconciles the pending-save counter: a caller can
  /// gate a follow-on step (stage launch) on the busy flag being clear again.
  ({bool queued, Future<bool> completion}) _enqueueSave({
    required CampaignSave Function(CampaignSave committed) buildSave,
    ValueChanged<CampaignSave>? onCommitted,
    ValueChanged<Object>? onRejected,
    VoidCallback? onFailed,
  }) {
    final store = _store;
    if (store == null) {
      if (onFailed != null) {
        onFailed();
      } else {
        _showCampaignPersistenceFailure();
      }
      return (queued: false, completion: Future<bool>.value(false));
    }
    return (
      queued: true,
      completion: _persistSaveWithStore(
        store: store,
        buildSave: buildSave,
        onCommitted: onCommitted,
        onRejected: onRejected,
        onFailed: onFailed,
      ),
    );
  }

  /// Queues one atomic campaign write and waits for its completion — see
  /// [_enqueueSave] for the verdict and completion semantics.
  Future<bool> _persistSave({
    required CampaignSave Function(CampaignSave committed) buildSave,
    ValueChanged<CampaignSave>? onCommitted,
    ValueChanged<Object>? onRejected,
    VoidCallback? onFailed,
  }) {
    return _enqueueSave(
      buildSave: buildSave,
      onCommitted: onCommitted,
      onRejected: onRejected,
      onFailed: onFailed,
    ).completion;
  }

  Future<bool> _persistSaveWithStore({
    required CampaignProgressStore store,
    required CampaignSave Function(CampaignSave committed) buildSave,
    ValueChanged<CampaignSave>? onCommitted,
    ValueChanged<Object>? onRejected,
    VoidCallback? onFailed,
  }) async {
    final saveGeneration = _progressGeneration;
    _pendingSaves++;
    _setSavingProgress(true);

    // Queue the COMPLETE transaction — persistence, failure reporting, and
    // saving-state reconciliation — so the next writer cannot start until
    // this one has committed or reported.
    //
    // The persisted payload is built from the last-known committed disk
    // state (_committed) — the ONLY profile state this page holds. Queued
    // saves A and B can never leak B's mutation into A's write: B's payload
    // is not built until A has committed (or reported), so a failed B
    // leaves nothing persisted (round-4 review P1). On success _committed
    // advances to the payload so the next queued save composes on top of
    // it and every view — reading through the committed getters — refreshes
    // off the one aggregate. onCommitted handles side effects only; no
    // projection copies exist to update.
    var committed = false;
    final saveTask = _saveQueue.then((_) async {
      try {
        if (saveGeneration != _progressGeneration) {
          onFailed?.call();
          return; // a reset invalidated this save; the reset owns wiping
        }
        final CampaignSave payload;
        try {
          payload = buildSave(_committed);
        } catch (error) {
          if (saveGeneration == _progressGeneration) {
            if (onRejected != null) {
              onRejected(error);
            } else if (onFailed != null) {
              onFailed();
            } else if (mounted) {
              _showCampaignPersistenceFailure();
            }
          } else {
            onFailed?.call();
          }
          return;
        }
        await store.save(payload);
        if (saveGeneration == _progressGeneration) {
          _committed = payload;
          if (mounted) {
            setState(() {});
          }
          onCommitted?.call(payload);
          committed = true;
        } else if (onFailed != null) {
          onFailed();
        }
      } catch (_) {
        if (saveGeneration == _progressGeneration) {
          if (onFailed != null) {
            onFailed();
          } else if (mounted) {
            _showCampaignPersistenceFailure();
          }
        } else if (onFailed != null) {
          onFailed();
        }
      } finally {
        _decrementPendingSaves();
      }
    });
    _saveQueue = saveTask.catchError((_) {});
    try {
      await saveTask;
    } catch (_) {
      // A task-level throw (only the reconciliation `finally` could produce
      // one) reports as not-committed; the swallowed queue error above keeps
      // the chain alive for the next writer.
    }
    return committed;
  }

  /// Best-effort wrapper for the four HPA-926 transaction cue calls: an
  /// injected [GameFeedback] (or its preference callbacks) can throw
  /// synchronously, and `_persistSave` treats a buildSave throw as a
  /// rejection and an onCommitted throw as a persistence failure even
  /// after the write reached disk — so only these cue calls, never the
  /// save or the state publication, run under this narrow guard.
  void _emitFeedbackBestEffort(VoidCallback emit) {
    if (!mounted) return;
    try {
      emit();
    } catch (error) {
      debugPrint('OrionGamePage: feedback cue failed: $error');
    }
  }

  void _handleStageWon(StageCompletion completion) {
    if (_isResetting ||
        _missionVictoryResult != null ||
        _missionSaveState != null) {
      return;
    }

    _missionStageId = completion.stage.id;
    _missionVictoryResult = completion.result;
    // Compute the payout exactly once per attempt: firstClear reads the
    // committed result captured at stage launch, never the (possibly
    // already-advanced) aggregate inside the queued save closure. The
    // leftover-gold bonus is added here, once, from the completion's final
    // gold; only `total` ever reaches the wallet.
    final baseAward = StageScripRules.award(
      completion.stage,
      completion.result.medal,
      firstClear: _missionPriorResult == null,
    );
    final leftoverBonus = StageScripRules.leftoverGoldBonus(
      completion.stage,
      completion.finalGold,
    );
    _missionScripReward = (
      total: baseAward + leftoverBonus,
      leftoverBonus: leftoverBonus,
      finalGold: completion.finalGold,
      cap: completion.stage.replayScrip,
    );

    // A retained best is still a wallet event (HPA-923): every successful
    // clear queues exactly one win transaction.
    _saveMissionResult();
  }

  Future<void> _saveMissionResult() async {
    if (_missionSaveState == MissionSaveState.saving ||
        _missionSaveState == MissionSaveState.saved) {
      return;
    }

    final stageId = _missionStageId;
    final result = _missionVictoryResult;
    final reward = _missionScripReward;
    if (stageId == null || result == null || reward == null) {
      _setMissionSaveState(MissionSaveState.failed);
      return;
    }

    _setMissionSaveState(MissionSaveState.saving);

    await _persistSave(
      // The captured total: withMissionWin credits it even when the
      // stored best stays unchanged, and a Retry Save replays this exact
      // amount — never a recomputation.
      buildSave: (committed) =>
          committed.withMissionWin(stageId, result, reward.total),
      onCommitted: (_) {
        _setMissionSaveState(MissionSaveState.saved);
        // Only a positive award is a gain: refunds, debits, zero awards
        // and the endless/defeat paths stay silent. The captured award
        // replays verbatim on retries, so the cue fires exactly once
        // per committed payout.
        if (reward.total > 0) {
          _emitFeedbackBestEffort(_gameFeedback.scripGained);
        }
      },
      onFailed: () => _setMissionSaveState(MissionSaveState.failed),
    );
  }

  void _saveEndlessBest(int wavesCleared) {
    final stageId = _missionStageId;
    if (stageId == null || wavesCleared <= (_endlessPriorBest ?? 0)) {
      return;
    }

    final saveSequence = ++_endlessSaveSequence;
    // Capture the floors this write must cover now: the commit may drain
    // after _game is gone (return to map, reset, dispose), and a null live
    // squad must not read as "covered" for an unsaved battle level.
    final capturedSquadLevels = Map<Character, int>.of(
      _game?.snapshot.squadLevels ?? const {},
    );
    _setMissionSaveState(MissionSaveState.saving);
    _persistSave(
      buildSave: (committed) => committed.copyWith(
        progress: committed.progress.recordEndlessBest(stageId, wavesCleared),
      ),
      onCommitted: (payload) {
        if (saveSequence == _endlessSaveSequence) {
          // This write carries only progress: a battle-bought level whose
          // floor write failed is still unsaved at the old committed
          // levels, so keep its warning while the live squad sits above
          // them. Launches are busy-gated while this save is in flight,
          // so the live game is still the endless run that queued it.
          final squadLevels =
              _game?.snapshot.squadLevels ?? capturedSquadLevels;
          final floorsCovered = squadLevels.entries.every(
            (entry) => (payload.ownedLevels[entry.key] ?? 0) >= entry.value,
          );
          if (floorsCovered && _mapFeedback?.kind == _NoticeKind.saveFailed) {
            _mapFeedback = null;
          }
          _setMissionSaveState(MissionSaveState.saved);
        }
      },
      onFailed: () {
        if (saveSequence == _endlessSaveSequence) {
          _setMissionSaveState(MissionSaveState.failed);
          if (mounted && _game?.snapshot.isEnded == false) {
            _showCampaignPersistenceFailure();
          }
        }
      },
    );
  }

  void _retryEndlessBestSave() {
    if (_missionSaveState != MissionSaveState.failed) {
      return;
    }
    final wavesCleared = _game?.snapshot.wavesCleared;
    if (wavesCleared == null) {
      return;
    }
    _saveEndlessBest(wavesCleared);
  }

  void _setMissionSaveState(MissionSaveState state) {
    _missionSaveState = state;
    if (mounted) {
      setState(() {});
    }
  }

  // The blueprint recovery reward is a first-clear fact: _missionPriorResult
  // was captured from committed progress at attempt start, so a successful
  // save can advance _committed without changing the first-clear
  // fact for the completed attempt. Replay recaptures _missionPriorResult
  // from committed progress (now non-null) and suppresses duplicate
  // celebration. The module identity resolves generically from the
  // mission's own stage (HPA-415); Alpha's strings are the Relay
  // Calibration instance of the same pattern.
  //
  // The Scrip facts follow the same launch-time capture: _missionScripReward
  // is the exact breakdown _handleStageWon computed once, so pending, credited
  // and failed copy all quote the same amount the save transaction carries.
  // The leftover-gold row (HPA-1284) keeps neutral copy in every state — the
  // following total row alone says pending/credited/not credited — and the
  // report total reads the captured total, never the sum of rendered rows.
  // The best-medal fact records what the save will keep on file — the run's
  // own result when it improves the prior best, otherwise the retained
  // prior — so a replay that earns Scrip without advancing the medal still
  // lists the record and the payout as separate entries (HPA-923 task 6).
  // All facts share the plain MissionRewardFact type — best medal first,
  // then blueprint, then leftover gold, then Scrip.
  List<MissionRewardFact> _missionRewardFacts() {
    return [
      ?_missionBestResultFact(),
      ?_missionBlueprintFact(),
      ?_missionLeftoverGoldFact(),
      ?_missionScripFact(),
    ];
  }

  MissionRewardFact? _missionBestResultFact() {
    final result = _missionVictoryResult;
    if (result == null || _missionStageId == null) {
      return null;
    }
    final l10n = _l10n;
    // recordResult() makes the same keep decision inside the queued write:
    // an improving run replaces the record, a non-improving run retains it.
    final prior = _missionPriorResult;
    if (prior != null && !result.isBetterThan(prior)) {
      // Retained best: the stored record is already on file and this write
      // leaves it alone, so the fact is stable across every save state —
      // nothing about the medal is pending, unsaved or retryable. The
      // Scrip fact alone carries the run's pending/credited/failed story.
      return MissionRewardFact(
        title: l10n.rewardBestMedalKept(prior.medal.label(l10n)),
        detail: l10n.rewardBestMedalKeptDetail(prior.bestBaseHealth),
      );
    }
    // Improving or first clear: the run's own result is the record this
    // transaction writes, so its medal honestly tracks the save state.
    return switch (_missionSaveState) {
      MissionSaveState.saving => MissionRewardFact(
        title: l10n.rewardBestMedalPending(result.medal.label(l10n)),
        detail: l10n.rewardBestMedalPendingDetail(result.bestBaseHealth),
      ),
      MissionSaveState.saved => MissionRewardFact(
        title: l10n.rewardBestMedalSaved(result.medal.label(l10n)),
        detail: l10n.rewardBestMedalSavedDetail(result.bestBaseHealth),
      ),
      MissionSaveState.failed => MissionRewardFact(
        title: l10n.rewardBestMedalNotSaved,
        detail: l10n.rewardBestMedalNotSavedDetail,
      ),
      null => null,
    };
  }

  MissionRewardFact? _missionBlueprintFact() {
    final stageId = _missionStageId;
    if (stageId == null || _missionPriorResult != null) {
      return null;
    }

    final blueprint = OrionCampaign.stageById(stageId).blueprint;
    if (blueprint == null) {
      return null;
    }
    final l10n = _l10n;
    final module = runModuleDefinition(blueprint);

    return switch (_missionSaveState) {
      MissionSaveState.saving => MissionRewardFact(
        title: l10n.rewardBlueprintPending,
        detail: l10n.rewardBlueprintPendingDetail(module.title(l10n)),
      ),
      MissionSaveState.saved => MissionRewardFact(
        title: l10n.rewardBlueprintRecovered(module.title(l10n)),
        detail: l10n.rewardBlueprintRecoveredDetail,
      ),
      MissionSaveState.failed => MissionRewardFact(
        title: l10n.rewardBlueprintNotRecovered,
        detail: l10n.rewardBlueprintNotRecoveredDetail,
      ),
      null => null,
    };
  }

  /// One neutral leftover-gold row (HPA-1284) directly above the Scrip total:
  /// the same two keys in saving, saved and failed states, `+0` included. The
  /// neutral detail never claims payment before the queued save commits.
  MissionRewardFact? _missionLeftoverGoldFact() {
    final reward = _missionScripReward;
    if (reward == null || _missionSaveState == null) {
      return null;
    }
    final l10n = _l10n;
    return MissionRewardFact(
      title: l10n.rewardLeftoverGold(grouped(reward.leftoverBonus)),
      detail: l10n.rewardLeftoverGoldDetail(
        GameBalance.leftoverGoldScripPercent,
        grouped(reward.finalGold),
        grouped(reward.cap),
      ),
    );
  }

  MissionRewardFact? _missionScripFact() {
    final reward = _missionScripReward;
    if (reward == null) {
      return null;
    }
    final l10n = _l10n;
    final award = reward.total;

    return switch (_missionSaveState) {
      MissionSaveState.saving => MissionRewardFact(
        title: l10n.rewardScripPending,
        detail: l10n.rewardScripPendingDetail(grouped(award)),
      ),
      MissionSaveState.saved => MissionRewardFact(
        title: l10n.rewardScripCredited(grouped(award)),
        detail: l10n.rewardScripCreditedDetail,
      ),
      MissionSaveState.failed => MissionRewardFact(
        title: l10n.rewardScripNotCredited,
        detail: l10n.rewardScripNotCreditedDetail(grouped(award)),
      ),
      null => null,
    };
  }

  void _returnToMap() {
    if (_missionSaveState == MissionSaveState.saving) {
      return;
    }
    setState(() {
      _listenToGame(null);
      _openMember = null;
      _activeView = _ShellView.worldMap;
    });
  }

  void _returnFromMissionReport() {
    if (_missionSaveState == MissionSaveState.saving) {
      final isEndless = _game?.snapshot.isEndless ?? false;
      if (isEndless && _activeView == _ShellView.stage && _game != null) {
        _game!.overrideFeedback(_l10n.toastSavingEndlessBest);
      }
      return;
    }
    if (_missionSaveState == MissionSaveState.failed) {
      final isEndless = _game?.snapshot.isEndless ?? false;
      if (isEndless) {
        final savedBest = _missionStageId == null
            ? null
            : _committed.progress.endlessBestFor(_missionStageId!);
        final committedEarlier =
            savedBest != null && savedBest > (_endlessPriorBest ?? 0);
        _mapFeedback = _notice(
          _NoticeKind.other,
          committedEarlier
              ? (l10n) => l10n.campaignEndlessSaveFailedBestKept(savedBest)
              : (l10n) => l10n.campaignEndlessNotSaved,
        );
      } else {
        final scripAward = _missionScripReward?.total;
        _mapFeedback = _notice(
          _NoticeKind.other,
          scripAward != null && scripAward > 0
              ? (l10n) => l10n.campaignMissionScripNotSaved(grouped(scripAward))
              : (l10n) => l10n.campaignMissionNotSaved,
        );
      }
    }
    _returnToMap();
  }

  void _restartFromMissionReport() {
    final game = _game;
    if (game == null) return;

    final isEndless = game.snapshot.isEndless;
    if (isEndless) {
      if (_missionSaveState != MissionSaveState.saved) {
        return;
      }
    } else if (_missionVictoryResult != null &&
        _missionSaveState != MissionSaveState.saved) {
      return;
    }

    _inspectedTowerId = null;
    _endlessSaveSequence = 0;
    _missionPriorResult = _committed.progress.resultFor(_missionStageId!);
    _missionVictoryResult = null;
    _missionScripReward = null;
    _missionSaveState = isEndless ? MissionSaveState.saved : null;
    if (isEndless) {
      _endlessPriorBest = _committed.progress.endlessBestFor(_missionStageId!);
    }
    // _missionStageId represents the currently running stage, not per-attempt
    // terminal state, so it stays valid across restart() of the same stage.
    // Clearing it broke loss → Retry → loss → Retry: a loss never calls
    // _handleStageWon (the only other re-setter besides _startStage), so the
    // second retry hit the `_missionStageId!` null check above.
    game.restart(
      campaignModifiers: _committedCampaignModifiers(),
      availableRunModules: RunModuleUnlocks.availableFor(_committed.progress),
    );
  }

  Future<void> _confirmResetCampaign() async {
    // Single-flight: a second reset while one is already in flight is ignored.
    if (_isResetting) {
      return;
    }

    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (context) {
        final uiTheme = OrionUiTheme.of(context);
        return Dialog(
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: OrionSurface(
              key: const ValueKey('reset-campaign-dialog'),
              role: OrionSurfaceRole.sheet,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: uiTheme.dangerRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OrionTitle(
                          context.l10n.settingsResetCampaign,
                          color: uiTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Flexible + scrollable, not a bare Text: at large text
                  // scales the warning outgrows the dialog (320x568 at 4x
                  // reported RenderFlex overflow) and pushed the actions
                  // off-screen. Scrolling keeps the whole warning readable
                  // with Cancel/Reset always visible; at normal scales the
                  // text fits and nothing scrolls.
                  Flexible(
                    child: SingleChildScrollView(
                      child: OrionText.prose(
                        context.l10n.resetCampaignWarning,
                        color: uiTheme.textMuted,
                        size: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Wrap, not a fixed Row: at large text scales two
                  // TextButtons outgrow the dialog width (Reset's hit target
                  // landed off-screen at 320x568 with 4x text). Wrapping
                  // keeps both actions inside the dialog; at 1x they still
                  // fit on one end-aligned line, unchanged.
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(context.l10n.commonCancel),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: uiTheme.dangerRed,
                        ),
                        onPressed: () => Navigator.of(context).pop(true),
                        child: Text(context.l10n.resetCampaignConfirm),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (shouldReset != true) {
      return;
    }

    _isResetting = true;
    if (mounted) {
      setState(() {});
    }

    final store = _store;
    if (store == null) {
      _isResetting = false;
      if (!mounted) {
        return;
      }

      setState(() {
        _setActiveDestinationFeedback(
          _notice(_NoticeKind.other, (l10n) => l10n.campaignResetFailed),
        );
      });
      return;
    }

    // Serialize the reset with the save queue: wait for all pending saves to
    // drain, then perform exactly one reset as the next queued operation.
    // No save can interleave because stage launches are disabled while
    // _isResetting is true. Generation bumps monotonically
    // inside the queue (never rolled back) so any save that somehow queues
    // during the drain sees the mismatch and skips its write — and a failed
    // reset leaves the bumped generation in place harmlessly, since all
    // pre-reset saves already completed during the drain (round-3 review P1).
    final resetTask = _saveQueue.then((_) async {
      _progressGeneration++;
      await store.reset();
    });
    _saveQueue = resetTask.catchError((_) {});

    try {
      await resetTask;
      if (!mounted) {
        return;
      }

      setState(() {
        _committed = CampaignSave.empty;
        // A revealed batch belongs to the profile that committed it — the
        // wipe invalidates those recruits, so the result must not linger
        // against the reset wallet.
        _flareResult = null;
        _missionScripReward = null;
        _listenToGame(null);
        if (_activeView == _ShellView.stage) {
          _activeView = _ShellView.worldMap;
          _openMember = null;
        }
        _mapFeedback = null;
        _shellFeedback = null;
        _setActiveDestinationFeedback(
          _notice(_NoticeKind.other, (l10n) => l10n.campaignResetDone),
        );
        _pendingSaves = 0;
        _isSavingProgress = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      // Generation stays bumped (monotonic). All pre-reset saves completed
      // during the drain, so no save is skipped. New saves capture the new
      // generation and persist normally.
      setState(() {
        _setActiveDestinationFeedback(
          _notice(_NoticeKind.other, (l10n) => l10n.campaignResetFailed),
        );
      });
    } finally {
      _isResetting = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _setSavingProgress(bool value) {
    if (_isSavingProgress == value) {
      return;
    }
    _isSavingProgress = value;
    if (mounted) {
      setState(() {});
    }
  }

  void _decrementPendingSaves() {
    _pendingSaves--;
    if (_pendingSaves <= 0) {
      _pendingSaves = 0;
      _setSavingProgress(false);
    }
  }

  /// Routes Settings/reset/save-failure feedback to the breadcrumb the
  /// active view actually shows: the menu-shell destinations share the
  /// shell line, while title, Map and stage keep their existing paths.
  /// Exhaustive on [_ShellView] so a new destination can never silently
  /// fall back to the hidden map breadcrumb — the old `camp || codex`
  /// branch did exactly that to Flare errors.
  void _setActiveDestinationFeedback(_Notice message) {
    switch (_activeView) {
      case _ShellView.camp || _ShellView.codex || _ShellView.flare:
        _shellFeedback = message;
      case _ShellView.title || _ShellView.worldMap || _ShellView.stage:
        _mapFeedback = message;
    }
  }

  _Notice _persistenceFailure() =>
      _notice(_NoticeKind.saveFailed, (l10n) => l10n.campaignSaveFailed);

  _Notice _feedbackSaveFailure() => _notice(
    _NoticeKind.feedbackSaveFailed,
    (l10n) => l10n.campaignFeedbackSaveFailed,
  );

  void _setPersistenceFailureFeedback() =>
      _setActiveDestinationFeedback(_persistenceFailure());

  void _showCampaignPersistenceFailure() {
    final message = _persistenceFailure();
    final game = _game;
    setState(() {
      _mapFeedback = message; // always; preserves HPA-94 breadcrumb behavior
    });
    if (_activeView == _ShellView.stage && game != null) {
      game.overrideFeedback(message.text(_l10n), tone: FeedbackTone.danger);
    }
  }
}

/// Board pan/pinch + hold-to-inspect detector. Owns the hold recognizer
/// per mount: RawGestureDetector disposes the recognizers it creates on
/// unmount, so the instance must be created fresh for each mounted
/// detector (a page-held instance reused after leaving battle would be
/// disposed, with stale pointer state). The semantics delegate drives
/// this same per-mount instance, so the accessibility long-press action
/// invokes the same callback the screen gesture uses (the default
/// delegate only finds the stock recognizer by exact type).
class _BoardGestureDetector extends StatefulWidget {
  const _BoardGestureDetector({
    required this.child,
    required this.secondPointerDown,
    required this.onScaleStart,
    required this.onScaleUpdate,
    required this.onScaleEnd,
    required this.onLongPressStart,
  });

  final Widget child;

  /// Whether a second board pointer is currently down (page-tracked).
  /// The hold recognizer consults it at its deadline: after the first
  /// finger moves past the long-press slop this recognizer stops
  /// tracking it, so a second finger otherwise gets a fresh timer of
  /// its own and can steal a slow pinch from the scale recognizer.
  final bool Function() secondPointerDown;
  final ValueChanged<ScaleStartDetails> onScaleStart;
  final ValueChanged<ScaleUpdateDetails> onScaleUpdate;
  final ValueChanged<ScaleEndDetails> onScaleEnd;
  final ValueChanged<LongPressStartDetails> onLongPressStart;

  @override
  State<_BoardGestureDetector> createState() => _BoardGestureDetectorState();
}

class _BoardGestureDetectorState extends State<_BoardGestureDetector> {
  late final _BoardHoldLongPressRecognizer _holdRecognizer =
      _BoardHoldLongPressRecognizer();
  late final SemanticsGestureDelegate _semanticsDelegate =
      _BoardSemanticsDelegate(_holdRecognizer);

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      semantics: _semanticsDelegate,
      gestures: {
        ScaleGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<ScaleGestureRecognizer>(
              () => ScaleGestureRecognizer(),
              (instance) {
                instance
                  ..onStart = widget.onScaleStart
                  ..onUpdate = widget.onScaleUpdate
                  ..onEnd = widget.onScaleEnd;
              },
            ),
        _BoardHoldLongPressRecognizer:
            GestureRecognizerFactoryWithHandlers<_BoardHoldLongPressRecognizer>(
              () => _holdRecognizer,
              (instance) {
                instance.onLongPressStart = widget.onLongPressStart;
                instance.secondPointerDown = widget.secondPointerDown;
              },
            ),
      },
      child: widget.child,
    );
  }
}

/// Hold-to-inspect long-press that yields to a pinch: when a second finger
/// joins before the long-press deadline, this recognizer rejects itself in
/// every arena so the scale recognizer can own the gesture no matter how
/// slowly the fingers spread. One-finger hold timing is unchanged (the
/// stock deadline still applies), and a hold that already fired before the
/// second finger lands keeps its existing behavior.
class _BoardHoldLongPressRecognizer extends LongPressGestureRecognizer {
  int? _primaryPointer;

  /// Page-tracked "second board pointer down" probe, wired per mount by
  /// [_BoardGestureDetectorState]. Defaults to false (single-pointer
  /// hold timing unchanged).
  bool Function() secondPointerDown = () => false;

  @override
  void didExceedDeadline() {
    // Second finger down at the deadline: this is a camera attempt, not
    // a hold. Rejecting here (instead of merely skipping the callback)
    // leaves the arena to the scale recognizer, so a slow pinch still
    // zooms after the deadline passes.
    if (secondPointerDown()) {
      resolve(GestureDisposition.rejected);
      return;
    }
    super.didExceedDeadline();
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_primaryPointer != null) {
      // Second finger: yield this gesture to the scale recognizer. Keep
      // routing the extra pointer only so its release is observed and the
      // next gesture starts clean; its events never reach the long-press
      // state machine.
      resolve(GestureDisposition.rejected);
      startTrackingPointer(event.pointer, event.transform);
      return;
    }
    _primaryPointer = event.pointer;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer == _primaryPointer &&
        (event is PointerUpEvent || event is PointerCancelEvent)) {
      _primaryPointer = null;
    }
    // Forward everything: the superclass ignores non-primary pointers
    // except for route cleanup, which must run for the yielded pointer
    // too or this recognizer never returns to its ready state.
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    // The superclass can stop tracking the primary pointer before its
    // release (movement past the long-press slop), so the up/cancel above
    // may never arrive. Tracking has ended either way: forget the pointer
    // so the next gesture's first finger is not mistaken for a second one.
    _primaryPointer = null;
    super.didStopTrackingLastPointer(pointer);
  }
}

/// Restores the board's accessibility long-press action, which the default
/// semantics delegate only wires to a recognizer registered under the exact
/// `LongPressGestureRecognizer` type. Mirrors the default delegate's
/// center-point invocation, but drives [_BoardHoldLongPressRecognizer].
class _BoardSemanticsDelegate extends SemanticsGestureDelegate {
  _BoardSemanticsDelegate(this._recognizer);

  final _BoardHoldLongPressRecognizer _recognizer;

  @override
  void assignSemantics(RenderSemanticsGestureHandler renderObject) {
    final recognizer = _recognizer;
    renderObject
      ..onTap = null
      ..onHorizontalDragUpdate = null
      ..onVerticalDragUpdate = null
      ..onLongPress = recognizer.onLongPressStart == null
          ? null
          : () {
              final size = (renderObject as RenderBox).size;
              final localCenter = Offset(size.width / 2, size.height / 2);
              final globalCenter = renderObject.localToGlobal(localCenter);
              recognizer.onLongPressDown?.call(
                LongPressDownDetails(
                  localPosition: localCenter,
                  globalPosition: globalCenter,
                ),
              );
              recognizer.onLongPressStart?.call(
                LongPressStartDetails(
                  localPosition: localCenter,
                  globalPosition: globalCenter,
                ),
              );
              recognizer.onLongPress?.call();
              recognizer.onLongPressEnd?.call(
                LongPressEndDetails(
                  localPosition: localCenter,
                  globalPosition: globalCenter,
                ),
              );
              recognizer.onLongPressUp?.call();
            };
  }
}
