# Orion — DVC asset migration design

**Status:** Draft. Implement phases 0–3 in this same PR; do not merge docs alone. Schedule phases 4–5 immediately after the migration merges, subject to separate destructive-operation authorization. No second implementation PR.

**Source:** [Game Repo Slimming & DVC Migration Plan v2 (Agent Handoff)](https://docs.google.com/document/d/1MKEc9hkkty_HKuxxFdxRgTguSHZXxXJA0EsLyZBUUxI/edit?tab=t.0#heading=h.jqvxb0yc6ziv), with user override: uv instead of pip. [Implementation plan](../plans/2026-12-12-orion-dvc-asset-migration.md). Revised following [round 1](https://github.com/cwchanap/orion/pull/66#pullrequestreview-6315087711) and [round 2](https://github.com/cwchanap/orion/pull/66#pullrequestreview-6315247536).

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

**Evidence:** Use existing ignore policy: `git ls-files -ci --exclude-standard -- docs/superpowers/validation/`, constrained to generated captures. Reviewer found 178 candidates (28 HPA-925, 150 HPA-926, 17.4 MiB compressed). Preserve retained/ and explicit exceptions, text records and the two small HPA-1174 MP4s (not ignored). Archive only confirmed candidates in one ZIP with original repository-relative paths and SHA-256 manifest, stored durably in a separate evidence location outside the DVC object store (e.g. operator's designated Drive evidence folder, not an expiring CI artifact). Verify a test extraction and access before git rm. Add a short archive banner immediately below the heading in `docs/superpowers/validation/2026-11-21-hpa-925-winter-art.md` and `2026-11-23-hpa-926-last-hearth-retheme.md` with actual archive URL/identifier, hash, and extraction instructions from repo root. Explicitly say removed relative image links are historical and resolve after extraction; leave individual links/narrative and remaining in-Git text references intact. Correct misleading present-tense claims that all captures are committed; do not rewrite 178 links or claim they work in a bare clone. Confirm any other referencing docs are covered by the same archive notice/link. Include cleanup in this PR, not a separate evidence PR. Recheck candidates and approve one grouped classification and historical strip list. Protect retained paths/shared OIDs; no blanket removal.

## 3. Storage and worktree bootstrap

Default remote gdrive_storage points to supplied dedicated Personal Drive folder. Developer OAuth Desktop uploads; dedicated Viewer service account for CI/Dependabot downloads. `core.autostage=true`, `cache.type=copy`, `gdrive_acknowledge_abuse=true`, jobs=4. Auth overrides only with --local; never commit .dvc/config.local or credentials. No remote GC. Pin tested dvc and dvc-gdrive in requirements-dvc.txt; Python 3.12, same pins on dev/CI. Actual folder/versions selected and tested during implementation, not fake values.

**Per-machine tool and per-project shared cache:** install once per machine (including agent host) with:
```sh
uv tool install --python 3.12 --with-requirements requirements-dvc.txt dvc
```
Verify dvc version and both pinned packages; when requirements change, rerun with `--reinstall` (`uv tool install --reinstall --python 3.12 --with-requirements requirements-dvc.txt dvc`) — a plain rerun can keep the existing tool environment unchanged because the `dvc` argument itself is unpinned. Ensure uv tool bin on PATH. No per-worktree venv. On the initial clone, install hooks using `scripts/install-git-hooks.sh`, configure the cache and seed it using developer OAuth. Manual recovery/bootstrap commands:
```sh
mkdir -p "$HOME/.cache/dvc/orion"
dvc cache dir --local "$HOME/.cache/dvc/orion"
dvc checkout
```
Use one reusable per-user Orion cache; no absolute path committed. Prefer --local over --global to avoid changing other projects. **Automatic worktree bootstrap:** reuse existing `core.hooksPath=.githooks`; add executable `.githooks/post-checkout` and include it in the installer. Run only on initial branch checkout (third arg 1, previous HEAD all zeros, as [Git documents for worktree add](https://git-scm.com/docs/githooks#_post_checkout)), when `.dvc/config` exists. Ordinary branch switches and file checkout are no-ops; a missing sentinel on a dirty existing worktree is not a safe restore trigger. If DVC and seeded shared cache exist, set local cache path and `dvc checkout` (no force, no remote). On missing tooling/cache or incomplete checkout, print actionable instructions and report failure; Git may already have created the worktree. No secret copy, remote pull, global config change or auto-install in hooks. Verify actual linked worktree restoration without manual setup. On first clone or cache miss, configure trusted OAuth locally and pull -j 4; on existing worktrees inspect status before restoring. No workspace-only GC on shared dev cache; CI isolated. Update CLAUDE.md only (AGENTS.md symlink), README reference, restore before Flutter/pre-commit, push assets before pointers.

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
1. Setup uv; install pins. actions/cache/restore with path .dvc/cache, key `dvc-cache-v1-${{ runner.os }}-${{ runner.arch }}-${{ hashFiles('**/*.dvc', '!.dvc/**', '.dvc/config') }}` (`!.dvc/**` keeps the populated `.dvc/cache/**` out of the hash), same OS/arch prefix.
2. Credential-free `dvc checkout` AND `dvc status --json` equal to {}; record success/failure (one small assertion). Only on failure, pass GDRIVE_CREDENTIALS_DATA directly in fallback env, set `gdrive_use_service_account` with --local, and `dvc pull -j 4` (require nonempty secret and successful exit). Backend supports JSON env directly; no key file, second redundant status parser or credential cleanup step on ephemeral runner. The subsequent asset contracts and parity proof verify restored payloads. Keep fallback secret scoped to that step to prove no-credential warm behavior.
3. On non-exact hit, local-only dvc gc -w -f on isolated runner and actions/cache/save immediately, before downstream builds/tests, reusing the restore step's evaluated key (`steps.dvc-cache.outputs.cache-primary-key`) rather than re-running hashFiles after the pull populated `.dvc/cache`. Same-key parallel save collision is harmless if the winner saved a valid cache. If exact cache incomplete, report stale immutable key, invalidate it via standard controls before warm proof. Main runs seed reusable caches; cancel stale non-default runs only. No custom cleanup workflow or artifacts fan-out.

These steps intentionally preserve the shared plan's separate restore/save, status check, bounded cache and no-secret warm proof. They are small and keep repeated failures from wasting Drive transfers. No new cache framework.

**Dependabot:** change only github-actions entry in .github/dependabot.yml to `directories: ["/", "/.github/actions/*"]` (preserve groups, schedule, pub entry). Provision GDRIVE_CREDENTIALS_DATA in both Actions and Dependabot secret stores, using Viewer-only account scoped to the project folder ([GitHub behavior](https://docs.github.com/en/code-security/reference/supply-chain-security/troubleshoot-dependabot/dependabot-on-actions)). Require an actual Dependabot-triggered cold run using migrated workflow/metadata (record actor, revision and fallback/save logs). Use on-demand Dependabot update or rebased existing bot PR; pre-merge if a genuine migrated bot ref is available, otherwise immediately after migration merge and before freeze/rewrite because normal bot updates target main. A manually dispatched user run or bot run on pre-migration code cannot satisfy this gate. Fork PRs can use warm cache but cold miss without secret must fail clearly; no pull_request_target or write token. Only cache already-public assets.

## 5. Acceptance and shrink operation

Reuse existing character/scene/audio tests and remove obsolete HPA-385/HPA-168 audio-pack skip gates (required runtime WAVs must not skip; private-source skips remain). No new duplicate asset test harness. Capture pre-migration SHA-256 once and compare fresh restored bytes to that manifest; keep it externally for post-rewrite checks. Use one real target for auth smoke, no dummy object. One brief MCP web deploy/wave interaction with before/after screenshot check and representative BGM/SFX playback (required user/shared-plan gate, not a full playthrough). All six CI jobs cold then warm; combine representative incremental and two-revision proof on one disposable scratch ref by reusing already-pushed real file-level asset blobs (no dummy binaries or new directory manifests; see plan). Automatic new worktree offline acceptance. Record only basic shared-plan pilot metrics from existing logs/console, no instrumentation or extra monitoring.

Reserve post-merge rewrite window before merge. Keep explicit approval for grouped path classification, separate rewrite authorization and two verified external recovery points as required by shared plan; reuse the same concise mirror/fsck/test-clone procedure. Phase 0 expects no LFS; confirm once with required checks and stop for shared-plan LFS procedure only if detected (no repeated conditional steps). Use identical main tree OID before/after rewrite to prove retained file content (stronger and simpler than comparing paths individually); also assert unwanted historical OIDs unreachable across all retained refs, since main-tree identity alone cannot detect old history. Prune approved obsolete branches rather than rewrite all 63 unnecessarily, reconcile active branches to DVC first, retain/rewrite required tags/heads with explicit leases. Freeze writes through verification; rollback scoped refs to Recovery Point 2 if verification fails. No force push until authorized. Measure fresh-clone size separately from GitHub server retention.
