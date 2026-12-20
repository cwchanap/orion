# HPA-999 — Camp roster and leveling redesign: implementation plan

**Ticket:** [HPA-999](https://linear.app/cwchanap/issue/HPA-999/orion-redesign-the-camp-roster-and-leveling-view). **Spec:** [2026-12-20-hpa-999-camp-redesign-design.md](../specs/2026-12-20-hpa-999-camp-redesign-design.md).

**Delivery:** one draft PR on `jack65786656/hpa-999-orion-redesign-the-camp-roster-and`, which also carries these docs. The PR changes no rules, balance, prices, save format, battle code, dependencies or CI. The only new asset is the supplied signature sheet.

**Global constraints:**

- Run `dvc checkout` and confirm `dvc status --json` is `{}` before any Flutter command.
- Commit no images to Git. Keep mockups, captures and evidence in `tmp/` or the PR thread.
- New player-facing strings land in all three ARB files in the same commit. Run `flutter gen-l10n` after each ARB edit.
- The UI reads game state only through the props the page passes in. Purchases keep the existing `onLevelUp` path.
- Leave `CharacterPreview` unchanged.

## 0. Baseline

- [ ] Run `dvc checkout` and confirm `dvc status --json` == `{}`, then `flutter pub get`.
- [ ] Run `flutter test test/widget/camp_view_test.dart test/widget/orion_menu_shell_test.dart test/widget/orion_art_test.dart test/widget/orion_primary_button_test.dart test/widget/orion_atlas_sprite_test.dart test/widget/design_system_tripwire_test.dart test/game/scene_art_contract_test.dart test/widget/l10n_test.dart test/widget_test.dart` and record that they pass. `test/widget_test.dart` holds the page-level purchase, squad and reset tests that §3, §6 and §7 update.

## 1. Localized strings

- [ ] Add these keys to `app_en.arb`, `app_ja.arb` and `app_zh.arb`, with `@` metadata where a key has placeholders:
  - `characterStatInterval`
  - `characterSignatureTier3`
  - `campProfileButton`
  - `campLockedBody`
  - `campSquadFilterLabel`
  - `campLevelGainSemantics` (`{level}`, `{next}`, `{stat}`, `{current}`, `{nextValue}`, all String)
- [ ] Reword `campRecruitedCount` and `campSquadCount` in English to the mockup casing (spec §4). Adjust ja and zh only if their meaning changes.
- [ ] Run `flutter gen-l10n`, commit the generated files and run `test/widget/l10n_test.dart`. This step comes first because later steps read the keys, and the pre-commit hook runs `flutter analyze`.

## 2. Signature sheet (asset and descriptor)

- [ ] Fetch a fresh signed URL for `Signatures.png` from HPA-999's attachments (`get_issue` → `attachments`).
- [ ] Downscale the sheet into a new `signatures/` folder: `sips -z 543 724 Signatures.png --out assets/images/reactor_rim_ui/signatures/signature-sheet.png`. Check the result is exactly 724×543 and that the cell edges still line up (crop one cell and view it).
- [ ] Add `- assets/images/reactor_rim_ui/signatures/` to `pubspec.yaml`.
- [ ] Run `dvc add assets/images/reactor_rim_ui`; only `assets/images/reactor_rim_ui.dvc` may change in Git. Stage and commit the pointer explicitly.
- [ ] Before `git push`, check the DVC credentials (`.dvc/config.local` plus a token file outside the repo). Run `dvc push` in the background with a short wait so a browser-OAuth hang is caught.
  - If the push cannot finish, stop and report the blocker.
  - Never push the pointer commit without its object.
- [ ] In `orion_atlas_sprite.dart`, add `OrionArt.characterSignature(Character)` (spec §4):
  - Build it as a cached `Map<Character, OrionArtDescriptor>`, like `_characterFaces`.
  - The source rect is cell `character.index` of a 4×3 grid.
- [ ] Tests:
  - `scene_art_contract_test.dart`:
    - add `'reactor_rim_ui/signatures/signature-sheet.png': (724, 543)` to the size map and change 27 → 28;
    - confirm the downscaled PNG is still opaque RGB (`file` shows no alpha), so it passes the existing full-bleed check for `reactor_rim_ui/`;
    - do **not** add it to `atlases`: that check expects RGBA sprites with transparent cell gutters, and these icons run edge to edge.
  - `orion_art_test.dart`:
    - every `Character` resolves to the sheet path;
    - `sourceRectFor(imageWidth: 724, imageHeight: 543)` gives a 181×181 rect at `(index % 4 · 181, index ~/ 4 · 181)`;
    - Hikari is cell 0 and Mio is cell 11;
    - the semantic label is `signatureName`.

## 3. Shell flag and page wiring (test first)

- [ ] `orion_menu_shell_test.dart`: with `showTopBar: false`, check that:
  - the `_TopBar` content (medals chip, Settings) is absent;
  - the child starts below the top safe-area inset (`MediaQuery.padding.top` = 24 in the test);
  - a `feedback` message renders above the child;
  - the tab bar still renders.
- [ ] Implement `OrionMenuShell.showTopBar` (default `true`). The false branch reuses the existing keyboard-open `SafeArea` spacer and keeps `removeTop` on the child (spec §3: the shell owns the inset).
- [ ] `CampView`:
  - Add `ValueChanged<Character?>? onSheetChanged`.
  - Route every `_sheet` change (tile tap, arrows, Back, PopScope) through one `_setSheet(Character?)` helper that updates the state and then calls the callback.
  - Never call it from `build`, `didUpdateWidget` or `dispose`.
- [ ] `orion_game_page.dart`:
  - Add `Character? _campSheet`, and pass `onSheetChanged: (c) => setState(() => _campSheet = c)`. Clear it wherever `_activeView` changes.
  - In `_buildMenuShell`, derive `campSheetOpen = !profileMissing && _activeView == _ShellView.camp && _campSheet != null && _ownedLevels.containsKey(_campSheet)`, and pass `showTopBar: !campSheetOpen`.
- [ ] Page test (reuse the existing game-page harness that pumps the menu shell):
  - Open Camp and tap an owned tile: the shell Settings button is gone and the detail Back is present.
  - Tap the Flare tab, then Camp again: the roster shows with the shell bar.
  - Open the detail again, then use system back: the shell bar returns.
  - With a missing profile, the shell bar is shown.
- [ ] **Reset from the roster** (`test/widget_test.dart`):
  - The two reset-guard tests ("an in-flight reset holds Level Up off the write path from an open sheet" and "a failed reset queues no purchase and leaves Level Up retryable") open a sheet and then tap Settings. Settings now lives only in the hidden shell bar, so both would stop before reaching the write guard. Rewrite them to:
    1. start the delayed reset from the Camp **roster**, where the shell bar and Settings are visible;
    2. tap Haruto while the reset is pending;
    3. check that Level Up is disabled (loading) and a tap queues **zero** saves (`store.saveCalls == 0`);
    4. finish with a successful reset and with a failed one, keeping both completion outcomes the current tests check (a failed reset leaves Level Up retryable, with one save after the retry press).
  - **Ownership loss through a real path**, with no new test hook:
    1. Give the fixture a non-starter, for example `Character.sayo: 3`.
    2. Start the delayed reset from the roster, open Sayo while it is pending, then let the reset complete.
    3. The page publishes `CampaignSave.empty` (starters only, `orion_game_page.dart` reset completion), so check that Camp falls back to the roster and the shell bar (Settings) returns.
  - Keep `openResetCampaignDialog` as it is; only the order of the calls changes.

## 4. Gold button cost slot and art fit

- [ ] `orion_primary_button_test.dart`:
  - With `cost: 340`, the button paints `LEVEL UP`, the Scrip icon and `340`, and the semantics label equals the supplied `semanticsLabel`.
  - With `liveRegion: true`, the button's semantics node reports `liveRegion`.
  - At 320 px wide with 2× text, and with the Japanese label, the cost button shows no overflow and stays at least 48 px high.
  - With `cost: null`, rendering does not change.
  - With `bevelled: true`, the frame decoration, the inset-edge clip and the `TextButton` shape all use the same `BeveledRectangleBorder` path. Check this for an enabled button (`cost` set) and a gated one (`cost: null`, disabled), since `bevelled` must not depend on `cost`.
  - A default caller (`bevelled: false`) keeps its rounded `BoxDecoration`, its `RoundedRectangleBorder` and its golden or size assertions.
- [ ] Add these to `OrionPrimaryButton` (spec §4):
  - `int? cost`, `String? semanticsLabel` and `bool liveRegion = false`, with the label and cost row wrapped in `Flexible` + `FittedBox(fit: BoxFit.scaleDown)`;
  - `bool bevelled = false`. When it is true, build one `BeveledRectangleBorder(borderRadius: BorderRadius.circular(_radius))` and use it for:
    - the frame: a `ShapeDecoration` with the existing `orionPrimaryFill` and edge;
    - the inset-edge painter: clip to `shape.getOuterPath(rect)` deflated by `inset`, instead of `clipRRect`;
    - the `TextButton` `shape`, so the ink and hit shape match.

  `icon` stays required. No other caller changes. Camp passes `bevelled: true` in every state.
- [ ] `orion_atlas_sprite_test.dart`:
  - `fit: BoxFit.cover` and `alignment` reach the `Image` on the `cacheWidth` branch, and the defaults remain `contain` and `center`;
  - non-default values without `cacheWidth` trip the assert.
- [ ] Implement `OrionAtlasSprite.fit` and `alignment` (spec §4).

## 5. Shared detail parts (test first)

New `lib/game/ui/character_detail_parts.dart`, with tests in a new `test/widget/character_detail_parts_test.dart`:

- [ ] `characterPrimaryStat(TowerStats)`: returns Damage when damage is above 0, otherwise the drone-damage metric. Test it for one member of each style; Tetsuo gets drone damage.
- [ ] `characterFaceFocusX(Character)`: an exhaustive `switch` with no default, holding the mockup's `--focus` values `[69, 48, 40, 49, 57, 78, 80, 49, 78, 61, 50, 43]` % in `Character.values` order. Test Hikari → 0.69 and Mio → 0.43.
- [ ] `CharacterIdentityHeader`:
  - the rank letter is painted in rank colour on a `BeveledRectangleBorder`;
  - `fullName` renders through `OrionTitle` and `role` is shown;
  - in compact mode (height < 740) the badge is 44×43, otherwise 53×51.
- [ ] `CharacterStatStrip`:
  - cells, icons and labels follow the spec §3 table;
  - laser, gravity-well and drone styles show three cells, and the other styles four;
  - values match the existing formatter output for a fixed level;
  - `valueColor` is applied.
- [ ] `CharacterSignatureTile`:
  - it starts collapsed and shows the illustrated icon (`OrionArt.characterSignature`), `signatureName` and `TIER 3`;
  - tapping it expands to show `signature.role`;
  - semantics report expanded and collapsed;
  - the icon is excluded from semantics.

## 6. Camp roster (test first)

Update `camp_view_test.dart`. Replace the pill and stat-bar tests that no longer apply; do not keep dead assertions.

- [ ] Toolbar:
  - it shows `campRecruitedCount` and the `campSquadCount` toggle;
  - the toggle's semantics are `button`, `toggled` false then true, with the label `campSquadFilterLabel`.
- [ ] Grid:
  - always three columns at 390×844 and 320×568, including 2× text;
  - owned members come first in enum order, then locked members;
  - every tile uses `OrionArt.characterFace` with `fit: BoxFit.cover`, alignment `Alignment(2·characterFaceFocusX(c) − 1, −0.2)` and `cacheWidth == (max(tileWidth, tileHeight) · dpr).round()`;
  - the name line is `displayName` (Shiori shows "Shiori", not "Dr. Shiori Kusanagi");
  - squad members carry the squad marker key (`camp-card-squad-<name>`), and the card semantics keep `campCardSquadSemantics`.
- [ ] Contrast: update `_campCardContrastTests` (do not delete them). Over the brightest portrait pixels, check:
  - the `orionTileRankPlate` rank chip with every rank colour;
  - the `orionSquadMarker` badge with its dark icon;
  - the bottom scrim with the name and `Lv`.

  All must reach WCAG 4.5:1.
- [ ] `orion_menu_shell_test.dart:406`: replace `find.text('SQUAD')` with the squad marker key count (2).
- [ ] **Face-art probes** (`camp_view_test.dart`): the fallback, silhouette and band-sampling tests ("portrait descriptors declare the roster fallback contract", "locked cards silhouette the shared portrait descriptor", "locked silhouette mutes chroma, crushes midtones, keeps shape" and the failed-load fallback near line 937) currently fail or stub `characterPortrait` and expect `Icons.person`. Retarget them:
  - fail or stub `OrionArt.characterFace` (`face.png`) and expect its `Icons.face_outlined` fallback;
  - sample bands **inside the cover crop** (after the focus alignment) and away from the centred lock icon;
  - keep the shape and desaturation assertions, so a uniform dark slab still fails, next to the chip contrast tests.
- [ ] **Page-level roster tests** (`test/widget_test.dart`): the squad assertions (`find.text('SQUAD 2/6')`, around line 6934) and the per-card `find.text('SQUAD')` badge checks (around 12563–12618) assume the old text badge. Update them to:
  - the toolbar toggle's `campSquadCount` text;
  - the per-card squad marker keys (`camp-card-squad-<name>`).

  Keep each test's save, retry and cue assertions.
- [ ] Filter on: only owned squad members are shown, in roster order, and no locked tile is present. Filter off restores the full grid.
- [ ] Locked tile:
  - its semantics are a button labelled `campCardLockedSemantics`;
  - a tap opens the dialog with `campNotRecruited` and `campLockedBody`;
  - no `character-sheet` appears and no `level-up-button` exists;
  - `CloseButton` dismisses the dialog.
- [ ] The final row scrolls fully above the bottom edge at 320×568 with the filter off.
- [ ] Implement it:
  - delete `_measureLabel` and the pill layout, and add `_squadOnly`;
  - add `orionTileRankPlate` (`#05112d`) and `orionSquadMarker` (`#ffe399`) to `orion_ui_theme.dart`;
  - keep the standalone (`embeddedInMenuShell: false`) header row and `campRecruitedChipSemantics`.

## 7. Camp detail (test first)

- [ ] Header:
  - Back, the `commonCamp` title, the Scrip chip and the Profile button (tooltip `campProfileButton`);
  - Back returns to the roster with the filter state kept.
- [ ] Profile dialog: it shows `fullName`, `OrionArt.characterPortrait` and `bio`, and `CloseButton` closes it.
- [ ] Arrows:
  - with the filter off, they cycle all owned members and wrap;
  - with the filter on, they cycle squad members only;
  - they are hidden when exactly one member is visible.
- [ ] Body order: `CharacterPreview`, `CharacterIdentityHeader`, `CharacterStatStrip(valueColor: textPrimary)`, `CharacterSignatureTile`.
- [ ] Gain row:
  - for Mio at level 8, it reads `Lv 8`, `9`, the primary label and the current and next values. The next value equals `towerStats(style, level: 1).scaleDamageChannels(characterScalingFactor(rank, 9))` for the primary channel;
  - Tetsuo shows drone damage;
  - at level 40 it reads `Lv 40 / 40`;
  - its merged semantics use `campLevelGainSemantics`, or `campMaxLevelReached` at the cap.
- [ ] Button states: keep the existing tests, updated for the reason now being in the button label.
  - Enabled: `campLevelUp` plus cost 340, and one `onLevelUp(mio, 8)` per press.
  - At the cap: disabled, `campMaxLevelReached`.
  - With 100 Scrip: disabled, `commonNeedsScrip(340)`.
  - Saving: loading, with `commonSaving` as the label; the button's semantics node is a live region (`liveRegion: true`); single-flight.
  - The button is 48 px high when compact and 54 otherwise, and never below 48.
- [ ] The purchase strip is pinned: at 320×568 with 2× text, the button is hit-testable without scrolling, and the scroll region holds the rest.
- [ ] **Page-level purchase tests** (`test/widget_test.dart`, around lines 6430–6464, 6513–6523, 6699–6713 and 12915): they expect single text nodes such as `→ 12.6`, `LV 2 / 40` and `LEVEL UP · 60`. The new layout breaks each of these:
  - the gain row draws the arrow as an icon and puts the current and next values in separate widgets;
  - the stat strip repeats the current value;
  - the price moves into the cost slot.

  Rescope each assertion:
  - gain-row values go through a key on the gain row (`camp-gain-row`) plus its merged `campLevelGainSemantics` label;
  - stat values go through the stat-strip cell keys (`character-stat-<metric>`);
  - the price goes through the button's semantics label (`campLevelUpCost`).

  Keep every save, retry, stale-press (displayed-level guard) and cue assertion.
- [ ] Implement it: rewrite `_CharacterSheet`, delete `_SheetStatBar`, the level bar and the `_sheetSecondary*` helpers that moved to the shared file. Delete ARB keys left without references (`grep` first): `campSheetTitle`, `campSignatureSkill`, `campBattleTier3`, `campSquadTag`.
- [ ] Update `roster_previews.dart` only if a constructor changed.

## 8. Layout and language coverage

- [ ] In `test/widget/l10n_layout_test.dart`, cover each of these at 390×844 and 320×568, in en, ja and zh:
  - the Camp roster;
  - the filtered roster;
  - the detail with the signature expanded;
  - the Profile dialog;
  - the locked dialog.

  They must show no overflow and no stray Latin runs in text, tooltips or semantics. Warm the face, portrait, signature-sheet and backdrop images where those scenarios already warm art.
- [ ] Image warming:
  - face and portrait tiles decode through Flutter's `ImageCache` (`cacheWidth`), so warm them with `precacheImage(ResizeImage(AssetImage(...), width: …))` at the cache width the tile requests;
  - the signature sheet and backdrops load through `Flame.images`, so add `reactor_rim_ui/signatures/signature-sheet.png` to `_gameImages`.
- [ ] `design_system_tripwire_test.dart`:
  - delete the now-stale `('lib/game/ui/camp_view.dart', 'DRONE DMG')` entry from `_vocabularyAllowlist`, or "every vocabulary allowlist entry is still needed" fails;
  - confirm the raw-colour test passes (new colours live in `orion_ui_theme.dart`) and the title test passes (`OrionTitle`);
  - add no new allowlist entries.

## 9. Gates

- [ ] Run `flutter gen-l10n`, `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test` and `flutter build web --release --no-web-resources-cdn`. All must pass.
- [ ] `git diff --stat origin/main` shows no binary image; only `.dvc` pointers may change.

## 10. E2E acceptance (MCP, web only)

Serve `build/web` locally and drive it with Playwright MCP in a fresh, isolated Chromium context (touch, portrait). Enable Flutter's accessibility tree by clicking the semantics placeholder, and reach controls through their accessible names with real taps.

**Fixtures.** Generate them with a throwaway script under `tmp/` from `CampaignProgressCodec.encode` (v4) and do not commit the script. Write each to `localStorage['flutter.orion.campaign.progress']` as a JSON-quoted string, then reload.

- **Fixture A** (mockup sample):
  - owned levels: Hikari 12, Akane 9, Elena 6, Shiori 5, Rin 7, Kaito 4, Sayo 1, Haruto 6, Mio 8;
  - squad: **[Mio, Hikari, Haruto, Akane]**. These are the mockup's four squad members, deliberately **not** in `Character.values` order. A filter that iterates the saved squad, or a purchase that sorts it before saving, then shows up as a failure;
  - Scrip: 1240.
- **Fixture B** (gates): Fixture A with Kaito at 40 and Scrip 50.

Evidence (screenshots and accessibility snapshots) goes to the PR and Linear, never Git.

**Acceptance criteria**

- [ ] **AC1 · Roster, filter and navigation** (Fixture A, both 390×844 and 320×568):
  - The grid shows 9 owned tiles first, then 3 locked tiles, in three columns. Each face is cropped on the face, as in the mockup, with no letterbox bands. Shiori's tile reads "Shiori". Scroll to the final row: every tile in it is fully visible above the tab bar.
  - Toggle **Squad 4/6** on. Exactly Hikari, Akane, Haruto and Mio show, **in that roster order** (not the saved order Mio, Hikari, Haruto, Akane). The toggle's accessibility node reports pressed or checked.
  - Open Hikari. Next visits Akane → Haruto → Mio → Hikari (wrapping) and Previous visits the reverse. No other member appears. Toggle the filter off (Back, then toggle) and reopen Mio: the arrows visit all 9 owned members.
  - Expand the signature: the Kitchen Fire effect text shows.
  - Tap Profile: the dialog shows Mio's portrait and bio, then closes.
  - Tap a locked tile: the recruitment dialog shows, no detail opens, and no Level Up control is in the accessibility tree.
- [ ] **AC2 · Purchase persists** (Fixture A, 390×844):
  - On Mio, record the Scrip chip, `Lv 8 → 9` and the primary stat `current → next` from the gain row. Read the stored profile and record its squad array.
  - Press Level Up once.
    - The Scrip chip drops by exactly the cost shown on the button (340).
    - The **gain row** now reads `Lv 9 → 10`. Neither header shows the level.
    - The stat strip's primary value equals the previously previewed next value.
  - Reload the page and reopen Mio:
    - the same Scrip, gain row and stat value show;
    - the stored squad array is still exactly `[Mio, Hikari, Haruto, Akane]`;
    - the Map briefing squad lists the same order. The briefing copies the committed list directly (`stage_briefing_sheet.dart`).
- [ ] **AC3 · Gates** (Fixture B):
  - Kaito's button is disabled with `MAX LEVEL REACHED`, and the gain row reads `Lv 40 / 40`.
  - Any other member's button is disabled with `NEEDS {cost} SCRIP`.
  - Tapping either button changes nothing: Scrip, level and stored profile are byte-identical before and after.
- [ ] **AC4 · Shell chrome:**
  - In the detail, the shell top bar (medals, Settings) is absent and the detail header shows Back, Camp, Scrip and Profile.
  - Back, system back (browser back), or a tab switch to Flare and back restores the shell bar and the roster.
  - The console shows no errors throughout AC1–AC4.
- [ ] **AC5 · Visual parity:**
  - Screenshot the roster, filtered roster and Mio detail at 390×844 and 320×568, and compare them with `Roster · 390 × 844`, `Roster · 320 × 568`, `Camp · 390 × 844`, `Camp · 320 × 568` and the `Last-Hearth.html` Camp screens.
  - Check the column count, tile proportions and crop, rank chip, squad marker, name and level row, toolbar, header, identity block, stat strip icons and labels, signature row with its illustrated icon, gain row, gold button and the absence of scrolling for the purchase strip.
  - Differences that come from real game data (levels, prices, stat values) are expected. Layout or styling differences are not.
  - If an attachment cannot be fetched, record the blocker and mark parity unverified.
- [ ] **AC6 · Languages and accessibility:**
  - Switch to English, Japanese and Traditional Chinese through Settings. At both sizes, capture the roster, the detail with the signature expanded, and both dialogs.
  - Labels are readable and nothing is clipped.
  - The Playwright accessibility snapshot names the filter toggle, Back, Profile, previous, next, pause, replay, the Level Up button (with its cost), the signature tile and each tile (including the squad and locked states) in the active language.
  - Every control is reachable by tap.
- [ ] **AC7 · Report:**
  - The PR body records the tested commit, browser and viewports, and each AC's result with links to its evidence, and lists anything unverified.
  - The PR stays draft until every AC passes. There is no manual sign-off step.
