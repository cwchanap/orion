import 'dart:async';
import 'dart:math' as math;

import 'package:flame/widgets.dart';
// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemMouseCursors;

import '../l10n/character_text.dart';
import '../l10n/l10n.dart';
import '../models/game_models.dart';
import '../rules/attack_animation.dart';
import 'orion_atlas_sprite.dart';
import 'orion_ui_theme.dart';

/// Delay from mount (or a grid load) to the first attack frame.
const Duration _entryDelay = Duration(milliseconds: 420);

/// Delay from the last attack frame back to the next attack.
const Duration _loopDelay = Duration(milliseconds: 2900);

/// One displayed attack frame derived from HPA-1172's [attackFrameSeconds].
final Duration _frameDuration = Duration(
  microseconds: (attackFrameSeconds * Duration.microsecondsPerSecond).round(),
);

const _activateShortcuts = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
};

/// Shared animated character stage for Camp and Codex (HPA-1000).
///
/// Shows the winter clearing backdrop, an accent ring, the member's chibi
/// rest pose and their 16-frame attack grid on a looping timeline:
/// 420 ms after the grid resolves the attack plays F1-F16 at
/// [attackFrameSeconds] per frame, then rests for 2 900 ms. The controls are
/// tap-to-replay on the sprite, pause/play, and optional previous/next
/// callbacks. The widget reads no game state and emits no audio.
class CharacterPreview extends StatefulWidget {
  const CharacterPreview({
    super.key,
    required this.character,
    required this.accent,
    this.onPrevious,
    this.onNext,
    this.initialPaused,
    this.onPausedChanged,
  });

  final Character character;
  final Color accent;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  /// Seeds the initial paused state from a host-owned explicit choice; null
  /// falls back to the OS reduced-motion preference.
  final bool? initialPaused;

  /// Reports explicit Pause/Play toggles, not the reduced-motion default.
  final ValueChanged<bool>? onPausedChanged;

  /// Stage height for the current viewport: `(0.54 * H - 117).clamp(170, 340)`.
  ///
  /// The Codex reveal band uses this same number.
  static double stageHeight(BuildContext context) {
    final viewportHeight = MediaQuery.sizeOf(context).height;
    return (0.54 * viewportHeight - 117).clamp(170.0, 340.0).toDouble();
  }

  @override
  State<CharacterPreview> createState() => _CharacterPreviewState();
}

