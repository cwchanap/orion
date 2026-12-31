# ORION-60: scenery, firelight and snowfall — design

**Plane:** [ORION-60 · Orion: Add scenery, firelight and snowfall to the 2.5D battle board](https://app.plane.so/cwchanap/browse/ORION-60/).

**Blocked by:** ORION-59, the [Art] scenery pack, still Todo. ORION-58, the tilted board, is done.

**Baseline:** main `38cfd47`. **References** (on the ticket): `tilted-even-rows-v2` is the target look. `orion-60-scenery-mockup.html` and its three captures show this design on all 7 routes at 390 × 844 and 320 × 568, with drawn stand-ins for the art.

## 1. Goal and scope

The tilted board floats on empty snow. Put a winter camp around it: pines, rocks and camp props, light from the Hearth and the gate, and falling snow. Nothing about play changes.

**In scope**

- Scenery around the board on every route, from one shared layout.
- A warm, flickering glow at the Hearth and a cold, steady one at the gate.
- Snowfall.
- Reduced Motion turns off the snowfall and the flicker.

**Non-goals**

- Scenery per route, weather that affects play, day and night.
- Shaders, a lighting engine, or characters that change colour in the light.
- New art, strings, settings or packages. The snow banks, ground colour and today's halos around the gate and Hearth stay as they are.

## 2. Main decision: scenery belongs to the ground

All scenery is drawn with the backdrop, before the lane and before any character.

```
snow → scenery → vignette → lane and banks → light → shadows, rings and ground effects → characters → shots and readouts → snowfall
```

- **It cannot cover anything that matters.** The lane, gate, Hearth, characters and bars are always painted after it.
- **One layer replaces the ticket's two.** The ticket draws the foreground pieces after the characters. Every foreground piece starts below the last row, so it never meets a character and the picture is the same.
- **It is not cut off when zoomed.** The board's own drawing is clipped between the HUD and the dock while zoomed. The backdrop is not, so the trees run on under the HUD and the dock, as the snow does.
- **It gets the vignette.** Trees in the corners darken with the ground, so members and enemies stay the brightest things on screen.

Scenery is not a tap target. Taps already resolve through the board's cells and characters only, so nothing changes there.

## 3. Layout

One list of pieces, kept as plain data next to the board drawing. Each entry has a piece, its feet position in flat board cells, and its size in cells. The projection from ORION-58 places it, and the same zoom and pan as the board apply.

Because the list is in board cells, one check per route covers every screen size and zoom level. A piece with no room is off screen or under the chrome.

| Area | Contents |
| --- | --- |
| Behind the board | Two rows of pines, feet above the top row |
| West and east | Pines and rocks, with crates, a lantern post and a palisade on the east side, where every route ends |
| Below the board | Short pines, rocks and a second set of camp props, tops below the last row |

Rules that the list must meet on every route:

- No piece, with its shadow, reaches into the 8 × 12 grid as it is drawn.
- No piece touches the lane west of the gate. Pieces that would are left out for that route.

The mockup's list has 94 pieces and meets both rules on all 7 routes; each route leaves out 3 to 6 of them. It is the starting point. Sizes are tuned once the real art is in.

**There is more room below than the ticket says.** The dock gets shorter during a wave, but the board does not move. At 390 × 844 that opens about 95 pt below the grid, against about 20 pt in build. At 320 × 568 the cells are much smaller, so the same kind of gap is about eight cells deep (estimated from the 390 dock). The list therefore goes on that far below the grid.

**Art contract.** From ORION-59: eight transparent 512 × 512 images, feet at y = 488, no shadow. The game draws a soft oval shadow in the same colour as the characters' shadows. File names follow whatever the pack ships.

## 4. Light

The gate and the Hearth each draw their own glow on the ground, as part of the component they already have. It is one soft radial gradient that brightens what is under it, and it lies flat, so it becomes an oval.

| | Colour | Radius | Motion |
| --- | --- | --- | --- |
| Hearth | Orange | 3.6 cells | Radius varies by about 5% |
| Gate | Cyan | 2.3 cells | None |

The glow comes after the lane and before the characters. It lights the snow, the lane and nearby trees, and it never washes out a character or a health bar. Both glows follow the route's own gate and Hearth.

## 5. Snowfall

About 60 small white flakes over the whole battlefield, fixed to the screen, so zoom does not change them. They are drawn last, under the HUD and the dock. Each flake's place is worked out from its number and the elapsed time, so there are no particles to create, track or clear.

Snowfall and flicker use real time, not battle speed: 3× does not turn the snow into a storm. Both stop while the battle is paused, because the game already stops its clock then.

## 6. Reduced Motion

The setting follows the device. The battle page passes it to the game when the battle starts and whenever it changes, the same way it passes the language. With it on, no snow falls and the Hearth's glow is steady. Scenery and light stay.

## 7. Modules

| Module | Change |
| --- | --- |
| `components/board_scenery.dart` | New. The shared list, and the rule that drops pieces from a route's entrance lane. |
| `components/board_scenery_component.dart` | New. Draws the pieces and their shadows. |
| `components/snowfall_component.dart` | New. Draws the flakes. |
| `assets/game_scenery_sprites.dart` | New. Loads the eight images, like `GameEnemySprites`. A missing image is skipped. |
| `components/board_endpoint_component.dart` | Adds the ground glow and the Hearth's flicker. |
| `orion_defense_game.dart` | Loads the art, draws scenery and snow at their two places, and holds the Reduced Motion flag. |
| `ui/orion_game_page.dart` | Passes the Reduced Motion flag. |
| `pubspec.yaml` | Lists the scenery folder. |

`BoardProjection`, `BoardCamera` and everything in `rules/` stay unchanged.

## 8. Risks and accepted limits

- **The art is not ready.** The code cannot be finished before ORION-59 merges, because there is nothing to load and the final sizes and positions depend on the real images.
- **Light stops with the board while zoomed.** During a wave, the board's drawing already ends a little above the shorter dock when zoomed in. The glow ends at that same line, together with the lane and the characters. Removing the line means changing the zoom clip, which is not part of this ticket.
- **Range rings can cross the trees.** A ring from a member near an edge is drawn over nearby scenery. This keeps the range readable.
- **Drawing cost.** The small screen shows the most pieces, about 90 small images from eight files. If a phone stutters, cache the scenery as one picture.
