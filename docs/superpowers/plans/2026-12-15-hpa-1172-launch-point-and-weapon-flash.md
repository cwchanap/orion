# HPA-1172 launch point and weapon flash Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give each member a launch point measured on their own strike frame (shared by the flash and the drawn shot/drone offset) and make the weapon flash a soft glow sized against the mockup.

**Architecture:** Two shares stored per `Character` feed the one existing `attackWeaponAnchor` helper; its two call sites pass the member. The flash keeps its paint object and gains a radial gradient. One game test gets a seeded module picker that never offers the interval-stretching module.

**Tech Stack:** Dart ^3.12.0, Flutter, Flame ^1.37.0. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-15-hpa-1172-launch-point-and-weapon-flash-design.md` (amends `docs/superpowers/specs/2026-12-13-hpa-1172-character-attack-animation-design.md`)

## Global Constraints

- Only how a projectile or drone is **drawn** starts at the launch point. Physical launch, targeting, collision, damage, piercing origin and timing stay at the feet. The drawn offset fades to zero over `T = min(0.12 s, distance / speed)`.
- The flash sits at weapon height on the facing side, in the member's existing projectile colour (`CombatColors.projectile`), shows only during F7's display window, and its strength decays to zero within that window. Flash timing, duration and colour are unchanged.
- One mirror flag about the feet for chibi and frames. The ring, hit bounds and component transform never mirror.
- No save, snapshot, Flutter UI, balance, asset or SFX changes; no new dependencies; no new player-facing text.
- Launch-point data: `dx = (facing == right ? 1 : -1) * character.attackAnchorForward * drawSize`, `dy = -character.attackAnchorUp * drawSize`.
- Flash: outer radius `0.15 * drawSize`, alpha stops `[strength, 0.55 * strength, 0]` at `[0, 0.87, 1.0]` of that radius.
- Evidence goes to the PR or Linear, not Git. Scratch work stays under `tmp/`.
- Before running anything: `dvc checkout` must be clean (`dvc status --json` == `{}`) so tests decode the real character art.

## Review Focus

- A strike frame re-posed so the stored point no longer touches art → Task 1's art-contract test fails naming the member and the two fields to re-measure.
- A left-facing member mirrored versus native → only `dx` changes sign; Task 1's helper tests.
- A member whose attack grid failed to load (no frames) → drawn shots still leave from that member's own point; Task 1 pins `attackFrames == null` inside the existing launch-offset test.
- The flash part-way through F7's window → the glow scales with the current strength; Task 2's glow test samples the centre again after one small `update`.
- The fastest attackers (strike-only timelines) → still get the glow at their own point; Task 2's glow test checks Haruto at a 0.1 s interval.

---

### Task 1: Launch point per member

**Files:**
- Modify: `lib/game/models/game_models.dart` (`enum Character`, ~lines 74–150: two fields, twelve values)
- Modify: `lib/game/rules/attack_animation.dart:48-66` (`attackWeaponAnchor`)
- Modify: `lib/game/components/tower_component.dart:303` (flash call site)
- Modify: `lib/game/orion_defense_game.dart:1338` (launch-offset call site)
- Modify: `AGENTS.md` (Assets section: one sentence)
- Test: `test/game/attack_animation_test.dart` (replace the `attackWeaponAnchor` group, lines 44–71)
- Test: `test/game/character_art_contract_test.dart` (one new test next to the feet-line test)
- Test: `test/game/orion_defense_game_test.dart` (three `attackWeaponAnchor` calls: ~7905, ~7986, ~8060)
- Test: `test/game/tower_component_test.dart:935-978` (flash sample coordinates)

**Interfaces:**
- Consumes: nothing from earlier tasks.
- Produces:
  - `Character.attackAnchorForward` (`double`, share of the drawn art width toward the native strike side) and `Character.attackAnchorUp` (`double`, share of the drawn art height above the art's bottom edge).
  - `AttackAnchor attackWeaponAnchor({required Character character, required AttackFacing facing, required double drawSize})` — the `facing`/`drawSize` parameters and the `({double dx, double dy})` return type are unchanged.

- [ ] **Step 1: Replace the helper tests in `test/game/attack_animation_test.dart`**

Replace the whole `group('attackWeaponAnchor', …)` with:

```dart
  group('attackWeaponAnchor', () {
    test("uses the member's own strike-frame point on the facing side", () {
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      expect(anchor.dx, closeTo(0.400 * 63, 1e-9));
      expect(anchor.dy, closeTo(-0.719 * 63, 1e-9));
    });

    test('left-facing mirrors the dx sign only', () {
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.left,
        drawSize: 63,
      );
      expect(anchor.dx, closeTo(-0.400 * 63, 1e-9));
      expect(anchor.dy, closeTo(-0.719 * 63, 1e-9));
    });

    test('scales with the drawn art size', () {
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 40,
      );
      expect(anchor.dx, closeTo(16.0, 1e-9));
      expect(anchor.dy, closeTo(-28.76, 1e-9));
    });

    test('members differ: measured points, not one shared constant', () {
      final tetsuo = attackWeaponAnchor(
        character: Character.tetsuo,
        facing: AttackFacing.right,
        drawSize: 256,
      );
      expect(tetsuo.dx, closeTo(0.436 * 256, 1e-9));
      expect(tetsuo.dy, closeTo(-0.746 * 256, 1e-9));
      final akane = attackWeaponAnchor(
        character: Character.akane,
        facing: AttackFacing.left,
        drawSize: 256,
      );
      expect(akane.dx, closeTo(-0.268 * 256, 1e-9));
      expect(akane.dy, closeTo(-0.219 * 256, 1e-9));
    });

    test('every stored launch point lies inside the drawn art square', () {
      for (final character in Character.values) {
        expect(
          character.attackAnchorForward,
          inInclusiveRange(-0.5, 0.5),
          reason: character.name,
        );
        expect(
          character.attackAnchorUp,
          inInclusiveRange(0, 1),
          reason: character.name,
        );
      }
    });
  });