class _CharacterPreviewState extends State<CharacterPreview>
    with SingleTickerProviderStateMixin {
  bool _paused = false;
  int? _frame;
  bool _playOnLoad = false;
  late final Ticker _ticker;
  Timer? _timer;
  List<Sprite>? _frames;
  int _loadGeneration = 0;
  bool _started = false;
  bool _replayFocused = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_handleTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _paused = widget.initialPaused ?? MediaQuery.disableAnimationsOf(context);
    _startLoad();
  }

  @override
  void didUpdateWidget(covariant CharacterPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.character == widget.character) return;
    _stopAndInvalidate();
    _frames = null;
    _frame = null;
    _startLoad();
  }

  @override
  void dispose() {
    _stopAndInvalidate();
    _ticker.dispose();
    super.dispose();
  }

  /// Cancels playback, clears a queued replay and invalidates in-flight loads.
  void _stopAndInvalidate() {
    _timer?.cancel();
    _timer = null;
    _ticker.stop();
    _playOnLoad = false;
    _loadGeneration++;
  }

  void _startLoad() {
    final generation = _loadGeneration;
    final character = widget.character;
    unawaited(_loadFrames(character, generation));
  }

  Future<void> _loadFrames(Character character, int generation) async {
    final List<Sprite> frames;
    try {
      // ponytail: grids stay in Flame.images for the process lifetime (~4 MiB
      // per browsed grid, up to ~48 MiB for 12). If that ceiling bites, decode
      // through Flutter's bounded ImageCache (ResizeImage) and draw cells with
      // drawImageRect.
      final grid = await OrionArt.characterAttack(character).sprite;
      frames = OrionArt.sliceAttackFrames(grid);
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      _playOnLoad = false;
      return;
    }
    if (!mounted || generation != _loadGeneration) return;
    _frames = frames;
    if (_playOnLoad) {
      _playOnLoad = false;
      _startAttack();
    } else if (!_paused) {
      _scheduleTimer(_entryDelay);
    }
  }

  void _scheduleTimer(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, _startAttack);
  }

  void _startAttack() {
    _timer?.cancel();
    _timer = null;
    _ticker.stop();
    setState(() => _frame = 0);
    _ticker.start();
  }

  void _handleTick(Duration elapsed) {
    final frames = _frames;
    final index = elapsed.inMicroseconds ~/ _frameDuration.inMicroseconds;
    if (frames == null || index >= frames.length) {
      _ticker.stop();
      if (_frame != null) setState(() => _frame = null);
      if (!_paused) {
        _scheduleTimer(_loopDelay);
      }
      return;
    }
    if (index != _frame) {
      setState(() => _frame = index);
    }
  }

  void _handleReplay() {
    if (_frames == null) {
      _playOnLoad = true;
      return;
    }
    _startAttack();
  }

  void _togglePlayback() {
    if (_paused) {
      setState(() => _paused = false);
      widget.onPausedChanged?.call(false);
      if (_frames == null) {
        _playOnLoad = true;
      } else {
        _startAttack();
      }
      return;
    }
    _timer?.cancel();
    _timer = null;
    _ticker.stop();
    _playOnLoad = false;
    setState(() {
      _paused = true;
      _frame = null;
    });
    widget.onPausedChanged?.call(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final character = widget.character;
    final accent = widget.accent;
    final frame = _frame;
    final frames = _frames;
    final replayLabel = l10n.characterPreviewReplay(
      character.displayName(l10n),
    );
    final pauseLabel = _paused
        ? l10n.characterPreviewPlay
        : l10n.characterPreviewPause;

    return SizedBox(
      key: const ValueKey('character-preview'),
      height: CharacterPreview.stageHeight(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            final side = math.max(
              0.0,
              math.min(
                math.min(0.81 * width, 0.85 * height),
                math.min(320.0, 0.94 * width - 96),
              ),
            );
            final square = Size.square(side);
            final squareLeft = (width - side) / 2;
            final squareTop = height * 0.89 - side;
            final ringWidth = math.min(0.55 * width, 0.69 * height);
            final ringHeight = 0.10 * height;
            final ringLeft = (width - ringWidth) / 2;
            final ringTop = height * 0.94 - ringHeight;

            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: OrionAtlasSprite(
                        art: OrionArt.scene(OrionSceneArt.winterClearing),
                        size: OrionArt.winterClearingSize,
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: orionCharacterPreviewScrim,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: ringLeft - 8,
                  top: ringTop - 8,
                  width: ringWidth + 16,
                  height: ringHeight + 16,
                  child: IgnorePointer(
                    child: CustomPaint(painter: _PreviewRingPainter(accent)),
                  ),
                ),
                Positioned(
                  left: squareLeft,
                  top: squareTop,
                  width: side,
                  height: side,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: replayLabel,
                    onTap: _handleReplay,
                    child: FocusableActionDetector(
                      mouseCursor: SystemMouseCursors.click,
                      shortcuts: _activateShortcuts,
                      actions: {
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            _handleReplay();
                            return null;
                          },
                        ),
                      },
                      onFocusChange: (focused) =>
                          setState(() => _replayFocused = focused),
                      child: ExcludeSemantics(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _handleReplay,
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              border: _replayFocused
                                  ? Border.all(
                                      color: orionCharacterPreviewRingCream,
                                      width: 2,
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Positioned.fill(
                                  child: KeyedSubtree(
                                    key: ValueKey(character),
                                    child: Visibility(
                                      visible: _frame == null,
                                      maintainState: true,
                                      child: OrionAtlasSprite(
                                        key: const ValueKey('preview-rest'),
                                        art: OrionArt.characterChibi(character),
                                        size: square,
                                      ),
                                    ),
                                  ),
                                ),
                                if (frame != null &&
                                    frames != null &&
                                    frame < frames.length)
                                  Positioned.fill(
                                    child: _AttackFrame(
                                      key: ValueKey(
                                        'preview-frame-${frame + 1}',
                                      ),
                                      sprite: frames[frame],
                                      size: square,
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
                if (widget.onPrevious != null)
                  Positioned(
                    left: width * 0.03,
                    top: height * 0.44,
                    width: 44,
                    height: 44,
                    child: _PreviewButton(
                      label: l10n.characterPreviewPrevious,
                      icon: Icons.chevron_left_rounded,
                      onPressed: widget.onPrevious!,
                    ),
                  ),
                if (widget.onNext != null)
                  Positioned(
                    right: width * 0.03,
                    top: height * 0.44,
                    width: 44,
                    height: 44,
                    child: _PreviewButton(
                      label: l10n.characterPreviewNext,
                      icon: Icons.chevron_right_rounded,
                      onPressed: widget.onNext!,
                    ),
                  ),
                Positioned(
                  right: width * 0.03,
                  bottom: height * 0.04,
                  width: 44,
                  height: 44,
                  child: _PreviewButton(
                    label: pauseLabel,
                    icon: _paused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    onPressed: _togglePlayback,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Accent-glowing ellipse under the character: a radial accent fill, inner
/// and outer accent glow, a 2 px cream border and a 1 px outer accent ellipse.
class _PreviewRingPainter extends CustomPainter {
  const _PreviewRingPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(8);
    canvas.drawOval(
      ring,
      Paint()
        ..color = accent.withValues(alpha: .40)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawOval(
      ring.deflate(1),
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: .32),
            accent.withValues(alpha: .08),
            accent.withValues(alpha: 0),
          ],
          stops: const [0, .62, 1],
        ).createShader(ring.deflate(1)),
    );
    canvas.drawOval(
      ring.deflate(2),
      Paint()
        ..color = accent.withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawOval(
      ring.deflate(2),
      Paint()
        ..color = orionCharacterPreviewRingCream
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawOval(
      ring.inflate(2),
      Paint()
        ..color = accent.withValues(alpha: .9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_PreviewRingPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

/// 44 px circular translucent control with a tooltip, a single button
/// semantics node labelled [label], and keyboard focus/activation.
class _PreviewButton extends StatefulWidget {
  const _PreviewButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  State<_PreviewButton> createState() => _PreviewButtonState();
}

class _PreviewButtonState extends State<_PreviewButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      onTap: widget.onPressed,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        shortcuts: _activateShortcuts,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: ExcludeSemantics(
          child: Tooltip(
            message: widget.label,
            excludeFromSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPressed,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: orionCharacterPreviewControlFill.withValues(
                    alpha: .66,
                  ),
                  border: Border.all(
                    color: _focused
                        ? orionCharacterPreviewRingCream
                        : orionCharacterPreviewControlBorder.withValues(
                            alpha: .59,
                          ),
                    width: _focused ? 2 : 1,
                  ),
                ),
                child: Center(
                  child: Icon(
                    widget.icon,
                    size: 22,
                    color: orionCharacterPreviewControlBorder,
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

/// One attack cell painted synchronously on its first build.
///
/// Flame 1.38's `SpriteWidget` resolves its sprite through an async
/// initializer on mount, so a freshly keyed `SpriteWidget` paints an empty box
/// for a frame. Since the rest layer is hidden during an attack, that blank
/// frame would show on every pose transition. Painting the resolved cell
/// directly with `Sprite.renderRect` keeps the same contain-fit geometry and
/// `FilterQuality.medium` paint without the async hop.
class _AttackFrame extends StatelessWidget {
  const _AttackFrame({super.key, required this.sprite, required this.size});

  final Sprite sprite;
  final Size size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: size,
      child: CustomPaint(
        size: Size(sprite.src.width, sprite.src.height),
        painter: _PreviewFramePainter(sprite),
      ),
    );
  }
}

class _PreviewFramePainter extends CustomPainter {
  _PreviewFramePainter(this.sprite);

  final Sprite sprite;
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    final src = sprite.src;
    final scale = math.min(size.width / src.width, size.height / src.height);
    sprite.renderRect(
      canvas,
      Rect.fromLTWH(0, 0, src.width * scale, src.height * scale),
      overridePaint: _paint,
    );
  }

  @override
  bool shouldRepaint(_PreviewFramePainter oldDelegate) =>
      oldDelegate.sprite != sprite;
}
