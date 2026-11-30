# Smart Import architecture and implementation plan

Phase 0 proposal · 29 November 2026 · For owner review

## Phase 5 verification and stabilization

The [Phase 5 assessment](../SMART_IMPORT_PHASE5.md) records tested boundaries,
release blockers and corrections. Guarded Apply rechecks authorization after
Sync group finalization at the SQLite commit handoff. The schema and v1 wire
contract stayed unchanged.

## Phase 4 TDAT implementation handover

The [Smart Import TDAT guide](../SMART_IMPORT_VERIFICATION.md) owns the current
commands, fixtures, evidence scopes and owner handoff. The manifests below
specify the remaining acceptance journeys. Phase 4 adds no production paths or
schema changes.

## Phase 3 protocol and intake decision

Give published v1 its own closed envelope and grouped collections. Use the
existing field names and local reference model, with flat checklist groups and
items. The Dart adapter owns bounded UTF-8/JSON admission and reuses the
domain field inventory. The public Draft 2020-12 schema describes valid
documents. Repairable row validation stays in the draft, including graph,
interval and required-field diagnostics. Unknown properties and shapes
without a safe representation stop before a draft is opened.

Use the Windows Library and Android Workspace actions for open, resume and
offline guidance. Feed platform deliveries through a foreground coordinator
attached to the initialized profile. Retain at most one pending external
delivery per platform. Pass only normalized documents to the existing
preview. An in-flight read is invalidated by App Lock or profile disposal.
Keep Android grants transient and use a separate bounded byte read from the
existing backup picker. Reuse the Windows single-instance and drop target
and Android's document picker and Shared Inbox share receiver. Keep public
availability behind an explicit Experimental build opt-in. File activation
never applies a draft.

## Phase 3 implementation and TDAT handover

The unreleased opt-in build reads the [official v1 format](../import-protocol/SPECIFICATION.md).
The Phase 0 protocol below is historical. Use the v1 schema and examples
for external generators. The format adapter lives in
`lib/domain/smart_import/todorbit_v1.dart`. It reads a capped stream, rejects
ambiguous JSON, identifies the exact format version, and uses the domain's
supported-field inventory before constructing `ImportDocument`. Run
`dart run tools/validate_todorbit.dart FILE.todorbit` for offline source
validation. The parser test locks schema fields and statuses to the app.

`SmartImportHost` owns file intake for one mounted profile and serializes
open, resume, guidance and external delivery. It waits until its foreground
home route can present a preview. Lock and disposal invalidate delayed
payloads. The only handoff is the existing `openSmartImportPreview`.
External duplicates are coalesced during a short in-process delivery
window or resume an identical recovered draft. A distinct incoming
document is parsed before the existing-draft decision. The user confirms
the authoritative create-only plan in the existing transaction. No
SQLite, draft serialization, or Sync version change was needed.

Windows extends the runner's COM file picker, Explorer drop target, and
per-profile single-instance channel. The installed per-user ProgID
advertises Open with and does not change another application's default.
The portable build can use its picker, drag and drop or
`Todorbit.exe --import-file "C:\path\file.todorbit"`. Native queues keep one
pending delivery per running profile, and report overflow. Drive paths
and the existing filesystem rules apply. Literal UNC, device paths and ADS
are rejected. Mapped drives and ancestor junctions remain OS-managed.

