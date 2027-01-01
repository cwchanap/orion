import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/board_endpoint_component.dart';

const _cellSize = 40.0;
const _background = Color(0xFF202830);

BoardEndpointComponent _endpoint(BoardEndpoint endpoint) =>
    BoardEndpointComponent(endpoint: endpoint, cellSize: _cellSize);

Future<ByteData> _render(
  BoardEndpointComponent component, {
  int size = 360,
}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(_background, BlendMode.src)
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

  test('the glow brightens the ground and stops at its radius', () async {
    const background = [0x20, 0x28, 0x30];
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
      expect(
        centre.take(3).toList() != background &&
            [
              for (var c = 0; c < 3; c += 1) centre[c] >= background[c],
            ].every((brighter) => brighter),
        isTrue,
        reason: '${endpoint.name}: $centre',
      );
      expect(
        centre[0] > centre[2],
        endpoint == BoardEndpoint.hearth,
        reason: '${endpoint.name} warm or cold: $centre',
      );
    }
  });
}
