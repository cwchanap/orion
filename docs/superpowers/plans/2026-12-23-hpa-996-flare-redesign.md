# HPA-996 — Flare recruitment and draw results redesign: implementation plan

**Ticket:** [HPA-996](https://linear.app/cwchanap/issue/HPA-996/orion-redesign-flare-recruitment-and-draw-results). **Spec:** [2026-12-23-hpa-996-flare-redesign-design.md](../specs/2026-12-23-hpa-996-flare-redesign-design.md).

**Delivery:** one draft PR, which also carries these docs. No changes to rules, saves, assets, dependencies or CI.

**Constraints**

- Restore assets with `dvc checkout` before any Flutter command. `dvc status --json` must be `{}`.
- Commit no images. Captures go on the PR and the Linear ticket.
- Add new strings to all three ARB files together and run `flutter gen-l10n`. Follow `GLOSSARY.md` for flare, Scrip, rank and guarantee.
- Write or update the tests of each step before its code, and run the affected widget suites at the end of each step.

**Risks to check early**

- The fan must fill the leftover height inside a scroll region. Flutter cannot size a `LayoutBuilder` by its intrinsic height, so nothing inside the fan may use one. Measure once at the top of the screen and pass the sizes down.
- The portraits are wider than their cards. Decode them for the slot's largest box, as the spec describes, or they look soft.
- Akane's rank chip and name sit near Hikari's edge at 320 px.

Step 3 has a test for each.

## 1. Shared parts

- [ ] Give `OrionPrimaryButton` the optional second line, with its spinner, disabled and live-region states, make `icon` optional and add the two asserts. Existing callers, including Camp's price button, look the same.
- [ ] Extract the rank chip from `CharacterFaceTile` and the line-fit check from `CharacterCellRow`. Camp and Codex look the same.
- [ ] Tests in `orion_primary_button_test.dart` and `character_detail_parts_test.dart`: the second line with and without the Scrip icon, the loading state, the spoken label, both asserts, a button without an icon, a long second line that wraps at 3× text, and the chip at each size.

## 2. Strings

- [ ] Add the refund, guarantee, pack-name and disabled-pack keys, and fix the Japanese `flareDrawRefund`. Run `flutter gen-l10n` and `flutter test test/widget/l10n_test.dart` before moving on.

## 3. Fire screen

- [ ] Build the shared portrait card and the fan.
- [ ] Rebuild the odds panel with the refund line, add the guarantee line and put the packs side by side.
- [ ] Delete the beacon, banner copy, heading, pill, reason lines, standalone header and `embeddedInMenuShell`, together with the argument that `orion_game_page.dart` passes and the helper parameter in `flare_view_test.dart`.
- [ ] Keep the odds' screen-reader exclusion on the six columns only, and let the first tapped pack keep the saving state.
- [ ] Update the fire-screen text and keys in `widget_test.dart` and `l10n_layout_test.dart` here, including the guarantee assertion. Then delete the five unused strings listed in the spec, and run `flutter gen-l10n` and the parity test again.
- [ ] Tests:
  - The odds and the refund range equal the `GameBalance` tables, and the prices equal `flareCost` times the pack size.
  - Scrip of 99, 100, 999 and 1,000 enables exactly the affordable packs. A disabled pack shows and speaks its reason. At 320 px, the packs sit side by side at the same size at 999 and 1,000 Scrip.
  - Screen readers get one odds announcement and the refund line exactly once, in every language, with and without the guarantee.
  - The guarantee line shows only while eligible, including when the ten-pack is not affordable or a save is in flight.
  - The tapped pack alone shows the spinner and `SAVING…`, speaks it, and is the only live region. A write that Flare did not start shows it on both, with no live region.
  - With a held save, tap Fire Flare and then Fire 10 with no pump between them. There is one write, only Fire Flare is loading and live, and the debit and the result are for one flare. Repeat in the other order.
  - Capture the held save at both sizes through the existing test capture, for the visual check in AC4.
  - At both sizes and in every language, the painted corners of Akane's chip and name are right of Hikari's card.
  - Each fan portrait's `cacheWidth` covers its painted card: at least the card's width and 2/3 of its height, times the pixel ratio. Check a phone and an 800 px wide screen.
  - Inside the shell, nothing scrolls at 390 × 844 and 320 × 568 at default text in any language, including an unaffordable Fire 10 with the guarantee showing. At 1.5×, 2× and 3× text, and with a shell message showing, nothing overflows and both packs can be scrolled into view.
  - Replace the pill geometry tests. Keep the inert-pack, spinner and backdrop tests.

## 4. Results

- [ ] Show one portrait for a single flare, and recruit cards with the 5 × 2 face grid for ten. Move the outcome below each face.
- [ ] Move the heading into the scroll region and let it wrap.
- [ ] Hide the refund block when the batch has no duplicate, and put the actions side by side.
- [ ] Update the result text and keys in `widget_test.dart` and `l10n_layout_test.dart` here.
- [ ] Tests:
  - A single recruit and a single duplicate show the right name, outcome and balance.
  - Ten draws keep their pull order, ranks and outcomes in five columns at both sizes in every language. A `+2,000` refund fits its tile at 320 px, and larger text drops columns instead of wrapping it. This replaces the test that expects fewer than five columns at 320 px.
  - The result actions sit side by side at 320 px in every language.
  - The single portrait is at least 200 high at 320 × 568 and 3× text, and the middle scrolls.
  - Batches with zero, one, three and five recruits. With five, the last two are still marked `NEW` in the grid.
  - The refund total equals the sum of the draws, and the block is absent without duplicates.
  - No text is cut at 1.5×, 2× and 3× text in any language. Check the painted heading for zero, one and several recruits at 320 × 568 with the paragraph assertion from `codex_view_test.dart`, because the layout harness does not notice an ellipsis.
  - At 320 × 568 and 3× text, the last outcome and the balance can be scrolled into view, and both actions stay on screen.

## 5. Page and regression tests

- [ ] The flare group in `widget_test.dart` keeps its save, retry, stale-press, single-flight, cue and reset checks. Steps 3 and 4 change only its text and keys.
- [ ] In `l10n_layout_test.dart`, add the single result and an underfunded fire screen, in both sizes and all languages.
- [ ] `flutter gen-l10n`, `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test` and `flutter build web --release --no-web-resources-cdn` all pass on the Flutter version CI pins.
- [ ] The diff contains no binary file and no `.dvc` change.

## 6. E2E acceptance (browser MCP, web only)

Serve the release web build and drive it through Playwright MCP at 390 × 844 and 320 × 568, with touch and Flutter's accessibility tree enabled. Seed v4 profiles into `localStorage['flutter.orion.campaign.progress']` and reload. The stored value is the codec document as a JSON-quoted string, as in the [HPA-923 validation](../validation/2026-11-18-hpa-923-economy.md). Draws are random on the web, so each profile makes its outcome certain or nearly so:

| Profile | Owned | Scrip | `firstTenFlareUsed` | Purpose |
| --- | --- | --- | --- | --- |
| A | All except Hikari and Akane | 1,240 | false | Guaranteed recruit, and expiry while someone is still missing |
| B | All 12 | 1,240 | false | Duplicates only, with no guarantee |
| C | Hikari only | 100 | true | Recruit from a single flare, and the price boundary |

- [ ] **AC1 · Before spending.**
  - Profile A shows Jin, Hikari and Akane with their heads in frame, the six odds (0.1, 0.5, 2, 10, 20 and 67.4%), prices of 100 and 1,000, the refund range and the guarantee line. Nothing needs a scroll.
  - Profile C enables Fire Flare and disables Fire 10 with its reason. At 99 Scrip both are disabled. Tapping a disabled pack leaves the stored profile identical.
- [ ] **AC2 · First ten-pack (Profile A).**
  - Fire 10. The result has ten draws and at least one new recruit.
  - The balance equals 1,240 − 1,000 plus the refunds shown, and each refund matches its rank (E 10, D 25, C 60, B 200, A 600, S 2,000).
  - Fire Again: the guarantee line is gone. If the pack happened to recruit both missing members, seed the profile and run it again, so that expiry is seen with a member still missing.
  - Open the Camp tab: the recruit is there at `Lv 1`. Reload: the recruit, the balance and the missing guarantee line all persist.
- [ ] **AC3 · Single flares.**
  - Profile B shows no guarantee line. One flare costs 100, shows a duplicate portrait and pays its refund.
  - Profile C recruits one member. If it draws Hikari again, seed it and repeat. The refund block is absent and the balance is 0. To Roster opens Camp with the member at `Lv 1`, and they are still there after a reload.
- [ ] **AC4 · Visual parity.**
  - Compare the fire screen with both attached mockups and `Last-Hearth.html`. Compare the results and the disabled state with the supplementary mockup.
  - Compare the saving state from the step 3 captures, not from the browser. A web save can finish before the next frame, so the browser may never show it.
  - Expected differences: the shell bars, the refund line, the reason inside a disabled pack, a shorter fan on compact screens, full-screen results, and Material icons. Any other layout or styling difference is a failure.
- [ ] **AC5 · Languages and accessibility.**
  - Repeat the fire screen, a single result and a ten-pack result in English, Japanese and Traditional Chinese at both sizes. No text is clipped or ends in an ellipsis. Judge this from the screenshots.
  - The accessibility snapshot names the odds, the refund and guarantee lines, both packs with their price or reason, every draw and both result actions in the active language. Every control is reachable by tap.
- [ ] **AC6 · Clean run.** The console shows no errors.

Attach captures of the fire screen and the ten-pack result at both sizes to the PR and the Linear ticket. Record the tested commit, viewports and results in the PR body. The PR stays draft until every check passes.
