# Todorbit working rules

Follow the [Permanent Engineering Protocol](docs/TODORBIT_ENGINEERING_PROTOCOL.md)
and its Definition of Done. It applies to Codex, Gemini, OpenCode, Antigravity
Claude and GitHub Copilot. See [OpenCode integration](docs/OPENCODE_INTEGRATION.md) for discovery.

**Build → Test → Owner confirmation → Release.** Implement and verify the
request autonomously. Give the owner a usable way to try the change when
acceptance is needed. Integrate into Experimental when authorized and use the
[release workflow](docs/RELEASE.md) only after explicit publication authorization.
An internal or documentation change can finish at its requested integration.

## Scope and safety

- Todorbit is a local-first Flutter productivity app targeting Windows 10/11 and Android. Windows 11 remains the primary desktop test platform. Preserve the Windows release while developing Android; see [Android acceptance and parity](docs/ANDROID.md). Keep the iOS scaffold outside this task.
- Google Drive snapshot backup/restore and incremental synchronization are approved product directions. Preserve both and keep their UX distinct; follow [Sync safety and current behavior](docs/GOOGLE_DRIVE_SYNC.md). Standard Sync and optional private encryption must retain their actual recovery requirements. Do not add unrelated cloud services, accounts, telemetry, destructive migrations or unreviewed cloud/key/ownership architecture changes.
- Preserve tasks, events, preferences, backups and widget configurations. Never reset/delete data as an error fallback. Use compatible forward migrations and transactions for multi-record edits.
- Keep planned dates, deadlines, sessions, actual work and fixed events separate. Never auto-complete or silently reschedule tasks.
- Public brand is Todorbit. Preserve `%APPDATA%\TodoPilot`, legacy `%APPDATA%\Life Manager` compatibility, native IPC names and installer AppId until a reviewed migration exists.

## Implementation

