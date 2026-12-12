# Todorbit cumulative manual acceptance

## Checklist interaction batch

**NOT RUN** for owner acceptance. Open the isolated Windows Dev portable
candidate with synthetic tasks. Review the default and named checklist
headers and progress in light, dark, and a custom theme. Focus the task title,
remove a checklist item, and press Ctrl+Z. Check text Undo with an active
field, consecutive Add focus, the compact floating notification, long-item
expansion, pointer dragging and cancellation, and a three-line entry with
Windows IME. Reopen the task to confirm its saved order. On an isolated Android
candidate, exercise the 320 dp layout with 150% text and the software keyboard,
including the add button and touch dragging. Record the exact artifact hash
and device in the owner session.


Keep this file as the open checklist. Report each ID with the exact build or APK SHA-256, device and OS, result, and a sanitized receipt path. Use synthetic records only. Leave an item open when a prerequisite is missing.

| ID | Priority | Platform and version | Todorbit Dev | Stable evidence | Isolated Drive |
| --- | --- | --- | --- | --- | --- |
| SI-01 | P1 Stable gate | Spare physical ARM64 Android, published Beta 31 build 54 to verified Beta 32 build 55 | Practice only | Production signer/OEM evidence for promotion. Recheck a rebuilt Stable candidate where required. | No |
| SI-02 | P1 Stable gate | Windows 11 physical desktop, exact Beta 32 portable or Smart Import Profile companion build | Profile rehearsal only | Yes, with the exact build and native trace recorded | No |
| SI-03 | P1 Stable gate | Physical ARM64 Android, Smart Import enabled Profile build of the Beta 32 application source | Yes, as an isolated Profile build with the same source and limits | Performance evidence only | No |
| SI-04 | P1 Stable gate | Isolated Windows and physical Android clients with verified Beta 32 production configuration | No | Yes, for the exercised Sync mode and exact binaries | Yes |

## Desktop task-list responsive layout

Status: **OWNER ACCEPTANCE REPORTED PASS** on `fix/desktop-responsive-layout`
at Experimental baseline `b05f35d049bd6148dfdfedfb17026e191ec5c10f`.
Automated geometry checks cover 800 × 600, 1440 × 900, 1920 × 1080 and
3440 × 1440 logical pixels. The isolated Dev app was built and launched; the
owner confirmed visual acceptance on 2026-12-09. No screenshots were attached.

