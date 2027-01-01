import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart'
    show compute, debugPrint, visibleForTesting;

import '../assets/game_sprite_sheet.dart';
import 'board_passes.dart';

/// The two ends of the route, with how their sheet art stands on the board.
enum BoardEndpoint {
  /// The Frostbitten gate. Anyone coming out of it stands in front.
  gate(
    sprite: GameSprite.spawnGate,
    drawnWidth: 1.75,
    artWidthShare: 0.917,
    feetShare: 0.79,
    feetDrop: 0.12,
    depthOffset: -0.5,
    footShadow: Size.zero,
    fallbackColor: Color(0xFF58C4F6),
    haloColor: Color(0xE646E6FF),
    glowColor: Color(0xFF46E6FF),
    haloSigma: 12,
    glowRadius: 2.3,
  ),

  /// The Orion Hearth. Anyone who reaches it is behind it.
  hearth(
    sprite: GameSprite.baseReactor,
    drawnWidth: 1.12,
    artWidthShare: 0.495,
    feetShare: 0.804,
    feetDrop: 0.42,
    depthOffset: 0.5,
    footShadow: Size(1, 1),
    fallbackColor: Color(0xFFFFD166),
    haloColor: Color(0xF2FFC857),
    glowColor: Color(0xFFFF8A3D),
    haloSigma: 16,
    glowRadius: 3.6,
  );

  const BoardEndpoint({
    required this.sprite,
    required this.drawnWidth,
    required this.artWidthShare,
    required this.feetShare,
    required this.feetDrop,
    required this.depthOffset,
    required this.footShadow,
    required this.fallbackColor,
    required this.haloColor,
    required this.glowColor,
    required this.haloSigma,
    required this.glowRadius,
  });

  final GameSprite sprite;

  /// Width of the visible art, in cells.
  final double drawnWidth;

  /// The visible art's width and bottom edge, as shares of its sheet cell.
  final double artWidthShare;
  final double feetShare;

  /// How far below the cell's centre the art's feet are drawn, in cells.
  final double feetDrop;

  /// Where it sorts among the characters, in cells from its cell's centre.
  final double depthOffset;

  /// Flat size of the shadow at its feet, in cells. The gate's art has its
  /// own snowy base and needs none.
  final Size footShadow;
  final Color fallbackColor;
  final Color haloColor;

  /// Colour of the additive glow laid on the ground (orange at the Hearth,
  /// cyan at the gate), separate from the upright art's [haloColor].
  final Color glowColor;

  /// Halo blur on the design kit's 46.75-unit cell.
  final double haloSigma;

  /// Radius of the glow it lays on the ground, in cells.
  final double glowRadius;
}

