# Architecture

## Start here

For a specific change, begin with the compact [feature index](ARCHITECTURE_MAP.md).
This document owns deeper subsystem boundaries, runtime realities, and startup behavior.

Android uses the same schema/repository/controller with a separate touch shell
under `lib/features/mobile/` and device adapters under `lib/platform/android/`.
The native Android surfaces consume bounded projections; they never write or
migrate SQLite. [Android parity, setup and acceptance](ANDROID.md) tracks device
evidence separately from Windows and widget-test results.

Windows Calendar uses `CalendarView` with interactive time columns. Android
Calendar uses `MobileCalendar` with a date selector and agenda. Both use
`EventEditor` and display formatters in `calendar_presentation.dart`.
Presentation has no ownership over recurrence, timeline placement or writes.
See the [Calendar guide](INTERACTIVE_CALENDAR.md).

Focus routes from both workspace shells into the shared `FocusWorkspace`.
Its display tick and the compact timer tick rebuild their own surfaces.
`AppController` and the time repository continue to own lifecycle, recovery
and work accounting. Shared Habits and Goals views project the existing
recurrence and progress owners through `AppController`.

Settings uses the Windows hub and the Android settings route with shared forms.
Sync status presents the controller snapshot. The repository's resolution
projection owns both the conflict count and the review contents. The
Windows widget and Android RemoteViews render their published palettes,
with native fallbacks before profile colors arrive.

Android widget completion uses a one-use native capability carrying the task
UUID, expected revision and desired state. The mobile shell waits for unlock
and active editors before applying it through the shared controller/repository.
It opens the app; the projection worker remains read-only. Native projection
publication and widget rendering run on a serialized worker, with `goAsync`
receiver lifetimes. [Android UI/widget acceptance](ANDROID_UI_REDESIGN.md)
distinguishes launcher observations from native render-window checks.

Current source is schema **29** (`AppDatabase.currentSchemaVersion = 29`,
compatible schemas `{26, 27, 28, 29}` with additive `task_resources` table and
sync capture triggers, retaining additive native task and event alarms from schema 28,
additive event-project and named-checklist relationships from schema 27, and immutable
schema-26 causal Sync history). This map owns subsystem discovery; commands
live in [Testing](TESTING.md), setup in [Development](DEVELOPMENT.md), and
packaging/publication in [Release](RELEASE.md). Paths below are repository-relative.

Flutter startup (`lib/main.dart`) applies pending restores and the explicit
migration/verified-backup gate before opening Drift, then provides the shared
Riverpod `AppController` to feature UI. `lib/driver_main.dart` enables the debug
Driver extension only. `windows/runner/` owns native activation, resource/file
channels and the compatibility `--widget` launcher.

```text
features + shared controls -> AppController -> LifeRepository + part files -> Drift/SQLite
        |                         |                 |
        +-> profile JSON stores --+                 +-> pure domain calculations
        +-> NativeWidgetService -> Windows runner / profile-scoped pipe
                                      -> one .NET companion -> Tasks + Calendar HWNDs
```

`LifeRepository` is one Dart library split with `part` files, not a set of
independent repositories. The native writer is a separate, restricted boundary.
Check both readers/writers when changing a shared model, schema or profile format.

Task `updated_at` is also a persisted concurrency token. Every existing-task
writer advances it beyond the preceding value even with a frozen/coarse or
backward clock. Flutter retains the exact stored text as `LifeTask.revision` for
legacy native timestamp compatibility. Task edits use an expected-token SQL CAS;
completion revalidates state and token inside its transaction and keeps recurrence
advancement in that transaction. Duplicate desired completion states do not write.
Windows widget commands carry their displayed revision, not just an ID. Actual
completion time is separate from the logical revision. Schema stays at 29 and
the backup format is unchanged. See [task revision safety](TASK_REVISION_SAFETY.md).

---

## Architectural Realities & Layer Boundaries

Todorbit enforces strict separation of concerns across four primary software layers:

```text
[ Presentation: lib/features/ ]
        │
        ▼ (Riverpod selectors & actions)
[ Application Orchestration: lib/app/ ]
        │
        ├──────────────────────────────┐
        ▼                              ▼
[ Pure Domain: lib/domain/ ]   [ Persistence / Data: lib/data/ ]
```

### 1. Layer and Feature Boundaries
- **Presentation (`lib/features/`)**: Screens, dialogs, sheets, and modular feature views. Leaf feature components must never depend on sibling leaf components. Cross-feature coordination occurs via explicit contracts in `lib/features/shared/` or callback parameters:
  - `SyncStatusButton` (ARCH-03) communicates via explicit callback signatures (`SyncOpenSettingsCallback`, `SyncOpenConflictsCallback`) without direct dependency on `settings/sync_settings_page.dart` or `settings/sync_conflicts_dialog.dart`.
  - Calendar and Workspace isolation (ARCH-04): `lib/features/calendar/` and `lib/features/workspace/` maintain zero leaf-level cross-imports. Reusable editor contracts (`EditorNavigationController`) reside in `lib/features/shared/unsaved_editor_guard.dart`. `session_editor.dart` is housed in `lib/features/scheduling/session_editor.dart` (with a backwards-compatible re-export in calendar for existing callers).
- **Application Orchestration (`lib/app/`)**: `AppController` coordinates presentation state and handles user actions. It interacts with domain calculators and delegates data operations to `LifeRepository`.
- **Domain Layer (`lib/domain/`)**: Pure business logic, recurrence calculations, scheduling models, and immutable domain entities. Files under `lib/domain/` must remain pure Dart without dependencies on `package:flutter/`, `lib/app/`, or `lib/data/` (with narrowly scoped legacy adaptors `appearance.dart` and `hotkeys.dart` as the sole allowable exceptions).
- **Persistence & Data Layer (`lib/data/`)**: SQLite access managed exclusively via Drift and `LifeRepository`. Contains schema definitions, forward migrations, and incremental Google Drive sync infrastructure.

### 2. Repository Transaction and Lifecycle Encapsulation (ARCH-07)
- Presentation (`lib/features/`) and orchestration (`lib/app/`) code must never directly initiate raw SQLite transactions (`.db.transaction`) or close the database (`.db.close()`).
- All multi-record mutations are encapsulated behind composite repository methods ensuring SQLite transaction atomicity, CAS tokens, and `sync_mutation_groups` grouping:
  - `LifeRepository.addSubtaskWithComposition`: atomically persists child tasks, checklist items, checklist groups, and draft resources.
  - `LifeRepository.addTaskWithComposition`: atomically creates task rows, initial checklists, child tasks, and resources.
  - `LifeRepository.addRecurringTaskWithComposition`: atomically binds recurring rules, progressive plans, checklist groups, and attachments.
  - `LifeRepository.addGoalWithComposition`: atomically saves goals and binds entity links.
  - `LifeRepository.commitConfirmedImport`: revalidates the reviewed create-only
    plan under the writer transaction, writes normal planner and capture rows,
    and commits a device-local retry receipt. The [Smart Import coordinator](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-1-implementation-and-preview-handover)
    owns isolated draft edits and post-commit refresh. The [preview route](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-2-implementation-and-adapter-handover)
    attaches both panes to that coordinator and supplies foreground access to
    draft checkpoint writes and the confirmed transaction. The [v1 intake boundary](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-3-implementation-and-tdat-handover)
    normalizes bounded files offline and binds delivery to the active,
    unlocked profile before opening the preview.
- `LifeRepository.db` is strictly marked `@visibleForTesting`.
- Database closing for updater execution is encapsulated behind `LifeRepository.close()` and `AppController.closeDatabase()`.

### 3. Concurrent Typed Refresh Loading (ARCH-05)
- `AppController.refresh()` uses `AppRefreshSnapshot` to strongly type the 29 concurrent database queries, eliminating fragile positional indexing (`Future.wait<Object?>` positional array lookups) while retaining identical query concurrency, ordering, and state notification semantics.
- Result mapping is validated and protected by `test/app_controller_refresh_mapping_test.dart`.

