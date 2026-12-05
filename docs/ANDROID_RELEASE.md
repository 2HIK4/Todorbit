# Android signing, candidate workflow and signing transition

## Establish the production identity

For the first beta, use the [owner setup and acceptance checklist](ANDROID_BETA_PREPARATION.md).
The owner established the GitHub identity on 2026-10-30 and confirmed two
independent encrypted, recovery-tested backups. Public certificate SHA-256 is
`00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`;
SHA-1 is recorded in [Android OAuth setup](ANDROID_GOOGLE_DRIVE.md).
The local keystore and private-key access were verified without emitting secrets:
RSA-4096, SHA256withRSA, certificate valid through 2054-03-17. Keep its keystore outside Git,
with at least two encrypted offline backups in separate locations. Store alias
and passwords in the owner's password manager; test recovery using a copy.
Losing the GitHub signing key can make in-place updates impossible. Do not
replace it with a disposable CI/debug key.

If creating the first long-lived identity, the owner can run:

```powershell
keytool -genkeypair -v -keystore <secure-outside-repository-path>/todorbit-release.jks -alias todorbit -keyalg RSA -keysize 4096 -validity 10000
keytool -list -v -keystore <same-keystore> -alias todorbit
```

Enter passwords interactively; never put them in shell history. Record SHA-1
for [Android OAuth registration](ANDROID_GOOGLE_DRIVE.md) and SHA-256 for the
candidate verification gate. A keystore already selected for Todorbit should be
reused, not regenerated. `android/key.properties` is ignored:

```properties
storeFile=C:/secure/todorbit-release.jks
storePassword=<local secret>
keyAlias=todorbit
keyPassword=<local secret>
```

```powershell
./tools/build-android.ps1 -Mode Release -Distribution github -SplitPerAbi
./tools/build-android.ps1 -Mode Release -Distribution play -Bundle
```

APK: `build/app/outputs/flutter-apk/app-github-release.apk`.
ARM64/x64: `app-arm64-v8a-github-release.apk` and
`app-x86_64-github-release.apk` in the same directory. All three APKs share the
same version code; Flutter ABI offsets are disabled. The universal split excludes
dependency-only 32-bit libraries that have no Flutter engine in this build.
AAB: `build/app/outputs/bundle/playRelease/app-play-release.aab`.
Release tasks fail without credentials; there is no debug-signing fallback.
Verify with SDK `apksigner verify --verbose --print-certs <apk>` and
`jarsigner -verify <aab>`. Native ELF and APK ZIP alignment are checked by the
existing artifact verifier. AAB 16 KiB bundle configuration and runtime execution
on a real 16 KiB-page environment remain release acceptance gates.

## Unpublished GitHub Actions candidate

The **Prepare signed Android candidate (no publication)** workflow is manual,
read-only for repository contents, and gated on Android CI/integration plus the
existing Windows CI. Dispatch on `feature/todorbit-beta27-refinement`.
The default branch exposes the dispatch entry and rejects execution.
The protected **android-signing** environment uses these settings.

| Kind | Name | Value |
| --- | --- | --- |
| Secret | `ANDROID_KEYSTORE_BASE64` | Base64 bytes of the durable keystore |
| Secret | `ANDROID_STORE_PASSWORD` | Keystore password |
| Secret | `ANDROID_KEY_PASSWORD` | Key password |
| Secret | `ANDROID_KEY_ALIAS` | Durable alias |
| Environment variable | `ANDROID_SIGNING_CERT_SHA256` | Expected production certificate fingerprint |

Encode locally and paste directly into the protected secret; do not print it in
logs or commit a file. The workflow removes its temporary keystore and
`android/key.properties` even after a preceding failure. It checks both paths
and fails if either remains. Attestation and upload require successful cleanup.
Use trusted refs for the environment.

For a publication candidate, dispatch with `verify_only=false` (the default)
after updating `pubspec.yaml` and the Windows/native version counterparts
according to [Release](RELEASE.md). Android version codes must increase across
**all** stable and pre-release releases. Keep a common code across APK ABIs.
The preparation tool reads official published Android metadata and fails on
non-increasing codes or unavailable validation responses.

