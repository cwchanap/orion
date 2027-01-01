import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/board_endpoint_component.dart';

const _cellSize = 40.0;
// A representative snow-blue ground: the glow must read warm/cool over it.
const _snowBackground = Color(0xFF7C94C6);

BoardEndpointComponent _endpoint(BoardEndpoint endpoint) =>
    BoardEndpointComponent(endpoint: endpoint, cellSize: _cellSize);

Future<ByteData> _render(
  BoardEndpointComponent component, {
  int size = 360,
  Color background = _snowBackground,
}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(background, BlendMode.src)
    ..translate(size / 2, size / 2);
  component.renderGroundLight(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  try {
    return (await image.toByteData(format: ImageByteFormat.rawRgba))!;
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each glow is one radial gradient centred on the endpoint cell', () {
    for (final endpoint in BoardEndpoint.values) {
      final component = _endpoint(endpoint);
      final canvas = TestRecordingCanvas();
      component.renderGroundLight(canvas);
      final circle = canvas.invocations.singleWhere(
        (invocation) => invocation.invocation.memberName == #drawCircle,
      );
      final arguments = circle.invocation.positionalArguments;
      expect(arguments[0], Offset.zero, reason: endpoint.name);
      expect(
        arguments[1],
        closeTo(component.glowRadius, 1e-9),
        reason: endpoint.name,
      );
      final paint = arguments[2] as Paint;
      expect(paint.shader, isNotNull, reason: endpoint.name);
    }
  });

  test('the gate glow is steady and the Hearth flickers within 5%', () {
    final gate = _endpoint(BoardEndpoint.gate);
    for (final time in const [0.0, 0.4, 1.1, 2.3, 4.7]) {
      gate.ambientTime = time;
      expect(gate.glowRadius, closeTo(2.3 * _cellSize, 1e-9));
    }

    final hearth = _endpoint(BoardEndpoint.hearth);
    final base = 3.6 * _cellSize;
    final radii = [
      for (final time in const [0.0, 0.4, 1.1, 2.3, 4.7])
        (hearth..ambientTime = time).glowRadius,
    ];
    expect(radii, everyElement(inInclusiveRange(base * 0.95, base * 1.05)));
    expect(radii.toSet().length, greaterThan(1));
  });

  test('reduced motion holds the Hearth at its normal radius', () {
    final hearth = _endpoint(BoardEndpoint.hearth)..reduceMotion = true;
    final base = 3.6 * _cellSize;
    for (final time in const [0.0, 0.4, 1.1, 2.3, 4.7]) {
      hearth.ambientTime = time;
      expect(hearth.glowRadius, closeTo(base, 1e-9));
    }
  });

  test('the mockup light is strong enough over dark ground', () async {
    const black = Color(0xFF000000);
    const half = 360 ~/ 2;
    for (final endpoint in BoardEndpoint.values) {
      final component = _endpoint(endpoint);
      final data = await _render(component, background: black);
      List<int> pixelAt(int x, int y) {
        final index = (y * 360 + x) * 4;
        return [for (var c = 0; c < 4; c += 1) data.getUint8(index + c)];
      }

      final channel = endpoint == BoardEndpoint.hearth ? 0 : 1;
      final centre = pixelAt(half, half)[channel];
      final halfway = pixelAt(
        half - (component.glowRadius / 2).round(),
        half,
      )[channel];
      expect(
        centre,
        greaterThan(120),
        reason: '${endpoint.name} centre channel: $centre',
      );
      expect(
        halfway,
        greaterThan(55),
        reason: '${endpoint.name} halfway channel: $halfway',
      );
    }
  });

  test('the glow brightens snow warm for the Hearth and cool for the gate, '
      'stopping at its radius', () async {
    const background = [0x7C, 0x94, 0xC6];
    const half = 360 ~/ 2;
    for (final endpoint in BoardEndpoint.values) {
      final data = await _render(_endpoint(endpoint));
      List<int> pixelAt(int x, int y) {
        final index = (y * 360 + x) * 4;
        return [for (var c = 0; c < 4; c += 1) data.getUint8(index + c)];
      }

      final centre = pixelAt(half, half);
      final far = pixelAt(half, half - 170);
      expect(far, [...background, 255], reason: endpoint.name);
      final delta = [for (var c = 0; c < 3; c += 1) centre[c] - background[c]];
      // Additive light never darkens a channel and must strictly brighten at
      // least one (a no-op draw cannot pass).
      expect(
        delta.every((increase) => increase >= -1) &&
            delta.any((increase) => increase > 0),
        isTrue,
        reason: '${endpoint.name}: ${centre.take(3).toList()}',
      );
      if (endpoint == BoardEndpoint.hearth) {
        expect(
          delta[0],
          greaterThan(delta[1]),
          reason: 'Hearth glow adds more red than green: $delta',
        );
        expect(
          centre[0],
          greaterThan(centre[1]),
          reason: 'lit snow reads warm (red over green): $centre',
        );
      } else {
        expect(
          delta[2],
          greaterThan(delta[0]),
          reason: 'gate glow stays cool (blue over red): $delta',
        );
        expect(
          delta[1],
          greaterThan(delta[0]),
          reason: 'gate glow stays cool (green over red): $delta',
        );
      }
    }
  });
}
