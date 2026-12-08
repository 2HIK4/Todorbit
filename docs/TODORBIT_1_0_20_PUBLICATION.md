# Todorbit 1.0.20 Stable publication

Published **2026-12-08** as Stable, version **1.0.20+57**, from source
`2c64927639e175342077bd7ed312f5a061dd205a`.

- [GitHub release](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.20)
- [Release notes](TODORBIT_1_0_20_RELEASE_NOTES.md)
- [PR #48](https://github.com/2HIK4/Todorbit/pull/48) merged at the candidate
  source; [PR #49](https://github.com/2HIK4/Todorbit/pull/49) merged at
  `655d5539916e1227eb2e503b7678f63ab3819b36`.

## Candidate evidence

The existing exact-source candidate receipts were reused; no packages were
rebuilt.

| Gate | Result |
| --- | --- |
| [Windows candidate](https://github.com/2HIK4/Todorbit/actions/runs/48109296292) | **PASS** on the exact source; checksum sidecars and source attestations passed. |
| [Protected Android signing candidate](https://github.com/2HIK4/Todorbit/actions/runs/48109296060) | **PASS** on the exact source; production signing, checksums and source attestations passed. |
| [Signed x64 16 KiB upgrade](https://github.com/2HIK4/Todorbit/actions/runs/48119767372) | **PASS** for version-code 56 to 57, retained task/calendar state, and no crash/ANR. The receipt's `migrationGateApproved` field is false; this runtime result does not close any separately required migration gate. |
| GitHub release assets | **PASS**; all 13 uploaded asset sizes and SHA-256 digests matched their preserved candidate artifacts. |

| Public package | Bytes | SHA-256 |
| --- | ---: | --- |
| [Windows x64 setup](https://github.com/2HIK4/Todorbit/releases/download/v1.0.20/Todorbit-1.0.20-win-x64-setup.exe) | 48,165,649 | `1108ac498b9b59ed19a8d02838a751277ab871d7f366f9aed1e5a1e7ca9bdfd5` |
| [Windows x64 portable](https://github.com/2HIK4/Todorbit/releases/download/v1.0.20/Todorbit-1.0.20-win-x64-portable.zip) | 65,612,662 | `d1ff22b1290ac75929dfe1afa996953de502072910522e3f5ad612420423a06e` |
| [Android arm64 APK](https://github.com/2HIK4/Todorbit/releases/download/v1.0.20/Todorbit-1.0.20-android-arm64.apk) | 27,469,344 | `81a0a93ba002fcc81a4950b9ba7ae0d17d7c94ddd1c8b6230298fbdd67e0459c` |
| [Android x64 APK](https://github.com/2HIK4/Todorbit/releases/download/v1.0.20/Todorbit-1.0.20-android-x64.apk) | 29,052,860 | `03b06915582c1021df00aaa69a4b001756d31e04647663c98a30986e3595f55c` |
| [Android universal APK](https://github.com/2HIK4/Todorbit/releases/download/v1.0.20/Todorbit-1.0.20-android-universal.apk) | 55,513,308 | `dee379b2b703b76148a52e418c82b221eb400e0920082405899c2c2ffaf3292b` |

## Signed feed and website

- The owner-signed sequence-2 envelope was verified against the repository's
  pinned Ed25519 public key and the exact approved source, version, build,
  notes, package URLs, sizes and hashes. Envelope SHA-256:
  `ed0f27c782d4d5b75224b7f154a074e3fdb3fc71632158e82edb69f6b1e3ea7d`.
- `python tools/update-feed.py verify-public` **PASS** after publication;
  feed freshness, signature, sequence progression, tag/source and all five
  package digests passed.
- [Approved Pages deployment](https://github.com/2HIK4/Todorbit/actions/runs/48126701458)
  **PASS**. The anonymous live feed at
  <https://2hik4.github.io/Todorbit/updates/feed.json> is byte-identical to
  the reviewed envelope at sequence 2.
- `python website/verify.py` **PASS** (3 pages); `python website/verify_live.py`
  **PASS** in published mode (20 external links and all five package hashes).
  Anonymous HEAD requests to all five package URLs returned HTTP 200.
  Rendered-browser visual QA remains **UNVERIFIED**.

## PR and verification limits

- PR #49's required `CI Gate`, Docs/Website/Security Hygiene, CodeQL and Pages
  preview validation passed. The optional `submit-nuget` check failed with
  `NETSDK1100` on its Linux runner and was not a required status check.
- `python tools/dev/check-docs.py` **PASS** (17 Markdown files, 109 local
  destinations, 0 errors). The local `test_public_readiness_hygiene.py`
  selector was absent from the PR worktree and discovered 0 tests; the
  required hosted Docs/Website/Security Hygiene check passed.
- The owner reported Dev 9 acceptance and authorized publication. However,
  current [manual acceptance](MANUAL_ACCEPTANCE.md) still lists SI-01 through
  SI-04 as owner-reported passes with required package/device/measurement
  evidence pending, and [deferred verification](DEFERRED_VERIFICATION.md)
  still calls the Stable promotion gates open. This publication record does
  **not** claim those gates are closed. The exact-candidate 16 KiB emulator
  result does not establish physical Android OEM acceptance, Windows WPR
  composition measurements, physical Android Profile/memory measurements,
  or exact-candidate paired Drive convergence.
- Windows packages remain unsigned, as stated in the release notes. No
  optional app test suites or new package builds were run for publication.
