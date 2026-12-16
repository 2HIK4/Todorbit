# Todorbit Developer Automation Toolkit (TDAT) & AI Engineering Harness

Run `.\tools\dev\dev.ps1 verify governance -Plan` to preview the instruction, catalogue and
receipt checks. Run `.\tools\dev\dev.ps1 verify governance` for a fresh local result. See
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

TDAT provides cross-shell entry points:
- Windows Command Prompt: `dev.cmd <command> [options]`
- PowerShell: `.\tools\dev\dev.ps1 <command> [options]` (canonical; `.\dev.ps1` also forwards to it)

Bare `dev` is not a PowerShell command. Use the explicit public launcher in
PowerShell examples and pass path arrays directly through it. The remaining
`dev <command>` table entries name the canonical command; invoke them as
`.\tools\dev\dev.ps1 <command>` in PowerShell.

### Common Commands:
```powershell
# Environment and health check
.\tools\dev\dev.ps1 doctor

# Current repository, worktree, and host resource status
.\tools\dev\dev.ps1 status

# Generate AI feature context pack before implementing changes
.\tools\dev\dev.ps1 context calendar

# Generate compact repository topology map
.\tools\dev\dev.ps1 repomap

# Analyze modified files and run minimal required verification
.\tools\dev\dev.ps1 verify changed

# Run verification mapped to a specific feature
.\tools\dev\dev.ps1 verify feature sync

# Generate deterministic synthetic fixture
.\tools\dev\dev.ps1 fixture typical

# Run offscreen UI layout render and capture screenshot
.\tools\dev\dev.ps1 screenshot workspace-desktop-1080p

# Verify Windows x64 PE binaries and package integrity
.\tools\dev\dev.ps1 package

# Execute toolkit efficiency benchmarks
.\tools\dev\dev.ps1 benchmark toolkit

# Run comprehensive toolkit self-tests
.\tools\dev\dev.ps1 self-test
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
| `dev release` | `initiate\|plan\|preflight\|start\|pause\|resume\|status\|report\|artifacts\|verify-artifacts\|audit\|rollback-plan [release-id]` | Reconciles live public releases, records local preflight checks and runs isolated simulations. |
| `dev evidence` | `lookup <fingerprint> [--json]` | Reports whether verification evidence is accepted and why. |
| `dev self-test`| | Runs toolkit self-tests, including synthetic Smart Import fixtures and native evidence negative controls. |

### Release Manager

#### Live release reconciliation

Use live TDAT for a coordinated public Stable or Experimental release on the
clean candidate source. Use the existing Dev update workflow for private builds.
The release module, policy and workflow titles must be present on the relevant
protected refs. A maintenance or historical run with no input-bearing title
needs its original release procedure and evidence. TDAT cannot infer input
equivalence from its version or SHA alone.

~~~powershell
.\dev.cmd release initiate Stable -UpdateVersion 1.0.21 -UpdateBuild 58 -BaselineRef v1.0.20 -ReleaseNotesPath docs/TODORBIT_1_0_21_RELEASE_NOTES.md -SmartImport -Json
.\dev.cmd release status <release-id> -Json
.\dev.cmd release resume <release-id> -Json
.\dev.cmd release report <release-id> -Detailed -Json
~~~

Initiate creates or adopts the existing plan for the exact source, release
channel, baseline, notes file and package flags. The examples use a historical
version. Initiate new work using the current protected source and version.
The canonical continuation is `dev release resume <release-id> [-Json]`. Use `dev release resume <release-id> -Json` for a machine-readable result. Resume performs one bounded reconciliation. It returns exit code 0 for
`Complete`, 3 for a blocker or wait, and 1 for a command or input error.
Status and report are read-only local views of the last observation. They can
run while GitHub is unavailable. Use resume for a fresh completion check. The
same release JSON stores signing, adopted run and release IDs, prior
observations, the next action and the final receipt. Continue from the same
checkout and explicit release ID after an interruption or agent change.
Preserve the plan, staged files and TDAT receipts when moving worktrees.
Worktree-bound verification must be re-established after a move.

#### Candidate and owner handovers

1. Use the next action from resume. Follow the [Release guide](RELEASE.md) for
   the required protected operations. Candidate workflows show their exact
   non-secret dispatch inputs in their GitHub titles. TDAT verifies those
   titles together with workflow path, protected source, event, job, run and
   attempt. A matching, running or failed job remains the same operation.
   Ambiguous legacy runs, duplicates and missing previously adopted IDs block.
2. Stage artifacts with the existing inventory commands. Run
   `dev release verify-signing <release-id>` after both jobs in the same exact candidate run
   pass. It records the hosted attestation run and attempt for each artifact.
   Android signing keeps the prior published signer check. Stage the previous
   Stable universal APK under the plan's `baseline` directory. Windows
   inventory filenames use `<version>+<build>`. Keep the original public
   filenames and identical bytes in `public`. Windows keeps provenance
   verification and its unsigned disclosure. Stage the normalized
   13 GitHub upload files in the release directory's `public` subfolder.
   Keep the Play bundle and its checksum manifest outside it.
3. Run the exact signed x64 16 KiB upgrade as directed by the resume output.
   Use `AcceptanceTemplate` from JSON status to prepare `acceptance.json`
   beside `public`. Preserve the generated bindings and populate each
   receipt's filename, SHA-256, result and observation detail. Attach evidence
   for the Windows portable upgrade, Windows installer, applicable platform
   acceptance and migration disposition. Record the exact package feed pins
   and required feature acceptance, including Smart Import when enabled. For a same-schema release, record
   `SameSchema` on the migration entry with evidence of both schemas. For a
   changed schema, include passing migration evidence. TDAT validates the
   bindings and bytes. The owner reviews what was actually exercised.
4. Stage the authorized draft. A partial draft reports exactly which approved
   files are missing. Conflicting bytes or a mismatched tag require separate
   recovery through the [Release guide](RELEASE.md). Include
   `TDAT release <release-id> <source-sha>` on its own line in the protected
   promotion PR body, or bind an existing PR using
   `dev release resume <release-id> -PullRequest <number> -PromotionHead <sha>`.
   Bind the final signed head. If an unapproved open PR needs a correction,
   bind its new head with the same PR number and the current
   `-ExpectedRevision` before approval or publication. TDAT observes
   the required check set for the protected target, the exact-head results
   and merge reachability. Branch protection remains authoritative.
5. When TDAT emits an owner action, review its PR, manifest and approval
   fingerprint. Record the supplied `TDAT approve <operation> <head> <fingerprint>`
   as an exact owner comment on that PR. It records existing separate
   authorization for promotion, publication or Pages. Complete each operation
   using its normal GitHub controls. The fingerprint binds the acceptance
   record, signed feed, PR head/base and release ID. Owner comments do not
   satisfy environment approvals, grant permissions or bypass GitHub.
   Offline private-key custody stays with the owner. Resume when the
   operation changes state. Existing Pages workflow protections still apply.
6. Resume after publishing and deploying. A complete result includes the exact
   public tag, reviewed asset inventory, prior baseline, each gate result,
   authorization references, Pages run and verified anonymous website and
   signed feed. `FinalReceipt` contains a deterministic fingerprint. Export it
   from the JSON report for handoff. If a fresh observation blocks, preserve
   the historical receipt and investigate the new state.

#### Evidence and recovery

Live gates require exact current Governance and Changed evidence from TDAT.
Package configuration is reused only while the clean source, verification
configuration and saved log digest match. Candidate signing evidence is
valid for the approved policy, checkout inputs, run attempt and public bytes.
A changed run attempt, source, build flag, signer baseline, receipt or
published digest blocks reuse at its affected gate. Hosted and owner evidence
have separate checks. A simulation, local assertion or GitHub release label
cannot substitute for them.

The observer has a finite execution window and issues read-only GitHub
requests. It records available failure classifications, failed job IDs,
observed retry attempts and recovery decisions. An unchanged source/test,
signing, authorization or unknown failure requires diagnosis. A known
transient can suggest at most one same-run failed-jobs retry subject to the
repository's retry policy and the operator's authorization. The observer
performs zero hosted retries. Missing diagnostics remain unknown. Resume
after a state change instead of polling with an agent. For a partial release,
reuse the existing tag, draft, PR and deployment and follow the reported
blocker. Any corrective publication or feed operation has its own approval.

For a normal coordinated release, one dispatch of the protected Android candidate
workflow runs the existing Windows prerequisite with the same Smart Import
and signed-feed inputs. That unchanged Windows job builds and attests the
Windows packages. Android signing still depends on its success. Download both
artifact sets from this single run. The standalone Windows workflow remains
available for other verification paths. TDAT requires both named hosted jobs
and checks that their package attestations identify the accepted invocation.

#### Simulation and local preflight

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

#### Build → Test → Owner confirmation → Release

1. **Build.** Use TDAT to plan and checkpoint the candidate. Stage the exact
   packages and preserve their inventory. The owner approves the exact Android
   signing job in the protected `android-signing` environment. Windows
   retains unsigned packages with verified build provenance.
2. **Test.** Run candidate preflight, required CI and `dev release verify-signing`.
   For app promotion, exercise Windows and Android upgrade and migration from
   the published Stable packages in isolated environments. Put passing receipts
   on the promotion PR with their tested baseline, candidate commit and package
   digests. Include independent review when required. Reuse matching receipts
   and regenerate evidence after a change to those inputs. Tooling-only
   integration uses the applicable tooling checks and protected PR process.
3. **Owner confirmation.** The owner confirms the behavior and reviews the
   exact head, Stable base, package and compatibility evidence, and required CI.
4. **Release.** After the owner authorizes promotion, merge the protected PR in GitHub
   with normal protections. A Stable merge grants no authority to publish a
   public release or deploy Pages or an update feed. Those require separate
   explicit owner approval through their existing release procedures.

After an interrupted merge, inspect the same GitHub PR for its merged state,
head and recorded merge commit before taking any further action. Compare the
recorded result with the protected target branch. Reuse the existing PR
for an unresolved operation. Never open a replacement PR or initiate a
corrective release merely because the first response was lost. Use
`dev release rollback-plan <id>` to prepare recovery when necessary.

The owner account used to approve and merge is the trust boundary. TDAT
performs no privileged GitHub operation and grants no approval. The Android
environment protects its signing job and secrets. It does not govern PR
merges, Releases or Pages. GitHub records the merge actor and prevents a
second merge of the same PR. It does not consume or attest an artifact-bound
approval, prevent another authorized writer from merging, or enforce an
owner-only merge with the current rulesets. Keep owner credentials out of
untrusted automation, apply normal branch protections and never use a bypass
to complete a release. Evidence review and separate publication authorization
are maintainer responsibilities.

---

## Repository context

Use `.\tools\dev\dev.ps1 context <feature> [-Json]` when you know the feature
key. For example, `.\tools\dev\dev.ps1 context tdat` opens its curated
requirements, entry points, and checks. Use `context search '<query>' [-Limit 3] [-MaxChars 4000] [-Json]`
when you have a task description. Discover both with `context capabilities [-Json]`.
The equivalent command-name forms are `dev context <feature> [-Json]`,
`dev context search '<query>' [-Limit 3] [-MaxChars 4000] [-Json]`, and
`dev context capabilities [-Json]`.

```powershell
.\tools\dev\dev.ps1 context search 'desktop responsive workspace renderer layout breakpoints'
.\tools\dev\dev.ps1 context capabilities -Json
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

