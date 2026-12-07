# Decisions

## 2026-12-07 Keep development separate from live agent and maintenance work

Use a clean checkout directly at the fetched Experimental baseline while the
original checkout has active agent/tool processes. Preserve dirty work with
verified local recovery commits before replacing a checkout. Port relevant
governance changes onto Experimental's TDAT and catalog checks. Keep the
original engineering and release-candidate branches as historical evidence.
The [cleanup receipt](WORKTREE_CLEANUP_2026_12_07.md) records paths and recovery
refs for maintainers using Codex, Gemini or OpenCode.

## 2026-12-06 Local OpenCode profiles

Keep hardware-specific inference settings, selectable local profiles and
compact skill entry points in the local OpenCode installation. The repository
continues to load the full Permanent Engineering Protocol, the canonical skills
and the same project permissions. The local profiles select loopback inference
and use agent-level limits for shell, external access and publication. TDAT
remains the source of repository verification.

## 2026-12-05 OpenCode integration

Share the root instructions and canonical skills with OpenCode instead of
creating OpenCode-specific copies. Use a root `opencode.json` for the protocol
instruction and approval boundaries, a global `~/.config/opencode/AGENTS.md` for
cross-project working preferences, and `.agents/skills` for skill discovery.
Keep the Codex and Gemini context files as imports and leave their
authentication/configuration untouched. Validate loader, skill-route and
permission-ordering contracts in Governance; use the read-only live check when
the OpenCode CLI is available. Add one project `reviewer` subagent with its own
deny rules for independent review; do not add a verifier agent because TDAT owns
deterministic verification. Do not add slash commands that duplicate the
protocol or run shell outside the agent approval flow. See
[OpenCode integration](OPENCODE_INTEGRATION.md).

## 2026-12-05 Timer interval timestamp compatibility

Keep the existing SQLite constraint and Sync wire schema. When Dart's
variable-width UTC fractional seconds violate the text comparison for a
chronologically valid interval, store equal-width fractions for that row.
Preserve both instants, read legacy starts, and leave other row identities
and compare-and-swap values as supplied.

## 2026-12-05 Signed update recovery and Windows shutdown

Restart a rejected partial signed asset at most once and verify the original
approved hash before staging. A Windows helper that has acknowledged the
handoff still needs a separate, per-attempt authorization. Keep the planner
recoverable before authorization, bar new input and backup and restore
publication during teardown, and retain the open editor if late preflight
checks defer an update during normal window close.

## 2026-12-03 Beta 31 publication provenance and channels

Preserve the published tag and asset identities. PR #33 changes the signed
upgrade harness only, so its verified rerun can exercise the already-signed
APK. Record the Windows compiled-input-equivalent build commit separately
from the release tag and Android signing commit. Keep public website and
documentation integration scoped to docs and static site content. The
owner-approved Experimental exceptions remain open for Stable acceptance.
[Publication evidence](TODORBIT_BETA_31_CANDIDATE.md) ·
[Deferred verification](DEFERRED_VERIFICATION.md)

## 2026-12-01 Scoped conflict signatures, continuation timing & clean-profile defaults

