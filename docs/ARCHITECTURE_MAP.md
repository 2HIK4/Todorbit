# Feature entry points

Read this index first, then only the relevant source and tests. [Features](FEATURES.md)
lists every user-facing capability, [Architecture](ARCHITECTURE.md) owns lifecycle and
boundary details, and [Testing](TESTING.md) owns acceptance gates.
Paths are repository relative. `tools/dev/features.json` owns runnable host-test groups.

`tools/dev/app_automation/` owns the shared Windows runtime session, native
observation adapters and registered scenarios. See [application automation](APPLICATION_AUTOMATION.md)
and the `app-automation` selector.

| Feature | Presentation / entry | Logic and persistence | Start with these tests / group |
| --- | --- | --- | --- |
| Task lists | `lib/features/workspace/workspace.dart`, `lib/features/mobile/mobile_workspace.dart`, and `lib/features/shared/task_list_group.dart` | `AppController.visibleTasks`, `lib/domain/task_list_projection.dart`, and existing saved filters | `test/mobile_workspace_test.dart`, `test/saved_views_test.dart`, `test/app_task_row_test.dart`; `task-lists` |
| Task editing | `lib/features/workspace/task_editor.dart` | `lib/app/app_controller.dart`, `lib/data/life_repository.dart`, `lib/domain/models.dart` | `test/repository_test.dart`, `test/task_editor_schedule_layout_test.dart`; `tasks` |
| Smart Import (unreleased) | Experimental build opt-in. Windows Library, Android Workspace actions, `smart_import_host.dart` and platform file delivery | `lib/domain/smart_import/todorbit_v1.dart`, `lib/app/smart_import`, `lib/data/smart_import` and `lib/data/smart_import_repository.dart` | `test/todorbit_protocol_test.dart`, `test/smart_import_intake_test.dart` and `test/repository_test.dart`. [Implementation](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-3-implementation-and-tdat-handover) and [verification scopes](SMART_IMPORT_VERIFICATION.md) |
| Calendar | Windows `lib/features/calendar/calendar_view.dart`, Android `lib/features/mobile/mobile_calendar.dart`, shared `lib/features/calendar/event_editor.dart` and `session_editor.dart` | `lib/data/event_repository.dart`, `lib/domain/recurrence.dart`; scheduling in `lib/domain/scheduling_engine.dart` | `calendar` and `calendar-ui` selectors; [calendar architecture and user guide](INTERACTIVE_CALENDAR.md) |
| Focus | `lib/features/time_tracking/focus_workspace.dart`, `compact_task_timer.dart`; Windows Workspace and Android task timer route | `AppController` coordinates `FocusSession`, timers and `lib/data/time_repository.dart` | `task-timers` |
| Habits and Goals | `lib/features/habits/`, `lib/features/goals/`; both workspace shells | Habit recurrence/statistics and goal progress in `lib/domain/`; dedicated repository parts | `habits`, `goals`, and `test/habit_goal_editor_layout_test.dart` |
| Android shell | `lib/features/mobile/mobile_workspace.dart`, `mobile_settings.dart` in that directory | Shared controller/repository; `lib/platform/android/android_platform.dart` | `test/mobile_workspace_test.dart`, `test/mobile_editors_test.dart`; `mobile` |
| Alarms | `lib/features/shared/alarm_field.dart`, `lib/features/settings/alarm_settings_dialog.dart` | `lib/domain/alarms.dart`, `alarm_plan.dart`; `lib/data/alarm_repository.dart`, `alarm_device_store.dart`; native `AlarmDelivery.kt` and `Alarms.cs` | `test/alarm_test.dart`, `test/alarm_field_test.dart`, `test/alarm_migration_test.dart`, `test/alarm_sync_codec_test.dart`; [checkpoint](ALARM_BETA_2026_11_08.md) |
| Android reminders | `lib/platform/android/android_surfaces.dart` | `lib/data/notification_repository.dart`; `AndroidSurfaces.kt`, `ReminderRefreshJob.kt` under `android/app/src/main/kotlin/io/github/hik4/todorbit/` | `test/android_platform_test.dart`, `test/notification_repository_test.dart`; `notifications` |
| Drive snapshots / transfer | `lib/features/settings/backups_cloud_page.dart` | `lib/data/cloud/cloud_backup_service.dart`, `cloud_transfer_history.dart`, `google_drive_provider.dart`, `google_drive_auth.dart` in that directory; `lib/data/backup_service.dart` | `test/cloud/`, `test/cross_platform_backup_test.dart`; `drive` |
| Google Drive sync | `lib/features/shared/sync_status_button.dart`, `lib/features/settings/sync_settings_page.dart`, `sync_conflicts_dialog.dart` | `lib/app/sync_controller.dart`, `sync_runtime.dart`, `sync_background.dart`; `lib/data/sync_repository.dart`, `lib/data/sync_apply_repository.dart`, `lib/data/sync_resolution_repository.dart`, `lib/data/sync_restore_repository.dart` and their schema parts; `lib/data/cloud/sync_engine.dart`, `sync_pairing_service.dart`, `sync_batch_codec.dart`, `sync_workspace_format.dart`, `sync_generation.dart`, `sync_reset_service.dart`, `sync_problem.dart`; `lib/domain/sync/`; native scheduling in `ReminderRefreshJob.kt` / `NativeSyncScheduler.cs` | `test/sync_apply_repository_test.dart`, `test/sync_restore_repository_test.dart`, `test/sync_controller_test.dart`, `test/domain/sync/`, engine/pairing/codec/change-feed tests in `test/cloud/`; `sync`; [guide](GOOGLE_DRIVE_SYNC.md), [evidence](DRIVE_SYNC_RECOVERY_CHECKPOINT.md) |
| Android OAuth | `lib/platform/android/android_google_drive_auth.dart` | `MainActivity.kt` in the native directory above; identity in OS secure storage, access tokens in memory | `test/android_google_drive_auth_test.dart`; `drive`; real account acceptance separate |
| Android updates | `lib/features/settings/update_panel.dart` | `lib/platform/android/android_update_service.dart`; `AndroidUpdater.kt` in `android/app/src/github/kotlin/io/github/hik4/todorbit/` and `android/app/src/play/kotlin/io/github/hik4/todorbit/` | `test/android_update_service_test.dart`, `test/android_software_updates_page_test.dart`; `android-updates` |
| Windows updates | `lib/features/settings/update_panel.dart` | `lib/platform/windows_update_install.dart`, `lib/data/update_helper_launcher.dart`, `tools/update-helper.ps1` | `test/software_update_service_test.dart`, `test/update_helper_launcher_test.dart`; `windows-updates` |
| Android launcher widgets | `lib/features/mobile/mobile_settings.dart`, `lib/platform/android/android_surfaces.dart` | `AndroidSurfaces.kt` in the native main directory above; bounded read-only projections and device preferences; `lib/platform/android/android_widget_action.dart` routes authenticated commands through the shared controller | `test/android_platform_test.dart`, `test/android_widget_action_test.dart`; `tools/test-android-widgets.ps1` and on-device placement/reboot/update acceptance |
| Windows widgets | `lib/features/widget/native_widget_service.dart`, `lib/features/settings/widget_settings_page.dart` | `lib/data/widget_configuration_store.dart`; `experiments/widget-shell-probe/Program.cs`, `LifeManagerWidget.cs`, `CalendarWidget.cs` | `test/native_widget_service_test.dart`; `widgets`; packaged native self-test/manual checklist |
| Settings and recovery presentation | Windows `settings_hub_dialog.dart`, Android `mobile_settings.dart`; shared Sync, backup, privacy, hotkeys and theme forms | Existing profile stores, SyncController, BackupService and PrivacyManager | `settings-ui`; native widget and live cloud checks are separate |
| Hotkeys and shortcuts | `lib/features/settings/hotkeys_dialog.dart` (`HotkeysEditorView` embedded in Settings + `HotkeysDialog`), `lib/features/workspace/workspace.dart` | `lib/domain/hotkeys.dart`, `lib/data/appearance_preference_store.dart` | `test/hotkeys_test.dart`, `test/settings_hub_test.dart`; `hotkeys` |
| Preferences / portable settings | `lib/features/settings/settings_hub_dialog.dart`, `settings_transfer.dart` in that directory | Profile stores in `lib/data/`; controller coordinates changes | `test/settings_transfer_test.dart`, `test/profile_isolation_test.dart`; `settings` |
| SQLite / startup / restore | `lib/main.dart` | `lib/data/app_database.dart`, `migration_gate.dart`, `backup_service.dart`, `profile_fingerprint.dart` in that directory | `test/database_initialization_test.dart`, `test/migration_gate_test.dart`; `database` |

