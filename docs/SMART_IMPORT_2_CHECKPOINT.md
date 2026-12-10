# Smart Import 2.0 development checkpoint

## Implementation update (2026-12-07)

Following reconciliation with Experimental `d5a1916` (`3e0518d`), the core
Smart Import 2.0 requirements are implemented and verified on `codex/smart-import-2`:
- Dual v1/v2 parser and Draft 2020-12 schema (`todorbit-import-v2.schema.json`), removing the 250-item cap for v2 (`10,000` rows, `8 MiB` in `Isolate.run`) while preserving v1 (`250` rows, `1 MiB`).
- Property parity (`resources` titled HTTP(S) URLs on tasks and subtasks, `recurrence`, `allDay`, `icon`, `color`, `sequence`, `reminderMinutes`).
- Import History, receipt-backed selective/retroactive rollback, and file-based Remove Previous Import with conservative multi-field matching and default protection for modified/completed/conflicting items.
- Recurring event series menu (`Edit series`, `Move entire series to Trash`) on desktop and mobile `EventListGroupView` headers, and collapsed `Past Events` in desktop Today.
- Synchronized v2 docs, examples, `AI-INSTRUCTIONS.txt`, `README.md`, and in-app guidance resources.
- Pending: private Windows/Android acceptance builds, hosted CI/PR merge, and owner manual acceptance.

## Completion audit (2026-12-07)

Audited `56132bf` and all eight topic commits from `051b490` against the
approved phases and property matrix below. The application branch has
recurring-series and planner changes. Its import domain, intake, Apply and
protocol assets still use the released v1 implementation. Existing v1 evidence
is in [Smart Import verification](SMART_IMPORT_VERIFICATION.md). Host
verification does not cover exact-candidate native or release acceptance.

