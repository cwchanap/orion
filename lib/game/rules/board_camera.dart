import 'dart:math' as math;
import 'dart:ui';

/// Immutable battle-board camera: zoom relative to the fitted view plus a
/// pan offset (logical pixels) from the fitted center.
///
/// Pure value/geometry only — no Flame, simulation, or persisted state.
/// At zoom 1 with zero pan the derived transform is exactly the previous
/// fitted transform; empty geometry resolves to the identity transform.
class BoardCamera {
  static const double minZoom = 1.0;
  static const double maxZoom = 2.5;

  static const BoardCamera identity = BoardCamera._(
    zoom: minZoom,
    pan: Offset.zero,
  );

  final double zoom;
  final Offset pan;

  const BoardCamera._({required this.zoom, required this.pan});

  /// Normalizes zoom into [minZoom, maxZoom] and zeroes pan at fit.
  factory BoardCamera({double zoom = minZoom, Offset pan = Offset.zero}) {
    final normalizedZoom = zoom.isNaN
        ? minZoom
        : zoom.clamp(minZoom, maxZoom).toDouble();
    final normalizedPan =
        normalizedZoom == minZoom || !pan.dx.isFinite || !pan.dy.isFinite
        ? Offset.zero
        : pan;
    return BoardCamera._(zoom: normalizedZoom, pan: normalizedPan);
  }

  bool get isFitted => zoom == minZoom;

  BoardCamera reset() => identity;

  /// Derives the effective board transform for [board] inside [viewport].
  BoardCameraTransform resolve({required Rect board, required Rect viewport}) {
    if (!_isValidGeometry(board, viewport)) {
      return BoardCameraTransform._(
        boardRect: board,
        viewportRect: viewport,
        zoom: zoom,
        pan: pan,
        fitScale: 1,
        scale: 1,
        translation: Offset.zero,
        isValid: false,
      );
    }
    final fitScale = _fitScale(board, viewport);
    final scale = fitScale * zoom;
    // t = V.center + p - s * B.center; at fit (z=1, p=0) this is the
    // existing fitted translation.
    final translation = viewport.center + pan - board.center * scale;
    return BoardCameraTransform._(
      boardRect: board,
      viewportRect: viewport,
      zoom: zoom,
      pan: pan,
      fitScale: fitScale,
      scale: scale,
      translation: translation,
      isValid: true,
    );
  }

  /// Pans by [delta] screen pixels, clamped per axis (zero at fit).
  BoardCamera panBy(
    Offset delta, {
    required Rect board,
    required Rect viewport,
  }) {
    if (!_isValidGeometry(board, viewport) ||
        !delta.dx.isFinite ||
        !delta.dy.isFinite) {
      return this;
    }
    return BoardCamera._(
      zoom: zoom,
      pan: _clampPan(pan + delta, zoom, board, viewport),
    );
  }

  /// One incremental pinch/wheel step: zoom by [scaleFactor] (>= 0) and
  /// shift so the board point under [oldFocalPoint] lands on
  /// [newFocalPoint], then clamp. Callers pass per-event ratios/focal
  /// points; applying each event once gives cumulative gestures without
  /// doubling deltas. At a fixed scale this reduces to focal-delta panning.
  BoardCamera zoomAt({
    required Rect board,
    required Rect viewport,
    required Offset oldFocalPoint,
    required Offset newFocalPoint,
    required double scaleFactor,
  }) {
    if (!_isValidGeometry(board, viewport) ||
        !scaleFactor.isFinite ||
        scaleFactor <= 0 ||
        !oldFocalPoint.dx.isFinite ||
        !oldFocalPoint.dy.isFinite ||
        !newFocalPoint.dx.isFinite ||
        !newFocalPoint.dy.isFinite) {
      return this;
    }
    var targetZoom = (zoom * scaleFactor).clamp(minZoom, maxZoom).toDouble();
    // Snap a pinch-out stopping a hair above fit to exactly fit, so the
    // fitted view shows neither the Fit chip nor the zoom-only clip.
    // Zooming in must not snap: per-event ratios near 1 would otherwise
    // discard every small increment and stall a slow pinch/wheel zoom.
    if (scaleFactor < 1 && targetZoom < minZoom + 1e-3) targetZoom = minZoom;
    final boardPoint = resolve(
      board: board,
      viewport: viewport,
    ).canvasToBoard(oldFocalPoint);
    final targetScale = _fitScale(board, viewport) * targetZoom;
    // Solve p so boardPoint maps to newFocalPoint under targetZoom:
    // p = newFocal - s' * (b - B.center) - V.center. Clamp may break
    // focal lock at the edges.
    final targetPan =
        newFocalPoint -
        (boardPoint - board.center) * targetScale -
        viewport.center;
    return BoardCamera._(
      zoom: targetZoom,
      pan: _clampPan(targetPan, targetZoom, board, viewport),
    );
  }

