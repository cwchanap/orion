import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/flame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/ui/orion_atlas_sprite.dart';

/// HPA-926 backdrop letterbox regression probe.
///
/// Flame's `SpritePainter` *contains* the sprite inside its child box
/// (scale = min of both axes, top-left anchored), so a 512x1110 art asked to
/// fill a square box paints a narrow strip, and the surrounding
/// `FittedBox.cover` then covers the viewport with that strip's square —
/// leaving side bands. This probe rebuilds the exact painted-art rect from
/// the loaded sprite's real source size, the laid-out child box and the
/// cover transform, and requires it to cover the whole viewport at every
/// given size. A mere aspect-ratio or outer-box check cannot catch the old
/// square-size bug; the painted rect can.
///
/// [pump] must pump the scene for the given viewport (setting the tester's
/// physical size itself); [backdropKey] is the `FittedBox` wrapping the
/// backdrop `OrionAtlasSprite`.
Future<void> expectBackdropCoversViewport(
  WidgetTester tester, {
  required Key backdropKey,
  required String asset,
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
    // Warm the real decode so the FutureBuilder resolves, and read the art's
    // true source size — never an assumed constant.
    late final ui.Image art;
    await tester.runAsync(() async {
      art = await Flame.images.load(asset);
    });
    await tester.pumpAndSettle();

    final fitted = tester.getRect(find.byKey(backdropKey));
    final childBox = tester.getSize(
      find.descendant(
        of: find.byKey(backdropKey),
        matching: find.byWidgetPredicate((widget) => widget is CustomPaint),
      ),
    );

    // SpritePainter: contain inside the child box, top-left anchored.
    final contain = math.min(
      childBox.width / art.width,
      childBox.height / art.height,
    );
    final artSize = Size(art.width * contain, art.height * contain);
    // FittedBox.cover: scale the child over the box, centered.
    final cover = math.max(
      fitted.width / childBox.width,
      fitted.height / childBox.height,
    );
    final scaledChild = childBox * cover;
    final artRect =
        (fitted.center - Offset(scaledChild.width, scaledChild.height) / 2) &
        (artSize * cover);

    expect(
      artRect.left,
      lessThanOrEqualTo(0),
      reason:
          '$viewport: the painted backdrop art is letterboxed on the left '
          '(art left edge ${artRect.left})',
    );
    expect(
      artRect.top,
      lessThanOrEqualTo(0),
      reason:
          '$viewport: the painted backdrop art is letterboxed on the top '
          '(art top edge ${artRect.top})',
    );
    expect(
      artRect.right,
      greaterThanOrEqualTo(viewport.width),
      reason:
          '$viewport: the painted backdrop art leaves a band on the right '
          '(art right edge ${artRect.right})',
    );
    expect(
      artRect.bottom,
      greaterThanOrEqualTo(viewport.height),
      reason:
          '$viewport: the painted backdrop art leaves a band at the bottom '
          '(art bottom edge ${artRect.bottom})',
    );
  }
}