```

- [ ] **Step 2: Add the art-contract test in `test/game/character_art_contract_test.dart`**

Add two constants beside `_feetTolerance`: `const _launchPointTolerance = 6;` and
`const _launchAlphaFloor = 32;`. Add this test right after
`'every attack frame has a transparent 1px border, visible art and the chibi's feet line'`:

```dart
    test('every member launch point touches its strike frame (F7) art', () async {
      for (final character in Character.values) {
        final key = '${character.name}/attack.png';
        // forward is toward the NATIVE strike side; F7 is grid column 2, row 1.
        final sign = character.facing == AttackFacing.right ? 1.0 : -1.0;
        final cx = 2 * _attackCell +
            _attackCell / 2 +
            sign * character.attackAnchorForward * _attackCell;
        final cy = 1 * _attackCell +
            _attackCell -
            character.attackAnchorUp * _attackCell;
        var found = false;
        await _decodeFrame(
          key,
          width: _attackGridSide,
          height: _attackGridSide,
          checkPixels: (rgba) {
            for (var dy = -_launchPointTolerance; dy <= _launchPointTolerance; dy++) {
              for (var dx = -_launchPointTolerance; dx <= _launchPointTolerance; dx++) {
                final x = cx.round() + dx;
                final y = cy.round() + dy;
                final alpha = rgba.getUint8((y * _attackGridSide + x) * 4 + 3);
                if (alpha > _launchAlphaFloor) found = true;
              }
            }
          },
        );
        expect(
          found,
          isTrue,
          reason:
              '$key frame 7 has no art within $_launchPointTolerance px of the '
              'stored launch point (${cx.toStringAsFixed(1)}, '
              '${cy.toStringAsFixed(1)}); re-measure '
              'Character.${character.name}.attackAnchorForward and '
              'attackAnchorUp on the strike frame',
        );
      }
    });
```

- [ ] **Step 3: Update the existing call sites in tests**

`test/game/orion_defense_game_test.dart`:
- `expectedAnchor` (~7905): call `attackWeaponAnchor(character: tower.placedTower.character, facing: tower.facing, drawSize: tower.drawSize)`.
- ~7986 and ~8060: add `character: tower.placedTower.character` and use `drawSize: tower.drawSize`.
- In the launch-offset test that uses `expectedAnchor` the members have no loaded frames; pin that condition beside the first `expectedAnchor` assertion: `expect(tower.attackFrames, isNull, reason: 'the launch point is character data, not frame data');`

