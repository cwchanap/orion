# HPA-926 — Last Hearth re-theme validation (2026-11-26)

Tested commit: `6b79e19` ("fix(HPA-926): abandon salvage hold when a viewport replaces its ScrollPosition mid-hold"), working tree clean at time of testing. Browser acceptance executed on the built release web app served at `http://127.0.0.1:8080`.

Build freshness: the acceptance run used the release build from 2026-11-25 23:50 UTC. On 2026-11-26 the same commit was re-built from the clean tree (`flutter build web --release`, exit 0, `✓ Built build/web`); the fresh `main.dart.js` is byte-size-identical (3,217,020 B) to the bundle the acceptance ran against, and the server now serves the re-built output.

Scope: re-theme delivery (art, copy, layout, economy vocabulary, audio wiring, salvage-hold safety fix). One platform: Chrome (headless via the official chrome-devtools-mcp daemon), no human/native gate.

Evidence conventions: durable screenshots are committed under [`hpa-926-evidence/`](hpa-926-evidence/) and linked below. The full-size PNG originals (`shots/`, `shots-emulation/`) and the complete panel-by-panel comparison table live in the gitignored task dir `.superpowers/sdd/2026-11-23-hpa-926-last-hearth-retheme/` — those are local working artifacts, not durable links. Approved references are the Linear **HPA-921** attachments "UI mockup overview (six screens, approved art, chibi on the board)", the approved chibi sheet and the approved character lineup; local JPEG copies sit in the same gitignored task dir (`reference-*.jpg`).

## Local commands (branch head `6b79e19`)

| Check | Result |
| --- | --- |
| `flutter pub get` | `Got dependencies!` (24 pre-existing advisories only) |
| `dart format --output=none --set-exit-if-changed .` | exit 0 (181 files, 0 changed) |
| `flutter analyze` | **exit 1** — 69 pre-existing baseline `info` diagnostics (`deprecated_member_use`, repo-wide), 0 errors / 0 warnings; re-verified 2026-11-26 on the final tree. This is the documented local-SDK baseline, not introduced by this branch. |
| `flutter test` | `+2047: All tests passed!` (0 failures) |
| `python3 -m unittest discover -s scripts -p 'test_*.py'` | 7 passed, 3 documented private-source skips |
| `flutter build web --release` | exit 0, re-run 2026-11-26 from the clean committed tree (see header) |
| PR CI (incl. Android integration) | **Not run / not verified.** Pipelines are not observable from this environment; owned by the PR/controller. Not claimed passing. |

Diff review (scoped): the delta from the last independently reviewed state (`081d36d`) is exactly `hold_to_salvage.dart` + `tower_inspector_test.dart` (commit `6b79e19`), and this task's own commit adds documentation/evidence only. This is **not** a whole-branch audit; branch-wide review is the final reviewers'/controller's gate.

## MCP environment, viewports and the emulation question

- Acceptance session `926abcdef`: daemon v1.13.0, headless, cached ARM64 Chromium 148 (`HeadlessChrome/148`), isolated session, page opened from `about:blank` in a fresh isolated browser context (empty profile, no cookies/storage). `emulate --viewport "390x844x1,mobile,touch"` failed on that daemon/browser pairing (`Protocol error (Network.emulateNetworkConditionsByRule): … params.offline … mandatory field missing`, reproduced 4×, also with explicit `--networkConditions`). Viewports were set with `resize_page` and verified in-page: 390×844@DPR1 and 320×568@DPR1. **The playthrough below therefore ran at exact CSS sizes without the mobile/touch UA and touch-point flags.**
- Emulation root-cause check (2026-11-26, a second isolated daemon with its own session id, temp profile and screenshot root, stopped after the check; session `926abcdef` was not touched): the same daemon version v1.13.0 paired with cached Chrome for Testing **157.0.8103.78** accepts the identical call — `emulate --viewport "390x844x1,mobile,touch"` → `{"deviceScaleFactor":1,"isMobile":true,"hasTouch":true,"isLandscape":false,"width":390,"height":844}`. The failure is the daemon↔Chromium-148 CDP pairing, not the daemon version alone.
- Under that real emulation the app was booted fresh (clean profile, genuine UI interactions only, no storage injection): the rendered title and Ember Road briefing are pixel-equivalent to the `resize_page` captures, and a coordinate tap on `Continue` navigated title → briefing ([`emul390-briefing.jpg`](hpa-926-evidence/emul390-briefing.jpg)). In-page metrics: `innerWidth 390`, `innerHeight 844`, `devicePixelRatio 1`, `maxTouchPoints 1`, UA unchanged (`HeadlessChrome/157`, desktop string — `isMobile` affects viewport/touch handling, not the UA). Only the title and briefing surfaces were exercised here; the full playthrough, audio evidence and 320 sweep remain `926abcdef` evidence at exact-size viewports. No hover-gated UI was encountered in either session.
- Flutter semantics were enabled via the app's own "Enable accessibility" affordance; flows were driven control-first (semantics buttons), with coordinate taps for board cells.

