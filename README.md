# Last Hearth

Flutter ≥ 3.44 · Dart ^3.12 · [Flame](https://flame-engine.org/) ^1.37.0

**Last Hearth** is a portrait, touch-first anime character tower-defense game built with **Flutter** and **[Flame](https://flame-engine.org/)**. Camp Orion sits in permanent Hokkaido winter: Frostbitten corpses follow warmth toward the Orion Hearth, and the Watch's Kindled defend it. Recruit survivors with signal flares, field an ordered squad, and hold every patrol route.

## Overview

You choose an ordered squad from the characters you own and deploy each member at most once per mission on a fixed grid. Deployed members start at tier 1, upgrade to tier 2, and reach tier 3 to unlock their fixed signature ability. Every patrol is eight waves ending in a named boss; clear them all to save the Hearth, or lose when Hearth health reaches zero.

## Gameplay loop

1. **Build** — deploy squad members, upgrade them toward their signatures, and retarget. A pre-wave intel panel previews the next wave's Frostbitten, traits, and recommended counters.
2. **Start wave** — enemies spawn and follow the route's fixed path toward the Hearth.
3. **Defend** — members auto-target and fire; use pause and 1×/2× speed to manage the fight. After waves 2, 4, and 6 you draft one of three offered **Field Modules** for the rest of the run.
4. **Reward** — earn Gold from kills plus a clear bonus, then loop back to Build until all eight waves and the boss are cleared.

Win by clearing the final wave; lose if Hearth health reaches zero.

## The roster

**Twelve characters**, each bound to one fixed signature specialization, ranked **E → S** by strength. New members are recruited with **signal flares**:

- A draw costs **100 Scrip** (a ten-pull costs 1,000 — no discount). Odds are fixed: **E 67.4% · D 20% · C 10% · B 2% · A 0.5% · S 0.1%**; each draw rolls a rank first, then picks uniformly within it.
- Already in camp? Their spare dog tag is traded for Scrip, refunded by rank (E 10 → S 2,000).
- Owned members earn persistent **levels 1–40** (bought with Scrip, `60 + 40 × (level − 1)` per step) that raise their damage output on top of their rank.

## Two currencies

- **Gold** — the in-battle currency: earned from kills and wave clears, spent to deploy, upgrade, and buy Field Modules during a mission. Never leaves the mission.
- **Scrip** — the camp ration credit: earned from cleared patrols by medal (Clear 100% / Silver 125% / Gold 150% of the stage's replay base), spent on signal flares and levels. Persisted with your save.

## Campaign & endless

The **Patrol Map** has **seven routes**: five main-route patrols and two optional side patrols. Each route is a complete eight-wave mission with its own path, enemy mix, and a **named boss finale**. Many routes apply a unique **environmental modifier** (such as Refreezing Shells, Reinforced Plating, or Blizzard Rush) that changes how you defend.

- **Progression** is local: clearing a route unlocks later routes, and cleared routes stay replayable.
- **Medals** — Clear, Silver, and Gold — are awarded based on the Hearth health you preserve at victory; your best result per route is saved and drives Scrip payouts.
- **Side routes** grant permanent rewards (bonus Gold or bonus Hearth health) when cleared.
- **Endless** — any cleared route can be run endlessly with per-loop enemy growth, tracking your best wave count per route.
- **Codex** — an in-game, searchable reference browses every combat style, signature, and Frostbitten archetype so you can plan counters without leaving the game.

## Combat styles, signatures & enemies

**Eight combat styles**, each with **two specializations** and each unlocking at a specific wave within a mission:

| Style | Unlocks | Specializations |
| --- | --- | --- |
| Direct Fire | Wave 1 | Pulse Laser, Prism Laser |
| Fire Blast | Wave 1 | Siege Rocket, Cluster Rocket |
| Frost | Wave 1 | Deep Freeze, Frostbite |
| Piercing Shot | Wave 2 | Lance Railgun, Magnetic Railgun |
| Chain Lightning | Wave 3 | Storm Relay, Overload Relay |
| Corrosion | Wave 4 | Dissolver Nanites, Replicator Nanites |
| Gravity Field | Wave 5 | Singularity Well, Crush Well |
| Scrap Drones | Wave 6 | Interceptor Bay, Hunter Bay |

**Enemy traits** — five traits, each demanding a specific counter:

- **Scrap-plated** — reduces incoming damage; counter with armor-shred.
- **Ice-shelled** — regenerating shield layer; counter with EMP or shield-stripping.
- **Crawlers** — many fast, weak units; counter with AoE, chain, or pierce.
- **Regrowing** — heals over time; counter with burst damage.
- **Brute** — high HP; counter with sustained DPS and slows.

> Full stats, costs, and effect details for every style and enemy live in the **in-game Codex** — the README intentionally stays at a glance.

## Persistence

Progress is stored **locally on the device** via `shared_preferences` as one profile: your best result and medal per route, endless records, tech-tree purchases, owned characters with levels, squad order, and your Scrip balance. There are no accounts and no online sync.

## Getting started

**Prerequisites:** Flutter ≥ 3.44 (Dart SDK ^3.12).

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
- **`lib/game/campaign/`** — the patrol map, route definitions, medals, tech tree, roster economy, and the local progress store.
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
| `assets/images/characters/<character>/` | Per-character portrait, face, and chibi art |

If a sheet's grid layout changes, update the matching loader constants in `lib/game/assets/` and its corresponding `*_test.dart`. Adding a character requires the per-directory Flutter manifest registration plus the three art files (portrait, face, chibi).

## Roadmap & planning

**Shipped**

- Character squad loop: 12 members across ranks E–S, ordered squads, tier upgrades and fixed signatures.
- Signal-flare recruitment with fixed published odds and dog-tag duplicate refunds.
- Persistent Scrip economy and character levels 1–40.
- Seven-route patrol-map campaign with branching main and optional side routes.
- Named boss finales, per-route environmental modifiers, and stage medals.
- Campaign tech tree, persistent side-route rewards, and endless mode with per-route records.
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

GitHub Actions runs two jobs on pushes to `main` and on pull requests:

- `Build & lint`: installs dependencies, checks formatting, runs `flutter analyze`, and builds the web target.
- `Unit test`: installs dependencies, runs `flutter test --coverage`, and uploads `coverage/lcov.info` to Codecov with GitHub OIDC authentication.
