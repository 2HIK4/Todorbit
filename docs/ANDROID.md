# Android development

Todorbit distributes an experimental, production-signed Android APK on GitHub
(`universal`, `arm64`, `x86-64`). See [installation](INSTALLATION.md) and
[platform support](PLATFORM_SUPPORT.md) for current distribution, SHA-256
verification, and release status. Android shares Windows' SQLite schema 29,
repository, recurrence/scheduling rules, controller, backup codec, and theme
palettes.

Android screens live under `lib/features/mobile/` and Android adapters under
`lib/platform/android/`. Windows IPC, updater, and the .NET 10 desktop widget
companion stay separate. Android uses dedicated GitHub and Play update
providers; see [Android updates](ANDROID_UPDATES.md),
[Drive/OAuth](ANDROID_GOOGLE_DRIVE.md), [Android setup](ANDROID_SETUP.md), and
[signing/release preparation](ANDROID_RELEASE.md).

The development and release application identifier is `io.github.hik4.todorbit`
(minSdk 26 / Android 8.0+, target & compile API 36 / Android 16). Exact Beta 29
CI, local signing, and API 36 16 KiB emulator upgrade receipts live in
[Beta 29 Candidate Receipt](TODORBIT_BETA_29_CANDIDATE.md).

## Feature inventory and acceptance matrix

Complete means the feature is implemented with the checks listed below; it does
not claim every phone/OEM behavior has been observed. Partial identifies an
outstanding implementation or acceptance gate; Blocked needs an external owner
dependency; Not Applicable is a justified Windows-only exclusion. No supported
feature in this inventory is Not Started. Exact current artifact/device evidence
and remaining acceptance are in [the continuation report](ANDROID_ACCEPTANCE.md).

| Windows feature/source | Shared dependencies | Android surface/integration | Status / checks required |
| --- | --- | --- | --- |
| Today, All, Inbox, Anytime, Upcoming, Overdue, Waiting, Completed (`workspace`) | Controller task filters, repository | Mobile lists/dashboard, bottom navigation and drawer | Complete; host layout/CRUD tests and Android task workflow pass |
| Task fields, priorities, statuses, planned dates, deadlines, estimates | TaskEditor, TaskDraft, repository | Full-screen task editor, safe Back | Complete; Android create/edit/complete/persistence and manual Back checks pass |
| Recurrence, progressive plans, series edits, dependencies, sequences | Domain recurrence, composition/series repositories | Existing editor sections and scheduling tools | Complete shared implementation; domain and compact editor tests pass; extended phone workflows remain manual |
| Subtasks, checklists, resource links and managed attachments | Composition/resource repositories | Editor sections; Android document/URL access and FileProvider | Complete; shared composition/resource tests pass; a managed PDF was imported through SAF and rendered by Android's viewer; Windows paths require relinking |
| Calendar day/week/month, events, sessions, recurrence, conflicts | EventEditor, SessionEditor, occurrence identity | Touch month/week/day selectors with a grouped agenda, full-screen event editor with a fixed Save bar | Complete; host recurring editors/calendar tests and Android event workflow/widget event link pass; recurring native links remain manual |
| Projects/categories, icons, event colors | Controller organization APIs | Drawer destinations and organization management | Complete; shared CRUD tests pass, Android workflow preserves category/project identity; full touch organization workflow remains manual |
| Habits, daily logs, rest days, history | HabitsView, habit repository/domain | Shared responsive feature view | Complete; compact host layout and existing repository/widget behavior tests pass |
| Goals, links, milestones, progress history | GoalsView, goal repository/domain | Shared responsive feature view | Complete; compact host layout and existing repository/widget behavior tests pass |
| Actual time, manual entries, focus/timer recovery | TimeTrackingDialog, persisted timer runs | Editor timer access and active timer banner | Complete for scoped API 35 acceptance; start, short process interruption, reboot with a longer gap, explicit review and stopping at the last checkpoint observed; shared time-entry tests pass |
| Statistics/reports | ReportsView, reports repository | Shared responsive reports view | Complete; compact host layout and shared calculation tests pass |
| Search, saved views, templates, routines | Search/template dialogs, filters | Drawer actions and mobile search | Complete; narrow search/template UI and shared saved-view/routine tests pass; extended phone workflows remain manual |
| Smart Reschedule, availability and history | Scheduling engine, preview/apply APIs | Existing approval dialog | Complete; shared approval/scheduling tests pass; extended phone workflows remain manual |
| Archive and Trash | TrashDialog, repository | Drawer action | Complete; shared archive/Trash repository tests pass; extended phone workflow remains manual |
| Appearance, custom palettes, task/calendar preferences | Theme/task preferences, profile stores | Mobile settings; independent navigation preferences | Complete; compact theme/settings and independent preference round-trip tests pass |
| Task and event reminders | Existing reminder models | Android notification channel, permission and alarm adapter | Complete for scoped API 35 acceptance; deny/regrant, background task/event delivery, receipts/duplicate prevention, notification links and cold refresh job observed; physical Doze/time-zone/API coverage remains manual |
| Tasks and Calendar desktop widgets | Shared task/event data and tokens | Separate RemoteViews AppWidgetProviders | Partial acceptance; both placed/configured with real data, task/event links, locked privacy, package update and reboot persistence observed on API 35; resize/OEM breadth tracked in acceptance |
| App lock and privacy | PrivacyManager/PIN verifier | Android lifecycle, secure window, biometrics | Complete for scoped API 35 acceptance; PIN/cold restart, lifecycle cancellation/success with Android credential, secure capture and locking over an editor observed; UI privacy model documented in PROP-SEC-2026-01 |
| Local snapshot backup, restore, recovery, import/export | BackupService, MigrationGate | Android Storage Access Framework | Complete; actual SAF Android export opens on Windows; Windows import/confirmation/Recent-apps restart retains IDs and a verified Before Restore copy; shared migrations/bidirectional tests pass |
| Encrypted Google Drive snapshots | CloudBackupService/codec/provider | Android Google authorization enabled by default | Code complete; real acceptance awaits OAuth package/certificate registration and authorized cross-client discovery |
| Settings import/export, contributor credits | SettingsTransfer, official registry | Mobile settings/About | Complete shared behavior; host portability/credits tests pass; document picker workflows remain manual |
| Software Updates | Shared channel/version/preferences; independent Android release metadata and native verification | GitHub APK installer or official Play flow, selected at build time | Implemented; exact automated/device evidence in acceptance record |
| Tray, Explorer attachment, registry startup, Windows Hello, EXE updater | Windows runner/.NET | Android package manager owns updates; no Windows helper on Android | Not Applicable for Windows-only mechanisms |

