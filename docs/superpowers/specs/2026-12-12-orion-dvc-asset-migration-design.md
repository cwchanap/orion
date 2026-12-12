# Orion — DVC asset migration design

**Status:** Draft, design only. Implement phases 0–3 in this same PR; do not merge a documentation-only PR. History rewriting is a separately authorized post-merge operation, not a second implementation PR.

**Source:** [Game Repo Slimming & DVC Migration Plan v2 (Agent Handoff)](https://docs.google.com/document/d/1MKEc9hkkty_HKuxxFdxRgTguSHZXxXJA0EsLyZBUUxI/edit?tab=t.0#heading=h.jqvxb0yc6ziv). Orion-specific adaptation: install Python tooling using uv, not standalone pip. [Implementation plan](../plans/2026-12-12-orion-dvc-asset-migration.md).

**Baseline inspected:** main `e608f7954d9ada5c0847b8779d544ebbae8a9d25` via GitHub repository/tree and source files. GitHub repository metadata reports 162,445 KB, not a measured fresh clone or .git size. 816 tracked blobs in the returned tree; it was not truncated. Local git clone was unavailable (DNS/network), so historic blob/ref/LFS inventories, exact clone size, backup recovery and DVC credentials have **not** been verified. Two open Dependabot PRs (#34 Actions, #36 pub) and numerous historical topic branches were visible; re-inventory all refs/PRs at execution (the API branch list was paginated). No current .dvc, .gitattributes or .lfsconfig in the inspected tree; that does not establish absence of historical LFS.

## 1. Goals and boundaries

Keep Last Hearth's Flutter/Flame gameplay, package paths, Flutter SDK, build outputs, coverage and existing tests unchanged. Move existing heavy runtime assets to Google Drive-backed DVC; retain exact byte identity and native platform packaging. Code and metadata remain Git; post-migration versions reproducible by Git + DVC, older versions recoverable through immutable external backup only. Keep the current asset pipeline; no new image/audio generation, changes to pubspec asset paths, archive/atlas conversion, runtime fetching, build system refactor, or cloud runtime service. No R2 implementation or remote GC. No destructive operation in this PR.

## 2. Proposed path classification (current main)

Sizes are uncompressed Git tree blob bytes, not unique DVC objects or pack sizes.

| Target | Files | Bytes | Decision |
|---|---:|---:|---|
| assets/images/characters/{akane,elena,haruto,hikari,jin,kaito,mio,ren,rin,sayo,shiori,tetsuo}/ | 36 PNG | 26,418,728 | 12 directory DVC targets, each exactly portrait.png, face.png, chibi.png |
| assets/images/reactor_rim_ui/ | 22 PNG | 18,604,111 | One binary-only directory DVC target (stages, results, backdrops, crests, boards) |
| assets/images/orion_{boss_sheet,path_tiles,sprite_sheet,tower_variety_sheet}.png | 4 PNG | 4,979,831 | Four explicit file targets |
| assets/audio/*.wav | 30 WAV | 4,570,518 | Explicit tracked WAV files, not whole audio directory |
| **Runtime DVC total** | **92** | **54,573,188 (~52.0 MiB)** | 47 pointer targets before any later changes |

Do not DVC-add assets/, assets/images/, assets/images/characters/, assets/audio/ or assets/fonts/ wholesale: characters/provenance.json, audio/README.md, audio/music_provenance.json, audio/sfx_provenance.json, OFL license text and font binaries remain Git. The two production TTFs (~122 KB total) plus test/support/fonts/cjk_metrics.ttf (56,844 B), native Android/iOS/macOS/web/Windows icons and launch assets remain Git; native scaffolding, .xcassets Contents.json, generated Dart localization and lockfiles remain Git. Retaining small platform/fonts is intentional; no native-specific migration. Preserve docs/superpowers/specs/assets SVG and all text evidence. Keep private source takes assets/audio/sources/ and music_sources/, generated .dart_tool/, build/, coverage/, verification-output/ and raw work files excluded from both Git and DVC. Do not regenerate audio to restore it.

Flutter bundles each declared per-character directory whole, and character_art_contract_test.dart requires exactly its three PNGs. DVC pointers for character directories must be siblings (under characters/), not inside character folders; reactor_rim_ui.dvc is a sibling of reactor_rim_ui, not inside declared stages/results/etc. Audio is explicitly listed in pubspec.yaml, so file pointers do not enter the runtime bundle. Validate no .dvc, .gitignore, provenance or license changes to the packaged asset set beyond its existing declared licenses. A new character is a separate binary-only dir target; new audio follows explicit file tracking. Preserve current path references in lib/, tests, scripts and pubspec.yaml.

### Evidence and historical bloat

Main also contains 221 validation PNG/JPEG files (28,097,960 bytes) and two small MP4s (67,591 bytes). These are not runtime assets. Current .gitignore specifically permits selected evidence (retained/ and explicit exceptions); some older tracked captures predate that policy. Keep explicitly retained and still-required referenced evidence in Git; archive other generated captures externally (immutable backup and, where still referenced, a durable archive plus update the documentation link/index with provenance). Do not DVC-track verification output or delete referenced evidence blindly. Phase 0 produces exact approved current keep/remove lists, including retained exceptions, all historical renamed/deleted assets/build output paths and unwanted blob OIDs. Use exact binary file paths and approved binary-only directory prefixes; never blanket-strip assets/, docs/, native directories, or pointer/metadata files. Compare historical same-path text and aliases/duplicate OIDs before approving strip lists. Any historical binary intentionally retained or shared with a retained path is excluded from the unwanted OID list. Measure retained-evidence impact; no promise of a specific percentage reduction.

## 3. Storage and tooling

- Default DVC remote: gdrive_storage (dedicated project folder, gdrive://<folder-id>); Personal Google Drive developer OAuth desktop app for writes, Viewer service account for CI reads. Use the actual supplied folder ID, do not commit placeholders to functional config. Set gdrive_acknowledge_abuse=true, jobs=4, core.autostage=true, cache.type=copy. Keep .dvc/config and pointers in Git; .dvc/cache, .dvc/config.local and .dvc-venv/ ignored. All credential-specific config via --local; no secrets or raw source takes in Git, CI cache or logs.
- Pin tested dvc and dvc-gdrive versions in requirements-dvc.txt (select compatible versions during implementation; no untested invented version pins). Use Python 3.12 and the same dependency file locally and on Ubuntu/macOS CI. Use pinned setup-uv action and an isolated uv-created venv. Install via `uv pip install --python .dvc-venv/bin/python -r requirements-dvc.txt` (uv's installer, not pip); add venv bin to GITHUB_PATH, use explicit venv executable in current step. No separate Python dependency system or pip upgrade. Resolve/test pins on both runners; use SHA-pinned actions consistent with existing workflows.
- Developer flow: inspect `dvc status` before restoration; clean clone: install tools, configure local OAuth, `dvc pull -j 4` then Flutter. Existing dirty worktree: never overwrite pending asset edits; no forced checkout. Edit/add target then `dvc add <target>`, verify its metadata and provenance, `dvc push -j 4` before publishing pointer commits. Local GC only on an isolated cache/workspace when safe. All post-migration remote objects retained; no cloud GC.
- Future R2: document full non-shallow all-commits fetch from Drive, push to R2, compare remote completeness and restore multiple including intermediate revisions, local remote override for historical commits, then switch default. Not part of implementation.

## 4. CI — shared cache-first restoration

Three existing workflows, six asset-consuming jobs. Add one local composite action (.github/actions/restore-dvc-assets/action.yml) invoked after checkout, before any asset-dependent command. Retain job IDs, Flutter/Java versions, schedules, manual triggers, build commands, Codecov coverage/OIDC and emulator setup. Main push and PR triggers already exist. Change cancel-in-progress to cancel non-default refs only (main must finish seeding). Do not upgrade unrelated dependencies.

| Existing workflow / job | Why assets are required |
|---|---|
| ci.yml / build_lint | flutter build web --release; analyzer may validate pubspec assets; format is code-only |
| ci.yml / unit_test | flutter test --coverage packages assets; scene/character/audio contracts decode actual bytes and real_fonts.dart loads fonts |
| ci.yml / audio-contract | Python unittest discovery reads WAVs, verifies hashes/headers and provenance; private source-dependent skips remain intentional |
| ci.yml / integration-test | Android emulator Flutter integration suite needs packaged assets |
| build-android.yml / build-android | debug APK |
| build-ios.yml / build-ios | debug no-codesign iOS build, macOS cache |

There are six invocations (four in CI, one each in Android/iOS). Do not pretend full Flutter tests are code-only or relax checks; run formatting before restoration where feasible. Keep combined Build & lint job to preserve existing checks; run analyze after restoration unless a clean assetless proof shows safe otherwise. Future genuinely code-only jobs must not use DVC; no artificial test split now.

Composite flow (Linux/macOS bash; cache only .dvc/cache):
1. Install pinned dependencies with uv. Restore via actions/cache/restore (same pinned release as save). Key `dvc-cache-v1-${{ runner.os }}-${{ runner.arch }}-${{ hashFiles('**/*.dvc', '.dvc/config') }}` with matching OS/arch prefix. Fail if metadata missing; never key on commit. Separate OS/arch for archive compatibility; Ubuntu 22.04 and latest may share Linux/x64 cache where cache version matches. Do not cache venv/credentials.
2. In a credential-free step run `dvc checkout` AND parse `dvc status --json` as exactly an empty object. Record restored=true/false and timings. Errors/missing data are not a clean result. Warm restore must work without credential input in that step or local auth config; no dvc pull/status --cloud.
3. Only if restore fails, require read-only GDRIVE_CREDENTIALS_DATA; configure gdrive_use_service_account using --local and invoke `dvc pull -j 4` with the secret scoped to fallback only. Fail clearly if unavailable or pull/status fails. Remove temporary auth config/key files as applicable; do not print credentials. Ensure DVC gdrive env auth actually works with pinned version in cold proof. Verify clean status again without credentials.
4. On any non-exact cache hit, run `dvc gc -w -f` (isolated runner, no --cloud) and immediately save cache before Flutter/Python build/test; save conflict from another successful job racing the same immutable key is benign, but other restore/pull failures are not. If an exact cache hit is incomplete, fallback may restore this run; report stale immutable key and invalidate it using normal GitHub cache controls before claiming warm acceptance. Avoid duplicate pulls via seeded main caches; concurrent initial misses are acceptable for ~52 MiB; measure first, no custom cache service, cleanup workflow or cross-job artifact fan-out.
5. Each job fails on incomplete restoration; do not silently skip required assets, fake success, use pull_request_target or expose a write token. Repo is public, and migrated content was already public; cache visibility is acceptable for this content only. Fork/Dependabot PRs lack ordinary repository Actions secrets: credential-free warm restoration may pass; on a miss fail with actionable message (trusted branch/re-run with properly provisioned read-only credentials). If Dependabot cold support is required, separately provision its read-only secret via supported GitHub controls; do not broaden privileges. Preserve existing Codecov fork guard.

## 5. Verification and operational gates

Phase 0 requires operator-supplied Drive folder, enabled API, local OAuth, Viewer account Actions secret and approval of path classification. Separate authorization for force-push/write freeze after PR merge; no human acceptance as DoD. Phase 3 requires all automated checks including clean clone checksum parity, cold/warm/incremental restore on both runner cache families, disposable two-revision restoration, existing CI, MCP web gameplay/visual/audio parity. Existing native workflows are regression coverage, not a second MCP platform requirement. Phase 4–5 require verified external backups, exact preserved-tree and OID checks, explicit per-ref leases and scoped rollback; write freeze stays until fresh-clone and exact rewritten-main cold/warm CI proofs pass. See implementation plan for commands and evidence. Publish metrics separately for local pack/clone size vs GitHub server reclamation (PR refs can retain old objects).
