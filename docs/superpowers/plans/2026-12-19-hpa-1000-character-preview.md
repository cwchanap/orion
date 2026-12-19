# HPA-1000 — Animated character preview in Camp and Codex: implementation plan

**Ticket:** [HPA-1000](https://linear.app/cwchanap/issue/HPA-1000/orion-animate-the-selected-character-in-camp-and-codex). **Spec:** [2026-12-19-hpa-1000-character-preview-design.md](../specs/2026-12-19-hpa-1000-character-preview-design.md).

**Delivery:** one draft PR on `jack65786656/hpa-1000-orion-animate-the-selected-character`, which also carries these docs. The PR changes no rules, saves, balance, battle code, dependencies or CI. The one new asset is the supplied winter clearing.

**Global constraints:**

- Run `dvc checkout` and confirm `dvc status --json` is `{}` before any Flutter command.
- Commit no images to Git. Keep evidence in `tmp/` or the PR thread.
- Use the HPA-1172 constant `attackFrameSeconds` for 35 ms; do not add a second constant.
- New player-facing strings land in all three ARB files.
- The UI never reads game state.

## 0. Baseline

- [ ] `dvc checkout` and `dvc status --json` == `{}`, then `flutter pub get`. Run `flutter test test/widget/camp_view_test.dart test/widget/codex_view_test.dart test/widget/orion_art_test.dart test/game/scene_art_contract_test.dart test/game/character_art_contract_test.dart` and record that they pass.

## 1. Localized labels

- [ ] Add these keys to `lib/l10n/app_en.arb`, `app_ja.arb` and `app_zh.arb`, with terms from `lib/l10n/GLOSSARY.md`:
  - `characterPreviewReplay`, with a `{name}` String placeholder and its `@` metadata
  - `characterPreviewPause`
  - `characterPreviewPlay`
  - `characterPreviewPrevious`
  - `characterPreviewNext`
  - `artWinterClearingBackdrop`
- [ ] Run `flutter gen-l10n` and commit the generated files. Run `test/widget/l10n_test.dart`; parity, placeholders and the Latin-run check must pass. This step comes first because the §2 descriptor reads `artWinterClearingBackdrop`, and the pre-commit hook runs `flutter analyze` on every commit.

## 2. Winter clearing backdrop (asset and descriptor)

- [ ] Fetch a fresh signed URL for `Winter-camp.png` from HPA-1000's attachments (`get_issue` → `attachments`). Save the PNG unmodified (1254×1254, RGB) as `assets/images/reactor_rim_ui/backdrops/winter-clearing.png`.
- [ ] Run `dvc add assets/images/reactor_rim_ui`; only `assets/images/reactor_rim_ui.dvc` changes in Git. Stage and commit the pointer explicitly.
- [ ] Before `git push`, check DVC credentials (`.dvc/config.local` plus a token file). Run `dvc push` in the background with a short wait so a browser-OAuth hang is caught. If the push cannot finish, stop and report the blocker; never push the pointer commit without its object.
- [ ] In `orion_atlas_sprite.dart`, add `OrionSceneArt.winterClearing` → `reactor_rim_ui/backdrops/winter-clearing.png` with `semanticLabel: (l10n) => l10n.artWinterClearingBackdrop`, `fallbackIcon: Icons.landscape` and `filterQuality: FilterQuality.medium`. Add `static const Size winterClearingSize = Size(1254, 1254);`.
- [ ] Tests:
  - `test/game/scene_art_contract_test.dart`: add `'reactor_rim_ui/backdrops/winter-clearing.png': (1254, 1254)` and change 26 → 27 in the count and the test name. The colour-type check applies only to sprites, so the RGB backdrop passes.
  - `test/widget/orion_art_test.dart`: assert the new scene path.

## 3. `CharacterPreview` widget (test first)

- [ ] Write `test/widget/character_preview_test.dart` before the widget. Warm the chibi, attack grid and backdrop with the existing `tester.runAsync` image-warm pattern, and reset the descriptor memo in teardown with `OrionArtDescriptor.resetSpriteCache`. Use a real character such as Mio, and drive time with `tester.pump(duration)` only (no sleeps). Cover:
  1. Mount shows `preview-rest`.
  2. Every transition, in order: for k = 0…16, one pump just before 420 + k×35 ms still shows the previous pose (rest for k = 0, `preview-frame-k` otherwise). At exactly 420 + k×35 ms the pose is `preview-frame-(k+1)`, or rest for k = 16.
  3. The first pump after F16 and after Pause shows **painted** rest art, not just its key. Check that the visible rest layer's sprite render box has resolved data, using the painted-child pattern in `test/support/backdrop_cover_probe.dart:56–65`, so an empty `FutureBuilder` box fails.
  4. The rest layer stays mounted through an attack (same element before and after), hidden while frames show.
  5. 2 900 ms later the next F1 appears.
  6. Tapping the sprite during the rest wait shows F1 in the same pump. Tapping on F8 restarts at F1, and F16 then lands 15×35 ms after the tap.
  7. Pause shows rest, and pumping 5 s produces no frame. Play shows F1 immediately.
  8. With `MediaQuery(disableAnimations: true)` the preview starts paused, has no pending timer straight after mount, and stays at rest for 5 s. A tap plays one full attack and returns to rest, still paused.
  9. Cold load: hold the attack-grid load open with a gated `Flame.images` (the same seam as item 12).
     - Pumping 2 s shows rest only.
     - After the load completes, F1 appears 420 ms later.
     - Separately, a tap before the load completes plays F1 as soon as it loads, including while paused.
     - Tap, then Pause, both before load: rest stays after the load completes, and no frame plays.
     - Pause, then tap, both before load: one pass plays on load, then rest, still paused.
  10. Changing `character` mid-attack (F5) shows the new member's rest in the next frame. No old-member frame ever reappears, and the new member's F1 arrives after 420 ms.
     - Also switch A → B while at rest with B's chibi load gated (pattern at `test/game/orion_defense_game_test.dart:2429–2462`). On the first switch pump, A's chibi sprite is gone. An empty box is allowed while B loads; A's art is not.
  11. Unmounting mid-attack (`pumpWidget(SizedBox())`) leaves no pending timers or tickers; the framework invariant fails the test otherwise.
  12. Inject a failing attack load through `Flame.images` (the HPA-1172 `_GatedImages`-style seam) for one path. The chibi stays, tap is a no-op, and no exception is thrown.
  13. Semantics: replay "Replay Mio attack", pause/play label toggling, and previous/next present only when their callbacks are non-null.
  14. At 390×844 and 320×568, and at the host widths (Codex detail about 335 px and Camp sheet about 362 px wide at 390, plus their compact equivalents), check three things:
     - The sprite square's rect lies inside the stage rect.
     - It intersects none of the previous, next or pause rects.
     - The stage height matches `CharacterPreview.stageHeight` within 1 px.
- [ ] Implement `lib/game/ui/character_preview.dart` per spec §2–§4:
  - Layout: `SizedBox(height: formula)`, then `ClipRRect`, then a `LayoutBuilder` → `Stack` holding the backdrop (decorative, `ExcludeSemantics`), the scrims, the ring (`DecoratedBox` ellipse or a small `CustomPaint`), the sprite square and the controls.
  - Pose (spec §4):
    - The rest layer, `KeyedSubtree(ValueKey(character))` → `OrionAtlasSprite(characterChibi, size: square)`, stays mounted. It is hidden with `Visibility(visible: false, maintainState: true)` during an attack and never swapped out.
    - Frames are `SpriteWidget(frames[i], size: square)` with a `FilterQuality.medium` paint, stacked above the rest layer.
    - The pose test key sits on whichever layer is visible.
  - Square side: `min(0.81·W, 0.85·H, 320, 0.94·W − 96)` (spec §3 control clearance). Expose `static double stageHeight(BuildContext)` for the Codex reveal.
  - Lifecycle: the delays use `Timer`.
    - In the first `didChangeDependencies` only, seed `_paused` from `MediaQuery.disableAnimationsOf`, then start the grid load. Nothing is scheduled in `initState`.
    - The 420 ms entry timer is scheduled when the matching load generation completes, unless paused. A tap or Play before then sets `_playOnLoad`. Pause clears it; a later tap sets it again.
    - `didUpdateWidget` on a character change and `dispose` both cancel the ticker and timer, clear `_playOnLoad` and bump the load generation.
    - A tap mid-attack calls `stop()` then `start()` on the ticker.
  - Add a `ponytail:` comment on the grid load naming the `Flame.images` memory ceiling and the bounded-`ImageCache` upgrade path.
- [ ] Run the new test file until it passes, then `flutter analyze`.

## 4. Camp integration

- [ ] In `camp_view.dart` `_CharacterSheet`, replace the `SizedBox(height: 220)` portrait `Stack` with `CharacterPreview(character, accent: uiTheme.creditGold, onPrevious, onNext)`. Move the existing rank badge + `OrionTitle` full name + role `Row`, unchanged, directly below the stage (inside a short padding). Keep the stat bars, signature card, bio, LV bar and pinned Level Up strip untouched.
- [ ] Add `onPrevious`/`onNext` to `_CharacterSheet`. In `_CampViewState`, inside the existing `sheetOpen` branch, compute owned members in `Character.values` order. That branch only builds when `_sheet` is owned, so its index is always ≥ 0 and no extra guard is needed. Resolve both neighbours at build time: `owned[(i ± 1) % n]`, wrapping. The callbacks then only `setState(() => _sheet = neighbour)`, so they never look up an index at tap time. Pass null for both when only one member is owned. A roster change rebuilds the sheet and recomputes the neighbours.
- [ ] Update `test/widget/camp_view_test.dart`:
  - The sheet shows `character-preview` and no longer the portrait hero, and the name/role still render.
  - Next/previous cycle owned members only and wrap, with the level and Level Up price updating.
  - Arrows are hidden for a single owned member.
  - Fix any existing expectation tied to the old hero.

## 5. Codex integration

- [ ] In `codex_view.dart` `_characterDetail`, insert `CharacterPreview(t.character, accent: uiTheme.systemCyan, …)` as the first child of the `codex-detail` surface's column, then a 12 px gap. Remove the 56 px chibi `OrionAtlasSprite` from the header `Row`, so the heading, rank line and full name keep the full width.
- [ ] Pass the filtered `characters` list (already computed in `_body`) into `_characterDetail`. Previous/next call `_selectCharacter` on the wrapping neighbour, or are null when the list has one entry. The Codex stays read-only: no level, Scrip or squad callbacks.
- [ ] Extend `_selectCharacter`'s post-frame reveal (spec §3 "Reveal"). The required visible band becomes the surface's top padding + `CharacterPreview.stageHeight(context)` + 12 + `scale(20) + 28`, instead of the heading alone. If that band is not fully visible, align the detail top, clamped, as today. Do not scroll when the band is already visible, which covers an arrow tap inside the visible stage.
- [ ] Update `test/widget/codex_view_test.dart`:
  - Keep the existing reveal tests (`:34–82`).
  - Add one case inside the shell at 390×844: scroll so the detail is only partly visible, then tap a tile. The previous, next and pause rects and the heading must all lie inside the list viewport, compared as actual rects.
  - Then tap next with the band already visible: the scroll offset must not change.
  - The detail shows `character-preview` for the selected tile, and tapping another tile switches it.
  - Next/previous follow the filtered order with a search query applied, and wrap.
  - Arrows are hidden when the search leaves one result.
  - Fix expectations on the removed chibi.

## 6. Layout and language coverage

- [ ] In `test/widget/l10n_layout_test.dart`, give the existing "camp, character sheet…" and "codex tabs and details" scenarios a 320×568 pump in addition to 390×844, for each language already covered. They must show no overflow and no stray Latin runs in text, tooltips or semantics. Warm the new backdrop and attack grids wherever those scenarios warm images.
- [ ] Re-run the scene parity and capture tests (`scene_parity_regression_test.dart`, `scene_art_capture_test.dart`). Update expectations only where the Camp sheet or Codex detail are captured, and only for the replaced hero/chibi.

## 7. Gates

- [ ] Run `flutter gen-l10n`, then `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test` and `flutter build web --release --no-web-resources-cdn`. All must pass. Run `git diff --stat origin/main` and confirm that no binary image appears in the Git diff; only `.dvc` pointers may change.

## 8. E2E acceptance (MCP, web only)

Serve `build/web` locally and drive it with Playwright MCP in a fresh isolated Chromium context: touch, portrait.

- Enable Flutter's accessibility tree (click the semantics placeholder) so controls are reached through their accessible names; use real clicks and taps.
- Seed one fixture profile that owns all 12 members (any levels, squad unchanged, at least 100 Scrip for AC4's control flare), for example the Mio level-8 values from the mockup. Write it to `localStorage['flutter.orion.campaign.progress']` as the JSON-quoted v4 `CampaignProgressCodec.encode` string (HPA-923/1284 convention). Generate the string with a throwaway script under `tmp/` and do not commit it. Reload after seeding.
- Collect motion evidence by recording Chrome DevTools MCP `screencast_start`/`screencast_stop` clips, or by taking Playwright screenshots in a timed loop.
- Evidence goes to the PR and Linear, never Git.

**Acceptance criteria**

- [ ] **AC1 · Every member, both views (390×844):**
  - Open each of the 12 characters in Codex (tile tap and next arrow) and each owned member in Camp.
  - For each, capture the rest pose and a mid-attack frame.
  - Check that the feet baseline is within 2 px between rest and strike, and that the widest weapon pose is fully inside the stage.
  - Capture Hikari's F7 (the sun-staff strike) with the controls visible, in both Codex and Camp, at 390×844 and 320×568. No weapon pixel may sit under the previous, next or pause buttons.
  - Check that the ring is gold in Camp and cyan in Codex, and that the arrows wrap and are hidden when only one candidate exists.
- [ ] **AC2 · Timing:**
  - Use a **warmed** member: one already viewed in this session, so its grid is cached. Select it freshly from another member and record about 8 s.
  - The first attack starts within about 0.5 s of selection (420 ms after the already-complete load), the strike lasts about 0.56 s and ends on the rest pose, and the next attack follows about 2.9 s later, repeating.
  - Cold-entry timing (420 ms counted from load) is proven by the gated-load widget test in §3 item 9, not by this recording.
  - Tap the sprite during rest: it replays immediately.
  - Pause: the pose returns to rest and stays still for 5 s. Play: it attacks immediately.
  - Exact 35 ms frame boundaries are proven by §3's widget test, not by the recording.
- [ ] **AC3 · Reduced motion:** set `browser_emulate_media` `reducedMotion: "reduce"`, then reload. The Codex and Camp previews stay still for 5 s with the Play icon shown. A sprite tap plays one attack and returns to rest, still paused.
- [ ] **AC4 · Switch and exit:**
  - Install a `browser_evaluate` hook that wraps `HTMLMediaElement.prototype.play` and logs `this.src`. Why this hook is enough: the locked `audioplayers_web` 5.3.0 plays every sound, including `AudioPool` cues, through `HTMLAudioElement.play()`. Web Audio only routes that element through a `MediaElementAudioSourceNode`, so `AudioBufferSourceNode.start` never fires.
  - Positive control, so the hook cannot pass falsely: before the preview checks, launch one signal flare in Flare (the fixture needs ≥ 100 Scrip). The hook must log `flare_launch.wav`. If it does not, the audio check is unverified and AC4 fails.
  - Start an attack and press next before it ends: the new member appears at rest immediately with no old-member frames, then attacks after the entry delay.
  - Mid-attack, press Back in Camp and switch the shell tab from Codex.
  - The returned screens show no lingering pose, the console has no errors, and the hook logged no `fire_*`, `impact_*`, `enemy_destroyed`, `core_hit` or other combat file during any preview interaction.
- [ ] **AC5 · Visual parity:**
  - Screenshot the Camp detail and Codex detail at 390×844 and 320×568.
  - Compare the preview area with phones 2 and 4 of `Characters · 390 × 844` and `Compact · 320 × 568`, and with the `Last-Hearth.html` detail screens.
  - Check backdrop framing, ring position, size and colour, sprite scale and anchor, control positions, sizes and icons, and stage height. Compare motion against `Attacks.webp`.
  - The surrounding layout (stats, signature, header) is expected to differ; HPA-999 and HPA-998 own it.
  - If an attachment cannot be fetched, record the blocker and mark parity unverified.
- [ ] **AC6 · Languages:**
  - Switch to English, Japanese and Traditional Chinese through Settings.
  - At both sizes, the Playwright accessibility snapshot shows localized names for replay (with the member's name), pause/play, previous and next.
  - No control is clipped or unreachable, and the rank/name row below the stage is readable.
- [ ] **AC7 · Report:** the PR body records the tested commit, browser and viewports, and each AC's result with links to evidence, and lists anything unverified. The PR stays draft until every AC passes. There is no manual sign-off step.