Dev Debug build completed on 2026-12-09. Executable:
`build\windows\x64\runner\Debug\TodorbitDev.exe`
(SHA-256 `6CA5D52DFE02FC3BE9F284139130C1399B19889F7EAA0B5B0B22ECB62EED27BE`).
Built from the responsive workspace source (SHA-256
`D6538A5068C2020F535C1A213EB03B1007C8A373B1520564CA4EE59FEDC194F0`) and
launched as PID 28516. Disposable profile root:
`.buildlog\responsive-layout-acceptance\profile-20261209-133110\`.

Build a Dev Debug binary without changing the source application version:

```powershell
$previousDevBuild = $env:TODORBIT_DEV_BUILD
$env:TODORBIT_DEV_BUILD = '1'
flutter.bat build windows --debug --dart-define=TODORBIT_DEV_BUILD=true
$buildExitCode = $LASTEXITCODE
$env:TODORBIT_DEV_BUILD = $previousDevBuild
if ($buildExitCode -ne 0) { throw 'Todorbit Dev Debug build failed.' }
```

Launch `build\windows\x64\runner\Debug\TodorbitDev.exe` with fresh
`APPDATA` and `LOCALAPPDATA` directories beneath
`.buildlog\responsive-layout-acceptance\profile\`. Set both values explicitly
on `ProcessStartInfo` before starting the executable. Verify the child
environment and the resolved profile
`APPDATA\TodorbitDev\TodoPilot` are inside that disposable root.

```powershell
$profileRoot = Join-Path (Get-Location) '.buildlog\responsive-layout-acceptance\profile'
$roaming = Join-Path $profileRoot 'Roaming'
$local = Join-Path $profileRoot 'Local'
New-Item -ItemType Directory -Force -Path $roaming, $local | Out-Null
$exe = (Resolve-Path 'build\windows\x64\runner\Debug\TodorbitDev.exe').Path
$startInfo = [System.Diagnostics.ProcessStartInfo]::new()
$startInfo.FileName = $exe
$startInfo.WorkingDirectory = Split-Path -Parent $exe
$startInfo.UseShellExecute = $false
$startInfo.EnvironmentVariables['APPDATA'] = $roaming
$startInfo.EnvironmentVariables['LOCALAPPDATA'] = $local
if ($startInfo.EnvironmentVariables['APPDATA'] -ne $roaming -or
    $startInfo.EnvironmentVariables['LOCALAPPDATA'] -ne $local) {
  throw 'Dev profile environment was not isolated.'
}
$resolvedProfile = [IO.Path]::GetFullPath(
  (Join-Path $roaming 'TodorbitDev\TodoPilot')
)
$profilePrefix = [IO.Path]::GetFullPath($profileRoot).TrimEnd('\') + '\'
if (-not $resolvedProfile.StartsWith(
  $profilePrefix,
  [StringComparison]::OrdinalIgnoreCase
)) {
  throw 'Resolved Dev profile is outside the disposable root.'
}
$devProcess = [System.Diagnostics.Process]::Start($startInfo)
Write-Host "Todorbit Dev PID: $($devProcess.Id)"
Write-Host "Isolated profile: $resolvedProfile"
```

Inspect Today, All Tasks, Anytime, Category, Project, saved view, and Calendar
at a small window size, normal size, maximized size, and ultrawide size. Check
that task rows and current/Past Events sections grow with the workspace, New
Task stays inside the page's trailing inset, Calendar controls remain aligned,
and resizing back down preserves the existing compact layout. Record the
actual Dev binary identity, profile path, screenshots and owner result here.
Do not use the installed Stable/Experimental profile.

## Owner acceptance report (2026-12-05)

The owner reported successful results for all four Stable promotion checks.
The report records completion of the manual session. Package, device and
measurement evidence is pending review for the promotion decision.

| ID | Owner result | Available independent evidence | Evidence needed to close |
| --- | --- | --- | --- |
| SI-01 | Pass reported | Exact signed x64 Beta 32 upgrade and Android OS consent in emulators. | Physical ARM64 device and OS, APK identities and sanitized upgrade/OEM delivery result. |
| SI-02 | Pass reported | Exact Windows Beta 32 Sandbox bridge and prior Windows Profile evidence. | WPR composition trace or sanitized summary with build, refresh rate, gesture results and missed frames. |
| SI-03 | Pass reported | Prior host performance and Android emulator evidence. | Physical Android Profile build and device, measured UI/raster frames and memory for the fixtures. |
| SI-04 | Pass reported | Prior live Sync receipts and Beta 32 packaged/synthetic Sync checks. | Exact builds, exercised Sync mode and sanitized paired convergence result showing the preview stayed local and Apply converged once. |

## Stable decision for 1.0.19

For this promotion, the required behavior is checked on isolated runtimes and
artifact receipts. SI-01 OEM-only behavior, SI-02 elevated composition
measurements, SI-03 physical Profile and memory measurements, and SI-04
another live Drive pairing remain deferred. Their owner-reported results
are recorded above. Use the existing steps if these checks are resumed.
The protected builds still require exact package acceptance and approval.

## SI-01 · Physical Android OEM and upgrade

Setup. Use a clean spare ARM64 phone or separate empty Android user. Verify the published Beta 31 arm64 APK and the unpublished Beta 32 arm64 APK against their recorded hashes. Use the same Android user for both. Stage minimal.todorbit and mixed.todorbit over USB.

1. Install Beta 31. Create a synthetic task and event, create a local snapshot, and open mixed.todorbit from Files. Leave its preview unapplied. Close the app.
2. Open the Beta 32 APK with Files. Confirm the Android Update prompt and reopen Todorbit.
3. Check that the task, event, snapshot and unapplied draft survived. Reopen the snapshot only in a separate disposable recovery profile if restoration is needed.
4. Discard the draft. Share minimal.todorbit from Files to Todorbit and verify its preview. Discard it and repeat via the app picker. Apply the picker preview once.
5. Background Todorbit, reopen it, and confirm one imported task with the expected existing records. Reopen the same file and observe duplicate/replay handling.

Expected. Android accepts the same-signer upgrade. System open, share and picker deliver the intended file. Preview alone writes nothing to the planner, and the applied task remains after restart.

## SI-02 · Windows composition trace

Setup. Use an unobscured physical Windows desktop and a disposable profile. Use the existing TDAT Smart Import calendar native scenario and the supplied synthetic fixtures. Save the trace locally.

1. Open an elevated terminal and run wpr.exe -start GPU -start DesktopComposition -filemode.
2. Run the Smart Import calendar native scenario from the linked handover. Exercise held task drag, both resize edges, Month drop, and Escape cancellation on the synthetic draft.
3. Run wpr.exe -stop with an output path under the local evidence directory. Record the display refresh rate, input/step timestamps, and the isolated process and binary hash.

Expected. A trace contains the isolated process and gesture windows, with presentation misses recorded. Cancel leaves draft dates and planner state intact. Review measured behavior against the display refresh budget.

## SI-03 · Physical Android Profile and memory

Setup. Use the same spare device and a separate empty Profile lane with Smart Import enabled and Drive disabled. Use the seed-42 course fixtures under fixtures and attach Flutter DevTools with the existing Profile procedure.

1. For each size, record the idle baseline and import into a fresh disposable profile.
2. Measure input-to-preview, scrolling, search, Calendar navigation, drag and resize, Undo/Redo, and Apply. Record UI/raster timing, missed frames, peak and settled memory.
3. Restart and confirm the applied result. Save the trace and actual build identity.

Expected. Each fixture remains within current import limits, the flow remains responsive enough for review, and the evidence identifies actual device and timing conditions. Apply persists its records. Report measured results rather than inferring a performance pass.

## SI-04 · Isolated Sync convergence

Setup. Use the checksum-verified Beta 32 production-equivalent packages in fresh TDAT persistent Windows and empty Android profiles. Use a dedicated Google account and a newly named disposable workspace. Sign in directly in the app. Start with Standard Sync. Use a separate disposable workspace for Private only if the acceptance requirement calls for that mode.

1. Pair both clients to the disposable workspace and give each a synthetic task.
2. Open minimal.todorbit on Android and leave it in preview. Sync both clients and confirm the draft produces no remote task.
3. Apply once on Android. Sync Android, then Windows. Confirm each synthetic task and exactly one newly imported task on both clients.
4. Reopen both apps and sync again. Verify no duplicate, unexpected conflict or pending operation remains. Record the final status and last successful sync.

Expected. Only applied changes converge, with original tasks intact. Preserve the test workspace until evidence review.

## Evidence carried forward

Dev 4 to Dev 5 passed the signed-feed Windows restart update in isolation,
including SQLite integrity and the retained task. The updated Dev binary
opened a synthetic Smart Import preview without planner or receipt writes.
These Dev checks do not need another manual test.

Reuse accepted Dev 3 to Dev 4 update coverage, the exact Beta 32 Windows Sandbox migration and integrity receipt, the Android signer/16 KiB/runtime receipts, and TDAT Smart Import parser, safety and draft coverage. Public download and signed-feed verification are publication checks. Additional screenshots, physical widget checks, general Drive backup retests and notification demonstrations remain deferred unless a changed risk makes them necessary.

## Maintaining the ledger

Keep each manual check once. Close it with the exact build, device, result and evidence, or supersede it with a linked receipt. Carry forward unfinished checks and material limitations. Bundle noncritical owner tests when requested. TDAT evidence can close a manual row only when it exercises the same behavior and environment. Required promotion checks remain open until their evidence exists.