Run `.\tools\dev\dev.ps1 help` to list commands and
`.\tools\dev\dev.ps1 context capabilities -Json` to see context and
verification syntax, defaults, and examples. Use `-Plan` to preview a scope
before executing it. Add `-Json` for one compact machine-readable summary with
status, selected scope, evidence reuse decision, receipt/log paths and
actionable failure recovery. Default output, full logs, receipts and exit codes
are unchanged; inspect the referenced log or run `diagnose last -Json` for
details.

- `dev verify quick -ChangedPaths <paths> -Tests <paths> [-TimeoutSeconds 180] [-InactivityTimeoutSeconds 120] [-MaxRetries 1] [-Plan] [-Json] [-Resume] [-FreshEvidence]`
- `dev verify changed [-BaselineRef <ref>] [-TimeoutSeconds 180] [-InactivityTimeoutSeconds 120] [-Plan] [-Json] [-Resume] [-FreshEvidence]`
- `dev diagnose last [-Json]`

```powershell
.\tools\dev\dev.ps1 verify quick -ChangedPaths tools/dev/repository_context.py -Tests tools/dev/test_repository_context.py -TimeoutSeconds 240 -Plan
.\tools\dev\dev.ps1 verify quick -ChangedPaths tools/dev/repository_context.py -Tests tools/dev/test_repository_context.py -Json
.\tools\dev\dev.ps1 verify changed -Resume
.\tools\dev\dev.ps1 diagnose last -Json
```

