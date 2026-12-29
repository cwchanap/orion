# ORION-43 — Route map and mission entry redesign: implementation plan

**Ticket:** [ORION-43](https://app.plane.so/cwchanap/browse/ORION-43/). **Spec:** [2026-12-28-orion-43-route-map-redesign-design.md](../specs/2026-12-28-orion-43-route-map-redesign-design.md).

**Delivery:** one draft PR, which also carries these docs. No changes to rules, saves, asset files, dependencies or CI.

**Constraints**

- Restore assets with `dvc checkout` before any Flutter command. `dvc status --json` must be `{}`.
- Commit no images. Captures go on the PR and the Plane ticket.
- Change all three ARB files together and run `flutter gen-l10n`. Follow `GLOSSARY.md` for route, wave, Hearth health and the stage Deploy button.
- Update the tests of each step with its code, and run the affected suites at the end of each step.

**Risks to check early**

- The plot takes the height the panel leaves, inside a scroll region, and the panel grows with text. Flutter cannot size a `LayoutBuilder` by its intrinsic height, so the plot must not depend on one there. Prove this first with 3× text at 320 × 568.
- The stage art is 1024 px square and is drawn at 44 to 80 px. Decode it at display size, or it looks jagged and holds seven full bitmaps in memory.
- The tap on a node changes meaning. Many tests outside the map suite open a briefing by tapping a node or its caption (step 4).

## 1. Layout

- [ ] Replace `mapColumn` and `mapRow` with the optional map position on `StageDefinition`, set it on the seven stages, and drop the old arguments from the test fixtures.
- [ ] Rewrite `SectorMapLayout` as positions, sizes and connections for a given plot size.
- [ ] Tests in `sector_map_layout_test.dart`, for plots of 537, 292, 263 and 240 px at widths of 320 and 390: no two tap areas overlap, and every node, glow and badge is inside the plot. The six connections match the unlock rules.

## 2. Strings

- [ ] Add the locked label, unlock reason, panel sentence and spoken button forms, and change `mapDeploy`. Delete unused strings at the end of step 4, once nothing refers to them.

## 3. Map screen

- [ ] Build the nodes, connections, backdrop and Challenge Badge.
- [ ] Build the panel and the Deploy button with its open, locked and saving states.
- [ ] Add the selection and its reset rule.
- [ ] Delete the parts listed in spec section 4.
- [ ] Replace the header, caption, pip, flag and footer tests in `world_map_command_deck_test.dart`. New tests:
  - The recommended route is selected first. Tapping each of the seven selects only that one, updates the name, picture, waves and Hearth health, and opens nothing.
  - Hearth health is right with and without the campaign bonus, and for White Bastion.
  - Deploy calls back once with the selected route. For a locked route and while busy it does nothing by tap, keyboard or screen reader action.
  - Each locked route names the route that unlocks it, in all three languages.
  - The selection survives a rebuild with the same progress and resets when the recommended route changes.
  - Clear, Silver and Gold show different icons. The Challenge Badge shows only when earned.
  - Selecting any route, and starting or ending a save, moves no node at either size in any language.
  - At both sizes and default text nothing scrolls, in any language, with and without a shell message. At 1.5×, 2× and 3× text and at 568 × 320, nothing overflows or is cut, and Deploy can be scrolled into view.
  - Node semantics report the selected state and keep their label. The panel sentence is read once.

## 4. Page and regression tests

- [ ] Wire `onDeploy`, the busy flag and the shell message in `orion_game_page.dart`, and use the short map title in the shell.
- [ ] Remove the crest descriptors, their string and the `pubspec.yaml` line, and update the art and scene tests that load a crest.
- [ ] Update every flow that opened a briefing from a node to select and then Deploy, through one shared test helper. Search `test/` and `integration_test/` for `sector-stage-`, `find.text('Ember')`, `mapLabel` and `PATROL MAP`: the flows are spread over the page, language, tips, sell, camera and scene suites. The integration smoke test runs only in CI, so check it by hand.
- [ ] Remove the deleted keys from the allowlist in `design_system_tripwire_test.dart`.
- [ ] Page tests: open a briefing, dismiss it and find the same route selected. Clear Ember Road and find Frozen Rail Yard selected on return. Reset the campaign from a later route and find Ember Road selected. A failed save shows its message on the map.
- [ ] Delete the unused strings, regenerate, and run the parity test.
- [ ] Update the map notes in `CLAUDE.md`.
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
- [ ] **AC3 · Launch.** With Profile A, select Ember Road, deploy, inspect the briefing and dismiss it. Ember Road is still selected. Select Frozen Rail Yard, deploy, change the squad order and launch. The battle is Frozen Rail Yard with that squad in that order, and the order persists after a reload.
- [ ] **AC4 · Progress moves the map on.** With Profile C, Ember Road is selected and the other six are locked. Win Ember Road and return to the map: it shows its medal, and Frozen Rail Yard is open and selected.
- [ ] **AC5 · Visual parity.** Compare Profile A with both attached map mockups and `Last-Hearth.html`. Compare the locked, fully cleared and language states with `map-screens-390.jpg` and `map-screens-320.jpg`. Compare the saving state from a widget test capture, because a web save can finish before the next frame.
  - Expected differences from the first package: the shell bars, medal icons on cleared routes, the reason inside the locked button, the 56 px button and Material icons. Any other layout or styling difference is a failure.
- [ ] **AC6 · Languages and accessibility.** Repeat AC1 and AC2 in English, Japanese and Traditional Chinese at both sizes. No text is clipped or ends in an ellipsis, judged from the screenshots. The accessibility snapshot names all seven routes with their status, the selected one, the panel and the button in the active language. Every control is reachable by tap.
- [ ] **AC7 · Clean run.** The console shows no errors.

Attach captures of Profiles A and B and of a locked route, at both sizes, to the PR and the Plane ticket. Record the tested commit, viewports and results in the PR body. The PR stays draft until every check passes.
