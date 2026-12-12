---
name: todorbit-regression
description: Select and run risk-based Todorbit regression checks for Flutter UI, SQLite or recurrence logic, profile settings, native Windows widget IPC, updates, and installer packaging. Use when validating a code change or release checkpoint.
---

# Todorbit regression

Use `dev context search '<task description>'` when the feature key is unknown.
Follow its test pointers through the curated feature pack and TDAT impact plan
before selecting verification. See [repository context](../../../docs/DEVELOPER_AUTOMATION_TOOLKIT.md#repository-context).
Use `dev help` for syntax and `dev diagnose last` or the failed run receipt
for a scoped retry. Follow [verification recovery](../../../docs/DEVELOPER_AUTOMATION_TOOLKIT.md#verification-syntax-and-recovery).

Use TDAT first and reuse matching evidence. Carry unfinished owner checks
in the [cumulative manual acceptance ledger](../../../docs/MANUAL_ACCEPTANCE.md).
Defer noncritical manual checks to the requested owner session. Close
mandatory checks before releasing the affected artifacts.

For release to both legacy update channels, check the semantic tag,
GitHub classification and signed Android version agreement. Apply the
[Stable Smart Import promotion checks](../../../docs/DEFERRED_VERIFICATION.md#normal-release-and-smart-import-promotion)
to an enabled candidate. Keep prior verification bound to its original
hashes and get approval for the new packages.

For packaged workspace, accessibility, and pointer checks, use
[application automation](../todorbit-app-automation/SKILL.md). It binds the
artifact, scenario, native window, and resulting-state evidence to an owned
session.

For Smart Import, select a [TDAT scope](../../../docs/SMART_IMPORT_VERIFICATION.md)
according to the affected boundary. Preserve distinct host, native, package
and owner-dependent evidence and keep profile data synthetic. For responsive
inputs, assert rendered text fits and exercise the action with enlarged text
and a keyboard inset. For a guarded write, pause the last asynchronous
bookkeeping step and check every affected table after revocation.

If a packaged Flutter window exposes only its child window in UI Automation,
use TDAT's PID/HWND-scoped MSAA selector. Check schema and seeded data before
consent, then prove the backup by reopening a restored copy with the prior
binary. Capture native pointer effects in the durable draft alongside the
no-Apply check. A single-stroke drag and a rejected drop provide different
evidence from a held segmented move and active pointer cancellation.

Identify changed boundaries with `git diff` and a targeted `rg` search. Reuse nearby tests and the installed Dart/Flutter MCP analyzer, LSP, DTD, and runtime diagnostics when applicable. Run the smallest relevant test set while editing, then widen only for shared behavior or an unresolved failure. Do not claim a test covers a physical Windows interaction it did not perform.

For redesigns, apply the [design system rollout checks](../../../docs/UI_DESIGN_SYSTEM.md#rollout-and-checks). When a pane adapts to a resize, exercise a live edit draft across the breakpoint at regular and enlarged text. Verify the active field and save action remain reachable in the narrow layout. When a palette or preference changes, check applicable contrast, existing data compatibility and a save/reopen round trip.

For task lists, exercise the final row with the floating Add button and
compact toolbar. Verify the fixed editor footer leaves scrollable help and
controls reachable. Use the [task-list presentation rules](../../../docs/UI_DESIGN_SYSTEM.md#batch-2-task-list-presentation).

For a signed update, verify a persisted preference alongside task data on
the disposable emulator. A built-in palette change should cover reset,
saved explicit colors, and native fallback tokens.

For desktop Calendar performance, use the isolated Profile driver in
`docs/TESTING.md`. Reuse the populated fixture and report driver latency, UI
and raster times, sampled stacks and repeated-open heap separately. Capture
median, p95, p99, worst and missed-frame rates using the recorded refresh
budget. Keep automated layout checks alongside the independent visual review
for material polish.

For Calendar, use the `calendar-ui` selector to cover both Flutter shells.
For timeline renderer changes, exercise overlap, pointer cancellation, resize
and undo in the affected layout. Confirm a drag or resize screenshot shows a
pending proposal and cancel the gesture before checking persisted data.
Check the EventEditor draft across the desktop breakpoint and above a
simulated Android IME.

For Focus, preserve the local timer rebuild boundary and check active, paused,
break and interrupted review states through the existing entry points. Check
habit and goal editor action geometry with an Android keyboard inset. Reuse
repository and duration evidence when those owners are unchanged.

For Settings and Sync presentation, check the narrow section picker, long
account labels, last success, pending work and the conflict review entry point.
Android native widget geometry can use the 180 and 380 dp representative
matrix at 100% and 150% text. Track physical launcher and Windows shell
checks separately.

For SQLite, recurrence, and profile changes, include focused migration/round-trip or isolated in-memory/disposable-profile tests as appropriate. Preserve production data; never open or migrate the personal profile to test a change. For native IPC or widget rendering/input changes, build the native Release target, run `TodorbitWidget.exe --self-test` and `--capture-widgets`, inspect both Light and Dark (opaque and translucent) renders plus continuous pixel-scroll clipping/hit-testing, then follow the relevant manual checks in `docs/windows-widget.md` on an isolated profile. For update/installer changes, use `docs/SOFTWARE_UPDATES.md` and `docs/ACCEPTANCE.md`; verify package identity, helper failure paths, and disposable upgrade behavior before release claims (and ensure portable-update harnesses target `FLUTTER_RUNNER_WIN32_WINDOW` explicitly rather than `.NET Process.MainWindowHandle`, which can bind `UAC_InputIndicatorOverlayWnd` on Windows 11). For Windows Sandbox preparation of an enabled Smart Import release candidate, pass `-SmartImport` to `tools/prepare-windows-sandbox-acceptance.ps1` so `.todorbit` association verification and synthetic examples are staged alongside the normal candidate checksums.

At integration or release checkpoints run `.\dev verify full` (or `flutter analyze --no-pub`, relevant `flutter test` coverage, `python -m unittest discover -s tools -p test_registry_sync.py`, `python -m unittest discover -s tools -p test_workspace_paths.py`, `python tools/check_security_hygiene.py`, and `python -m unittest discover -s tools -p "test_*.py"`), native and Windows Release builds, and packaged self-test as applicable. The exact build commands and profile setup are in `docs/DEVELOPMENT.md`. Run live Windows GUI checks (`.\dev runtime windows -LiveApp`) in an isolated profile when available, and distinguish live debug GUI, Release GUI, offscreen render (`.\dev screenshot`), Flutter test-harness persistence (`.\dev runtime windows`), widget test, and manual native checks in the report. For public documentation, feature catalogue, platform matrix, screenshot, or website changes, reconcile `README.md`, `docs/FEATURES.md`, `docs/PLATFORM_SUPPORT.md`, `docs/SCREENSHOTS.md`, and `website/dist/` against verified release source and checksums, run `python tools/dev/check-docs.py`, `python -m unittest discover -s tools -p test_public_readiness_hygiene.py`, `python website/verify.py`, and `python website/verify_live.py --preview`, and keep synthetic capture provenance explicit. When adding or moving tests, refresh and validate the registry (`.\dev registry --refresh`, `.\dev registry --validate`). Keep SPDX 2.3 SBOM generation (`tools/generate-sbom.py`), `THIRD_PARTY_NOTICES.md` parity in APKs/AABs, and GitHub Actions SHA pinning intact. Record failures and unverified items explicitly; update `docs/PROGRESS.md` after meaningful work.

For Release Manager rehearsals, use TDAT planning, preflight, start, pause,
resume and report. Use the detailed audit for the hosted Stable baseline and
`dev release verify-signing <id> -Json` for the Windows and Android download
inventories from the exact candidate source. Record fixture results as
simulation, and follow the [owner-side approval procedure](../../../docs/DEVELOPER_AUTOMATION_TOOLKIT.md#owner-side-stable-promotion-approval)
for the isolated ledger and distinct SSH signature namespaces. Bind the
Windows and Android compatibility receipts to the same candidate and Stable
snapshot before preparing a promotion context.
Only the owner executor runs `tools/dev/release_promotion.py` with the dedicated
App credential. Keep ambiguous merge attempts reserved and use its read-only
GitHub reconciliation before considering any corrective operation.

For an Android signing evidence run, reuse successful jobs at the exact source
commit. Audit all downloaded APKs with `dev package Android -RequireArtifacts`,
then follow [Android release](../../../docs/ANDROID_RELEASE.md) for the published
APK signer comparison, Play bundle checks, checksums, and GitHub provenance.
Use TDAT's `android-signing` context and focused suite to check both version
modes, output routing and the cleanup step with disposable files. If owner
action blocks progress, stop polling, record the checkpoint, and give exact
instructions and links. Resume only when requested. Follow the
[Owner Action and Usage Preservation Policy](../../../docs/CODEX_WORKFLOW.md#owner-action-and-usage-preservation-policy).

## Branch protection and merge gate

- Branch protection rulesets enforce required status checks on protected branches (`main` and `feature/todorbit-beta27-refinement`).
- Never use administrator bypass (`--admin` or ruleset bypass) for routine PR merges, regular releases, or dependency updates.
- All required status checks must execute and pass in GitHub Actions before merging. If CI encounters infrastructure outages, merges must remain pending until the platform is operational.

For signed feed edits, run both updater Feature groups and signing tests in
[Testing](../../../docs/TESTING.md#signed-update-acceptance). Use `dev update
restart` and `dev update exit` with owner-controlled Dev artifacts. Record
native receipts separately from host tests and public bridge verification.

For public feed renewal, use the live signed envelope as the donor and verify
the same package digests, higher sequence, and expiration from the approved
Pages deployment. Sign in the owner's terminal. Exercise the expiry workflow
and notification routing after the first deployment. See
[public feed renewal](../../../docs/RELEASE.md#renew-the-public-feed).
