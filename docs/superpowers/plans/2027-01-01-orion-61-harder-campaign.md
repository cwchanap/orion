# ORION-61: a harder campaign — implementation plan

**Plane:** [ORION-61](https://app.plane.so/cwchanap/browse/ORION-61/). **Design:** [spec](../specs/2027-01-01-orion-61-harder-campaign-design.md).

One PR. The implementation lands on the same draft PR as these two documents. Restore the DVC assets before running tests. Do not commit any image.

## Steps

1. **Proofs first.** In the existing full-battle test (`stage_one_starters_win_test.dart`), add the two level 1 starters losing the last three main routes, and the E to C six at level 4 winning all five. The starters' losses must fail before the change. For the level 4 squad, check the win only: on the hardest routes its boss may reach the Hearth, so the existing "boss was killed" check does not apply. The level 20 proof keeps that check.
2. **The rule.** Add the last-wave health number to `StageDefinition` and the pure climb from 1× to it. Unit tests: first wave, middle wave, last wave, a route without a number, and a route with one wave. Add the "at least 1" check to campaign validation.
3. **Wire it in.** Let `GameSession.enemyHealthMultiplier` ask the route in a campaign run. Test that the preview and a spawned enemy both get the climbed value, and that Endless values are unchanged.
4. **The numbers.** Set the six numbers from the spec in `orion_campaign.dart`. Run the proofs from step 1. If one fails, change that route's number and update the spec's table in the same commit.
5. **Scanner and docs.** Extend the scanner test with +600% in all three languages at 320 wide, with no overflow. Add one line about the climb to the README's campaign section and to `CLAUDE.md`.

## Acceptance criteria

An agent runs all of these. One platform is enough, because nothing here is platform specific.

**Automated tests**

- [ ] `dart format --output=none --set-exit-if-changed .` is clean, `flutter analyze` reports nothing new, the full `flutter test` run passes, and `flutter build web --release` succeeds.
- [ ] Haruto and Mio at level 1 win Ember Road and lose Dead Foundry, Aurora Gate and The Cold Heart.
- [ ] Six E to C members at level 4 win all five main routes, and the level 20 squad still wins them with every existing check.
- [ ] Ember Road's multiplier is 1× in all eight waves. Each other route starts at 1× and ends at its number.
- [ ] Endless multipliers, prices, gold and Scrip tests pass without edits.
- [ ] The end-to-end smoke test in `integration_test/` passes in CI.

**End to end in the browser** (release web build, driven by Playwright MCP at 390 × 844 with touch, starting from a prepared save that has Frozen Rail Yard unlocked)

- [ ] On Ember Road, the open scanner shows no enemy health line in wave 1 or wave 2.
- [ ] On Frozen Rail Yard, the line is absent in wave 1. After clearing wave 1, the scanner shows +43% for wave 2.
- [ ] The browser console shows no errors.

**Visual check** (screenshots, since this change has no new design and so no mockup)

- [ ] The open scanner for wave 8 of The Cold Heart at 390 × 844 and 320 × 568 shows "+600%" in full, with nothing cut off or overlapping. Take it from a widget test capture, so no full campaign has to be played.
- [ ] The screenshots are on the PR and the Plane ticket.
