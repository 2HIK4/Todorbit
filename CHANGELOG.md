# Changelog

## 1.0.21+58

- Organize task items into named checklists with completion progress, multiline
  add fields, drag and menu reordering, and expandable long items. Item removal
  offers floating Undo, and Ctrl+Z preserves active text editing.
- Give the Windows task list more room when no editor is open. Keep the icon
  picker a fixed size while searching and center short result rows. In tight
  layouts, scroll the picker controls and results together to keep them usable.
- Collapse each category's projects independently and preserve the state in
  navigation settings and settings transfers.

## 1.0.20+57

### New features

- **Smart Import 2.0 (`.todorbit` v2 + v1 backward compatibility)**: Support up to 10,000 items, 40,000 references, and 8 MiB UTF-8 JSON with multiple titled HTTP/HTTPS resource links, recurring tasks and events, `allDay` events, icons, colors, sequence ordering, and reminders, while preserving full v1 (250-item) compatibility.
- **Import History, selective rollback & Remove Previous Import**: Track device-local import receipts in `smart_import_receipts` and selectively move imported items to Trash (protecting modified and completed items by default).
- **Add-new-only reimport**: Automatically reuse previously imported categories/projects and skip previously imported live tasks/events when reimporting an updated `.todorbit` plan.
- **Customizable `Information` (`info`) theme color**: Added to **Settings > Appearance & Themes > Customize Theme > Colors** (after Border, before Success) with bright blue light/dark defaults, legacy 9-token theme fallback compatibility, JSON import/export, sync support, and live `Information preview` card.

### Improvements & bug fixes

- **Windows global drag-and-drop**: Show immediate drop overlay with filename feedback across unfocused or active windows and open the import preview reliably on release.
- **List & Calendar preview clarity**: Render proposed Smart Import items in `Information` color across List and Calendar views (including `Graphite Neutral Silver`), keep existing items subdued gray, and add a structured Category -> Project -> Task -> Subtask hierarchy with inline issue resolution and sticky summary bar.
- **Customize Theme dialog layout**: Separate opaque sticky header and footer from a `ClipRect`-bounded scrollable body, eliminating preview card overlap and dark edge gradients behind `Cancel` / `Save changes`.

## 1.0.19-beta.32 (candidate)

- Add signed public update approval and a separate Todorbit Dev distribution.
- Share software update status, notification dots and background transfer.
  Support signed update installation on Windows exit and Android OS approval.

## 1.0.19-beta.31+54 (Experimental)

- Fix Sync apply-loop starvation past the 128-group cycle budget when blocked `recordConflict` groups coexist with unblocked groups, schedule automatic `SyncEngine` continuation after `_running` release without dropping `localOnly` watcher timers, propagate live `waiting` counts and immediate pairing UI states (`Setting up sync` / `Initial sync in progress`), and prevent untouched fresh profiles from emitting factory-default `portable_preferences` roots on workspace join.

- Separate Android `SMART_IMPORT_PICKER` (`705`) from `AndroidUpdater` (`703`/`704`),
  bind `SmartImportDelivery`/`SmartImportFiles` callbacks to the active profile identity
  across activity recreation and profile replacement, add permanent request-code and
  profile-isolation regression tests, and pass all 13 hosted 16 KiB Android verification
  scenarios (`activity-recreation`, `grant-revocation`, `interrupted-lease`,
  `profile-transition`, `delayed-picker`, `app-lock`, and lifecycle checks).
- Extend the hosted 16 KiB Smart Import debug harness with per-scenario
  receipts, draft lifecycle checks and exact APK reuse for driver corrections.

- Add TDAT scenarios for isolated Windows inspection, guarded gestures,
  durable-state assertions, screenshots and restart.
- Cancel an active Smart Import Calendar gesture on Escape after native
  navigation and add stable semantics identifiers to key preview controls.

- Add the internal Smart Import draft and transactional apply foundation.
- Add Smart Import List and Calendar previews with draft editing, scheduling,
  recovery, and create-only review and Apply.
- Add the experimental .todorbit v1 protocol, offline AI instructions and
  examples, with opt-in Windows and Android file intake.
  Storage schema 30 adds device-local import receipts. Sync records stay on
  wire schema 29. Smart Import is enabled in the published Windows and Android packages. Source builds default off.
- Add TDAT fixtures, protocol and data-safety checks, preview captures,
  host benchmarks, and isolated native delivery harnesses for Smart Import.

- Fix the compact Smart Import Unscheduled search label at enlarged text sizes.
- Recheck App Lock at the Smart Import transaction's final commit handoff after
  Sync bookkeeping. Verify wire schema 29 in synthetic Standard and Private exchanges.

## 1.0.19-beta.30+53

