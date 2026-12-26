# HPA-996 — Flare recruitment and draw results redesign: design

**Linear:** [HPA-996 · Orion: Redesign Flare recruitment and draw results](https://linear.app/cwchanap/issue/HPA-996/orion-redesign-flare-recruitment-and-draw-results). Tracker: [HPA-1110](https://linear.app/cwchanap/issue/HPA-1110/orion-last-hearth-menu-redesign-and-character-previews-tracker) (step 3). Nothing blocks it. Its siblings Camp (HPA-999) and Codex (HPA-998) are merged, and Map (HPA-995) is independent.

**Baseline:** main `39a9a41`. **References** (ticket attachments): `Flare · 390 × 844`, `Flare · 320 × 568` and `Last-Hearth.html`. The supplementary mockup `hpa-996-flare-screens.html` and its two captures show the states that the first package leaves out or simplifies: the refund line, the disabled and saving packs, and the full-screen results.

## 1. Goal and scope

The Flare screen leads with three large portraits, then shows the odds, what a duplicate pays back, the first-ten guarantee and two gold pack buttons. The results lead with who arrived. Everything that matters before spending is on the first screen, without a scroll at default text size.

**In scope**

- **Fire screen:** the portrait fan, the odds panel with a refund line, the guarantee line, and the two packs side by side.
- **Results:** one large portrait for a single flare; portraits of the new recruits and a compact 5 × 2 face grid for ten. The refund, the balance and both actions stay.
- New and changed strings in English, Japanese and Traditional Chinese.

**Non-goals**

- `FlareRules`, `CampaignSave.withFlareBatch`, odds, prices, refunds, the save format, and the page's purchase path. The page keeps rolling inside the queued save and reveals only a committed batch.
- The shell top bar and tab bar. HPA-999 and HPA-998 left them alone, and so does this ticket.
- Opening a Codex member from a portrait. The prototype does this, but the ticket does not ask for it.
- A reveal animation, new artwork, audio or dependencies. The mockup's tent background is the art the screen already uses.
- Compatibility shims for removed keys, widgets or strings.

## 2. Behavior

| Event | Result |
| --- | --- |
| Open Flare | Jin, Hikari and Akane show with the odds, the refund line and both packs. The guarantee line shows only while `firstTenFlareEligible` is true. |
| A pack is affordable | It shows its name and the Scrip price. |
| Not enough Scrip | That pack is disabled and its price line reads `NEEDS 1,000 SCRIP`. The other pack is not affected. |
| Tap a pack | Both packs are disabled. The tapped one shows a spinner and `SAVING…`, and is the only live region. If another write is in flight, such as a campaign reset, both show `SAVING…` and neither announces it. |
| Tap the other pack before the screen updates | It is ignored. The first pack keeps the spinner and the announcement, because the page accepted only that purchase. |
| The save fails | The existing shell message shows, and the packs become available again. |
| One flare commits | One large portrait with the member's name and either `NEW RECRUIT` or the refund. |
| Ten flares commit | Portraits of up to three new recruits, then all ten draws in pull order. Each draw shows its rank and `NEW` or its refund. |
| Fire again / To roster | As today: back to the fire screen, or to Camp. |

The refund total and the count of traded dog tags show only when the batch has a duplicate. Today a batch without one reads "0 spare dog tags traded". The balance always shows.

## 3. Layout

Sizes are logical pixels. **Compact** means a viewport height under 740, as in Camp and Codex.

**Fire screen**, top to bottom:

1. **Portrait fan.** It takes the height that is left, and at least 180.
   - Hikari stands in front: 37% of the width, 83% of the fan height, at most 390 high.
   - Jin and Akane stand behind, tilted 6° outwards: 31% of the width, 69% of the height, at most 340 high. They tuck 5% of the width under Hikari.
   - Portraits are cropped from the top centre, so the head and weapon stay in view. The card has a bevelled rank-colour edge, a rank chip and the short name.
   - Rank chips sit in the outer top corner: left on Jin and Hikari, right on Akane. Names are centred in the part of the card that Hikari does not cover. Neither may touch Hikari's card at either size.
2. **Odds panel.** Six columns, S to E, with the letter in its rank colour above the rate. Below a divider: `Duplicates refund 10–2,000 Scrip by rank`. The numbers come from `GameBalance.flareDuplicateScripRefund`. The line is 11 px, or 10 when compact, so it stays on one line.
3. **Guarantee line:** `1 new recruit guaranteed with Fire 10`, with a sparkle icon.
4. **Packs:** two equal gold bevelled buttons, at least 78 high, or 65 when compact.
   - The name (13 px) is above the price. A disabled reason or `SAVING…` replaces the price at 11 px, in the prose style, so Japanese and Chinese drop the tracking.
   - The side padding is 8 instead of the button's usual 12. In the game's own font, `NEEDS 1,000 SCRIP` is then 120 px wide in the 125 px that a 320 px screen leaves.
   - The reason may wrap inside the button. It never decides whether the packs stack, so crossing 1,000 Scrip cannot move the layout.

The screen is one scroll region. At default text size it fits both viewports without scrolling: the shell leaves 705 px at 844 and 429 px at 568, and the supplementary mockup reproduces those heights. The tightest case, an unaffordable Fire 10 with the guarantee still showing, leaves the fan 234 px at 320 × 568 in all three languages. Larger text or a shell message scrolls instead of overflowing.

**Results.** The actions stay fixed. The heading moves into the scroll region above the portraits, so large text cannot squeeze them out. It wraps instead of ending in an ellipsis as it does today. At default text it sits where the mockup shows it.

- **One flare:** the portrait uses the art's 2:3 ratio and the height that is left, between 200 and 440. When less is left, the region scrolls. There is no separate draw tile, because it would repeat the same member.
- **Ten flares:** recruit cards up to 150 wide, then five square face tiles per row at both sizes. The outcome is below each face and has the tile's full width: 52 px at 320, where `+2,000` at 11 px needs 43. A new recruit's tile has a rank-colour border, and a duplicate's is muted. The refund is a plain `+10`; the summary below names the currency. At 390 px everything fits. At 320 px the second row needs a short scroll.
- **Summary:** traded dog tags and total refund on the left, balance on the right.
- **Actions:** `FIRE AGAIN` in cyan and `TO ROSTER` in gold, side by side and without icons. With today's icon, the Japanese label would not fit half of a 320 px screen.

**Large text.** Text is never cut. The packs stack when a pack name or price does not fit half the width, and the result actions when a label does not. The face grid starts at five columns and drops one at a time until the widest outcome in the batch fits its tile. This replaces today's fixed 72 px minimum, which gives three columns at 320 px. Only the odds percentages and the names in the fan scale down to fit, as they do today.

**Screen readers.** The odds are one node, as today. That node covers only the six columns: today it hides everything else in the panel, which would include the new refund line. The refund and guarantee lines are read as plain text, once each. A pack reads its name with its price, or its name with the reason it is disabled. Each portrait and draw keeps its full label with name, rank and outcome.

## 4. Modules

- **`flare_view.dart`**
  - One private portrait card replaces `_MarqueeCard` and `_HeroCard`. The fan, the recruit row and the single result all use it, with an optional outcome line and a choice of chip corner.
  - The caller passes the card the largest width and height its slot can have. The card decodes the portrait at the width that covers that box: the larger of the slot width and 2/3 of the slot height. It has no `LayoutBuilder` of its own, so it is safe inside the fan, and `OrionAtlasSprite` does not change.
  - `_DrawTile` switches from the portrait to the face art, with its caption below.
  - Delete the beacon, the banner copy, the "Who answers" heading, the guarantee pill and its text-measuring code, and the shared reason lines above the packs.
  - The first tapped pack keeps its claim on the saving state until the existing code clears it. Today a second tap in the same frame moves the spinner to the wrong pack.
  - Delete the standalone header and `embeddedInMenuShell`. The page is the only caller and always embeds the view.
- **`orion_primary_button.dart`:** add an optional second line, with or without the Scrip icon. When it is set, the label sits above it. While loading, the spinner takes the Scrip icon's place on that line. The text on that line wraps instead of overflowing.
  - `icon` becomes optional, for the packs and the result actions.
  - Asserts reject a second line together with Camp's inline `cost`, and a second line without a `semanticsLabel`, because the button's own semantics would hide that line from screen readers.
  - Camp's inline price does not change.
- **`character_detail_parts.dart`**
  - Extract the rank chip from `CharacterFaceTile` as a shared widget with a size. The portrait card and the draw tile use it in place of Flare's own `_RankBadge`, whose translucent box is hard to read over the art.
  - Extract the "does the widest line fit its cell" check from `CharacterCellRow`, so the packs, the result actions and the face grid follow the same rule.
- **`orion_game_page.dart`:** only the removed parameter.
- **Strings**
  - **New:** the refund line, the guarantee line, a name for each pack without its price, and one spoken template with a pack name and a reason. The template serves both the unaffordable and the saving state.
  - **Kept:** `flareFireOne` and `flareFirePack` stay as the spoken labels with the price, as Camp does with `campLevelUpCost`.
  - **Changed:** `flareDrawRefund` now sits on one line under a wide portrait, so the Japanese text loses its line break.
  - **Deleted:** `flareBannerCopy`, `flareDuplicateNote`, `flareWhoAnswers`, `flareBeaconSemantics` and `flareGuaranteeBadge`.

## 5. Trade-offs

- **The refund line is an addition to the mockup.** The ticket asks for the refund to be clear before spending, but the mockup only mentions it in the result. One visible line with the real range is cheaper than an info button and a dialog. The exact refund per rank is still shown with each draw.
- **Results stay full screen.** The prototype uses a small dialog that closes to the same page. The game's result screen also holds the recruit cards, the balance and To Roster, and the page uses it to block a second purchase. The ticket asks to retain that information.
- **The reason moves into the disabled button,** as in Camp. The price stays readable because the reason contains it.
- **Banner copy goes.** The tracker asks for less text, and the mockup has none.
- **The fan is shorter than the mockup on compact screens** (about 235 against 278 px), because the real shell bars are taller and the refund line needs a row.
