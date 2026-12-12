# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

**Last Hearth** (repo/package: `orion`) is a portrait, touch-first tower-defense game built with **Flutter + Flame** (`flame: ^1.37.0`). Camp Orion stands in permanent Hokkaido winter; the Frostbitten advance on the Orion Hearth. Players choose an ordered squad of owned characters, deploy each member at most once on a fixed grid, and upgrade them between waves. A campaign route is won by clearing all 8 waves and lost if Hearth health hits zero. Dart SDK `^3.12.0`.

## Commands

```bash
flutter pub get                       # install deps
flutter run                           # run on a connected device/emulator
flutter analyze                       # static analysis (flutter_lints, see analysis_options.yaml)
flutter test                          # run all tests
flutter test test/game/game_session_test.dart   # run a single test file
flutter test --name "starts in build phase"      # run tests matching a name
```

There is no separate format/lint script; use `dart format .` and `flutter analyze`.

## Architecture

The codebase deliberately separates **pure game logic** (deterministic, unit-tested, no Flame imports) from the **Flame rendering/simulation layer**. Keep this boundary intact — logic changes belong in `rules/`/`models/`, not in components.

### Layers (under `lib/game/`)

- **`models/game_models.dart`** — The source of truth for character identity, rank, fixed signatures, combat data and tuning, with no display text (enums, ids and numbers only). `Character` maps each member to a combat style and signature; `PlacedTower` retains its internal name but represents a deployed character. `GameSnapshot` exposes the ordered squad and deployed characters separately from the squad's distinct combat styles.
- **`rules/`** — Pure logic, no Flame dependency:
  - `game_session.dart` — `GameSession` owns mutable game state (gold, base health, wave index, deployed members, phase) and validates placement, upgrades, Recall and wave progression. Produces immutable `GameSnapshot`s.
  - `board_layout.dart` — `BoardLayout`: 8×12 grid, the hard-coded enemy `pathCells`, and cell↔pixel coordinate conversion.
  - `tower_targeting.dart` — `TowerTargeting`: range/target selection against `TargetCandidate`s.
  - `combat_effects.dart` — `CombatEffects`: damage resolution (armor/shield/shred), regen, slow merging, chain/pierce target selection, and drone launch caps.
- **`orion_defense_game.dart`** — `OrionDefenseGame extends FlameGame`. The orchestrator that wires logic to rendering. Owns the `GameSession`, runs the wave spawn loop in `update()`, handles taps (`TapCallbacks`), spawns/removes components, and bridges combat decisions to the pure `rules/` functions. Exposes a `ValueNotifier<GameSnapshot> stateNotifier` that the UI listens to.
- **`components/`** — Flame `Component`s for everything on screen: `BoardComponent`, `EnemyComponent`, `TowerComponent`, `ProjectileComponent`, `DroneComponent`, `GravityFieldComponent`, `CombatFeedbackComponent`. These render and animate; combat math is delegated to `rules/`.
- **`assets/`** — Sprite-sheet loaders that slice the PNGs in `assets/images/` into named `Sprite`s (`GameSpriteSheet`, `GameTowerVarietySheet`, `GamePathTiles`, `GameBoardSkin`). Each defines its grid dimensions and an enum of sprite names.
- **`campaign/`** — `CampaignProgress` and `CampaignProgressStore` persist stage results, Endless records, Scrip balance, owned character levels and squad order as one serialized profile. The v4 codec intentionally starts a fresh profile for pre-v4 saves.
- **`codex/`** — the Codex catalog (ids, enums and stats) and pure search predicate consumed by the Codex UI. The UI computes each entry's searchable text in the active language (`lib/game/l10n/codex_text.dart`) and hands it to the predicate.
- **`feedback/`** — `GameFeedback`/`PlatformGameFeedback` (combat one-shots through a limiter, scene cues, music) and `FeedbackPreferences`. Errors never fail gameplay or save transactions.
- **`l10n/`** — `AppLanguage` (English, Japanese, Traditional Chinese), `resolveDeviceLanguage`, the `AppLanguageStore` (`orion.language`; Reset Campaign never touches it), the `context.l10n` extension and one small mapping file per data owner (`character_text`, `tower_text`, `enemy_text`, `module_text`, `stage_text`, `stage_modifier_text`, `tip_text`, `codex_text`): extension methods that take an `AppLocalizations` and turn an enum or id into its ARB text. See Languages below.
- **`ui/orion_game_page.dart`** — Flutter widget layer. Hosts the `GameWidget`, and a `ValueListenableBuilder<GameSnapshot>` drives the HUD, squad dock, member controls and end-state panel. `camp_view.dart`, `flare_view.dart`, `stage_briefing_sheet.dart` and `codex_view.dart` provide the roster, signal-flare recruitment, save-on-launch squad draft and playable character reference. **The UI never reads game state directly — only via the snapshot.**

