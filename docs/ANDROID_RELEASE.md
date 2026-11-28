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
existing Windows CI. Configure protected environment **android-signing**, with
branch protection and required reviewers, then add:

| Kind | Name | Value |
| --- | --- | --- |
| Secret | `ANDROID_KEYSTORE_BASE64` | Base64 bytes of the durable keystore |
| Secret | `ANDROID_STORE_PASSWORD` | Keystore password |
| Secret | `ANDROID_KEY_PASSWORD` | Key password |
| Secret | `ANDROID_KEY_ALIAS` | Durable alias |
| Environment variable | `ANDROID_SIGNING_CERT_SHA256` | Expected production certificate fingerprint |

Encode locally and paste directly into the protected secret; do not print it in
logs or commit a file. Workflow materializes credentials under runner temp and
ignored `android/key.properties`, then removes both even after failure. Use only
trusted refs for the environment; repository code with signing access is trusted.

Before dispatch, update `pubspec.yaml` and all existing Windows/native version
counterparts according to [Release](RELEASE.md). Android version codes must
increase across **all** stable and pre-release releases. Never use an ABI offset
code for a universal APK. The preparation tool reads official published Android
metadata and fails on non-increasing codes or unavailable validation responses.
No Android metadata on existing Windows releases is expected before first launch.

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

### Protected environment status (`android-signing`)

- **Confirmed present**: `github-pages` environment; repository secret `GOOGLE_DRIVE_RELEASE_CONFIG`.
- **Confirmed missing (owner action required before dispatching `.github/workflows/android-release.yml`)**: GitHub environment `android-signing` restricted to `feature/todorbit-beta27-refinement` (or explicit release tags), secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`, and environment variable `ANDROID_SIGNING_CERT_SHA256` = `00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`. Verify `ANDROID_SIGNING_CERT_SHA256` against the prior published APK before triggering a signed candidate run, and never print or commit secret values.

These are unpublished Actions artifacts retained 14 days; artifact access follows
the repository's Actions permissions and is not made private by environment
reviewers. No job creates a GitHub
release/tag, uploads to Play or publishes packages. After separate owner approval,
upload the complete Android APK/metadata/checksum set to the matching stable or
pre-release GitHub tag; verify GitHub reports SHA-256 asset digests and the public
updater sees the correct channel. The AAB belongs to Play's separate approved
release process, not GitHub APK installation.
For a GitHub-only local candidate, the same preparation helper accepts explicit
`--apk-only` in place of `--aab`. All APK/signature/alignment/monotonic-version,
metadata and checksum gates remain. Its normal default still requires a fully
verified AAB; a supplied AAB cannot be silently skipped with `--apk-only`.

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
