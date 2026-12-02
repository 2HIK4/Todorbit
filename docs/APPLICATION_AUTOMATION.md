# TDAT application automation

TDAT runs reusable UI and state checks against a staged Windows Release portable.
A scenario is the session boundary. Its launch, inspection, actions, assertions,
optional restart, close and cleanup share one owned process tree and disposable
profile. This route has no listener, production control endpoint or attach-to-PID
operation. It supports other workspaces through worktree-local scenario files.
The checked-in Windows workspace smoke uses the same launcher, database check
and capture as the Smart Import scenarios.

## Commands

PowerShell, from the worktree root. Use Python 3.11+, Windows PowerShell and a
trusted Windows Release bundle under `build` or `.buildlog`. The bundle must
carry `PORTABLE-MODE`, its build receipt, Flutter assets and companion. Stage a
Drive-disabled build with no private-test configuration. For Smart Import
use an enabled verification-only prerelease.

```powershell
$stage = '.buildlog/phase5/verification-only'
$exe = "$stage/portable/Todorbit/Todorbit.exe"
$manifest = "$stage/windows-artifacts.json"
./dev app list
./dev context app-automation
./dev app run windows-workspace-smoke -ApplicationBinary $exe
./dev app run smart-import-inspect -ApplicationBinary $exe -ArtifactManifest $manifest
./dev app run smart-import-inspect -ApplicationBinary $exe -ThroughStep inspect-calendar
./dev verify feature app-automation
./dev app show <session>
./dev app cleanup <session>
```

The inspect scenario launches the isolated portable, verifies List, invokes the
Calendar control through MSAA, checks the selected workspace and durable draft,
and captures the client. The scenario receipt contains matched controls and PNG
hashes. Paste the returned `run-xxxxxxxx` identifier for `show` or `cleanup`.
Completed steps emit structured observations. Output is JSON by default.

