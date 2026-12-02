# Todorbit Android 1.0.19-beta.31 (Build 54) — Candidate Notes (Draft)

Production-signed Experimental Android candidate for GitHub distribution (`io.github.hik4.todorbit`), version `1.0.19-beta.31`, versionCode `54`, SQLite schema `30`, Sync protocol `2` (wire schema `29`). Previous published code: `53` (`v1.0.19-beta.30`).

## Changes

- **Opt-In Smart Import (`.todorbit` v1) — GitHub Experimental Prerelease**:
  - Adds Android `content://` `ACTION_VIEW` (`application/vnd.todorbit.import+json`) intake via `.SmartImportOpen` activity alias and in-app `.todorbit` document picker (`SMART_IMPORT_PICKER = 705`, distinct from `AndroidUpdater` `703`/`704`).
  - Isolates pending, leased, and delayed picker callbacks by active profile directory and restore generation across `Activity.recreate()`, App Lock transitions, and `TodoPilot` / `Life Manager` profile switches.
  - Enforces strict `1 MiB` / `250`-item admission limits, local dual-slot draft persistence, shared mobile **List** and **Calendar** previews with draft Undo/Redo, and create-only atomic **Apply** re-checked against App Lock at commit handoff.
  - Play Store AAB builds keep Smart Import disabled by default (`TODORBIT_SMART_IMPORT_ENABLED=false`).
- **SQLite Schema `30` & Mixed-Version Sync (`wire 29`)**:
  - Adds device-local `smart_import_receipts` (`schema 30`) with *Before upgrade* snapshot protection before migration while keeping Sync envelopes on wire schema `29`.
  - Fixes Sync apply-loop starvation (`recordConflict` key-scoped `recordSig`), `SyncEngine` continuation scheduling, pairing UI state freshness, and clean-profile `portable_preferences` initialization.

## Android Specifications

- **Package Name**: `io.github.hik4.todorbit`
- **Version Name**: `1.0.19-beta.31`
- **Version Code**: `54`
- **Target SDK**: API 36
- **Min SDK**: API 26
- **Architecture**: `arm64-v8a`, `x86_64`, `universal`
- **Production Certificate SHA-256**: `00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`
- **16-KiB Page Alignment**: Required across all native `.so` ELF libraries (`PAGE_SIZE=16384`).
- **Pre-Publication Gates**: Protected signing (`android-release.yml` with `verify_only=false`, `smart_import=true`), draft-asset API 36 16-KiB upgrade acceptance (`53 -> 54`), physical spare-OEM file open/share/picker acceptance, and physical Android Profile timing/memory capture remain required before publication.
