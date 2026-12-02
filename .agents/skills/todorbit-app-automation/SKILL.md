---
name: todorbit-app-automation
description: Drive and verify isolated Todorbit runtime scenarios through TDAT. Use for live workspace inspection, accessibility invocation, native gestures, durable-state evidence, or reusable runtime scenarios.
---

# Todorbit application automation

Run `./dev app list` and `./dev context app-automation` before creating a driver.
Use the [command and scenario guide](../../../docs/APPLICATION_AUTOMATION.md)
for prerequisites, supported actions and example invocations.

Choose the evidence that matches the acceptance criterion.

1. Use repository and application assertions for state and persistence.
2. Use widget tests for rendering and Flutter gestures. Use integration tests for the running Dart app.
3. Use HWND-scoped accessibility for release controls and navigation. Inspect once, then use an exact label and role or a runtime-proven ID.
4. Use guarded native input for physical drag, resize, shortcuts and system delivery. A dispatch receipt needs a visible or durable postcondition.
5. Use screenshots when geometry or rendering matters. Use Computer Use for an uncovered path, and ask the owner only for prerequisites that require them.

Use synthetic profiles and artifacts. Batch repeatable actions in a checked-in
scenario with explicit preconditions and resulting-state assertions. An
`assert-draft` should check row identity, exact time and unrelated data. Review
failure output with `./dev app show <session>`, repeat a prefix with
`-ThroughStep`, and remove retained synthetic files with `./dev app cleanup
<session>`. Keep meaningful failures as regressions. Use the ledger for valid
prior evidence and collect a fresh receipt for live scenarios.

`-InteractiveInput` permits brief foreground control. Stop if an unrelated
window takes focus. Use OS isolation for registry, shell and installer tests.
Never block waiting for a launched GUI app to exit when capturing stdout:
`tools/isolated-launcher/Program.cs` spawns via `CreateProcessW` with
`bInheritHandles = false` and `DETACHED_PROCESS`, then performs a bounded
`WaitForInputIdle` + `HasExited` check before returning its JSON receipt. If an
agent shell runs on an isolated Windows desktop (`WinSta0\exebox-*`),
interactive sign-in windows must be launched from the owner's desktop
(`WinSta0\Default`).

Use two distinct session lifecycles:
- **Temporary sessions** (`.buildlog/app/run-*` or `%TEMP%\Todorbit isolated GUI *`) for short-lived automated runs that clean up on pass. Never use `%TEMP%` for multi-stage OAuth, Sync, or owner-handover verification because OS temp cleanup can purge `%TEMP%` contents.
- **Persistent sessions** (`%LOCALAPPDATA%\TodorbitDev\TDAT\profiles\<session-id>`) via `./dev app session-create`, `session-resume`, `sessions`, `session-show`, and `session-cleanup` (or `TodorbitIsolatedLauncher.exe --persistent --name <id>` / `--resume <id>`). Persistent sessions enforce `launcher-owner.txt` + `launcher-meta.json` executable/SHA-256 ownership, duplicate-instance protection, and production-path isolation, and are never auto-deleted. Never print OAuth tokens, secrets, or encryption keys. When test harnesses stop a launched `Todorbit.exe` PID before removing its temporary or test profile, terminate the process tree (`taskkill /PID <pid> /T /F`) so spawned `TodorbitWidget.exe` / `--sync-background` children cannot hold `life_manager.sqlite` open.
For timing, use the [Calendar Profile workflow](../../../docs/TESTING.md#profile-calendar-and-capture-the-workspace).
For Android Smart Import, use a serial-bound, disposable 16 KiB emulator
with a hash-checked application and test APK pair (`lifecycle`, `native`,
`foreground`, or `all`). Prefer deterministic native/instrumentation lease and
profile barriers (`observe-lock`, `acknowledge-lock`, `legacy-profile.json` +
`recreate()`) over flaky emulator soft-keyboard PIN entry, and always pair
locked-UI assertions with independent persisted draft and SQLite table checks.
Read per-case `FailureDiagnostics` before rerunning and reuse the same build
for driver-only corrections. Follow the [Android runtime guide](../../../docs/SMART_IMPORT_VERIFICATION.md).

The [Smart Import Profile mode](../../../docs/APPLICATION_AUTOMATION.md#measure-the-staged-course-fixtures)
exercises synthetic file activation and draft work through Apply. TDAT
scenario elapsed time measures the harness and OS round trip. For device,
credential or other owner-dependent gates, preserve the receipt and follow the
[engineering handover policy](../../../docs/TODORBIT_ENGINEERING_PROTOCOL.md#l-stop-and-hand-over-owner-dependent-work).
