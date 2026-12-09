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
Radial LV+ / inspector Level up -> page action (displayed tower ID/level)
  -> OrionDefenseGame.buySelectedMemberLevel (expected tower ID/level)
     -> GameSession.buyMemberLevel (authoritative rules, returns updated member)
          -> gold, _towersByPosition, _squad
     -> shared selection/component refresh; publish GameSnapshot; silent gold ring
     -> return (character, purchased level) or null to page
  -> capture immutable squad-level floors from the new snapshot
  -> enqueue _persistSave -> CampaignSave.withLevelsAtLeast -> existing store
  -> emit existing characterLeveledUp via _emitFeedbackBestEffort (once)
  -> commit: saved toast; failure: existing persistence warning
```

Names are proposed; adapt to nearby conventions. `lib/game/models/game_models.dart`: add a nullable `GameBalance.battleLevelUpCost`, and a narrow `PlacedTower.copyWith(characterLevel: ...)` or equivalent retaining every other field. `lib/game/rules/game_session.dart`: own a private mutable copy of the input squad map (preserve insertion order; do not expose it). The existing immutable snapshot copies it. Locate live member by ID; reject mismatch with displayed level/ID, gate via `_canMutateBuild`, update both maps and debit once; return updated member or null. Snapshot adds selected profile level price and next-level resolved stats distinct from existing `selectedTowerUpgradeStats`; nullable at max/no selection; derive enablement from phase, pending offer, price, and gold. Preview uses the same resolver at the hypothetical next level with the actual tier, stage and modules. Do not calculate gameplay costs or damage independently in widgets.

`lib/game/orion_defense_game.dart`: extract a private `_replaceSelectedTower(position)` used by tier upgrade, targeting change and level purchase. It reads the updated session tower, refreshes `_selectedTower` even if the component has not mounted, and calls `updateTower` when present. No component recreation. `buySelectedMemberLevel(expectedTowerId, expectedLevel)` returns a nullable record `({Character character, int level})?`; reject stale selection as well as stale price. The page already owns both UI action handlers, so no game constructor callback. Publish the updated snapshot synchronously on the UI event path before returning success.

For a short gold ring at the member's feet, extend `CombatFeedbackKind` and add a constructor using the existing circle/stroke setup and splash render branch with an empty accent-position list (do not reuse coreImpact's diamond). Use existing short cue lifetime, board coordinates and feedback lifecycle; add the new kind to the silent cases in `_addCombatFeedback`. No new drawing path, timing policy, text or assets. Page emits `characterLeveledUp` once after admitting the save, via the existing `_emitFeedbackBestEffort`; never let a throwing cue prevent persistence. No sound emitted by the ring.

## Persistence and truthfulness

`CampaignSave` is in `lib/game/campaign/campaign_progress_store.dart`. Add `withLevelsAtLeast(Map<Character, int> floors)` on the aggregate. Validate all floor entries are owned and within 1–40, then merge max(committed level, requested level) per entry into the committed ownedLevels map via copyWith. Preserve non-squad members, squad order, Scrip, progress and firstTenFlareUsed. Equal/lower floors are idempotent; no expected-level check or codec change.

On each accepted UI purchase, capture the returned character/level and immutable copy of the freshly published `game.snapshot.squadLevels` immediately (not a live map or a read inside the queued closure). Queue exactly one `_persistSave(buildSave: (committed) => committed.withLevelsAtLeast(floors))` before emitting sound. Every later successful purchase in the same battle, including one for a different member, therefore heals any earlier missed level from that squad; floors captured for purchase A must not include future purchase B. Unchanged launch levels are no-ops. No retry ledger, background retry or extra mission-end save. If no later purchase succeeds, unsaved levels remain battle-local; same-object restart preserves session levels, a fresh run uses committed levels. Existing queue generation, busy gates, and committed-base composition with win/Endless saves stay unchanged.

On store failure retain the battle mutation and use the existing persistence failure warning (including map breadcrumb). On commit only, show the localized saved message for the purchased member/level, provided the page is mounted and `identical(_game, game)` and the active view is still the stage. Never look up a later selection or claim saved before commit. The existing queue generation guard suppresses invalidated writes/callbacks. Pending writes may drain after return to map; existing busy gates prevent new launch/Camp mutation until they settle. No change to mission save state, Camp purchase flow or navigation.

## UI and localization

Use the ticket's embedded mockup and attached HTML/fonts/live captures as the reference (390×844, Ember Road wave 6 build, 577 gold). It is the authoritative layout target; no separate generated mock. Keep existing Last Hearth styling and touch geometry.

- `MissionChrome` / `TowerRadialActions`: five actions; put distinct LV+ / gold price beside tier Upgrade at top, retain Inspect, hold-to-Recall, targeting and the center long-press affordance. Keep `_upgradeGuideAnchorKey` on tier Upgrade only and targeting anchor unchanged. Place LV+ and Upgrade in the same top Row at the existing 56dp control height, keeping the current radial height/anchor offset. Reuse `_TowerRadialLayout` unchanged (already clamps the measured child); preserve click-through and verify compact/edge layout.
- `TowerInspector`: existing footer gains two actions (tier Upgrade and permanent Level up), permanence copy and resolved damage preview (current → next; use existing stat formatting and applicable secondary damage channels where appropriate). Keep tier max separate from profile MAX, so tier 3 can still level up. Footer fits compact height with scrollable body and accessible actions; preserve existing targeting and Recall. Disabled states distinguish insufficient gold from max; both surfaces use same snapshot and action.
- After accepted purchase, HUD gold and inspector level/stats refresh; dock reads `snapshot.squadLevels` (also after recall/redeploy). Board-space ring (shapes only, deliberately supersedes mockup text flash), existing sound, localized commit toast e.g. "Haruto LV 6 · saved to your roster" only after persistence. No new assets. Respect existing feedback preferences.
- Use `lib/l10n/app_en.arb`, `app_ja.arb`, `app_zh.arb` (Traditional Chinese messages; `app_zh_Hant.arb` remains locale-only) and existing fallback/catalog conventions; regenerate checked-in localizations. Localize labels, price, permanence/damage preview, max, feedback and accessibility strings; retain established glossary and character-name helpers. Distinguishable semantic labels and stable keys for both actions.

## Acceptance

See the implementation plan for automated tests and MCP-driven web E2E, including visual comparison against Linear mockup (with intentional shape-only flash difference), both purchase surfaces, Recall/redeploy and leave/reload durability. Deterministic rule, transform and targeted page tests cover restart, outcome independence, Endless and failed-write recovery; existing full suites cover unchanged mission reward/save behavior. No native-only changes; existing native CI smoke remains, one browser platform suffices for new live acceptance. No human approval criterion.

## Verified baseline / deliberate decisions

Current main already contains 0.05 growth and 40 cap, an immutable `PlacedTower`, an unmodifiable internal squad map (requires a private copy), immutable snapshot projections, a resolved tier-preview path, the four-action radial layout, and a single committed-base save queue. The existing footer's tier-max branch must not hide the new action. The current combat feedback enum has no level cue and must be updated exhaustively. The ticket explicitly accepts the limited early restart economy, separate Camp prices and retained leftover-gold bonus. Review refinements: whole-squad floors heal prior failed purchases regardless of member; direct return-value action, shared selection refresh, queue-before-safe-cue, existing circle render and radial delegate; no duplicate acceptance of unchanged reward or queue machinery. Keep the displayed tower ID as well as level guard so a stale button cannot purchase another member at the same level. The Linear attachment contents are to be opened during implementation for visual parity; this draft is grounded in ticket text and repo source, not a claimed completed mockup comparison.