| Requirement | Status | Source and evidence |
| --- | --- | --- |
| Remove fixed 250-item limit | NOT IMPLEMENTED | `ImportLimits.rows` is 250 in `lib/domain/smart_import/import_document.dart`. The v1 parser and schema still enforce bounded input. |
| Reliable imports above 250, including more than 250 subtasks | NOT IMPLEMENTED | `test/smart_import_performance_benchmark_test.dart` accepts cases through 250 and expects rejection above it. |
| Global file drag-and-drop | NOT IMPLEMENTED | File intake covers picker and native file association/share. `import_calendar_preview.dart` uses drag/drop for rows already in preview. |
| Import History and Rollback | NOT IMPLEMENTED | `smart_import_repository.dart` writes a local receipt at Apply. `smart_import_workspace.dart` exposes the completed result and draft undo/redo. |
| Selective removal of prior imports | NOT IMPLEMENTED | No receipt-backed removal action or transactional delete plan in the importer. |
| Retroactive rollback using provenance | NOT IMPLEMENTED | Receipts store source/plan digests and created IDs. No safe revision comparison and rollback path consumes them. |
| Remove Previous Import without a historical receipt | NOT IMPLEMENTED | No legacy recovery/matching entry point or removal transaction. |
| Conservative matching, ambiguity and explicit deletion confirmation | NOT IMPLEMENTED | Existing preview resolves import destinations and duplicates for Apply. Removal matching, ambiguity review and destructive confirmation remain open. |
| Preserve unrelated and edited items during rollback | NOT IMPLEMENTED | Existing create-only Apply protects unrelated data. No rollback operation exists to verify affected identity/revision and reject edits. |
| Multiple titled task/subtask resource links | NOT IMPLEMENTED | Existing task Resources are outside the v1 import schema and Apply field set. |
| Recurring task series edit/delete | PARTIALLY IMPLEMENTED | `cdd4adf`, `4a5079d` and `99c3559` cover series menus, linked/history protection and transactional Trash scopes. Repository and widget receipts below passed. Broader multi-generation, exception/alarm and platform acceptance remain open. |
| Recurrence configured within import | NOT IMPLEMENTED | `todorbit_v1.dart` and its JSON schema do not admit recurrence definitions or exceptions. |
| Overdue, completed and past-item handling | PARTIALLY IMPLEMENTED | `f653739` and `cd0a518` group scoped tasks/events and persist Past Events expansion. Today history, Overdue, Completed Tasks and desktop-search parity remain open. |
| Android hamburger/navigation | IMPLEMENTED AND VERIFIED | `cd0a518`, mobile workspace and Shared Files widget checks passed in `20261205-224526-3838`. Physical APK rotation, Back and native deep links remain acceptance gates. |
| Prevent unintended duplicate imports | IMPLEMENTED AND VERIFIED | v1 source-digest lookup and draft/plan replay in `smart_import_repository.dart` and `test/smart_import_safety_test.dart`. Extend these checks when v2 adds entity kinds. |
| Correct task scheduling and Calendar placement | PARTIALLY IMPLEMENTED | v1 planned days/session intervals and Calendar preview have published verification. v2 recurring/all-day and additional planning semantics remain open. |
| Supported property parity with manual creation | PARTIALLY IMPLEMENTED | The property matrix below shows missing sequences, metadata/icons, recurrence/alarms, resources, expanded sessions/work history, event metadata, templates and saved views. Device/local targets, credentials and active runtime state stay outside import scope. |
| Versioned protocol and JSON schema | PARTIALLY IMPLEMENTED | `docs/import-protocol/schemas/todorbit-import-v1.schema.json` and `todorbit_v1.dart` are versioned. No v2 schema/dispatch exists. |
| Backward compatibility | PARTIALLY IMPLEMENTED | Existing v1 documents continue to work with the unchanged v1 reader. Dual-version reader and v1-to-v2 compatibility evidence remain open. |
| Canonical human/AI authoring guide | PARTIALLY IMPLEMENTED | `docs/import-protocol/AI-GUIDE.md` and `SPECIFICATION.md` cover v1. |
| AI-ready instructions and validated examples | PARTIALLY IMPLEMENTED | `AI-INSTRUCTIONS.txt`, v1 examples and `test/todorbit_protocol_test.dart` exist. v2 examples and validation remain open. |
| README and import UI links | PARTIALLY IMPLEMENTED | README and `smart_import_host.dart` expose v1 authoring resources. v2 entry points remain open. |
| Synchronize docs, schema, examples and feature coverage | PARTIALLY IMPLEMENTED | v1 contract and validation suite are present. The approved expanded property matrix is pending implementation. |
| Remaining phase slices and acceptance | PARTIALLY IMPLEMENTED | Event series headers, alarms, navigation physical tests, sequential entry, icons/Today layout, provenance, file delivery including Linux, TDAT/schema guidance, scoped integration and private candidate acceptance are enumerated below. |

Smart Import 2.0 is incomplete. Preserve the existing branch for implementation.
Start with a versioned parser and schema that preserve v1 replay and validate
a synthetic plan containing more than 250 subtasks. Next, carry supported
fields through bounded preview and transactional Apply. Design rollback
around receipt revisions/conflicts before adding any legacy matching and
destructive confirmation. Complete global file delivery and platform checks
after the parser and safe preview are stable.

## Phase 0 — stable baseline and source audit

