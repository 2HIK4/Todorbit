# Smart Import Phase 5B handover

**RELEASE GATES OPEN.** See the [hosted Android checkpoint](#hosted-android-verification-2026-12-01) and the owner actions below. The [Phase 5 assessment](SMART_IMPORT_PHASE5.md)
preserves passing host evidence, artifact provenance and exact-candidate
release requirements. Phase 5B reused those artifacts and host receipts.

The initial Phase 5B results below predate the corrected Windows gesture
receipt and the hosted Android work. See the [later Windows gesture result](PROGRESS.md#tdat-application-automation-2026-12-01).

| Release gate | Evidence and prerequisite |
| --- | --- |
| Windows portable upgrade, rollback and older binary protection | **PASS**, staged enabled Release portable. TDAT targeted the process's Flutter child window and invoked the named consent button through MSAA. It proved schema 29 before consent, schema 30 afterward, matching planner and Sync tables, the new receipt index and a compatible Before upgrade backup. The published older executable refused a migrated copy without changing its bytes and opened a separate copy restored from the backup. The current companion persisted a different theme on a schema-30 copy. The prior companion rejected that write on schema 30, preserved the bytes and could write on the restored schema-29 copy. |
| Windows installer and Explorer | **BLOCKED** on a clean guest with enough memory. The offline guest payload is ready. Installed association/uninstall, Explorer delivery and the upgrade from the previous installer remain open. [Guest procedure](#windows-guest). |
| Native Windows Calendar | **PARTIAL**, enabled Release portable. Windows SendInput resized a Week event from 10:00–11:30 to 10:00–13:00 and dropped it in Month from November 30 to 23. Undo and Redo restored both date states. Both retained draft slots passed checksum validation. Planner, journal and receipt writes were zero. Timed event-body moves in Day and Week made no observed edit with the single-stroke driver. A segmented move and active pointer cancellation remain open. [Native interaction and performance](#native-interaction-and-performance). |
| Android URI delivery and signed upgrade | **PARTIAL**. Hosted 16 KiB emulator verification passed all 13 debug scenarios on the `f732f1c` APK pair ([46670504148](https://github.com/2HIK4/Todorbit/actions/runs/46670504148), [46673442888](https://github.com/2HIK4/Todorbit/actions/runs/46673442888)). Physical spare-OEM acceptance and signed above-floor upgrade remain open. [Signed upgrade procedure](#android-remote-route). |
| Actual Standard and Private Sync | **PENDING OWNER SIGN-IN**. Pre-existing apply-loop starvation (`SyncApplyRepository` / `SyncEngine`), stale initial pairing UI state (`SyncController` / `SyncSettingsPage`), and fresh-profile factory-default `portable_preferences` seeding (`AppController`) were diagnosed, fixed, and regression-tested (`278` focused tests passing). Nov 6–7 synthetic workspace `315ab404-bbd0-55d3-b0d1-10afafe13fbc` and profiles remain preserved untouched; rebuilt Windows artifact `Release-sync-fixed` and fresh unpaired clean profiles (`client-a-clean` / `client-b-clean`) are staged for owner sign-in with an empty disposable Google account. [Paired Sync procedure](#paired-sync). |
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

## Native verification closure (2026-12-01)

The previous seven hosted receipts remain applicable to their earlier APKs.
The TDAT `native` group adds actual activity recreation, URI revocation,
interrupted lease recovery, profile transition across `TodoPilot` and
`Life Manager`, delayed picker results and App Lock. Its `foreground` subgroup
runs the last two. Each new case uses a disposable profile, compares the
checksummed original draft and reads the planner, Sync journal and import
receipt counts directly from SQLite.

| Hosted run | Evidence |
| --- | --- |
| [46656599912](https://github.com/2HIK4/Todorbit/actions/runs/46656599912) | `60f8d4e`. Android destroyed the original activity and created a new one from a saved Bundle in the same process. Revocation lacked permission-transition evidence due to the fixture's explicit-grant overload. [Artifact](https://github.com/2HIK4/Todorbit/actions/runs/46656599912/artifacts/15493721147). |
| [46657021774](https://github.com/2HIK4/Todorbit/actions/runs/46657021774) | `bcf0f06`. Activity recreation, live revocation during metadata query and interrupted lease recovery passed on 16,384-byte pages. The saved lease canceled the original query and reopened without another delivery. The delayed picker missed the preview. [Artifact](https://github.com/2HIK4/Todorbit/actions/runs/46657021774/artifacts/15492927658). |
| [46657745472](https://github.com/2HIK4/Todorbit/actions/runs/46657745472) | `478b3a5`. App Lock appeared before the fixture released the read. The file opened after release. The driver hit Incorrect PIN and missed the post-unlock assertion. [Artifact](https://github.com/2HIK4/Todorbit/actions/runs/46657745472/artifacts/15494276164). |
| [46659561256](https://github.com/2HIK4/Todorbit/actions/runs/46659561256) | `82b0cfe`. `delayed-picker` passed after separating `SMART_IMPORT_PICKER` (`705`) from `AndroidUpdater` (`703`/`704`). `app-lock` reached the lock screen and failed on emulator IME PIN entry (`Incorrect PIN.`), an automation driver issue rather than a lock bypass. |
| [46667937017](https://github.com/2HIK4/Todorbit/actions/runs/46667937017) | `1797c55`. `activity-recreation`, `grant-revocation`, `interrupted-lease`, `delayed-picker` and `app-lock` passed (`16,384`-byte pages), confirming the held read was observed and acknowledged while App Lock stayed visible. `profile-transition` failed before intake because `cloneLegacyProfile()` opened SQLite without `ENABLE_WRITE_AHEAD_LOGGING`, triggering `PRAGMA journal_mode = WAL` lock contention. |
| [46670504148](https://github.com/2HIK4/Todorbit/actions/runs/46670504148) | **PASS** (`native`: all 6 native scenarios) at `f732f1c`. Candidate SHA-256 `a5af7f7c4e1f5118bbc5d04b545a372edc81d4dc149209db37137a2518d8e929`, Test APK SHA-256 `6658bf57b1a377994d83d0d7b7c3516ed0cf18960555018461969a324dcbc35c`, `PAGE_SIZE=16384`, cleanup `PASS`. [Artifact](https://github.com/2HIK4/Todorbit/actions/runs/46670504148/artifacts/15502155418). |
| [46673442888](https://github.com/2HIK4/Todorbit/actions/runs/46673442888) | **PASS** (`all`: all 13 scenarios) reusing the exact `46670504148` APK pair (`f732f1c`). `cold-view`, `warm-view`, `generic-share`, `duplicate-view`, `process-recovery`, `preview-tabs`, `replacement-protection`, `activity-recreation`, `grant-revocation`, `interrupted-lease`, `profile-transition`, `delayed-picker` and `app-lock` all passed with `PAGE_SIZE=16384` and `Cleanup=PASS`. [Artifact](https://github.com/2HIK4/Todorbit/actions/runs/46673442888/artifacts/15502602714). |

The GitHub updater and Smart Import previously shared request code `704`. The
updater consumed the picker response before the import handler. Smart Import now
uses `705` (`700`–`705` uniqueness is covered permanently in
`test/smart_import_platform_test.dart` and `tools/test_smart_import_runtime.py`).
The `delayed-picker` regression holds an Android picker result across activity
recreation and checks that the retained draft still requires confirmation.

`app-lock` seeds `privacy-settings.json`, starts a held `locked` provider read
while unlocked, triggers App Lock through a real overlay activity transition,
asserts the original lease remains active while locked, releases the provider
read while locked, and verifies Dart acknowledges/clears the lease while
`Todorbit is locked` stays visible with the original draft preserved and zero
planner, Sync journal and import-receipt rows.

`profile-transition` clones an empty schema-30 `Life Manager` database, creates
a draft in `TodoPilot`, opens the fixture picker under `TodoPilot`, switches
`TodoPilot/legacy-profile.json` to `todopilot-upgrade-v1`, recreates
`MainActivity`, waits for Flutter to open `Life Manager/life_manager.sqlite`,
and returns the delayed picker result. `SmartImportFiles` and
`SmartImportDelivery` bind pending/leased/picker state to the active profile
directory and restore generation, rejecting the stale picker callback so
`Life Manager` stays on its workspace with zero `draft-*` files and zero SQLite
writes while `TodoPilot`'s original draft remains intact. Note: this exercises
the real `TodoPilot` → `Life Manager` `legacy-profile.json` transition across
`Activity.recreate()`; in-engine `AppRestartScope` restore rejection is covered
by `test/smart_import_intake_test.dart` (`replacing SmartImportHost with a new
profile isolates stale reads`).

### Windows guest and physical timing

Reuse the existing automated and manual guest configuration under
`.buildlog/sandbox-acceptance-4448fb47cbee4f798c58745e4c345995/`.
Host free memory ranged from approximately 1.3 to 2.3 GiB. The default
Sandbox can use up to 4 GiB and no clean VM was identified.
[Sandbox memory guidance](https://learn.microsoft.com/en-us/windows/security/application-security/application-isolation/windows-sandbox/windows-sandbox-configure-using-wsb-file)

Open `Todorbit-Acceptance.wsb` first and return `results/acceptance.json`
for installed registration, same-candidate reinstall, uninstall and
association cleanup. Close that guest before opening `Todorbit-Manual.wsb`.
Record previous-installer upgrade, migration consent, task/event retention,
compatible backup and cold/warm Explorer delivery in
`C:/TodorbitResults/manual-acceptance.txt`. [Manual guest steps](#windows-guest).

The existing Windows Profile evidence covers 25, 100 and 250 items. At
250, Undo/Redo UI p95 measured 21.5/20.4 ms against an observed 8.33 ms
frame budget. Review is required. The policy specifies no numeric p95
threshold. The trace shows long frame callbacks and concurrent GC
without a single confirmed hotspot. The limit remains 250 items.

WPR returned `0xc5585011` while enabling system performance profiling.
Resume in an elevated terminal on an unobscured desktop. Use
`wpr.exe -start GPU -start DesktopComposition -filemode`, run the TDAT
[`smart-import-calendar-native` command](APPLICATION_AUTOMATION.md#commands),
then save with `wpr.exe -stop .buildlog/smart-import-physical.etl`.
Keep the ETL local and filter WPA events by the isolated process and TDAT
step times. Use Flutter Profile receipts for UI and raster phases.
[WPR command reference](https://learn.microsoft.com/en-us/windows-hardware/test/wpt/wpr-command-line-options)

### Paired Drive clients staged

The local `.buildlog/smart-import-live-sync/` stage contains the
Drive-enabled, Smart Import-enabled Windows Release bundle and the
seed-42 course, mixed and dependencies fixtures. EXE and AOT hashes
match `build-evidence.json`. Two clients opened the staged executable with
distinct processes and synthetic profiles. See `client-a.json` and
`client-b.json`. Authorize disposable workspaces and sign in directly in
Settings > Sync.

If a client closed, reopen it from the owner's interactive desktop using its
persistent TDAT session (`sync-client-a` or `sync-client-b` under
`%LOCALAPPDATA%\TodorbitDev\TDAT\profiles`), after its previous process exits.
The launcher validates ownership (`launcher-owner.txt` + `launcher-meta.json`
SHA-256), executable identity, and duplicate-instance protection.

```powershell
$exe = '.buildlog/smart-import-live-sync/Release-sync-fixed/Todorbit.exe'
./dev app session-resume sync-client-a -ApplicationBinary $exe
./dev app session-resume sync-client-b -ApplicationBinary $exe
```

Create an empty Standard workspace on client A and join it from B.
Record sentinels, run the synthetic imports through Apply and check both
peers and replay. For Private, launch a fresh pair with the same command
omitting `--resume $receipt.Profile`. For mixed-version wire-schema-29
verification, the published prior `v1.0.19-beta.30` Drive-enabled portable is
also staged at `$stage/previous-beta30/Todorbit/Todorbit.exe` and can be
launched in an isolated profile with the same `isolated-launcher` command.
Keep Private recovery material with the operator. Use the read-only helper
`python .buildlog/smart-import-live-sync/check-sync-peers.py <profileA> <profileB>`
to inspect SQLite table counts (`tasks`, `fixed_events`, `work_sessions`,
`task_checklist*`, `task_dependencies`, `sync_journal`, `sync_entity_heads`,
`sync_remote_objects`, `smart_import_receipts`) and draft slot checksums
before and after Apply and Sync without touching production data.
[Paired Sync acceptance](#paired-sync).

### Experimental review, signing and the spare device

After PR authorization, open a draft PR from `codex/smart-import-phase-zero`
into `feature/todorbit-beta27-refinement`. Verify the PR is up to date. Use
`gh pr checks <pr-number> --repo 2HIK4/Todorbit --watch` and wait for the
aggregate CI Gate and resolved review threads. Regenerate explicitly
enabled and default-off candidate evidence on the reviewed integrated SHA.
[Open the comparison](https://github.com/2HIK4/Todorbit/compare/feature/todorbit-beta27-refinement...codex/smart-import-phase-zero?expand=1)

After separate authorization, follow the [protected signing procedure](#android-remote-route).
The ordinary signed upgrade needs a reviewed, enabled Experimental
configuration, package `io.github.hik4.todorbit`, the matching published
certificate and an Android version code above 53. Bind the old and new
package hashes, signer, version, migration consent, generated backup and
retained task/event sentinels. Verify rollback by restoring the compatible
backup in a separate prior-version profile. Keep the verification-only
signing restriction. [Published APK](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.30)
[Signing workflow](https://github.com/2HIK4/Todorbit/actions/workflows/android-release.yml)

On a spare authorized OEM device, first check
`adb -s <serial> shell pm list packages io.github.hik4.todorbit`.
Use an empty device for debug/Profile acceptance. Test the OEM Files
provider's vendor MIME opening with a Unicode filename, generic Share
from a second app, picker cancellation and reselection, and draft recovery
after background/reopen. Exercise the OEM permission dialogs and process
retention. For Android Profile, use the same fixture and record the device,
refresh rate and profile build identity. Capture before/peak/after memory
with `adb -s <serial> shell dumpsys meminfo io.github.hik4.todorbit`
alongside Profile UI and raster traces. The hosted receipts cover the
isolated Android platform cases above.

## Hosted Android verification (2026-12-01)

The owner authorized only the dedicated feature ref and unprotected Android
debug lane. Experimental remained at `4b5e360`, an ancestor of the feature
tip. The current ruleset requires the up-to-date PR's aggregate CI Gate and
resolved review threads. Recheck it before a later authorized integration.
Production application sources and the Windows Release payload are unchanged
from the prior checkpoint.

| Hosted run | Outcome |
| --- | --- |
| [46634537567](https://github.com/2HIK4/Todorbit/actions/runs/46634537567) | Built the pair at `cff4dcc` and confirmed 16,384-byte pages. ADB returned a progress line before terminal `Success` and the harness rejected that combined output. No scenario ran. |
| [46635626404](https://github.com/2HIK4/Todorbit/actions/runs/46635626404) | Cancelled before acceptance. It used `44da0d7` and shared the installer parser defect. |
| [46635910455](https://github.com/2HIK4/Todorbit/actions/runs/46635910455) | Attempt 1 stopped on a SQLite dependency hash mismatch. An independent publisher download matched the pinned hash. Attempt 2 built at `a8fc6ae`, confirmed 16,384-byte pages, installed both APKs and failed cold VIEW at the preview assertion. Six other scenarios stayed unexecuted. |
| [46638298107](https://github.com/2HIK4/Todorbit/actions/runs/46638298107) | Reused the exact pair at workflow revision `eb8ff0b`. Cold VIEW reached the preview assertion and failed again. The Todorbit node labels and initial filtered log were empty. Cleanup passed. |
| [46638991831](https://github.com/2HIK4/Todorbit/actions/runs/46638991831) | Reused the same pair at workflow revision `4f34635`. All seven requested cases failed on the initial preview. The fixture process crashed before sending any URI because its standalone APK lacked `kotlin.io.FilesKt`. Cleanup passed. |
| [46640257263](https://github.com/2HIK4/Todorbit/actions/runs/46640257263) | Fresh Java fixture and APK pair at `9ba0925`. Generic Share, force-stop recovery and List/Calendar passed. Repeat VIEW reported a pass, but the driver did not prove a new URI dispatch. Cold and warm VIEW hit the shell launch wait timeout. The original replacement case failed while the preview owned the foreground, and the sender start reused the existing task. Cleanup passed. |
| [46641808711](https://github.com/2HIK4/Todorbit/actions/runs/46641808711) | Reused the Java pair for replacement alone at `af301e1`. The older shell driver timed out at the first launch, before exercising the confirmation. Cleanup passed. |
| [46642159408](https://github.com/2HIK4/Todorbit/actions/runs/46642159408) | Reused the Java pair at `0b600dd`. Confirmed 16,384-byte pages. Cold and warm vendor-MIME VIEW, generic MIME Share, repeat VIEW, forced process recovery and List/Calendar selection passed. Replacement showed both protection controls but failed a heading selector. Cleanup passed. [Full receipt and APK identities](https://github.com/2HIK4/Todorbit/actions/runs/46642159408/artifacts/15486134084). |
| [46643222575](https://github.com/2HIK4/Todorbit/actions/runs/46643222575) | **PASS** for replacement protection at `8816618` using the identical APK pair. A second URI reached Android, both protection controls were visible and the original draft ID, revision, sequence and slot digest matched. Page size was 16,384 bytes and cleanup passed. [Full receipt and APK identities](https://github.com/2HIK4/Todorbit/actions/runs/46643222575/artifacts/15487620002). |

The last two runs together establish seven passing cases on the same APK
pair. The Android start records show temporary read permission on the
confirmed URI deliveries. The debug harness reads the app-private synthetic draft through `run-as`,
validates the slot digest and compares the exact checkpoint after repeat
VIEW, force-stop and redelivery, List/Calendar navigation and delivery of a
distinct synthetic document. Activity recreation, explicit mid-read
revocation, delayed picker results, in-flight leases and App Lock/profile
changes require separate native acceptance.

The standalone test fixture now uses Java and Android platform APIs.
The test activity and provider compile against Android API 36. The
workflow prints a compact result and keeps detailed logs in the receipt.
A warm VIEW needs the rendered workspace before delivery. Every fixture
invocation now requires a new Android activity-manager record for delivery.
Replacement closes the original preview before reopening its retained draft
with a distinct incoming document. The focused assertion uses Android's
visible Keep this draft and Start new draft controls and compares the exact
pre-existing slot.

The reproduced failure used build source
`a8fc6aece77255f14c0d9a942bf408fe24b621b6`. SHA-256:

- Application `e4847eb467a281f391a568514ab3f8ce18bc3b5873884b1e01daa0907bcba436`
- Test fixture `867e1d465ad08b775d757c5b01559a2035d076850cf9f693e52c14098927a349`

The corrected fixture was built with source
`9ba09251e60414d4d873a2fc88f4aecd61ffd3d1`. SHA-256:

- Application `410594fe1d6d4b2307ae9c7286dd2934dbdcd3b29bc2d0bc29dcbdc292d2fbfe`
- Test fixture `98cb3bef15b38872892414254199dc03abbfe64f3377a3d205934586a9621b9f`

Host copies of the artifacts, checksums, source and available runtime
receipts are under `.buildlog/hosted-smart-import/<run-id>/`. The exact
built pair uses Android package IDs `io.github.hik4.todorbit` (code 53, x64)
and `io.github.hik4.todorbit.test`. Both APKs use ephemeral debug signer
SHA-256 `39fee741c8d8fde0c705561c8cdf49cf675d8e27195d3fda6ee42195cfbdd97a`.

The published x64 APK is `io.github.hik4.todorbit`, version code 53,
asset `802058300`. Its local bytes matched the published SHA-256 and
`apksigner` reported the approved fingerprint
`00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`.
The same certificate and package ID, a strictly higher code, and the
migration/retention checks are required on the enabled Experimental build.
Use the protected [signing procedure](#android-remote-route) only after
separate authorization. The existing opt-in is verification-only. An
above-floor enabled candidate needs a reviewed normal signing route.

The Windows stage still has matching package hashes. Its sibling
`Todorbit-Manual.wsb` is ready for the previous-installer and Explorer
sequence. Open `Todorbit-Acceptance.wsb` first and collect `results/acceptance.json`.
Close that guest, then open `Todorbit-Manual.wsb` from the same stage and
record the [previous-installer and Explorer results](#windows-guest).
The host reported about 1.3 GiB available and no disposable VM was
identified. No installer ran on the host.

The 250-item history UI p95 exceeded the observed 8.33 ms budget. The
repository's release gate requires measured performance evidence and
review. The current guidance sets no mandatory numeric history-p95
ceiling. The trace contains extended frame callbacks and concurrent GC.
The sampled stack does not isolate a single application hotspot. Retain the
production caps and keep physical drag/resize frame attribution, display
presentation misses and Android Profile separate from the existing Windows
Profile results. Drive pairing still requires the owner's disposable
workspace authorization and direct sign-in.

## Final verification checkpoint (2026-12-01)

Experimental's remote head and the feature merge base both resolved to
`4b5e36065eb3dc29b11e0aa47d04e71c58f98cd6`. The following work uses
the isolated feature checkout. Release acceptance still applies to the
integrated candidate and its exact artifacts.

### Windows packages and guest

Repackaged the corrected, Drive-disabled Release payload whose EXE, AOT
and companion match the TDAT Calendar and search receipts. No Flutter
Release rebuild was needed. The new package manifest is
`.buildlog/phase-final-windows/windows-artifacts.json`. Installer SHA-256
is `17988d4971e20ad8a9cf12aeadc5343a719612d2f57412a22c0ca7f035675cd2`.
Portable ZIP SHA-256 is
`93e6e1b34b21c99b3e38d225398d6da5abbc7cd726c43e520ef4190b4b9db9e2`.
The offline guest payload uses these packages, the published prior installer,
and the two synthetic fixtures. It contains only the acceptance payload
and a separate results mapping. Ordinary workspace tests use TDAT locally.

The corrected portable also passed the native migration, Before upgrade
backup, rollback and rejection checks against the published prior ZIP.
The receipt is `.buildlog/verify/smart-import-windows-5169a2859c754e8d9a54775f733ddcfd/result.json`.
The installer and Explorer boundary still needs a clean guest.

On the available-memory check the host reported 484,388 KiB free, and no
disposable guest was identified. Launch the new staged Sandbox when resources
are available or use a fresh Windows 11 VM. The existing automated runner
checks the Sandbox account and mapped path, so use the manual guest steps
below on a VM. A hosted Windows runner can provide unattended package or
per-user installer evidence after adapting the guest boundary. Explorer cold
and warm delivery still require an interactive clean desktop. A second local
account shares machine state. Installer source shows lowest privileges and
HKCU associations, and that alone does not establish sufficient isolation.

```powershell
$stage = '.buildlog/sandbox-acceptance-4448fb47cbee4f798c58745e4c345995'
$wsb = (Resolve-Path "$stage/Todorbit-Acceptance.wsb").Path
Start-Process -FilePath "$env:SystemRoot/System32/WindowsSandbox.exe" -ArgumentList ('"{0}"' -f $wsb)
```

Use that same `$stage` for the [manual previous-installer and Explorer
sequence](#windows-guest). Collect `results/acceptance.json` and sanitized
manual observations. The old Phase 5 guest stage remains historical.

### Windows Profile results

One fresh isolated Profile session per fixture on the same laptop. The
warm file activation and subsequent interactions passed through Apply.
The following are settled driver wall times in milliseconds.

| Items | File to List | List scroll | Search | First Calendar | Next period | Undo / Redo | Apply |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 25 | 519 | 409 | 238 | 466 | 406 | 450 / 446 | 499 |
| 100 | 557 | 403 | 216 | 472 | 398 | 436 / 448 | 615 |
| 250 | 560 | 389 | 214 | 464 | 408 | 499 / 461 | 952 |

VM events yielded an approximately 8.33 ms frame budget. At 250 items,
UI/raster p95 was 7.19/6.85 ms on initial List, 3.19/7.19 on first Calendar,
21.53/6.35 on Undo, 20.40/7.46 on Redo and 1.28/2.92 on Apply. At that size,
8.9% of sampled Undo UI frames and 10.8% of sampled Redo UI frames exceeded
the budget. The separate UI/raster over-budget rates describe phase
durations. Display presentation misses were unmeasured. Sampled Dart heap
before activation and after repeated preview switching was 23.2→32.2 MB at
25 items, 20.2→35.5 MB at 100 and 20.3→36.8 MB at 250. These pairs do not
establish steady-state retention. Preserve the 250-item and existing
payload caps. Investigate history repaint and heap retention before any
capacity change.

See `.buildlog/refinement/smart-import-profile-v3-{25,100,250}/` for
`identity.json`, `report/summary.json`, raw frame timelines and CPU samples.
The Profile EXE/AOT SHA-256 prefixes are `834faf8c` and `196c043e`, bound to
the `9a18e68` application source. The independent read-only check
`.buildlog/refinement/smart-import-final-persisted.json` found schema 30,
a single durable import receipt and zero Sync journal rows for each
Drive-disabled profile, with 17/74/185 tasks and 2/8/21 work sessions.
The Windows Release gesture receipts remain the physical input evidence.
Drag/resize frame attribution and Android Profile remain open.

### Android remote route

This checkout adds an opt-in debug lane to the existing 16 KiB workflow.
It builds a fresh x64 app/test APK pair on the dispatched ref, checks the
effective page size and runs the existing Smart Import TDAT harness against
the disposable API 36 emulator. It uploads checksums, commit, APKs and the
runtime JSON. The harness includes cold/warm vendor-MIME VIEW and generic
Share with temporary URI grants, duplicate VIEW, forced process recovery,
preview tabs and replacement protection. Check the hosted results above
for actual execution and coverage gaps. The prior 16 KiB run and protected signing run establish runner
and signer capability. Their APKs predate the corrected Smart Import source.
[Prior 16 KiB run](https://github.com/2HIK4/Todorbit/actions/runs/46068388702)
[Prior signing run](https://github.com/2HIK4/Todorbit/actions/runs/46272052758)

The authorized debug lane uses ephemeral runner signing and can run
before integration. To rerun a single case, set `smart_import_scenario` to
its receipt name. For a driver-only correction, set
`smart_import_artifact_run=46635910455` to reuse the matched APK pair while
its artifact is retained.

```powershell
git push origin HEAD:refs/heads/codex/smart-import-phase-zero
gh workflow run android-16k-runtime.yml --repo 2HIK4/Todorbit --ref codex/smart-import-phase-zero -f smart_import_debug=true
```

After the separately authorized integration and required Android and Windows
CI, request a protected verification-only signing run. The environment's
only allowed branch is Experimental. The new Boolean restricts Smart Import
to GitHub verification APKs in this lane. The Play build retains its default.
Use the run's **Review deployments** control, select **android-signing**
and approve only after checking source SHA and inputs. Download the
**Todorbit-Android-signing-verification-only** artifact, verify checksums and
provenance, and compare its APK signer against the previous published APK.
[Workflow](https://github.com/2HIK4/Todorbit/actions/workflows/android-release.yml)
[Signing environment](https://github.com/2HIK4/Todorbit/settings/environments)

```powershell
gh workflow run android-release.yml --repo 2HIK4/Todorbit --ref feature/todorbit-beta27-refinement -f verify_only=true -f smart_import=true -f notes_path=docs/ANDROID_BETA_2_RELEASE_NOTES.md
```

The existing release-asset 16 KiB mode can exercise package-manager update
and data retention once both accepted artifact IDs and hashes exist. It
requires a strictly increasing version code. The published x64 APK is asset
`802058300`, SHA-256
`2f63cec1111f15e01d53dafa6aa40fce7be85c459b4a68df6c899d0f289a0cda`.
Keep code 53 for this verification-only checkpoint. The final upgrade from published code 53
requires the later above-floor candidate after release authorization.
A signed emulator pass still leaves physical OEM file picker, Share, app
background/reopen and draft recovery on a spare device. Use a clean spare
device and the verified package ID, signer and version. For upgrade, install
the supported previous signed APK there, seed synthetic data and keep it
installed when applying the verified higher-code candidate. Observe consent,
backup and task/event retention. Keep the owner's normal phone untouched.

```powershell
gh run download <authorized-run-id> --repo 2HIK4/Todorbit --name Todorbit-Android-signing-verification-only --dir .buildlog/android-smart-import-signed
gh attestation verify <downloaded-apk> --repo 2HIK4/Todorbit --signer-workflow 2HIK4/Todorbit/.github/workflows/android-release.yml
gh workflow run android-16k-runtime.yml --repo 2HIK4/Todorbit --ref feature/todorbit-beta27-refinement -f asset_id=<above-floor-candidate-asset-id> -f sha256=<verified-candidate-sha256> -f previous_asset_id=802058300 -f previous_sha256=2f63cec1111f15e01d53dafa6aa40fce7be85c459b4a68df6c899d0f289a0cda
```

The artifact runtime proves package-manager update and planner retention.
Record the Smart Import schema-30 migration/backup and prior-version
sentinels through the dedicated Android acceptance flow. Consult the
[release signing checklist](ANDROID_RELEASE.md#verify-downloaded-signing-evidence)
before installation.

### Drive and integration

Owner authorization is needed for disposable test accounts or workspaces.
Stage two isolated Windows clients using reviewed Drive-enabled prerelease
builds and the approved public build configuration. The owner signs in
directly in the app and creates Standard and Private test workspaces. TDAT's
portable app scenario trust boundary requires Drive disabled. The standalone
isolated launcher creates a new per-process profile for each Drive client.
Once approved, use the nominated Desktop OAuth build config and launch twice.

```powershell
./tools/build-windows-release.ps1 -GoogleDriveConfigPath <approved-drive-build.json> -SmartImport
dotnet.exe run --project tools/isolated-launcher/isolated-launcher.csproj
dotnet.exe run --project tools/isolated-launcher/isolated-launcher.csproj
```

Use
`./dev fixture smart-import course -Items 25 -Seed 42 -Json` plus the
checked-in mixed and dependencies examples. Follow [paired Sync](#paired-sync)
to compare unrelated rows and entity relationships on both peers, before
and after Apply, and verify the receipt stays local and repeated confirmation
adds no duplicates. Retain Private recovery material with the operator.

Recheck Experimental before integration. Regenerate enabled and default-off
artifacts on the reviewed combined tree. Keep Stable default-off. The
protected verification-only lane is an acceptance step. For an authorized
publication, explicitly enable Smart Import in the intended Experimental
prerelease build job, use the approved above-floor Android version, and
regenerate release-shaped provenance, checksums and platform evidence before
publication. Complete registered install/Explorer, signed schema-30 upgrade,
Android/native lifecycle, OEM and live Standard/Private tests. The local
portable gesture and host migration/synthetic Sync receipts remain valid for
their tested scope.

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
