# Repository storage cleanup receipt — 2026-11-04

Completed on `maintenance/storage-cleanup`, starting from clean `13e2734`.
Application source/tag remains `a69dd63`, Todorbit `1.0.19-beta.9+32`.
No feature, dependency, version, public release/tag, user database or backup was
changed. No push or external cleanup was performed. This is maintenance evidence,
not fresh application/platform acceptance.

## Storage outcome

| Scope | Before GB | After GB |
| --- | ---: | ---: |
| Entire repository | 90.63 | 62.62 |
| `.buildlog` | 63.45 | 56.83 |
| `build` | 14.95 | 2.94 |
| `.dart_tool` | 8.51 | 0.01 |
| `release` | 2.77 | 2.77 |
| `windows` | 0.55 | 0.00 |
| `experiments` | 0.34 | 0.00 |

GB is decimal; total changed from 84.41 to 58.32 GiB.
The complete inventories exclude reparse traversal and their own actively written
list-only log. After measurements include the new local maintenance evidence;
final documentation/commit add only small metadata beyond this snapshot.

**28.06 GB (26.13 GiB),
24,663 files removed**, all within 57 individually reviewed targets.
Net measured repository reduction is 28.01 GB
(30.9%). D volume free space increased
28.06 GB between deletion snapshots; unrelated
host activity and allocation mean this is not an isolated physical-space benchmark.
Logical sizes can overstate allocated space for retained sparse emulator disks.

Before: 61,389 files/28,973 directories.
After: 36,747 files/9,831 directories.
No complete before size was claimed from the two stopped custom inventory attempts.

## Largest original consumers

Top level: `.buildlog` 63.45 GB, `build` 14.95 GB,
`.dart_tool` 8.51 GB, `release`
2.77 GB. The largest nested groups were:

| Directory/group | Before GB |
| --- | ---: |
| `.buildlog/android-emulator` | 11.17 |
| `.buildlog/android-beta2` | 10.77 |
| `.dart_tool/flutter_build` | 8.28 |
| `build/app` | 8.08 |
| `.buildlog/verify` | 6.71 |
| `.buildlog/android-production-emulator` | 4.01 |
| `.buildlog/android-gradle-home` | 3.77 |
| `.buildlog/smart-sync` | 3.65 |
| `.buildlog/android-sdk` | 3.40 |
| `.buildlog/sync-button-release` | 2.85 |
| `.buildlog/ui-audit` | 2.48 |
| `release` | 2.10 |
| `build` | 2.06 |
| `build/test_cache` | 1.95 |

## Category A — removed

| Reproducible artifact type | Removed GB |
| --- | ---: |
| Main Flutter compilation/hook caches | 8.50 |
| Main Android/Windows/test/plugin build intermediates | 9.95 |
| Generated native/launcher/Windows engine outputs | 0.90 |
| Obsolete root kernel files (19 files) | 2.06 |
| Gradle artifact transforms (downloaded dependencies retained) | 2.37 |
| Abandoned API-30 SDK package-manager staging | 1.08 |
| Redundant NDK installer ZIP (installed r28c retained) | 0.75 |
| Completed clean worktree compiler outputs | 2.02 |
| Stopped Flutter compiler scratch | 0.44 |

The complete path/byte/reason list is local ignored
`.buildlog/storage-cleanup-20261104/deleted-reconciled.csv`; `plan.json` records
the 38 main-checkout and 19 `.buildlog` targets. Original and final complete
manifests, command receipts and per-file native deletion receipts are alongside it.
Final manifest reconciliation also accounts for the first partial batch before
the deletion implementation changed.

No directory was assumed disposable because Git ignored it. Current final app
outputs, private Play AABs and profiles were excluded from compiler cleanup.
The redundant NDK ZIP's version metadata matched the retained installed
28.2.13676358/r28c exactly; installed clang existed and its size matched the archive.
No D system image was installed from the abandoned API-30 package staging;
existing configured guests use separate retained images. No installer/compiler
process was active against these targets.

## Category B — preserved and verified

- Source, Git history/metadata/worktree registration, guidance/skills, manifests,
  lockfile, source fixtures/goldens, CI, installer, updater and packaging scripts.
- Signing/OAuth configuration, keys and recovery material; all seven selected
  sensitive files retain their baseline SHA-256. No secret values were printed.
- All 269 selected database/backup/signing/final-private-AAB/beta-8/9-archive files
  retain their baseline paths, sizes and UTC modification times. No SQLite file
  was opened or migrated for validation. Virtual disks were never deletion targets.