### 4. State Encapsulation & Rebuild Optimization (ARCH-06)
- In-memory domain collections on `AppController` are exposed via `UnmodifiableListView` and `UnmodifiableMapView`, preventing external mutations from bypassing invalidation caches or change notifications.
- Root widgets in `lib/main.dart` employ scoped Riverpod selectors (`ref.watch(appControllerProvider.select((c) => c.property))`), eliminating app-wide rebuild cascades on task ticks, navigation changes, or focus sessions.
- High-frequency periodic tickers (such as the 1-second active timer clock) are isolated inside self-contained widgets (`CompactTaskTimerBadge`), eliminating full-shell `setState()` thrashing in `WorkspaceState`.

### 5. Preference-Driven Modular Monolith Visibility (ARCH-08)
- Built-in features (Habits, Goals, Time Tracking, Alarms, Reports, Templates, Scheduling, Trash) reside in the modular monolith to guarantee relational integrity, zero data loss, and protocol sync safety (`portableSyncTables`).
- Dynamic runtime unloading of database tables or sync schemas is unsound because it breaks cross-feature calculations (e.g. Goal progress depending on Habits, Reports aggregating time and habits) and remote sync parity.
- Modular feature visibility is driven safely through user preferences (`hiddenNavigation`), allowing modules to be shown or hidden from UI navigation without modifying database schemas or compromising sync durability.

---

## Subsystem Catalog

Developer runtime automation lives in TDAT outside the app. It drives a trusted
isolated artifact through OS accessibility or explicit foreground input, and
reads synthetic profile evidence directly. [Application automation](APPLICATION_AUTOMATION.md)

