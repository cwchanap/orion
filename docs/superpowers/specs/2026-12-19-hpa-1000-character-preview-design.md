# HPA-1000 — Animated character preview in Camp and Codex: design

**Linear:** [HPA-1000 · Orion: Animate the selected character in Camp and Codex](https://linear.app/cwchanap/issue/HPA-1000/orion-animate-the-selected-character-in-camp-and-codex). Tracker: [HPA-1110](https://linear.app/cwchanap/issue/HPA-1110/orion-last-hearth-menu-redesign-and-character-previews-tracker) (step 1 of 3; blocks HPA-998 Codex and HPA-999 Camp). Related: [HPA-1172](https://linear.app/cwchanap/issue/HPA-1172/orion-animate-character-attacks-with-hand-drawn-frames) battle animation (merged), [HPA-1166](https://linear.app/cwchanap/issue/HPA-1166/art-orion-frame-by-frame-attack-animation-for-all-12-characters) attack grids (merged), [HPA-1109](https://linear.app/cwchanap/issue/HPA-1109) restyle (in progress, not blocking).

**Baseline:** main `dd669c4`. **References:** the ticket's mockup package (`Last-Hearth.html`, Camp and Codex detail screens), `Characters · 390 × 844`, `Compact · 320 × 568`, the `Attacks.webp` motion reference (860×880, 35 ms/frame) and the supplied `Winter-camp.png` (1254×1254).

## 1. Goal and scope

Both character detail views show the selected member standing on a winter clearing and playing their shipped 16-frame attack on a slow loop. The player can replay, pause and step to the previous or next member.

**In scope**

- One shared widget, `CharacterPreview`. It shows a winter clearing stage, an accent ring, the chibi rest pose and the 16-frame attack. Its controls are tap-to-replay, pause/play and previous/next.
- Mount it in the Camp character sheet in place of the 220 px portrait hero, and in the Codex character detail in place of the 56 px chibi.
- Ship the supplied winter clearing as one new DVC-tracked backdrop with an `OrionSceneArt` entry.
- Add the new accessible labels to the English, Japanese and Traditional Chinese ARB files.

**Non-goals**

- The surrounding Camp and Codex layouts: stats grid, signature accordion, profile button, portrait modal and header. They belong to HPA-999 and HPA-998. Only the rank/name row moves, because the stage now occupies the hero slot.
- Roster and Codex thumbnails stay still. Battle playback, timing and facing from HPA-1172 stay unchanged.
- No audio, haptics or combat cues. No new artwork beyond the supplied backdrop. No per-member art offsets or mirroring: the preview shows each grid's native facing, as the mockup does.
- No in-app motion setting. Only the OS reduced-motion preference is honoured. No app-lifecycle handling beyond widget disposal.
- No memory budget for decoded grids (see §5). No save, rules, balance or navigation changes.

## 2. Behaviour

| Event | Result |
| --- | --- |
| Mount, or the selected member changes | Show the new member's rest pose (chibi) at once. Cancel any frame, ticker, timer and pending tap from the previous member, then start loading the new member's attack grid. If not paused, start the attack **420 ms after the grid has loaded**, so a cold decode can never drop or delay the first attack by a full rest (the mockup also counts the delay from decode). |
| Attack | Frames F1–F16 at **35 ms** each (560 ms, HPA-1172 `attackFrameSeconds`), then the rest pose. If not paused, wait **2 900 ms** and attack again (about a 3.5 s cycle). |
| Tap the sprite | Restart from F1 at once, even while paused. This cancels a pending wait or drops an attack already running (for example on F8). When the pass ends: if paused, stay at rest; otherwise continue the loop. A tap before the grid has loaded is remembered and plays as soon as the grid loads. |
| Pause | Stop immediately on the rest pose, cancel the ticker and timer, and clear any pending `_playOnLoad`. A replay or Play requested before the grid loaded therefore never starts after Pause. A tap while paused still requests one pass, even before load. The icon becomes Play. |
| Play | Attack at once (or as soon as the grid loads), then continue the loop. |
| Reduced motion (`MediaQuery.disableAnimationsOf`, read once in the first `didChangeDependencies`) | Start paused. The grid load and the entry timer also start in that first `didChangeDependencies`, after `_paused` is seeded and never in `initState`, so a reduced-motion mount never queues an attack. Tap-to-replay still plays one attack. |
| Previous/next | Change the selected member in the host, which triggers the "selected member changes" row. The paused state is kept while the view stays mounted. |
| Leave the view | Camp's Back, a shell tab change, or a Codex section change unmounts the widget. The shell swaps views through a `switch`, so `dispose` cancels the ticker and timer. Nothing outlives the view. |
| Attack grid fails to load or is the wrong size | Stay on the chibi and drop any pending tap. The controls stay; replay does nothing. A chibi failure shows `OrionAtlasSprite`'s existing fallback icon, because the rest pose is drawn by `OrionAtlasSprite` (§4). |

The widget does not depend on `GameFeedback`, so it cannot emit combat audio.

## 3. Layout (parity targets from the mockup)

**Stage:** full width, rounded 14 px and clipped. Height comes from the viewport height `H`: `(0.54·H − 117).clamp(170, 340)`. That gives about 339 at 844 and about 190 at 568, which matches the mockup stage at each size. Tune it against the mockup and keep one formula. Layers, bottom to top:

1. **Winter clearing**, cover-fitted, using the same `FittedBox(BoxFit.cover)` + `OrionAtlasSprite` pattern as `_CampBackdrop`. It is decorative, so its semantics are excluded. Mockup scrims sit over it: a top gradient `#061129` → transparent by 32 %, and a bottom gradient from transparent at 71 % → `#0a1831`.
2. **Ring:** an ellipse at bottom 6 %, width `min(0.55·W, 0.69·H)`, height `0.10·H`. It has a 2 px `#fffadc` border with outer and inner glow in the accent colour, a radial fill and a 1 px outer accent ellipse. The host passes the accent: Camp uses `creditGold` and Codex uses `systemCyan`, as in the mockup.
3. **Sprite square:** side `min(0.81·W, 0.85·H, 320, 0.94·W − 96)`, horizontally centred, bottom edge at 11 % of the stage height. The last term equals `W − 2·(0.03·W + 44 + 4)`: it keeps the square out of both control columns (3 % inset, 44 px button, 4 px gap), so no weapon pose can sit under previous, next or pause. It only applies in wide inline hosts: at 390×844 the Codex detail stage is about 335 px wide, giving 219 px instead of 271 px; Camp is 362 px wide, giving 244 px instead of 293 px. At 320×568 the height term still applies. A full-bleed 390 px stage would give 271 px, against the mockup's 287 px. The art's transparent cell border makes this conservative. The chibi and every frame draw into this same square at contain fit. Each attack cell is the chibi canvas at half scale with the same feet line (HPA-1172 art contract), so the feet stay anchored without per-member offsets. The side formula keeps the whole square inside the stage and clear of every control rectangle, so the widest weapon pose is never clipped or covered. Any art that HPA-1109 places at the same paths works unchanged.
4. **Controls:** 44 px circular translucent buttons (`#05142a` at 66 %, 1 px `#daedff` border at 59 %). Previous sits at left 3 % and next at right 3 %, both at 44 % from the top. Pause/play sits at bottom 4 %, right 3 %. Each previous/next button appears only when its callback is non-null; the host passes null when it has one candidate or fewer. The sprite itself is the replay button.

**Hosts** (minimal reflow only):

- **Camp `_CharacterSheet`:** replace the 220 px portrait `Stack` with `CharacterPreview(accent: creditGold)`. Move the existing rank badge + full name + role row, unchanged, to just below the stage. Previous/next cycle the owned members in roster order (`Character.values` filtered by `ownedLevels`) and wrap. `CampView` gives `_CharacterSheet` the two callbacks, which set `_sheet`.
- **Codex `_characterDetail`:** make `CharacterPreview(accent: systemCyan)` the first child of the `codex-detail` surface, and remove the 56 px chibi from its header row. Previous/next cycle the currently filtered `characters` list through `_selectCharacter` and wrap. **Reveal:** `_selectCharacter`'s post-frame reveal currently skips scrolling once the first `scale(20) + 28` px of the detail are visible. With the stage now first in the detail, that would leave the arrows, Pause and heading below the shell's clipped viewport. Raise the required visible height to the stage, the 12 px gap and the heading (`stageHeight + 12 + scale(20) + 28`, plus the surface's 14 px top padding). When that band is not fully visible, align the detail top, clamped, as it does today. A tile or arrow tap while the band is already visible does not scroll. Large text keeps the heading inside the required band.

## 4. Module and data

- **New `lib/game/ui/character_preview.dart`:** `CharacterPreview({required Character character, required Color accent, VoidCallback? onPrevious, VoidCallback? onNext})`, a `StatefulWidget` with `SingleTickerProviderStateMixin`. Its state is `_paused`, `_frame` (`int?`, null = rest), `_playOnLoad` (a tap or Play that arrived before the grid loaded), one `Ticker`, one `Timer?`, the loaded frames and a load generation counter. A frame load that finishes after the member changes is ignored. A tap mid-attack resets the ticker (`stop()`, then `start()`) so elapsed time restarts at F1. The ticker maps elapsed time to `elapsed ~/ 35 ms`; at 16 it returns to rest and stops. The 420 ms and 2 900 ms delays are private constants. Test keys: `ValueKey('character-preview')`, plus `ValueKey('preview-rest')` and `ValueKey('preview-frame-$n')` (one-based), placed on whichever pose layer is visible. `CharacterPreview.stageHeight(BuildContext)` exposes the §3 height formula so the Codex reveal uses the same number.
- **Art reuse:** `OrionArt.characterChibi`, `OrionArt.characterAttack(c).sprite` and `OrionArt.sliceAttackFrames`. The rest pose is `OrionAtlasSprite(art: OrionArt.characterChibi(c), size: square)`, which keeps its existing fallback icon.
  - It lives in a **rest layer that stays mounted** for the whole life of a member. During an attack it is hidden (`Visibility(visible: false, maintainState: true)`) rather than removed. Removing it would let its `FutureBuilder` paint one empty frame on return after F16 or Pause, because a fresh builder starts without data even when the future is already memoised.
  - The layer is wrapped in `KeyedSubtree(key: ValueKey(character))`. Switching A → B then remounts it, instead of letting `FutureBuilder.didUpdateWidget` keep showing A's chibi under B's name while B loads.
  - Attack frames are `SpriteWidget(sprite: frames[i], size: square)` with a `FilterQuality.medium` paint, stacked above the rest layer. Both fill the same square at contain fit, so the feet line is shared. Add no loader, cache, manifest probe or descriptor.
- **New asset:** `assets/images/reactor_rim_ui/backdrops/winter-clearing.png` is the supplied `Winter-camp.png`, byte-for-byte. It goes into the already DVC-tracked `reactor_rim_ui` directory, so `reactor_rim_ui.dvc` changes and `pubspec.yaml` already lists `backdrops/`. Add `OrionSceneArt.winterClearing` to `OrionArt._scenes`, with size constant `winterClearingSize = Size(1254, 1254)` for the cover box and label `artWinterClearingBackdrop`.
- **ARB keys**, added to en, ja and zh (zh_Hant inherits), terms per `GLOSSARY.md`:
  - `characterPreviewReplay`: "Replay {name} attack". `{name}` takes `character.displayName(l10n)`.
  - `characterPreviewPause`: "Pause animation".
  - `characterPreviewPlay`: "Play animation".
  - `characterPreviewPrevious`: "Previous character".
  - `characterPreviewNext`: "Next character".
  - `artWinterClearingBackdrop`: "Winter clearing backdrop".

  Pause/play swaps both its icon (`pause_rounded`/`play_arrow_rounded`) and its label. Previous/next use the chevron icons with tooltips.

## 5. Trade-offs

- **Timer and Ticker in the widget instead of a pure `rules/` sampler.** This is presentation timing, not combat. It reuses the shared 35 ms constant, and widget tests with `tester.pump(duration)` cover every boundary. A second pure timeline would duplicate HPA-1172's without sharing its rules (stride and launch do not apply here).
- **Reuse `Flame.images` for grids.** The battle already caches the active squad's grids. The preview adds about 4 MiB per browsed member for the process lifetime, up to about 48 MiB after browsing all 12. That is accepted for now. If memory becomes a problem, decode grids through Flutter's bounded `ImageCache` (`ResizeImage`) and draw cells with `drawImageRect`. The code carries a `ponytail:` note saying this.
- **One stage-height formula inside the widget** instead of per-host sizing. HPA-998 and HPA-999 can change it when they redesign the pages.
- **Previous/next live in the preview** because the mockup places them in the stage. The hosts own selection order, so the widget never knows about rosters or filters.

## 6. Verification summary

- **Widget tests** cover the timeline boundaries, replay (including mid-attack), pause/play, reduced motion, cold grid load (entry delay counted from the load, early tap remembered), switching mid-attack, unmounting mid-attack with no pending timers, load-failure fallback, semantics labels, and that the sprite square stays inside the stage and clear of every control at 390×844 and 320×568. They also cover painted rest art (not just its key) on the first pump after Pause or F16, no stale chibi on a switch, and Pause clearing a queued replay. Host tests add the Codex reveal of the whole stage band.
- **Host tests** cover replacing the Camp and Codex art, cycle order and wrapping, and hiding the arrows at one candidate.
- **Contract tests:** the scene-art contract gains the new backdrop (27 entries), and the `l10n_layout_test` Camp sheet and Codex detail scenarios gain a 320×568 pump in en, ja and zh.
- **Web pass:** one release web build is checked through Playwright MCP, as described in the plan.
