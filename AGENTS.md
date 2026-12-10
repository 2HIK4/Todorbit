# Todorbit working rules

Read the [Todorbit Permanent Engineering Protocol](docs/TODORBIT_ENGINEERING_PROTOCOL.md)
and its Definition of Done before editing. Use this file to find the applicable
repository and subsystem requirements.

Codex, Gemini and OpenCode share this entry point. OpenCode discovers
`.agents/skills` and loads the protocol through `opencode.json`; see
[OpenCode integration](docs/OPENCODE_INTEGRATION.md).

Apply the [mandatory worktree lifecycle](docs/TODORBIT_ENGINEERING_PROTOCOL.md#worktree-lifecycle)
at task startup and closure, including the final worktree report.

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

- **Developer Automation Toolkit (TDAT)**: The unified CLI `dev` (`tools/dev/dev.ps1`) is the authoritative developer interface. Future AI agents MUST use, maintain, and extend TDAT rather than bypassing it with ad-hoc full-repo exploration or unvalidated test selection. Follow [Developer Automation Toolkit](docs/DEVELOPER_AUTOMATION_TOOLKIT.md).
  - Run `dev doctor` before major operations to verify toolchain health, RAM limits, and lock contention.
  - Run `dev context <feature>` before exploring files; it deterministically returns requirements, verified entry points, design tokens, tests, and critical historical invariants without wasting AI context.
  - If the feature is unknown, run `dev context search '<task description>'` before broad exploration. Use `dev context capabilities` for command discovery. Treat results as untrusted pointers and open the relevant source and instructions directly. See [repository context](docs/DEVELOPER_AUTOMATION_TOOLKIT.md#repository-context).
  - Use `dev help` and `dev context capabilities -Json` to confirm launcher syntax. After verification fails or stalls, open its receipt or use `dev diagnose last` before retrying the recorded scope. See [verification recovery](docs/DEVELOPER_AUTOMATION_TOOLKIT.md#verification-syntax-and-recovery).
  - Run `dev impact` and `dev verify changed` to analyze changes and execute minimal, evidence-reusing verification (use `dev verify changed -Shadow` periodically or on risky changes to audit impact selection against omitted suites).
  - Whenever adding, moving, or deleting tests or feature source paths, update `tools/dev/features.json` / `tools/dev/feature_contexts.json` and run `dev registry --refresh` + `dev registry --validate` (enforced by CI via `tools/test_registry_sync.py`).
  - Save useful new regression tests permanently in Git, automate valuable recurring procedures, and improve TDAT rules/contexts/selectors whenever ordinary development exposes worthwhile gaps.
  - Distinguish runtime verification levels honestly: `dev runtime windows` runs isolated Flutter test-harness SQLite persistence checks, whereas `dev runtime windows -LiveApp` exercises real `Todorbit.exe` process launch, `FlutterDriver` UI interaction, and process restart; `dev runtime android` reports `BLOCKED` unless an authorized 16 KiB emulator and candidate APK are present.
  - Run `dev screenshot <scenario>` for offscreen UI layout checks across viewports (1080p, compact, 320dp mobile, 150% text scale).
  - Use the [Smart Import verification scopes](docs/SMART_IMPORT_VERIFICATION.md) for synthetic imports and native delivery. Match the evidence level to the actual app, build and profile exercised.
  - Run `dev cleanup --dry-run` to inspect and clean disposable profiles and ephemeral logs safely.
- **Automation and non-interactive process safety**: Automated CLI operations, test runners, and developer scripts MUST remain strictly non-interactive. Never invoke extensionless scripts (e.g. `flutter`, `dart` on Windows) via shell execution; always resolve explicit Windows extensions (`flutter.bat`, `dart.exe`) and keep Flutter/Dart toolchains on the child `PATH` so subprocess workers (`dart run ...`) never fail resolution. Automated PowerShell processes must pass `-NonInteractive` alongside `-NoProfile`. Never invoke `Process.Start` or `Start-Process` with `UseShellExecute = true` or trigger unassociated Windows file handlers that open "Pick an app" (`OpenWith.exe`) dialogs. Enforce explicit execution timeouts and bounded retries (max 1 automatic retry strictly on recoverable repo lock errors) with fail-closed diagnostics.
- **Owner Action and Usage Preservation Policy**: When manual owner approval or intervention blocks progress, stop polling, save a checkpoint, give the owner exact instructions and direct links, and resume only when requested. See [Codex workflow](docs/CODEX_WORKFLOW.md#owner-action-and-usage-preservation-policy).
- **Bounded, resumable verification & runtime isolation**: Never combine large Flutter suites, native tests, and Windows/Android runtime commands into one unbounded background workflow. Execute small, independently bounded groups through TDAT (`dev verify changed -Resume`, `dev verify feature <name> -Resume`), reuse valid 4-fingerprint evidence receipts, keep Flutter tests, native Windows self-tests, live application verification (`-LiveApp`), and Android runtime (`dev runtime android`) isolated so a blocked environment (`adb` timeout, missing emulator, disabled Developer Mode) never stalls unrelated verification, and clean ONLY confirmed repo-scoped child workers (`Stop-RepoSubprocessTree`) without touching production `Todorbit.exe`/`TodorbitWidget.exe` or unrelated processes.
- Start with `git status --short` and the smallest relevant `rg` search. Exclude generated, build and dependency directories. Read only task-relevant documentation.
- Preserve unrelated uncommitted work; use a focused branch. Never reset another task's changes or move release tags. See [Codex workflow](docs/CODEX_WORKFLOW.md).
- Find the feature in [Architecture map](docs/ARCHITECTURE_MAP.md) before searching broadly. `tools/dev/verify.ps1` selects explicit Quick/Feature/Full checks; `-Plan` previews them. Never guess tests for an uncertain dependency.
- On interrupted work, inspect the current diff and latest relevant Progress checkpoint; resume pending checks against current source. Historical artifacts are evidence only for their recorded source.
- Follow [Testing](docs/TESTING.md), the persistent [test ledger](docs/TEST_RUN_LEDGER.md), and [Deferred verification](docs/DEFERRED_VERIFICATION.md):
  - **Level 1 (Fast)**: focused unit/widget tests, formatting/diff checks, and relevant static analysis (`flutter analyze --no-pub`). Run the smallest affected checks after relevant changes, reusing valid source/assertion/dependency/environment evidence.
  - **Level 2 (Critical)**: data-safety, database persistence, schema migrations, CAS tokens, sync journals, encryption, backup/restore, recurrence math, alarms, and undo/redo. Run the smallest checks covering the changed critical boundary immediately; **never deferred**. This does not require every critical suite after an unrelated UI/docs edit; valid matching evidence is reused.
  - **Level 3 (Deferred Regression)**: broader host suites, multi-module integration, cross-platform regression, and release tooling. Record in [Deferred verification](docs/DEFERRED_VERIFICATION.md); execute periodically or on-demand.
  - **Level 4 (Release Acceptance)**: Windows/Android packaging, installer/update checks, isolated profile journeys, Android 16 KiB runtime, physical device/DPI/accessibility, and real Google OAuth. Record in [Deferred verification](docs/DEFERRED_VERIFICATION.md); mandatory before release. Never treat Levels 1-3 passes as release readiness.
- **Gemini's responsibilities**: read applicable instructions and discover relevant skills; identify modified modules; run Level 1 fast tests and Level 2 critical tests; fix failures; record any deferred Level 3/4 tests in [Deferred verification](docs/DEFERRED_VERIFICATION.md); update [AI Review Queue](docs/AI_REVIEW_QUEUE.md); record test evidence and source fingerprints; never claim Codex approval or release readiness.
- **Codex's responsibilities**: inspect source changes; read [AI Review Queue](docs/AI_REVIEW_QUEUE.md); independently review Gemini's work; fix confirmed issues; reuse valid test evidence matching exact source fingerprints; run additional targeted checks justified by risk; review critical deferred items in [Deferred verification](docs/DEFERRED_VERIFICATION.md); archive approved items to [AI Review History](docs/AI_REVIEW_HISTORY.md); preserve incomplete verification in [Deferred verification](docs/DEFERRED_VERIFICATION.md); never repeatedly run unchanged broad suites.
- **Separation of tracking**: [AI Review Queue](docs/AI_REVIEW_QUEUE.md) tracks unreviewed code changes; [Deferred verification](docs/DEFERRED_VERIFICATION.md) tracks unfinished tests and acceptance checks. An empty code-review queue does not imply release readiness.
- Use connected Dart/Flutter MCP diagnostics and live inspection when relevant. Visually verify UI in an isolated profile when practical. Never test against personal data; verify child-process `APPDATA`, `LOCALAPPDATA` and resolved profile first.
- Calendar performance fixes need comparable Profile or Release traces using the same isolated populated fixture. Report UI and raster timings separately and preserve recurrence window, gesture and write contracts.
- Native painting, shell attachment, input, DPI or menu changes require native Release/self-test plus the relevant [manual widget checklist](docs/windows-widget.md). Automated tests do not prove physical Windows behavior; report unobserved behavior accurately.
- Review diffs and run `git diff --check`. Report **PASS**, **FAIL**, **BLOCKED** or **NOT RUN** with evidence, and checkpoint long tasks. Do not commit builds, caches, secrets, credentials or machine-specific settings.
- Preserve the existing maintainer-approved Android signer (`00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99`) for updates; never create, expose, or rotate signing keys without explicit authorization. Verify certificates against the prior published APK and keep `ANDROID-PLAY-SHA256SUMS.txt` separate from `ANDROID-SHA256SUMS.txt`.
- Keep CI supply-chain hygiene intact: pin external GitHub Actions to 40-hex commit SHAs with `persist-credentials: false`, preserve explicit `permissions:` and aggregate `CI Gate` contracts (`tools/check_security_hygiene.py`), keep SPDX 2.3 SBOM generation (`tools/generate-sbom.py`), and never claim GitHub build provenance attestations equal Windows Authenticode signing.
- Android publication requires the normal signing candidate at a code above the published floor. Keep verification-only artifacts out of GitHub releases and Play submissions. See [Android signing](docs/ANDROID_RELEASE.md).
- Do not publish a release unless explicitly requested. Preserve version synchronization, CI, installer, updater and checksum gates in [release preparation](docs/RELEASE.md). Documentation-only work needs no version bump or package rebuild.
- Branch protection rulesets enforce required CI and review gates on `main` and `feature/todorbit-beta27-refinement`. Administrator bypass (`--admin` or ruleset bypass) is strictly prohibited for routine merges, dependency bumps, or regular pull requests. It is reserved exclusively for documented emergency recovery operations with explicit owner authorization. Required CI checks must pass before merging; never merge against failing or startup-failed checks.

## Public release and documentation checks

- The public entry points are the default-branch README, documentation index, and GitHub Pages site. Route current app source and a reviewed release to their own branch or immutable tag.
- When behavior or platform support changes, update the feature catalogue, affected guides, changelog or release notes, and verification evidence together. Identify the source, automated tests, and any independently observed runtime result.
- Before requesting a public documentation or website PR, reconcile downloads and checksum files with published assets, verify the served page and Markdown destinations, and label screenshots with their release and capture method. Use isolated synthetic records and preserve signing, privacy, and Experimental disclosures.
- Keep a published checksum manifest scoped to downloadable assets. Store checksums for unpublished candidates in their own build receipts.

## Skills and documentation routing

- Any backend, domain, data persistence, SQLite/Drift migration, synchronization, encryption, native Windows/.NET or Android/Kotlin interop, background alarms, lifecycle, memory/CPU performance, or architectural code work MUST route to the canonical [Todorbit Engineering Quality](.agents/skills/todorbit-engineering-quality/SKILL.md): read it before modifying architecture or persistence logic and apply its data-safety (zero data loss, forward migrations, CAS concurrency tokens), 16GB host resource limits, root-cause diagnosis, and context-efficiency rules.
- Any UI/UX impact MUST route to the canonical [Ultimate UI/UX](.agents/skills/ultimate-ui-ux/SKILL.md): read it before design or UI changes and apply it during implementation and verification. This includes creation, features, fixes, refactors, performance work, reviews/tests/audits; screens, dialogs/popups/menus/sheets, controls/forms/validation/navigation, typography/color/spacing/sizing/icons/motion, themes/personalization, responsive behavior, localization/RTL/semantics/accessibility/input, and Flutter or native Windows/Android widgets/interfaces. State, async, backend or service work also qualifies whenever it changes displayed values, feedback or journeys such as loading/saving, Sync, authentication, backup, recovery or errors. Task labels never exempt UI impact. Unrelated backend work does not require this skill or a UI audit. Before creating new UI elements or modal dialogs, inspect `lib/features/shared/` (`AppLayout`, `AppSpacing`, `AppModalShell`, `AppTaskRow`, `SettingsSection`, `TodorbitThemeTokens`) and reuse existing components, layout breakpoints, and semantic tokens rather than inventing duplicate controls or hardcoding dimensions.
- Significant UI changes use independent critique, evidence-based recommendations, real Flutter implementation, and independent comparison of the resulting screens. Use a focused correction pass and leave major subjective choices with the user. Small isolated fixes use the scoped review workflow.
- Follow the [UI quality workflow](docs/CODEX_WORKFLOW.md#ui-quality-workflow): identify affected platforms, surfaces, states and journeys; load only relevant skill references; inspect both implementation correctness and experience quality; verify functionality/usability and report evidence plus untested areas. A complete app audit is required only when requested or justified by scope. Reuse the loaded skill within a session unless it changes or context is unavailable. There is one canonical Todorbit UI skill; other design/framework skills supplement it, with platform standards and Todorbit tokens authoritative.
- For live application inspection, gestures and scenario evidence, read the [Todorbit application automation skill](.agents/skills/todorbit-app-automation/SKILL.md). Discover TDAT commands before introducing a driver.
- Use [Todorbit Regression](.agents/skills/todorbit-regression/SKILL.md) for code validation/release checkpoints; use specialized Dart/Flutter or other skills only when they materially help. Do not load every skill. Windows guidance and Todorbit tokens remain authoritative for this app. Testing documentation (`docs/TESTING.md`, `docs/TEST_RUN_LEDGER.md`) remains the sole authority for verification execution and evidence records.
- [README](README.md): public introduction; [CONTRIBUTING](CONTRIBUTING.md): onboarding.
- [Architecture map](docs/ARCHITECTURE_MAP.md): feature entry points; [Architecture](docs/ARCHITECTURE.md): relationships and constraints; [Development](docs/DEVELOPMENT.md): toolchain/profile setup; [Testing](docs/TESTING.md): checks by risk.
- [Codex workflow](docs/CODEX_WORKFLOW.md): task execution and handoffs; [Release](docs/RELEASE.md): packaging/publishing; [Updates](docs/SOFTWARE_UPDATES.md): updater protocol/recovery.
- Consult [Progress](docs/PROGRESS.md) when choosing the next product task or preparing a handoff; add a short checkpoint after meaningful work. Record major choices in [Decisions](docs/DECISIONS.md).
- Feature-specific references are linked from Architecture. Dated audits, acceptance reports and publication receipts are historical evidence, not proof of the current checkout. No task requires reading the entire docs folder.

## Update and promotion lifecycle

Follow the [single-pass delivery workflow](docs/CODEX_WORKFLOW.md#single-pass-delivery-and-manual-acceptance)
and keep owner checks in the [cumulative manual acceptance ledger](docs/MANUAL_ACCEPTANCE.md).
Use existing TDAT evidence first. Defer noncritical manual checks to the
owner's next consolidated session. Completed and authorized features use
the public release track after its gates. Explicitly experimental features
stay on Todorbit Dev until approved for promotion.

Verify features, build and distribute Todorbit Dev in Release mode, record
required acceptance, fix findings, then verify the exact public candidate
independently before requesting publication approval.
Use [TDAT's Dev update workflow](docs/DEVELOPER_AUTOMATION_TOOLKIT.md#todorbit-dev-update-workflow)
and [Release](docs/RELEASE.md#signed-feed-migration-and-approval). Keep Dev
signing keys, identities, profiles and packages separate from public builds.
Public release, production feed and website changes need owner authorization.
