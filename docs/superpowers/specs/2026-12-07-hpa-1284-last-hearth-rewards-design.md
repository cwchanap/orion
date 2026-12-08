# HPA-1284 — Last Hearth reward tuning design

- Linear: [HPA-1284](https://linear.app/cwchanap/issue/HPA-1284/orion-make-last-hearth-rewards-feel-worth-it-first-pull-levels)
- Baseline: main at `eb480e122706c8ec60d05747dee3223bc9834d35`
- Status: proposed; documentation only until implemented in this same PR.
- Predecessors: HPA-923 economy, HPA-926 re-theme, HPA-1282 UAT fixes and HPA-1093 localization are Done. HPA-1284 has no blockers and is first in the Dec 6 recommended build order (before HPA-1174, HPA-1180 and HPA-1172).

## Goal and scope

Implement the three approved changes as a single feature: guarantee at least one new recruit on the first successful ten-flare purchase, double additive persistent-level damage growth, and turn leftover gold on a campaign mission victory into capped Scrip. Retain the current Flutter/Flame architecture and visuals, save queue, economy and result paths. No art/SFX, new dependencies, backend, price/refund/odds changes, additional pity, changes to Endless rewards, or in-battle permanent purchases (HPA-1174). No save migration.

## 1. First ten-flare guarantee

**Player contract.** The first *committed* 10-flare purchase per profile guarantees at least one newly recruited character if any remain unowned. Single pulls, subsequent ten-pulls, pack price (1,000 Scrip), rank weights and duplicate refunds remain unchanged. A naturally successful first ten-pull consumes the guarantee too; a rejected purchase, failed persistence or single pull does not. This is a floor of one new member, not a guarantee of two or a guaranteed high rank.

**Pure roll.** Extend `FlareRules.roll(owned, count, random, {guaranteeNew: false})` in `lib/game/rules/flare_rules.dart`. Preserve the current roll order, RNG calls and in-batch classification for ordinary rolls; run the normal ten draws first. If guarantee is enabled, count is 10, no draw is new, and there are unowned characters, replace only the last draw with a new draw (zero refund). Because the original batch was all duplicates, all earlier classifications and refunds remain valid; cost still covers ten draws. Use the existing rank weights restricted to ranks with at least one unowned character, renormalized by their sum (integer `nextInt(sum)` and canonical rank iteration); pick uniformly within the selected rank's unowned members. Do not reroll whole batches, weight by number of characters in a rank, or alter ordinary odds. In a fully owned roster no new recruit is possible: ordinary ten duplicates are valid, and the first committed ten-pull still consumes the flag. This is the explicit full-roster exception, not an error or an endless loop.

**Committed state.** Add `firstTenFlareUsed` (bool) to `CampaignSave` in `lib/game/campaign/campaign_progress_store.dart`, including the empty profile, all copyWith paths and codec. Use a v5 profile document (same storage key, explicit bool, old versions reset to starters; no migration). Require a valid bool on v5 decode; malformed profile follows existing fresh-profile fallback. Preserve progress, roster, squad, wallet and flag across all unrelated transforms. Expose a derived eligibility getter based on the flag and whether an unowned member exists; use it consistently in the page, view and aggregate. The first-ten consumption is based on pack length and successful aggregate commit, not the derived eligibility or whether replacement was necessary.

Inside the existing `OrionGamePage._fireFlare` queued buildSave closure, pass committed eligibility into the pure roll. `CampaignSave.withFlareBatch` retains its ordered outcome and upfront-affordability validation, and rejects an all-duplicate first ten-pull if any member is unowned. Return one aggregate including the updated flag, roster levels (new = 1) and net wallet. Existing `_persistSave` publishes only on store success, and `_flareResult` only reveals a committed batch; a failed purchase keeps flag, wallet, roster and badge as before. Do not write a separate preference or optimistic flag.

**UI.** Pass committed eligibility into `FlareView`; put the localized “1 NEW GUARANTEED” badge next to/above the Fire 10 action in `_buildFireStrip`, matching the ticket's right-hand mockup. No badge on single pull or after use; hide for a full roster even before use to avoid promising an impossible recruit. Keep existing pack keys, gate reasons, busy state, affordability and result navigation. Badge stays visible while eligible but unaffordable or saving; reserve a non-overlapping, accessible layout using the current design system. Existing result hero cards already display new members and refunds; no new reveal UI.

## 2. Stronger levels

Change `GameBalance.characterLevelGrowthPerLevel` in `lib/game/models/game_models.dart` from 0.025 to 0.05. Existing `characterScalingFactor` remains `rankMultiplier * (1 + (clampedLevel - 1) * growth)`; level 1 E=1.0, level 2 E=1.05, level 40 E=2.95, level 1 S=2.0 and level 40 S=5.9. This is additive 5% of rank-adjusted base per level, not 5% compounded on the previous level. Level cap (40), Scrip prices and rank multipliers remain unchanged. The existing `TowerStatsResolver.resolve` and `CampView._CharacterSheet` already consume the same factor and `scaleDamageChannels`. Preserve scaling of direct, corrosion and drone damage; do not change range, cadence, slow, chain/pierce counts, splash radius or tier costs. Preserve rank → stage modifier → run module order. The sheet's existing next-value preview and committed value must reflect the new growth (Haruto 12 → 12.6 at L1→L2 before other modifiers); no duplicated UI arithmetic or misleading flat “+5% of current” copy. Audit old numerical expectations and any stale descriptions.

## 3. Leftover gold reward

For a campaign mission victory only:
```
baseAward = (firstClear ? stage.firstClearScrip : 0)
          + floor(stage.replayScrip * medalPercent / 100)
leftoverGoldBonus = min(stage.replayScrip, floor(max(0, finalGold) * 10 / 100))
total = baseAward + leftoverGoldBonus
```
Use nonnegative stage values (zero-default test stages remain zero; defensively clamp negative cap to zero). Add the 10% tuning constant to `GameBalance`. The cap is the **unscaled** replay base, not the medal-scaled amount. This is an extra Scrip payout, not a reduction of the final report's gold. Ember Road Gold first clear with 1,953 gold = 900 + 150 + 100 = 1,150; same Gold replay = 250; Silver replay with 99 gold = 125 + 9 = 134; zero gold = existing base. Defeat and Endless award no Scrip.

Keep `StageScripRules.award` as the existing base-only calculation used by the briefing (future unspent gold is unknown). Add pure `victoryAward` returning a small immutable `StageScripAward` (base, leftoverGoldBonus, derived total); no service or generic rewards framework. Clarify briefing's reward projection as base/medal-only and mention the capped leftover bonus only if existing copy would imply an exact total; localize any change.

**Final gold snapshot.** `StageCompletion` in `lib/game/orion_defense_game.dart` currently carries stage and medal result, not gold. Add required `finalGold` from `_session.gold` at the existing didWin completion creation, after the final-wave/session reward is applied. Do not read a mutable game instance or report snapshot later. The existing snapshot is published before the completion callback. Change the page's `_missionScripAward` from an integer to the captured breakdown. `_handleStageWon` computes once from completion plus the launch-time `_missionPriorResult`. `_saveMissionResult` credits only its total through existing `withMissionWin`; retained-best replays still pay once, retries reuse the exact breakdown, and pending/failed states do not credit. Update Scrip cue, unsaved-map breadcrumb and all lifecycle resets (launch, replay, reset) to use/clear this same captured value. Do not recompute from live gold or later committed progress; no changes to Endless or loss save paths.

**Report.** Add a `MissionRewardFact` for “Leftover gold: +N Scrip” immediately before the existing Scrip total fact, using the same report styling and the ticket's left-hand mockup. Show it on all mission victories (including +0); in saving/failed states label/describe it as pending/not credited, so it cannot be mistaken for money already paid. The current total row's pending/credited/not-credited copy uses the captured total; no separate wallet write or double counting. Loss and Endless project empty reward facts for this feature. Existing panel scrolling and action row stay intact.

## Localization, layout and boundaries

Add ARB keys (English, Japanese, Traditional Chinese in `app_en.arb`, `app_ja.arb`, `app_zh.arb`), use existing `grouped` number formatting and ICU placeholders, update generated localization Dart files using `flutter gen-l10n`. The pure rules and save layers contain no display strings. Follow `AGENTS.md`, glossary, localization parity/layout and design-system tripwires. At 390×844, compare the two screens to HPA-1284's embedded `economy-tuning-mockup.jpg` / linked HTML source via MCP screenshots; verify the badge, reward row, total hierarchy, intact actions and no overlaps. Ticket text and mockup references were inspected during planning; the image bytes were not available through the issue attachment list, so no pixel-parity claim is made in this draft. Retrieve the mockup from the ticket for implementation acceptance; if inaccessible, record that blocker rather than substituting a fabricated reference.

## Acceptance summary

- Scripted rule tests force the all-duplicate branch, natural new-recruit branch, later and single pulls, rank filtering and full roster. Save tests prove one-time use, atomicity, persistence and reset, and verify invalid all-duplicate first packs are rejected.
- Pure rule and combat tests verify new level factor and unchanged non-damage channels; sheet preview and committed stats match the battle resolver.
- Unit/game/page tests verify cap, rounding, medal and first-clear/replay totals, final gold capture, retained best, failed save/retry, loss/Endless no bonus, and exact wallet delta.
- Flutter analyzer, full tests and release web build pass. Automated browser MCP acceptance drives the real app at 390×844 through a first victory, pull, level-up, replay, loss, Endless, reload and reset; captures screenshot parity with the ticket mockup and records profile/wallet observations. See the companion implementation plan for scenarios and evidence. One platform is sufficient; existing CI remains unchanged.
