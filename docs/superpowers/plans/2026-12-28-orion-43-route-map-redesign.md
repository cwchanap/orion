# ORION-43 — Route map and mission entry redesign: implementation plan

**Ticket:** [ORION-43](https://app.plane.so/cwchanap/browse/ORION-43/). **Spec:** [2026-12-28-orion-43-route-map-redesign-design.md](../specs/2026-12-28-orion-43-route-map-redesign-design.md).

**Delivery:** one draft PR, which also carries these docs. No changes to rules, saves, asset files, dependencies or CI.

**Constraints**

- Restore assets with `dvc checkout` before any Flutter command. `dvc status --json` must be `{}`.
- Commit no images. Captures go on the PR and the Plane ticket.
- Change all three ARB files together and run `flutter gen-l10n`. Follow `GLOSSARY.md` for route, wave, Hearth health and the stage Deploy button.
- Update the tests of each step with its code, and run the affected suites at the end of each step.

**Risks to check early**

- The layout has passed a throwaway test with a stand-in panel (spec section 3). Repeat that check with the real panel at the start of step 2, at 3× text and 320 × 568, before the rest of the screen is built. No child of the panel may be a plain `LayoutBuilder`, which has no intrinsic height.
- The tap on a node changes meaning, and tests all over the suite open a briefing with one tap. Step 1 puts those flows behind one helper first, so that step 2 changes the helper and not every flow.

Every step compiles and leaves its tests green.

## 1. Strings and the test helper (no visible change)

- [ ] Add the unlock reason, panel sentence and spoken button forms. Regenerate and run the parity test. The locked label reuses `commonStatusLocked`, and `mapDeploy` changes in step 2 with the button that shows it.
- [ ] Add one shared test helper that opens a route's briefing from the map, with today's tap, and move every flow to it. Extract it from the launch helper in `widget_test.dart`. Search `test/` for `sector-stage-`, `find.text('Ember')`, `mapLabel` and `PATROL MAP`: the flows are spread over the page, language, tips, sell, camera, report and scene suites.

## 2. The new map, wired into the page

- [ ] Replace `mapColumn` and `mapRow` with `mapPosition`, set it on the seven stages, and drop the old arguments from the test fixtures. The stage helper in `orion_campaign_test.dart` needs a valid position instead, or its valid campaigns fail the new check. Add the check to `OrionCampaign.validateStages`, with tests for a missing position and one out of range.
- [ ] Rewrite `SectorMapLayout` as positions, sizes and connections for a given plot size. It throws on a missing or out-of-range position.
- [ ] Rebuild `WorldMapView`: the scroll structure from spec section 3, nodes, connections, backdrop, Challenge Badge, panel, the three Deploy states, and the selection with its reset rule. Delete the parts listed in spec section 4.
  - Deploy's handler reads the current selection and checks busy and unlocked when it fires. It does not capture the route it was drawn with. The page's own unlock check runs only after the briefing closes, so it does not cover this.
  - Change `mapDeploy` to `DEPLOY` in the English file. Japanese and Chinese stay as they are.
  - The saving state keeps `DEPLOY` as the label and passes `SAVING…` as the second line. The button draws its spinner on that line.
- [ ] Wire `onDeploy`, `_isBusy` and the shell message in `orion_game_page.dart`. Add `semanticsLabel` to `OrionTitle` and use the short map title in the shell.
- [ ] Change the shared helper to select and then Deploy. Do the same in `integration_test/app_smoke_test.dart`, which runs only in CI, so check it by hand.
- [ ] Update the map scene in `scene_parity_regression_test.dart`: the new constructor and panel finder, and stage art warmed with `precacheImage(ResizeImage(...))` at the map's `cacheWidth`, or the captures show empty nodes.

Tests:

- [ ] `sector_map_layout_test.dart`, for plots of 537, 292, 246 and 240 px at widths of 320 and 390: no two tap areas overlap, and every node, glow and badge is inside the plot. The six connections match the unlock rules.
- [ ] `world_map_command_deck_test.dart`, with the CJK metrics font loaded for the Japanese and Chinese layout cases. These replace the header, caption, pip, flag and footer tests:
  - The recommended route is selected first. Tapping each of the seven selects only that one, updates the name, picture, waves and Hearth health, and opens nothing.
  - Hearth health is right with and without the campaign bonus, and for White Bastion.
  - Deploy calls back once with the selected route. For a locked route and while busy it does nothing by tap, keyboard or screen reader action. While busy it shows the spinner.
  - Two taps in one frame, without a pump between them. From an open route, tap a locked one and Deploy: nothing opens. From one open route, tap another and Deploy: only the second is dispatched.
  - Each locked route names the route that unlocks it, in all three languages.
  - The selection survives a rebuild with the same progress and resets when the recommended route changes.
  - Clear, Silver and Gold show different icons. The Challenge Badge shows only when earned.
  - At default text, Deploy is 56 px high and selecting any route, or starting or ending a save, moves no node, at either size in any language, with the shell message unchanged.
  - At both sizes and default text nothing scrolls, in any language, with and without a two-line shell message. At 1.5×, 2× and 3× text and at 568 × 320, nothing overflows, none of the map's own text is cut, and Deploy can be scrolled into view. Check this for the enabled, saving and longest locked states. Nodes may move between them.
  - Every stage picture on the map requests the same `cacheWidth`, before and after the plot changes height.
  - Node semantics report the selected state and keep their label. The panel sentence is read once.
- [ ] `orion_menu_shell_test.dart`: the map's title shows `MAP` and speaks `Patrol Map`.
- [ ] Page tests:
  - With Ember Road cleared and Frozen Rail Yard recommended, open Ember Road's briefing and dismiss it. Press Deploy again without touching a node: Ember Road's briefing opens. Change the squad order and choose Replay Mission: the battle is Ember Road with that exact order.
  - Leave a mission with its save held back, using the delayed store of the existing pending-save test. Another open route can be selected and the panel follows, but Deploy opens nothing. A locked route shows its lock reason, not the saving state. Use fixed pumps until the save is released, because the spinner never settles.
  - Clear Ember Road and find Frozen Rail Yard selected on return. Reset the campaign from a later route and find Ember Road selected.
  - A failed load, a failed save, an unsaved mission result and a recovered profile each show once on the map. They are still there after a visit to Camp. A Camp notice does not follow the player to the map.

## 3. Cleanup and language coverage

- [ ] Add a map flow to `l10n_layout_test.dart` in all three languages at 390 × 844 and 320 × 568: recommended, locked, saving and fully cleared. Its scan for leftover English then covers every new visible and spoken string. The saving state uses the delayed store and `check(settle: false)`, and releases the save before anything settles.
- [ ] Remove the crest descriptors, their string and the `pubspec.yaml` line. In the same step, `scene_art_contract_test.dart` goes from 28 registered images to 21, the crest test in `orion_art_test.dart` goes, and `scene_parity_regression_test.dart` stops loading crests.
- [ ] Delete the unused strings and their entries in the `design_system_tripwire_test.dart` allowlist. Keep the `stage*MapLabel` keys (Codex) and `campaignResetting` (`_startStage`). Regenerate and run the parity test.
- [ ] Update the map notes in `CLAUDE.md`.

## 4. Full checks

- [ ] `flutter gen-l10n`, `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test` and `flutter build web --release --no-web-resources-cdn` all pass on the Flutter version CI pins, and the CI smoke test passes.
- [ ] The diff contains no binary file and no `.dvc` change.

## 5. E2E acceptance (browser MCP, web only)

Serve the release web build and drive it through Playwright MCP at 390 × 844 and 320 × 568, with touch and Flutter's accessibility tree enabled. Seed v4 profiles into `localStorage['flutter.orion.campaign.progress']` and reload. The stored value is the codec document as a JSON-quoted string, as in the [HPA-923 validation](../validation/2026-11-18-hpa-923-economy.md).

| Profile | Cleared routes | Squad, in order | Purpose |
| --- | --- | --- | --- |
| A | Ember Road, gold | Haruto, Mio, Jin | The mockup's state |
| B | All seven, with all three medals among them | Haruto, Mio, Jin | Medals, Challenge Badge, bonus Hearth health |
| C | None | Haruto, Mio | A new player |

- [ ] **AC1 · Select a route.** Profile A opens with Frozen Rail Yard selected. Tap all seven routes in turn. The highlight, picture, name, 8 waves and Hearth health match each route: 20, and 15 for White Bastion. Profile B shows 25, and 20 for White Bastion. Nothing needs a scroll.
- [ ] **AC2 · Locked routes.** With Profile A, select each locked route. The button reads `LOCKED` and names the right route to clear. Tapping it, and its screen reader action, open nothing and leave the stored profile identical.
- [ ] **AC3 · Launch.** With Profile A, select Ember Road, deploy, inspect the briefing and dismiss it. Ember Road is still selected. Without touching a node, deploy again: the briefing is Ember Road's. Change the squad order and choose Replay Mission. The battle is Ember Road, not the recommended Frozen Rail Yard, with that squad in that exact order. The order persists after a reload.
- [ ] **AC4 · Progress moves the map on.** With Profile C, Ember Road is selected and the other six are locked. Win Ember Road and return to the map: it shows its medal, and Frozen Rail Yard is open and selected.
- [ ] **AC5 · Visual parity.** Compare Profile A with both attached map mockups and `Last-Hearth.html`. Compare the locked, fully cleared and language states with `map-screens-390.jpg` and `map-screens-320.jpg`. Compare the saving state from a widget test capture, because a web save can finish before the next frame.
  - Expected differences from the first package: the shell bars, medal icons on cleared routes, the reason inside the locked button, the 56 px button and Material icons. Any other layout or styling difference is a failure.
- [ ] **AC6 · Languages and accessibility.** Repeat AC1 and AC2 in English, Japanese and Traditional Chinese at both sizes. No text is clipped or ends in an ellipsis, judged from the screenshots. The accessibility snapshot names all seven routes with their status, the selected one, the panel and the button in the active language. Every control is reachable by tap.
- [ ] **AC7 · Clean run.** The console shows no errors.

Attach captures of Profiles A and B and of a locked route, at both sizes, to the PR and the Plane ticket. Record the tested commit, viewports and results in the PR body. The PR stays draft until every check passes.
