# Windows software updates

## Signed update workflow under verification

Windows and the GitHub APK use one signed public feed. The feed identifies
the approved version directly, including approved Experimental releases.
The Play app opens its store listing. Todorbit Dev has a different feed and
signing key. The earlier GitHub examples below describe Beta 31 and older
versions and apply during migration.

The app checks after the first frame, every six hours while running, and on
resume when a check is due. Transient failures use exponential backoff.
New profiles enable automatic updates. For existing profiles, the previous
automatic-check setting carries over. They can opt in to unattended downloads.
Previous Stable and Pre-release selections have no effect on signed approval.
Unattended downloads respect metering and retain partial bytes. Android may
suspend background work and requires user consent to install the verified APK.

An applicable signed release lights a dot in navigation and Settings. The dot
stays visible until installation, expiry, withdrawal or loss of applicability.
Windows can install on normal exit once the package is ready and current
authorization is reachable. Restart and update asks the helper to relaunch.
A locked profile, active timer, backup or restore defers handoff. The helper
checks for other processes from the same installation and waits for the public
native companion to exit.

### Trust and recovery

- An Ed25519 signature covers exact manifest bytes, including the approved
  identity, target, version, build number, package length and SHA-256 digest.
  Keep the private key outside source, packages, build logs and the served
  directory. Only the endpoint and public key are compiled in. Public
  endpoints require HTTPS. The Dev fixture server binds to numeric loopback.
