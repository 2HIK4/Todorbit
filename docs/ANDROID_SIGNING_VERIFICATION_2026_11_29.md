# Android signing verification on 2026-11-29

## Source and approval

- [PR #21](https://github.com/2HIK4/Todorbit/pull/21) merged to `main` at
  `f9ef57542fe6ce928e7bd7bbbce2a771e8f0dca4`. Its dispatch entry rejects signing
  on that branch.
- [PR #22](https://github.com/2HIK4/Todorbit/pull/22) merged to Experimental at
  `9fc8870e791203df9441ae9924b5d18692178fad`. The
  [existing workflow](https://github.com/2HIK4/Todorbit/actions/runs/46272052758)
  uses that exact commit on `feature/todorbit-beta27-refinement`.
  Gemini dispatched it with `verify_only=true` and left it at the owner gate.
- GitHub records approval by `2HIK4` for the `android-signing` environment.
  Its sole branch policy is Experimental, with `2HIK4` as required reviewer,
  self-review enabled, and administrator bypass disabled. GitHub lists four
  signing secrets and the certificate variable. The handoff records the
  owner's verification of the existing keystore as a `PrivateKeyEntry`.
- Both protected branches require strict `CI Gate` checks from GitHub Actions
  (integration 15368). The handoff records completion of the owner security
  settings and social preview upload.
- The candidate job has read-only repository contents and builds Actions
  artifacts. The workflow has no GitHub or Play publication step.

## Evidence

All four jobs passed on attempt 1. The candidate materialized the protected
signing credentials, built the universal, ARM64 and x86-64 APKs and the Play
AAB, ran `:app:testGithubReleaseUnitTest`, and verified the identity, signature,
alignment and bundled notices. The log records `verify_only=true` in effect
with build 53 equal to published floor 53. SBOM generation, provenance and
artifact upload passed. GitHub reports success for the always-run credential
cleanup step. That revision suppressed deletion errors and did not check file
absence. The hosted job completed.

The downloaded [Actions archive](https://github.com/2HIK4/Todorbit/actions/runs/46272052758/artifacts/15317255167)
matched GitHub's SHA-256
`c6fb9fbfe0512a693894834d71cea948164c8d8727aac37216073a95b1dcf14c`.
All nine expected files were present. The GitHub and Play checksum manifests
covered six files and all six digests matched. Updater metadata matched all three
APK digests, sizes, ABI lists and expected package/version. The SPDX 2.3
inventory contained 133 packages.

| Candidate binary | SHA-256 |
| --- | --- |
| Universal APK | `06cb0b5e2d976ec505575d3625da32fa8a567fdeb3be96cca02a430969ede06c` |
| ARM64 APK | `85983abb72b11cdf1b0625910ce19f216b6a9b51731d80f49198d005b71901d1` |
| x86-64 APK | `e38f8214f58b68049a89a7fd93ab5ef0db8e489f26276bb30dbb36a0715905e1` |
| Play AAB | `45b7ff39d54c05c4a10ac023e55b9f13f2ff513c7ff7443973a7e096fdaedda3` |

TDAT `dev package Android -RequireArtifacts` passed for all three downloaded
APKs. It checked 8 native libraries in the universal and 4 in each split for
16 KiB ELF and applicable ZIP alignment.

SDK Build Tools 36.0.0 verified the actual published
[Beta 30 universal APK](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.30).
The single APK v2 signer had SHA-256
`00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`.
The APK digest matched the release manifest and GitHub asset metadata. The
release verifier used the fingerprint extracted from that APK and accepted all
three candidate APKs and the Play AAB. Every package contained the exact project
third-party notice. The packages use `io.github.hik4.todorbit`, version
`1.0.19-beta.30`, build 53 and minimum SDK 26. The Play bundle passed JAR
signature, ELF alignment, 16 KiB bundle configuration and Play permission and
provider checks.

`gh attestation verify` passed on all six GitHub subjects using the downloaded
bytes. It verified the three APKs, updater manifest, SPDX SBOM and APK checksum
manifest against `2HIK4/Todorbit/.github/workflows/android-release.yml`,
Experimental, the exact source SHA and the invocation URL for run
`46272052758` attempt 1. The Play AAB uses its separate SHA-256 manifest and
JAR signature.

## Publication controls

The tested workflow's verify-only mode produced release-shaped names and updater
metadata. Its outputs are evidence for this run and are excluded from release
staging. A prior local replay proved normal preparation rejects build code 53
at the live published floor before writing files. The integration follow-up
enforces complementary version ranges. Verification accepts only codes at or
below the published floor. Normal preparation requires a higher code. Separate
directories and filenames keep verification packages out of normal staging,
and only normal preparation emits updater metadata and publication notes.
Both modes reject a populated output directory.

The workflow runs cleanup before provenance and upload, even when a preceding
step fails. Residue in either of the two temporary credential paths fails the
job and prevents attestation and upload. Disposable-file tests execute the
PowerShell step, including successful cleanup, already-absent files and a
simulated removal failure on each path.

Beta 30 still resolves to `253f4ed560018bfbb9acc9f1e110c823c77041d1`. The
release record and all 11 assets match the [publication receipt](TODORBIT_BETA_30_PUBLICATION_ASSETS.json).
The candidate retains version `1.0.19-beta.30+53`, SQLite schema 29 and Sync
protocol 2. No Beta 31 release or tag was found.

## Follow-up source and coverage

The follow-up is based on Experimental commit 9fc8870. The TDAT
android-signing suite uses disposable fixtures for the version boundary, output
routing and cleanup. An independent review caught a test that could miss a\nmisrouted upload. The regression now checks the upload directory separately\nfrom the attestation subjects. See the [integration PR checks](https://github.com/2HIK4/Todorbit/pulls?q=is%3Apr+head%3Acodex%2Fandroid-signing-verification)
for the required CI result. The signed workflow was not repeated. The next
authorized signed run can observe the updated steps on the protected runner.

## CodeQL correction

GitHub and the owner confirmed one open Medium Experimental alert,
[CodeQL #4, insecure local authentication](https://github.com/2HIK4/Todorbit/security/code-scanning/4),
in `MainActivity.kt`. The previous zero-alert count was inaccurate. The alert
remains open under [PROP-SEC-2026-01](proposals/ANDROID_APP_LOCK_AUTHENTICATION_ARCHITECTURE.md).