### Key patterns

- **State flow:** UI calls methods on `OrionDefenseGame` → it mutates `GameSession` → calls `_publishSnapshot()` → `stateNotifier` updates → `ValueListenableBuilder` rebuilds the UI. Feedback messages to the player are passed through the snapshot's `feedback` field, already localized by the game's `l10n`, together with a structural `feedbackTone` (`FeedbackTone.neutral`/`warning`/`danger`) that whoever raises the message chooses and the command toast colours by (the toast never reads the wording).
- **Phase gating:** Members can only be deployed, upgraded or recalled during `GamePhase.build`. `onGameResize` deliberately skips re-layout during `GamePhase.wave` so spawned enemy paths stay stable.
- **Member progression:** deploy at tier 1, upgrade to tier 2, then upgrade to tier 3 to apply the character's fixed signature. Costs remain style-based; Recall refunds 70% of invested gold and permits a tier-1 redeployment. Fresh profiles own Haruto and Mio at E rank/level 1; further members come from signal-flare draws (100 Scrip each, fixed rank odds in `GameBalance.flareRankWeights`, duplicates refund Scrip by rank) and persistent levels 1–40 are bought with Scrip (`GameBalance.levelUpCost`). Scrip is earned from positive stage-clear medal payouts plus, on victory only (never defeat or Endless), a leftover-gold bonus of 10% of final gold capped at the stage's unscaled replay base (`StageScripRules.leftoverGoldBonus`). Every profile sets `CampaignSave.firstTenFlareUsed` on its first committed ten-flare pack. While unowned members remain, that first pack is guaranteed at least one new recruit — an all-duplicate batch rerolls its last draw; single pulls and later ten-pulls keep the base odds.
- **Canonical vocabulary (HPA-926):** `lib/l10n/app_en.arb` is the single owner of player-facing copy. Models, campaign, codex, onboarding and rules keep only ids and enums (stage ids, `Character`, `EnemyArchetype`, `StageModifier`, `RunModuleId`, ...); the extensions in `lib/game/l10n/` map them to ARB text through exhaustive `switch`es with no default (String-id owners such as stages are covered by a catalog-walk test instead). Menu and HUD widgets read their text from the ARB file too (an exact whole-sentence template per string, never a slice or a concatenation of translated pieces); the only English literals left in `lib/` player-facing code are the wordmark and app name `Last Hearth`, language endonyms, rank letters, `LV`/`Lv` and numeric symbols. Code never splits, slices or compares display text: a short name without the epithet is `Character.nameWithoutEpithet(l10n)` (its own ARB key), and anything that must match a metric or mode uses the enum or a key id. `test/widget/design_system_tripwire_test.dart` bans pre-retheme words (sector, world map, drone-as-enemy, credits, base health, old stage/boss names) in `lib/` string literals and in the English ARB values; legitimate scrap-drone stat copy and stable keys/paths are narrow `(path, literal)` or ARB-key allowlist entries with reasons. Fix offending copy at its ARB key; do not widen the allowlist.
- **Boss identity:** `WavePreviewGroup.boss` carries the `BossDefinition` structurally — scanner boss cards and contextual tips read `WavePreview.bossGroups` (`boss != null`), never display-label matching (a group has no label field; `WavePreviewGroup.label(l10n)` derives it from the boss or archetype). Synthetic preview fixtures must pass the boss explicitly.

## Languages

The game ships in English (template), Japanese and Traditional Chinese (no Simplified), using Flutter's gen-l10n. Player-facing text lives in `lib/l10n/app_en.arb`, `app_ja.arb` and `app_zh.arb` (`app_zh_Hant.arb` only declares the locale and inherits from `zh`); the app always passes `zh_Hant` so CJK glyphs use Traditional shapes. Widgets read strings with `context.l10n.someKey` (`lib/game/l10n/l10n.dart`), which falls back to English when no `AppLocalizations` is in scope (so widget tests with a bare `MaterialApp` render English unchanged); widget-free code uses `englishL10n`. Pure layers (models, rules, campaign, codex, onboarding) keep ids only; the UI maps ids to text through `lib/game/l10n/*_text.dart`, and widget-free code that must draw text (the Flame boss name plate) is handed an `AppLocalizations` (`OrionDefenseGame.l10n`). Key names are lowerCamelCase with the area first (`settingsTitle`); use ICU placeholders/plurals for text built from parts. Use the terms in `lib/l10n/GLOSSARY.md`. Every PR that adds or changes player-facing text adds its Japanese and Traditional Chinese in the same PR (new strings get a key in all three ARB files); the parity test in `test/widget/l10n_test.dart` enforces it. It checks that every English key exists in `app_ja.arb` and `app_zh.arb` (and no extra ones), is non-empty, declares the same ICU placeholders, and leaves no stray Latin letters beyond `HP`/`Lv`/`LV` and single letters. The generated `lib/l10n/app_localizations*.dart` is committed: run `flutter gen-l10n` after editing an ARB file. Running text (descriptions, bios, tips, warnings) uses `OrionTypography.prose(context, ...)` / `OrionText.prose`, which is the micro-label style without letter spacing in Japanese and Chinese; short headings and labels keep the tracking. `test/widget/l10n_layout_test.dart` pumps the main screens in both languages at 390x844 (including the Field Module draft, the first-mission guide callouts and the contextual tips) and fails on any overflow, and on any run of two or more Latin letters in the rendered text, tooltips or screen-reader labels beyond `HP`/`Lv`/`LV`, the app name and the narrow allowlist at the end of that file (the test harness has no CJK font, so it registers the generated full-width metrics font in `test/support/fonts/`).

