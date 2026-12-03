# Windows v1.0 release preparation

## Current status

**[v1.0.19-beta.30](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.30)**
is the current Windows x64 and Android experimental prerelease, build 53, Schema
29, Sync protocol 2. Its tag points to `253f4ed560018bfbb9acc9f1e110c823c77041d1`.
See the [Beta 30 verification record](TODORBIT_BETA_30_CANDIDATE.md) for
exact-source CI, package identity, signed 16 KiB and Windows portable upgrades,
public asset verification, and remaining manual acceptance steps. The prior
**[v1.0.19-beta.29](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.29)**
checkpoint (`bd9d3375d03964377110943eb7b7a0acd0acc691`, build 52) and
**[v1.0.19-beta.28](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.28)**
checkpoint (`21bae9a3407d6e23b82408f36a6e75b286187d64`, build 51) are preserved in
their verification records. Stable and earlier releases retain their
classification and assets.

## Linux Experimental candidate

[Linux desktop](LINUX.md) owns the Ubuntu 24.04 amd64 package recipe and
acceptance checklist. Its workflow stages branch artifacts with SHA-256 and
provenance. Assign the next shared Experimental version after integration and
rebuild from the final candidate source. Require hosted installed-package
evidence and native desktop acceptance before adding a Linux asset. The
existing gates apply to every Windows or Android package in a coordinated
release. After approval, publish the exact verified Linux package and matching
checksum on the coordinated prerelease. Reconcile the site and README
with the published asset list in a focused presentation change to `main`.
Retain the official Reddit links already published from `main`.

### Community testing before release

On 2026-12-03 the owner approved community-assisted testing of the existing
Linux Experimental Preview and took responsibility for outreach. Native
desktop acceptance, Smart Import integration, final version allocation
and public release remain pending.

