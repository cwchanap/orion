import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/board_component.dart';
import 'package:orion/game/components/board_endpoint_component.dart';
import 'package:orion/game/components/board_passes.dart';
import 'package:orion/game/components/enemy_component.dart';
import 'package:orion/game/components/gravity_field_component.dart';
import 'package:orion/game/models/game_models.dart';
import 'package:orion/game/rules/board_projection.dart';
import 'package:orion/game/rules/enemy_logic.dart';

import '../support/tilted_board.dart';

/// What was drawn, and where the origin of the drawing was on the canvas.
typedef _Draw = (String, Offset origin, double scaleY);

mixin _Logged on Component {
  List<_Draw> get log;

  void record(String name, Canvas canvas) {
    final transform = canvas.getTransform();
    log.add((name, Offset(transform[12], transform[13]), transform[5]));
  }
}

class _Mark extends PositionComponent with BoardDrawing, _Logged {
  _Mark(this.name, this.log, {super.position});

  final String name;
  @override
  final List<_Draw> log;

  @override
  void renderLaneMarks(Canvas canvas) => record('$name lane', canvas);

  @override
  void renderGroundLight(Canvas canvas) => record('$name light', canvas);

  @override
  void renderSnowMarks(Canvas canvas) => record('$name snow', canvas);

  @override
  void renderAir(Canvas canvas, BoardProjection projection) =>
      record('$name air', canvas);
}

class _Board extends BoardComponent with _Logged {
  _Board(double cellSize, this.log)
    : super(cellSize: cellSize, pathCells: const [GridPosition(0, 0)]);

  @override
  final List<_Draw> log;

  @override
  void renderTerrain(Canvas canvas, {double westEdge = 0}) =>
      record('board terrain', canvas);
}

class _Member extends PositionComponent with StandingArt, _Logged {
  _Member(this.name, this.log, {super.position}) : super(anchor: Anchor.center);

  final String name;
  @override
  final List<_Draw> log;

  @override
  bool get standsOnSnow => true;

  @override
  void renderUpright(Canvas canvas) => record(name, canvas);
}

class _End extends BoardEndpointComponent with _Logged {
  _End(this.log, {required super.endpoint, super.position})
    : super(cellSize: tiltedBoard.cellSize);

  @override
  final List<_Draw> log;

  @override
  void renderUpright(Canvas canvas) => record(endpoint.name, canvas);
}

const _stats = EnemyStats(health: 10, speed: 10, baseDamage: 1, goldReward: 1);

class _Enemy extends EnemyComponent with _Logged {
  _Enemy(this.name, this.log, Offset at)
    : super(
        enemyId: 1,
        stats: _stats,
        logic: EnemyLogic(
          enemyId: 1,
          stats: _stats,
          waypoints: [at, at + const Offset(100, 0)],
        ),
        onKilled: (_) {},
        onReachedBase: (_) {},
      );

  final String name;
  @override
  final List<_Draw> log;

  @override
  void renderUpright(Canvas canvas, {double opacity = 1}) =>
      record(opacity == 1 ? name : '$name ghost', canvas);

  @override
  void renderReadouts(Canvas canvas) => record('$name bars', canvas);
}