`test/game/tower_component_test.dart` ('successful opposite-side launch commits facing, flashes that side, …'): replace the two hard-coded flash samples by positions derived from the helper, and update the comment to say the anchor is Mio's measured point for the committed RIGHT facing:

```dart
      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      final flashSide = _pixelIn(
        data,
        140,
        (55 + anchor.dx).floor(),
        (75 + anchor.dy).floor(),
      );
      // At least 97 % flash over the red art, now and after Task 2's glow.
      expect(flashSide.r, greaterThanOrEqualTo(250));
      expect(flashSide.g, greaterThanOrEqualTo(176));
      expect(flashSide.b, greaterThanOrEqualTo(70));
      expect(_pixelIn(data, 140, 40, 47), isNot(rocketFlash));
```

- [ ] **Step 4: Run the tests to verify they fail**

Run: `flutter test test/game/attack_animation_test.dart test/game/character_art_contract_test.dart`
Expected: FAIL to compile — `character` is not a named parameter of `attackWeaponAnchor`, and `attackAnchorForward`/`attackAnchorUp` are undefined.

- [ ] **Step 5: Add the data, the helper parameter and the two call sites**

In `lib/game/models/game_models.dart`, add to `enum Character` two `required` `final double` fields with these doc comments and values:

```dart
  /// Share of the drawn art width from its centre toward the NATIVE strike
  /// side — where the member's frame 7 releases the shot. Measured on the
  /// strike frame; re-measure when that frame is re-posed (the art contract
  /// test fails with a hint until you do).
  final double attackAnchorForward;

  /// Share of the drawn art height above the art's bottom edge (the feet
  /// point) for the same frame-7 launch point.
  final double attackAnchorUp;
```

| Member | `attackAnchorForward` | `attackAnchorUp` |
| -- | -- | -- |
| akane | 0.268 | 0.219 |
| elena | 0.432 | 0.812 |
| haruto | 0.330 | 0.656 |
| hikari | 0.385 | 0.551 |
| jin | 0.459 | 0.051 |
| kaito | 0.287 | 0.793 |
| mio | 0.400 | 0.719 |
| ren | 0.279 | 0.629 |
| rin | 0.381 | 0.684 |
| sayo | 0.275 | 0.613 |
| shiori | 0.432 | 0.719 |
| tetsuo | 0.436 | 0.746 |