| Subsystem / purpose | Main implementation and dependencies | Tests / constraints |
| --- | --- | --- |
| Shell, tasks, projects, categories | `lib/features/workspace/`, `lib/app/app_controller.dart`, `lib/domain/models.dart`, `lib/data/life_repository.dart` | `test/workspace_test.dart`, `test/repository_test.dart`; controller is shared across feature views. |
| Shared controls and themes | `lib/features/shared/`, `lib/main.dart` theme construction, `lib/domain/appearance.dart`, `lib/data/appearance_preference_store.dart`; native `WidgetSurfaces.cs` and `WidgetSettings.cs` under `experiments/widget-shell-probe/` | `test/theme_customization_test.dart`, `test/window_theme_test.dart`; validated palette roles must work in light/dark/native paths. [Theming](THEMING.md). |
| SQLite, migrations and profile identity | `lib/data/app_database.dart`, `lib/data/profile_paths.dart`, `lib/data/migration_gate.dart`, repository part files | `test/database_initialization_test.dart`, `test/migration_gate_test.dart`, `test/profile_isolation_test.dart`; Drift background isolate, explicit transactional SQL, WAL/foreign keys. No reset fallback. |
| Calendar and scheduling | `lib/features/calendar/`, `lib/features/scheduling/`, `lib/domain/scheduling_engine.dart`, `lib/domain/recurrence.dart`, `lib/data/event_repository.dart`, `lib/data/series_edit_repository.dart` | `test/calendar_improvements_test.dart`, `test/event_recurrence_test.dart`, `test/series_edit_repository_test.dart`, `test/scheduling_repository_test.dart`; date-only plans differ from UTC intervals. [Scheduling](features/scheduling.md). |
| Habits, goals, actual time, reports | Matching directories in `lib/features/`, models in `lib/domain/`, `habit_repository.dart`, `goal_repository.dart`, `time_repository.dart`, `reports_repository.dart` in `lib/data/` | Matching `test/habits_repository_test.dart`, `test/goals_repository_test.dart`, `test/time_tracking_repository_test.dart`, `test/reports_test.dart`; actual work never implies task completion. |
| Composition, resources, templates, saved views, Trash | `lib/features/workspace/`, `lib/features/templates/`, `lib/features/search/`; `task_composition_repository.dart`, `task_resource_repository.dart`, `template_repository.dart`, `saved_view_repository.dart`, `trash_repository.dart` in `lib/data/` | Matching `test/task_composition_test.dart`, `test/task_resources_test.dart`, `test/template_repository_test.dart`, `test/saved_views_test.dart`, `test/trash_repository_test.dart`; preserve identities, stale-edit checks and links. |
| Flutter presentation | `lib/features/shared/app_theme.dart`, `app_spacing.dart`, `app_task_row.dart` and the Windows/Android workspace shells | [Design system](UI_DESIGN_SYSTEM.md). The controller projects Today events from the existing filtered window. The editor width uses device-local appearance JSON. |
| Settings and portability | `lib/features/settings/settings_hub_dialog.dart`, `lib/features/settings/settings_transfer.dart`, `lib/data/*_store.dart`, `lib/domain/task_view_preferences.dart` | `test/settings_hub_test.dart`, `test/settings_transfer_test.dart`; choose SQLite vs profile JSON from neighboring settings, define portable/device-only behavior explicitly. [Customization](CUSTOMIZATION.md). |
| Desktop widgets and preview IPC | `lib/features/widget/native_widget_service.dart`, `widget_edit_session.dart`, `lib/features/settings/widget_settings_page.dart`, `lib/domain/widget_configuration.dart`, `lib/data/widget_configuration_store.dart`; companion `Program.cs`, `WidgetCommandServer.cs`, `NativeWidgetPreview.cs` | `test/native_widget_service_test.dart`, `test/widget_edit_session_test.dart`, `test/widget_configuration_test.dart`; one profile-scoped process/pipe, two independent HWNDs. [Native checklist](windows-widget.md). |
| Native rendering and calendar data | `experiments/widget-shell-probe/`: `LifeManagerWidget.cs`, `CalendarWidget.cs`, `CalendarWidgetLayout.cs`, `WidgetCalendarRepository.cs`, `LifeManagerWidgetRepository.cs`, `WidgetEdgeSnap.cs` | Native `*SelfTest.cs`, `--self-test`, `--lifecycle-self-test`; never migrate/create SQLite. Bounded date grid, extra height goes to agenda; preserve saved geometry and legacy settings. |
| Privacy, notifications and startup | `lib/app/privacy_manager.dart`, `lib/data/privacy_store.dart`, `lib/data/notification_repository.dart`; native `PrivacyState.cs`, `StartupRegistration.cs`, reminder code in `LifeManagerWidget.cs` | `test/privacy_test.dart`, `test/notification_repository_test.dart`, native self-test; UI lock is not encryption; claims record attempted display, not receipt. |
| Local backup/restore and import/export | `lib/data/backup_service.dart`, `lib/data/life_repository.dart`, `lib/features/settings/backup_dialog.dart` | `test/backup_service_test.dart`, `test/import_export_test.dart`; verified SQLite snapshots, staged restore before Drift, Before restore snapshot and no silent replacement. |
| Optional Drive snapshots | `lib/data/cloud/`: `cloud_backup_service.dart`, `cloud_backup_codec.dart`, `cloud_storage_provider.dart`, `google_drive_auth.dart`, `google_drive_provider.dart`; `lib/features/settings/backups_cloud_page.dart` | `test/cloud/`; reuses local backup, encrypted portable manifest; tokens/PIN/device controls stay local. Independent from incremental sync. [Drive format/setup](GOOGLE_DRIVE_BACKUP.md). |
| Updates and distribution | `lib/data/software_update_service.dart`, `update_helper_launcher.dart`, `lib/features/settings/software_updates_page.dart`, `tools/update-helper.ps1`, `tools/build-*.ps1`, `installer/`, `.github/workflows/windows-ci.yml` | `test/software_update_service_test.dart`, `test/update_helper_launcher_test.dart`, PowerShell harnesses in [Testing](TESTING.md); keep AppId, paths, version/asset names, hash and rollback checks. |

