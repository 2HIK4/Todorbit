# Repository and worktree cleanup receipt · 2026-12-07

## Development checkout

Both `D:/AI_Projects/life_manager` (`feature/todorbit-beta27-refinement`) and
`C:/Users/User/.codex/worktrees/experimental-baseline/life_manager`
(`codex/experimental-baseline`) track `origin/feature/todorbit-beta27-refinement`
at `d5a1916398eb55c6f0c5bcd4ae4bd61c3d868834` (PR #46 merged). Stable is
`origin/main` at `50a708ed233a44ea8704f44ebeadc304a068b38f`. Both matched fetch
and `git ls-remote`.

In the final closure pass on 2026-12-07:

- Stopped the authorized test OpenCode CLI (`PID 22496`), its MCP children
  (`PIDs 3388, 25204, 30288, 22092`), and orphaned Dart MCP (`PID 22816`)
  to release filesystem and directory locks.
- Verified all 19 pending paths in `D:/AI_Projects/life_manager` against
  `recovery/phase2-primary-20261207` (`ccf71c8`) and `d5a1916`
  (`primary-reconciliation.json`), restored/cleared the reconciled paths, and
  aligned the primary checkout to `feature/todorbit-beta27-refinement` while
  retaining `codex/todorbit-engineering-protocol` at `9517ce6`.
- Verified `D:/AI_Projects/life_manager_worktrees/_reconcile_opencode` was
  clean, integrated into `d5a1916` via `ebc644c`, and archived in
  `D:/AI_Projects/archived_buildlogs/final-reconciliation-20261207/`, then
  removed the worktree (`13,797,140` bytes across `1,148` files) and deleted
  merged local branch `maintenance/opencode-governance-and-cleanup`.

Historical Phase 2 baseline notes below record the pre-merge state at `051b49058a`.

## Interrupted and resumed work

Gemini's task 185 and step 181 confirm removal of the Beta 9 release workspace,
Beta 8 verification workspace, Beta 24 blocker worktree and isolated
`TodorbitBeta24Codex` AVD, and standalone `Todorbit-redesign-source`.
Beta 9's first attempt partially removed the source and unregistered the
worktree before a Windows long-path error. The retry finished it and handled
Beta 8's long paths. The retired roots are absent. Beta 8 source and the
offline package sets survived. All 16 former local branch tips in the
secondary clone are reachable through fetched refs or local tags. Gemini's
preflight found all 58 checked clone refs in the primary object store.

Gemini retired 74 local branch names. Rechecking each tip found 73 ancestors
of Experimental or Stable and one identical stable patch ID
(`31feb05` to Experimental `3737951`). Tasks 189 and 196 identify the removed
refs. Task 206 wrote the deep audit. Its follow-up script left 19 pending
paths in a separate checkout whose branch still pointed at `051b490`.

Codex independently verified the saved work and created two recovery commits
with temporary Git indexes, checking normalized Git blobs and raw file
hashes. Codex repaired Experimental Governance, committed OpenCode and
maintenance, and created the clean development checkout. Fifteen previously
unreachable commits now have durable local refs under
`refs/archive/phase2-20261207/`, including older app, docs and CI history.
`git for-each-ref refs/archive/phase2-20261207` locates them.

Codex unlinked four orphaned Flutter plug-in junctions left by the retired
`feature-todorbit-performance-p7` worktree and removed 24 generated files from
the older `Todorbit-smart-sync-beta8-2e8815ce0f9c4fbfa71f5926433119db/source/build`
scratch tree. The junction targets and the sibling `flutter-fast` offline SDK
were preserved. The final worktree prune dry-run was empty. No additional
registered worktrees or branch names qualified for deletion.

## Storage accounting

| Scope | Net logical storage reclaimed |
| --- | ---: |
| Phase 1, Gemini's original accounting | 27.887 GiB (29.943 GB) |
| Phase 2, Gemini, including the first partial Beta 9 attempt | about 16.715 GiB (17.948 GB) |
| Phase 2, Codex | 736,785 bytes (0.737 MB) and four link entries |
| Phase 2 total | about 16.716 GiB (17.949 GB) |
| Final closure (`_reconcile_opencode` worktree and caches) | 13,797,140 bytes (13.158 MiB / 13.797 MB) |
| Cumulative | about 44.616 GiB (47.906 GB) |

Phase 2 gross was about 16.922 GiB across Beta 9 (6.914 GiB), Beta 8
(5.569 GiB), Beta 24 with AVD (4.419 GiB) and the standalone clone (0.020 GiB).
Gemini kept 212.14 MiB in packages and evidence. Task 185's 15.174 GiB net
covers the retry, which began with 5.372 GiB left in Beta 9. The difference
of 1.542 GiB from the preflight is counted once in Phase 2. These figures use
rounded logical sizes. Physical allocation and pre-Phase-2 free-space
measurements were unavailable. The new clean checkout contains 13,428,180
bytes of source. Cleanup totals exclude that setup, Git metadata and receipts.

## Removed worktrees and environments

Phase 1 removed 22 worktrees from the primary repository:
`android-signing-verification`, `smart-import-phase-zero`,
`todorbit-beta31-public-docs`, `todorbit-feed-renewal`, `todorbit-readiness`,
`todorbit-update-redesign`, `tpep-experimental`, the old Codex
`video-production-toolkit` checkout, `.buildlog/android-windows-checkout`,
`docs-reddit-community-integration`, `feature-todorbit-android-share-inbox`,
`feature-todorbit-calendar-events`, `feature-todorbit-full-ui-audit`,
`feature-todorbit-performance-p7`, `feature-todorbit-release-p8`,
`feature-todorbit-smart-reschedule`, `feature-todorbit-task-ux`,
`fix-todorbit-beta24-windows-ci`, `integration-ui-p2-p3`, `integration-ui-p4-p5`,
`refactor-arch-02-platform-resource-dialog` and `refactor-arch-03-sync-status-button`.
Phase 1 also pruned `worktrees/source` (Stage 21 Android) and
`worktrees/source1` (older Smart Sync Beta 8), removed reviewed Showcase and
Beta 24 caches, and retired seven worktrees from the secondary clone:
`C:/AI_Projects/life_manager`, `C:/AI_Projects/life_manager_tdat_integration`,
`C:/AI_Projects/life_manager_ui_review` and the Codex worktrees for
`todorbit-beta27-refinement`, `todorbit-experimental-readiness`,
`todorbit-public-readiness` and `todorbit-ui-redesign`.

Phase 2 retired three primary-repository registered environments and the
standalone secondary clone:

- `C:/Users/User/AppData/Local/TodorbitReleases/beta9-13fee811a7084cffb2f27fff91e10937`
- `C:/Users/User/AppData/Local/TodorbitVerification/70cda09a6abc420f946e56f82aeb0f7b`
- `D:/AI_Projects/life_manager_worktrees/fix-todorbit-beta24-release-blockers`
  and its `TodorbitBeta24Codex` AVD
- `C:/Users/User/Documents/Codex/Todorbit-redesign-source`

Beta 9 and Beta 31 packages are under primary `release/v1.0.19-beta.9`
and `release/v1.0.19-beta.31`. Beta 8 packages remain under
`.buildlog/verify/smart-sync-beta8/packages`. The Sync preview set is under
`.buildlog/sync-button-release/release`. Compact archives for Beta 8, Beta 9,
Beta 24, Smart Import, Readiness and updater redesign are retained under
`D:/AI_Projects/archived_buildlogs/`.

## Primary changes and overlap

| Original paths | Reconciliation |
| --- | --- |
| `AGENTS.md`, protocol, architecture map, workflow, Development, Testing, decisions, deferred checks, progress and ledger | Ported OpenCode and the task contract, decisions and historical receipts. Preserved Experimental's detailed TDAT instructions, newer architecture routes and verification history. |
| `opencode.json`, `docs/OPENCODE_INTEGRATION.md`, `tools/dev/check-opencode.py` | Unique loader, permission configuration and live check. Validated all four Experimental skills, including app automation. |
| `tools/dev/check-docs.py` and `tools/test_dev_governance.py` | Compared `051b490`, Gemini's `179418b` snapshot and `1478d67`. The interrupted edits rejected seven valid Python test registrations and removed Experimental public-catalogue and receipt coverage. Restored those checks and the PowerShell fixtures while retaining OpenCode tests. The reported transient 59 additions and 48 deletions were not reproducible from the saved snapshots. |
| `docs/STORAGE_MAINTENANCE.md`, `docs/STORAGE_CLEANUP_2026_11_04.md`, this receipt | Unique policy and historical evidence. The November cleanup is outside the December totals. |
| `docs/TODORBIT_MODULAR_ARCHITECTURE_AUDIT.md` | Preserved as the dated November architecture audit. Revalidate its proposals against later architecture and TDAT commits before acting on them. |

The old `9517ce6` commit overlaps Experimental `f64d2a8` in the permanent
protocol, agent import files, Governance mode and CI, with newer TDAT
changes on Experimental. Its patch identity differs and the Experimental
merge simulation found 18 conflicts. Retain its historical line and Beta 26
documents. The reconciled commit applies directly to the Experimental tree.

## Retained worktrees and dirty paths (final closure)

| Checkout | Branch and role |
| --- | --- |
| `D:/AI_Projects/life_manager` | `feature/todorbit-beta27-refinement`, primary Git repository aligned with Experimental (`d5a1916` + this closure doc commit), clean. |
| `C:/Users/User/.codex/worktrees/experimental-baseline/life_manager` | `codex/experimental-baseline` at `d5a1916`, canonical clean Experimental baseline. |
| `C:/Users/User/.codex/worktrees/smart-import-2/life_manager` | `codex/smart-import-2` at `f705ba2`, nine unpushed commits, clean working tree (checklist-focus fix committed). |
| `C:/Users/User/.codex/worktrees/linux-support/life_manager` | `codex/linux-support` at `a3adca3`, clean and matches the remote topic, retains preview and receipts. |
| `C:/Users/User/.codex/worktrees/tdat-showcase-studio/life_manager` | `codex/tdat-showcase-studio` at `d2bb03f`, nine unpushed commits, clean, retains `.buildlog/showcase`. |
| `D:/AI_Projects/life_manager_worktrees/video-production-toolkit` | `codex/video-production-toolkit` at `5b21956`, two unpushed commits, eight unstaged paths and untracked `tools/tvpt/tools/channel_covers.py`. |
| `D:/AI_Projects/life_manager/.buildlog/sync-button-release` | `feature/sync-button-preview` at `315bdea`, clean and matches the historical remote topic, retains offline packages. |

Seven worktrees and 18 local branches remain (`maintenance/opencode-governance-and-cleanup`
was deleted after removing `_reconcile_opencode`, and `feature/todorbit-beta27-refinement`
was added for the reconciled primary checkout). Local `main` at `a6d36dc` and
`master` at `5325e21` are legacy refs reachable from both baselines.
`codex/todorbit-engineering-protocol` (`9517ce6`, 3 unpushed commits including the two Beta 26
documentation commits) remains preserved as a local branch without a separate worktree.
Six recovery refs and 15 archived commit refs are reachable. Commit counts are relative to all fetched remotes.

## Feature reconciliation

E/S lists conflict counts from independent `git merge-tree --write-tree`
simulations against Experimental and Stable. Audit evidence includes
`git cherry -v`, exact patch comparisons and source inspection. Historical
verification is tied to the source or artifact in the original receipt.

| Topic | Implementation and overlap | Verification, dependencies and disposition |
| --- | --- | --- |
| Smart Import 2 (`codex/smart-import-2`) | Eight distinct commits on Experimental. Scoped recurring task edit/Trash protection, event draft/interval fixes, event/list grouping, Android navigation. v2 parser, safe Apply/rollback, history and native delivery remain open. E/S 0/33. | Scoped TDAT checks passed on earlier slices. `.buildlog/verify/20261205-224730-5808/result.json` reproduces lost checklist focus. Resume `docs/SMART_IMPORT_2_CHECKPOINT.md` at Phase 4. Keep the fixture, use the existing v1/repository/Sync contracts and reconcile Linux before native delivery. |
| Linux (`codex/linux-support`) | Fifteen pushed topic commits add runner, packaging, native window lifecycle, graphics fallback and TDAT. E/S 13/31, including launcher, task editor and TDAT registries. | Hosted Ubuntu package, Xvfb install, task edit and restart passed, run `46915909624` at `95f90d4`. Wayland/X11, DPI/accessibility and Windows-specific PIN wording remain open. Drive-enabled acceptance needs authorized OAuth. Collect native cases and port Linux-specific work to a fresh integration branch. See `docs/LINUX.md`. |
| Showcase (`codex/tdat-showcase-studio`) | Nine local commits add synthetic profile/time seeding, Windows captures and Reddit export. Experimental already has shared automation and Smart Import capture. E/S 10/31, including time/task data, CI and TDAT. | Native Windows 1920×1080 dark and 1440×900 dark/light captures passed for recorded builds. Android, native widget, FFmpeg motion, multi-DPI and hosted integration remain open. Integrate the tooling later using Experimental app automation. See `docs/SHOWCASE_STUDIO_VERIFICATION.md`. |
| Video production (`codex/video-production-toolkit`) | Two local commits add TVPT, Beta 31 evidence and Calendar resize workprints. Nine dirty paths include Android capture, channel covers, timeline and scoring. E/S 7/32 with shared docs and TDAT conflicts. | Starter 20 tests and FFmpeg QA passed historically, with seven Windows feature groups tied to release evidence. Android take, current edits, engine choice and independent review remain open. Keep it separate, then reuse reconciled Showcase capture. See `tools/tvpt/flagship/verification.md`. |
| Engineering protocol (`codex/todorbit-engineering-protocol`) | Three distinct local commits, core protocol integrated through `f64d2a8`. E/S 18/11. | Historical November checks are source-bound. Keep original during active use. Use `1478d67` and maintenance for any further governance review. |
| Release candidate (`codex/todorbit-release-candidate` at `c5731c2`, no worktree) | Two local docs commits above pushed Beta 26 source `ace8b3d`. E/S 2/10. Later candidates supersede the source. | Historical Windows/Android exact-source CI, signed 16 KiB and portable upgrades. Manual Beta 26 gates remain recorded. Archive the branch for receipt and artifact provenance. |
| Readiness (`codex/todorbit-readiness` at `25097d3`, no worktree) | Seven pushed distinct patches cover backup clock correction, invalid partial downloads, search, architecture and public docs. Experimental has analogous clock/partial handling and a newer updater/site. E/S 31/26. | Scoped historical verification. Physical/install/live Drive checks require a current candidate. Keep the published topic and recovery, then consider individual fixes only for demonstrated current gaps. |
| Sync preview (`feature/sync-button-preview`) | Two historical published commits add the Beta 3 shortcut and receipt. Current shared Sync button has newer state handling. E/S 7/7. | Offline setup/portable SHA-256 and ZIP CRC passed. Retain archival worktree and `docs/SYNC_BUTTON_PREVIEW_PUBLICATION.md` for provenance. |

## Recovery refs

| Ref | Preserved work and direction |
| --- | --- |
| `recovery/smart-import-phase-zero-docs` · `7ec322f` | One local commit, two docs, E/S 2/32. Preserve unique December 3 showcase notes and compact evidence. Earlier app functionality is already in Experimental. |
| `recovery/todorbit-readiness-uncommitted` · `ac777fd` | One local commit above `25097d3`, seven files, E/S 34/27. Preserves 16 KiB debug workflow, Drive/Windows acceptance, performance benchmark and release/skill guidance. Experimental has separate signed gates. Exact snapshot unverified. Retain for targeted comparison. |
| `recovery/android-windows-checkout-20261028` · `1325228` | One local snapshot, five Dart paths, E/S 4/2. Current Android updater, auth and backup flows have newer source. Exact snapshot unverified. Keep for historical comparisons. |
| `recovery/beta8-verification-source-20261103` · `6af63fb` | One local snapshot, four Sync production edits and a contract test, E/S 3/9. Experimental has newer Sync and Drive tests. Retain for provider/reset diagnosis. Published package checks are separate. |
| `recovery/phase2-primary-20261207` · `ccf71c8` | All 19 pending paths on `9517ce6`. `git diff 9517ce6 ccf71c8` reconstructs the patch. Original OpenCode receipts are tied to recorded file sets. |
| `recovery/phase2-gemini-reconciliation-20261207` · `179418b` | All 19 interrupted paths on `051b490`. `git diff 051b490 179418b` reconstructs the patch. Its Governance failure remains recorded. |

## Evidence and work order

Detailed local evidence is under `D:/AI_Projects/archived_buildlogs/repository-cleanup-20261207`.
`archive-integrity.json` contains 18 verified manifest entries, 10 ZIP/APK
CRC checks, 307 evidence-file hashes and three parsed JSON receipts.
The Beta 9 and Beta 31 package hashes agree with the historical published
receipts. `branch-reconciliation.json` records baselines, local-only commits,
patch and merge results, and working tree status. `deleted-branches.json`,
`redesign-clone-refs.json`, `unreferenced-commits-retained.json` and
`workspace-snapshots.json` record preservation. See the
[test ledger](TEST_RUN_LEDGER.md#phase-2-repository-cleanup-2026-12-07) for
fresh checks and [deferred verification](DEFERRED_VERIFICATION.md) for manual
acceptance. This cleanup required no app build, native test or release action.

1. Use the clean Experimental checkout for new work. Review the isolated
   maintenance commits before any authorized integration.
2. Resume Smart Import 2 at the failing checklist fixture and remaining
   recurrence/organization work. Collect Linux preview acceptance alongside
   it and reconcile Linux before Smart Import's native delivery.
3. Reconcile Showcase with current TDAT, then reuse its capture entry points
   in TVPT and close the outstanding capture and editorial gates.
4. Keep readiness, release-candidate, Sync preview and recovery history as
   evidence. Reopen an item only for a confirmed current gap.

## Deleted local branch names

Gemini retired these 74 local names. The branch proof file records each
former tip and its retained history or equivalent patch.

- `codex/android-signing-verification` (`9c2fdad`)
- `codex/beta26-manual-downloads` (`a93e558`)
- `codex/fix-phantom-sync-conflict` (`5803e52`)
- `codex/independent-beta-review` (`62e174c`)
- `codex/reviewed-calendar-ci-arch` (`7c4ad66`)
- `codex/smart-import-phase-zero` (`3163dfb`)
- `codex/todorbit-1.0.19-feed-monitor` (`d22e30b`)
- `codex/todorbit-1.0.19-pages` (`b3a5a46`)
- `codex/todorbit-beta31-public-docs` (`04f80b1`)
- `codex/todorbit-beta32-native-verification` (`cffadd6`)
- `codex/todorbit-beta32-timer-fix` (`5a7aa63`)
- `codex/todorbit-feed-renewal` (`4f43806`)
- `codex/todorbit-stable-installer-gate` (`c266c5f`)
- `codex/todorbit-stable-release-gate` (`fd724ad`)
- `codex/todorbit-update-redesign` (`ab09432`)
- `design-foundation-docs` (`ca57dcb`)
- `docs/reddit-community-integration` (`600af30`)
- `experiment/windows-widget-shell-host` (`c890f22`)
- `feature/anchored-select-widget-startup` (`1a41569`)
- `feature/android-mobile` (`f62cd7b`)
- `feature/app-ui-layout-audit` (`ebba16e`)
- `feature/calendar-ui-audit` (`d82ca3e`)
- `feature/drive-sync-recovery` (`aae8928`)
- `feature/final-platform-acceptance` (`940db4a`)
- `feature/google-drive-backups` (`198da07`)
- `feature/google-drive-production-readiness` (`83fad4b`)
- `feature/interactive-calendar` (`c95351c`)
- `feature/permanent-ui-quality` (`8842598`)
- `feature/settings-backup-ui-audit` (`4e3350d`)
- `feature/smart-sync-redesign` (`4c83b8d`)
- `feature/software-updates-order` (`87e1109`)
- `feature/start-new-sync-beta11` (`25874c0`)
- `feature/sync-optional-encryption` (`06b9ded`)
- `feature/sync-ux-refinement` (`112d2eb`)
- `feature/todorbit-android-share-inbox` (`3b98678`)
- `feature/todorbit-calendar-events` (`b3ee745`)
- `feature/todorbit-feedback-round4` (`5c148cc`)
- `feature/todorbit-full-ui-audit` (`016537f`)
- `feature/todorbit-performance-p7` (`03abc27`)
- `feature/todorbit-release-p8` (`7f1802d`)
- `feature/todorbit-smart-reschedule` (`5a0e836`)
- `feature/todorbit-task-ux` (`9f7b3e3`)
- `feature/todorbit-website-publication` (`3f3f1cf`)
- `feature/ui-hierarchy-polish` (`37b1c6e`)
- `feature/ui-quality-batch4` (`ec43e8e`)
- `feature/ui-quality-batch5` (`824332e`)
- `feature/ui-quality-batch6` (`227ecf8`)
- `feature/ui-quality-beta12` (`501e748`)
- `feature/ui-ux-pro-max-polish` (`452f24e`)
- `feature/updater-instance-handoff` (`9dca71c`)
- `feature/updater-restart-ui` (`9d989e1`)
- `feature/widget-customization-calendar` (`d355ee2`)
- `feature/widget-redesign-live-preview` (`a116069`)
- `feature/widget-refinements-support` (`23526bf`)
- `feature/widget-settings-navigation-upgrade` (`cae2b4b`)
- `feature/windows-v1-completion` (`da64b60`)
- `fix/calendar-interaction-regressions` (`a1ac5a5`)
- `fix/stage2-1-ui-verification` (`0dcfb5a`)
- `fix/stage2-ui-quality` (`41cd34f`)
- `fix/todorbit-beta24-release-blockers` (`cfde5b3`)
- `fix/todorbit-beta24-windows-ci` (`f568820`)
- `fix/widget-startup-and-appearance` (`08eab9a`)
- `integration/ui-reliability-p2-p3` (`62326bd`)
- `integration/ui-reliability-p4-p5` (`b95474f`)
- `maintenance/repository-guidance` (`ad7e64c`)
- `maintenance/smart-sync-beta10-release` (`29091e8`)
- `maintenance/smart-sync-beta8-release` (`4987a46`)
- `maintenance/smart-sync-beta9-release` (`13e2734`)
- `maintenance/smart-sync-verification` (`292175c`)
- `maintenance/storage-cleanup` (`13e2734`)
- `maintenance/ultimate-ui-ux-engineering` (`f7954d4`)
- `maintenance/ultimate-ui-ux-skill` (`3bb6e8b`)
- `refactor/arch-02-platform-resource-dialog` (`9276a4e`)
- `refactor/arch-03-sync-status-button` (`31feb05`)