- Keep `ORDER BY g.first_sequence, g.device_id` in `SyncApplyRepository._prepareSyncGroup` rather than demoting all blocked groups in SQL; skip only `recordConflict` groups whose `conflictKeys`-scoped `recordSig` matches current local/journal state.
- Arm `SyncEngine._continuation` in `_exchangeRequested`'s `finally` after `_running = null` and lease release, gated on `bounded && madeProgress && automatic` and preserved across `localOnly` (`pending == 0`) watcher notifications.
- Omit factory-default keys when seeding `portable_preferences` on fresh profiles (`AppController.initialize`) while preserving explicit edits and non-default pre-existing settings; pair Sync immediately refreshes `snapshot` and `pairingInProgress`.
- Preserve Nov 6–7 synthetic workspace `315ab404-bbd0-55d3-b0d1-10afafe13fbc` and earlier profiles read-only and stage fresh `client-a-clean` / `client-b-clean` profiles for empty-account live Sync verification. [Sync continuation rules](GOOGLE_DRIVE_SYNC.md#bounded-exchange-and-conflict-group-continuation)

## 2026-12-01 Smart Import release verification routes

Use the existing 16 KiB emulator workflow for a disposable Smart Import debug
pair. For driver-only reruns, accept a completed run on the same branch
after checking its source ancestry, build inputs and APK hashes. Collect
per-scenario receipts on freshly reset synthetic profiles. Keep Android
activity-result and permission request codes unique across `src/main` and all
flavor handlers (`700`–`705` enforced by Dart and Python regression tests), and
bind `SmartImportDelivery` pending/leased/picker callbacks to the originating
profile identity across `Activity.recreate()` and host replacements. Keep the signed APK verification independent and behind the existing
environment, signer checks and verification-only routing. Use the corrected
portable bundle for laptop verification and reserve clean guest runs for
installer and shell integration. Preserve the current capacity and resource
limits while investigating history frame cost on the captured Profile traces.
[Verification handover](SMART_IMPORT_PHASE5B.md#final-verification-checkpoint-2026-12-01)

## 2026-12-01 TDAT application automation

Keep the application driver outside production binaries. A versioned scenario
owns the process tree and per-run portable profile. Reuse the PID/HWND-scoped
MSAA bridge. Use WinApp UIA as an explicit optional backend on the Flutter
child, and reserve physical input for interactions that need it. Validate
dispatch through read-only UI or durable postconditions. App profile isolation
allows laptop workspace testing. OS mutations still use a clean guest.
[Application automation](APPLICATION_AUTOMATION.md)

## 2026-11-30 Windows packaged consent evidence

Bind the accessibility query to the launched process's Flutter view.
Use the named MSAA button action and check schema and data before and
after consent. Prove rollback with a separate restored copy, preserving
the migrated profile for the older binary's rejection check.

## 2026-11-30 Smart Import authorization at commit handoff

Keep the initial and in-transaction access checks, then recheck foreground
access after the outer transaction's Sync bookkeeping and before handing the
write to Drift to commit. Revocation before that boundary rolls back planner
rows, journal entries and the local receipt. A guarded Apply requires the
outer transaction. See the [Phase 5 assessment](SMART_IMPORT_PHASE5.md).

## 2026-11-30 Smart Import verification evidence

Reuse TDAT's registry, bounded processes and receipts. Use independent parser
outcomes and full disposable SQLite comparisons for transaction assertions.
Keep test injection in synthetic SQLite and the Android provider in the test
APK. Require fresh native evidence for the identified artifact and isolated
profile. See the [verification guide](SMART_IMPORT_VERIFICATION.md).

## 2026-11-30 Smart Import v1 protocol and delivery

Use closed Draft 2020-12 shapes and local IDs, with runtime admission before
draft replacement. Keep graph and interval diagnostics in the preview.
Bind delivery to one foreground profile and distinguish OS replay from
intentional selection. Windows uses per-user Open with and Android uses
grant-bound content reads. Both use a prerelease build opt-in.
See the [protocol and intake decision](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-3-protocol-and-intake-decision).

## 2026-11-30 Smart Import preview and App Lock boundary

Use one foreground draft workspace on both platforms. Pass typed origin and
revision-scoped draft references into shared Calendar renderers. Share editor
fields while keeping the draft save path separate. Revocation closes the
route and its local navigation stack and gates checkpoint publication and the
confirmed transaction. See the [preview decision](proposals/SMART_IMPORT_ARCHITECTURE.md#phase-2-preview-design-decision).

## 2026-11-29 Smart Import persistence decision

Use SQLite storage schema 30 and retain Sync record schema 29. Commit a local
receipt with the planner transaction and retain the receipt after cleanup.
Reconcile uncertain attempts through explicit review. Keep imported events
timed, preserve checklist order and keep task draft order independent from
live sorts. See [Phase 1 decisions](proposals/SMART_IMPORT_ARCHITECTURE.md#schema-and-recovery-decision).

## 2026-11-29 Smart Import Phase 0 proposal

The [Smart Import decision register](proposals/SMART_IMPORT_ARCHITECTURE.md#decision-register)
records the recommended create-only workflow, one recoverable local draft and
one atomic repository commit after explicit review. The local commit receipt,
mixed-version Sync policy, all-day semantics and launch scope are proposals
pending owner review and implementation evidence.

## 2026-11-29 Todorbit Permanent Engineering Protocol

Use a single [engineering protocol](TODORBIT_ENGINEERING_PROTOCOL.md) and one
root instruction entry point. Claude and Gemini import the root. Specialized
skills and the architecture, design, testing and release guides retain their
domain authority. Reuse TDAT and Lightweight CI for deterministic checks.
Use the existing ledgers and review process for evidence, reviewer judgment and
owner-dependent gates. [Baseline audit and rollout](TODORBIT_ENGINEERING_PROTOCOL_AUDIT_2026_11_29.md).

## 2026-11-24: Todorbit Developer Automation Toolkit (TDAT) & AI Engineering Harness

Codify a permanent, automation-first developer tooling architecture:
- Unified cross-platform CLI (`dev` / `tools/dev/dev.ps1`) built on modular PowerShell and Python components rather than heavy daemons or external web services.
- Process safety: Enforce strictly non-interactive execution (`-NonInteractive`, explicit `.bat`/`.exe` resolution) to eliminate Windows "Pick an app" (`OpenWith.exe`) dialog triggers on extensionless commands.
- Centralized test registry indexing 100% of repository tests (`registry.json`) with automated filesystem validation and CI enforcement (`tools/test_registry_sync.py`).
- Conservative impact analysis resolving committed/staged/unstaged/deleted/renamed/untracked changes, reverse transitive Dart imports, critical schema/security gates, shared UI boundaries, and broad unmapped fallbacks, plus optional real shadow execution (`dev verify changed -Shadow`).
- Content-addressed evidence caching (`.buildlog/evidence/`) integrated into `dev verify changed`, refusing mid-execution source mutations, non-Dart/env-gated checks, and registry tampering.
- Deterministic AI context generation (`dev context <feature>`) providing verified entry points, design tokens, tests, and historical invariants for all 23 features without vector databases.
- Honest runtime classification: separating Flutter test-harness SQLite persistence (`dev runtime windows`) from real `Todorbit.exe` process launch/UI/restart (`dev runtime windows -LiveApp`), and reporting Android 16 KiB emulator checks as `BLOCKED` when hardware/artifacts are absent.
- Deterministic synthetic SQLite fixtures (`empty`, `small`, `typical`, `large`, `calendar-stress`, `sync-conflict`, `migration`) generated in `.buildlog/fixtures/` using fixed seeds.
- Application laboratory (`dev screenshot <scenario>`) executing headless offscreen Flutter rendering and verifying zero RenderFlex overflows across 1080p, compact, 320dp mobile, and 150% text scaling viewports.
- Release artifact audit (`dev package`) auditing Windows 64-bit x64 PE headers, CRT DLL imports, Inno Setup script configuration, and Android 16 KiB ELF alignment tooling.
See [Developer Automation Toolkit](DEVELOPER_AUTOMATION_TOOLKIT.md) and [Audit](DEVELOPER_TOOLKIT_AUDIT_2026_11_24.md).

## 2026-11-18 legacy Sync settings, Android Shared Inbox & Beta 24 publication gate

Preserve captured revisions and staged Sync envelopes when retiring a portable
setting. Stop exchange at incompatible retained content and keep the stage and
causal links for reconciliation when its transmission status is uncertain.
Standard Beta 23 to Beta 24 upgrades are confirmed non-breaking because Beta 23
never contained `detailPresentation`, and Beta 24 keeps it local-only, omitting it
from initial enrollment and outgoing sync batches.
Use one Android worker for intent and Flutter inbox storage. Commit file bytes
before manifest publication and commit the manifest before deleting indexed
files.
Enforce packaging integrity: conditional publication is strictly blocked when
any mandatory packaging or CI gate fails (Windows CI unconstrained test runner failure
blocking release setup/portable compilation). Release assets must never be published
partially or without complete dual-platform packages. See [Beta 24 Verification & Publication Report](UIUX05_BETA_24_PUBLICATION.md).

## 2026-11-05: additive relationships and presentation-only grouping

Schema 27 adds optional event projects and named task checklists. Schema-26
Sync journals, queued payloads and workspace proofs remain immutable; defaults
are supplied only in semantic projections/final SQL writes. Both encryption
modes share this path. All connected clients must update before receiving new
schema-27 batches. Compatible Before Restore history stays read-only.
Equivalent concurrent soft deletions may coalesce only when all other user
values agree; retain every causal head and tombstone. Delete/edit is still a
reviewed whole-record decision. No metadata compaction is inferred from age.

Task recurrence families/subtasks group only in presentation, by stable IDs.
Filters use AND across dimensions and OR within task statuses. Draft resources
and named checklists commit with a new task transaction; cancellation leaves
original files untouched. Existing saved-record resource/composition actions
remain immediate and disclose this. Navigation visibility and motion remain
device preferences with explicit shareable transfer. Android widget dates use
bounded cached snapshots and per-widget selection, without new polling.
See [implementation, limits and evidence](REFINEMENT_2026_11.md).

## 2026-11-04: isolated sync replacement generations

Start New Sync uses random workspace IDs and immutable append-only generation
heads. No Drive multi-file atomicity/CAS is assumed. Forks block exchange and
cleanup; a confirmed replacement can supersede all tips. Verify an independent
local backup and complete readable seed before activation/deletion. Keep old
local journals/conflicts and protected credentials, plus cloud non-content heads.
Legacy writers remain isolated; permanent erasure outside Todorbit is not promised.
See [implementation and evidence](SYNC_START_NEW.md).

- **Authenticated sync versus upload receipts (2026-11-03):** treat Drive's
  mutable `verified` app property as a sender-side readback acknowledgement,
  not a substitute for authenticated content. A lost completed-upload reply can
  leave that PATCH absent indefinitely. Receiving still validates identity,
  length/digest, AES-GCM, authenticated batch/device, schema and causal structure;
  only retained authenticated receipts permit cache hits. Outgoing acknowledgement
  still requires verified readback. No format/schema/key migration or cloud
  deletion is introduced. Classify ordinary socket/HTTP-client failures as offline
  so valid reviewed decisions remain durable without weakening stale/security
  barriers. See [verification and published-beta impact](SMART_SYNC_VERIFICATION.md).

- **Smart Sync refinement (2026-11-03):** keep schema 26, protocol 1, the existing
  encrypted operation journal, provider adapter and snapshot backup formats.
  Manual sign-in continues through setup/exchange. A second device supplies its
  recovery code once; Google login cannot recover an end-to-end key. Authorized
  devices retain it in OS secure storage. Lost-key recovery authenticates the
  existing proof without changing the SQL device identity. Offline conflict
  choices remain durable descendants of the reviewed heads; fresh competing
  history remains a genuine new conflict. Automatic checks show a badge instead
  of navigating into dialogs. Startup/resume/active polling and committed-change
  debounce share the existing fenced engine; metadata-only file notifications
  do not trigger network work. No new cloud service or format migration.
  [Audit, implementation and verification](SMART_SYNC_REDESIGN.md).

- **Authorized sync and restore isolation (2026-10-31; continued 2026-11-01):**
  the owner authorized implementing encrypted incremental Drive sync using the
  existing account/project, independent from encrypted backups. Use immutable
  causal revisions and explicit conflict choices; timestamps never choose a
  meaningful winner. A verified recovery snapshot precedes activation, and
  portable SQL mutations commit their journal entry in the same transaction.
  Delivery receipts, OS/device paths, credentials and permissions remain local.
  Full restore retains both recovery queues and quarantines the replaced
  profile until safe reconciliation. Schema 26 now integrates foreground controls
  and bounded platform scheduling, portable preferences, timer ownership and
  authenticated restore intent; release verification is still pending. Current real-Drive testing
  authorization is mocked transport only.
  [Implementation and gates](DRIVE_SYNC_RECOVERY_CHECKPOINT.md).

- **Resumable updates and ABI delivery (2026-10-31):** share a private persisted
  HTTP Range downloader across Windows/Android; Pause retains bytes, Discard
  removes partial state, and full length/hash/native verification remains
  mandatory. Android background execution is best effort with user-controlled
  resume after force-stop; no foreground service or DownloadManager cancellation
  workaround. Offer signed ARM64/x64 packages with a universal fallback and one
  common monotonic version code. Keep full-package delivery; defer delta patches.
  [Implementation, measurements and signing recovery](UPDATE_DOWNLOAD_RECOVERY.md).

- **Android widget actions and support (2026-10-30):** keep native widgets as
  bounded read-only projections. Complete/reopen through an authenticated,
  revision-checked Flutter application action, rather than adding a second
  native completion engine. Serialize native rendering off the main thread.
  GitHub builds retain the optional official support destination; Play/unknown
  builds expose non-payment feedback until contribution eligibility is reviewed.
  [Implementation and acceptance](ANDROID_UI_REDESIGN.md).

- **Manual cloud transfer safeguards (2026-10-30):** use logical database and
  portable-settings fingerprints to identify local edits, retain versioned
  encrypted snapshots and warn on changed/unknown local state. Refuse stale
  reviewed restores through startup, including a locked final SQLite check;
  retain Before Restore. This adds no synchronization, schema migration or
  remote overwrite policy. See [Drive recovery](ANDROID_GOOGLE_DRIVE.md).

- **Android distribution updates (2026-10-29):** GitHub and Play are separate
  native flavors with the same established package ID. GitHub verifies APK
  integrity and the installed signer before user-approved system installation;
  Play excludes installer permission/provider/dependency and opens the official
  store flow. Android metadata/version codes are independently discoverable in
  the shared release repository. Production signing remains owner controlled;
  the new CI prepares unpublished candidates and never publishes. Drive uses the
  existing project/codec; actual cross-client discovery remains an authorized
  acceptance gate. [Updates](ANDROID_UPDATES.md), [signing](ANDROID_RELEASE.md),
  [Drive configuration](ANDROID_GOOGLE_DRIVE.md).

- **Android in the same product (2026-10-28):** the explicit mobile expansion
  supersedes the earlier scaffold-only scope. Share schema 22, repository,
  controller, domain rules, verified snapshots and palette tokens. Keep touch UI
  and mobile navigation independent of Windows geometry/sidebar/widget settings.
  Android native widgets consume read-only projections; bounded Dart background
  jobs own repository access and never approve schema upgrades or restores.
  Use inexact Android alarms without a permanent service or exact-alarm grant.
  Optional Android Drive authorization uses Google Identity, with no Desktop
  secret or loopback flow. Public signing/OAuth/device acceptance remain explicit
  gates, and snapshot restore remains separate from synchronization.
  [Architecture/parity](ANDROID.md), [setup](ANDROID_SETUP.md),
  [future sync proposal](FUTURE_CROSS_DEVICE_SYNC.md).

- **Widget settings and task notifications (2026-10-28):** keep format-1 widget
  fields additive, with per-kind presets and bounded settings history. Portable
  settings include appearance/order/split/presets, excluding enabled state,
  geometry, lock and startup. Local SQLite snapshots carry a validated envelope
  that is applied and removed from the live schema during restore. Schema 22
  stores explicit Off/custom/session task notification data and a unique claim
  ledger; reuse the companion timer/privacy rules. A planned day is never a
  notification time. Reminders belong to individual recurring task occurrences.
  Typed activation reuses single-instance readiness, stable IDs and nominal
  event dates; defer requests during active editors/modals rather than replacing
  unsaved state. [Implementation/acceptance](WIDGET_SETTINGS_UPGRADE.md).


- **Unified calendar, geometry and optional support (2026-10-27):** supersede
  the two presentation modes with one native grid/agenda. Ignore legacy mode
  keys without resetting other settings. Bound date-cell height independently
  of the agenda; use actual physical screen bounds for companion-only edge
  snapping. Persist exact physical dimensions only for the saved DPI, retaining
  logical fallback across displays. Keep support optional and its PayPal identity
  constant in source; discovery is a local receipt, excluded from settings
  transfers. Preserve the established offline/profile/IPC boundaries. See
  [implementation and verification](WIDGET_REFINEMENTS_SUPPORT.md).

- **Widget live editing and responsive calendar (2026-10-26):** keep the two
  Explorer HWNDs and one companion. Add an optional version-1
  `calendarPresentation` field (`compactAgenda` default, `fullMonth` opt-in),
  leaving old preferences/geometry intact. Both modes use the same repository
  projection, week-start preference, selection and native agenda detail dialog.
  Send ordered draft/baseline messages directly through the existing scoped
  pipe from a bounded Windows method channel; never launch a process or write
  settings for slider updates. An eight-second renewable lease restores saved
  settings after app loss. Apply advances the baseline without closing; Cancel
  ends the lease. Three-way property reconciliation keeps independent menu
  changes and lets newer same-property saved edits win. Shared Apply confirms,
  copies compatible appearance only and rolls back the first save on a second
  failure; it is not a crash-atomic transaction across two JSON files.
  Replace opaque label backplates with optional glyph shadows, preserving
  every configured surface opacity. Settings groups and helper text now use
  shared themed components across the editor and application settings.

- **Independent widgets in one companion (2026-10-26):** keep the established
  Explorer host, one profile-scoped process/IPC channel and one startup entry.
  Tasks and Calendar own separate HWNDs, visibility, geometry and versioned
  configurations. Reuse the native repository and reminder date matcher for the
  calendar projection; do not add a second calendar database or bulk-generate
  events. Keep new per-widget configuration device-local without changing the
  cloud payload/encryption or shareable-settings format. Existing shared theme
  colors remain portable. Apply to All copies only title/Open visibility,
  typography/readability and shell/header/content surfaces; it preserves each
  enabled state, geometry, layout lock, navigation, input, agenda and indicators.
  Stage edits until Apply, confirm shared overwrite, and restore the first
  configuration if saving the second fails. Transparent layers retain opaque
  content; optional tight text backplates protect contrast against wallpaper.

## Owner-approved experimental pre-release (2026-10-26)

- Publish v1.0.13 as a GitHub pre-release using the exact enabled packages
  accepted at **8d667df**. Merge the source fixes plus updated documentation;
  retain the disabled/empty source default and never substitute CI artifacts.
- Reuse completed engineering evidence. Add only exact artifact/version/config
  checks, public download/checksum verification, real updater discovery from
  1.0.12 and Pages content/link verification. Do not touch the personal install.
- Label Google Drive experimental in release/website text. Specific Google
  non-sensitive-scope verification guidance does not establish a blanket
  branding-only distribution block. Full public policy/domain compliance
  remains unresolved; this is no Google approval or stable-readiness claim.
  Leave Cloud/client/project, scopes, profile paths and installer identity alone.
- Preserve skipped fresh-user/VM and unobserved registered/manual GUI/trust
  checks. See [publication record](TODORBIT_1_0_13_PUBLICATION.md).

## Atomic initialization and conservative version-0 recovery (2026-10-26)

- Commit creation/upgrade DDL and the schema version in the same SQLite
  transaction; Drift's later identical version write is harmless. Keep schema
  v21 and existing upgrade approval/verified snapshot requirements.
- Recover legacy autocommitted version-0 initialization in place only when
  every user table is empty and the completed schema exactly matches a fresh
  current schema. Roll back populated/incompatible files; never drop, replace,
  reset or delete a user's database to make startup succeed.
- Exclude only SQLite's literal reserved `sqlite_` prefix with GLOB during
  recovery validation. LIKE's underscore wildcard would hide user tables such
  as `sqlitecustom`; empty and populated lookalike names have regression tests.
- Open initialization inside startup's failure boundary before controller/native
  use. Keep controller-load failures in that boundary as well. Preserve old
  interrupted fixtures and test disposable copies, plus actual WAL process
  termination during creation/upgrade/version recording.
- Strict clean-user acceptance requires a real Windows identity. Prepare an
  allowlisted Sandbox payload/guarded runner when this non-elevated host has no
  enabled VM facility. Do not claim VM/GUI acceptance from scripts or APPDATA
  redirection. Google policy review remains separate from engineering results.
- The owner subsequently explicitly skips clean Windows-user/VM testing for
  this release. Do not require Sandbox enablement or launch. Preserve this as
  known unverified coverage and finish local isolated/API/helper/CI checks.
  Registered installer execution and physical GUI/trust checks stay unverified;
  they are not silently marked passed or used to request the same owner action.

## Owner-authorized private production-client test (2026-10-26)

- When supported app-control inventory and the Computer Use native pipe are
  unavailable, use an ignored Windows service-test entry point against the
  production classes and only authorized disposable profiles. Preserve the
  original Release package and validate its actual startup restore separately.
  Label owner-observed consent, direct real-Google service results, packaged
  startup evidence and unobserved GUI actions separately. No token/code/phrase
  diagnostics or cross-profile session copying are used.

- Test the existing project/client with only non-sensitive drive.appdata while
  branding remains unverified. External/In production is owner-reported, not
  independently observed. Brand verification and actual technical authorization
  are distinct; neither the docs nor mocked login establish a real user grant.
- Temporarily enable the existing three-field build configuration for local
  private packaging, then restore the tracked disabled/empty file byte-for-byte.
  Keep enabled configuration/artifacts/profiles ignored and local. Do not
  publish v1.0.13, merge into main, edit the website or change Google settings.
- Use disposable APPDATA/LOCALAPPDATA roots with startup disabled; keep the
  registered installer and personal data untouched. Require owner completion of
  normal Google consent with an account outside the old test-user list. Stop
  on Google blocks/security interstitials; no restriction bypass is permitted.
- A successful account test would establish only that observed account/flow.
  Scope user-cap claims to observed evidence and keep public release gated on
  real packaged recovery, policy/branding review and remaining manual checks.

## Approved website deployment, separate from app release (2026-10-26)

- Publish only the prepared static website and Pages workflow on `main`,
  leaving the v1.0.13 candidate on its feature branch. Retain manually approved
  deployment from `main`; push/PR validation never publishes. Deploy only
  `website/dist/`, with no credentials or application bundle.
- Pin downloads to actual public v1.0.12 assets until another release is
  published. Keep public Google Drive access labeled unavailable.
- Treat Search Console URL-prefix site verification separately from OAuth
  domain acceptance. Google's specific current domain-verification guidance
  requires DNS-level Domain verification; default Pages does not provide
  control of the required DNS TXT record. Do not advertise `2hik4.github.io` as
  verified or accepted by Google. No Google settings or new domain are changed
  by website publication. Deployment evidence is in `website/README.md`.

## Website preparation without deployment (2026-10-26)

- Use a dependency-free static GitHub Pages site in `website/dist`, reusing
  Todorbit's established palette, orbit mark and real public v1.0.12 screenshot.
  Link only actual published downloads and explicitly mark Google Drive as
  not generally available. No analytics, external fonts, scripts or accounts.
- Source preparation and push/PR validation do not authorize deployment.
  Pages requires a separate manual dispatch after the owner's explicit
  approval of content and target domain. Google production changes and app
  publication also require the approval requested by the owner in this session.
- GitHub hosting verification and Google OAuth domain/brand verification are
  separate. Default shared Pages-domain acceptance is unverified; an owned
  domain can use free Pages hosting. Do not purchase domains, alter DNS, add
  fake ownership tokens or treat a successful site deployment as Google approval.

## Public Desktop OAuth distribution gate (2026-10-26)

- Supersedes the 2026-10-25 device-import-only distribution choice below.
  Desktop OAuth clients are public clients; compile the required client ID
  and client-secret parameter as reviewed public application configuration,
  retain PKCE/state and protected user tokens, and never treat that parameter
  as a security boundary. No user tokens, passphrases, private keys or complete
  downloaded credentials JSON may enter source or packages.
- `config/google-drive.json` stays disabled/empty until production project
  access is confirmed. Release removes developer JSON-import controls; debug
  retains them for authorized testing. The Release wrapper and both package
  gates bind the reviewed config to runner/AOT hashes. This consistency
  receipt is not a signature or proof of production approval.
- Keep the candidate on its feature branch until Cloud Console evidence and
  clean installer/portable login plus recovery pass. Prepared privacy and
  exact owner actions are in `GOOGLE_DRIVE_RELEASE_READINESS.md`. No claim of
  Google approval or ordinary-user availability follows from old test-user
  acceptance. Strict clean testing requires a disposable Windows user/VM,
  because redirecting APPDATA does not isolate Windows Credential Manager.

## Opt-in encrypted Google Drive snapshots (2026-10-25)

- Move backup access into Settings > Backups & Cloud, reuse the local BackupDialog and BackupService, and keep automatic local backups independent of network state. Cloud is an explicit user action, not record synchronization.
- Separate a provider interface, Google desktop OAuth/secure token store, Drive operations, portable authenticated encryption, and orchestration. Request only `drive.appdata`; use PKCE and system-browser loopback on Windows. Public OAuth client IDs are build defines; credentials and grants require owner setup. Future Android needs its own native authorization implementation in the same Google project.
- Package the verified SQLite snapshot plus existing allowlisted settings, encrypt with a user-held passphrase, and verify uploaded bytes by remote readback before success. Never overwrite or automatically prune cloud snapshots. Do not bundle arbitrary task-resource files; retain their references and disclose the portability limit. Bound package sizes explicitly rather than reading unbounded remote content.
- Keep full restore on the reviewed next-launch pipeline with the native companion closed and a verified Before Restore database snapshot. Stage portable settings in the restore marker/receipt and apply them only after database open/migration. Save target personalization separately before scheduling; mark success only after actual opening and settings application. Settings-only restore uses existing category selection and hotkey merge without replacing the database.
- Real Google sign-in/upload/download/restore passed on isolated Windows profiles with owner configuration and account consent. The tested Desktop client required `client_secret` despite Google's optional-field documentation: accept a matching Desktop JSON import into per-profile platform-secure storage, never compile or back up that configuration, and retain PKCE. Mock failure cases and physical/Android acceptance remain separate evidence. Setup and acceptance instructions are in GOOGLE_DRIVE_BACKUP.md.

## Update handoff gate (2026-10-24)

- Hold a named Windows mutex from helper preflight through the helper's restart check. A normal Todorbit launch exits promptly when the mutex exists, releasing its executable file; the helper restart uses `--update-restart` to enter first. Continue to reject a same-path app that was already running before handoff and report its PID. The v1.0.9 installed binary cannot honor this new gate, so a failed update from that version may still require a manual installer run.

## Anchored selection and widget startup (2026-10-24)

- Use one `AnchoredSelectField` for form and compact selection controls. Flutter's stock dropdown route aligns the selected menu item with its field, which made the menu appear over the trigger. The shared MenuAnchor implementation opens below when space allows, constrains the menu to the viewport, and provides scrolling and a selected-item mark. Keep contextual PopupMenuButtons for actions.
- Keep the native widget's per-user Run registration. Use a value keyed by the existing profile channel suffix, default new widget settings to sign-in launch, and synchronize the entry from the Release app after its profile opens. Preserve explicit false; repair the executable path on a later launch after updates. Keep debug GUI runs from changing startup registration.
- Use the .NET SHA-256 API in the PowerShell update helper so preflight does not depend on `Get-FileHash` availability in the runner's PowerShell environment.

## Update helper handoff and release notes (2026-10-24)

- Start Windows PowerShell as a normal child process and require an explicit ready file before closing Todorbit. The helper continues after its parent exits; the former Dart detached mode returned a PID but failed before executing the script on this Windows setup. Clear stale handoff and result files before each attempt, and keep the app open when startup or preflight fails.
- Validate the registered AppId and exact target before handoff. After setup, compare the installed executable product version with the selected release before claiming success. On failure, write a per-update receipt and reopen the available app if no instance is running. Keep the existing Inno identity, profile paths, and migration gate.
- Render GitHub release notes as Markdown in a bounded, collapsed Details section below the primary update action. Use the Markdown parser's first paragraph for a short syntax-free summary above the action. Block embedded images and open only HTTPS links through the existing Windows shell channel.

## Settings transfer and reviewed restore (2026-10-24)

- Keep shareable settings separate from SQLite backup. The versioned JSON transfer allowlists appearance, hotkeys, calendar display, sidebar order, and task display; it never reads the PIN policy, update staging, widget paths, or task/event database. Import validates the file and lets the user select categories. Hotkey presets may be merged under distinct names; other selected categories replace their values.
- Keep database restore staged for the next launch so Drift and the native widget have closed their connections. Apply the verified snapshot before checking the restored schema for migration approval. Create a verified Before Restore backup, then record completion only after the restored database opens successfully. Older snapshots still require the existing explicit upgrade gate and Before Upgrade backup.
- Use shared Material segmented controls for calendar and color selection. Suppress the selected icon where it changed the control height. Reserve space for the calendar period label so Day, Week, and Month do not move neighboring controls.

## In-app Windows updates (2026-10-23)

- Check only published `2HIK4/Todorbit` GitHub Releases with strict semantic-version ordering. Require the exact Windows x64 asset and GitHub asset SHA-256 digest; unsigned packages require explicit install confirmation.
- Keep update preferences in a separate versioned JSON file under the active profile. Background checks never download or install.
- Run a bundled helper after the main process closes. Installed copies use the stable Inno AppId; portable copies stage a complete ZIP beside the current folder and swap into the same path, retaining a binary rollback folder. The updater never modifies profile data. The existing verified SQLite backup and migration gate remains separate from binary rollback.
- After the app's widget exit command, wait for the widget process at this exact bundle path to close before replacement. Treat an immediate portable restart exit as a failed update and restore the old binary folder. Keep the rollback folder after a successful start for manual validation; three seconds of process liveness is only a startup smoke check.

## Calendar and navigation audit (2026-10-23)

- Keep sidebar order, the last selected Calendar mode, and first weekday in the per-profile appearance settings file, separate from validated theme customization JSON. Missing settings retain the existing sidebar order and Week default; the first weekday defaults to Sunday.
- Schema 21 adds a nullable category event color, event details JSON, and a reusable custom detail-type catalog. Event colors remain nullable to mean inherited category/app color. Events have no project relationship, so project color inheritance is deferred rather than inventing one. The old `location` column stays for native compatibility; migration copies its values to a Location detail.
- Keep event detail labels and values on each event, so removing a custom type from the catalog never erases existing event data. Recurrence templates and occurrence overrides retain their own detail snapshots.
- Use anchored popup menus in the Event editor for Category and Color because the former dropdown overlay could obscure its trigger after scrolling. Keep contextual menus contextual; use a centered modal for Calendar day details.

## v1.0.5 public pre-release (2026-10-21)

- Publish the verified Feedback Round 4 and 5 work as v1.0.5 Windows x64 pre-release, with unsigned packages and explicit limits for Windows 10, native Explorer widget input/painting, DPI/Win+D, and installer lifecycle checks. Keep v1.0.3 and all legacy data and installer identities unchanged.
- Set Flutter to `1.0.5+6` and the standalone native widget project to `1.0.5`; the packaged Windows build continues to pass Flutter's version into the widget publish step.

## Feedback round 5 (2026-10-21)

- Keep spell checking local to Windows through the existing spelling channel. A debounced text controller paints red wavy spans in editable fields without rewriting input; the old review button is removed. The installed `en-US` dictionary determines suggestions and coverage.
- Store the checklist/subtask text mode in the existing per-profile appearance JSON, with full text or two-line compact text and an explicit expand control. No SQLite schema change is needed.
- Keep the Flutter task editor shared between creation and editing. Use one major divider before composition and one before optional planning; keep row groups free of separator lines. The native Win32 editor retains native controls while matching the same section order and palette.

## Primary UI/UX skill (2026-11-02)

- Install the user-provided `ultimate-ui-ux` package unchanged under
  `.agents/skills/ultimate-ui-ux/` as the mandatory primary skill for all UI work.
  Root instructions own activation; [Codex workflow](CODEX_WORKFLOW.md#ui-quality-workflow)
  owns proportional application and Todorbit's platform/design constraints.
- Remove the redundant tracked project-local `todorbit-ui-review` skill after
  preserving its unique guidance in that workflow. Retain `todorbit-regression`,
  the Dart/Flutter plugin and all global skills. This supersedes the UI skill
  routing in the 2026-10-21 Codex environment decision below; historical audit
  records still describe the skills actually used at the time.
- Keep the generic package self-contained; no application changes, global
  configuration edits, new runtime dependencies or release work. Installation
  evidence and discovery limits: [integration receipt](UI_SKILL_INTEGRATION.md).

## Codex environment (2026-10-21)

- Use the official Dart/Flutter Codex plugin for its skills and MCP server; avoid duplicate standalone Dart/Flutter skill installs. Keep general UI guidance global and Todorbit constraints in project instructions and docs. The repo-local `todorbit-ui-review` and `todorbit-regression` skills now cover the repeatable, project-specific UI and verification workflows without loading their full instructions for unrelated work.
- Default new Codex work to low reasoning and raise effort by task complexity. Keep tests targeted during edits, with broad verification at integration or release milestones. Microsoft Fluent is the Windows design reference; Apple Design remains available for independent review.

## Feedback round 4, part 2 (2026-10-20)

- Keep the native widget Explorer-hosted. Style its existing Windows
  `ContextMenuStrip` through a palette renderer; retain native menu focus,
  screen-edge handling, and dismissal rather than adding a layered popup.
- Put the widget's layout lock, startup, and opacity controls in the grouped
  Flutter Settings page through existing profile-aware widget commands. When
  the widget is closed, those commands update its settings without launching
  a new desktop widget. The historical registry value name remains stable.
- Keep the current per-profile database and appearance/settings formats. The
  local 1.0.4 candidate changes Flutter/native binary versions only and does
  not alter the public 1.0.3 assets or stable installer AppId.

- **Feedback round 4, part 1 (2026-10-20):** keep the Explorer-hosted layered
  widget. Paint at the current HWND screen rectangle during drag/resize and
  persist geometry only when capture ends. Coordinate the main Windows app
  before Flutter and SQLite startup with a profile-scoped named mutex and
  `WM_COPYDATA`; queue navigation until the Flutter workspace is ready. Keep
  portable profiles separate by data root and extraction directory.
- Store task display/default, spelling-review, and shortcut preferences as
  typed values in the existing per-profile appearance settings file. No SQLite
  schema migration is needed. Draft checklists and one-level subtasks are
  committed through one repository transaction when the parent task is saved.
- Flutter's default spell-check service is unavailable on Windows. Provide an
  explicit review action backed by the local Windows `ISpellChecker` COM API,
  currently using `en-US`; suggestions change text only after selection. Do
  not imply inline underlines. Receive Explorer `CF_HDROP` through the Windows
  runner and let the user choose a managed copy or a machine-local link. The
  desktop_drop plugin was evaluated but its generated symlinks could not be
  built in this Windows environment without changing system settings.

- **Public branch and existing tag (2026-10-20):** prepare `main` as a linear
  descendant of the reviewed development branch, preserving `master`, the
  development branch, and all history. Keep `v1.0.3` and its uploaded assets
  unchanged. The tag snapshot contains an incorrect README screenshot even
  though the application source and binary digests match; do not silently
  retag or replace packages to repair documentation.


- **Public name and license (2026-10-20):** the creator selected Todorbit and
  explicitly approved the proposed MIT text with copyright to Hussam Alkhatib.
  Preserve the orbit artwork, stable installer AppId, legacy TodoPilot and Life
  Manager profile paths, and native IPC identity. The name choice is not formal
  trademark clearance, and installed rebrand acceptance remains open.
- **Release package integrity:** derive the native widget's published version
  from Flutter's build version, and reject a bundled widget whose file version
  disagrees with `pubspec.yaml`. Bundle the applicable .NET runtime and
  SQLitePCLRaw license and third-party notices alongside Flutter's NOTICES.Z.

- **Feedback round 3:** keep nullable task planned/deadline dates in the
  existing schema; an undated task belongs in Anytime and remains visible in
  All Tasks. Persist Saved View sorting as an optional filter JSON value, so
  old views retain their current order without a migration. Use compile-time
  Material icon constants and verify the Release font cmap against the full
  registry. Keep calendar navigation in place for a day preview and reserve
  Day View for its explicit action. Apply Apple Design guidance on hierarchy,
  forms, popovers, typography, icons, and accessibility through Flutter while
  retaining Windows caption and context-menu behavior.

- **Feedback round 2 UI hierarchy:** preserve the existing Windows frame and
  indigo/lavender identity. Set shared Material typography, field focus,
  button, card, and dialog rules in the app theme. Keep task title, notes, and
  planned dates visible; make status/priority and effort protection discoverable
  expandable groups. Preserve the fixed Save action and allow extra scroll
  beyond lower controls. Do not change persistence or the native widget for a
  visual-only revision. Use actual event/session counts on Today and separate
  them from date-only tasks.
- **Event reminders (schema v20):** use the existing native tray companion
  for offline delivery. Project recurring event dates and exception payloads
  in the companion, then claim `(event, nominal date, start instant)` in SQLite
  before showing a balloon. Check only a five-minute recent window to avoid
  stale backlogs after sleep or a long shutdown. The companion must be running
  and Windows must permit tray notifications; the UI disables this control
  when the packaged companion is absent.
- **Progressive recurring plans (schema v19):** keep ordered study activities
  separate from static checklists and project sequences. A plan belongs to the
  recurrence family; each materialized occurrence stores a text snapshot and
  calculated step index. The default advances on scheduled dates. A skipped or
  unfinished occurrence can explicitly carry its activity forward; the user
  can manually assign a different step. Future untouched assignments are
  recalculated after plan or rule edits, while past, completed, and manual
  assignments retain their snapshots. Finishing the plan leaves later tasks
  without a study activity unless the user chooses repeat or adds steps.
- **Windows v1.0 privacy:** keep the optional lock outside SQLite as UI privacy,
  with a PBKDF2-HMAC-SHA256 PIN verifier in per-user settings and a short-lived
  process-bound session shared with the native companion. The companion
  independently blocks task reads/writes and paints no task data when the
  session is absent, expired, or unreadable. Wrong-attempt delays persist across
  launches. This does not encrypt user data; Windows Hello is deferred rather
  than represented as working.
- **Migration consent:** inspect `PRAGMA user_version` read-only before the
  startup backup and database open. Require an explicit in-app approval for
  older schemas, then retain the existing verified Before upgrade backup and
  migration path. Development and automated QA continue to use disposable
  databases only.
- **Windows installation:** use a per-user Inno Setup 7 project with the whole
  Flutter Release directory, including the self-contained native widget.
  Application files live separately from `%APPDATA%` data; normal uninstall
  retains personal data. Inno Setup 7.1.0 compiles the existing project;
  installed upgrade/uninstall acceptance remains open because no installer
  installation is authorized on the normal Windows profile.

- **Windows-first offline Flutter:** reuse the working scaffold and leave Android as a future target.
- **Drift + SQLite:** use a background database isolate, explicit schema migrations, and a per-user support directory. The current `sqlite3` package bundles native SQLite; the end-of-life `sqlite3_flutter_libs` package is not used.
- **Riverpod:** keep shared UI state in one controller for the first milestone; split by feature as complexity grows.
- **Dates:** local date-only strings for planned days/deadlines; UTC instants for modification and completion. This avoids inventing times for date-only tasks.
- **Honest scope:** unavailable future views are documented rather than represented by fake screens or data.
- **Windows data path:** use the per-user `APPDATA` directory directly. This removes the path-provider plugin and its Windows symlink build requirement; Android data path will be revisited when Android development begins.
- **Widget feasibility:** the separate `--widget` process uses documented `SetParent(GetDesktopWindow())`, but native traces and user testing show that this does not meet keyboard activation or `Win + D` requirements. The resulting `WS_CHILD` window belongs under the system desktop HWND, not an independently activatable Life Manager top-level window or Explorer's shell layer. Keep this as a failed prototype, not a completed widget. An Explorer `WorkerW`/`Progman` attachment could be evaluated only as an explicitly accepted, undocumented compatibility dependency with real Windows-version and Explorer-restart testing; do not silently substitute a floating or topmost window.
- **Native widget candidate:** keep the Flutter production prototype intact and evaluate a separate .NET companion. Parent only its display surface to Explorer's existing `SHELLDLL_DefView`; use a normal modal top-level quick-add window for keyboard input. This deliberately accepts an undocumented Explorer hierarchy dependency but avoids undocumented shell messages, focus loops, hooks, injection, and always-on-top behavior. The companion may access schema-v3 task rows through a guarded native repository, but it must not migrate or create the production database. Do not integrate it as production until the user manually verifies visibility, `Win + D`, layering, repeated input, and multi-monitor behavior.
- **Native rendering:** do not use a WinForms `Form` as the persistent shell child. Diagnostics show that the reparented Form processes `WM_PAINT` while its pixels remain black until capture, and a Form created with a foreign parent is subsequently moved into a hidden WinForms parking window. Use one directly created, owner-drawn native HWND with bounded invalidation after state changes; keep WinForms only for the activated Quick Add dialog. Retain the old Form host solely behind an explicit legacy diagnostic switch.
- **Native widget integration gate:** package the owner-drawn candidate as a self-contained sibling executable and expose it from the normal Flutter workspace, but label it as a candidate and preserve Flutter `--widget` as a development fallback until continuous visibility, `Win + D`, normal-window coverage, and Quick Add input are manually accepted. Do not merge this experimental branch before that gate passes.
- **Native widget promotion:** manual acceptance passed on 2026-10-17. The packaged owner-drawn companion is the supported widget, the Flutter workspace no longer labels it as a candidate, and `life_manager.exe --widget` delegates to `life_manager_widget.exe` before Flutter starts. Preserve the failed Flutter desktop-child only behind `--legacy-flutter-widget` for explicit diagnostics; never select it from normal UI or startup registration.
- **Widget lifecycle and synchronization:** the companion, not the main app, owns the widget process and tray icon. Use a named mutex plus a local named pipe for commands, and filesystem notifications with a short debounce for cross-process SQLite refresh. Closing Flutter must not close the companion. Explorer recovery may recreate only the Life Manager child HWND with bounded retries; it must never stop, restart, reposition, or inject into Explorer.
- **Windows reminders:** keep notification preferences in SQLite with opt-in defaults and local minute-of-day. The existing native tray companion checks due tasks and daily summary counts, including when Flutter is closed. It claims a unique type/day delivery row before showing one combined balloon to avoid repeats across restarts. A one-hour same-day window prevents stale backlogs; task dates remain date-only. The tray process must be running, and no sign-in registration is changed automatically.
- **Widget preferences and sign-in:** store geometry, monitor, and task view outside the task database in `%APPDATA%\Life Manager\widget-settings.json`. The optional per-user Run entry is changed only by an explicit tray-menu action and is disabled by default; development and automated tests must not enable it.
- **Shared appearance preference:** System/Light/Dark is authoritative in `%APPDATA%\Life Manager\appearance-settings.json`, watched by Flutter and the native companion without polling. Migrate the legacy widget theme once; keep geometry, selected task view, and sign-in choice in widget settings. A future widget-only override can be added explicitly without reintroducing two contradictory defaults.
- **Native widget editing surfaces:** preserve the owner-drawn Explorer child. Quick Add uses a temporary borderless activatable top-level surface aligned over the painted field; task editing uses a compact activatable dialog with optimistic concurrency. Do not add persistent child controls, keyboard hooks, focus timers, or synthetic input to the shell child.
- **Native widget views and geometry:** Today, Inbox, All Tasks, and Upcoming use the same schema-v3 semantics as Flutter. Dragging the empty header moves the child; custom hit testing supports all edges/corners, persisted logical bounds, per-monitor DPI scaling, and working-area clamping.
- **Fixed events:** store UTC instants, display in local time, and use interval overlap for multi-day calendar placement. Actual task deadlines remain independent date-only values.
- **Windows frame theme:** send the resolved Flutter surface and foreground
  colors to the runner and apply DWM caption attributes. Keep the standard
  non-client frame and system window buttons; the runner falls back to the
  Windows preference before Flutter's first frame.
- **Recurring events (schema v16):** extend the existing fixed-event records
  instead of adding a second calendar system. Keep UTC start/end instants and
  date-only local recurrence rules; project only the requested calendar window.
  Persist per-date cancellation or full override under the original nominal
  local date. Split a series into linked generations for future edits, moving
  future overrides transactionally while retaining earlier event details.
  The Calendar filter is a separate per-user preference and never mutates
  tasks, planned sessions, or event rows.
- **Task composition (schemas v17-v18):** built-in icon keys are SQLite data,
  not image files. Recurring task series may supply a default icon to generated
  occurrences, while an individual task can override it. Keep checklist items
  separate from task status and true child tasks. A one-level parent link lets
  children retain independent task metadata; hiding a parent hides its children
  in active Flutter and native views without deleting their records.
- **Work sessions:** store planned UTC intervals and a manual outcome independently of tasks. A transition to “In progress” records an actual start; elapsed upcoming sessions remain upcoming until confirmed.
- **Scheduling engine:** compute immutable previews from local availability windows against UTC event/session intervals. Keep application of changes disabled until availability settings, transactional history, and conflict review are wired together.
- **Smart Reschedule persistence:** schema v4 stores availability separately from
  focused operation/change history. Apply is one optimistic transaction checking
  both `updated_at` and reviewed scheduling values. Restore and undo append new
  operations and protect later manual schedules by comparing historical
  after-values; they never roll back completion, actual work, or unrelated fields.
- **No invented availability:** a migrated or new profile starts with no working
  windows. Repack is unavailable until the user configures weekly hours or date
  exceptions. Buffer defaults to zero and the minimum generated session is 15
  minutes.
- **Scheduling boundaries:** date-only task movement stays date-only; work
  sessions stay UTC intervals with local-time proposal generation. Dependencies,
  recurrence, and persistent sequences remain explicit future models. Current
  Push/Pull and Reorder operate only on the reviewed selection.
- **Native widget schema v4:** keep its repository narrow and non-migrating, but
  accept v4 and record a manual scheduling-history row transactionally when its
  task editor changes a planned date. Window hosting and lifecycle are unchanged.
- **Task relationships (schema v5):** named sequences and prerequisite edges are
  distinct tables. A task belongs to at most one sequence; moving it between
  categories or projects leaves sequence membership intact. Sequence membership
  edits replace the ordered list in one transaction with an optimistic sequence
  timestamp check. Prerequisite edits replace one task's edges transactionally
  and use a recursive query to reject cycles, including cross-project cycles.
  Completion does not follow prerequisite or sequence edges automatically.
  Smart Reschedule warns about unfinished prerequisites planned on or after the
  dependent's proposed day, using the prerequisite's proposed day when both
  move in one operation; a warning must be reviewed to apply that conflict.
  Prerequisite edits compare the loaded task revision, and manual Flutter date
  edits require an explicit override for each current prerequisite conflict.
  The native widget accepts schema v4 and v5 because its task columns are
  unchanged, but remains non-migrating. Its compact editor also asks for an
  explicit override when a schema-v5 planned date conflicts with prerequisites.
- **Quick Search:** use the already loaded workspace records for an immediate
  desktop search over tasks, notes, categories, and projects. It navigates to
  live records and does not persist stale result lists. Keep advanced filters,
  tags, and saved-view persistence for a later milestone.
- **Recurrence foundation (schema v6):** store a series rule and template apart
  from per-occurrence task rows. Persist an occurrence UUID, ordinal, and
  nominal local date so edits, reschedules, skips, and deleted-task tombstones
  cannot cause regeneration. Generate only a bounded date window when the task
  list or calendar needs it. Use UTC civil-date arithmetic for fixed rules and
  clamp missing month/year anniversary days to the last valid day. Store UTC
  completion instants; completion-based rules calculate the next local date
  from actual completion, then create at most one successor transactionally.
  The native widget accepts v6 and uses the same successor transaction.
  Editing a task occurrence leaves the series template unchanged. Defer
  future/all-series edits until the operation can preserve completed work,
  sessions, and dependencies and can ask about date collisions explicitly.
- **Completion-based skip:** skipping does not count as actual completion and
  therefore does not calculate the next day. The user can resume the series on
  a chosen planned day; that inserts one successor transactionally while the
  skipped occurrence stays in history.
- **Recurring series edits (schema v7):** link immutable rule generations with
  a family ID and active date boundaries. This and Future begins at the
  selected nominal occurrence; Entire Series begins at the earliest open
  materialized occurrence. Preserve completed, edited, rescheduled, skipped,
  and linked task rows. Remove only untouched generated rows that no longer
  fit. Reuse a compatible task/occurrence ID only by an explicit Combine
  choice. Keep Both creates two independent task rows; Skip New records a
  tombstone in the new generation. Compare series, occurrence, task, and link
  snapshots before transactional Apply and log the chosen actions. A new
  This and Future rule must anchor on or after the selected date so a count
  does not consume past occurrences.
- **Recurring Smart Reschedule collisions:** task moves remain occurrence
  specific. When a proposed planned day matches another task in the same
  family, require Keep Both or Skip Moved. Skip marks an unstarted, unlinked
  moved occurrence as skipped; linked or started work cannot be skipped here.
  Combining distinct tasks in scheduling has no safe semantics, so it is
  explicitly unavailable. Recompute the collision set at Apply and record
  each resolution under the scheduling operation.
- **Habits (schema v8):** store habits separately from task recurrence.
  Yes/No, minimum-target, and maximum-limit outcomes are date-only values.
  A missing log is unknown until its scheduled day passes; it never becomes a
  task. Rest days remove dates from progress denominators without fabricating
  successes. Retain entry logs when a rule changes, reject stale corrections,
  audit log changes, and keep archive reversible. The native widget continues
  task-only access and accepts the additive schema.
- **Goals (schema v9):** keep manual adjustments in an immutable signed ledger
  and derive linked contributions from current completed tasks and binary
  habit logs. Direct task links take precedence over project links so each
  task contributes once per goal. Milestones are thresholds and deliberate
  completion markers, not additive progress sources. Goal completion is an
  explicit choice independent of its numeric total; archive retains that
  state. Restrict habit links to Yes/No habits so later numeric target edits
  cannot silently reinterpret historical contributions.
- **Actual work (schema v10):** store timer intervals and manual logs apart
  from planned work sessions, which retain their own outcomes. One timer may
  be active at a time. Running timers checkpoint once a minute while the app
  is alive; a gap over two minutes requires an explicit keep-or-stop decision
  before further timer actions. Stopping at the checkpoint preserves only
  confirmed elapsed time. Manual log edits and clears retain an audit record;
  interval totals merge overlaps to prevent inflated actual time. The native
  widget only validates schema compatibility.
- **Templates (schema v11):** store versioned JSON recipes separate from live
  task/project rows. Capture the current recurrence definition for routine
  templates, not materialized occurrence history. Apply creates fresh UUIDs,
  resets task status, shifts date offsets from a user-selected anchor, and
  remaps only internal project prerequisites in one transaction. Surface
  omitted sessions and external dependencies to the user. A project with
  recurring tasks must save those as separate routine templates so its
  recurrence links are not silently lost. Compare the template revision at
  Apply and delete.
- **Saved views (schema v12):** store named, versioned filter definitions
  independently of tasks. Search reads the controller's current persisted task
  snapshot and matches relative dates when viewed, so a Today filter rolls
  forward. An empty status selection means any status. Keep Quick Search for
  category/project navigation; advanced search is task-focused. Compare the
  view revision for edits/deletion, and keep views with deleted category or
  project IDs visible as empty until the user edits them.
- **Automatic backups:** snapshot SQLite through `VACUUM INTO` instead of
  copying a live database/WAL pair. Verify source and snapshot integrity and
  create a snapshot before any migration. Refuse startup if that safety step
  fails. Keep 14 managed daily backups while retaining manual and pre-upgrade
  copies. A snapshot can be created while SQLite is open.
- **Reviewed restoration:** queue only managed, verified backup files and
  record their SHA-256 digest. On the next launch, close the native companion,
  create a Before restore rollback snapshot, then use SQLite's
  [online backup API](https://www.sqlite.org/backup.html) to replace the
  database with an exclusive destination connection. Verify integrity/schema
  before opening Drift. Keep the pending request on any failure, so the user
  can retry or cancel. Older snapshots migrate forward after replacement.
- **Portable database transfer:** use the same SQLite `VACUUM INTO` snapshot
  path for export and for staging an imported file. Validate the staged copy's
  integrity, compatible schema, expected Life Manager tables, and foreign
  keys before publishing it in managed backups. Export checks the same table
  and relationship constraints before publishing a portable file. The native
  Windows file dialog selects paths without changing the active database.
  Import then uses the
  existing reviewed next-launch restore and Before restore rollback mechanism;
  cancelling review leaves the staged snapshot available as a manual backup.
- **Task resources (schema v15):** keep managed attachment bytes inside SQLite
  with their task row, UUID, original filename, length, and SHA-256 digest.
  Limit each copied file to 16 MB and reject changes detected during reading.
  This keeps the existing versioned SQLite snapshot format complete for managed
  data; no separate archive extraction or second restore commit is needed.
  Verify attachment hashes and filenames before exporting, scheduling, or
  applying a restore. Store external file/folder paths and URLs as references
  only; never copy or delete external files. Each recurring occurrence owns its
  own resources. Archive/Trash retain rows, and permanent task purge cascades
  them. Task templates omit resources rather than copying outside references
  or potentially large bytes into every new task.
- **Recoverable Archive and Trash (schema v13):** archive task rows without
  changing completion or work history. A recurring occurrence can be archived
  or trashed independently; a whole family action marks every series version
  and stops materializing future occurrences until restored. Trash uses UTC
  deletion timestamps on tasks, projects, categories, fixed events, work
  sessions, and recurrence series. Deleting a parent hides its descendants
  without rewriting their own lifecycle markers, so restoring the parent
  reveals independently active children and keeps separately trashed children
  hidden. Restore checks parent availability in a transaction. Deleted names
  stay reserved until permanent deletion. The 30 day retention period is a
  default review window; startup never purges records automatically. Explicit
  permanent deletion is blocked by linked work, goals, dependencies, sessions,
  scheduling history, and other related records. An unlinked recurring task
  may be purged while retaining its occurrence slot; a series may be purged
  only after all occurrence tasks are resolved, with occurrence and series
  tombstones recorded for future synchronization. Active Flutter and native
  views exclude hidden items, while the data and history remain stored.
- **Statistics and reports:** calculate read-only, local-day reports from the
  persisted task, work, habit, and goal snapshots. Completed task counts use
  UTC completion instants converted to local days; planned counts use the
  independent date-only planned field. Archived tasks remain in history, while
  Trash and descendants of trashed parents or series are excluded. Work
  intervals are clipped to each local day and merged so overlaps count once;
  a timer awaiting recovery review ends at its last confirmed checkpoint.
  Habit rates use scheduled days and stored outcomes, including rest days.
  Goal counts are labeled as current state because historical goal snapshots
  are not stored. Reports never infer completion from missed plans.
- **TodoPilot public identity and upgrade compatibility (2026-10-19):** use
  TodoPilot for the visible name, executables, widget, tray, shortcuts, and
  installer, while preserving the existing `%APPDATA%\Life Manager` profile,
  SQLite filename, IPC identity, startup registration key, installer AppId, and
  installation directory. A rename must not create an empty second profile or
  strand an installed version. Production data is not migrated in development.
- **Orbit app icon (2026-10-19):** follow the user's white orbit-on-black
  screenshot. The shape matches Lucide's `orbit` pictogram, so retain its arc,
  center ring, and two satellites. Keep the scalable SVG, generate 16–256 px
  PNG-backed ICO sizes, and reproduce the source's ISC notice in
  `THIRD_PARTY_NOTICES.md` and both packages. Keep lavender as the default UI
  theme independently of the black app icon.
- **Theme picker and shared appearance (2026-10-19):** use the maintained
  `flex_color_picker` wheel and saturation/value square, plus TodoPilot's
  synchronized HEX field, live preview, and explicit picker confirmation.
  Save versioned, validated light/dark palettes and layout preferences to the
  existing appearance settings file. The native widget watches that file and
  uses its colors and opacity while the main app is closed. Theme imports are
  declarative JSON only; official Contributors remain a separate registry.
- **Widget opacity and geometry (2026-10-19):** retain Explorer child hosting
  and use per-pixel alpha for a configurable background while drawing content
  opaque. Minimum logical size is 260x230; the current monitor working area
  limits the maximum. Keep right-click actions and the layout lock in native
  settings. Actual alpha, hit testing, DPI, and Win+D behavior require target
  Windows GUI acceptance.
- **Layered child compatibility (2026-10-19):** declare Windows 8/8.1/10
  compatibility in the native companion manifest. Without it, Windows rejected
  `WS_EX_LAYERED` child-window creation in an isolated GUI launch even though
  the native self-test passed. Convert the desired screen position to Explorer
  parent-client coordinates for `UpdateLayeredWindow`; otherwise a two-monitor
  setup shifted the widget by one virtual-screen origin. A subsequent isolated
  launch created the Explorer child with `WS_EX_LAYERED` at the intended
  `(1520,24)` screen position. Pixel appearance and hit testing still need
  direct visual inspection.
- **TodoPilot 1.0.1 profile isolation (2026-10-19):** supersedes the earlier
  automatic legacy-profile selection. A fresh installer uses
  `%APPDATA%\TodoPilot`; each portable extraction selects a separate
  location-keyed subfolder there. The older `%APPDATA%\Life Manager` profile
  remains untouched and is offered through the reviewed import flow. Only an
  installer upgrade with the existing TodoPilot AppId, matching registration,
  installation directory, and no new database creates `legacy-profile.json`.
  The main app and native widget honor the same marker. Widget mutex and pipe
  names are scoped to the selected profile so simultaneous portable copies do
  not control each other. Uninstall leaves profile directories intact.
- **Windows icon surfaces (2026-10-19):** keep `IDI_APP_ICON` first and its ICO
  unchanged for executable, File Explorer, shortcuts, and installer. Add a
  transparent black-edged white orbit as `IDI_WINDOW_ICON` and assign both
  `ICON_SMALL` and `ICON_BIG` to the window, refreshing at DPI changes. Taskbar
  and pinned-shortcut choices vary by Windows shell state and need visual
  acceptance; the title bar was verified in an isolated Release UI.
- **In-app brand mark and 1.0.2 packaging (2026-10-19):** generate a 128 px
  transparent Flutter PNG from the outlined window-icon geometry and reference
  it through one `BrandMark` widget. Keep the black-tile executable and installer
  icon. Packaging rejects leftover `life_manager` executables; the installer
  version comes from `pubspec.yaml`. Disposable portable staging uses the OS
  temporary directory, and `release/` holds only the current candidate and its
  notices. The proposed license and public-name clearance remain creator
  decisions; no publication follows from building a candidate.

### Signed public approval and separate Todorbit Dev

Use an expiring Ed25519 manifest to approve releases independently of GitHub
prerelease flags. Keep Dev keys, app identities and profiles separate and use
the owner-controlled local feed for acceptance. Keep Inno, portable swap and
Android's native installer for full-package delivery. A future delta framework
must independently verify migration and recovery.
See [Software updates](SOFTWARE_UPDATES.md).