The public launcher forwards verification timeouts. Ordinary steps default to
180 seconds total and 120 idle. Changed-mode Python defaults to 120 and 90
seconds. Git and Dart steps retain a 90-second execution cap. Native scripts
and the full Flutter suite retain minimums of 600 seconds total and 300 idle.
The effective idle limit never exceeds the ordinary step's execution limit.
Automatic retries remain limited to one recoverable repository lock.

On failure, open the reported receipt or run
`.\tools\dev\dev.ps1 diagnose last -Json`. Use `doctor` to investigate tool or environment errors. For an execution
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

## 6. TDAT in the developer workflow

Use one command that answers the current question.

- Find an unfamiliar feature with `dev context <feature>` or `dev context
  search`. Run `dev doctor` for setup, toolchain or lock troubleshooting.
- Run `dev verify changed` once when you need impact-selected checks.
  It already runs the impact selector. For a known check, use a focused
  feature, Quick or direct invocation. Use `-Resume` after interruptions.
- Run screenshots or live scenarios when the change calls for that evidence.
  Clean task-owned disposable artifacts when needed.
- Refresh and validate the registry when changing registered paths.
  Use task and handoff commands when work needs resumable state. Release
  operations keep their own receipts and approval requirements.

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
.\tools\dev\dev.ps1 diagnose last -Json

# 2. View and copy reproduction command
.\tools\dev\dev.ps1 reproduce

# 3. Fix code and re-verify
.\tools\dev\dev.ps1 verify changed -Json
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
