# Agent Workflow Efficiency & Context Optimization

This reference guides AI coding agents (Codex, Gemini Antigravity, OpenCode and DeepSeek) to operate with maximum context efficiency, precision, and safety in Todorbit.

---

## 0. Permanent Agent Efficiency Policy

1. **Single-agent by default.** Use one capable agent through implementation and verification. Launch a subagent only for required independent review or when a measured efficiency benefit outweighs duplicated instructions, cold-cache input, repository re-discovery and handoff cost. Do not parallelize routine work speculatively.
2. **Reasoning effort follows difficulty.** Choose the lowest capability that reliably completes the task. Use High reasoning for complex debugging, architecture, persistence/sync safety, security or high-risk changes; do not lower the shared default or pin a paid model/variant in repository configuration.
3. **Load relevant skills on demand.** Keep mandatory governance ambient and route detailed guidance through canonical `.agents/skills` entries. Load only the skill and reference sections the task needs; do not paste skill bodies into prompts or duplicate them in other clients.
4. **Discover before broad reading.** When ownership is unclear, start with `.\tools\dev\dev.ps1 context search '<task>'` or `context <feature>`, then read targeted file ranges and bounded searches. Read named files directly when already known; do not re-read unchanged instructions or source without a new question.
5. **Compact output, expanded evidence on demand.** Prefer existing `-Json` summaries, `diagnose last -Json`, `status -Json` and targeted log excerpts. Use `verify ... -Json` for the compact status/scope/reuse/receipt/failure summary, then open the referenced receipt or log only when needed. Keep full logs available and never suppress failures to save tokens.
6. **Deterministic scripts over improvised commands.** Use the public PowerShell launcher `.\tools\dev\dev.ps1` (or `dev.cmd` in Command Prompt) and pass PowerShell arrays through it (`-ChangedPaths a,b`). Do not call `verify.ps1 -File` directly with comma-separated arrays. Prefer existing TDAT commands over reconstructing Git, test or profile operations.
7. **Targeted verification, then required breadth.** Run the smallest meaningful targeted check while editing, reuse matching evidence, and broaden only for shared behavior, unresolved failures, mandatory critical checks or release gates. Diagnose before retrying; do not repeat unchanged passes, redundant planning, reviews or refactors.
8. **Preserve context and caching.** Continue a useful session (`--continue` or `--session`) instead of starting over and repeating repository context. Do not force compaction or alter cache settings without measured evidence. Start a fresh session for isolation or a distinct task, not merely because context is long.
9. **OpenCode modes and tools.** Build edits files; Plan is read-only and should not be used for implementation. Use the project's disabled-by-default MCP configuration unless a task explicitly needs an enabled server. Review is warranted for high-risk or broad changes, not as a routine duplicate pass.

---

## 1. Minimal Context Consumption Principles

Excessive context consumption degrades agent reasoning, wastes token budget, and causes hallucinations.

### Rules of Engagement:
1. **Start with Known Source**. Use the architecture map or TDAT context if ownership is unclear.

2. **Targeted Search**:
   - Use `git grep -n` or bounded `rg -n` scoped to specific subdirectories (e.g. `lib/features/calendar/`).
   - Strictly exclude `.dart_tool/`, `build/`, `.buildlog/`, `windows/flutter/ephemeral/`, and dependencies.
3. **Bounded File Reading**:
   - Inspect specific line ranges with `read_file` rather than reading thousand-line source files in their entirety.
   - When inspecting test results, read compact JSON summaries first and open only the referenced failure log lines or traces.
