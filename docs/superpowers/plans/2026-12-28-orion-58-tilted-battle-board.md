# ORION-58: tilted 2.5D battle board — implementation plan

**Plane:** [ORION-58](https://app.plane.so/cwchanap/browse/ORION-58/). **Design:** [spec](../specs/2026-12-28-orion-58-tilted-battle-board-design.md).

One PR. The implementation lands on the same draft PR as these two documents. No new art, packages or strings.

Restore the DVC assets before running tests or builds. Do not commit any image. Screenshots go on the PR and the Plane ticket.

## Steps

Each step ends with a green test run for the files it touches. Steps 2 to 4 leave the board flat. Step 5 is the switch, and it moves the affected tests in the same step.

1. **Baseline.** Capture today's board at 390 × 844 and 320 × 568, in build, placing a member and in a wave. Fetch the two target mockups from the ticket.
2. **Pure modules and enemy art.** Nothing uses these yet.
   - Add the projection, tests first: points convert and convert back; every cell on all 7 stages resolves to itself from its own anchor; a tap on a bank resolves to the raised cell above it; points off the board resolve to nothing, including the lane outside the gate.
   - Add the size and head line of each enemy type, the sprite loader, and a contract test that checks the nine images: present, bundled, 512 × 512 with transparency, and matching the stored feet and head lines.
3. **Body box.** Make the bars, boss names, off-screen check and zoomed enemy taps take a body box. Pass today's box for now, so only a boss's name and bars near a side edge move: they now stay inside the board area left and right. Separate the status rings from the bars.
4. **Board split.** Separate the board's drawing into terrain, lane marks and snow marks. Restrict the grids to buildable cells. Move the gate and Hearth into their own component. Extend the lane to the west. Apply the dusk-blue tint and the 3 pt side margin.
5. **The switch.** Send fit, zoom, pan, taps, drags and cell anchors through the projection. Draw in the three passes, with banks, foot shadows and faint enemy copies. Stand enemies on their feet with the new sprites. Pick enemies front to back, and keep the occupied-cell rule for members. Aim shots, beams and effects at mid-body, and add the impact flash. Then check these through the running game, and fix what looks wrong before going on:
   - Ember Road and Dead Foundry at both sizes, with Dead Foundry's boss on the exact first frame after it spawns, at fit and at maximum zoom in the top left corner;
   - a tap on the lower member's head inside the upper member's cell;
   - a hit that does not kill a moving target, in normal steps and in one large step;
   - a drone whose target changes between launch and attack.
6. **Stage captures.** Extend the existing `ORION_CAPTURE_DIR` helper with a battle capture for all 7 stages at both sizes, with enemies on the route. Include a crawler directly behind a member, a boss in Dead Foundry's top row at fit and zoomed in, and the corner where the lane enters The Cold Heart. Adjust against the mockups.
7. **Full check and docs.** Run the full test suite and the browser check. Update the architecture notes in `CLAUDE.md`, and the README line that says the enemy sprites are not wired.

## Acceptance criteria

An agent runs all of these. The web build on one platform is enough, because nothing here is platform-specific.

**Automated tests**

- [x] `flutter analyze` reports nothing new, and the full `flutter test` run passes.
- [x] The rule and balance tests pass with no changed expected numbers: `game_balance_test`, `game_session_test`, `enemy_logic_test`, `combat_effects_test`, `tower_targeting_test` and `stage_one_starters_win_test`.
- [x] New tests cover the projection and the enemy art contract (step 2), depth order including the gate and Hearth, the sprite for each enemy type including in Endless Watch, the lane's first tile on all 7 stages, and picking the front one when two enemies overlap.
- [x] A shot starts at the weapon. A hit draws its flash at the mid-body of a moving target, also after one large step, on the same tick as the damage today. There is no flash when the target is gone.
- [x] A drone's flash lands on the enemy it damaged after a change of target. Its cadence and lifetime do not change.
- [x] A tap on an occupied cell selects that cell's member, even on the head of the member below. An open buildable cell stays a deploy target, and member art over the lane or off the board still selects the member.
- [x] On the first frame after a boss spawns in Dead Foundry, at fit and at maximum zoom in the top left corner, its name plate and bars are fully inside the board area in all three languages, and at least four fifths of its body is on screen.
- [x] Tapping and dropping onto a buildable cell picks that cell at fit, zoomed in and panned.
- [ ] The end-to-end smoke test in `integration_test/` passes in CI.

**End to end in the browser** (release web build, driven by Playwright MCP at 390 × 844 with touch)

- [x] On Ember Road: deploy one member by tapping and one by dragging, start the wave, inspect an enemy, clear the wave, then open a member's menu and upgrade it.
- [x] Zoom in, pan, deploy on a cell, then press Fit. The member stands on the chosen cell and the view returns to fit.
- [x] The first-mission callouts, a contextual tip and the member menu point at the right cell.
- [x] The browser console shows no errors.

**Visual parity** (screenshots compared side by side with the ticket's mockups)

- [x] Ember Road matches `tilted-even-rows-v2` in battle and while placing a member: lean, cell size, lane and banks, ground colour, character sizes, shadows and ovals. Pines, light and snowfall are left out, because they belong to ORION-60.
- [x] The other six stages match `tilted-all-stages` for route, banks, gate and Hearth. Aurora Gate and The Cold Heart have no bank between touching stretches.
- [x] All 7 stages at 390 × 844 and 320 × 568 show the whole route, gate and Hearth, with nothing behind the HUD or the dock.
- [x] A crawler directly behind a member can still be seen.
- [x] Shots land on bodies. Bars and badges sit just above the right enemy, for a crawler as well as an elite.
- [x] A boss in Dead Foundry's top row is not cut off at the top at either size, at fit or zoomed in. Only the small side overhang described in the spec is allowed. Its name and bars are readable and clear of the HUD and its body.
- [x] Status rings lie at the enemies' feet, rank rings lie at the members' feet, and splashes and gravity fields have no strip missing at a bank.
- [ ] The final screenshots are on the PR and the Plane ticket.
