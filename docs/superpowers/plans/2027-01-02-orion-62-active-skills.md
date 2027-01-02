# ORION-62: active skills — implementation plan

**Plane:** [ORION-62](https://app.plane.so/cwchanap/browse/ORION-62/). **Design:** [spec](../specs/2027-01-02-orion-62-active-skills-design.md).

One PR. The implementation lands on the same draft PR as these two documents. Start after PR #87 (ORION-63) has merged, and bring main into this branch first. Restore the DVC assets before running tests. Do not commit any image.

## Steps

Write the tests of each step before its code.

1. **Skill table and resolver.** Add the table for all twelve members and the pure resolver. Tests cover each skill: who is hit, for how much, which extra effect, and "no target".
2. **Charge.** Add it to the session: fill, spend, keep and reset. Put each deployed member's skill state in the snapshot.
3. **Hold.** Add the timer to the enemy rules, with half time for bosses. Check that a slow already running survives a hold.
4. **Casting in the game.** Fill charges while enemies are on the field, cast through the resolver, and apply hits through the normal damage and kill paths. Add Tetsuo's extra drones, the effects, the ready ring and the two cues. Publish only when a card changes.
5. **Board taps in a wave.** Stop selecting empty cells and delete the wave version of the squad rail.
6. **Wave dock and banner.** Add the skill row, its three states, the large text version, screen reader labels and the cast banner.
7. **Camp and Codex.** Add the shared active skill card above the signature, and the skill names to Codex search.
8. **Text.** Add all strings in the three languages, and "Active skill" (主動技能 / アクティブスキル) plus the twelve names to the glossary.
9. **Battle proofs.** Keep the current proofs as they are, since nobody casts in them. Add casting versions with a simple script that taps ready cards.
10. **Sounds.** When ORION-66 has merged, bring in main and play `skill_ready.wav` and `skill_cast.wav`. Do this last. The PR stays a draft until then.
11. **Project guide.** Update `CLAUDE.md` where it describes the rules, the snapshot and the wave dock.

## Acceptance criteria

An agent runs all of these. One platform is enough, because nothing here is platform specific.

**Automated tests**

- [ ] `dart format --output=none --set-exit-if-changed .` is clean, `flutter analyze` reports nothing new, the full `flutter test` run passes, and `flutter build web --release` succeeds.
- [ ] Each of the twelve skills has a test for its targets, damage, effect and "no target" answer.
- [ ] A charge fills in the time for its rank, follows 1x, 2x and 3x, and stops on pause and while no enemy is on the field. It survives a new wave, a tier upgrade and a level-up. Recall and restart reset it.
- [ ] A tap while charging, paused or without a target changes nothing and keeps the charge. A cast that kills the last enemy ends the wave as usual.
- [ ] A hold stops movement for its full time, and for half of it on a boss.
- [ ] Tetsuo's extra drones do not change how many normal drones he can launch, before or after they expire, and Recall removes them.
- [ ] During a wave, the snapshot is not published again while no card, enemy count or other shown value changes.
- [ ] All battle proofs from before this PR pass without edits.
- [ ] With casting, Haruto and Mio at level 1 still lose Dead Foundry, Aurora Gate and The Cold Heart. With casting, the six E to C members at level 4 win all seven routes.
- [ ] The wave dock is never taller than the build dock at 320 x 568 and 390 x 844, in three languages, at 100%, 130% and 200% text. Six cards are each at least 44 pt wide at 320, and nothing overflows.
- [ ] Each card's screen reader label gives the member, the skill and the state.
- [ ] The language parity, layout and vocabulary tests pass with the new text.
- [ ] The end-to-end smoke test in `integration_test/` passes in CI.

**End to end in the browser** (release web build, driven by Playwright MCP with touch, at 390 x 844, from a fresh save)

- [ ] Deploy Haruto and Mio on Ember Road and start wave 1. Two skill cards appear and count down, and the board does not move.
- [ ] Tap an empty cell. The skill row stays. Tap a member and then bare board: the menu opens and closes.
- [ ] Pause. The numbers stop. Resume at 3x. They fall three times as fast.
- [ ] Keep playing until a card says READY. The member has an amber ring. Tap the card: the effect and the banner show, enemies lose health, and the card counts down from 20 again.
- [ ] Finish the wave and start the next one. A charge that was partly full continues from where it was.
- [ ] Cast once with Reduced Motion on. The banner fades in place.
- [ ] Open Haruto in Camp and in the Codex. Both show Covering Fire, its charge time and its description. Searching the Codex for the skill name finds Haruto.
- [ ] The browser console shows no errors.

**Visual parity with the mockup** (screenshots compared with the ticket's mockup)

- [ ] 390 x 844: charging and ready cards with the ready ring, the cast with its banner, and the Camp member page match in layout, order, colors and states.
- [ ] 320 x 568 with six members, from a prepared save: all six cards fit in one row, with nothing cut off.
- [ ] The Camp page and the wave dock in Japanese and Traditional Chinese show no cut-off text.
- [ ] The screenshots are on the PR and the Plane ticket, not in Git.