For a signing check at the existing version, dispatch on Experimental with
`verify_only=true`. This mode requires a version code at or below the published floor and runs the
same package, signer, notices and alignment checks. Its
`Todorbit-Android-signing-verification-only` artifact uses `-verification-`
package names and `ANDROID-VERIFICATION-*` checksums under
`release/android-verification`. Publication uses its own
`release/android-candidate` directory and requires the normal artifact's updater
manifest and publication notes. Both modes require an empty output directory.
Follow the [owner approval policy](CODEX_WORKFLOW.md#owner-action-and-usage-preservation-policy)
if GitHub pauses the run.

Tracked Markdown [beta 2 notes](ANDROID_BETA_2_RELEASE_NOTES.md) are used as the
default, with an optional tracked path input. The preparation script validates
production signer, non-debuggable APK, ID/version, minimum SDK, ABIs, APK/AAB
signature, native alignment and checksums, and emits:

- `Todorbit-<version>-android-universal.apk`
- Optional `Todorbit-<version>-android-arm64.apk` and `-android-x64.apk`,
  individually validated with `--arm64-apk` / `--x64-apk` and added to metadata
- `Todorbit-<version>-android-play.aab`
- `Todorbit-<version>-android-update.json`
- `ANDROID-SHA256SUMS.txt` covers the APKs, update metadata, and Android notes intended for GitHub.
- `ANDROID-PLAY-SHA256SUMS.txt` covers the Play bundle for the separate candidate and stays with that candidate.
- `Todorbit-<version>-android-sbom.spdx.json` captures SPDX 2.3 dependency inventory, and `actions/attest-build-provenance` attests the GitHub candidate APK, update metadata, and `ANDROID-SHA256SUMS.txt` digests (never the unpublished Play AAB).

The preparation check also verifies the exact project third-party notice inside each package. Use a fresh candidate output directory so files from an earlier build cannot be mistaken for the current candidate.

For Smart Import, the protected Experimental source branch also builds
normal GitHub releases. For a normal tag, dispatch with
`smart_import=true`, `signed_public_feed=true` and `verify_only=false`.
The gate verifies the repository's public update key before signing.
The separate Play AAB retains its existing configuration.
Use `verify_only=true` only at or below the published version floor (54 at
Beta 31 publication). A new publishable candidate must be above the floor and
use `verify_only=false` with the existing signer, package ID and notices.
[Beta 31](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.31) used
`verify_only=false -f smart_import=true -f notes_path=docs/ANDROID_BETA_31_RELEASE_NOTES.md`.
The [signed 16 KiB upgrade](https://github.com/2HIK4/Todorbit/actions/runs/46972402613) used the published APK at build 54.
[PR #33](https://github.com/2HIK4/Todorbit/pull/33) added migration consent to
the emulator harness. See the [publication record](TODORBIT_BETA_31_CANDIDATE.md)
for APK and source identities.

### Protected environment status (`android-signing`)

The owner configured all four secrets and the certificate variable on
`android-signing`. The environment accepts only
`feature/todorbit-beta27-refinement`, requires approval from `2HIK4`, allows
self-review and disables administrator bypass. The owner approved the
[signing verification run](https://github.com/2HIK4/Todorbit/actions/runs/46272052758).
Compare the public certificate fingerprint with the signer extracted from the
previously published APK using `apksigner`.

These are unpublished Actions artifacts retained 14 days; artifact access follows
the repository's Actions permissions and is not made private by environment
reviewers. No job creates a GitHub
release/tag, uploads to Play or publishes packages. For separate, explicitly
approved publication, require the normal preparation receipt with
`verify_only=false` and a code above the current published floor. Stage its
APK, updater manifest and checksum set against the matching tag. Verify GitHub
asset digests and updater discovery for the correct channel. The AAB follows
Play's separate approved release process.
For a GitHub-only local candidate, the same preparation helper accepts explicit
`--apk-only` in place of `--aab`. All APK/signature/alignment/monotonic-version,
metadata and checksum gates remain. Its normal default still requires a fully
verified AAB; a supplied AAB cannot be silently skipped with `--apk-only`.

## Verify downloaded signing evidence

Use the [signing verification receipt](ANDROID_SIGNING_VERIFICATION_2026_11_29.md)
for the first protected run. Download the candidate from the matching GitHub
Actions run. Compare file SHA-256 digests with both checksum manifests and the
update manifest when present. Run `dev package Android -RequireArtifacts` on
the downloaded APKs in an isolated worktree and use
`tools/prepare-android-release.py` for package identity, signer, notices, and
Play bundle checks. Use the certificate from the verified prior published APK.

Use `gh attestation verify` on the APKs, attested JSON files, and APK checksum
manifest. Bind verification to `--repo 2HIK4/Todorbit`,
`--signer-workflow 2HIK4/Todorbit/.github/workflows/android-release.yml`,
`--source-ref refs/heads/feature/todorbit-beta27-refinement`, and the
`--source-digest` of the run. Check the attestation invocation against the
expected run and attempt. Verify the Play AAB separately with its checksum,
JAR signature and bundle validation.

## Debug-to-production migration

| Existing installation | Candidate | In-place update |
| --- | --- | --- |
| Debug certificate A | Same debug certificate A, higher code | Supported development update |
| Debug certificate A | Production certificate B | Normally rejected by Android |
| Production certificate B | Same production certificate B, higher code | Supported production update |

Never automatically uninstall to fix signing mismatch. Before a deliberate owner
transition, create a verified exported full SQLite snapshot and portable settings
JSON or an encrypted full Drive package; keep them **outside** app-private
storage and retain the recovery passphrase. Preview/restore into a disposable
installation first. Android uninstall removes private databases, local snapshots,
credentials and launcher widget configuration. Only after verified recovery and
explicit user choice should the owner manually replace the old signing identity.
Recreate device-local PIN/permission/widget settings as needed. An app cannot
preserve its private directory across uninstall by promising an updater migration.

## Isolated update acceptance

Use only an explicitly named disposable emulator. Build two GitHub APKs using
the same development certificate, with increasing `--build-number` (for example,
19 and 20); this does not change the committed Windows version. Install the
older APK, create tasks/events and preferences/widgets, then download/verify the
newer fixture and invoke the actual native update flow. Grant/deny installation
permission, cancel once, retry, approve the system installation, reopen and
compare stable record IDs/database contents/preferences/widget IDs. Keep a
Before Restore snapshot test separate from package-update persistence.

Do not create a public fixture release to test installation. Native verification
can be exercised with APKs copied into the disposable app's private update cache;
release discovery/download is tested separately with official-response mocks.
`adb install -r` establishes package-manager preservation only; it does not prove
the in-app FileProvider/permission path. Record these as different observations.

## Todorbit Dev APK and signed feed transition

Use [TDAT's Dev update workflow](DEVELOPER_AUTOMATION_TOOLKIT.md#todorbit-dev-update-workflow)
for the isolated `dev` flavor and its durable Dev signing key. Never point
it to `android/key.properties` or the production keystore. Keep the
production package ID, Android signer and GitHub asset filenames for the
migration in [Release](RELEASE.md#signed-feed-migration-and-approval).
Dev fixtures exercise Android's install-consent flow separately from hosted
production signing and 16 KiB runtime gates.