## Natural playthrough (390×844, fresh profile)

Full loop with no save injection, cheats or engine mutation; every number below is read from on-screen state:

1. **Title** ([`390-title.jpg`](hpa-926-evidence/390-title.jpg); "Last Hearth / KEEP THE HEARTH LIT") → **Patrol map** ([`390-map.jpg`](hpa-926-evidence/390-map.jpg); Ember Road open, 0 Scrip) → **Ember Road briefing** ([`390-briefing.jpg`](hpa-926-evidence/390-briefing.jpg); 8 waves / 20 hearth / 150 start gold; FIRST CLEAR 1,000 · REPLAY CLEAR 100 · GOLD MEDAL +50%; squad 2/6 = Haruto LV1 + Mio LV1).
2. Deployed both members (gold 150→100→20, costs 50/80 ✓), ran all **8 waves at 3×** using the exposed speed control ([`390-battle-build-deployed.jpg`](hpa-926-evidence/390-battle-build-deployed.jpg)), upgraded **Haruto to tier 3** (−70 then −120; recall values 84/168 = 70% of invested ✓) and **Mio to tier 3** (−100 then −150; recall 126/231 ✓), and chose one **Field Module per offer** (Heavy Caliber, Long Sight, Quickened Hands — offers are random per run; 3 of 3 consumed). Wave 8 boss Gatebreaker carries a named health bar ([`390-battle-boss-w8.jpg`](hpa-926-evidence/390-battle-boss-w8.jpg)).
3. **Victory report**: Clear medal 2/20 hearth, 8/8 waves, **"Scrip credited: 1,000"** ([`390-report-first-clear.jpg`](hpa-926-evidence/390-report-first-clear.jpg)) — exactly the briefing's FIRST CLEAR figure at Clear medal (no Silver/Gold multiplier earned), "Saved.", blueprint **Watch Training** recovered.
4. **Paid flare** (single `FIRE FLARE · 100` from the 1,000 wallet; panel [`390-flare.jpg`](hpa-926-evidence/390-flare.jpg)): E-rank **duplicate** (Haruto) → `+10 Scrip` dog-tag refund, balance **910** ✓ (1,000 − 100 + 10; result [`390-flare-result.jpg`](hpa-926-evidence/390-flare-result.jpg)).
5. **Camp level purchase**: Haruto sheet ([`390-character-sheet.jpg`](hpa-926-evidence/390-character-sheet.jpg); `LV 1 / 40`, signature BATTLE TIER 3 "Steady Volley") → `LEVEL UP · 60` → **LV 2 / 40**, wallet 910→**850** ✓; next cost escalates to 100.
6. **Replay Ember Road** (at 320×568, see below): replay cleared with **Silver medal**, **"Scrip credited: 125"** = 100 × (1 + 25% Silver) exactly per the briefing formula; report shows **"Medal improved: Clear → Silver"**, best medal saved Silver ([`320-report-replay.jpg`](hpa-926-evidence/320-report-replay.jpg)). Wallet 850→**975** ✓, medal count 1→**2 of 21** ✓, roster shows Haruto LV2 persisted ([`320-camp.jpg`](hpa-926-evidence/320-camp.jpg)), title next-mission advanced to Frozen Rail Yard.

Roster/recruit state stayed consistent throughout (2 of 12 recruited; the flare produced a duplicate, not a new member). Codex and settings sheets were inspected on the same runtime ([`390-codex.jpg`](hpa-926-evidence/390-codex.jpg); retheme copy throughout, no legacy vocabulary).

### Compact 320×568 sweep