---

## Cross-Boundary Constraints & Operational Rationale

The Tasks Widget and Calendar Widget share the existing native companion,
profile-scoped mutex/pipe, reminder service and startup registration. Each is
an independently visible Explorer child HWND. Flutter edits the typed,
version-1 `WidgetConfiguration` model through profile-local
`widget-tasks-configuration.json` and `widget-calendar-configuration.json`.
Atomic file replacement keeps each saved configuration complete. Task geometry,
view and legacy startup preference remain in `widget-settings.json`; Calendar
geometry uses `calendar-widget-settings.json`. Legacy opacity and layout lock are
read deterministically without rewriting existing geometry or startup choices.
Widget appearance/layout and per-kind preset libraries are portable through
settings transfer and backups. Enabled state, layout lock, geometry and startup
remain device-local. See [widget upgrade](WIDGET_SETTINGS_UPGRADE.md).

Widget customization keeps a committed baseline and an unsaved draft.
`life_manager/widget_preview` sends bounded, ordered JSON envelopes directly to
the established native pipe; preview never starts a process or saves files.
Native per-host leases expire after eight seconds without a heartbeat and restore
the current saved file. Both sides reconcile properties against the baseline so
independent native-menu saves survive; a newer same-property saved edit wins.
Apply advances the baseline without closing, Cancel ends the lease, and normal
dirty closure offers Save/Discard/Continue. Shared Apply rolls back its first
file if the second save fails; it is not a crash-atomic two-file transaction.
Calendar has one bounded month grid above a continuously scrollable agenda.
Date geometry follows the month's 4/5/6-week shape; extra height expands the
agenda. Companion snapping uses physical screen bounds, with same-DPI physical
dimensions and logical fallback stored only in each widget's local geometry file.

Optional support opens one source-defined PayPal.Me destination through the
existing Windows resource channel. The repository claims a profile-local
`support-introduction.json` receipt for the brief first-use highlight. This
device-local receipt is not a settings-transfer/cloud field; payment URLs are
never read from theme metadata, preferences, backups or remote configuration.

Native calendar projection reads the existing repository/schema without migration
or new calendar tables. Planned dates, work sessions and fixed-event occurrences
remain separate item types. Event dates reuse the native reminder recurrence
matcher, including nominal-date exceptions and generation boundaries. Calendar
content and week-start preferences come from the existing profile preferences.
`--edit-widget tasks|calendar` goes through the runner's existing single-window
activation channel to Settings > Widget and the correct draft editor.

Google Drive backups are an optional layer under `lib/data/cloud/` and Settings > Backups & Cloud. `CloudStorageProvider` abstracts remote objects; Google OAuth and secure token storage are separate from Drive HTTP operations. `CloudBackupService` reuses `BackupService` for SQLite-safe snapshots and staged restore, while `CloudBackupCodec` encrypts a versioned portable manifest with AES-256-GCM and a passphrase-derived key. The manifest includes the existing shareable settings JSON; OAuth tokens, PIN policy and device-only controls remain local. Full restore applies portable personalization after the database opens/migrates and before the opened receipt. Settings-only restore reuses selective settings transfer. Snapshot creation remains explicit and cloud history is not automatically pruned. See `GOOGLE_DRIVE_BACKUP.md` for format limits, setup, portability and verification boundaries.

Incremental sync is enabled through the Sync button or Settings > Sync.
New workspaces default to Standard mode without an extra password; optional private
setup wraps a random AES-GCM workspace key with an Argon2id passphrase. Bounded
protocol-2 workspace documents identify mode/schema before credential prompts;
legacy protocol-1 encrypted data keeps its original recovery-code path. Existing
workspace conversion and passphrase rotation are explicitly unavailable pending a
safe generation/fencing protocol; see [implementation limits](SYNC_OPTIONAL_ENCRYPTION.md). Schema
26 retains immutable causal operations and transaction groups for 42 portable
tables, including allowlisted preferences and explicit timer ownership. SQLite
capture includes legitimate native writers; remote apply suppresses capture and
recurrence side effects inside the same writer transaction. Exact visible
intervals preserve unresolved causal holes. Receiving history never establishes
user acknowledgement. Managed bytes are validated before selected application.

