# Todorbit developer workflow

The [Permanent Engineering Protocol](TODORBIT_ENGINEERING_PROTOCOL.md) applies
to all supported agents. Start with the user's goal and the relevant source.
Use [TDAT](DEVELOPER_AUTOMATION_TOOLKIT.md) when it saves work.

## Single-pass delivery and manual acceptance

1. **Build.** Implement the request. Prepare a testable Dev build or use a
   suitable existing development entry point when the owner needs to try it.
2. **Test.** Review the diff and run focused checks. Verify changed critical
   invariants, and let required PR CI cover integration checks. Follow
   [Testing](TESTING.md) for scope and evidence reuse.
3. **Owner confirmation.** Give the owner the build or entry point and the
   behavior to try. Handle reported issues and retest the affected path.
   Keep an entry in [manual acceptance](MANUAL_ACCEPTANCE.md) when a formal
   gate needs to carry across sessions.
4. **Release.** On an explicit request to publish, run the applicable
   [release gates](RELEASE.md) on the exact candidate and complete protected
   operations with their required approvals. Experimental features stay on
   Todorbit Dev until promotion is authorized.

Authorized Experimental source integration follows its protected PR checks.
A documentation or tooling change does not need an app build or manual app
acceptance unless it affects the app or those gates.

## Owner Action and Usage Preservation Policy

When further progress depends on manual owner approval or intervention, stop
polling and suspend watchers. Save a short checkpoint with the branch, commit,
PR or run, completed checks, pending gate, and exact next action. Give the
owner the direct PR, workflow, or settings link and the exact action to take.
Resume only when the owner requests it. Check the existing run or PR once on
resumption and continue from that state.

For Android signing approval, link directly to the existing Actions run. Ask
the owner to select **Review deployments**, select **android-signing**, and
choose **Approve and deploy** after confirming the branch and source commit.

## Staged verification and AI responsibilities

