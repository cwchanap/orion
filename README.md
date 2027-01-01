# Last Hearth

Flutter ≥ 3.44 · Dart ^3.12 · [Flame](https://flame-engine.org/) ^1.37.0

**Last Hearth** is a portrait, touch-first anime character tower-defense game built with **Flutter** and **[Flame](https://flame-engine.org/)**. Camp Orion sits in permanent Hokkaido winter: Frostbitten corpses follow warmth toward the Orion Hearth, and the Watch's Kindled defend it. Recruit survivors with signal flares, field an ordered squad, and hold every patrol route.

## Overview

You choose an ordered squad from the characters you own and deploy each member at most once per mission on a fixed grid. Deployed members start at tier 1, upgrade to tier 2, and reach tier 3 to unlock their fixed signature ability. Every patrol is eight waves ending in a named boss; clear them all to save the Hearth, or lose when Hearth health reaches zero.

## Gameplay loop

1. **Build** — deploy squad members, upgrade them toward their signatures, and retarget. A pre-wave intel panel previews the next wave's Frostbitten, traits, and recommended counters.
2. **Start wave** — enemies spawn and follow the route's fixed path toward the Hearth.
3. **Defend** — members auto-target and fire; use pause and the 1×/2×/3× speed control to manage the fight. After waves 2, 4, and 6 you draft one of three offered **Field Modules** for the rest of the run.
4. **Reward** — earn Gold from kills plus a clear bonus, then loop back to Build until all eight waves and the boss are cleared.

Win by clearing the final wave; lose if Hearth health reaches zero.

## The roster

**Twelve characters**, each bound to one fixed signature specialization, ranked **E → S** by strength. New members are recruited with **signal flares**:

- A draw costs **100 Scrip** (a ten-pull costs 1,000 — no discount). Odds are fixed: **E 67.4% · D 20% · C 10% · B 2% · A 0.5% · S 0.1%**; each draw rolls a rank first, then picks uniformly within it. One exception: your first committed ten-pull while unowned members remain is guaranteed at least one new recruit (an all-duplicate batch rerolls its last draw). Single pulls and later ten-pulls follow the odds unchanged.
- Already in camp? Their spare dog tag is traded for Scrip, refunded by rank (E 10 → S 2,000).
- Owned members earn persistent **levels 1–40** (bought with Scrip, `60 + 40 × (level − 1)` per step) that raise their damage output on top of their rank.

## Two currencies

- **Gold** — the in-battle currency: earned from kills and wave clears, spent to deploy and upgrade squad members. It does not carry between missions, but gold left unspent at victory earns Scrip.
- **Scrip** — the camp ration credit: earned from each cleared patrol by the medal that clear earns (Clear 100% / Silver 125% / Gold 150% of the stage's replay base, plus a first-clear bonus) and from gold left unspent at victory (10% of it, capped at the stage's replay base), spent on signal flares and levels. Persisted with your save.

## Campaign & endless

The **Patrol Map** has **seven routes**: five main-route patrols and two optional side patrols. Each route is a complete eight-wave mission with its own path, enemy mix, and a **named boss finale**. Many routes apply a unique **environmental modifier** (such as Refreezing Shells, Reinforced Plating, or Blizzard Rush) that changes how you defend.

- **Progression** is local: clearing a route unlocks later routes, and cleared routes stay replayable.
- **Medals** — Clear, Silver, and Gold — are awarded based on the Hearth health you preserve at victory. Your best medal per route is saved; every payout, including replays, follows the medal your current clear earns.
- **Side routes** grant permanent rewards (bonus Gold or bonus Hearth health) when cleared.
- **Rising danger** — on every route except Ember Road, enemy health climbs wave by wave from 1× in wave 1 to that route's final-wave multiplier (up to 7× on The Cold Heart); Endless keeps its own per-loop growth.
- **Endless** — any cleared route can be run endlessly with per-loop enemy growth, tracking your best wave count per route.
- **Codex** — an in-game, searchable reference browses every combat style, signature, and Frostbitten archetype so you can plan counters without leaving the game.

## Combat styles, signatures & enemies

**Eight combat styles** (Direct Fire, Fire Blast, Frost, Piercing Shot, Chain Lightning, Corrosion, Gravity Field, Scrap Drones). Each member is bound to one style and carries a **fixed, character-specific signature** — upgrading them to tier 3 applies it (for example Hikari's Dawnbreak). Styles are not interchangeable, and nothing unlocks by wave: the variety comes from the members you draft into your squad.

**Enemy traits** — five traits, each demanding a specific counter:

- **Scrap-plated** — reduces incoming damage; counter with armor-shred.
- **Ice-shelled** — regenerating shield layer; counter with members that deal bonus shield damage.
- **Crawlers** — many fast, weak units; counter with AoE, chain, or pierce.
- **Regrowing** — heals over time; counter with burst damage.
- **Brute** — high HP; counter with sustained DPS and slows.

> Full stats, costs, and effect details for every style and enemy live in the **in-game Codex** — the README intentionally stays at a glance.

## Persistence

Progress is stored **locally on the device** via `shared_preferences` as one profile: your best result and medal per route, endless records, owned characters with levels, squad order, and your Scrip balance. There are no accounts and no online sync.

## Getting started

**Prerequisites:** Flutter ≥ 3.44 (Dart SDK ^3.12, and [uv](https://docs.astral.sh/uv/getting-started/installation/) with its tool bin dir on `PATH` for the DVC install in [Assets](#assets)).

Before the first Flutter command, restore the DVC-tracked assets — see the [Assets](#assets) section below (shared-cache setup first, then the first-time pull).

Install dependencies:

```bash
flutter pub get
```

Run the app:

```bash
flutter run
```

## Testing & checks

Run the local checks:

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter test --coverage
flutter build web --release
```

## Architecture

Last Hearth keeps **pure game logic** separate from **rendering**:

- **`lib/game/models/`** — data and tuning source of truth (`GameBalance`, characters, enums, value types). No Flame dependency.
- **`lib/game/rules/`** — deterministic gameplay logic (session, board layout, targeting, combat effects, module drafts). Unit-tested, no Flame dependency.
- **`lib/game/components/`** and **`orion_defense_game.dart`** — Flame rendering and simulation; combat math is delegated to `rules/`.
- **`lib/game/ui/`** — Flutter widgets. The UI never reads game state directly; it rebuilds from an immutable `GameSnapshot` via a `ValueNotifier`.
- **`lib/game/campaign/`** — the patrol map, route definitions, medals, roster economy, and the local progress store.
- **`lib/game/codex/`** — the Codex catalog consumed by the search-enabled Codex UI.

See [`AGENTS.md`](AGENTS.md) and the [`docs/`](docs/) folder for the full layering and design history.

## Assets

All art is project-owned sprite-sheet PNGs in `assets/images/`, declared in `pubspec.yaml` and sliced by the loaders in `lib/game/assets/`:

| File | Used for |
| --- | --- |
| `orion_sprite_sheet.png` | Core game sprites |
| `orion_tower_variety_sheet.png` | Tower variety sprites |
| `orion_terrain_background.png` | Terrain and background |
| `orion_path_tiles.png` | Path tiles |
| `orion_boss_sheet.png` | Named bosses |
| `assets/images/characters/<character>/` | Per-character portrait, face, chibi and 16-frame attack grid (`attack.png`) art |
| `assets/images/enemies/<type>.png` | Nine Frostbitten enemy sprites on a shared 512 px canvas (HPA-1283, drawn on the battle board; see `docs/superpowers/validation/2026-12-18-hpa-1283-enemy-sprites.md`) |
| `assets/images/scenery/<name>.png` | Eight 512×512 transparent scenery sprites (feet at y=488) used around the board, loaded by `GameScenerySprites` (ORION-59/60) |

If a sheet's grid layout changes, update the matching loader constants in `lib/game/assets/` and its corresponding `*_test.dart`. Adding a character requires the per-directory Flutter manifest registration plus the four art files (portrait, face, chibi and the 16-frame attack grid).

Heavy runtime binaries (the character art, standalone PNGs, and WAVs) are tracked with [DVC](https://dvc.org/): Git holds only small sibling `*.dvc` pointers. To restore them:

```bash
uv tool install --python 3.12 --with-requirements requirements-dvc.txt dvc
scripts/install-git-hooks.sh   # post-checkout hook restores new worktrees from the shared cache
mkdir -p "$HOME/.cache/dvc/orion"
dvc cache dir --local "$HOME/.cache/dvc/orion"
# First time only: configure OAuth locally (values from your own Google OAuth
# credentials and existing token file; .dvc/config.local is gitignored). Keep
# the token file OUTSIDE the repo (e.g. ~/.config/orion/gdrive-token.json) —
# only /.dvc-gdrive-token.json at the repo root is gitignored, so a token
# saved under another name in the worktree could be committed by `git add .`:
# dvc remote modify --local gdrive_storage gdrive_client_id <your-client-id>
# dvc remote modify --local gdrive_storage gdrive_client_secret <your-client-secret>
# dvc remote modify --local gdrive_storage gdrive_user_credentials_file ~/.config/orion/gdrive-token.json
dvc pull -j 4                  # first time, and again when a later revision's objects are missing from the shared cache (configure OAuth --local in that worktree first), then:
dvc checkout                   # before flutter pub get / test / build and the pre-commit analyzer
dvc status --json              # must print {}
```

When `requirements-dvc.txt` pins change on a machine that already has `dvc` installed, re-run the install with `--reinstall` — a plain rerun can keep the existing tool environment unchanged because the `dvc` argument itself is unpinned. New worktrees restore offline from the shared cache (`$HOME/.cache/dvc/orion`) via the hook — no per-worktree install. If a later revision references objects missing from that cache, the hook fails: configure OAuth with `--local` in that worktree and run `dvc pull -j 4` again, then `dvc checkout`. After editing a tracked binary, run `dvc add <path>` (autostage only stages the pointer — commit it explicitly) and `dvc push` its objects **before** pushing the pointer commit. Never run `dvc gc` against the shared cache or the remote. CI restores from a cache credential-free and only falls back to the Viewer-only `GDRIVE_CREDENTIALS_DATA` secret (required in both the Actions and Dependabot secret stores) on a cache miss, so fork PRs without the secret fail explicitly rather than skipping. After the planned history rewrite, take a fresh clone instead of merging old history back; pre-rewrite history is recoverable from operator-held backup mirrors, and an R2 remote is documentation-only so far. Audio tracks have their own restore note in [`assets/audio/README.md`](assets/audio/README.md).

## Roadmap & planning

**Shipped**

- Character squad loop: 12 members across ranks E–S, ordered squads, tier upgrades and fixed signatures.
- Signal-flare recruitment with fixed published odds and dog-tag duplicate refunds.
- Persistent Scrip economy and character levels 1–40.
- Seven-route patrol-map campaign with branching main and optional side routes.
- Named boss finales, per-route environmental modifiers, and stage medals.
- Endless mode with per-route records and persistent side-route rewards.
- Field Module drafts, per-member targeting modes, sell & refund.
- Pause and speed controls, pre-wave enemy intel panel, enemy health bars and trait badges.
- Searchable in-game Codex, device-local save, combat/scene audio cues, and CI with coverage reporting.

**In progress**

- Last Hearth final re-theme polish (HPA-926): canonical vocabulary, boss identity, branding, and docs.

**Exploratory (not committed)**

- Additional routes and campaign arcs.
- New signatures and enemy archetypes.
- Procedural or community-authored maps.
- Cloud save, cross-device sync, and multiple save slots.
- Additional accessibility options.

Designs live in [`docs/superpowers/specs/`](docs/superpowers/specs/) and implementation plans in [`docs/superpowers/plans/`](docs/superpowers/plans/). Track live work in the [Orion Linear project](https://linear.app/cwchanap/project/orion-81ed4b865ae9).

## Contributing

### Git hooks

Install the repo-owned pre-commit hook once per checkout:

```bash
scripts/install-git-hooks.sh
```

The pre-commit hook checks Dart formatting and runs `flutter analyze`.

### Continuous integration

GitHub Actions runs four jobs in `ci.yml` on pushes to `main` and on pull requests:

- `Build & lint`: installs dependencies, checks formatting, runs `flutter analyze`, and builds the web target.
- `Unit test`: installs dependencies, runs `flutter test --coverage`, and uploads `coverage/lcov.info` to Codecov with GitHub OIDC authentication.
- `Audio asset contract`: runs the Python asset-contract tests under `scripts/`.
- `Integration test (Android)`: runs `integration_test` on an Android emulator.

One additional workflow (`build-android.yml`) builds the Android debug target on pushes and PRs targeting `main`, weekly, and on demand.
