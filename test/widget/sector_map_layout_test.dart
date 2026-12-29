import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/campaign/campaign_progress.dart';
import 'package:orion/game/campaign/orion_campaign.dart';
import 'package:orion/game/campaign/stage_definition.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/ui/sector_map_layout.dart';

/// Every stage cleared, so all nodes take the larger playable diameter —
/// the strictest case for overlap and containment.
CampaignProgress clearedProgress() => CampaignProgress(
  bestResultsByStageId: {
    for (final stage in OrionCampaign.stages)
      stage.id: const StageResult(medal: StageMedal.gold, bestBaseHealth: 20),
  },
);

SectorMapLayout layoutFor(
  Size size, {
  CampaignProgress? progress,
  List<StageDefinition>? stages,
}) => SectorMapLayout.fromStages(
  stages: stages ?? OrionCampaign.stages,
  size: size,
  progress: progress ?? CampaignProgress(),
);

SectorMapNode nodeAt(SectorMapLayout layout, String stageId) =>
    layout.nodesById[stageId]!;

void expectInsidePlot(Rect rect, Size size, String what) {
  expect(rect.left, greaterThanOrEqualTo(0), reason: what);
  expect(rect.top, greaterThanOrEqualTo(0), reason: what);
  expect(rect.right, lessThanOrEqualTo(size.width), reason: what);
  expect(rect.bottom, lessThanOrEqualTo(size.height), reason: what);
}

