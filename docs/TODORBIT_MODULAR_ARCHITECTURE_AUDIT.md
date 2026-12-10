# Todorbit modularity and extensibility architecture audit

Date: 2026-11-14. Scope: read-only architecture analysis and implementation planning.

Baseline: branch `codex/independent-beta-review`, HEAD
`9cfdd0c619abffd94f3dacef1a794cede12ba9d2`, matching the requested checkpoint.
At entry, tracked files and the index were clean. The only untracked files were
`docs/STORAGE_CLEANUP_2026_11_04.md` and `docs/STORAGE_MAINTENANCE.md`; both are
outside this audit. This report is the only authorized new file. No code changes,
tests/builds, dependency installation, profile access, commits or publication are
part of this audit.

## 1. Executive summary

**Retain Flutter and evolve the existing application into a modest modular
monolith.** Strengthen boundaries inside this repository before extracting
packages. Todorbit has substantial reusable domain logic, explicit SQLite and
sync safety mechanisms, platform adapters, and feature folders. It does not need
a rewrite, a new state-management framework, a generic plugin host, or a separate
database per feature.

The main constraint is coordination concentrated in `AppController`, with most
features consuming the same mutable state and coarse refresh operation.
`LifeRepository` is a useful common transaction boundary, but its public database
and single-library part structure are broad interfaces. Some presentation
dependencies point upward, including a concrete three-library calendar cycle.
These increase the scope an agent must understand before changing one feature.
They are maintainability findings, not proof of current slowness or data loss.

Priorities, in order:

1. Protect dependency direction and test routing with inexpensive automated
   checks; remove the small calendar cycle as the first behavior-preserving batch.
2. Introduce typed read snapshots and narrow, consumer-driven commands around
   existing repository transactions. Preserve CAS, recurrence identity, sync
   mutation groups and Undo/Redo while reducing positional and concrete coupling.
3. Isolate optional feature state and lifecycle gradually. Hidden navigation must
   remain distinct from disabling services, and disabling a module must preserve
   its data, backup and sync compatibility.

Configuration, saved views and compiled-in optional modules are the appropriate
extension path now. A declarative command/workflow layer can follow a concrete
use case. Executable third-party extensions are a separate, high-risk product
decision with unresolved API, sandbox, compatibility and distribution issues.

**Evidence classification:** “confirmed” below means a source-observed structural
fact. No new runtime functional defect was reproduced in this read-only audit.
Performance, race and future compatibility concerns are explicitly identified as
risks or proposals, rather than reported as measured defects.

## 2. Current architecture map

### Scope and method

Inspection followed feature entry points, representative read/write transactions,
sync/backup boundaries, native writers and background lifecycles. A lexical
inventory of tracked, handwritten Dart files under `lib/` found **207 files,
64,957 lines and 17 feature directories**. Generated `.g.dart`, dependency and
build trees were excluded. Import/export edges were resolved for relative and
`package:life_manager` URIs; `part` membership was counted separately. These are
source-level indicators, not compiler dependency or runtime profiling results.

The application was not launched; no DevTools, physical input, accessibility,
account, background-delivery or packaging acceptance was performed. Historical
test receipts were read to understand protected behavior, not reissued as fresh
test results. This is not a comprehensive security audit or contributor-rights
audit.

```mermaid
flowchart TD
    Root[main.dart: startup and composition]
    Shell[Windows Workspace / Android MobileWorkspace]
    Features[Calendar, tasks, time, habits, goals, settings]
    Controller[AppController: shared mutable state and commands]
    Domain[Domain models, recurrence, projections and sync policies]
    Repository[LifeRepository and 23 part files]
    Database[AppDatabase: SQLite, migrations, transaction groups]
    Sync[SyncController / cloud engine / backup and crypto]
    Native[Windows companion: approved native SQLite writer]
    Android[Android channels, snapshots, jobs and alarm service]
    Root --> Shell
    Root --> Controller
    Root --> Sync
    Shell --> Features
    Features --> Controller
    Features --> Domain
    Controller --> Repository
    Controller --> Domain
    Repository --> Database
    Sync --> Repository
    Native --> Database
    Root --> Android
```

This diagram is a responsibility map, not a claim that every edge is a direct
import. For example, Android's native surface code consumes snapshots and invokes
Dart actions rather than becoming another SQLite writer.