  /// Re-clamps pan for new board/viewport geometry, retaining zoom.
  BoardCamera reclamp({required Rect board, required Rect viewport}) {
    if (!_isValidGeometry(board, viewport)) return this;
    return BoardCamera._(
      zoom: zoom,
      pan: _clampPan(pan, zoom, board, viewport),
    );
  }

  static bool _isValidGeometry(Rect board, Rect viewport) =>
      board.width > 0 &&
      board.height > 0 &&
      viewport.width > 0 &&
      viewport.height > 0 &&
      board.width.isFinite &&
      board.height.isFinite &&
      viewport.width.isFinite &&
      viewport.height.isFinite &&
      board.left.isFinite &&
      board.top.isFinite &&
      viewport.left.isFinite &&
      viewport.top.isFinite;

  static double _fitScale(Rect board, Rect viewport) => math.min(
    1,
    math.min(viewport.width / board.width, viewport.height / board.height),
  );

  static Offset _maxPanFor(double zoomValue, Rect board, Rect viewport) {
    final scale = _fitScale(board, viewport) * zoomValue;
    return Offset(
      math.max(0.0, (scale * board.width - viewport.width) / 2),
      math.max(0.0, (scale * board.height - viewport.height) / 2),
    );
  }

  static Offset _clampPan(
    Offset candidate,
    double zoomValue,
    Rect board,
    Rect viewport,
  ) {
    if (zoomValue == minZoom) return Offset.zero;
    final maxPan = _maxPanFor(zoomValue, board, viewport);
    return Offset(
      candidate.dx.clamp(-maxPan.dx, maxPan.dx).toDouble(),
      candidate.dy.clamp(-maxPan.dy, maxPan.dy).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BoardCamera && other.zoom == zoom && other.pan == pan;

  @override
  int get hashCode => Object.hash(zoom, pan);
}

/// Effective transform derived from a [BoardCamera] for one board/viewport
/// geometry pair. Board point `b` maps to canvas `scale * b + translation`.
class BoardCameraTransform {
  final Rect boardRect;
  final Rect viewportRect;
  final double zoom;
  final Offset pan;
  final double fitScale;
  final double scale;
  final Offset translation;
  final bool isValid;

  const BoardCameraTransform._({
    required this.boardRect,
    required this.viewportRect,
    required this.zoom,
    required this.pan,
    required this.fitScale,
    required this.scale,
    required this.translation,
    required this.isValid,
  });

  /// Per-axis pan bound in logical pixels; zero where the scaled board is
  /// smaller than the viewport (that axis stays centered, never overscrolls).
  Offset get maxPan {
    if (!isValid) return Offset.zero;
    final scaledWidth = scale * boardRect.width;
    final scaledHeight = scale * boardRect.height;
    return Offset(
      math.max(0.0, (scaledWidth - viewportRect.width) / 2),
      math.max(0.0, (scaledHeight - viewportRect.height) / 2),
    );
  }

  Offset boardToCanvas(Offset point) => point * scale + translation;

  Offset canvasToBoard(Offset point) => (point - translation) / scale;

  /// Fitted-relative background delta D: `z * (x - V.center) + V.center + p`.
  /// Composed with the fitted board mapping this equals [boardToCanvas], so
  /// ground and grid stay registered; identity when invalid or fitted.
  Offset backgroundToCanvas(Offset point) {
    if (!isValid) return point;
    return (point - viewportRect.center) * zoom + viewportRect.center + pan;
  }
}
