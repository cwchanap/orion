# ORION-60: scenery, firelight and snowfall — implementation plan

**Plane:** [ORION-60](https://app.plane.so/cwchanap/browse/ORION-60/). **Design:** [spec](../specs/2026-12-31-orion-60-board-scenery-design.md).

One PR. The implementation lands on the same draft PR as these two documents.

**Start after ORION-59 is merged.** Then restore the DVC assets before running tests or builds. Do not commit any image. Screenshots go on the PR and the Plane ticket.

## Steps

Each step ends with a green test run for the files it touches.

1. **Baseline.** Capture all 7 routes at 390 × 844 and 320 × 568 with the existing `ORION_CAPTURE_DIR` helper. Fetch the mockups from the ticket.
2. **Art.** List the scenery folder in `pubspec.yaml`. Add the loader and a contract test for the eight images: present, bundled, 512 × 512 with transparency, feet on the agreed line.
3. **Layout.** Bring the mockup's list over, tests first: on every route, no piece reaches the grid or touches the lane west of the gate, and the routes differ only by the pieces they leave out.
4. **Scenery on the board.** Draw the pieces and shadows with the backdrop, under the board's zoom and pan and before the vignette. Tune sizes and positions with the real art.
5. **Light.** Add the ground glow to the gate and the Hearth, with the flicker on the Hearth.
6. **Snow and Reduced Motion.** Add the snowfall, then pass the Reduced Motion flag from the battle page to the game.
7. **Captures and docs.** Extend the capture helper with a zoomed view and a Reduced Motion view. Compare with the mockups and adjust. Update the architecture and asset notes in `CLAUDE.md` and the README asset table.

## Acceptance criteria

An agent runs all of these. The web build on one platform is enough, because nothing here is platform-specific.

**Automated tests**

- [ ] `flutter analyze` reports nothing new, and the full `flutter test` run passes.
- [ ] No rule or balance test changes.
- [ ] The layout test passes on all 7 routes (step 3), and the art contract test passes on all eight images.
- [ ] Scenery is drawn before the lane and the characters, and moves with the board when it zooms and pans.
- [ ] Each glow is centred on its own route's gate or Hearth on all 7 routes.
- [ ] Snow and flicker advance at the same rate at 1× and 3×, and stop while paused.
- [ ] With Reduced Motion on, two frames a second apart are identical on an idle board. Switching the setting during a battle takes effect without a restart.
- [ ] With every scenery image missing, a wave can still be played and cleared.
- [ ] The end-to-end smoke test in `integration_test/` passes in CI.

**End to end in the browser** (release web build, driven by Playwright MCP at 390 × 844 with touch)

- [ ] On Ember Road: deploy one member by tapping and one by dragging, including one in the top row in front of the trees, then start and clear a wave.
- [ ] Tapping a pine, a rock or a camp prop selects nothing and closes an open member menu, as bare snow does today.
- [ ] Zoom in, pan to each corner, deploy on a cell, then press Fit. The member stands on the chosen cell, and the scenery stays in place around the board throughout.
- [ ] With the browser set to reduced motion, no snow falls and the Hearth's glow is steady.
- [ ] The browser console shows no errors.

**Visual parity** (screenshots compared side by side with the ticket's mockups)

- [ ] Ember Road matches `tilted-even-rows-v2` in battle and while placing a member: treeline, foreground, warm and cold light, snowfall.
- [ ] All 7 routes at both sizes match `orion-60-scenery-routes-390` and `orion-60-scenery-routes-320` in placement and light. The art style follows the ORION-59 pack, not the stand-ins.
- [ ] On all 7 routes at both sizes, at fit and zoomed, no scenery covers a cell, the lane or its entrance, the gate or the Hearth.
- [ ] A dark enemy, a pale enemy and a member in the top row stand out from the trees behind them. Health bars and Dead Foundry's boss name are readable.
- [ ] While zoomed, no tree is cut off by a straight edge between the HUD and the dock.
- [ ] The final screenshots are on the PR and the Plane ticket.