void main() {
  final cell = tiltedBoard.cellSize;

  List<_Draw> drawn(List<Component> Function(List<_Draw> log) build) {
    final log = <_Draw>[];
    final components = build(log);
    final recorder = PictureRecorder();
    renderBattle(
      Canvas(recorder),
      components: components,
      projection: tiltedBoard,
      westEdge: 0,
    );
    recorder.endRecording().dispose();
    return log;
  }

  List<String> names(List<_Draw> log) => [for (final (name, _, _) in log) name];

  test('ground marks, then standing art, then ghosts, air and readouts', () {
    final log = drawn(
      (log) => [
        _Enemy('enemy', log, const Offset(50, 60)),
        _Mark('field', log),
        _Member('member', log, position: Vector2(50, 90)),
        _Mark('shot', log),
      ],
    );
    expect(names(log), [
      'field light',
      'shot light',
      'field lane',
      'shot lane',
      'field snow',
      'shot snow',
      'enemy',
      'member',
      'enemy ghost',
      'field air',
      'shot air',
      'enemy bars',
    ]);
  });

  test('the ground pass runs lane and banks, then light, then lane marks', () {
    final log = drawn((log) => [_Board(cell, log), _Mark('field', log)]);
    expect(names(log), [
      'board terrain',
      'field light',
      'field lane',
      'field snow',
      'field air',
    ]);
  });

  test('marks lie flat on the lane or on the snow above it', () {
    final log = drawn(
      (log) => [_Mark('field', log, position: Vector2(50, 90))],
    );
    final scale = tiltedBoard.groundTransform(0).scaleY;
    final (_, lane, laneScale) = log.singleWhere((e) => e.$1 == 'field lane');
    final (_, snow, snowScale) = log.singleWhere((e) => e.$1 == 'field snow');
    expect(laneScale, closeTo(scale, 1e-6));
    expect(snowScale, closeTo(scale, 1e-6));
    expect((lane - drawnAt(50, 90)).distance, lessThan(1e-4));
    expect(
      (snow -
              tiltedBoard.project(
                const Offset(50, 90),
                height: tiltedBoard.snowHeight,
              ))
          .distance,
      lessThan(1e-4),
    );
  });

  test('a gravity field lies on the lane, under the banks', () {
    final field = GravityFieldComponent(
      ownerTowerId: 1,
      stats: GameBalance.towerStats(TowerType.gravityWell, level: 1),
      center: Vector2(50, 90),
      enemiesProvider: () => const [],
    );
    int calls(void Function(Canvas canvas) draw) {
      final canvas = TestRecordingCanvas();
      draw(canvas);
      return canvas.invocations.length;
    }

    expect(calls(field.renderLaneMarks), 1);
    expect(calls(field.renderSnowMarks), 0);
    expect(calls((canvas) => field.renderAir(canvas, tiltedBoard)), 0);
  });

  test('standing art keeps its size, with its feet on its ground', () {
    final log = drawn(
      (log) => [
        _Member('member', log, position: Vector2(50, 90)),
        _End(log, endpoint: BoardEndpoint.gate, position: Vector2(20, 200)),
      ],
    );
    final (_, member, memberScale) = log[0];
    final (_, gate, gateScale) = log[1];
    expect(memberScale, 1);
    expect(gateScale, 1);
    expect(
      (member - drawnAt(50, 90, lift: 0)).dy,
      lessThan(0),
      reason: 'a member stands up on the snow',
    );
    expect((gate - drawnAt(20, 200)).distance, lessThan(1e-4));
  });

  test('whoever stands lower on the board is in front', () {
    final log = drawn(
      (log) => [
        _Member('near', log, position: Vector2(50, 300)),
        _Enemy('middle', log, const Offset(50, 200)),
        _Member('far', log, position: Vector2(50, 100)),
      ],
    );
    expect(names(log).take(3), ['far', 'middle', 'near']);
  });

  test('equal rows keep their child order', () {
    for (final order in const [
      ['a', 'b', 'c'],
      ['c', 'a', 'b'],
    ]) {
      final log = drawn(
        (log) => [
          for (final name in order)
            _Member(name, log, position: Vector2(50, 100)),
        ],
      );
      expect(names(log), order);
    }
  });

  test(
    'enemies come out in front of the gate and arrive behind the Hearth',
    () {
      final gateAt = Vector2(cell / 2, 2.5 * cell);
      final hearthAt = Vector2(7.5 * cell, 8.5 * cell);
      final log = drawn(
        (log) => [
          _End(log, endpoint: BoardEndpoint.hearth, position: hearthAt),
          _Enemy('arriving', log, hearthAt.toOffset()),
          _Enemy('entering', log, gateAt.toOffset()),
          _End(log, endpoint: BoardEndpoint.gate, position: gateAt),
          // One row either way they sort like anything else.
          _Member('above the gate', log, position: gateAt - Vector2(0, cell)),
          _Member(
            'below the Hearth',
            log,
            position: hearthAt + Vector2(0, cell),
          ),
        ],
      );
      expect(names(log).take(6), [
        'above the gate',
        'gate',
        'entering',
        'arriving',
        'hearth',
        'below the Hearth',
      ]);
    },
  );
}
