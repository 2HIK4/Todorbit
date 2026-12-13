# Phase 3 safe repository and development environment cleanup receipt · 2026-12-13

Scope: inventory and safely remove obsolete worktrees, branches, build
artifacts and temporary files while preserving unfinished work, recovery
references and verification evidence. No release was published, no production
workflow was triggered, no Group 3 work was started, and no unrelated project
or shared system directory was touched.

Prior receipts were reused rather than re-investigated:
[WORKTREE_CLEANUP_2026_12_07](WORKTREE_CLEANUP_2026_12_07.md),
[STORAGE_CLEANUP_2026_11_04](STORAGE_CLEANUP_2026_11_04.md) and
[STORAGE_MAINTENANCE](STORAGE_MAINTENANCE.md).

## Storage accounting

Measured with the same junction-excluding recursive method before and after
(`.buildlog/android-sdk` and `windows/flutter/ephemeral/.plugin_symlinks` are
junctions; following them double-counts about 4 GB of external SDK content).

| Scope | Bytes | Files | Dirs |
| --- | ---: | ---: | ---: |
| Baseline | 79,391,880,679 | 46,940 | 22,033 |
| Final | 74,271,514,561 | 44,039 | 19,759 |
| **Reclaimed** | **5,120,366,118 (5.12 GB / 4.77 GiB)** | **2,901** | **2,274** |

Cumulative across Phases 1–3: about 49.4 GiB.

### What was removed

| Item | Bytes |
| --- | ---: |
| `build/` regenerable outputs (`app`, `test_cache`, `windows`, `jni`, `native_assets`, `flutter_*`, `url_launcher_android`, `unit_test_assets`, `reports`, `.last_build_id`, scratch files) — 14 entries | 3,997,402,672 |
| `.dart_tool` build cache (restored to 47,565 bytes via `flutter pub get`) | 1,123,606,120 |
| Root `__pycache__`, `final-round3-tests.log`, `round3-test.log` | 154,713 |
| `.buildlog/__pycache__`, `.git/objects/3b/tmp_obj_BYBt1q` | 9,156 |

### What was preserved

`build/release_verify` (108,880,296 bytes / 4 files),
`build/update-test-artifacts` (1,585,168,627 bytes / 230 files) and
`build/ui-ux-review` (6,246,063 bytes / 261 files) were all confirmed present
after the cleanup and are the only three remaining children of `build/`. The
whole `release/` tree (5.78 GB), `experiments/`, `windows/`, `android/`,
`docs/`, `lib/`, `test/` and the Android SDK junction targets were preserved
too. `.buildlog` measured 66.08 GB both before and after; that figure is the
whole directory, of which the 20 named evidence directories are a small part
and were never scheduled for deletion.

`build/reports` (137,341 bytes) was removed with the regenerable group. It was
untracked — `/build/` is gitignored and `git ls-files build/` returns 0 files —
and no script or document under `tools/` or `docs/` references that path. It is
therefore recorded as removed-regenerable rather than as proven-empty evidence.

`.buildlog/ui-audit` was **not** de-duplicated. `build*`, `packages*` and
`sandbox-core*` each exist in four variants, and SHA-256 over every file in
each set produced four distinct signatures per group. They are four different
iterations, not copies, so all twelve directories were kept.

## Worktrees: 10 → 5

Removed with `git worktree remove` (no `--force`), each after verifying no
uncommitted changes, no untracked files and a byte-exact archive of its
`.buildlog`:

| Worktree | `.buildlog` archived |
| --- | --- |
| `tdat-release-audit` | 12,212 bytes / 9 files |
| `tdat-release-automation` | 351,840 bytes / 68 files |
| `checklist-ux` | 4,168,424 bytes / 195 files |
| `layout-iconpicker-sidebar` | 4,115,451 bytes / 69 files |

Archive: `D:/AI_Projects/archived_buildlogs/phase3-cleanup-20261212/`
(8,691,508 bytes / 346 files, 5 directories).

Both TDAT branches were re-verified as ancestors of Experimental before
removal, and PR #65 is merged at `172c600`. `git worktree prune --dry-run` is
empty and `.git/worktrees` holds no stale administrative entries.

### `experimental-baseline` released in the closure pass

`C:/Users/User/.codex/worktrees/experimental-baseline/life_manager` was the
last thing holding `feature/todorbit-beta27-refinement`, which blocked
restoring the primary checkout to Experimental. Every lifecycle gate was
checked before release:

- clean: `git status --porcelain --untracked-files=all` returned 0 lines and
  there was no stash
- inactive: no lock file anywhere referenced the path, and no process command
  line contained it
- recoverable: `unique=0` against Experimental and Stable, and
  `merge-base --is-ancestor` confirmed its head `39c0097` is an ancestor of
  `origin/feature/todorbit-beta27-refinement`, so no commit became unreachable
