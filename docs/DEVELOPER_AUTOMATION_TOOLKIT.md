# Todorbit Developer Automation Toolkit (TDAT) & AI Engineering Harness

Run `.\dev verify governance -Plan` to preview the instruction, catalogue and
receipt checks. Run `.\dev verify governance` for a fresh local result. See
[Testing](TESTING.md#governance-checks) for scope and hosted evidence.

For staged Smart Import upgrade and verification-only Sandbox commands, see
the [Smart Import verification guide](SMART_IMPORT_VERIFICATION.md).

## 1. Overview & Mission

The **Todorbit Developer Automation Toolkit (TDAT)** and **AI Engineering Harness** provides a unified, maintainable, automation-first engineering environment for Todorbit desktop (Windows 10/11) and mobile (Android) development.

### Core Objectives:
- **Token and Context Efficiency:** Eliminate repetitive multi-turn file searches and manual architecture inquiries by generating deterministic AI feature context packs (`dev context <feature>`) and compact topology maps (`dev repomap`).
- **Conservative Impact Analysis & Shadow Mode:** Select the minimum sufficient verification scope (`Quick`, `Changed`, `Feature`, `Platform`, `Full`, `Release`) based on actual Git diffs (committed, staged, unstaged, deleted, renamed, untracked), reverse transitive Dart imports, critical schema/security gates, shared UI boundaries, and broad unmapped fallbacks, with optional real shadow execution (`dev verify changed -Shadow`).
- **Evidence-Backed Verification Reuse:** Content-addressed caching (source/transitive imports, test hash, dependency lockfile, toolchain hash, environment, config, arguments) saves passing receipts during `dev verify changed` and rejects mid-execution mutations, registry tampering, and non-cacheable/env-gated checks.
- **Automated Quality & Reliability Labs:** Deterministic synthetic workspace generation (`dev fixture <name>`) and headless offscreen layout verification (`dev screenshot <scenario>`) catch RenderFlex overflows and data errors (note: `dev screenshot` does not perform automated pixel-diff comparisons).
- **Honest Runtime Verification:** `dev runtime windows` runs isolated Flutter test-harness SQLite persistence checks; `dev runtime windows -LiveApp -BuildLiveApp` runs real `Todorbit.exe` process launch, `FlutterDriver` UI interaction, and process restart; `dev runtime android` enforces 16 KiB emulator and candidate APK checks or reports `BLOCKED`.
- **Process Invocation & Watchdog Safety:** Strictly non-interactive process execution (`Invoke-BoundedProcess`) with explicit `.bat`/`.exe` resolution, per-suite total execution timeouts (`180s` default) and inactivity stall detection (`120s` idle), worker/SQLite lock diagnostics (`Get-RepoWorkerDiagnostics`), repo-scoped subprocess-tree cleanup (`Stop-RepoSubprocessTree` excluding production installs), bounded lock-recovery retries (`<= 1`), and reuse of matching evidence for eligible Dart suites.
- **Bounded Runtime Isolation:** `dev runtime android` runs `adb` probes under `15s` timeouts (`Invoke-BoundedProcess`) and writes structured blocker receipts (`.buildlog/verify/android-runtime/latest.json`) instead of hanging on `adb fork-server` pipes.
- **Repository Isolation:** Concurrently protect isolated worktrees (such as Codex release/refinement branches) from conflicting background processes and unauthorized changes.

---

## 2. Quick Start & CLI Entry Points

TDAT provides seamless cross-shell entry points:
- Windows Command Prompt: `dev <command> [options]`
- PowerShell: `.\dev <command> [options]` or `tools\dev\dev.ps1 <command> [options]`

### Common Commands:
```powershell
# Environment and health check
dev doctor

# Current repository, worktree, and host resource status
dev status

# Generate AI feature context pack before implementing changes
dev context calendar

# Generate compact repository topology map
dev repomap

# Analyze modified files and run minimal required verification
dev verify changed

# Run verification mapped to a specific feature
dev verify feature sync

# Generate deterministic synthetic fixture
dev fixture typical

# Run offscreen UI layout render and capture screenshot
dev screenshot workspace-desktop-1080p

# Verify Windows x64 PE binaries and package integrity
dev package

# Execute toolkit efficiency benchmarks
dev benchmark toolkit

# Run comprehensive toolkit self-tests
dev self-test
```

---

## 3. CLI Command Reference

Use [application automation](APPLICATION_AUTOMATION.md) for a real isolated
Windows portable. `dev app list` discovers scenarios, `dev app run` executes
a closed lifecycle, and `dev app show` and `dev app cleanup` use the exact
session receipt. Native input requires explicit foreground opt-in.

| Command | Subcommand / Options | Description |
| :--- | :--- | :--- |
| `dev help` | | Displays discoverable command help and syntax examples. |
| `dev doctor` | `[--repair] [--json]` | Audits Flutter 3.47.7, Dart 3.13.5, MSVC Community 2022, Windows 10 SDK, Android SDK, JDK 21, `.dart_tool/package_config.json` bootstrap, RAM/disk limits, lock contention, and runs safe repair (`flutter.bat pub get --enforce-lockfile` + plugin junctions). |
| `dev status` | `[--json]` | Displays active Git branch, commit, dirty status, free RAM, free disk, and active session ID. |
| `dev context` | `<feature> [--json]` | Generates concise, deterministic feature context pack (summary, requirements, entry points, architecture boundaries, design tokens, tests, invariants, skills, fixtures). |
| `dev context search` | `'<query>' [-Limit 3] [-MaxChars 4000] [-Json]` | Ranks repository files, symbols, tests, docs and feature context packs. |
| `dev context capabilities` | `[-Json]` | Discovers repository context commands and their constraints. |
| `dev repomap` | `[--json]` | Generates compact repository topology map and layer summary without vector indexing or hallucinations. |
| `dev impact` | `[--json]` | Inspects staged/unstaged changes, resolves dependencies, and computes conservative test selection. |
| `dev verify` | `quick -ChangedPaths .. -Tests ..` | Executes fast Level 1 verification on explicitly specified files. |
| `dev verify` | `changed [-Shadow]` | Automatically detects changes, analyzes impact, reuses/saves valid evidence, runs required checks, and optionally executes omitted shadow suites. |
| `dev verify` | `feature <name>` | Runs all automated tests mapped to the named feature in `features.json`. |
| `dev verify` | `platform <Windows\|Android\|All>` | Runs platform-scoped checks and platform channel verification. |
| `dev verify` | `full` | Executes full repository verification (analyze, unit/widget suites, architecture boundaries, docs). |
| `dev verify` | `release` | Runs mandatory release acceptance checks (Levels 1-4). |
| `dev runtime` | `<windows\|android> [-LiveApp] [-BuildLiveApp]` | Runs isolated test-harness SQLite checks (`windows`), live `Todorbit.exe` UI/restart (`-LiveApp`), or Android 16 KiB acceptance (`BLOCKED` if prerequisites missing). |
| `dev fixture` | `<name> [--json]` | Generates deterministic synthetic SQLite database (`empty`, `small`, `typical`, `large`, `calendar-stress`, `sync-conflict`, `migration`). |
| `dev screenshot`| `<scenario> [--json]` | Renders headless offscreen Flutter viewports, verifies zero RenderFlex overflows, and exports PNG screenshots. |
| `dev package` | `[Windows\|Android\|All] [-ConfigOnly] [--json]`| Separately validates release configuration (Inno Setup, AndroidManifest, 16 KiB tooling) and audits actual built binaries/APKs (failing closed as `MISSING_ARTIFACTS` when 0 artifacts exist unless `-ConfigOnly`). |
| `dev diagnose`| `last [--json]` | Extracts structured failure diagnostics, stack traces, and reproduction commands from the last test run. |
| `dev reproduce`| `<failure-id>` | Outputs self-contained command to reproduce a recorded failure. |
| `dev benchmark`| `<startup\|calendar\|search\|toolkit\|all>` | Measures cold/warm startup, memory consumption, calendar render latency, or toolkit hashing efficiency. |
| `dev cleanup` | `[--dry-run] [--force]` | Cleans old logs, ephemeral test profiles, and lock files with path-traversal and junction protection. |
| `dev registry`| `[--validate\|--refresh]` | Indexes repository tests into `registry.json` and enforces completeness/cache-ineligibility invariants. |
| `dev task` | `start\|status\|checkpoint\|pause\|resume\|verify\|finish\|report [task-id] [note]` | Manages persistent resumable task state under `.buildlog/tdat/tasks/`. |
| `dev memory` | `list\|search\|add [title/query]` | Stores and searches lightweight provenance-bound engineering memory under `.buildlog/tdat/memory/`. |
| `dev worktree` | `status\|plan [--json]` | Reports worktree ownership, dirty state and conservative cleanup recommendations without deletion. |
| `dev release` | `plan\|preflight\|start\|pause\|resume\|status\|report\|artifacts\|verify-artifacts\|audit\|rollback-plan [release-id]` | Records local preflight evidence, runs a checkpointed simulation, checks staged artifact inventories and prepares read-only recovery reports. |
| `dev evidence` | `lookup <fingerprint> [--json]` | Reports whether verification evidence is accepted and why. |
| `dev self-test`| | Runs toolkit self-tests, including synthetic Smart Import fixtures and native evidence negative controls. |

### Release Manager

1. Create a plan on the exact source revision with
   `dev release plan Experimental -UpdateVersion 1.2.3-beta.1 -UpdateBuild 58`.
   The version and build must match `pubspec.yaml` for package checks. Omit the
   version and build for a simulation-only fixture.
2. Run Governance and the TDAT task Changed verifier on the same clean source.
   `dev release preflight <id>` evaluates local evidence from those checks and
   runs package configuration validation. Use a new plan after the source revision
   or branch changes. A previous result displayed by `report` is historical.
3. Exercise the operational sequence with `dev release start <id>`. Use
   `pause` to request a checkpoint at the next boundary and `resume` to reuse
   valid simulated results. For an ambiguous simulated attempt, inspect the
   checkpoint and use `reconcile <id> -Step <step-id> -Outcome Passed|Failed`
   before resuming. The legacy `simulate` command only records an isolation
   check in the plan journal. It leaves gate evidence untouched.
4. Use `status <id>` or `report <id> -Detailed -Json` for handoff. Give the
   next agent the ID, revision, source, last checkpoint and any outstanding
   reconciliation. Supply `-ExpectedRevision` for compare-and-swap mutations.
   State lives in `.buildlog/tdat/releases`. A missing latest pointer can be
   bypassed by using the explicit release ID.
5. Stage the exact Windows setup and portable files or the three Android APKs
   in `.buildlog/tdat/releases/<id>/packages/<Platform>/`. Use
   `dev release artifacts <id> -Platform Windows|Android` to record an inventory
   and `verify-artifacts` with the same ID and platform to recheck it. Keep
   manifests, logs and Play artifacts in their separate established locations.
   The inventory records SHA-256, package identity checks and local source
   association. The package build service or signed provenance must establish
   the source that actually produced those bytes.
6. Use `dev release audit -Detailed` to inspect local branch/worktree state
   and open Experimental PRs. The detailed audit also observes protected
   `main` and the five download digests on the latest published Stable release.
   Without `-Detailed`, audit uses local Git data only.
   `dev cleanup release -DryRun` and `dev release rollback-plan <id>`
   produce preservation and recovery plans. Removal and corrective release
   operations follow the engineering protocol and storage maintenance procedures.

Existing schema-1 plans are read in place. Their next successful mutation
saves the current format and preserves the plan identity and journal.

The simulator checkpoints under an exclusive per-release lock and tracks the
owner process and its start time. A changed input fingerprint or invalid
completion invalidates dependent simulated work. A simulated transient failure
gets at most one automatic retry on a safe step. An interrupted sensitive
operation can require reconciliation. Synthetic scenarios are read from
`.buildlog/tdat/release-simulation.json` as schema 1 with a `Steps` mapping
from step IDs to `Mode`, optional `Failures` and optional `DelayMilliseconds`.
Status and report are read-only. Local verification records and simulated
results carry no publication authority.

Use `dev release approval-request <id> -Operation Publish -Json` to inspect
an operation-specific request fingerprint after both local inventories verify.
The command returns a blocked authorization result. The fingerprint changes
with source, policy, inventory or operation. It can identify a handoff but
cannot authenticate owner approval.

For `-Operation StablePromotion`, TDAT also binds the fingerprint to the hosted
Stable head, release identity and package digests. Missing or unprotected branch
data or incomplete published digests leave the fingerprint empty. A new Stable
head or published package digest changes the next request fingerprint. An
upgrade and migration receipt for that candidate and baseline is still required.

After staging inventories, run `dev release verify-signing <id> -Json` to check
the five download packages. Stage the published Stable universal APK under
`.buildlog/tdat/releases/<id>/baseline/` using its published filename.
The detailed audit reports the tag and package name. TDAT checks the staged
APK against the hosted digest and compares its verified signer with the
protected Android environment fingerprint and the approved signer pinned in
`tools/dev/release_policy.json`. The pin was corroborated against the
published `v1.0.20` APK and the protected Android signing environment.
Signer rotation requires a reviewed policy update and independently verified
rotation evidence.
TDAT verifies GitHub-hosted build provenance for
both platforms against the named workflows, Experimental ref and exact source
commit. On Android it independently checks the APK signature and package
against that confirmed fingerprint. The Windows policy requires build provenance for the unsigned
Windows binaries. The command reads existing packages and evidence and reports
per-file verification results. Play bundles and release metadata still follow
their own checks. See [Android release](ANDROID_RELEASE.md#verify-downloaded-signing-evidence)
and [Release](RELEASE.md).

#### Owner-side Stable-promotion approval

Run the owner-side tools on the owner's Windows executor, isolated from coding
agents and their GitHub credentials. Use `C:\TDAT-Owner\Todorbit` for the
reviewed checkout and `C:\TDAT-Owner\release-approvals.sqlite3` for the sole
ledger. Preserve the ledger and its SQLite recovery files. Reconcile any
interrupted reservation before operating again. A restored ledger must preserve
all reservations, including unresolved ones.

Give the dedicated GitHub App Contents write access only to Todorbit. On the
owner executor, use its installation token for merges and a separate
owner-admin credential for auditing the full ruleset, including bypass actors.
Before arming promotion, remove agents' access to repo-write and administrator
credentials. Those permissions can change a PR target or repository policy
outside the executor. Keep existing Stable ruleset `28308507` active with its
strict Actions CI Gate and PR merge rules. Remove its bypass entries. Add a
separate update-only ruleset for `refs/heads/main`, with the dedicated App as
the only actor permitted to merge updates through PRs. This restriction grants
no exception to the separate CI, PR, deletion or force-push rules. The
executor fails closed if either ruleset differs.

In the protected owner terminal, stage only the public key in
`C:\TDAT-Owner\owner-approval.pub`. Record a verification task before bringing
the independently reviewed Experimental candidate into the owner checkout.
Use the exact reviewed Experimental merge SHA after the protected merge.

```powershell
$root = 'C:\TDAT-Owner'
$ledger = Join-Path $root 'release-approvals.sqlite3'
git clone https://github.com/2HIK4/Todorbit.git "$root\Todorbit"
Set-Location "$root\Todorbit"
git switch -c tdat-owner-verified 9c428c51a0c3d8fd1640a25511940bff566bf8d4
$task = (.\dev.cmd task start 'Owner Stable verification' -Json | ConvertFrom-Json).Id
git fetch origin
$head = Read-Host 'Exact reviewed Experimental merge SHA'
git merge --ff-only $head
ssh-keygen -lf "$root\owner-approval.pub" -E sha256
python tools/dev/release_authorization.py --ledger $ledger enroll --confirm-fingerprint 'SHA256:lXSMBZf4ZckqUEmWATxHPzQPAv1BnBTUr1sTYb0MM00'
.\dev.cmd verify governance
.\dev.cmd task verify $task -TimeoutSeconds 900
```

Enrollment is exclusive and expects the fingerprint above. Create the Stable
PR from the protected Experimental branch once it contains the intended
Stable base. Stage the candidate packages and prior published universal APK
as described above. Use the exact-source Windows build and
[Android signed candidate workflow](ANDROID_RELEASE.md#unpublished-github-actions-candidate),
and verify Play and release metadata through that procedure. A signing
verification-only run is separate from the normal Android release-candidate
lane. If the candidate version is already at the published floor, prepare the
next approved app candidate before asking for normal release signing.

Run the Windows and Android upgrade and migration checks against the actual
published packages, and preserve their passing receipts. Create `receipts.json`
containing the SHA-256 digests of those independently checked receipts under
`windows-upgrade-and-migration` and `android-upgrade-and-migration`. The
receipt index and operation payload use canonical JSON, sorted keys, compact
separators, and one LF. The compatibility signature attests that both receipts
passed for the exact snapshot.

```powershell
$packet = Join-Path $root 'promotion'
$planId = Read-Host 'Verified candidate plan ID'
$pr = [int](Read-Host 'Reviewed Stable PR number')
$app = [int](Read-Host 'Dedicated promotion GitHub App ID')
$key = Read-Host 'Owner SSH private-key path on this computer'
New-Item -ItemType Directory -Path $packet -Force | Out-Null
$request = .\dev.cmd release approval-request $planId -Operation StablePromotion -Json
if ($LASTEXITCODE -ne 3) { throw 'Approval observation failed' }
$request | Set-Content -Encoding ASCII "$packet\request.json"
python tools/dev/release_authorization.py snapshot "$packet\request.json" "$packet\snapshot.json"
python tools/dev/release_authorization.py promotion-payload "$packet\request.json" $pr "$packet\payload.json"
python tools/dev/release_authorization.py compatibility-statement "$packet\snapshot.json" "$packet\receipts.json" "$packet\compatibility.json"
ssh-keygen -Y sign -f $key -n 'tdat-stable-compatibility@todorbit' "$packet\compatibility.json"
$env:TDAT_RULES_TOKEN = [Net.NetworkCredential]::new('', (Read-Host 'Owner ruleset audit token' -AsSecureString)).Password
python tools/dev/release_promotion.py --ledger $ledger --app-id $app context $planId "$packet\payload.json" "$packet\compatibility.json" "$packet\compatibility.json.sig" "$packet\context.json"
python tools/dev/release_authorization.py --ledger $ledger issue "$packet\context.json" "$packet\approval.json" --compatibility "$packet\compatibility.json" --compatibility-signature "$packet\compatibility.json.sig"
ssh-keygen -Y sign -f $key -n 'tdat-release-approval@todorbit' "$packet\approval.json"
```

Only the owner runs the two signing commands, after inspecting the snapshot,
receipts, payload and approval. Stop on any command failure. The approval
expires after one hour. When the exact Stable promotion is authorized, use
the separate installation token and the same packet. The executor regenerates
the TDAT evidence, checks protections and the PR, reserves the operation, and
sends one merge with the expected head. It verifies the merge parents, tree
and resulting Stable head before reporting `merged`.

```powershell
$env:TDAT_PROMOTION_TOKEN = [Net.NetworkCredential]::new('', (Read-Host 'Promotion App installation token' -AsSecureString)).Password
python tools/dev/release_promotion.py --ledger $ledger --app-id $app promote $planId "$packet\payload.json" "$packet\compatibility.json" "$packet\compatibility.json.sig" "$packet\approval.json" "$packet\approval.json.sig"
# If the result is ambiguous, observe it without a second merge.
python tools/dev/release_promotion.py --ledger $ledger --app-id $app reconcile
Remove-Item Env:\TDAT_PROMOTION_TOKEN,Env:\TDAT_RULES_TOKEN -ErrorAction SilentlyContinue
```

An unresolved reservation blocks every new promotion. A changed context
invalidates an authentic approval on presentation. Use `invalidate <nonce>`
for unused requests. To abandon an unresolved merge, close the Stable PR and
keep it closed. Reconciliation records `closed-unmerged` only while Stable
still equals the reserved base. The original nonce and source stay consumed.
This adapter only merges a protected Stable PR.

---

## Repository context

Use `dev context <feature> [-Json]` when you know the feature key. For example,
`dev context tdat` opens its curated requirements, entry points, and checks.
Use `dev context search '<query>' [-Limit 3] [-MaxChars 4000] [-Json]` when you
have a task description. Discover both with `dev context capabilities [-Json]`.

```powershell
dev context search 'desktop responsive workspace renderer layout breakpoints'
dev context capabilities -Json
```

Search returns ranked source, symbol, test, documentation, and feature
references with relevance reasons and available line ranges. `-Limit` applies
per result kind (1–20). `-MaxChars` caps the emitted text or JSON (512–20,000
characters). The omitted count covers lower-ranked matches and entries that
exceed either limit. The instruction reminder always fits within the budget.
Read the canonical and scoped instructions and the matched feature packs for
their full requirements.

The worktree keeps a disposable, checksummed index and the most recent lookup
under `.buildlog/tdat/repository-context/`. Each lookup hashes eligible tracked
and nonignored new text files, reuses unchanged extraction and checks branch,
commit, worktree, tool version and feature metadata before reusing results.
Corrupt entries recover by rebuilding. Files outside the source and documentation
allowlist, common sensitive and generated names, linked paths, binaries and
files larger than 1 MiB are excluded. This is a path- and type-based policy,
with no secret scanning of eligible text. Keep credentials out of indexed paths.

Python definitions use AST. Dart, Kotlin, C# and PowerShell symbols use
heuristics and may miss or misidentify definitions. Ranking uses paths, indexed
definitions, Dart qualified references, test titles, Markdown headings and the
existing feature catalogs. It returns pointers and terms from repository data.
Treat these as untrusted and inspect the relevant source directly.
Text output escapes control characters, and feature command hints only use
validated feature keys.

Codex loads the root instructions, Copilot follows its
[repository adapter](../.github/copilot-instructions.md), Gemini and Claude
import the root instructions, and OpenCode loads the engineering protocol.
Maintain the [context capability registry](../tools/dev/context_capabilities.json),
this guide and the relevant tests together.
Governance parses the PowerShell launcher without executing it. It checks
literal labels in the public command switch and literal `context` and
`verify` modes declared with switch labels or equality and membership
comparisons. Use the launcher's command and mode selectors for these routes.
Computed labels and mode lists, pattern switches, and method-based comparisons
on mode selectors are unsupported. Governance rejects them when encountered
in the checked dispatch. Keep computed dispatch outside this contract subject
to explicit review.

The check rejects empty registries, missing or stale route metadata, and entries
without corresponding command and example text in this guide. The documented
feature fallback and `diagnose last` also require metadata. Existing legacy
routes have explicit exceptions. Changes within other legacy command handlers
still require review for compliance with the capability documentation rule.

### Verification syntax and recovery

Run `dev help` to list commands and `dev context capabilities -Json` to see
context and verification syntax, defaults, and examples. Use `-Plan` to
preview a scope before executing it.

- `dev verify quick -ChangedPaths <paths> -Tests <paths> [-TimeoutSeconds 180] [-InactivityTimeoutSeconds 120] [-MaxRetries 1] [-Plan] [-Resume] [-FreshEvidence]`
- `dev verify changed [-BaselineRef <ref>] [-TimeoutSeconds 180] [-InactivityTimeoutSeconds 120] [-Plan] [-Resume] [-FreshEvidence]`
- `dev diagnose last [-Json]`

```powershell
dev verify quick -ChangedPaths tools/dev/repository_context.py -Tests tools/dev/test_repository_context.py -TimeoutSeconds 240 -Plan
dev verify changed -Resume
dev diagnose last -Json
```

The public launcher forwards verification timeouts. Ordinary steps default to
180 seconds total and 120 idle. Changed-mode Python defaults to 120 and 90
seconds. Git and Dart steps retain a 90-second execution cap. Native scripts
and the full Flutter suite retain minimums of 600 seconds total and 300 idle.
The effective idle limit never exceeds the ordinary step's execution limit.
Automatic retries remain limited to one recoverable repository lock.

On failure, open the reported receipt or run `dev diagnose last`. Use
`dev doctor` to investigate tool or environment errors. For an execution
timeout, inspect the step log and elapsed time. For a stall, check the last
output and worker diagnostics. For a failed test, inspect the assertion or
error and retry the same selection after fixing it. Increase timeout values
only for work that legitimately needs more time.

When a retry is available, copy the recorded PowerShell command from the repo
root. It uses the public `.\tools\dev\dev.ps1` CLI, which accepts PowerShell
arrays for multiple paths. An impact-based retry recalculates affected checks
using the original selection options and current source. `-Resume` is
accepted outside governance and uses the same evidence rules as a normal run.
Eligible Dart suites can reuse receipts that match the test, known inputs,
arguments, toolchain and environment. Python and other unfingerprinted
steps rerun. Use `-FreshEvidence` to rerun eligible Dart suites too. A failed,
blocked, stalled, or timed-out step requires successful verification on retry.

### Android signing context

Use `dev context android-signing` and `dev verify changed` for changes to the
signing workflow or release helper. The focused Python suite exercises both
version modes and executes the PowerShell cleanup with disposable files.

For downloaded Android signing evidence, run `dev package Android -RequireArtifacts`
against the APKs in the isolated worktree's `build/app/outputs/flutter-apk`.
That command checks package alignment. Follow [Android release verification](ANDROID_RELEASE.md)
for signer, Play bundle, checksums, and source-bound provenance checks.

For a Smart Import Android failure, use the individual scenario from the
receipt. The unprotected workflow accepts a same-branch run ID to reuse
its pinned debug APKs when build inputs match. The [Smart Import verification guide](SMART_IMPORT_VERIFICATION.md) lists
`dev fixture smart-import`, `dev screenshot smart-import`, host suite scopes
and isolated native delivery flags. Native checks emit a blocked receipt if
explicit artifacts or an authorized emulator are unavailable.

## 4. Toolkit Architecture & Modules

The toolkit is organized into modular PowerShell and Python components under `tools/dev/`:

```
tools/dev/
  ├── dev.ps1                   # Unified CLI entrypoint and command router
  ├── features.json             # Feature-to-file and feature-to-test mapping
  ├── feature_contexts.json     # Curated AI feature context packs (23 features; tests derived from features.json)
  ├── registry.json             # Centralized test registry (refreshed via dev registry --refresh)
  ├── generate_fixture.py       # Deterministic SQLite fixture generator
  ├── check_public_catalogue.py # Public feature catalogue and README parity validator
  ├── check-docs.py             # Documentation link, map, and catalogue validator
  ├── test_toolkit_self.ps1     # 18-point automated self-test suite
  └── modules/
        ├── Doctor.psm1         # Environment audit, toolchain resolution, RAM/disk contention
        ├── Session.psm1        # Atomic file locks (.buildlog/locks/) and safe cleanup
        ├── Registry.psm1       # Automated test suite discovery, indexing, and validation
        ├── Impact.psm1         # Conservative impact analysis and dependency propagation
        ├── Evidence.psm1       # 4-fingerprint SHA-256 caching (.buildlog/evidence/)
        ├── Diagnostics.psm1    # Failure log extraction and reproduction generation
        ├── Harness.psm1        # Feature context pack and repository map generators
        ├── Fixtures.psm1       # Synthetic workspace generator wrapper
        ├── Lab.psm1            # Headless offscreen UI screenshot laboratory
        ├── Benchmarks.psm1     # Performance benchmarking and efficiency telemetry
        └── Reliability.psm1    # Release artifact auditing and fault-injection testing
```

Complementary repository security and supply-chain scripts live directly under `tools/` (`tools/generate-sbom.py` for SPDX 2.3 SBOM generation and `tools/check_security_hygiene.py` for static CI/Android/.NET/secret hygiene verification).

---

## 5. Process Invocation Safety Policy

### Background & Defect Resolution
During automated tool execution on Windows, running `flutter` or `dart` without an explicit extension causes the Windows Shell to attempt to execute Unix bash shell scripts (`C:\VScode\flutter\bin\flutter`) located alongside Windows `.bat` files. Because Unix shell scripts lack a Windows file association, Windows displays a "How do you want to open this file? Pick an app" (`OpenWith.exe`) dialog in the taskbar.

### Invariants Enforced by TDAT:
1. **Explicit Executable Resolution:** All launchers and scripts must call `Resolve-TodorbitTool` in `Doctor.psm1`, resolving executables to explicit `.bat` or `.exe` paths:
   - Flutter: `C:\VScode\flutter\bin\flutter.bat`
   - Dart: `C:\VScode\flutter\bin\cache\dart-sdk\bin\dart.exe`
2. **Extensionless Execution Forbidden:** PowerShell or CMD commands must never invoke `flutter` or `dart` bare.
3. **Non-Interactive Execution:** PowerShell launchers (`dev.cmd`, `dev.ps1`, `verify.ps1`) pass `-NonInteractive` and `-NoProfile`.
4. **Native Argument Splatting:** Array arguments across PowerShell boundaries use hashtable splatting (`& $script @args`) instead of comma-joined strings.
5. **Toolchain Hash Caching:** `Get-ToolchainHash` caches the toolchain hash in memory for the duration of the session, eliminating repeated child-process `flutter --version` executions.
6. **Regression Protection:** Enforced continuously by `tools/test_process_invocation_safety.py` (5 automated checks verifying script contents, launcher parameters, toolchain resolution, and non-interactive flags).

---

## 6. Permanent Automation-First Workflow for AI Agents

All AI assistants (Gemini, Claude, Codex, Antigravity) working in the Todorbit repository must adhere to the following workflow:

```mermaid
flowchart TD
    Start([Task Assignment]) --> Doctor[1. Run 'dev doctor'<br/>Verify environment and locks]
    Doctor --> Context[2. Run 'dev context <feature>'<br/>Acquire entrypoints, tokens, rules]
    Context --> Implement[3. Focused Implementation<br/>Edit domain, data, or presentation]
    Implement --> Impact[4. Run 'dev impact'<br/>Inspect minimal verification scope]
    Impact --> Verify[5. Run 'dev verify changed'<br/>Fast verification with evidence reuse]
    Verify --> Quality[6. Run 'dev screenshot <scenario>'<br/>Check responsive layout & 320dp]
    Quality --> Clean[7. Run 'dev cleanup --dry-run'<br/>Verify disposable profiles cleaned]
    Clean --> Done([Commit & Checkpoint])
```

1. **Start with Health Check:** Run `.\dev doctor` to verify toolchains, available RAM, and lack of conflicting lock files.
2. **Acquire Feature Context:** Never search the codebase blind. Run `.\dev context <feature>` to receive exact file paths, architectural rules, design system tokens, applicable AI skills, and historical invariants.
3. **Run Impact-Driven Verification:** Run `.\dev verify changed`. TDAT will automatically compute the affected features, check content-addressed evidence caches, reuse unchanged passes, and run only the necessary tests.
4. **Verify UI Responsiveness:** For UI/UX changes, run `.\dev screenshot <scenario>` to verify 1080p desktop, 320dp mobile, and 150% text scaling layouts without manual clicking.
5. **Add Regression Tests:** Every bug fix must include an automated regression test covering the failure mode.
6. **Register New Tests:** Run `.\dev registry refresh` to register new tests and `.\dev registry validate` to confirm 0 unregistered tests.
7. **Clean Ephemeral Artifacts:** Run `.\dev cleanup --dry-run` followed by `.\dev cleanup` to remove temporary build logs and disposable test profiles.

---

## 7. Diagnostics Playbook & Exit Codes

| Exit Code | Meaning | Action Required |
| :---: | :--- | :--- |
| `0` | Success | All checks, benchmarks, or verification tests passed. |
| `1` | Test / Verification Failure | Run `.\dev diagnose last` to extract the exact failure message, failed tests, and reproduction command. Run `.\dev reproduce` to reproduce locally. |
| `2` | Environment / Doctor Error | Run `.\dev doctor` to identify missing toolchains (Flutter, Dart, JDK 21, Android SDK) or low RAM. |
| `3` | Lock Contention / Session Busy | Another process holds `.buildlog/locks/todorbit.lock`. Inspect active processes or clean stale lock with `.\dev cleanup --force`. |

### Failure Reproduction Workflow:
```powershell
# 1. View failure diagnostics
dev diagnose last

# 2. View and copy reproduction command
dev reproduce

# 3. Fix code and re-verify
dev verify changed
```

## Todorbit Dev update workflow

Use the [cumulative manual acceptance ledger](MANUAL_ACCEPTANCE.md) for
owner handovers. Add only checks that need owner or device evidence after
applicable TDAT receipts are reused.

Use a separate worktree for Release builds to keep developer and public
bundles separate. Keep the Dev feed key, local endpoint and Android Dev
signer consistent across successive builds. Advance both version and build.
The build receipt records the source commit, dirty state and artifact hashes.

~~~powershell
.\dev verify feature windows-updates
.\dev verify feature android-updates
python -m unittest discover -s tools -p test_update_feed.py

$openssl = 'C:\Program Files\Git\usr\bin\openssl.exe'
$public = python tools/update-feed.py --openssl $openssl public-key --key $devSigningKey
$feed = 'http://127.0.0.1:48731/feed.json'
.\dev update build -Platform Windows -UpdateVersion 1.0.19-dev.5 -UpdateBuild 5 -UpdateFeed $feed -UpdatePublicKey $public -OutputDirectory $output -InstallerCompiler $innoCompiler
.\dev update build -Platform Android -UpdateVersion 1.0.19-dev.5 -UpdateBuild 5 -UpdateFeed $feed -UpdatePublicKey $public -OutputDirectory $androidOutput -AndroidSdk $sdk -JavaHome $jdk -AndroidSigningProperties $devSigningProperties
~~~

Generate the feed key once with OpenSSL Ed25519 and store it privately outside
Git. Android Dev signing properties use `storeFile`, `storePassword`,
`keyAlias` and `keyPassword` with a durable keystore separate from production.
Keep the key and properties outside the served directory. When Smart Import
is part of the acceptance scope, add the existing `-SmartImport` flag to
the Dev build command.

Copy Dev artifacts into a dedicated local directory. Sign their exact bytes
with `python tools/update-feed.py sign`. Pass `--track dev`,
`--sequence <next>`, `--commit <source commit>`, `--version <version>`,
`--build <code>`, `--base-url http://127.0.0.1:48731`, one
`--artifact target=path` for each package, `--key <dev key>` and
`--output <directory>/feed.json`. Start the fixture with
`python tools/update-feed.py serve --directory <directory> --port 48731`.
Revise the signed feed with a higher sequence and use `--withdraw` without
artifacts to withdraw a candidate.

For the disposable Android emulator use
`adb -s emulator-N reverse tcp:48731 tcp:48731`. Install the initial Dev APK
once. Open Software Updates and approve Android's request when the next
version is staged. For Windows portable acceptance use a fresh evidence folder.

~~~powershell
.\dev update restart -PreviousPortable $initialZip -UpdateVersion $nextVersion -UpdateBuild $nextBuild -OutputDirectory $restartReceiptDirectory
.\dev update exit -PreviousPortable $initialZip -UpdateVersion $nextVersion -UpdateBuild $nextBuild -OutputDirectory $exitReceiptDirectory
~~~

The harness launches the exact Dev Release portable with isolated APPDATA,
LOCALAPPDATA and temporary paths. Restart mode opens Software Updates and uses
TDAT MSAA to invoke the real button. Exit mode closes the window, checks that
the helper did not relaunch, then starts the updated app. Both modes verify
SQLite integrity and retention of a synthetic task and report timings.

### Public feed expiry

Run `dev update feed-expiry -UpdatePublicKey $publicKey` for a read-only,
signature-verified check of the canonical public endpoint. The command exits
nonzero at the warning threshold, when expired, or on retrieval or
authentication failure. The [release procedure](RELEASE.md#renew-the-public-feed)
covers the hosted expiry monitor and offline owner-controlled signing.

### Drive and Windows companion test coverage

Todorbit Dev keeps standard updates and planner testing separate from live
Drive. Its Windows companion is omitted. Reuse the
[Private Drive acceptance workflow](GOOGLE_DRIVE_RELEASE_READINESS.md) with
dedicated test accounts, disposable profiles and purpose-built acceptance
binaries for cloud behavior. Use the regular Windows Release bundle in
[Windows clean acceptance](WINDOWS_CLEAN_ACCEPTANCE.md) for native widgets,
the companion, and installed-release update checks. Record those receipts
with the Dev acceptance so each test names the identity and services it
actually reached. Keep a production snapshot copy local and never attach its
Sync workspace or recovery credentials to these tests.

### Dev acceptance checklist

- Install Dev Setup or extract its portable copy beside the corresponding
  public release. Confirm the Dev name and the two data profile locations.
- Use a verified snapshot export for a representative copy. Confirm App Lock
  and absence of a live production Sync binding.
- Start the Dev loopback feed with a later signed candidate. Verify the
  Settings indicators, background download and version and notes under
  Software Updates. Open and close Settings while a download runs.
- On Windows, verify Restart and update and a separate normal-close update.
  Confirm version, retained data and expected relaunch. On Android, approve
  the installer and check tasks and local preferences after reopening.
- Exercise a withdrawal or an offline interruption with an isolated profile.
  Verify a previously staged withdrawn package cannot install, then check
  recovery with a newer approved sequence. Record the package hashes, device
  or desktop environment, observed results and any owner follow-ups.
