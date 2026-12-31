# ORION-60: scenery, firelight and snowfall — design

**Plane:** [ORION-60 · Orion: Add scenery, firelight and snowfall to the 2.5D battle board](https://app.plane.so/cwchanap/browse/ORION-60/).

**Blocked by:** ORION-59, the [Art] scenery pack, in draft PR #84. ORION-58, the tilted board, is done.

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

The list and its rules are pure geometry, so they live in `rules/` beside the board layout, without Flame. Because the list is in board cells, one check per route covers every screen size and zoom level. A piece with no room is off screen or under the chrome.

| Area | Contents |
| --- | --- |
| Behind the board | Two rows of pines, feet above the top row |
| West and east | Pines and rocks, with crates, a lantern post and a palisade on the east side, where every route ends |
| Below the board | Short pines, rocks and a second set of camp props, tops below the last row |

Two rules hold on every route. Both compare what is drawn on the tilted board: the piece's whole upright image and its shadow, not just its feet, against the snow's edge *including its painted rim*. The rim is a line centred on that edge, so half of its width lies outside the cells. The layout and the board drawing share one rim width.

- No piece reaches into the 8 × 12 grid as drawn on the snow. This is not `BoardProjection.bounds`, which adds 1.45 cells of camera headroom above the board, where the treeline stands.
- No piece touches the lane west of the gate, the bank on its north side or the rim on either edge. Pieces that would are left out for that route. Checking the feet alone is not enough: the lane is painted after the scenery, so it would cut through the top of a tall pine standing south of it.

The mockup's list has 94 pieces and meets both rules on all 7 routes; each route leaves out 3 to 6 of them. Dead Foundry's entrance is the tightest fit: the tall pine south of it clears the rim by less than a tenth of a cell. The list is the starting point. Sizes are tuned once the real art is in.

**There is more room below than the ticket says.** The dock gets shorter during a wave, but the board does not move. At 390 × 844 that opens about 95 pt below the grid, against about 20 pt in build. At 320 × 568 the cells are much smaller, so the same kind of gap is about eight cells deep (estimated from the 390 dock). The list therefore goes on that far below the grid.

**Art contract.** From ORION-59: eight transparent 512 × 512 images, feet at y = 488, no shadow. The game draws a soft oval shadow in the same colour as the characters' shadows. File names follow whatever the pack ships.

## 4. Light

The gate and the Hearth each draw their own glow on the ground, as part of the component they already have. The ground pass gets one new step for it, `renderGroundLight`, right after the lane and its banks. Drawing the glow with today's lane marks instead would put it on top of the danger tint and the selection on lane cells. The glow is one soft radial gradient that brightens what is under it, and it lies flat, so it becomes an oval.

| | Colour | Radius | Motion |
| --- | --- | --- | --- |
| Hearth | Orange | 3.6 cells | Radius varies by about 5% |
| Gate | Cyan | 2.3 cells | None |

It lights the snow, the lane and nearby trees, and it never washes out a character or a health bar. Both glows follow the route's own gate and Hearth.

## 5. Snowfall

About 60 small white flakes over the whole battlefield, fixed to the screen, so zoom does not change them. They are drawn last, under the HUD and the dock. Each flake's place is worked out from its number and the elapsed time, so there are no particles to create, track or clear.

**One clock.** Snowfall and flicker use real time, not battle speed: 3× does not turn the snow into a storm. A component cannot keep this time itself, because the game speeds up the clock of everything inside it. The gate and Hearth are also rebuilt when the board changes size, which would reset their flicker. So the game keeps one ambient time. It adds the unscaled frame time while the battle is not paused and Reduced Motion is off, and hands the result to the glow and the snowfall when they draw.

## 6. Reduced Motion

The setting follows the device, which reports it in two different ways:

| Device | Flutter's "disable animations" | Flutter's "reduce motion" |
| --- | --- | --- |
| iOS, Reduce Motion | Off | On |
| Android, animations removed | On | Off |
| Web, reduced motion | On | On |

Checking only the first, as the game does today, would leave the snow falling on an iPhone. So the battle page works out one answer, on when either is on, and hands it to the game when the battle starts and whenever either changes. The second does not reach the page through `MediaQuery`, so the page also listens for accessibility changes. The Settings sheet shows the same answer. The menus keep their current check; changing their motion on iOS is not part of this ticket.

With it on, no snow is drawn and the Hearth's glow is steady at its normal radius, also when the setting changes in the middle of a battle. Scenery and light stay.

## 7. Modules

| Module | Change |
| --- | --- |
| `rules/board_projection.dart` | Owns the snow rim's width, beside the snow height. The projection itself does not change. |
| `components/board_component.dart` | Draws the rim with that shared width. |
| `rules/board_scenery.dart` | New, without Flame. The kinds of piece, the shared list, and the two rules from section 3. |
| `assets/game_scenery_sprites.dart` | New. Loads the eight images, like `GameEnemySprites`. A missing image is skipped. |
| `components/board_scenery_painter.dart` | New. Draws the pieces and their shadows. |
| `components/snowfall_painter.dart` | New. Draws the flakes for a given time. |
| `components/board_passes.dart` | Adds the ground light step between the lane and the marks. |
| `components/board_endpoint_component.dart` | Draws its glow in that step. Its foot shadow stays where it is. |
| `orion_defense_game.dart` | Loads the art, keeps the ambient time and the Reduced Motion flag, and calls the two painters. |
| `ui/orion_game_page.dart` | Works out the Reduced Motion flag from both device signals, and passes it to the game and the Settings sheet. |
| `pubspec.yaml` | Lists the scenery folder. |

The two painters are plain classes, not Flame components. The game draws its frame itself and never uses Flame's own drawing order, so a component would add mounting and a sped-up clock for nothing. Scenery is drawn between the snow and the vignette, under the board's zoom and pan. Snowfall is drawn last, without them.

The camera angle, the projection's results and `BoardCamera` stay unchanged.

## 8. Risks and accepted limits

- **The art is not ready.** The code cannot be finished before ORION-59 merges, because there is nothing to load and the final sizes and positions depend on the real images.
- **Light stops with the board while zoomed.** During a wave, the board's drawing already ends a little above the shorter dock when zoomed in. The glow ends at that same line, together with the lane and the characters. Removing the line means changing the zoom clip, which is not part of this ticket.
- **Range rings can cross the trees.** A ring from a member near an edge is drawn over nearby scenery. This keeps the range readable.
- **More tests are affected than the feature suggests.** The game waits for its images when it loads, so 13 image lists in 7 test files must include the scenery or those tests stall. They get one shared list. One existing test also limits how far the gate and Hearth may draw, and the glow goes further.
- **Drawing cost.** The small screen shows the most pieces, about 90 small images from eight files. If a phone stutters, cache the scenery as one picture.
