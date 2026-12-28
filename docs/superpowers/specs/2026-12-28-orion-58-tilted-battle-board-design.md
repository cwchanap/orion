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
| Headroom above the top row | 1.45 cells | The tallest boss reaches 1.18 cells above the top row in Dead Foundry, so its body is never cut off |

1.45 cells is the most headroom that still gives 48 × 39 cells at 390 × 844. The boss's name and bars need about one more cell than that, so on Dead Foundry's first two cells they move below the body, which is what the placement rule already does when there is no room above.

## 3. Drawing

The game draws in three passes. Each component keeps its flat position and draws its own part in each pass. The game owns the order and the transforms.

| Pass | Contents | Shape |
| --- | --- | --- |
| 1. Ground | The three layers below | Squashed with the ground, so circles become ovals |
| 2. Upright | Members, enemies, gate and Hearth, back to front by board row position | Normal proportions |
| 3. Overlay | Faint enemy copies, then shots and hit effects (the Hearth-hit ring too, or the Hearth would hide it), then health bars, badges and boss names | Normal proportions |

The ground has two heights, so pass 1 draws three layers in this order:

| Layer | Contents |
| --- | --- |
| 1a. Terrain | The lane, then its banks |
| 1b. Marks at lane height | Danger and selection on route cells, gravity fields, splash effects, slow and corrosion rings, foot shadows of enemies and the Hearth |
| 1c. Marks at snow height | Cell outlines, placement and selection on buildable cells, range rings, rank rings, level-up ring, members' foot shadows |

- The banks come before the lane marks. Splashes, gravity fields and a slowed boss's ring are wider than the lane, so a bank drawn after them would cut a strip out of each one.
- Full-width grid lines would float over the sunken lane. Both of today's grids become outlines on the buildable cells only, as in the mockup.
- Enemy status rings are drawn with the health bars today. They move to the ground, and the bars stay in the overlay.

This extends what `renderTree` already does today for member rows. Component priorities and update order stay as they are.

**Lane and banks.** The backdrop is already a full-screen snow image, so it serves as the raised ground. Only the lane is drawn on top of it, as a cut into the snow.

- A bank shows wherever the cell to the north is not lane. This also gives the right result where two stretches touch in Aurora Gate and The Cold Heart.
- The lane runs from the gate to the left edge of the screen at any width. On a 320 pt screen the board is only about 153 pt wide, so this is more than four cells. The lane renderer therefore adds cells to the west of the route before it picks tiles. Past 24 cells, which only a board squeezed by an open panel reaches, the lane goes on as one plain strip. The tile rules stay as they are and give a straight tile on six stages and a corner on The Cold Heart, whose route starts by going south.
- While zoomed, the drawing area keeps its top and bottom limits but spans the full screen width. Otherwise the lane would stop just short of the edge.
- `BoardComponent` draws the lane and banks directly each frame, as it does with the path tiles today. There is no cached picture and no separate lane component.

**Depth.** On the same cell, the gate sorts behind anyone standing there and the Hearth sorts in front. Both move out of `BoardComponent` into one small component, used once for each, because they now sort with the characters.

**Enemies behind members.** After the upright pass, every enemy is drawn once more at about 26% opacity. No overlap test is needed: a visible enemy looks the same, and a hidden one shows through.

**Heights.** An enemy's position is now its feet, on the lane's centre line. Mid-body is halfway between its feet and head lines.

- A shot is drawn on a straight line from the weapon, on the snow, to the target's mid-body, by how much of the flight is done. Progress is the distance flown as a share of the distance flown plus the distance left to the target, so it follows a moving target. This replaces the 0.12-second glide, which would leave a kink now that the two ends are at different heights.
- A shot hits as soon as it is within the target's radius, or within one step of it, and is then removed. Its last drawn position is therefore short of the body, and in a slow frame it may not be drawn near the target at all. So every successful hit leaves a brief impact flash at the target's mid-body, saved at the moment of the hit. It is one new silent kind of the existing combat feedback, which is always drawn at least once. If the target is already gone, there is no flash. When a shot hits does not change.
- Chain lightning, beams and kill effects are drawn at mid-body height. Beams start at the weapon; a piercing beam runs to its nearest hit and then along the firing line, through everyone else it hits.
- Drones cruise at one fixed height and keep the short glide from the weapon. When a drone deals damage, the same impact flash appears at the mid-body of the enemy it damaged, which may not be the one it was launched at.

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

- One feet line and one head line (0.05) are enough for the seven bosses. Measured on the sheet, their feet range from 0.918 to 0.938 and their heads from 0.051 to 0.078, which is about 2 pt on screen at most.
- Enemy heads do differ, from 0.11 (elite) to 0.58 (crawler). Each enemy type therefore stores its own size and head line in the model layer, next to the type, as `Character` does with its weapon anchor. The pure rules can then use them without importing Flame. A contract test checks them against the nine images.
- Drawn size is separate from the enemy's `radius`. The radius decides when a shot hits, so it must not change. The bars, badges and status rings keep their current size, which also comes from the radius.
- Each catalog enemy type maps to its own sprite, through the stats-to-type lookup that `GameBalance` already has. Endless Watch keeps the catalog stats and scales health separately, so it gets the same sprites. Stats that match no catalog type fall back to the walker or the brute by health, as today.

