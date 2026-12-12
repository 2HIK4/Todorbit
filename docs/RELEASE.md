# Windows v1.0 release preparation

Use [TDAT live release reconciliation](DEVELOPER_AUTOMATION_TOOLKIT.md#live-release-reconciliation)
to start, observe and resume a coordinated public release. Keep the release ID
and evidence across handoffs. Follow this guide for required verification,
owner approval and protected GitHub actions.

## Signed feed migration and approval

Exercise features on Todorbit Dev in Release mode before building public
candidates. Run the existing package and provenance gates on the actual
public candidate with its signing identities and feature configuration.

Pass owner-provisioned `-UpdateFeedUrl` and `-UpdateFeedPublicKey` to
`tools/build-windows-release.ps1` and the GitHub APK build in
`tools/build-android.ps1`. The bridge retains the Windows AppId and Android
production signer and application identity. Choose a higher version and
Android code than published packages. Preserve the legacy GitHub tag, asset
names, digests and Android metadata. Beta 31 Pre-release clients can discover
a bridge published as a prerelease. Old Stable clients require a normal
semantic version and non-prerelease GitHub classification, or a verified
manual bridge installation. Both preferences then use the signed feed.
Review Smart Import enablement policy for bridges that use ordinary tags.

For discovery through both legacy channels, use a normal semantic tag
and a normal GitHub release. Legacy Android requires the tag, release
metadata and signed APK version name to agree. A normal build with Smart
Import needs its
[Stable promotion checks](DEFERRED_VERIFICATION.md#normal-release-and-smart-import-promotion)
and reviewed packaging eligibility. Enable it on the protected release ref
with the signed public feed configuration. Stable Android packages use the
normal protected signing lane. Before requesting approval, verify that the
production Windows and GitHub Android binaries contain the configured feed
URL and public key, and exercise Smart Import on the exact packages. Windows
CI results with the default flags are verification evidence. Obtain fresh
approval for the exact artifacts.

Run `tools/update-feed.py sign --track public --prepare-approval <file>` with
the intended sequence, source commit, package paths, URLs, version and build.
The owner reviews the exact candidate, hashes, results and notes. Present the
same record via `--approval <file>` to sign locally with the offline public
feed key. Pass the repository's pinned `--public-key` and use
`--prompt-key-pass` in your own terminal. Upload reviewed assets first and
deploy signed metadata only after explicit owner authorization. Publication,
public feed changes and website
changes each require authorization. The signer does not publish assets.
Verify anonymous discovery after the owner publishes.

Keep the public feed key separate from APK signing and Authenticode keys.
Provision the HTTPS feed and plan renewal before expiry and recovery after
key compromise. The independent Dev fixture key is for verification only.
See [Software updates](SOFTWARE_UPDATES.md) for recovery.

### Beta 32 bridge gate

GitHub Pages serves the permanent manifest at
`https://2hik4.github.io/Todorbit/updates/feed.json`. GitHub Releases carries
the package bytes. This uses the existing repository and Pages environment.

1. The owner provisions a durable, encrypted Ed25519 private key outside this
   repository and retains its recovery copy. Place only the Base64 public key
   in the repository Actions variable `TODORBIT_PUBLIC_UPDATE_KEY`. Use
   `tools/update-feed.py public-key --key <private-path> --prompt-key-pass`
   for encrypted keys. The private key and passphrase stay on the owner's
   machine.
2. Thoroughly review the candidate PR into Experimental. Dispatch Windows
   candidate CI and the protected Android workflow from the integrated commit.

   ~~~powershell
   gh workflow run windows-ci.yml --ref feature/todorbit-beta27-refinement -f smart_import=true -f signed_public_feed=true
   gh workflow run android-release.yml --ref feature/todorbit-beta27-refinement -f smart_import=true -f signed_public_feed=true -f verify_only=false -f notes_path=docs/TODORBIT_BETA_32_RELEASE_NOTES.md
   ~~~

   The Windows standalone run produces the Smart Import-enabled Windows
   artifacts. Android's prerequisite Windows run covers the default-off
   configuration. Keep those artifacts distinct. An environment reviewer
   approves the Android signing job. Verify the signed x64 candidate upgrades
   the published Beta 31 x64 APK on 16 KiB pages before publication. The
   runtime workflow fetches the protected signing run's unpublished APK and
   verifies its hash and source attestation. Use the same Experimental ref
   and commit for both runs.

   ~~~powershell
   gh workflow run android-16k-runtime.yml --ref feature/todorbit-beta27-refinement `
     -f "candidate_run_id=$signingRun" -f "sha256=$candidateX64Sha256" `
     -f previous_asset_id=824018268 -f previous_sha256=40da1cb3462acd25da45d0eb8a5518323a70d60fe752decae20470594b01baa9
   ~~~
3. Individually verify the Windows setup/portable, Android APKs and Play AAB
   against their receipts and the prior published artifacts. Test old
   Pre-release discovery and Stable's supported manual in-place bridge.
   Record the exact paths, versions, commit and package SHA-256 for final
   owner review. Include production captures and verification on the exact
   signed packages.
4. After approval, publish all validated release assets together. Commit only
   the signed public envelope to `website/dist/updates/feed.json` in the
   approved Pages change on `main`. Include the Pages verifier and signing
   utility from this candidate when first wiring the old documentation branch.
   Bring in the guard and signed envelope together. Every deployment from
   that point requires the public key and feed file.
   The deployment checks the signature and expiry against the pinned public
   key, prevents sequence regression, and confirms the public tag and every
   package digest already exist. Follow the separate approved Pages dispatch
   and verify the live feed body and website downloads anonymously.
5. Renew the same approved package set before expiration with a higher
   sequence and a fresh approval record. Sign a higher-sequence withdrawal
   when stopping delivery. Keep the last valid deployed payload for recovery
   and the private key offline.

### Renew the public feed

The live feed is the renewal input. The tool checks its signature with the
pinned key and copies its exact release and five asset hashes, or preserves a
withdrawal. It rechecks the published tag, source commit and asset digests.
Renewals increase the signed sequence by one and are valid for at most 14 days.
An expired but authenticated feed can supply the same release for renewal.
The old envelope remains expired for clients until the new one is deployed.

1. In PowerShell, fetch the repository's public key and prepare the approval
   record in a new local directory. This step requires only public data.

   ~~~powershell
   $publicKey = gh variable get TODORBIT_PUBLIC_UPDATE_KEY --repo 2HIK4/Todorbit
   if ($LASTEXITCODE -ne 0) { throw 'Could not read the pinned public key' }
   python tools/update-feed.py renew-public --public-key $publicKey --prepare-approval ./public-renewal-approval.json
   ~~~

2. Review the donor SHA-256, new sequence, validity days and complete release
   or withdrawal. Run the signing command from an interactive terminal under
   your control. Use your encrypted private key's local path and enter the
   passphrase at the hidden prompt. Choose fresh names for each run.

   ~~~powershell
   $privateKey = 'C:/path/outside/repository/todorbit-public-feed.pem'
   python tools/update-feed.py renew-public --public-key $publicKey --approval ./public-renewal-approval.json --key $privateKey --prompt-key-pass --output ./renewed-feed.json
   ~~~

3. Review the signed envelope through the existing approved Pages procedure.
   In the Pages PR on `main`, update only `website/dist/updates/feed.json`
   for an ordinary renewal and dispatch the approved deployment. The tool
   stops if the live donor changes between the approval record and signing.
   The Pages gate checks the deployed sequence again before publishing.
   Verify the live feed after deployment.

   ~~~powershell
   .\dev update feed-expiry -UpdatePublicKey $publicKey
   ~~~

**Advance warning.** Add the Public update feed expiry workflow to the
default branch after the first Pages feed returns HTTP 200. It checks twice daily
at 08:23 and 20:23 UTC and fails when five days or less remain, the feed is
expired, or authentication or retrieval fails. The workflow needs only the
repository public-key variable and runs with read-only permissions. To run it
on demand, use `gh workflow run public-feed-expiry.yml --ref main` or select
**Run workflow** under Actions. TDAT accepts `-FeedWarningDays` for manual checks.
Enable failed-run Actions notifications on the account associated with the
schedule. GitHub sends scheduled notifications to the workflow creator or
the account that last changed its cron or re-enabled it. Check that the owner
receives those notifications. The workflow run summary contains the expiry
and next action. [GitHub workflow notifications](https://docs.github.com/en/actions/concepts/workflows-and-actions/notifications-for-workflow-runs)

## Current status

- **[v1.0.19-beta.31](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.31)** is the current public
  Windows x64 and Android Experimental prerelease, build 54. The tag points
  to `35e90e48076bd0f251970ada7e97b3d20749e960`. It uses SQLite schema 30 and
  Sync protocol 2 (wire schema 29). Read the [release notes](TODORBIT_BETA_31_RELEASE_NOTES.md)
  and [publication record](TODORBIT_BETA_31_CANDIDATE.md) for asset identities,
  source provenance, signed upgrade evidence, and remaining acceptance gates.
- Smart Import is enabled in the published packages. `windows-ci.yml` defaults
  to an off build unless dispatched with `-f smart_import=true` on
  `feature/todorbit-beta27-refinement`. Use
  `./tools/prepare-windows-sandbox-acceptance.ps1 -SmartImport` for an enabled
  candidate payload. [Beta 30](TODORBIT_BETA_30_CANDIDATE.md) is the previous
  Experimental release and the verified upgrade source.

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

An opt-in Smart Import candidate adds the [native delivery and package gates](SMART_IMPORT_VERIFICATION.md#preparation-and-sequence-for-the-verification-phase).
The [current Smart Import handover](SMART_IMPORT_PHASE5B.md) records the staged
portable upgrade and the required guest, Android and Drive evidence.
Keep the enabled and disabled artifact identities separate in the release ledger.
Use `-AllowDisabledDrive` with an explicit disabled OAuth config only for local
verification artifacts. Production bundle acceptance uses approved OAuth
configuration and the exact integrated source.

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
