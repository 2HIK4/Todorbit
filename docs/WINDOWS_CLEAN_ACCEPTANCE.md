# Private clean Windows acceptance

**Current release decision (2026-10-26): owner explicitly skips clean
Windows-user/VM testing. No Sandbox enablement or launch is required.** The
procedures below are optional future reference, not outstanding owner actions.
Current local/CI evidence and known unverified areas are in
[engineering acceptance](GOOGLE_DRIVE_ENGINEERING_ACCEPTANCE.md).

Use a disposable Windows user/VM. Never install this test setup on the owner's
normal account. APPDATA redirection is useful for local smoke but does not
isolate the Windows secure-storage identity or installer registration.

## Optional future Windows Sandbox path

If the owner later chooses this optional workflow, a working Windows Sandbox
installation is needed. Windows feature/elevation/restart actions belong to the
owner; the agent has not enabled features or rebooted. This procedure does not
require buying a domain or changing Google Cloud.

Prepare a fresh handoff from the reviewed private packages:

```powershell
./tools/prepare-windows-sandbox-acceptance.ps1 -PackagesDirectory '<private run>\packages'
```

Open the emitted `Todorbit-Acceptance.wsb` after Sandbox is enabled. It maps only
two package files, a fixed hash manifest and the runner read-only. A separate
empty output folder receives bounded `acceptance.json`; no profile/token files
are automatically exported. No repository, OAuth JSON or personal directory is
mapped. Network access supports normal Google authorization during manual work.

The runner refuses execution outside `WDAGUtilityAccount` at the specified
Sandbox location. Inside the fresh VM it verifies package hashes, installs per
user, checks registration, extracts portable to a path with spaces, starts and
restarts each distinct profile, inspects SQLite read-only, runs packaged widget
self-test, uninstalls while checking database preservation and reinstalls. The
script itself has been parsed and its host guard tested; actual VM execution
must produce evidence before any clean-user PASS. A script PASS covers only
the listed process/schema/installer checks, not GUI or Google acceptance.

## Same-schema signed updater bridge

For Beta 31 to Beta 32, supply both verified previous Windows packages to the
existing preparation command. The Sandbox boots each previous package in its
own profile, verifies SQLite integrity, stages a synthetic Smart Import draft
when enabled, and adds a task before the upgrade. Setup runs over the same
registered installation and the portable bundle is replaced at the original
path. The packaged helper also exercises a controlled exit without
authorization while the prior setup is registered. After reopen, the receipt
checks the task, draft, widget preferences and companion self-test. The
previous package's own companion sets synthetic opacity and startup
preferences before comparison. The guest reports the runner line when a
check stops, without exporting profile files or process logs. Use the
published predecessor SHA-256 values and the production candidate sidecars.

~~~powershell
./tools/prepare-windows-sandbox-acceptance.ps1 -PackagesDirectory $candidateWindows `
  -SmartImport -PreviousSetup $publishedSetup -PreviousSetupSha256 $setupSha256 `
  -PreviousPortable $publishedPortable -PreviousPortableSha256 $portableSha256
~~~

Add `-CaptureSoftwareUpdates` to open the signed panel through the isolated
candidate's TDAT accessibility controls and save its client capture alongside
the receipt. Its legacy preference fixture has background checks disabled
during capture. A notification dot needs a newer approved release.

This exercises the manual in-place bridge. In-app download and installation,
physical widget input, cross-schema upgrades, App Lock and live Drive still
have their own acceptance checks.

## Manual checks remaining inside the VM

1. Start only one candidate at a time. Verify **Settings > Privacy & Data** shows
   the Sandbox user path: installed `TodoPilot` or location-keyed portable
   `TodoPilot\portable-…`. Confirm empty synthetic planner and no saved Google
   session. No JSON import/client ID entry should be needed or visible.
2. Connect an authorized external Google account through the normal browser.
   Record warning/block text without passwords, codes, callback URLs or tokens.
   Stop on security warnings; do not bypass them.
3. Create synthetic tasks/events/recurrence/relationships and recognizable
   preferences. Create full and settings-only encrypted backups. Observe real
   progress, verified completion, errors and history. Keep the recovery phrase
   private; do not put it in results or screenshots.
4. In a distinct disposable restore profile, verify wrong phrase rejection and
   preview/confirmation cancellation preserve sentinel records/settings. Confirm
   full restore, restart, Before Restore and recovery receipt. Separately apply
   selective settings/hotkey merge; planner rows must stay unchanged.
5. Restart, refresh, disconnect and reconnect normally. Confirm history survives.
   Delete only snapshots created for this VM test. Test offline/cancellation
   only against disposable objects; record which errors were actually exercised.
6. Check light/dark, narrow/normal windows, larger text, keyboard traversal,
   confirmations, disabled controls, focus and progress/error readability.
   Check physical Windows scaling separately from widget tests.
7. Repeat for installed and portable packages. Export only the bounded smoke
   result and a non-secret manual checklist; never copy the secure store, entire
   profile or recovery phrase back to the host. Closing Sandbox destroys its
   local data, not uploaded Google objects; clean up test objects first.

Full data-comparison and cloud evidence requirements remain in
[release readiness](GOOGLE_DRIVE_RELEASE_READINESS.md#required-packaged-acceptance--unverified).
Do not treat prepared scripts or the earlier account result as completed VM/UI
acceptance, Google policy approval or permission to publish.
