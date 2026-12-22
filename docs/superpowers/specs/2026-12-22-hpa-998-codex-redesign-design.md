# HPA-998 — Codex gallery and character reference redesign: design

**Linear:** [HPA-998 · Orion: Redesign the Codex gallery and character reference](https://linear.app/cwchanap/issue/HPA-998/orion-redesign-the-codex-gallery-and-character-reference). Tracker: [HPA-1110](https://linear.app/cwchanap/issue/HPA-1110/orion-last-hearth-menu-redesign-and-character-previews-tracker) (step 2). Its blocker, HPA-1000 (PR #74), is merged, and so is its sibling HPA-999 Camp (PR #75), which added the shared parts this ticket reuses.

**Baseline:** main `2e5cc11`. **References** (ticket attachments): `Characters · 390 × 844`, `Characters · 320 × 568`, `Codex · 390 × 844`, `Codex · 320 × 568` and `Last-Hearth.html`.

## 1. Goal and scope

The Characters tab becomes a portrait gallery, and a member's reference becomes its own screen instead of a panel below the grid. It uses the same presentation as Camp, in cyan and read-only.

**In scope**

- **Gallery:** all 12 members in four columns, whether or not they are owned. Search and the four section tabs stay above it. The tabs gain icons.
- **Detail:** a header with Back and an `Lv 1` chip, the animated preview, the identity header, the stat strip, an expandable signature, an expandable profile, and a battle-gold cost row.
- **Shared parts:** one face tile and one detail header, extracted from Camp and used by both screens.
- New strings in English, Japanese and Traditional Chinese.

**Non-goals**

- Rules, balance, saves and `CodexData`. It already holds the level-one stats and the three costs.
- The content and layout of Enemies, Effects and Stages. The mockup draws them as simple accordions with sample text, but the ticket only asks that they keep working. They only share the restyled tab row.
- The mockup's restyled shell top bar and tab bar. HPA-999 left the shell as it is, and so does this ticket.
- The preview's stage height and animation.
- New artwork, audio or dependencies. The signature sheet shipped with HPA-999.
- Compatibility shims for the removed panel, its keys or its strings.

## 2. Behavior

| Event | Result |
| --- | --- |
| Open Codex | The Characters gallery shows. Nothing is preselected. |
| Search | It filters by the existing terms: names, role, style and signature. The gallery keeps its order and shows the existing "no matches" message when empty. |
| Tap a tile | The keyboard closes and the detail opens. The shell top bar hides, as in Camp. |
| Previous / next | Cycle the **current search results** and wrap. The arrows are hidden when there is one result. |
| Back or system back | Return to the gallery with the same query, results and scroll position. The shell top bar returns. |
| Change shell tab | Leave Codex. Reopening it starts on an unfiltered gallery, as today. |
| Expand the signature | Show the effect text, then the tier-three stats. |
| Expand the profile | Show the biography, then the level-one special stats that the strip has no room for (for example slow strength or chain range), then **View portrait**. |
| View portrait | Opens the same portrait dialog that Camp's Profile button opens. |

The detail always shows level-one values. It never reads the owned level or the Scrip balance, and it has no purchase action.

## 3. Layout

Sizes are logical pixels. **Compact** means a viewport height under 740, as in Camp.

**Gallery**

- **Tabs:** four separate rounded cards with an icon above the label. The height stays 48 at both sizes (the mockup uses 56 and 48), so the tap target and the keyboard-collapse rule do not change. Icons: `people_outline_rounded`, `pest_control_rounded` (Material has no skull), `auto_awesome_outlined` and `map_outlined`.
- **Grid:** 14 px side padding and 8 px gaps. Tiles are about 85×186 at 390 px and 67×115 at 320 px, so the aspect ratio is about 0.46, or 0.58 when compact.
- **Large text:** four columns hold up to 1.5× text. Above that, the existing `_tileColumns` rule reduces the count so that names stay whole, and the wider tiles use Camp's 0.79 ratio.
- **Tile:** the Camp bevel, rank-colour edge and rank chip. The face art fills the space above a 30 px name band, so the name never covers the face. The crop uses Camp's horizontal focus values with the mockup's vertical position (35%, against Camp's 40%). The name is centred. There is no level, lock or squad marker.

**Detail**, top to bottom, in one scroll view on the Camp info panel:

1. **Header** (fixed): Back, the Codex title, and the `Lv 1` chip.
2. `CharacterPreview` with the cyan accent.
3. `CharacterIdentityHeader`.
4. `CharacterStatStrip` with **cyan icons and white values**, as the mockup draws it.
5. The signature tile with a cyan `TIER 3` tag.
6. The profile tile, with the member's face art as its icon.
7. **Cost row:** Deploy, Tier 2 and Tier 3. Each cell has a label, the gold `Icons.hexagon` and the amount. The hexagon is the battle HUD's gold icon, while Scrip uses `payments_rounded` everywhere, so the two currencies cannot be confused. Screen readers hear "gold". The cells stack above 1.5× text.

## 4. Modules

- **`character_detail_parts.dart`** (shared by Camp and Codex)
  - **`CharacterFaceTile`**, extracted from Camp's `_CharacterCard`: the bevelled clip, cropped face, rank chip, rank edge, tap and semantics. Camp passes its lock, squad marker and level row as overlays and looks the same as before. Codex passes a name footer.
  - **The portrait dialog**, moved from Camp so that both screens open the same one.
  - **`CharacterDetailHeader`**, extracted from Camp's `_SheetHeader`: Back, a title and trailing widgets.
  - **`CharacterStatStrip`**: replace `valueColor` with `accent`, which colours the icons. Values are always `textPrimary`. HPA-999 planned cyan values for Codex, but the mockup puts the accent on the icons.
  - **`CharacterSignatureTile`**: add an accent and an optional details slot. Its panel becomes a small shared expandable tile, which the Codex profile also uses.
- **`codex_view.dart`**
  - Replace `_selectedCharacter` with a nullable open member. Null shows the gallery. A `PopScope` and an `onDetailChanged` callback follow Camp's pattern.
  - The query, the section scroll controllers and the storage bucket already live in the state object, so Back restores them without extra code.
  - Delete the inline character panel, its scroll-to-reveal code, the "All signatures" list, the stat bars and the old tile. The enemy panel and its reveal code stay.
- **`character_preview.dart`**: delete `initialPaused` and `onPausedChanged`. They existed because the old Codex list could dispose the preview while scrolling. The new detail keeps it mounted.
- **`orion_game_page.dart`**: one "open member" field replaces `_campSheet` and serves both tabs, because only one is mounted at a time. Camp keeps its ownership guard. The Codex needs none.
- **Strings:** new keys for the gallery tile, the level chip, the profile label, and the cost labels and semantics. Tier 2 and Tier 3 use one `Tier {tier}` key. Delete the Codex keys that lose their last use.

## 5. Trade-offs

- **Search stays a visible field, not the mockup's top-bar icon.** In the mockup the icon opens the same field in the same place, below the tabs, but it takes the slot of the Settings button. Following it would remove Settings from the Codex and move search state into the page and the shell, both of which HPA-999 left alone. The cost is one extra row above the gallery. At 320 × 568 the third row needs a short scroll.
- **A separate detail screen.** It matches Camp and removes the scroll-to-reveal code. Comparing members now takes the arrows instead of a tap on the grid.
- **No "All signatures" list.** The mockup has none. Each signature is in its member's detail, and search finds signatures by name or effect.
- **Extract from Camp now.** The tile and header have a second user, so sharing them is cheaper than a copy. Camp's existing tests guard the extraction.
- **Detailed stats go inside the two expandable tiles.** The ticket asks for them, but the mockup does not draw them. This keeps the default view short without adding a third accordion.
- **The cost row scrolls with the content.** It is reference information, not an action. The shared preview is taller than the mockup's (339 against 295 px at 844, and 190 against 165 at 568), so the row can start below the fold.
