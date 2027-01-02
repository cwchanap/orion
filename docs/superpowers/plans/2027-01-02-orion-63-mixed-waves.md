# ORION-63: mixed enemy waves — implementation plan

**Plane:** [ORION-63](https://app.plane.so/cwchanap/browse/ORION-63/). **Design:** [spec](../specs/2027-01-02-orion-63-mixed-waves-design.md).

One PR. The implementation lands on the same draft PR as these two documents. Restore the DVC assets before running tests. Do not commit any image.

## Steps

1. **Catalog test first.** In `orion_campaign_test.dart`, walk the six later routes: waves 1 and 2 have exactly one group, and waves 3 to 8 have at least two groups of different enemy types, not counting the boss. Each later group's start delay equals the longer of its own and the previous group's spawn interval, and the boss's delay stays 2.5 seconds. Check the exact values: a rule that only copies the previous interval is too short at 10 of the 38 boundaries. In the same step, add a test to `orion_defense_game_test.dart` that runs Frozen Rail Yard's wave 3 through the real game loop in small updates. The fifth basic enemy is due at 3.40 seconds and the first ice-shelled one at 4.30: just before 4.30 there are five enemies, just after it six. Both tests fail until step 2.
2. **The tables.** In `orion_campaign.dart`, let the wave helper take a list of groups per wave, and enter the two tables from the spec. The helper also sets the gap between groups from spec section 3. Ember Road, clear bonuses, spawn intervals and the boss delay stay as they are.
3. **Old counts in four tests.**
   - `stage_modifier_rules_test.dart`: the swarm bonus on Sunken Depot is 331 gold instead of 253, in the check and in the test's name.
   - `mission_chrome_test.dart`: three tests look for "x10" in Dead Foundry's boss wave. It now has two groups of 7, so "x7" appears twice.
     - Normal text (360 wide): both "x7" and the boss's "x1" are inside the screen.
     - 3× text (320 and 360 wide): only the first "x7" has to be visible before scrolling. In the 360 wide test, the second "x7" can be scrolled into view, like "x1" and "SCRAP-PLATED" today.
4. **Tighter battle proof.** In `stage_one_starters_win_test.dart`, the level 4 squad now kills the boss on Dead Foundry. Only level 4 on The Cold Heart may still let the boss through. Nothing else in that file changes. If a proof fails, change that route's table and the spec in the same commit.
5. **Scanner advice.** In `game_balance_test.dart`, add a test over every campaign wave and every mix of the five traits, each with every set of combat styles: if the squad has an answer to a trait in the wave, the advice includes one, and it never lists more than three. Include a wave where regrowth spawns before ice shells. It fails on the old rule. Then change the recommendation function in `GameBalance` as the spec describes. The existing recommendation tests pass without edits.
6. **Screenshots.** In `next_wave_scanner_test.dart`, add Frozen Rail Yard wave 3 to the existing captures of the open scanner, at 390 × 844 and 320 × 568.

## Acceptance criteria

An agent runs all of these. One platform is enough, because nothing here is platform specific.

**Automated tests**

- [ ] `dart format --output=none --set-exit-if-changed .` is clean, `flutter analyze` reports nothing new, the full `flutter test` run passes, and `flutter build web --release` succeeds.
- [ ] On the six later routes, waves 1 and 2 have one group and waves 3 to 8 have at least two enemy types before any boss. Every start delay between groups has the exact value from the spec. Ember Road's existing wave tests pass without edits.
- [ ] Haruto and Mio at level 1 win Ember Road and lose Dead Foundry, Aurora Gate and The Cold Heart.
- [ ] Six E to C members win all seven routes at level 4 and at level 20. Only level 4 on The Cold Heart may let the boss through.
- [ ] On The Cold Heart, level 20 still earns a better medal than level 4.
- [ ] For every campaign wave, every mix of traits and every set of styles, the scanner's advice answers each trait the squad can answer, with at most three styles.
- [ ] The end-to-end smoke test in `integration_test/` passes in CI.

**End to end in the browser** (release web build, driven by Playwright MCP with touch, starting from a prepared save that has Frozen Rail Yard unlocked and a squad that can hold it)

- [ ] At 390 × 844, play Frozen Rail Yard to the build phase before wave 3. The Incoming line shows x5 and then x2, with 7 foes in total. The open scanner shows the same two groups in the same order.
- [ ] Start wave 3. Five basic enemies enter the board first, then two ice-shelled ones. The wave clears and wave 4 is announced.
- [ ] Repeat the wave 3 dock and scanner check at 320 × 568.
- [ ] The browser console shows no errors.

**Visual check** (screenshots, since this change has no new design and so no mockup)

- [ ] In the wave 3 dock and scanner screenshots at both sizes, both groups are fully visible, with nothing cut off or overlapping.
- [ ] In the scanner capture of The Cold Heart wave 8 at 320 × 568, the boss card is fully visible. The group row may scroll sideways.
- [ ] The screenshots are on the PR and the Plane ticket, not in Git.
