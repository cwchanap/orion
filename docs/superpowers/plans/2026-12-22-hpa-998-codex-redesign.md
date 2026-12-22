# HPA-998 — Codex gallery and character reference redesign: implementation plan

**Ticket:** [HPA-998](https://linear.app/cwchanap/issue/HPA-998/orion-redesign-the-codex-gallery-and-character-reference). **Spec:** [2026-12-22-hpa-998-codex-redesign-design.md](../specs/2026-12-22-hpa-998-codex-redesign-design.md).

**Delivery:** one draft PR, which also carries these docs. No changes to rules, saves, `CodexData`, assets, dependencies or CI.

**Constraints**

- Restore assets with `dvc checkout` before any Flutter command. `dvc status --json` must be `{}`.
- Commit no images. The acceptance captures go on the PR, as the ticket asks. The Linear ticket gets the full evidence set.
- Add new strings to all three ARB files together and run `flutter gen-l10n`.
- Write or update the tests of each step before its code.

**Risks to check early**

- The focus border must show on top of the face art.
- `キャラクター` must fit its tab at 320 px.
- The tab row must stay 48 px high on compact viewports (under 740), because the keyboard-open layout collapses the chrome below 148 px.

## 1. Shared parts

- [ ] Extract `CharacterFaceTile`, `CharacterDetailHeader` and the portrait dialog from Camp, and move Camp onto them. Camp must look and behave the same, apart from a visible keyboard focus and names that are no longer cut at large text. Its tests change only for the strip parameter and the renamed portrait keys (`camp_view_test.dart`, `l10n_layout_test.dart`).
- [ ] Change `CharacterStatStrip` from `valueColor` to `accent`. Camp passes gold and keeps its current look. Extract its measured row-or-column layout for the cost row.
- [ ] Remove the line caps from the name and role in `CharacterIdentityHeader` and from the signature name, and give a long signature name its own row when needed. Test the rendered paragraphs at 320 px and at 1×, 1.5×, 2× and 3× text, with the real fonts: Hikari's and Jin's full names and roles, and Shiori's `Dissolving Serum` and Hikari's signature. Nothing may be cut, and no word may break in the middle.
- [ ] Give `CharacterSignatureTile` an accent and a details slot, on top of a shared expandable tile.
- [ ] Cover the new options in `character_detail_parts_test.dart`: footer and overlay tiles, the focus border over the art, the face decode size of a tall tile, cyan and gold accents, and expanded details.

## 2. Strings

- [ ] Add the gallery tile semantics, level chip semantics, `Profile`, `View portrait`, `Deploy`, `Tier {tier}` and cost semantics keys. Follow `GLOSSARY.md` for gold, tier and deploy (a member).
- [ ] After step 3, delete the keys with no remaining use. Expected: `codexRank`, `codexStatFireRate`, `codexStatUpgradeCost`, `codexSignature`, `codexAllSignatures` and `codexSignatureOwner`. Keep `codexGold` and `codexStatFireInterval`, which are still used.

## 3. Gallery and detail

The gallery and the detail replace the old grid and panel together. Run the Codex tests once both are in, so that no temporary selected state is needed.

**Gallery**

- [ ] Restyle the section tabs with icons. Keep their selection, focus and keyboard behavior.
- [ ] Replace the character grid with the four-column gallery of face tiles, inside the same `ListView`.
- [ ] Tests:
  - All 12 members show in `Character.values` order for a profile that owns only the two starters.
  - There are four columns at both sizes at default text in every language. At 1.5×, 2× and 3× text, names stay whole and the name band does not cover the rank chip.
  - A focused tile paints a visible change.
  - At 320 px and 1.15× text, no tab label is cut in any language, and the tab row is still 48 px high.
  - The last row scrolls fully above the tab bar at 320 × 568.
  - The existing search, tab, scroll-offset and keyboard tests still hold. The filtered scroll test needs a new fixture, because its `armor` query now gives one row that does not scroll. Use a short viewport and a broad query such as `a`, and assert a positive `maxScrollExtent` first.

**Detail**

- [ ] Add the open-member state, `PopScope`, `onDetailChanged` and the detail screen, in the spec's order.
- [ ] Put the tier-three stat lines in the signature tile, and the biography, level-one special lines and View portrait button in the profile tile. Reuse the existing line builders.
- [ ] Add the battle-gold cost row.
- [ ] Delete the inline panel, its reveal code, the signature list, the stat bars, their `_secondary*` helpers and `orionBar*` gradients, and the two unused `CharacterPreview` parameters.
- [ ] Tests:
  - The arrows cycle the filtered results, wrap, and hide for a single result.
  - From a filtered list with a recorded nonzero offset, Back and system back both restore the query, results and that offset. Changing section still resets it. The search field does not take focus again. Without the shell, Back in the gallery still calls `onBack`.
  - Costs and stats equal the `CodexData` entry for a direct-damage, a drone and a gravity member.
  - The detail at 320 × 568 with both tiles expanded has no overflow and no cut text at 1.5×, 2× and 3× text, in every language. Check the rendered paragraphs, because the semantics label holds the full name even when the visible text is cut.
  - Keep the sweep of level-one special stats and costs over all 12 members. Open each member, expand the profile, and look for the special stats inside the profile tile only, so that tier-three values cannot satisfy it.
  - Replace the tests for the removed panel, selected state, reveal, pause memory, stat bars and signature list. Keep the checks on real values (for example Steady Volley 0.24 s, Crushing Field 0.45 s and Heat Sight ×1.55) by opening the member and expanding the signature.
  - Leave the Enemies, Effects and Stages tests unchanged.

## 4. Page wiring

- [ ] Replace `_campSheet` with one open-member field for both tabs, cleared wherever the shell view changes.
- [ ] Page tests: the shell bar hides in the Codex detail and returns on Back and on a tab change. The Camp tests still pass. A member at level 12 in Camp shows level-one values in the Codex, with no Level Up action.

## 5. Layout, languages and gates

- [ ] Extend `l10n_layout_test.dart` with the gallery, a filtered gallery, and the detail with both tiles expanded, in both sizes and all languages. Change the Codex capture fixture to capture the gallery and the detail as separate scenes, with Back between them.
- [ ] `flutter gen-l10n`, `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test` and `flutter build web --release --no-web-resources-cdn` all pass on the Flutter version CI pins.
- [ ] The diff contains no binary file and no `.dvc` change.

## 6. E2E acceptance (browser MCP, web only)

Serve the release web build and drive it through Playwright MCP at 390 × 844 and 320 × 568, with touch and Flutter's accessibility tree enabled. Seed a v4 profile that owns Hikari at level 12, Haruto and Mio, with 1,240 Scrip.

- [ ] **AC1 · Search and detail.**
  - Search by a name, a role and a skill. Each returns the expected members.
  - Search for `Kitchen Fire`. Only Mio shows. Open Mio: no arrows appear. Expand the skill and the profile, and read the effect, tier-three stats and biography. View portrait opens and closes.
  - Search for a term with several results and open one. The arrows visit only those results and wrap.
  - Back restores the query and the results.
- [ ] **AC2 · All members and sections.**
  - Clear the search, scroll to the last row and open all 12 members, including unowned ones.
  - Enemies, Effects and Stages open, search and scroll as before.
- [ ] **AC3 · Read-only reference.**
  - Hikari shows `Lv 1`, damage 24, interval 0.42s, range 145 and costs 50, 70 and 120, while Camp shows level 12.
  - The detail has no purchase action. The stored profile is identical before and after the whole run.
- [ ] **AC4 · Visual parity.**
  - Compare the gallery and Hikari's detail with the four attached mockups, and with the Codex screens in `Last-Hearth.html`.
  - Expected differences: the shell bars, the visible search field, 48 px tabs on compact viewports, the preview height, the enemies icon, the added stat lines, and the Enemies, Effects and Stages content (spec §1, §3 and §5). Any other layout or styling difference is a failure.
- [ ] **AC5 · Languages and accessibility.**
  - Repeat the gallery and the expanded detail in English, Japanese and Traditional Chinese. No text is clipped or ends in an ellipsis. Judge this from the screenshots, not from the accessibility snapshot.
  - The accessibility snapshot names every tile, tab, stat, cost, arrow and expandable tile in the active language, and every control is reachable by tap.
- [ ] **AC6 · Clean run.** The console shows no errors, and animation stops after leaving the detail.

Attach four captures to a PR comment: the gallery and Hikari's detail, each at 390 × 844 and 320 × 568. GitHub's REST API cannot upload images, so attach them through the browser. Record the tested commit, viewports and results in the PR body, with links to the captures. The PR stays draft until every check passes.