| Area | Actual components | Independence today |
| --- | --- | --- |
| Composition and shared state | [main.dart](../lib/main.dart), [AppController](../lib/app/app_controller.dart#L59), [sync_runtime.dart](../lib/app/sync_runtime.dart) | Root DI and separate sync coordination exist; many features still require the full app controller. |
| Task/workspace shell | `features/workspace`, task editor, sidebar, Quick Add, task projections | Coordinates numerous features; a composition shell is expected to have some outward dependencies. |
| Calendar and scheduling | `features/calendar`, `features/scheduling`, [recurrence.dart](../lib/domain/recurrence.dart), [event_repository.dart](../lib/data/event_repository.dart) | Pure calculations and a separate interaction controller exist; presentation contracts and persistence commands remain coupled. |
| Time, habits and goals | `features/time_tracking`, `features/habits`, `features/goals`, [time_repository.dart](../lib/data/time_repository.dart) | Feature folders and repository parts exist; their data is still eagerly included in the shared refresh. |
| Other feature folders | `branding`, `contributors`, `mobile`, `reports`, `search`, `settings`, `shared`, `startup`, `support`, `templates`, `widget` | Mixed feature ownership, reusable controls, composition and infrastructure adapters; folders are not enforcement boundaries. |
| Domain | `lib/domain/`: models, recurrence, scheduling, task projections, filters, alarms, time and sync policy | Mostly independent of application/data/features. Appearance and hotkeys are explicit Flutter-dependent exceptions. |
| Persistence | [LifeRepository](../lib/data/life_repository.dart#L63), [AppDatabase](../lib/data/app_database.dart), repository parts and schema helpers | One SQLite/migration/journal authority is a strength. Part files share one Dart library and private namespace. |
| Local-first infrastructure | `lib/data/cloud`, backup/profile stores, `lib/domain/sync`, app sync controllers | Explicit codecs, generation/conflict and recovery policies; data and service infrastructure are colocated under `data`. |
| Windows | `windows/runner` and production [widget-shell-probe](../experiments/widget-shell-probe/LifeManagerWidgetRepository.cs) | Separate .NET companion with bounded SQL writes and its own recurrence/projection code; IPC and schema contracts are critical. |
| Android | `lib/platform/android`, Kotlin channels/jobs/widgets/alarms | Separate mobile presentation, OS adapters and headless Dart execution. Native surfaces are snapshot based. |

Do not interpret older chronological schema paragraphs as the current contract.
The source declares schema **28**, consistent with the current architecture
introduction; historical sections in [Architecture](ARCHITECTURE.md) describe
earlier versions.

## 3. Strengths of the current implementation

1. **Useful business logic already exists outside widgets.** Recurrence ordinal
   calculations, task projections, time models and sync policy are reusable
   starting points. [projectTaskList](../lib/domain/task_list_projection.dart#L12)
   is a particularly useful shared calculation; new boards should consume common
   task semantics instead of creating competing task logic.
2. **Persistence has explicit safety machinery.**
   [AppDatabase.transaction](../lib/data/app_database.dart#L74) obtains a writer
   lock and maintains captured mutation-group context. Repository operations use
   transactions and revision checks. [Task revisions](../lib/data/life_repository.dart#L70)
   have a monotonic helper; this should not be assumed to cover every entity's
   timestamp implementation automatically.
3. **Sync is a designed subsystem.** A portable-table allowlist, SQLite change
   triggers, causal metadata, group handling, conflict/generation policies and
   incoming validation exist. Extraction must preserve them rather than replace
   them with generic “save and notify” CRUD.
4. **Backup and recovery are distinct from incremental Sync.**
   [BackupService](../lib/data/backup_service.dart) validates version-aware
   snapshots and stages restore. [Profile fingerprinting](../lib/data/profile_fingerprint.dart#L11)
   uses a read transaction and isolate. Preserve recovery paths and their UX.
5. **The platforms already differ appropriately.** `main.dart` selects Windows
   `Workspace` or Android `MobileWorkspace`. Native widgets and OS jobs have
   explicit bridges. Reusing policies does not require identical layouts or
   pretending that Windows and Android have identical background guarantees.
6. **Lifecycle discipline is present in several important paths.** Root watchers
   and timers are disposed; the app timer heartbeat is conditional on active
   ownership; headless sync has a bounded budget and closes its resources; the
   Android alarm foreground service has a bounded audible lifetime.
7. **Evidence and review routing are unusually valuable foundations.** The
   architecture map, test ledger, staged verification, review receipts and
   deferred backlog already help agents limit scope. Improve their mechanical
   consistency rather than adding a second governance system.

## 4. Architectural problems supported by source

The priority labels here concern architectural sequencing, not incident severity.

| ID / priority | Confirmed observation and evidence | Consequence / classification |
| --- | --- | --- |
| A1 / high | [AppController.refresh](../lib/app/app_controller.dart#L212) materializes recurrence and collects **29 positional result entries** at lines 227–260, then casts indices into feature state. The controller has 1,500 lines and 44 direct importers in the inspected graph. | Broad change impact and weak compile-time protection against result-order mistakes. Confirmed coupling; no result-order defect established. |
| A2 / high | [Public state](../lib/app/app_controller.dart#L78) exposes lists/maps for many features; `notifyListeners` invalidates task caches. There are 52 literal `watch(appControllerProvider)` expressions and no matching `.select` watches in the lexical inventory. Ninety `await refresh()` occurrences appear in the controller. | Coarse notifications and read paths make independent features harder to fake and optimize. Runtime rebuild cost is unmeasured. Counts are pattern-specific, not a universal state-management analysis. |
| A3 / medium | [Calendar root](../lib/features/calendar/calendar_view.dart#L20) imports month view and zoom controller; [month view](../lib/features/calendar/calendar_month_view.dart#L5) and [zoom controller](../lib/features/calendar/calendar_zoom_controller.dart#L1) import the root for `monthEntryCapacity` and `CalendarMode`. | Confirmed three-library strongly connected component. Dart permits this; it is not a compilation defect. Lower-level logic unnecessarily depends on the root widget library. |
| A4 / medium | [LifeRepository](../lib/data/life_repository.dart#L39) contains 23 parts and a public `db`; [AppController](../lib/app/app_controller.dart#L896) directly opens composition transactions through `repository.db.transaction`. | Folder/file splitting does not give independent interfaces. Narrow ports are justified, but these cross-operation atomic transactions must survive extraction. This is not a request to prohibit all controller coordination immediately. |
| A5 / medium | [appearance.dart](../lib/domain/appearance.dart#L3) imports Material and represents colors with Flutter types; [hotkeys.dart](../lib/domain/hotkeys.dart#L1) imports Flutter services/widgets. | Confirmed exceptions to a pure-Dart domain boundary. Do not extract the entire domain into a pure package without first handling these two seams. No functional defect follows from their current location. |
| A6 / medium | [SyncStatusButton](../lib/features/shared/sync_status_button.dart#L8) depends on settings dialogs; contributor/support controls import `workspace/windows_resource_dialog.dart`; [event editor](../lib/features/calendar/event_editor.dart#L28) imports the native widget service. | Technical adapter and feature ownership are unclear. “Shared” should mean reusable without reaching into an unrelated feature's implementation. Some shell imports are legitimate composition and must remain allowed. |
| A7 / medium | [features.json](../tools/dev/features.json) calendar routing omits newer review suites such as `calendar_series_integrity_review_test.dart`, `calendar_final_review_test.dart`, `calendar_event_move_recurrence_test.dart` and `calendar_independent_review_test.dart`. | Confirmed routing drift, not absence of coverage: automatic CI explicitly runs some of these, and other workflows have separate selections. Feature plans and CI can give different coverage expectations. |
| A8 / medium | Existing boundary-named calendar tests check behavior; there is no inspected general import-direction ratchet. The tracked `lib` inventory contains no module `README.md` files. | Agent instructions have limited automatic enforcement and module-local entry contracts. Add a small executable rule for a demonstrated problem first, not a universal architecture framework. |

Large files are **screening signals**, not a refactoring objective by themselves:
`life_repository.dart` 2,147 lines, `task_editor.dart` 2,128, `workspace.dart` 2,106,
`calendar_view.dart` 1,978 and `app_controller.dart` 1,500. Splitting them into many
parts without narrowing dependencies would leave their actual coupling intact.

### Risks requiring focused experiments before fixes

- **Refresh publication ordering:** the inspected refresh method has no visible
  generation/coalescing mechanism; resume, watcher, sync and command refreshes can
  originate independently. A stale publish or mixed read snapshot is a plausible
  concurrency risk, not a reproduced failure. Use delayed fake reads to establish
  the desired ordering and transaction consistency before changing behavior.
- **Broad interface use:** a widget holding `AppController` can reach its public
  repository and database. This is an architectural escape hatch; it does not
  establish that every UI bypasses the repository writer rules.
- **Repeated domain rules across runtimes:** the companion implements event date
  matching separately. Divergence is possible; this audit did not establish that
  its current results disagree with Dart. Shared parity fixtures are safer than
  assuming all native policy can simply be deleted.

## 5. Dependency and coupling analysis

### Actual dependency direction

The inspected domain import graph has no direct dependency on app controllers,
repository implementation or features. Preserve that valuable direction while
separating UI-specific appearance/hotkey bindings when those areas change.
Feature-to-controller and controller-to-repository dependencies dominate the
application graph. That is more consequential than the number of folders.

`LifeRepository` parts share private helpers, database access and transactions.
They are cohesive implementation organization, not separate repository modules.
Keep the facade during incremental extraction. A consumer may first receive a
small read interface implemented by the existing repository, while complex
commands continue to use the established transaction implementation.

Do not count outward dependencies from `Workspace`, `MobileWorkspace` or
composition roots as violations merely because they assemble multiple features.
Instead distinguish **composition**, **public feature contract use**, and
**implementation imports** in an explicit allowlist. Move a shared dialog or
platform capability only when its actual consumers justify ownership changes.

### Hidden and broad dependencies

| Seam | Current behavior | Recommended boundary |
| --- | --- | --- |
| Refresh result array | Unrelated feature reads are ordered and cast positionally. | A typed immutable refresh result first; later consumer-specific snapshots and invalidation where measured/needed. |
| Controller notifications | Many consumers observe all controller changes. | Narrow read models/facets or selectors using the existing Riverpod setup; retain navigation/application coordination. |
| Local change callback | [sync_runtime.dart](../lib/app/sync_runtime.dart#L103) assigns `controller.onLocalChange`; shutdown removes it. | Clarify single-owner lifetime. Introduce a scoped subscription only if a second real observer needs it, not a global event bus preemptively. |
| Profile location | [ProfilePaths](../lib/data/profile_paths.dart#L11) configures process-global profile state. | Fine for today's one-profile process. An explicit profile/lifetime context becomes necessary before multiple profiles or independently started windows coexist. |
| Widget service | Windows adapter resides under `features/widget` and is imported by app/editor code. | Eventually an app/platform capability contract with one owned lifecycle; no need to move every file now. |
| Raw SQL | [AppDatabase](../lib/data/app_database.dart#L164) returns an empty `allTables`; schemas and many queries use custom SQL. | Do not assume adopting Drift `watch()` automatically supplies complete invalidation. Any reactive read migration needs explicit table/update contracts and tests. |

The small calendar cycle is the clearest safe first cut: there is an exact
dependency inversion with two small stable declarations and no required change
to persistence, gestures or recurrence policy.

## 6. Data integrity and platform boundary assessment

### Entity ownership and invariants

| Area | Current source reality | Boundary to preserve / future implication |
| --- | --- | --- |
| Tasks, fixed events and planning | Core models/repository distinguish planned dates, deadlines, events and planned work sessions. | Keep identities and temporal meaning in the shared record/scheduling core. A new board or focus UI must not silently reschedule or complete tasks. |
| Recurrence and calendar history | [RecurrenceRule](../lib/domain/recurrence.dart#L20) supplies ordinal slots; [event repository](../lib/data/event_repository.dart#L210) maps exception identities; [interaction controller](../lib/features/calendar/calendar_interaction_controller.dart#L18) owns undo records/stacks and guarded commands. | Expose complete atomic move/history commands. Never reconstruct a series by generic delete/reinsert CRUD outside the reviewed path. Preserve cancellations, overrides, custom timing, alarms and CAS failure semantics. |
| Focus and actual time | [TimerRun](../lib/domain/time_tracking.dart#L15) has one optional task and device ownership; [time_repository](../lib/data/time_repository.dart#L61) and unique indexes enforce one active timer/open interval. `time_entries` are actual work, while `work_sessions` represent planning. | A future multi-task focus session needs explicit membership/allocation semantics. Do not model it as several concurrent copies of the existing timer or reuse planned `WorkSession` ambiguously. |
| Alarms | [saveAlarm](../lib/data/alarm_repository.dart#L64) validates one owner and derives a deterministic UUID; [alarm_owner](../lib/data/app_database.dart#L982) limits the present owner/nominal combination. Device mute/delivery state is separate. | Multiple reminders and profiles require a real identity/schema/protocol design. Distinguish reusable profiles from materialized alarm instances; test recurrence remapping and OS deduplication before migration. |
| Habits/goals | Separate feature and repository logic, but included in shared refresh and portable storage. | Good early candidates for isolated reads/lifecycle. Disabling their UI cannot drop tables, stop understanding incoming data or delete history. |
| Notes/resources | Task resources require `taskId`; managed/external path/URL kinds exist. [Resource writer](../lib/data/task_resource_repository.dart#L4) applies a 16 MiB attachment bound. Existing text fields are not a general standalone note/canvas model. | Reuse resource validation and managed storage. Introduce generic ownership only after a second real owner exists, with migration/backup/sync design; do not force every future entity into task fields or EAV. |
| Views/layouts | [SavedView](../lib/domain/saved_views.dart#L210), typed filters, task projection and navigation preferences exist. | Reuse typed filters/projections for list/grid/cards/boards. Presentation layout is not a second copy of task truth. A canvas may own explicit spatial records referencing core IDs. |

### SQLite, sync, recovery and security are common infrastructure

- **One migration authority.** Current schema 28 and compatible sync-history
  versions are declared in [app_database.dart](../lib/data/app_database.dart#L19).
  Keep forward migrations, indexes, validation and native reader/writer version
  gates together. Optional modules must not run ad hoc SQL migrations on load.
- **One captured local-write path.** [Transaction grouping](../lib/data/app_database.dart#L74)
  and [sync triggers](../lib/data/sync_schema.dart#L126) capture insert/update/delete
  operations. Cross-module commands must retain a single database transaction and
  mutation group where atomicity is currently promised. A port per table that
  commits each sub-operation would be a regression.
- **Portable data is explicit.** [portableSyncTables](../lib/data/sync_schema.dart#L6)
  and resource predicates control what transfers. Local paths are not equivalent
  to managed attachment content. Do not sync OS handles, tokens, permissions,
  device receipt state or window geometry merely because a new module owns them.
- **Unknown entities are not silently tolerated.**
  [Incoming validation](../lib/data/sync_incoming_repository.dart#L235) rejects
  unknown portable entities, and [apply validation](../lib/data/sync_apply_repository.dart#L103)
  checks supported tables/schema. New optional tables can therefore affect an old
  device even when its UI does not expose that module. Define minimum-reader,
  upgrade/capability and recovery policy before adding portable entities; do not
  “fix” this by blindly ignoring data the client cannot understand.
- **Preserve generation and restore rules.**
  [sync_generation.dart](../lib/data/cloud/sync_generation.dart#L8) handles
  append-only heads/fences and concurrent tips; backup snapshot validation and
  staged restore must include any new durable records. Do not replace this with
  last-writer-wins merely to simplify module interfaces.
- **Keep actual security modes accurate.** [Security policy](../SECURITY.md) and
  [sync codec](../lib/data/cloud/sync_batch_codec.dart) distinguish Standard Sync
  from optional private encryption; Standard Sync has no extra private-key
  encryption layer. Local SQLite is not encrypted by the privacy PIN. Existing
  encrypted backup/recovery requirements remain distinct. A module must not
  expose raw database/profile paths, keys or authenticated HTTP clients to an
  untrusted extension.

This audit does not reapprove recurrence behavior. [Final CAL-01 review](CALENDAR_CODEX_REVIEW_2026_11_14.md)
and [review history](AI_REVIEW_HISTORY.md) retain **APPROVED WITH LIMITATIONS after
repairs**: supported series operations remain subject to their explicit historical,
orphan/ambiguous mapping and recurrence-end safety restrictions. Boundary
extraction must preserve rejection and rollback, not broaden support accidentally.

### Windows and Android contracts

| Capability | Shared policy / data | Platform adapter and lifecycle |
| --- | --- | --- |
| Focus timer | Timestamp-derived elapsed time, ownership/recovery policy, atomic start/stop and actual-time allocation. | Windows shell/optional window and Android notification/widget controls present the same commands. Android process death is normal; persist state transitions, not second-by-second ticks. |
| Alarms/reminders | Occurrence identity, quiet hours, alarm plan, device delivery acknowledgement semantics. | Windows companion and Android AlarmManager/notification/audio adapters report capabilities and restrictions. Scheduling an alarm or storing a receipt does not prove physical delivery. |
| Widgets | Bounded immutable projection and revision-checked action commands. | Keep Windows IPC/schema contract and Android snapshot/channel contract separate; native adapters need not share UI code. |
| Files/attachments | Resource identity, validation, size policy and portable-content policy. | Windows shell paths versus Android document/content access and persisted grants; permissions are device-owned and can expire. |
| Background sync | Auth/recovery guards, durable pending changes and bounded work. | Windows native scheduling and Android jobs are opportunities to run, not exact cross-platform timers. Preserve locked/migration/restore guards. |

Specific source observations that prevent misleading simplifications:

- The .NET companion is production code despite the `experiments` path. It opens
  an existing compatible SQLite database and never migrates it. Its approved
  writer is broader than completion alone: [LifeManagerWidgetRepository](../experiments/widget-shell-probe/LifeManagerWidgetRepository.cs)
  includes task create/edit/complete, theme preference and reminder delivery
  operations, captured transactions and `NextTaskRevision`. `MatchesEventDate`
  duplicates recurrence policy across languages. Preserve parity fixtures and
  transaction contracts before changing either side.
- [WidgetCalendarRepository](../experiments/widget-shell-probe/WidgetCalendarRepository.cs#L12)
  bounds its projection and distinguishes planned/actual/event concepts. This is
  a useful explicit read-model pattern for Dart feature contracts too.
- [AndroidSurfaces.kt](../android/app/src/main/kotlin/io/github/hik4/todorbit/AndroidSurfaces.kt#L29)
  is snapshot based with a single executor, not another SQLite implementation.
  Widget commands return through Dart with revision checking.
- [ReminderRefreshJob](../android/app/src/main/kotlin/io/github/hik4/todorbit/ReminderRefreshJob.kt)
  creates and tears down a headless Flutter engine within job lifecycle limits.
  [sync_background.dart](../lib/app/sync_background.dart#L15) uses a 30-second
  budget, disables controller refresh for that path and closes resources. It
  constructs a controller but does **not** load the full 29-result UI snapshot.
- [AlarmDelivery.kt](../android/app/src/main/kotlin/io/github/hik4/todorbit/AlarmDelivery.kt#L145)
  contains an actual foreground audio service, bounded to an alarm lifetime with
  stop/release logic. Android does not run an unlimited general timer daemon, but
  it is inaccurate to say the application has no foreground service.

Before adding a separate focus window, settle who owns commands and lifecycle.
A second presentation surface should use the existing owner/IPC or broker rather
than start a second independent timer/sync engine. Multiple profiles/windows
would need an explicit profile context; the current process-global path contract
must not be extended implicitly.

## 7. Recommended target architecture

### Compare the practical alternatives

| Option | Fit and benefit | Cost / reason to limit it |
| --- | --- | --- |
| A: stronger feature folders | Best immediate migration technique: owned APIs, import ratchets and focused tests without changing deployment. | Folder conventions alone cannot enforce transaction or state boundaries; needs executable contracts. |
| **B: modular monolith** | **Recommended target.** Built-in feature modules with narrow read/command interfaces, shared core policies and one local-first infrastructure authority. Matches current size and protects common transactions. | Requires discipline about ownership and composition. Can be achieved inside one app package; package extraction is optional. |
| C: many independent packages | Useful when there is a real second consumer, independently testable pure library or measured build/ownership benefit. | More public API/version/config maintenance, dependency resolution and integration testing. Splitting a package alone does not reduce runtime CPU or guarantee faster builds. Premature for every feature. |
| D: external executable extensions | Potential long-term ecosystem with explicit compatibility and capability controls. | Highest security, platform, distribution and support burden. Not required for optional built-in modules, customization or workflows; defer it. |

```mermaid
flowchart TD
    Compose[Composition root and application lifecycle]
    Shells[Windows shell / Android shell]
    Modules[Built-in feature presentation and state facets]
    Ports[Consumer-owned read contracts and atomic commands]
    Core[Pure core identities, time/recurrence policies and projections]
    Infra[SQLite repository adapters / sync / backup / security]
    Platform[Windows and Android capability adapters]
    Compose --> Shells
    Compose --> Modules
    Compose --> Infra
    Compose --> Platform
    Shells --> Modules
    Modules --> Ports
    Modules --> Core
    Infra --> Ports
    Infra --> Core
    Platform --> Ports
    Platform --> Core
```

`Infra --> Ports` means implementing contracts, not having the database call UI.
The composition root may wire concrete implementations. Feature implementations
must not import the composition root to obtain their own dependencies.

### Logical boundaries, without a mass directory move

- **Record and scheduling core:** stable task/event/session identities, temporal
  meaning, recurrence/exception policies, alarm plans and pure task projection.
- **Task organization/resources:** categories, lists, hierarchy, dependencies,
  templates and attachment contracts; do not copy these models into boards.
- **Focus/time:** timer ownership, focus membership when defined, Pomodoro policy,
  actual-time accounting and read models. Keep planned work distinct.
- **Optional feature facets:** habits/goals, reports and future notes/boards;
  local state and reads depend on core contracts, not another feature's widgets.
- **Local-first infrastructure:** one SQLite/migration authority, sync journals,
  backup/restore, credentials and validated settings stores.
- **Platform capabilities and shells:** notification/alarm/file/widget/window
  adapters, app lifecycle and platform-specific navigation/presentation.

These are ownership boundaries, not a demand to create seven packages now. Start
with existing directories and add public entry points where a real consumer
needs them. Keep platform value types and pure policies small and testable.

### Practical interface policy

Prefer a handful of consumer-driven operations such as a bounded calendar
snapshot, a task-list projection input, a revision-checked event move, or a focus
start/stop command. Return typed results and explicit conflict/cancel/error states.
Do not build a universal `IRepository`, interface every CRUD method, or expose SQL
through a “module API.” Multi-record operations must remain atomic in the current
repository adapter. Existing `LifeRepository` and controller APIs can delegate
during migration so each batch remains independently reversible.

Use the existing Riverpod/constructor injection setup. No evidence justifies
switching to another state manager, adding `get_it`, introducing microservices,
or creating one isolate per feature. Extract a pure Dart package only after an
actual consumer or measurable maintenance/test benefit justifies its API cost.

## 8. Extensibility and workflow strategy

### Build capabilities in this order

1. **Validated configuration:** extend current navigation, typed saved filters,
   theme JSON and layout choices. Theme data stays non-executable. Keep defaults
   simple; advanced controls can be progressively disclosed.
2. **Compiled-in optional modules:** a small registry may describe stable module
   ID, routes/view factories, dependencies and owned lifecycle. Visibility,
   availability and enabled background behavior are separate states. Data remains
   readable/syncable/backed up when its UI is disabled.
3. **Typed commands for a real reuse need:** stable IDs, versioned argument
   schemas, capability declarations, validation, cancellation and revision/error
   results. Quick Add, keyboard actions and widgets can share command semantics
   without requiring a universal command bus immediately. Natural-language input
   proposes typed changes and exposes ambiguity; it must not bypass validation or
   execute raw SQL.
4. **One manual, declarative workflow use case:** whitelist triggers, conditions
   and actions over those commands. Add execution history, limits and idempotency
   before autonomous triggers. Do not build the full engine in advance.
5. **Executable extensions only if demanded:** require a separate security,
   compatibility, packaging and governance decision with a prototype.

| Workflow concern | Minimum future contract |
| --- | --- |
| Triggers | Stable type and payload schema; manual first, then explicit event/time sources with deduplication. |
| Conditions | Typed, bounded evaluation over permitted read models; no arbitrary SQL or script. |
| Actions | Built-in typed commands with explicit affected entities and safety guards; preview/confirmation where the product action needs it. |
| Permissions | Explicit capabilities, privacy-lock handling and device/user context. A workflow definition is not authority to read every profile resource. |
| Validation | Schema/version checks, referenced-module availability, missing IDs, maximum depth/steps, rate/resource limits and cycle prevention. |
| Errors/history | Durable execution ID, step result and bounded diagnostic history; retry only idempotent/reconcilable actions. |
| Synchronization | Separate portable definitions from local execution receipts; define which device owns a scheduled execution so two devices do not duplicate actions. |
| Atomicity | Local multi-record commands may share a database transaction. Network/file effects cannot be made rollback-safe merely by wrapping SQLite; use explicit outbox/idempotency/compensation semantics when needed. |

### Advanced feature boundaries

- **Multi-task focus:** decide membership changes, attribution of elapsed work,
  paused/completed/removed tasks, ownership transfer and crash recovery first.
  Store one session timeline and explicit allocations rather than duplicate full
  elapsed time into every task. Pomodoro/stopwatch are policies over that timeline.
- **Boards and canvases:** shared record IDs/filters plus separate lane/layout or
  spatial document records. A canvas should lazily decode thumbnails, bound
  viewport work and reuse attachment safety; it must not become an alternate task
  database. Standalone notes need an explicit lifecycle and ownership model.
- **Integrations/import/export:** adapters translate to validated core commands;
  define external IDs, provenance, conflict/merge and retry policy. Keep Drive
  backup, Drive incremental Sync and calendar integration separate user journeys.
- **Finance:** defer domain rules until specified; separate money/currency and
  audit semantics from task estimates. Its sensitivity does not justify adding
  encryption or cloud architecture speculatively during this audit.

### Executable extensions: realistic constraints

Flutter deferred components support Android/web code delivery, but the Android
components are compiled as part of the complete app bundle. This is a
distribution optimization, not a general API for independently built third-party
Flutter plugins. [Flutter deferred components](https://docs.flutter.dev/perf/deferred-components)

Avoid the outdated absolute claim that Dart can never load additional compiled
code: Dart 3.13 announced **experimental dynamic module linking**. An experimental
Dart capability is not evidence of a supported, stable Flutter Windows/Android
extension ABI, security sandbox or store-compliant distribution channel. Track
its evolution; require an isolated feasibility/security spike before adopting it.
[Dart 3.13 announcement](https://dart.dev/blog/announcing-dart-3-13)

Dart isolates provide separate memory/event-loop execution. That alone is not a
capability security boundary for hostile code. Native FFI plugins similarly need
an explicit trust/distribution decision. A same-user helper process with access
to database paths and credentials is also not a credible sandbox by itself.
[Dart concurrency](https://dart.dev/language/concurrency),
[Flutter native interop](https://docs.flutter.dev/interop/bind-native-code)

Google Play restricts externally downloaded executable code such as DEX/JAR/native
libraries and non-Play self-updates for Play-distributed apps. Interpreted-code
exceptions are conditional and do not make arbitrary JavaScript/Wasm execution
automatically compliant. Keep GitHub and Play distribution assumptions separate.
[Google Play device and network abuse policy](https://support.google.com/googleplay/android-developer/answer/16559646?hl=en)

A future untrusted host would need capability-scoped IPC, no direct SQLite/token
access, version negotiation, resource quotas, revocation/update policy, independent
crash isolation and OS-enforced sandboxing evaluated per platform. If that cost
cannot be justified, support trusted compiled-in integrations and declarative
templates instead. Licensing the core differently does not solve these issues.

## 9. Agent-friendly development recommendations

### Owned contracts and short documentation

Add a short module README or equivalent architecture-map entry **when its boundary
is first changed**. Pilot calendar, focus/time and sync rather than generating 17
empty documents. Each should name:

- Responsibility and explicit exclusions, public entry points and owner of data.
- Allowed dependency direction, composition exceptions and platform capabilities.
- Atomic commands, revision/identity invariants and lifecycle start/stop owner.
- Relevant test catalog key, critical tests, manual gates and deferred IDs.
- Links to canonical policy rather than copied migration/sync/testing rules.

Keep the architecture map as the index. Contracts should use stable IDs/typed
values, and contract changes should explicitly identify callers and compatibility
impact. An agent should not need to read all of `AppController` to add one view.

### Automated enforcement with a ratchet

1. Add a standard-library import check for the concrete calendar parent/child
   rule. Resolve relative and package imports; include exports. Prove it detects
   the current cycle with a small fixture. Run in the existing Python CI stage.
2. Later prohibit new domain-to-app/data/features edges. Record the two known
   Flutter-dependent domain files as explicit exceptions until deliberately
   addressed; do not generate a blanket allowlist for all future violations.
3. Check module API consumers and catalog path/test existence. Treat public
   entry points, implementation internals and composition roots differently.
4. Evolve a small change-impact map using existing `features.json` and the
   architecture map. Core/model/schema/platform changes expand to their real
   consumers; unknown paths must be surfaced for human classification rather
   than silently assigned a minimal test tier.

Do not enforce arbitrary file-length limits or ban all cross-feature imports.
Fitness checks should encode actual dependency/safety decisions, not a preferred
folder aesthetic. Local checks are useful now; GitHub enforcement remains
unobserved until `DEF-CI-CLOUD` is completed.

### Gemini-to-Codex handoff

One batch should state: exact baseline and dirty-source manifest; allowed files;
before/after behavior; preserved data/platform invariants; public contract diff;
relevant source, assertion, dependency/configuration and environment fingerprints;
tests run with raw-log locations; reused evidence and why it still applies;
unobserved/deferred acceptance; and remaining limitations. Use the existing queue,
history and ledger formats when implementation is authorized. Do not erase prior
reviews or turn an architectural proposal into an approval receipt.

### Staged testing alignment

| Changed boundary | Minimum focused verification during implementation |
| --- | --- |
| Import-only contracts / pure layout helpers | Level 1: new contract tests, affected unit/widget tests, targeted analysis and import ratchet. Reuse exact matching prior evidence for unchanged semantics. |
| Refresh/read facets | Controlled delayed-fake ordering/disposal tests and widget read-model tests. If snapshot/command ordering changes data-safety behavior, affected Level 2 checks are mandatory. |
| Repository command/CAS/transactions | Level 2: stale revision rejection, rollback including partial failures, unrelated-data preservation, mutation-group/journal correctness and Undo/Redo where affected. |
| Recurrence/alarms/history | Level 2: ordinal/end-boundary and exception identity cases, cancellations/overrides, deterministic alarm ownership, reversible history and unsupported-operation rejection. |
| Portable entities/schema/backup/encryption | Level 2: forward migration, old/current schema policy, triggers/exchange/apply, unknown reader behavior, snapshots/restore and relevant codec/key-recovery tests. |
| Native or Android adapter behavior | Relevant adapter and contract tests plus required native self-test/build or device checks for the changed behavior. Do not substitute host mocks for OS delivery/input/DPI evidence. |
| Broad integration / physical acceptance | Level 3/4 can remain recorded/deferred when unrelated; changes that directly touch an outstanding gate need an explicit impact decision. Release gates are preserved. |

Examples already available include `calendar_zoom_controller_test.dart`,
`calendar_series_integrity_review_test.dart`, `task_revision_concurrency_test.dart`,
`sync_journal_test.dart`, `time_tracking_repository_test.dart`, alarm migration/sync
tests, `task_resources_test.dart`, `android_widget_action_test.dart` and
`native_widget_service_test.dart`. These are routing examples, not an instruction
to run them all. Before any future invocation compare evidence as required by
[Testing](TESTING.md) and [Test Run Ledger](TEST_RUN_LEDGER.md).

## 10. Performance considerations

**No runtime performance defect was measured in this audit.** File size, import
counts and module names cannot establish CPU, RAM, startup or battery cost.

| Source observation | Opportunity / measurement before changing it |
| --- | --- |
| Refresh loads all 29 result entries, including optional feature data. | Measure query count/duration and refresh frequency; split bounded feature reads only after defining consistency/invalidation. |
| Many broad provider watches and coarse notifications. | Count rebuilds and frame times for affected views; introduce immutable facets/selectors where they reduce real work. |
| [Workspace](../lib/features/workspace/workspace.dart#L386) has a one-second timer with active-timer guarded rebuilds; [time dialog](../lib/features/time_tracking/time_tracking_dialog.dart#L67) has a disposed one-second timer. | Consider a narrow visible timer view; do not label these leaks. Derive elapsed time from timestamps rather than persisting every tick. |
| App controller minute heartbeat and midnight timer; root database watcher is debounced. | Preserve ownership guards and teardown. Measure idle wakeups and refresh cascades before replacing existing mechanisms. |
| Native widget, headless jobs and future modules can own background work. | Explicit start/stop/dispose ownership; module disable stops its optional subscriptions, not shared sync or alarm authority. Avoid duplicated schedulers per window. |
| Future boards/canvases/resources can grow. | Bounded SQL projections, virtualization, thumbnail/decoded-image budgets and cancellation on unmount. No eager decode of every attachment. |

For an authorized optimization, compare the same isolated representative profile
and device: cold/warm startup p50/p95, working set, idle/active CPU and wakeups,
query/refresh counts, frame/rebuild timings, native process cost and Android job
frequency. Include low-memory/16 GB host constraints and large-data fixtures.
Profile before introducing isolates, caches or package splits; specify cache
invalidation and release lifetimes. Lazy module construction can reduce work only
if its queries/listeners actually stop. Hiding a navigation item currently does
not accomplish that.

## 11. Licensing decision considerations

The current [LICENSE](../LICENSE) is MIT, copyright 2026 Hussam Alkhatib.
[CONTRIBUTING](../CONTRIBUTING.md) contains project contribution rules, but no
explicit CLA or DCO grant was identified there. This is not an ownership audit;
contributor registry metadata does not establish rights to all contributed code,
assets or dependencies.

MIT permits reuse, modification, distribution, sublicensing and sale subject to
its notice requirements. Making future development private does not retrieve
copies already distributed under their existing permissions. Existing forks and
licensed releases remain relevant. Any prospective relicensing/proprietary plan
needs rights review of contributions and retained components, and dependency,
native-library, font/icon/asset and redistribution obligations. No license change
is proposed or authorized here. [MIT license text](https://opensource.org/license/mit),
[GitHub repository licensing guidance](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository)

| Decision | Engineering implication |
| --- | --- |
| Remain open-source | Public contracts, contribution review and compatibility rules help external contributors and agents. Modular design is fully compatible with an open core. |
| Future closed-source releases | The same boundaries remain useful for maintenance and testing. Source visibility does not provide sandboxing or remove third-party obligations. |
| Open or proprietary extensions | Define SDK/API compatibility and data permissions independently from source licensing. Extensions do not require a proprietary core. |
| Mixed distribution | Keep notices, attribution and dependency/asset inventory reproducible; review legal rights before selecting commercial terms. |

Choose based on ownership, business/community goals, contribution model and
distribution obligations. Obtain qualified legal review for a licensing decision;
do not let that decision force an unnecessary architecture rewrite.

## 12. Prioritized incremental roadmap

Difficulty is relative engineering effort: S = small contained batch, M = several
coordinated batches, L/XL = cross-system design and verification. These are not
calendar estimates. Each phase can stop once its demonstrated benefit is gained;
later phases are not prerequisites for useful current development.

### Phase 0 — Protect the baseline

| Field | Plan |
| --- | --- |
| Objective / existing problem | Make boundary and test-routing drift visible before larger extraction; instructions currently do more enforcement than code. |
| Components | Architecture map, `features.json`, CI Python checks, current review manifests, calendar contracts and staged/deferred policies. |
| Proposed modification | Add one focused import ratchet, reconcile affected catalog coverage with CI and document permitted composition exceptions. Preserve exact-source review evidence. |
| Dependencies | Verified checkpoint and a concrete first boundary; GitHub activation remains a separate pending acceptance item. |
| Difficulty / risk | S / low. Avoid turning this into a blanket policy rewrite. |
| Data migrations | None. No schema, sync protocol, profile or release change. |
| Regression risks | False-positive import rules, silently skipped test routes or unintentional expansion of automatic CI cost. |
| Focused tests | Python fixture and real-source boundary checks; existing verification-helper/workflow contract tests only when their routing contract changes. No product rerun for documentation alone. |
| Acceptance | The known forbidden import fails a fixture; the intended graph passes; new paths/tests resolve; affected catalog and CI selection are explainable; baseline receipts preserved. |
| Benefit | Agents get an immediate, cheap signal when a small edit crosses an agreed boundary. |

### Phase 1 — Low-risk modularity improvements

| Field | Plan |
| --- | --- |
| Objective / existing problem | Remove demonstrated upward imports and clarify ownership without changing behavior. |
| Components | Calendar root/month/zoom; later actual consumers of shared dialogs/platform adapters; module-local documentation. |
| Proposed modification | Extract the calendar's two small shared declarations with compatibility re-exports; pilot one short module contract. Reassign other shared components only in separate, justified batches. |
| Dependencies | Phase 0 ratchet and existing caller/test inventory. |
| Difficulty / risk | S–M / low, provided import changes do not alter gestures or state lifetimes. |
| Data migrations | None; preserve enum names, preference serialization and public symbol access. |
| Regression risks | Broken imports/exports, accidental enum/formula change and moving platform initialization with a file. |
| Focused tests | Contract unit tests, existing zoom and month-capacity tests, targeted analysis and boundary check. UI smoke evidence only if behavior changes. |
| Acceptance | Calendar SCC removed; lower-level children do not import root; old API imports still work; tests retain their assertions. |
| Benefit | Smaller review surface and independently testable leaf logic; establishes a reusable incremental pattern. |

### Phase 2 — Core domain and infrastructure boundaries

| Field | Plan |
| --- | --- |
| Objective / existing problem | Reduce positional refresh and broad concrete persistence access while retaining atomic safety. |
| Components | `AppController.refresh`, consumer reads, `LifeRepository`, database transaction groups, sync runtime/platform capability wiring. |
| Proposed modification | Introduce a typed refresh snapshot first. Establish ordering semantics with delayed fakes before any coalescing/generation guard. Add narrow read/atomic-command ports for real consumers, delegating to existing repository implementation; keep the facade for compatibility. |
| Dependencies | Characterized command/refresh behavior and Phase 0 safety checks; enumerate cross-operation transactions and history consumers before extraction. |
| Difficulty / risk | M–L / medium to high around concurrent publication and transaction boundaries. Separate typed-result cleanup from behavioral concurrency changes. |
| Data migrations | None intended. Any discovery requiring a schema/protocol change becomes a separately reviewed task. |
| Regression risks | Stale UI, missing refresh invalidation, lost mutation groups, split atomic commands, changed CAS/conflict/Undo behavior, leaked subscriptions. |
| Focused tests | Delayed/overlapping read tests, typed mapping and dispose tests; affected Level 2 rollback/CAS/journal/history tests whenever writer semantics are touched. |
| Acceptance | No positional feature result casts in the extracted path; out-of-order behavior defined/tested; command rollback and mutation grouping unchanged; selected feature can use a fake port without full application startup. |
| Benefit | Safer changes to one read/command boundary and clearer dependency direction without replacing working persistence. |

### Phase 3 — Feature-module isolation

| Field | Plan |
| --- | --- |
| Objective / existing problem | Optional features currently share eager loads and broad notifications; hidden navigation is not lifecycle control. |
| Components | Start with one habits/goals or time read facet, then reports and other high-change consumers; shell navigation and module lifecycle owner. |
| Proposed modification | Give one feature an immutable read model, narrow commands and scoped subscriptions; lazy-load its data when appropriate. Define visible/enabled/available states and disposal. Keep shared record/sync infrastructure alive. |
| Dependencies | Phase 2 ports and explicit refresh/invalidation semantics; no simultaneous multi-feature state-management rewrite. |
| Difficulty / risk | M–L / medium. Isolate one feature before repeating the pattern. |
| Data migrations | None initially; disabling preserves stored records and portable-table support. |
| Regression risks | Stale feature state after sync/restore, lost midnight updates, orphan listeners/timers, accidental data deletion or cross-device incompatibility. |
| Focused tests | Mount/unmount/re-enable, sync/local invalidation, dispose/cancel, midnight/time transitions and corresponding widget tests; Level 2 only for touched critical behavior. Compare targeted resource metrics if claiming optimization. |
| Acceptance | Feature works with a fake contract; disabled UI releases owned work; existing data round-trips; shared sync/alarms remain functional; no new import-rule exceptions. |
| Benefit | Optional modules become actual lifetime/test boundaries instead of just folders or sidebar switches. |

### Phase 4 — Extension and workflow foundations

| Field | Plan |
| --- | --- |
| Objective / existing problem | Future customization needs stable commands and module metadata, but no current need justifies a full executable plugin host. |
| Components | Existing saved views/navigation/theme validation, Quick Add/actions, compiled-in feature registration and one concrete cross-module workflow. |
| Proposed modification | Add only needed stable module/command IDs and typed schemas. Prototype a manual declarative workflow over built-in commands with validation, bounds, error results and history; no downloaded code loader. |
| Dependencies | At least two real command consumers and settled identity/permission/execution ownership rules. |
| Difficulty / risk | M–L / medium; rises to high for unattended or external side effects. |
| Data migrations | Metadata-only registration may need none. Durable workflow definitions/history require a separately designed forward migration, backup and sync/locality policy before implementation. |
| Regression risks | Duplicate cross-device execution, privilege escalation, recursive workflows, unbounded logs, partial external effects and unsafe retry. |
| Focused tests | Schema/version validation, capability denial, module absence, cycle/rate/resource limits, cancellation, idempotency and failure recovery; Level 2 for durable writes/journal/backup changes. |
| Acceptance | A useful manual workflow succeeds through existing safe commands; invalid/unauthorized definitions fail predictably; retries do not duplicate writes; definitions and device receipts have explicit ownership. |
| Benefit | Reusable customization seam without committing the product to an expensive third-party runtime. |

### Phase 5 — Advanced optional modules

| Field | Plan |
| --- | --- |
| Objective / existing problem | Boards/canvases/notes, multi-task focus, multiple reminders and integrations exceed some present ownership/cardinality contracts. |
| Components | Typed task projection/resources; new spatial/note records if required; focus/time and alarm tables; native/Android adapters; sync/backup codecs. |
| Proposed modification | Implement one specified product capability at a time. Reuse core IDs and commands. Design focus membership/allocation and alarm instance identity explicitly. Add typed feature records rather than generic EAV/plugin SQL. Finance and executable extensions remain separate optional decisions. |
| Dependencies | Proven module lifecycle/contracts, user-facing semantics, compatibility policy and feature-specific threat/resource model. |
| Difficulty / risk | L–XL / high for persistence, alarms, native parity or external effects. A board-only presentation slice can be smaller; do not bundle these features. |
| Data migrations | Likely for durable notes/canvas/session membership/multiple alarms. Require compatible forward migration, old-client policy, journal allowlist, restore validation and native version gates as applicable. |
| Regression risks | Duplicate elapsed time/alarms, dropped exceptions/resources, unsupported incoming entities, partial restore, memory growth and OS delivery discrepancies. |
| Focused tests | Feature invariants; migrations/CAS/rollback; journal/exchange/old-reader tests; backup/restore; alarm recurrence/history; native parity and required OS acceptance; realistic large-data performance for canvases. |
| Acceptance | Existing profiles upgrade safely; no temporal meaning changes; disabled module data survives sync/restore; platform capability limits are visible; no performance claim without measured evidence. |
| Benefit | Product growth consumes stable boundaries instead of expanding a universal controller or inventing a parallel data system. |

## 13. First recommended Gemini implementation batch

**Batch: remove the calendar root/child import cycle and enforce that boundary.**
This is the best initial step because the dependency problem is concrete, the
shared API consists of two small declarations, and the change can be verified
without database, sync, recurrence or native modifications. It demonstrates
modularity by dependency direction, rather than by renaming folders.

### Exact inspection and change scope

Inspect first:

- [calendar_view.dart](../lib/features/calendar/calendar_view.dart#L29):
  `CalendarMode` and `monthEntryCapacity`, imports of month/zoom, existing callers.
- [calendar_month_view.dart](../lib/features/calendar/calendar_month_view.dart#L5)
  and [calendar_zoom_controller.dart](../lib/features/calendar/calendar_zoom_controller.dart#L1):
  their upward imports and use of those two declarations.
- [calendar_zoom_controller_test.dart](../test/calendar_zoom_controller_test.dart)
  and [round3_calendar_test.dart](../test/round3_calendar_test.dart#L16): existing
  imports and capacity assertions, plus the calendar routing/CI Python steps.

Proposed allowlist, **at most eight files**, for a subsequent authorized task:

| File | Proposed action |
| --- | --- |
| `lib/features/calendar/calendar_contracts.dart` | New pure Dart home for the two declarations, with exact current behavior. |
| `lib/features/calendar/calendar_view.dart` | Import the contract; re-export only `CalendarMode` and `monthEntryCapacity` so existing callers/tests keep working. |
| `lib/features/calendar/calendar_month_view.dart` | Import the contract instead of the root. |
| `lib/features/calendar/calendar_zoom_controller.dart` | Import the contract instead of the root. |
| `test/calendar_contracts_test.dart` | New focused tests of enum/API and exact capacity boundaries without importing the root widget library. |
| `tools/test_architecture_boundaries.py` | New stdlib check with fixtures for relative/package import/export edges and the real source; enforce the two child-to-root prohibitions and contract purity. |
| `.github/workflows/ci.yml` | Run the cheap Python rule and focused contract test within existing CI conventions. |
| `tools/dev/features.json` | Route the new contract test with calendar. Do not broaden this batch into general catalog cleanup. |

Keep the formula verbatim: row height `32.0 * textScale.clamp(1.0, 2.0)`, subtract
`34`, floor and clamp to `0..30`; preserve enum order/names `day`, `week`, `month`.
The compatibility export must not introduce a reverse dependency. Leave
`CalendarScrollPhysics`, gestures, scrolling, recurrence, alarm/history commands,
preferences format and visible behavior untouched. Do not move all calendar
models, inject a new controller framework or extract a package in this batch.

### Focused verification and acceptance

1. Demonstrate the guard rejects the old forbidden edges using an in-memory
   fixture, then passes the resulting source. Check resolved paths rather than a
   fragile raw substring match; reject Flutter/app/data imports in the pure file.
2. Test enum names/order and capacity at short/normal/tall cells, clamp limits and
   text scales below/within/above `1..2`. Preserve the existing assertions.
3. Run only the new contract test, existing zoom controller test and existing
   `round3_calendar_test.dart` test named
   `month capacity grows with height and shrinks with text scale`, plus targeted
   analysis and the Python check. Consult the ledger first for any reusable
   matching evidence. Do not run the full mixed repository/widget file merely to
   cover that one unchanged capacity assertion.
4. Acceptance: the three-library SCC is gone; month/zoom never import the root;
   the pure contract is independently importable; existing public imports still
   compile; names/formula and visible behavior are unchanged.
5. Scope guard: no SQLite/schema/sync/native/profile/version changes and no
   gesture-semantic edits. Such a discovery requires a separate task with its
   affected Level 2 checks, rather than quietly expanding this batch. No release
   build is justified for a verified import-only extraction.

Relative difficulty **S** and risk **low**. The deeper controller/transaction
work is higher-value eventually but has a much larger behavioral verification
surface, so it should follow this small enforceable precedent. This batch is a
proposal only; nothing in it has been implemented by this audit.

## 14. Risks and unresolved architectural questions

### Decisions needed before larger changes

1. What are the exact read-consistency and concurrent-refresh publication
   guarantees? Characterize them before introducing granular caches or guards.
2. Which first optional module should genuinely stop work when disabled, and
   which background responsibilities must remain shared for data safety?
3. Does multi-task focus allocate elapsed time to one active task, divide it, or
   record unattributed session time? What happens on membership/ownership change?
4. How should multiple reminders interact with current deterministic alarm IDs,
   recurrence exception moves, history, native companion and older devices?
5. What is the upgrade policy for a device that receives a new module's portable
   entity? Current unknown-entity rejection cannot be wished away by hiding UI.
6. Are separate focus windows in-process surfaces, or separately launched
   processes? Who owns profile state, timer/sync work and IPC commands?
7. Which concrete workflow earns the first declarative implementation? What
   device owns execution, and what capabilities require user authorization?
8. Is external executable code genuinely required beyond compiled-in modules and
   validated configuration? If so, which platforms/distribution channels and
   sandbox guarantees are acceptable?
9. What contribution/asset/dependency rights are available for any future license
   decision? No ownership conclusion is implied by this report.

### Existing acceptance limitations remain

The [review queue](AI_REVIEW_QUEUE.md) records completed independent local code
reviews, not completion of all platform or release acceptance. CAL-01 limitations
remain. INFRA-01 is **APPROVED AFTER REPAIRS — local implementation only**, with
its reviewed manifest/fingerprint preserved in the [INFRA receipt](INFRA_CODEX_REVIEW_2026_11_14.md).
This audit verifies the requested Git checkpoint, not a new full reconstruction
or rerun of every historical review manifest.

All eight [deferred verification items](DEFERRED_VERIFICATION.md#L41) remain
pending: `DEF-CAL-DST`, `DEF-DRV-OAUTH`, `DEF-AND-16K`, `DEF-WIN-PKG`,
`DEF-WIN-WIDGET`, `DEF-AND-WORKFLOW`, `DEF-CAL-INPUT` and `DEF-CI-CLOUD`.
No fresh real-account exchange, device job/alarm, packaging, mixed-DPI/input or
hosted CI evidence is claimed. Follow the staged policy when future work affects
one of these areas; this document does not waive release gates.

### Instructions, skills and evidence actually used

Repository instructions/references consulted for this audit:

- [AGENTS](../AGENTS.md), [Codex workflow](CODEX_WORKFLOW.md),
  [Architecture map](ARCHITECTURE_MAP.md), [Architecture](ARCHITECTURE.md),
  [Development](DEVELOPMENT.md), [Testing](TESTING.md),
  [Test Run Ledger](TEST_RUN_LEDGER.md), [Deferred verification](DEFERRED_VERIFICATION.md)
  and [Release](RELEASE.md), with relevant sections rather than a full docs crawl.
- [Customization](CUSTOMIZATION.md), [review queue](AI_REVIEW_QUEUE.md),
  [review history](AI_REVIEW_HISTORY.md), [calendar receipt](CALENDAR_CODEX_REVIEW_2026_11_14.md),
  [INFRA receipt](INFRA_CODEX_REVIEW_2026_11_14.md),
  [Contributing](../CONTRIBUTING.md), [Security](../SECURITY.md) and [License](../LICENSE).
- Canonical [Todorbit Engineering Quality](../.agents/skills/todorbit-engineering-quality/SKILL.md),
  including relevant persistence/data-safety, cross-platform, profiling and
  agent-efficiency guidance; [Todorbit Regression](../.agents/skills/todorbit-regression/SKILL.md);
  [Ultimate UI/UX](../.agents/skills/ultimate-ui-ux/SKILL.md) for scoped lifecycle,
  platform and customization experience analysis. This was not a rendered UI or
  complete accessibility audit.
- Installed Flutter architecture skill at
  `C:/Users/User/.codex/plugins/cache/dart-flutter/dart-flutter/1.0.7/skills/flutter-apply-architecture-best-practices/SKILL.md`:
  applied its separation/testability principles without imposing another DI or
  state-management framework. No dedicated installed security or Git-discipline
  skill was found; repository safety rules and the Engineering Quality guidance
  supplied those constraints. No skills/dependencies were installed.

Official external sources are linked at the specific extension/licensing claims.
Recommendations and threat-model judgments are this audit's architectural
assessment, not guarantees made by those sources.

### Verification and preservation record

- Executed: read-only Git/source/document inspection, tracked-source lexical
  census/import-cycle analysis, and report-only path/anchor/whitespace checks.
- Reused: existing calendar and infrastructure review records for their documented
  conclusions and limitations; test ledger for evidence-routing policy. No old
  pass is represented as a newly executed product test or as proof of future
  refactors.
- Not executed: Flutter/Dart product tests or analyzer, native/Android builds,
  account/device/manual acceptance, dependency resolution or performance runs.
  There is no changed product code to validate; documentation checks suffice.
- Preserved: requested HEAD/branch, index and tracked worktree; both original
  untracked storage documents, application data, review history and all release
  artifacts. Only this report was created. Progress and the test ledger were not
  edited because the task explicitly authorizes only the architecture report.