## Testing

Tests mirror the layers: pure game logic in `test/game/` (`GameSession`, `BoardLayout`, `CombatEffects`, `TowerTargeting`, the sheet loaders, and `game_balance_test.dart` which guards tuning and the shipped-wave label sweep), Flame component behavior in `test/components/`, and feedback stores/UI in `test/feedback/` and `test/widget/` (including the design-system and vocabulary tripwires). `test/widget_test.dart` boots the app shell. When changing balance or rules, expect `game_balance_test.dart` and the rule tests to need updates — they assert concrete numbers.

## Assets

The sprite sheets in `assets/images/` are declared in `pubspec.yaml`; loaders in `lib/game/assets/` hard-code their grids and source-rect math. Final character art (portrait, face, chibi per member) lives under `assets/images/characters/<character>/` and resolves through the shared `OrionArt` descriptors. If a sheet layout or character asset mapping changes, update its matching tests. Image-generation scratch work lives under `tmp/` (gitignored).

Heavy runtime binaries (47 targets / 92 files: character art, standalone PNGs, WAVs) are tracked in DVC (`.dvc/config`, remote `gdrive_storage`); Git holds only sibling `*.dvc` pointers. See the README [Assets](README.md#assets) section for the human version. Developer workflow:

- **Install once per machine:** `uv tool install --python 3.12 --with-requirements requirements-dvc.txt dvc` (pins in `requirements-dvc.txt`); make sure the uv tool bin dir is on `PATH`.
- **Shared cache + worktrees:** `scripts/install-git-hooks.sh` sets `core.hooksPath=.githooks`; the post-checkout hook restores a *new* worktree offline from the shared cache at `$HOME/.cache/dvc/orion` (`dvc cache dir --local` there, then `dvc checkout`). Seed that cache once with the first authenticated pull (OAuth configured `--local`): `mkdir -p "$HOME/.cache/dvc/orion" && dvc cache dir --local "$HOME/.cache/dvc/orion" && dvc pull -j 4`. No per-worktree installs and no credential copying — this single hook mechanism is the whole bootstrap.
- **Restore before Flutter:** run `dvc checkout` (after `dvc pull` when needed) *before* `flutter pub get`/`test`/`build` and before the pre-commit hook's analyzer, so tests decode real assets instead of pointer stubs. Check with `dvc status --json` == `{}`; never paper over a dirty asset with `dvc checkout --force`.
- **Editing an asset:** edit the file, `dvc add <path>` (autostage commits the pointer), then `dvc push` the objects **before** pushing the pointer commit.
- **Never GC shared state:** no `dvc gc` against the shared local cache and no remote GC; workspace GC on an isolated CI runner is the only sanctioned prune.
- **CI:** the composite `.github/actions/restore-dvc-assets` runs after checkout in all six jobs — cache-first `dvc checkout` + `status == {}`, falling back to `dvc pull -j 4` with the Viewer-only `GDRIVE_CREDENTIALS_DATA` secret scoped to that one step. The secret (project-folder scoped) must exist in **both** the Actions and Dependabot secret stores; it is never committed and no temp key file is written. Fork PRs with no secret and a cache miss fail explicitly in that step — no silent skip, no `pull_request_target`, no write token; only already-public assets enter the cache. Main runs are not cancelled in progress so they seed reusable caches.
- **After the history rewrite:** discard pre-rewrite clones/worktrees and take a fresh clone; pre-DVC history is recoverable only from the operator-held Recovery Point mirrors (external backups, not in Git). A future R2 cutover is documentation-only so far (design §5) — there is no R2 config in the repo today. Audio specifics: see the restore note in `assets/audio/README.md`.

## Docs

`docs/superpowers/specs/` and `docs/superpowers/plans/` hold the design specs and implementation plans behind each feature (MVP, sprite sheet, path tiles, terrain, tower variety, Last Hearth pivot). Read the relevant spec before changing a feature's behavior; historical specs stay as written.
