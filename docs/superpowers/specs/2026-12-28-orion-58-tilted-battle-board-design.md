# ORION-58: tilted 2.5D battle board — design

**Plane:** [ORION-58 · Orion: Tilt the battle board to a fixed 2.5D view](https://app.plane.so/cwchanap/browse/ORION-58/). Nothing blocks it. It blocks ORION-60 (scenery, firelight, snowfall).

**Baseline:** main `51ec56f`. **References** (ticket attachments): `tilted-even-rows-v2` is the target, `tilted-all-stages` shows the other six stages. The HTML source is in the ticket's links.

## 1. Goal and scope

The battle board is a straight-down grid with standing characters pasted on it. Show it from a fixed angle, leaning back 36°, so it reads as a place. The rules do not change.

**In scope**

- The tilted board: a sunken lane, raised snow with banks, dusk-blue ground.
- Members, enemies, the gate and the Hearth standing upright, sorted by depth, with a soft shadow at their feet.
- The nine enemy sprites from HPA-1283, which are in the repo but unused.
- Taps, drags, the member menu, guide callouts and tips in the tilted view.

**Non-goals**

- Pines, light and snowfall. They are in the mockup but belong to ORION-59 and ORION-60. The gate and Hearth keep the halos they have today.
- Any change to rules, ranges, speeds, balance, routes or saves.
- A camera angle the player controls, a different angle per stage, walk cycles, a 3D engine.
- Enemy pictures in the Codex and the stage briefing. They keep the old sprite sheet.
- A switch back to the flat view. The flat drawing code is replaced.

## 2. Main decision: the simulation stays flat

Positions, ranges, speeds and hits stay in today's flat board units, and the cell size stays the same. Only drawing and tap mapping change.

```
flat board point + height  →  tilt (new)  →  zoom and pan (BoardCamera, unchanged)  →  screen
```

The alternative was to move the simulation into tilted units. That would change every range and speed, so it is rejected.

### One owner for the angle

A new pure module, `rules/board_projection.dart`, is the only code that knows the angle and the snow height. It does five things:

- turns a flat point and a height into a tilted point, and back;
- gives the transform for drawing on the ground at a given height;
- gives the tilted board's bounds, which `BoardCamera` uses for fit and pan limits;
- finds the cell under a tilted point;
- gives each cell's anchor, which is on the snow for a buildable cell and in the lane for a route cell.

`BoardCamera` already works on any rectangle, so it needs no change. `BoardLayout` stays the owner of the flat grid for the simulation.

| Value | Setting | Effect |
| --- | --- | --- |
| Lean | 36° | A row is 0.81 of a cell high on screen |
| Snow height above the lane | 0.42 cell | Banks are 0.25 of a cell high on screen |
| Headroom above the top row | 1 cell | The tallest boss body fits in Dead Foundry's top row |

## 3. Drawing

The game draws in three passes. Each component keeps its flat position and draws its own part in each pass. The game owns the order and the transforms.

| Pass | Contents | Shape |
| --- | --- | --- |
| 1. Ground | Lane and banks, placement cells, selection, range rings, gravity and splash areas, level-up ring, slow and corrosion rings, rank rings, foot shadows | Squashed with the ground, so circles become ovals |
| 2. Upright | Members, enemies, gate and Hearth, back to front by board row position | Normal proportions |
| 3. Overlay | Faint enemy copies, then shots and hit effects, then health bars, badges and boss names | Normal proportions |

This extends what `renderTree` already does today for member rows. Component priorities and update order stay as they are.

**Lane and banks.** The backdrop is already a full-screen snow image, so it serves as the raised ground. Only the lane is drawn on top of it, as a cut into the snow.

- A bank shows wherever the cell to the north is not lane. This also gives the right result where two stretches touch in Aurora Gate and The Cold Heart.
- The lane runs from the gate to the left edge of the screen at any width. On a 320 pt screen the board is only about 153 pt wide, so this is more than four cells. The first tile therefore joins to the west, and the old start cap is no longer used.
- While zoomed, the drawing area keeps its top and bottom limits but spans the full screen width. Otherwise the lane would stop just short of the edge.
- The lane and banks do not change during a battle, so they are recorded once per layout.

**Depth.** On the same cell, the gate sorts behind anyone standing there and the Hearth sorts in front. Both move out of `BoardComponent` into their own component, because they now sort with the characters.

**Enemies behind members.** After the upright pass, every enemy is drawn once more at about 26% opacity. No overlap test is needed: a visible enemy looks the same, and a hidden one shows through.

**Heights.** An enemy's position is now its feet, on the lane's centre line. Shots keep their existing short glide from the weapon, but it now ends at the target's mid-body instead of its feet. Chain lightning, beams and kill effects also use mid-body height. Drones hover at one fixed height.

### Sizes

Sizes are in cells, for the square image. The feet line is a share of the image height.

| Art | Size | Feet line |
| --- | --- | --- |
| Members | 1.2, as today | bottom edge, as today |
| Enemies | 1.35 | 0.953 |
| All three brutes | 1.5 | 0.953 |
| Bosses | 1.8 | 0.93 |
| Gate | 1.75 wide (visible art) | bottom of the visible art |
| Hearth | 1.12 wide (visible art) | bottom of the visible art |

- One feet line is enough for the seven bosses. Measured on the sheet, they range from 0.918 to 0.938, which is under 1 pt on screen.
- Enemy heads do differ, from 0.11 (elite) to 0.58 (crawler). Each enemy type therefore stores its own head line, and the bars, tap area and mid-body point all come from it.
- Drawn size is separate from the enemy's `radius`. The radius decides when a shot hits, so it must not change. The bars, badges and status rings keep their current size, which also comes from the radius.
- Each catalog enemy type maps to its own sprite. Enemy stats that match no catalog type fall back to the walker or the brute by health, as today.

## 4. Taps and anchors

**Which cell.** Read the point at snow height first. If that cell is not lane, it is the answer. If it is lane, read the point again at lane height. A tap on a bank then lands on the raised cell above it, as the ticket asks, with no special case. This was checked against the drawn picture on all 7 stages at 576,800 points with no mismatch.

**Order.** As today: during a wave an enemy comes first, then the cell, and an open buildable cell wins over a member's art that overlaps it. Bodies are now tested where they are drawn. If two overlap, the one in front wins. Enemies keep today's minimum touch size.

**Anchors.** The member menu, guide callouts and tips already ask the game for a cell's screen position, so they follow the tilt without changes.

**Boss names.** The placement code derives the sprite's box from the radius today. It will take the real drawn box instead, so names and bars clear the taller art. The rule that keeps them inside the board area stays.

## 5. Screen fit

Measured in the running game, in build and in a wave:

| Screen | Board area | Cell today | Cell tilted |
| --- | --- | --- | --- |
| 390 × 844 | 374 × 536 | 45 × 45 | 48 × 39 |
| 430 × 932 | 414 × 624 | 52 × 52 | 53 × 43 |
| 320 × 568 | 304 × 204 | 17 × 17 | 19 × 15 |

- The 48 × 39 in the ticket needs the board's side margin to shrink from 8 to 3 pt, which is what the mockup uses. With 8 it would be 47 × 38. The member menu and the Fit button also move 5 pt closer to the edge.
- At 320 × 568 the HUD and dock leave little room, so cells are small, as they are today. Zoom covers precise taps. Changing the HUD is not part of this ticket.

## 6. Modules

| Module | Change |
| --- | --- |
| `rules/board_projection.dart` | New. Owns the angle, heights, bounds and tap-to-cell rule. |
| `orion_defense_game.dart` | Three drawing passes; taps and anchors go through the projection. |
| `components/board_component.dart` | Keeps placement, selection and range drawing. The lane and the markers move out. |
| Lane drawing, gate and Hearth | New small files under `components/`. |
| `assets/` enemy art loader | New. Nine sprites with their size and head line; `pubspec.yaml` lists the folder. |
| Enemy, member, shot, drone, field and effect components | Split their drawing by pass. Behavior stays the same. |
| Boss name placement | Takes the drawn box instead of a radius. |
| `components/board_backdrop_component.dart` | New dusk-blue tint. |
| `ui/mission_chrome.dart` | Side margin 8 → 3. |

There is no new package, setting, string or art.

## 7. Risks

- **Tests are the largest part of the work.** `test/widget_test.dart`, `orion_defense_game_test.dart` and `enemy_component_test.dart` work out flat screen positions by hand. They must move to the shared conversion, without weakening what they check. The smoke test in `integration_test/` already asks the game for positions, so it should pass unchanged, which differs from the ticket's note.
- **Range rings near banks.** A member's ring is drawn at snow height, so where it crosses the lane it sits up to a quarter of a cell high. The mockup does the same. It is accepted.
- **Missing enemy art.** If a sprite fails to load, the battle continues with the old sheet's sprite, like the member art fallback.