- Fix Windows native Tasks & Calendar widget Light/Dark translucent contrast (`WidgetSurfaces.cs`, `WidgetText.cs` including `"taskRow"` underlay parity), hover alpha blending, and Tasks/Calendar `DateToday` & midnight scroll reset, eliminating boxy halos behind text over dark and mixed wallpapers.
- Implement continuous 16 ms eased pixel scrolling across both native Windows widgets (`WidgetScrollAxis`) honoring OS wheel-line settings and reduced-motion preferences with verified zero idle repaints (`idle_paints_250ms=0`) and clean `WmDestroy` timer/popup disposal.
- Embed the complete Hotkeys editor (`HotkeysEditorView`) directly inside **Settings > Hotkeys** (with search, conflict detection, preset duplication/renaming/resetting, `Tab`/`Escape` and keyboard `Save`/`Cancel` focus handling, and standalone `HotkeysDialog` parity).
- Reconcile open-source readiness fixes from PR #3: clock-rollback snapshot retention (`BackupService`), case-insensitive `Content-Encoding` + damaged partial updater restarts (`ResumableUpdateDownload`), desktop sidebar non-cancelled event search (`Workspace`), trimmed mobile task/event/location search + 48 dp mobile targets (`MobileWorkspace`), and architecture export/adaptor checks (`tools/test_architecture_boundaries.py`).
- Upgrade `README.md`, `docs/FEATURES.md` (`54` traced features), `docs/OPEN_SOURCE_EVIDENCE.md`, `docs/OPEN_SOURCE_READINESS.md`, `website/dist/`, and `website/verify_live.py --preview` (staged for `main` in PR #6); harden TDAT (`Doctor.psm1` detached-HEAD/`-C` checks, `Runtime.psm1` plugin junction automation, `tools/test_public_readiness_hygiene.py`) and unblock live `Todorbit.exe` verification (`.\dev runtime windows -LiveApp`).

## 1.0.19-beta.29+52

- Align `TaskDetailsView` focus and priority styling with active theme and
  semantic priority tokens, and keep its manual work-time modal scrollable
  above compact/mobile keyboards.
- Group Android `Upcoming` tasks by planned day (matching desktop date
  headings and accessible row context), color priority badges on mobile rows and
  subtasks, dim completed mobile titles, and preserve `48 dp` Android subtask
  action targets.
- Make `ThemeDialog` adaptive on compact windows and when the keyboard is open,
  and use the native desktop file picker for JSON theme import and export.
- Separate the desktop sidebar scroll list from its pinned footer with a
  divider, align `Workspace`, `Habits`, `Goals`, and `Reports` horizontal
  insets/headings cleanly, style destructive habit log clear confirmation with
  error emphasis, fix blank-query search empty state on mobile, and prevent
  time-range clipping on narrow overlapping Calendar cards.
- Harden TDAT packaging verification (`verify-windows-artifact.py --config-only`
  / fail-closed `MISSING_ARTIFACTS`), offscreen font loading, worktree doctor
  checks, feature context deduplication, and test isolation.

## 1.0.19-beta.28+51

- Default dark appearance uses Graphite Neutral Silver, with saved palettes
  preserved and Violet, Sage, Amber, and Beta 27 Teal available.

- Keep Upcoming's matching planned date in the group heading and accessible
  row context. Deadlines remain visible.
- Move compact Android Calendar filters into workspace actions with active
  status and a clear action. Add selectable graphite dark palettes.
- Batch timed Calendar hour-rule painting and report Profile frame tails
  against the display cadence.

- Align Windows task workspaces with the sidebar, widen their content and
  group schedule-sorted Upcoming tasks by planned day.
- Use graphite and muted violet for the default dark palette. Keep Beta 27
  Teal as an appearance choice and preserve saved palettes.
- Restyle segmented controls and refine small navigation, priority and
  orbit glyphs.
- Project Calendar items once per displayed date range and switch dense
  Calendar views without overlapping canvases.

## 1.0.19-beta.27+50

- Matched the Android launch screen to the neutral Todorbit palette and kept
  the orbit mark inside the platform mask at different display densities.

- Kept Advanced Search readable at larger text sizes and fixed Reset for
  custom views with inherited date or recurrence filters.
- Matched report dates to the app's localized dates and gave portable
  settings preview more room on narrow screens.
- Added spoken cancellation status to timed Calendar entries and kept the
  Android widget date and footer controls readable at larger text sizes.

- Adapted Settings navigation to larger text and made current Sync state,
  pending changes and last successful sync easier to find.
- Improved compact Shared Files and Archive/Trash presentation. Native
  widget fallback palettes match Todorbit, and Android reserves the footer
  touch target when a row sits on a pixel boundary.

- Updated Focus with a more readable clock, explicit session state and
  accessible timer controls in both themes.
- Updated Habits and Goals with clearer check-in and progress, and kept
  editor actions reachable above the keyboard on compact Android screens.

- Updated Calendar navigation, date labels and overlap previews on Windows
  and grouped Android agenda items. Windows Week shows all-day events,
  planned tasks and deadlines above the time grid.
- Matched Event Create/Edit to the task form layout. Narrow Windows editors
  preserve the draft across resizes, and Android keeps Save reachable above
  the keyboard.

- Unified Inbox and task list layouts on Windows and Android, including
  recurring groups, scoped events and empty states. Compact Android lists
  keep New task in the toolbar so row actions stay clear.
- Fixed opening a saved view with the default scheduled sort.

- Improved Today and task editing at large text sizes. Narrow Windows editors
  use the workspace width, task dates use localized labels, and Android
  task rows show more of long titles.

- Updated Todorbit’s default light and dark appearance, with a clearer Today
  workspace, fixed calendar commitments and shared task rows.
- Windows task editors can be resized. Appearance shows contrast warnings and
  can reset both palettes while keeping saved presets and layout settings.

## 1.0.19-beta.26+49

- Task rows show whether a timer is running or paused. The timer action starts
  or opens the timer without changing task status.
- Task creation and editing share a more consistent layout, with optional
  guidance for new tasks and clearer controls in Settings, Updates, and Sync.

## 1.0.19-beta.25+48 - Modular Architecture & Maintainability Program (ARCH-02 through ARCH-09)

- ARCH-02 Platform Resource Dialog Refactoring: Relocated `WindowsResourceDialog` to `lib/platform/windows_resource_dialog.dart`, decoupling `workspace`, `contributors`, `settings`, and `support` features from platform UI and eliminating 4 cross-feature import cycles.
- ARCH-03 Settings & Shared Layer Decoupling: Refactored `SyncStatusButton` to eliminate circular dependency between `features/shared` and `features/settings`, routing sync dialog actions via caller callbacks.
- ARCH-04 Domain & Data Boundary Enforcement: Hardened domain contracts, guaranteeing unidirectional dependencies where domain models and business logic never depend on Drift or SQLite persistence.
- ARCH-05 Controller Interface Facades & Refresh Mappings: Introduced granular interface contracts and lifecycle refresh observers in `AppController`, isolating view controllers from concrete controller internals.
- ARCH-06 State Encapsulation & Rebuild Optimization: Protected internal mutable state exposed by Riverpod providers using unmodifiable collection wrappers, granular selector equality, and isolated timer ticker state.
- ARCH-07 Repository Transaction Encapsulation & Data Safety: Wrapped all multi-record mutations in atomic Drift transactions with automatic rollback on error; verified CAS revision invariants and sync journal causal sequence protection.
- ARCH-08 Architecture Boundary Test Suite: Enforced 39 automated architecture and layer dependency rules in `tools/test_architecture_boundaries.py` integrated into CI pipelines.
- Zero Database Schema Changes: Schema remains strictly at 29; zero Drift migrations; WAL mode and `PRAGMA synchronous = FULL` preserved; zero data loss across Windows and Android platforms.

## 1.0.19-beta.24+47 - UI & Reliability Improvement Program: Search, Reschedule, Shared Inbox, and Detail Polish

- Mixed-Version Sync & Rollback Compatibility: Treat `detailPresentation` as a device-local preference in `deviceLocalThemeFields`, prune legacy rows from `portable_preferences` SQLite table on open, and exclude it from cloud synchronization so older nodes (Beta 23) maintain complete interoperability.
- Android Shared Inbox Multi-File & Security Hardening: Synchronize manifest updates during multi-file share receiver ingestion, accumulate batch entries to prevent overwriting earlier files, provide atomic publish fallback on rename failure, and enforce strict content scheme validation rejecting non-content schemes and self-package URI paths.
- Event Editor State Reuse & Navigation Protection: Key `EventEditor` instances by event ID, nominal date, and revision; implement `didUpdateWidget` and `confirmLeave()` unsaved edit protection when switching between events or navigating away.
- Full Page Task Details: Present `TaskEditor` full page on wide desktop windows when creating new tasks, and guarantee search result selection properly loads task details without modal interference.
- Smart Reschedule Collision Detection: Prevent split sessions from colliding with fixed events (`fixedEventCollision`) or existing scheduled sessions (`sessionCollision`).
- Calendar Navigation & Date Preservation: Preserve user-selected calendar dates across event edit and close transitions via `onDateSelected`.
- Responsive Spacing & Geometry: Increase parent subtask expander pill trailing margin to prevent overlapping the task timer button, and add active timer status badges for child tasks.
- Pointer & Lifecycle Safety: Enhance `PointerCancellationScope` to record mouse device kinds and dispatch proper `PointerExitEvent` and `PointerRemovedEvent` on window deactivation.
- Task Details Active Duration: Run a lightweight 1-second ticker in `TaskDetailsView` to update the recorded Work Log session duration while a timer is active.
- Schema 29 forward compatibility, WAL `PRAGMA synchronous = FULL`, and zero data loss preserved across Windows and Android platforms.

## 1.0.19-beta.23+46 - phantom sync conflict resolution, Focus timer rebuild optimization, and TaskDetails lifecycle safety

- Eliminate phantom sync conflict badges by unifying status conflict counts with causal projection in `_readSyncResolution` via `readSyncSnapshot` (no unwanted database mutations or file watcher loops).
- Automatically reconcile multi-record mutation groups where descendant edits superseded earlier conflicts without requiring manual decisions or discarding data.
- Contain sync history size/syntax exceptions (`StateError`, `FormatException`, `TypeError`) and present explicit review-needed dialogs instead of empty conflict modals or unhandled crashes.
- Fix conflict tooltip and accessibility semantics grammar for singular vs plural conflicts (`1 conflict needs attention` vs `$n conflicts need attention`).
- Optimize `FocusWorkspace` periodic ticker: guard 250ms interval from triggering `setState` while paused or idle, saving 240 rebuilds/minute.
- Fix Riverpod lifecycle pattern in `TaskDetailsView.task` getter to use `ref.read` outside `build()`, preventing callback assertion errors.
- Retain existing SQLite schema 29, tasks, events, and synchronization history with zero data loss. Experimental prerelease only; Android retains production signing; Windows packages remain unsigned.

## 1.0.19-beta.22+45 - reviewed navigation, resources, Task Details and Focus Workspace

- Add Custom View multi-select filters, icons and category/project task visibility; synchronize saved visibility across devices.
- Unify task resources and subtask assignments, with portable managed attachments and webpage URL drops on Windows.
- Add dedicated Task Details and Focus Workspace with Stopwatch, Countdown and Pomodoro; preserve work/break accounting and explicit interruption recovery.
- Protect Archive/Trash bulk operations with confirmed snapshots, transactions and stale-record checks.
- Upgrade shared database schema to 29 through the existing verified Before Upgrade flow; preserve older snapshots and sync history. Update all paired clients before exchanging new schema-29 batches.
- Experimental candidate only; Android retains its production certificate and Windows packages remain unsigned. Actual updater installation/device acceptance is tracked separately. No Stable or alarm implementation changes.

## 1.0.19-beta.21+44 - Windows Google Drive and Smart Sync release configuration restoration

- Restore Google Drive and Smart Sync in Windows release distributions by resolving approved Desktop OAuth release configuration.
- Enforce release bundle validation rejecting Windows releases produced without active Google Drive configuration.
- Retain existing local SQLite tables, sync journals, CAS tokens, stored credentials, and local backup/recovery without data loss.
- Experimental prerelease. Windows remains unsigned; real Google OAuth and physical multi-device acceptance are recorded in `docs/TODORBIT_BETA_21_PUBLICATION.md`.

## 1.0.19-beta.20+43 - reviewed calendar and editor usability repairs

- Improve widget Today/date following and private receiver security; preserve deliberate browsing.
- Repair foreground/resume/date-picker state and responsive calendar headings/mode controls.
- Improve alarm/task editor spacing, recurring-action copy and local rounded-card feedback.
- Retain documented device/upgrade/accessibility/Windows acceptance gaps; experimental prerelease only.

## 1.0.19-beta.19+42 - independent calendar and date rollover corrections

- Preserve later task/event edits and work-session outcomes when undoing or redoing calendar dates and times.
- Preserve the original start offset when dragging an overnight/multi-day continuation; expose resize handles only at real event boundaries.
- Keep the minimum resize duration at midnight and allow an end time exactly at midnight.
- Refresh Today event projections and recurring tasks at date rollover; prevent disposed controllers from restarting timers.
- Present failed calendar edits/history as dismissible errors while retaining failed history entries.
- Correct the concurrent SQLite lease-test setup race and the overstated Beta 17/18 CI receipts. Beta 19 verification and manual limits are recorded in `docs/TODORBIT_BETA_19_PUBLICATION.md`.

## 1.0.19-beta.18+41 - calendar keyboard undo/redo focus ownership and notification auto-dismissal

- Restore calendar keyboard shortcuts (`Ctrl+Z`, `Ctrl+Shift+Z`, `Ctrl+Y`): claim focus on initial mount, post-interaction commit, and pointer down within the calendar layout area.
- Add modal route guard and text input exclusion: calendar pointer interactions never steal focus from active dialogs, popups, or `EditableText` text fields, preserving platform native text undo/redo.
- Enable automatic notification dismissal (`persist: false`): edit notifications with `Undo` action auto-dismiss after 4 seconds without persisting indefinitely; sync status notification with action auto-dismisses after 8 seconds.
- Support test mode configuration for midnight date rollover timer (`AppController.enableMidnightTimerInTests`), preventing pending timers in unit tests while preserving production rollover.
- Experimental pre-release. Correction on 2026-11-14: the published source's required Windows CI failed (881 passed, 1 failed, 9 skipped); the focused passes above did not establish full release readiness. Windows remains unsigned; physical multi-device acceptance remains manual.


## 1.0.19-beta.17+40 - data integrity, sync clarity, task editor modularity, and performance memoization

- Restore event duration invariant in interactive calendar: dragging multi-day and overnight events preserves exact duration without truncation.
- Add upper-bound clamping to bottom-edge event resizing and top-edge auto-scroll buffer tolerance (-10px) preventing cursor stall in timeline headers.
- Improve calendar accessibility: provide detailed Semantics on timeline items, accessible tooltips on resize handles and current-time indicators, and rich Month-view card tooltips.
- Refine mobile workspace: replace unstyled calendar empty state with Material 3 empty state, and add overdue deadline warnings with amber badges and relative due dates.
- Add desktop task editor keyboard shortcuts: commit edits instantly via Ctrl+S or Ctrl+Enter, and close editor pane cleanly via Escape.
- Clarify Google Drive sync configuration: differentiate Standard Sync (no extra password) from Private Encrypted Sync, demystify unlock prompts, and prevent confusing cloud passphrases with Google account passwords.
- Refactor monolithic TaskEditor save pipeline into modular, single-responsibility components with isolated prerequisite conflict resolution.
- Optimize task projection performance: memoize `visibleTasks` and `filteredTasks` with immutability protection, automatic invalidation on task mutations, calendar-day rollover, and 6.7x faster sequential query execution.
- Add automatic midnight rollover scheduler: single one-shot timer fires at 00:00:01 local time to invalidate caches and rebuild Today views without user intervention or continuous polling.
- Experimental pre-release. Correction on 2026-11-14: required Windows CI failed (866 passed, 8 failed, 9 skipped); the focused passes above did not establish full release readiness. Windows remains unsigned; physical multi-device acceptance remains manual.


## 1.0.19-beta.16+39 - calendar interaction and UI regression fixes

- Fix unexpected calendar scroll upward during event dragging by evaluating pointer distance against viewport bounds rather than card-relative coordinates.
- Add continuous auto-scroll ticking keeping dragged items locked to pointer movement during auto-scrolling.
- Enable full cross-day drag and drop in Week view with global column resolution, dynamic ghost preview, and atomic date/time commit.
- Restore live reactivity for toolbar Undo and Redo controls and keyboard shortcuts (Ctrl+Z, Ctrl+Shift+Z, Ctrl+Y) with autofocus and EditableText bypass.
- Replace persistent full-width banners with a compact floating notification (auto-dismissing after 4 seconds without stacking).
- Resolve Month view card drag hitboxes across 100% of card width with opaque hit testing; adapt to LongPressDraggable with haptic feedback on mobile to protect touch scrolling.
- Isolate Ctrl + Mouse Wheel zoom using dedicated scroll physics to eliminate simultaneous timeline scrolling; add 350ms transition debounce.
- Restore comfortable Month view card readability (28–34px height, 11pt font, 12pt icons, 90px min cell height).
- Unify Undo, Redo, divider, and presentation switch in an atomic toolbar pill preventing orphaned icons or awkward wrapping.
- Restyle current-time indicator with theme primary accent, aligned time badge, and accessible tooltip.
- Upgrade native Windows Tasks widget navigation buttons to 32x32 hit bounds with matching chevrons and Fluent hover outlines.
- Experimental pre-release: release, CI, and packaging integrity gates passed. Windows remains unsigned; physical multi-device acceptance remains manual.


## 1.0.19-beta.15+38 - interactive calendar candidate

- Interactive vertical timeline calendar redesign for Day and Week views with accurate time positioning and duration heights.
- Intelligent multi-item collision handling with side-by-side local lane layout, horizontal expansion, and minimum readable widths.
- Direct pointer interactions: drag to move, top-edge start time resizing, and bottom-edge end time resizing with configurable 15-minute snapping, live time chips, and semi-transparent ghost preview.
- Cross-day Week movement and Month date drag & drop preserving clock time and duration.
- Month view extended right-click context menu (Add Event, Add Task, Add Work Session, Show Day, Show Week).
- Date-anchored cursor zoom navigation (Month ↔ Week ↔ Day) via Ctrl+wheel and keyboard shortcuts (Ctrl+1, Ctrl+2, Ctrl+3, T, Esc).
- Complete bidirectional Undo/Redo: Ctrl+Z undo, Ctrl+Shift+Z / Ctrl+Y redo, header toolbar buttons, and reversible SnackBar feedback.
- EditableText focus bypass preserving platform native text undo/redo during typing.
- Single-occurrence recurring edits via `updateEventOccurrence` without altering parent series recurrence rules or sibling occurrences.
- Task deadline protection: scheduled date moves and restorations preserve task deadline dates intact.
- Reversible legacy calendar toggle switch in toolbar.
- Candidate only: release, CI, and packaging integrity gates must pass before publication. Windows remains unsigned; physical Windows/Android runtime coverage remains explicit.

## 1.0.19-beta.14+37 - alarm candidate

- Add optional task/event alarms, exact times, advance offsets, recurring rules, system sounds, bounded ringing, snooze and dismiss. Keep delivery state local while Sync carries configuration.
- Add Android exact-access review and an explicit inexact fallback; use a short native playback service and notification actions. Windows reuses the tray companion and an explicit sign-in startup choice.
- Add schema28 alarm configuration through additive reviewed migration; preserve immutable history and existing work. Update all connected devices before exchanging schema28 batches.
- Include the verified unpublished beta13 refinement, Sync/recovery, editor, navigation and widget improvements below.
- Candidate only: native delivery, release and CI gates must pass before publication. Windows remains unsigned; physical/OEM/reader/16KiB limits remain explicit.

## 1.0.19-beta.13+36 - unpublished refinement candidate

- Add shared task/event filters, recurrence-family grouping and nested subtasks, customizable navigation, grouped Android Settings, and clearer optional editor fields.
- Add event-project assignments, named checklists and richer draft creation; schema 27 migrates additively and retains immutable Sync history. Update connected devices together; schema-26 clients safely refuse newer batches.
- Correct equivalent deletion conflicts, restored decision clocks, Today event windows and explicit recurring-event field clearing; preserve archive/edit and delete/edit decisions.
- Add Windows/Android widget date navigation while retaining bounded projections and device-local configuration.
- Use compact themed auto-dismissed routine Sync confirmations; keep required decisions actionable. Clarify reconnect versus account switching and add recovery-code copy control.
- Verify real Standard Sync and a scoped real Private encrypted Windows/Android round trip with synthetic accounts; keep passphrase/recovery requirements and backup/Sync separation. No workspace conversion or password rotation is introduced.
- Apply a reviewed local backup with an automatic guarded profile restart; retain Before Restore recovery and explicit Sync reconciliation.
- Candidate only: see the stabilization receipt for live recovery/restore, exact artifact, CI, signing and physical-platform limits. Nothing is published or automatically distributed by this entry.

## 1.0.19-beta.12+35 - UI reliability and recovery

- Preserve task, nested subtask, recurring-series, Goal and Habit drafts through supported navigation and dismissal; retain edits after rejected saves.
- Improve Calendar labels, overnight agenda, compact forms, large-text layouts, scheduling review, reports and work-entry controls.
- Keep resource and template input available through validation/save failures; explain exclusions and duplicate names clearly.
- Preserve damaged preference bytes during startup; provide bounded recovery and Retry without resetting data.
- Retain full theme file paths, guard asynchronous transfer completion and clarify native-widget preview feedback.
- Preserve schema 26, Sync protocol/recovery requirements, backup formats, profiles, widget identity and Android production signing.
- Experimental pre-release: further tests skipped at the owner's explicit request. Earlier scoped evidence is retained; native Windows/Android and real Drive cross-device acceptance remain incomplete.

## 1.0.19-beta.11+34 - experimental Start New Sync

- Add an explicit Start New Sync flow with a verified local recovery snapshot, Standard/private setup, durable resume, complete seed readback and retryable retired-cloud cleanup.
- Isolate replacement workspace generations, preserve local histories and offline edits, detect competing replacements and reconnect updated devices safely.
- Replace vague Sync errors with typed causes and relevant actions, including Android Google sign-in and storage failures.
- Experimental: back up first. Cloud-only data can be lost; non-content safety markers remain and old devices can recreate isolated files. Live Drive and physical upgrades remain unverified. Existing-workspace conversion/passphrase changes stay unavailable.

## 1.0.19-beta.10+33 - experimental Standard and private Sync

- Default new Google Drive workspaces to Standard Sync without an extra password; detect existing modes and preserve legacy encrypted recovery.
- Offer Private Encrypted Sync for new workspaces, memorable passphrases, authenticated Argon2id key wrapping, recovery codes and protected local key retention.
- Improve shared Windows/Android Sync settings, credential forms and one-time onboarding. Keep backups independent.
- Existing-workspace encryption conversion and cloud passphrase changes remain unavailable. Real Google Drive synchronization is not yet manually verified; back up first and use disposable data.

## 1.0.19-beta.9+32 - experimental Smart Sync reliability fixes

- Accept authenticated encrypted history/proofs when an interrupted completed
  Drive upload lacks the sender's mutable readback marker. Keep AES-GCM,
  identity/digest/schema/causal checks and outgoing readback acknowledgement.
- Treat socket/HTTP transport interruption as offline so reviewed conflict
  decisions can be saved durably and uploaded after connectivity returns.
- Preserve schema 26, sync protocol 1, keys, backups and Android signing identity.
- Experimental: real Google Drive exchange remains unverified. Keep a verified
  backup, use disposable test data initially and retain the recovery code.

## 1.0.19-beta.8+31 - experimental Smart Sync

- Continue Google sign-in through secure setup and manual synchronization.
- Check on startup, throttled foreground return, active polling and debounced
  committed edits, preserving in-flight changes and controlled offline retries.
- Simplify Sync settings and one-time encrypted device authorization; retain
  recovery keys securely and keep advanced controls separate.
- Keep a counted conflict badge without automatic popups; provide individual
  and bulk review, confirmation and durable offline resolution propagation.
- Preserve schema 26, protocol 1, encrypted history, backups and signing identity.
- Experimental: independent real Drive end-to-end verification and comprehensive
  Windows/Android acceptance remain incomplete. Keep a verified backup and
  recovery code; start with disposable profiles and synthetic data.

## 1.0.19-beta.7+30 - startup lock handling

- Include the calendar appearance and editor reliability improvements below.
- Wait up to five seconds for transient SQLite locks during startup schema and
  backup integrity reads, matching live database connections. Persistent locks
  still fail safely without replacing data or bypassing integrity checks.
- Retain the unpublished beta 6 candidate and failed 16 KiB restart evidence;
  prepare beta 7 for fresh exact-source CI and signed-artifact runtime checks.

## 1.0.19-beta.6+29 - calendar appearance and editor reliability

- Honor selected event icons and explicit/category colors in mobile and native
  Windows calendar agendas, with contrast backing for light/dark surfaces.
- Preserve event/session duration when moving Start; retain deliberately edited
  End values and present all-day End consistently with stored boundaries.
- Keep color/icon, focus timer and manual-work dialogs usable in short windows,
  at large text and with the keyboard visible.
- Align mobile editor gutters, anchor settings selectors and refresh shared
  select values without replacing focus or scroll identity.
- Show More for unpinned mobile views and clarify habit repeat interval guidance.
- Preserve schema 26, signing/profile/widget identities, backups and preferences.
- Original Android error shaking remains unreproduced; physical launcher,
  assistive-technology and Windows DPI/input acceptance remain limited.

## 1.0.19-beta.5+28 - UI hierarchy refinement

- Unify page, section, item, body, helper and metadata typography; use semantic
  text colors and custom-palette surface layers in both themes.
- Compare changed sync values first, with complete records and base values
  available on demand, clear selection and fixed review actions.
- Simplify backup, pairing and update copy; keep recovery warnings visible.
- Keep the focused recovery input visible as the Android keyboard opens,
  including large text and resized windows.
- Group restore warnings and recovery steps; disclose profile IDs, paths and
  replaced settings on demand without changing replacement approval.
- Improve settings headings, task readability and small progress-entry dialogs.
- Preserve schema 26, encryption/conflict rules, profiles and package identities.
- Real Google Drive end-to-end and physical-device acceptance remain unverified.

## 1.0.19-beta.4+27 - coordinated Windows + Android pre-release

- Add encrypted incremental Google Drive sync, same-account recovery-code pairing,
  automatic exchange, Sync Now and persistent consolidated conflict review.
- Preserve both branches of meaningful conflicts and related deletion consequences;
  merge safe independent fields and retain interrupted encrypted transfers.
- Schedule bounded Android network jobs and hidden Windows companion workers,
  subject to OS authorization/scheduling and foreground privacy barriers.
- Preserve original queued history across restore reconciliation using a fresh
  device identity; report committed restores accurately as requiring restart.
- Migrate existing data to schema 26 with portable preferences and explicit timer
  ownership. Keep snapshot backups, device settings and release identities intact.
- Include Microsoft-signed C++ runtime DLLs for clean Windows installations.
- Drive validation uses mocks; real-account and physical acceptance
  remain unobserved. See docs/GOOGLE_DRIVE_SYNC.md.

## 1.0.19-beta.3+26 - Sync button preview

- Publish the initial Coming soon Sync control for Windows and Android, retaining
  schema 22. Full synchronization follows in beta 4.

## 1.0.19-beta.2+25 - Android pre-release

- Prefer smaller compatible ARM64/x86-64 APKs; retain a universal fallback and
  identical version codes and production signing across all variants.
- Retain partial update downloads through Pause/Resume, navigation and process
  restart; explicit Discard removes partial bytes. Reverify full size/hash and
  Android package/signature/device compatibility before installation.
- Show decimal KB/MB/GB download sizes, progress and speed on both updater screens.
- Distinguish development signing, unexpected publisher, package, version and
  architecture errors without bypassing protection or uninstalling user data.
- Preserve database schema 22, backups, widgets, preferences and Windows releases.

## 1.0.19-beta.1+23 - Android candidate (unpublished)

- Prepare the first production-signed Android beta with the permanent publisher
  identity; retain Android 8+ and universal ARM64/x86-64 packaging.
- Include the mobile UI, Tasks/Calendar widget routing and guarded completion
  refinements recorded in `docs/ANDROID_UI_REDESIGN.md`.
- Preserve encrypted snapshot recovery and optional Google Drive; production
  account acceptance and same-signer installer acceptance gate publication.
- Existing published Windows tags and assets remain unchanged. Native version
  metadata stays synchronized with the candidate source for regression builds.

## 1.0.18+19

- Restore enabled Tasks and Calendar widgets when opening Todorbit, including after updates and temporary widget closure. Closing a widget no longer disables its saved setting.
- Keep explicit disabled preferences, customization, geometry and sign-in policy intact; safely default missing enabled fields by widget kind.
- Use a single contrast decision for selected widget navigation text during opacity changes, preserving custom text colors and independent alpha.
- Replace the Calendar grid's planned-task square with a padded, background-derived circle. Event dots/lines, session markers and date selection retain their meanings.


## 1.0.17 - Windows x64 pre-release

- Reorder widget navigation, save per-widget presets, and undo/redo settings changes.
- Customize task-row and selected-navigation colors/opacity independently. Resize the Calendar/agenda split and see exact event-count indicators.
- Add explicit, default-Off task reminders using custom times or work-session offsets; retain existing reminder behavior.
- Open actual task/event/session editors directly from widgets, with single-instance readiness and protection for active drafts.
- Include portable widget configurations/presets in settings transfers and local/Drive backups. Schema 22 migration requires approval and a verified backup.
- Final audit fixes old-reminder editing, startup navigation races and overlapping compact Calendar markers.

## 1.0.9 — Windows x64 pre-release

- Anchored form selection menus below their controls with viewport bounds, scrollbars, and consistent selection marks. Updated Software Updates and Backup & Restore spacing.
- Added About this view popovers to Habits, Goals, Calendar, and Reports using the shared task-view control.
- Enabled per-profile widget launch at Windows sign-in by default, with a Settings toggle and startup path repair when a Release app opens. Preserved explicit off preferences.
- Replaced updater helper's `Get-FileHash` dependency with the .NET SHA-256 API for Windows PowerShell compatibility.

## 1.0.8 — Windows x64 pre-release

- Repaired update helper startup handoff and surfaced preflight errors before the app closes.
- Simplified Software Updates with a short release summary and collapsible Markdown details.

## 1.0.7 — Windows x64 pre-release

- Added selective, versioned JSON export and import for appearance, hotkeys, Calendar, navigation, and task display preferences, with validation, preview, and optional hotkey preset merge.
- Clarified Backup & Restore actions and snapshot contents. A queued restore now reports success only after its database has opened; an older restored database still requires reviewed migration approval.
- Kept Calendar header and segmented controls stable across views and refined the themed event color picker, hotkey preset actions, and Backups sidebar alignment.
- Verified synthetic older-schema restore and isolated profile behavior. Installed upgrade and physical native widget checks remain open.

## 1.0.6 — Windows x64 pre-release

- Added Calendar event detail fields, category event colors, a custom color picker, and clearer Event editing.
- Added configurable first weekday, sidebar order, and restored Calendar view preference.
- Added Settings > Software Updates with release selection, SHA-256 validation, explicit unsigned-package confirmation, and portable update rollback.
- Advanced the database to schema 21. Older profiles require approval and a verified backup before migration; installed and portable profile locations remain stable.
- Improved narrow dialog layouts and field spacing across Calendar, Habit, Goal, Search, and Template flows.
- Verified a disposable portable upgrade. Installed upgrade and physical native widget acceptance remain open.

## 1.0.5 — Windows x64 pre-release

- Improved task creation and editing with draft checklist items and subtasks, independent scheduling fields, Today defaults, Anytime behavior, and completed-task display preferences.
- Added inline local spelling underlines, editable keyboard shortcuts and presets, selectable and expandable checklist text, and Explorer file drop for resources.
- Refined Settings, themes, task editor layout, and view information popovers.
- Redesigned the native Windows widget editor, date and choice controls, menu, and Quick Add styling; improved movement, sizing, profile isolation, and single-instance activation.
- Kept the existing database schema and legacy data paths. Physical widget, Windows 10, and installed upgrade/uninstall acceptance remain limited; see [acceptance status](docs/ACCEPTANCE.md).

## 1.0.3 — Todorbit release candidate

- Adopted the creator-approved MIT license and changed the public name from TodoPilot to Todorbit while preserving installer and data identities.
- Synchronized native widget versioning with the app and added version checks to both package builders.
- Added native third-party license files, Windows CI, and portable upgrade guidance. Installed rename/upgrade and full desktop widget acceptance remain open.

## 1.0.2 — release candidate preparation

- Replaced the in-app sidebar's black-tile mark with the transparent outlined orbit used in the Windows title bar. The executable and installer retain the black-tile icon.
- Rejected stale Life Manager executables during packaging and generated the installer filename from the application version.
- Completed another automated release gate. Public release remains pending license, name, and Windows GUI acceptance.

## 1.0.0 — release candidate preparation

- Rebranded the Windows app and native widget as TodoPilot while retaining the Life Manager data path and installer upgrade identity.
- Added independent light/dark palette editing, theme JSON validation and presets, a Contributors view, and native widget context menu, layout lock, flexible size, and alpha background painting.
- Prepared Windows installer and portable packaging. Public release and native GUI acceptance are pending.