void main() {
  for (final height in [537.0, 292.0, 246.0, 240.0]) {
    for (final width in [320.0, 390.0]) {
      test('plot ${width.toInt()}x${height.toInt()} keeps every node, glow, '
          'badge and tap target inside with no overlap', () {
        final size = Size(width, height);
        final layout = layoutFor(size, progress: clearedProgress());
        expect(layout.nodesById, hasLength(OrionCampaign.stages.length));

        final tapRects = <Rect>[];
        for (final node in layout.nodesById.values) {
          final label = node.stage.id;
          expectInsidePlot(node.nodeRect, size, '$label node');
          expectInsidePlot(node.glowRect, size, '$label glow');
          expectInsidePlot(node.badgeRect, size, '$label badge');
          expectInsidePlot(node.tapRect, size, '$label tap target');
          expectInsidePlot(node.hitRect, size, '$label hit target');
          expect(
            node.tapRect.width,
            greaterThanOrEqualTo(SectorMapLayout.minTapTarget - 0.001),
            reason: '$label tap target width',
          );
          expect(
            node.tapRect.height,
            greaterThanOrEqualTo(SectorMapLayout.minTapTarget - 0.001),
            reason: '$label tap target height',
          );
          // The hit rect is the tap square grown over the badge's lower
          // half — the area that must never overlap a neighbour's.
          tapRects.add(node.hitRect);
        }
        for (var i = 0; i < tapRects.length; i += 1) {
          for (var j = i + 1; j < tapRects.length; j += 1) {
            expect(
              tapRects[i].overlaps(tapRects[j]),
              isFalse,
              reason: 'hit targets $i and $j overlap',
            );
          }
        }
      });
    }
  }

  test('playable and locked node diameters follow the spec clamps', () {
    SectorMapNode diameterFor(
      double height,
      String stageId, {
      required CampaignProgress progress,
    }) => nodeAt(layoutFor(Size(390, height), progress: progress), stageId);

    // h = 537: playable 14% = 75.2 -> 72 cap; locked 12.5% = 67.1 -> 64 cap.
    expect(
      diameterFor(537, 'outpost-alpha', progress: clearedProgress()).diameter,
      SectorMapLayout.maxNodeDiameter,
    );
    expect(
      diameterFor(537, 'nebula-relay', progress: CampaignProgress()).diameter,
      SectorMapLayout.maxLockedNodeDiameter,
    );
    // h = 400 sits between the clamps: 56 playable, 50 locked.
    expect(
      diameterFor(400, 'outpost-alpha', progress: clearedProgress()).diameter,
      closeTo(56, 0.001),
    );
    expect(
      diameterFor(400, 'nebula-relay', progress: CampaignProgress()).diameter,
      closeTo(50, 0.001),
    );
    // h = 292 and below hit the floors: 48 playable, 44 locked.
    for (final height in [292.0, 246.0, 240.0]) {
      expect(
        diameterFor(
          height,
          'outpost-alpha',
          progress: clearedProgress(),
        ).diameter,
        SectorMapLayout.minNodeDiameter,
        reason: 'playable floor at $height',
      );
      expect(
        diameterFor(
          height,
          'nebula-relay',
          progress: CampaignProgress(),
        ).diameter,
        SectorMapLayout.minLockedNodeDiameter,
        reason: 'locked floor at $height',
      );
    }
  });

  test('locked nodes are flagged for the view and smaller than playable', () {
    final layout = layoutFor(const Size(390, 537));
    // Fresh progress: outpost-alpha is the only unlocked stage.
    expect(nodeAt(layout, 'outpost-alpha').isLocked, isFalse);
    expect(nodeAt(layout, 'nebula-relay').isLocked, isTrue);
    expect(
      nodeAt(layout, 'nebula-relay').diameter,
      lessThan(nodeAt(layout, 'outpost-alpha').diameter),
    );
  });

  test('routes derive the six production connections from unlock '
      'dependencies', () {
    final routes = SectorMapLayout.routes(
      OrionCampaign.stages,
      CampaignProgress(),
    );

    expect(routes, hasLength(6));
    expect(routes.map((route) => (route.from.id, route.to.id)).toSet(), {
      ('outpost-alpha', 'nebula-relay'),
      ('nebula-relay', 'salvage-rift'),
      ('nebula-relay', 'asteroid-foundry'),
      ('asteroid-foundry', 'aurora-gate'),
      ('aurora-gate', 'void-bastion'),
      ('aurora-gate', 'singularity-core'),
    });
    expect(
      routes.where((route) => route.isOptional).map((route) => route.to.id),
      {'salvage-rift', 'void-bastion'},
    );
  });

  test('routes skip a connection whose endpoint is absent from the stage '
      'subset', () {
    // Without nebula-relay, its two outgoing edges and the incoming edge to
    // it are all skipped; the aurora-gate chain still connects.
    final subset = OrionCampaign.stages
        .where((stage) => stage.id != 'nebula-relay')
        .toList(growable: false);

    final routes = SectorMapLayout.routes(subset, CampaignProgress());

    expect(routes.map((route) => (route.from.id, route.to.id)).toSet(), {
      ('asteroid-foundry', 'aurora-gate'),
      ('aurora-gate', 'void-bastion'),
      ('aurora-gate', 'singularity-core'),
    });
  });

  test('a stage with no map position throws ArgumentError', () {
    final stage = StageDefinition(
      id: 'position-less',
      pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
      waves: const [],
    );

    expect(
      () => layoutFor(const Size(320, 240), stages: [stage]),
      throwsArgumentError,
    );
  });

  test('out-of-range map positions throw ArgumentError', () {
    for (final position in [
      (x: -0.1, y: 0.5),
      (x: 0.5, y: 1.5),
      (x: double.nan, y: 0.5),
    ]) {
      final stage = StageDefinition(
        id: 'bad-position',
        pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
        waves: const [],
        mapPosition: position,
      );
      expect(
        () => layoutFor(const Size(320, 240), stages: [stage]),
        throwsArgumentError,
        reason: 'position $position',
      );
    }
  });

  test('boundary positions 0 and 1 are accepted', () {
    final stage = StageDefinition(
      id: 'corner',
      pathCells: const [GridPosition(0, 0), GridPosition(1, 0)],
      waves: const [],
      mapPosition: const (x: 1, y: 0),
    );

    final layout = layoutFor(const Size(320, 240), stages: [stage]);

    expectInsidePlot(
      nodeAt(layout, 'corner').glowRect,
      const Size(320, 240),
      'corner glow',
    );
  });
}
