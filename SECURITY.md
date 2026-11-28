# Security

Report security concerns privately to the maintainer at
[hussamalkhatib24@gmail.com](mailto:hussamalkhatib24@gmail.com). Include the
Todorbit version, platform, behavior, and likely impact. Use disposable data
for any reproduction. Keep private databases, credentials, recovery keys, and
reproduction details out of public issues.

## Supported releases

Please identify the exact package or commit in your report. The maintained public
download is the [Experimental prerelease](docs/INSTALLATION.md). The Experimental
branch contains current app development. The default branch includes an older
Windows source snapshot.

## Data protection

- The local SQLite database and local recovery copies are readable by the
  operating-system account that owns them. Todorbit's optional PIN locks the
  interface using PBKDF2-HMAC-SHA256 verification and wrong-attempt backoff;
  it is not file encryption. Use OS-level disk or account protections for
  storage encryption.
- [Drive snapshots](docs/GOOGLE_DRIVE_BACKUP.md) are encrypted locally with
  AES-256-GCM before upload. Restored data and local review copies are stored
  as unencrypted local files.
- [Standard Sync](https://github.com/2HIK4/Todorbit/blob/v1.0.19-beta.30/docs/GOOGLE_DRIVE_SYNC.md) uses Google Drive's transport and
  storage protections and uploads planner operations without client-side
  encryption. Private Encrypted Sync encrypts those operations on the device
  with an Argon2id-protected workspace key and requires the workspace
  passphrase or recovery code to unlock another device.
- User OAuth tokens and recovery secrets are excluded from packages and
  settings exports. Desktop OAuth client ID and shared client configuration
  identify the installed application; PKCE and the user's grant protect
  authorization.
- Windows Explorer-hosted desktop widgets (`TodorbitWidget.exe`) attach as
  layered child windows; desktop attachment and transparency behavior depend on
  Explorer and Windows theme state.

See [PRIVACY.md](docs/PRIVACY.md) and [PLATFORM_SUPPORT.md](docs/PLATFORM_SUPPORT.md)
for current distribution and experimental service limits.

## Supply-chain & static security controls

- GitHub Dependency graph, Dependabot alerts, Dependabot security updates,
  secret scanning, push protection, and private vulnerability reporting are
  enabled on `2HIK4/Todorbit`.
- Automated dependency maintenance is configured in `.github/dependabot.yml`
  (weekly grouped `github-actions` updates across `main` and
  `feature/todorbit-beta27-refinement`, plus `pub`, `gradle`, and `nuget`
  targeting `feature/todorbit-beta27-refinement`). Dependency PRs never
  auto-merge and require passing `CI Gate` (`ci-gate`) and `CodeQL`.
- CI workflows pin third-party actions to full 40-character commit SHAs with
  explicit `permissions:` and `persist-credentials: false`, run
  `tools/check_security_hygiene.py`, `.NET 10` Roslyn analyzers, and CodeQL
  (`actions`, `python`, `csharp` on `main`; plus conditional Android
  `java-kotlin` on Experimental).
- Non-PR release-candidate workflows generate SPDX 2.3 SBOMs
  (`tools/generate-sbom.py`) and GitHub build provenance attestations. Build
  provenance attestations are **not** Windows Authenticode signatures;
  published Windows binaries remain unsigned.