- Complete beta 8/9 offline public package sets and their hashes/receipts,
  historical `release/` packages, private Play bundles, failure logs, screenshots,
  source patches and `.buildlog/smart-sync/retained-temp/` failure evidence.
  Prior package SHA-256/publication evidence was reused, not redownloaded/rehashed.
- Installed SDK/JDK/NDK resources, Gradle `modules-2`/wrapper caches and global
  Flutter/Pub/NuGet/Android caches. The apparently matching external C NDK lacks
  `source.properties`, so it was not accepted as a replacement for the usable D NDK.
- The dirty `.buildlog/android-windows-checkout` in full: its six tracked changes
  and two untracked source files remain. The clean published Sync-button worktree
  keeps its source and final artifacts; only compiler output was removed.
- Running owner Todorbit/widget installations on C and IDE/ADB services. Only
  explicitly identified task-owned inventory/hash/helper processes were stopped.
- Four `windows/flutter/ephemeral/.plugin_symlinks/` junctions, plus their two
  nonempty parents. These were the only retained entries encountered in deletion;
  no access/permission failure was forced or bypassed. External link targets
  were not traversed or modified.

## Category C — deliberately retained / further review

These are not personal accounts according to their task ledgers, but are retained
for synthetic state, failure diagnostics and reproduction. Deleting them requires
guest-specific review of unresolved cases and whether configuration, data and
available system-image archives suffice; folder age or size is insufficient.

| Environment | GB | Reason to keep |
| --- | ---: | --- |
| `.buildlog/android-emulator/avd` | 11.17 | Synthetic task/widget/reminder state and stopped updater guest with unresolved service startup failure. |
| `.buildlog/android-beta2/controlled-avd` | 8.67 | Historical 16 KiB guest failures and exact platform reproduction context. |
| `.buildlog/verify/stage2-ui/avd` | 0.00 | Documented app/launcher ANRs, DeadSystemException and missing window/package services; cause unconfirmed. |
| `.buildlog/android-production-emulator/avd` | 4.01 | Retained stopped production-signing acceptance environment and synthetic state. |
| `.buildlog/smart-sync/avd` | 3.12 | Retained early audit guest/platform startup context; no completed app acceptance in that guest. |

Also retained: older updater `.todorbit-failed-*`/`.todorbit-rollback-*` trees,
their profiles and recovery evidence; older controlled SDK/emulator archives and
private acceptance fixtures; `.codex-audit-ui-ux-pro-max` (about 0.03 GB) and all
instructions/skill material. Review the owning receipt and compare exact package
identities before pruning any recovery duplicate. Unknown/unfinished work remains.

External opportunities are **report only**: two registered C temp worktrees are
marked prunable, and protected C release/verification contexts and global caches
remain. Establish ownership/retention separately before any external cleanup;
no Git worktree pruning, deletion or external cache cleanup was executed here.

## Performance and prevention

Accumulation came from many Flutter build variants/kernel files, Android native
intermediates, Gradle transforms, repeated isolated checkouts/packages, and several
multi-GB AVD userdata/RAM snapshots. It was not just obsolete text logs. Current
`.buildlog` remains 56.83 GB because the large guests, release archives
and recovery evidence above are intentionally preserved.