## 4. Taps and anchors

**Which cell.** Read the point at snow height first. If that cell is not lane, it is the answer. If it is lane, read the point again at lane height. A tap on a bank then lands on the raised cell above it, as the ticket asks, with no special case. This was checked against the drawn picture on all 7 stages at 576,800 points with no mismatch.

**Order.** As today: during a wave an enemy comes first, then the cell, and an open buildable cell wins over a member's art that overlaps it. Bodies are now tested where they are drawn. If two enemies overlap, the one in front wins. A tap that misses every body goes to the nearest enemy within today's minimum touch size.

**Occupied cells.** A tap on an occupied cell selects the member standing there, even where the head of the member below covers it. That is today's rule and it stays. Two members can only overlap inside the upper one's cell: a member's art reaches 1.18 cells up, and the next lane cell starts at 1.21. So picking members needs no front-to-back order. Only drawing does.

**Anchors.** The member menu, guide callouts and tips already ask the game for a cell's screen position, so they follow the tilt without changes.

**One body box per enemy.** Four places work out an enemy's box from its radius today: bar height, boss name placement, the check that hides a boss's readouts when it is off screen, and the tap check while zoomed. All four will take the one box the enemy is drawn in, on screen. The bars then clear a tall elite and sit close to a crawler. The rule that keeps boss names inside the board area stays, and gains a left and right limit.

## 5. Screen fit

Measured in the running game, in build and in a wave:

| Screen | Board area | Cell today | Cell tilted |
| --- | --- | --- | --- |
| 390 × 844 | 374 × 536 | 45 × 45 | 48 × 39 |
| 430 × 932 | 414 × 624 | 52 × 52 | 53 × 43 |
| 320 × 568 | 304 × 204 | 17 × 17 | 18 × 15 |

- The 48 × 39 in the ticket needs the board's side margin to shrink from 8 to 3 pt, which is what the mockup uses. With 8 it would be 47 × 38. The member menu and the Fit button also move 5 pt closer to the edge.
- **Art may run off the sides, readouts may not.** Every route starts in the first column and ends in the last. There the gate runs about 15 pt past the left edge, as in the mockup, and a boss's body runs up to about 0.3 of a cell past the edge, which is less than a fifth of its width. A boss that has just come through the gate is clear of the edge in about 0.3 seconds on the six stages that start eastward. Making room for it would shrink the cells on every stage, so this is accepted. A boss's name and bars move sideways to stay inside the board area.
- At 320 × 568 the HUD and dock leave little room, so cells are small, as they are today. Zoom covers precise taps. Changing the HUD is not part of this ticket.

## 6. Modules

| Module | Change |
| --- | --- |
| `rules/board_projection.dart` | New. Owns the angle, heights, bounds and tap-to-cell rule. |
| `components/board_passes.dart` | New. The three passes in one function, and the small interface each component draws through. |
| `orion_defense_game.dart` | Hands its components to the passes; taps and anchors go through the projection. |
| `models/game_models.dart` | Size and head line for each enemy type, one shared set for bosses. One new lookup gives the type an enemy is drawn as. |
| `assets/game_enemy_sprites.dart` | New. Only loads the nine sprites. `pubspec.yaml` lists the folder. |
| `components/board_component.dart` | Draws the terrain and the board's own lane and snow marks. The gate and Hearth move out. |
| `components/board_endpoint_component.dart` | New. Draws the gate or the Hearth. |
| Enemy, member, shot, drone, field and effect components | Split their drawing by pass. Behavior stays the same. |
| `components/combat_feedback_component.dart` | New impact flash for shot and drone hits. |
| `rules/enemy_overlay_state.dart`, `rules/enemy_overlay_placement.dart` | Take the drawn body box instead of a radius. Boss readouts are also limited left and right. |
| `components/board_backdrop_component.dart` | New dusk-blue tint. |
| `ui/mission_chrome.dart` | Side margin 8 → 3. |

There is no new package, setting, string or art.

## 7. Risks

- **Tests are the largest part of the work.** `widget_test`, `orion_defense_game_test`, `enemy_component_test` and `member_tap_selection_test` rely on flat screen positions. `board_component_test`, `board_backdrop_component_test`, `enemy_overlay_test`, `enemy_overlay_placement_test`, `tower_component_test`, `projectile_component_test` and `drone_component_test` check drawing that changes here. They must move to the new geometry without weakening what they check. The smoke test in `integration_test/` already asks the game for positions, so it should pass unchanged, which differs from the ticket's note.
- **Range rings near banks.** A member's ring is drawn at snow height, so where it crosses the lane it sits up to a quarter of a cell high. The mockup does the same. It is accepted.
- **Missing enemy art.** If a sprite fails to load, the battle continues with the old sheet's sprite, like the member art fallback.