Android uses SAF for selection and content URIs for external files. The
opt-in external Open intent matches the vendor MIME and a content URI.
Generic provider MIME values can use the existing **Share to Todorbit**
route or in-app selection. Grant verification and bounded byte reads
happen in `SmartImportDelivery.kt`. One queued grant and one lease are
allowed while the preview is open. Recreation restores the lease first
from saved Activity state and does not replay stale launch intents. A
picker result delivered after recreation enters the same queue.
No URI grant is persisted via the ContentResolver and no raw payload is
written to cache. Stale or revoked grants may require reselection. See
[Android's document selection guidance](https://developer.android.com/training/data-storage/shared/documents-files),
[Android's sharing guidance](https://developer.android.com/develop/ui/compose/sharing/receive),
and [Windows file association guidance](https://learn.microsoft.com/en-us/windows/win32/shell/fa-file-types).

Dart opt-in uses `TODORBIT_SMART_IMPORT_ENABLED=true`. The prerelease build
scripts offer `-SmartImport` and the Windows installer reads the option
from a hash-verified build receipt. Android derives its manifest alias and
native gate from the same Dart define. Unflagged and Stable builds leave
the feature off. The old sample requires its separate debug-only flag.

### Phase 3 deferred verification manifest

Build the comprehensive TDAT extension for all three implementation
phases. Start with `dev context smart-import`, `dev verify feature
smart-import -Plan`, the fixture and screenshot harnesses, and isolated
`dev runtime windows -LiveApp` and `dev runtime android`. Keep platform
runners, process guards and independent receipts. Proposed new entry
points are an import fixture, an import journey for each platform, and
an import profile trace and failure-injection mode.

| Group and actual entry point | Reuse and missing automation | Fixtures and assertions |
| --- | --- | --- |
| Protocol, `TodorbitV1Adapter` and public resources | Extend `todorbit_protocol_test.dart` and the validator with offline Draft 2020-12 verification and source/schema version consistency. Integrate a stable, machine-readable fixture result. | Eight examples and negative Unicode, escaped duplicate keys, wrong version, unknown field, size/token/depth overflow, invalid date, interval, hierarchy and reference cases. Confirm diagnostic code and presence of repairable rows. |
| Draft, profile and persistence, `SmartImportHost`, controller, draft store and repository | Extend widget, repository and isolated runtime fixtures. Add deterministic read, checkpoint, restore and Apply interruption injection plus generation switches. | Invalid input leaves the prior draft intact. Distinct imports require replacement approval. Lock, stale profile, restore, changed Sync binding and concurrent Apply block unauthorized writes. Capture SQLite, Sync journal and other side-effect counts before/after, and verify durable receipt replay and Undo/Redo. |
| Windows, runner capture and installer | Extend an isolated `-LiveApp` journey and the Windows installer acceptance harness with two-process activation, Unicode and drop delivery. Capture typed method-channel outcomes and installer registry diffs. | Cold/warm Open with, spaces, Unicode and supported long paths, rejected path forms, unavailable file, picker cancel, repeated and multiple launch, drag/drop, portable EXE, per-user upgrade and uninstall. Disabled builds retain normal activation and do not create a new association. |
| Android, `SmartImportDelivery`, alias and Shared Inbox | Extend authorized isolated emulator runtime with a synthetic content provider serving vendor and generic MIME, invalid/large streams, and URI revocation. Exercise Activity/process recreation and resume. | Custom-MIME Open, generic-MIME Share and picker, cold/warm routing, single pending lease, held grant on lock, delayed callback, duplicate normalized input, unavailable grant, provider timeout, and Stable alias disabled. Sample actual file managers and share apps on-device. |
| Cross-view UI and performance | Reuse `dev screenshot` and the widget harness, add full import fixture scenarios and native input. Collect Profile UI and raster frame times separately, parse/checkpoint timing and peak memory. | Light/dark/custom accent, compact and wide Windows, Android 320 dp and landscape, 150% text, keyboard, Voice Access/TalkBack, agenda, list hierarchy and bulk editing, hidden live context, physically drag/resize/date drop, 50/250 rows and 1 MiB caps. Include normal Calendar and task editor baselines. |
| Release, migration and Sync | Preserve the [Phase 1 cases](#phase-1-deferred-verification-manifest) and [Phase 2 cases](#phase-2-deferred-verification-manifest). Link candidate/package hashes, signer, installer mode and Sync peer details. | Windows/Android schema 29→30, old binary guard/rollback, companion compatibility, backup restore, paired Standard/Private and mixed wire schema 29. Verify enabled Experimental and disabled Stable packages separately. |

Receipt fields should include source, test, dependency/toolchain and
environment fingerprints, app channel, candidate/package hash, fixture
ID, profile isolation proof, platform/provider, action or failure stage,
expected and actual result and any owner-only observation. Do not store
raw file contents, titles, paths or URI values in receipts. Physical
pointer, provider/share interoperability, accessibility, packaged upgrades
and real authorized paired Sync need their own evidence.

## Phase 2 preview design decision

Use a foreground workspace route with an import title, draft status and one
List/Calendar switch. Keep both panes mounted after first use so scroll,
selection, filters, expansion and calendar navigation survive mode changes.
The controller remains the sole owner of draft rows, edits and Undo/Redo.
Windows uses the full workspace and the existing Day, Week and Month
renderers. A wide window can open an Unscheduled side panel. Android uses
the production date grid and an agenda, with explicit time editing and a
full-height scheduling sheet. At narrow widths, actions wrap and the detail
form keeps its Save action visible above the keyboard.

Group proposed rows by project/category and entity ownership. Show inclusion
independently from bulk selection and task completion. Keep the list lazy,
let search and diagnostics reveal hidden children, and put bulk controls
behind selection. Removing or excluding a referenced row presents the
affected relationships and requires the user to choose a resolution.
Draft sequence controls preserve review order. Checklist order is the
persisted manual order.

Calendar components receive typed item origin and a read-only capability.
Existing commitments use muted semantic surfaces and an explicit origin
label. Their data is used for comparison, independently of visibility.
Imported item actions accept draft row identity and revision only. Reuse
the timeline's snapping, scroll and pointer cancellation. Write one draft
command when a gesture finishes. A task dropped on a date or time opens the
session form, where the user supplies a duration if the estimate is absent.
Provide equivalent keyboard and touch actions. Keep due dates separate.

Share form fields and picker components with the live editors. Draft
forms hold only the field values being edited and submit to the draft
command boundary. Keep recover, edit, review, explicit confirmation and
receipt results in the same route. Show issues on demand, review counts
before Apply, and keep error and recovery states actionable. Back or Close
preserves saved draft commands. Confirm destructive discard and hide the
route and any child form while the app is locked. Use standard spacing,
theme roles, focus and semantics across both platforms.

## Phase 2 implementation and adapter handover

This checkpoint adds an internal foreground workspace on top of the Phase 1
engine. The Windows Library and Android Workspace actions offer the fixture
and draft recovery only in a debug build with
`--dart-define=TODORBIT_SMART_IMPORT_PREVIEW=true`. The synthetic Astronomy
course includes a project, parent tasks, lectures, checklists, scheduled and
unscheduled work, overlapping commitments, and an unsupported field for the
review flow. Use a disposable profile, including for fixture Apply. The
engine currently admits up to 250 rows per document.

| Capability | Phase 2 source status |
| --- | --- |
| Shared workspace | List and Calendar observe one `AppController.smartImport`; visited panes retain filters, selection, scroll and date. Draft commands persist with shared Undo/Redo. |
| List | Lazy category/project/task/checklist hierarchy, search and filters, inclusion, selection and bulk edits, dependency-aware remove/exclude, draft sequence, supported task/checklist conversion, row and document issues. Checklist manual order persists. |
| Windows Calendar | Production Day/Week/Month views, draft-only timed moves and resize, date drops, compact agenda fallback. Wide mode offers an on-demand searchable Unscheduled panel and drop-to-schedule. The session form confirms date, time and duration. |
| Android Calendar | Production date grid and touch agenda, date/time editing and full-height Unscheduled sheet. Touch dragging and resizing use explicit editor controls as alternatives. |
| Existing commitments | Read-only comparison of planned tasks, deadlines, events (including expanded recurrence and all-day when available) and sessions. An origin label and muted semantic colors distinguish them. Hiding them leaves conflict review active. |
| Draft forms and safety | Shared title and date controls, separate draft form values, typed draft-only callbacks, stale revisions rejected. App Lock revokes the route and nested dialogs and gates checkpoint publication and Apply. |
| Review and results | Explicit confirmation, counts and warnings, exact duplicate guidance, production receipt and recovery, navigation to imported content. Cleaned receipt display is scoped to the open result, with pending attempts recoverable from disk. |
| Deferred or unsupported | Public parsing and OS delivery, comprehensive automation and platform acceptance, importing all-day and recurring events, whole-import Undo, hierarchy deeper than one subtask level, general persistent task ordering, and changes to existing content. |

### Connect a parsed source

The production UI handoff is
`openSmartImportPreview(BuildContext, {required AppController app, required PrivacyManager privacy, ImportDocument? document})`
in `lib/features/smart_import/smart_import_workspace.dart`. It returns
`Future<ImportCommitReceipt?>`. Use the current foreground workspace context
after unlock and profile initialization. Pass a validated, bounded
`ImportDocument` for a new request, or omit it to reopen the profile draft.
When a different document arrives during a draft, the workspace offers to
keep the saved draft or explicitly discard it and start the incoming one.
A pending or restored attempt is reviewed or reconciled through the same
workspace. A null route result also covers ordinary exit and App Lock.
Recover a pending attempt through the controller and receipt before inferring
an outcome from route closure.

The next phase implements `ImportSourceAdapter<Input>.read(Input)` and owns
validation of the outer format, file access, platform launch delivery and the
foreground/unlocked queue. Present one preview route at a time. Parse to
`ImportDocument` and pass it to the route,
which owns the active-draft decision. The existing controller `open(adapter,
input)` is for direct creation where the caller already owns that decision.
Keep format errors separate from the workspace's row diagnostics. Confirm
with Phase 1's review token and atomic repository transaction. File intake has
no permission to apply. No schema change was introduced in this phase.

### Phase 2 deferred verification manifest

| Future TDAT fixture or check | Expected outcome |
| --- | --- |
| One task, mixed event/session, small and large course, checklist with blank references and duplicate source | Switch List → Calendar → List after editing dates and hierarchy. Preserve view context, current row, undo history and import digest. Inspect collapsed and expanded content, filters, selection, bulk date/status tests, explicit dependent actions, conversion, order, unsupported fields and direct issue navigation. |
| Calendar with recurring/all-day existing events, deadlines, multiple work sessions and overlaps | Exercise Windows Day, Week and Month; drag across times/dates, resize both supported edges, verify snapping, duration, cancellation, scroll navigation, month drop and Undo/Redo. Use the Android agenda and explicit scheduling controls. Toggle existing visibility and confirm warning parity, reject every edit/drag/remove/complete path for existing items and verify an unchanged SQLite snapshot. |
| Estimates, absent estimates, multiple sessions and unscheduled-only tasks | Search and filter, inspect project, drop or schedule with the keyboard and touch form, choose duration explicitly when missing, remove one session and verify unscheduled state only after the final session is removed. Keep deadlines independent. |
| Stale revision, changed overlaps and Sync binding, duplicate confirmation, staged or committed interrupted Apply, damaged draft | Block stale and invalid Apply. Exercise process restart at checkpoint and transaction boundaries, prior-slot recovery, replacement confirmation, App Lock with modal open and during delayed write, and authoritative receipt replay. Verify new rows are created exactly once, with no orphaned records. |
| Wide and narrow Windows, high DPI, Android 320 dp and landscape, light/dark and custom accent, 150% text | Check keyboard focus, screen-reader origin and warning announcements, viewport and keyboard clearance, tap target sizes, system Back and rotation. Check existing items remain legible. Confirm ordinary workspace list, live editor, Calendar gestures and navigation remain compatible. |
| Hundreds of tasks, many checklists, dense existing commitments and repeated pointer updates | Use measured comparable profile traces, including UI/raster frames and range/read/review counts. Verify the lazy visible viewport, bounded date projection and one durable edit per completed gesture. |

Extend TDAT after parser integration with a persistent Smart Import scenario,
disposable profile/fixture setup, deterministic visual journeys, independent
runtime receipts for Windows and Android, injected checkpoint/transaction
interruptions and an import load/performance report. Keep all
[Phase 1 deferred cases](#phase-1-deferred-verification-manifest), including
schema upgrade and rollback, Windows companion, restore, mixed versions and
paired Standard/Private Sync.

## Phase 1 implementation and preview handover

The unreleased foundation is implemented in the isolated development branch.
At the Phase 1 checkpoint, there was no Smart Import route or file entry point. The
original Phase 0 audit below records the planning baseline and future scope.

| Boundary | Implemented contract |
| --- | --- |
| Source adaptation | `ImportSourceAdapter<Input>.read` returns a bounded `ImportDocument` with ordered `ImportRow` values, local IDs and optional inert source metadata. The adapter owns raw byte, nesting, duplicate key and format checks. Internal records are independent of the future public protocol, draft checkpoint version 1, SQLite schema 30 and Sync wire schema 29. See [domain source](../../lib/domain/smart_import/import_document.dart). |
| Draft and editing | After App Lock permits access, obtain the profile-scoped `AppController.smartImport`. Call `recover` or `open` with a typed adapter. Observe `current` and `updates`. Use `edit(revision, ...)` for atomic draft edit groups and `undo`/`redo` for shared, recoverable history. `ImportDraftEdits` accepts keyed data from editors without passing a planner write controller. Change inclusion, fields, parent, order and destination mapping with deliberate commands. Schedule or resize through `schedule` and `reschedule`. Remove the last session to return a task to the unscheduled projection. |
| Read models | `ImportPlan.rows` retains rejected/excluded rows with field and relationship diagnostics. `childrenOf`, `commitments(range)`, `unscheduledTasks`, `creates`, `mappedDestinations` and `skipped` supply layout and summary data. `readExisting(ImportDayRange)` supplies separate existing task, event and session models. Keep their origin in UI callbacks and disallow edits for existing entries. Existing task occurrences are stored occurrences only. Existing recurring events use the regular bounded projector including moved exceptions. |
| Review and apply | `review(revision)` supplies an `ImportConfirmation` with live comparison, warnings and `capturesSync`. Rebind the summary after a stale error. Use `confirm(confirmation)` only from explicit Apply. The repository recomputes the plan and Sync binding fingerprint under the writer transaction and inserts the receipt with all planner and capture rows. The result includes created destination IDs, replay status, and cleanup/refresh status. `refreshCommitted` retries only the ordinary application refresh. |
| Recovery | Two alternating, checksummed profile-local slots keep the prior checkpoint and bounded undo/redo. Stage, flush and rename before a new slot is current. Recover a matching receipt as completed even if no draft cleanup ran. A pending attempt without a receipt always requires `resumeForReview` and a fresh confirmation. A completed app-managed restore rebinds the draft to a new identity. `resumeForReview(recoverPrevious: true)` explicitly recovers a readable slot. `discardDamaged` is an explicit destructive action scoped to unreadable draft files. `discard` clears only the expected draft. |
| Time and ordering | Tasks have civil-day values. Events and sessions are absolute UTC instants from explicit-offset input. Elapsed planned sessions warn and remain planned. Overlap is half-open, with separate warnings for existing all-day commitments. Imported all-day, local wall time, recurrence, reminders, tags, resource activation, attachment lookup, actual work and arbitrary deep hierarchy are unsupported and surfaced. A course maps to the existing project/task/subtask hierarchy. Draft rows preserve proposed order. Only checklist order is persisted as manual order. Existing task sorts determine live task and sibling order. |
| Durable completion | One local receipt is keyed by draft UUID. It retains the attempt digest and created mapping even if records are later changed, moved or deleted. The separately retained original canonical document digest supplies advisory exact-source warnings across draft edits. No public import history, automatic pruning of receipts or whole-import undo. Normal item edit/Trash remains available. |

See the [controller](../../lib/app/smart_import/smart_import_controller.dart),
[draft commands](../../lib/domain/smart_import/import_draft.dart),
[validator](../../lib/domain/smart_import/import_plan.dart),
[store](../../lib/data/smart_import/import_draft_store.dart), and
[repository](../../lib/data/smart_import_repository.dart).
The [synthetic repository journey](../../test/repository_test.dart) shows an
internal course fixture and resource-free event and session inputs. It does
not define the public file format.

### Schema and recovery decision

Schema 30 adds the local `smart_import_receipts` table and a source digest
lookup index. No existing settings, Sync, history, or planner table has both
the right ownership and transactional lifetime. A sidecar can retain the
attempt, but cannot atomically prove that the planner transaction committed.
The receipt holds a draft UUID, plan and original document digests, UTC
commit time and created IDs/kinds. It contains no notes, source files or keys.
Keep receipts while their draft identity can be recovered. Ordinary backups
include committed receipts through full SQLite snapshots, while draft files
stay in profile-private storage outside normal snapshots, Sync and exports.

Schema 29 upgrades additively through the existing before-upgrade backup
and migration gate. Both Standard and Private Sync still send and accept
wire schema 29. Local storage schema compatibility includes 30 for existing
Sync history inspection. Capture tables, payloads, triggers and encryption
remain on the established paths. The matching Windows companion now accepts
storage schema 30 and keeps its existing table queries. Android's Flutter
database opener uses the same migration and schema gate.

An older binary or standalone companion safely rejects newer storage
schemas. Use the matching package to open an upgraded profile. A return to
an older binary requires a separate verified before-upgrade snapshot with its
usual data-loss warning for newer changes. There is no downgrade rewrite.
Full backups made after migration also require software supporting schema
30. No additional mixed-version Sync policy or new user action was required
for the schema-only receipt. Packaged and real paired-device checks remain
release gates.

Normal startup retains a completed restore receipt. The draft generation
uses that receipt and blocks while restore is pending or damaged. A profile
file lock orders restore scheduling and startup replacement with confirmed
imports. Confirm checks the generation under this shared lock and retains
the lock through the SQLite transaction.
Unpaired restored profiles can import after explicit review. A bound
quarantined or suspended Sync profile must reconcile through its normal flow
before importing. Even without a known restore marker, an attempted draft
with no receipt goes to fresh review. A manual database replacement outside
the application can evade the restore-generation check, so a missing receipt
cannot establish whether an old attempt ever committed. No recovery command
automatically retries writes.

### Phase 1 deferred verification manifest

The comprehensive TDAT stage owns the following acceptance cases. Use
disposable profile paths and synthetic files or fake Drive. Separate
mechanical assertions from physical platform and UX evidence. Extend
existing TDAT commands and the fixture/test registry in that stage.

| Area and owner | Acceptance and fixtures for TDAT |
| --- | --- |
| Structural admission and schema | From `import_document.dart` and `import_plan.dart`, exercise invalid/duplicate/missing IDs, explicit null, unknown fields, tags, unsafe URLs, nested/cyclic relationships, long Unicode, invalid dates and offset precision. Use signed-offset, DST fall-back offsets and midnight rollover fixtures. Future format adapter must reject malformed encoding, duplicate decoded keys and excessive raw depth before domain construction. |
| Draft command safety | From `import_draft.dart` and controller, cover hierarchy, inclusion closure, invalid conversion, ordered/done checklist, reorder, resize and unschedule. Verify UI-independent editable snapshot and undo/redo across close, reopen and bulk commands. Verify no planner, Sync, preferences, timers, search, notification, alarms, widget or backup writes before confirmation. |
| Persistence and interruption | Staged writes, out-of-space, write/rename error, checksum/version mismatch, readable alternate slot, damaged explicit discard, unexpected stopped process, data privacy, Windows and Android locks and same-directory replacement. Kill during checkpoint and just before/after SQLite commit. Test simultaneous confirmation across connections and intentional repeat from a new draft. Check exact destination IDs and no second refresh/write on receipt replay. |
| Migration and native compatibility | Authentic 29 snapshot fixtures on both platforms, crash during upgrade and continued integrity of backup/restore, older app refusal, updated Windows companion and native writer, Android restore/upgrade plus signed 16 KiB path. Review installed and portable identity/rollback. Confirm unchanged portable definitions and remote record payloads. |
| Transaction and Sync | Preserve before-state on errors at every creation/receipt boundary. Compare journal group completeness, two-writer stale plan checks, linked row FK validity and no altered live destination. Simulate first pairing while reviewing, rebind while reviewing, locked Private key, restore quarantine, and off/on capture. Test Standard and Private 29↔30 transfer including pending ciphertext, compatible recovery, restore before and after receipt, >512 operation groups across interrupted envelopes and later changes/deletes. |
| Calendar | Use scoped date windows with long spans, date-only planned/due markers, fixed event recurrence with cancelled/moved exception, all-day comparison, touching intervals and overnight slots. Edit overlap context mid-review. A recurring exception title change must update duplicate evidence. Compare desktop Day/Week/Month and Android agenda coverage once those surfaces exist. |
| Scale and runtime | Exercise 50/250 domain rows, 1 MiB payload and candidate limit boundaries. Measure parse/validation, checkpoint memory and latency, SQLite writer lock time, recurring exception query, overlap density, sync groups/framing, and list/calendar projection. Compare source and harness fingerprints. These limits are provisional. The recurring override SQL can still scan stored exceptions for moved intervals, though result materialization is capped. |
| Owner and release evidence | Real Windows and Android recovery, file manager/Explorer and picker lifecycle when integration exists, physical input, accessibility, and separately authorized two-device Sync. Exact-source release gates, signatures, hashes, Windows widget compatibility and owner acceptance remain required. |

Phase 2 can bind both preview modes to this controller and its existing versus
proposed read models. Reuse the shared task and checklist rows, editor fields
and Calendar gesture geometry. Keep the editors on `ImportDraftEdits`.
Windows time-grid and Android agenda need their own command adapters.
Retain the unresolved UX checkpoints for Android gesture parity, selection
clarity and accidental live actions. Imported all-day events and permanently
ordered task siblings need separate supported-model decisions before those
features are offered. Phase 2 needs separate owner authorization.

## Executive summary

Smart Import is feasible as an offline, create-only workflow. A file adapter produces an import draft. List and Calendar edit the same draft, while Calendar overlays read-only existing commitments. A single explicit confirmation sends the reviewed draft to `LifeRepository` for one SQLite transaction. Normal application refresh and Sync follow the commit.

The current task model supports a course as a project, with sections as tasks and lectures as subtasks. Checklists can track finer steps. It supports one level of subtasks and has no persistent custom sibling order on task links. Both are visible constraints for the first release. Android has its own agenda and needs its own interaction work. Reusing Windows Calendar alone will leave Android incomplete.

The first engineering package should settle durable retry behavior, all-day and recurrence semantics, and the draft-only write boundary. The recommended retry receipt needs a forward SQLite migration unless a suitable transactional marker is established. Even a local-only table can affect Sync version negotiation today. Treat that compatibility issue as a design gate, with fresh verification before any candidate. Release scope and remaining decisions are in [Decision register](#decision-register).

## Repository and evidence

| Item | Observed state and consequence |
| --- | --- |
| Source checkout | `D:/AI_Projects/life_manager` was on `codex/todorbit-engineering-protocol` at `9517ce6cd56732dcdb3fdbda3316b300208a5e62`. Initial tracked status was clean. Three untracked files belonged to other work: `docs/STORAGE_CLEANUP_2026_11_04.md`, `docs/STORAGE_MAINTENANCE.md` and `docs/TODORBIT_MODULAR_ARCHITECTURE_AUDIT.md`. The last provided orientation only. Source on the selected commit controls this report. |
| Planning checkout | `C:/Users/User/.codex/worktrees/smart-import-phase-zero/life_manager`, branch `codex/smart-import-phase-zero`, created clean at `4b5e36065eb3dc29b11e0aa47d04e71c58f98cd6`, tree `88bcaa47fb2284c2291ea8cb4735f48a075a9e5f`. The report and ledger pointers are local worktree edits. |
| Development baseline | Fresh remote inspection identified `feature/todorbit-beta27-refinement` as the current Experimental branch despite its name. `4b5e360` merges [PR #24](https://github.com/2HIK4/Todorbit/pull/24). Its [exact-head Lightweight CI](https://github.com/2HIK4/Todorbit/actions/runs/46286579534) passed docs, fast cross-platform checks, desktop analyzers/self-test and aggregate gate. Android validation was skipped. [CodeQL](https://github.com/2HIK4/Todorbit/actions/runs/46286579356) succeeded for its selected scope. [Signed verification-only run](https://github.com/2HIK4/Todorbit/actions/runs/46272052758) is for ancestor `9fc8870`. These receipts identify a suitable planning base, with distinct coverage from the exact packaged release. |
| Distribution | GitHub lists [Beta 30](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.30) as the newest published Experimental release at inspection. It was public on 28 November Amman time, with 11 assets and exact source `253f4ed560018bfbb9acc9f1e110c823c77041d1`, build `1.0.19-beta.30+53`, schema 29 and Sync protocol 2. The [release receipt](../TODORBIT_BETA_30_CANDIDATE.md) owns exact package evidence. The public repository is `2HIK4/Todorbit`, default branch `main` (remote `f9ef57542fe6ce928e7bd7bbbce2a771e8f0dca4`). The GitHub latest-Stable endpoint returned 404 and the listed releases contained no published non-prerelease. Local `main` at `a6d36dc` is neither the fresh remote head nor the development base. Resume by rechecking GitHub refs and release metadata. |
| Concurrency | Other worktrees include Android signing/readiness, Android Shared Inbox, Calendar, Smart Reschedule, architecture refactors and old release checkouts. Some old temporary worktrees are prunable. The Shared Inbox and Smart Reschedule feature commits (`3b98678`, `5a0e836`) are ancestors of the selected head. Open PRs #2 and #3 target older branches and create no observed Smart Import dependency. Branch/worktree presence alone gives no activity status. TDAT observed a competing Dart process. Leave those checkouts and processes alone. Before implementation, compare the updated Experimental head against this base and reconcile overlapping native ingress, calendar or schema changes through reviewed PRs. |

The instruction chain included the home `.codex/AGENTS.md`, both relevant root revisions, sole tracked path instruction `AGENTS.md`, `GEMINI.md` and `CLAUDE.md` redirects, [engineering protocol](../TODORBIT_ENGINEERING_PROTOCOL.md), [architecture map](../ARCHITECTURE_MAP.md), [architecture](../ARCHITECTURE.md), [developer workflow](../CODEX_WORKFLOW.md), [design system](../UI_DESIGN_SYSTEM.md), [Design](../DESIGN.md), [Theming](../THEMING.md), [Android](../ANDROID.md), [interactive calendar](../INTERACTIVE_CALENDAR.md), [TDAT](../DEVELOPER_AUTOMATION_TOOLKIT.md) and [traceability](../TDAT_REQUIREMENTS_TRACEABILITY.md), [Testing](../TESTING.md), [test ledger](../TEST_RUN_LEDGER.md), [deferred verification](../DEFERRED_VERIFICATION.md), [security](../../SECURITY.md), [privacy](../PRIVACY.md), [Drive Sync](../GOOGLE_DRIVE_SYNC.md), [Release](../RELEASE.md) and [Android release](../ANDROID_RELEASE.md). Applied repository Engineering Quality, Ultimate UI/UX and Regression skills and their relevant persistence, platform, performance and UX references. Global Feature Planning and Security Review supplemented the canonical project skills. No separate global Todorbit skill was found in the available skill catalog.

Source inspection used TDAT context packs for `tasks`, `calendar`, `mobile`, `database` and `sync`. Shared Inbox has no individual context key at this revision. The targeted source links below fill that gap. The TDAT doctor observed the expected missing package configuration in this fresh worktree, disabled Windows Developer Mode, low free RAM and a competing Dart process. This phase needed no toolchain repair, builds, app launch, or comprehensive tests.

## Existing capability matrix

| Capability | Classification | Evidence, gap and integration |
| --- | --- | --- |
| Basic tasks | Already supported and reusable | `LifeTask`/`TaskDraft` carry title, notes, six statuses, priority 0–3, planned day (`scheduledDate`), deadline, duration estimate, optional remaining work, scheduling lock and category/project. `addTask` writes a UTC completion timestamp when created as explicitly completed. An imported status does not imply a historical completion time or actual work. Use real Gregorian validation ahead of the repository's date-shape check. [Models](../../lib/domain/models.dart) · [LifeRepository](../../lib/data/life_repository.dart) |
| Hierarchy and conversion | Requires substantial extension | `task_parent_links` gives each child one parent and no position. `addSubtask` rejects parents that are subtasks and checks open state and exact parent revision. `addTaskWithComposition` can create children and plain checklist text, but its separate path is insufficient as a general nested graph API. Use a depth-one draft rule and enforce it in the create graph. For an explicitly completed parent with children, create the structure before recording completion with normal CAS and completion bookkeeping. Arbitrary nesting needs a future end-to-end change across repository, Sync validation, projections, native and both shells. [Composition repository](../../lib/data/task_composition_repository.dart) · [Schema](../../lib/data/app_database.dart) |
| Checklists, positions and progress | Supported with minor extension | `TaskChecklistGroup` and `TaskChecklistItem` have titled groups, positions and independent done state. Existing creation helpers favor text, so batch creation needs checked items and ordered groups/items through the same persistence owner. Task tree ordering is a draft affordance, checklist ordering persists. `LifeRepository.tasks` has a normal priority/planned/creation sort and `TaskSequence` is a distinct ordering feature with positions. If preserving persistent lecture order is required, evaluate an explicit sequence option under owner approval. [Checklist models](../../lib/domain/task_composition.dart) · [Composition](../../lib/data/task_composition_repository.dart) · [Task list projection](../../lib/domain/task_list_projection.dart) |
| Dependencies | Supported with minor extension | `TaskDependency` and `setPrerequisites` model prerequisites, used by Smart Reschedule. The importer needs full-graph cycle checks and inserts only among newly created tasks. Reuse/refactor the link writer under the transaction and check cycle direction with two-node, longer-cycle and valid-diamond tests. Dependencies neither reorder tasks nor schedule work on import. [LifeRepository](../../lib/data/life_repository.dart) · [Scheduling engine](../../lib/domain/scheduling_engine.dart) |
| Categories and projects | Supported with minor extension | Existing entities and UUID writes can create new containers. A project belongs to one category and assignments must match. Allow explicit user mapping to an existing category/project, with a live in-transaction check and no edits to the mapped record. An active name match is advisory, never an implicit binding. [LifeRepository](../../lib/data/life_repository.dart) |
| Tags, independent task start, source links, provenance | Unsupported or blocked in V1 | There is no first-class tag or independent task start field in the inspected planner model. There are URL, managed and local-file `TaskResource` variants and event detail types, but activating imported resources would expand the trust boundary. V1 permits inert source metadata only. Durable source-to-row provenance, active URLs, file paths, attachments and arbitrary event details are out of scope. [Task resources](../../lib/domain/task_resources.dart) · [Resource persistence](../../lib/data/task_resource_repository.dart) · [Models](../../lib/domain/models.dart) |
| Fixed events | Supported with minor extension for timed events. Further investigation for all-day | `EventDraft` and `addEvent` support independent intervals, notes, location, and category/project. Existing app has all-day, palette overrides, recurrence, exception and reminder fields. All-day interpretation uses local midnight with UTC storage and requires an explicit cross-zone ship decision. V1 proposal supports timed events and conditionally all-day events after that gate. Effective color comes from existing theme/assignment logic. [Event repository](../../lib/data/event_repository.dart) · [Event editor](../../lib/features/calendar/event_editor.dart) |
| Scheduled sessions and actual time | Supported with minor extension | `SessionDraft`/`WorkSession`/`addSession` support timed work linked to a task. Import planned `upcoming` sessions only. Keep task estimates, planned day, deadlines, session times and timer outcomes independent. Disallow sessions on intentionally completed/cancelled imported tasks for V1, even if low-level creation can accept them. Existing time tracking remains a separate owner. [LifeRepository](../../lib/data/life_repository.dart) · [Time repository](../../lib/data/time_repository.dart) |
| Recurrence, reminders and alarms | Already supported in live application. Unsupported in package V1 | Task series, completion/progressive rules, fixed-event series/exceptions, notification rules and device alarms exist. Project existing recurring commitments via a read-only range. Reject imported recurrence and alarm/reminder rules explicitly, with typed diagnostics and a safe way to edit source or exclude the affected proposal. Include valid-but-unsupported and malformed cases. This avoids silently translating recurrence across time zones or registering notifications from file content. Normal post-commit app rules still apply. [Recurrence](../../lib/domain/recurrence.dart) · [Event repository](../../lib/data/event_repository.dart) · [Alarm repository](../../lib/data/alarm_repository.dart) · [Notifications](../../lib/data/notification_repository.dart) |
| Atomic batch writes and recovery | Supported with minor extension for transaction reuse. New implementation for draft and retry receipt | Schema 29, Drift/SQLite, WAL, FULL synchronous, foreign keys, UTC revisions and UUIDs are present. `MigrationGate` controls startup and pre-upgrade protection. `instantiateTemplate`, `addTaskWithComposition` and `applySchedulingPreview` provide transactional patterns. Some create methods re-query whole collections to return one record. Share narrow write/return helpers and avoid repeating those reads per imported entity. [Database](../../lib/data/app_database.dart) · [Migration gate](../../lib/data/migration_gate.dart) · [Template repository](../../lib/data/template_repository.dart) · [LifeRepository](../../lib/data/life_repository.dart) |
| Restore, trash and undo | Already supported and reusable as references | `BackupService` uses checked local SQLite snapshots and startup restore with Before Restore protection. Trash, archive, restore and purge follow repository policies and Sync tombstones. Scheduling history and calendar undo restore targeted reviewed changes. `SettingsHistory` is a separate settings mechanism. None provides whole-import rollback. Follow the draft journal and post-commit recovery policy below. [Backup service](../../lib/data/backup_service.dart) · [Trash](../../lib/data/trash_repository.dart) · [Calendar interaction](../../lib/features/calendar/calendar_interaction_controller.dart) |
| Sync and derived consumers | Already supported and reusable, with integration verification | `AppDatabase.transaction` groups captured mutations. `AppController.refreshAfterLocalChange` calls the usual Sync callback and reloads state. Tasks, Calendar, search, reports, notifications and widgets already consume live data or projections. Refresh code and lifecycle can itself materialize recurrence, so preview has to use a separate read path. Keep backup, device alarm and Sync channels on their existing paths. [AppController](../../lib/app/app_controller.dart) · [Live refresh snapshot](../../lib/app/app_refresh_snapshot.dart) · [Startup/lifecycle](../../lib/main.dart) · [Android surfaces](../../lib/platform/android/android_surfaces.dart) · [Sync runtime](../../lib/app/sync_runtime.dart) |
| Existing transfer routes | Already supported and reusable at the edges | `SettingsTransfer` and theme JSON offer version checks, size checks and preview conventions. SQLite backup/restore also handles legacy-profile import, export and Drive snapshot recovery, whose cloud codec is separate from incremental Sync. `template_repository.dart` clones internal templates. Android Shared Inbox receives files for later resource attachment. The Windows picker and Android SAF are reusable. Search of these owners and package entry points found no registered `.todorbit` planner format, general structured planner import, iCalendar route or matching public codec. The `todorbit:` Android scheme is a widget/deep-link route. [Settings transfer](../../lib/features/settings/settings_transfer.dart) · [Drive backup](../../lib/data/cloud/cloud_backup_service.dart) · [Shared Inbox](../../lib/data/shared_inbox_store.dart) · [Android manifest](../../android/app/src/main/AndroidManifest.xml) |
| List, Calendar and editor adaptation | Requires substantial extension | Shared task rows, checklist rows, forms and desktop calendar primitives are reusable. The live shells, data projections, calendar commands, undo and save flows currently depend on `AppController`. Use explicit read/command boundaries. Android needs a native-feeling agenda interaction and equivalent rescheduling controls. See [Preview design](#preview-design). |
| Format, draft lifecycle, ingress routing and TDAT Smart Import suites | Requires new implementation | Use existing layer ownership and TDAT instead of separate app state, sync paths or runners. Windows association and Android MIME/provider coverage require packaged tests. See [Protocol](#proposed-todorbit-protocol), [Platform ingress](#platform-ingress) and [TDAT](#tdat-verification-plan). |

## Recommended architecture

```mermaid
flowchart LR
    A[Picker or OS activation] --> B[Bounded file adapter]
    B --> C[Import document]
    C --> D[Validate and normalize]
    D --> E[Profile-local draft]
    E <--> F[List and Calendar editors]
    G[Read-only planner projection] --> F
    E --> H[Final reviewed plan]
    G --> H
    H --> I[Confirm and revalidate under SQLite writer lock]
    I --> J[LifeRepository creates rows and receipt in one transaction]
    J --> K[Normal application refresh and Sync capture]
```

| Proposed owner | Responsibility and dependency direction |
| --- | --- |
| `lib/domain/smart_import/` | Portable-independent model and draft commands, diagnostics, normalization, graph/reference checks, selection, plan and result types. Reuse domain invariants where they can be shared. Pure Dart. No Flutter, provider, file picker, SQL or cloud dependency. |
| `lib/data/smart_import/` | One `.todorbit` adapter and bounded decoder initially. Converts wire representation to domain values and retains typed source locations. Profile draft store implements recovery. Future adapters return the same document and diagnostics. Add the seam where bytes enter and keep source selection in the app. |
| `lib/app/smart_import/` | Lifecycle and active draft controller, one state owner for both modes, versioned edits, selection and editor navigation, explicit confirmation, read-only comparison requests and post-commit refresh through `AppController`. Expose narrowly selected state and typed commands. |
| `lib/data/smart_import_repository.dart` as an owned `LifeRepository` part | Read comparison snapshots, preflight commit constraints, bind and verify idempotency, reuse canonical create helpers under the outer transaction and return confirmed counts and created destinations. Store no drafts in live planner tables and grant no general write access to preview. |
| `lib/features/smart_import/` | Route, List composition, preview state, diagnostics, summary, result, recovery and platform feedback. Use feature-owned widgets and existing shared controls. Adapt existing task forms and calendar components at their input/callback boundaries. |
| `lib/platform/` and existing Windows/Kotlin owners | File chooser, drag/open/share activation and bounded staging. Pass only import candidates into the coordinator. No parsing callbacks, file launches or live writes from native ingress. |

`ImportDocument` has protocol-independent entities, source-local keys, relationships and optional inert source metadata. Keep source spelling and JSON pointer for diagnostics. Normalization creates typed dates, durations, references and proposed values, preserving meaningful missing values. A structural error that prevents identifying records stays at the file stage. Recoverable semantic errors keep identifiable entries in review with a repair/exclusion path. Graph validation precedes array ordering or editing and runs again for the selected closure. Check entity kinds, duplicate decoded keys/IDs, self-edges, cycles, one parent, parent active state, category ownership, checklist ownership and session targets. A diagnostic contains a stable code, severity, source pointer or draft ID, message and suggested action. A warning never makes an edit or drop on the user's behalf.

Keep a source adapter registry only when a second adapter needs it. Draft records use an import-local namespace distinct from live IDs. `ImportPlan` is an immutable projection of the elected rows, dependency closure, destination mappings, expected relevant live state and create counts. Release 1 produces creates and explicit read-only assignment links to existing containers. There is no portable live UUID input, reimport match, merge, overwrite, deletion or background apply. Candidate duplicate detection uses normalized content per kind, local reference identity and optional stable source IDs inside the draft. A consistent active live snapshot can offer matches on task title/target, event title and interval, or session target and interval. Use normalized text for comparison only. Show suspected duplicates with the option to review or deselect. Exact attempt retries and intentionally importing another copy are distinct operations.

### Draft state and recovery

```mermaid
stateDiagram-v2
    [*] --> Review: Validate and checkpoint candidate
    Review --> Review: Edit or refresh comparison
    Review --> Confirm: Freeze reviewed revision
    Confirm --> Review: Stale or rolled back
    Confirm --> Reconcile: Interrupted or outcome uncertain
    Reconcile --> Review: Proven uncommitted and same profile epoch
    Reconcile --> Result: Matching committed receipt
    Confirm --> Result: Transaction committed
    Review --> [*]: Explicit discard
    Result --> [*]: Clear draft after durable receipt
```

One active draft per resolved `ProfilePaths.activeDirectory` is sufficient initially. Model the draft with a generated identity, draft-format version independent of package version, local profile/database generation binding, source name/metadata and digest, graph, included set, explicit mappings, draft revision, last checkpoint and optional observed attempt state. Store the durable normalized graph and bounded command history. Item selections for bulk editing, filters, zoom and scroll are presentation state. Inclusion and proposed edits are durable. Use reversible commands with grouped before/after changes, one undo entry per bulk edit, conversion or finished drag. Cap undo by bytes and count, clear redo when a new command branches, and preserve the current checkpoint if older history is trimmed. Editor Apply to draft runs one command. Cancel discards unaccepted field edits, with a discard prompt for materially changed editor values.

Keep drafts in a profile-private `smart_import/` directory outside SQLite, Sync, settings export, normal snapshots, logs and widget data. Reuse the established staged/flush/rename pattern of `SharedInboxStore` after validating atomic replace on Windows and Android. Use same-directory staging and a validated previous checkpoint or verified platform replace where required. Serialize writes per draft and apply an inter-process lock or single-writer guard across native delivery and the application. The UI can distinguish saved, saving and failed. Only a completed durable write earns “Saved”. Commit and recoverable exit must flush first. On app restart, show Resume or Discard. Never reopen a sender URI or network source to recover. Permit comparison refresh, safe read-only recovery for version mismatches, and a redacted error on damaged checkpoints. Preserve the known-good copy and offer explicit discard. Never reset unrelated data. Discard or confirmed successful application removes private checkpoints and staging. Clean abandoned staging with bounded age/quota and root containment, with an explicit policy for recoverable active drafts. Prefer one staged external candidate while a draft is active. Ask to keep/resume the current draft or discard it before opening the candidate. Keep Android staged inputs short-lived and outside Shared Inbox unless the user explicitly stores a resource there.

Draft reads and edits do not change live task, event, session, preference, resource, reminder, alarm, timer, search or widget state. Use `AppDatabase.readSyncSnapshot` and read-only queries for assignment and planner context. Never call `ensureRecurringMonth`, live Calendar preference setters, live completion/status methods or `AppController.refresh` from a preview action. Existing background refresh/Sync may still change the planner during review. Use revision/range selectors and an advisory “Planner changed” update. Invalidate a confirmed plan if its referenced destinations, event/time semantics or relevant collision/duplicate summary changed. Ignore irrelevant live changes. Revalidate any unmaterialized recurring task projection before presenting it as existing, and label the UI scope when using stored occurrences only.

### Atomic apply, Sync and recovery

1. Flush the selected immutable draft revision, an attempt token and canonical plan digest to private storage before enabling a write. Disable reentry and freeze the plan. Show counts for each selected entity, any excluded items, new containers, existing mapped containers, conflict warnings and normal Sync behavior.
2. Enter one `AppDatabase.transaction` through the import repository. Take the writer lock before rechecking under all capture states. The current capture-context lock write can be a no-op with capture disabled. Prove the lock/snapshot behavior with a second SQLite writer and fail safely on stale snapshot or busy errors. Check restore/profile binding, assignment identity and revisions or relevant field fingerprints, selected rules, duplicate/conflict summary and attempt token. A mismatch must roll back and require review of the refreshed plan.
3. Create UUID-backed categories/projects and task records in graph order, then parent links, ordered checklist groups/items, prerequisites, fixed events and sessions. Keep completed/cancelled parent handling on approved invariant-preserving paths. Validate at the repository boundary independently of the UI. Keep task CAS on any subsequent update within the transaction and timestamps in UTC. Use bounded inserts and avoid loading the entire planner for each new ID. There are no filesystem attachments or external writes inside the commit.
4. Insert a unique local attempt receipt in the same transaction. The receipt should record the plan digest, terminal counts and minimal created destination references needed for the result. A repeated token with the same digest returns the existing result. A different digest with that token fails closed. A crash between commit and result or draft clearance reads the receipt after restart. A matching receipt means committed even if refresh, UI or cleanup failed. If the outcome is unknowable, keep the draft read-only while reconciliation is pending. After explicit full restore/profile replacement, invalidate a pending attempt and re-review. Never infer that a missing receipt after restore makes replay safe.
5. After the commit, call `AppController.refreshAfterLocalChange` once for the batch. The existing fresh snapshot updates search, Calendar, lists and reports. Sync schedules from the normal callback. Android surface and alarm coordinators observe the refreshed controller. Windows continues native database-driven updates. Notifications or alarms driven by already enabled user/system rules can occur after confirm. Import file content does not enable any of those rules. A refresh or Sync error is reported as “Imported, refresh pending” or normal Sync status after reconciling the receipt. Recovery reloads the committed result and refreshes the app.

The recommended receipt is an additive non-portable table, excluded from capture and logical settings/draft transfer. Whole SQLite snapshots include it. Document that behavior and limit retention to safe retry recovery. No user-facing import history is planned. Consider a no-schema design only if it provides equally durable identification after process death, edits, deletion and restore. A sidecar update after SQLite commit or checking whether the first created item still exists is insufficient. A new table changes the SQLite schema and the current Sync codec uses that version in outgoing envelopes. Phase 1 must prove compatibility via an explicitly reviewed storage/wire version treatment, or use the existing mixed-version upgrade policy with an owner-approved coordinated rollout. Verify migration startup, rollback artifact behavior, both native readers, backup integrity and mixed clients. Never declare a local schema change Sync-neutral.

With capture enabled, SQLite marks the group complete within the same transaction, journal rows roll back with planner rows and normal Sync modes use the same integration path. Transport sends up to 512 operations per envelope and applies a 24 MiB plaintext bound. A group can span envelopes. Inbound staging marks it complete only when the full sequence range is known, then materializes eligible groups. Confirm this across interrupted transfer, segmentation, dependency ordering, stale destination metadata and subsequent normal edits. Capture-disabled, offline, locked Private Sync, restore-quarantined and active Standard/Private profiles need explicit tests. Respect existing reconciliation when a bound profile cannot capture. Join/re-enable after an offline import must follow normal migration and Sync policy, including its existing reconciliation safeguards. [Sync schema](../../lib/data/sync_schema.dart) · [Outgoing](../../lib/data/sync_exchange_repository.dart) · [Codec](../../lib/data/cloud/sync_batch_codec.dart) · [Incoming](../../lib/data/sync_incoming_repository.dart) · [Apply](../../lib/data/sync_apply_repository.dart)

V1 supports Undo and Redo before confirmation. After commit, provide created destinations and normal non-destructive review/edit/Trash actions. Whole-import Undo could remove items now edited, completed, scheduled, synced, referenced, or moved by the user. Even an unchanged local revision does not prove absence of remote or inbound links. A possible later feature is a reviewed compensating plan using exact revisions, full inbound-reference and work/recurrence checks, explicit selections, Sync conflicts/tombstones and separate authorization. Do not automate baseline restoration to undo an import. Full backup restore remains an independent, user-reviewed recovery journey.

## Preview design

### List component reuse

| Existing component | Reuse and required change |
| --- | --- |
| `AppTaskRow`, `TaskProgress`, `TaskDateLabel`, `TaskListGroup` and shared task-list presentation | Reuse task-row rhythm, date labels, density, completion and progress presentation. Provide a read-only task-shaped projection and draft callbacks. Keep “Include in import” distinct from the task's completion checkbox and from bulk-edit selection. Omit timer, history and live actions. |
| `Workspace` and `MobileWorkspace` task projections | Reuse sort/filter conventions and pure predicates from `task_list_projection.dart` where they fit. Do not mount either live workspace under a provider override. Use a virtualized mixed list with visible tree paths, persistent expansion, accessible reorder actions and distinct event/session rows composed from existing date/list primitives. |
| `TaskCompositionSection`, `ChecklistItemRow` and `CompositionText` | Reuse the presentational checklist row and text. `TaskCompositionSection` reads live state and issues immediate writes. Extract only useful form and hierarchy pieces with explicit inputs and callbacks. Preserve draft groups, done state and order through save/undo. |
| `TaskDetailsView` and live contextual actions | Display editable draft fields through shared field groups. Omit live-only details and effects such as resources, timers, recurrence editing and actions in Trash. Existing context actions are references for labeling and focus. Comparisons open a read-only preview. |
| Selection and drag/reorder | New interaction assembly. Drag in source order mode, with Move up/down and Change parent controls that work with keyboard and touch. Show when drag reorders the draft only. Excluding a parent or removing a dependency target shows the affected subtree and sessions and requires an explicit resolution. |

[Shared row](../../lib/features/shared/app_task_row.dart) · [Task editor](../../lib/features/workspace/task_editor.dart) · [Composition](../../lib/features/workspace/task_composition_section.dart) · [Desktop workspace](../../lib/features/workspace/workspace.dart) · [Mobile workspace](../../lib/features/mobile/mobile_workspace.dart).

Allow add/remove, select/deselect, expand/collapse, search across titles/notes, filter by type/status/diagnostic and bulk-edit supported intersecting fields. A filtered bulk action states its scope and count. Keep editable fields that cannot be changed in the current selection visible in individual editors. Linked task actions distinguish exclusion from removal. An excluded task's checklist and sessions cannot be applied. An included child or dependent cannot silently lose its reference. Show “include prerequisite”, “remove reference”, “move to root” or “exclude affected items” as applicable. Draft-to-checklist conversion can preserve title, done state and sibling position. Show notes, scheduling, dependencies, child structure or metadata that would be lost and require explicit resolution. Checklist-to-subtask conversion requires a valid root parent and maps done to explicit completion. Each conversion is one draft undo step.

### Calendar component reuse

| Surface or interaction | Reuse and required change |
| --- | --- |
| Windows `CalendarDayView`/`CalendarWeekView`, `TimelineGrid`, layout engine and zoom controller | Reuse time-grid rendering, slots, zoom, scroll, gesture coordinates, overlap lanes, crossing midnight, time snapping and autoscroll. Bind a preview projection and guarded callbacks. Introduce a typed origin/intent plus immutable eligibility carried through `CalendarItem.copyWithTime`, hit testing, drag targets, resize handles, menus and keyboard paths. Day/week support draft add/move/resize, keyboard access to the same commands and accessible literal time inputs. |
| Windows `CalendarMonthView` and calendar shell | Keep native calendar date navigation, month cells, capacity and overflow/day details. Date drag moves the draft date or whole interval under reviewed rules. Resizing is available in day/week or the editor. The current shell has private projection, live preference writes, prefetch and save callbacks. Extract the smallest reusable view boundary with explicit data/actions, preserving live callers and their undo behavior. Store preview dates/mode/zoom locally. |
| `CalendarInteractionController` and `calendar_contracts.dart` | Reuse gesture states, snap/autoscroll and mode utilities where applicable. The live undo path depends on `AppController` and uses live revisions. Keep gesture geometry separate from mutation application. A finished draft gesture issues one draft command. Existing entries never get an edit command or a drag handle. |
| Android `MobileCalendar` | Production mounts a separate day/week/month selector and touch agenda. Share origin, selection, interval and comparison projection with Windows. Reuse agenda navigation, date following, accessible rows and shared editors. Add long-press move/date drop and touch-friendly range controls to supported placements, plus explicit Move, Schedule and Edit duration actions. For an agenda without a proportional time axis, resize by start/end/duration controls, with interactive touch resizing where a timed lane exists. Owner acceptance should confirm that interaction parity is sufficient. |
| Recurrence, all-day and date-only | Expand existing fixed-event occurrences through read-only scoped queries. Task recurrence is materialized by live app paths today. Use persisted occurrences plus a bounded, proven pure projection for future windows as needed. Existing dates use muted badges and a readable legend. Draft task Planned day and Due are separate date markers. Only intervals become scheduled blocks. |
| Overlaps | `CalendarLayoutEngine` computes visual placements and overlap counts for timed entries. Share its strict half-open interval convention, and share or extract the interval predicate for semantic warnings. Calendar visibility toggles do not change confirmation warnings. All-day commitments use date spans with a bounded, separately named warning. |

[Calendar shell](../../lib/features/calendar/calendar_view.dart) · [Model](../../lib/features/calendar/calendar_models.dart) · [Layout](../../lib/features/calendar/calendar_layout_engine.dart) · [Timeline](../../lib/features/calendar/timeline_grid.dart) · [Android agenda](../../lib/features/mobile/mobile_calendar.dart) · [Planning calendar](../INTERACTIVE_CALENDAR.md).

Existing entries use a muted theme surface with accessible contrast, a lock or “Existing” marker and a read-only detail action. Imported items retain category/project tint and use an “Imported” badge or established distinct border and semantics. Diagnostics and conflicts also get text and a non-color indicator. Disable existing-entry commands at pointer, keyboard, accessibility and command layers. Keep context visibility as a preview preference, with label such as “Show existing commitments”. Compare included draft intervals against existing commitments and each other using `[start, end)`. Adjacent intervals, due dates and planned-day markers do not produce timed conflicts. Expand recurring existing events with exceptions over the visible window and check every imported interval's relevant window at Apply, including overnight and all-day boundaries. If a safe analysis range is exceeded, require narrower input or a clearly reviewed bounded plan. Ordinary overlaps warn. Structural errors, unsupported or invalid dates and dangling links block.

The Unscheduled panel lists included tasks without a planned work session, including tasks with deadlines and planned days. Show those dates plainly and distinguish closed tasks with scheduling unavailable. Drag a task onto an exact timed slot to propose a session, with start/end visible before acceptance where the duration is ambiguous. Allow deliberate adoption of an existing estimate or explicit duration. Month/date-only drops open time selection. Windows also offers Enter/menu scheduling, Android a date/time and duration editor. Removing the last session returns the task to Unscheduled without changing the planned day or deadline. An explicit “Move planned day” command changes a date marker. An explicit “Schedule work” command creates an interval.

### Editor reuse

| Editor | Scope of reusable pieces and boundary |
| --- | --- |
| `TaskEditor` | Share task fields, date controls, responsive shells and validation rules. Its edit path includes immediate composition/resource/status effects and live catalog reads. Inject read-only options and explicit form submit, or extract small shared field groups while live wrapper preserves its behavior. Draft category/project setup issues draft commands. |
| `EventEditor` | Reuse title, notes, location, date/time fields, local interval calculation and shared dialogs. It performs live create/update/delete/series and reminder/alarm actions including direct repository reads. Provide an explicit draft editor callback or extracted pure form. Close through route/sheet callbacks with the saved draft revision. |
| `SessionEditor` | Reuse date/time and duration form plus shared time-picker behavior. Draft task picker receives eligible draft tasks only. Color and labels may read existing customization. Omit live start, completion, actual time, timer and outcome operations in draft mode. |

[Task form](../../lib/features/workspace/task_editor.dart) · [Event form](../../lib/features/calendar/event_editor.dart) · [Session form](../../lib/features/calendar/session_editor.dart).

### Screen structures

| State | Windows | Android |
| --- | --- | --- |
| Entry and pickup | New task action menu and workspace action “Import file…”. OS association and drop supply the same route. Label the drop target and show the accepted extension. | New task/create menu or workspace overflow. System picker plus OS Open/Share where supported. Existing Shared Inbox can offer “Review as import” for a recognized file. |
| Loading and validation | Workspace progress with file name, Cancel, and actionable error summary for file-level failures. Keep the prior draft safe if new validation fails. | Full-screen loading with Back/cancel and short permission/error guidance. Resume after process recreation when staging completed. |
| List review | Heading and List/Calendar selector. Filter/search and selected count above expandable rows. Optional side editor and diagnostics drawer, footer summary and Apply. Adapt pane to single-column navigation at existing breakpoints. | Same draft and counts with compact list, persistent mode selector, contextual selection toolbar and a full-screen editor. Back saves an already-applied draft command and prompts on changed editor fields. |
| Calendar review | Familiar Day/Week/Month controls, contextual muted commitments, conflict indicator and dockable Unscheduled panel. Editor and summary retain focus across mode change. | Production agenda with corresponding date modes and a scrollable Unscheduled sheet/route. Touch actions provide explicit reschedule and duration editing. Avoid competing horizontal gestures with the date picker and modal sheet. |
| Diagnostics and Apply | Click a diagnostic to focus its field/row. Block Apply on errors. Show selected/skipped counts, target mapping, duplicates and overlaps, then explicit confirmation. | Same details in a scrollable full-screen/sheet structure with a fixed accessible action area clear of the IME. |
| Recovery and result | Resume/Discard on entry. Distinguish saving, recovered, pending reconciliation, commit failure and committed post-refresh failure. On success show counts and destinations with “Open imported items” or “Done”. | Same states with system Back support. A new incoming file cannot silently replace the draft or apply while locked. |

Use `AppLayout`, `AppSpacing`, `AppModalShell`, status notices, anchored selects, semantic theme roles, user density and reduced motion. Test default and custom light/dark palettes, Windows keyboard/focus and DPI, 320 dp Android at 150% text, touch and IME, and screen-reader wording for item origin, completion, inclusion and warnings. Show diagnostics and bulk controls when relevant to reduce navigation and decisions. Distinct workflow states deserve distinct feedback. Do not launch a separate multi-step wizard for inputs users can fix directly in the shared workspace.

Use one draft store, one active visible-range projection and reusable selectors keyed by draft revision, range and live context generation. Invalidate only affected ranges or rows. Keep drag frames in existing gesture state and calculate diagnostics on committed edits or bounded debounced input. Existing Desktop week/month caches and `AppController` coalesced prefetch show patterns for range caching. Preview prefetch stays read-only. Virtualize large lists, and cap displayed conflict examples while retaining counts. Measure lane layout and conflict analysis in dense calendar fixtures before adding separate indexes. Profile input-to-preview, gesture frames, peak memory, draft recovery and confirmation/Sync costs separately. The lifecycle, responsiveness and accessibility rows here are plan acceptance targets. No live UI inspection was part of Phase 0.

## Proposed .todorbit protocol

The extension is `.todorbit`, a single UTF-8 JSON object, with optional UTF-8 BOM accepted and canonical examples without BOM. Proposed custom share type `application/vnd.todorbit.import+json` is an application convention pending interoperability tests. The authoritative identity is the envelope, after ingress determines an eligible candidate. Use a public JSON Schema Draft 2020-12 with a stable absolute schema ID, local `$defs`, no runtime network resolution, closed object shapes and an integer protocol version. `format` is an annotation in the default dialect and tool support varies, so enforce date, instant and semantic rules in the canonical offline validator and CI, irrespective of schema library settings. Challenge the contract with valid and invalid reference cases in Dart and an independent offline JSON Schema checker. [JSON Schema 2020-12 validation specification](https://json-schema.org/draft/2020-12/json-schema-validation).

### Proposed fields

| Location | Required fields | Optional fields, defaults and constraints |
| --- | --- | --- |
| Envelope | `format: "todorbit-import"`, `version: 1`, nonblank `title`, at least one item across `tasks`/`events` in a commit-ready import | `description`, `source`, `categories`, `projects`, `tasks`, `events`, `sessions`. Omitted collections are empty. A sessions-only file has no imported targets in V1. An empty or metadata-only selection cannot apply. |
| `source` | None | `name`, `externalId`, `url` as inert text (absolute HTTPS with host and no credentials), `generatedAt` as an explicit-offset instant and `timeZone` as optional IANA source information. Source data never sets app time zone or triggers traffic. Per-task/event/session `sourceId` is an optional opaque stable key for comparison within the stated source, with ambiguity shown explicitly. V1 discards provenance from live rows after successful import. Treat the full draft as sensitive until then. |
| Category | `id`, `name` | No color, delete, merge, live lookup ID, or changes to a mapped record in the wire format. |
| Project | `id`, `name`, `categoryId` | Category reference is local. The user may map either to an eligible live destination with project/category ownership preserved. |
| Task | `id`, `title` | `notes` defaults to empty. `status` is `notStarted` (default), `inProgress`, `waiting`, `onHold`, `completed` or `cancelled`. `priority` is an integer from 0 (default) to 3. `scheduledDay` and `deadline` are dates, `estimateMinutes` positive integer, `remainingMinutes` nonnegative integer when present, `schedulingLocked` defaults false. `categoryId`, `projectId`, `parentId` and `dependsOn` refer only to the matching local entities. The project implies its category if omitted and an explicit category must agree. `dependsOn` defaults empty and holds unique IDs. `checklists` and `sourceId` are optional. Task array order gives initial draft display order. |
| Checklist | `id`, `items` | `title` required for named groups. Omit it for at most one ungrouped list per task. Items contain `id`, `title` and optional `done` default false. Arrays define persistent order. Empty named groups may be retained where the existing model supports them. |
| Event | `id`, `title`, and a single interval variant | Timed `startsAt`/`endsAt`, or proposed all-day `startDate`/`endDateExclusive` subject to the cross-zone gate. `notes` and `location` default empty, `categoryId`/`projectId` optional as for tasks, `sourceId` optional. End strictly after start. |
| Planned session | `id`, `taskId`, `startsAt`, `endsAt` | `sourceId` is optional. The session enters the planner with the existing `upcoming` outcome. A past slot warrants a warning that normal elapsed-session review can follow, without inferring actual work or completion. Outcome, actual work and deadline conversion are unavailable as inputs. |

Use global uniqueness for package-local `id` across definable objects and an ASCII token grammar such as `[A-Za-z0-9][A-Za-z0-9_-]{0,63}`. Use opaque strings for optional source IDs and preserve human-facing international text as UTF-8. Trim fields only where the existing field contract does so, and preserve notes including newlines. Reject malformed Unicode and unsafe control characters in identifiers and filenames. Present bidirectional text with layout isolation. Do not normalize distinct human spellings into record identity. V1 rejects explicit `null` for all fields. Absence gives the defaults above or the unassigned/unspecified state. Empty strings are valid for optional notes and location. Required names/titles and identifiers must be nonblank. `completed` is an explicit imported state mapped through normal completion bookkeeping at import time. The preview can show that no historical completion time was supplied.

Date-only values are real Gregorian `YYYY-MM-DD` days, independent of source or device offset. Timed values require an RFC 3339 explicit offset or `Z` and are normalized to UTC, including offset changes within one interval. V1 proposes minute-or-finer precision within existing persistence, validated with strict parsing and an explicit supported precision in the published schema. Reject ambiguous local or impossible dates, unknown-offset `-00:00` and leap seconds. The preview shows the device display zone and original offset on demand. If an optional named source zone accompanies offsets, treat it as provenance. An implementation that checks consistency must bundle and version offline zone data. Dragging timed content preserves elapsed duration unless resizing. An overnight interval retains its end date. A floating all-day civil range is the preferred contract. The current live editor normalizes local-midnight boundaries into UTC instants. Require a write/read and cross-device zone proof of the documented semantics before enabling the all-day variant. If that proof requires an unapproved live model change, publish timed-only V1 with a clear unsupported diagnostic and reserve all-day for a reviewed extension. Existing all-day commitments remain visible as context.

Unknown keys and known unsupported keys fail with field-specific diagnostics. Unsupported versions stop with an upgrade/check-file message. Parse duplicate object keys before any map construction that could discard them, including equivalent escaped key spellings. Invalid references, duplicate IDs, cycles, wrong kinds, second-level subtask links, invalid dates or negative/zero intervals block the affected proposal until repaired or explicitly excluded. Unknown or malformed recurrence is unsupported in V1. Surface recurrence to the user for source correction or explicit exclusion. Reject non-JSON, malformed encoding, top-level arrays, unexpected archives, invalid nesting or over-limit content at bounded admission. Unsupported live fields include tags, task start, series/recurrence, reminders, alarms, event exceptions, custom colors/icons/details, completed-at timestamps, attachments, source-path resolution, actual time/outcome, timers, resource activation, live IDs, overwrite, deletion, user settings and app commands. Receiving a bad element never silently drops it.

Future readers dispatch by exact version, retain older tested decoders when practical and reject newer versions with guidance. A new representation gets a version and, if necessary, a draft storage upgrade independent of the wire protocol. Changes to documented limits, interpretation or known fields require review. A package contains one self-contained dataset. Resolve its schema and references offline.

### Five proposed examples

**Simple task**

```json
{"format":"todorbit-import","version":1,"title":"Reading","tasks":[{"id":"read","title":"Read chapter one","deadline":"2026-12-05","estimateMinutes":30}]}
```

**Course with sections, lectures and checklist progress**

```json
{
  "format": "todorbit-import",
  "version": 1,
  "title": "Astronomy course",
  "source": {"name":"Open course outline","externalId":"astro-101"},
  "categories": [{"id":"study","name":"Study"}],
  "projects": [{"id":"astro","name":"Astronomy","categoryId":"study"}],
  "tasks": [
    {"id":"section1","title":"Section 1 · Orbits","projectId":"astro"},
    {"id":"lecture1","title":"Lecture 1 · Gravity","projectId":"astro","parentId":"section1","status":"completed","estimateMinutes":35,"sourceId":"astro-101/1"},
    {"id":"lecture2","title":"Lecture 2 · Orbital periods","projectId":"astro","parentId":"section1","estimateMinutes":45,
     "checklists":[{"id":"review","title":"Review","items":[{"id":"watch","title":"Watch lecture","done":true},{"id":"quiz","title":"Take practice quiz"}]}]},
    {"id":"section2","title":"Section 2 · Telescopes","projectId":"astro"},
    {"id":"lecture3","title":"Lecture 3 · Optical basics","projectId":"astro","parentId":"section2"}
  ]
}
```

**Project with subtasks and dependencies**

```json
{
  "format": "todorbit-import", "version": 1, "title": "Newsletter launch",
  "categories": [{"id":"work","name":"Work"}],
  "projects": [{"id":"launch","name":"Newsletter launch","categoryId":"work"}],
  "tasks": [
    {"id":"issue","title":"First issue","projectId":"launch"},
    {"id":"outline","title":"Outline the issue","parentId":"issue","projectId":"launch"},
    {"id":"edit","title":"Edit the issue","parentId":"issue","projectId":"launch","dependsOn":["outline"]},
    {"id":"publish","title":"Publish the issue","projectId":"launch","dependsOn":["edit"]}
  ]
}
```

**Task with scheduled work sessions**

```json
{
  "format":"todorbit-import","version":1,"title":"Exam preparation",
  "tasks":[{"id":"practice","title":"Solve practice questions","estimateMinutes":90,"deadline":"2026-12-10"}],
  "sessions":[
    {"id":"morning","taskId":"practice","startsAt":"2026-12-07T09:00:00+03:00","endsAt":"2026-12-07T09:45:00+03:00"},
    {"id":"evening","taskId":"practice","startsAt":"2026-12-07T17:00:00+03:00","endsAt":"2026-12-07T17:45:00+03:00"}
  ]
}
```

**Mixed import with independent commitments**

```json
{
  "format":"todorbit-import","version":1,"title":"Workshop day",
  "tasks":[{"id":"prep","title":"Review the workshop notes","scheduledDay":"2026-12-12"}],
  "events":[{"id":"workshop","title":"Attend workshop","location":"Room 3","startsAt":"2026-12-12T12:00:00Z","endsAt":"2026-12-12T13:00:00Z"}],
  "sessions":[{"id":"prep-slot","taskId":"prep","startsAt":"2026-12-12T10:00:00Z","endsAt":"2026-12-12T10:30:00Z"}]
}
```

These examples express a proposed contract. The release schema, validator and compatibility table will be authored with the implementation and pinned to the first compatible release tag.

## Platform ingress

### Windows

- Add a Todorbit-specific extension filter to the existing `life_manager/file_dialog` COM picker in `flutter_window.cpp`. Keep the generic resource, SQLite and settings picker behaviors. Drag-and-drop is new at the runner/workspace boundary. Accept file-system drops on an explicit target, reject directories and multi-file drops with guidance for V1, and label the target through keyboard-accessible equivalence. An allowlisted local regular file handle is streamed under the admission cap. UNC/network storage behavior needs explicit policy and tests. Core operation remains offline.
- Use a dedicated quoted launch verb such as `Todorbit.exe --smart-import "%1"` for Explorer. Windows argv is collected via `CommandLineToArgvW`. Parse only a single explicit path argument. A cold start enqueues it for the foreground Dart route after profile, startup restore/migration and App Lock gates. Avoid treating an arbitrary argument as an app command. For warm start, extend existing per-profile `ProfileInstanceKey` mutex/window selection and small bounded `WM_COPYDATA` handoff with an independent import discriminator and strict length/encoding validation. Transport expects untrusted data and returns a bounded acknowledgement. Revalidate the selected file once on the receiving side and stage only after the foreground flow is ready. Existing update, background Sync, widget and navigation routes keep their existing meanings.
- Register a per-user ProgID and “Open with” entry in `installer/life_manager.iss`, preserving the AppId and selected install scope. Respect the user's default choice and other handlers. Quote executable and path separately, and upgrade/uninstall only association keys owned by this installation. Test clean install, upgrade, removal, handoff with startup in progress, non-ASCII/space filenames, moved file and locked profile. Treat Windows 10/11 Explorer selection and default-app behavior as packaged/manual evidence. Portable builds retain picker, drop and optional explicit argv open from that copy, with no automatic registry write or routing to the installed profile. Existing runner and installer conventions govern notification of association changes. [Win32 file registration](https://learn.microsoft.com/en-us/windows/win32/shell/fa-file-types).

[Windows runner](../../windows/runner/main.cpp) · [Window message and picker](../../windows/runner/flutter_window.cpp) · [Installer](../../installer/life_manager.iss) · [Startup](../../lib/main.dart) · [Profiles](../../lib/data/profile_paths.dart).

### Android

- Extend the existing `AndroidPlatform.importDocument` / `MainActivity.document` SAF route. Use `ACTION_OPEN_DOCUMENT` with `CATEGORY_OPENABLE`, MIME selection able to surface provider types that differ, and final extension/envelope validation. Add a capped import-mode stream because current native document import is used by unrelated flows. Read only the granted `content:` stream via `ContentResolver`, distrust size, MIME and display-name claims, copy once into app-private generated staging or decode from a bounded stream. Re-enforce caps during the actual read. No broad storage permission, package intent or external app launch. Release transient access as soon as a local staged input is ready. [Android SAF](https://developer.android.com/training/data-storage/shared/documents-files).
- Reuse `ShareReceiverActivity` and `SharedInboxStorage` patterns for bounded copy, synchronization, restartable staging and notification of foreground Flutter. Add a narrow acknowledged “Review import” branch for one import file while other shares keep existing inbox behavior. Test provider `ACTION_SEND` / `EXTRA_STREAM` and `ClipData` routing, transient grants, generic MIME types and multi-file handling. With an existing draft, stage at most one pending candidate and present the resume/replacement choice. For deliberate OS Open, add `ACTION_VIEW` ingress scoped to the proposed MIME and supported content/name routes. Keep the current `todorbit:` widget/deep-link filter distinct. Some providers expose neither a distinguishable MIME nor a matchable filename in the URI. Avoid claiming blanket file-manager association and avoid becoming default for all JSON or octet streams. Provide picker or Shared Inbox review as reliable fallbacks. [Android receiving a share](https://developer.android.com/training/sharing/receive).
- Drain durable pending ingress after the active Flutter channel attaches and the foreground route is authorized, on cold start or warm `onNewIntent`/resume where applicable. Handle lifecycle and process death before and after staging, denied/revoked URI, cancellation and duplicate intent delivery. Acknowledge only once the candidate is durably staged or the activity shows a meaningful failure. Display enough information to identify the file without leaking its contents through OS notifications or logs. Test both APK flavors and supported device/API variations. No opening, retry or rotation path applies data.

[Android bridge](../../lib/platform/android/android_platform.dart) · [Activity](../../android/app/src/main/kotlin/io/github/hik4/todorbit/MainActivity.kt) · [Receiver](../../android/app/src/main/kotlin/io/github/hik4/todorbit/ShareReceiverActivity.kt) · [Storage](../../android/app/src/main/kotlin/io/github/hik4/todorbit/SharedInboxStorage.kt) · [Manifest](../../android/app/src/main/AndroidManifest.xml).

## Security and operational limits

| Threat or failure | Safeguard and future verification |
| --- | --- |
| Invalid JSON, Unicode, excessive depth, repeated keys, malicious payloads, resource exhaustion | Bounded byte admission and strict UTF-8/token validation, parser-level duplicate keys and depth protection before uncontrolled allocation, typed closed schema, iterative graph validation, bounded diagnostics and cancelable background work. Check deeply nested tokens, many tiny records/edges, very long escaped values, multibyte text, malformed surrogate pairs and dense calendar placements. Avoid raw file text in errors or crash reports. |
| Paths, URI spoofing, external actions, hidden data | Treat filename and metadata as untrusted display values. Use own names/paths, private directories, non-follow rules for input/staging where applicable, native size/time bounds, app lock and no write tokens in transport. Open an allowed regular file once and validate/read the same handle. No archives, scripts, embedded HTML rendering, SQL, executable expressions, attachment lookup, data chaining or link previews. HTTPS provenance is inert. Use parameterized repository writes. |
| Unauthorized writes and planner changes | Import adapter and previews lack planner write commands. Include explicit plan review, origin-typed commands, writer-lock read-set check, forward migrations only, create-only effects, authoritative CAS where relevant, all-or-nothing outcome and safe retry. Block while a restore or bound reconciliation makes normal capture unsafe. |
| Exposure on the device, backup or Sync | Transient/draft content is private under the OS account and excluded from normal Sync, export, snapshots and telemetry. App Lock gates UI access and is independent of at-rest OS protection. Do not reuse private Sync keys for local files. Full SQLite backups contain minimal committed retry receipts and planner rows. Subsequent Standard or Private Sync follows user settings. Test no default new sharing, remote requests or notification registration from opening and editing. |
| Interrupted save/apply or corrupt/newer draft | Atomic checkpoint and previous durable revision, versioned state, stale profile/restore barrier, idempotent in-transaction receipt, explicit resume/discard and no automatic retry writes. Limit staging/receipt retention with documented lifecycle. Test out-of-space, malformed state, second process, archive/purge, power-loss-equivalent process kills and restore before/after commit. |
| Future AI and merge integrations | Keep adapters input-only and sandboxed by the same draft/review boundary. Browser/API/MCP work requires a separate threat model, explicit authorization and separate consent for any scoped context disclosure. Prefer synthetic and user-provided content. Reject arbitrary remote fetch or raw DB/key/history exchange in V1. |

Current evidence bounds neighboring paths, not throughput for Smart Import. Shared Inbox caps a file at 32 MiB and Sync envelopes at 24 MiB plaintext/512 operations. Those are comparison points. Provisional pre-release fixture sweep: 256 KiB, 1 MiB and 4 MiB admission probes, JSON container depths 8 and 12, 50/250/1,000 total proposed entities, 1,000/5,000 references and explicit field-length stress. Count categories, projects, tasks, groups, checklist items, events and sessions separately and cumulatively. Include a group emitting more than 512 journal operations, which can come from far fewer user-visible rows. Start development with conservative temporary caps such as 1 MiB, 250 total entities, 1,000 references, 12 nested JSON containers and bounded strings/diagnostics. These values are unverified test hypotheses and have no public support status. Choose supported limits and headroom from measured Windows/Android device classes, parser memory, database lock time, capture row/byte expansion and cross-envelope complete materialization. Never base the local entity limit on an envelope cap alone. Return the exceeded limit and safe editing guidance with no data writes. [Shared Inbox bounds](../../lib/data/shared_inbox_store.dart) · [Sync envelope bounds](../../lib/data/cloud/sync_batch_codec.dart).

## TDAT verification plan

Use [TDAT](../DEVELOPER_AUTOMATION_TOOLKIT.md) after initial implementation. Critical changed-boundary checks run immediately as required by `AGENTS.md` and [Testing](../TESTING.md). The later TDAT stage consolidates permanent coverage and comprehensive execution. Phase 0 used existing source, receipts and metadata only.

| Existing TDAT capability | Reuse and planned extension |
| --- | --- |
| `dev context`, `dev impact`, `dev verify changed -Resume` and optional `-Shadow` | Add a `smart-import` feature context and test group in `tools/dev/feature_contexts.json` and `features.json`. Cover adapter, draft/commit, shared editors/calendars, platforms, release packaging and protocol/docs fixtures in impact rules. Amend `Impact.psm1` assertions and exercise changed selection and omission cases. |
| `dev registry --refresh`/`--validate` | Keep permanent host, Python, native and integration suites discoverable under existing conventions. Mark environment-gated, nondeterministic and native/runtime tests ineligible for automatic cache reuse. Preserve source/dependency/toolchain/invocation fingerprints and clean-source validation. |
| `dev fixture` and `generate_fixture.py` | Compose existing `empty`, `typical`, `calendar-stress` and `sync-conflict` SQLite fixtures with versioned package generators. Add reusable package generation and boundary-corruption scenarios through `Fixtures.psm1`. Use fake clocks, deterministic seeds, fixed time zones and stable input identities. |
| Lab `dev screenshot` | Extend `Lab.psm1` and existing offscreen Flutter scenario harness to render List, diagnostics, Calendar, editor, empty and recovery states. Existing lab checks geometry/overflows and captures PNGs, with no automated pixel-diff claim. Keep action/semantics assertions in widget tests. |
| `dev runtime windows` and `-LiveApp` | Default runs isolated harness and SQLite/profile journeys. Live mode uses actual driver-enabled `Todorbit.exe`, FlutterDriver and restart. Add reusable fixture open and process-recreation scenario hooks with an independent isolated-profile read-only database assertion. Extend installer/OS handoff checks outside the driver where necessary. Do not use personal handler defaults in automation. |
| `dev runtime android`, instrumented Android and integration suites | Existing runner checks an authorized 16 KiB runtime/candidate or returns structured `BLOCKED`. Reuse `integration_test/android_workflow_test.dart` and `SharedInboxStorageChecks.kt` patterns, adding a controlled synthetic document provider, handoff/routing, grants, restart and loss tests. Distinguish driver, instrumentation and owner device evidence. |
| `dev benchmark calendar`, `profile-calendar.ps1` and calendar profile driver | Reuse comparable isolated Profile traces with synthetic large inputs. Measure parse-to-preview, checkpoint fsync, List filter, visible-range projection, drag/zoom UI/raster p50/p95/p99, peak heap and commit/sync timing. Baseline player uses the same viewport, data and device. Add threshold assertions only after repeatable evidence. |
| `dev diagnose last`, `dev reproduce`, evidence/watchdog and package gates | Reuse bounded process, lock, fixture, checkpoint, failure/exit codes and JSON output. `dev package Windows/Android -ConfigOnly` is configuration evidence only. Later use artifact validation, hashes and notices, real upgrade/self-tests, candidate integrity/signing and CI guards. Run `dev doctor` before runtime work. |

[Toolkit router](../../tools/dev/dev.ps1) · [Registry](../../tools/dev/registry.json) · [Modules](../../tools/dev/modules/) · [Offscreen lab](../../test/lab_render_test.dart) · [Windows driver](../../test_driver/windows_runtime_workflow_test.dart) · [Android workflow](../../integration_test/android_workflow_test.dart) · [Android instrumentation](../../android/app/src/androidTest/kotlin/io/github/hik4/todorbit/SharedInboxStorageChecks.kt).

### Permanent scenario and receipt contract

| Proposed suite | Deterministic fixtures and assertions |
| --- | --- |
| Protocol and admission | Five documented examples, empty/import-version mismatch, invalid UTF-8 and escape/duplicate-key forms, oversized/deep input, wrong types, unknown fields, references/cycles, ambiguous/invalid date/time/zone, unsupported recurrence, UTF-8 mixed scripts, byte and entity boundaries. Independent offline schema validation and app parser semantic parity. |
| Draft isolation and editing | Open/parse/edit/cancel/discard/recover through both shells, invalid/changed/interrupted checkpoints and duplicate ingress. Assert target DB planners, journal, widget/notification/alarm snapshots, preferences, sync callback count and live route behaviors are unchanged due to draft operations. Allow unrelated lifecycle changes via controlled fixtures and exact assertions. Draft command, undo/redo, editor transitions, bulk changes, convert and branch redo history. |
| List and Calendar | Test selected closure, expand/filter/sort, keyboard and touch reorder/parent changes, bulk confirmation scope, editor and diagnostics links, unscheduled drop and fallback scheduling, day/week/month and Android agenda, drag/resize with midnight and DST, repeated events and exceptions, hide/reveal and read-only existing entries via each input path, warning counts and immediate cross-view edits. |
| Commit and recovery | Inject failures after multiple writes and before receipt. Assert transaction/journal rollback, file retention and no refresh callback. Kill/restart before/after COMMIT and after UI refresh failure. Assert stable counts and no replay. Exercise double-confirm, concurrent native/remote changes, explicit mapping, stale conflict/duplicate summaries, restore generation, old/new schema and both native readers. Use read-only disposable SQLite inspection and test the normal route into `LifeRepository`. |
| Sync and side effects | Two isolated simulated profiles with fake Drive in Standard and Private modes. Check no pre-apply capture, one complete group, >512-op fragmented transfer, reordered/interrupted/encrypted staging, remote atomic visibility, convergence/conflict behavior and post-commit ordinary search, calendar, reminder/alarm, widget and backup paths. Check unpaired, capture-disabled locked/quarantined, enable and rebind paths. Retain real OAuth/device validation separate where release requires it. |
| Accessibility, performance and packaged ingress | Light/dark/custom, reduced motion, text scale, semantics/focus, 320 dp, Windows compact/1080p/DPI. Reuse screenshot/profile fixtures and enforce only measured timing targets. Windows installed and portable isolation upgrade, Explorer/warm/cold handoff/uninstall with package identity. Android SAF/share/open/intent lifecycle and actual 16 KiB signed candidate with compatibility and update coverage. |

Proposed future command entry points use existing dispatch conventions. `.\dev context smart-import`, `.\dev verify feature smart-import -Resume`, `.\dev impact --json`, `.\dev verify changed -Resume`, `.\dev verify changed -Shadow` and `.\dev registry --validate`. Add a `smart-import-*` screenshot family and reuse the platform runtime commands with a scenario selector if the current switches cannot express the journey. Before the candidate, run `.\dev verify full`, `.\dev verify release` and the explicit [Windows](../../.github/workflows/windows-ci.yml), [Android](../../.github/workflows/android-ci.yml), [Android 16 KiB](../../.github/workflows/android-16k-runtime.yml) and [signing](../../.github/workflows/android-release.yml) gates under release policy. Inspect `-Plan` for selectors before executing. Do expensive work serially on isolated profiles, with existing run ceilings and no automatic retries except approved recoverable lock behavior.

Receipts carry schema/fixture version and digest, fixture seed, test and source SHA/tree or changed hashes, registry/executed command, dependency/toolchain/platform and time zone, isolation verification, selected suites, statuses (pass, fail, blocked, skipped, reused), timings, package hashes where applicable, failure code/stage/JSON pointer and sanitized locations for logs, screenshots, trace and reproduction command. Reuse only valid fingerprints. Environment-gated/runtime, approved candidate and user acceptance evidence remains exact-source/artifact-bound. Route fast/focused checks through Lightweight CI and CI Gate path detectors, full and runtime checks through the existing platform workflows. Keep public hash/link checks and schema/example parity green on any supported release branch. Extend existing [simulated Sync transport](../../test/sync_simulated_transport_test.dart), [migration recovery](../../test/database_migration_recovery_test.dart), [calendar interaction regression](../../test/calendar_interactions_regression_test.dart) and [revision concurrency](../../test/task_revision_concurrency_test.dart) coverage where assertions belong to shared owners.

Owner-dependent gaps after automation include Explorer defaults and shell interactions on real Windows, third-party file managers/content providers and background lifecycle on physical Android, touch, keyboard, screen-reader, visual clarity and mixed-platform conflict comprehension. Controlled fake-Drive tests do not prove real-account consent or two-device behavior. Record affected release gates and each manual result with platform/build, artifact and test profile. Stop at an owner gate with the exact action and link once independent work is complete.

## Public interoperability and documentation ownership

Author canonical protocol documentation under proposed `docs/import/README.md`, with `v1/schema.json`, `v1/examples/*.todorbit` and a short `v1/AI_GENERATION.md`. Keep examples synthetic, and link the supported version from the owning release notes at its immutable tag. The user guide covers creation-only effects, supported and unsupported fields, platform open paths, offline draft recovery, duplicate warnings, import counts and what happens after Apply. Public AI guidance asks for UTF-8 JSON in a `.todorbit` file, explicit times/offsets and local IDs based on actual source data. It gives the supported-fields table, prompts the assistant to surface missing/ambiguous information, and links a deterministic offline validator. A future thin wrapper can invoke the same canonical Dart parser/validator with a separate independent schema check in CI. Public guidance is self-contained for an external generator.

| Audience | Existing owner and when to update |
| --- | --- |
| Users, GitHub and site | `README.md`, `docs/FEATURES.md`, `docs/PLATFORM_SUPPORT.md`, `docs/INSTALLATION.md`, `docs/ANDROID.md`, `docs/SCREENSHOTS.md` and `website/dist/{index,privacy,terms}.html` where facts change. Use the public catalogue and site checks and release-tagged synthetic captures. Explain operating-system support, file association limits and experimental status accurately. Release pipeline owns availability claims. |
| Maintainers | `ARCHITECTURE.md` and `ARCHITECTURE_MAP.md` for module links and ownership. Use `DESIGN.md`, `UI_DESIGN_SYSTEM.md`, `THEMING.md` and `INTERACTIVE_CALENDAR.md` where the actual UI contracts change. `DEVELOPMENT.md`/`CODEX_WORKFLOW.md`/`AGENTS.md` only for durable new rules. Record repeatable lessons in the canonical local skills. No global skill change is proposed by default. If a reusable cross-repository rule is needed, use the owner's authorization and existing global skill. |
| Security, release and evidence | `SECURITY.md`, `docs/PRIVACY.md` and `GOOGLE_DRIVE_SYNC.md` for real new storage/mapping/Sync semantics. `TESTING.md`, `DEVELOPER_AUTOMATION_TOOLKIT.md`, `TDAT_REQUIREMENTS_TRACEABILITY.md`, generated registry and scoped contexts for test ownership. `PROGRESS.md`, `DECISIONS.md`, `TEST_RUN_LEDGER.md`, `DEFERRED_VERIFICATION.md`, `AI_REVIEW_QUEUE.md` and `AI_REVIEW_HISTORY.md` for durable decisions, checks and review. `CHANGELOG.md`, `RELEASE.md`, `ANDROID_RELEASE.md` and the exact candidate/release notes for shipping and upgrade gates. |

Keep a release matrix of tag, accepted import versions, integrity and compatibility evidence. CI can validate public example and AI output fixtures against both the shipped schema and actual app validator, and verify protocol/README/website links against the tagged paths. Update one canonical schema and link to it everywhere. Clearly label planned specs, implemented behavior, verified platform scope and published availability. The public feature catalogue and website need no edits in Phase 0.

After owner acceptance, a portable Agent Skill can use a public `SKILL.md` with thin instructions, `references/` linked or generated from the tagged contract, `assets/` examples and `scripts/` for optional offline validation. An in-app copy control and downloadable skill package can share release-versioned instructions and fixtures. Use the agent's feature format as distribution metadata, with zero runtime dependency from Todorbit. [Agent Skills specification](https://agentskills.io/specification).

## Ordered implementation roadmap

Phase 0 stops at this proposal. Each future package starts with an updated Experimental source check, `dev context` where registered, a scoped plan, matching receipts and a small change set. Use the documentation owners above in each package for the actual scope. Record the source, changed contracts, before/after behavior, commands, passing and deferred checks, remaining blockers and owner actions. Existing Level 1 and Level 2 safety gates stay immediate. The TDAT package follows the initial feature and grows permanent coverage. This sequence leaves broader regression and release verification for the dedicated stages.

| Package and complexity | Objective, dependency and likely changes | Acceptance, integrity and mitigation | Documentation, deferred gates, model and handoff |
| --- | --- | --- | --- |
| 1. Import engine and draft / XL | After owner authorizes implementation, settle field support, receipt/migration, range/time semantics and restore epoch. Add pure import graph and commands, validation, private recovery, read-only planner snapshot, repository apply and one refresh callback. Begin with synthetic in-memory input. Reuse task/event/session/composition DAO primitives and SQLite grouping. | Open/edit/recover/discard emit zero planner writes. Direct confirmation is create-only, atomically inserts all rows and returns one stable receipt. Prove injected failure, crash/idempotency, second writer, dependency/CAS, Sync capture, restore barrier and native schema compatibility immediately using focused fixtures. Agree on transport compatibility before schema changes. | Architecture/map, data/privacy/Sync, decisions and ledger. Full profile/packaged and cross-version manual acceptance deferred to later gates. Codex for design/implementation and separate safety reviewer. Handoff is typed contracts, focused receipts and supported field list. |
| 2. Interactive List and Calendar / XL | After stable draft command/read boundaries. One feature route with shared controller, mixed list, editors, desktop interactive calendar extraction and Android agenda adaptation. Reuse `AppTaskRow` and shared form controls, range/gesture/layout components. Review in two small PRs if independently demonstrable, with the second reusing the first command set. | Both views edit the same draft and preserve recovery/undo. Support conflict review, editable imported entries, keyboard/touch scheduling and protected existing entries. Test write denial at command boundary and normal live callers after refactoring. Keep accessibility and interactive parity visible. | Design system, Calendar and platform docs, plus process and accessibility evidence. Defer real device visuals and performance sweep. Codex for calendar/command refactor, Gemini Flash Medium for bounded List/editor assembly or fixture screens after contract freeze. Independently inspect live caller preservation. Handoff is both working preview modes with focused widget proofs. |
| 3. Protocol and platform file paths / L–XL | Use package 1 model and package 2 preview. Freeze the wire field matrix in tandem with package 4. Add bounded decoder, file ingress/chooser, Windows Explorer/drop/warm launch and Android SAF/share/open. Reuse COM picker, profile mutex/copy-data, Android import bridge and Shared Inbox staging patterns. | Every path converges on review, respects App Lock and active draft, and never silently falls through to restore or apply. Verify strict limits/encoding/path/URI behavior, app restart, compatibility and route isolation. Native release identity, signing and cleanup stay intact. | Protocol staging, architecture, installation/Android, threat model, support/limits docs. Full packaged and physical routes deferred. Codex for parser, native ingress and compatibility. Handoff with vectors for cold/warm delivery and defined unavailable fallbacks. |
| 4. Public schema, examples and basic AI guidance / M | Depends on validated protocol shape, can proceed alongside package 3 after contract review. Add versioned public schema, examples, validator instructions and AI generation text, with CI-ready independent fixtures. Use established catalogue, docs layout and tagged references. | Five valid examples pass the Dart validator and offline schema tool. Invalid fixture vectors fail for the expected reason. Docs cover strict references, date/time, explicit completion, source boundaries and unsupported fields. Do not imply availability before package publication. | Canonical `docs/import/` plus controlled future public pointers, ledger and release notes. Final tag/link/site reconciliation at release. Gemini Flash Medium for docs and examples, Codex review of public schema against actual semantics. Handoff is versioned contract, examples, fixtures and evidence. |
| 5. Extend TDAT / L | After packages 1–4 have initial feature working. Register context/suites/impact. Extend deterministic fixture, lab, runtime, profiler and package scenarios using existing TDAT modules and CI. | Reproducible seed and source receipts, correct suite selection, bounded failure/cleanup, verified isolation, artifact identity, parser and docs parity. Harness can exercise large graphs and detect intentional regressions. Cover absolute path assumptions and process error propagation. | TDAT guide, traceability, testing/registry, owned paths and skills only for reusable lessons. Deep end-to-end sweep starts at package 6. Gemini Flash Medium for deterministic fixtures/context after contract freeze. Codex for impact/evidence/runtime and harness review. Handoff includes executable suite names and expected receipts. |
| 6. Comprehensive verification and corrective review / XL | Run TDAT focused/changed groups, scenario workflows, cross-platform, Sync/migration and performance evidence, using exact source. Independently review parser, draft/commit, native ingress and app-side effects. | Fix confirmed defects at the owning boundary, rerun targeted failures and preserve valid receipts. Coverage includes interrupted commit and fragmented Sync, Android signed-path readiness, Windows associations/portable, thresholds backed by profiling and accessibility gaps logged. Maintain existing Level 4 gates. | Test ledger, deferred verification, review queue/history and privacy/release docs as behaviors settle. Codex for triage and safety, distinct independent reviewer, Flash Medium for fixture corrections with supervised scope. Handoff is exact source with review disposition and release checklist. |
| 7. Experimental preparation and authorized publication / L | Only after applicable gates and explicit owner authorization. Check current release/tag state. Prepare exact-source Windows package and normal signed Android candidate with higher version code, identity, notices, hashes and artifact provenance. Run exact-source CI, portable/installer upgrade and signed Android 16 KiB gates. Preserve Stable. | Protected approvals remain with owner, including Android signing and any site deployment action. Check all documented pre-publication acceptance, then stage and verify draft assets. Publish Experimental only on owner authorization. Verify updater and public assets after publication. | Release docs/changelog, public catalogue/site routing, immutable artifact receipts and platform claims. Codex for supervised qualification. Handoff is exact release links, checksums and manual-verification checklist. |
| 8. Owner acceptance, correction and regression prevention / M–L | Use the published Experimental build and isolated synthetic profiles on real Windows/Android. Owner does end-to-end exercise and gives explicit milestone acceptance. Fix findings in reviewed patches through applicable release gates. | Confirm generating a file, opening it, recovering and editing both views, read-only context, warning comprehension, clear Apply result, offline retry and app behavior after commit. Compare installed/portable and Android picker/share/open caveats, input/accessibility and optional separately authorized Sync cases. Archive evidence and turn repeatable failures into TDAT checks. | Progress and review history, verification backlog, affected docs and release notes. Owner runs manual acceptance, Codex triages, Gemini Flash Medium handles bounded test/documentation follow-ups. Handoff records owner decision and open hypotheses. Later capability work stays gated. |

After explicit owner acceptance, sequence the full portable AI skill, additional JSON/clipboard/Markdown/plain text/CSV adapters, advanced study planning and Smart Reschedule, then templates/export/sharing/history and reviewed append/merge/replace/reimport, followed by browser and optional authorized MCP integration. Additional source adapters already target the same import document, diagnostics, validation, draft and apply pipeline. A course remains project/task data. Daily/weekly study caps, lecture order, playback speed, revision/practice sessions and calendar-aware scheduling become explicit proposals from the scheduling engine. Future export and merge add versioned capabilities and reviewed identity provenance only when needed. The user must be able to inspect a summary of every proposed change and control any context offered to external AI. Browser clipping and MCP are future input surfaces with a separate threat and consent review.

Use one context pack per boundary and a short handoff per package, with source/receipt IDs and known gaps. Share exact assertions and preserve valid evidence. Use high-reasoning Codex effort for concurrency, transactional recovery, protocol semantics, native handoff and compatibility. Assign deterministic examples, fixture generation, written integration notes and narrowly scoped presentation to Gemini Flash Medium once inputs and acceptance are stable. Avoid parallel Flutter/Gradle/emulator workloads and repeated full-suite runs. Keep broad independent review concentrated at the safety and release gates.

## Decision register

### Supported by repository evidence

- Keep task, fixed event, planned date, due date, session and actual work distinct. One-level task hierarchy and separate checklist positions are application and Sync invariants. `SyncApplyRepository` rejects nested links and dependency cycles independently of the local writer. Sections/tasks and lectures/subtasks fit existing models without a Course entity.
- Use the existing transactional and Sync infrastructure. Old exact-source candidate receipts apply to their own artifacts. Desktop and Android Calendar require separate UI work. Existing settings transfer, backup/restore and Android share paths have independent contracts.

### Recommendations for owner review

- Create-only V1, one recoverable active draft per profile, both interactive previews, explicit confirm, and no whole-import post-commit Undo. Support categories/projects with explicit existing mapping, one subtask level, ordered checklist progress, dependencies between imported tasks, timed events and planned sessions. Reject imported recurrence, reminders, resources and history, with explicit diagnostics. Teach the course-as-project mapping.
- Use a stable public 2020-12 schema, strict portable local IDs and source metadata, exact version dispatch, no internet requirement, and distinct machine limits calibrated by performance evidence.
- Prefer a local transactional receipt table and reviewed storage/wire compatibility resolution, with local checkpoints outside routine backup/sync. Keep startup recovery tied to the profile restore generation and terminal receipts.
- Preserve draft task order for preview. Choose a shipping policy for any user-visible promise of lasting lecture/task order. Offer explicit sequences only if they fit the intended experience and existing sync constraints.

### Assumptions

- First-release acceptance permits a project as the course container and does not mandate arbitrary-depth task trees or adding custom task order to the live model. Explicit course fixtures show the mapping.
- The Android agenda can provide parity through touch actions and date/time/duration controls when the current surface has no resize axis. The proposal assumes non-destructive file-only import with normal post-commit behavior.
- Existing user preferences determine display/profile and system reminders. Import does not change those preferences.

### Unresolved technical questions

| Question | Recommended resolution and reason |
| --- | --- |
| Receipt persistence and mixed schema | Prototype the smallest local receipt transaction and exercise offline, active, quarantined and concurrent writer cases. Current wire uses `AppDatabase.currentSchemaVersion`, so exact 29 clients may reject a new schema envelope. Check reset/seed/staged/incoming/history and compatibility. Include `LifeManagerWidgetRepository.MaximumSchemaVersion`, Android/native reads, checked backups and upgrade paths. Prefer preserving wire compatibility if proven, else present a coordinated upgrade plan for approval. Reject sidecar-only retry semantics when commit state could be ambiguous. |
| Restore/profile epoch | Identify the smallest durable generation marker compatible with startup restore and profile initialization. Test restores of before/after-import snapshots, restored old sidecar attempts and switched profiles. A resolved path and full DB hash alone cannot distinguish stale attempt and ordinary edits reliably. |
| Date-only all-day commitments and recurrence context | Confirm civil dates across local midnight, DST and cross-device zone changes before publishing all-day. Keep the first public schema timed-only if preserving civil dates requires separate unapproved schema work. Use read-only bounded recurring context and treat content outside supported ranges explicitly. Reject import recurrence in V1 instead of changing meaning. |
| Parent completion and ordering | Persist composition before applying explicitly requested terminal status with CAS. Check launch requirements for lasting sibling order. If needed, prefer opt-in existing sequence semantics where they describe the intent. Revisit depth and ordering as separate later work if current projection is insufficient. |
| OS routes and load limits | Run an isolated dual-platform spike after owner authorization for provider MIME variability, secure Windows handoff and process lifecycle. Document picker/share fallbacks. Measure candidate limits and safe capture groups before support claims. |

### Decisions requiring explicit owner approval

Authorize Phase 1 and confirm release scope for all-day fallback, recurring input exclusion, one-level hierarchies and draft-only custom task order. Resolve any schema/wire trade-off with the safety evidence in package 1. Confirm Android agenda interaction parity at acceptance. Candidate publication, signing environment approval, any distribution/site publication, any Stable promotion, any external live-account test that needs consent, and advancing past first Experimental acceptance each follow their own established authorization. Planner merge/replace/reimport and new external service access need future approval.

## Handover and Phase 0 validation

Planning document `docs/proposals/SMART_IMPORT_ARCHITECTURE.md` in the isolated `codex/smart-import-phase-zero` worktree. The working changes are this proposal and short pointers/evidence in Progress, Decisions, Test Run Ledger and Deferred Verification. No feature code, SDK/bootstrap changes, package versions, TDAT extensions, branches in other worktrees, releases or public site were changed by this audit.

The [test ledger](../TEST_RUN_LEDGER.md#smart-import-phase-0-2026-11-29) records the TDAT Governance plan, documentation links, example syntax and reference checks, and Git diff hygiene. It distinguishes those lightweight checks from runtime verification.

Source evidence is linked throughout the matrices and plans. Reuse TDAT contexts, the current Experimental source SHA, the published Beta 30 artifact receipt, the source-based hierarchy and calendar reuse findings, and the critical review of transport segmentation, mixed schema, full restore and apply idempotency. A separate native subagent performed read-only adversarial persistence/Sync review of the exact baseline. Findings on schema/wire coupling, native schema guards, restore generation, capture-disabled writer behavior and >512-operation segmentation are incorporated. The protocol examples, UI and platform plan had the author's own critical consistency pass. Runtime behavior, numerical limits, live external services and physical platform support remain unverified for Smart Import.

Owner action is to review this proposal and authorize package 1 only. Suggested next brief:

> From the current verified Experimental head, implement the Smart Import pure graph, staged private draft and one transactional create-only apply path with synthetic input. Resolve idempotency, restore generation, read-only snapshot and migration/Sync compatibility first as described in this proposal. Preserve task/date/session separation and both native readers. Run essential focused data-safety and analysis checks, record receipts and stop before preview UI, file association, public release or comprehensive TDAT work.

Recheck refs and outstanding owner decisions before implementing. Start immediately with the transaction/restore compatibility evidence if approval is given. Retain the branch with the Phase 0 handoff for review.
