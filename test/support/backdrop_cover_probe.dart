import 'dart:math' as math;

import 'package:flame/components.dart' show Sprite;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';

/// HPA-926 backdrop letterbox regression probe.
///
/// Flame's `SpritePainter` *contains* the sprite inside its child box
/// (scale = min of both axes, top-left anchored), so a square child asked to
/// fill a tall viewport paints a narrow strip, and the surrounding
/// `FittedBox.cover` then covers the viewport with that strip's square —
/// leaving side bands. This probe reads the mounted tree instead of
/// re-modeling the layout: the resolved sprite's true source size (the same
/// [Sprite] instance the `FutureBuilder` hands to Flame's `SpriteWidget`)
/// and the paint child's real render transform (`getTransformTo(null)`,
/// which includes the `FittedBox` cover transform). It rebuilds the
/// painted-art rect from those and requires it to cover the whole viewport
/// at every given size. A mere aspect-ratio or outer-box check cannot catch
/// the old square-size bug; the painted rect can — and neither a changed
/// sprite source size nor a cover→contain switch can slip past it.
///
/// [pump] must pump the scene for the given viewport (setting the tester's
/// physical size itself); [backdropKey] is the `FittedBox` wrapping the
/// backdrop `OrionAtlasSprite`; [art] is the same descriptor that sprite
/// resolves.
Future<void> expectBackdropCoversViewport(
  WidgetTester tester, {
  required Key backdropKey,
  required OrionArtDescriptor art,
  required List<Size> viewports,
  required Future<void> Function(Size viewport) pump,
}) async {
  for (final viewport in viewports) {
    // Drop any descriptor memo inherited from an earlier test in this
    // process: a decode started under another test's FakeAsync zone never
    // completes, and the FutureBuilder below would stay on its empty branch
    // forever (see OrionArtDescriptor.resetSpriteCache).
    OrionArtDescriptor.resetSpriteCache();
    await pump(viewport);
    await tester.pumpAndSettle();
    // Warm the real decode and read the mounted sprite's true source size —
    // never an assumed constant. (runAsync's type is nullable; a null result
    // means the decode never resolved, which the finder below would also
    // reject.)
    final sprite = await tester.runAsync<Sprite>(() => art.sprite);
    if (sprite == null) {
      fail('the backdrop sprite never resolved');
    }
    await tester.pumpAndSettle();

    final painterBox = tester.renderObject<RenderBox>(
      find.descendant(
        of: find.byKey(backdropKey),
        matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
      ),
    );

    // SpritePainter: contain inside the child box, top-left anchored, from
    // the real source size; the render box's global transform carries the
    // FittedBox's actual (cover) scale and offset.
    final box = painterBox.size;
    final contain = math.min(
      box.width / sprite.srcSize.x,
      box.height / sprite.srcSize.y,
    );
    final paintedRect = MatrixUtils.transformRect(
      painterBox.getTransformTo(null),
      Rect.fromLTWH(
        0,
        0,
        sprite.srcSize.x * contain,
        sprite.srcSize.y * contain,
      ),
    );

    expect(
      paintedRect.left,
      lessThanOrEqualTo(0),
      reason:
          '$viewport: the painted backdrop art is letterboxed on the left '
          '(art left edge ${paintedRect.left})',
    );
    expect(
      paintedRect.top,
      lessThanOrEqualTo(0),
      reason:
          '$viewport: the painted backdrop art is letterboxed on the top '
          '(art top edge ${paintedRect.top})',
    );
    expect(
      paintedRect.right,
      greaterThanOrEqualTo(viewport.width),
      reason:
          '$viewport: the painted backdrop art leaves a band on the right '
          '(art right edge ${paintedRect.right})',
    );
    expect(
      paintedRect.bottom,
      greaterThanOrEqualTo(viewport.height),
      reason:
          '$viewport: the painted backdrop art leaves a band at the bottom '
          '(art bottom edge ${paintedRect.bottom})',
    );
  }
}