- Feed expiry is at most 14 days. The public feed has a five-day expiry
  warning and an offline owner-signing renewal procedure.
  [Renew the public feed](RELEASE.md#renew-the-public-feed).
  Publish a higher sequence to renew or withdraw the current approval.
  The client retains its highest authenticated
  sequence across restarts and requires fresh authorization to install.
  A client only detects replay against sequences it previously observed.
  A compromised pinned key requires an independently authenticated build
  with a new key.
- Android also verifies the APK and installed signing identity. Windows
  validates the package digest and installed version. Provision approved
  Authenticode signing for Windows executables and installers separately.
  The feed signature supplies no SmartScreen reputation. Keep Defender enabled.
- Keep `last-install-result.txt`, staged files and backups after a failure.
  For portable apps, preserve the exact extraction path. A failed swap can
  restore the previous application folder before the newer process starts.
  After the newer process starts, use a verified compatible version and the
  existing Before upgrade backup and restore flow when needed.
- If the machine stops between portable folder moves, keep the original path
  and the neighboring `.todorbit-rollback-*` folder. Inspect versions and keep
  the profile untouched before placing a compatible bundle at the same path.
- Linux package-managed files remain under their package manager. This
  candidate delivers full packages and leaves runtime theme and template
  imports on their existing paths.

### Todorbit Dev

Install Dev Setup or extract Dev Portable and open `TodorbitDev.exe`. Windows
uses a different AppId and `%APPDATA%\TodorbitDev\TodoPilot\`, with an extra
location suffix for portable copies. Windows Dev omits the public widget and
background Sync companion. Android Dev installs as
`io.github.hik4.todorbit.dev` with its own data, jobs and APK signing key.
Dev Drive backup and Sync are disabled to prevent attaching to a production
workspace.

For realistic testing, unlock the public app and export a consistent SQLite
snapshot in Backups. Open Backups in Dev, choose Import SQLite, review the
preview and confirm the restore. A SQLite export contains task data. Protect
the exported file and configure Dev App Lock separately. Keep credentials,
recovery codes and profile directories out of the copy. The existing restore
pipeline retains a recovery backup and quarantines restored Sync bindings.

Use [TDAT](DEVELOPER_AUTOMATION_TOOLKIT.md#todorbit-dev-update-workflow) to
deliver later builds. For remote access use an owner-controlled authenticated
network or tunnel. Local feed signing authenticates packages. Private remote
hosting and remote access control require owner provisioning.

### Full packages and delta evaluation

Velopack offers MIT-licensed delta packaging for Windows and Linux. Adopting
it would change package and installation ownership and require a verified
transition from Inno Setup and the existing portable directory layout. Android
would still require a verified signed APK and OS consent. This candidate
keeps full packages and existing native adapters. Measure identical contents
in consecutive bundles to estimate reuse, and measure actual patch bytes,
reconstruction and failure recovery before choosing a delta implementation.
[Velopack packaging](https://docs.velopack.io/packaging/overview)
[Velopack deltas](https://docs.velopack.io/packaging/deltas)
[Velopack license](https://github.com/velopack/velopack/blob/develop/LICENSE)
[Android package installation](https://developer.android.com/reference/android/content/pm/PackageInstaller.SessionParams)

## Historical GitHub updater and earlier evidence

> [Beta 29](TODORBIT_BETA_29_CANDIDATE.md) records the current Experimental
> prerelease, installed and portable discovery, and upgrade verification limits
> (superseding [Beta 28](TODORBIT_BETA_28_CANDIDATE.md)).
> [Release](RELEASE.md) owns the current preparation sequence. The earlier dated
> results below apply to their recorded packages.

> **2026-10-26 release update:** enabled v1.0.13 is now published as an
> owner-approved **experimental pre-release**, merged to main with website
> download updates. Public asset/updater/Pages verification passes.
> This supersedes the earlier publication hold below, while preserving
> every skipped/unverified test and unresolved policy limitation. See
> [the publication record](TODORBIT_1_0_13_PUBLICATION.md) and
> [release notes](TODORBIT_1_0_13_RELEASE_NOTES.md). Historical blocked
> conclusions below describe their earlier checkpoints.

2026-10-26 private engineering checkpoint: real production-service GitHub
checks/downloads validated both actual public v1.0.12 assets and correctly offer
no newer release to v1.0.13. The actual bundled portable helper passed isolated
readiness/parent-exit, injected version-mismatch rollback/reopen and a complete
local v1.0.12 -> private v1.0.13 swap/restart, preserving all 44 tables, selected
preferences and exact profile path. No setup was run; personal installation
registration and Run entries were unchanged. Registered installed-mode execution
and physical in-app update GUI remain unverified. The owner skips clean-user/VM
acceptance for this release. See [evidence and limits](GOOGLE_DRIVE_ENGINEERING_ACCEPTANCE.md).

Settings > Software Updates checks published releases from `2HIK4/Todorbit`.
Stable ignores pre-releases; Pre-release may choose either. The checker compares
semantic versions and requires the exact Windows x64 setup or portable asset,
its uploaded state, size, HTTPS GitHub release URL, and GitHub's SHA-256 asset
digest. Missing metadata blocks installation. Untagged builds are not updates.
Automatic checking is on by default and makes no download or install change.
The per-profile `update-settings.json` is versioned and stored beside the
profile's existing settings. A malformed or newer format is reported; it is
never overwritten with defaults.

Downloads go to the active profile's `updates/<tag>` folder. Interrupted
downloads retain bound partial bytes for Pause/Resume across screen/app restarts;
Discard explicitly removes a partial download. Partial files are never accepted
installation packages. See [download recovery and signing diagnosis](UPDATE_DOWNLOAD_RECOVERY.md)
for protocol behavior, Android persistence/background limits and measured sizes.
The app verifies size and SHA-256 during
download and immediately before installing. HTTPS redirects are restricted to
GitHub release delivery hosts. The confirmation dialog explicitly states that
current releases are unsigned: the GitHub digest checks integrity, but does
not independently authenticate the publisher. Do not accept an unsigned
update if you cannot trust the release or repository account.

The update helper is packaged with the app as a Flutter asset. Todorbit waits
for its ready receipt before closing; an early helper failure remains visible
in Settings. The helper rechecks the package and registered target, checks for
a second app at the same bundle path before handoff, then waits for the main
app and widget to exit. It holds a Windows update mutex during installation;
new app launches exit promptly and the helper restarts Todorbit. An
existing conflict is reported with its process ID. For a registered
installation it runs the
existing Inno Setup package with the same AppId and install location. For a
portable copy, the app validates and extracts the complete ZIP to a sibling
folder before closing. The helper renames the existing application folder to
a rollback folder and moves the complete new folder into the *same exact
path*. This keeps the location-derived portable profile identity. The helper
restarts Todorbit only after the replacement executable's product version
matches the selected release. It records a result in
`updates/<tag>/last-install-result.txt`. A failed or canceled setup records the
error and attempts to reopen the available app. Inno Setup runs silently for
this per-user installation; its progress window may appear, but the wizard and
UAC prompt should not appear for the default path. The installer writes
`updates/<tag>/installer.log` for diagnosis.
An installation moved to a protected location may fail because this per-user
installer does not request elevation; install manually from the owning account
after reviewing its permissions. Running an elevated installer under a different
account could select a different profile and is not attempted automatically.
After a post-handoff failure the helper also shows a Windows error message;
the detailed reason remains in the result file and appears in Software Updates
on the next visit.
The helper waits for the native widget from that installation to exit before
replacing files. A portable restart that exits within three seconds triggers
binary rollback. The updater leaves profile databases, attachments, backups,
and other settings in place; the Software Updates page writes only its own
`update-settings.json` preferences.
Do not move the portable folder during recovery.

On next launch the existing migration gate checks the SQLite schema. A schema
upgrade requires the user's approval and creates a verified SQLite online
backup before migration. Binary rollback does not reverse a database
migration. If the older executable cannot open a newer database, leave the
database untouched and use the matching version or a reviewed database restore.
The `updates` folder and portable rollback folder can be removed only after
checking the new app and preserving any backup you need.

The published v1.0.6 app still contains the failed detached handoff. Upgrading
that registered copy to [v1.0.8](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.8)
requires one manual installer run (after verifying the published package).
Keep the same Windows account, AppId, and installation path. Later updates are
intended to use the repaired in-app flow, which still needs a registered-install
test. Do not run a disposable test against the personal registered installation
or profile.

## Publishing a compatible release

[Release preparation](RELEASE.md) owns the ordered gates, draft review,
publication authorization and public verification. Keep this updater contract:

- Use `vX.Y.Z` or a valid semantic pre-release tag such as `vX.Y.Z-rc.1`.
- Exact updater assets are `Todorbit-X.Y.Z-win-x64-setup.exe` and
  `Todorbit-X.Y.Z-win-x64-portable.zip`, including any pre-release suffix.
- Assets must be complete and uploaded with GitHub SHA-256 metadata; missing
  metadata blocks installation. Sidecars/manifest are additional public checks.
- Mark pre-releases correctly; retain unsigned warnings until an approved
  publisher certificate is used. A GitHub digest is not a publisher signature.
- Verify isolated installer/portable recovery, restart, companion shutdown,
  profile identity, migration and repeat attempts. Public discovery/download
  checks after publication do not prove installer execution or physical GUI use.

If an update fails, inspect `last-install-result.txt`, keep the staged package
and rollback folder, and retry after resolving file locks or install
registration. For a portable swap failure, the helper tries to put the old
folder back. For an installer failure, use the verified previous installer;
keep the profile and its backups untouched. An Inno exit code of zero and a
restart request do not by themselves prove the new app launched correctly.
The three-second portable restart check catches immediate exits, but it does
not establish that startup, migration approval, or later use succeeded. Keep
the rollback folder until the updated app and profile have been inspected.
