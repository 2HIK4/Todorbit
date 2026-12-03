# Todorbit v1.0.19-beta.31 (`1.0.19-beta.31+54`) — Experimental Release Notes

Experimental prerelease from [`35e90e4`](https://github.com/2HIK4/Todorbit/commit/35e90e48076bd0f251970ada7e97b3d20749e960) on `feature/todorbit-beta27-refinement`, SQLite schema `30`, Sync protocol `2` (wire schema `29`). Previous published experimental version: [`v1.0.19-beta.30`](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.30) (`53`). `Stable` and `main` remain separate.

See the [Smart Import user guide](import-protocol/AI-GUIDE.md) and the [publication record](TODORBIT_BETA_31_CANDIDATE.md).

## Summary of Changes

- **Opt-In Smart Import (`.todorbit` v1)**:
  - Introduces the local-first, create-only `.todorbit` v1 import format (`application/vnd.todorbit.import+json`), JSON Schema Draft 2020-12 contract, offline AI generation guide/prompt, and eight self-contained examples under [docs/import-protocol/](import-protocol/README.md).
  - Enforces strict admission limits (`1 MiB` input, `250` items, `1,000` references, `8` JSON nesting levels, `20,000` values), dual-slot atomic local draft checkpoints (`smart_import/draft-{0,1}.json`), shared **List** and **Calendar** previews with draft Undo/Redo, and explicit create-only atomic **Apply** guarded against App Lock revocation at commit handoff (`transactionWithCommitGuard`).
  - Adds Windows per-user `.todorbit` file association (`Todorbit.Import.1`, `--import-file`), Explorer drag-and-drop delivery, and Android `content://` `VIEW`/document picker intake (`SmartImportDelivery.kt`, request code `705`), all gated behind the prerelease `-SmartImport` (`TODORBIT_SMART_IMPORT_ENABLED=true`) opt-in so source/Stable builds stay disabled by default.
- **SQLite Schema `30` & Wire Schema `29` Sync Compatibility**:
  - Adds device-local `smart_import_receipts` in SQLite schema `30` (`AppDatabase.currentSchemaVersion = 30`) with forward migrations from prior schemas and automatic *Before upgrade* snapshot protection (`MigrationGate`).
  - Keeps Google Drive incremental Sync envelopes on wire schema `29` (`syncRecordSchemaVersion = 29`) with no Sync capture triggers on `smart_import_receipts`, preserving bidirectional Standard and Private Encrypted Sync interoperability with schema-29 Beta 30 clients.
  - Updates `TodorbitWidget.exe` (`MaximumSchemaVersion = 30`) while ensuring older schema-29 binaries refuse schema-30 databases without modifying bytes.
- **Google Drive Sync Reliability & Clean-Profile Defaults**:
  - Fixes Sync apply-loop starvation past the `128`-group cycle budget when blocked `recordConflict` groups coexist with unblocked groups (`SyncApplyRepository` causal order + `conflictKeys`-scoped `recordSig`).
  - Schedules automatic `SyncEngine` continuation cleanly after `_running` and lease release without dropping continuation timers on `localOnly` (`pending == 0`) watcher ticks, and propagates live `Waiting to apply: N`, `Setting up sync`, and `Initial sync in progress` UI states (`SyncController`, `SyncSettingsPage`).
  - Prevents untouched fresh profiles from seeding factory-default values into `portable_preferences` on workspace join while preserving intentional customizations and upgraded settings (`AppController.initialize`).
- **TDAT & Platform Reliability**:
  - Hardens `tools/isolated-launcher` with detached `CreateProcessW` startup and persistent TDAT session management (`%LOCALAPPDATA%\TodorbitDev\TDAT\profiles\`), adds TDAT Windows application automation (`.\dev app`), and fixes Android `SmartImportDelivery` callback isolation across `Activity.recreate()`, App Lock transitions, and `TodoPilot` / `Life Manager` profile switches.

## Upgrades, Compatibility & Safety

- **Database Upgrade**: Upgrading from Beta 30 (`schema 29`) to Beta 31 (`schema 30`) prompts for approval and writes a verified *Before upgrade* SQLite backup before migrating. Export an independent backup before updating.
- **No Downgrade Migration**: Do not open a migrated schema-30 database in Beta 30 or earlier binaries; to roll back, restore the *Before upgrade* snapshot in a compatible prior installation.
- **Mixed-Version Sync**: Schema-30 Beta 31 and schema-29 Beta 30 peers can coexist in Standard and Private Encrypted Sync workspaces (`wire schema 29`), with Smart Import receipts remaining strictly local to the importing device.
- **Channel & Verification Disclosures**: Windows binaries remain unsigned and may trigger SmartScreen; Android GitHub APKs carry the production signing certificate (`00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`) with verified API 36 `16 KiB` signed in-place upgrade from Beta 30 (`53 -> 54`) and Windows Sandbox automated/manual acceptance. Elevated Windows WPR GPU/composition recording, full physical Android Profile perf/memory capture, and physical spare-OEM Android smoke testing are formally deferred past Beta 31 Experimental under owner approval ([DEFERRED_VERIFICATION.md](DEFERRED_VERIFICATION.md)).
