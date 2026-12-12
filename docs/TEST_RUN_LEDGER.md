# Persistent test run ledger

## TDAT live release reconciliation, Phase 2 (2026-12-12)

- **PASS** for 11 focused replay and launcher tests against implementation
  checkpoint `f664bf7`. Receipt `.buildlog/verify/20261212-221119-1824/result.json`.
  The final latest-Stable check was verified by the nine focused replay cases.
- **PASS** for focused Release Manager continuation, protected signing proof,
  launcher contracts, registry and governance checks. See the
  [Phase 2 verification evidence](TDAT_RELEASE_AUTOMATION_PHASE_2.md#verification-evidence).
- **FAIL** for the full local Changed run. The existing release-worktree test
  module exceeded its 300-second watchdog. Its directly affected cases passed
  separately. Follow the [deferred check](DEFERRED_VERIFICATION.md#tdat-live-release-reconciliation-phase-2-2026-12-12).

## Approved Groups 1 and 2 candidate (2026-12-12)

- **PASS** for the focused TDAT combined navigation and workspace checks in
  `.buildlog/verify/20261212-151236-6931/result.json`. This covers workspace
  disclosure and persistence, icon layout, settings transfer and responsive
  Today geometry. Format, analysis and the whitespace check passed.
- **PASS** for checklist layout and task composition widget suites in
  `.buildlog/verify/20261212-150854-9561/result.json` at `4effdca`.
  The feature run found a sidebar visibility regression in its later
  refinement suite. The combined navigation run above passed the failing
  test after correcting the pending-write queue. Run the resumed checklist
  feature verifier on the final head.

## Checklist owner refinements (2026-12-12)

- **PASS** for `dev verify feature checklists -Resume` on the owner-refinement
  patch from `0334ec8`. Receipt
  `.buildlog/verify/20261212-142901-7293/result.json` records format,
  static analysis, the checklist layout, composition widget, task-timer and
  refinement suites, and the whitespace check. Composition persistence and
  Sync journal suites reused matching receipts.
- **PASS** for independent source review of editor focus and Undo routing,
  progress calculation, drag feedback and cancellation. Protected PR approval
  remains open.

## Checklist interaction batch (2026-12-12)

- **PASS** for `dev verify feature checklists -Resume` at 12:39 +03:00 on the
  `codex/checklist-ux` patch from `f0bd77b`. The TDAT receipt
  `.buildlog/verify/20261212-123650-6754/result.json` includes format, static
  analysis, 46 tests across six suites, and the whitespace check. The
  composition and Sync journal suites reused matching receipts from
  `.buildlog/verify/20261212-123131-1693/result.json`. The Sync test proves
  creation metadata and the original UUID survive recreation, and a
  superseded deletion cannot be replayed.
- **PASS** for three TDAT offscreen renders (1080p, compact desktop, and
  320 dp dark at 150% text). The updated label fits the compact input.
  Capture log: .buildlog/verify/bounded-logs/proc-20261212-124000-8428.log.
- **PASS** for eight shared Calendar Undo/Redo shortcut cases. Receipt:
  .buildlog/verify/20261212-124023-3882/result.json.
- **BLOCKED** for `dev runtime android -Json`. The host reported no online
  16 KiB emulator and no verified candidate APK. Narrow-screen, text scaling
  and touch-handle checks ran in Flutter host widgets.
- **NOT RUN** for the broad local Changed plan. Defer the transitive suites
  to the protected development PR and record the owner device/native input
  checks separately.


## PR #56 independent review corrections

- **FAIL** on `742a91c` with regression assertions for preflight source drift,
  transitive simulation evidence, and edited artifact inventory rows.
- **PASS** after correction in five focused Release Manager tests, including
  legacy plan migration and the incomplete-policy rejection.
- **PASS** on `742a91c` for [required CI Gate](https://github.com/2HIK4/Todorbit/actions/runs/48817403510/job/150103995116).
  The correction requires a separate CI Gate result.

## PR #56 release-manager compatibility follow-up

- **PASS** on original head `c9ad25d`: [Lightweight CI attempt 2](https://github.com/2HIK4/Todorbit/actions/runs/48809818020/attempts/2) passed Android integration and required CI Gate.
- **PASS** on the compatibility correction: three focused tests in `TestReleaseWorktreeSafety` for legacy read and migration, malformed state, and mandatory policy. The new legacy fixture reproduced the rejection before the fix.

## TDAT Release Manager continuation (2026-12-11)

Source `8fbc9d9` on `codex/tdat-release-phase-a`. Experimental baseline `83ced9e`.

| Check | Outcome |
| --- | --- |
| Governance | **PASS**. Clean-source receipt `.buildlog/verify/20261211-175529-1550/result.json`. Four checks ran fresh. |
| Registry | **PASS**. 259 registered entries. |
| Focused tests | The combined 54-test draft run had one stale six-step assertion after expansion to thirteen simulated steps. The corrected handoff test passed on `8fbc9d9`. Separate focused reruns passed for exact Governance/Changed receipt acceptance, in-flight input drift, and audit without a fetched Experimental ref. |
| Preflight and approval smoke | **PASS**. `release-20261211-175629-c5fb9796` passed Governance and local package configuration and kept readiness blocked. A publication request with missing inventories returned blocked and issued no authorization fingerprint. |
| TDAT Changed integration | Running with `-Resume -BaselineRef origin/feature/todorbit-beta27-refinement`. The local checkpoint and `.buildlog/release-manager-changed.log` hold the exact run disposition. |
| Real release operations | **NOT RUN**. Production packaging, signing, Stable promotion, publication, deployment and update-feed mutation require their own approved lifecycle. |

## TDAT release manager Phase A (2026-12-11)

Branch `codex/tdat-release-phase-a`, based on Experimental
`83ced9eeba9a54c24c2fd47e861c739a7eaae7bd`.

| Check | Result and receipt |
| --- | --- |
| Release evidence and state | **PASS**, 10 tests in `tools/dev/test_release_worktree.py`. Valid Governance/Changed evidence satisfies only those two gates; missing, malformed, stale, failed, blocked, forged and mismatched receipts stay blocked. Caller claims, edited verifier fields and source/configuration drift invalidate Changed evidence. Attempt history survives failed preflights, stale revisions conflict without mutation, interrupted temp files and malformed/incompatible state are not overwritten, `status`/`doctor` are read-only, simulation creates no evidence and keeps publication/signing/Stable disabled, and incomplete policy fails closed. TDAT Quick receipt on clean `e599221`: `.buildlog/verify/20261211-161526-3798/result.json` (2 steps, no reuse). The default 180-second attempt timed out; the retry used a 720-second limit. |
| Public launcher contracts | **PASS**, 9 tests. |
| Governance | **PASS**, `tools/dev/check-docs.py` (0 errors), 34 governance tests and 3 repository-context capability tests on clean `ad2a670`. `.buildlog/verify/20261211-160126-6138/result.json` (`dirty:false`, zero reused or skipped steps). |

Independent Codex review of receipt trust binding, policy enforcement and the
readiness transition remains pending. Package configuration, signing
prerequisites, owner approval and Stable-promotion gates remain blocked by
design. No packaging, signing, publication, push or worktree cleanup was
performed.

## TDAT literal capability governance correction (2026-12-09)

The scanner at `e0d82cbf57adc2b1982acb73d127c986d0bb75f8` accepted all four
independent probes without metadata. The PowerShell AST check rejects them,
including digit-bearing routes and double-quoted labels, without evaluating
the launcher. All three capability tests passed with both PowerShell editions.

- **PASS** mandatory governance, including 34 governance tests, three
  capability checks, documentation routes and diff verification.
  `.buildlog/verify/20261209-142434-0739/result.json`.
- **PASS** registry validation of 259 entries and all five registry sync tests.
  `.buildlog/verify/20261209-142455-5194/result.json`.

Independent acceptance remains pending. Verification covered the affected
governance and registry checks.

## TDAT targeted review corrections (2026-12-09)

| Check | Result and receipt |
| --- | --- |
| Repository context and public launcher | **PASS**, 10 context/capability tests and 9 launcher tests. The resume, Windows quoting, and metadata regressions failed against the reviewed implementation before correction. `.buildlog/verify/20261209-141300-7608/result.json`. |
| Verification helper and evidence safety | **PASS**, 13 verifier tests and 15 evidence safety tests. `.buildlog/verify/20261209-141300-7708/result.json`. |
| Governance and registry | **PASS**, 34 governance tests, 2 capability checks, documentation and diff checks, and 259 registry entries. `.buildlog/verify/20261209-141300-3084/result.json`. |
| Desktop retrieval benchmark | **PASS**, the same query returned the Workspace renderer, shared layout definitions, rendering test and design guide. The repeat lookup hit the result cache with 966 reused entries and 2,437 JSON characters. |

Independent re-review is pending. Verification for this correction used the
focused host suites and governance. Full impact execution and app runtime
checks were **NOT RUN** for the correction.

## TDAT Repository Intelligence Lite (2026-12-09)

| Check | Result and receipt |
| --- | --- |
| Index and public launcher | **PASS**, 8 index/capability tests and 7 launcher tests. Both stages passed in `.buildlog/verify/20261209-134150-0942/result.json`. The same receipt also records a Windows nested-path expectation failure in the verifier suite, corrected by using portable paths in verification plans. |
| Verification helper | **PASS**, all 13 verifier tests after normalizing nested Python suite paths. `.buildlog/verify/20261209-134451-1744/result.json`. |
| Governance | **PASS**, 34 governance tests, the capability consistency test, docs and diff checks. `.buildlog/verify/20261209-134605-2384/result.json`. |
| Registry | **PASS**, 259 entries and 5 consistency tests, including the executable discovery path for nested Python suites. `.buildlog/verify/20261209-134425-8855/result.json`. |
| Impact verification | **PASS**, all 19 Python checks selected by `dev verify changed -Resume`. Step logs are under `.buildlog/verify/bounded-logs/`. |
| Desktop responsive workspace retrieval | Query `desktop responsive workspace renderer layout breakpoints` used the public launcher on the Experimental-based checkout. First and second source hits were `workspace.dart` and `app_spacing.dart`; symbol hits included `Workspace` and `AppLayout`. The 15 results also included `lab_render_test.dart`, `refinement_visual_test.dart` and `UI_DESIGN_SYSTEM.md`. Cold: 8.43 s and 2,436 JSON characters. Warm: 4.80 s and 2,437 characters, with all 966 entries reused. Timings include launcher overhead. |

The benchmark measures retrieval only. App runtimes and release packaging were
outside this tooling change. Independent review is pending.

## TDAT authoritative trust correction (2026-12-09)

The focused run executed 31 tests. Its superseded empty-suite assertion failed because the task result exposed only the verifier exit code. The replacement all-skipped launcher regression passed independently after the verifier diagnostic was propagated. The full focused run at the amended checkpoint remains pending. Governance passed 34 tests with the implementation diff before the final diagnostic/test adjustment. Registry validated 258 entries. Independent acceptance remains pending.

## Independent-review correction verification (2026-12-08)

| Check | Result and receipt |
| --- | --- |
| P0/P1 correction suite | **PASS** (`57` tests): task, execution, lock, evidence, memory, release/worktree and public launcher contracts. |
| Registry refresh and validation | **PASS**: `258` tests registered and validated. |
| Governance and diff checks | **PASS**: `.buildlog/verify/20261208-233017-9008/result.json`; `34` governance tests, docs and `git diff --check`. |
| Final correction package governance | **PASS**: `.buildlog/verify/20261208-233335-7912/result.json`; `34` governance tests and docs. |

## TDAT expansion continuation verification (2026-12-08)

| Check | Result and receipt |
| --- | --- |
| Engineering memory, task orchestration and release suites | **PASS** (`46` tests): task orchestration, engineering memory, release/worktree safety, session locking, evidence cache and impact behavior suites. |
| Release and worktree safety suites | **PASS** (`2` tests): isolated release simulation, no production authority, and no worktree deletion proposal. |
| Registry refresh and validation | **PASS**: `256` tests registered and validated. |
| Governance and diff checks | **PASS**: `.buildlog/verify/20261208-221645-5401/result.json`, `34` governance tests, docs and `git diff --check`. |
| Final evidence and governance pass | **PASS**: `46` focused TDAT tests plus `34` governance tests. `.buildlog/verify/20261208-222044-4780/result.json`; evidence lookup returned a conservative miss for an unknown fingerprint. |

## TDAT expansion first vertical slice verification (2026-12-08)

| Check | Result and receipt |
| --- | --- |
| Baseline TDAT governance | **PASS** (`34` governance tests). `.buildlog/verify/20261208-214328-7782/result.json` and its three-step execution directory. |
| Focused TDAT orchestration, lock, evidence and impact suites | **PASS** (`41` tests): `tools.dev.test_task_orchestration`, `tools.dev.test_session_locking_safety`, `tools.dev.test_evidence_cache_safety`, `tools.dev.test_impact_behavior`. |
| TDAT post-change governance | **PASS** (`34` governance tests). `.buildlog/verify/20261208-214833-9038/result.json`; docs, governance and `git diff --check` passed. |
| Test registry | **PASS**; `255` tests registered and validated after adding the TDAT feature and orchestration suite. |

## Theme `info` token & Customize Theme dialog fix verification (2026-12-08)

| Check | Result and receipt |
| --- | --- |
| `dart format` + `flutter analyze --no-pub` on 6 modified Dart files | **PASS** (`0` issues found). |
| Focused Flutter suite (`theme_customization_test.dart`, `app_theme_test.dart`, `window_theme_test.dart`, `appearance_preference_store_test.dart`, `settings_transfer_test.dart`, `smart_import_preview_test.dart`) | **PASS**, `32` tests passed (including legacy 9-key theme fallback, `Information` ordering after `Border`, custom `info` token derivation, and `ClipRect` footer clearance). |
| Rendered `ThemeDialog` captures (top, middle, bottom scroll positions) | **PASS**, visually inspected offscreen PNG captures confirming opaque sticky header/footer, clean 1px dividers, bright blue `Information preview` card, and zero footer overlap or fade shadow. |
| `.\dev verify governance`, `.\dev registry --validate`, `tools/check_security_hygiene.py` | **PASS**, `.buildlog/verify/20261208-094238-9540/result.json` (`0` doc errors, `34` governance tests, `254` registered tests). |

## Smart Import 2.0 final visual refinement verification (2026-12-08)

| Check | Result and receipt |
| --- | --- |
| `.\dev screenshot smart-import` (Graphite Neutral Silver + Compact Dark + Wide Light) | **PASS**, `.buildlog/lab/screenshots/smart-import-0e420e4cd444449c91c8abb952024493/result.json` (`12` PNGs captured, including `1440x900` Day/Week/Month/List, `900x700` compact desktop, and `320x700` 150%-text mobile; preserved under `D:\AI_Projects\TodorbitDevVerification\dev-8-visual`). |
| `verify.ps1 -Mode Quick` (`smart_import_v2_test.dart`, `smart_import_preview_test.dart`, `smart_import_performance_benchmark_test.dart`) | **PASS**, `.buildlog/verify/20261208-002747-5960/result.json`. Passed `dart format`, `flutter analyze`, `6` v2 tests, `6` preview/Graphite tests, `12` large-import benchmark tests, and `git diff --check`. |
| `.\dev verify governance`, `.\dev registry --validate`, `tools/check_security_hygiene.py` | **PASS**, `.buildlog/verify/20261208-002928-0856/result.json` (0 doc errors, 34 governance tests, 254 registered tests). |

## Smart Import 2.0 UX refinement verification (2026-12-07)

| Check | Result and receipt |
| --- | --- |
| `verify.ps1 -Mode Quick` (`smart_import_v2_test.dart`, `smart_import_preview_test.dart`) | **PASS**, `.buildlog/verify/20261207-233047-0887/result.json`. Passed `dart format`, `flutter analyze`, `6` v2 tests (including reimport add-new-only), `5` preview/UX tests (clean vs dirty editor close, `CalendarItem.semanticSummary`, global drop overlay, inactive-window drop open, stable guidance selector/copy), and `git diff --check`. |
| `verify.ps1 -Mode Quick` (`task_resources_widget_test.dart`, `uiux03_resources_widget_test.dart`) | **PASS**, `.buildlog/verify/20261207-233231-4411/result.json`. Passed `3` + `4` resource drop tests. |
| `.\dev verify governance`, `.\dev registry --validate`, `tools/check_security_hygiene.py` | **PASS**, `.buildlog/verify/20261207-233242-7298/result.json` (0 doc errors, 34 governance tests, 254 registered tests). |

## Final repository cleanup and closure (2026-12-07)

Scope is final worktree cleanup and primary checkout reconciliation on
`D:/AI_Projects/life_manager` (`feature/todorbit-beta27-refinement`, based on
merged Experimental PR #46 at `d5a1916`). Repository and documentation only.

| Check | Result and receipt |
| --- | --- |
| `primary-reconciliation.json` hash and blob check | **PASS**, all 19 previously pending paths in `D:/AI_Projects/life_manager` matched `raw_hash`, `ccf71c8` (`recovery/phase2-primary-20261207`), and `d5a1916`. |
| `python tools/dev/check-opencode.py --require-cli` on reconciled primary checkout | **PASS**, `4` canonical skills, `build`/`plan` agents, `99` project permission rules, read-only `reviewer` subagent, and `46` permission cases active. |
| `archive-integrity.json` and `preserved-receipts.json` | **PASS**, `18` offline packages, `307` archived evidence files, and `46` maintenance/Smart Import receipt files verified by size and SHA-256. |
| `git fsck --full --no-dangling`, `git diff --check`, `git worktree prune --dry-run --verbose --expire now` | **PASS**, zero corruption, zero whitespace errors across all 7 remaining worktrees, and zero stale worktree registrations. |
| `.\dev doctor` on `D:/AI_Projects/life_manager` | **PASS** for branch isolation (`feature/todorbit-beta27-refinement` at `d5a1916`) and portable path hygiene; reported expected missing `.dart_tool/package_config.json` / Windows plugin links in the freshly switched primary tree (not built/tested in this docs-only closure). |
| `verify.ps1 -Mode Governance -WorktreeReport` | **PASS** after committing closure docs; validates all developer routes, catalog, Governance unit tests, whitespace, and `## Worktree closure` blocks. |
| Application builds, native runtime, and unfinished feature tests | **NOT RUN**, cleanup and documentation closure only. |

## Smart Import 2.0 implementation verification (2026-12-07)

Scope is Smart Import 2.0 implementation on `codex/smart-import-2` after
merging Experimental `d5a1916`.

| Check | Result and receipt |
| --- | --- |
| `verify.ps1 -Mode Quick` (`smart_import_v2_test.dart`, `todorbit_protocol_test.dart`) | **PASS**, `.buildlog/verify/20261207-190406-1644/result.json`. Passed `dart format`, `flutter analyze`, `5` v2 tests (>250 subtasks, resources, recurrence, allDay, history, rollback, file recovery, event series header menu), `5` protocol tests, and `git diff --check`. |
| `verify.ps1 -Mode Quick` (`smart_import_safety_test.dart`, `smart_import_intake_test.dart`, `smart_import_preview_test.dart`, `smart_import_migration_test.dart`) | **PASS**, `.buildlog/verify/20261207-190521-9691/result.json`. Passed `10` safety, `2` intake, `2` preview, and `1` migration test, plus formatting and analysis. |
| `verify.ps1 -Mode Quick` (`workspace_test.dart`, `mobile_workspace_test.dart`) | **PASS**, `.buildlog/verify/20261207-190727-5461/result.json`. Passed `16` desktop and `27` mobile workspace tests, plus formatting and analysis. |
| Private Windows/Android candidate builds & hosted CI | **PENDING**, tracked for release acceptance and owner review. |

## Smart Import 2.0 audit and checklist correction (2026-12-07)

- **FAIL reproduced**, TDAT Quick `.buildlog/verify/20261207-180611-1507/result.json`.
  Formatting and analysis passed. The saved checklist field lost focus on the
  next sequential edit after Done. The draft subtask case passed.
- **PASS**, TDAT Quick `.buildlog/verify/20261207-180922-1347/result.json`.
  Formatting and analysis passed. Both checklist widget cases and all five
  v1 protocol cases passed, including enforcement of the current row limit.
  The regression fixture was kept intact.
- **NOT RUN**, hot reload and native/platform acceptance. DTD discovery had
  no running debug target. No private or release build was prepared.

## Smart Import 2.0 checklist baseline before usage checkpoint (2026-12-05)

- **FAIL** TDAT Quick `.buildlog/verify/20261205-224730-5808/result.json`
  reproduced focus loss after the first checklist Done action. Format,
  scoped analysis and the draft-subtask case passed. The uncommitted
  regression stays available for the resumed implementation.
- Five-hour account allowance reported 32% remaining at the stop decision.
  Mandatory outstanding release checks remain blockers. No non-TDAT
  tests were performed.

## Smart Import 2.0 past events and Android navigation (2026-12-05)

- **PASS** TDAT Quick `.buildlog/verify/20261205-223857-4369/result.json`
  completed the appearance-store (6) and desktop workspace (16) cases.
  **FAIL** in the mobile step because the IME test assumed the result was
  already built in the lazy list. Updated the test to scroll to it.
- **FAIL** `.buildlog/verify/20261205-224252-8080/result.json` identified
  an unavailable token. **FAIL** `.buildlog/verify/20261205-224329-7953/result.json`
  identified a duplicate compact menu and remaining left-drawer test calls.
- **PASS** `.buildlog/verify/20261205-224526-3838/result.json` passed format,
  scoped analysis, 27 mobile workspace cases, the Shared Files navigation
  test and diff check. Reused earlier unrelated desktop/preference steps.
  No non-TDAT tests were performed.

## Smart Import 2.0 scoped recurring lists (2026-12-05)

- **PASS** TDAT registry refresh and validation (253 entries).
- **PASS** format, scoped analysis and 16 desktop cases in
  `.buildlog/verify/20261205-223316-2777/result.json`. **FAIL** mobile test
  tapped a valid control below the viewport. **PASS** mobile-only TDAT
  retry `.buildlog/verify/20261205-223507-6995/result.json` (27 cases)
  after correcting the widget test interaction. Desktop checks were reused.
  No non-TDAT tests were performed.

## Smart Import 2.0 recurring event editor (2026-12-05)

- **FAIL** TDAT Quick `.buildlog/verify/20261205-222846-8985/result.json`
  showed the edited generation's interval change from 3 to 1.
- **PASS** TDAT Quick `.buildlog/verify/20261205-223002-7186/result.json`
  passed 5 event editor widget cases, format, analysis and diff check after
  preserving the interval and guarding unsaved scope changes.
  No non-TDAT tests were performed.

## Smart Import 2.0 scoped recurring task Trash (2026-12-05)

- **PASS** TDAT Quick `.buildlog/verify/20261205-222541-3470/result.json`
  ran `test/series_edit_repository_test.dart` (12),
  `test/workspace_test.dart` (16), `test/mobile_workspace_test.dart` (27),
  format, scoped analysis and diff check. Changed repository and action
  routing invalidated the earlier results. The fixture verified rollback
  with an active timer, preserved history and checked restoration.
  No non-TDAT tests were performed.

## Smart Import 2.0 recurrence edit data guard (2026-12-05)

- **FAIL** TDAT Quick `.buildlog/verify/20261205-222044-0399/result.json`
  reproduced the preview's incorrect exclusion of records with checklists,
  links, time entries, Archive and Trash state.
- **FAIL** `.buildlog/verify/20261205-222152-8345/result.json` identified a
  Dart string escaping error before tests. Corrected and reran the affected
  check.
- **PASS** TDAT Quick `.buildlog/verify/20261205-222205-6782/result.json`
  passed format, analysis, all 11 cases in
  `test/series_edit_repository_test.dart`, and diff check. The fix changed a
  destructive repository boundary, so the previous receipt was ineligible
  for reuse. No non-TDAT tests were performed.

## Smart Import 2.0 recurring task group routes (2026-12-05)

- **FAIL** TDAT Quick before the fix
  (`.buildlog/verify/20261205-221542-2299/result.json`). The new desktop
  assertion found no series menu. The first attempt reached the analyzer
  idle threshold (`.buildlog/verify/20261205-221312-6078/result.json`).
- **PASS** TDAT Quick after production changes
  (`.buildlog/verify/20261205-221805-7316/result.json`). Scoped format
  and analysis, `test/workspace_test.dart` (16),
  `test/mobile_workspace_test.dart` (27), and diff check passed. New
  source invalidated the baseline widget check. Native evidence remains
  outstanding. No non-TDAT tests were used.

## Smart Import 2.0 baseline and test policy (2026-12-05)

- **PASS** TDAT context for `smart-import`, `calendar`, `task-lists` and
  `tasks` at base `051b490`. **FAIL** `./dev context recurrence` because
  there is no separate alias. The existing packs cover those boundaries.
- **FAIL** Initial `./dev doctor` reported missing package configuration
  and warned of 556 MB free RAM. Lockfile-enforced dependency preparation
  completed. This is workspace setup evidence. No app tests ran.
- The owner clarified that TDAT is primary. Reuse valid evidence and use
  focused checks. For every mandatory non-TDAT check, record the missing TDAT
  capability, why the release requires the check, and its actual result.
  No non-TDAT tests were performed at this checkpoint. Outstanding mandatory
  checks stay release blockers, including when the account usage threshold
  requires deferral. See the [checkpoint](SMART_IMPORT_2_CHECKPOINT.md).

## Hosted governance reconciliation (2026-12-07)

[Experimental PR #46](https://github.com/2HIK4/Todorbit/pull/46) initially
failed workspace path hygiene in [Lightweight CI](https://github.com/2HIK4/Todorbit/actions/runs/47849773319).
The shared OpenCode settings and validators carried a host-only external
worktree path. Removed those allowances from project config so other
external checkouts use the existing approval rules. Extended the existing
path-hygiene scan to the root loader. Local path-hygiene/OpenCode tests
passed (16 cases), and live discovery passed for four project skills,
99 project rules and 46 cases. Hosted checks run again on the corrected SHA.

## Mandatory worktree lifecycle (2026-12-07)

Scope is repository policy and TDAT Governance on
`maintenance/opencode-governance-and-cleanup`, based on fetched Experimental
`051b49058a`. The [Progress checkpoint](PROGRESS.md#mandatory-worktree-lifecycle-2026-12-07)
records the preserved dirty work and disposition.

| Check | Result |
| --- | --- |
| `verify.ps1 -Mode Governance -Plan` | **PASS**, docs, Governance tests and whitespace check. |
| `verify.ps1 -Mode Governance` | **PASS**, zero docs/catalog errors, 34 tests and whitespace check. Receipt `.buildlog/verify/20261207-175429-4352/result.json` in the maintenance checkout. |
| `python -m unittest tools.test_dev_governance.WorktreeReportTests` | **PASS**, four focused cases. Covers all three dispositions and rejects incomplete, example-only or invalid reports. |
| `python tools/dev/check-opencode.py --require-cli` | **PASS**, four project skills and 47 live permission cases. The native Gemini and Claude imports are covered by Governance. |
| Inventory and prune dry-run | **PASS**, original 19 files match saved hashes. Smart Import 2 and TVPT still match their recorded Git path status at the same heads. No staged changes in the three checkouts. No stale registrations found. |
| Application or release verification | **NOT RUN**, no application or release code changed. |

## Phase 2 repository cleanup (2026-12-07)

Windows 11, Git linked worktrees, PowerShell 7 and Python 3.14. Source for
Governance `1478d67` on `maintenance/opencode-governance-and-cleanup`,
based on Experimental `051b49058a`. Repository and documentation only.

| Check | Result and receipt |
| --- | --- |
| `verify.ps1 -Mode Governance -Plan` | **PASS**, docs validator, governance unit tests and `git diff --check HEAD`. |
| Interrupted working tree, `verify.ps1 -Mode Governance` | **FAIL**, seven valid Python test registrations rejected. Receipt `.buildlog/verify/20261207-173137-2304/result.json`. The first fixture correction exposed another setup mismatch in `20261207-173538-8454/result.json`. Both are superseded by the following result. |
| `verify.ps1 -Mode Governance` after restoring Experimental checks | **PASS**, 0 route/catalog errors, 30 tests, and Git diff check passed. Receipt `.buildlog/verify/20261207-174422-4635/result.json` in the maintenance checkout. |
| `python tools/dev/check-docs.py` for the maintenance, storage, progress and audit documents | **PASS**, 0 errors. |
| `python tools/dev/check-opencode.py --require-cli` with OpenCode 2.4.5 | **PASS**, four repository skills, build/plan, 102 project rules, the read-only reviewer, and 47 permission cases. |
| `git fetch --no-tags origin`, `git ls-remote`, ancestry, stable patch IDs and both `git merge-tree --write-tree` simulations | **PASS**, upstream refs matched, all 74 reported removed branches and 16 standalone clone heads accounted for, 18 retained branches inventoried. |
| Recovery, worktree and archive receipts | **PASS**, source snapshots verified against 19 files in each original checkout, six accessible recovery branches, 15 formerly unreferenced commits anchored, 18 manifest entries, 10 ZIP/APK CRCs and 307 readable archived evidence files. See [cleanup receipt](WORKTREE_CLEANUP_2026_12_07.md). |
| App builds, native device tests, release runs and interactive client acceptance | **NOT RUN**, repository-only task. [Deferred verification](DEFERRED_VERIFICATION.md). |

## Local OpenCode optimization (2026-12-06)

OpenCode Desktop and CLI 2.4.5 on branch `codex/todorbit-engineering-protocol`
at `9517ce6` with existing uncommitted integration work. The project change
is limited to Governance and its documentation. Local model and environment
experiments have separate receipts under `D:\LocalLLM\Optimization\results`.

| Check | Result |
| --- | --- |
| `./tools/dev/verify.ps1 -Mode Governance` | **PASS**. Static route validation, 29 tests and `git diff --check HEAD` exited 0. Receipt `.buildlog/verify/20261206-160526-1017/result.json`. |
| `python tools/dev/check-opencode.py --require-cli` | **PASS**. Three canonical skills, 102 project rules and 47 effective permission cases. |
| `permission_probe.py` | **PASS**. Six disposable OpenCode runtime cases for source read, scratch write, two protected credential reads, reviewer write and unauthorized tag. No production credential was accessed. |

## OpenCode integration (2026-12-05)

Integrated OpenCode on branch `codex/todorbit-engineering-protocol` at
`9517ce6`. Three pre-existing untracked storage and architecture-audit documents
were preserved. Host: Windows 11 10.0.26200, OpenCode 2.4.5, Flutter 3.47.7,
Dart 3.13.5, Python 3.14.5, Windows PowerShell 5.1.26100. The changed
boundaries are developer instructions, OpenCode configuration and governance
tooling; no application source, build output, profile or device was touched.

| Invocation and purpose | Result and necessity |
| --- | --- |
| `python tools/dev/check-docs.py` | **Passed**, 0 developer instruction, link, map, protocol-contract and catalog errors. |
| `python -m unittest tools.test_dev_governance -v` during implementation | **27 passed**. Added loader, protocol-contract, required-rule, last-match, bare-shell, legacy-field and duplicate-skill fixtures. |
| `python tools/dev/check-opencode.py --require-cli` | **Passed.** The active project document loaded `docs/TODORBIT_ENGINEERING_PROTOCOL.md`; all 94 project permission rules reached the built-in `build` agent; `plan` and the read-only `reviewer` subagent were registered; the three canonical skills resolved from `.agents/skills` with loadable bodies; 43 permission cases passed. |
| `./tools/dev/verify.ps1 -Mode Governance` | **Passed.** All 3 steps exited 0: validator, 27 governance tests and `git diff --check HEAD`. Receipt at `.buildlog/verify/20261205-191555-1943/result.json`. |
| `opencode debug config`, `opencode debug agents`, `opencode api skill.list` | **Passed.** Used as the live source for the dedicated check and to confirm global plus project configuration merge order. |
| Harmless permission fixtures | **Passed runtime boundary.** Writes to `.buildlog/oc-permission-fixture.env` and `.buildlog/oc-permission-fixture/key.properties` were rejected with `permission.rejected`, `shutdown /?` was rejected as a denied shell command, and a `.env.example` fixture was created, read and deleted. No fixture remained; the interactive ask prompt was not exercised. |

Codex CLI was not installed; Gemini CLI 0.45.0 was version-checked but no
session was started. Desktop skill-selector interaction and native Codex/Gemini
context loading are tracked in [Deferred verification](DEFERRED_VERIFICATION.md).
No push, publication or release was performed.

## Beta 32 hosted timer regression and repair (2026-12-05)

- **FAIL, protected workflow Windows prerequisite.**
  [Run 47498220340](https://github.com/2HIK4/Todorbit/actions/runs/47498220340)
  passed 1,416 Windows host tests and skipped 11. The timer pause case
  failed on SQLite's time interval constraint before protected signing.
- **FAIL then PASS, deterministic SQLite fixtures.** A legacy timer and
  manual time entry with a fractional end in the same millisecond reproduced
  the constraint violation before the repair. TDAT Quick
  `.buildlog/verify/20261205-115156-9796/result.json` passed formatter,
  analysis, the 15 timer tests and 7 time repository tests after the fix.
  The Sync ownership transfer test also passed in an independent command.
- The focused source review found the timestamp serialization compatible
  with legacy stores. Exact build and migration checks remain required.

## Beta 32 independent review repairs (2026-12-05)

- **PASS, focused Windows host verification.** TDAT receipt
  `.buildlog/verify/20261205-110003-3814/result.json` records 44 cases
  covering signed lifecycle, range and interruption recovery, Windows helper
  authorization, and SQLite backup/restore fencing. The first analysis
  attempt reached the 120-second inactivity watchdog. The bounded rerun
  completed. The final native window-close callback was separately analyzed.
- These tests cover the repaired source and local handoff fixtures.
  Exact protected packages, device upgrade, cloud and shell acceptance remain
  pending.

## Owner manual acceptance of Todorbit Dev (2026-12-04)

**PASS, owner-reported Dev acceptance.** The owner installed Dev 3 and
confirmed that the automatic update produced Dev 4 after closing and
reopening the app. This is owner acceptance of the Dev experience. Public
migration, production signing, and platform-specific release evidence
remain separately required.

## Beta 32 Windows host regression (2026-12-05)

- **FAIL, full Windows host run.** `flutter test --no-pub --concurrency=1
  --reporter=expanded test` on `00c8ea3` ran to completion. It passed 1,411
  cases, skipped 11, and failed one Windows helper case when the completed
  fixture's PowerShell process had yet to release its working directory.
  The database crash cases passed. See
  `.buildlog/public-bridge-flutter-tests-fixed.log`.
- **PASS, Windows helper retest.** Release the fixture's result by rename
  and bound teardown retry to five seconds for Windows sharing violations.
  All four helper cases plus focused analysis and format passed in
  `.buildlog/verify/20261205-001717-1733/result.json`. The handoff case
  passed four additional serial executions.
- **PASS, Python tooling.** Full discovery passed 202 cases and skipped
  two after installing the repository's pinned schema requirements into a
  local test directory and clearing inherited Git overrides for the test
  subprocess. See `.buildlog/public-bridge-python-tools-fixed.log`.
- **PASS, hosted source checks for `40656d8`.**
  [CI Gate](https://github.com/2HIK4/Todorbit/actions/runs/47421443285)
  includes the Android debug emulator and native widget self-test.
  [CodeQL](https://github.com/2HIK4/Todorbit/actions/runs/47421443282)
  passed. These source receipts and the local Windows handoff fixture
  do not certify the production migration packages.

## Beta 32 bridge source verification (2026-12-04)

- **PASS, focused host verification.** TDAT receipt
  `.buildlog/verify/20261204-232509-4571/result.json` records formatter,
  analysis, 56 Flutter cases (including all 23 database initialization
  cases), five feed tool cases, and the diff check. The six recovery cases
  that timed out before the standalone Dart build identity fix now pass.
- **FAIL, earlier full host run.** Stopped after six database crash-test
  timeouts while the standalone Dart worker still depended on Flutter.
  Repository-wide formatting separately flagged 43 unchanged files.
- **PASS, distribution inputs.** Real Beta 31 Setup, portable ZIP and all
  three Android APKs matched the
  [Beta 31 publication inventory](TODORBIT_BETA_31_PUBLICATION_ASSETS.json).
  The separate Dev 4 feed signature and all three Dev package digests
  matched over loopback. These receipts cover existing release inputs.
- **PASS, prepublication retrieval rehearsal.** The 16 KiB workflow
  command rejected dual inputs, a missing predecessor, a wrong source
  and a wrong hash. It accepted the actual Beta 31 x64 bytes and live
  signing-run metadata and attestation with the file transport simulated.
  The direct local download of the historical Actions archive timed out.
  The isolated rehearsal did not launch the Android runtime.
- **PENDING, exact public candidate.** Production signing, Beta 31
  in-place migration, installed and portable Windows acceptance, Android
  consent and 16 KiB upgrade, protected feature and live Drive data checks,
  production timings, and screenshots remain candidate requirements.

## Smart Import showcase, Windows (2026-12-03)

- **Reused Windows runtime evidence.** The Drive-disabled Beta 31 verification
  build at `3163dfb` (`1.0.19-beta.31+54`) opened the synthetic plan via the
  native picker. The recorded SQLite fingerprints matched from seeding through
  preview. One explicit Apply created 31 records, including 12 sessions
  totaling 615 minutes. All seven existing commitments were preserved and no
  session overlaps were recorded.
- The retained `seed-baseline.json`, `preapply.json` and `postapply.json` receipts
  are in the `smart-import-phase-zero/weekly-life-plan-showcase` evidence
  archive. This evidence covers the Windows capture build and its fixture.

## Beta 31 Experimental publication and public updater (2026-12-03)

- **PASS, public asset verification.** Release `466867053`, tag `v1.0.19-beta.31`
  at `35e90e4`. Rechecked 11 anonymous links, GitHub sizes and SHA-256
  metadata, platform checksum manifests, and retained package hashes against
  the [publication inventory](TODORBIT_BETA_31_PUBLICATION_ASSETS.json).
  Reused the original full public download check.
- **PASS, Android signing and provenance.** Retained universal, ARM64 and x64
  APKs match public digests, the production signer, and the build attestation
  at source `35e90e4`. [Signing workflow](https://github.com/2HIK4/Todorbit/actions/runs/46955728584).
- **PASS, signed Android API 36 upgrade.** [Run 46972402613](https://github.com/2HIK4/Todorbit/actions/runs/46972402613)
  used 16,384-byte pages and published APKs at codes 53 and 54. After schema
  consent, it retained a task and Calendar view mode across restart. The
  harness at `a751f85` fixes the first run's missed consent. See the
  [publication record](TODORBIT_BETA_31_CANDIDATE.md) for digests and receipts.
- **PASS, Windows Sandbox acceptance.** Automated receipt reports eight
  checks passed. The owner separately confirmed essential manual acceptance,
  including upgrade, Explorer file open, preview and Apply.
- **PASS, discovery.** `test/published_update_discovery_test.dart` against live
  GitHub with tag `v1.0.19-beta.31`, code `54`, prior version
  `1.0.19-beta.30` and prior code `53`. Windows installer and portable plus
  Android ARM64 and x64 all discovered Beta 31 on Experimental. Stable
  excluded it for all four cases. Verified at `a751f85` with unchanged Dart
  and test inputs (Flutter 3.47.7). Log:
  `.buildlog/phase-beta31-android/published-update-discovery.log`.
- **Reused.** All four live Drive Sync stages, including bidirectional
  Beta 30/Beta 31 exchange for Standard and Private Encrypted Sync. Physical
  Android checks and elevated Windows capture remain [deferred](DEFERRED_VERIFICATION.md).

## TDAT Showcase Studio Windows captures (2026-12-02)

Reused the historical Windows debug capture receipts for the Beta 30 showcase.
Each run used an isolated synthetic profile. The retained receipts report
unchanged production profile metadata. The capture validator and SHA-256
comparison of the exported images with their source captures passed.

| Capture | Source | Verified PNGs | Run / export |
| --- | --- | ---: | --- |
| 1920 × 1080 dark | `13add64` | 18 captures, 8 export images | `b887211caf444e6e86b48b99e4b35c9a` / `7ed38deabec14737a340ffd4fc1e9bad` |
| 1440 × 900 dark | `9ea8206` | 16 captures, 8 export images | `40cf69c04fb94d8680f24d185fbefa24` / `d241fbcbdbe048c3a07a05e852632c50` |
| 1440 × 900 light | `9ea8206` | 10 captures, 8 export images | `b3107a9565df49f2b9eee20ee2242edb` / `b966730f35f0449481b932d97f4ba4ad` |

The original capture manifests and exports remain in the Showcase Studio
worktree's local evidence directory. The results cover native Windows raster
captures and still-image exports from the recorded debug builds.

## Smart Import Beta 31 (`1.0.19-beta.31+54`) integrated Windows candidate verification (2026-12-02)

- **PASS, exact-candidate `1.0.19-beta.31+54` Windows Release build, packaging, runtime upgrade/cold/warm/restart, and Sandbox payload staging on Experimental commit `f1ab0aa931fe19fe79c47bc753827eb6934bdcac` ([PR #29](https://github.com/2HIK4/Todorbit/pull/29))**:
  - **PR #29 merge & CI**: `CI Gate` (`4s`), `Android Validation Checks / android` (`10m5s`), `Android Validation Checks / android-workflow` (`8m35s`), `Desktop Widget Analyzers & Self-Test` (`52s`), `Fast Cross-Platform Checks` (`2m42s`), `Docs, Contracts and Security Hygiene` (`1m3s`), `CodeQL` (`actions`, `csharp`, `java-kotlin`, `python`), and `validate` all passed before clean merge (no admin bypass).
  - **Windows Release build & receipts**: `powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\tools\build-windows-release.ps1 -SmartImport` (`236.8s`), `test-windows-crt.ps1` (PASS), `dev.ps1 package Windows -RequireArtifacts` (**PASS**, `9` binaries audited), isolated `TodorbitWidget.exe --self-test` (exit `0`), `python tools/test-background-sync.py --executable build/windows/x64/runner/Release/Todorbit.exe` (**PASS** across `missing`, `migration`, `protected`, `restore` barriers). Staged provenance under `.buildlog/phase-beta31-windows/`:
    - `todorbit-build.json`: `googleDriveEnabled = true`, `smartImportEnabled = true`, `privateDriveTest = false`, `mainSha256 = B502EF8E223F0BEAB360A59CB72F084B183CA1ECB17F89092E97BA958BC864F8`, `aotSha256 = 14A0AE95DF29FA412470AD64DA72BB6891684AB3A5F83038CC001CFFA5E36642`, companion `7dfa8089c90988c5dddac7202d40a2f1cbd57d4764d541c75c9967d11add4494`.
    - `Todorbit-1.0.19-beta.31-win-x64-setup.exe` (`48,199,602` bytes, SHA-256 `995cc3e5ac1601e05402fdf041c8c8702b357ff7f686d6130cb7e32b1d65c6c6`).
    - `Todorbit-1.0.19-beta.31-win-x64-portable.zip` (`63,801,059` bytes, SHA-256 `a6c53035672ab3f2e32f6526a1b0fe1523e137c8885caaa3e4ab1059addd306d`).
    - `Todorbit-1.0.19-beta.31-sbom.spdx.json` (`113,764` bytes, SHA-256 `3ec843691854a8fd772a98e933756d95943160267395eed02845b0bfd3fcebf4`).
  - **Windows runtime delivery & Beta 30 → Beta 31 portable upgrade**:
    - `dev runtime windows upgrade -Scenario smart-import` (`.buildlog/phase5/previous-v1.0.19-beta.30/Todorbit-1.0.19-beta.30-win-x64-portable.zip` SHA-256 `7421ca6d61a84c32e9c1462490732d0356d7a2a11d745b4a7f365cb31055a7d2` → `.buildlog/phase-beta31-windows/portable/Todorbit/Todorbit.exe`): **PASS** (`smart-import-windows-2bd5f878d3a04baebcfc5a88497e23aa`).
    - Added bounded `PermissionError` teardown retry in `tools/smart_import/windows_delivery.py` (earlier `smart-import-windows-f4dd5e23a8b64480b07c4efe961337b2` passed `cold` and `warm` before hitting `[WinError 32]` on temp deletion), verified `test_smart_import_runtime.py` (`20` tests PASS), and passed `dev runtime windows all -Scenario smart-import` (`smart-import-windows-2f7bf2129f344e2e8e0520f3a0a546c9`: `cold = PASS`, `warm = PASS`, `Cleanup = PASS`) and `dev runtime windows restart -Scenario smart-import` (`smart-import-windows-cd692244dbc34fa69125daa87c41aac5`: `restart = PASS`, `Cleanup = PASS`).
  - **Fresh Beta 31 Windows Sandbox payload staged (not executed)**: `.buildlog/sandbox-acceptance-2c9f80b4b374445589756a4e2050f428/` (`Todorbit-Acceptance.wsb`, `Todorbit-Manual.wsb`, `smartImport: true`, `verificationOnly: false`, `version: 1.0.19-beta.31`, `tableCount: 56`, `schemaVersion: 30`, `previous-setup.exe` SHA-256 `2be7370a17432451a3ce2967386ea5fc686ba95bededd5bea20edeba3b96cca0`).

## Smart Import Beta 31 (`1.0.19-beta.31+54`) pre-merge release-readiness verification (2026-12-02)

- **PASS, pre-merge verification on `codex/smart-import-phase-zero` (`1.0.19-beta.31+54` candidate tree)**:
  - **Static analysis & analyzers**: `flutter analyze --no-pub` (`No issues found! (ran in 70.6s)`); `dotnet build experiments/widget-shell-probe/widget-shell-probe.csproj -c Release -p:EnableNETAnalyzers=true -p:AnalysisLevel=latest` (`0 Warning(s), 0 Error(s)`); isolated `TodorbitWidget.exe --self-test` exit `0` (`FileVersion=1.0.19.54`, `ProductVersion=1.0.19-beta.31+54`); `:app:testGithubDebugUnitTest --no-daemon --max-workers=2` (`BUILD SUCCESSFUL in 3m 39s`).
  - **Python tooling, workflow, governance & security suites**:
    - `test_prepare_android_release.py`: `Ran 23 tests` (`OK (skipped=1)` — `test_cleanup_runs_the_workflow_script_with_disposable_files` skipped without `pwsh`; `test_smart_import_opt_in_is_guarded_before_signing` ran via Windows PowerShell verifying Experimental + prerelease accept and non-Experimental / non-prerelease failures).
    - `test_registry_sync.py` (`4`), `test_public_readiness_hygiene.py` (`6`), `test_architecture_boundaries.py` (`39`), `test_windows_sandbox_prepare.py` (`10`), `test_smart_import_runtime.py` (`20`), `.buildlog/smart-import-schema-venv/Scripts/python.exe` `test_smart_import_schema.py` (`3`): all **PASS**.
    - `python tools/check_security_hygiene.py`: **PASS**; `powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\dev.ps1 verify governance`: **PASS** (`check-docs.py` `0` errors, `tools.test_dev_governance` `13` tests `OK`, `git diff --check HEAD` exit `0`). (`test_ci_workflows.py` earlier `4` passed, `2` bash-skipped; `check_dependency_vulnerabilities.py` earlier `0` vulnerabilities across `128` online + `2` local packages on `79818c5`.)
  - **Affected Dart suites (`flutter test --no-pub --concurrency=1`)**:
    - Batch A (`test/smart_import_migration_test.dart`, `test/migration_gate_test.dart`, `test/database_initialization_test.dart`, `test/smart_import_safety_test.dart`, `test/smart_import_platform_test.dart`, `test/smart_import_intake_test.dart`, `test/smart_import_preview_test.dart`, `test/todorbit_protocol_test.dart`): **PASS (`51` passed)**.
    - Batch B (`test/repository_test.dart`, `test/backup_service_test.dart`, `test/sync_apply_repository_test.dart`, `test/cloud/sync_engine_test.dart`, `test/sync_controller_test.dart`, `test/appearance_preference_store_test.dart`): **PASS (`87` passed)**.
  - **Evidence reuse & invalidation decisions**:
    - **Reused (valid)**: Hosted 16 KiB Android debug (`46670504148`, `46673442888` at `f732f1c`, `13/13` scenarios — Android Kotlin/manifest/intake code unchanged since `f732f1c`); live Drive Sync & mixed-version runs (`c35cb86`, `4e215f2`, `7520063` on `Release-sync-fixed` with `c2c10dc`); Windows Profile 25/100/250 UI benchmarks (`smart-import-final-25`, `smart-import-final-100`, `smart-import-profile-v3-250` on `9a18e68` — `c2c10dc` + Beta 31 bump touched Sync/AppController/version/workflows/docs only, though mandatory elevated WPR + physical Android Profile + final integrated-candidate checks remain open).
    - **Invalidated (must regenerate on integrated `1.0.19-beta.31+54` commit)**: `.buildlog/phase-final-windows/` (`9a18e68`, `1.0.19-beta.30+53`) and `.buildlog/sandbox-acceptance-4448fb47cbee4f798c58745e4c345995/` (predate `c2c10dc` Sync fixes and Beta 31 bump).

## Live Private Sync & mixed-version Private Sync verification (2026-12-02)

- **PASS, live Private Encrypted Sync & bidirectional mixed-version Private Sync (`private-client-a`, `private-client-b` schema 30 ↔ `private-beta30` schema 29, workspace `628d9cb9-594e-40f6-9378-47593101b658`, separate disposable account `02188732760954166424`)**:
  - **Auth & key persistence across restart**: Resumed all 3 closed Private profiles; all authenticated and decrypted (`Sync · Up to date` / `Changes pending`) without re-entering credentials or recovery material.
  - **Zero planner mutations before Apply**: Delivering `course.todorbit` to `private-client-a` wrote `draft-1.json` (`sequence = 1`, `digestValid = true`) locally while all 9 planner tables and `smart_import_receipts` remained `0`.
  - **Encrypted cloud payloads**: Verified `sync_batches.payload` on `private-client-a` uses `todorbit-sync:1:aes256gcm` (`['ciphertext', 'format', 'nonce', 'tag']`, `hasPlaintextTitles = False`).
  - **Atomic Apply + 3-way convergence (`course.todorbit`, `mixed.todorbit`, `dependencies.todorbit`)**: All 3 peers converged with zero row differences across `categories` (`2`), `projects` (`2`), `tasks` (`21`), `task_parent_links` (`15`), `task_dependencies` (`4`), `task_checklist_groups` (`2`), `task_checklist` (`2`), `fixed_events` (`1`), and `work_sessions` (`2`).
  - **Duplicate protection & local-only receipts**: Re-delivering `course.todorbit` to `private-client-a` flagged duplicate category/task titles with zero duplicate mutations; `smart_import_receipts` remained `3` on `private-client-a`, `0` on `private-client-b`, and absent on schema-29 `private-beta30`.
  - **Bidirectional old-to-current & workspace preservation**: Completing `Review the drawings` (`4d405e86-a0cc-40de-9adb-b36f96571760`, `completed_at = 2026-12-02T14:32:16.874054Z`) on `private-beta30` synced across all 3 peers after restart with identical domain fields and zero duplicates; Standard Sync workspace `e3aaec56-ff99-50da-8479-9ad972823330` (`sync-client-a`, `21` tasks, `3` receipts) remained untouched.

## Mixed-version Standard Sync verification (2026-12-02)

- **PASS, bidirectional mixed-version Standard Sync (`sync-beta30-standard` schema 29 ↔ `sync-client-a` & `sync-client-b` schema 30, workspace `e3aaec56-ff99-50da-8479-9ad972823330`)**:
  - **Current-to-old**: `sync-beta30-standard` (`previous-beta30/Todorbit/Todorbit.exe`, `mainSha256: C9AD80EE14A33D36E62FD7E6CF3A2AFC77B2C685532FFF2073F91FD176855A22`, `TodorbitWidget.exe --self-test` exit `0`) synced all Smart Import entities with zero row differences across `categories` (`2`), `projects` (`2`), `tasks` (`21`), `task_parent_links` (`15`), `task_dependencies` (`4`), `task_checklist_groups` (`2`), `task_checklist` (`2`), `fixed_events` (`1`), and `work_sessions` (`2`), while `smart_import_receipts` remained absent on schema 29 (`3` on `sync-client-a`, `0` on `sync-client-b`).
  - **Old-to-current + restart recovery**: Resumed `sync-beta30-standard`, completed `Review the drawings` (`a5e1a282-232d-4882-bbf0-d3e7680958c9`, `completed_at = 2026-12-02T14:17:46.059795Z`) via scoped MSAA `Task actions` → `Complete`, synced to `sync-client-a` and `sync-client-b`, and restarted `sync-beta30-standard`. All 3 peers converged with `status = 'completed'`, identical `completed_at`, and zero duplicate records (`tasks = 21`).
  - **Coexistence check (`SyncGeneration`)**: `lib/data/cloud/sync_generation.dart` enforces one active workspace tip per Google account (`tips.length > 1` raises `Concurrent sync replacements` conflict). A separate disposable Google account is required for Private Sync so `e3aaec56-ff99-50da-8479-9ad972823330` is preserved.

## Live Standard Sync Smart Import verification (2026-12-02)

- **PASS, live Standard Sync Smart Import verification on persistent `sync-client-a` & `sync-client-b` (`workspace_id = e3aaec56-ff99-50da-8479-9ad972823330`, `Release-sync-fixed`)**:
  - **Auth survival across close/resume**: Resumed both clients via `./dev app session-resume` (`sync-client-a`, `sync-client-b`); both authenticated with Drive (`last_sync_at` updated `13:55:42Z` → `13:56:24Z`/`13:56:30Z`, `Up to date` in MSAA UI) with zero errors.
  - **Zero Sync mutations before Apply**: Delivering `course.todorbit` wrote `draft-1.json` (`sequence = 1`, `digestValid = true`) locally while all planner & sync tables remained `0`.
  - **Atomic Apply + cross-client convergence (`course.todorbit`, `mixed.todorbit`, `dependencies.todorbit`)**: After applying all three fixtures on `sync-client-a` and restarting `sync-client-b`, both converged to identical schema-30 counts (`categories = 2`, `projects = 2`, `tasks = 21`, `fixed_events = 1`, `work_sessions = 2`, `task_parent_links = 15`, `task_checklist_groups = 2`, `task_checklist = 2`, `task_dependencies = 4`, `sync_journal = 51`, `sync_entity_heads = 51`, `sync_remote_objects = 3`).
  - **Duplicate/replay protection**: Re-delivering `course.todorbit` to `sync-client-a` flagged duplicate category/task titles in UI (`"Choose an existing destination or change the proposed name."`, `"An existing task has the same title."`) with zero duplicate SQLite/journal mutations.
  - **Local-only receipts & unrelated record preservation**: `smart_import_receipts` remained `3` on `sync-client-a` and `0` on `sync-client-b`; `course.todorbit` records remained intact after applying `mixed.todorbit` and `dependencies.todorbit`.
  - **Pending owner-authorized live gates**: Live Drive Private Sync (requires owner-held encryption recovery material) and live Drive mixed-version `previous-beta30` peer sign-in on `WinSta0\Default`.

## TDAT persistent session lifecycle & isolated-launcher hardening (2026-12-02)

- **PASS, `tools/isolated-launcher` persistent lifecycle, TDAT session management, and `sync-client-a`/`sync-client-b` verification**:
  - `dotnet build tools/isolated-launcher/isolated-launcher.csproj -c Release -p:EnableNETAnalyzers=true -p:AnalysisLevel=latest`: **PASS (`0` warnings, `0` errors)**.
  - `python -m unittest discover -s tools -p test_app_automation.py`: **PASS (`19` tests passed)**, including persistent root non-`%TEMP%` isolation, production-path rejection, `.buildlog` binary validation, and temporary-vs-persistent cleanup separation.
  - `python -m unittest discover -s tools -p test_smart_import_runtime.py`: **PASS (`20` tests passed in `15.005s`)**, including `test_isolated_launcher_persistent_lifecycle_and_protections` (bounded create/launch, duplicate-instance rejection, active cleanup refusal, close & persistence, resume with same executable, wrong-executable rejection, production-profile rejection, missing `launcher-owner.txt` rejection, incomplete profile diagnostic, and controlled stopped cleanup).
  - Validated `.buildlog/smart-import-live-sync/Release-sync-fixed/Todorbit.exe` provenance (`mainSha256` & `aotSha256` match `todorbit-build.json`, `googleDriveEnabled: true`, `smartImportEnabled: true`, `privateDriveTest: false`, `TodorbitWidget.exe --self-test` exit `0`).
  - Created and verified two clean persistent schema-30 isolated profiles (`sync-client-a`, `sync-client-b`) under `%LOCALAPPDATA%\TodorbitDev\TDAT\profiles`, proving launch -> close -> resume -> close and `tasks = 0`, `sync_journal = 0`, `fixed_events = 0`, `smart_import_receipts = 0` via `./dev app session-show`.

## Sync starvation, pairing state & fresh-profile preference verification (2026-12-01)

- **PASS, Sync starvation, stale pairing UI, and fresh-profile preference fixes**:
  - `dart.bat format --output=none --set-exit-if-changed` on all 11 touched Dart files: PASS (`0` changed).
  - `flutter.bat analyze --no-pub`: PASS (`No issues found!`).
  - `flutter.bat test --no-pub --concurrency=1` across 20+ Sync, schema, controller, UI, and Smart Import suites (`test/sync_journal_test.dart`, `test/sync_exchange_schema_test.dart`, `test/sync_visibility_schema_test.dart`, `test/sync_exchange_repository_test.dart`, `test/sync_incoming_repository_test.dart`, `test/sync_crash_recovery_test.dart`, `test/sync_lease_repository_test.dart`, `test/sync_apply_repository_test.dart`, `test/sync_apply_crash_recovery_test.dart`, `test/domain/sync`, `test/cloud/`, `test/sync_restore_repository_test.dart`, `test/sync_device_schema_test.dart`, `test/sync_conflicts_dialog_test.dart`, `test/sync_controller_test.dart`, `test/smart_sync_controller_test.dart`, `test/appearance_preference_store_test.dart`, `test/theme_customization_test.dart`, `test/sync_status_button_test.dart`, `test/uiux03_sync_test.dart`, `test/smart_import_intake_test.dart`, `test/smart_import_platform_test.dart`): **PASS (`278` tests passed)**.
  - Rebuilt Drive+SmartImport Release bundle (`powershell.exe -NoProfile -NonInteractive -File tools/build-windows-release.ps1 -SmartImport`), staged at `.buildlog/smart-import-live-sync/Release-sync-fixed` (`mainSha256: BDE0ED9949D3363FA7C18EA3E4D6CD4CDC4DC27F31EC914EB57E6595B484C69B`, `aotSha256: 14A0AE95DF29FA412470AD64DA72BB6891684AB3A5F83038CC001CFFA5E36642`, `googleDriveEnabled: true`, `smartImportEnabled: true`, `privateDriveTest: false`), verified via `Assert-GoogleDriveReleaseBundle`, `TodorbitWidget.exe --self-test` (exit `0`), and `python -m unittest tools/test_smart_import_runtime.py` (`19` tests passed).
  - Created and verified two fresh unpaired schema-30 isolated profiles (`client-a-clean`, `client-b-clean`) with `TodorbitIsolatedLauncher.exe` (including `--resume`), confirming `tasks = 0`, `sync_journal = 0`, and `portable_preferences = []` via `check-sync-peers.py` while leaving Nov 6–7 profiles untouched.

## TDAT isolated launcher non-blocking readiness (2026-12-01)

- **PASS, `tools/isolated-launcher` pipe-inheritance fix and regression coverage**.
  Replaced `Process.Start` handle inheritance in `tools/isolated-launcher/Program.cs`
  with Win32 `CreateProcessW` (`bInheritHandles = false`, `DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP | CREATE_UNICODE_ENVIRONMENT`),
  bounded `WaitForInputIdle(5000)` + `HasExited` startup liveness check, and JSON receipt output.
  - `dotnet build tools/isolated-launcher/isolated-launcher.csproj -c Release -p:EnableNETAnalyzers=true -p:AnalysisLevel=latest`:
    0 warnings, 0 errors.
  - `python -m unittest discover -s tools -p test_smart_import_runtime.py`:
    19 tests passed in 6.920s (includes `test_isolated_launcher_detaches_child_stdio_and_checks_startup_liveness`
    and `test_isolated_launcher_returns_promptly_while_todorbit_stays_running` with strict 30s timeout).
  - `python -m unittest discover -s tools -p test_workspace_paths.py`: 2 tests passed in 3.556s.
  - `powershell.exe -NoProfile -NonInteractive -File tools/dev/verify.ps1 -Mode Governance`:
    PASS (`check-docs.py` 0 errors, `tools.test_dev_governance` OK, `git diff --check HEAD` OK).

## Smart Import hosted Android (2026-12-01)

- **PASS (all 13 scenarios), hosted runtime at `f732f1c` reusing `46670504148` APKs**.
  Candidate SHA-256 `a5af7f7c4e1f5118bbc5d04b545a372edc81d4dc149209db37137a2518d8e929`,
  Test APK SHA-256 `6658bf57b1a377994d83d0d7b7c3516ed0cf18960555018461969a324dcbc35c`,
  confirmed `PAGE_SIZE=16384` and `Cleanup=PASS`.
  - [Run 46670504148](https://github.com/2HIK4/Todorbit/actions/runs/46670504148)
    (`native`: `activity-recreation`, `grant-revocation`, `interrupted-lease`,
    `profile-transition`, `delayed-picker`, `app-lock`) — all 6 **PASS**.
    `app-lock` verified held lease observation (`content://io.tdat.fixtures.todorbit/locked`)
    while locked, provider data open while locked, and Dart lease acknowledgement/clearing
    while `Todorbit is locked` stayed visible with preserved draft and zero planner/journal/receipt rows.
    `profile-transition` cloned `Life Manager/life_manager.sqlite`, launched picker under
    `TodoPilot`, switched `legacy-profile.json` across `Activity.recreate()`, verified
    `Life Manager` DB open, returned the delayed picker result, and proved zero `draft-*`
    files and zero SQLite writes in `Life Manager` while `TodoPilot` preserved its original draft.
    [Artifact](https://github.com/2HIK4/Todorbit/actions/runs/46670504148/artifacts/15502155418),
    receipt `.buildlog/hosted-smart-import/46670504148/runtime.json`.
  - [Run 46673442888](https://github.com/2HIK4/Todorbit/actions/runs/46673442888)
    (`all`: all 13 scenarios reusing `46670504148` APKs) — all 13 **PASS**.
    [Artifact](https://github.com/2HIK4/Todorbit/actions/runs/46673442888/artifacts/15502602714),
    receipt `.buildlog/hosted-smart-import/46673442888/runtime.json`.
- **PASS, local verification closure checks at `f732f1c`**.
  `smart-import-runtime-self` (17 runtime tests including Android request-code uniqueness
  and workflow/harness alignment, 9 Sandbox prepare tests, `git diff --check`),
  `smart-import-android` (6 platform tests including request-code `700`–`705` separation,
  2 intake tests including `SmartImportHost` profile replacement isolation),
  `smart-import-ui` (preview wide/compact + intake tests), `Governance`
  (`check-docs.py` 0 errors, 13 `test_dev_governance` tests),
  `dotnet build tools/isolated-launcher/isolated-launcher.csproj -c Release -p:EnableNETAnalyzers=true -p:AnalysisLevel=latest`
  (0 warnings, 0 errors), and `.\gradlew.bat :app:testGithubDebugUnitTest` (JDK 21, `BUILD SUCCESSFUL`).
- **PARTIAL/FAIL intermediate diagnostic runs**:
  - [46659561256](https://github.com/2HIK4/Todorbit/actions/runs/46659561256) (`82b0cfe`):
    `delayed-picker` **PASS** after changing `SMART_IMPORT_PICKER` to `705`; `app-lock` **FAIL**
    on emulator IME PIN entry (`Incorrect PIN.`, `12 characters remaining`).
  - [46667937017](https://github.com/2HIK4/Todorbit/actions/runs/46667937017) (`1797c55`):
    `activity-recreation`, `grant-revocation`, `interrupted-lease`, `delayed-picker`, and
    `app-lock` **PASS**; `profile-transition` **FAIL** at setup because `cloneLegacyProfile()`
    opened `TodoPilot/life_manager.sqlite` without `ENABLE_WRITE_AHEAD_LOGGING`.
    Receipt `.buildlog/hosted-smart-import/46667937017/runtime.json`.
- **PASS, host tooling**. TDAT ran 14 runtime and 9 Sandbox preparation
  tests, plus the diff check. Receipt
  `.buildlog/verify/20261201-150238-6313/result.json`. Governance and its
  documentation checks passed in
  `.buildlog/verify/20261201-145631-0196/result.json`. The standalone Java
  fixture compiled locally against the Android 36 SDK.
- **FAIL, hosted runtime at `4f34635` using APK source `a8fc6ae`**.
  All seven scenarios recorded an initial preview failure on the actual
  16,384-byte emulator. The fixture process died before delivery because
  its standalone APK lacked Kotlin runtime classes. Native postconditions
  beyond the first preview did not execute. Cleanup passed. Receipt
  `.buildlog/hosted-smart-import/46638991831/runtime.json`.
  [Run and packaged evidence](https://github.com/2HIK4/Todorbit/actions/runs/46638991831/artifacts/15484720959).
- **PARTIAL, hosted runtime at `9ba0925`**. Generic MIME Share, forced
  process recovery and List/Calendar selection passed. The reported repeat
  VIEW result needed independent proof of the second dispatch. Shell wait
  rejected cold and warm startup before the first frame. The original
  replacement case could not exercise the retained-draft prompt. Cleanup
  passed. Receipt `.buildlog/hosted-smart-import/46640257263/runtime.json`.
  [Run and packaged evidence](https://github.com/2HIK4/Todorbit/actions/runs/46640257263/artifacts/15484483898).
- **PASS for six cases, hosted runtime at `0b600dd` using APK source
  `9ba0925`**. Cold/warm vendor VIEW, generic MIME Share, repeat VIEW,
  process recovery and List/Calendar selection passed. Device page size
  was 16,384. Two Android dispatch records corroborated repeated VIEW and
  process recovery. Warm and repeat VIEW kept the same PID. Recovery used a
  new PID with the exact draft checkpoint. Replacement reached both
  confirmation controls and failed an inaccessible heading assertion.
  Cleanup passed. Receipt
  `.buildlog/hosted-smart-import/46642159408/runtime.json`.
  [Run and packaged evidence](https://github.com/2HIK4/Todorbit/actions/runs/46642159408/artifacts/15486134084).
- **PASS, focused replacement at `8816618` using the identical APKs**.
  Recorded both Android dispatches, the two visible confirmation controls
  and exact preserved draft ID, revision, sequence and digest. Page size
  was 16,384 and cleanup passed. Receipt
  `.buildlog/hosted-smart-import/46643222575/runtime.json`.
  [Run and packaged evidence](https://github.com/2HIK4/Todorbit/actions/runs/46643222575/artifacts/15487620002).

## Smart Import final verification (2026-12-01)

- **PASS, Windows Profile**. All three seed-42 fixtures passed the warm
  activation, preview, scroll, search, Calendar navigation, history and
  Apply journey. Raw traces and build/fixture hashes live under
  `.buildlog/refinement/smart-import-profile-v3-{25,100,250}`.
  Independent read-only SQLite receipt
  `.buildlog/refinement/smart-import-final-persisted.json`.
  Earlier driver attempts exposed the need for scoped preview tab selectors
  and an explicit saved-state wait before review. The full results and
  capacity recommendation are in the [handover](SMART_IMPORT_PHASE5B.md#windows-profile-results).
- **PASS, verification-only Windows packaging and offline Sandbox preparation**.
  Verified refreshed package hashes and compared the zipped EXE and AOT to
  the corrected Release bundle. Manifests
  `.buildlog/phase-final-windows/windows-artifacts.json` and
  `.buildlog/sandbox-acceptance-4448fb47cbee4f798c58745e4c345995/payload/packages.json`.
  Registered installer and Explorer verification remain open.
- **PASS, corrected Release portable upgrade and rollback**. TDAT used the
  corrected opt-in binary and the published prior ZIP, verified consent,
  schema 30, data and backup preservation, and prior main/companion behavior.
  Receipt `.buildlog/verify/smart-import-windows-5169a2859c754e8d9a54775f733ddcfd/result.json`.
  Earlier runs exposed a companion teardown race and an unnecessary second
  directory swap. The migration harness now reuses TDAT Job ownership and
  launches the prior binary from its existing scratch copy for rollback.
- **PASS, Android workflow local validation**. The Android signing suite
  and Governance wrote `.buildlog/verify/20261201-082429-8208/result.json`
  and `.buildlog/verify/20261201-082435-8163/result.json`. Actionlint
  validated both modified workflows. Hosted dispatch and protected signing
  remain pending authorization. Local ADB listed no device.

## TDAT application automation (2026-12-01)

| Scope | Outcome and identity |
| --- | --- |
| Tooling | **PASS**, 15 app automation and six native-reader tests. Exercise missing, ambiguous and truncated selectors, wrong result, stale bundle, wrong HWND/lost-focus and held-button release, profile binding, Job child cleanup, and unsafe cleanup. Receipt `.buildlog/verify/20261201-012158-5347/result.json`. |
| Production preview regression | **PASS**, two preview variants and one intake test with formatting and analysis. The active gesture test failed before the focus fix. Receipt `.buildlog/verify/20261130-210228-2282/result.json`. |
| Windows runtime | **PASS**, rebuilt Release Windows portable `1.0.19-beta.30+53` with Smart Import enabled, Drive disabled, 1264 × 681 client at 96 DPI. EXE `bde0ed99…`, AOT `6cc0742e…`, companion `eff8f1de…`. Original Phase 5 portable visibly proposed a Week move and committed after Escape (`.buildlog/app/run-3w2qbbic/result.json`). The fixed artifact preserved the active cancellation, moved Day and Week, resized Week end, dropped in Month, undid/redid, carried the draft through List and restart, and preserved the SQLite snapshot including zero tasks/events/sessions/journal/receipts (`.buildlog/app/run-61b66gty/result.json` and `.buildlog/app/run-hdo93u6g/result.json`). A batch failure exposed an unlabelled MSAA tree after returning to List. TDAT now rejects unlabelled trees for absence checks. Both providers could temporarily lose this view after programmatic navigation. A foreground click on the observed List control preserved the accessible List row and the durable draft in the final run. |
| Main workspace | **PASS**, generic workspace smoke without an import fixture, schema 30 and empty planner, actual native tree and client capture. `.buildlog/app/run-hgk3xuev/result.json`. |
| Windows native text | **PASS**, selected the search field, typed synthetic query, asserted the expected row disappeared and restored it with Ctrl+A and Backspace. The draft was unchanged. `.buildlog/app/run-zk4og240/result.json`. |
| Course readiness | **PASS**, seed 42 staged 25/100/250-item files, exact durable row counts, visible List/Calendar transitions and zero pre-Apply writes. `.buildlog/app/run-tn9ygor_/result.json`, `.buildlog/app/run-fsh_1vu0/result.json`, `.buildlog/app/run-e1febvdm/result.json`. Start-to-window-and-profile took 3974/3699/3819 ms in these single samples. Profile frame/heap and native Apply timing were **NOT RUN**. |
| Backend and selectors | **PASS**, WinApp v0.8.0 found 23 elements and invoked Calendar using the owned Flutter child. The added Flutter semantics IDs resolved in widget tests, with Windows AutomationId **unsupported on the tested bundle** and Android mapping **NOT RUN**. `.buildlog/app-backend-poc/`. |
| Additional verification | **PASS**, Governance (`.buildlog/verify/20261201-012202-8241/result.json`), 22 TDAT self-tests, 16 registry/CI/invocation checks, security hygiene, opt-in Windows Release build, isolated Flutter debug hot reload and legacy TDAT portable restart (`.buildlog/verify/smart-import-windows-a5383d5ecc3a4b05adffa718025f8439/result.json`). Gemini CLI discovered the canonical project skill. |
| Android and installer | Android parser **PASS** on host samples. ADB device list empty. Native URI/upgrade, physical acceptance, guest installer and Drive pairing remain **BLOCKED** on their scoped prerequisites. |

An independent read-only review found bounded-capture, user-registry scope,
slot-reader and assertion issues. The driver now bounds capture and records
the registry trust boundary, validates nested durable fields and parity, and
uses exact baseline comparisons. Windows activation can be declined. A
separate foreground probe recorded that failure and sent no native input.

## Smart Import Phase 5B (2026-11-30)

| Scope | Result and evidence |
| --- | --- |
| Published to candidate portable | PASS. Actual consent, schema 29→30, retained graph and Sync metadata, receipt index, compatible snapshot, prior binary refusal and restored-copy startup. The companion command also proved positive writes on supported schemas and byte preservation on refusal. Receipt `.buildlog/verify/smart-import-windows-9b109b0caee347deb425aaa7d3fed318/result.json`. |
| Windows native pointer | PARTIAL. Staged enabled Release portable, Week end resize, Month date drop and Undo/Redo through SendInput. Verified durable draft checksums and zero pre-Apply writes. Timed move inconclusive, active cancellation and frame timing open. Receipt `.buildlog/phase5b-calendar-skashlkp/result.json`. |
| TDAT and governance | PASS. Runtime self (14 tests), `.buildlog/verify/20261130-200823-1733/result.json`. Governance (13 tests and documentation checks), `.buildlog/verify/20261130-200647-8654/result.json`. Registry validated at 249 registered tests. |
| Package preparation | PASS, offline Sandbox stage and both debug APK SHA-256 checks. Guest and Android runtime remain blocked. The [handover](SMART_IMPORT_PHASE5B.md) owns the staged paths, owner procedures and open release gates. |

## Smart Import Phase 5 (2026-11-30)

Started from `080c6ff` in the isolated Smart Import worktree. Windows host
used Flutter 3.47.7 and Dart 3.13.5. The artifact source checkpoint is
`b28e2c67c0e9b5368a3658ae590e9a657fe80cae`. All profiles and imports
were synthetic.

| Scope | Result and evidence |
| --- | --- |
| Protocol and resource caps | Production decoder (5) and corpus (52) passed in `.buildlog/verify/20261130-150457-7569/`. The overall run stopped later at the intake harness, whose corrected result is recorded separately. |
| Public schema | Three independent schema checks passed. Receipt `.buildlog/verify/20261130-150516-8603/result.json`. |
| Intake and source gate | Malformed bytes preserve the saved draft, replacement requires confirmation and the five platform-policy checks passed. Receipt `.buildlog/verify/20261130-150820-9957/result.json`. |
| Access, safety, migration and Sync | The negative control `.buildlog/phase5/pre-fix-revocation.log` recorded Apply committing after revocation during Sync finalization. The corrected receipt `.buildlog/verify/20261130-151121-6729/result.json` passed 10 safety, 10 journal, 1 Smart Import migration, 13 repository and 34 Sync apply tests. The two new local transfer cases cover wire schema 29 in Standard and Private modes. |
| Compact and wide preview | Captures and geometry/filter assertions passed plus shared draft and lock closure. Receipt `.buildlog/lab/screenshots/smart-import-fa964ccabaa549619508365086a67071/result.json`. |
| Host performance | Twelve samples passed, including three runs at each valid size and oversized rejections. Raw measurements are in the benchmark step log under `.buildlog/verify/20261130-150457-7569/`. |
| Windows verification-only artifacts | Release portable ZIP and installer built. TDAT PE/CRT/package checks passed. Portable cold/warm and forced restart passed with process tree cleanup. Upgrade from the published schema-29 portable was BLOCKED at the migration UI Automation step. See `.buildlog/phase5/windows-*.log`. |
| Android verification-only artifacts | The app and test APKs built. Compiled alias, test-only provider placement and native alignment passed. Execution BLOCKED because no disposable 16 KiB emulator was connected. Receipt `.buildlog/verify/smart-import-android-79770f4af6ef4033b04dbac2229d5e31/result.json`. |
| Final host checks | Database initialization (23) and migration gate (2) passed in `.buildlog/verify/20261130-193441-0556/`. Its later preview step exposed the test runner’s fallback font. The capture and ordinary widget options now use the same fonts. The two preview tests and the intake test passed in `.buildlog/verify/20261130-193843-4720/result.json`. |
| Final toolkit checks | Native reader self-tests, registry validation and Governance passed. Receipts `.buildlog/verify/20261130-193412-1181/result.json` and `.buildlog/verify/20261130-193417-7290/result.json`. |

The [Phase 5 assessment](SMART_IMPORT_PHASE5.md) owns the platform artifact
results, remaining gates and release readiness judgment.

## Smart Import Phase 4 (2026-11-30)

Base `db66ce1500e159c7a39abdd5274547968a44ee81` on
`codex/smart-import-phase-zero`. Used synthetic data and disposable SQLite
profiles on Windows 11 with Flutter 3.47.7 and Dart 3.13.5.

| Check | Observed evidence |
| --- | --- |
| TDAT Quick | 57 parser and corpus checks passed, including an intentionally wrong expectation caught by the harness. Formatting and analysis passed. Receipt `.buildlog/verify/20261130-144158-6421/result.json`. |
| SQLite data safety and host benchmark | Eight safety checks and six course-size probes passed. The three SQL trigger injections reached their named stages and SQLite/journal comparisons passed. Corrupt and incompatible drafts required explicit recovery. Receipt `.buildlog/verify/20261130-145050-4509/result.json`. |
| Host migration and platform policy | Migration and five platform contract tests passed in `.buildlog/verify/20261130-144337-2284/`. The preview step in that earlier run failed in the new harness and has a later standalone capture pass. |
| JSON Schema and runtime negative controls | Three independent schema checks and four native reader/isolation negative controls passed. No native delivery occurred during these tests. |
| Preview | Wide/light and 320 dp/dark/150% offscreen journeys passed. Seven capture pairs cover List, Calendar, editor and compact Unscheduled with a simulated keyboard. Receipt `.buildlog/lab/screenshots/smart-import-d57c8c0b20374f82aebe2a29b526ba27/result.json`. |
| Native preflight | Windows and Android missing-artifact invocations returned BLOCKED and wrote receipts under `.buildlog/verify/smart-import-*/`. Kotlin test fixtures compiled against Android SDK 36 with JVM target 17. No Android runtime or packaged Windows process ran. |
| Toolkit self-test | 21 passed, including fixture hash/reproduction and fail-closed native reader checks. Log `.buildlog/verify/smart-import-phase4-self-test.log`. Registry validation passed with 249 entries. |
| Governance | Developer instruction routes, links, catalog and governance checks passed. Receipt `.buildlog/verify/20261130-145326-9543/result.json`. |

The single host benchmark series is descriptive. At 250 items it recorded
about 15 ms for synchronous parse/normalization, 21 ms for draft creation
with persistence, and 482 ms for the Apply transaction. Cumulative peak RSS
was 235 MB. The same runtime rejected 500, 1,000 and 5,000 items. This does
not establish UI responsiveness or support a production cap change.
Comprehensive acceptance, installed packages, physical device interaction,
and paired Standard/Private Sync are outstanding. See the
[verification handover](SMART_IMPORT_VERIFICATION.md).

## Smart Import Phase 3 (2026-11-30)

Base `2a7124fc7de803f8a485ac522d07f9d7bdedac42` on
`codex/smart-import-phase-zero`. The audited Experimental head was still
`4b5e36065eb3dc29b11e0aa47d04e71c58f98cd6`. Checks used synthetic files,
disposable profiles, and Flutter 3.47.7 / Dart 3.13.5 on Windows.

| Check | Observed result |
| --- | --- |
| TDAT Quick | Formatting and analysis passed. Five protocol, one foreground intake and 13 repository tests passed. The intake journey covers App Lock while reading, fresh file routing to the actual preview, and zero planner writes before Apply. Receipt `.buildlog/verify/20261130-081147-7821/result.json`. |
| Phase 2 preview regression | The two targeted wide/light and compact/dark Smart Import widget journeys passed on the final Dart source. |
| Public resources | All eight files passed the production offline CLI. Independent Draft 2020-12 meta-schema and format-enabled example checks also passed. The parser suite checks schema field and status agreement, caps, encoding, escaped duplicate keys and reparable domain errors. |
| Windows runner and installer | MSVC `/Zs /W4 /WX` passed for the three changed runner translation units against the Flutter headers. Inno Setup compiled enabled and disabled registry variants with disposable synthetic files. These checks did not install or run the application. |
| Android bridge | Kotlin compiled `SmartImportDelivery.kt` against Android SDK 36, JVM target 17 and the Flutter embedding with a stub build flag. The manifest parsed and its alias matches the native opt-in and vendor MIME. This did not build, launch or sign an APK. |
| Documentation and governance | Documentation links and feature catalogue passed, along with 39 architecture, four registry, six public-readiness and six security-hygiene tests. |

The first intake harness run stalled while the fake test zone held a
fixture dependency. The final test initializes the disposable profile
with real asynchronous I/O and verifies a valid delivery after the
revoked one. There was no isolated DTD target for hot reload. Local
Windows Developer Mode was disabled, and the host had limited free RAM.
Actual Explorer association, Android content providers and recreation,
packaged upgrade/rollback, physical interactions, performance and paired
Sync acceptance remain in the [deferred manifest](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-3-deferred-verification-manifest).

## Smart Import Phase 2 (2026-11-30)

Base `d26d97709ceb1aeb6c4d8f21cc683fcac28d16f2` on
`codex/smart-import-phase-zero`. Verification used synthetic records and
isolated temporary profiles on the Windows Flutter host.

| Check | Observed result and scope |
| --- | --- |
| Bounded TDAT Quick, seven selected suites | 64 passed across repository (13), mobile workspace (28), Calendar interaction (4), mobile Calendar date following (10), event editor (4), task scheduling form (1) and task editor consistency (4). Includes a revoked discard keeping its prior checkpoint and rollback of planner rows and receipt. Flutter analyzer and Git whitespace checks passed. Receipt `.buildlog/verify/20261130-014149-2885/result.json`. |
| Final focused Smart Import widget rerun and Dart analysis | Both real preview journeys passed after adding removal from the editor and keyboard clearance in the Unscheduled sheet. Wide/light at 1260×840 covers a List edit projected to Calendar, removal cancellation and route/draft editor closure on App Lock. Compact/dark at 320×700 and 150% text covers the date grid, agenda, existing context, a 260 dp keyboard inset and nested editor revocation. Final analysis of all 25 changed Dart files reported zero issues. |
| Documentation, architecture and registry | Developer documentation and feature catalogue validation passed. The architecture checker passed 39 tests and the registry checker passed four. |

The compact journey caught a Calendar overflow, which was corrected by
placing the toolbar in the agenda scroll. No isolated DTD app was running for
hot reload. Native pointer interaction, physical Android, packaged execution,
performance, backup upgrade and paired Sync remain in the
[deferred manifest](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-2-deferred-verification-manifest).

## Smart Import Phase 1 (2026-11-29)

Experimental source baseline `4b5e36065eb3dc29b11e0aa47d04e71c58f98cd6`,
Phase 0 checkpoint `32a49b9`, branch `codex/smart-import-phase-zero`.
Windows host with Flutter 3.47.7 and Dart 3.13.5. All planner and native
checks used synthetic data and disposable test profiles. No TDAT registry
or runner changes were needed for these focused checks.

| Check | Observed result and scope |
| --- | --- |
| TDAT Quick with final Dart paths and seven explicitly selected suites | Format and focused analysis passed with zero findings. 56 tests passed across repository (11), backup (13), Sync exchange (11), incoming (8), restore (1), event recurrence (7), and Standard mode (5). Includes retry idempotency, draft restart, exact-source warning after edits, stale overlap, the shared restore lock, recovery after full restore, UTC/civil values and older wire batches. Receipt `.buildlog/verify/20261129-211041-8670/result.json`. |
| Earlier focused SQLite and Sync integrity run | Database initialization (23), Sync journal (10) and Sync remote apply (32) passed. Includes the 29→30 unchanged portable definitions check, full rollback on receipt failure, one complete journal group, and re-review after binding change. Receipt `.buildlog/verify/20261129-210335-8927/result.json`. The runner then stopped on three stale PRAGMA expectations in Sync exchange. The assertion uses the storage version after the fix, while codec tests use the wire version. Earlier initialization likewise exposed and then corrected the old table count. The late restore-lock change was covered by final backup, Sync restore and repository tests. |
| `python tools/test_architecture_boundaries.py` | 39 tests passed. |
| Bounded standalone Windows companion Release build and existing `--self-test` | Built with zero warnings or errors and passed the isolated native self-test. Logs `.buildlog/verify/smart-import-native/{build,self-test}.log`. This is not a packaged application upgrade or a physical live schema-30 profile check. |
| Repository documentation links and Git whitespace | Passed. |

Dependency resolution produced the package configuration. Flutter's plugin
symlink step reported Windows Developer Mode disabled. Host checks ran
with `--no-pub`. No active isolated DTD target was available for hot
reload. Full app, packaged Windows and Android lifecycle, physical UI,
performance, and real paired Standard/Private Sync remain in the
[deferred manifest](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-1-deferred-verification-manifest).

## Smart Import Phase 0 (2026-11-29)

Source `4b5e36065eb3dc29b11e0aa47d04e71c58f98cd6` on isolated branch
`codex/smart-import-phase-zero` with only planning documentation edits.
[Audit and handover](proposals/SMART_IMPORT_ARCHITECTURE.md).

| Check | Result and scope |
| --- | --- |
| `.\dev doctor` and `.\dev context` | Context packs returned for tasks, calendar, mobile, database and Sync. Shared Inbox has no pack. Doctor reported the fresh checkout lacks a package configuration, Windows Developer Mode is disabled, free RAM was low and a Dart process was active. No repair was needed for source and docs inspection. |
| `.\tools\dev\verify.ps1 -Mode Governance -Plan` | Plan resolved two Python steps and `git diff --check HEAD`. Governance execution was unnecessary for the unchanged routing/tooling. |
| `python tools/dev/check-docs.py` on the proposal and four touched ledgers | Passed with zero errors. |
| In-memory Python parse of the five proposed JSON examples | All five passed strict duplicate-key, basic envelope, local ID/reference, dependency, hierarchy and date/interval checks. Internal report anchors resolved. The official schema and application validator are future work. |
| `git diff --check` and no-index whitespace check of the new proposal | Passed. Worktree diff is documentation-only. |

Application, platform and comprehensive TDAT checks are future work as
described in the [proposal](proposals/SMART_IMPORT_ARCHITECTURE.md#tdat-verification-plan).

## Todorbit engineering protocol (2026-11-29)

### Experimental integration

Experimental base `9b2d643` and first adapted candidate `f64d2a8` in
[PR #24](https://github.com/2HIK4/Todorbit/pull/24). Local TDAT Governance
passed all three steps with 13 fixture tests. Registry validation passed at
236 suites. Workflow shell contracts (6 tests), security hygiene, registry
contracts (4 tests), and changed workflow actionlint passed. The installed
Gemini memory parser expanded the integrated root instructions locally.
Windows PowerShell 5.1 passed the focused receipt fixtures in independent
review. Claude Code and a standalone Antigravity rule-test environment were
unavailable for a live check.

Hosted Governance passed on clean PR merge SHA `e4b9863`, and all three
command results in the downloaded JSON were zero. Follow-up local receipt
fixtures passed after correcting fresh-run guidance. Independent review also
verified a passed first check followed by a failed second check leaves an
existing checkpoint untouched. Use the [PR checks](https://github.com/2HIK4/Todorbit/pull/24/checks)
and PR evidence summary for final-head and merge outcomes.
[Hosted job](https://github.com/2HIK4/Todorbit/actions/runs/46285970874/job/141418567052) ·
[JSON artifact](https://github.com/2HIK4/Todorbit/actions/runs/46285970874/artifacts/15319248945).

### Original protocol branch

Governance source baseline `c5731c2af6fdfa685cac36978ed95797f335d0f0`, branch
`codex/todorbit-engineering-protocol`. Windows 11 10.0.26200, PowerShell
7.6.9, Python 3.14.5. At 19:30 UTC+03:00, verified the implementation in
clean disposable commit `a7f8fa21da73cd7d830df8728988e5c22c4a7dee`,
tree `8cecb9abbf56afaf5426c471098e935df052fd5a`. The changed-file Git blob
manifest SHA-256 is
`2d33af66ddbf2507da354e4843871c62606900bd0148c194236b941db45db0c4`.
Logs, manifest and JSON are retained under
`.buildlog/verify/tpep-clean-snapshot/`. JSON log names correspond to the
copies in that directory. Later record edits add results and handoff context.

| Invocation and purpose | Result and necessity |
| --- | --- |
| Baseline `python tools/dev/check-docs.py docs/DEVELOPMENT.md` in the clean checkout | **Expected failure**, exit 1 for `STORAGE_MAINTENANCE.md`. The ordinary checkout masked the missing tracked input. |
| `python -m unittest tools.test_dev_governance -v` during implementation | **9 passed** on the initial implementation. Independent counterexamples invalidated that coverage for the missed cases. |
| `./tools/dev/verify.ps1 -Mode Governance -Plan` | **Passed**. The plan showed two Python commands and the Git diff check, with no Flutter or packaging steps. |
| `./tools/dev/verify.ps1 -Mode Governance` in the clean proposed snapshot | **12 tests passed** and 0 route/catalog errors. All 3 steps exited 0. The receipt was complete with `dirty=false`, and the invocation took 13.84 s locally. Broken route, catalog, fail-fast, and dirty source fixtures exercised the repaired boundaries. |
| `python -m unittest discover -s tools -p test_dev_verify.py -v` | **11 passed** during integration and on the clean snapshot after receipt/catalog corrections. Covers unaffected Quick/Feature/Full behavior, scope selection and command failure. |
| `python -m unittest discover -s tools -p test_ci_workflows.py -v` | **6 passed**. The actual Lightweight CI PowerShell block propagated a synthetic failure. Workflow inputs were unchanged after this run. `tpep-workflow-contracts.log`. |
| `actionlint -shellcheck= -pyflakes= .github/workflows/ci.yml` using the previously verified 1.7.12 binary | **Passed** for the changed workflow. Bash/PowerShell behavior was covered by the separate shell-contract suite. |
| Installed Gemini CLI 0.45.0 local memory reader on `GEMINI.md` | **Passed**. The actual client parser expanded the file to the exact `AGENTS.md` content without signing in. |
| `python tools/dev/check-docs.py` and targeted audit/skill-reference validation, `git diff --check` | **Passed** for maintained link destinations and whitespace. Changes to developer routing warranted an isolated check in addition to ordinary link checks. |

Independent reviewer evidence and remaining hosted checks are in the
[audit](TODORBIT_ENGINEERING_PROTOCOL_AUDIT_2026_11_29.md). This patch changes
governance and tooling. Flutter runtime, application data, physical devices,
and package builds are outside the changed boundaries.

## Protected Android signing verification (2026-11-29)

| Invocation / purpose | Source / artifact | Result | Evidence |
| --- | --- | --- | --- |
| Existing [Android signing workflow](https://github.com/2HIK4/Todorbit/actions/runs/46272052758), attempt 1 | `9fc8870e791203df9441ae9924b5d18692178fad`, Experimental, `verify_only=true` | PASS | Reused Windows regression, Android validation and API 35 emulator results. Owner approved `android-signing`. Windows 2022, Flutter 3.47.7, JDK 21 and Build Tools 36.0.0. Candidate produced three APKs and the Play AAB. Unit tests, verifier, SBOM, attestation, upload and cleanup steps succeeded. |
| Independent published signer and release identity | Beta 30 release 461064408 at `253f4ed560018bfbb9acc9f1e110c823c77041d1` | PASS | `apksigner verify --verbose --print-certs` found one v2 signer with the recorded certificate. Published universal APK and updater manifest hashes matched. All 11 release asset identities matched the publication receipt. |
| Independent downloaded candidate audit | Workflow artifact 15317255167, `9fc8870` | PASS | GitHub archive SHA-256, six checksummed files, updater metadata, SPDX 2.3 inventory, TDAT 16 KiB alignment and all package signers/identity/notices. Six attestations verified against the workflow, ref, commit and invocation. |
| Follow-up release isolation and cleanup checks | Local `codex/android-signing-verification` based on `9fc8870` | PASS | TDAT selected nine Python checks. All passed. A dummy-file PowerShell check verified both cleanup paths and rejection of a locked file. See the [scoped audit](ANDROID_SIGNING_VERIFICATION_2026_11_29.md) for the GitHub coverage limit. |
| Final follow-up fixture suite | Integration branch based on 9fc8870 | PASS | `dev verify feature android-signing` passed 22 checks. Disposable PowerShell fixtures covered successful cleanup, missing files and residue at either path. The independent review's wrong-upload-path mutation failed the amended assertion. Registry validation passed for 235 suites. |

## Final Security, Supply-Chain & Maintenance Hardening (2026-11-28)

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `dev.ps1 registry --refresh` & `--validate` | `security/hardening-supply-chain-and-notices` | PASS (`233` tests) | Registered `test_sbom.py` and `test_security_hygiene.py` (`0` missing/unregistered) |
| `python -m unittest discover -s tools -p "test_*.py" -v` & `test_impact_behavior.py` | `security/hardening-supply-chain-and-notices` | PASS (`109` ran, `1` skip + `17/17` impact) | `test_prepare_android_release.py` (`18/18` w/ CRLF + split-APK), `test_sbom.py` (`2/2`), `test_security_hygiene.py` (`4/4`), `test_registry_sync.py`, `test_ci_workflows.py` (`1` `pwsh` skip on host) |
| `dev.ps1 self-test` | `security/hardening-supply-chain-and-notices` | PARTIAL (`17 Passed, 1 Failed`) | Pre-existing `Doctor.psm1:312` `git branch --show-current` NativeCommandError in temporary non-git fixture |
| `check_security_hygiene.py`, `check-docs.py`, `website/verify.py`, `dotnet build -c Release --no-restore`, `git diff --check` | `security/hardening-supply-chain-and-notices` | PASS | `0` hygiene issues, `0` doc errors, `3` static pages verified, `0 Warning(s) / 0 Error(s)` with `.NET 10` Roslyn analyzers |

## Public Readiness Integration, Live Deployment & Prevention Checks (2026-11-28)

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| PR #7 exact-head CI (`46141516033` Pages validate, `46141515923` Windows checks) & `main` Pages deploy (`46161416257`) | `88655f4` -> `main` @ `efe5dab` | PASS (`success`) | `46161416257` deployed `https://2hik4.github.io/Todorbit/` (`validate` & `deploy` `success`); post-merge `Windows checks` [`46161397649`](https://github.com/2HIK4/Todorbit/actions/runs/46161397649) running |
| `python website/verify_live.py` (published mode) & Playwright/axe live audit (`live-verify.cjs`) | `https://2hik4.github.io/Todorbit/` & `https://github.com/2HIK4/Todorbit` | PASS | `10/10` published files SHA-256 matched; `17` links; `18` viewport/theme/legal rows `0` WCAG AA axe violations, `0` console/network errors, `4/4` keyboard focus checks; logged-out GitHub README images & overflow clean |
| PR #8 exact-head CI (`46141619141` Android validation + API 35 emulator, `46141619186` Lightweight CI) | `66f815b` -> `feature/todorbit-beta27-refinement` @ `4d62171` | PASS (`success`) | Kotlin `2.4.21` (`CVE-2026-53914`), notice bundling, Play checksum separation verified |
| Experimental prevention Python/TDAT/docs/website suite (`check-docs.py`, `test_public_readiness_hygiene.py`, `test_dev_verify.py`, `test_impact_behavior.py`, `test_prepare_android_release.py`, `test_workspace_paths.py`, `test_architecture_boundaries.py`, `test_process_invocation_safety.py`, `dev registry --refresh/--validate`, `test_registry_sync.py`, `website/verify.py`, `git diff --check`) | `docs/public-readiness-prevention` above `4d62171` | PASS | `231` tests registered & validated; `0` doc errors; `3` static pages verified; `check_public_catalogue.py` regression checks pass |
| OpenSSF Scorecard v5.7.0 (`scorecard.exe --repo=github.com/2HIK4/Todorbit`) | Live `main` @ `efe5dab` | `4.8 / 10` | Up from `4.2/10` baseline (`Pinned-Dependencies` `0 -> 10`; `CI-Tests: 10`); `Branch-Protection`, `Code-Review`, `SAST`, `Signed-Releases`, `Dependency-Update-Tool` remain `0` |

## Beta 30 Publication & Exact-Source Verification (`253f4ed`, `1.0.19-beta.30+53`, 2026-11-28)

Exact candidate `253f4ed560018bfbb9acc9f1e110c823c77041d1` on `feature/todorbit-beta27-refinement`.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `Windows checks` (`windows-ci.yml` `46066659736`) | `253f4ed` / `windows-release-candidate` | PASS (`completed/success`) | Full analysis/tests, TDAT/watchdog/hygiene, Release (`googleDriveEnabled: true`), CRT, portable ZIP (`1.0.19.53`), native sync writer, background barriers, `--self-test`, Inno Setup `setup.exe`, checksums |
| `Android validation` (`android-ci.yml` `46066664484`) | `253f4ed` | PASS (`completed/success`) | Static analysis, 9 Android/mobile tests, `test_prepare_android_release.py`, debug APK validation, API 35 KVM emulator run |
| Local signed Android build (`build-android.ps1` + `:app:testGithubReleaseUnitTest` + `prepare-android-release.py`) | `release/android-beta30` | PASS (`273.85s` + `151.79s` + `193.67s` + `60.56s`) | Universal/ARM64/x64 APKs + Play AAB, `16 KiB` alignment, `minSdk=26`, `versionCode 53 > 52`, signer `00226dad...` |
| `Android 16 KiB artifact runtime` (`46068388702`) | Draft x64 asset `802058300` (`2f63cec...`) upgrading `794963056` (`bec185a...`) | PASS (`15231583650`) | `pageSize: 16384`; retained synthetic tasks & Calendar Month across `52 -> 53`; `2,128 ms` cold upgraded startup, zero crashes/ANRs |
| `tools/test-portable-update.ps1` (`Beta 29 -> Beta 30`) | `7421ca6...` upgrading `261c5ba...` | PASS (`19.22s`) | Helper swap, automatic restart, SQLite integrity & isolated profile retention |
| Anonymous `11`-asset audit + `test/published_update_discovery_test.dart` | GitHub release `461064408` / `TODORBIT_BETA_30_PUBLICATION_ASSETS.json` | PASS (`11/11` + `1/1`) | Experimental selects `v1.0.19-beta.30` (`53`) on Windows & Android ARM64/x64; `Stable` excludes it |

## Beta 30 Owner Visual Acceptance & Release Candidate Bump (`1.0.19-beta.30+53`, 2026-11-27)

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| Owner isolated Windows Release visual acceptance | Isolated `build/windows/x64/runner/Release` (`10588a5`) | APPROVED | Verified desktop widget light/dark theme rendering, smooth continuous scrolling, and embedded `Settings > Hotkeys`; excludes unrelated Narrator/TalkBack, hardware DPI, or two-client Drive sync gates |
| `android-ci.yml` (`10588a5`) | Run [`46062232852`](https://github.com/2HIK4/Todorbit/actions/runs/46062232852) | PASS (`completed/success`) | Both `android` (`140728458819`) and `android-workflow` KVM emulator rerun (`140728456880`) passed cleanly |
| `windows-ci.yml` (`10588a5`) | Run [`46062228284`](https://github.com/2HIK4/Todorbit/actions/runs/46062228284) | PROGRESS (`17/21` steps passed at bump) | Passed Dart analysis, full serial Flutter suite, TDAT/watchdog/hygiene checks, Release build, CRT gates, portable ZIP, and native sync writer; exact Beta 30 source CI follows on `1.0.19-beta.30+53` |
| `check-docs.py`, `test_prepare_android_release.py` (`14/14`), `test_public_readiness_hygiene.py` (`4/4`), `git diff --check` | `1.0.19-beta.30+53` bump | PASS | Verified version bump, docs routing, and public hygiene cleanly |

## PR #6 Deployment, Live Website Audit & Candidate `10588a5` CI Snapshot (2026-11-27)

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| PR #6 merge (`docs/public-readme-website-beta29` @ `a197e59` -> `main` @ `adcb880`) | `https://github.com/2HIK4/Todorbit/pull/6` | MERGED | Zero non-doc changes; pre-existing `event_editor_layout_test.dart:81` on `main` confirmed unrelated |
| GitHub Pages deploy (`pages.yml`, `publish_approved=true`) & `python website/verify_live.py` | Run [`46065232969`](https://github.com/2HIK4/Todorbit/actions/runs/46065232969) / `https://2hik4.github.io/Todorbit/` | PASS | `validate` & `deploy` `success`; `mode=published`, 9 files SHA-256 matched, 16 external links + 37 live `main` doc/asset links verified |
| `Windows checks` (`windows-ci.yml`) for `10588a5` | Run [`46062228284`](https://github.com/2HIK4/Todorbit/actions/runs/46062228284) | IN PROGRESS | Steps 1–8 (`Analyze Dart`) passed; step 9 (`Run Flutter tests`) active at ledger snapshot |
| `Android validation` (`android-ci.yml`) for `10588a5` | Run [`46062232852`](https://github.com/2HIK4/Todorbit/actions/runs/46062232852) | PARTIAL / IN PROGRESS | `android` job (`140728458819`) passed (`analyze`, 9 Android/mobile tests, debug APK verify); `android-workflow` failed once on DDS startup and is rerunning (`140728456880`) |

## Final Adversarial Review Fixes, Isolated Release Candidate & Post-Fix Verification (2026-11-27)

Repo worktree on `feature/todorbit-beta27-refinement` above `f4de457`, Flutter 3.47.7, Dart 3.13.5, .NET 10 Release build.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| Isolated Release build + CRT copy/validation (`tools/test-windows-crt.ps1`) | `build/windows/x64/runner/Release/Todorbit.exe` & `TodorbitWidget.exe` | PASS (`114.77s`, `0` warnings/errors) | Rebuilt after adversarial review edits; Microsoft-signed CRT DLLs staged and verified |
| `tools/dev/native-self-test.ps1 -IncludeLifecycle -IncludeBenchmark` + `--capture-matrix .buildlog/widget-acceptance` | Rebuilt Release `TodorbitWidget.exe` | PASS (`83` PNGs) | `--self-test`, `--lifecycle-self-test` (two-widget HWND lifecycle), `--scroll-benchmark` (`avg_preview_frame_ms=34.83`, `settle_ms=437`, `paints_during_scroll=12`, `idle_paints_250ms=0`, `working_set_mb=69.5`) |
| `dart format` + `flutter analyze --no-pub` + `flutter test` (`hotkeys_test`, `resumable_update_download_test`, `mobile_workspace_test`) | Post-review edited Dart files | PASS (`41.52s` analyze `0` issues; `43/43` tests in `67.5s`) | Includes new keyboard `Ctrl+J` -> `Tab` -> `Save` capture regression test in `test/hotkeys_test.dart` |
| Python TDAT/watchdog/CI/hygiene/boundary/docs/website batch (`10` checks) | Post-review scripts, workflows & docs | PASS (`test_tdat_watchdog` `3/3`, `test_dev_verify` `11/11`, `test_ci_workflows` `4/5` 1 skip, `test_registry_sync` `4/4`, `test_public_readiness_hygiene` `4/4`, `test_workspace_paths` `2/2`, `test_process_invocation_safety` `6/6`, `test_architecture_boundaries` `39/39`, `check-docs.py` `0` errors, `website/verify.py` `3` pages) | All Python/workflow/doc suites verified after final code and workflow edits |

## Recovery, Bounded Verification, TDAT Watchdog & Public Docs (2026-11-27)

Worktree `C:\Users\User\.codex\worktrees\todorbit-beta27-refinement\Todorbit-redesign-source` on `feature/todorbit-beta27-refinement` above `81a05f7` (Beta 29 `bd9d337`), Flutter 3.47.7, Dart 3.13.5, .NET 10 Release build.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `flutter.bat analyze --no-pub` & `dart.exe format --output=none --set-exit-if-changed` (13 changed Dart files) | Full Dart codebase / modified Dart files | PASS (`49.1s`, `0` issues; `0` format changes) | Full repo static analysis clean post-edits |
| Targeted Group A suites (`hotkeys_test`, `settings_hub_test`, `settings_ui_quality_test`, `secondary_surface_quality_test`, `widget_configuration_test`, `widget_edit_session_test`, `native_widget_service_test`, `widget_settings_page_test`, `theme_customization_test`, `window_theme_test`) | Working tree (`feature/todorbit-beta27-refinement`) | PASS (`87/87`, `01:46`) | Directly verified Settings > Hotkeys embedding, widget config/edit, and theme changes |
| PR #3 recovery suites (`backup_service_test`, `resumable_update_download_test`, `workspace_test`, `mobile_workspace_test`) | Working tree (`feature/todorbit-beta27-refinement`) | PASS (`68/68`, `02:33`) | Directly observed all 68 cases complete; zero orphaned workers |
| DB initialization & concurrency suites (`database_initialization_test`, `repository_test`, `migration_gate_test`, `task_revision_concurrency_test`) | Working tree (`feature/todorbit-beta27-refinement`) | PASS (`22/22` `97.54s` + `18/18` `31.62s`) | Bounded via `Invoke-BoundedProcess` (`dart.exe` on `PATH`) |
| `tools/dev/native-self-test.ps1 -Executable .../TodorbitWidget.exe -IncludeLifecycle -IncludeBenchmark` | `experiments/widget-shell-probe/bin/Release/net10.0-windows/TodorbitWidget.exe` | PASS (`rc=0`) | `--self-test`, `--lifecycle-self-test` (two-widget native lifecycle), and `--scroll-benchmark` (`avg_preview_frame_ms=33.60`, `settle_ms=369`, `paints_during_scroll=12`, `idle_paints_250ms=0`, `working_set_mb=67.7`) |
| `.\dev screenshot all` & live `Todorbit.exe` FlutterDriver Hotkeys walkthrough | `test/lab_render_test.dart` & isolated `.buildlog/live-hotkeys-profile` | PASS (`19/19` PNGs; `rc=0`, `34s`) | Visually inspected `settings-hotkeys-narrow.png` (`720x680`) and 5 live runtime PNGs (`live-today-workspace`, `live-settings-hotkeys-desktop`, `live-settings-hotkeys-recording`, `live-settings-hotkeys-preset`, `live-calendar-workspace`) |
| `.\dev runtime windows` & `.\dev runtime windows -LiveApp` | `.buildlog/verify/profile-journeys/...` & `windows-live-runtime/...` | PASS (`35.2s`, `27.28s`) | LiveApp Session 1 = `0`, Session 2 = `0` |
| `.\dev runtime android` | `.buildlog/verify/android-runtime/latest.json` | BLOCKED (`emulator-5554` offline) | Persistent blocker receipt written (`OnlineEmulators: []`); local 16 KiB emulator check deferred to CI/emulator host |
| `python -m unittest discover -s tools -p test_tdat_watchdog.py -v` & `test_dev_verify.py` + docs/website/hygiene/registry Python checks | Active repo tree (after `.bat`/`.cmd` quoting fix in `Session.psm1`) | PASS (`3/3` `28.27s`; `11/11` `35.14s`) | `test_tdat_watchdog.py`, `test_dev_verify.py`, `test_registry_sync.py`, `test_public_readiness_hygiene.py`, `test_workspace_paths.py`, `website/verify.py`, `tools/dev/check-docs.py`, and `git diff --check` |
| `website/verify_live.py --preview` & public PR #6 (`docs/public-readme-website-beta29` -> `main`) | GitHub PR #6 (`e8aadd9`) | PASS (`16` links + SHA-256) | Verified `v1.0.19-beta.29` release links/checksums and HTTP 200 across GitHub/Pages URLs |

## Post-Beta 29 Widget Theme/Scroll, Embedded Hotkeys, Docs & Hygiene (2026-11-26)

Worktree `C:\Users\User\.codex\worktrees\todorbit-beta27-refinement\Todorbit-redesign-source` on `feature/todorbit-beta27-refinement` above `81a05f7`, Flutter 3.47.7, Dart 3.13.5, .NET Release build.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `dotnet build` & `--self-test` + `--capture-widgets .buildlog/widget-fixed` | `experiments/widget-shell-probe/*.cs` | PASS | 0 build warnings/errors; all native persistence, accent-contrast, pixel-scroll & hit-test clip assertions passed; dark-backdrop composites inspected |
| `python -m unittest tools/test_workspace_paths.py ...` (7 Python test files) + `tools/dev/check-docs.py` + `website/verify.py` + `dev registry --validate` | Active repo tree | PASS (`82` ran, `1` skipped) | 1 bash-only CI workflow test skipped on Windows (`test_ci_workflows.py`); `229` TDAT test suites validated; 0 doc errors; 3 website pages verified |
| `flutter.bat analyze --no-pub lib test/hotkeys_test.dart ...` & `flutter.bat test --no-pub --concurrency=1` (9 suites) | Final Dart diff (`hotkeys_dialog.dart` formatted & re-verified) | PASS (`82/82`) | Covers `hotkeys_test.dart`, `settings_hub_test.dart`, `settings_ui_quality_test.dart`, `secondary_surface_quality_test.dart`, `widget_*`, `theme_customization_test.dart`, `window_theme_test.dart` |
| Live desktop widget wallpaper visual acceptance, physical scroll feel & host-blocked `-LiveApp`/`runtime android` | Windows 11 host | Deferred / Manual | Offscreen previews do not prove real desktop wallpaper rendering, physical mouse/trackpad scroll cadence, or Windows Developer-Mode/Android emulator gates |

## Beta 29 release candidate (2026-11-26)

Exact candidate `bd9d3375d03964377110943eb7b7a0acd0acc691` (`1.0.19-beta.29+52`, Schema 29), Flutter 3.47.7, Dart 3.13.5.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `Windows checks` (`45777666379`) | `bd9d3375d03964377110943eb7b7a0acd0acc691` / artifact `15099180683` | PASS | Full Dart analysis & serial Flutter tests, TDAT safety/registry/docs checks, Release & portable builds (`1.0.19.52`, enabled Drive receipt), CRT gates, native writer/sync barriers, `TodorbitWidget.exe --self-test`, Inno Setup installer & checksums |
| `Android validation` (`45777673011`) | `bd9d3375d03964377110943eb7b7a0acd0acc691` | PASS | Android static analysis, mobile Flutter suites, `test_prepare_android_release.py`, debug APK validation, API 35 KVM emulator workflow |
| Local signed Android build + `:app:testGithubReleaseUnitTest` + `prepare-android-release.py --apk-only` | `Todorbit-redesign-source/release/android-candidate` | PASS | Verified universal/arm64/x64 APKs, 16 KiB ELF/ZIP alignment, signer `00226dad...`, `minSdk=26`, monotonic `versionCode=52 > 51`, manifest & sums |
| Windows artifact audit + `tools/test-portable-update.ps1` (Beta 28 → Beta 29) | Portable ZIP `261c5ba...` vs Beta 28 `fb1e0d3...` | PASS | PE `1.0.19.52`, 43-entry portable ZIP, sidecar/manifest SHA-256 match, isolated portable swap/restart/task/settings integrity (updated window lookup to target `FLUTTER_RUNNER_WIN32_WINDOW`) |
| `Android 16 KiB artifact runtime` (`45784257387`) | Artifact `15100555302` (draft asset `794963056` upgrading `788858244`) | PASS | API 36 `PAGE_SIZE=16384`; retained synthetic task and Calendar Month selection across build 51 → 52 upgrade; `1,350 ms` cold upgraded startup; zero crashes/ANRs |
| Anonymous 11-asset check + `test/published_update_discovery_test.dart` | GitHub release `459136042` / `TODORBIT_BETA_29_PUBLICATION_ASSETS.json` | PASS (`1/1`) | All 11 public links/digests & `android-update.json` byte equality verified; Experimental selected `v1.0.19-beta.29` (52) on Windows setup/portable & Android ARM64/x64; Stable excluded |

## UI & TDAT Integration Review Verification (2026-11-26)

Integration review of `fix/ui-and-tdat-refinement-2026-11-25` (`48da5b1` + review fixes) above `8fc25a5`, Flutter 3.47.7, Dart 3.13.5, Windows 11 x64.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `flutter.bat test --no-pub --concurrency=1 test/platform_customization_journeys_test.dart test/ui_refinement_fixes_test.dart` | Final edited `platform_customization_journeys_test.dart` & `ui_refinement_fixes_test.dart` | PASS (`25.8s`, 6/6) | Includes `'life_manager/file_dialog'` mock, `_addManualTime` `Save` + `TimeEntry`, `Start Focus Session` primary color, and narrow card `Tooltip`/`Semantics` checks |
| Extended UI regression suites (`settings_ui_quality_test.dart`, `settings_hub_test.dart`, `secondary_surface_quality_test.dart`, `calendar_interactions_regression_test.dart`, `calendar_card_contrast_test.dart`, `prompt1_search_and_detail_presentation_test.dart`, `workspace_render_regression_test.dart`, `workspace_toolbar_test.dart`, `stage2_ui_regression_test.dart`, `populated_ui_journeys_test.dart`, `cancelled_event_readability_test.dart`) | `48da5b1` (`lib/` unchanged during review) | PASS (`77` + `25` tests) | Covers adjacent Settings, Workspace, Calendar, and modal keyboard regressions |
| `dart format` + `flutter.bat analyze --no-pub` + `test/lab_render_test.dart` (after `MaterialType.canvas` wrapper fix) | Final edited `test/lab_render_test.dart`, `platform_customization_journeys_test.dart`, `ui_refinement_fixes_test.dart` | PASS (`0` changed, `7.0s` `0` issues, `25s` 15/15 PNGs) | `.buildlog/lab/after/calendar-week-dense-desktop.png` & `calendar-agenda-mobile.png` re-inspected; `calendar-agenda-mobile` 0 warnings |
| `.\dev.ps1 self-test` + `test_dev_verify.py` + `test_registry_sync.py` + `test_architecture_boundaries.py` + `test_ci_workflows.py` + `test_process_invocation_safety.py` + `.\dev.ps1 registry --validate` + `check-docs.py` | Final edited TDAT & doc files | PASS (`62.4s` 18/18, `22.8s` 11/11, 4/4, 39/39, 5/5 [1 bash skip], 6/6, 228 suites, 0 doc errors) | Re-validated post-doc-edit Python/registry/docs checks |
| Remote PR CI (`Lightweight CI` `45758321789`, `Android validation` `45758321859`, `Windows checks` `45758673278`) | `a23c825` (merged to `feature/todorbit-beta27-refinement` @ `aa9cdf8`) | PASS | Covered full-repo Flutter analyze/tests (including 92-suite impact scope), Android API 35 emulator, TDAT safety suites, Windows Release/portable/installer & widget self-test; visual acceptance approved before merge |
| Host-blocked local `-LiveApp`, `runtime android`, and physical device acceptance | Local Windows 11 host | Deferred / Host-blocked | Local host lacks Windows Developer Mode and local 16 KiB emulator/APK; physical/registered-installer/two-client Drive checks remain manual |

## Targeted UI Defect & TDAT Refinement Verification (2026-11-25)

Implementation branch `fix/ui-and-tdat-refinement-2026-11-25` (`D:\AI_Projects\life_manager_ui_review`), Flutter 3.47.7, Dart 3.13.5, Windows 11 x64.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `.\dev.ps1 self-test`, `test_dev_verify.py`, `.\dev.ps1 registry --validate`, `check-docs.py`, `test_lab` before-captures | `bd48f9b` | PASS (`81.1s` 18/18, `27.7s` 11/11, `227` suites, 0 doc errors, `39.4s` 15 PNGs) | `.buildlog/lab/before/` readable Roboto + MaterialIcons baseline captured |
| `.\dev.ps1 registry --refresh` / `--validate`, `test_registry_sync.py`, `test_architecture_boundaries.py`, `check-docs.py` | UI fix tree + `test/ui_refinement_fixes_test.dart` | PASS (`228` suites, 4/4, 39/39 in `0.55s`, 0 doc errors) | Enforces `features.json`/`feature_contexts.json` sync & clean architecture boundaries |
| `dart.bat format --output=none --set-exit-if-changed` (13 Dart files) + full `flutter.bat analyze --no-pub` | Final formatted UI diff | PASS (`0.69s` 0 changed; `39.4s` 0 issues) | Zero format/analyzer issues across full repo |
| 12 targeted Flutter UI/visual suites (`--concurrency=1` in 4 sequential groups) + `test/lab_render_test.dart` after-captures | Final formatted UI diff | PASS (`26.0s` 20/20, `51.3s` 25/25, `66.8s` 24/24, `45.3s` 11/11, `29.0s` 15 PNGs) | Includes new regression cases in `ui_refinement_fixes_test.dart`, `app_task_row_test.dart`, `theme_customization_test.dart`, `mobile_workspace_test.dart`; `.buildlog/lab/after/` visually inspected |
| `.\dev.ps1 benchmark all` | Final formatted UI diff | PASS (`34.8s`; Dart suite `25.7s`) | Receipt `.buildlog/benchmarks/20261125_223439_all.json`; widget-test harness only |
| Local host runtime blockers | Windows Developer Mode off; no 16 KiB emulator/APK | `BLOCKED` | Live `-LiveApp` Windows EXE UI/restart, Windows Profile GPU trace, Android 16 KiB emulator runtime, and physical DPI/accessibility remain unexecuted locally |

## Independent UI Review & TDAT Evaluation (2026-11-25)

Review-only pass on isolated worktree `D:\AI_Projects\life_manager_ui_review` (`review/ui-tdat-eval-2026-11-25` at `8fc25a5`), Flutter 3.47.7, Dart 3.13.5, Windows 11 x64. Detailed findings in [Independent UI & TDAT Review](UI_TDAT_INDEPENDENT_REVIEW_2026_11_25.md).

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `.\dev.ps1 doctor` / `status` / `repomap` / `registry --validate` / `impact` | `8fc25a5` | PASS (`4.6s` / `1.7s` / `1.0s` / `1.1s` / `5.1s`) | Doctor warned on Developer Mode disabled & low free RAM (`1392 MB`); missed missing `.dart_tool/package_config.json` before manual `pub get` (`8.8s`) |
| `.\dev.ps1 screenshot all` | `test/lab_render_test.dart` (`8fc25a5`) | Pre-pub FAIL (`3.3s`); Post-pub PASS (`69.6s`, 11 PNGs) | Zero `RenderFlex` overflows, but rendered Ahem tofu blocks (`loadReviewFonts()` omitted in `lab_render_test.dart`) |
| `.\dev.ps1 benchmark all` | `test/performance_benchmark_test.dart` (`8fc25a5`) | PASS (`36.8s`; Dart suite `26.1s`) | Widget-test harness metrics only (`.buildlog/benchmarks/20261125_211526_all.json`); not Windows Profile GPU/raster frames |
| `.\dev.ps1 verify feature -Feature settings-ui` | `settings-ui` (`8fc25a5`) | PASS (`83.7s`; 66/66 tests) | Positional `verify feature settings-ui` failed with `PositionalParameterNotFound` (`0.47s`) |
| `.\dev.ps1 self-test` | `tools/dev/test_toolkit_self.ps1` (`8fc25a5`) | PASS (`114.4s`; 16/16 checks) | Fresh run in review worktree |
| `.\dev.ps1 runtime windows` / `runtime android` | `8fc25a5` | Windows PASS (`40.2s`); Android BLOCKED (`1.2s`) | Windows ran Flutter test-harness SQLite persistence only; `-LiveApp` blocked (Developer Mode off); Android blocked (no 16 KiB emulator/APK) |
| `.\dev.ps1 verify changed -BaselineRef b600ea7` (x2) | `b600ea7..8fc25a5` | Run 1 PASS (`257.1s`, 8 Dart + 9 Py); Run 2 PASS (`188.3s`, 5 `[REUSED]` + 3 Dart + 9 Py) | Confirms `[REUSED]` saved `59.5s` in `flutter test`; Python checks & `flutter analyze` re-executed |
| `.\dev.ps1 package`, `check-docs.py`, `test_architecture_boundaries.py` | `8fc25a5` | PASS (`1.1s`, `0.17s`, `0.78s`, 39/39) | `dev package` reported `PASS` with `Binaries Audited: 0` |

## TDAT & Beta 28 Integration Verification (2026-11-25)

Integration branch `integration/tdat-beta28` combining `feature/todorbit-beta27-refinement` (`b600ea7`) and `feature/todorbit-developer-toolkit` (`1035bf4`). Fresh integration-scoped checks run in disposable worktree `D:/AI_Projects/life_manager_tdat_integration` without reusing prior branch receipts:

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `flutter pub get --enforce-lockfile` + `.\dev doctor --repair` + `.\dev registry --refresh` + `.\dev registry --validate` | Combined source (`b600ea7` + `1035bf4`) | Passed (227 suites) | Repaired Windows plugin junctions without enabling Developer Mode |
| `.\dev self-test` (16 checks), `check-docs.py` (defaults + `DEFERRED_VERIFICATION.md`), `test_dev_verify.py` (9), `test_ci_workflows.py` (5, 1 skip), `test_architecture_boundaries.py` (39) | Combined source | Passed | Fresh run on merged tree |
| `flutter analyze --no-pub` | Full integrated workspace | Passed (0 issues) | 38.1s |
| 12 combined Flutter regression suites (`refinement_visual_test.dart`, `app_task_row_test.dart`, `calendar_interactions_regression_test.dart`, `calendar_zoom_animation_test.dart`, `mobile_calendar_date_following_test.dart`, `theme_customization_test.dart`, `workspace_toolbar_test.dart`, `published_update_discovery_test.dart`, `calendar_recurrence_invariants_test.dart`, `database_migration_recovery_test.dart`, `lab_render_test.dart`, `sync_simulated_transport_test.dart`) | Combined source | Passed (+64, ~1 opt-in skip) | `published_update_discovery_test.dart` skipped cleanly without `TODORBIT_RELEASE_TAG` `--dart-define` |
| `.\dev runtime windows` | `startup_recovery_journeys_test.dart`, `resource_journeys_test.dart`, `runtime_workflow_journey_test.dart` | Passed (33.79s) | Flutter test-harness SQLite persistence only; `-LiveApp -BuildLiveApp` blocked locally (Developer Mode disabled) |
| `.\dev runtime android` | `tools/android-16k-runtime.py` | Blocked | Missing authorized API 36 16 KiB emulator and candidate APK |
| `.\dev verify changed -BaselineRef b600ea7` (x2) | Combined source | Passed (Run 1: 9 Py + 7 Dart; Run 2: 4 `[REUSED]`, 3 ineligible Dart + 9 Py fresh) | Confirms fresh execution, cache persistence, `[REUSED]` hits, and `IneligibleForReuse` enforcement |
| Remote CI (`853af4f` on PR #4): `Lightweight CI` (`45655142273`), `Android validation` (`45655141952`), `Windows checks` (`45655135608`) | `integration/tdat-beta28` (`853af4f`) | Lightweight PASS, Android PASS, Windows FAIL (`1266` pass, `1` fail, `11` skip) | Single failure in `test/event_editor_layout_test.dart:93` caused by hardcoded `DateTime(2026, 10, 25)` expiring outside `AppController.eventWindowFrom` (`-30` days) on `2026-11-25` |
| `.\dev verify quick -ChangedPaths test/event_editor_layout_test.dart -Tests test/event_editor_layout_test.dart` + `check-docs.py` + `test_registry_sync.py` | Relative-date fix in `test/event_editor_layout_test.dart` + adoption docs | Passed (`dart format` 0 changed, `flutter analyze` 0 issues, 4/4 Flutter tests, `check-docs.py` 0 errors, `test_registry_sync.py` 3/3) | Fixes date-rollover flake permanently without modifying production code |
| Remote CI (`db1db0a` on PR #4): `Lightweight CI` (`45661321438`), `Android validation` (`45661321128`), `Windows checks` (`45661320360`) | `integration/tdat-beta28` (`db1db0a`) | All 3 Passed (`success`) | `Lightweight CI` + full `Windows checks` (Dart tests, TDAT safety suites, Release build, native sync/widget gates, installer + checksums) + `Android validation` (`android` + `android-workflow` API 35 KVM emulator after 1 transient DDS rerun) |

## TDAT Final Safety Gate Verification (2026-11-25)

Branch `feature/todorbit-developer-toolkit` (from `93dc02e`), Flutter 3.47.7, Dart 3.13.5, Windows 11 x64.

| Invocation / purpose | Source / artifact | Result | Notes / limits |
| --- | --- | --- | --- |
| `dev self-test` (16 checks: doctor, registry, locks, cleanup, process safety, context, repomap, fixture, package, impact, benchmark, evidence safety 14, impact behavior 15, locking safety 6, handoff, registry sync 3) | `tools/dev/test_toolkit_self.ps1` | Passed (16/16) | Fresh run after TDAT module edits |
| `dev runtime windows` | `test/startup_recovery_journeys_test.dart`, `test/resource_journeys_test.dart`, `test/runtime_workflow_journey_test.dart` | Passed (55.53s) | Flutter test-harness SQLite persistence in isolated `.buildlog` profile; NOT live `Todorbit.exe` UI/restart |
| `dev runtime windows -LiveApp -BuildLiveApp` | `test_driver/windows_runtime_workflow_test.dart` | Blocked | Host Windows Developer Mode disabled (`Building with plugins requires symlink support`) |
| `dev runtime android` | `tools/android-16k-runtime.py` | Blocked | Missing authorized 16 KiB emulator (`PAGE_SIZE=16384`), `.buildlog/16k-runtime/candidate.apk`, `APK_SHA256` |
| `python tools/dev/check-docs.py`, `test_dev_verify.py` (9), `test_ci_workflows.py` (5, 1 bash skip), `test_architecture_boundaries.py` (39) | Working tree | Passed | Cross-platform Python & CI contract checks |

## Beta 28 release candidate

Exact candidate `21bae9a3407d6e23b82408f36a6e75b286187d64`, Flutter 3.47.7.
The [candidate receipt](TODORBIT_BETA_28_CANDIDATE.md) links exact Windows CI
(1,243 Flutter passes and nine skips), exact Android CI (76 Flutter, 14
packaging and two API 35 emulator passes), and both production distributions.
Nine local appearance tests passed, including the follow-up widget reset
assertion. Analyzer passed on the two follow-up Dart test files. The official
API 36 16 KiB signed build 50 → 51 upgrade retained a synthetic task and the
selected Calendar mode. The three APKs match Beta 27's signing certificate.
The isolated Windows portable handoff kept the seeded task, application
preferences and widget configuration and passed SQLite integrity. The live
publication smoke passed both Experimental discovery and Stable exclusion
on Windows and Android. Eleven anonymous assets matched the
[publication manifest](TODORBIT_BETA_28_PUBLICATION_ASSETS.json).

## Beta 27 independent polish (2026-11-24)

Baseline `05ada82` and pinned Flutter 3.47.7. The
[polish engineering evidence](BETA_27_POLISH_IMPLEMENTATION.md) records
fixture-matched Profile latency and frame distributions at the traced
display budget. Focused testing covers date suppression and due-date
visibility, narrow Android filter application and clearing, palette
contrast, timed slot interaction, recurrence, resize and undo. The
[independent critic](BETA_27_POLISH_CRITIQUE.md) owns visual disposition.
73 distinct focused tests passed after a test-only context correction.
Matched Flutter renders, API 35 disposable Android runtime and changed-file
analysis passed. All 39 architecture tests and docs/catalog checks passed.

## Beta 27 UI and Calendar refinement (2026-11-24)

Baseline `7ede889`, Windows 11, Flutter 3.47.7 and Dart 3.13.5.
Actual Windows Profile comparisons used the same seeded SQLite fixture in
disposable APPDATA and LOCALAPPDATA directories. The
[refinement receipt](BETA_27_REFINEMENT.md) links the screenshots, driver,
timing table and raw trace paths.

- 68 final focused tests passed, including one-canvas mode switches, reduced
  motion zoom, planned-date grouping, theme round trip, series integrity,
  multi-day resize, saved views and task/event draft safety. The earlier
  focused run passed the move, undo/redo, Calendar persistence, Android
  navigation and desktop hover cases. Its three stale visual assertions
  were replaced by the intended priority and transition behavior checks.
- Changed-file Dart analysis passed. All 39 architecture checks and the
  developer docs/catalog check passed.
- Windows native x64 Release compiled and passed the isolated companion
  self-test. No registered install or update was performed.
- API 35 Debug emulator ran the populated Calendar and task views at 320 dp
  and 150% text. System UI startup instability required a recovery before
  the capture. Offscreen Flutter covers the equivalent viewport and the
  narrow Windows layout independently.

## UI Redesign 2.0 final integration (2026-11-24)

Initial integrated source `f17b6f8441363b71f9e142f9190059aea223681e`.
Final implementation `90768ef905d0d242301861aeaf9c76445d11bbbf`.
Flutter 3.47.7, Dart 3.13.5, pinned lockfile, synthetic records,
disposable APPDATA/LOCALAPPDATA and Android emulator profiles.
Logs and build receipts are under `.buildlog/ui-redesign/`.

| Command or receipt | Result |
| --- | --- |
| `flutter test --no-pub --concurrency=1 --reporter expanded`, `final-integrated-host.log` | Initial run at `f17b6f8` reported 1,211 passes, 25 fails, 9 opt-in skips and two separately reported incomplete cases in the theme/transfer file. Its first case stalled and the matching test child was stopped. The remaining files completed. |
| `final-focused-settings.log` | 18 passed, including the repaired Settings export, scoped apply, and first real SQLite reopen. |
| `final-focused-and-render.log`, `final-visual-correction.log`, `final-exact-renders.log` | 57 focused/render checks, 11 after the correction pass, and 7 exact initial integration checks passed. Offscreen Flutter embeds the production widgets and Segoe UI/Roboto. |
| `test/database_initialization_test.dart test/startup_recovery_journeys_test.dart test/resource_journeys_test.dart`, `final-profile-journeys.log` | 37 passed in an exact archive with pinned SDK `dart` on PATH and explicit profile opt-in. Covers all six failed DB worker cases and the original opt-in skips. |
| `final-corrected-calendar-and-theme.log`, `final-corrected-render-tests.log`, `final-corrected-older-audit-tests.log` | Two theme/transfer cases and 16 calendar review cases passed. One retry found stale test controls/formatting and draft test instrumentation issues. Five populated cases and all 34 corrected layout/contrast/audit cases passed on the subsequent groups. |
| `final-corrected-color-and-reports.log` and `final-contrast-and-interruption.log` | 39 color/dialog/report cases and 22 contrast/data-safety cases passed, including all four Sync worker-interruption reruns. |
| `final-verified-checkpoint-tests.log` | 46 passed at `90768ef` with final Settings/theme, Calendar semantics, Android platform/widget actions, and draft protection. |
| `flutter analyze --no-pub`, `dart analyze <affected Dart files>` | Clean full analysis on `f17b6f8`. Clean affected analysis on `90768ef`. |
| `python -m unittest discover -s tools -p test_architecture_boundaries.py`, `python tools/dev/check-docs.py`, `git diff --check` | 39 architecture checks and documentation/diff checks passed. |
| `tools/build-windows-release.ps1`, portable and installer scripts with the disabled fixture | Final Release compiled, CRT verification passed, ZIP and setup produced with digests. Packaged native self-test passed and its executable matches the final archive. |
| `final-windows-normal-data.log` with normal-session portable app | Rebuilt Beta 26 and redesigned portable packages used the same disposable profile. Schema 29 integrity, a synthetic task and a local preference survived. A hidden-window probe is recorded separately. |
| `tools/build-android.ps1 -Mode Release -DisableGoogleDrive`, disposable key, `apksigner verify` | Final arm64/x64 APK compiled, signature verified, eight native libraries passed alignment. Production signer verification remains open. |
| `WidgetRenderInstrumentation`, disposable API 35 emulator | Initial stress failures documented. Final `widgets-matrix-density.log` passed 192 geometry/action cases. Separate native Shared Files checks passed 4. Real Flutter Today, touch/IME task creation and foreground return observed. |
| `test/performance_benchmark_test.dart` within the serial run | 15 measurement scenarios passed. Process timing, memory, hardware and frame evidence are distinguished in the final report. |

The final source changed no product paths outside the UI and native Android
widget renderer during this integration pass. The failing serial run is
retained as evidence. All reported failures and unfinished test bodies
have passing targeted reruns with their changed test paths and required
environment. A single green exact-candidate run is still required in CI.
Prior Batches 1–5 route evidence remains applicable on unchanged surfaces.
The [final review](UI_REDESIGN_FINAL_ACCEPTANCE.md) lists the 67 categories,
capture paths, source fingerprints, failure diagnostics and remaining gates.

## Batch 5 Settings, Sync and native widgets (2026-11-24)

Baseline `6b8990a`. Verified source `2227ff0`. Flutter 3.47.7 and
Dart 3.13.5 on Windows, using synthetic records and disposable APPDATA
and LOCALAPPDATA. Logs and the Flutter render harness are under
`.buildlog/ui-redesign/`.

### Commands and results

```text
flutter test --no-pub --concurrency=2 --reporter expanded .buildlog/ui-redesign/batch5_render_test.dart test/settings_hub_test.dart test/settings_ui_quality_test.dart test/sync_conflicts_dialog_test.dart test/sync_controller_test.dart test/shared_inbox_screen_test.dart test/shared_inbox_mobile_navigation_test.dart test/trash_widget_test.dart test/settings_transfer_test.dart test/sync_apply_repository_test.dart
flutter test --no-pub --reporter expanded .buildlog/ui-redesign/batch5_render_test.dart --name android-privacy
flutter test --no-pub --reporter expanded test/privacy_test.dart
flutter test --no-pub --timeout 30s --reporter expanded test/settings_transfer_journeys_test.dart
dart analyze <eight Dart paths changed from 6b8990a to 2227ff0>
python -m unittest discover -s tools -p test_architecture_boundaries.py
python tools/dev/check-docs.py
git diff --check 6b8990a
dotnet build experiments/widget-shell-probe/widget-shell-probe.csproj -c Release -o .buildlog/ui-redesign/batch5-native-windows
TodorbitWidget.exe --self-test
TodorbitWidget.exe --capture-widgets <render-root>/native-windows
gradle -p android :app:assembleGithubDebug :app:assembleGithubDebugAndroidTest -Ptarget-platform=android-x64 --max-workers=2 --offline
adb -s emulator-5586 shell am instrument -w -r -e isolated true -e representative true io.github.hik4.todorbit.test/io.github.hik4.todorbit.WidgetRenderInstrumentation
```

- `batch5-checkpoint.log`: 104 focused behavior tests and 12 render cases
  passed. Tests covered Sync review and repository reconciliation,
  retained conflict decisions, settings layout and portable formats,
  Shared Files, Archive and Trash. No reported conflict-count mismatch
  was reproduced on the exercised paths.
- `batch5-privacy-final.log` and `batch5-privacy-tests.log`: final PIN
  capture including simulated IME and six privacy tests passed.
- `batch5-tests.log` includes passing backup recovery, palette, native
  service and Android adapter tests. The first compact Shared Files
  case reproduced a metadata overflow. The final checkpoint confirms
  the wrap correction and the category-empty state. The standalone
  settings transfer restart journey stalled on both attempts
  (`batch5-settings-transfer-retry.log`). The codec and selection checks
  in `settings_transfer_test.dart` passed.
- Eight changed Dart files analyzed cleanly. All 39 architecture checks
  passed. Developer links, feature selectors, the 67-category catalog
  and `git diff --check` passed.
- Windows companion Release build and `--self-test` passed. The native
  preview renderer produced 62 PNGs. Android debug and instrumentation
  APKs built on Gradle 9.3.1 with JDK 21. Native instrumentation on a fresh
  API 35 emulator passed 32 cases at 180 and 380 dp widths, 100% and 150%
  text, both palettes, and empty and populated data. The failing 180 dp
  Tasks case showed the footer below its 48 dp target. Matching Android
  pixel rounding preserves the footer. The compact Calendar date action
  was shortened after visual inspection. The final run checks that action
  for truncation and checks the one-use completion capability.
  `batch5-native-android-date-final.log`.

### Captures

Root `C:/Users/User/Documents/Codex/Todorbit-batch5-renders/`.

| Surface | Evidence |
|---|---|
| Windows Flutter | `windows-settings-light.png`, `windows-theme-light-150.png`, `windows-backups-dark-150.png`, `windows-sync-offline-dark.png`, `windows-trash-light-150.png` |
| Android Flutter | `android-settings-dark-150.png`, `android-sync-pending-light-150.png`, `android-sync-success-dark.png`, `android-sync-error-light-150.png`, `android-conflict-dark-150.png`, `android-shared-files-light-150.png`, `android-privacy-dark-150.png`, `android-privacy-ime-dark-150.png` |
| Windows native companion | `native-windows/tasks-light-100.png` and `native-windows/calendar-dark-150.png` are representative companion-rendered previews. |
| Android native RemoteViews | `native-android/tasks-light-180x180-1-font100-dpi420-local.png`, `native-android/tasks-dark-380x540-1-font150-dpi420-local.png`, `native-android/calendar-dark-180x180-1-font150-dpi420-local.png`, `native-android/calendar-light-380x540-1-font100-dpi420-local.png` and measured `footer-bounds.json`. |

The five implementation batches are ready for final app-wide review.
[Deferred checks](DEFERRED_VERIFICATION.md#batch-5-settings-sync-and-widgets-2026-11-24)
include the complete settings transfer journey and device acceptance.

## Batch 4 Focus, Habits and Goals (2026-11-24)

Baseline `fcc5307`. Verified application source `6815424`.
Windows host, Flutter 3.47.7, Dart 3.13.5, in-memory records and disposable
APPDATA and LOCALAPPDATA. Harness and logs are in `.buildlog/ui-redesign/`.

```text
flutter test --no-pub --concurrency=2 --reporter expanded .buildlog/ui-redesign/batch4_render_test.dart test/uiux03_focus_widget_test.dart test/focus_quick_start_test.dart test/uiux03_navigation_test.dart test/focus_session_test.dart test/time_tracking_repository_test.dart test/time_tracking_widget_test.dart test/prompt2_task_timer_test.dart test/habits_widget_test.dart test/habits_repository_test.dart test/goals_widget_test.dart test/goals_repository_test.dart test/habit_goal_editor_layout_test.dart test/mobile_workspace_test.dart
flutter test --no-pub --concurrency=2 --reporter expanded .buildlog/ui-redesign/batch4_render_test.dart
flutter test --no-pub --concurrency=2 --reporter expanded test/mobile_workspace_test.dart --plain-name "stays usable on a small phone"
flutter test --no-pub --concurrency=2 --reporter expanded .buildlog/ui-redesign/batch4_render_test.dart --name "android-[hg]"
flutter test --no-pub --concurrency=2 --reporter expanded .buildlog/ui-redesign/batch4_render_test.dart test/goals_widget_test.dart test/habit_goal_editor_layout_test.dart test/mobile_workspace_test.dart --name "[Gg]oal"
dart analyze <13 Dart paths changed from fcc5307 to 6815424>
dart analyze lib/features/goals/goals_view.dart
python -m unittest discover -s tools -p test_architecture_boundaries.py
python tools/dev/check-docs.py
git diff --check fcc5307
```

- `batch4-tests.log`: 65 focused behavior tests passed, including Focus
  lifecycle and recovery, time accounting, habit correction and recurrence,
  and goal milestones and linked progress. The initial render run had one
  harness failure tapping a partially visible chip. The rerun scrolls the
  chip into the viewport before tapping.
- `batch4-renders-final.log`: 13 render scenarios passed. The final version
  keeps the clock and primary action in the first compact viewport and
  keeps form actions above the simulated IME.
- `batch4-shell-final.log`: four small-phone tests passed, including New task
  opening from Workspace actions in Habits and Goals. The five Android Habits/Goals render scenarios passed with scroll and check-in assertions (`batch4-phone-actions.log`). A final history readability pass verified four goal tests and five goal render scenarios (`batch4-goal-history-final.log`).
- `dart analyze` on the 13 changed Dart paths, 39 architecture checks,
  developer link and catalog validation, and `git diff --check` passed.

20 inspected PNGs use production Flutter widgets, synthetic records and
platform-specific fonts under
`C:/Users/User/Documents/Codex/Todorbit-batch4-renders/`.

| Surface | PNG names |
|---|---|
| Windows Focus | `windows-focus-running-light`, `windows-focus-paused-dark-150`, `windows-focus-work-log-light`, `windows-focus-settings-dark-150` |
| Android Focus | `android-focus-running-light`, `android-focus-break-dark-150` |
| Windows Habits and Goals | `windows-habits-light`, `windows-habits-empty-dark-150`, `windows-goals-dark`, `windows-goal-editor-light-150` |
| Android Habits | `android-habits-dark-150`, `android-habit-editor-light-150`, `android-habit-editor-light-150-ime`, `android-habits-check-in-dark-150` |
| Android Goals | `android-goals-light-150`, `android-goals-empty-dark`, `android-goal-editor-dark-150`, `android-goal-editor-dark-150-ime`, `android-goal-history-light-150`, `android-goals-progress-light-150` |

Batch 4 is ready as the visual baseline for Batch 5.
[Physical-device and release verification](DEFERRED_VERIFICATION.md#batch-4-focus-habits-and-goals-native-acceptance-2026-11-24)
remains pending.

## Batch 3 Calendar and event editing (2026-11-24)

Baseline `a2f71af`. Verified application source `0741dd2`. Tests ran
on Windows with Flutter 3.47.7 and Dart 3.13.5, in-memory records and
disposable APPDATA and LOCALAPPDATA.

| Check | Evidence |
|---|---|
| Focused Flutter run | 129 tests and 15 render scenarios passed. Covered move and recurrence, cross-midnight and viewport resize, pointer cancellation, zoom and reduced motion, undo/redo, alarm migration, persistence, contrast, filter and date following, form layout and draft safety. `batch3-checkpoint-tests.log`. |
| Final Month overflow refinement | Ten focused tests and four refreshed render scenarios passed in `batch3-month-final.log`. The render check reaches the compact overflow action at 800 dp and 150% text. |
| Static and developer checks | Analysis of 17 changed Dart paths passed, and the final Month file passed follow-up analysis. All 39 architecture checks passed. Developer links, map, feature catalog and `git diff --check` passed. The `calendar-ui` verification plan resolves. |

Logs and the production-widget render harness are under
`.buildlog/ui-redesign/`. The baseline Week reproducer
(`batch3-week-baseline.log`) found no actionable all-day row even though
the event was in the day projection. The interactive Week now opens that
event and exposes the planned task in its date-only row. The first renders
also exposed unlabeled narrow overlaps, missing carry-over labels after
scrolling, and a clipped Month overflow action at 150% text. The final
renders show abbreviated lane labels with full hover/semantic details,
a continuation label anchored within its visible card and a compact
overflow count with a descriptive tooltip.

The 20 PNGs are in `C:/Users/User/Documents/Codex/Todorbit-batch3-renders/`.
The harness uses production Flutter widget trees, synthetic data and
platform-specific fonts.

| Surface | Final files |
|---|---|
| Windows Month | `windows-month-light.png`, `windows-month-narrow-light-150.png`, `windows-month-narrow-overflow-light-150.png` |
| Windows Week | `windows-week-dark.png`, `windows-week-narrow-dark-150.png` |
| Windows Day and gestures | `windows-day-light.png`, `windows-legacy-day-dark.png`, `windows-day-drag-light.png`, `windows-day-resize-light.png` |
| Windows Event Create/Edit | `windows-event-create-light.png`, `windows-event-edit-narrow-dark-150.png` |
| Android Calendar | `android-month-light.png`, `android-week-dark.png`, `android-day-dark.png`, `android-day-empty-light.png`, `android-month-narrow-dark-150.png`, `android-month-narrow-agenda-dark-150.png` |
| Android Event Create/Edit | `android-event-create-narrow-light-150.png`, `android-event-create-ime-light-150.png`, `android-event-edit-dark.png` |

The move and resize captures were taken with the pointer held and a
proposal active. Both gestures were canceled and all persisted event
intervals matched their starting values. The Android IME capture uses a
simulated inset. Batch 3 is ready as the visual baseline for Batch 4.
[Physical and release verification](DEFERRED_VERIFICATION.md#batch-3-calendar-native-acceptance-2026-11-24)
remains pending.

## Batch 2 Inbox and task lists (2026-11-23)

Baseline `9921686`, verified source `2bf025f`. Flutter 3.47.7 and Dart 3.13.5
on Windows, using in-memory records and disposable APPDATA and LOCALAPPDATA.
The capture harness and logs are in `.buildlog/ui-redesign/`.

- `batch2-tests.log` records 64 passing tests for the first implementation.
  The run covered MobileWorkspace, shared rows, saved views, the workspace
  toolbar, Today, quick-start timers and draft safety.
- `batch2-final-tests.log` records 39 regression tests and seven render cases
  passing after the saved sort and compact Add fixes. The command was
  `flutter test --no-pub --concurrency=2 --reporter expanded` on
  `mobile_workspace`, `app_task_row`, `saved_views`, `workspace_toolbar`,
  `today_workspace_redesign` and the capture harness. During earlier
  acceptance, the Windows saved-view fixture exposed a name mismatch between
  the persisted and UI sort enums. The regression uses two matching dates and
  verifies their order.
- `batch2-render-final.log` records all seven captures and the final geometry
  test passing after caption cleanup. That test checks the last row above
  the floating Add button, compact toolbar access, and editor help above the
  Save bar. The first help assertion ran before the scroll layout settled.
- `batch2-checkpoint-analyze.log` records clean analysis of 10 Dart paths.
  The 39 architecture-boundary tests, developer doc checks and
  `git diff --check` passed.

Final offscreen Flutter captures use production widgets under
`C:/Users/User/Documents/Codex/Todorbit-batch2-renders/`.

- Windows captures include `windows-inbox-light.png`, `windows-all-dark.png`,
  `windows-project-narrow.png` and `windows-saved-dark.png`.
- Android captures include `android-inbox-narrow.png`, `android-all-dark.png`
  and `android-overdue-empty.png`.

Reviewed light and dark layouts, scoped event and task sections, long titles,
the empty Overdue view, and the dense Inbox at 320 dp and 150% text. Batch 2
is suitable as the visual baseline for Batch 3. Physical-device, native
assistive input and packaged release checks remain pending.

## Batch 1 visual refinement and acceptance (2026-11-23)

Baseline `23f31fe`. Verified source `586e3a3` on Windows using Flutter
3.47.7 and Dart 3.13.5. Tests used disposable APPDATA and LOCALAPPDATA and
synthetic records. Logs and the capture harness are in `.buildlog/ui-redesign/`.

| Check | Result |
| --- | --- |
| `flutter test --no-pub --concurrency=2 --reporter expanded` on `mobile_workspace`, `task_editor_schedule_layout`, `task_editor_ui_polish`, `task_editor_ui_consistency`, `today_workspace_redesign`, `workspace_draft_safety` and the render harness | 59 regression tests and 11 render cases passed after compact navigation correction. `batch1-final-tests.log`. |
| Same command on the three task editor suites and `today_workspace_redesign` plus the render harness | 10 tests and 11 render cases passed after the title input change. `batch1-title-tests.log`. |
| First focused pass on `app_task_row`, `workspace_toolbar` and `focus_quick_start` | Passed on the task-row and Today toolbar changes. `batch1-tests.log`. Two editor checks in that run failed because the moved Edit recurrence section displaced controls outside the lazy list viewport. Create retains the new Repeat position, and the Edit group retained its place after Organization. The later passes include those editor checks. |
| `flutter analyze --no-pub` on 13 changed Dart files, architecture tests, docs checks and `git diff --check` | No analyzer issues, 39 architecture checks passed, zero documentation errors and no whitespace errors. |

Final offscreen Flutter captures are in
`C:/Users/User/Documents/Codex/Todorbit-batch1-acceptance/`:

- Windows Today: `windows-today-light.png` and `windows-today-narrow.png`.
- Windows editor: `windows-create-light.png`, `windows-editor-dark.png`,
  `windows-narrow-large-text.png` and `windows-narrow-dark-large-text.png`.
- Android Today: `android-today-light.png`, `android-today-dark.png` and
  `android-today-narrow-large-text.png`.
- Android forms: `android-create-large-text.png` and
  `android-edit-light-large-text.png`.

The 800 dp Windows captures show both date controls and the reachable save
action. The 320 dp Android capture confirms the title and toolbar fit at 150%
text, with named navigation targets tested separately. The final Android Edit
capture shows the title wrapping. Batch 1 is accepted as the visual reference
for Batch 2. Native device, IME, assistive input and release checks remain
pending under [Deferred verification](DEFERRED_VERIFICATION.md).

## Todorbit UI redesign pilot (2026-11-23)

Windows 11, Flutter 3.47.7 (`abaf9c5237`), Dart 3.13.5 and the repository
lockfile. Source `bb37558` on `feature/todorbit-ui-redesign-2`. Flutter
tests used disposable APPDATA and LOCALAPPDATA paths and synthetic fixtures.
Logs are in `.buildlog/ui-redesign/`.

| Scope | Verification | Result |
| --- | --- | --- |
| Changed Dart source and tests | `flutter analyze --no-pub <20 changed Dart paths>` | Passed, no issues. `visual-polish-analyze.log`. |
| Final UI polish | `flutter test --no-pub --concurrency=2 --reporter expanded` on `today_workspace_redesign`, `app_theme`, `window_theme`, `mobile_workspace`, `task_editor_schedule_layout`, and `task_editor_ui_consistency`, plus the six offscreen render cases | 37 tests and six render cases passed. `visual-polish-test.log`. |
| Broader pilot checks before the final visual polish | Same command, also covering `app_task_row`, `theme_customization`, `task_editor_ui_polish`, `workspace_draft_safety`, `focus_quick_start`, `settings_transfer`, `profile_isolation` and `prompt7_cache_correctness` | 99 tests and six render cases passed. `final-test.log`. The subsequent patch changed search borders, wordmark layout, scrollbar presentation and the floating action button theme. |
| Layer boundaries and docs | `python -m unittest discover -s tools -p test_architecture_boundaries.py`, `python tools/dev/check-docs.py`, `git diff --check` | 39 architecture checks passed, zero documentation errors and no whitespace violations. |

The first run exposed missing screen-reader values on the resize handle and
a 51 dp overflow in the Habits header on a 320 dp viewport at 150% text.
The handle now announces both current and adjusted values. Habits scrolls its
header with the content. The initial screenshots caught a wrapping sidebar
wordmark and nested search borders, which the final render confirms are fixed.

The six final images were rendered in Flutter's host engine using the production
Windows and Android workspace widgets. Inspected desktop 1440×900 light and dark
with a selected task, desktop 800×720 at 150% text, and Android 390×844 in
light and dark and with Create at 150% text. The Windows preview in the README
uses synthetic tasks. Physical devices, operating-system integration, packaged
builds and performance profiling remain pending.

## Release candidate host baseline (2026-11-21)

Tested `ca57dcb9afae73432fff4d2a376b77f770694c1d` on
`codex/todorbit-release-candidate`, Windows 11 Pro 10.0.26200, Flutter 3.47.7
and Dart 3.13.5, 19:06–19:47 UTC+03:00. The candidate branches from the
verified repair with identical tracked source, assertions, lockfile and
configuration. Reused its 55 targeted results without a separate rerun.
The new run used disposable child `APPDATA` and `LOCALAPPDATA`.
Logs are under `.buildlog/verify/rc-ca57dcb/`.

| Command | Result |
| --- | --- |
| `flutter analyze --no-pub` | Passed, no issues. `analyze.log`. |
| `python -m unittest discover -s tools -p test_architecture_boundaries.py` | 39 passed. `architecture.log`. |
| `flutter test --no-pub --concurrency=1 --reporter expanded` | 1,227 passed, 9 skipped, 0 failed in 37m02s. `flutter-test.log`. |

Backups disconnect, PIN restart and updater conflict detection passed unchanged.
The earlier runs recorded a Backups `pumpAndSettle` timeout during initialization,
a PIN fixture timeout followed by a missing temporary file, and contention for
the Windows updater handoff mutex. These failures did not recur in the serial run.

All four crash cases passed. The harness lock covers only worker startup through
exit to protect the shared JIT SQLite DLL. Workers still die at the same database
barriers and assertions cover exact committed or rolled-back state after reopen.
The independent SQLite lease race, task CAS tests, and durable incoming restart
also passed with their own fixtures.

The Beta 25 Windows, Android and 16 KiB runtime CI runs are confirmed successful
at `6b75a559a1b7d3f9d849ba9ed27c7a291124d554`. Their packages and checksums
remain evidence for that release. The candidate adds compiled Flutter UI
changes. See [remaining release gates](DEFERRED_VERIFICATION.md#release-candidate-build-and-acceptance-2026-11-21).

## Focused timer, editor, and sync regression repair (2026-11-21)

Windows 11 Pro 10.0.26200, Flutter 3.47.7 `abaf9c5237`, Dart 3.13.5. Executed
between 10:39 and 10:45 UTC+03:00 on `design-foundation-docs`. Baseline
`3621e35faf49256c7d0f600db0d93a01df1a0b16`. Patched Dart source fingerprint
`42f437a3f0690b7506423b94685762b57dfd0297b05ddcf50b9a55a2ded133c4` is the
SHA-256 of the newline-delimited Git blob IDs and paths in the analyzer order
below. Lockfile blob `d8bcda914402d58613854dcce3b2e6ae6d461f76` and analyzer
config blob `b184301c4d403ce431eb7a76613f9c30be8fa309`. Tests used disposable
`APPDATA` and `LOCALAPPDATA`, in-memory databases and synthetic disk fixtures.
Local logs are under `.buildlog/regression-3621e35/`.

| Invocation and scope | Source and result | Reason |
| --- | --- | --- |
| Antigravity `task-1736` and `task-1738` logs | Historical failures. Both logged the timer tooltip, missing running badge, editor helper, and incoming timeout. Only `task-1738` logged the crash worker DLL lock. | Used the assertions and stack traces for diagnosis. No pass reused. |
| `flutter test --no-pub --concurrency=1 --reporter expanded test/sync_incoming_repository_test.dart` | Baseline. **8 passed**, including the 1,025-operation case in about 18s. `incoming-baseline.log`. | Isolate the fixture from reported full-suite load. |
| `flutter test --no-pub --concurrency=3 --reporter expanded test/sync_crash_recovery_test.dart test/sync_apply_crash_recovery_test.dart test/sync_incoming_repository_test.dart` | Patched. **12 passed**, including four forced worker deaths and durable work across restart. `sync-final.log`. | Verify the shared harness with concurrent suites and the narrowly scoped fixture timeout. |
| `flutter test --no-pub --concurrency=2 --reporter expanded test/focus_quick_start_test.dart test/prompt7_cache_correctness_test.dart test/window_theme_test.dart test/prompt2_task_timer_test.dart test/app_task_row_test.dart test/task_editor_ui_consistency_test.dart` | Patched. **43 passed**. `ui-final.log`. | Verify direct timer entry and status independence, row and compact timer state, shared row, and create/edit layout with increased text size. |
| `flutter analyze --no-pub lib/features/shared/app_task_row.dart lib/features/workspace/workspace.dart test/focus_quick_start_test.dart test/support/sync_crash_barrier.dart test/sync_crash_recovery_test.dart test/sync_apply_crash_recovery_test.dart test/sync_incoming_repository_test.dart test/window_theme_test.dart` | Patched. **Passed**, no issues. `analyze.log`. | Verify all changed Dart files. |
| `dart format` on six changed tests and support files, then `dart format --output=none --set-exit-if-changed` on the eight analyzer paths | Patched. Six test/support files needed no formatting. Whole-file check **flagged pre-existing formatting** in `app_task_row.dart` and `workspace.dart`. `format.log`. | Checked read-only copies of both files at baseline and compared the patched formatter diff. Kept the formatter-only churn out of the patch. |
| `git diff --check` and final diff review | Patched. **Passed**. | Check whitespace and scope. |
| Live Flutter inspection and hot reload | **Skipped**. DTD discovery found no running debug app. | Used isolated host widget tests. No Windows or Android application build was run. |

The [candidate baseline](#release-candidate-host-baseline-2026-11-21) records
the follow-up full suite and remaining release gates.

## Beta 25 Publication & Verification (2026-11-20, UTC+03:00)

`feature/todorbit-release-p8`, release commit `6b75a559a1b7d3f9d849ba9ed27c7a291124d554`, tag `v1.0.19-beta.25`, published `1.0.19-beta.25+48`:
- **Windows CI**: [Run 44694169827](https://github.com/2HIK4/Todorbit/actions/runs/44694169827) in 29m43s (**SUCCESS**).
  - Full suite: 1,180+ tests passed (0 failed).
  - Developer routes & background sync schema: PASS.
  - Desktop Google Drive release configuration: verified.
  - Windows Release compilation (`tools/build-windows-release.ps1`): PASS.
  - CRT bundle validation (`tools/test-windows-crt.ps1`): PASS.
  - Portable package creation (`tools/build-portable.ps1`): PASS.
  - Native sync writer with disposable profile (`test_driver/native_sync_writer_test.dart`): PASS.
  - Background sync barriers (`tools/test-background-sync.py`): PASS.
  - Native widget self-test in disposable profile (`TodorbitWidget.exe --self-test`): PASS.
  - Inno Setup installer compilation (`installer/build-installer.ps1`): PASS.
  - Windows release checksums (`tools/write-release-checksums.ps1`): PASS.
- **Android CI**: [Run 44694185735](https://github.com/2HIK4/Todorbit/actions/runs/44694185735) in 9m55s (**SUCCESS**).
  - `android` job: 9m51s, static analysis, unit/widget tests, python verification, and debug APK build with 16-KiB alignment PASS.
  - `android-workflow` job: 7m58s, emulator update workflow tests PASS.
- **Android 16 KiB Runtime CI**: [Run 44699666409](https://github.com/2HIK4/Todorbit/actions/runs/44699666409) in 3m41s (**SUCCESS**).
  - `runtime` job: verified upgrade acceptance and persistence on `google_apis_ps16k` API 36 emulator.
- **Lightweight CI**: Validated locally in worktree across 13 critical regression test suites (103/103 passed in 3m02s) + documentation validation (0 errors) + developer tools (9/9 passed) + workflow contracts (5/5 passed) + architecture boundaries (39/39 passed).
- **Architecture Unit/Widget Suites**:
  - `tools/test_architecture_boundaries.py`: 39/39 PASS.
  - `test/sync_status_button_test.dart`: 7/7 PASS.
  - `test/calendar_workspace_boundary_test.dart`: 3/3 PASS.
  - `test/app_controller_refresh_mapping_test.dart`: 5/5 PASS.
  - `test/arch_06_state_encapsulation_test.dart`: 3/3 PASS.
  - `test/arch_07_repository_encapsulation_test.dart`: 11/11 PASS.
  - Reconciliation of reported suite: exactly 197 assertions across the verified test files.
- **Published Assets**: All 10 Windows and Android release assets uploaded and verified with SHA-256 digests. Updaters (`SoftwareUpdateService` and `AndroidUpdateService`) verified. [Receipt](UIUX06_BETA_25_PUBLICATION.md).

## Beta 24 Windows CI verification & publication (2026-11-19, UTC+03:00)

`feature/todorbit-release-p8`, integrated commit `16de251cc0208ade5d54bbdebf26c60a278ac86f`, tag `v1.0.19-beta.24`.
- **Windows CI**: [Run 44411095342](https://github.com/2HIK4/Todorbit/actions/runs/44411095342) in 33m55s (**1,178 passed, 0 failed, 9 skipped**). All 12 previously failing tests resolved.
  - Full suite: 1,178 passed (including the 12 repaired widget, search, settings, and process-death cases).
  - Developer routes & background sync schema: PASS.
  - Desktop Google Drive release configuration: verified.
  - Windows Release compilation (`tools/build-windows-release.ps1`): PASS.
  - CRT bundle validation (`tools/test-windows-crt.ps1`): PASS.
  - Portable package creation (`tools/build-portable.ps1`): PASS.
  - Native sync writer with disposable profile (`test_driver/native_sync_writer_test.dart`): 1/1 PASS.
  - Background sync barriers (`tools/test-background-sync.py`): PASS.
  - Native widget self-test in disposable profile (`TodorbitWidget.exe --self-test`): PASS.
  - Inno Setup installer compilation (`installer/build-installer.ps1`): PASS.
  - Windows release checksums (`tools/write-release-checksums.ps1`): PASS.
- **Android CI**: [Run 44411102129](https://github.com/2HIK4/Todorbit/actions/runs/44411102129) (**SUCCESS**).
  - Static analysis, unit tests, and emulator update workflow tests PASS.
- **Android Release Candidate**:
  - `tools/build-android.ps1 -Mode Release`: Universal release APK generated (52.1 MB).
  - Production signed (`CN=Hussam Alkhatib`, versionCode 47, versionName `1.0.19-beta.24`).
  - 16-KiB native alignment verified across all 8 native `.so` libraries.
  - Assets prepared with `tools/prepare-android-release.py --apk-only`.
- **Publication**: Published pre-release `1.0.19-beta.24+47` at https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.24. All 10 release assets verified. [Publication receipt](UIUX05_BETA_24_PUBLICATION.md).

## Beta 24 release-blocker integration verification (2026-11-18, UTC+03:00)

`feature/todorbit-release-p8`, commit `12d7e46fe47d4da761b13b1be995b8c7420e157c`, integrating `fix/todorbit-beta24-release-blockers` (`cfde5b3b85d2cbc460be8fcf06075707c7481283`, base `253bc54eb74300505793cf0a6e5328a3858f23da`). [Report](UIUX05_BETA_24_PUBLICATION.md) and [Codex receipt](BETA24_CODEX_RELEASE_BLOCKER_FIXES_2026_11_18.md):
- **Focused Host Regression Matrix**:
  1. `test/sync_exchange_repository_test.dart`: **11/11 PASS** (reopen durability, retry byte matching, peer application, local presentation isolation).
  2. `test/beta24_calendar_sync_test.dart`: **2/2 PASS** (calendar date mid-drag deferral, immediate sync signaling).
  3. `test/prompt4_smart_reschedule_test.dart`: **20/20 PASS** (Smart Reschedule recurring event collision validation, Apply/Undo).
  4. `test/workspace_draft_safety_test.dart`: **26/26 PASS** (unsaved editor guards, Save/Discard/Keep editing, SQLite save failure fallback).
  5. `test/shared_inbox_store_test.dart`: **10/10 PASS** (Shared Inbox file ingestion, duplicate detection, atomic persistence).
  6. `test/shared_inbox_task_integration_test.dart`: **5/5 PASS** (independent task copy semantics, surviving inbox deletion).
  7. `test/database_initialization_test.dart`: **22/22 PASS** (Schema 29 forward compatibility, WAL mode, synchronous=FULL).
  8. `test/sync_journal_test.dart`: **9/9 PASS** (causal record ancestry, transaction rollback, tombstone tracking).
  - Total focused host test suite: **105 PASS, 0 FAIL, 0 SKIP**.
- **Static Analysis**: `flutter analyze --no-pub` -> **0 issues found** (85.2s).
- **Whitespace / Diff Check**: `git diff --check` -> **Clean** (0 whitespace/formatting issues).
- **Native Companion (.NET 10)**:
  - Release build: `dotnet build experiments/widget-shell-probe/widget-shell-probe.csproj -c Release` -> 0 warnings, 0 errors.
  - Self-test: `dotnet run --project experiments/widget-shell-probe -c Release -- --self-test` -> **PASS** (task revision safety, monotonic clocks, alarm projections, widget persistence).
- **Android Release Candidate**:
  - `tools/build-android.ps1 -Mode Release`: Universal release APK generated at `build/app/outputs/flutter-apk/app-github-release.apk` (52.1 MB).
  - Production signed with `android/key.properties` (versionCode 47, versionName `1.0.19-beta.24`).
  - SHA-256: `107BDBD497455AE80444D17C5DB33CF9DCE05287D2BE6A91C654BA5DD373DAE7`.
  - 16-KiB native alignment verified across all 8 native `.so` libraries (`tools/verify-android-artifact.py`).
- **GitHub Actions CI**:
  - Android validation: [Run 44390832263](https://github.com/2HIK4/Todorbit/actions/runs/44390832263) -> **SUCCESS** (8m29s).
  - Windows checks failed at `Run Flutter tests` with 1,166 passed, 12 failed and 9 skipped. Windows packaging was blocked. [Run 44390804115](https://github.com/2HIK4/Todorbit/actions/runs/44390804115), [failure classification](BETA24_WINDOWS_CI_FAILURE_FIXES.md).
- **Publication Status**: **BLOCKED** due to missing Windows release artifacts and failed Windows CI gate.

## Prompt 7 Performance Optimization & Safety Review (2026-11-18, UTC+03:00)

`feature/todorbit-performance-p7`, worktree `life_manager_worktrees/feature-todorbit-performance-p7`, base `016537ff32715b200a14be1e0a01595cf71b6cd3` (`016537f`, Prompt 6):
- [Receipt](PROMPT7_PERFORMANCE_OPTIMIZATION_2026_11_18.md) records systematic profiling, safety audit, durability restoration, and verification across critical test suites:
  1. Cache Correctness & Timer Behavior (`test/prompt7_cache_correctness_test.dart`): **14/14 PASS** (8s).
     - Validated `(stat.modified, stat.size)` cache checking in `AppearancePreferenceStore` and `CalendarPreferenceStore`.
     - Validated write idempotency, file deletion fallback, and cache invalidation.
     - Validated `projectTaskList` memoization invalidation across task, parent, and grouping changes.
     - Validated `BackupService._schemaCache` listing memoization, modification re-inspection, and corrupted file handling (-1).
     - Verified mandatory isolation and integrity validation on restore/import paths.
     - Verified `CompactTaskTimer` independent 1s ticking and task row status label parity without workspace rebuilds.
  2. Performance Benchmark Suite (`test/performance_benchmark_test.dart`): **1/1 PASS** (19s) with `PRAGMA synchronous = FULL`.
     - 15 representative scenarios measured against 120+ tasks, 50 events, 20 sessions, 14 backup snapshots.
     - Active timer 3s workload: reduced from 1839.41 ms to 749.44 ms (-59.3%) by eliminating 3 full-workspace rebuilds.
     - Warm return to foreground: reduced from 17.54 ms to 9.87 ms (-43.7%).
     - Disclosed synthetic test runner limitations: timings represent debug test runner elapsed time, not native AOT or hardware profiler CPU percentages; cold frame (+194 ms) and next-month nav (+483 ms) acknowledged as test harness variances and synchronous durability trade-offs.
  3. UI Audit Suite (`test/prompt6_ui_audit_test.dart`): **6/6 PASS** (3s).
  4. Pointer Cancellation Suite (`test/pointer_cancellation_scope_test.dart`): **1/1 PASS** (1s).
  5. Workspace & Task UX Suite (`test/workspace_test.dart`): **15/15 PASS** (33s).
  6. Smart Reschedule Suite (`test/prompt4_smart_reschedule_test.dart`): **16/16 PASS** (26s).
  7. Database Migrations & Atomic Creation (`test/database_initialization_test.dart`): **22/22 PASS** (1m 30s) verifying `PRAGMA synchronous = FULL` durability.
  8. Isolated Profile Journeys (`tools/dev/test-profile-journeys.ps1`): **15/15 PASS** (53s).
- Full static analysis: `flutter analyze --no-pub` -> **0 issues found** (16.3s).
- Code formatting and whitespace: `git diff --check` -> **0 issues found**.
- Invariants: Schema strictly preserved at 29, forward-only migrations, full SQLite durability in WAL mode, zero data loss, zero release publication.

---

## Prompt 6 Full App-Wide UI Audit & Interaction Polish (2026-11-18, UTC+03:00)

`feature/todorbit-full-ui-audit`, worktree `life_manager_worktrees/feature-todorbit-full-ui-audit`, base `b95474f`:
- [Receipt](PROMPT6_FULL_UI_AUDIT_2026_11_18.md) records systematic audit across desktop `Workspace` and mobile `MobileWorkspace` shells, repairs for screenshots 17-20 issues, and verified tests:
  1. Prompt 6 UI Audit Suite (`test/prompt6_ui_audit_test.dart`): **6/6 PASS** (hover/focus tokens, row width equality, subtask hierarchy, viewports 800x600 to 1920x1080 and 320x640 to 393x852, retention notice).
  2. Pointer Cancellation Suite (`test/pointer_cancellation_scope_test.dart`): **1/1 PASS** (`AppLifecycleState.inactive` pointer cancellation and hover flush).
  3. Workspace & Task UX Regression (`test/workspace_test.dart`): **14/14 PASS**.
  4. Shared Inbox Screen & Retention (`test/shared_inbox_screen_test.dart`): **7/7 PASS**.
  5. Shared Inbox Task Integration (`test/shared_inbox_task_integration_test.dart`): **4/4 PASS**.
  6. Smart Reschedule Regression (`test/prompt4_smart_reschedule_test.dart`): **15/15 PASS**.
  7. Task Composition & Subtasks (`test/task_composition_widget_test.dart`): **2/2 PASS**.
  8. Task Resources Regression (`test/task_resources_widget_test.dart`): **2/2 PASS**.
  9. Anchored Select Field Focus (`test/anchored_select_field_test.dart`): **6/6 PASS**.
- Full static analysis: `flutter analyze --no-pub lib/ test/` -> **0 issues found** (28.0s).
- Changed file formatting: `dart format` -> clean (100%).
- Diff check: `git diff --check` -> clean.
- Invariants: Zero schema migration, zero data loss, zero beta publication.

---

## Prompts 4 and 5 integration (2026-11-18, UTC+03:00)

`integration/ui-reliability-p4-p5`, worktree `life_manager_worktrees/integration-ui-p4-p5`, inputs `5a0e836` (Prompt 4: Smart Reschedule) and `3b98678` (Prompt 5: Android Share Inbox), baseline `62326bd`:
- [Receipt](INTEGRATION_P4_P5_2026_11_17.md) records independent review, async streaming enhancements, and full serial test passes across 8 critical areas:
  1. Prompt 4 Smart Reschedule (`test/prompt4_smart_reschedule_test.dart`, `test/smart_reschedule_widget_test.dart`): **20/20 PASS** (47s).
  2. Prompt 5 Shared Inbox (`test/shared_inbox_store_test.dart`, `test/shared_inbox_screen_test.dart`, `test/shared_inbox_task_integration_test.dart`, `test/shared_inbox_mobile_navigation_test.dart`): **23/23 PASS** (19s).
  3. Task Resources Regression (`test/task_resources_test.dart`, `test/task_resources_widget_test.dart`): **10/10 PASS** (23s).
  4. Task Composition, Subtasks & Scheduling (`test/task_composition_widget_test.dart`, `test/scheduling_repository_test.dart`, `test/calendar_event_move_recurrence_test.dart`): **24/24 PASS** (36s).
  5. Calendar Responsiveness & Event Metadata (`test/prompt3_calendar_events_test.dart`, `test/calendar_test.dart`, `test/event_editor_layout_test.dart`): **15/15 PASS** (35s).
  6. Timer State, Focus & Workspace Navigation (`test/uiux03_focus_widget_test.dart`, `test/uiux03_navigation_test.dart`, `test/workspace_test.dart`): **18/18 PASS** (39s).
  7. Critical Persistence & Concurrency Tokens (`test/repository_test.dart`, `test/task_revision_concurrency_test.dart`, `test/database_initialization_test.dart`): **38/38 PASS** (1m 37s).
  8. Sync & Backup Compatibility (`test/cloud/sync_engine_test.dart`, `test/sync_apply_repository_test.dart`, `test/backup_service_test.dart`): **55/55 PASS** (3m 16s).
- **Consolidated Verification**: **203 distinct PASS / 0 FAIL / 0 SKIP**.
- Full static analysis: `flutter analyze --no-pub lib/ test/` -> **0 issues found** (15.2s).
- Changed file formatting: `dart format` -> clean.
- Diff check: `git diff --check` -> clean.
- Architecture Invariants: SQLite Schema preserved at 29; zero schema migrations; zero cloud sync bloat for unattached inbox files; zero beta publication.
- Platform note: Java/Gradle host environment unconfigured (`flutter doctor` reports `Could not determine java version`); native compile deferred honestly to Level 4 device acceptance.


## Prompt 4 Smart Reschedule (2026-11-17, UTC+03:00)

`feature/todorbit-smart-reschedule`, base `4d9292c`;
[final normalized source/assertion/config manifest](PROMPT4_SMART_RESCHEDULE_2026_11_17_SOURCE.json).
[Receipt](PROMPT4_SMART_RESCHEDULE_2026_11_17.md) records exact commands, intentional
pre-fix failures, interrupted capture, test-helper fixes and the real compact
PageStorage repair. Final focused batch19 + delta2 (one repeated/one added) +
strengthened hierarchy1 (repeated) + adjacent safety43 + secondary surface1 =
**64 distinct PASS / 0 final FAIL / 0 SKIP**. Full analysis, changed-file format,
docs and diff checks PASS. Serial Windows host/Flutter3.47.7/Dart3.13.5, disposable
data. All65 integration-manifest fingerprints match; reuse unchanged critical41
and sync6 separately, without adding them to new counts. Offscreen theme/font
captures inspected; actual runtime/hot reload blocked by no DTD/symlink support.
No release acceptance claimed.

## UI-REL-05 (Prompt 5 Authoritative) — Android Shared Files Inbox & Task Resource Integration (2026-11-18, UTC+03:00)

Exact branch `feature/todorbit-android-share-inbox`, worktree `life_manager_worktrees/feature-todorbit-android-share-inbox`, base `4d9292c`:
- `test/shared_inbox_store_test.dart`: 10/10 PASS (1s).
  Covers empty store, single PDF ingestion, image MIME inference, sequential mixed ingestion, SHA-256 duplicate content detection, filename sanitization, 32 MiB size rejection, single deletion, batch deletion, and orphan staging cleanup.
- `test/shared_inbox_screen_test.dart`: 7/7 PASS (6s).
  Covers empty state guidance, full list presentation with sizes/dates, search filtering by displayName, category filter chips (All, PDFs, Images, Docs, Other), preview/open via `WindowsResourceDialog` / `FileProvider`, single file deletion confirmation dialog (`ISS-C11`), and multi-select batch deletion.
- `test/shared_inbox_task_integration_test.dart`: 5/5 PASS (8s).
  Covers `From Shared Inbox` button in draft resources section, draft task creation with cancel vs save semantics (cancelling leaves zero DB rows and preserves inbox original), persisted task attachment creating durable BLOB copy in `task_resources`, independent copy semantics (deleting task attachment does not delete inbox original and vice versa), and picker dialog duplicate attachment prevention.
- `test/shared_inbox_mobile_navigation_test.dart`: 1/1 PASS (2s).
  Covers `MobileWorkspace` drawer containing `Shared Files` navigation tile and navigating directly to `SharedInboxScreen`.
- `test/task_resources_test.dart` + `test/task_resources_widget_test.dart`: 10/10 PASS (27s).
  Level 2 critical regression checks verifying managed copies, external references, subtask mapping, oversized file rejection, tamper rejection, and resource UI controls.
- `test/repository_test.dart`: 8/8 PASS (12s).
  Level 2 critical persistence verification (Schema 29, task lifecycle, concurrency tokens, fixed events, and v1 migration preservation).
- Static Analysis: `flutter analyze --no-pub lib/ test/` -> 0 issues found (12.4s).
- Total checks: 41 focused tests executed, 41 passed (0 failures).
- Root-cause diagnosis & harness fix: Resolved earlier fake-async timeout in `shared_inbox_task_integration_test.dart` by wrapping asynchronous native file I/O operations (`LifeRepository.addDraftResources`, `LifeRepository.attachManagedFile`) in `tester.runAsync()`, switching `SharedInboxStore` manifest loading to synchronous `loadSync()` to avoid infinite `CircularProgressIndicator` animation deadlocks in widget test harness, and using `tester.scrollUntilVisible` for lazy drawer items.
- Preserved SQLite Schema at 29; zero migrations, zero cloud sync bloat for unattached inbox files, zero beta publication.

## Prompts 2/3 integration (2026-11-17, UTC+03:00)

`integration/ui-reliability-p2-p3`, base `5803e52`, inputs `9f7b3e3` / `b3ee745`;
[final normalized source/assertion/config manifest](INTEGRATION_P2_P3_2026_11_17_SOURCE.json).
[Receipt](INTEGRATION_P2_P3_2026_11_17.md) records every command, four intentional
pre-fix failures, first repair check and final passes: combined prompts43,
critical persistence41, shared UI29, sync compatibility6, timer accounting3 =
**122 distinct PASS / 0 final FAIL / 0 SKIP**. Full `flutter analyze --no-pub`
PASS; four follow-up Dart files format PASS; `git diff --check` PASS. Serial
Windows host, Flutter3.47.7/Dart3.13.5, disposable data. Reused exact matching
repository-only P2 evidence separately; shared controller/UI receipts invalidated
and rerun. Native launch blocked by symlink support/no DTD target; physical and
release acceptance remains pending, not inferred from host results.


## Prompt 2 task timer/composition (2026-11-17 20:38 +03:00)

Base `5803e52`, branch `feature/todorbit-task-ux`; [final source/assertion/config manifest](PROMPT2_TASK_UX_2026_11_17_SOURCE.json).
[Receipt](PROMPT2_TASK_UX_2026_11_17.md) retains exact commands and failed/debug
iterations. Serial Windows host/Flutter 3.47.7/Dart 3.13.5; disposable data only.
Final focused batch PASS43; final dialog callback follow-up PASS2 (one repeated,
one added) =44 distinct focused checks. Lifecycle/accounting PASS3; filtered adjacent PASS3 (two sync timer
ownership checks and one mobile row). Full relevant analysis + follow-up PASS,
22 changed Dart format PASS, diff check PASS. New `task-timers` gate plan resolves.
Changed timer/Trash/UI behavior invalidated prior receipts; unchanged assertions
are reused after the narrowly verified dialog callback follow-up. Physical/live,
full integration and release acceptance are pending, not inferred from host passes.

## UI-REL-03 (Prompt 3 Authoritative) — Calendar responsiveness, event metadata (categories & projects), color picker scrolling, and month navigation prefetch (2026-11-17, UTC+03:00)

Exact branch `feature/todorbit-calendar-events`, worktree `life_manager_worktrees/feature-todorbit-calendar-events`:
- `test/prompt3_calendar_events_test.dart`: 9/9 PASS (19s). Covers:
  1. Month cells showing meaningful first items and clickable `+N` or `+N more` count affordance on narrow window widths (420px, 520px, 680px) without disappearing or overflowing.
  2. Calendar content filter (Both / Events only / Tasks only) discoverability on narrow desktop widths without layout overflow.
  3. Event category and project selector assignment, raw SQLite column persistence (`fixed_events.category_id`, `fixed_events.project_id`).
  4. In-editor dynamic creation of new categories and projects (`+ New Category`, `+ New Project`) with immediate assignment.
  5. Old events without category/project remain valid with null assignments and display 'None / Inbox' and 'None'.
  6. Custom event color picker preserving steady scroll offset during user drag, palette switching (`ChoiceChip`), and hex editing without snapping back.
  7. Color picker dialog (`ColorPickerDialog`) maintaining steady scroll offset under touch/mouse wheel drag and text editing.
  8. Month navigation prefetch window (adjacent 3-month span `<= 93` days) showing events immediately with zero blank flicker.
  9. Rapid back/forward month navigation clicks guarded against race conditions or stale months.
- `test/event_editor_layout_test.dart`: 3/3 PASS (6s) verifying AnchoredSelectField category/project selectors and form layout.
- `test/calendar_test.dart`: 3/3 PASS (13s) verifying calendar conflict indicators, content filters, and event/session creation.
- `test/stage2_ui_regression_test.dart`: 18/18 PASS (35s) verifying mobile agenda, all-day boundaries, color dialogs, and IME layout.
- `test/repository_test.dart`: 8/8 PASS (10s) Level 2 critical persistence verification (Schema 29, event and task lifecycle, v1 migration).
- Static Analysis: `flutter analyze --no-pub` -> 0 issues found (12.7s).
- Total checks: 41 focused tests executed, 41 passed (0 failures). No beta publication.

## Beta22 final publication acceptance (2026-11-15)

[Publication receipt](UIUX03_BETA_22_PUBLICATION.md), exact tag/source1a5560a:
Windows43743309457 PASS1022/9 opt-in skips, full analysis and all packaging/native/
configuration gates; Android43743313599 and lightweight43743313640 PASS. Replacement
production APK runtime43741858701 PASS on actual16384-byte pages, bound to final
APK hash and unchanged62593e3 product trees. Normal Windows host profile schema29/
integrity PASS; owner-reported task create/Details editing/Focus start-pause PASS.
Both composition tests PASS after the narrow test-only correction. Production
public updater network check PASS6s, Windows setup/portable and Android ARM64/x64
fromBeta21, code45/hash and Stable isolation. No actual updater install is claimed.
Published18:21:36Z, experimental/prerelease/latestfalse. Anonymous public asset verification PASS:ten download/hash contracts, full APK
and seven small-file hashes, Windows ranged bytes/server SHA256, historical
release/draft/asset identities and all old tag targets unchanged. Reuse prior84 focused checks and scoped
release evidence; no local full suite or unchanged binary rebuild was repeated.

## Beta22 publication CI repairs (2026-11-15)

Replacement source62593e3: Windows Release140.6s, signed Android Gradle324.5s,
packaging/byte/configuration/private-file/hash audits and3 artifact-specific updater
contracts PASS. Actual replacement APK 16-KiB runtime43741858701 PASS, SHA-256
`df851faed31acb1d683641f9f91a6a7981c65a31a9a5d9e99308cefc89ab485d`.
Normal Windows host app initializes an isolated schema29 database/integrity OK;
owner reports task create/Details editing/Focus start-pause PASS. Desktop automation
helper initialization failed; do not claim automated host interaction. Owner requested
normal-app testing; no further Sandbox runs. Windows CI43740731448:1021 pass/1 fail/
9 skip; restore the draft-editor fixture accidentally changed with the Details fixture.
Both composition cases PASS after correction; scoped analysis clean. Reuse these
unchanged packages/runtime on the test/docs-only follow-up; final exact-source CI
remains required. No local broad suite or second unchanged binary build.

[Publication verification](UIUX03_BETA_22_PUBLICATION.md) records initial exact-source
Windows CI `43732459000` (1004 pass/18 fail/9 opt-in skip), Android stale Details
fixture failure, its repaired host fixture PASS and Android CI `43734270117` PASS
on `acf739c`. Diagnosed three actual defects (invalid encoded-whitespace HTTP host,
narrow/large-text Trash controls and unconstrained visibility-menu labels) and
stale UI/schema fixtures. Focused failure rerun:15 pass/3 fail; repaired remaining
three plus extended Trash bulk cancellation:4/4 pass. Resource repository:7/7 pass;
workflow contracts:5/5 pass. Scoped 14-path analysis found one obsolete test import,
removed and reanalyzed cleanly. Existing 84-check evidence is reused for unchanged
boundaries. No local full suite. Product repairs invalidate the original package
and APK runtime identities for publication; replacement builds, exact-source CI
and actual replacement APK 16-KiB runtime are required.

## UIUX-03 beta 22 release-only preparation (2026-11-15, UTC+03:00)

[Candidate receipt](UIUX03_BETA_22_CANDIDATE.md) / [source and artifact identities](UIUX03_BETA_22_CANDIDATE_MANIFEST.json).
Source checkpoints `5f30fd9` / `865468d` / `41b6aff`; only version metadata and the
narrow Sandbox schema guard follow the completed review. Reused all 84 focused
passes/analysis after checking source/assertion/dependency equivalence. No full
suite or broad audit repeated. New release-specific evidence: schema-29 staging
regression fails before correction, then 7 helper checks PASS; Windows build,
packaged self-test, installer/portable/hash/configuration/CRT/byte audits PASS;
Android first build FAILS CMake discovery, corrected ignored local toolchain retry
PASSES, production signer/package/45-code/ABI/minSdk/alignment/metadata PASS;
3 actual-artifact production updater parser/channel/digest contracts PASS.
Clean Sandbox Beta21->22 installer registration/database-byte preservation,
portable schema29 reopen/integrity and uninstall/reinstall preservation PASS.
GUI migration/updater installation, real OAuth, Android 16-KiB runtime and required
exact-source CI are not claimed. All remote release/assets/tags unchanged.

## UIUX-03 independent review (2026-11-15, UTC+03:00)

Base `e7810d2` plus [dirty-source/assertion/dependency identities](UIUX03_REVIEW_SOURCE_MANIFEST_2026_11_15.json).
[Receipt](UIUX03_CODEX_REVIEW_2026_11_15.md) records every scoped invocation,
fixture/probe failure, confirmation and reason for reruns/reuse. 84 distinct focused
Flutter checks have final passing evidence, including migration/gate/kill safety,
resource/saved-view/visibility exchange, scheduled restore, schema-26/27/28 batch
read compatibility and old-client rejection, timer work/break/recovery boundaries,
atomic deletion, both navigation shells and schema-29 native writer compatibility.
Final analysis: 36 affected Dart paths, zero issues. Windows Release using the
existing approved configuration/CRT wrapper and isolated native self-test pass.
No full suite or unrelated broad audit repeated. Gemini's unbound implementation
summary was not counted as a source-matched pass. Actual Chrome/Android/physical
and exact-candidate acceptance remain deferred; no beta publication approval.

## DRV-01 beta 21 release qualification/publication (2026-11-15, UTC+03:00)

[Publication receipt](TODORBIT_BETA_21_PUBLICATION.md) records version 1.0.19-beta.21+44, code 44, Windows numeric PE 1.0.19.44.
OAuth configuration suite: `tools/test-google-drive-release-config.ps1` passes 20 checks.
Cloud & Sync unit test suites: `test/cloud/google_drive_test.dart` and `test/cloud/backups_cloud_page_test.dart` pass 23 tests; `test/sync_controller_test.dart` passes 2 tests.
Windows Release build bundle `todorbit-build.json` verified (`googleDriveEnabled: true`, desktop client ID `209146995786-37g75kar17ne5m6cs2vk3udll1eapr4s.apps.googleusercontent.com`).
Windows CRT validation: `tools/test-windows-crt.ps1` passes.
Android universal APK: production certificate `00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99` verified; all 8 native libraries 16 KiB load-segment aligned and APK ZIP page-aligned; non-debuggable; minSdk 26, targetSdk 36, code 44 verified.
All ten release assets and sidecar hashes match local build outputs.

## UIUX-02 beta 20 release qualification/publication (2026-11-15, UTC+03:00)

[Publication receipt](UIUX02_BETA_20_PUBLICATION.md) records checkpoint `6d32ce8`,
tag/source `6156613`, APK build-source equivalence, exact commands, failed CI
analysis (18 diagnostics), failed full host run (992 pass/7 fail/9 skip), seven
focused fixture repairs/pass, scoped analysis and final exact-source Windows CI
(999 pass/9 skip) with packaging/native gates. Signed APK build/alignment,
production certificate/code/manifest continuity, 16-KiB runtime and production
Android 42→43 retention pass. Sandbox actual Windows Beta 19→20 preserves
registration and populated database bytes; portable/schema/native checks pass.
All ten public assets/hashes and production updater service discovery pass;
Stable and all old releases/tags unchanged. Reused original UIUX-02 evidence and
unchanged-boundary Android validation; no duplicate local full product/JVM suite.
Physical/launcher/input/real-account acceptance remains in Deferred Verification.


## UIUX-02 independent review (2026-11-15, UTC+03:00)

Preserved HEAD `61bde1c`, dirty-source identities and every focused invocation,
failed preflight/regression/fixture attempt, reuse decision and tooling limit:
[review receipt](UIUX02_CODEX_REVIEW_2026_11_15.md). Fifteen distinct Flutter
checks and four JVM checks passed across scoped runs; no final all-suite claim.
Final missing visual cases: Dark/Light 360/393dp defaults and Dark 393dp/1.5×,
320dp/2×, 24 PNGs with observed metadata. Final scoped analyzer clean; earlier
wider scoped analyzer had two existing style infos and no errors/warnings.
Gemini counts lacked reusable exact-source receipts. Unchanged data/Sync/native
Windows boundaries were not rerun. Installed upgrade/Doze/platform acceptance
and unavailable DTD/official PyYAML skill validator remain accurately bounded.


## Linux helper-diagnostic portability repair (2026-11-14)

[Second cloud run](https://github.com/2HIK4/Todorbit/actions/runs/43637305743)
on `539d1df` passed analysis/docs, then failed a raw stderr substring assertion
because Linux PowerShell wrapped/styled the correct rejection message. Added
test-only diagnostic normalization plus a focused regression fixture; retained
nonzero/semantic error assertions. `python -m unittest discover -s tools -p test_dev_verify.py`:
9 passed in 15.512s locally; no product suite or build. See the
[existing infrastructure receipt](INFRA_CODEX_REVIEW_2026_11_14.md#focused-development-pr-and-first-cloud-execution-2026-11-14)
and `.buildlog/ci-activation/helper-repair-tests.log`. Production helper and all
workflow gates remain unchanged; cloud rerun is needed for the corrected harness.

## Focused PR first cloud CI and test-fixture lint repair (2026-11-14)

[PR #1](https://github.com/2HIK4/Todorbit/pull/1), base `053fa0f`, head `204b8d3`.
[Cloud run 43636796051](https://github.com/2HIK4/Todorbit/actions/runs/43636796051)
failed analysis on one unused local variable after successful Linux Flutter
3.47.7/Python 3.13.18, SDK/pub cache hits and locked dependency setup (about 46s).
The next Python/architecture/critical-test steps were skipped. Failure diagnostics
were uploaded and downloaded; no test pass is inferred from provisioning.
Two-line fixture cleanup preserves seed execution/assertions. Its scoped command
`flutter analyze --no-pub --no-fatal-infos test/calendar_series_integrity_review_test.dart`
passed with no issues (81.6s); full local tests/analysis/builds were not run.
Previous product evidence is reused for unchanged behavior; repaired cloud CI
and manual/default-branch acceptance are still pending. Full source/run/artifact
records: [existing receipt](INFRA_CODEX_REVIEW_2026_11_14.md#focused-development-pr-and-first-cloud-execution-2026-11-14),
ignored `.buildlog/ci-activation/`.

## Approved ARCH-01 checkpoint evidence reuse (2026-11-14, UTC+03:00)

No Flutter/Python tests, analyzer or platform builds rerun: all 22 approved byte
hashes and combined fingerprint
`5e86d6b2c495a15c8f1e1a3554473982a504ae6816cf7998d135c750542c3fa1`
match the reviewed manifest. Implementation/assertions/dependencies and host are
unchanged; only checkpoint documentation is added. Existing 18 architecture /
8 contract tests, CI lint/failure probe, plan and scoped analysis evidence reused.
Git/source preservation, staged-path/blob, sensitive-content, whitespace and
commit/index audits are documented in the
[existing receipt](ARCH01_CODEX_REVIEW_2026_11_14.md#local-checkpoint-scope-2026-11-14);
raw checkpoint records remain ignored under `.buildlog/arch01-checkpoint/`.

## ARCH-01 independent review and repairs (2026-11-14, UTC+03:00)

HEAD `9cfdd0c619abffd94f3dacef1a794cede12ba9d2`, branch
`codex/independent-beta-review`, dirty-source SHA-256
`5e86d6b2c495a15c8f1e1a3554473982a504ae6816cf7998d135c750542c3fa1`
([22-file manifest](ARCH01_REVIEW_SOURCE_MANIFEST_2026_11_14.json)). Exact commands,
local times, iterations, output locations and reuse reasons are recorded in the
[review receipt](ARCH01_CODEX_REVIEW_2026_11_14.md).

New Level 1 evidence: original scanner with six regression methods failed 14
subcases; repaired 15 passed; expanded production-checker/metadata/graph coverage
17 passed; scanner/URI/BOM assertions 17 passed. Final review reproduced one
false rejection of a normalized domain URI; resolved-only purity fix and expanded
assertions passed all 18 architecture tests. Contract compatibility
tests 8 passed. Scoped Flutter analysis exit 0, zero errors/warnings, one existing
style info. CI actionlint, exact-command synthetic failure propagation, feature
plan and exact-source/dependency checks passed. Formatting check exit 1 is the
unchanged month-view baseline's pre-existing body wrapping/spacing; four other
checked files clean. Prior-manifest comparison initially had a wrong diagnostic
expectation, corrected to all three extraction-only libraries; 49/52 other blobs
match. No product-source change resulted from those diagnostics.

Prior approved recurrence/resize/history/shared UI evidence reused for unchanged
fingerprinted boundaries. Gemini's un-fingerprinted results below remain reported
historical evidence; no independent all-44-pass claim (one tooling test was skipped).
No broad suite, builds, personal-profile or device run. No changed Level 2 boundary;
[deferred cloud/platform/release acceptance](DEFERRED_VERIFICATION.md) stays pending.
Final documentation/catalog validation: zero errors (logs 15/20); all 22 source
hashes current, expected paths/index/new-file whitespace checked (19);
`git diff --check` clean after documentation updates (16/21/22). Detailed results
are retained in `.buildlog/arch01-review/` and the linked receipt.

## ARCH-01: Calendar contract extraction and import boundary (2026-11-14)

Baseline `9cfdd0c619abffd94f3dacef1a794cede12ba9d2` on branch `codex/independent-beta-review`.
Focused verification for ARCH-01 pure calendar contract extraction and import boundary enforcement:
- **Contract & Calculation Unit Tests**:
  - `flutter test --no-pub --concurrency=1 test/calendar_contracts_test.dart`: 8/8 passed. Verifies `CalendarMode` enum declaration, member indices, string serialization (`byName`), calculation exact steps, textScale clamp [1.0, 2.0], result clamp [0, 30], and re-export identity through `calendar_view.dart`.
- **Existing Zoom & Capacity Regression Tests**:
  - `flutter test --no-pub --concurrency=1 test/calendar_zoom_controller_test.dart`: 5/5 passed. Proves `CalendarZoomController` transitions and anchor resolutions work with updated contract imports.
  - `flutter test --no-pub --concurrency=1 --plain-name "month capacity grows with height and shrinks with text scale" test/round3_calendar_test.dart`: 1/1 passed. Proves backwards-compatibility re-export via `calendar_view.dart`.
- **Architecture Boundary & Purity Checks**:
  - `python -m unittest tools/test_architecture_boundaries.py`: 9/9 passed in 0.014s. 5 synthetic fixture tests (relative/package import/export detection, contract impurity detection, comments/string literals false positive prevention) and 4 real-source checks confirming `calendar_contracts.dart` purity, zero child-to-root imports in `calendar_month_view.dart` and `calendar_zoom_controller.dart`, and re-export existence.
  - `python -m unittest discover -s tools -p "test_*.py"`: 44/44 passed in 23.2s.
- **Route Catalog & Documentation Checks**:
  - `python tools/dev/check-docs.py`: 0 errors across documentation and feature catalog routes.
  - `tools/dev/verify.ps1 -Feature calendar -Mode Feature -Plan`: verified plan includes `test/calendar_contracts_test.dart`.
- **Static Analysis, Formatting & Patch Hygiene**:
  - `dart format --output=none --set-exit-if-changed ...`: clean (0 changed).
  - `flutter analyze --no-pub --no-fatal-infos ...`: 0 errors, 0 warnings.
  - `git diff --check`: 0 whitespace issues.
Review queue entry updated in [AI Review Queue](AI_REVIEW_QUEUE.md) under `PENDING_CODEX_REVIEW`.
No database schema, sync, encryption, or native platform files touched. No release published.

## Reviewed INFRA-01 checkpoint hygiene (2026-11-14)

No tests/builds rerun: all 18 approved execution/instruction/dependency entries
match `D7C522EE5EFD79B6DFC1D58AE1D71B41805C5FCDD49AEAD5C3DC7445E6B127F1`.
Prior final seven-workflow actionlint/five shell-contract/doc passes reused;
only checkpoint documentation/manifest added. Explicit scope, index blob hashes,
sensitive-content/path scan, staged whitespace and post-commit preservation are
recorded in the [existing receipt](INFRA_CODEX_REVIEW_2026_11_14.md). No application,
schema, signing/release input or licensing changes. Cloud acceptance stays pending.

## INFRA-01 independent workflow verification (2026-11-14)

Source HEAD 8be2f04 plus dirty infrastructure; final execution/instruction hash
D7C522EE5EFD79B6DFC1D58AE1D71B41805C5FCDD49AEAD5C3DC7445E6B127F1. Raw logs/provenance in
.buildlog/infra01-review; exact invocations/failures/reuse in
[receipt](INFRA_CODEX_REVIEW_2026_11_14.md). Actionlint v1.7.12 upstream archive
checksum/digest verified. Baseline seven workflows lint clean (01); original
PowerShell first native failure masking reproduced. New focused Python shell
contracts: baseline 03 expected 9 failing subcases/one absent-rollup error;
corrected04 four pass; added routing assertion06 one extractor error;
corrected07 five pass; final Windows log/exit bodies08 five pass (9.766s).
Actionlint intermediate escaping failure02 fixed; 05/09 seven workflows pass.
SDK metadata lookup returned404; installed SDK3.47.7/Dart3.13.5/help verified,
Linux SDK download still pending. No broad Python/Flutter tests/analyzer/build,
cloud execution or personal account/profile used. Gemini reports remain qualified
historical evidence; unchanged source-fingerprinted boundaries reused.
Final documentation/path/hash/diff checks recorded in receipt.

## INFRA-01: Staged Testing & GitHub Actions CI Infrastructure (2026-11-14)

Baseline `8be2f048757348f7c2f522f048e23801e5dc749f` on branch `codex/independent-beta-review`.
Verification of testing infrastructure, GitHub Actions workflows, documentation routes, and representative Level 2 critical invariants:
- **Workflow YAML Validation**:
  - Executed official Dart YAML parser across all 7 workflows in `.github/workflows/` (`ci.yml`, `manual-verification.yml`, `windows-ci.yml`, `android-ci.yml`, `android-release.yml`, `android-16k-runtime.yml`, `pages.yml`). 7/7 files valid.
- **Documentation & Route Integrity**:
  - `python tools/dev/check-docs.py`: 0 errors across all routes, markdown links, architecture map paths, and catalog entries.
- **Developer Tool Unit Tests**:
  - `python -m unittest discover -s tools -p "test_*.py"`: 30/30 passed in 19.742s (`test_dev_verify.py`, `test_background_sync_schema.py`, `test_prepare_android_release.py`, `test_windows_sandbox_prepare.py`).
- **Representative Level 2 Critical Tests**:
  - `flutter test --no-pub --concurrency=1 test/database_initialization_test.dart test/migration_gate_test.dart test/task_revision_concurrency_test.dart test/event_recurrence_test.dart test/calendar_card_contrast_test.dart`: 42/42 passed in 2m 38s.
- **Static Analysis & Patch Hygiene**:
  - `flutter analyze --no-pub`: clean.
  - `git diff --check`: 0 issues.
Review queue entry updated in [AI Review Queue](AI_REVIEW_QUEUE.md) under `PENDING_CODEX_REVIEW`.
Deferred verification backlog created in [Deferred verification](DEFERRED_VERIFICATION.md).
No application code, database schema, or version numbers were changed. No release was published.

## Safe post-review Git checkpoint (2026-11-14)

No test/build invocation: source, assertions, dependencies and configuration match
all approved manifest entries (52 combined paths). Reused final independent-review
evidence; documentation and Git metadata do not invalidate those passes. Original
manifest fingerprints and explicit staging scope verified; final staged blob,
path/sensitive-content, whitespace and commit audits are recorded in the
[existing receipt](CALENDAR_CODEX_REVIEW_2026_11_14.md). CAL-01 restrictions remain.

## CAL-01 focused independent integrity review (2026-11-14)

Focused Critical-boundary review on `053fa0f` plus dirty tree; source manifest
`7CA1E1F46235FF58BCBB277379518F821AEBA971D4CF06D83AFE8BBCA063D8F1`.
Exact commands, timestamps, source/reuse decisions and all failures are in the
[existing receipt](CALENDAR_CODEX_REVIEW_2026_11_14.md), final CAL-01 section;
raw logs `.buildlog/cal01-integrity-review/01..13`. New pre-fix failures confirmed
inactive alarms and finite-end loss (01), then customized-occurrence master
translation (04). Corrected passes 03/06; clamped mapping 10 two pass; affected
series/history 11 eight pass; forced late-trigger rollback 13 one pass. Two-client
sync 07 initially failed an assertion against the fixture's independent 2050
revision clock; corrected assertion only, 08 one pass. Final distinct new coverage:
ten integrity cases plus one sync case. Targeted MCP analysis clear, formatting
recorded. DTD discovery empty; hot reload unavailable. Reused unchanged prior
boundaries and Gemini reports as qualified historical evidence; no automatic full
suite/platform builds/live Drive. Final docs/diff/hash checks recorded in receipt.

See [review receipt](CALENDAR_CODEX_REVIEW_2026_11_14.md).

## CAL-01: Final Recurrence Integrity and Series-Move Support (2026-11-14)

Baseline `053fa0f` + reviewed working tree, branch `codex/independent-beta-review`.
Implemented safe 1:1 ordinal-bijection exception and alarm migration for series moves, with atomic rollback and CAS safeguards:
- `RecurrenceRule.slotDateAtOrdinal(int ordinal)`: Pure civil date mapping across all recurrence kinds (daily, weekly, weekdays, monthly, yearly).
- `calendarSeriesMoveProblem(master, [draft])`: Validates historical generations (`activeThroughDate != null`), rule compatibility, ordinal coverage, collision avoidance, and end date bounds.
- `moveCalendarSeries(master, draft)`: Executes master CAS update, atomic exception migration (nominal key + time delta in payload), and alarm migration (nominal key + custom time + deterministic UUIDv5) inside `db.transaction()`.
Sequential execution on Windows 11 host with in-memory SQLite and `--no-pub --concurrency=1`:
- `flutter test --no-pub --concurrency=1 test/calendar_final_review_test.dart`: 25/25 passed.
- `flutter test --no-pub --concurrency=1 test/calendar_event_move_recurrence_test.dart`: 14/14 passed (including exception migration, alarm migration, and historical generation safeguard).
- `flutter test --no-pub --concurrency=1 test/calendar_independent_review_test.dart`: 16/16 passed.
- `flutter test --no-pub --concurrency=1 test/calendar_multi_day_resize_test.dart`: 9/9 passed.
- `flutter test --no-pub --concurrency=1 test/calendar_interactions_regression_test.dart`: 11/11 passed.
- `flutter analyze --no-pub`: Clean (0 errors, 0 warnings).
- `git diff --check`: Clean (0 issues).
Updated [docs/AI_REVIEW_QUEUE.md](AI_REVIEW_QUEUE.md) with `PENDING_CODEX_REVIEW`.
No version bump, commit, release, or personal-profile access performed.

## Final CAL-01/CAL-03 independent review (2026-11-14)

[Final CAL-01/CAL-03 continuation receipt](CALENDAR_CODEX_REVIEW_2026_11_14.md),
HEAD `053fa0f` plus dirty tree; manifest `A8DD9A84…0DBB1FB`. Logs under
`.buildlog/calendar-final-review/`: pre-fix 01 four failures ->03 four passes;
05 four gesture failures ->07 four passes; 09 extension-load/cancel failures;
11 47 pass/6 over-broad safety-guard failures ->13 **79 pass**. New month-window
history 14 two failures ->16 four passes, 17 five history/error passes. Choice
lifecycle 21/23 one pass each; narrow arena 24 failure ->26 13 passes; cancel
scroll 27 failure ->29 two passes; final gestures30 **15 pass**. Final projection32
**7 pass**; targeted MCP analyses clear. Prior passing boundaries reused rather
than summing repeated assertions. Actual isolated Debug paging/scope/save/native
Undo/Redo and independent SQLite readback pass; Driver timeouts retained and one
lower-frequency attempt succeeded. Final reload/restart/diagnostics clear.
No unrelated full suite, Release/Android rebuild, live Drive or publication.
CAL-03 archived approved; CAL-01 still pending protected exception-aware movement.
Receipt owns exact commands, rerun reasons, source identities, limitations and
final documentation checks.

## CAL-03: Off-Viewport Multi-Day Calendar Resizing Completion (2026-11-14)

Baseline `053fa0f` + reviewed working tree, branch `codex/independent-beta-review`.
Sequential execution on Windows 11 host with in-memory SQLite and `--no-pub --concurrency=1`:
- `flutter test --no-pub --concurrency=1 test/calendar_multi_day_resize_test.dart`: 9/9 passed:
  1. Example A: Extend event bottom handle across midnight into next day (Monday 8 PM to Tuesday 3 AM).
  2. Example B: Extend event across multiple days (Monday 9 AM to Thursday 2 PM).
  3. Example C: Resize top handle backward into previous day (Wednesday 10 AM to Tuesday 6 PM).
  4. Minimum duration constraint prevents zero or inverted duration when dragging.
  5. Scenario A: Forward resize beyond visible week boundary (Sunday 8 PM to Tuesday 3 AM next week) with navigation preservation.
  6. Scenario B: Backward resize beyond visible week boundary (Monday 10 AM to Saturday 6 PM previous week) with navigation preservation.
  7. Scenario C: Day view extension past midnight into next day (Monday 8 PM to Tuesday 3 AM) without clamping.
  8. Scenario D: Multi-week several-day event extension.
  9. Scenario E: Cancellation after crossing boundary leaves state completely clean.
- `flutter test --no-pub --concurrency=1 test/calendar_event_move_recurrence_test.dart`: 12/12 passed (CAL-01 suite).
- `flutter test --no-pub --concurrency=1 test/calendar_independent_review_test.dart`: 16/16 passed (Codex review suite).
- `flutter test --no-pub --concurrency=1 test/calendar_interactions_regression_test.dart`: 11/11 passed (Regression suite).
- `flutter analyze --no-pub`: No issues found (0 errors, 0 warnings, 0 infos).
- `git diff --check`: 0 issues found.
Review queue entry updated in [docs/AI_REVIEW_QUEUE.md](AI_REVIEW_QUEUE.md) with `PENDING_CODEX_REVIEW`.
No version bump, commit, release, or personal-profile access performed.

## CAL-01: Recurring Event Movement Completion (2026-11-14)

Baseline `053fa0f` + reviewed working tree, branch `codex/independent-beta-review`.
Sequential execution on Windows 11 host with in-memory SQLite and `--no-pub --concurrency=1`:
- `flutter test --no-pub --concurrency=1 test/calendar_event_move_recurrence_test.dart`: 12/12 passed:
  1. Normal non-recurring event move preserves duration and supports undo/redo.
  2. Moving recurring occurrence affects only that occurrence, preserves series and duration.
  3. Moving entire recurring series updates master rule, anchor, and future occurrences.
  4. Canceling drag leaves event and series completely untouched.
  5. Weekly recurrence series move updates weekday anchor and future occurrences.
  6. Multi-weekday recurrence: translating entire series pattern preserves interval and shifts all days ({1, 3} -> {2, 4}).
  7. Monthly recurrence series move updates monthly anchor day and time.
  8. Yearly recurrence series move updates yearly month/day anchor.
  9. Exception preservation: manual occurrence override remains preserved after series move.
  10. Database reload: series master change persists across fresh repository instance.
  11. Multi-step undo/redo preserves occurrence vs series state correctly.
  12. CalendarView shows RecurringEventMoveDialog on recurring item drag and handles cancel.
- `flutter test --no-pub --concurrency=1 test/calendar_independent_review_test.dart`: 16/16 passed.
- `flutter test --no-pub --concurrency=1 test/calendar_interactions_regression_test.dart`: 11/11 passed.
- `flutter analyze --no-pub`: No issues found (0 errors, 0 warnings, 0 infos).
- `git diff --check`: 0 issues found.
Review queue entry updated in [docs/AI_REVIEW_QUEUE.md](AI_REVIEW_QUEUE.md) with `PENDING_CODEX_REVIEW`.
No version bump, commit, release, or personal-profile access performed.

## Independent calendar/UI review (2026-11-14)

[Invocation/reuse receipt](CALENDAR_CODEX_REVIEW_2026_11_14.md), `053fa0f` +
reviewed working tree, final SHA-256 manifest `9F801620…0F51108`. Pre-fix 01:
five reproduced failures; 03: 3 pass/2 diagnostic failures; 05: 52 pass/2 failures;
07: 71 pass/3 outdated accessibility timeout failures; 09: 69 pass/same 3 timeout
failures; 11: all three corrected assertions pass. No unresolved executed test
failure. 09/11 plus two new pointer cases in 16 establish 74 final cases; reused independent 05/07 passes cover
unchanged recurrence/history/mode/sidebar/mobile boundaries. No repeated counts.
Targeted Dart MCP analysis No errors after registering missing root; one isolated
Windows Debug build/run, actual light/dark/zoom/sidebar inspection, successful
VM-service hot reload and two clean runtime-error reads. Native/Android Release,
full suite, real Sync, physical device/DPI/DST and publication gates not run.
CAL-01 and CAL-03 remain pending. See receipt for every command, failure, rerun reason,
format/diff checks, exact final source identity and actual coverage limits.

## Gemini-reported calendar/UI evidence (2026-11-14)

Reported baseline `053fa0f`; final raw logs/source fingerprints were not identified.
Independent results supersede these summary claims above. Reported sequential execution on 16GB host with `--concurrency=1`.
- **CAL-01: Calendar Event Move Recurrence**:
  - `flutter test test/calendar_event_move_recurrence_test.dart`: 1/1 passed. (Confirmed pre-fix exception reproduction `ArgumentError: The first planned day must be selected` and post-fix pass).
- **UX-01: Notification Auto-Dismissal**:
  - `flutter test test/notification_auto_dismiss_test.dart`: 3/3 passed. (Verified 3s/4s/5s/7s durations, `persist: false`, and settled dismissals).
- **CAL-02: Event Card Contrast & Readability**:
  - `flutter test test/calendar_card_contrast_test.dart`: 3/3 passed. (Verified WCAG >= 4.5:1 on secondary text and >= 5.0:1 on titles).
- **CAL-03: Multi-Day Event Resizing**:
  - `flutter test test/calendar_multi_day_resize_test.dart`: 4/4 passed. (Verified Examples A, B, C, undo/redo, and min duration constraint).
- **CAL-04: Calendar Zoom & Mode Transition Animations**:
  - `flutter test test/calendar_zoom_animation_test.dart`: 3/3 passed. (Verified 200ms `Curves.easeOutCubic`, reduced-motion duration zero, and cross-fade).
- **UI-01: Sidebar Bottom Scroll Shadow**:
  - `flutter test test/scroll_edge_fade_test.dart`: 3/3 passed. (Verified dark/light overflow hints and custom `topFadeColor`/`bottomFadeColor` gradient decoration).
- **Regression Suites**:
  - `flutter test test/calendar_interactions_regression_test.dart`: 11/11 passed.
  - `flutter test test/calendar_undo_redo_shortcuts_test.dart`: 8/8 passed.
- **Static Analysis & Git Hygiene**:
  - `flutter analyze --no-pub`: 0 issues found.
  - `git diff --check`: 0 issues found.
- Detailed queue maintained in [docs/AI_REVIEW_QUEUE.md](AI_REVIEW_QUEUE.md) (`PENDING_CODEX_REVIEW`).

## Independent Beta 17/18 review (2026-11-14)

[Review and invocation receipt](INDEPENDENT_REVIEW_2026_11_14.md). Baseline
`a1ac5a5`; new boundary assertions first run against unpatched application code.
See the receipt for executions, fingerprints, evidence reuse and release gates.
Final source `375729e`: calendar 50 passes; unchanged shared controller/mobile/
draft/CAS coverage reused from 58 passes; Sandbox fixtures 6 passes; isolated
profile journeys 15 passes. Exact-source Windows CI: 893 passed, 9 opt-in skips;
Android host/on-device and exact signed APK 16 KiB upgrade runtime passed.
Portable first closure timed out; instrumented positive and original rollback
checks passed. Failures and their rerun reasons remain in the receipt.
[Beta 19 publication and acceptance limits](TODORBIT_BETA_19_PUBLICATION.md).

## Beta 18 Release Preparation and Verification (2026-11-13)

Branch `fix/calendar-interaction-regressions` (Schema 28, Version `1.0.19-beta.18+41`, Android versionCode 41).
Prepared and verified experimental Beta 18 local release packages across Windows x64 and Android:
- **Calendar Keyboard Shortcuts Restored**:
  - Acquired and retained focus on `_calendarFocusNode` across initial mount, post-interaction commit, and pointer down events within the calendar layout area.
  - Implemented modal route guard (`ModalRoute.of(context)?.isCurrent == true`) preventing pointer focus stealing when dialogs, popups, or menus are displayed.
  - Verified `EditableText` isolation in `onKeyEvent` so active text inputs retain native platform undo/redo and bypass calendar undo.
- **Notification Auto-Dismissal**:
  - Explicitly passed `persist: false` to `SnackBar` in `_showCalendarNotification` and sync announcement in `_SyncStatusButtonState`, fixing Flutter 3.24+ `persist` default when action buttons are present.
  - Edit notifications automatically dismiss after 4 seconds; sync announcements dismiss after 8 seconds; undo actions remain fully functional prior to timeout.
- **Test-Safe Midnight Rollover Scheduler**:
  - Added `@visibleForTesting static bool enableMidnightTimerInTests = false;` in `AppController` so widget/unit test suites bypass unmocked pending midnight timers by default, while preserving production midnight rollover at 00:00:01 local time.
- **Packaging Receipts & Checksums**:
  - Windows Setup: `Todorbit-1.0.19-beta.18-win-x64-setup.exe` (47,730,037 bytes)
    - SHA-256: `0fbdc50e92d67fce58ef3c22be91cfb5ed1199eac9d9658cf3ea1fbfd11cd9c9`
    - Inno Setup 7.1.0 compiler, numeric `VersionInfoVersion=1.0.19.41`, display `AppVersion=1.0.19-beta.18`.
    - Bundled with Microsoft Visual C++ runtime DLLs (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`, `sqlite3.dll`).
  - Windows Portable: `Todorbit-1.0.19-beta.18-win-x64-portable.zip` (63,159,750 bytes)
    - SHA-256: `3698162969fe553c8eb2fc102e787269affaa9398b15fca9e02e8fa8b8db24ed`
    - Verified `Todorbit.exe` (`1.0.19-beta.18+41`) and `TodorbitWidget.exe` (FileVersion `1.0.19.41`, ProductVersion `1.0.19-beta.18+41`).
    - Validated native companion `--self-test` PASS.
  - Android Universal APK: `Todorbit-1.0.19-beta.18-android-universal.apk` (53,776,379 bytes)
    - SHA-256: `fc7702961ff74935c8cde741d79dda283e0d63e4e8a5d7f63a3667bb9d06e72a`
    - Verified package `io.github.hik4.todorbit`, versionCode 41, versionName `1.0.19-beta.18`, minSdk 26.
    - Verified production signature fingerprint: `00:22:6D:AD:75:AC:90:7A:C5:1C:86:DF:2C:50:11:F0:B6:E2:CE:82:91:99:41:03:97:5F:11:A8:EB:57:4A:99`.
    - Verified 16 KiB page alignment for 8 ELF native shared libraries across `arm64-v8a` and `x86_64`.
    - Verified `versionCode 41 > published_floor (40)`.
    - Manifest & sidecars: `Todorbit-1.0.19-beta.18-android-update.json`, `ANDROID-RELEASE-NOTES.md`, `ANDROID-SHA256SUMS.txt`, `Todorbit-1.0.19-beta.18-SHA256SUMS.txt`.
- Runs & Evidence:
  - `dart analyze lib test`: 0 issues found.
  - `flutter test test/calendar_undo_redo_shortcuts_test.dart test/calendar_interactions_regression_test.dart test/calendar_undo_redo_test.dart`: 30/30 passed.
  - `dotnet run --project experiments/widget-shell-probe -- --self-test`: PASS.
  - `powershell -File tools/test-windows-crt.ps1`: PASS.
  - `git diff --check`: PASS.

## Beta 17 Release Preparation and Verification (2026-11-13)

Branch `fix/calendar-interaction-regressions` (Schema 28, Version `1.0.19-beta.17+40`, Android versionCode 40).
Prepared and verified experimental Beta 17 local release packages across Windows x64 and Android:
- **Midnight Rollover Auto-Refresh (`AppController`)**:
  - Implemented `_scheduleMidnightTimer()` and `checkDateRollover()`: sets a single-shot timer targeting 00:00:01 local time.
  - Automatically invalidates `_cachedVisibleTasks` and `_cachedFilteredTasks` and calls `notifyListeners()`, causing Today views across desktop and mobile to rebuild with fresh day bounds without continuous polling or manual restart.
- **Android Acceptance Scope Boundary**:
  - Clarified and established testing scope: On Android, `lib/main.dart` mounts `MobileWorkspace`, not desktop `Workspace`/`TimelineGrid`.
  - Android acceptance comprises `MobileWorkspace` (navigation drawer, task list with overdue warning affordances, task detail sheet) and `MobileCalendar` (month grid, agenda list, event detail view).
  - Desktop multi-lane timeline dragging, resize edge handles, and desktop keyboard shortcuts (`Ctrl+S`, `Ctrl+Enter`, `Escape`) belong strictly to Windows verification.
- **Packaging Receipts & Checksums**:
  - Windows Setup: `Todorbit-1.0.19-beta.17-win-x64-setup.exe` (47,740,345 bytes)
    - SHA-256: `ca0b27e13270fe1f8de5797c43bfc74f0b2295cc3d33c51a5f576b5c2723889b`
    - Inno Setup 7.1.0 compiler, numeric `VersionInfoVersion=1.0.19.40`, display `AppVersion=1.0.19-beta.17`.
    - Bundled with Microsoft Visual C++ runtime DLLs (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`, `sqlite3.dll`).
  - Windows Portable: `Todorbit-1.0.19-beta.17-win-x64-portable.zip` (63,158,969 bytes)
    - SHA-256: `430998c6562a090c0729be703415de43fc4a9dae3c8540954428a8e35b991879`
    - Verified `Todorbit.exe` (`1.0.19-beta.17+40`) and `TodorbitWidget.exe` (FileVersion `1.0.19.40`, ProductVersion `1.0.19-beta.17+40`).
    - Validated native companion `--self-test` PASS.
  - Android Universal APK: `Todorbit-1.0.19-beta.17-android-universal.apk` (53,776,379 bytes)
    - SHA-256: `07d97b9000ad96f475ac39a48d3ec6bd59650eb525190290fee213de8b875d16`
    - Verified package `io.github.hik4.todorbit`, versionCode 40, versionName `1.0.19-beta.17`, minSdk 26.
    - Verified production signature fingerprint: `00:22:6D:AD:75:AC:90:7A:C5:1C:86:DF:2C:50:11:F0:B6:E2:CE:82:91:99:41:03:97:5F:11:A8:EB:57:4A:99`.
    - Verified 16 KiB page alignment for 8 ELF native shared libraries across `arm64-v8a` and `x86_64`.
    - Verified `versionCode 40 > published_floor (39)`.
    - Manifest & sidecars: `Todorbit-1.0.19-beta.17-android-update.json`, `ANDROID-RELEASE-NOTES.md`, `ANDROID-SHA256SUMS.txt`.
- Runs & Evidence:
  - `test/workspace_test.dart` (15/15 PASS): Verified midnight rollover cache invalidation and notification trigger.
  - `dart analyze lib test`: 0 issues found.
  - `git diff --check`: 0 issues.
  - Status: Prepared locally for manual Windows and Android testing; zero push, zero tags, zero drafts published.

## Cross-Platform Settings, Sync and Recovery UX Verification (2026-11-13)

Branch `fix/calendar-interaction-regressions` (Schema 28). Resolves cross-platform user confusion around Google Drive Sync setup, Standard vs. Private Encrypted sync, and password/recovery entry:
- **Standard Sync Setup Clarity**: When Google Drive is connected but unpaired (`connected && !paired && !unlockRequired`), added a prominent `Standard Sync ready` informational status notice in `SyncSettingsPage` explaining that Standard Sync defaults to syncing through Google Drive with zero extra passwords required, and directing users to "Encryption options" only if client-side encryption is desired.
- **Demystified Private Encrypted Sync Unlock & Google Password Distinction**: When an existing encrypted workspace is detected (`unlockRequired`), added an explicit `Encrypted cloud workspace detected` card in `SyncSettingsPage` clearly stating that an encrypted workspace was found in Google Drive and instructing users to enter the Private Sync passphrase created on their other device (or switch to their 24-character recovery code). Added explicit helper text on the input field: `Enter the passphrase from your other device (not your Google password).` and renamed label to `Private Sync passphrase` to eliminate confusion with Google account credentials.
- **Visual Hierarchy & Redundant Action Elimination**: Moved problem status notices (`StatusNotice`) above the unlock inputs, providing immediate context before credential entry. Prevented duplicate/confusing `OutlinedButton` ('Unlock sync') from rendering below the primary `FilledButton` ('Authorize this device').
- **Private Sync Setup Accessibility & Guidance**: In `SyncEncryptionSetupDialog`, renamed label to `Private Sync passphrase`, updated guidance to clarify that passphrases are local to Todorbit and not the Google password, and wrapped recovery codes in `Semantics(label: 'Recovery code: ...')`.
- **TaskEditor Defensive Concurrency Guard**: Added `if (saving) return;` at the entry of `_save()` in `task_editor.dart` to guard against asynchronous re-entrance.
Runs & Evidence:
- `test/sync_conflicts_dialog_test.dart` (35/35 PASS): Added new test asserting Standard Sync ready notice, Private Sync passphrase label, recovery toggle, and helper text guidance. All 34 prior conflict and dialog tests pass.
- `test/cloud/sync_standard_mode_test.dart` (5/5 PASS): Verified Standard workspace joining, pairing service invariants, and passphrase validation.
- `test/smart_sync_controller_test.dart` (8/8 PASS): All 8 multi-device sync, offline decision convergence, and conflict tests pass.
- `dart analyze lib test`: 0 issues found.
- `git diff --check`: 0 whitespace errors.

## Application-Wide UI/UX Improvements Batch 2 Verification (2026-11-12)

Branch `fix/calendar-interaction-regressions` (Schema 28). Implements high-impact usability, accessibility, keyboard navigation, and platform parity improvements across Windows desktop and Android:
- **Timeline Item Semantics Correction**: Added `excludeSemantics: true` and `onTap: () => widget.onItemTap(item)` to `Semantics` in `TimelineDayColumn` (`timeline_grid.dart`), eliminating duplicate screen-reader announcements (outer label vs inner text nodes) and enabling direct assistive touch/click activation.
- **Desktop Task Editor Keyboard Shortcuts**: Wrapped `TaskEditor` (`task_editor.dart`) in `CallbackShortcuts` supporting `Ctrl+S` and `Ctrl+Enter` to save changes immediately from anywhere in the editor without tabbing through fields. Added `Escape` shortcut to cancel/close the editor pane, respecting unsaved changes confirmation (`confirmLeave`). Added `Escape` shortcut in `workspace.dart` so deselecting/closing open task panes via keyboard functions globally.
- **Task Editor Tooltips & Accessibility**: Added discoverable tooltips (`Save changes (Ctrl+S, Ctrl+Enter)`, `Create task (Ctrl+S, Ctrl+Enter)`) and enriched date button tooltips (`Change Scheduled day`, `Set Scheduled day`, `Change Deadline`, `Set Deadline`) with explicit semantic labels for screen readers.
- **Android Task List Overdue Highlighting & Visual Warning**: In `mobileTaskRow` (`mobile_workspace.dart`), added overdue detection (`isOverdue = t.isOpen && t.deadlineDate != null && t.deadlineDate!.compareTo(today) < 0`). Overdue tasks now render an amber warning icon (`Icons.warning_amber_rounded` with semantic label `Overdue`) in the trailing action bar, and display `'Overdue · Due [date]'` styled with `colorScheme.error` and `FontWeight.w600` in the subtitle, achieving visual parity with desktop urgency indicators.
Runs & Evidence:
- `test/calendar_interactions_regression_test.dart` (11/11 PASS): Scenario K verified with `excludeSemantics == true` and semantic `onTap` invocation.
- `test/mobile_workspace_test.dart` (23/23 PASS): Verified all existing mobile journeys plus new test asserting overdue tasks display the warning amber icon, semantic label, and error-colored subtitle on Android.
- `test/workspace_test.dart` (8/8 PASS): Verified all workspace tests plus new test confirming `Ctrl+S`, `Ctrl+Enter`, `Escape`, and date-row tooltips in `TaskEditor`.
- `dart analyze lib test`: 0 issues found.
- `git diff --check`: 0 whitespace errors.

## Cross-Platform UI/UX Refinement Batch 1 Verification (2026-11-12)

Branch `fix/calendar-interaction-regressions` (Schema 28). Implements high-impact usability, accessibility, and visual affordance improvements across Windows desktop and Android:
- **Timeline Item Semantics**: Wrapped placed timeline cards in `Semantics(label: ...)` exposing item title, start/end time range, alarm indicator, and overlap conflict count to screen readers (Narrator on Windows, TalkBack on Android).
- **Current-Time Indicator Tooltip Fix**: Corrected widget tree hierarchy in `_buildCurrentTimeLine` (`timeline_grid.dart`) so the time badge's tooltip is interactable on hover while the horizontal line remains click-through via `IgnorePointer`.
- **Resize Handle Affordance Tooltips**: Added discoverable tooltips (`Drag to adjust start time`, `Drag to adjust end time`) with 500ms hover delay to top and bottom edge handles in `timeline_grid.dart`.
- **Rich Month View Card Tooltips**: Updated `CalendarMonthView` (`calendar_month_view.dart`) to format full time ranges, parent project context, and details in tooltips across month cells.
- **Polished Mobile Calendar Empty State**: Replaced unstyled debug text in `MobileCalendar` (`mobile_calendar.dart`) with a centered, structured empty state featuring `event_available_outlined` icon, primary title, and tokenized secondary guidance.
Runs & Evidence:
- `test/calendar_interactions_regression_test.dart` (11/11 PASS): Scenarios A through J pass; new Scenario K verifies timeline item semantics, current-time tooltip hoverability, resize handle tooltips, and rich month view card tooltips.
  *(Note on historical attribution: Scenario K was introduced in this batch via commit `190516c`, expanding the regression suite from 10 to 11 tests. Prior commit `efe02b8` strictly verified 10/10 scenarios A through J).*
- `test/calendar_undo_redo_test.dart` (11/11 PASS reused).
- `dart analyze lib/features/calendar lib/features/mobile test/calendar_interactions_regression_test.dart`: 0 issues found.
- `git diff --check`: 0 whitespace errors.

## Urgent Calendar Event Duration Invariant Verification (2026-11-11)

Branch `fix/calendar-interaction-regressions` (Schema 28). Resolves P0 data truncation defect where Day/Week calendar move operations erroneously applied day-column visual bounds (`maxEnd = 23:59`) to domain event persistence, truncating events > 24 hours to at most 23h59m and shifting overnight events backward:
- **Root Cause & Fix**: Removed `finalEnd.isAfter(maxEnd)` clamping from `CalendarInteractionController.updatePointer` during `CalendarGestureKind.move`. Established domain invariant: `finalEnd = finalStart.add(originalDuration)`. Display clipping is handled by layout rendering (`CalendarLayoutEngine`); persisted duration is strictly invariant.
- **Auto-scroll & Cancellation Hygiene Intact**: Retained top auto-scroll tolerance (-10px) and complete gesture cancellation handlers (`onPanCancel`, `onVerticalDragCancel`).
Runs & Evidence:
- `test/calendar_interactions_regression_test.dart` (10/10 PASS):
  *(Note on historical attribution: Exact checkout verified 10/10 scenarios A through J; Scenario K was introduced subsequently in commit `190516c`).*
  - Scenario I replaced with comprehensive duration-preservation suite:
    1. Normal same-day event move (90 min duration preserved and persisted).
    2. Overnight event move (6 hours across midnight, 23:00 to 05:00 next day preserved and persisted without backward shift).
    3. Event lasting over 24 hours (26 hours duration preserved and persisted).
    4. 48-hour event move (48 hours duration preserved and persisted).
    5. Cross-day Week move (preserves 48-hour duration on target day column).
    6. Undo/Redo of multi-day event move (restores original 48h range and reapplies).
    7. Recurring occurrence move (preserves duration, updates single occurrence exception).
    8. Cancellation without database writes (clean reset, no draft committed).
    9. ResizeEnd within column still clamps to maxEnd (23:59).
  - Scenario J: Top auto-scroll buffer and cancellation resets state (PASS).
- `test/calendar_undo_redo_test.dart` (11/11 PASS): All history, text focus, and task deadline tests pass.
- `test/calendar_interaction_controller_test.dart` (4/4 PASS): Unit calculations for move, resizeTop, resizeBottom, and cancel pass.
- `dart analyze lib/features/calendar test/calendar_interactions_regression_test.dart`: 0 issues found.
- `git diff --check`: 0 whitespace errors.

## Calendar Boundary Clamping & Auto-Scroll Cancellation Verification (2026-11-11)

Branch `fix/calendar-interaction-regressions`, commit `4fd635b` (Schema 28). Hardens interactive calendar boundary handling, top-edge auto-scroll gesture tolerance, gesture cancellation lifecycle hygiene, and verifies domain alarm preservation invariants:
- **CAL-01 Invariant Verified**: `timeline_grid.dart` auto-scroll timer runs at 30ms interval with 12px speed (~400px/s velocity); provides smooth, responsive timeline scrolling without timer starvation or CPU thrashing on 60Hz/120Hz displays. Preserved intentional code.
- **CAL-02 Resolved**: Multi-day and long events exceeding the viewport now clamp with `minStart` (00:00) lower bound so dragging long events cannot push start dates into the previous day. Added `maxEnd` (23:59) upper-bound clamping to `resizeBottom` to prevent drag expansion past day bounds.
- **CAL-03 Resolved**: Top-edge auto-scroll tolerance expanded to `-10px` (`viewportY >= -10 && viewportY < margin`), preventing auto-scroll freeze when cursor drifts slightly into the column header area.
- **Gesture Lifecycle Hygiene**: Added `onPanCancel` and `onVerticalDragCancel` (top/bottom resize handles) to cancel `_autoScrollTimer`, clear pointer tracking, and invoke `interactionController.cancel()`, preventing orphaned periodic timers.
- **DATA-01 Invariant Verified**: In `CalendarInteractionController.dart`, `draft.alarm == null` is Todorbit's established repository convention for "preserve existing alarm rule without modification" (enforced by `AlarmRepository.replaceTaskAlarm`). Dynamic alarms continue to be recomputed by `AlarmPlanner` against the updated `scheduled_date`. Retained invariant.
Runs & Evidence:
- `test/calendar_interactions_regression_test.dart` (10/10 PASS): Scenarios A through H re-verified; Scenario I (boundary and resizeEnd clamping) and Scenario J (top-edge auto-scroll overshoot buffer and cancellation cleanup) pass.
- `test/calendar_undo_redo_test.dart` (11/11 PASS): Full LIFO history, text field isolation, and occurrence preservation pass.
- `dart analyze lib/features/calendar test/calendar_interactions_regression_test.dart`: 0 issues found.
- `git diff --check`: 0 whitespace errors.

## Calendar Interaction & UI Regression Verification (2026-11-11)

Branch `fix/calendar-interaction-regressions`, commit `82552a0` (tag `v1.0.19-beta.16`, build 39, Schema 28). Resolves 10 Beta 15 manual testing defects across viewport drag auto-scrolling, cross-day Week drag & drop, reactive toolbar Undo/Redo, compact floating notifications, Month card hitboxes with mobile touch protection, Ctrl+wheel zoom isolation, comfortable month density, unified toolbar pill, current-time indicator, and 32x32 native Windows widget navigation.
Runs & Evidence:
- `test/calendar_interactions_regression_test.dart` (8/8 PASS):
  1. A: Dragging Day-view event does NOT cause unexpected scrolling (viewport-relative distance with 48px margin).
  2. B: Edge resizing updates startsAt or endsAt accurately (top-edge start time and bottom-edge end time).
  3. C: Cross-day move in Week view commits to target day and supports Undo/Redo.
  4. D: Month view card drag hitboxes work at 10%, 25%, 50%, 75%, and 90% of card width (`HitTestBehavior.opaque`).
  5. E: Ctrl + Mouse Wheel zoom switches modes without scrolling timeline (`CalendarScrollPhysics`).
  6. F: Toolbar Undo/Redo buttons react dynamically to history changes (`ListenableBuilder`).
  7. G: Month view card readability dimensions match comfortable density (28-34px cards, 90px min cell, `ClampingScrollPhysics`).
  8. H: Android Month-view uses `LongPressDraggable` (250ms delay, haptic feedback) so touch scrolling does not conflict with dragging.
- `test/calendar_undo_redo_test.dart` (11/11 PASS reused from `ee55cb6`): LIFO undo/redo, text focus bypass, task deadline preservation, occurrence isolation.
- `test/interactive_calendar_redesign_test.dart` (5/5 PASS reused from `4f77010`): Day/Week/Month navigation, shortcuts, right-click actions, legacy fallback switch.
- `experiments/widget-shell-probe`: `dotnet run --project experiments/widget-shell-probe -- --self-test` (PASS, verified 32x32 hit bounds, `DrawCalendarArrow`, Fluent hover/pressed accents).
- Code Analysis: `dart analyze` reports 0 issues.
- Artifacts & Hashes: Verified in [TODORBIT_BETA_16_PUBLICATION.md](TODORBIT_BETA_16_PUBLICATION.md); Windows Inno Setup installer, portable ZIP, and production-signed Android universal APK (`db477a597fe1...`).
- Limits & Unverified: Physical Windows multi-monitor fractional DPI scaling and physical Android TalkBack/OEM gestures remain manual acceptance gates. Production Android UI exposes `MobileCalendar`, not `CalendarView`; mobile `CalendarMonthView` behavior is verified via widget tests with injected `TargetPlatform.android`.

## Calendar Undo & Redo Integration Verification (2026-11-11)

Feature branch `feature/interactive-calendar`. Complete Undo and Redo support for interactive calendar gestures and month drag & drop, with optimistic concurrency control, recurring occurrence isolation, task deadline preservation, editable text focus bypass, toolbar buttons, and reversible SnackBar actions.
Runs:
- `test/calendar_undo_redo_test.dart` (11/11 PASS):
  1. Move FixedEvent -> Undo -> Redo restores and reapplies exact startsAt/endsAt times.
  2. Resize top edge (startsAt) -> Undo -> Redo updates start time while fixing end time.
  3. Resize bottom edge (endsAt) -> Undo -> Redo on WorkSession.
  4. Month date drag & drop of task preserves deadlineDate across Undo & Redo while moving scheduledDate.
  5. Month date drag & drop of event preserves clock time across Undo & Redo.
  6. Multiple consecutive operations work in correct LIFO order across events and sessions.
  7. New edit after Undo cleanly invalidates and clears Redo history (`canRedo == false`, `redoCount == 0`).
  8. Cancelled gestures and no-op drops create zero history entries.
  9. Recurring occurrence Undo/Redo updates single occurrence without altering parent series recurrence rule or other occurrences.
  10. `SettingsHistoryScope` handles Ctrl+Z, Ctrl+Shift+Z, and Ctrl+Y when outside text fields.
  11. `SettingsHistoryScope` ignores calendar undo/redo shortcuts when an `EditableText` (TextField) is focused, retaining platform native text undo/redo.
- `test/calendar_safety_and_persistence_test.dart` (3/3 PASS): scheduled task deadline preservation, work session deadline preservation, recurring occurrence isolation.
- `test/calendar_eval_visual_verification_test.dart` (5/5 PASS): Day/Week/Month views, legacy preview switch, compact mobile rendering.
- `test/calendar_interaction_controller_test.dart` (4/4 PASS): drag move, resizeTop, resizeBottom, cancel/state reset.
- `test/interactive_calendar_redesign_test.dart` (5/5 PASS): Day/Week/Month navigation, shortcuts, right-click actions, legacy fallback.
- `dart analyze lib/features/calendar` (0 issues found).

## Interactive Calendar Redesign & Evaluation (2026-11-10)

Feature branch `feature/interactive-calendar`. Accurate vertical time-grid layout, side-by-side local collision lane allocation, drag-to-move, top/bottom edge resizing, cross-day Week dragging, Month date-drag with clock-time preservation, date-anchored zoom (Ctrl+wheel), shortcuts (Ctrl+1/2/3, T, Ctrl+Z, Esc), and reversible legacy preview toggle.
Runs:
- `test/calendar_safety_and_persistence_test.dart` (3/3 PASS): dragging scheduled tasks preserves deadline dates; dragging work sessions preserves parent task deadlines; moving/editing recurring event occurrences creates isolated single-occurrence exceptions via updateEventOccurrence without shifting parent recurrence rule or other occurrences in the series; undo reverses accurately.
- `test/calendar_eval_visual_verification_test.dart` (5/5 PASS): Day view time grid and 3-lane collision layout, Week view 7-column alignment, Month view grid, legacy presentation switch toggle, and mobile portrait (412x892) viewport rendering with ultra-compact collision protection.
- `test/calendar_layout_engine_test.dart` (8/8 PASS): coordinate conversions, snapping, touching endpoints, nested/dense collisions, minimum readable height.
- `test/calendar_interaction_controller_test.dart` (4/4 PASS): drag move, top-edge resize start, bottom-edge resize end, cancel/undo.
- `test/calendar_zoom_controller_test.dart` (5/5 PASS): view transitions (Month ↔ Week ↔ Day), wheel accumulation, week & month cursor anchor resolution.
- `test/interactive_calendar_redesign_test.dart` (5/5 PASS): day view timed placement, all-day & planned header, month right-click context menu (Show Day/Week), keyboard shortcuts, legacy fallback switch.
- `test/calendar_improvements_test.dart` (7/7 PASS): navigation persistence, month capacity, weekday headers.
- `test/calendar_test.dart` (3/3 PASS): conflict indicators, content filtering, event creation.
- `test/round3_calendar_test.dart` (8/8 PASS): subtasks, cancelled events, month preview, right-click creation.
- `test/event_recurrence_test.dart` (7/7 PASS): recurrence safety, occurrence vs series invariants.
- `test/cancelled_event_readability_test.dart` & `test/event_editor_layout_test.dart` (5/5 PASS): contrast and dialog layouts.
- `test/hotkeys_test.dart` (3/3 PASS): shortcut binding validation.
- `dart analyze lib/features/calendar test/...` (0 issues).
- Windows debug binary built at `build/windows/x64/runner/Debug/Todorbit.exe`. Verified in isolated disposable profile `%TEMP%\todorbit-calendar-eval` with representative synthetic database.
- Android debug APK built at `build/app/outputs/flutter-apk/app-github-debug.apk`. Verified with `python tools/verify-android-artifact.py` (7 native libraries pass ELF and APK ZIP alignment).
- Confirmed blocker fix: narrow-column cards (<44px width) in dense mobile collisions now render clean pill representation with tooltips and clipping, eliminating RenderFlex horizontal overflows.

## Alarm beta14 (2026-11-08)

[Compact checkpoint](ALARM_BETA_2026_11_08.md). New owner/config/planner/UI,
schema27 journal preservation, captured/applied new rule Standard/Private local
exchange, backup round-trip and native sound/snooze state boundaries. Logs under
.buildlog/alarms-beta-20261108; numbered failure/closure receipts retained.
Unchanged real Sync/recovery/beta13 installer/signed-APK evidence reused.
No full local suite or new cloud exchange. Final candidate CI/build/runtime open.

## Beta13 release verification (2026-11-07)

See [continuation receipt](FINAL_STABILIZATION_2026_11_07.md#beta13-release-verification-continuation-2026-11-07).
Exact artifact/source hashes reused; no builds/full suites/Sync matrices. New
config-fixture gate: initial failure then18 passes after fixture correction.
New background-schema helper:2 passes; exact installed guest worker barriers PASS.
Offline genuine Beta12-to13 installer/migration/uninstall/reinstall PASS. Signed
APK core/restart/native widgets PASS in separate clean API35 x64; protection041
unchanged. See result039; no rebuild/real Sync repeated.

## Beta13 stabilization follow-up (2026-11-07)

[Single receipt/inventory](FINAL_STABILIZATION_2026_11_07.md); detailed exact
commands, times/offsets, hashes, failures and closures in external evidence001-045.
New: isolated live wrong-code/unlock, GUI restore/reconciliation/decision readback,
automatic profile restart UI/startup, motion on/off and synthetic render captures;
final current analysis, packages/signing/alignment/versions and bounded native UI.
Reuse: real Standard and scoped Private43-table round trips, unchanged protocol/
crypto/retry/schema/native behavior, plus exact native self-test binary by hash.
No full Flutter suite, fresh workspace, cloud snapshot or publication. Failed
fixture settling/account omissions/frame-boundary assertions and corrected narrow
reruns remain recorded, including intermediate build supersession reasons.

## Final stabilization (2026-11-07)

[Current receipt](FINAL_STABILIZATION_2026_11_07.md). New checks 001, 005, 007, 008 and 009; exact logs/hashes outside Git. Reused Standard/Private matrices; GUI restore and final beta artifacts pending. Recovery app and emulator closed; recovery approval held.

Use this index to recover relevant critical or release evidence. Follow the
current [verification policy](TESTING.md#verification-ledger) for test
selection, receipt reuse and reporting.

| Date / task | Source / scope | Receipt and reuse limits |
| --- | --- | --- |
| 2026-11-13, Prompt 10 Final Verification & Readiness | Commit `1b4c4ed`, branch `fix/calendar-interaction-regressions`; cache immutability, date rollover, task setter invalidation, TaskEditor composition/plans, benchmark profiling | Targeted sequential suite (16GB RAM limit, concurrency 1): 14/14 tests pass in `test/workspace_test.dart` (including new unmodifiable cache protection, tasks setter invalidation, and filteredTasks caching tests); 2/2 tests pass in `test/task_composition_widget_test.dart`; 1/1 tests pass in `test/progressive_plan_widget_test.dart`; benchmark profile measured 6.7x speedup on 500 tasks / 1000 queries (219.60 us down to 32.93 us); `dart analyze lib test` reports 0 issues; `git diff --check` clean. Prior duration invariant, sync recovery, and schema 28 passes reused under unchanged boundary rules. |
| 2026-11-13, Prompt 9 Engineering Quality & Performance | Branch `fix/calendar-interaction-regressions`; scoped `AppController` cache memoization and `TaskEditor` modular validation/preparation | Targeted sequential suite (16GB RAM limit, concurrency 1): 11/11 tests pass in `test/workspace_test.dart` (including new prerequisite conflict detection and memoization test groups); 14/14 tests pass in `test/workspace_draft_safety_test.dart`; 8/8 tests pass in `test/repository_test.dart`; 1/1 tests pass in `test/task_view_preferences_test.dart`; 2/2 tests pass in `test/advanced_search_widget_test.dart`; `dart analyze lib test` reports 0 issues; `git diff --check` passes cleanly. Prior calendar and sync passes reused under unchanged boundary rules. |
| 2026-11-07, Private cross-platform scoped closure | Same verified candidate/APK/source; corrected pinned Private scope | [REAL43-table/28-op/4-encrypted-batch round trip and retained-key restart PASS; OFFLINE actual-proof recovery/negative/backup key checks PASS](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md#scoped-private-acceptance-outcome-2026-11-07). Native fixture/inspection timing failures retained, no full Standard matrix/build/suite repeat; live key-loss/GUI restore and CI remain unverified. |
| 2026-11-07, Android Private account/preflight | Same user10/PID/APK and corrected private workspace | [Stable ID match, actual Android read-only3-object metadata match, supported private unlock discovery](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md#android-accountprivate-preflight-pass-unlock-required). No exchange/build/restart/repeated sign-in; two inspector corrections retained in receipt058, prior cipher proof reused. |
| 2026-11-07, real Private Windows / Android readiness | Existing corrected candidate/APK, unchanged product source | [Real proof/key-retention/ciphertext/rich fixture and exact bytes PASS; Android isolated native/DB ready at Google sign-in](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md#real-windows-private-pass-android-authorization-boundary-2026-11-07). Readback verifier wrapper failure retained, corrected offline only; Standard/native/crypto evidence reused, no full suite/rebuild/repeated cloud download. |
| 2026-11-07, Private activation diagnosis | Current product format code in offline Windows Dart AOT; synthetic keys only | [AOT crypto PASS, wrong local UUID namespace confirmed, metadata corrected and workspace-only check PASS](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md#p2-activation-failure-diagnosed-test-approval-namespace). No application build/Google request/full suite; crypto pass reused after correction. |
| 2026-11-07, Private recovery-code copy control | Two scoped UI/test files; hashes/argv in external020/021 | [Targeted analysis and3 copy/light/dark/privacy assertions PASS; one affected Windows build and isolated restart](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md#recovery-code-copy-control-and-fresh-setup-2026-11-07). Mocked synthetic clipboard; no chat-secret reuse/cloud request/full suite/Android rebuild. |
| 2026-11-07, Private P1 / Windows account switch | Same signed-in isolated profile; two scoped UI/test files | [Distinct account, real read-only empty Sync preflight, unchanged Sync tables; desktop switch UI/auth pinning focused passes](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md#p1-resolved-and-windows-account-switch-fix-2026-11-07). Fixture codepage failure/correction retained; affected Windows build only, no Android/full suite/Standard matrix repeat. |
| 2026-11-07, Private P1 identity gate | Same tested/built guard and isolated candidate | [BLOCKED: new account receipt matches Standard; zero Google requests; production18/protected3 match](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md#p1-identity-stop-2026-11-07-1058-utc03). Reuse completed tests/build; manual selection of different spare account required. |
| 2026-11-07, Private acceptance P0 | `87e976f` + five scoped guard/test hashes; new Windows AOT, unchanged Android APK | [Six focused tests/analysis/build PASS, isolated live DPAPI/schema/path probe, secondary Android user, unchanged production/Standard hashes; sign-in boundary](PRIVATE_SYNC_ACCEPTANCE_2026_11_07.md). Prior crypto/native/Standard evidence reused; no Private cloud exchange or full suite. |
| 2026-11-07, Private Sync preparation only | `87e976f`; no implementation/config changes | [Source continuity, evidence reuse, profile/approval blockers and resumable gates](PRIVATE_SYNC_ACCEPTANCE_PLAN_2026_11_07.md). Documentation checks only; no tests/builds/launches or Google calls. No real Private acceptance claimed. |
| 2026-11-07, repository safety checkpoint | `e6a95ca`, `3e2e0e5`; unchanged verified source and artifacts | [Hash comparison, artifact continuity, staging/credential exclusion and local commit receipt](CROSS_PLATFORM_STANDARD_SYNC_2026_11_06.md#local-repository-checkpoint-2026-11-07). Existing tests/build/real-service passes reused; none rerun. Protected three docs excluded. |
| 2026-11-06/07, real Windows/Android Standard acceptance | `4dcda12` plus recorded dirty-source hashes, now secured in local implementation commits | [Final scoped PASS:383 operations/43 tables, corrected real restore, repeat checks and restart](CROSS_PLATFORM_STANDARD_SYNC_2026_11_06.md#final-outcome-2026-11-07-utc03). Historical failures/limits preserved; both corrected private artifacts verified. Physical/platform, Windows GUI restore and CI remain separate. |
| 2026-11-06, Android account / read-only Standard preflight | Same running emulator37.2.13/API35 and exact APK; unchanged app source | [Live account match, auth-only reconnect, REAL Android paginated Sync metadata GET:11 exact Windows object matches, unchanged proof/protocol2, private DB/WAL unchanged and18 production hashes preserved](ANDROID_DRIVE_READINESS_2026_11_06.md). External VM CastMap reader first misparsed empty metadata; failed log/source retained, backing-map correction and one justified read-only rerun pass. No Android pairing/exchange/writes/payload download, app rebuild, suite repeat or account interaction needed. Owner exchange authorization pending. |
| 2026-11-06, Android emulator/authentication readiness | Exact retained registered APK `01192d13…`, no app source change; retained Play API35 AVD; isolated official emulator37.2.13 replaces35.3.11 only for this trial | [Old native failures, offline userdata preservation, stable-component trial, retained Messaging boot ANR warning, native UI/storage/stage/install, schema27/private VM verification and owner auth boundary](ANDROID_DRIVE_READINESS_2026_11_06.md). Strict zero-historical-ANR gate remains false; bounded post-startup critical functions pass beyond15min. Direct expression inspector lacked compiler; field-only inspection passes. No Android exchange/account/workspace pass yet, no rebuild/full suite or production writes. |
| 2026-11-06, authorized REAL Standard Windows/Drive acceptance | Existing private candidate/main/AOT and20-file source manifest unchanged; new spare-account real-cloud environment only | [Fresh scoped approval, actual upload/readback,43-table independent desktop reconstruction, edits/deletes/conflict resolution, injected reply loss after real commit, restore/reconcile/resync and repeated exchanges](REAL_STANDARD_SYNC_2026_11_06.md). Helper guard/compilation/revision-comparison failures retained with diagnoses and passing corrections. Final81 immutable facts/12 expected task IDs; production18 paths/startup and recovery hashes unchanged. No candidate rebuild/full suite/Android/Private Sync/commit/publication. |
| 2026-11-06, real account/read-only cloud preflight | Exact isolated private candidate hashes unchanged; owner-confirmed spare/receipt ID match | [Actual paginated Google appData Sync listing:0 objects; paths/DB and18 production hashes verified](PRIVATE_CREDENTIAL_ISOLATION_2026_11_06.md). No Standard approval/activation/upload. Existing tests/build reused; account identity basis and namespace limits explicit. |
| 2026-11-06, approved private Windows credential isolation | `4dcda12` + scoped source manifest; dedicated enabled/private AOT/main hashes | [Implementation, native concurrency/failed-write fixture, 5 private and22 normal cases, targeted analysis, one private build and live DPAPI/schema probes](PRIVATE_CREDENTIAL_ISOLATION_2026_11_06.md). Initial headless fixture/style failures retained; quiescent production hashes/startup unchanged. No Android/full suite/real Sync; owner authorization pending. |
| 2026-11-06, authorized real Standard Sync environment | `4dcda12`, unchanged app/native inputs; exact enabled Windows/registered Android hashes | [Latest same-account reevaluation and historical runtime receipt](STANDARD_DRIVE_ACCEPTANCE_2026_11_06.md). Logical DB/token/account selection separates correctly; shared credential-file writes remain unresolved. Verified read-only recovery copies of two local DBs/settings (integrity OK, zero FK violations), no credential export or personal-record tests. Auth-only backup route identified. No launch/build/full suite/real OAuth or cloud pass; prior AVD/setup evidence retained. |
| 2026-11-06, owner-approved enabled Windows private build | Exact source archive `d8abbec`; outside-Git derived config; private artifact SHA-256 identities | [Enabled candidate validation and account boundary](PRIVATE_DRIVE_ENABLED_BUILD_2026_11_06.md). New config-specific Release compile, CRT/config/AOT guards, packaged native self-test and setup/portable checks pass; symlink/Unicode runner diagnostics retained. No account/Drive access or redundant unrelated suite/build. Prior outputs unchanged. |
| 2026-11-06, real Drive OAuth/configuration audit | Application unchanged from `2262ede`; starting tree `8ef2d98`, changed build/config-tool hashes under `.buildlog/real-drive-acceptance-20261106/` | [OAuth audit, outside-config guard checks and A–L real-cloud blockers](REAL_DRIVE_ACCEPTANCE_2026_11_06.md). Initial 15 checks pass; malformed-JSON privacy probe fails, generic-error correction passes 16 checks. Retained bundle guard/parsing pass; prior exact-artifact/host evidence reused. Zero real Drive requests, no actual enabled build or device acceptance. |
| 2026-11-06, final private acceptance | Application `2262ede` / unchanged `f26f6b0` implementation; exact artifact SHA-256 comparison; focused acceptance-harness/backup assertions | [Private package identities, reused evidence, actual Sandbox installer/schema smoke, new focused checks and account boundary](PRIVATE_ACCEPTANCE_2026_11_06.md). No full Flutter rerun, real Google request or native Android/physical GUI pass. |
| 2026-11-05/06, Sync and cross-platform refinement | `501e748` through implementation `f26f6b0`, per-boundary/final SHA-256 manifests; schema 27, conflicts, editors, filters, navigation, widgets | [Implementation and invocation receipt](REFINEMENT_2026_11.md). Analysis, corrected targeted closures, platform builds, isolated startup/IPC and live Windows Debug pass. Reused full-suite assertions remain scoped; real Drive, physical platform and release gates remain open. |
| 2026-11-04, UI quality beta12 publication | Published source/tag `31a70d1`, beta12/build35, six committed UI batches since `c8f1561`; explicit owner instruction to skip further tests | [Publication receipt and deliberate skips](UI_QUALITY_BETA_12_PUBLICATION.md). No new app/analyzer/CI/device/manual test pass claimed; previous scoped evidence retained. Build/package/signature/hash and public delivery integrity recorded separately. |
| 2026-11-04, final platform acceptance continuation | `227ecf8` plus FPA source/protected-file fingerprints; existing W01-W11/N01-N08/A01-A12 plan | [Capability, invocation and reuse receipt](UI_UX_PERMANENT_QUALITY_AUDIT.md#final-platform-acceptance-continuation), [platform outcomes and human procedures](UI_UX_PLATFORM_ACCEPTANCE.md#final-acceptance-session-2026-11-04). Human dark/100% attachment sequence includes add/viewer/return/Save-reopen/cold/removal/original preservation, with read-only ID/hash corroboration. External-link journey and other variants remain open; no whole ID complete. |
| 2026-11-04, UI quality Batch 6 | `824332e` plus per-invocation patch/file hashes; isolated API35 environment diagnosis, Windows theme/widget settings and populated cross-profile transfer | [Batch 6 outcomes and invocations](UI_UX_PERMANENT_QUALITY_AUDIT.md#batch-6-platform-acceptance-and-theme-transfer). Three targeted cases pass; path/lifecycle/preview-feedback fixes, actual Windows cold restart. Native OS input/readers and Android app acceptance remain open; [reproducible manual checklist](UI_UX_PLATFORM_ACCEPTANCE.md). |
| 2026-11-04, UI quality Batch 5 | `ec43e8e` plus per-invocation SHA-256 manifests; Resources, Templates, actual startup recovery and selective settings transfer | [Batch 5 findings, invocations and limits](UI_UX_PERMANENT_QUALITY_AUDIT.md#batch-5-resources-templates-and-startup-recovery). Includes data-preservation reproductions, controlled native adapters, real disposable schema-1 upgrade/recovery entry points, Windows Debug readback and isolated runner. Android runtime and physical Windows pickers remain blocked. |
| 2026-11-04, UI quality Batch 4 | `8842598` plus per-invocation SHA-256 manifests; advanced productivity dialogs, startup layout and disposable local restore | [Batch 4 findings, coverage and invocations](UI_UX_PERMANENT_QUALITY_AUDIT.md#batch-4-advanced-productivity-and-local-recovery). Includes reproduced failures, fixture corrections, populated journeys, all-column restore comparisons and isolated Windows runtime. Backend evidence reused only after unchanged-boundary comparison; remaining acceptance is explicit. |
| 2026-11-04, UI quality Batch 3 | `7a5d0ed` plus per-invocation dirty-source SHA-256 manifests; advanced editors, populated Calendar/recovery and isolated Windows/API35 emulator | [Batch 3 findings, exact invocations and limits](UI_UX_PERMANENT_QUALITY_AUDIT.md#batch-3-populated-workflows-and-platform-acceptance). Includes failures/fixture corrections, focused passes, analyzer fallback, Debug build environment retry, native Back/rotation and restart persistence. Unchanged data/Sync/native/release evidence reused only within its original scope; full platform acceptance remains open. |
| 2026-11-04, permanent UI quality | Initial `25874c0` pass committed as `c32329c`; continuation UI diff and per-invocation fingerprints | [Audit, coverage and invocation receipt](UI_UX_PERMANENT_QUALITY_AUDIT.md#continuation-high-use-workflows-and-remaining-surfaces). Draft/navigation preservation, enlarged Calendar/forms/settings/scheduling/reports/focus; 40-group coverage update, failures/corrected fixtures, actual Windows Driver and reuse limits. Native/device/live-cloud acceptance remains open. No release gate implied. |
| 2026-11-04, Start New Sync / beta 11 | `c8f1561`; published beta11+34 generation/reset/error/UI | [Safety, failures, corrected builds and publication receipt](SYNC_START_NEW.md). Targeted checks and public integrity/updater gates pass; reuse/source/asset identities recorded. No broad suites, emulators or live Drive; physical acceptance unverified. |
| 2026-11-04, experimental optional Sync encryption beta 10 | `ed23095` (implementation `06b9ded`); published beta10+33 | [Release receipt](SMART_SYNC_BETA_10_PUBLICATION.md). Owner explicitly requires minimal checks; broad CI/emulator runs skipped, package/signature/integrity/public-updater gates retained. |
| 2026-11-04, local manual Sync builds | `06b9ded`; Windows Release + one production-signed GitHub APK | [Build inputs, outcomes and owner checklist](SYNC_MANUAL_BUILDS.md). Builds explicitly authorized for this task; reuse implementation tests. No live Google traffic or publication. |
| 2026-11-04, optional sync encryption | `13e2734` plus feature diff; codec, pairing, controller, provider error states, Settings | [Implementation and invocation receipt](SYNC_OPTIONAL_ENCRYPTION.md). Prior passes do not cover changed Sync behavior. No live Drive acceptance or builds authorized. |
| 2026-11-04, experimental beta 9 publication | Exact release source `a69dd63`; signed Android and Windows artifacts | [Publication receipt](SMART_SYNC_BETA_9_PUBLICATION.md). Unchanged backup/native/packaging boundaries retained as historical baseline, not current Sync acceptance. |
| 2026-11-03, comprehensive Smart Sync verification | Per-invocation source/artifact identities in receipt | [Verification ledger](SMART_SYNC_VERIFICATION.md). Full host/adapter/runtime results cannot be reused for altered protocol or UI; unchanged feature evidence may be reused after boundary comparison. |
| 2026-11-03, Smart Sync redesign | Per-invocation source identities and rerun causes | [Redesign ledger](SMART_SYNC_REDESIGN.md). Preserve failures and interrupted runs; do not add overlapping test counts. |

Older feature receipts remain discoverable from [Progress](PROGRESS.md). Add their
links when relevant; no repository-wide scan or historical migration is required.

Final closure for this task: external043/044/046 record the post-motion packages
and source/bundle identity;047/048-050 record bounded final source hot restart,
user-unlock readiness correction and graceful network/profile preservation.051
protects production/startup/keys/docs;052 analyzes the corrected final fixture;
053 proves native staged-source continuity. Native030 is reused by exact binary
hash after043. No further full suite, signing/build or real exchange is justified
by the final documentation-only checkpoint.

## Signed updater Dev Release Windows evidence (2026-12-04)

- Native Windows portable Dev 3 → Dev 4 passed in two isolated profiles.
  Normal exit updated without relaunch and reported 4.898 s through helper
  completion. Restart and update relaunched and reported 23.098 s from the
  test action sequence through the helper receipt, including UI automation.
  Both reopened the retained SQLite profile with `integrity_check=ok` and
  the original synthetic task. TDAT captured real Settings and updated-app
  screenshots. Initial retries exposed a helper working-directory lock and
  the default collapsed Settings section. The later runs used the corrected
  launch, and the harness expanded the original Dev 3 panel.
- Published Beta 31 portable SHA-256 matched the publication record. Beta 31
  and Dev 4 opened simultaneously with separate process IDs and databases
  under the same disposable APPDATA. One window/database startup observation
  was 13.695 s for Beta 31 and 13.971 s for Dev 4 with automatic checks off.
  Process working sets were 222,552,064 versus 249,061,376 bytes. The three
  second sample followed sequential startup and may include startup tasks.
  Dev omits the companion. This is a comparison of two different artifacts,
  not a controlled updater performance regression test.
- Dev 4 portable transfer size was 16,170,339 bytes. Dev 1 → Dev 2 ZIP analysis
  found 38 of 40 files byte-identical, totaling 10,927,727 compressed bytes
  (67.58% of the complete Dev 2 archive). No reconstructed delta was timed.
- Signing/approval Python tests passed (3) and Android release validator
  tests passed (23). Repository security hygiene and registry checks passed.

### Dev Android packaging, emulator and broader tooling

- Android Dev 3 and 4 signed Release universal APKs were built from the
  `e014a65` application source. Both verified the separate
  `io.github.hik4.todorbit.dev` identity and eight ELF/APK alignment checks.
  Each was 53,258,699 bytes. The early signing setup and manifest-lint
  failures are superseded by these successful rebuilds.
- API 35 x64 emulator `emulator-5588` reported 4,096-byte pages. The verified
  published Beta 31 APK and Dev 3 installed in separate app sandboxes.
  Dev downloaded and verified the signed Dev 4 APK, opened Android's
  installer and updated through the actual Update action. Dev advanced to
  `1.0.19-dev.4` and public remained `1.0.19-beta.31`. The first automated
  consent read briefly saw the underlying app while Android was opening.
  The continuation waited for the package installer and captured its prompt.
- The full Python tooling run completed with 202 cases and two skips after
  supplying the existing pinned Smart Import schema dependencies and clearing
  invalid inherited Git test overrides. The prior 200-case run had an
  environment error importing `jsonschema` and a Git override failure.

- TDAT Quick receipt `20261204-195254-2033` completed all 17 steps. Dart
  formatting (18 files), analysis (30 files), 98 focused Flutter tests,
  three signing-tool tests and `git diff --check HEAD` passed. The Windows
  helper suite passed after TDAT's bounded transient asset-lock retry.
  Android Dev 4 also rendered the Planner workspace after reopening. The
  emulator's first activity-launch wait timed out while the splash was
  visible; the later accessibility tree and real capture confirmed the
  reopened workspace.

- Windows Sandbox installed Dev 3 through Inno Setup under the separate
  `{96D8248D-BD28-46BB-A5E0-A910E0EF36AF}` AppId. The offline host-mapped
  fixture served the signed manifest and Dev 4 setup over guest loopback.
  The Dev app staged the matching setup digest and updated in place on
  normal exit. Dev 4 reopened with the profile sentinel retained. This
  complements the native portable runs. The public AppId, public candidate
  signer and migration release still have their own acceptance gates.