/// The gate or the Hearth, standing on the centre of its lane cell.
class BoardEndpointComponent extends PositionComponent
    with BoardDrawing, StandingArt {
  BoardEndpointComponent({
    required this.endpoint,
    required this.cellSize,
    this.spriteSheet,
    super.position,
    super.priority,
  });

  final BoardEndpoint endpoint;
  final double cellSize;
  final GameSpriteSheet? spriteSheet;

  /// Unscaled real seconds the battle has run without pause, for the Hearth's
  /// flicker. The game writes it before drawing.
  double ambientTime = 0;

  /// Holds the Hearth's glow at its normal radius when the device asks for
  /// reduced motion.
  bool reduceMotion = false;

  static const double _kitCellSize = 46.75;

  late final Paint _fallbackPaint = Paint()..color = endpoint.fallbackColor;
  final Paint _footShadowPaint = Paint()..color = footShadowColor;
  final Paint _glowPaint = Paint()
    ..blendMode = BlendMode.plus
    ..isAntiAlias = true;

  /// The Hearth's radius flicker: a pure ±5% function of ambient time.
  static double glowFlicker(double ambientTime) =>
      1 +
      0.05 *
          (0.7 * math.sin(ambientTime * 3.1) +
              0.3 * math.sin(ambientTime * 7.3 + 1.1));

  /// Current ground glow radius in board units, with the Hearth's flicker
  /// applied unless reduced motion is on.
  @visibleForTesting
  double get glowRadius {
    final flicker = endpoint == BoardEndpoint.hearth && !reduceMotion
        ? glowFlicker(ambientTime)
        : 1.0;
    return endpoint.glowRadius * cellSize * flicker;
  }

  @override
  double get depth => position.y + endpoint.depthOffset * cellSize;

  /// The square sheet cell as it is drawn, relative to the cell's centre.
  @visibleForTesting
  Rect get artRect {
    final side = cellSize * endpoint.drawnWidth / endpoint.artWidthShare;
    final feet = cellSize * endpoint.feetDrop;
    return Rect.fromLTWH(
      -side / 2,
      feet - side * endpoint.feetShare,
      side,
      side,
    );
  }

  @override
  void renderGroundLight(Canvas canvas) {
    final radius = glowRadius;
    if (radius <= 0) return;
    final color = endpoint.glowColor;
    _glowPaint.shader = Gradient.radial(
      Offset.zero,
      radius,
      [
        color.withValues(alpha: 0.6),
        color.withValues(alpha: 0.25),
        color.withValues(alpha: 0),
      ],
      const [0, 0.55, 1],
    );
    canvas.drawCircle(Offset.zero, radius, _glowPaint);
  }

  @override
  void renderLaneMarks(Canvas canvas) {
    if (endpoint.footShadow.isEmpty) return;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cellSize * 0.06, 0),
        width: endpoint.footShadow.width * cellSize,
        height: endpoint.footShadow.height * cellSize,
      ),
      _footShadowPaint,
    );
  }

  @override
  void renderUpright(Canvas canvas) {
    final sprite = _resolveSprite();
    if (sprite == null) {
      final radius = cellSize * endpoint.drawnWidth / 2;
      canvas.drawCircle(
        Offset(0, cellSize * endpoint.feetDrop - radius),
        radius,
        _fallbackPaint,
      );
      return;
    }
    final halo = _halo;
    if (halo == null) {
      unawaited(_bakeHalo());
    } else {
      canvas.drawImage(halo.$1, halo.$2, Paint());
    }
    sprite.renderRect(canvas, artRect);
  }

  int _spriteFailures = 0;

  /// Null without a sheet, or while its lookup fails; two failures end it.
  Sprite? _resolveSprite() {
    final sheet = spriteSheet;
    if (sheet == null || _spriteFailures >= 2) return null;
    try {
      return sheet.sprite(endpoint.sprite);
    } catch (error, stack) {
      _spriteFailures += 1;
      _report('render attempt $_spriteFailures', error, stack);
      return null;
    }
  }

  (Image, Offset)? _halo;
  Future<void>? _haloBake;
  bool _removed = false;
  int _haloEpoch = 0;

  @override
  void onMount() {
    super.onMount();
    _removed = false;
    // Baking acquires a GPU image disposed in onRemove, which Flame only
    // calls for mounted components.
    unawaited(_bakeHalo());
  }

  @visibleForTesting
  Future<void> ensureHalo() => _bakeHalo();

  @visibleForTesting
  bool get hasHalo => _halo != null;

  Future<void> _bakeHalo() {
    if (_removed) return Future.value();
    return _haloBake ??= _bakeHaloAsync(_haloEpoch);
  }

  bool _isStale(int epoch) => _removed || epoch != _haloEpoch;

  Future<void> _bakeHaloAsync(int epoch) async {
    final sheet = spriteSheet;
    if (sheet == null) return;
    for (var attempt = 1; attempt <= 2 && !_isStale(epoch); attempt++) {
      try {
        final halo = await _rasterizeHalo(sheet.sprite(endpoint.sprite), epoch);
        if (_isStale(epoch)) {
          halo?.$1.dispose();
        } else {
          _halo = halo;
        }
        return;
      } catch (error, stack) {
        _report('halo attempt $attempt', error, stack);
      }
    }
  }

  void _report(String operation, Object error, StackTrace stack) {
    debugPrint('${endpoint.name} $operation failed: $error');
    developer.log(
      '${endpoint.name} $operation failed',
      name: 'orion.board_endpoint',
      error: error,
      stackTrace: stack,
    );
  }

  Future<(Image, Offset)?> _rasterizeHalo(Sprite sprite, int epoch) async {
    final rect = artRect;
    final color = endpoint.haloColor;
    final sigma = endpoint.haloSigma * cellSize / _kitCellSize;
    final rawBounds = rect.inflate(sigma * 3 + 1);
    final bounds = Rect.fromLTRB(
      rawBounds.left.floorToDouble(),
      rawBounds.top.floorToDouble(),
      rawBounds.right.ceilToDouble(),
      rawBounds.bottom.ceilToDouble(),
    );
    final width = bounds.width.toInt();
    final height = bounds.height.toInt();
    if (width <= 0 || height <= 0 || sigma <= 0) return null;

    final recorder = PictureRecorder();
    Picture? picture;
    late Image silhouette;
    try {
      final offscreen = Canvas(recorder, Offset.zero & bounds.size)
        ..translate(-bounds.left, -bounds.top);
      offscreen.drawImageRect(
        sprite.image,
        sprite.src,
        rect,
        Paint()..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
      );
      picture = recorder.endRecording();
      silhouette = picture.toImageSync(width, height);
    } finally {
      (picture ?? (recorder.isRecording ? recorder.endRecording() : null))
          ?.dispose();
    }

    ByteData? pixels;
    try {
      pixels = await silhouette.toByteData(format: ImageByteFormat.rawRgba);
    } finally {
      silhouette.dispose();
    }
    if (_isStale(epoch)) return null;
    if (pixels == null) {
      throw StateError('Halo readback returned null');
    }

    final rgba = Uint8List.sublistView(pixels);
    final red = (color.r * 255).round();
    final green = (color.g * 255).round();
    final blue = (color.b * 255).round();
    final blurred = await compute(_blurAlphaPixels, (
      rgba,
      width,
      height,
      sigma,
      red,
      green,
      blue,
    ));
    if (_isStale(epoch)) return null;

    final image = await _decodeRgbaImage(blurred, width, height);
    if (_isStale(epoch)) {
      image.dispose();
      return null;
    }
    return (image, bounds.topLeft);
  }

  static Future<Image> _decodeRgbaImage(
    Uint8List pixels,
    int width,
    int height,
  ) {
    final completer = Completer<Image>();
    decodeImageFromPixels(
      pixels,
      width,
      height,
      PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  static Uint8List _blurAlphaPixels(
    (Uint8List, int, int, double, int, int, int) message,
  ) {
    final (pixels, width, height, sigma, red, green, blue) = message;
    final radius = math.max(1, (sigma * 3).ceil());
    final kernel = Float64List(radius * 2 + 1);
    var kernelSum = 0.0;
    for (var i = -radius; i <= radius; i += 1) {
      final weight = math.exp(-0.5 * (i / sigma) * (i / sigma));
      kernel[i + radius] = weight;
      kernelSum += weight;
    }
    for (var i = 0; i < kernel.length; i += 1) {
      kernel[i] /= kernelSum;
    }

    final horizontal = Float64List(width * height);
    for (var y = 0; y < height; y += 1) {
      for (var x = 0; x < width; x += 1) {
        var acc = 0.0;
        for (var k = -radius; k <= radius; k += 1) {
          final xx = x + k;
          if (xx < 0 || xx >= width) continue;
          acc += kernel[k + radius] * pixels[(y * width + xx) * 4 + 3];
        }
        horizontal[y * width + x] = acc;
      }
    }

    final blurred = Uint8List(width * height * 4);
    for (var y = 0; y < height; y += 1) {
      for (var x = 0; x < width; x += 1) {
        var acc = 0.0;
        for (var k = -radius; k <= radius; k += 1) {
          final yy = y + k;
          if (yy < 0 || yy >= height) continue;
          acc += kernel[k + radius] * horizontal[yy * width + x];
        }
        final alpha = acc.round().clamp(0, 255);
        final index = (y * width + x) * 4;
        blurred[index] = red * alpha ~/ 255;
        blurred[index + 1] = green * alpha ~/ 255;
        blurred[index + 2] = blue * alpha ~/ 255;
        blurred[index + 3] = alpha;
      }
    }
    return blurred;
  }

  @override
  void onRemove() {
    _removed = true;
    _haloEpoch += 1;
    _haloBake = null;
    _halo?.$1.dispose();
    _halo = null;
    super.onRemove();
  }
}
