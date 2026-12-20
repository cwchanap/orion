# HPA-999 — Camp roster and leveling redesign: design

**Linear:** [HPA-999 · Orion: Redesign the Camp roster and leveling view](https://linear.app/cwchanap/issue/HPA-999/orion-redesign-the-camp-roster-and-leveling-view). Tracker: [HPA-1110](https://linear.app/cwchanap/issue/HPA-1110/orion-last-hearth-menu-redesign-and-character-previews-tracker) (step 2 of 3). Unblocked by [HPA-1000](https://linear.app/cwchanap/issue/HPA-1000/orion-animate-the-selected-character-in-camp-and-codex) (merged, PR #74). Sibling: [HPA-998](https://linear.app/cwchanap/issue/HPA-998/orion-redesign-the-codex-gallery-and-character-reference) Codex, which reuses the shared parts this ticket adds.

**Baseline:** main `6f95a45`. **References** (ticket attachments): `Last-Hearth.html` (Camp roster and detail screens), `Roster · 390 × 844`, `Roster · 320 × 568`, `Camp · 390 × 844`, `Camp · 320 × 568` and `Signatures.png` (1448×1086, a 4×3 grid of 362 px icons in Codex order, Hikari to Mio).

## 1. Goal and scope

Camp leads with art instead of text. The roster is a three-column portrait grid with a squad filter. The detail shows the animated preview, a compact character header, labeled stat icons, the illustrated tier-three signature, the next-level gain and one gold Level Up action.

**In scope**

- **Roster.** Three-column face-art tiles: recruited members first, then locked silhouettes. Each tile shows a rank chip, short name, `Lv N` and a squad marker. A toolbar shows the recruited count and a **Squad n/6** filter toggle. Tapping a locked tile opens a dialog that explains recruitment.
- **Detail.** A header with Back, the Camp title, the Scrip chip and a Profile button. Below it: `CharacterPreview` (HPA-1000, unchanged), the identity header, the stat strip, the signature tile, the gain row and the gold Level Up button. The Profile button opens a dialog with the portrait and the biography.
- **Shared parts** in one new file, so HPA-998 can reuse them: the identity header, the stat strip and the signature tile.
- **One new asset:** the supplied signature sheet, downscaled and stored in DVC, with one descriptor per character.
- New and changed strings in the English, Japanese and Traditional Chinese ARB files.

**Non-goals**

- Codex, Flare and Map. HPA-998, HPA-996 and HPA-995 own them. Codex adopts the shared parts in HPA-998.
- Rules, balance, prices, save format, squad editing and navigation targets. Level Up keeps its committed save path (`CampaignSave.withLevelUp` through the page's save queue).
- `CharacterPreview` behavior and its stage-height formula.
- No new artwork beyond the supplied sheet. No audio. No icon package: icons come from Material `Icons`.
- No persisted filter state and no sorting options. No compatibility shims for removed sheet widgets or ARB keys.

## 2. Behavior

| Event | Result |
| --- | --- |
| Open Camp | The shell top bar stays as it is (Camp title, medals, Scrip, Settings). A toolbar row shows `9 / 12 recruited` and a **Squad 4/6** toggle, which starts off. The grid shows owned members in `Character.values` order, then locked members. |
| Toggle the squad filter on | The grid shows only owned squad members, in roster order. Locked tiles are hidden. The toggle shows its on state (gold border and text) and exposes `toggled: true` to screen readers. |
| Tap an owned tile | The detail opens for that member. The shell top bar is hidden while the detail is open. |
| Tap a locked tile | A dialog titled `NOT RECRUITED` says "Use a signal flare to recruit more characters." It has a close button. No detail opens, and no purchase control is reachable. |
| Previous/next in the preview | Cycle the owned members **visible under the current filter**, wrapping. With one visible member or none, the arrows are hidden (HPA-1000 contract). |
| Back, system back, or a shell tab change | Return to the roster, or leave Camp, and the shell top bar returns. The filter state is kept while Camp stays mounted and resets when Camp remounts. |
| Profile button | A dialog shows `fullName`, the portrait (contain fit, at most about 46% of the viewport height) and the bio. It closes with the Material `CloseButton`. |
| Signature tile | It is collapsed by default. Expanding it shows the signature effect text (`character.signature.role`). |
| Level Up enabled | The button reads `LEVEL UP │ ⟨Scrip icon⟩ 340`. A press calls `onLevelUp(character, displayedLevel)` once, as today. |
| Level Up gated | Disabled. At maximum level the label is `MAX LEVEL REACHED`. With insufficient Scrip it is `NEEDS {price} SCRIP`. While a save is in flight it shows the loading state and `SAVING…` in a live region. These are the existing gate rules and strings; the reason moves from the line above the button into the button label. |
| After a purchase | The page publishes the committed save. Level, stats, gain row and Scrip chip update together. The squad order is untouched. |

## 3. Layout (parity targets from the mockup)

All sizes are logical pixels. **Compact** means a viewport height under 740, the mockup's container breakpoint.

**Roster**

- **Toolbar:** height 48, 14 px side inset. It holds a `groups_rounded` icon, the bold text `campRecruitedCount`, and a right-aligned toggle chip: `filter_list_rounded` + `campSquadCount`, 36 px high with an 8 px radius.
- **Grid:** always three columns, with 10 px gaps and 14 px side padding. The child aspect ratio is about 0.79, which gives tiles about 115×146 at 390 px and 92×117 at 320 px. Recompute the ratio against both mockups during implementation. The grid scrolls, and the final row must be reachable above the tab bar.
- **Tile:** a `BeveledRectangleBorder` (radius about 8) with a 1.3 px rank-colour edge. Inside it:
  - Face art (`OrionArt.characterFace`), cover-fitted with a per-member horizontal focus. The focus values come from the mockup (`--focus`, x% at y 40%) and live in one private const list.
  - A top-left rank chip: the rank letter in rank colour on `#05112d`, with a bevelled corner.
  - A top-right squad marker for squad members: a gold `#ffe399` badge with a dark `groups_rounded` icon.
  - A bottom row with the short name (`nameWithoutEpithet`) on the left and gold `Lv N` on the right, over a bottom scrim. The name ellipsizes.
- **Locked tile:** the existing `orionLockedPortraitFilter` over the face art at low opacity, a centred `lock_outline_rounded` icon and the rank chip. No name.

**Detail** (top to bottom)

1. **Header:** the shell chrome plate style. It holds Back (`arrow_back_rounded`, `commonBack`), the title `commonCamp`, the Scrip `OrionResourceChip` and a Profile button (`person_outline_rounded`, `campProfileButton`). It owns the top safe area while the shell bar is hidden.
2. **Scroll region:** `CharacterPreview(accent: creditGold)` with the HPA-1000 stage height, then the identity header, the stat strip and the signature tile, with gaps of 8 (compact) or 12.
3. **Pinned purchase strip** (always reachable): the gain row, then the gold button. The button is 45 px high when compact and 54 otherwise.

**Shared parts** (`lib/game/ui/character_detail_parts.dart`)

- **`CharacterIdentityHeader(character)`:** a bevelled rank badge (53×51, or 44×43 when compact) with the letter in rank colour, then the upper-case `fullName` and the `role` in cyan.
- **`CharacterStatStrip(character, stats, valueColor)`:** a bordered row of 3–4 equal cells, each with an icon, a label and a value. The cells are the **primary** cell, Interval and Range, plus the secondary metric when the style has one. The primary cell is Damage, or Drone dmg for drone members whose direct damage is 0; in that case the secondary cell is not repeated. Camp passes `textPrimary`; Codex will pass `systemCyan`. Icons:

  | Cell | Label key | Icon |
  | --- | --- | --- |
  | Damage | `inspectorStatDamage` | `whatshot_rounded` |
  | Interval | `characterStatInterval` (new) | `timer_outlined` |
  | Range | `inspectorStatRange` | `gps_fixed_rounded` |
  | Slow | `inspectorStatSlow` | `ac_unit_rounded` |
  | Splash | `inspectorStatSplash` | `flare_rounded` |
  | Pierce | `inspectorStatPierce` | `north_east_rounded` |
  | Corrosion | `inspectorStatCorrosion` | `science_outlined` |
  | Chain | `inspectorStatChain` | `bolt_rounded` |
  | Drone dmg | `inspectorStatDroneDamage` | `rss_feed_rounded` |

  Values reuse the existing formatting (`number`, `cadence`, `inspectorValueSeconds`, `inspectorValuePerSecond`). Laser and gravity-well styles have no secondary metric (`TowerStatScale`), so they show three cells.
- **`CharacterSignatureTile(character)`:** a Material `ExpansionTile` in the panel style. The leading widget is the illustrated icon (40 px, or 34 when compact; decorative, excluded from semantics), then the `signatureName`, a `TIER 3` tag (`characterSignatureTier3`) and the chevron. The expanded body is the signature effect in `OrionTypography.prose`. `ExpansionTile` supplies the expanded and collapsed semantics.
- **`characterPrimaryStat(stats) → (TowerSecondaryMetric?, double)`:** a small helper shared by the strip and Camp's gain row, so both always name the same channel.

**Gain row:** `Lv 8 → 9 │ Damage 35.1 → 36.4`. The next values are `naniteGreen`, and the arrows are `arrow_forward_rounded` icons. It is built from separate widgets: `Lv` and the numbers are allowed literals, and the stat label is one whole ARB string, so no translated text is sliced. At maximum level it reads `Lv 40 / 40`. One merged `Semantics` reads `campLevelGainSemantics`, or `campMaxLevelReached` at the cap.

## 4. Modules and data

- **`camp_view.dart`:**
  - Rewrite `_buildRoster` with the toolbar and the fixed three-column grid, and add `_squadOnly`.
  - Rewrite `_CharacterCard` with face art, the bevel, the squad icon and a locked tap that opens the dialog.
  - Rewrite `_CharacterSheet` with the new header, the shared parts, the gain row and the gold button.
  - Add the profile and locked dialogs as private functions.
  - Delete `_SheetStatBar`, the level bar, `_measureLabel` and the pill layout code.
  - Add `ValueChanged<bool>? onSheetOpenChanged`, fired when `_sheet` changes between null and non-null. Never fire it from `dispose`.
- **`orion_menu_shell.dart`:** add `bool showTopBar = true`. When it is false, render the same top safe-area spacer the keyboard branch already uses.
- **`orion_game_page.dart`:** add `bool _campSheetOpen`, set by `onSheetOpenChanged`. Pass `showTopBar: !(_activeView == _ShellView.camp && _campSheetOpen)`. Reset the flag whenever the shell view changes, because a remounted Camp starts on the roster.
- **`orion_primary_button.dart`:** add an optional `int? cost`. When it is set, the label is followed by a 1 px divider, `payments_rounded` and `grouped(cost)`, and the button's semantics label becomes the caller-supplied `semanticsLabel` (`campLevelUpCost`). HPA-996 can reuse it for flare prices.
- **`orion_atlas_sprite.dart`:** add `OrionArt.characterSignature(Character c)`. It reads one shared sheet `reactor_rim_ui/signatures/signature-sheet.png`. The source rect is cell `c.index` of a 4×3 grid (`col = i % 4`, `row = i ~/ 4`, cell = image width/4 × height/3). It uses `semanticLabel: signatureName`, `fallbackIcon: Icons.auto_awesome_rounded` and `filterQuality: FilterQuality.medium`. Because `Character.values` order is Hikari to Mio, it matches the sheet's Codex order with no lookup table.
- **Asset:** `Signatures.png`, downscaled once with `sips` to 724×543 (181 px cells, enough for a 40 px icon at 4×). It is saved as `assets/images/reactor_rim_ui/signatures/signature-sheet.png` in the DVC-tracked `reactor_rim_ui` directory, so only `reactor_rim_ui.dvc` changes in Git. Add the `signatures/` folder to `pubspec.yaml`.
- **ARB** (en, ja and zh; zh_Hant inherits), terms from `GLOSSARY.md`:
  - **New:** `characterStatInterval` "Interval", `characterSignatureTier3` "TIER 3", `campProfileButton` "Character profile", `campLockedBody` "Use a signal flare to recruit more characters.", `campSquadFilterLabel` "Show only squad members", and `campLevelGainSemantics` "Level {level} to {next}, {stat} {current} to {nextValue}". The signature descriptor labels each icon with the existing `signatureName`, so it needs no art key.
  - **Reworded** to match the mockup: `campRecruitedCount` → "{count} / {total} recruited" and `campSquadCount` → "Squad {count}/{max}".
  - **Deleted** when nothing references them any more: `campSheetTitle`, `campSignatureSkill`, `campBattleTier3`, `campSquadTag`.

## 5. Trade-offs

- **Callback flag instead of lifting `_sheet` into the page.** The page needs only one bit, to hide the shell bar. CampView keeps owning its selection, its PopScope and its previews. HPA-998 can add the same callback for Codex.
- **The detail draws its own header instead of the shell taking a configurable bar.** The Profile action and Back belong to Camp's state; a slot API in the shell would be a one-off.
- **Fixed three columns.** The squad marker is now an icon, so the old text-width-driven column count has nothing to measure. Large text ellipsizes the name instead of dropping columns.
- **One downscaled sheet with source rects instead of 12 files.** This matches how `OrionArtDescriptor` already slices atlases, and it keeps a single DVC object.
- **`ExpansionTile` and `BeveledRectangleBorder`** are native, so no custom accordion or clipper is needed.
- **The gate reason moves into the button**, as in the mockup. The strings and colours do not change, and the saving state keeps its live region.

## 6. Verification summary

- **Widget tests (`camp_view_test.dart`, rewritten where the layout changed):**
  - Roster: order, three columns at both sizes, face art and focus, squad marker, the filter toggle (contents, toggled semantics, locked hidden) and the locked dialog.
  - Detail: arrows cycle visible owned members and wrap; the Profile dialog shows the portrait and bio.
  - Shared parts: stat strip cells per style (including the drone primary), signature expand and collapse.
  - Purchase: the gain row matches `levelUpCost` and the scaling factor; button states for enabled, max, needs-Scrip and saving; a single fire per press.
  - `onSheetOpenChanged` sequencing.
- **Other unit and widget tests:**
  - `orion_menu_shell_test`: `showTopBar: false` keeps the safe-area spacer and the tab bar.
  - Page test: opening the detail hides the shell bar, and a tab change restores it.
  - `orion_art_test` and `scene_art_contract_test`: the sheet is registered at 724×543 (27 → 28 entries), it has 4×3 square cells, and each character maps to cell `index`.
  - `orion_primary_button_test`: the cost slot and its semantics.
  - `l10n_test` parity.
  - `l10n_layout_test`: the Camp roster, filtered roster, detail (signature expanded), profile dialog and locked dialog at 390×844 and 320×568 in en, ja and zh, with no overflow and no stray Latin runs.
- **Web E2E** through Playwright MCP on one release web build, as described in the plan.
