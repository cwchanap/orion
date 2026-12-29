import 'dart:math' as math;
import 'dart:ui';

import '../campaign/campaign_progress.dart';
import '../campaign/stage_definition.dart';

final class SectorRoute {
  const SectorRoute({
    required this.from,
    required this.to,
    required this.isOptional,
    required this.isActive,
    required this.medal,
  });

  final StageDefinition from;
  final StageDefinition to;
  final bool isOptional;
  final bool isActive;
  final StageMedal? medal;
}

/// One route node's geometry inside the map plot, in plot coordinates.
/// Every rect stays inside the plot: [SectorMapLayout] clamps the node
/// centre inward until the node disc, its selection glow and the bottom
/// badge all fit.
final class SectorMapNode {
  const SectorMapNode({
    required this.stage,
    required this.center,
    required this.diameter,
    required this.nodeRect,
    required this.glowRect,
    required this.badgeRect,
    required this.tapRect,
    required this.hitRect,
    required this.isLocked,
  });

  final StageDefinition stage;

  /// Centre of the node disc.
  final Offset center;

  /// Node disc diameter in plot pixels.
  final double diameter;

  /// Bounds of the node disc itself.
  final Rect nodeRect;

  /// Node disc plus the ordinary selection glow around it.
  final Rect glowRect;

  /// The status badge pinned to the node's bottom edge.
  final Rect badgeRect;

  /// Hit target: a square of at least 48x48 centred on [center]. Tap rects
  /// of different nodes never overlap.
  final Rect tapRect;

  /// The node's real tap area: [tapRect] grown to include [badgeRect]. The
  /// badge's lower half hangs below the tap square, so taps there must
  /// still select the node; hit rects of different nodes never overlap
  /// either at the sizes [SectorMapLayout] is tested for.
  final Rect hitRect;

  /// Whether the stage is locked for [SectorMapLayout]'s progress; locked
  /// nodes render smaller and dimmed.
  final bool isLocked;
}

/// Pure geometry for the route map plot: where each stage's node sits and
/// how big it is for a given plot [size]. The plot never scrolls
/// horizontally — every rect the view can draw is inside the plot bounds.
final class SectorMapLayout {
  SectorMapLayout._(this.size, this.nodesById);

  /// Playable node diameter: 14% of plot height, clamped to 48–72.
  static const playableNodeFraction = 0.14;
  static const minNodeDiameter = 48.0;
  static const maxNodeDiameter = 72.0;

  /// Locked node diameter: 12.5% of plot height, clamped to 44–64.
  static const lockedNodeFraction = 0.125;
  static const minLockedNodeDiameter = 44.0;
  static const maxLockedNodeDiameter = 64.0;

  /// Every node's hit target is at least this square.
  static const minTapTarget = 48.0;

  /// The ordinary selection glow reaches this far past the node edge. The
  /// badge may hang further below the node — the reserved bottom extent
  /// covers whichever reaches lower.
  static const glowPadding = 10.0;

  /// Side of the square status badge centred on the node's bottom edge.
  static const badgeDiameter = 24.0;

  /// The plot size this layout was computed for.
  final Size size;

  /// Per-stage geometry keyed by stage id, in stage order.
  final Map<String, SectorMapNode> nodesById;

  factory SectorMapLayout.fromStages({
    required List<StageDefinition> stages,
    required Size size,
    required CampaignProgress progress,
  }) {
    if (stages.isEmpty) {
      throw ArgumentError.value(stages, 'stages', 'Must not be empty');
    }
    return SectorMapLayout._(
      size,
      Map.unmodifiable({
        for (final stage in stages) stage.id: _nodeFor(stage, size, progress),
      }),
    );
  }

  static SectorMapNode _nodeFor(
    StageDefinition stage,
    Size size,
    CampaignProgress progress,
  ) {
    final position = stage.mapPosition;
    if (position == null) {
      throw ArgumentError.value(
        stage.id,
        'mapPosition',
        'Stage has no map position.',
      );
    }
    // The negated form also rejects NaN, which no range comparison matches.
    if (!(position.x >= 0 && position.x <= 1) ||
        !(position.y >= 0 && position.y <= 1)) {
      throw ArgumentError.value(
        position,
        'mapPosition',
        'Stage ${stage.id} position must be within 0 to 1.',
      );
    }

    final isLocked = progress.statusFor(stage) == StageProgressStatus.locked;
    final diameter = isLocked
        ? _clamp(
            lockedNodeFraction * size.height,
            minLockedNodeDiameter,
            maxLockedNodeDiameter,
          )
        : _clamp(
            playableNodeFraction * size.height,
            minNodeDiameter,
            maxNodeDiameter,
          );
    final radius = diameter / 2;

    // The bottom edge carries the badge, which hangs half its diameter
    // below the node; the glow surrounds the disc on every side.
    final sideExtent = radius + glowPadding;
    final topExtent = radius + glowPadding;
    final bottomExtent = math.max(
      radius + glowPadding,
      radius + badgeDiameter / 2,
    );
    final center = Offset(
      _fitAxis(position.x * size.width, sideExtent, sideExtent, size.width),
      _fitAxis(position.y * size.height, topExtent, bottomExtent, size.height),
    );

    final nodeRect = Rect.fromCenter(
      center: center,
      width: diameter,
      height: diameter,
    );
    final tapSide = math.max(diameter, minTapTarget);
    final badgeRect = Rect.fromCenter(
      center: Offset(center.dx, center.dy + radius),
      width: badgeDiameter,
      height: badgeDiameter,
    );
    final tapRect = Rect.fromCenter(
      center: center,
      width: tapSide,
      height: tapSide,
    );
    return SectorMapNode(
      stage: stage,
      center: center,
      diameter: diameter,
      nodeRect: nodeRect,
      glowRect: nodeRect.inflate(glowPadding),
      badgeRect: badgeRect,
      tapRect: tapRect,
      hitRect: tapRect.expandToInclude(badgeRect),
      isLocked: isLocked,
    );
  }

  static double _clamp(double value, double lo, double hi) =>
      math.min(math.max(value, lo), hi);

  /// Keeps [position - topExtent, position + bottomExtent] inside
  /// [0, limit]. When the limit is too small to satisfy both sides the
  /// centre wins.
  static double _fitAxis(
    double position,
    double topExtent,
    double bottomExtent,
    double limit,
  ) {
    final lo = math.min(topExtent, limit / 2);
    final hi = math.max(limit - bottomExtent, lo);
    if (position < lo) return lo;
    if (position > hi) return hi;
    return position;
  }

  /// The painted connections between stages, derived from
  /// [StageDefinition.unlockDependencies]. A dependency whose endpoint is
  /// absent from [stages] is skipped rather than reported.
  static List<SectorRoute> routes(
    List<StageDefinition> stages,
    CampaignProgress progress,
  ) {
    final byId = {for (final stage in stages) stage.id: stage};
    return [
      for (final to in stages)
        for (final dependency in to.unlockDependencies)
          if (byId[dependency] case final from?)
            SectorRoute(
              from: from,
              to: to,
              isOptional: !to.isMainPath,
              isActive: progress.statusFor(to) != StageProgressStatus.locked,
              medal: progress.resultFor(to.id)?.medal,
            ),
    ];
  }
}
