# HPA-1174 — Permanent member levels with battle gold

- Linear: [HPA-1174](https://linear.app/cwchanap/issue/HPA-1174/orion-buy-permanent-member-levels-with-battle-gold)
- Baseline: main `cfb702579a03157776ed297af2ba6ba61c259a89` (HPA-1284 and HPA-1093 complete).
- Implementation: [plan](../plans/2026-12-09-hpa-1174-battle-gold-member-levels.md). One PR, including this design and implementation; keep this PR draft until implementation and acceptance are complete.

## Goal and scope

Turn spare build-phase gold into durable roster progression. A deployed member may buy exactly one profile level at a time in mission or Endless. Battle tier (1–3, temporary), profile level (1–40, persistent), and Camp Scrip purchases remain distinct. No XP, bulk buying, post-final-wave spending, new art/audio, save-schema change, new backend, new persistence framework, or economy rebalance. Camera and attack animation are separate tickets (HPA-1180 and HPA-1172); do not implement them here.

## Player contract

- A valid purchase costs `100 * currentProfileLevel` gold: 1→2 = 100, 5→6 = 500, 10→11 = 1,000, 39→40 = 3,900. At 40 there is no purchase. Invalid levels are not purchasable.
- Only the selected, currently deployed member, in build phase with no pending module draft, sufficient gold and below cap. No action in wave (even paused), loss/win, or for recalled/undeployed members. Revalidate in rules, not only UI. No special pause restriction beyond existing tier behavior. Use current session state to charge; stale/repeated clicks must not buy a different member or silently charge a higher price than displayed.
- Debit gold and increase the profile level in the same synchronous session mutation. Update the placed member and squad level together; all damage channels use the existing resolver and rank/level scaling (additive 5 percentage points per level, not compounded), preserving tier, targeting, position, IDs, module effects, range, cooldown and other non-damage stats. The change is effective before the next wave.
- Recall still uses existing 70% refund on deploy/tier investment only; never refund level gold. Redeploy and same-object restart preserve the session's increased squad level, even if a save failed. Restart resets gold, tiers and run modules as today. New runs read committed profile levels. Starting gold (including existing campaign modifiers) and deploy costs are unchanged; test that repeat restart cannot buy LV2→3 using starting gold alone. The original ticket's accepted early LV1→2 restart purchase is not removed.
- HPA-1284's capped floor(remaining gold / 10) Scrip bonus uses actual final gold; gold spent earlier cannot count as leftovers. No mission report or Camp UI redesign; Camp still debits Scrip using existing expected-level validation and prices.

## Rule and rendering design

```text
Radial LV+ / inspector Level up
  -> OrionDefenseGame.buySelectedMemberLevel (expected member/level)
  -> GameSession.buyMemberLevel (authoritative rules, returns updated member)
       -> gold, _towersByPosition, _squad
  -> update existing TowerComponent and selected tower
  -> publish GameSnapshot (level, cost, next resolved stats, squad levels)
  -> visual ring and existing characterLeveledUp cue (once)
  -> page callback (character, purchased level)
  -> _persistSave -> CampaignSave.withMemberLevelAtLeast -> existing store
  -> commit: saved toast; failure: existing persistence warning
```

Names are proposed; adapt to nearby conventions. `lib/game/models/game_models.dart`: add a nullable `GameBalance.battleLevelUpCost`, and a narrow `PlacedTower.copyWith(characterLevel: ...)` or equivalent retaining every other field. `lib/game/rules/game_session.dart`: own a private mutable copy of the input squad map (preserve insertion order; do not expose it). The existing immutable snapshot copies it. Locate live member by ID; reject mismatch with displayed level/ID, gate via `_canMutateBuild`, update both maps and debit once; return updated member or null. Snapshot adds selected profile level price and next-level resolved stats distinct from existing `selectedTowerUpgradeStats`; nullable at max/no selection; derive enablement from phase, pending offer, price, and gold. Preview uses the same resolver at the hypothetical next level with the actual tier, stage and modules. Do not calculate gameplay costs or damage independently in widgets.

`lib/game/orion_defense_game.dart`: follow `upgradeSelectedTower` but refresh `_selectedTower` even if a component is not mounted yet; update the existing component via `updateTower` when present, no component recreation. Report accepted purchase once via narrow optional callback to page, independent of current selection when save resolves. Reuse `CombatFeedbackComponent` for a short gold ring at the member's feet in board space; extend enum, construction, render and exhaustive switches; no text or new images. Ensure the ring ticks in build and expires normally while running; pause freezes existing component updates, and restart/return clear it regardless of pause or pending draft (use existing pause/motion policy; no gameplay time changes). Emit existing `GameFeedback.characterLeveledUp` only for a successful rules action; ring must not emit a second audio request through `_addCombatFeedback`. A failing feedback callback must not prevent saving or snapshot publication.

## Persistence and truthfulness

`CampaignSave` is in `lib/game/campaign/campaign_progress_store.dart`, NOT campaign_progress.dart. Add `withMemberLevelAtLeast(character, level)` on the aggregate. Validate ownership and 1–40 range, use max(committed level, requested level), leave other characters, squad, Scrip, progress and firstTenFlareUsed untouched via copyWith. Lower/equal floors are idempotent; no expected-level check in this transform and no codec change.

On each rules success, synchronously capture character + new level and enqueue exactly one `OrionGamePage._persistSave` transaction before any subsequent mission reward/Endless write. Build from last committed aggregate inside the queue, not the launch snapshot. Do not tie this save to the mission-result state or wait for a win. Keep battle state on store failure, use existing `_showCampaignPersistenceFailure` (also leaves map breadcrumb). A subsequent purchase for the same character writes its higher level floor, covering a missed prior write. A different character's purchase does not magically persist a failed level for another member; no background retries or global pending ledger in scope. Reset generation/queue behavior remains authoritative. Leaving/restarting while a write is pending must not lose or duplicate that write: same-object restart retains session levels, return to map may proceed with the queue intact; existing busy gate prevents launching/Camp mutation before writes settle. Confirm all relevant navigation entrypoints; use the existing busy mechanism rather than a second save queue. Success toast only after the store commits the requested floor, never on mutation alone. Before commit the HUD and stats update immediately without claiming durability. On delayed commit, only show the game toast on the originating still-active game; do not overwrite a newer game's toast or misattribute it to a newly selected member. On failure, never claim saved; retain existing warning, including if user has left. If reset invalidates a callback, do not resurrect a profile or emit a stale success. If two purchases resolve sequentially, their saved messages may coalesce naturally; no additional notification queue.

## UI and localization

Use the ticket's embedded mockup and attached HTML/fonts/live captures as the reference (390×844, Ember Road wave 6 build, 577 gold). It is the authoritative layout target; no separate generated mock. Keep existing Last Hearth styling and touch geometry.

- `MissionChrome` / `TowerRadialActions`: five actions; put distinct LV+ / gold price beside tier Upgrade at top, retain Inspect, hold-to-Recall, targeting and the center long-press affordance. Keep `_upgradeGuideAnchorKey` on tier Upgrade only and targeting anchor unchanged. Adapt `_TowerRadialLayout` to the measured child's bounds; preserve click-through outside the controls and ensure every action fits the board viewport, including edges and compact screens.
- `TowerInspector`: existing footer gains two actions (tier Upgrade and permanent Level up), permanence copy and resolved damage preview (current → next; use existing stat formatting and applicable secondary damage channels where appropriate). Keep tier max separate from profile MAX, so tier 3 can still level up. Footer fits compact height with scrollable body and accessible actions; preserve existing targeting and Recall. Disabled states distinguish insufficient gold from max; both surfaces use same snapshot and action.
- After accepted purchase, HUD gold and inspector level/stats refresh; dock reads `snapshot.squadLevels` (also after recall/redeploy). Board-space ring (shapes only, deliberately supersedes mockup text flash), existing sound, localized commit toast e.g. "Haruto LV 6 · saved to your roster" only after persistence. No new assets. Respect existing feedback preferences.
- Use `lib/l10n/app_en.arb`, `app_ja.arb`, `app_zh_Hant.arb` and existing zh fallback/catalog conventions; regenerate checked-in localizations. Localize labels, price, permanence/damage preview, max, feedback and accessibility strings; retain established glossary and character-name helpers. Distinguishable semantic labels and stable keys for both actions.

## Acceptance

See the implementation plan for automated tests and MCP-driven web E2E, including visual comparison against Linear mockup (with intentional shape-only flash difference), both purchase surfaces, save/reload, Recall, restart, win/loss/leave, Endless, failed-write recovery and regression. No native-only changes; existing native CI smoke remains, one browser platform suffices for new live acceptance. No human approval criterion.

## Verified baseline / deliberate decisions

Current main already contains 0.05 growth and 40 cap, an immutable `PlacedTower`, an unmodifiable internal squad map (requires a private copy), immutable snapshot projections, a resolved tier-preview path, the four-action radial layout, and a single committed-base save queue. The existing footer's tier-max branch must not hide the new action. The current combat feedback enum has no level cue and must be updated exhaustively. The ticket explicitly accepts the limited early restart economy, separate Camp prices and retained leftover-gold bonus. Proposed API names, stale-price guard, save-confirmation timing and precise failure-scope interpretation above are implementation decisions, not additional product features. The Linear attachment contents are to be opened during implementation for visual parity; this draft is grounded in ticket text and repo source, not a claimed completed mockup comparison.
