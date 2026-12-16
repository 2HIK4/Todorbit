---
name: todorbit-engineering-quality
description: "Enforce Todorbit engineering standards, offline-first data safety, SQLite migrations, incremental Google Drive sync, cross-platform architecture (Windows/.NET and Android/Kotlin), root-cause debugging, performance profiling, and context-efficient AI coding workflows."
---

# Todorbit Engineering Quality & Maintainability

Deliver robust, maintainable, data-safe, and performant capabilities for Todorbit on Windows 10/11 and Android. This skill owns architectural integrity, backend/persistence logic, platform integration, performance measurement, and coding-agent operational discipline.

passing builds or unverified test claims do not establish correctness. Never claim a defect is fixed, a performance problem solved, or a cross-platform feature complete without source-anchored evidence.

---

## Three-Tier Standard Hierarchy

Treat rules by their strict level of authority:

1. **Mandatory Safety Rules (Non-Negotiable)**:
   - **Zero Data Loss**: Never wipe, reset, drop, or overwrite SQLite tables, profile JSON files, user backups, or widget settings as an error recovery fallback.
   - **Automation & Non-Interactive Safety**: All automated CLI operations, test harnesses, and scripts MUST execute non-interactively (`-NonInteractive` on PowerShell). Never invoke extensionless scripts (e.g. `flutter`, `dart` on Windows) via shell execution; strictly resolve explicit executables (`flutter.bat`, `dart.exe`). Never invoke `Process.Start` or `Start-Process` with `UseShellExecute = true` or trigger unassociated file handlers that spawn Windows "Pick an app" (`OpenWith.exe`) dialogs. Enforce explicit execution timeouts and bounded retries (at most one automatic retry for a recoverable repository lock) with fail-closed diagnostics.
   - **Domain Invariants & Test Expectation Integrity**: Identify authoritative domain invariants before changing behavior. Never create or trust tests that merely encode existing implementation bugs. Differentiate visual display constraints from persistence constraints (display clipping must never truncate persisted timestamps or user data). Verify fixes against legitimate edge cases (overnight spans, multi-day durations, recurrence). Use focused regression coverage where it protects a meaningful behavior gap.
   - **Forward-Compatible Migrations**: Schema alterations MUST be forward-migrated through explicit Drift migrations and verified in `MigrationGate`.
   - **CAS Task Concurrency**: All task writes MUST advance `updated_at` beyond the predecessor timestamp and check revision concurrency tokens via SQL compare-and-swap (CAS).
   - **Profile Isolation**: Never execute tests or debug builds against real production `%APPDATA%\TodoPilot` or personal accounts. Always use isolated, disposable profiles.
   - **Portable Workspace & Worktree Verification**: Never assume a hardcoded directory or outdated workstation checkout path is current. Resolve the active Git root when workspace identity is unclear and keep configs, skills and scripts repository-relative.
   - **Atomic Multi-Record Mutations**: Operations touching multiple records or tables MUST execute inside an explicit SQLite transaction.

2. **Recommended Engineering Practices (Strong Defaults)**:
   - **Layer Separation**: UI strictly in `lib/features/`, business/calculation logic in `lib/domain/`, SQLite/Drift access in `lib/data/`, coordinated via Riverpod `AppController`.
   - **Pure Domain Code**: `lib/domain/` MUST NOT import Flutter widgets or platform-native channels. Keep domain logic pure and deterministic.
   - **Presentation boundary**: Keep shared Flutter controls callback-driven. Route Todorbit visual changes through the [design system](../../../docs/UI_DESIGN_SYSTEM.md) and preserve the controller owners for drafts, planned dates, deadlines, and settings. Verify device-local appearance preferences stay outside portable sync payloads.
   - **Smallest Safe Diff**: Prefer localized, reversible edits over broad architectural overhauls. Never introduce parallel implementations or speculative abstractions just to reduce file line count.
   - **Verified Root-Cause Fixes**: Identify affected callers and the failure mechanism before modifying code. Band-aid checks (e.g. arbitrary null-coalescing or silent returns) hide architectural corruption.

3. **Optional Measured Optimizations**:
   - Only optimize when a bottleneck is confirmed by profiler evidence (DevTools, timeline traces, heap allocations). Never introduce complexity based on unmeasured performance hypotheses.

---

## Selective Reference Activation

Do not load all documentation into context. Activate only the reference matching your current engineering domain:

| Focus Area | Reference Document | Key Invariants Covered |
|---|---|---|
| **SQLite, Sync, Backup, Alarms** | [Data Safety & Persistence](references/data-safety-and-persistence.md) | Drift schema 30 (wire 29), migrations, CAS tokens, AES-GCM sync batches, Before Restore backups |
| **Windows & Android Native Integration** | [Cross-Platform Architecture](references/cross-platform-architecture.md) | Windows runner & .NET 10 companion (`WidgetDateNavigation`), Android shell (`MobileWorkspace` vs `Workspace`), lifecycle, Doze, alarms, calendar parity |
| **Profiling, Memory & 16GB RAM Limits** | [Performance & Profiling](references/performance-and-profiling.md) | Memory leak avoidance, 16GB RAM resource budgeting, build thrashing prevention, rendering efficiency |
| **Developer Toolkit & Verification** | [Developer Automation Toolkit](../../../docs/DEVELOPER_AUTOMATION_TOOLKIT.md) | Unified `.\tools\dev\dev.ps1` CLI, context search, impact, changed verification with optional `-Json` summary, fixtures, and screenshots |
| **Agent Efficiency, Search & Ledgers** | [Agent Workflow Efficiency](references/agent-workflow-efficiency.md) | DeepSeek/OpenCode and shared agent guidance, reasoning effort, single-agent default, bounded search, test ledger policy, atomic Git checkpoints |

---

## Core Engineering Directives

### 1. Root-Cause Analysis & Bug Fixing
- **Step 1: Reproduce**: Construct a minimal deterministic failing test or isolated command reproducing the symptom.
- **Step 2: Trace Caller Graph**: Locate the affected data owner (`LifeRepository`, `AppController`, or native companion). Identify the exact sequence producing invalid state.
- **Step 3: Fix at the Root**: Correct the defect where the invariant is broken, not at downstream display consumers.
- **Step 4: Verify Boundary Invariants**: Verify that sibling consumers and undo/redo stacks remain unbroken.

### 2. Cross-Platform Parity & Architecture Discovery
- **Desktop vs Mobile Shell Divergence**:
  Desktop mounts `CalendarView` via `lib/features/workspace/workspace.dart`.
  Android unconditionally mounts `MobileWorkspace` via `lib/main.dart`, which renders `MobileCalendar`.
  - **Rule**: Changes to `CalendarView` do NOT automatically reach production Android users.
  - Keep shared date/time presentation display-only. Resize, move, snapping,
    recurrence, alarms, and writes stay with their existing owners. A timed
    clip or compact agenda may hide geometry without changing persisted times.
  - **Rule**: Testing a desktop widget wrapped in `ThemeData(platform: TargetPlatform.android)` proves widget layout behavior under mobile styling, but does NOT prove Android production UI exposes that widget.
  - **Rule**: When adding shared capabilities, explicitly identify both platform entry points and record parity or intentional mobile exclusions.

### 3. Developer Tooling & Verification Policy
- Follow [Testing](../../../docs/TESTING.md) and use the smallest relevant check. Use TDAT when it saves discovery or verification work.
- When ownership is unclear, use `.\tools\dev\dev.ps1 context search '<task description>'` before broad exploration. Use `context capabilities -Json` to discover options, then read the requirements in the matched feature pack and open the relevant source directly. In PowerShell use this explicit launcher rather than bare `dev`.
- For release work, use the [TDAT Release Manager](../../../docs/DEVELOPER_AUTOMATION_TOOLKIT.md#release-manager) for planning, local receipts, artifact inventory, simulation and resumable handoff. Follow the Release guide for authenticated production operations.
- Whenever adding, moving, or deleting tests or feature source paths, update `tools/dev/features.json` and `tools/dev/feature_contexts.json`, then run `.\tools\dev\dev.ps1 registry --refresh` and `registry --validate` (enforced by CI via `tools/test_registry_sync.py`).
- Choose the smallest risk-based check:
  - **Quick**: Text/layout edits -> relevant analysis / single widget test. Add `-Json` for a compact summary with receipt, reuse and failure pointers.
  - **Feature**: Functional edits -> targeted feature test suite (preview via `.\tools\dev\dev.ps1 verify feature <name> -Plan`).
  - **Critical**: Schema, persistence, sync, alarms, encryption -> isolation fixtures, migration roundtrips, atomic CAS checks.
  - **Release**: Packaging, Inno Setup, APK alignment, signed update manifests.
- **No Test Invention & Honest Runtime Classification**: Never claim tests passed if they were not run or were skipped. Distinguish Flutter test-harness SQLite checks (`dev runtime windows`) from real `Todorbit.exe` process launch/UI/restart (`dev runtime windows -LiveApp`) and real Android 16 KiB emulator checks (`dev runtime android`). Record historical reuse accurately by referencing commit SHA and receipt.

### 4. Domain Invariant Protection & Test Expectation Integrity
- **Identify Domain Invariants First**: Before writing or altering code, identify the inviolable domain invariants (e.g. event duration invariance under a move gesture, task deadline independence from scheduled date).
- **Challenge Pre-Existing and New Test Assertions**: Passing tests can institutionalize corruption if they assert flawed expectations. Never assume a test expectation is valid simply because it exists or matches current runtime output.
- **Differentiate UI Presentation from Persistence**: Display boundaries (e.g., clipping an event visually at midnight in a day-view column) must never mutate, clamp, or truncate underlying persisted records.
- **Pre-Fix Failing Test Discipline**: When fixing a defect, first verify that the regression test fails against the unpatched behavior, then verify that it cleanly passes once the invariant is restored.