- no unarchived evidence: its `.buildlog` held 509,221,761 bytes across 3,676
  files (including `tdat`, `windows-candidate-smart-import-49001153693`,
  `codex-tdat-correction-3f55607` and `codex-tdat-review-8507cbd-*`), none of
  which existed in any prior archive. It was copied to
  `D:/AI_Projects/archived_buildlogs/phase3-cleanup-20261213/experimental-baseline-buildlog/`
  and verified with a robocopy comparison pass: 3,676 files and 509,221,761
  bytes matched, Mismatch 0, FAILED 0.

Only after all gates passed was the worktree removed — again without
`--force`. That freed `feature/todorbit-beta27-refinement`, and the primary
checkout was switched onto it. The branch still pointed at `39c0097`, seven
commits behind, and two of those seven touched files this task had modified
(`tools/dev/dev.ps1`, `tools/dev/test_release_worktree.py`), so switching
first would have been refused or would have clobbered the work. Instead the
branch pointer was fast-forwarded to `origin/feature/todorbit-beta27-refinement`
at `172c600` — verified beforehand as a pure fast-forward whose old tip stays
reachable from origin — after which the switch changed no files at all. The
primary checkout now sits on `feature/todorbit-beta27-refinement`, up to date
with origin, with all five modified files carried over intact.

Retained: `linux-support`, `tdat-showcase-studio`,
`todorbit-desktop-responsive-layout-fix-problem-t` (Group 3 / motion work),
`video-production-toolkit`, and the primary checkout.

Also removed 26 stale directories from `C:/Users/User/.codex/worktrees`; each
held only a 0-byte `.codex-worktree-name` marker or nothing at all.

**Not removed:** two empty directory shells remain locked by live Codex and
ChatGPT processes — `C:/Users/User/.codex/worktrees/checklist-ux` and
`D:/AI_Projects/life_manager.worktrees/todorbit-layout-iconpicker-sidebar`.
Releasing them would mean interrupting another process, which is outside the
authorized scope.

## Branches

Local: **17 → 13**. Deleted with safe-mode `git branch -d` only (never `-D`):
`codex/tdat-release-automation`, `codex/checklist-ux`,
`codex/layout-iconpicker-sidebar`, `codex/tdat-release-audit`.

`codex/tdat-release-audit` initially refused to delete because `git branch -d`
compares against the stale primary HEAD rather than Experimental. Instead of
forcing it, the primary checkout was first fast-forwarded from `85272fb` to
`172c600` (matching Experimental exactly), after which the branch deleted
cleanly. The original tip `85272fb` remains an ancestor of Experimental, so
nothing became unreachable.

Remote: `git ls-remote --heads` showed GitHub already holds only **3** branches
(`main`, `feature/todorbit-beta27-refinement`, `codex/linux-support`). The four
branches scheduled for deletion had already been auto-removed on merge, and
`git fetch --prune` cleared the four stale local tracking refs. Tag `v1.0.21`
was missing locally and has been fetched (tags 45 → 46). Stable
(`957fcb6`) and Experimental (`172c600`) are untouched.

Preserved: all six `recovery/*` branches, `codex/linux-support`
(15 unique commits), `codex/tdat-showcase-studio` (9),
`codex/todorbit-ux-motion-pilot` (4), `codex/video-production-toolkit` (2).

## TDAT improvements

Two small, targeted changes; neither adds a destructive capability
(`CleanupAction` remains `Preserve`, `CleanupAllowed` remains `false`).

### 1. Flag integrated worktrees — `tools/dev/modules/Worktree.psm1`

`Get-ConservativeWorktreePlan` previously reported every checkout as
`Preserve` with no signal distinguishing live work from work already merged
elsewhere — the exact gap that allowed ten worktrees to accumulate. It now
resolves the Experimental and Stable baselines (remote ref with local
fallback), computes ancestry and unique-commit counts, and reports
`Integration`, `UniqueCommits` and `ObsoleteCandidate`. The check runs after
lock discovery so an in-use checkout is never reported as a removal candidate.
`tools/dev/dev.ps1` renders the flag in `dev worktree plan`.

### 2. Bring receipt pruning in line with the storage policy — `tools/dev/modules/Session.psm1`

`Invoke-SafeCleanup -Targets verify-logs` deleted **any** directory under
`.buildlog/verify` older than 24 hours. `Assert-SafePath` only proves the path
is inside the repository, so a dry run was scheduled to delete 18 curated
evidence directories, including `rc-ca57dcb` (a release candidate),
`stage2-ui` (5.22 GB AVD), `permanent-ui-quality` (4.01 GB AVD),
`final-platform-acceptance`, `smart-sync-beta8/9/10`, `stage21-release` and
`ui-quality-beta12`.

