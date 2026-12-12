# Orion — DVC asset migration design

**Status:** Draft. Implement phases 0–3 in this same PR; do not merge docs alone. Schedule phases 4–5 immediately after the migration merges, subject to separate destructive-operation authorization. No second implementation PR.

**Source:** [Game Repo Slimming & DVC Migration Plan v2 (Agent Handoff)](https://docs.google.com/document/d/1MKEc9hkkty_HKuxxFdxRgTguSHZXxXJA0EsLyZBUUxI/edit?tab=t.0#heading=h.jqvxb0yc6ziv), with user override: uv instead of pip. [Implementation plan](../plans/2026-12-12-orion-dvc-asset-migration.md). Revised following [design review](https://github.com/cwchanap/orion/pull/66#pullrequestreview-6315087711).

## 1. Baseline and scope

Inspected main `e608f7954d9ada5c0847b8779d544ebbae8a9d25`: Flutter/Flame, 816 tracked blobs, no current DVC/LFS configuration. The reviewer's full local clone (63 remote branches) reports **186.9 MiB packed .git**, with compressed runtime assets 51.2 MiB in HEAD / 64.0 MiB history-only, docs binaries 25.8 / 38.2 MiB, other 1.4 / 4.2 MiB. Reviewer reports no historical .gitattributes/.lfsconfig changes. These are useful measured review inputs, not independently reproduced here. Recheck final refs, pack size and LFS inventory at execution; no repeated deep audit if the existing results are current and supplied. GitHub's 162,445 KB metadata is not the clone baseline. The review estimates ~15 MiB after rewrite; report actual sizes, not a guaranteed target. Untracking alone does not remove historical blobs.

Goal: preserve every runtime byte, packaging path and existing CI gate; Git tracks source/config/metadata, DVC tracks heavy runtime binary assets. Pre-DVC commits need not build after the rewrite; recover them via the immutable backup. Keep post-DVC remote asset history. No asset generation, packaging-path changes, gameplay changes, runtime fetching, R2 deployment, custom cache services or remote GC.

## 2. Asset boundary

Uncompressed current Git tree bytes (different from the review's compressed sizes):

| Target | Files | Bytes | DVC targets |
|---|---:|---:|---:|
| assets/images/characters/{akane,elena,haruto,hikari,jin,kaito,mio,ren,rin,sayo,shiori,tetsuo}/ | 36 PNG | 26,418,728 | 12 dirs |
| assets/images/reactor_rim_ui/ | 22 PNG | 18,604,111 | 1 dir |
| assets/images/orion_{boss_sheet,path_tiles,sprite_sheet,tower_variety_sheet}.png | 4 PNG | 4,979,831 | 4 files |
| assets/audio/*.wav | 30 WAV | 4,570,518 | 30 explicit tracked files |
| **Total** | **92** | **54,573,188 (~52 MiB)** | **47** |

Character folders contain exactly portrait.png, face.png, chibi.png (contract test); Flutter bundles each whole folder. All directory pointers must be siblings, never inside bundled folders. Do not track assets/, images/, characters/, audio/ or fonts/ wholesale. Keep characters/provenance.json, audio README/provenance, production/test fonts and OFL licenses, native icons/launch assets, all textual metadata and pubspec.yaml unchanged. Keep private raw audio sources, generated .dart_tool/, build/, coverage/ and verification-output/ out of both Git and DVC. Restore released WAVs, don't regenerate them.

**Evidence:** 221 validation PNG/JPEG (26.8 MiB uncompressed) and two small MP4s currently tracked. Use existing ignore policy: `git ls-files -ci --exclude-standard -- docs/superpowers/validation/`, constrained to generated captures. Reviewer found 178 candidates (28 HPA-925, 150 HPA-926, 17.4 MiB compressed). Preserve retained/ and explicit exceptions, text records and other still-required evidence; archive policy-excluded captures externally, preserving original paths and durable references if linked from docs. Include cleanup in this PR, not a separate evidence PR. Recheck candidate list and approve one grouped classification with historical strip paths (as required by shared plan), not per-file approval. Include renamed/deleted binary paths in history strip list, protect retained paths and shared OIDs. No blanket removal of docs/assets or native trees.

## 3. Storage and worktree bootstrap

Default remote gdrive_storage points to supplied dedicated Personal Drive folder. Developer OAuth Desktop uploads; dedicated Viewer service account for CI/Dependabot downloads. `core.autostage=true`, `cache.type=copy`, `gdrive_acknowledge_abuse=true`, jobs=4. Auth overrides only with --local; never commit .dvc/config.local or credentials. No remote GC. Pin tested dvc and dvc-gdrive in requirements-dvc.txt; Python 3.12, same pins on dev/CI. Actual folder/versions selected and tested during implementation, not fake values.

**Per-machine tool and per-project shared cache:** install once per machine (including agent host) with:
```sh
uv tool install --python 3.12 --with-requirements requirements-dvc.txt dvc
```
Verify dvc version and both pinned packages; rerun this when requirements change. Ensure uv tool bin on PATH. No per-worktree venv. On each new clone/worktree (after pointers exist):
```sh
mkdir -p "$HOME/.cache/dvc/orion"
dvc cache dir --local "$HOME/.cache/dvc/orion"
dvc checkout
```
This gives all worktrees under the same OS user a reusable, machine-local Orion cache; no absolute machine path in Git. Prefer per-project --local over --global, which changes other DVC repos too ([DVC cache dir](https://dvc.org/doc/command-reference/cache/dir)). On a cache miss, configure trusted developer OAuth locally and pull -j 4, then other worktrees use offline checkout. No automatic copying of credential-bearing config via .worktreeinclude; cache path bootstrap alone suffices offline. If trusted developer needs remote access in a new worktree, reuse local OAuth setup explicitly; do not give CI or untrusted worktrees write credentials. Never run checkout/pull over pending asset edits; inspect status first. No workspace-only GC against the shared dev cache (could remove another worktree's objects, including unpublished assets); CI's isolated .dvc/cache is unaffected. Document concise bootstrap in CLAUDE.md, with README reference; AGENTS.md is its symlink (mode 120000), preserve it. Restore before Flutter commands and pre-commit analyze. On edit, dvc add then push before publishing pointers.

CI can use the same uv tool install in its ephemeral runner (add uv tool bin to GITHUB_PATH and current shell PATH); no standalone pip or extra dependency file. Pin setup-uv and other actions as existing project does. Keep .dvc/cache workspace-local in CI, not the dev shared path.

Future R2 cutover (documentation only): complete non-shallow fetch of all retained commits' DVC objects, push all to R2, validate multiple versions including an intermediate commit from fresh cache, then switch default; historical config uses local R2 override. No current R2 configuration.

## 4. CI cache-first restoration

One local composite action `.github/actions/restore-dvc-assets/action.yml`, called after checkout and before asset consumers in all six jobs:

| Workflow | Jobs |
|---|---|
| ci.yml | build_lint (web build), unit_test (Flutter packages/decodes real assets), audio-contract (Python WAV hash/header checks), integration-test (Android) |
| build-android.yml | build-android |
| build-ios.yml | build-ios |

Retain job IDs, Flutter/Java versions, build/test commands, coverage/OIDC, schedules and main/PR/manual triggers. Full Flutter tests and Python audio tests require assets; no artificial code-only split. Keep standalone formatting inside current job. No unrelated workflow upgrades.

Use the shared plan's simple cache-first sequence:
1. Setup uv; install pins. actions/cache/restore with path .dvc/cache, key `dvc-cache-v1-${{ runner.os }}-${{ runner.arch }}-${{ hashFiles('**/*.dvc', '.dvc/config') }}`, same OS/arch prefix.
2. With no Drive credentials/config in environment, run dvc checkout AND parse dvc status --json for exactly {}; record success/failure. If unsuccessful, only fallback step receives GDRIVE_CREDENTIALS_DATA, configures --local service account and dvc pull -j 4. Fail on absent secret or unsuccessful restoration. Verify clean status again; remove auth override/temporary key if used.
3. On non-exact hit, local-only dvc gc -w -f on isolated runner and actions/cache/save immediately, before downstream builds/tests. Same-key parallel save collision is harmless if the winner saved a valid cache. If exact cache incomplete, report stale immutable key, invalidate it via standard controls before warm proof. Main runs seed reusable caches; cancel stale non-default runs only. No custom cleanup workflow or artifacts fan-out.

These steps intentionally preserve the shared plan's separate restore/save, status check, bounded cache and no-secret warm proof. They are small and keep repeated failures from wasting Drive transfers. No new cache framework.

**Dependabot:** change only github-actions entry in .github/dependabot.yml to `directories: ["/", "/.github/actions/*"]` (preserve groups, schedule, pub entry). Provision GDRIVE_CREDENTIALS_DATA in both Actions and Dependabot secret stores, using Viewer-only account scoped to the project folder ([GitHub behavior](https://docs.github.com/en/code-security/reference/supply-chain-security/troubleshoot-dependabot/dependabot-on-actions)). Verify cold Dependabot eligibility and workflow secret wiring. Fork PRs can use warm cache but cold miss without secret must fail clearly; no pull_request_target or write token. Only cache already-public assets.

## 5. Acceptance and shrink operation

Reuse existing character/scene/audio tests and remove obsolete HPA-385/HPA-168 audio-pack skip gates (required runtime WAVs must not skip; private-source skips remain). No new duplicate asset test harness. Capture pre-migration SHA-256 once and compare fresh restored bytes to that manifest; keep it externally for post-rewrite checks. One short MCP web gameplay/screenshot and real BGM/SFX playback smoke, not pixel-by-pixel diff or bespoke instrumentation. All six CI jobs cold then warm; one representative incremental proof and one disposable two-revision restore (shared plan requirements). New worktree offline acceptance. Record basic cache/disk/Drive metrics from logs and console, no monitoring system.

Reserve post-merge rewrite window before merge. Keep explicit approval for grouped path classification, separate rewrite authorization and two verified external recovery points, as requested by shared plan. Use identical main tree OID before/after rewrite to prove retained file content (stronger and simpler than comparing paths individually); also assert unwanted historical OIDs unreachable across all retained refs, since main-tree identity alone cannot detect old history. Prune approved obsolete branches rather than rewrite all 63 unnecessarily, reconcile active branches to DVC first, retain/rewrite required tags/heads with explicit leases. Freeze writes through verification; rollback scoped refs to Recovery Point 2 if verification fails. No force push until authorized. Measure fresh-clone size separately from GitHub server retention.
