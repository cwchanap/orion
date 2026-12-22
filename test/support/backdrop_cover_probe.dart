import 'dart:math' as math;

import 'package:flame/components.dart' show Sprite;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';

/// HPA-926 backdrop letterbox regression probe.
///
/// Flame's `SpritePainter` *contains* the sprite inside its child box
/// (scale = min of both axes, top-left anchored), so a square child asked to
/// fill a tall viewport paints a narrow strip, and the surrounding
/// `FittedBox.cover` then covers the viewport with that strip's square —
/// leaving side bands. This probe reads the mounted tree instead of
/// re-modeling the layout or trusting the caller: the painted source size
/// comes from the mounted `CustomPaint`'s render object (`preferredSize`,
/// which Flame's `InternalSpriteWidget` sets to `sprite.srcSize` — the
/// descriptor's *resolved* source, cropped `sourceRectFor` included), and
/// the paint child's real render transform (`getTransformTo(null)`, which
/// includes the `FittedBox` cover transform) carries the actual cover scale
/// and offset. It rebuilds the painted-art rect from those and requires it
/// to cover the whole viewport at every given size. Because the source size
/// never comes from the caller's [art] descriptor, a backdrop switched to a
/// different descriptor — say a square crop with the same child size — is
/// caught: the probe fails exactly where the mounted sprite fails to cover.
///
/// [pump] must pump the scene for the given viewport (setting the tester's
/// physical size itself); [backdropKey] is the `FittedBox` wrapping the
/// backdrop `OrionAtlasSprite`; [art] is only the decode warm-up (the
/// mounted sprite and [art] load the same file), never a source of paint
/// geometry.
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
    // Warm the real decode so the mounted FutureBuilder resolves. (runAsync's
    // type is nullable; a null result means the decode never resolved, which
    // the mounted-tree finder below would also reject.)
    final sprite = await tester.runAsync<Sprite>(() => art.sprite);
    if (sprite == null) {
      fail('the backdrop sprite never resolved');
    }
    await tester.pumpAndSettle();

    final paintFinder = find.descendant(
      of: find.byKey(backdropKey),
      matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
    );
    expect(
      paintFinder,
      findsOneWidget,
      reason: 'the backdrop sprite never resolved into a painted CustomPaint',
    );
    final painterBox = tester.renderObject<RenderCustomPaint>(paintFinder);

    // SpritePainter: contain inside the child box, top-left anchored, from
    // the painter's own resolved source size — Flame builds the CustomPaint
    // with `size: sprite.srcSize`, and RenderCustomPaint exposes that as
    // preferredSize (a cropped descriptor's crop included). The render box's
    // global transform carries the FittedBox's actual (cover) scale and
    // offset.
    final box = painterBox.size;
    final src = painterBox.preferredSize;
    final contain = math.min(box.width / src.width, box.height / src.height);
    final paintedRect = MatrixUtils.transformRect(
      painterBox.getTransformTo(null),
      Rect.fromLTWH(0, 0, src.width * contain, src.height * contain),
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