4. **Verify checked-in routes**: When changing instruction discovery or
   developer links, verify the proposed files in a disposable clean Git
   snapshot. A locally present untracked file can mask a broken route in CI.
   Use the [governance check](../../../../docs/TESTING.md#governance-checks)
   and add fixture coverage for any repeatable discovery defect.
   On older-branch integrations, verify against the target TDAT registry and
   command runner. A fresh-only check must skip checkpoint writes and provide
   recovery instructions that match the supported command.

---

## 2. Test Ledger Lookup & Pass Reuse Policy

Follow [Testing](../../../../docs/TESTING.md) for check selection. Use TDAT
receipt matching when available. If reusing evidence manually, verify source,
assertions, dependencies/configuration and environment. Reuse a PR or receipt
for ordinary results. Record durable evidence for critical or release handoffs.

## 3. Git Discipline & Safe Checkpoints

1. **Apply the canonical lifecycle**:
   - Use the [worktree lifecycle](../../../../docs/TODORBIT_ENGINEERING_PROTOCOL.md#worktree-lifecycle)
     to choose or reuse the checkout, preserve work and close the task.
2. **Preserve Untracked Work**:
   - Untracked files (e.g. `docs/STORAGE_*.md`) may represent ongoing operator work or diagnostic evidence. Do not delete, ignore, or commit them without explicit authorization.
3. **Atomic, Single-Purpose Commits**:
   - Separate documentation/tooling fixes from runtime functional code changes.
   - Stage explicit files (`git add <file1> <file2>`) rather than `git add .` or `git add -A`.
   - Review staged diff with `git diff --cached` and `git diff --check` before committing.
4. **Interrupted Work Protocol**:
   - When ending a session or handoff, record:
     - Exact branch and commit SHA.
     - Files modified or created.
     - Completed checks and results.
     - Next concrete, actionable task.

---

## 4. Minimal Implementation & The Ponytail Decision Ladder

Adopt the "laziest senior developer" discipline to prevent over-engineering, speculative abstractions, and redundant code:

### The Decision Ladder (Evaluate Before Writing Code):
1. **YAGNI (You Aren't Gonna Need It)**: Skip speculative features, unrequested options, and premature flexibility. Deliver strictly the core solution.
2. **Codebase Reuse**: Search for existing helpers, widgets, services, or domain models in Todorbit before writing new ones (`lib/features/shared/`, `lib/domain/`, etc.). Reuse existing patterns.
3. **Platform & Stdlib Native First**: Prefer built-in Dart/Flutter standard APIs (`SingleChildScrollView`, `LayoutBuilder`, `MediaQuery`, `ScrollController`, `ValueNotifier`) over introducing custom wrapper widgets or utility classes.
4. **Existing Installed Dependencies**: Use dependencies already registered in `pubspec.yaml`. Never add a new third-party dependency for a capability that takes a few lines of clean code.
5. **Minimal Implementation Diff**: Write the smallest working change that touches only necessary files, preserves existing layers, and maintains architectural conventions. Deletion of redundant code beats addition of wrapper layers.
6. **Explicit Boundaries & Limits**: Every task receipt must conclude with an explicit statement of what was skipped, what was not tested, and any known limitations or environmental constraints.

---

## 5. Targeted Dependency Mapping & Decoupling (Untangle-Informed, Safety-Bounded)

When diagnosing architectural friction or multi-file bugs, use targeted structural inspection without performing broad or unverified codebase refactorings:

### The Core Inquiry: "Should These Pieces Change Together?"
- **Detect Hidden Links**:
  - Duplicated logic or constants across desktop and mobile shells (e.g. recurrence calculations duplicated between Dart and Windows .NET companion).
  - Implicit call order or convention assumptions between callers and repositories.
  - Colocated logic scattered arbitrarily across unrelated folders.
- **Detect Needless Links**:
  - Callers depending directly on component internals or private fields.
  - Stable domain models importing volatile presentation widgets.
  - Pass-through wrappers that only change when the wrapped class changes.
  - Caller-specific parameter bloat leaked into general domain functions.
- **Detect Surplus**:
  - Dead code, unused imports, speculative extension hooks, or configurations for invariants that never vary.
- **Treat Special Cases as Design Signals**:
  - One-off `if` branches for single callers, swallowed exceptions, or arbitrary sleep/retry delays are architectural warnings that an underlying lifecycle, transaction, or domain concept is missing. Diagnose and fix the root model rather than adding more one-off branches.

- **Strict Todorbit Safety Constraints**:
- **NO Repository-Wide Refactoring in One Pass**: Never execute untargeted repository-wide refactoring workflows. Refactor only the bounded subsystem under active authorized modification.
- **NO Test Deletion**: Never delete existing tests, assertions, or fixtures under the guise of "cleanup". Tests are non-negotiable regression safety nets.
- **Zero Data Loss & Safe Migrations**: Structural changes must never compromise SQLite forward migrations (Schema 29), monotonic CAS revision tokens, or user data preservation.

---

## 6. Execution Hygiene: Diagnostics, Retries, Workers & Host Batching

1. **Diagnose Before Retrying (No Broad Batch Restarts)**:
   - When a multi-suite command fails or stalls, immediately isolate the single failing test case (`flutter.bat test <file_test.dart> --plain-name "<name>" --no-pub --concurrency=1`) and capture the full stack/exception log before editing or re-running any broader suite.
   - Never restart a 3–5 minute multi-suite batch until the isolated reproducer passes cleanly.
2. **Avoid Redundant Polling Loops**:
   - After launching a background command (`run_command`), use appropriate timeouts / `NotificationTimeoutSeconds` and wait for system completion notifications (or inspect logs only after meaningful intervals) rather than issuing rapid status polls.
3. **16 GB RAM Batch Sizing & Explicit Windows Executables**:
   - Always invoke `flutter.bat` and `dart.bat` (never extensionless `flutter`/`dart` or missing `dart.exe` paths).
   - Keep `flutter.bat test --no-pub --concurrency=1` batches small (typically 1–4 suites per invocation) when free RAM is near 1.5 GB so compiler isolates do not exhaust memory before test execution.
4. **Preserve Diagnostic Assertions & Honest Coverage**:
   - Never relax assertions or drop failure diagnostics during debugging retries. Always verify affected sibling consumers beyond the first targeted batch (or run `dev verify feature <name>`).
5. **Persistent Test Worker Isolation**:
   - When optimizing repeated subprocess checks with a persistent worker (e.g. Python `unittest` + PowerShell), wrap each invocation in an isolated child scope (`& { $ErrorActionPreference = 'Stop'; Invoke-Expression $code }`), merge/drain `stderr` (`subprocess.STDOUT`) to avoid pipe deadlocks, verify worker liveness, and close pipes cleanly in `tearDownClass`.
6. **Watchdogs, ADB Isolation & Checkpointed Resume**:
   - Never combine Flutter unit/widget suites, native Windows tests, `-LiveApp`, and `dev runtime android` into one unbounded workflow.
   - Use TDAT (`dev verify changed -Resume`, `verify.ps1 -Resume`) so individual suites run under `Invoke-BoundedProcess` timeouts (`180s` total / `120s` idle), reuse valid 4-fingerprint evidence, checkpoint after every suite, retry transient `sqlite3.dll` repo-worker locks at most once (`<= 1`), and run `adb` probes strictly under `15s` bounds (`dev runtime android`) so forked ADB daemons cannot stall unrelated tasks.
7. **GitHub Pages Redeploys (`pages.yml`)**:
   - Never use `gh run rerun --failed` on `.github/workflows/pages.yml` `deploy` failures: re-running `actions/upload-pages-artifact` in the same workflow run creates a second `github-pages` artifact and causes `actions/deploy-pages` to abort (`Multiple artifacts named "github-pages"`). Dispatch a fresh `pages.yml` run (`publish_approved=true` after owner approval) instead.
   - When terminating stalled processes, scope strictly to confirmed descendants or processes inside the active repository (`Stop-RepoSubprocessTree`) and never touch external/production Todorbit installations.