Re-verified title, patrol map, Camp, Flare, briefing, battle (deploy + waves + upgrades + boss) and mission report at 320×568. Controls reflow into a two-row rail; roster/flare grids stay inside the viewport; `FIRE 10 · 1,000` correctly disabled with a "NEEDS 1,000 SCRIP" affordance at 975 Scrip. One cosmetic note: the Camp/Flare header labels truncate with ellipsis at 320 ([`320-camp.jpg`](hpa-926-evidence/320-camp.jpg) — recorded in the task report; not an overflow).

## Audio — first-trigger network evidence (fresh runtime, no prefetch)

Method: page-level media network log on one continuous app runtime; exact statuses via per-request inspection. The app fetches audio as range requests, so the browser-side record shows `206` with a full `content-range` on first fetch and `304` on revalidation; the server access log (`web-server.log` in the task dir) corroborates the timing and ordering below.

| Cue | Trigger | Evidence |
| --- | --- | --- |
| `scrip_gain.wav` | Successful stage clear (first clear payout, 00:14:05 GMT) | Exactly one request in the whole runtime: **206**, `audio/x-wav`, `content-range: bytes 0-132343/132344`, immediately after `victory.wav` — absent from all earlier traffic |
| `flare_launch.wav` | Paid flare fired (00:15:42) | **206**, 66,194 bytes full |
| `recruit_reveal.wav` | Same flare, E-rank (normal) result | **206**, 45,026 bytes full; **`recruit_reveal_rare.wav` has zero requests in the entire runtime and never appears in the server log** — the reveal file tracks the outcome rank (rare variant covered by deterministic tests) |
| `level_up.wav` | Level purchase (00:16:39) | **206**, 116,468 bytes full, only at the LEVEL UP press |

