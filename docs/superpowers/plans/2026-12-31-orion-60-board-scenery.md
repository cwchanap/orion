# ORION-60: scenery, firelight and snowfall — implementation plan

**Plane:** [ORION-60](https://app.plane.so/cwchanap/browse/ORION-60/). **Design:** [spec](../specs/2026-12-31-orion-60-board-scenery-design.md).

One PR. The implementation lands on the same draft PR as these two documents.

**Start after ORION-59 (draft PR #84) is merged.** Then restore the DVC assets before running tests or builds. Do not commit any image. Screenshots go on the PR and the Plane ticket.

## Steps

Each step ends with a green test run for the files it touches and for the existing suites named in it.

1. **Baseline.** Extend the existing `ORION_CAPTURE_DIR` helper first, so before and after are taken the same way. Inside its loop over all 7 routes and both sizes, add two zoomed views at the same fixed time: one panned to the entrance, one to the Hearth. Keep the boss shot. Wait for the gate and Hearth halos to finish before every capture, so an unfinished halo cannot pass for a change in light. Then capture the baseline and fetch the mockups from the ticket.
2. **Layout.** Bring the mockup's list into `rules/`, tests first: on every route, no drawn piece or shadow reaches the grid, the lane west of the gate, its bank or the painted rim, and the routes differ only by the pieces they leave out. The rim width moves into `rules/` so the test and the drawing share it. Dead Foundry's entrance is the tight case: the tall pine at (-3.7, 3.7) stays there, and moved 0.1 cell north it must be left out.
3. **Shared test images.** Before the game loads anything new, move the 13 repeated battle image lists into one shared list in `test/support/`. Each test keeps adding its own squad. The files are `widget_test`, `scene_parity_regression_test`, `board_camera_gestures_test`, `reset_confirmation_reachability_test`, `build_phase_update_test`, `l10n_layout_test` and `wave_progress_snapshot_test`.
4. **Art.** List the scenery folder in `pubspec.yaml`, add the loader, load it with the battle and add it to the shared list. Add a contract test like the enemy one: all eight images present and bundled, no other file in the folder, 512 × 512 with transparency, nothing visible on the image border, feet on the agreed line. Run the seven files from step 3.
5. **Scenery on the board.** Draw the pieces and shadows between the snow and the vignette, under the board's zoom and pan. Tune sizes and positions with the real art, then run the layout test from step 2 again.
6. **Light.** Add the ambient time and the Reduced Motion flag to the game, and pass the flag from the battle page, which combines both device signals (spec section 6) and gives the Settings sheet the same answer. Add the ground light step and the two glows, with the flicker on the Hearth. Update the check in `orion_defense_game_test` that limits how far the gate and Hearth draw: it must allow each glow's oval and still check the art itself. `board_endpoint_component_test` should pass unchanged.
7. **Snow.** Add the snowfall, driven by the same ambient time.
8. **Captures and docs.** Add a Reduced Motion view to the capture helper and capture everything again. The helper draws the board alone, so also take the running game, with its real HUD and dock, in build and during a wave at both sizes. The 320 × 568 dock height is an estimate in the spec: extend the foreground rows if bare snow shows above the real dock. Compare with the mockups and adjust; if a piece moves, run the layout test again. Update the architecture and asset notes in `CLAUDE.md` and the README asset table.

## Acceptance criteria

An agent runs all of these. The web build on one platform is enough, because the only difference between platforms is how a device reports reduced motion, and a widget test covers that.

**Automated tests**

- [ ] `dart format --output=none --set-exit-if-changed .` is clean, `flutter analyze` reports nothing new, the full `flutter test` run passes, and `flutter build web --release` succeeds.
- [ ] No rule or balance test changes.
- [ ] The layout test passes on all 7 routes with the final sizes and positions, and the art contract test passes on all eight images.
- [ ] Scenery is drawn before the lane and the characters, and moves with the board when it zooms and pans.
- [ ] The ground pass runs in the order lane and banks, light, lane marks. Each glow is centred on its own route's gate or Hearth on all 7 routes.
- [ ] Snow and flicker advance at the same rate at 1× and 3×, stop while paused, and do not restart when the board changes size.
- [ ] With Reduced Motion on, two frames a second apart are identical on an idle board.
- [ ] On one running battle, turning on only "reduce motion" (the iOS case) removes every flake and holds the Hearth's glow at its normal radius, and turning it off resumes both. The same holds for only "disable animations" (the Android case). The Settings sheet shows On in both cases.
- [ ] With every scenery image missing, a wave can still be played and cleared.
- [ ] The end-to-end smoke test in `integration_test/` passes in CI. The CI emulator has animations turned off, so this covers Reduced Motion only. Moving snow and flicker are covered by the tests above and the browser run below. The browser turns on both signals at once, so only the tests above cover the iOS case.

**End to end in the browser** (release web build, driven by Playwright MCP at 390 × 844 with touch)

- [ ] On Ember Road: deploy one member by tapping and one by dragging, including one in the top row in front of the trees, then start and clear a wave.
- [ ] Tapping a pine, a rock or a camp prop selects nothing and closes an open member menu, as bare snow does today.
- [ ] Zoom in, pan to each corner, deploy on a cell, then press Fit. The member stands on the chosen cell, and the scenery stays in place around the board throughout.
- [ ] At normal motion, snow falls and the Hearth's glow flickers, at the same pace at 1× and 3×.
- [ ] With the browser set to reduced motion, no snow falls and the Hearth's glow is steady.
- [ ] At 390 × 844 and at 320 × 568, screenshots of Ember Road with the real HUD and dock, in build and during a wave, show scenery down to the dock with no bare band above it.
- [ ] The browser console shows no errors.

**Visual parity** (screenshots compared side by side with the ticket's mockups)

- [ ] Ember Road matches `tilted-even-rows-v2` in battle and while placing a member: treeline, foreground, warm and cold light, snowfall.
- [ ] All 7 routes at both sizes match `orion-60-scenery-routes-390` and `orion-60-scenery-routes-320` in placement and light. The art style follows the ORION-59 pack, not the stand-ins.
- [ ] In the captures of all 7 routes at both sizes, at fit and zoomed to the entrance and to the Hearth, no scenery covers a cell, the lane or its entrance, the gate or the Hearth.
- [ ] A dark enemy, a pale enemy and a member in the top row stand out from the trees behind them. Health bars and Dead Foundry's boss name are readable.
- [ ] While zoomed, no tree is cut off by a straight edge between the HUD and the dock.
- [ ] The final screenshots are on the PR and the Plane ticket.