For tester outreach, use the existing
[Actions artifact](LINUX.md#get-the-experimental-preview) and
[tester guide](LINUX.md#native-desktop-acceptance). GitHub sign-in is required.
If a tester lacks access or the artifact expires, share the preserved
four-file ZIP directly with that tester through a maintainer-approved
channel. Keep the `.deb`, manifest, provenance and hosted receipt together.
This route uses the existing candidate and runs independently of the
coordinated release or Smart Import version allocation.

The first public Linux release requires native desktop acceptance.
Publishing a GitHub Release asset or activating public download links
earlier would require a documented, one-off owner exception to that
requirement and explicit publication approval. Record the exact source and
SHA-256, unmet native checks, distribution scope and follow-up in the
release record. Any departure from the coordinated version or final-source
rules needs its own explicit decision. The current preview archive belongs
to the Linux source commit recorded in its provenance. Keep it off the
public Beta 30 tag, which points to different source.

### Activate coordinated downloads after approval

1. Confirm the reviewed prerelease has both
   `Todorbit-<version>-linux-amd64.deb` and
   `Todorbit-<version>-LINUX-SHA256SUMS.txt` at the same tag. Keep the
   manifest scoped to the published file and match its digest to GitHub's
   asset metadata.
2. In a focused presentation change to `main`, replace the staged Linux
   copy in `README.md` and `website/dist/index.html` using
   **Linux Experimental · Ubuntu 24.04 x86-64**. Link the README to the
   exact prerelease and the Linux guide. Add a Linux jump link, a Linux
   download card with the Debian package and SHA-256 manifest, and a
   link to the Linux guide. Use the published asset URLs. The existing
   verifier checks that the pair matches the coordinated Windows/Android
   prerelease. Use the
   [coordinated release notes draft](LINUX.md#coordinated-linux-experimental-release-notes).
3. Follow the [public presentation checks](#public-presentation-after-a-release)
   and the separate approved Pages deployment. Keep Preview recruitment and
   release announcements tied to their respective artifacts.

## Public presentation after a release

When shipping a new public Experimental release or changing user-facing features,
platform availability, privacy/sync disclosures, or distribution assets:

1. Reconcile `README.md`, `docs/FEATURES.md` (preserving capability IDs and
   keeping developer tooling `F54` separate), `docs/PLATFORM_SUPPORT.md`,
   `docs/INSTALLATION.md`, `docs/SCREENSHOTS.md`, `docs/OPEN_SOURCE_EVIDENCE.md`,
   and `website/dist/` against the exact tagged source commit and published
   release assets.
2. Keep `ANDROID-SHA256SUMS.txt` scoped to public GitHub release assets and store
   Play bundle checksums in `ANDROID-PLAY-SHA256SUMS.txt`.
3. Label every screenshot with its release line and capture method (`live
   isolated runtime`, `offscreen render`, or `capture-matrix`), using only
   isolated synthetic records.
4. Run `python tools/dev/check-docs.py`,
   `python -m unittest discover -s tools -p test_public_readiness_hygiene.py`,
   `python website/verify.py`, and `python website/verify_live.py --preview`
   before opening or merging a public presentation PR to `main`.
5. After merging to `main` and dispatching `.github/workflows/pages.yml` with
   `publish_approved=true`, verify `python website/verify_live.py` against
   `https://2hik4.github.io/Todorbit/`.

## Historical Beta 22 checkpoint

The experimental release verified on 2026-11-15 was
**[v1.0.19-beta.22](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.22)**,
version `1.0.19-beta.22+45`, schema29, source/tag `1a5560a5352b928c3800103cc426c3adcb02e340`.
[Publication receipt](UIUX03_BETA_22_PUBLICATION.md) and
[final asset identities](UIUX03_BETA_22_PUBLICATION_ASSETS.json) bind all ten assets.
Exact-source Windows/Android/lightweight CI and actual production APK 16-KiB
runtime pass. Production Windows setup/portable and Android beta discovery pass;
Stable excludes this version. Android retains production signing; Windows remains
unsigned under the established policy. All paired devices must upgrade before
schema29 Sync. Actual updater installation, Chrome/physical/device lifecycle and
real two-client Drive acceptance remain manual; see Deferred Verification.

The [initial candidate](UIUX03_BETA_22_CANDIDATE.md) and its manifest are historical;
three confirmed CI product repairs required the final replacement packages. A
later test/docs-only correction preserves compiled-input equivalence and does not
require another binary rebuild. Owner-reported normal Windows task/Details/Focus
smoke acceptance passes; desktop automation could not initialize. No further
Sandbox testing is used at the owner's request. Beta21's
[receipt](TODORBIT_BETA_21_PUBLICATION.md) remains historical for its schema28
packages and approved enabled Drive configuration. Stable and previous releases
remain untouched; the release gates below still apply to future candidates.

Historical coordinated release: **[v1.0.19-beta.12](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.12)**,
Windows + Android, version `1.0.19-beta.12+35`, Android code 35, schema 26,
source/tag `31a70d1dc922362fcc88d8a6b5c74cd321157d8c`.
[Publication evidence, checksums, explicit test skips and limits](UI_QUALITY_BETA_12_PUBLICATION.md).
It includes six UI reliability batches since beta11. The owner explicitly
requested skipping further tests and publishing the changes; this candidate's
exception does not change the normal release sequence below. Package identity,
signing and integrity remain verified separately. Native-platform and real Drive
cross-device acceptance remain incomplete; this is an experimental pre-release.
[Beta11 publication](SYNC_START_NEW.md) is historical evidence for its own source.
The Windows 1.0.18 checkpoint below is historical.

As checked on 2026-10-28, the latest public release is the Windows x64
**v1.0.18 pre-release (1.0.18+19)**, tag/source `08eab9a`.
[Publication receipt](TODORBIT_1_0_18_PUBLICATION.md) records the exact-source
357 passing tests/one opt-in skip, CI, asset hashes and updater checks; this is
historical evidence, not verification of subsequent changes. Source defaults
keep Drive disabled/empty; the published packages retain the approved enabled
configuration. Google branding/policy limitations remain unresolved.

Windows 11 is the primary test platform; Windows 10 acceptance is limited.
Packages are unsigned. Physical DPI/input, Explorer behavior and registered
installer execution remain unverified as detailed in that receipt. Never infer
these passed from compilation, self-tests or a previous release.

## Release sequence (only when explicitly requested)

1. Confirm a clean candidate branch and intended base. Inspect remote releases
   and tags (`gh api repos/2HIK4/Todorbit/releases` and `git ls-remote --tags origin`)
   before selecting the next semantic version/build number. Do not move tags.
2. Synchronize `pubspec.yaml` with `Version`, `FileVersion` and
   `InformationalVersion` in `experiments/widget-shell-probe/widget-shell-probe.csproj`.
   Update `CHANGELOG.md` and candidate release notes. Package scripts derive names
   from the source version; documentation-only maintenance needs no version bump.
3. Resolve dependencies and pass full analysis, serial Flutter tests, OAuth/config
   gates, native/Windows builds and packaged self-test. Commands and focused
   diagnostics are in [Testing](TESTING.md); [Windows CI](../.github/workflows/windows-ci.yml)
   must pass on the exact candidate source. Retain evidence, do not bypass gates.
4. Build the complete bundle and packages using the commands below. Preserve the
   reviewed Drive configuration/runner/AOT consistency receipt. A disabled CI
   artifact does not verify an enabled local artifact. Do not copy credentials
   from prior work or change tracked configuration without authorization; restore
   authorized temporary configuration after packaging. See [Drive readiness](GOOGLE_DRIVE_RELEASE_READINESS.md)
   and the latest publication receipt for configuration/acceptance limits.
5. For Android, require the [normal signing candidate](ANDROID_RELEASE.md)
   prepared with `verify_only=false` and a version code above the published
   floor. Verification-only artifacts are signing evidence and must stay out of
   both GitHub release assets and Play submissions. Audit executable
   identity/version, full portable bundle equality/ZIP integrity,
   installer contents and private-file exclusions. Generate checksums only after
   final packaging; compare `Get-FileHash -Algorithm SHA256 <artifact>` with both
   sidecars and the manifest. Stale packages must fail, not be reused.
6. Stage a private draft with the exact source tag, notes and all five assets:
   setup EXE, portable ZIP, their two `.sha256` sidecars and versioned
   `SHA256SUMS.txt`. For example, after substituting version/source:
   `gh release create vX.Y.Z --draft --prerelease --target <full-source-sha> --notes-file docs/<candidate-notes>.md <five-explicit-asset-paths>`.
   Check draft source, classification, sizes and GitHub SHA-256 metadata. Do not
   mark a pre-release as latest Stable. Inspect assets before publication.
7. Complete applicable isolated upgrade/recovery and manual acceptance from
   [Updates](SOFTWARE_UPDATES.md), [widget checklist](windows-widget.md) and
   [clean Windows acceptance](WINDOWS_CLEAN_ACCEPTANCE.md). Preserve all data and
   profile identity. Keep unresolved tests explicit; historical skipped tests
   never become passes. Do not repeat prior release exceptions implicitly.
8. Only within explicit publication authorization, publish the reviewed draft
   (`gh release edit vX.Y.Z --draft=false`). Verify anonymous release/assets,
   all public hashes and production updater discovery/download from the previous
   version for installer and portable modes; Stable must exclude pre-releases.
   Record source, CI, artifacts, acceptance and limits in a publication receipt
   linked from [Progress](PROGRESS.md). Never execute setup on the owner's account.

## Build and install

For in-app update package naming, verification, installed/portable recovery,
and publishing requirements, see [Software updates](SOFTWARE_UPDATES.md).

Run `./tools/build-windows-release.ps1` to compile the reviewed public OAuth
configuration and create the package consistency receipt. The bundle is under
`build/windows/x64/runner/Release`; keep the entire directory together. To
compile the per-user installer with Inno Setup 7, run
`./installer/build-installer.ps1` (or pass `-Compiler` with an `ISCC.exe` path).
The script verifies the Release executables and prints the installer SHA-256.
Run `./tools/build-portable.ps1` for the portable ZIP. Both packages are
unsigned; a signing certificate and distribution decision remain open. Use
`./tools/write-release-checksums.ps1` for versioned checksums and updater sidecars.
Non-PR `.github/workflows/windows-ci.yml` runs also generate a deterministic
SPDX 2.3 SBOM (`tools/generate-sbom.py`) and attach GitHub build provenance
attestations (`actions/attest-build-provenance`) to installer, portable,
checksum, and SBOM artifacts; GitHub build provenance attestations verify CI
build origin and are **not** Windows Authenticode signatures.

## Automated dependency maintenance, CodeQL, and rollback

- **Dependabot (`.github/dependabot.yml` on `main`)**: Weekly grouped checks
  update `github-actions` across `main` and `feature/todorbit-beta27-refinement`,
  while `pub`, `gradle`, and `nuget` target `feature/todorbit-beta27-refinement`
  only (preserving Stable/Experimental separation). Dependabot PRs never
  auto-merge and must pass the aggregate `CI Gate` before merge. CodeQL
  runs as a separate, asynchronous workflow whose findings are reviewed by
  maintainers.
- **Rollback procedure**:
  - For squash-merged PRs (single parent commit): `git revert <commit-sha>`.
  - For merge-commit PRs (two parent commits): `git revert -m 1 <merge-commit-sha>`.
  - After revert, verify that `pubspec.lock`, `android/gradle/wrapper/`, and
    `widget-shell-probe.csproj` restore cleanly and pass `.\dev.ps1 verify changed`.
- **Static analysis**: `.github/workflows/codeql.yml` runs `actions`, `python`,
  and `csharp` (`build-mode: none`) plus conditional Android `java-kotlin`
  (`build-mode: manual`), alongside `.NET 10` Roslyn analyzers,
  `tools/check_security_hygiene.py`, and `tools/check_dependency_vulnerabilities.py`.
  Dart analysis remains covered by `flutter analyze` (GitHub CodeQL has no native Dart analyzer).

The installer is configured to use `%LOCALAPPDATA%\Programs\Life Manager`, adds a
Start menu shortcut, and offers an optional desktop shortcut. It does not
touch the app's data directory or run a data migration. On an upgrade it updates
an existing, exact-match widget sign-in entry to the renamed executable;
it does not opt users in. Normal uninstall leaves personal data intact; it removes a widget
sign-in entry only when that entry points exactly to the uninstalled widget.
These behaviors still require an actual installer acceptance test.

## Upgrade and personal data

Fresh installer database and settings are under `%APPDATA%\TodoPilot`, outside the
installation directory. Portable copies use separate location-keyed folders
under that directory; moving a portable copy selects a new profile, so use
Export/Import to move data. A database below the running app's schema prompts for approval
before backup or migration. Approval creates and checks a `Before upgrade`
SQLite backup before opening the newer schema. If preparation fails, the
workspace remains closed. Do not use the personal database for development or
acceptance testing; use an isolated `APPDATA` and `LOCALAPPDATA` profile.

Fresh installer backups are under `%APPDATA%\TodoPilot\backups`; portable
backups are under their location-keyed profile. Managed attachments are
stored in SQLite and travel with its verified snapshots. External resource
paths and URLs remain references. The Backups dialog offers reviewed restore;
replacement occurs on the next launch after a `Before restore` snapshot.

## Privacy

See [privacy policy](PRIVACY.md) for the public disclosure.

App lock is disabled by default. When enabled, it uses a 6–12 digit PIN with
a random 16-byte salt, PBKDF2-HMAC-SHA256 (210,000 iterations), constant-time
comparison, and a persisted delay after repeated wrong attempts. The app and
native widget share a short-lived unlock session; a closed or crashed main app
causes the widget to lock. The widget hides task content and blocks task reads
and writes while locked. Locked notifications are suppressed by default; users
can choose a generic message without task details.

App lock is **UI privacy**, not SQLite encryption or protection against someone
who can access the Windows account's files. If the PIN is forgotten, close the
app and rename `privacy-settings.json` in the active profile shown by Settings > Data profile; this explicitly
resets only app lock and leaves the database intact. Windows Hello is not
implemented. Workstation lock behavior has not been verified as a distinct
signal; the optional focus/lifecycle setting locks on return when Flutter
receives a lifecycle interruption. Native privacy behavior still needs manual
acceptance on an isolated profile.

## Branch protection and merge policy

- Branch protection rulesets are active on both `main` and `feature/todorbit-beta27-refinement`.
- All pull requests require required status checks (CI Gate) to pass before merging.
- Administrator bypass (`--admin` or ruleset bypass) is strictly prohibited for routine merges, regular releases, and dependency updates.
- Bypassing branch protections is restricted exclusively to documented emergency recovery procedures authorized by repository maintainers.

## Known limitations and troubleshooting

- Windows 10 compatibility is unverified. The native widget's Explorer child
  hosting relies on shell behavior that requires target-system testing.
- Reminder delivery requires the native companion running and Windows tray
  notification visibility; receipt is not guaranteed by the SQLite delivery
  ledger.
- If the widget cannot find the main app, keep both executables beside each
  other in the Release bundle or reinstall from a verified package.
- If a database upgrade is refused or fails, keep the database and its backups,
  inspect available disk space and file access, and retry only after resolving
  the cause. Never delete the database to resolve a startup error.
- For a failed reviewed restore, use the startup screen to cancel the pending
  request or retry after correcting the reported issue. `Before restore`
  backups are retained.

## Release notes

Use [v1.0.18 notes](TODORBIT_1_0_18_RELEASE_NOTES.md) and its publication receipt
for that release. Older notes and acceptance reports retain their dated context;
they do not define the next release's version, assets or permission to publish.