None of the five files was requested before its trigger (no prefetch). During the replay clear the runtime revalidated `scrip_gain.wav` (304) instead of re-downloading. This is integration evidence of first-trigger fetch + event association, not proof of audible playback quality (decodability is HPA-927's verified scope).

### SFX-off cold-cache check

Fresh page reload on the saved profile (cold in-process cache; SFX switch verified ON at boot, then toggled **OFF** in Settings), then an affordable cue action: `LEVEL UP · 100` on Haruto — state moved LV 2→3 and wallet 975→875, so the event definitely fired. Result: **zero requests** for `level_up.wav` (and for all five cue files) in the fresh runtime, while other audio loads in that same runtime demonstrably reached the network (13 combat clips + `music_map.wav`). This matches the implementation: the 13 high-frequency combat clips + four stingers are eagerly warmed at feedback-service construction regardless of the toggle (documented "Ruling B" in `PlatformGameFeedback`), while the five cue files load only on emit, and `_emit` checks `soundEffectsEnabled()` before any load — so with SFX off there is no load attempt at all (no cache can serve it). SFX was re-enabled after the check. The check reports request silence, not audibility.

## Visual parity vs approved HPA-921 references

References inspected directly: HPA-921 "UI mockup overview" panels 10–15 (Camp roster, character sheet, signal flare, flare result, briefing, battle), the approved chibi sheet (12 chibis, rank chips, 56/48/40 px rows) and the approved character lineup. Captures at 390×844 unless noted.

| Panel | Mockup anchor | Durable evidence | Verdict |
| --- | --- | --- | --- |
| Title | (theme-level) | [`390-title.jpg`](hpa-926-evidence/390-title.jpg) | Consistent: warm cabin-window art, gold `LAST HEARTH`, orange Continue, medal chip, 4-tab nav |
| Patrol map | (changed surface) | [`390-map.jpg`](hpa-926-evidence/390-map.jpg) | Re-theme copy (Patrol Map, medal/Scrip chips), winter valley art, no overflow |
| Camp roster | 10 | [`390-camp.jpg`](hpa-926-evidence/390-camp.jpg) | Match: rank chips S gold / A red / B purple / C blue / D green / E white, ??? silhouettes vs face cards, `N OF 12 RECRUITED`, `SQUAD n/6` |
| Character sheet | 11 | [`390-character-sheet.jpg`](hpa-926-evidence/390-character-sheet.jpg) | Match: portrait, rank chip + name + archetype, LV bar, stats, SIGNATURE SKILL · BATTLE TIER 3 card, LEVEL UP CTA; approved lineup art |
| Signal flare | 12 | [`390-flare.jpg`](hpa-926-evidence/390-flare.jpg) | Match: beam art, featured cards with rank borders, odds row `S 0.1% … E 67.4%` identical to mockup, dog-tag note |
| Flare result | 13 | [`390-flare-result.jpg`](hpa-926-evidence/390-flare-result.jpg) | Duplicate/dog-tag variant matches mockup card grammar (`+10 SCRIP` ribbon, balance strip); new-recruit headline state not drawn in this profile |
| Briefing | 14 | [`390-briefing.jpg`](hpa-926-evidence/390-briefing.jpg) | Match: ROUTE tag, stat triptych, threat profile with trait art, medal ladder, SCRIP REWARD triptych, squad strip; Last Hearth vocabulary supersedes mockup sci-fi labels |
| Battle | 15 | [`390-battle-build-deployed.jpg`](hpa-926-evidence/390-battle-build-deployed.jpg), [`390-battle-boss-w8.jpg`](hpa-926-evidence/390-battle-boss-w8.jpg) | Match with sanctioned renderer corrections: road is a seamless snowy path (mockup's cyan chevron channel superseded — no cyan channel on any screen), chibis match the approved sheet, warm hearth / cold portal split, named boss bar |
| Mission report | (HPA-699-era layouts) | [`390-report-first-clear.jpg`](hpa-926-evidence/390-report-first-clear.jpg), [`320-report-replay.jpg`](hpa-926-evidence/320-report-replay.jpg) | Consistent with approved theme: warm hearth scene, gold VICTORY banner, medal ladder chips, REWARDS incl. Scrip credited |
| Codex / settings | (changed surfaces) | [`390-codex.jpg`](hpa-926-evidence/390-codex.jpg) | Re-theme copy throughout; no legacy vocabulary captured |
| Emulated mobile viewport | — | [`emul390-briefing.jpg`](hpa-926-evidence/emul390-briefing.jpg) | Pixel-equivalent to the `resize_page` briefing under real `isMobile/hasTouch` emulation |

Seam/art checks: no cyan channel on any screen; road seamless at both viewports; Camp and Flare backdrops run edge-to-edge at 390 and 320 (no side bands). Typography follows the mockup's condensed-caps display style with orange primary CTAs (title, map, flare, level-up); the briefing sheet's deploy anchor renders teal — see observations below.

## Static launcher verification

- `build/web/index.html`: `<title>Last Hearth</title>`; `meta description` "Last Hearth — defend Camp Orion from the Frostbitten."; `apple-mobile-web-app-title` "Last Hearth".
- `build/web/manifest.json`: `"name": "Last Hearth"`, `"short_name": "Last Hearth"`, `orientation: portrait-primary`, description "Defend Camp Orion from the Frostbitten.".
- Live boot under MCP confirmed `document.title === "Last Hearth"` and rendered the re-themed Command Deck.
- Observed (unchanged, for triage): manifest `background_color`/`theme_color` remain Flutter's stock blue `#0175C2` — off-palette versus the approved navy/gold theme.

## Observations recorded for reviewer triage (no code changed by this task)

- Manifest `background_color`/`theme_color` are stock Flutter blue (see above) — static launcher branding, distinct from the macOS display-label ruling.
- Briefing sheet's visible `▶ DEPLOY` anchor renders teal, while mockup panel 14's deploy CTA is orange (other primary CTAs are orange as in the mockup).
- Battle wave banner prints `Wave 8 · 1 hostiles left` — pluralization nit at n=1.
- Briefing threat headings render `ARMORED`/`SHIELDED`; the ledger already carries the canonical-trait-name copy minor for final triage.

## Not verified / limitations

- **CI**: final-head PR pipelines (incl. Android integration) not runnable/observable here; owner = PR/controller. Not claimed passing.
- **Audibility**: no listening gate (per brief); network-fetch evidence only. Rare reveal, failure, retry, 10-pack, other stages and Endless coverage is deterministic-test scope and was not E2E-drawn.
- **Device emulation flags**: the full playthrough, audio evidence and 320 sweep ran via exact-size `resize_page` (no UA/touch-point flags); the working mobile/touch emulation path was verified separately on a second daemon with title + briefing only.
- Emulated-context storage only: acceptance ran in isolated throwaway browser contexts; no production profile was touched.
