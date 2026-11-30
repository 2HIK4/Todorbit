# Smart Import Phase 5B handover

**BLOCKED ON OWNER ACTION.** The [Phase 5 assessment](SMART_IMPORT_PHASE5.md)
preserves passing host evidence, artifact provenance and exact-candidate
release requirements. Phase 5B reused those artifacts and host receipts.

| Release gate | Evidence and prerequisite |
| --- | --- |
| Windows portable upgrade, rollback and older binary protection | **PASS**, staged enabled Release portable. TDAT targeted the process's Flutter child window and invoked the named consent button through MSAA. It proved schema 29 before consent, schema 30 afterward, matching planner and Sync tables, the new receipt index and a compatible Before upgrade backup. The published older executable refused a migrated copy without changing its bytes and opened a separate copy restored from the backup. The current companion persisted a different theme on a schema-30 copy. The prior companion rejected that write on schema 30, preserved the bytes and could write on the restored schema-29 copy. |
| Windows installer and Explorer | **BLOCKED** on a clean guest with enough memory. The offline guest payload is ready. Installed association/uninstall, Explorer delivery and the upgrade from the previous installer remain open. [Guest procedure](#windows-guest). |
| Native Windows Calendar | **PARTIAL**, enabled Release portable. Windows SendInput resized a Week event from 10:00–11:30 to 10:00–13:00 and dropped it in Month from November 30 to 23. Undo and Redo restored both date states. Both retained draft slots passed checksum validation. Planner, journal and receipt writes were zero. Timed event-body moves in Day and Week made no observed edit with the single-stroke driver. A segmented move and active pointer cancellation remain open. [Native interaction and performance](#native-interaction-and-performance). |
| Android URI delivery and signed upgrade | **BLOCKED** on a disposable 16 KiB runtime and matching-signer candidate. ADB saw no attached device. Three existing AVD definitions and an API 35 Google Play x86-64 image were present. The SDK had no installed 16 KiB test image. [Android procedure](#android). |
| Actual Standard and Private Sync | **BLOCKED** on authorized disposable Drive workspaces and Drive-enabled builds. Existing TDAT Smart Import Sync evidence uses local production codecs and synthetic peers. [Paired Sync procedure](#paired-sync). |
| Experimental integration | **PENDING OWNER AUTHORIZATION**. The remote `feature/todorbit-beta27-refinement` head and the checkout's merge base both resolve to `4b5e36065eb3dc29b11e0aa47d04e71c58f98cd6`. There were no intervening Experimental changes at the check. |

Upgrade receipt `.buildlog/verify/smart-import-windows-9b109b0caee347deb425aaa7d3fed318/result.json`
and Calendar receipt `.buildlog/phase5b-calendar-skashlkp/result.json` bind
the EXE, AOT and companion hashes. The first also binds the published ZIP.
The two artifact manifests under `.buildlog/phase5/verification-only/` bind
the Windows installer and portable ZIP and Android app and fixture APKs to
`b28e2c67c0e9b5368a3658ae590e9a657fe80cae`, build `1.0.19-beta.30+53`.
The Windows candidate is Smart Import enabled and Drive disabled. The old
installer, ZIP and signed x64 APK are in
`.buildlog/phase5/previous-v1.0.19-beta.30/`.

Cleanup verification matched `.buildlog/smart-import-kx72chio/` to its
creating TDAT receipt. Its owner and path matched, there were no reparse
points, and all 17 synthetic files could be opened exclusively. Only that
directory was removed and its absence was verified. The new upgrade run's
scratch cleanup passed. The Calendar profile is retained locally as evidence.
Phase 5B changed tooling and documentation. It established no new production
defect.

## Windows guest

Re-run the portable migration separately with the staged Release bundle.

```powershell
$portable = '.buildlog/phase5/verification-only/portable/Todorbit/Todorbit.exe'
$previous = '.buildlog/phase5/previous-v1.0.19-beta.30/Todorbit-1.0.19-beta.30-win-x64-portable.zip'
./dev runtime windows upgrade -Scenario smart-import -ApplicationBinary $portable -PreviousPortable $previous -PreviousSha256 7421ca6d61a84c32e9c1462490732d0356d7a2a11d745b4a7f365cb31055a7d2
```

Use a fresh Windows 11 Sandbox or disposable Windows 11 VM with a clean local
test user who can run the per-user installer. Sandbox and the hypervisor
are enabled on this host. Available memory was about 1.0–1.3 GiB, below the
[Sandbox minimum](https://learn.microsoft.com/windows/security/application-security/application-isolation/windows-sandbox/windows-sandbox-configure-using-wsb-file).
Close memory-heavy applications or use a clean guest with sufficient memory.
From the Smart Import worktree, open the dedicated configuration.

```powershell
$stage = '.buildlog/sandbox-acceptance-ab9f03807f4a4cf2961884b7cb18d5ee'
Start-Process -FilePath (Join-Path $env:SystemRoot 'System32/WindowsSandbox.exe') -ArgumentList ('"{0}"' -f (Resolve-Path "$stage/Todorbit-Acceptance.wsb").Path)
```

The guest maps `payload` read-only at `C:\TodorbitPackages` and `results`
at `C:\TodorbitResults`. The latter exports `acceptance.json`. Expect
separate schema-30 installed and portable profiles, 56 tables, integrity OK,
companion self-test, the quoted ProgID delivery command, unchanged database
bytes on same-candidate reinstall, and removal of the association on
uninstall. To regenerate the stage, run the following.

```powershell
& ./tools/prepare-windows-sandbox-acceptance.ps1 -PackagesDirectory .buildlog/phase5/verification-only -VerificationOnly -PreviousSetup .buildlog/phase5/previous-v1.0.19-beta.30/Todorbit-1.0.19-beta.30-win-x64-setup.exe -PreviousSetupSha256 2be7370a17432451a3ce2967386ea5fc686ba95bededd5bea20edeba3b96cca0
```

For a clean previous-installer test, close that Sandbox and prepare a new
configuration that retains the maps and offline settings.

```powershell
[xml]$config = Get-Content "$stage/Todorbit-Acceptance.wsb" -Raw
$null = $config.Configuration.RemoveChild($config.Configuration.LogonCommand)
$config.Save((Join-Path (Resolve-Path $stage).Path 'Todorbit-Manual.wsb'))
Start-Process -FilePath (Join-Path $env:SystemRoot 'System32/WindowsSandbox.exe') -ArgumentList ('"{0}"' -f (Resolve-Path "$stage/Todorbit-Manual.wsb").Path)
```

In the guest run the first setup, launch Todorbit and seed a task and an
event. Exit Todorbit and copy its schema-29 profile to a separate guest
directory before running the second setup.

```powershell
Start-Process 'C:\TodorbitPackages\previous-setup.exe' -ArgumentList '/DIR=C:\TodorbitAcceptance\Installed' -Wait
Start-Process 'C:\TodorbitPackages\Todorbit-1.0.19-beta.30-win-x64-setup.exe' -ArgumentList '/DIR=C:\TodorbitAcceptance\Installed' -Wait
```

Launch the candidate and approve backup and upgrade. Verify both sentinels,
schema 30 and the schema-29 Before upgrade snapshot. Copy the Unicode
fixture to a guest filename with spaces and Unicode. In Explorer use
**Open with → Todorbit** and deliver a file from Explorer to the running
candidate by dragging the same file from Explorer onto it. Check durable
draft identity and zero pre-Apply planner writes.
Uninstall and verify the preserved profile. Export sanitized observations,
hashes and schema checks to `C:\TodorbitResults\manual-acceptance.txt`.
Use fresh snapshots for the default-off case and for incompatible companion
checks. In a clean VM, transfer the staged payload only and return the
sanitized results. The automatic guest runner specifically targets Sandbox.

## Android

In Android Studio SDK Manager, enable **Show Package Details** and install
the **Google APIs Experimental 16 KB Page Size** x86-64 system image. Create
a new AVD without accounts or Todorbit packages, following the
[Android 16 KiB setup](https://developer.android.com/guide/practices/page-sizes#test-app).
Find its serial with `adb devices -l`. Verify that
`adb -s emulator-N shell getconf PAGE_SIZE` returns `16384`, then run
the [exact staged debug command](SMART_IMPORT_PHASE5.md#artifact-status-and-release-agent-handoff).
It exercises cold and warm vendor-MIME VIEW and generic SEND with
content-URI grants. Capture revocation, duplicates, activity and process
recreation, in-flight lease, delayed picker, lock/profile changes, draft
replacement and recovery, and Calendar/agenda in the disposable runtime.
Use a spare physical device for OEM behavior and physical acceptance.

For a focused duplicate/process case, manually install the same two debug
APKs after TDAT's cleanup on the disposable emulator. Use its serial in
the following commands. Keep the draft between launches.

```powershell
$serial = 'emulator-N'
$appId = 'io.github.hik4.todorbit'
$fixtureRoot = '.buildlog/phase5/verification-only'
$sender = "$appId.test/$appId.SmartImportFixtureActivity"
adb -s $serial install -t "$fixtureRoot/Todorbit-verification-only-app-github-debug.apk"
adb -s $serial install -t "$fixtureRoot/Todorbit-verification-only-github-debug-androidTest.apk"
adb -s $serial shell am start -W -n $sender --es mode view
adb -s $serial shell am start -W -n $sender --es mode view
adb -s $serial shell am force-stop $appId
adb -s $serial shell am start -W -n "$appId/.MainActivity"
```

Confirm the draft is retained once, including an edit made before the force
stop. For in-process activity recreation, extend the test APK with
`ActivityScenario.recreate()` and assert the process ID and draft survive.
The app handles orientation changes, so rotation alone provides different
evidence.
For the in-flight revocation and delayed-picker cases, the fixture provider
needs a deterministic read/revoke barrier and picker-result control. Keep
those hooks in the test APK and verify the original draft and zero planner
writes after rejection.

On a separate disposable target, compare the staged prior APK and the
release candidate with `apksigner verify --print-certs <apk>` and check
alignment and version code using the [Android release procedure](ANDROID_RELEASE.md).
Install the prior APK, seed a task, event and preference, quit it, then use
`adb -s <serial> install -r <matching-signer-candidate.apk>`. Verify setup
success, consent, backup and data retention. Keep signing credentials in the
authorized signing environment.

## Paired Sync

Use two disposable client profiles with owner-approved Drive-enabled builds.
In Todorbit Sync settings, sign in interactively to a dedicated test account.
Set up a clean Standard workspace and a separate Private workspace using the
[Sync procedure](GOOGLE_DRIVE_SYNC.md#manual-acceptance-with-synthetic-records)
and [Google sign-in](https://accounts.google.com/). Create synthetic input
with `./dev fixture smart-import course -Items 25 -Seed 42 -Json` and the
public mixed and dependencies examples. Turn off automatic Sync for the checkpoint
comparisons. Seed unrelated rows on both peers and synchronize once. Import
without Apply and explicitly Sync both peers to verify zero import changes.
Apply, Sync both ways and compare entity IDs, relationships and unrelated
rows. Replay confirmation and check for zero duplicate entities or journal
operations. Verify receipts stay local and repeat with a supported prior
wire-29 peer. Repeat in Private mode. Retain recovery material with the
operator and export only sanitized identifiers, counts, outcomes and hashes.
TDAT has no live Smart Import pairing command. The fixture command prepares
the inputs and both app clients exercise real Drive.

## Native interaction and performance

[TDAT application automation](APPLICATION_AUTOMATION.md) provides the reusable
scenario and successor evidence. The Phase 5B rows above describe the original
artifact and run.

Use an isolated portable copy and fresh `APPDATA` and `LOCALAPPDATA`
directories under `.buildlog`. Pass the synthetic file with `--import-file`.
Try a segmented, held body drag in Day and Week, resize each edge, drop across
Month dates and press Escape while holding an active gesture before release.
Compare saved times and revisions and assert zero pre-Apply planner, Sync
and receipt writes.
The Week end resize and Month date drop already passed on the staged portable.

The [Calendar Profile workflow](TESTING.md) measures planner frames. For
Smart Import, use an enabled
`flutter run --profile --dart-define=TODORBIT_SMART_IMPORT_ENABLED=true`
build on each disposable target and open the actual import workspace. Attach
Flutter DevTools to the VM service. Record input-to-preview, scrolling,
search/filter, Calendar navigation, drag/resize, Undo/Redo and Apply, along
with UI/raster frames, per-fixture memory and missed-frame rate. Capture
release-build smoke separately. Seed-42 fixtures for 25, 100 and 250 items
are staged in `.buildlog/fixtures/smart-import/` under `import-c66f410a`,
`import-3d84abc9` and `import-c9d47901`. The existing 330 ms median Apply
is host transaction evidence. Retain 1 MiB, 250 items, 1,000 references,
eight nesting levels and 20,000 JSON values. Before raising course capacity,
sample full course shapes, trace the largest accepted fixture and identify
which stages account for frame or memory cost.

## Integration checkpoint

After authorization, recheck the remote Experimental head and merge base,
review the combined tree, preserve the default-off/Stable build and pass
`-SmartImport` in the intended Experimental build jobs. Keep SQLite 30
and wire 29. Regenerate exact-source CI, enabled/disabled package inventories,
SHA-256, Android signer and alignment, package metadata and affected platform
receipts for the integrated build. Repeat live authorization, migrated and
mixed-version startup, release interaction and both Drive modes. Publish
migration and rollback guidance alongside the authorized prerelease.
Functional accessibility and artifact acceptance precede publication. Later
subjective visual review is tracked separately.