Each agent owns implementation, diff review, checks and follow-through.
Use [Testing](TESTING.md#choose-checks-by-changed-boundary) for fast, critical,
integration and release verification. Use low reasoning for narrow edits and
raise it when complexity warrants it. On the 16 GB host keep heavy Flutter,
Gradle and native jobs serial and bound each suite independently.

## Agent clients

Codex and Antigravity discover the root entry. Gemini and Claude import it.
OpenCode loads the same `AGENTS.md` and protocol, discovers the canonical
skills in `.agents/skills`, and adds its approval boundaries through the project
`opencode.json`. It does not require or modify Codex/Gemini authentication or
global configuration. `python tools/dev/check-opencode.py --require-cli` verifies
the running client's loader, skill resolution and build/plan/reviewer agents;
Governance validates the same loader statically. See
[OpenCode integration](OPENCODE_INTEGRATION.md) for the loader, permission
boundaries and maintenance rules.

## Review and verification tracking

A PR with its check results or a TDAT receipt usually carries the evidence.
Use the [review queue](AI_REVIEW_QUEUE.md) and [history](AI_REVIEW_HISTORY.md)
for independent reviews that need durable tracking across sessions. Use
[Deferred verification](DEFERRED_VERIFICATION.md) for outstanding mandatory
checks that need to survive a handoff. Keep existing open entries actionable.

## Engineering quality workflow

Use [Engineering Quality](../.agents/skills/todorbit-engineering-quality/SKILL.md)
for affected domain, persistence, native or architectural boundaries. Keep
data compatibility, migrations, concurrency and isolated profiles intact.

## UI quality workflow

Use the [design system](UI_DESIGN_SYSTEM.md), shared controls and relevant
[UI skill guidance](../.agents/skills/ultimate-ui-ux/SKILL.md). Check the actual
affected Windows and Android entry points, including keyboard, text scaling,
themes or interaction when the diff affects them. A local copy or spacing fix
needs only a scoped check. For a broad redesign, compare rendered scenarios
and seek independent critique if it would catch material issues. Keep
physical OS checks for changes and release gates that depend on them.

## Focused verification examples

`.\tools\dev\dev.ps1 verify feature <name> -Plan` previews the commands
without running them. Groups are explicit in `tools/dev/features.json`, not
inferred from filenames. Add `-ChangedPaths` and `-Tests` for related boundaries
outside a group, or `-Json` for one compact machine-readable summary. Quick
requires both explicitly; Full always runs all host tests. In PowerShell use the
explicit `.\tools\dev\dev.ps1` launcher for arrays; bare `dev` is not a
PowerShell command.
Full platform acceptance adds builds/device work with `-Platform` as documented
in [Testing](TESTING.md). Default host checks do not claim device acceptance.

| Request | Read first / verification choice |
| --- | --- |
| Small UI adjustment | Feature index entry and nearest shared control; Quick with changed Dart files and the relevant layout test; inspect compact/large text. |
| New task field | Task model/repository/editor plus readers and portability; `tasks` + `database`; Verify the affected schema and readers. |
| Calendar fix | Identify Flutter versus native Calendar first; `calendar`, adding scheduling/series tests if dates or recurrence change. |
| Android notification | Dart projections and native alarm/job adapter; `notifications` then actual disposable-device delivery/permission/reboot checks. |
| Google Drive change | Transport, codec or restore boundary in the map; `drive`; authorized cross-client OAuth remains a separate acceptance gate. |
| Android update | `android-updates`; release Python gates; `-Platform Android -Device emulator-N` for native verification; actual installer approval is separate. |
| Database migration | Schema/startup gate, repository and both native readers; `database` while editing, Verify migration, affected readers and restore compatibility. |
| Windows-only change | Relevant Windows group; `-Platform Windows` for Release/packaged self-test; manual native checklist when shell/input/painting changes. |
| Cross-platform behavior | Shared domain/repository and both presentation adapters; focused groups while editing, Full plus both relevant platform gates at completion. |

Keep searches small, for example `rg -n 'scheduleRestore' lib/data/cloud lib/data/backup_service.dart`.
Ordinary `rg` honors Git ignores; do not use `--no-ignore`/`--hidden` for ordinary
exploration. Scope source analysis to `lib test integration_test test_driver`
when ignored worktrees/SDKs exist. Do not print generated `*.g.dart`, full test
progress, entire large editors or historical reports unless needed. Helper logs
and per-step timing/source receipts stay under ignored `.buildlog/verify/`.
Read a failing log before rerunning; passing unchanged gates need no repetition.

On interruption, record revision, changed boundaries, completed gate/log paths,
pending process/device identity and the next concrete check in Progress. On
resume inspect status/diff, validate that evidence matches source, and continue.
Never clean caches or rebuild unchanged native components just to establish context.

## Repository cost audit (2026-10-30)

At the recovered baseline there were 132 handwritten Dart source files (40,525
lines), 95 host-test files (17,821 lines). The largest sources were the 2,017-line
repository library, 1,868-line workspace, 1,720-line task editor and 1,130-line
controller. These sizes alone did not justify splitting stable APIs. Repository
parts already separate data features; mobile reuses domain/controller/codec logic;
native integrations already sit behind platform adapters. No dependency-injection
framework, duplicate business layer or speculative source split was added.

Concrete friction was repeated path/test discovery, missing Android rows in the
test guide, unbounded terminal test output, PowerShell 5 treating redirected build
warnings as failure, local Windows plugin symlink permissions, repeated dependency
resolution and baseline formatter debt. The feature index/catalog, bounded-log
verification helper, native exit-code handling, optional generated plugin
junctions, `-NoPub` build flag and mechanical formatting address those problems.
Android CI uses focused host checks instead of repeating Windows CI's full host
suite. The independent Windows full gate remains required by signed candidates;
Android still builds APKs and runs actual emulator integration. Remote timing is
unmeasured until the owner pushes/runs the workflows.
Root instructions remain brief; this guide owns workflow, the map owns entry
points, Architecture owns boundaries, and Testing owns verification gates.

Observed timings are recorded with source/log context in the current Android
finalization report linked from Progress. Do not infer precise token savings or
controlled speedups from differently scoped runs. No clean build/cache deletion,
SDK move or Kotlin cache relocation is needed for routine edits. Use a clean CI
build for reproducibility and keep full CI authoritative before release.

## Reusable request

```text
Change/fix: <observable behavior and affected screen/component>.
Acceptance: <expected outcomes and important edge cases>.
Constraints: <compatibility, scope, data or design limits>.
Relevant context: <file, issue or decision if known>.
Implement using AGENTS.md and task-relevant docs. Run risk-based checks,
report limits, and <commit / leave changes for review>. Do not publish.
```

## Navigation check

These are routing examples, not implementation requests:

| Future task | First references and implementation | Verification / constraint |
| --- | --- | --- |
| Calendar desktop widget resizing | Architecture native row, [widget guide](windows-widget.md); `CalendarWidgetLayout.cs`, `CalendarWidget.cs`, `WidgetSettings.cs` in `experiments/widget-shell-probe/` | Testing widgets row; native self-test and isolated manual resize/DPI; preserve saved bounds and bounded date grid/expanding agenda. Flutter Calendar is a different surface. |
| New persisted Settings option | Architecture settings row, [Customization](CUSTOMIZATION.md); relevant `lib/features/settings/` page, `AppController`, neighboring `lib/data/` store or repository | Testing settings/persistence rows; round-trip and malformed/old data, widget test; explicitly choose shareable vs device-local and preserve defaults. |
| Windows pre-release publication | [Release](RELEASE.md), [Updates](SOFTWARE_UPDATES.md), latest publication receipt linked from Progress; `pubspec.yaml`, native project, `tools/`, `installer/`, Windows CI | Full exact-source gates, approved config, draft assets/hashes, updater/recovery and manual limits. Explicit publication request required. |