The historical [verification report](SMART_SYNC_VERIFICATION.md#buildtest-slowdown-findings-and-scoped-corrections)
measured D USB StoreJet durable-write latency (including a 40.86s outlier), faster C
NVMe flushes and severe RAM pressure with overlapping Sandbox/tests. Those are
historical measurements, not a controlled cleanup benchmark. This task's native
list-only inventories took 57.76s before and
92.24s after; tree size, cache state and host activity
differed. Custom metadata walks and broad artifact reads were stopped for low
progress. Native directory records avoided per-file metadata queries during
deletion. No build speedup, disk fault or antivirus cause is claimed.

[Storage maintenance policy](STORAGE_MAINTENANCE.md) adds monthly/post-release
review, manual 10-GiB log/2-GiB task-scratch triggers, a 30-day review interval,
one verified offline package set per needed published version, and separate
scratch/profile/package/receipt areas. Reuse pinned toolchains and protected C
contexts, and run heavy processes sequentially. No scheduled deletion or dependency
was added. Existing Git ignores already cover the generated areas and were retained.

## Verification invocation ledger

Scope is storage/maintenance documentation. App code/dependencies/assertions are
unchanged, so the beta-9 exact-source Windows/Android/16-KiB release gates and
635 host passes/one opt-in skip in the [publication ledger](SMART_SYNC_BETA_9_PUBLICATION.md)
remain reusable evidence. They were **not rerun**. No production build, full Flutter
suite, personal-profile launch, emulator boot or SQLite migration was performed.

| Invocation / scope | Result and new/rerun reason |
| --- | --- |
| `git status --short`, branch/log/worktree inspection; guidance/architecture/release/test ledgers, ignore rules and targeted `rg` | Clean `13e2734`; focused branch; dirty nested worktree identified and protected. Some literal wildcard `rg` paths were invalid on Windows; corrected to scoped `-g` filters. Read-only discovery |
| Process/CIM/tool/volume snapshots and progress polling | Owner app/widget/IDE/ADB outside target paths; no active compiler/emulator/package task using reviewed outputs. No unrelated process terminated |
| Custom `inventory.py before` metadata walks | Stopped task-owned scandir attempt (~7min) and Win32 attempt (~15min) for low progress; no deletion and no complete size claimed. Replaced with proven native list-only method |
| `robocopy <repo> <nonexistent-dummy> /L /E /XJ /BYTES /FP /TS /NP /NJH /R:0 /W:0 /UNILOG:<before-log> /XD <dummy> /XF <log>` | PASS, exit 1 means would-copy in list-only mode; no dummy destination created; complete baseline. No files copied |
| `parse-native.py` / `analyze.py`; plan display | Ordinary parser stopped for low progress; rerun with `python -I` completed. One inline plan display had shell quoting SyntaxError; direct PowerShell preview passed. Existing native inventory reused; no rescan for classification |
| `dart --version`, `flutter --version --machine` | PASS Dart 3.13.5 / Flutter 3.47.7; original external SDK located. Version commands are tooling checks, not app tests |
| NDK metadata/ZIP-member/clang checks | C counterpart metadata probe failed because file absent; retained complete D NDK. D archive version/content metadata and clang size matched; redundant ZIP only removed |
| Reviewed plan / helper parser and metadata guard probes | PASS no protected files/final AABs/dirty worktree in plan. Initial timestamp guard failed due culture-dependent slash formatting; invariant UTC formatting correction passed before deletion. Native helper compiled successfully |
| Protected-file baseline | Seven sensitive SHA-256 values + 269 protected metadata records saved. Broad 1.74-GB hash pass stopped after low read progress (~206.6 MB process reads in one snapshot); replaced with proportionate metadata verification and existing release evidence |
| `delete-reviewed.ps1 -Batch 1` | Partial owned run stopped for per-file metadata latency, confined to reviewed Flutter cache. No force/permission change. Final manifests reconstruct every removal |
| `delete-native.ps1 -Batch 1` / `-Batch 2` | PASS compiled native traversal/deletion, explicit root/ancestor/process checks, baseline size/UTC checks, new/changed files preserved and reparse points skipped. Batch 1 native portion 19,975,033,623 bytes/8,087 files; batch 2 6,660,102,889 bytes/16,233 files. Earlier partial portion is included only once in reconciliation |
| Same `robocopy /L` for after snapshot + `python -I parse-native.py after` | PASS exit 1; no copy/dummy destination, no failed enumeration. Independent final complete manifest |
| `python -I verify-preservation.py` | PASS 24,663 missing baseline files all match plan, zero unexpected missing; 269 protected metadata records and seven hashes unchanged; 25 required config/guidance paths and 124 dependency package paths present |
| `git ls-files --deleted`; `git diff --exit-code --` application/config/test/skill/tool/CI paths; nested worktree status | PASS zero tracked deletion/application change; nested dirty state retained. Existing release evidence remains applicable to unchanged source |
| `python -I tools/dev/check-docs.py docs/STORAGE_MAINTENANCE.md docs/STORAGE_CLEANUP_2026_11_04.md docs/DEVELOPMENT.md docs/PROGRESS.md`; full/staged diff review; `git diff --check` | PASS links/catalog and whitespace after report generation; documentation-only gate. Final staging/commit checks recorded in handoff |

The next development build regenerates Flutter kernels/hook outputs, Android
intermediates/Gradle transforms, Windows engine/native/launcher outputs and test
cache from retained source/toolchains/dependencies. Native self-tests need a new
native build first. An explicit future API-30 SDK install may redownload its
removed staging archive. Current final archives and installed NDK do not require
redownloading for offline recovery. No dependency resolution was run or lockfile
changed merely to validate cleanup.

## Git result

Only this receipt, the retention policy, Development link and Progress checkpoint
are maintenance changes. Commit with
`docs(maintenance): document storage cleanup and retention [skip ci]` after the
listed documentation/diff checks. The final handoff records the commit ID and
clean root working-tree result. The nested Android worktree remains deliberately
dirty; no release, push, history rewrite, tag movement or application change.
