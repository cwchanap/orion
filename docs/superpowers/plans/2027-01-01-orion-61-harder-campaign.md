# ORION-61: a harder campaign — implementation plan

**Plane:** [ORION-61](https://app.plane.so/cwchanap/browse/ORION-61/). **Design:** [spec](../specs/2027-01-01-orion-61-harder-campaign-design.md).

One PR. The implementation lands on the same draft PR as these two documents. Restore the DVC assets before running tests. Do not commit any image.

## Steps

1. **Proofs first**, in the existing full-battle test (`stage_one_starters_win_test.dart`, 360 × 640).
   - *Starters lose:* Haruto and Mio at level 1 lose the last three main routes. Give each route its own cells: the ones these two already have in that route's main-path script are valid and were checked. The starter script for Ember Road uses (5, 5), which is on the lane of Aurora Gate and The Cold Heart. All three runs win at 1×, so these tests must fail until step 4. That shows the climb beats them, not a weak placement.
   - *Side routes:* add scripts for Sunken Depot and White Bastion, and give every route the modules its player has really earned: collect the prerequisite clears through `unlockDependencies` and pass them to `RunModuleUnlocks.availableFor`, as the real launch does. Cells that were checked, for Tetsuo, Sayo, Kaito, Mio, Rin and Haruto in that order: Sunken Depot (3,4) (4,4) (3,5) (4,5) (1,6) (2,6), and White Bastion (3,5) (4,6) (3,6) (5,6) (3,7) (5,8).
   - *The squad wins:* the E to C six win all seven routes at level 4 and at level 20, through the shared `_expectStageVictory`, so spawns, drafts, medals and restart stay covered. It gets a `requireBossKilled` flag, on by default, that skips only the boss kill check. Only level 4 on Dead Foundry and The Cold Heart turns it off.
   - *Levels pay off:* the two runs on The Cold Heart differ only in level. Compare the medals in their recorded results: level 20 must rank above level 4. Like the starter losses, this fails until step 4, because both are Gold at 1×.
2. **The rule.** Add `finalWaveHealthMultiplier` and `healthMultiplierForWave` to `StageDefinition`. Unit tests: first, middle and last wave, an index below 0, an index past the last wave (the state after a win), a route without a number, and a route with one wave. Add the "finite and at least 1" check to campaign validation, with tests for a value below 1, NaN and infinity.
3. **Wire it in.** Let `GameSession.enemyHealthMultiplier` ask the route in a campaign run. Test that the preview and a spawned enemy both get the climbed value, and leave the existing Endless tests as they are. They use routes that stay at 1×, so the check that the climb does not leak into Endless comes in step 4.
4. **The numbers.** Set the six numbers from the spec in `orion_campaign.dart` and pin all seven routes in `orion_campaign_test.dart`, next to the Scrip and blueprint pins. Then compare the two modes on The Cold Heart, for both the getter and the preview: 7× at wave 8 in the campaign, 1× at wave 8 in Endless. After that wave, the campaign getter still says 7× and Endless wave 9 starts at 1.6×. Run the proofs from step 1. If one fails, change that route's number, its pin and the spec's table in the same commit.
5. **Scanner and docs.** Test the open scanner with +600% at 320 wide in all three languages. Put it in `l10n_layout_test.dart`, which has the real language setup and full-width Japanese and Chinese characters. The host in `next_wave_scanner_test.dart` has neither and would quietly show English three times. Check the exact text: `ENEMIES +600% HEALTH`, `敵のHP +600%` and `敵人生命 +600%`. In `next_wave_scanner_test.dart`, add captures of the open scanner for The Cold Heart wave 8 and Ember Road wave 2, each at 390 × 844 and 320 × 568, with the existing capture helper and one file name per route and size. Take both previews from a real session, so the pictures show the shipped numbers. Add one line about the climb to the README's campaign section and to `CLAUDE.md`.

## Acceptance criteria

An agent runs all of these. One platform is enough, because nothing here is platform specific.

**Automated tests**

- [x] `dart format --output=none --set-exit-if-changed .` is clean, `flutter analyze` reports nothing new, the full `flutter test` run passes, and `flutter build web --release` succeeds.
- [x] Haruto and Mio at level 1 win Ember Road and lose Dead Foundry, Aurora Gate and The Cold Heart.
- [x] Six E to C members win all seven routes, side routes included, at level 4 and at level 20. Only level 4 on Dead Foundry and The Cold Heart may let the boss through.
- [x] On The Cold Heart, level 20 earns a better medal than level 4 with the same squad, cells and upgrades.
- [x] On The Cold Heart, wave 8 is 7× in the campaign and 1× in Endless, and Endless wave 9 is 1.6×, in both the getter and the preview.
- [x] All seven numbers are pinned. Ember Road's multiplier is 1× in all eight waves. Each other route starts at 1×, ends at its number and never goes past it, also after a win.
- [x] Campaign validation rejects a number below 1, NaN and infinity.
- [x] The open scanner at 320 wide shows the exact +600% text in English, Japanese and Traditional Chinese, with no overflow.
- [x] Endless multipliers, prices, gold and Scrip tests pass without edits.
- [x] The end-to-end smoke test in `integration_test/` passes in CI.

**End to end in the browser** (release web build, driven by Playwright MCP at 390 × 844 with touch, starting from a prepared save that has Frozen Rail Yard unlocked)

- [x] On Ember Road, the open scanner shows no enemy health line in wave 1 or wave 2.
- [x] On Frozen Rail Yard, the line is absent in wave 1. After clearing wave 1, the scanner shows +43% for wave 2.
- [x] The browser console shows no errors.

**Visual check** (screenshots, since this change has no new design and so no mockup)

- [x] The open scanner for wave 8 of The Cold Heart at 390 × 844 and 320 × 568 shows "+600%" in full, with nothing cut off or overlapping.
- [x] The open scanner for wave 2 of Ember Road at both sizes shows no enemy health line.
- [x] All four pictures come from the widget test captures, so no full campaign has to be played.
- [x] The screenshots are on the PR and the Plane ticket.