`SyncController` and `SyncEngine` coordinate pairing, a bounded immutable outbox,
Drive change cursors, lease ownership, retries and atomic incoming application.
The consolidated review retains competing heads and checks actual relational
consequences before accepting decisions. Restored databases are quarantined;
explicit reconciliation retains pre-restore facts and uses a fresh device and
an authenticated restore-intent group. Android constrained jobs and the existing
Windows companion invoke the same bounded headless engine. Workers never migrate,
restore or unlock profiles. Credentials stay in OS-protected profile storage.
Foreground opportunities are throttled; active polling and debounced committed
changes share the engine. Local-change scheduling checks pending journal entries
so file notifications from leases/cursors and remote projection do not feed back
into network jobs. Conflict decisions remain journal operations, including when
recorded offline; background attention uses a badge without modal navigation.
See the [sync guide](GOOGLE_DRIVE_SYNC.md) and
[current verification boundary](SMART_SYNC_REDESIGN.md).

The integrated Windows widget is a separately packaged .NET companion,
implemented in `experiments/widget-shell-probe` and published beside
`Todorbit.exe` as `TodorbitWidget.exe`. Its persistent displays are owner-drawn
native HWNDs created directly as Explorer `SHELLDLL_DefView` children, while
keyboard entry uses short-lived activated WinForms top-level surfaces. This avoids
both shell-child Flutter focus and post-paint WinForms reparenting. A
narrow native repository reads and writes only task fields already owned by
schemas v4 through v25, validates the schema before opening, uses UUIDs/UTC timestamps and
transactions, rejects stale edits, and never creates or migrates the database.
A named-pipe command boundary lets Flutter show, hide, toggle, refresh, open
Quick Add, select Today/Inbox/All Tasks/Upcoming, or close the single native
instance. Both processes use debounced filesystem events on the SQLite database/WAL rather than polling.
The companion owns its tray lifecycle, persists geometry/view separately from
the shared appearance preference, clamps placement to connected monitors, and
makes bounded recreation attempts if Explorer destroys its child HWND. Explorer hosting remains an undocumented compatibility dependency and its diagnostics are retained.

`Todorbit.exe --widget` is a compatibility entry point that launches the
packaged native companion and exits before creating a Flutter engine. The known
broken Flutter desktop-child implementation is reachable only through the
explicit diagnostic flag `--legacy-flutter-widget`; normal application and
widget controls never select it. The native companion is also directly
launchable as `TodorbitWidget.exe --widget`.

Data integrity: foreign keys on, WAL, indexed common filters, schema versioning, and transactions for related writes. Date-only values use local calendar dates (`YYYY-MM-DD`); instants use UTC ISO 8601.

Optional UI privacy is owned by `PrivacyManager` and a per-user policy outside
SQLite. The PIN verifier uses PBKDF2-HMAC-SHA256 and a persisted wrong-attempt
delay. Flutter renders only the lock shell while locked. The native companion
independently reads the policy and a five-second session bound to a live main
app PID; it suppresses task reads, edits, and painting when the session is
missing or invalid. The companion resolves the process `APPDATA` environment
variable, matching Flutter's isolated-profile and production data paths.
This boundary does not encrypt SQLite or protect against filesystem access.

Before backup or opening Drift, startup reads the existing SQLite schema with
a read-only connection. Older schemas require an explicit upgrade choice;
approval then enters the existing verified Before upgrade backup and migration
path. No migration is attempted when the user exits from that choice.

