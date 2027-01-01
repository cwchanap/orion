import 'dart:ui';

import 'package:flame/components.dart' show Sprite;

import '../rules/board_projection.dart';
import '../rules/board_scenery.dart';
import 'board_passes.dart';

/// Draws the shared scenery layout on the tilted snow in fitted board
/// coordinates: soft oval shadows flat on the snow, then the upright pieces
/// back to front. Pieces whose sprite is unavailable are left out.
class BoardSceneryPainter {
  BoardSceneryPainter({required this.spriteFor});

  /// Looks up the art for a kind; null skips every piece of that kind.
  final Sprite? Function(SceneryKind kind) spriteFor;

  final Paint _shadowPaint = Paint()..color = footShadowColor;
  final Paint _artPaint = Paint()..filterQuality = FilterQuality.medium;

  void paint(
    Canvas canvas, {
    required BoardProjection projection,
    required List<SceneryPiece> pieces,
  }) {
    final drawable = <(int, SceneryPiece, Sprite)>[];
    for (var i = 0; i < pieces.length; i += 1) {
      final piece = pieces[i];
      final sprite = spriteFor(piece.kind);
      if (sprite != null) drawable.add((i, piece, sprite));
    }
    if (drawable.isEmpty) return;

    for (final (_, piece, _) in drawable) {
      canvas.drawOval(BoardScenery.shadowRect(piece, projection), _shadowPaint);
    }

    // List.sort is not stable, so equal feet rows keep their list order.
    drawable.sort((a, b) {
      final byFeet = a.$2.y.compareTo(b.$2.y);
      return byFeet != 0 ? byFeet : a.$1.compareTo(b.$1);
    });
    for (final (_, piece, sprite) in drawable) {
      sprite.renderRect(
        canvas,
        BoardScenery.uprightBox(piece, projection),
        overridePaint: _artPaint,
      );
    }
  }
}
