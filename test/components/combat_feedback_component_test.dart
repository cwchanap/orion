import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orion/game/components/combat_feedback_component.dart';

import '../support/tilted_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CombatFeedbackComponent', () {
    group('constructors', () {
      test('splash clones caller-owned origin and positions', () {
        final origin = Vector2(10, 20);
        final positions = [Vector2(11, 21), Vector2(12, 22)];
        final feedback = CombatFeedbackComponent.splash(
          origin: origin,
          radius: 48,
          positions: positions,
          color: const Color(0xFFFFB84D),
        );

        origin.setValues(999, 999);
        positions.add(Vector2(0, 0));
        positions.first.setValues(999, 999);

        expect(feedback.origin, Vector2(10, 20));
        expect(feedback.positions, [Vector2(11, 21), Vector2(12, 22)]);
      });

      test('chain clones caller-owned positions and derives origin', () {
        final positions = [Vector2(1, 2), Vector2(3, 4)];
        final feedback = CombatFeedbackComponent.chain(
          positions: positions,
          color: const Color(0xFFD7B2FF),
        );

        positions.first.setValues(999, 999);
        positions.clear();

        expect(feedback.kind, CombatFeedbackKind.chain);
        expect(feedback.origin, Vector2(1, 2));
        expect(feedback.positions, [Vector2(1, 2), Vector2(3, 4)]);
      });

      test('pierce retains origin, beam target, and ordered positions', () {
        final beamTarget = Vector2(60, 0);
        final feedback = CombatFeedbackComponent.pierce(
          origin: Vector2(0, 0),
          beamTarget: beamTarget,
          positions: [Vector2(30, 0), Vector2(60, 0)],
          color: const Color(0xFFE8F1FF),
        );
        beamTarget.setValues(999, 999);

        expect(feedback.kind, CombatFeedbackKind.pierce);
        expect(feedback.origin, Vector2(0, 0));
        expect(feedback.beamTarget, Vector2(60, 0));
        expect(feedback.positions, [Vector2(30, 0), Vector2(60, 0)]);
      });

      test('enemyDestroyed and coreImpact retain origin/radius and color', () {
        final destroyed = CombatFeedbackComponent.enemyDestroyed(
          origin: Vector2(5, 6),
          radius: 11,
        );
        final coreImpact = CombatFeedbackComponent.coreImpact(
          origin: Vector2(7, 8),
          radius: 14,
        );

        expect(destroyed.kind, CombatFeedbackKind.enemyDestroyed);
        expect(destroyed.origin, Vector2(5, 6));
        expect(destroyed.radius, 11);
        expect(coreImpact.kind, CombatFeedbackKind.coreImpact);
        expect(coreImpact.origin, Vector2(7, 8));
        expect(coreImpact.radius, 14);
        expect(destroyed.color, isNot(coreImpact.color));
      });

      test('unused geometry stays total with sensible empty/zero values', () {
        final destroyed = CombatFeedbackComponent.enemyDestroyed(
          origin: Vector2.zero(),
          radius: 11,
        );
        final chain = CombatFeedbackComponent.chain(
          positions: [Vector2(1, 1)],
          color: const Color(0xFFFFFFFF),
        );

        expect(destroyed.positions, isEmpty);
        expect(chain.radius, 0);
      });

      test('geometry getters return defensive copies', () {
        final feedback = CombatFeedbackComponent.pierce(
          origin: Vector2(0, 0),
          beamTarget: Vector2(60, 0),
          positions: [Vector2(30, 0)],
          color: const Color(0xFFE8F1FF),
        );

        feedback.origin.setValues(999, 999);
        feedback.beamTarget.setValues(999, 999);
        feedback.positions.first.setValues(999, 999);

        expect(feedback.origin, Vector2.zero());
        expect(feedback.beamTarget, Vector2(60, 0));
        expect(feedback.positions, [Vector2(30, 0)]);
      });
    });

    group('priority', () {
      test('death and core cues render at priority 15', () {
        expect(
          CombatFeedbackComponent.enemyDestroyed(
            origin: Vector2.zero(),
            radius: 11,
          ).priority,
          15,
        );
        expect(
          CombatFeedbackComponent.coreImpact(
            origin: Vector2.zero(),
            radius: 11,
          ).priority,
          15,
        );
      });

      test('live multi-target cues render above gravity fields at 26', () {
        expect(
          CombatFeedbackComponent.splash(
            origin: Vector2.zero(),
            radius: 10,
            positions: const [],
            color: const Color(0xFFFFFFFF),
          ).priority,
          26,
        );
        expect(
          CombatFeedbackComponent.chain(
            positions: [Vector2.zero()],
            color: const Color(0xFFFFFFFF),
          ).priority,
          26,
        );
        expect(
          CombatFeedbackComponent.pierce(
            origin: Vector2.zero(),
            beamTarget: Vector2.zero(),
            positions: [Vector2.zero()],
            color: const Color(0xFFFFFFFF),
          ).priority,
          26,
        );
      });
    });

    group('lifecycle', () {
      test('expires and removes itself once elapsed passes its lifetime', () {
        final game = FlameGame();
        game.onGameResize(Vector2(100, 100));
        // ignore: invalid_use_of_internal_member
        game.setMounted();
        final feedback = CombatFeedbackComponent.enemyDestroyed(
          origin: Vector2.zero(),
          radius: 11,
        );
        game.add(feedback);
        game.processLifecycleEvents();
        expect(feedback.isRemoved, isFalse);

        _renderToCanvas(feedback);
        game.update(feedback.lifetime + 0.01);
        game.processLifecycleEvents();

        expect(feedback.isRemoved, isTrue);
        expect(game.children.whereType<CombatFeedbackComponent>(), isEmpty);
      });

      test(
        'never-drawn cue survives an oversized frame until it renders once',
        () {
          // A cue queued in frame N receives its first update before its
          // first render; a long frame must not expire it before it is ever
          // drawn.
          final game = FlameGame();
          game.onGameResize(Vector2(100, 100));
          // ignore: invalid_use_of_internal_member
          game.setMounted();
          final feedback = CombatFeedbackComponent.coreImpact(
            origin: Vector2.zero(),
            radius: 11,
          );
          game.add(feedback);
          game.processLifecycleEvents();

          game.update(feedback.lifetime + 5);
          game.processLifecycleEvents();

          expect(feedback.isRemoved, isFalse);
          _renderToCanvas(feedback);
          game.update(feedback.lifetime + 0.01);
          game.processLifecycleEvents();
          expect(feedback.isRemoved, isTrue);
        },
      );
    });

    group('render', () {
      List<CombatFeedbackComponent> feedbacks() => [
        CombatFeedbackComponent.splash(
          origin: Vector2(50, 50),
          radius: 48,
          positions: [Vector2(60, 55), Vector2(70, 60)],
          color: const Color(0xFFFFB84D),
        ),
        CombatFeedbackComponent.chain(
          positions: [Vector2(10, 10), Vector2(40, 30), Vector2(70, 60)],
          color: const Color(0xFFD7B2FF),
        ),
        CombatFeedbackComponent.pierce(
          origin: Vector2(0, 0),
          beamTarget: Vector2(60, 0),
          positions: [Vector2(30, 0), Vector2(60, 0)],
          color: const Color(0xFFE8F1FF),
        ),
        CombatFeedbackComponent.enemyDestroyed(
          origin: Vector2(80, 80),
          radius: 11,
        ),
        CombatFeedbackComponent.coreImpact(origin: Vector2(20, 90), radius: 14),
        CombatFeedbackComponent.levelUp(origin: Vector2(20, 90), radius: 14),
        CombatFeedbackComponent.impact(
          origin: Vector2(20, 90),
          lift: 20,
          color: const Color(0xFFE8F1FF),
        ),
      ];

      test('every kind renders at full opacity without throwing', () {
        for (final feedback in feedbacks()) {
          expect(() => _renderToCanvas(feedback), returnsNormally);
        }
      });

      test('every kind still draws near expiry', () {
        for (final feedback in feedbacks()) {
          // update holds elapsed at 0 until the first render, so prime the
          // cue with a full-opacity frame before advancing time.
          _renderToCanvas(feedback);
          feedback.update(feedback.lifetime * 0.95);
          final canvas = TestRecordingCanvas();
          renderCue(feedback, canvas);
          expect(feedback.isRemoved, isFalse);
          expect(canvas.invocations, isNotEmpty);
        }
      });

      test('splash and chain draw an accent at every resolved position', () {
        final splash = CombatFeedbackComponent.splash(
          origin: Vector2(50, 50),
          radius: 48,
          positions: [Vector2(60, 55), Vector2(70, 60)],
          color: const Color(0xFFFFB84D),
        );
        final splashCanvas = TestRecordingCanvas();
        renderCue(splash, splashCanvas);
        // Splash area circle first, then one accent per resolved position.
        expect(
          splashCanvas.invocations
              .where((call) => call.invocation.memberName == #drawCircle)
              .map((call) => call.invocation.positionalArguments[0] as Offset)
              .toList(),
          [const Offset(50, 50), const Offset(60, 55), const Offset(70, 60)],
        );

        final chain = CombatFeedbackComponent.chain(
          positions: [Vector2(10, 10), Vector2(40, 30), Vector2(70, 60)],
          lifts: const [5, 10],
          color: const Color(0xFFD7B2FF),
        );
        final chainCanvas = TestRecordingCanvas();
        renderCue(chain, chainCanvas);
        // The chain polyline is a drawPath; its circles are accents only.
        expect(
          chainCanvas.invocations
              .where((call) => call.invocation.memberName == #drawCircle)
              .map((call) => call.invocation.positionalArguments[0] as Offset)
              .toList(),
          [
            drawnAt(10, 10, lift: 5),
            drawnAt(40, 30, lift: 10),
            drawnAt(70, 60),
          ],
        );
        // The chain polyline itself is drawn as a single path through the
        // resolved sequence — not only the accent circles.
        expect(
          chainCanvas.invocations.where(
            (call) => call.invocation.memberName == #drawPath,
          ),
          hasLength(1),
        );
      });

      test('destruction burst and core mark draw different geometry', () {
        final destroyed = CombatFeedbackComponent.enemyDestroyed(
          origin: Vector2(10, 10),
          radius: 20,
        );
        final core = CombatFeedbackComponent.coreImpact(
          origin: Vector2(10, 10),
          radius: 20,
        );
        final destroyedCanvas = TestRecordingCanvas();
        final coreCanvas = TestRecordingCanvas();
        renderCue(destroyed, destroyedCanvas);
        renderCue(core, coreCanvas);

        Path singleDrawnPath(TestRecordingCanvas canvas) =>
            canvas.invocations
                    .singleWhere(
                      (call) => call.invocation.memberName == #drawPath,
                    )
                    .invocation
                    .positionalArguments[0]
                as Path;

        final burst = singleDrawnPath(destroyedCanvas);
        final mark = singleDrawnPath(coreCanvas);
        // Six open burst segments vs one closed four-point diamond; the
        // core mark also adds an accent ring circle the burst lacks.
        expect(burst.computeMetrics().length, 6);
        expect(mark.computeMetrics().length, 1);
        expect(burst.getBounds(), isNot(mark.getBounds()));
        expect(
          coreCanvas.invocations.where(
            (call) => call.invocation.memberName == #drawCircle,
          ),
          hasLength(1),
        );
        expect(
          destroyedCanvas.invocations.where(
            (call) => call.invocation.memberName == #drawCircle,
          ),
          isEmpty,
        );
      });

      final weaponAtOrigin =
          tiltedBoard.project(Offset.zero, height: tiltedBoard.snowHeight) +
          const Offset(8, -20);

      /// The beam from the weapon to [end] passes through [target].
      void expectThrough(Offset end, Offset target) {
        final beam = end - weaponAtOrigin;
        final toTarget = target - weaponAtOrigin;
        expect(beam.dx * toTarget.dy - beam.dy * toTarget.dx, closeTo(0, 1e-6));
      }

      test('each cue is drawn in one pass', () {
        List<int> drawnPerPass(CombatFeedbackComponent cue) {
          final passes = [for (var i = 0; i < 3; i++) TestRecordingCanvas()];
          cue
            ..renderLaneMarks(passes[0])
            ..renderSnowMarks(passes[1])
            ..renderAir(passes[2], tiltedBoard);
          return [
            for (final (index, canvas) in passes.indexed)
              if (canvas.invocations.isNotEmpty) index,
          ];
        }

        for (final cue in feedbacks()) {
          expect(drawnPerPass(cue), [
            switch (cue.kind) {
              CombatFeedbackKind.splash => 0,
              CombatFeedbackKind.levelUp => 1,
              _ => 2,
            },
          ], reason: cue.kind.name);
        }
      });

      test('kills, Hearth hits and flashes are drawn at their lift', () {
        for (final cue in [
          CombatFeedbackComponent.enemyDestroyed(
            origin: Vector2(80, 80),
            radius: 11,
            lift: 20,
          ),
          CombatFeedbackComponent.coreImpact(
            origin: Vector2(80, 80),
            radius: 11,
            lift: 20,
          ),
          CombatFeedbackComponent.impact(
            origin: Vector2(80, 80),
            lift: 20,
            color: const Color(0xFFE8F1FF),
          ),
        ]) {
          final canvas = TestRecordingCanvas();
          cue.renderAir(canvas, tiltedBoard);
          final moved = canvas.invocations
              .singleWhere((c) => c.invocation.memberName == #translate)
              .invocation
              .positionalArguments;
          final expected = drawnAt(80, 80, lift: 20);
          expect(moved, [expected.dx, expected.dy], reason: cue.kind.name);
        }
      });

      test('pierce beam stays on the firing ray when hits sit off-axis', () {
        // selectPierceTargets accepts enemies within pierceWidth of the firing
        // line, so resolved centers can be off the origin -> primary ray.
        final feedback = CombatFeedbackComponent.pierce(
          origin: Vector2.zero(),
          weaponOffset: const Offset(8, -20),
          beamTarget: Vector2(30, 0),
          beamTargetLift: 12,
          positions: [Vector2(30, 0), Vector2(60, 20)],
          color: const Color(0xFFE8F1FF),
        );
        final canvas = TestRecordingCanvas();

        renderCue(feedback, canvas);

        final beams = canvas.invocations
            .where((call) => call.invocation.memberName == #drawLine)
            .toList();
        expect(beams, hasLength(1));
        final beam = beams.single.invocation.positionalArguments;
        expect(beam[0], weaponAtOrigin);
        final beamEnd = beam[1] as Offset;
        // Straight through the primary target instead of bending toward the
        // off-axis hit, and carried past the farthest hit's projection.
        final target = drawnAt(30, 0, lift: 12);
        expectThrough(beamEnd, target);
        expect(
          (beamEnd - target).distance,
          greaterThan((drawnAt(60, 0) - drawnAt(30, 0)).distance),
        );

        final accents = canvas.invocations
            .where((call) => call.invocation.memberName == #drawCircle)
            .map((call) => call.invocation.positionalArguments[0] as Offset)
            .toList();
        expect(accents, [drawnAt(30, 0), drawnAt(60, 20)]);
      });

      test('pierce beam follows the primary-target ray when a closer hit sits '
          'off-axis', () {
        // selectPierceTargets sorts corridor hits by projection, so an
        // off-axis enemy nearer than the primary target resolves first.
        final feedback = CombatFeedbackComponent.pierce(
          origin: Vector2.zero(),
          weaponOffset: const Offset(8, -20),
          beamTarget: Vector2(60, 0),
          beamTargetLift: 12,
          positions: [Vector2(30, 20), Vector2(60, 0)],
          color: const Color(0xFFE8F1FF),
        );
        final canvas = TestRecordingCanvas();

        renderCue(feedback, canvas);

        final beams = canvas.invocations
            .where((call) => call.invocation.memberName == #drawLine)
            .toList();
        expect(beams, hasLength(1));
        final beam = beams.single.invocation.positionalArguments;
        expect(beam[0], weaponAtOrigin);
        final beamEnd = beam[1] as Offset;
        // The beam tracks the primary-target ray rather than rotating
        // toward the nearer off-axis hit.
        expectThrough(beamEnd, drawnAt(60, 0, lift: 12));
        expect(beamEnd.dx, greaterThan(60));
      });

      test('pierce draws no beam at a target drawn right on the weapon', () {
        final target = drawnAt(30, 0, lift: 12);
        final shooter = tiltedBoard.project(
          Offset.zero,
          height: tiltedBoard.snowHeight,
        );
        final feedback = CombatFeedbackComponent.pierce(
          origin: Vector2.zero(),
          weaponOffset: target - shooter,
          beamTarget: Vector2(30, 0),
          beamTargetLift: 12,
          positions: [Vector2(30, 0), Vector2(60, 0)],
          color: const Color(0xFFE8F1FF),
        );
        final canvas = TestRecordingCanvas();

        renderCue(feedback, canvas);

        Iterable<Symbol> calls(Symbol name) => canvas.invocations
            .map((call) => call.invocation.memberName)
            .where((member) => member == name);
        expect(calls(#drawLine), isEmpty);
        expect(calls(#drawCircle), hasLength(2));
      });

      test(
        'pierce draws only accents when the beam target sits on the origin',
        () {
          final feedback = CombatFeedbackComponent.pierce(
            origin: Vector2(10, 10),
            beamTarget: Vector2(10, 10),
            positions: [Vector2(10, 10)],
            color: const Color(0xFFE8F1FF),
          );
          final canvas = TestRecordingCanvas();

          renderCue(feedback, canvas);

          expect(
            canvas.invocations.where(
              (call) => call.invocation.memberName == #drawLine,
            ),
            isEmpty,
          );
          expect(
            canvas.invocations.where(
              (call) => call.invocation.memberName == #drawCircle,
            ),
            hasLength(1),
          );
        },
      );
    });
  });
}

void _renderToCanvas(CombatFeedbackComponent feedback) {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..translate(60, 80);
  renderCue(feedback, canvas);
  recorder.endRecording().dispose();
}