`BackupService` runs SQLite integrity checks and `VACUUM INTO` in a worker
isolate, producing one self-contained file under the per-user `backups`
directory. The startup path invokes it before opening Drift, so a schema
upgrade always has a verified source snapshot. Automatic retention touches
only backup files with Life Manager's managed automatic name pattern.
Restoration is queued in an atomic local marker containing the chosen managed
backup's size, modification time, schema, and SHA-256 digest. The next startup
closes the native companion and uses SQLite's online backup API to copy the
reviewed snapshot into the live database before Drift opens. It creates an
unpruned Before restore snapshot first and refuses a changed file or an active
external reader. The marker remains until restoration and verification succeed.

The deterministic engine in `lib/domain/` has no database dependency. It keeps
local date-only task plans separate from UTC work-session intervals and fixed
events. Local availability is converted at the proposed date, so calendar-day
movement observes the host time zone and preserves session duration across date
and daylight-saving boundaries. The repository remains the only Flutter writer.

---

## Appendix: Historical Schema Evolution (Schemas 1–22)

The following historical notes retain the implementation rationale, schema additions,
and migration mechanics from legacy revisions (v1 through v22). They are historical
context and do not represent the current schema ceiling (Schema 29).

### Schema v2 & v3
- **Schema v2**: Adds `fixed_events` with UTC start/end instants and a start-time index. The v1→v2 migration preserves task rows.
- **Schema v3**: Adds `work_sessions` with separate outcome and optional recorded start. Both v1→v3 and v2→v3 upgrade paths are supported. Session status does not drive parent task completion.

### Schema v4 & v5
- **Schema v4**: Adds task duration/remaining-work estimates and a scheduling lock, weekly availability and date exceptions, plus focused scheduling operation and change history. Migrations from v1, v2, and v3 preserve existing rows. Smart Reschedule applies reviewed task/session changes in one repository transaction after optimistic `updated_at` and before-value checks. History stores only the affected scheduling fields, not full-database snapshots. Restores are new operations and compare current scheduling values with the selected operation's after-state so later manual changes remain protected.
- **Schema v5**: Adds `task_sequences`, `sequence_tasks`, and `task_dependencies`. Sequences persist explicit positions; dependencies persist directed prerequisite edges. Repository transactions validate cycles and keep sequence reorders atomic. Smart Reschedule's reviewed dependency warnings are checked again at Apply, so a newly conflicting prerequisite cannot silently bypass the preview.

### Schema v6 & v7
- **Schema v6**: Separates recurring rule templates from independent task occurrences.
- **Schema v7**: Links rule generations with a family ID and active date boundaries. Series edits use a read-only impact preview, a task/occurrence/link revision snapshot, and one transaction for the split, materialization, collision choices, and audit row. The old version remains for historical tasks. Smart Reschedule checks same-family planned-date collisions inside its apply transaction and records each reviewed choice. The native widget respects completion-series boundaries when advancing or reopening occurrences.

### Schema v8 & v9
- **Schema v8**: Stores habits, daily value logs, rest days, and entry-change history apart from tasks. The domain computes rates and streaks from stored values and schedule dates; it does not materialize missed habit tasks. The native widget accepts v8 without reading or writing the habit tables.
- **Schema v9**: Stores goals, milestone checkpoints, an append-only manual adjustment ledger, and foreign-keyed links to tasks, projects, and binary habits. Derived progress is recalculated from current completed tasks and stored habit logs. Direct and project task links use one contribution per task ID, so the same completion cannot count twice. Goal completion and archiving are independent of the numeric total.

### Schema v10 & v11
- **Schema v10**: Stores timer runs, actual work intervals, and manual-correction history independently of planned sessions. A partial unique index admits one active timer and one open interval per run. The repository writes timer state and intervals in transactions. AppController heartbeats a running timer and stops heartbeat when recovery review is required. Actual totals merge overlapping intervals.
- **Schema v11**: Stores named task, recurring routine, and project template recipes as JSON snapshots with a format version. Instantiation checks the template revision and writes new project/task/recurrence identities in a transaction. Project prerequisite edges are remapped through the new task IDs.