The naming pattern alone turned out to be insufficient once checked against
[STORAGE_MAINTENANCE](STORAGE_MAINTENANCE.md), which requires receipts to be
retained with the task ledger (line 14), keeps evidence for unresolved defects
until the investigation completes (line 16), and states that thirty days is a
review interval and *never an automatic deletion deadline* (line 26). The
undocumented 24-hour rule satisfied none of that. Four safeguards now apply:

1. only generated receipt directories `^\d{8}-\d{6}-\d{4}$` are eligible;
2. the age floor is the policy's **30-day review interval**, not 24 hours;
3. a receipt is never offered unless it is provably passing — `result.json`
   `status`, or for the older schema any non-zero per-step `exitCode`, marks it
   as unresolved-defect evidence and it is kept;
4. dry run remains the default and `-Force` is still required to delete
   anything, so age never acts as an automatic deadline by itself.

Every directory is classified exactly once, so the buckets always reconcile to
the directory total.

#### Receipt classification reconciliation

Measured against the live repository (`dev cleanup --dry-run -Json`):

| Bucket | Count | Why |
| --- | ---: | --- |
| Scheduled for pruning | 48 | receipt-shaped, older than 30 days, provably passing |
| `PreservedEvidence` | 20 | named directories — never eligible at any age |
| `PreservedUnresolved` | 97 | failing or not provably passing — unresolved-defect evidence |
| `PendingReview` | 29 | passing but still inside the 30-day review interval |
| **Total** | **194** | equals `Get-ChildItem .buildlog/verify -Directory` |

The earlier figures of 194 total, 174 scheduled and 19 preserved did not add
up: 174 + 19 = 193, because `bounded-logs` is a named directory younger than
the threshold and therefore appeared in neither set. The four-way
classification above accounts for all 194 directories with no remainder.

## Verification

| Check | Result |
| --- | --- |
| `tools/dev/test_release_worktree.py` (29 tests) | PASS |
| `tools/dev/test_toolkit_self.ps1` (23 tests) | PASS |
| New worktree-integration test against original module | FAIL (negative control) |
| New evidence-preservation test against original module | PASS → FAIL (negative control) |
| `dev worktree plan` and `-Json` against the live repository | PASS |
| `dev cleanup --dry-run -Json`: 48 scheduled, all receipt-shaped and passing, 0 errors, 4 buckets reconcile to 194 | PASS |
| Receipt-preservation test against original module (24 h rule) | FAIL (negative control) |
| Primary checkout restored to Experimental with TDAT diff intact | PASS |
| `git diff --check` | PASS |
| `git fsck` | clean (dangling objects only) |
| `git worktree prune --dry-run` | empty |

The `.dart_tool` removal initially failed two self-test checks (Doctor
toolchain resolution and Smart Import fixture generation, which need
`package_config.json`). `flutter pub get` restored resolution and all checks
passed; the remaining 1.12 GB was build cache that regenerates on the next
build.

## Unrelated content found and archived

The primary checkout's `README.md` had an uncommitted modification replacing
the entire Todorbit README with a foreign "TaskFlow" Python README, alongside
untracked `scheduler.py`, `storage.py` and `test_scheduler.py` (2026-12-11).
With owner approval these were archived to
`D:/AI_Projects/archived_buildlogs/phase3-cleanup-20261212/unrelated-taskflow/`
with a SHA-256 manifest, `README.md` was restored from HEAD, and the three
Python files were removed. Compiled `__pycache__/*.cpython-314.pyc` was
deleted as generated output.

### `Skills.zip`

`.agents/skills/Skills.zip` (113,745 bytes, 2026-12-08) was inspected without
executing anything from it: entries were enumerated and extracted to a
temporary directory outside the repository purely for hash comparison. It
contains the same four skills as the canonical `.agents/skills/` —
`todorbit-app-automation`, `todorbit-engineering-quality`,
`todorbit-regression` and `ultimate-ui-ux` — with identical file sets (1, 5, 1
and 13 files) and no file present in one and absent from the other.

It is an older snapshot rather than a duplicate of current content: its files
are dated 2026-12-07 while the canonical copies were updated 2026-12-12, and
five files differ in hash. It is therefore redundant as a source of truth but
not byte-identical, so it was archived rather than discarded, with the
original SHA-256 verified against the copy before the untracked original was
removed:

- archive: `D:/AI_Projects/archived_buildlogs/phase3-cleanup-20261213/unrelated-skills/Skills.zip`
- SHA-256: `2E266630FFDE14923496588758691B2DD50BEF07B76C486298AE3911BA2A6B76`
- size: 113,745 bytes, matching before and after the copy

## Open items for the owner

1. The two empty locked shells listed above remain until their owning
   processes exit. They were deliberately left alone.