In `lib/game/rules/attack_animation.dart`, give `attackWeaponAnchor` the `character` parameter and the Global Constraints formula; rewrite its doc comment (the point is the member's own frame-7 launch point, in art-square shares).

Pass the member at both call sites: `placedTower.character` in `TowerComponent._renderFlash`, `tower.placedTower.character` in `OrionDefenseGame._launchProjectile`.

- [ ] **Step 6: Run the focused tests to verify they pass**

Run: `flutter test test/game/attack_animation_test.dart test/game/character_art_contract_test.dart test/game/tower_component_test.dart`
Expected: PASS.
Run: `flutter test test/game/orion_defense_game_test.dart --name "launch render offset"`
Expected: PASS.

- [ ] **Step 7: Note the re-measure rule in `AGENTS.md`**

In the Assets section, directly after the sentence about `OrionArt` descriptors resolving portrait, face and chibi, add one sentence: each `Character` stores its frame-7 launch point (`attackAnchorForward`/`attackAnchorUp`); re-posing a frame 7 means re-measuring that member, and `character_art_contract_test.dart` fails with a re-measure hint until you do.

- [ ] **Step 8: Gates**

Run: `dart format --output=none --set-exit-if-changed lib test integration_test` → exit 0.
Run: `flutter analyze` → "No issues found!".
Run: `flutter test` → all pass (the controller says which failure, if any, is known on this machine).

- [ ] **Step 9: Commit**

```bash
git add lib/game/models/game_models.dart lib/game/rules/attack_animation.dart lib/game/components/tower_component.dart lib/game/orion_defense_game.dart AGENTS.md test/game/attack_animation_test.dart test/game/character_art_contract_test.dart test/game/orion_defense_game_test.dart test/game/tower_component_test.dart
git commit -m "feat(HPA-1172): per-member strike-frame launch point"
```

---

### Task 2: Soft weapon flash

**Files:**
- Modify: `lib/game/components/tower_component.dart:131-133` (`_flashRadiusFactor` and its doc comment) and `:294-312` (`_renderFlash`)
- Test: `test/game/tower_component_test.dart` (one new test after 'successful opposite-side launch commits facing, flashes that side, …')

**Interfaces:**
- Consumes: `attackWeaponAnchor` with `character` (Task 1).
- Produces: nothing later tasks consume.

- [ ] **Step 1: Write the failing test**

```dart
    test('the flash is a soft glow: solid core, faded at 60 % of its radius, '
        'gone past its edge', () async {
      final chibiSource = await halfSplitImage();
      addTearDown(chibiSource.dispose);
      final gridSource = await frameGridImage();
      addTearDown(gridSource.dispose);
      final tower = playbackTower(
        target: enemyAt(50, 0),
        launch: (_, _) => true,
        chibi: Sprite(chibiSource),
        frames: sliceGrid(gridSource),
      );
      tower.update(0); // F7, strength 1.0, committed facing RIGHT (Mio mirrored)

      final anchor = attackWeaponAnchor(
        character: Character.mio,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      // Feet at (55, 75) under the (40, 60) translate, so the flash centre
      // is (80.2, 29.7). Samples run LEFT along row 30, where the mirrored
      // F7 art is opaque red (204, 34, 0): each sample reads as a blend of
      // the rocket flash (255, 184, 77) over that red.
      const radius = 0.15 * 63; // _flashRadiusFactor * drawSize
      var data = await _renderTransformed(
        tower,
        dx: 40,
        dy: 60,
        width: 140,
        height: 140,
      );
      ({int r, int g, int b, int a}) at(double t) =>
          _pixelIn(data, 140, (55 + anchor.dx - t * radius).floor(), 30);

      const full = at(0);
      expect(full.r, inInclusiveRange(250, 255));
      expect(full.g, inInclusiveRange(176, 184));
      expect(at(0.6).r, inInclusiveRange(235, 243));
      expect(at(0.6).g, inInclusiveRange(133, 141));
      expect(at(0.95).r, inInclusiveRange(216, 224));
      expect(at(0.95).g, inInclusiveRange(78, 86));
      expect(at(1.1), const (r: 204, g: 34, b: 0, a: 255));

      // Part-way through F7's window the whole glow scales with the
      // remaining strength, still over the same red art.
      tower.update(0.02);
      final strength = tower.attackFlashStrength;
      expect(strength, inExclusiveRange(0, 1));
      data = await _renderTransformed(
        tower,
        dx: 40,
        dy: 60,
        width: 140,
        height: 140,
      );
      final centre = _pixelIn(
        data,
        140,
        (55 + anchor.dx).floor(),
        (75 + anchor.dy).floor(),
      );
      // Blend is linear in alpha: the partial-strength centre sits between the
      // red art and the full-strength centre in proportion to the strength.
      expect(centre.r, closeTo(204 + strength * (full.r - 204), 2));
      expect(centre.g, closeTo(34 + strength * (full.g - 34), 2));

      // The fastest attackers (strike-only timeline) get the glow too.
      final haruto = playbackTower(
        character: Character.haruto,
        target: enemyAt(50, 0),
        launch: (_, _) => true,
        chibi: Sprite(chibiSource),
        frames: sliceGrid(gridSource),
        fireInterval: 0.1,
      );
      haruto.update(0);
      expect(haruto.attackFlashStrength, 1.0);
      final harutoAnchor = attackWeaponAnchor(
        character: Character.haruto,
        facing: AttackFacing.right,
        drawSize: 63,
      );
      data = await _renderTransformed(
        haruto,
        dx: 40,
        dy: 60,
        width: 140,
        height: 140,
      );
      final harutoCentre = _pixelIn(
        data,
        140,
        (55 + harutoAnchor.dx).floor(),
        (75 + harutoAnchor.dy).floor(),
      );
      // Mostly the laser shot colour (183, 247, 212) over the green art half.
      expect(harutoCentre.r, inInclusiveRange(168, 183));
      expect(harutoCentre.b, inInclusiveRange(199, 212));
    });
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/game/tower_component_test.dart --name "soft glow"`
Expected: FAIL — with the hard disc (radius `0.09 * 63` = 5.67), `at(0.6)` is 5.76 px from the centre: plain red art (204, 34, 0), outside the 235–243 range.

- [ ] **Step 3: Implement the glow**

In `tower_component.dart`: set `_flashRadiusFactor = 0.15` and update its doc comment (outer radius where the glow reaches zero; from the mockup's ~0.30 of the visible character height). In `_renderFlash`, fill `_flashPaint` with a radial `Gradient` centred on the anchor with that radius, colours `CombatColors.projectile(stats.type)` at alphas `[strength, 0.55 * strength, 0]` and stops `[0, 0.87, 1.0]`, then draw the same circle. No blur filter.

- [ ] **Step 4: Run the tests to verify they pass**

Run: `flutter test test/game/tower_component_test.dart`
Expected: PASS (every test, including the Task 1 flash-side test).

- [ ] **Step 5: Gates and commit**

Run the three gates from Task 1 Step 8, then:

```bash
git add lib/game/components/tower_component.dart test/game/tower_component_test.dart
git commit -m "feat(HPA-1172): soft radial weapon flash sized against the mockup"
```

---

### Task 3: Pin the module offer in the session-cap wind-up test

**Files:**
- Modify: `test/game/orion_defense_game_test.dart` (one new test double beside `_FixedModuleOfferPicker`, ~line 158; the test 'a session cap alone blocks wind-up: no frame, no turn, no launch, no sound', ~7704–7790)

**Interfaces:**
- Consumes: `ModuleOfferPicker`, `RandomModuleOfferPicker` (`lib/game/rules/module_offer_picker.dart`).
- Produces: nothing.

- [ ] **Step 1: Add the picker and use it**

Add beside `_FixedModuleOfferPicker` (the file already imports `dart:math` as `math` and the picker):

```dart
/// Offers what a seeded real picker would, minus [excluded] — for tests
/// whose timing depends on one module never being drawn.
final class _ExcludingModuleOfferPicker implements ModuleOfferPicker {
  _ExcludingModuleOfferPicker(this.excluded, math.Random random)
    : _inner = RandomModuleOfferPicker(random);

  final Set<RunModuleId> excluded;
  final RandomModuleOfferPicker _inner;

  @override
  List<RunModuleId> pick(List<RunModuleId> candidates, {required int count}) {
    return _inner.pick(
      [for (final id in candidates) if (!excluded.contains(id)) id],
      count: count,
    );
  }
}
```

In the test, pass the picker and pin the interval it relies on:

```dart
          gameFeedback: feedback,
          // Heavy Caliber is the one module that stretches a fire interval
          // (x1.10 -> 2.75 s); never offering it keeps the 2.6 s loop below
          // a full cooldown on every run.
          moduleOfferPicker: _ExcludingModuleOfferPicker(
            const {RunModuleId.heavyCaliber},
            math.Random(1172),
          ),
```

Right after `final tower = game.children.whereType<TowerComponent>().single;`:

```dart
        expect(tower.stats.fireInterval, 2.5);
```

Replace the comment above the 2.6 s loop with: "Tick past one full cooldown window (2.6 s spans the 2.5 s interval — the picker never offers Heavy Caliber — and stays under the 4 s drone lifetime, so the session stays full): the placed bay always has a live target but never a wind-up frame, turn, launch or sound."

- [ ] **Step 2: Run the test**

Run: `flutter test test/game/orion_defense_game_test.dart --name "a session cap alone blocks wind-up"`
Expected: PASS. If seed 1172 draws a module that breaks an unrelated assertion, use the next seed that passes and report it. If excluding the module ever leaves fewer candidates than `count` (`StateError: Not enough eligible Field Modules.`), move Heavy Caliber to the END of the candidate list instead of removing it and report that.

- [ ] **Step 3: Gates and commit**

Run the three gates from Task 1 Step 8, then:

```bash
git add test/game/orion_defense_game_test.dart
git commit -m "test(HPA-1172): pin module offers in the session-cap wind-up test"
```
