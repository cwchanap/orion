# HPA-1172 follow-up: launch point per member, softer weapon flash — design

**Status:** approved in conversation on 2026-12-15 ("go with your picks"). This is an
amendment to [the HPA-1172 design](2026-12-13-hpa-1172-character-attack-animation-design.md),
which stays as written. It lands on the same branch and PR (#69).

## Intent

The final review of PR #69 left two visual notes. The weapon flash is a hard-edged disc
where the mockup shows a soft glow. And every member's shot, drone and flash appear at one
fixed point (24 % to the facing side, 45 % of the art height above the feet), which reads as
hip height for Mio because her strike frame holds the bottle far higher. The ticket's own
wording is "hand height"; the earlier design simplified that to a single point. This
amendment gives each member a launch point measured on their own strike frame and makes the
flash soft.

It also closes one test comment that overstates what its loop covers.

## Goals, non-goals, anti-goals

**Goals**

- A shot, a drone and the flash appear where the member's strike frame releases them.
- The flash reads as a soft glow, sized against the mockup.
- A strike frame re-posed so the stored point lands over empty art is caught by a test that
  says what to re-measure.
- Nothing else changes.

**Non-goals**

- Flash timing, duration and colour (still the member's shot colour).
- Combat physics, targeting, tap areas, idle art.
- Any other member naming or art cleanup.

**Anti-goals** (a failure even if the code works)

- Anything that changes when or whether a shot launches, or where its physics starts.
- A launch point computed from art pixels at runtime: it guesses, and a wrong guess is silent.
- A member's flash or shot appearing behind them relative to the target.

## Constraints carried over from the parent design

- Only how a projectile or drone is **drawn** starts at the launch point. Physical launch,
  targeting, collision, damage, piercing origin and timing stay at the feet. The drawn offset
  fades to zero over `T = min(0.12 s, distance / speed)`.
- The flash sits at weapon height on the facing side, in the member's existing projectile
  colour (`CombatColors.projectile`), shows only during F7's display window, and its
  strength decays to zero within that window.
- One mirror flag about the feet for chibi and frames. The ring, hit bounds and component
  transform never mirror.
- No save, snapshot, Flutter UI, balance, asset or SFX changes; no new dependencies.
- Evidence goes to the PR or Linear, not Git. Scratch work stays under `tmp/`.

## Approaches

**Launch point**

- **A. Keep the single fixed point** (parent design). Free, but Mio stays at hip height.
  Rejected by the owner.
- **B. One measured point per member**, stored on `Character` next to `facing`; the flash
  and the launch offset both derive from it through the one existing helper. **Chosen.** It
  matches "hand height", and the data is explicit and reviewable. Cost: twelve numbers to
  re-measure when a strike frame is re-posed — guarded by a test that fails with a
  re-measure hint.
- **C. Derive the point from F7's pixels at load.** No data to maintain, but it guesses
  (a sleeve or a weapon can be the farthest pixel) and a wrong guess is silent. Rejected.

**Flash**

- **Radial gradient fill in the existing paint.** **Chosen.** No blur pass, deterministic,
  assertable pixel by pixel.
- `MaskFilter.blur`: softer, but a blur pass per flashing member per frame on web, and the
  result is hard to assert.
- Several stacked translucent discs: visible banding.

**Stale test comment**

- **Pin the module offer in that test and reword the comment.** **Chosen.** The game already
  takes a `ModuleOfferPicker`, so a picker that never offers Heavy Caliber is a few lines
  and makes the comment's claim always true.
- Only reword the comment: leaves the test vacuous on the runs where Heavy Caliber is drawn.

## Decisions

Calls made while writing this are marked *my call*; the rest follows from the approval.

### 1. Data on `Character` (*my call* on names and units)

```dart
/// Share of the drawn art width from its centre toward the NATIVE strike side.
final double attackAnchorForward;
/// Share of the drawn art height above the art's bottom edge (the feet point).
final double attackAnchorUp;
```

Both are shares of `drawSize`, the drawn art square, because the art is drawn
bottom-centre-anchored at the feet. `forward` is positive toward the member's native strike
side and flips with the facing; `up` is always positive.

### 2. Measured points

Measured on frame 7 of each `assets/images/characters/<id>/attack.png` (cell coordinates
`(col,row)` in the 256 px cell, origin top-left, native facing). A vision-capable subagent
measured; the final reviewers check the marked-up sheet.

| Member | Native | F7 `(col,row)` | `forward` | `up` | What the point is | Confidence |
| -- | -- | -- | -- | -- | -- | -- |
| akane | left | (59, 200) | 0.268 | 0.219 | spear-tip ferrule, where the flame plume attaches | high |
| elena | right | (238, 48) | 0.432 | 0.812 | 2 px in front of the muzzle brake | high |
| haruto | right | (212, 88) | 0.330 | 0.656 | muzzle tip | high |
| hikari | left | (29, 115) | 0.385 | 0.551 | sun-mirror staff head centre | high |
| jin | left | (10, 243) | 0.459 | 0.051 | ice-blade tip | medium |
| kaito | left | (64, 53) | 0.248 | 0.793 | where the top lightning spark attaches to the rod collar | medium |
| mio | left | (25, 72) | 0.400 | 0.719 | mouth of the thrown bottle | high |
| ren | left | (61, 97) | 0.260 | 0.621 | centre of the extended palm | high |
| rin | right | (225, 81) | 0.381 | 0.684 | centre of the frost swirl the frame draws leaving the hand | medium |
| sayo | right | (198, 99) | 0.275 | 0.613 | arrow rest above the bow grip | medium |
| shiori | left | (17, 72) | 0.432 | 0.719 | syringe needle tip | high |
| tetsuo | right | (235, 65) | 0.420 | 0.746 | pointing-hand fingertip; no bay is drawn | medium |

Measurement rule: the muzzle, needle or blade tip for weapons; the centre of the releasing
palm for bare-hand shots; the point the art itself draws the shot leaving. Tetsuo's remote
and pack are both behind his centre line, so his point is the hand he points with — the only
candidate on his strike side. Every stored point is on an opaque pixel of its frame. The
reviewer's calibration of the sheet moved Kaito, Ren and Tetsuo a few pixels onto their
landmarks.

### 3. Helper and call sites

```dart
AttackAnchor attackWeaponAnchor({
  required Character character,
  required AttackFacing facing,
  required double drawSize,
});
// dx = (facing == right ? 1 : -1) * character.attackAnchorForward * drawSize
// dy = -character.attackAnchorUp * drawSize
```

Same return type. Two call sites, each passing the member: `TowerComponent._renderFlash`
(committed facing) and `OrionDefenseGame._launchProjectile` (candidate facing).

The launch point is character data, not frame data: a member whose grid failed to load still
draws shots and drones from their own point. The flash still needs a playback.

### 4. Art-contract guard (*my call*)

New test in `test/game/character_art_contract_test.dart`: for every member, within 6 px (at
the 256 px cell scale) of the stored point in F7 there is a pixel with alpha above 32. It
fails naming the member and the two fields to re-measure. It cannot catch a re-pose that
leaves other art within that radius, so a changed frame 7 is always re-measured by eye; the
test only catches a point left over empty art.

### 5. Flash paint (*my call* on the exact stops)

- `_flashRadiusFactor = 0.15` (outer radius, where the glow reaches zero). The mockup's glow
  is about 0.30 of the character's visible height across (Elena 27 px over 89 px, Haruto 25 px
  over 77 px), and the chibi fills 0.94–0.99 of its art square.
- Radial gradient in the shot colour with alpha `[strength, 0.55 × strength, 0]` at
  `[0, 0.87, 1.0]` of that radius: brightest at the centre, a gentle decline, then a
  quick drop at the rim with no hard edge. That is the profile read off the mockup
  (background removed: 1.0 at the centre, 0.86 at 33 % of the radius, 0.67 at 60 %,
  0.47 at 87 %, 0 at the edge).
- Centre, colour, timing and strength are unchanged.

### 6. Session-cap test

The game is built with a seeded real picker whose offers never lead with Heavy Caliber (the
one module that stretches the fire interval, × 1.10 to 2.75 s). The test helper takes the
first offered module that is not Emergency Salvage, so moving Heavy Caliber to the end of
each offer keeps it out of the test's picks. Candidates are never removed (the pool can equal
the offer size), and every other module only shortens the interval, so the test asserts the
bay's resolved interval is under the 2.6 s its loop spans, and the comment says why.

*Changed during implementation:* the first plan removed the module from the candidates,
which threw `Not enough eligible Field Modules.` when the pool equaled the offer size, and
pinned exactly 2.5 s, which is unreachable because the seeded draws pick interval reducers
(× 0.85, × 0.92, × 0.88).

## What is left to the builder

- Exact doc comments, test wording and local names.
- Where the new test double sits in the test file.

## Verification

- Unit and component tests as the plan lists; the full suite, analyzer and formatter.
- Reviewers check the marked-up sheet of all twelve strike frames against the table.
- A fresh web capture at 390×844 of the new build beside the previous build, judged by the
  final reviewers, never by the implementer or the controller.
