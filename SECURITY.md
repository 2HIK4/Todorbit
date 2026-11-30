# Security

Report security concerns privately to the maintainer at
[hussamalkhatib24@gmail.com](mailto:hussamalkhatib24@gmail.com). Include the
Todorbit version, platform, behavior, and likely impact. Use disposable data
for any reproduction. Keep private databases, credentials, recovery keys, and
reproduction details out of public issues.

## Data protection

TDAT application sessions drive a staged synthetic portable and own the
Windows process tree. The registry, desktop and shell remain shared.
Run OS-side-effect scenarios in a clean guest.
[Automation trust boundary](docs/APPLICATION_AUTOMATION.md#trust-boundary-and-remaining-platform-gates)

- The unreleased Smart Import workspace writes recoverable drafts in private
  profile storage outside normal snapshots, settings export and Sync.
  OS-account storage protections apply. Full SQLite snapshots include only
  confirmed planner rows and the minimal local receipt used for retry
  recovery. App Lock revokes the foreground preview and its dialogs. The
  preview checks access before publishing draft edits and while confirming
  Apply inside the transaction and again at the outer commit handoff after
  Sync bookkeeping. See [the storage decision](docs/proposals/SMART_IMPORT_ARCHITECTURE.md#schema-and-recovery-decision).

- The .todorbit adapter treats external files as untrusted UTF-8 JSON.
  Bounded reads, duplicate-key checks and exact version dispatch precede
  preview admission. Delivery waits for the active foreground profile.
  App Lock invalidates delayed results and Android uses temporary read
  grants. File opening cannot confirm a transaction.
  See [protocol limits](docs/import-protocol/SPECIFICATION.md#validation-and-limits).
  TDAT fault injection uses disposable SQLite profiles, and the synthetic
  Android provider ships in the test APK. Native delivery acceptance uses
  explicit isolated artifacts and excludes owner profiles and credentials.
  See [verification and evidence](docs/SMART_IMPORT_VERIFICATION.md).

- The local SQLite database and local recovery copies are readable by the
  operating-system account that owns them. Todorbit's optional PIN locks the
  interface using PBKDF2-HMAC-SHA256 verification and wrong-attempt backoff;
  it is not file encryption. Use OS-level disk or account protections for
  storage encryption.
- On Android, App Lock offers optional biometric and screen credential unlock
  via `BiometricPrompt` with lifecycle-aware cancellation signal and active session
  validation. This mitigates delayed callbacks, background unlocks, and window
  overlay bypasses. This mechanism gates user interface access; it does not wrap
  a hardware Keystore `CryptoObject` or provide encrypted database storage at rest
  (see [PROP-SEC-2026-01](docs/proposals/ANDROID_APP_LOCK_AUTHENTICATION_ARCHITECTURE.md)).
  This accepted limitation preserves usability and prevents catastrophic data lockout
  on biometric enrollment changes (`KeyPermanentlyInvalidatedException`). File
  protection relies on Android OS File-Based Encryption (FBE).
- [Drive snapshots](docs/GOOGLE_DRIVE_BACKUP.md) are encrypted locally with
  AES-256-GCM before upload. Restored data and local review copies are stored
  as unencrypted local files.
- [Standard Sync](docs/GOOGLE_DRIVE_SYNC.md) uses Google Drive's transport and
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
- CI workflows pin third-party actions to full 40-character commit SHAs with
  minimal `permissions:` and `persist-credentials: false`, and enforce
  `tools/check_security_hygiene.py`, `.NET 10` Roslyn analyzers, and multi-ecosystem
  dependency scanning (`tools/check_dependency_vulnerabilities.py`).
- Branch protection enforces the aggregate `CI Gate` on pull requests across Flutter,
  .NET, Android, documentation, and dependency checks. CodeQL security analysis
  (`actions`, `python`, `csharp`, and conditional Android `java-kotlin`) executes as
  a separate asynchronous analysis workflow and is non-blocking to prevent matrix
  check hangs on conditional or documentation-only PRs; findings are reviewed
  asynchronously by maintainers.
- Non-PR Windows and Android release-candidate workflows generate SPDX 2.3 SBOMs
  (`tools/generate-sbom.py`) and GitHub build provenance attestations.
  - **SBOM Limitations**: Manifest-derived SBOMs capture declared dependencies
    from lockfiles (`pubspec.lock`, `*.csproj`, Gradle files). They do not
    exhaustively represent compiled native C/C++ libraries, Flutter engine binaries,
    or unlisted transitive dependencies.
  - **Build Provenance**: Build provenance attestations are SLSA provenance
    attestations via GitHub OIDC / Sigstore; they are **not** Windows Authenticode
    code-signing. Published Windows installers and portable archives remain unsigned.