For physical acceptance use the Calendar scenario on an unobscured interactive
Windows desktop. Its validated geometry is a 1264 × 681 physical-pixel client
at 96 DPI, English, with the host set to Asia/Amman. Coordinate operations stop
if the client dimensions differ. The optional WinApp portable provides a
verified UIA invocation path for the initial Calendar selection. Stage the
official x64 ZIP under this worktree, verify the release digest and extract it
locally. WinApp can request foreground activation, so it requires the same
explicit opt-in. [WinApp release](https://github.com/microsoft/WinAppCli/releases/tag/v0.8.0)

```powershell
$fixed = '.buildlog/app-escape-fixed'
$exe = "$fixed/Todorbit/Todorbit.exe"
$manifest = "$fixed/windows-artifacts.json"
$winapp = '.buildlog/app-backend-poc/winapp/winapp.exe'
./dev app run smart-import-calendar-native -ApplicationBinary $exe -ArtifactManifest $manifest -InteractiveInput
./dev app run smart-import-calendar-native -ApplicationBinary $exe -InteractiveInput -WinAppBinary $winapp -ThroughStep week-moved
./dev app run 'smart-import-inspect,smart-import-search-native' -ApplicationBinary $exe -WinAppBinary $winapp -InteractiveInput
```

To build a fresh verification-only portable when a staged payload is absent,
run the existing release builder with the disabled-Drive config and copy
the resulting bundle to a new scratch directory.

```powershell
$config = Join-Path (New-Item -ItemType Directory -Force .buildlog).FullName 'app-drive-disabled.json'
'{"GOOGLE_DRIVE_ENABLED":false,"GOOGLE_DRIVE_CLIENT_ID":"","GOOGLE_DRIVE_CLIENT_SECRET":""}' | Set-Content -LiteralPath $config -Encoding utf8
./tools/build-windows-release.ps1 -GoogleDriveConfigPath $config -SmartImport -AllowDisabledDrive
$portable = ".buildlog/app-verification-$([guid]::NewGuid().ToString('N'))/Todorbit"
New-Item -ItemType Directory -Path (Split-Path -Parent $portable) | Out-Null
Copy-Item -LiteralPath build/windows/x64/runner/Release -Destination $portable -Recurse
'Todorbit portable profile' | Set-Content -LiteralPath "$portable/PORTABLE-MODE" -Encoding ascii
$exe = "$portable/Todorbit.exe"
```

Use a build containing the Escape fix for the full scenario. The batch
option accepts two to four registered scenarios and opens a separate session
for each. The Phase 5
artifact reproduces the original cancellation failure. For foreground
operations Windows can decline activation. Run from an interactive shell
and keep the isolated window foreground once it appears. The runner aborts
on unrelated focus or an obscured input point. Positional input changes the
physical cursor. Accessibility inspection and MSAA invocation need no
physical input.

## Author a scenario

Use `./dev app run -ScenarioFile <worktree-json> -ApplicationBinary <exe>`.
Start with a short inspection run, then turn the observations into a
versioned scenario. See [the inspection scenario](../tools/dev/app_automation/scenarios/smart-import-inspect.json)
or [the native Calendar scenario](../tools/dev/app_automation/scenarios/smart-import-calendar-native.json).
A version-1 document has `platform: "windows"`, optional `smartImport: true`
and fixture path, and ordered steps with distinct IDs. Pass `-Fixture` for a
synthetic file override. Each run starts with fresh data. `-ThroughStep`
replays the prerequisite prefix in a new session.

| Operation | Contract |
| --- | --- |
| `inspect` | Optional exact `selector.label`, numeric MSAA `selector.role`, or current observation `selector.scope` path. Defaults to 50 rows, capped at 150. Output reports match count and tree completeness. Request values explicitly with `includeValues: true`. |
| `invoke` | Exact label and optional role/scope. Requires one visible and enabled match in a complete tree. Flutter button role 43 can dispatch a default action even when the provider omits its action string. Assert the resulting state. |
| `assert-ui` | Assert provider state such as `selected`, `focused`, `visible`, `enabled` or an explicitly collected `value`. Use `absent: true` for a disappearance in a complete labelled tree. Tree paths identify the current snapshot and can change on navigation. |
| `click`, `scroll` | Use a selector with usable bounds or a physical client-pixel `at: [x, y]`; scrolling needs signed `notches`. |
| `drag`, `resize` | Use a selector plus optional fractional `anchor` or an explicit client point. Give a `by: [dx, dy]` vector or 3–24 relative `moves`, optional `holdMs`, and `cancel: true` to send Escape while held. Resize selects the desired edge as the start. `captureHeld` adds a bounded window capture while the proposal is live. |
| `keys`, `text` | Send supported keys by name or bounded Unicode input to the verified foreground window. Focus the intended field first and assert resulting text, filtered rows or saved state. |
| `assert-db`, `assert-draft` | Direct read-only, transactional SQLite state or checksum-and-parity-validated draft slots. Check `expect` fields, exact `sameAs` a prior assertion, or `preserve` named fields from prior step IDs. Use `record: true` only for an observation baseline. Times are normalized to UTC. |
| `screenshot`, `restart` | Capture the app client with a bounded worker. Restart closes the owned job and opens the same isolated profile, optionally with `redeliver: true`. Follow restart with a state assertion. |

Assertions poll with `wait` in seconds. Use `stableMs` for no-change checks
after deferred persistence. Input dispatch, a screenshot and a state assertion
are distinct evidence. A raw receipt records each step, including `NOT RUN`
after failure or a blocked prerequisite. A targeted prefix marks later
steps `SKIPPED`. Compare screenshot pixels only for
visual checks. MSAA reported offscreen, selection and bounds are provider
observations. For instance, the staged Calendar reported some event-card
bounds at a stale scroll offset, while its time ruler and screenshot showed
the actual card. Use a guarded measured point on that surface until the
provider geometry is confirmed reliable.

## Architecture and reuse

| Boundary | Reuse and implementation |
| --- | --- |
| Host and Flutter | Existing unit/Drift, widget, `integration_test` and FlutterDriver harnesses remain the first choices for their respective acceptance criteria. Existing fault injection, migration, synthetic fixtures, impact, and content-addressed host evidence stay with their TDAT suites. |
| Windows | The Phase 5B portable build/hash checks, profile computation and Flutter child timing now share a TDAT module with Smart Import delivery. Existing MSAA consent remains in the shared provider. Scenario sessions add suspended Job ownership, scope/role filtering, guarded segmented SendInput and client capture. |
| Android | Serial-bound ADB and a test APK drive URI delivery on a disposable 16 KiB emulator. Each case resets the app profile and records its own outcome. Failed cases retain synthetic UI labels, visible package IDs, activity launches and bounded filtered logs. The hosted workflow can reuse the exact hash-checked APK pair from an earlier run on the same branch. [Hosted evidence](SMART_IMPORT_PHASE5B.md#hosted-android-verification-2026-12-01). |
| Persistence and lifecycle | Direct SQLite fingerprints cover planner/journal/receipt tables. Draft slot checks confirm identity and exact times. Database baselines use one read transaction. Artifacts and scenarios carry hashes, and live receipts require fresh evidence. |
| Visual and performance | Existing `dev screenshot` is an offscreen Flutter layout lab. App scenarios capture the actual client. The existing [Calendar Profile driver](TESTING.md#profile-calendar-and-capture-the-workspace) collects frame/raster, stack and heap evidence. Scenario elapsed time includes helper and wait overhead. |

Microsoft UIA and MSAA have no separate installer cost here. The in-box MSAA
bridge offers bounded PID/HWND inspection and proven invocation on Flutter.
Windows SDK Inspect and Accessibility Insights are useful manual UIA/MSAA
diagnostics and require separate tools. WinApp CLI v0.8.0 (MIT, x64 portable
ZIP 128 MB) returned mostly chrome from the top-level HWND on the staged
artifact and 23 elements from its Flutter child. Its UIA InvokePattern switched
List to Calendar, independently confirmed through MSAA. It is optional and adds
JSON selectors and agent integration. A `focus` probe also returned
`foreground_not_target` when Windows denied activation. TDAT keeps its built-in
MSAA path for unattended inspection, the preexisting migration check and
dependency-light CI. [UI Automation](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-uiautomationoverview)
[Windows Inspect](https://learn.microsoft.com/en-us/windows/win32/winauto/inspect-objects)
[WinApp UI automation](https://learn.microsoft.com/en-us/windows/apps/dev-tools/winapp-cli/ui-automation)

SendInput is an in-box Windows API requiring an interactive desktop and allowing
physical gestures through the normal input path. The same-session mutex prevents
competing TDAT injectors. TDAT checks HWND ownership, foreground and hit target,
and releases acquired input on failure. WinApp has its own coordination; do
not run external desktop drivers during the same TDAT gesture.
[SendInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput)

Flutter widget/integration tools are already SDK dependencies and work in CI.
`ValueKey` supports widget finds. `Semantics.identifier` adds a semantic node
which Flutter documents as Android `resource-id`; verify it on actual builds
before selecting by OS ID. The Windows experiment found the labelled controls
on the built artifact and exposed no AutomationId for the new identifiers.
The two Flutter preview tests resolved the identifiers. Android resource-ID
mapping for this build still needs device evidence. Labels stay user-facing
and localizable. DevTools and
VM service timelines belong to isolated Profile builds. Raw release timestamps
and startup readiness provide wall-clock latency evidence only.
[Flutter testing](https://docs.flutter.dev/testing/overview)
[Semantics identifiers](https://api.flutter.dev/flutter/semantics/SemanticsProperties/identifier.html)
[DevTools Performance](https://docs.flutter.dev/tools/devtools/performance)

ADB is already available through Android SDK Platform Tools. AndroidX UI
Automator fits app and system accessibility flows on disposable devices with
instrumentation synchronization and stable selectors. Espresso fits native
View/instrumentation checks and is useful for app/activity lifecycle. Flutter
runs its own widget tree. Patrol is an open-source Flutter/native E2E option
with additional CLI/build and test runner setup. Existing ADB/UI Automator and
test APKs cover the current delivery boundary, so adding a Patrol test
dependency or a shared Windows/Android driver is deferred. Recording and replay
can use WinApp for exploratory recording. Reviewed JSON assertions remain the
versioned verification entry point. [ADB](https://developer.android.com/tools/adb)
[UI Automator](https://developer.android.com/training/testing/other-components/ui-automator)
[Espresso](https://developer.android.com/training/testing/espresso)
[Patrol](https://patrol.leancode.co/)

## Measure the staged course fixtures

Run the same Release preview scenario at each staged seed-42 input size.
The receipt records process-to-window-and-profile readiness, per-step
wall time, the durable row count and zero planner/journal/receipt changes.

```powershell
$fixtures = @{25='import-c66f410a';100='import-3d84abc9';250='import-c9d47901'}
foreach ($count in 25,100,250) {
  $inputFile = ".buildlog/fixtures/smart-import/$($fixtures[$count])/course.todorbit"
  $run = ./dev app run smart-import-course-preview -ApplicationBinary $exe -Fixture $inputFile | ConvertFrom-Json
  if ($run.status -ne 'PASS') { throw $run.reason }
  $receipt = Get-Content -LiteralPath $run.receipt -Raw | ConvertFrom-Json
  $course = $receipt.steps | Where-Object id -eq 'course-ready'
  if ($course.result.rowCount -ne $count) { throw "Unexpected course row count for $count" }
}
```

Compare repeated runs only with the same build, display and host conditions.
Collect UI/raster, missed frames and heap on an isolated Profile build using
the [performance handover](SMART_IMPORT_PHASE5B.md#native-interaction-and-performance).
Use `./dev verify feature smart-import-performance` for the host parser,
draft and Apply timing suite.

For Windows frame evidence, use the existing Calendar Profile driver with
a fresh run name for each fixture. It sends a real warm file activation
to its own isolated process and drives Flutter widgets through the Profile
extension. Keep these measurements separate from the Windows Release
native pointer receipts.

```powershell
flutter.bat build windows --profile --no-pub --target test_driver/driver_main.dart --dart-define=TODORBIT_SMART_IMPORT_ENABLED=true --dart-define=GOOGLE_DRIVE_ENABLED=false
powershell.exe -NoProfile -NonInteractive -File tools/dev/profile-calendar.ps1 -Run smart-import-profile-25 -SmartImportFixture .buildlog/fixtures/smart-import/import-c66f410a/course.todorbit
```

Repeat with distinct run names and the staged 100- and 250-item inputs
above. The runner writes identity, raw timeline and CPU samples, settled
driver timings, UI and raster distributions, and memory snapshots under
`.buildlog/refinement/<run>`. Apply is exercised on the disposable
database. The harness does not drive the physical cursor.

## Trust boundary and remaining platform gates

Run trusted builds and reviewed scenarios against synthetic content. A copy,
fresh Roaming/Local paths and a Job isolate app files and process ownership.
The Windows user registry, shell, account, desktop and OS stores are shared.
Keep custom laptop scenarios within planner and workspace operations. Use a
clean VM or Windows Sandbox for installer/Explorer, startup registration,
notifications and other system mutations. The installer uses lowest privileges,
LocalAppData and HKCU associations. Source review alone does not prove
installer/uninstaller behavior in a separate local account. See
[the prepared guest procedure](SMART_IMPORT_PHASE5B.md#windows-guest).

Failed runs keep synthetic inputs, profile and screenshots under
`.buildlog/app/<session>`. A successful run removes copied data by default.
Receipts and captures remain. `-KeepSession` retains closed-run data for
diagnosis. Cleanup requires a matching worktree receipt, confirmed job stop and
an ordinary non-reparse tree.

TDAT supports two isolated session lifecycles:
- **Temporary sessions** (`.buildlog/app/run-*` and `%TEMP%\Todorbit isolated GUI *`) for short-lived automated checks. Because OS temp maintenance can purge `%TEMP%`, never store multi-stage OAuth, Sync or owner-handover profiles in `%TEMP%`.
- **Persistent sessions** under `%LOCALAPPDATA%\TodorbitDev\TDAT\profiles\<session-id>` for multi-stage verification, application restarts, OAuth sign-in, Sync testing and owner handovers. Manage them with `./dev app sessions`, `./dev app session-create <id> -ApplicationBinary <exe>`, `./dev app session-resume <id> -ApplicationBinary <exe>`, `./dev app session-show <id>`, and `./dev app session-cleanup <id>` (or directly via `TodorbitIsolatedLauncher.exe`). Persistent sessions are never auto-deleted, enforce strict `launcher-owner.txt` + `launcher-meta.json` executable/SHA-256 ownership, reject duplicate running instances, reject production profile paths, and never print OAuth tokens, secrets or encryption keys.

Persistent connections, arbitrary commands,
OS-level account isolation, screen recording and automated visual comparisons
are outside the app command's current scope. `tools/isolated-launcher/Program.cs` spawns via `CreateProcessW` with
`bInheritHandles = false` and `DETACHED_PROCESS`, then runs a bounded startup
liveness check (`WaitForInputIdle` + `HasExited`) so callers capturing its JSON
receipt never hang waiting for a long-lived GUI process to close. When an agent
shell executes on an isolated Windows desktop (`WinSta0\exebox-*`), interactive
GUI sign-in must be launched on the owner's desktop (`WinSta0\Default`).

Android requires an authorized empty 16 KiB emulator and pinned debug/test APKs.
Signed upgrades need the matching signer, OEM acceptance needs disposable
physical hardware and the Drive scenarios need authorized dedicated test
workspaces. See [the verification handover](SMART_IMPORT_PHASE5B.md).

For agents, [AGENTS.md](../AGENTS.md) routes to the
[repository skill](../.agents/skills/todorbit-app-automation/SKILL.md).
The installed Gemini CLI listed the skill as enabled from the project checkout
alongside user skills. The existing Gemini and Claude root imports remain the
entry points. Codex can follow the repository route explicitly. Automatic
discovery in Codex, Claude and Antigravity was not exercised for this new skill.
One canonical project file supports both project and user agent workflows.
