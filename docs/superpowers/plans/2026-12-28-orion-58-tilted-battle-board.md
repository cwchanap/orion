# ORION-58: tilted 2.5D battle board — implementation plan

**Plane:** [ORION-58](https://app.plane.so/cwchanap/browse/ORION-58/). **Design:** [spec](../specs/2026-12-28-orion-58-tilted-battle-board-design.md).

One PR. The implementation lands on the same draft PR as these two documents. No new art, packages or strings.

Restore the DVC assets before running tests or builds. Do not commit any image. Screenshots go on the PR and the Plane ticket.

## Steps

Each step ends with a green test run for the files it touches.

1. **Baseline.** Capture today's board at 390 × 844 and 320 × 568, in build, placing a member and in a wave. Fetch the two target mockups from the ticket.
2. **Projection module.** Add the pure conversion, the tilted bounds and the tap-to-cell rule, tests first:
   - points convert to the screen and back;
   - every cell on all 7 stages resolves to itself from its own anchor;
   - a tap on a bank resolves to the raised cell above it;
   - points off the board resolve to nothing, including the lane outside the gate.
3. **Game wiring.** Send fit, zoom, pan, taps, drags and cell anchors through the projection. Change the side margin to 3. Move the tests that compute flat screen positions to the shared conversion.
4. **Ground pass.** Add the lane cut, banks, lane extension to the screen edge and the dusk-blue tint. Move placement, selection, range, field, splash and status rings onto the ground.
5. **Upright pass.** Move the gate and Hearth into their own component. Sort them with members and enemies. Add foot shadows and the faint enemy copies.
6. **Enemy sprites.** Load the nine sprites and map each catalog type to its own. Anchor all enemies and bosses at the feet.
7. **Overlay pass.** Aim shots, chains, beams, drones and effects at mid-body. Place bars, badges and boss names from the drawn body. Pick enemies and members by their drawn bodies.
8. **Stage captures.** Extend the existing `ORION_CAPTURE_DIR` helper with a battle capture for all 7 stages at both sizes, with enemies on the route. Include a crawler directly behind a member, and a boss in Dead Foundry's top row.
9. **Docs.** Update the architecture notes in `CLAUDE.md`, and the README line that says the enemy sprites are not wired.

Steps 2 and 3 come first because every later step draws or taps through them.

## Acceptance criteria

An agent runs all of these. The web build on one platform is enough, because nothing here is platform-specific.

**Automated tests**

- [ ] `flutter analyze` reports nothing new, and the full `flutter test` run passes.
- [ ] The rule and balance tests pass with no changed expected numbers: `game_balance_test`, `game_session_test`, `enemy_logic_test`, `combat_effects_test`, `tower_targeting_test` and `stage_one_starters_win_test`.
- [ ] New tests cover the projection (step 2), depth order including the gate and Hearth, the sprite for each enemy type, shots ending at mid-body, and picking the front enemy when two overlap.
- [ ] Tapping and dropping onto a buildable cell picks that cell at fit, zoomed in and panned.
- [ ] The end-to-end smoke test in `integration_test/` passes in CI.

**End to end in the browser** (release web build, driven by Playwright MCP at 390 × 844 with touch)

- [ ] On Ember Road: deploy one member by tapping and one by dragging, start the wave, inspect an enemy, clear the wave, then open a member's menu and upgrade it.
- [ ] Zoom in, pan, deploy on a cell, then press Fit. The member stands on the chosen cell and the view returns to fit.
- [ ] The first-mission callouts, a contextual tip and the member menu point at the right cell.
- [ ] The browser console shows no errors.

**Visual parity** (screenshots compared side by side with the ticket's mockups)

- [ ] Ember Road matches `tilted-even-rows-v2` in battle and while placing a member: lean, cell size, lane and banks, ground colour, character sizes, shadows and ovals. Pines, light and snowfall are left out, because they belong to ORION-60.
- [ ] The other six stages match `tilted-all-stages` for route, banks, gate and Hearth. Aurora Gate and The Cold Heart have no bank between touching stretches.
- [ ] All 7 stages at 390 × 844 and 320 × 568 show the whole route, gate and Hearth, with nothing behind the HUD or the dock.
- [ ] A crawler directly behind a member can still be seen.
- [ ] Shots land on bodies. Bars, badges and boss names sit above the right enemy, and a boss in Dead Foundry's top row stays clear of the HUD.
- [ ] The final screenshots are on the PR and the Plane ticket.