- Branch `codex/smart-import-2`, worktree `C:/Users/User/.codex/worktrees/smart-import-2/life_manager`.
  Base `051b49058a3c12d57ec7cd84616c06c484d2bfc5` is the published,
  non-prerelease `v1.0.19` tag and current application integration tip
  (`origin/feature/todorbit-beta27-refinement`, PR #41). App version
  `1.0.19+56`, database schema 30, Smart Import sync wire 29. Use
  `git rev-parse HEAD` for the latest checkpoint commit and
  `git diff --name-status v1.0.19` for the cumulative changed-file list.
- PRs #29, #31–33 integrated the earlier Smart Import work. The existing
  `codex/smart-import-phase-zero` worktree has uncommitted Progress and test
  ledger edits. Its committed head `3163dfb` is an ancestor of Stable.
  Existing v1 parser, preview and atomic transaction are production code.
  Review [v1 verification](SMART_IMPORT_VERIFICATION.md) for source-,
  environment- and artifact-bound evidence. The receipt table exists.
  No user-facing Import History or rollback implementation was found.
- `origin/main` at `50a708e` contains current site/feed publishing changes
  (PRs #42 and #43) and has app version `1.0.18+19`. Make eventual site
  edits against its current site source. The app baseline includes the
  unified updater, signed feed and Stable association gate.
- Linux preview head `a3adca3` diverged at the Beta 30 lineage and adds 15
  Linux-specific commits. Its last evidence covers an Experimental Preview
  awaiting native acceptance. Leave its worktree intact. Reconcile the
  applicable Linux integration with current app code at the file-delivery
  phase and verify the combined Linux source before preparing its artifact.
- The original engineering-protocol checkout at `9517ce6` lacks Smart
  Import and has unrelated in-progress tooling and documentation changes.
  The attached isolated branch preserves those changes and the older
  Smart Import checkout. No previous Smart Import 2.0 implementation was
  found in the inspected refs, relevant PRs, commits or checkpoints.

## Portable planner feature coverage

Baseline classifications describe the product and v1 implementation.
Required behavior describes this assignment. TDAT entries identify the
next evidence to produce. Existing v1 evidence stays in its own report.

| Feature | Available in app | Current import support | Required support | Implementation status | TDAT verification |
| --- | --- | --- | --- | --- | --- |
| Task title, notes, priority and status | Yes; Waiting and On Hold are statuses | Full for these values | Preserve all statuses and content | Existing v1 | Parser, Apply and reopened task |
| Task planned day and deadline, estimates and remaining minutes, scheduling lock | Yes; separate civil dates, task-level minutes | Full for these fields | Preserve field meaning and date-only handling | Existing v1 | Protocol and planner round trip |
| Task start date or tags | No separate start-date field or task/event tag model was found | Excluded | Planned day and planned sessions cover existing start semantics | Excluded as absent app features | Source inventory |
| Subtasks and dependencies | Single-level parents and task prerequisites | Full for local parent and dependency edges | Preserve local ID resolution and DAG checks | Existing v1 | Composition, cycle rejection and atomic Apply |
| Checklist groups and items | Manual group/item order and completion | Full | Preserve order and completion state | Existing v1 | Composition and reopened task |
| Task manual ordering and sequences | Task sequences define an ordered task list; views have their own ordering | Partial; draft order only | Portable explicit sequences without changing existing view order | Pending | Sequence round trip and reference validation |
| Categories and projects | Names, category relationship and category event color | Partial; names and relationship | Preserve metadata and require explicit reuse | Pending metadata | Preview and safe existing destinations |
| Task, category and project icons | Existing icon registry and entity-specific keys | Unsupported | Use supported icon keys | Pending | Renderer and reopened entity |
| Task recurrence | Daily, weekly, selected weekdays, monthly, yearly and after completion; date/count limits, exceptions, edited/rescheduled occurrences and repeat plan settings | Unsupported | Rules, bounded materialization, portable exceptions and supported planning options | Pending | Repository recurrence plus Sync and calendar |
| Task notices and alarms | Custom or session-relative notices; configurable alarms | Unsupported | Support applicable inert rules with explicit preview; use device delivery policy | Pending | Persistence, authorization and lifecycle |
| Task resources | URLs, managed attachments, local links and subtask assignments | Unsupported | HTTP(S) links in Resources, applicable portable attachments and assignment; never auto-open or fetch | Pending | Resource section, link validation, repository and rollback |
| Machine-local file/folder targets | Registered local links | Excluded | Keep local file and folder registration as a device action | Intentional exclusion; machine-specific paths may disclose or access local files | Rejection and absence of I/O |
| Planned work sessions | Task-owned intervals with planner outcome | Partial; starts/ends and upcoming semantics | Preserve schedule semantics distinct from work entries | Pending expanded evidence | Preview, conflicts and planner readback |
| Historical work | Manual entries and stopped timer-derived history; optional task/session relationships | Unsupported | Admit closed historical entries with safe provenance and truthful metadata | Pending | Time repository, Work Log and Sync |
| Focus configuration | Stopwatch, countdown and Pomodoro settings are owned by the existing focus experience | Unsupported | Confirm which settings are durable and task-owned before exposing a portable field | Pending ownership verification | Focus editor and restart evidence where applicable |
| Active timer runs, ownership and recovery state | Present at runtime | Excluded | Never start a timer or import a lease, owner device or mutable checkpoint | Intentional exclusion; runtime and device authority | Apply no-active-timer assertion |
| Event title, notes, location, category/project and timed interval | Yes, including multi-day elapsed intervals | Full for timed fields | Preserve explicit offsets and ongoing event semantics | Existing v1 | Preview, Calendar and custom timezone cases |
| All-day event spans | Yes | Unsupported | Preserve civil start and exclusive end dates using event storage semantics | Pending | Calendar, DST and multi-day |
| Event recurrence | Daily, weekly, selected weekdays, monthly, yearly; generations and dated overrides/cancellation | Unsupported | Preserve rules and supported exceptions through existing event projection | Pending | Calendar, repository and Sync |
| Event colors, icons and custom details | Color override, supported icon and typed labeled detail values; optional links through details | Unsupported | Preserve event metadata and safe links using existing detail storage | Pending | Reopened editor and rendered details |
| Separate event attachment collection | Task Resources is task-owned | Excluded | Use event text/link fields where supported | Intentional exclusion; no event attachment owner | Source inventory |
| Event reminders and alarms | Relative reminder and configurable alarm | Unsupported | Import portable rules with explicit preview and existing delivery policy | Pending | Repository, permissions and reminder scheduling |
| Task, project and routine templates | Yes, repository-owned payloads | Unsupported | Validate an explicit portable subset against template capabilities | Pending | Template creation and later instantiation |
| Saved task and event views | Yes, filter/sort configuration | Unsupported | Safe filters and local portable references | Pending | Filter round trip and scoped grouping |
| Database and device identities, timestamps used for concurrency, live state, credentials, executable behavior and private settings | Internal or device-owned | Excluded | Allocate identities and revisions locally; keep file data inert and use app-owned settings | Intentional exclusion; preserves authority and device boundaries | Parser negatives, atomic Apply and Sync |
| Create-only import and intentional destination reuse | Interactive preflight, duplicate reporting, atomic Apply | Full for v1 | Extend transaction and diagnostics to v2 entities | Existing v1; v2 pending | Full-table snapshots, replay and injected failure |
| Import provenance | Local receipt with draft/plan/source digest and created IDs | Partial; current draft replay | Add readable history, legacy receipt recovery, exact-file review and safe selective rollback | Pending | Receipt migration, ambiguity, changed/completed records, Sync |
| File delivery | Picker, Windows native cold/warm association and Android vendor MIME and share intake | Partial; existing foreground draft lease | Add global drop and multi-file queue; evaluate Linux association | Pending | Native delivery, lock, restart and profile change |

The audit used the task and event domain drafts and recurrence models,
`LifeRepository` parts for recurrence, events, composition, resources,
templates, time and Trash, the task and event editors, desktop and mobile
workspace paths, and the v1 specification, parser and Apply repository.
Use each pending row to record evidence as the write/read path is completed.

## Implementation sequence and verification

1. Phase 1. Recurring task editing already has transactional rule changes,
   preview, collision review and future/whole-series scopes. The task editor
   exposes it, and desktop occurrence rows already expose whole-series Trash.
   The event editor already has scoped editing, exception/cancellation, future
   ending and family Trash. Add series actions on group headers, then verify and
   close gaps in scope affordances and repository behavior. Avoid rewriting
   completed or individually modified occurrences.
2. Phases 2–4. Extend shared grouping over the matching records from list views.
   Preserve individual Calendar occurrences. Add historical sections and
   durable expansion state, Android menu cleanup, checklist focus, purposeful
   icons and responsive Today geometry. The supplied attachment contains text;
   the referenced Today screenshot was unavailable for comparison.
3. Phases 5–9. Add v2 via the existing parser, draft, review and create-only
   transaction. Record schema and Sync decisions before changing persistence.
   Extend safe size bounds, provenance and rollback, platform delivery, and
   versioned protocol docs. Current public v1 capabilities retain their version.
4. Phases 10–13. Finish skill and TDAT integration, build private candidates
   using established version allocation and gates, deliver manual acceptance
   fixtures and draft communications. Owner approval gates public release.

TDAT is the primary verification route. Reuse eligible receipts and target
affected boundaries. Add reusable TDAT capabilities where they justify the
implementation cost. Use non-TDAT checks only for a mandatory release gate that
TDAT cannot reasonably cover, with the capability gap, necessity and actual
result in the test ledger. Defer optional non-TDAT checks. If usage forces a
mandatory check to be deferred, keep it open as a release blocker. The owner
performs manual acceptance.

- **PASS** Remote refs matched the selected integration head and published tag.
  Git showed the shipped v1 source and PR ancestry.
- **PASS** TDAT `./dev context smart-import`, `calendar`, `task-lists`,
  and `tasks` identified owners and registered verification sets.
- **FAIL** TDAT `./dev context recurrence` has no feature alias. The existing
  Calendar and Tasks context packs cover recurrence. TDAT `./dev doctor`
  initially found an unprepared worktree plus low free memory (556 MB).
  The lockfile-enforced dependency setup completed. Heavy verification
  needs a fresh resource check. No application tests ran in Phase 0.
- **NOT RUN** v2, recurrence changes and private candidates. No migration
  added or applied, and no personal database opened.
- Five-hour account usage was available. Latest Phase 0 check recorded 87%
  remaining. Recheck after logical phases and before heavy work. When about
  30% remains, leave a safe checkpoint and return control to the owner.

## Phase 1A — recurring task group actions

The desktop and mobile task-list series headers expose `Edit series` and
`Move entire series to Trash`. The menu opens the existing editor directly.
The family Trash confirmation names its scope and includes completed
occurrences. The desktop workspace checks for an unsaved editor before
applying either action. The mobile editor uses the shell's existing modal
lifecycle. Occurrences remain individually accessible in the group.

- **FAIL**, reproduced missing desktop menu at `3fd270d` with the new
  assertion, before editing production code. TDAT Quick receipt
  `.buildlog/verify/20261205-221542-2299/result.json` recorded 15 passes
  and the expected failure. The initial attempt at
  `.buildlog/verify/20261205-221312-6078/result.json` stopped at the analyzer's
  120-second idle watchdog. A 240-second idle bound on the retry let analysis
  and the widget suite run.
- **PASS**, TDAT Quick `.buildlog/verify/20261205-221805-7316/result.json`.
  `verify.ps1 -Mode Quick -ChangedPaths <five changed Dart paths> -Tests
  test/workspace_test.dart,test/mobile_workspace_test.dart
  -InactivityTimeoutSeconds 240 -TimeoutSeconds 300` passed formatting,
  scoped analysis, 16 desktop and 27 mobile widget cases and diff checking.
  The desktop case covered opening the editor, declining Trash and
  confirming it. The mobile case covered the edit route at 320 dp,
  150% text and dark theme.
- **NOT RUN**, live reload, physical input and native acceptance. Dart
  Tooling Daemon discovery found no running debug target. No non-TDAT tests
  were used. No schema or sync format change was required.
- Five-hour account allowance remaining after Phase 1A was 76%.

## Phase 1B — protect occurrence-owned records

Series edits now protect archived and trashed occurrences and ones with
checklists, subtasks, resources, work history, timers, reminders, alarms
or goal links. The preview and transactional recheck use the same record
classification. The only cleanup candidates are unmodified generated rows
without protected state.

- **FAIL** TDAT Quick `.buildlog/verify/20261205-222044-0399/result.json`.
  The new repository scenario showed the previous preview would exclude
  linked and historical occurrences with the pristine one.
- **FAIL** Initial changed-source formatting at
  `.buildlog/verify/20261205-222152-8345/result.json`. The SQL JSON path
  needed a raw Dart string. The subsequent receipt supersedes this result.
- **PASS** TDAT Quick `.buildlog/verify/20261205-222205-6782/result.json`.
  `verify.ps1 -Mode Quick -ChangedPaths lib/data/series_edit_repository.dart
  -Tests test/series_edit_repository_test.dart -InactivityTimeoutSeconds 240
  -TimeoutSeconds 300` passed format, analysis, 11 isolated repository cases
  and diff checking. Existing coverage includes stale revision and
  basic migration behavior. No migration or sync-format change was added.
- Five-hour account allowance remaining after Phase 1B was 72%.

## Phase 1C — scoped task deletion

Occurrence actions in the desktop list, Android list and shared task
details now offer one occurrence, this and future occurrences, and the
entire recurring family. The future operation ends generation at the
selected nominal date and moves pending affected tasks to Trash. It keeps
completed and cancelled occurrences and earlier planned dates. Restoring an
individual occurrence restores its linked data. The stored generation cutoff
continues to apply after that restoration. A linked running timer rolls back
the entire operation. This implementation uses existing synced recurrence
segments and task Trash, with no database migration or sync-format change.

- **PASS** TDAT Quick `.buildlog/verify/20261205-222541-3470/result.json`.
  `verify.ps1 -Mode Quick` on the task Trash repository, app controller,
  task series editor, desktop and mobile workspace and details used
  `test/series_edit_repository_test.dart`, `test/workspace_test.dart` and
  `test/mobile_workspace_test.dart`. Passed 12 repository, 16 desktop and 27
  mobile widget cases, plus formatting, analysis and diff checking.
- **NOT RUN** Independent review, exact-artifact platform and paired Drive
  acceptance. No non-TDAT tests were performed.
- Five-hour account allowance remaining around Phase 1C completion was 68%.

## Phase 1D — recurring event editor

The shared editor retains a rule's repeat interval when editing recurrence,
exposes the interval field, and protects an unsaved occurrence draft when
changing scope. Scope changes load the selected source's category, project,
appearance and alarm fields together. The existing Calendar exception and
family operations still own individual cancellation, ending future dates and
family Trash. Audit multi-generation edits, alarm inheritance, time-zone/DST
and direct event group actions before treating Phase 1 as complete.

- **FAIL** TDAT Quick `.buildlog/verify/20261205-222846-8985/result.json`
  reproduced a three-day rule becoming daily in the future generation.
- **PASS** TDAT Quick `.buildlog/verify/20261205-223002-7186/result.json`.
  `verify.ps1 -Mode Quick -ChangedPaths lib/features/calendar/event_editor.dart
  -Tests test/event_editor_layout_test.dart -InactivityTimeoutSeconds 240
  -TimeoutSeconds 300` passed 5 widget cases, format, analysis and diff.
  The regression exercised an unsaved title and verified the stored interval
  and projected dates after save. No migration or non-TDAT test.
- Five-hour account allowance remaining after Phase 1D was 64%.

## Phase 2A — scoped recurring groups

Standard, Category, Project and saved-view task lists on desktop and Android
group matching recurring tasks. Android's list-search results use the same
projection. Category, Project, saved-view and Android list-search events group
by event family, with a count and the next matching occurrence. The caller
supplies only its matching records. Individual Calendar views use their
existing occurrence paths. Desktop Quick Search and Today event grouping still
need coverage and implementation.

- **PASS** TDAT registry refresh and validation after adding the shared
  event renderer. The registry records 253 test entries.
- **PASS** TDAT Quick `.buildlog/verify/20261205-223316-2777/result.json`
  desktop checks (16 cases). **FAIL** in the same receipt on the compact
  mobile scenario because the test tapped the series menu below the
  viewport. The rendered grouping assertions had passed.
- **PASS** mobile-only TDAT Quick retry
  `.buildlog/verify/20261205-223507-6995/result.json`, 27 cases after
  scrolling the menu into view. The desktop evidence remains valid.
  The compact Category test verifies a recurring task and event group and
  checks the count after a task is reassigned out of the category. No
  non-TDAT tests were used.

## Phase 2B — past events in scoped lists

Category, Project, saved views and Android list-search separate ended events
from active and upcoming events. Past Events starts collapsed and the profile's
appearance file remembers its expansion across navigation and restart. Mixed
series remain under one active header, with ended dates under the series'
Past occurrences disclosure. A shared timer reprojects at an event's end from
loaded records. Calendar-based time grids and the Today agenda keep their
existing individual occurrences.

## Phase 3 — one Android navigation menu

Android keeps a top-right hamburger. The bottom bar contains only pinned
destinations, with no selected pin on an unpinned screen. Tablet navigation
keeps the existing rail. The shared drawer still exposes Settings, Shared Files
and every existing destination. Existing destination preferences, deep-link
handling and routes remain in use.

- **PASS** TDAT Quick `.buildlog/verify/20261205-223857-4369/result.json`
  passed 6 appearance-store and 16 desktop workspace cases. **FAIL** mobile
  search interaction used ensureVisible before the lazy result was built.
  Corrected the interaction to scroll the list under the IME.
- **FAIL** early Android attempts
  `.buildlog/verify/20261205-224252-8080/result.json` and
  `.buildlog/verify/20261205-224329-7953/result.json` caught a spacing
  token and duplicate toolbar route plus outdated left-drawer test calls.
- **PASS** TDAT Quick `.buildlog/verify/20261205-224526-3838/result.json`.
  Changed Android shell and settings paths passed formatting and scoped
  analysis. Mobile workspace (27) and Shared Files navigation (1) passed.
  Included drawer Back behavior, pinned state, compact and tablet layouts,
  IME search and Past Events expansion. Desktop and preference evidence did
  not need another run. No schema change and no non-TDAT tests.
- **NOT RUN** native Android and physical acceptance. The Past Events
  preference is profile-local. Today historical sections, Overdue and
  Completed Tasks sections, and desktop Quick Search grouping remain open.

## Historical usage checkpoint — Phase 4 reproduction (2026-12-05)

The checklist reproduction below was fixed on 2026-12-07. Use the
[latest ledger](TEST_RUN_LEDGER.md#smart-import-20-audit-and-checklist-correction-2026-12-07)
for the passing scoped checks. Remaining Phase 4 work includes platform/IME
acceptance, icons and Today layout.

- Account-level Codex usage is available through the supported desktop
  tool. The five-hour window reported 32% remaining at the work-stop
  decision. Pause under the approximately 30% threshold. Continue only
  on the owner's explicit instruction.
- Branch `codex/smart-import-2`; worktree
  `C:/Users/User/.codex/worktrees/smart-import-2/life_manager`; base
  `051b49058a3c12d57ec7cd84616c06c484d2bfc5`. The latest product
  implementation commit is `cd0a518`. `git rev-parse HEAD` identifies
  the latest checkpoint commit. The branch is local and isolated.
- Committed changes span the task-series editor, event editor, task and
  event list grouping, scoped task Trash, app controller, appearance
  preference store, mobile shell and settings, targeted tests, TDAT
  registry and development docs. Run `git diff --name-status v1.0.19` for
  the exact inventory. The sole uncommitted change is the checklist
  regression in `test/task_composition_widget_test.dart`. It has no
  production code dependency on unfinished implementation.
- No migration for this assignment. Stable's database schema 30 and
  import wire schema 29 remain in use. No merge conflicts, public
  publication or private acceptance artifacts. Linux preview integration
  is outstanding. Database and UI verification used disposable fixtures.
- **FAIL**, expected baseline reproduction in TDAT
  `.buildlog/verify/20261205-224730-5808/result.json`. Format and scoped
  analysis passed. The draft-subtask test passed. The saved checklist
  test lost focus after the first Done action, before the second entry.
  No non-TDAT tests were performed.

### Resume

1. Inspect `git status --short --branch`, this checkpoint and the existing
   dirty regression. Reuse its failing receipt above.
2. Update `lib/features/shared/checklist_entry.dart` to own a persistent
   focus node and keep the field focused at text-input completion.
   Use one composition-aware submission handler that serializes saves,
   preserves text on failure and scrolls the field into view when its
   row moves. Route both the draft and saved callbacks through it.
   Keep each editor's existing save/cancel boundary.
3. Verify through TDAT:

   ~~~powershell
   ./tools/dev/verify.ps1 -Mode Quick -ChangedPaths lib/features/shared/checklist_entry.dart,lib/features/workspace/task_editor.dart,lib/features/workspace/task_composition_section.dart -Tests test/task_composition_widget_test.dart -InactivityTimeoutSeconds 240 -TimeoutSeconds 300
   ~~~

4. Finish the open phase work below before building and delivering private
   acceptance artifacts. Check the five-hour account allowance before
   starting a large unit or build.

### Remaining requirements and release blockers

| Phase | Remaining work |
| --- | --- |
| 1 — recurring management | Event series actions directly on group headers, full multi-generation edits, exception and alarm fidelity, time-zone/DST and platform verification. Complete consistent scope access in all occurrence and event entry points. |
| 2 — organization | Completed Tasks and Overdue sections, Today history and search grouping parity, remaining expansion and boundary verification. |
| 3 — Android navigation | Physical APK acceptance including rotation, Android Back and supported native deep links. Host compact, tablet and Shared Files checks passed. |
| 4 — checklist, icons, Today layout | Verify adjacent sequential input, IME and failure behavior on the supported runtime surfaces. Add purposeful icons and address the desktop Today width/alignment. The referenced screenshot was absent from the text attachment. |
| 5–6 — import v2 and scale | Implement the feature matrix through real editors/repositories, preserve v1 and create-only behavior, add bounded scalable admission and measure large preview/Apply cases. |
| 7–8 — provenance and delivery | Build persistent history, transaction-safe selective/full rollback and reviewed legacy recovery. Add global drop and multi-file delivery. Reconcile Linux preview and verify native shell and lifecycle boundaries. |
| 9–10 — docs, governance and skills | Publish versioned schema and AI guides in source, validate examples, add in-app discovery and copy instructions, and update Todorbit/general skills and lasting parity governance. |
| 11–13 — integration and acceptance | Complete affected TDAT data integrity, migration, Sync, compatibility, platform and performance gates; retain independent high-risk review. Allocate a private build version and prepare Windows, Android and applicable Linux artifacts with hashes. Deliver owner manual guide, synthetic files and draft announcements. Public release requires owner acceptance and explicit approval. |

Mandatory exact-candidate checks and any required fallback remain open
release blockers. The TDAT-first policy and non-TDAT documentation rules
are in [Testing](TESTING.md#tdat-and-fallback-verification).