- UI belongs in `lib/features/`, domain logic in `lib/domain/`, SQLite access in `lib/data/`. Flutter database writes go through `LifeRepository` and its part files; use stable UUIDs and UTC modification timestamps.
- `AppController` coordinates shared state; profile JSON stores own device/preferences data. The native companion has a deliberately narrow database writer and never migrates schemas. See [architecture](docs/ARCHITECTURE.md).
- Follow existing Dart/Flutter conventions. Reuse nearby components, domain calculations, services and theme tokens; prefer small changes over parallel implementations.
- Follow the [Todorbit design system](docs/UI_DESIGN_SYSTEM.md) and Microsoft Fluent guidance. Identify the user journey and existing tokens, controls, and Windows/Android entry points before changing presentation. Keep visible controls functional and check keyboard access, larger text, both themes, and real Flutter rendering where practical.
- Use the [Batch 1 presentation rules](docs/UI_DESIGN_SYSTEM.md#batch-1-presentation-rules) when changing task dates, editor layout, or task action labels. Follow the [task-list presentation rules](docs/UI_DESIGN_SYSTEM.md#batch-2-task-list-presentation) for list states, grouping, and control clearance.
- Calendar changes must cover the affected Windows interactive view and Android touch agenda separately. Preserve the time-grid geometry and interaction controller contract when changing Calendar visuals. Exercise a draft through the Windows editor breakpoint and check Android keyboard clearance when editing shared EventEditor layout.
- Theme JSON is validated data only. Keep light/dark and native widget tokens synchronized; imported metadata never changes the official contributor registry.
- Show current sync state, last successful sync, and pending work independently. Verify reported conflicts against the repository review projection. Check palette changes with the native widget renderers in disposable profiles.
- Keep Focus ticks local to the timer widgets. When changing Habits or Goals, verify the selected check-in date, typed draft and named progress remain readable at Android 320 dp and 150% text. Keep temporary keyboard insets clear of save and cancel actions.
- Keep Windows runner, native widget and packaged behavior compatible. `experiments/widget-shell-probe/` is production companion source despite its name.

## Efficient workflow and verification

- Start with Git status and a narrow search. Preserve unrelated work and use a
  [separate checkout](docs/TODORBIT_ENGINEERING_PROTOCOL.md#worktree-lifecycle)
  when the baseline or concurrent work requires it.
- Choose the smallest meaningful checks using [Testing](docs/TESTING.md).
  Run affected critical checks before completion and use required PR CI.
  Keep release acceptance on the release track. Review the diff and run
  `git diff --check`.
- Use [TDAT](docs/DEVELOPER_AUTOMATION_TOOLKIT.md) where it saves work. In PowerShell invoke `.\tools\dev\dev.ps1` explicitly; bare `dev` is not a PowerShell command.
  - Discover with `context search '<task>'` or `context capabilities -Json` before broad exploration.
  - Preview with `verify changed -Plan` (or the focused mode), then execute; add `-Json` for one compact summary with receipt/log and failure recovery pointers.
  - Diagnose failures with `diagnose last -Json`; checkpoint long or interrupted work with `task` or Progress.
  - Pass multiple paths as PowerShell arrays through this launcher (`-ChangedPaths a,b`); do not invoke `verify.ps1 -File` with comma lists.
  - Build edits files; Plan is read-only. Keep execution single-agent by default, load relevant skills on demand, and match reasoning effort to task risk.
- For public release work, use the [live release reconciliation](docs/DEVELOPER_AUTOMATION_TOOLKIT.md#live-release-reconciliation) commands and preserve the explicit release ID across handoffs. `dev verify changed` includes impact analysis and evidence reuse. A known focused check can run directly. Use context, doctor, shadow, runtime, screenshot and cleanup commands when they address a concrete need. Update and validate the registry when test or registered source paths change.
- Keep automation non-interactive and bounded. On Windows resolve explicit
  `flutter.bat` and `dart.exe` and keep their toolchain on child PATH. Start
  PowerShell workers with `-NoProfile -NonInteractive`, avoid shell association
  launches, and diagnose failures before a scoped retry. Allow at most one
  automatic retry for recoverable repository locks. Run heavy test/build
  processes serially and isolate Flutter, native and device checks.
- Use synthetic data and verified disposable profiles for tests that write.
  Confirm child `APPDATA`, `LOCALAPPDATA` and the resolved profile before runtime
  testing. Stop only confirmed task-owned workers. Report the checks actually
  performed, including meaningful gaps and any owner action.
- Calendar performance claims require comparable isolated Profile or Release
  traces with separate UI and raster timings. Native painting, shell attachment,
  input, DPI or menu changes require native Release/self-test and the applicable
  [manual checks](docs/windows-widget.md).
- Preserve Android signer
  `00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`.
  Preserve CI SHA pins, explicit permissions, `persist-credentials: false`,
  aggregate `CI Gate`, and SPDX 2.3 SBOM generation. Build provenance and
  Windows Authenticode are distinct claims.
- Use protected PRs with passing required checks. Administrator bypass is
  reserved for documented emergencies with explicit owner authorization.
  Preserve signing material, release tags, and distinct Dev and production
  profiles, feeds and artifacts.

## Public release and documentation checks

- The public entry points are the default-branch README, documentation index, and GitHub Pages site. Route current app source and a reviewed release to their own branch or immutable tag.
- When behavior or platform support changes, update the feature catalogue, affected guides, changelog or release notes, and verification evidence together. Identify the source, automated tests, and any independently observed runtime result.
- Before requesting a public documentation or website PR, reconcile downloads and checksum files with published assets, verify the served page and Markdown destinations, and label screenshots with their release and capture method. Use isolated synthetic records and preserve signing, privacy, and Experimental disclosures.
- Keep a published checksum manifest scoped to downloadable assets. Store checksums for unpublished candidates in their own build receipts.

## Skills and documentation routing

Use the relevant guidance for the change. Routine edits can start from known
source and nearby tests. Use the [architecture map](docs/ARCHITECTURE_MAP.md)
or TDAT context when ownership is unclear.

- [Engineering quality](.agents/skills/todorbit-engineering-quality/SKILL.md)
  for changes to domain, persistence, Sync, native integration or architecture.
- [Ultimate UI/UX](.agents/skills/ultimate-ui-ux/SKILL.md) for user-facing work
  that needs design guidance; scope audits and visual critique proportionally.
- [Regression](.agents/skills/todorbit-regression/SKILL.md) for uncertain
  cross-boundary verification or release acceptance.
- [Application automation](.agents/skills/todorbit-app-automation/SKILL.md)
  when exercising live app scenarios or adding drivers.

See the [shared developer workflow](docs/CODEX_WORKFLOW.md) for owner
acceptance and release. Record durable decisions and longer interruptions
only when future work needs the context.