### Schema v12 & v13
- **Schema v12**: Stores named, versioned task-filter JSON definitions. The controller evaluates filters against its loaded task/category/project and dependency snapshot using local relative dates, then renders the same task rows used by built-in views. Saving/editing/deleting a view writes through the repository with revision checks.
- **Schema v13**: Marks tasks, projects, categories, fixed events, planned sessions, and recurrence families as archived or deleted without removing linked rows. Active reads and the native companion filter those markers; the repository owns transactional restore and checks related records before permanent purge. Permanent purges write tombstones with entity IDs and UTC deletion times. Recurring occurrence slots remain after an individual task purge so bounded materialization cannot recreate that occurrence. Startup performs no Trash purge.

### Schema v14
- **Schema v14**: Stores opt-in notification settings and a unique delivery ledger in SQLite. The native companion owns the tray timer and claims each local-day due reminder or summary in a transaction before invoking WinForms NotifyIcon. It can run with its widget hidden. Flutter writes settings through the repository and starts the companion after database migration if enabled. Notifications depend on the companion process and Windows notification settings; the SQLite ledger records attempted display, not user receipt.

### Schema v16
- **Schema v16**: Extends `fixed_events` in place. Its recurrence fields are local date rules; `event_occurrence_changes` stores only cancellations and manually changed occurrences keyed by the original nominal date. Calendar windows are projected on read without bulk materialization. Linked event generations carry active date boundaries for future-series edits. The native task widget accepts the additive schema but does not edit or notify on calendar events.

### Schema v17, v18, v19, v20
- **Schema v17**: Uses `entity_icons` for UUID-identified task, series, category, and project icon keys; fixed events use their own icon column.
- **Schema v18**: Uses `task_checklist` and `task_parent_links`. Checklist rows do not carry task metadata; child tasks remain ordinary task rows. Active views filter children when their parent is archived or in Trash. Permanent owner deletion cascades checklist and child-link cleanup while linked child tasks restrict parent purge.
- **Schema v19**: Adds `progressive_plans`, ordered `progressive_plan_steps`, and `progressive_plan_assignments` keyed by stable recurrence occurrence IDs. Assignment snapshots preserve historical activity text. The repository derives the occurrence position across recurrence generations from date-only rules, applies explicit carry markers, and updates future untouched assignments in transactions.
- **Schema v20**: Adds `event_reminder_deliveries`. The native tray companion reads event recurrence rules and per-date exceptions, checks a short due window, and atomically claims each event occurrence before showing a notification. It honors cancellations and moved occurrences, and does not require bulk materialization of a semester's events. The main app starts the companion when saved reminders exist; the event editor requires the packaged companion before enabling a new reminder.

### Schema v22 and Widget Customization Upgrade
- `tasks.notification_json` defaults to explicit Off. Per-task custom UTC instants or offsets from the next upcoming work session are claimed once in `task_reminder_deliveries` by the existing native timer. Planned days/deadlines still have no clock time; recurrence reminders belong to individual task IDs. Existing global due-date/event reminders are preserved. Native schema support extends to 22; the main app alone migrates databases.
- `WidgetConfiguration` format 1 gains additive navigation order, optional Calendar split, preset name and independent row/selected-navigation surfaces/text alpha. `WidgetPresets` has a bounded version-1 library per widget. `SettingsHistory` and `SettingsHistoryScope` serve widget/theme drafts and immediate task-display/sidebar contexts, preserving focused text editing. Geometry remains in legacy native files. Local SQLite snapshots carry a `backup_widget_personalization` envelope table; restore validates/applies its files and removes the snapshot-only table from the live database. Settings-only/Drive transfer uses the widgets allowlist category.
- `NavigationRequest` and native `NavigationActivation` send versioned stable IDs, item kind, action, actual day and recurring nominal day over the existing single-instance activation readiness channel. Workspace opens existing task, event or session editors. Requests wait while another editor/modal is active; a banner lets the user finish/dismiss them. No intermediate schedule popup.