## Dependency direction

Presentation calls the shared `AppController`, repository and existing services.
`LifeRepository` and its `part` files own Flutter SQLite writes; pure domain code
does not import UI or native adapters. Profile JSON stores own device/preferences
data. Keep native platform calls in adapters and the method-channel boundary.
Do not move shared scheduling, recurrence, snapshot encryption or version parsing
into separate Android/Windows implementations. The Windows companion's narrowly
scoped writer never migrates schemas. Android native surfaces never write SQLite.

## Common paths

- A new task field crosses model, repository/schema, controller, editor, transfer
  and native readers. Use `database` plus the affected presentation tests; expand
  to full verification for schema or shared-model changes.
- Calendar layout starts in `calendar_view.dart`; recurrence behavior starts in
  `recurrence.dart` and `event_repository.dart`. Native Calendar is independent.
- Android reminder delivery crosses Dart projection, native alarm/job and lifecycle;
  host planning tests alone cannot prove notification delivery after reboot/Doze.
- Drive transport changes start in `google_drive_provider.dart`; encryption in
  `cloud_backup_codec.dart`; restore/startup in `backup_service.dart` and `main.dart`.
  Preserve `drive.appdata`, UUID versions, account pinning and Before Restore.
- Android update discovery is Dart; signature verification, permission and install
  are native GitHub flavor behavior. Play has a separate store flow and no installer.
  Release tooling is `tools/prepare-android-release.py` and `.github/workflows/android-release.yml`.
  Use `dev context android-signing` for the protected signing and verification-only checks.
- The application owns status and scheduling in `lib/app/update_controller.dart`. Both adapters use the authenticated `lib/data/signed_update_feed.dart` and share `lib/data/resumable_update_download.dart`; decimal
  presentation uses `lib/features/shared/download_size.dart`. See
  [download recovery](UPDATE_DOWNLOAD_RECOVERY.md) for persisted state and signing diagnostics.
- Small visual changes use the nearest shared control in `lib/features/shared/`;
  test the changed layout at compact width and larger text before broadening.

Read the [developer workflow](CODEX_WORKFLOW.md) for commands, agent clients and
interruption recovery.