| Infrastructure area | Status | Evidence / remaining gate |
| --- | --- | --- |
| One repository and platform boundaries | Complete | Shared schema/controller/domain; separate native adapters, no Windows IPC on Android |
| Android package/toolchain/API 36 setup | Complete | APK/AAB builds; minimum API 26, arm64/x86-64 development artifacts |
| SQLite persistence, migrations and safe restore | Complete | Shared migration/backup suite and real Android reopen/staged-restore workflow |
| Development packaging | Complete | Debug-signed APK/AAB and native alignment checks; exact evidence in acceptance report |
| Production signing | Blocked | Owner's durable keystore required; release gate fails closed |
| Deep links and lifecycle breadth | Partial acceptance | Cold task URI/notification, widget task/event links, queued event notification preserving an editor draft and locking over an editor observed; broader locked/recurring/API/low-memory coverage remains manual |
| Performance and battery | Partial acceptance | Bounded native projections/jobs, no permanent service; physical startup/large database/Doze profiling unobserved |
| Accessibility and locale coverage | Partial acceptance | Host RTL/dark/large-text/narrow/tablet checks pass; physical TalkBack/cutout/OEM coverage unobserved |
| CI | Partial acceptance | Android jobs configured and local commands pass; remote Windows/Linux workflow has not been pushed or run |
| Windows regression protection | Complete | Full shared suite, isolated Windows Release and packaged companion self-test pass; no Windows native behavior changed |
| Documentation | Complete | Architecture/parity, setup/signing/OAuth, acceptance, future sync design and testing guide |

## Data and portability

Android keeps its active profile in app-private internal storage. No broad
storage permission is needed. The SQLite schema and verified snapshot format
are identical across Windows and Android. Restore replaces the database, does
not merge devices, preserves a Before restore snapshot and uses the existing
startup migration gate. Linked external file contents are not bundled; Windows
paths require relinking on Android. OAuth tokens, PIN policy, launcher widget
IDs, permission grants and navigation preferences are device-local.

Google Drive snapshot backup/restore remains separate from experimental incremental
Smart Sync. Windows and Android share the repository, causal journal/conflict rules,
mode detection and codec. New Standard workspaces need no additional password;
new private workspaces use passphrase/recovery unlock. Existing encrypted data keeps
its original recovery path. No database replacement or live cloud acceptance is
implied. See [Sync](GOOGLE_DRIVE_SYNC.md) and [current limits](SYNC_OPTIONAL_ENCRYPTION.md),
including unavailable mode conversion and device acceptance still required.

## Smart Import in the unreleased Experimental checkpoint

An enabled build offers **Open .todorbit file**, **Resume import draft**
and offline instructions from Workspace actions. A provider using
`application/vnd.todorbit.import+json` can offer Todorbit for external **Open**.
Providers using generic MIME can use the existing **Share to Todorbit**
destination or the in-app picker. If a provider revokes access, select
the file again. See [format and examples](import-protocol/README.md)
and the [Android delivery scope](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-3-implementation-and-tdat-handover).

## Build and signing

Keep signing keys and passwords outside Git. Debug APKs are development builds,
not public releases. A release must use the same long-lived upload/app signing
identity for every update. Public publishing remains a separate approval.

GitHub candidate builds can use `tools/build-android.ps1 -Mode Release
-Distribution github -SplitPerAbi` for ARM64/x86-64 APKs plus a universal fallback.
All variants share the release version code; ABI offsets are prohibited by the
candidate validator. See [download recovery and package measurements](UPDATE_DOWNLOAD_RECOVERY.md)
for selection, signing diagnostics and the next-beta acceptance limits.

Build/test/device results and exact outstanding acceptance must be recorded here
before claiming the Android definition of done.

## Current refinement (unpublished schema 27)

The shared task/event filters, event projects, named checklists, draft resource
creation and recurrence/subtask grouping also serve Android. Today uses a
compact completion line; Settings uses grouped disclosure. Support is in the
main drawer, with distribution-specific payment/project-support behavior.
Optional drawer rows and named category/project views share desktop navigation
preferences; pinned mobile destinations retain their independent existing scope.

Tasks Today and Calendar launcher widgets provide previous/next day and Today
without opening Flutter, within 14 days before or after the cached current day.
Each widget stores its own explicit selection; Today follows local midnight by
default. Refresh occurs through existing publish/resume/midnight opportunities,
not a new polling loop. Over-capacity snapshots show a full-list hint. The app
still owns database writes and reminder semantics. Actual launcher/OEM,
accessibility, rotation, midnight and reboot acceptance is required; host tests
and an APK build are not proof of those interactions. See
[implementation and evidence](REFINEMENT_2026_11.md).
