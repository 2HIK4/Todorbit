# TDAT Expansion Independent Review Package

## Authoritative receipt and state follow-up

This section records Codex's implementation after the second independent review.
The earlier review dispositions below describe their historical revisions. This
follow-up needs a separate independent acceptance pass before integration.

| Second review finding | Implemented boundary |
| --- | --- |
| Task accepted an asserted or stale receipt | Only the task runner can attach the output of a bounded, fresh TDAT Changed run. It binds the receipt to the task, its starting commit, the selected and executed checks, and a pre/post input digest. Finish validates the stored file digest, scope, gate, and current inputs. A failed, interrupted, or zero-check run leaves no current passing receipt. |
| Execution accepted asserted outcomes and duplicate transitions | The execution API takes a revision and an explicit executable. It derives success from the actual process result and binds a retry to the same executable and arguments. Failed prerequisites block dependents. Interrupted attempts require reconciliation before a new plan. |
| Lock, owner, and checkpoint integrity | Process-held locks serialize writers and are released on process exit. Owner identity includes process start time. Mutations check revisions. Checkpoint replay with the original revision and note is idempotent. The latest-task pointer is written on creation only. A pointer failure is reported separately from the committed task. |
| Evidence lookup asserted freshness and created directories | Lookup reports historical presence only and makes no writes. Verification continues to use the existing current-fingerprint cache path. |
| Manual memory was trusted | Shared memory exposes hypotheses only. Verified and authority promotion are disabled. New supersession targets must be existing hypotheses with no successor. Common credential patterns are rejected in text and metadata. Stored text must be treated as untrusted data. |
| Zero-check exception bypass | The exception is disabled. A zero-check result remains blocked. |
| Incomplete release policy reported Ready | A missing, malformed, incomplete, or enabled production policy fails closed. Every Stable gate remains explicitly blocked pending evidence reconciliation. |
| Worktree planner missed preservation signals | Inventory checks Git administrative locks, detached heads, local and global resource locks, and task state locks. Every entry stays preserved until the manual lifecycle reconciles recovery evidence. |
| JSON report and handoff | Missing JSON reports exit nonzero with TASK_NOT_FOUND. Existing handoff resume and exit-code recording remain in place. |

The trust model covers the public CLI and exported module interfaces. A separate
OS user or protected storage would be needed to defend against direct writes to
the TDAT code and its local state by the same Windows account. The receipt input
digest covers Git HEAD, baseline, staged changes, live tracked and untracked
changes, selected verification configuration, toolchain identity and known
environment inputs. Pre/post checks detect durable drift. They do not create an
immutable filesystem snapshot. Task verification supports the Changed gate.
Other requested gates stay blocked until their receipt contracts are implemented.

For task checkpoint retries, retain the revision shown by task status and pass
it again with the same note. The CLI accepts -ExpectedRevision and -CheckpointNote.
Task state written by older versions remains available; legacy attestation fields
cannot establish completion. Existing memory entries remain on disk and unsupported
trust labels are excluded from search.

## Baseline and implementation

- Authoritative Experimental baseline: `2c64927639e175342077bd7ed312f5a061dd205a`
- Remote verification: `origin/feature/todorbit-beta27-refinement` remained at `2c64927`
- Implementation branch: `codex/tdat-expansion`
- Implementation worktree: `C:/Users/User/.codex/worktrees/experimental-baseline/life_manager`
- Commits:
  - `4582ed4754505cd9e766419acbe5940db56577d4` persistent task orchestration
  - `0156c14003abebe111f5f602c37d5cc4c647fb13` memory, context and execution safeguards
  - `ac7ef8c` release/worktree foundations
  - `724a0b5` evidence lookup and diagnostic signatures
  - `8507cbd` original independent-review checkpoint
  - `e24693f` P0/P1 independent-review corrections
  - `6193ddd` independent-review correction package

## Correction disposition

- P0-01 Task completion and verification: **Fixed**. Completion now requires current PASS records for required gates, rejects stale/failed/blocked evidence, and requires explicit `zero-policy Accepted` for zero-check scopes. See [Orchestration.psm1](/C:/Users/User/.codex/worktrees/experimental-baseline/life_manager/tools/dev/modules/Orchestration.psm1:391).
- P0-02 Execution plan state: **Fixed**. Legal transitions, dependency/pass evidence, bounded attempts and derived overall status are enforced. See [Orchestration.psm1](/C:/Users/User/.codex/worktrees/experimental-baseline/life_manager/tools/dev/modules/Orchestration.psm1:106).
- P0-03 Task persistence and concurrency: **Fixed**. `latest.json` is now a pointer, mutations use file locks and revisions, stale locks are reclaimed, and checkpoints mutate only the authoritative task record. See [Orchestration.psm1](/C:/Users/User/.codex/worktrees/experimental-baseline/life_manager/tools/dev/modules/Orchestration.psm1:58).
- P0-04 Evidence lookup: **Fixed**. Lookup validates 64-hex keys, canonical containment and reparse points, performs no deletion, and refuses historical/no-current-fingerprint validation. See [Evidence.psm1](/C:/Users/User/.codex/worktrees/experimental-baseline/life_manager/tools/dev/modules/Evidence.psm1:321).
- P0-05 Engineering Memory: **Fixed for manual trust**. Manual entries default to hypothesis; verified promotion requires provenance; sensitive content is rejected; schema, supersession and shared common-Git-dir storage are validated. See [Memory.psm1](/C:/Users/User/.codex/worktrees/experimental-baseline/life_manager/tools/dev/modules/Memory.psm1:18).
- P0-06 Release policy: **Partially fixed; Phase A evidence gates implemented**. Every policy mandatory gate is enumerated. Governance and Changed verification now accept only current verifier-generated receipts bound to the source, worktree cleanliness, configuration, policy and task inputs; missing, stale, malformed, failed, blocked, forged or mismatched evidence stays blocked. Release state uses monotonic revisions, an exclusive lock, atomic writes and attempt history, and `status`/`doctor` are read-only. Simulation creates no evidence and preserves blocked readiness. Package configuration, signing prerequisites, owner approval and Stable-promotion gates remain future work, and production operations stay disabled.
- P0-07 Worktree preservation: **Fixed**. Dirty, protected, unmerged, locked, active, missing and inspection-unknown worktrees preserve with explicit reasons. Cleanup execution remains disabled. See [Worktree.psm1](/C:/Users/User/.codex/worktrees/experimental-baseline/life_manager/tools/dev/modules/Worktree.psm1:10).
- P1-01 CLI contracts: **Fixed**. Missing tasks emit JSON/exit 1, empty memory searches emit JSON arrays, zero-check task verification is blocked, unknown worktree subcommands exit 2, bare compact context uses TDAT, handoff resumes active task, and diagnostics preserve process exit codes.

## Regression reproduction

- Original reviewed defects were reproduced by the independent review before this correction commit.
- Correction suite: `python -m unittest tools.dev.test_task_orchestration tools.dev.test_engineering_memory tools.dev.test_release_worktree tools.dev.test_public_launcher_contracts tools.dev.test_evidence_cache_safety tools.dev.test_session_locking_safety tools.dev.test_impact_behavior`
- Public launcher tests invoke the real `tools/dev/dev.ps1` entry point.
- 57 correction tests passed.

## Verified implementation

- Shared atomic orchestration state under `.buildlog/tdat/`
- Persistent execution plans and development tasks
- Dependency guards and bounded retry attempts
- Evidence lookup with explicit acceptance/rejection explanations
- Failure primary-error, exit-code, classification and signature fields
- Provenance-bound engineering memory
- Compact, changes and architecture context command modes
- Conservative worktree status and cleanup planning
- Non-production release planning, evidence-bound Governance/Changed gates, durable release state and read-only inspection
- Centralized disabled release policy

## Command reference

- `dev task start|status|checkpoint|pause|resume|verify|finish|report`
- `dev context compact|changes|architecture|module|<feature>`
- `dev memory list|search|add`
- `dev worktree status|plan`
- `dev release plan|preflight|status|simulate|doctor`
- `dev evidence lookup <fingerprint>`

## Verification

- Final focused TDAT suite: 46 tests passed
- Governance: 34 tests passed
- Registry: 257 tests registered and validated
- Docs: 0 errors
- `git diff --check HEAD`: PASS
- Final receipt: `.buildlog/verify/20261208-222044-4780/result.json`

## Safety and limitations

- No public release, Stable merge, private signing, update deployment or website deployment was performed.
- Production publication and private signing are disabled in `tools/dev/release_policy.json`.
- Worktree planning never deletes or modifies worktrees.
- Execution concurrency and cancellation are still limited.
- Release package configuration, signing prerequisites, owner approval and Stable-promotion gates still require receipt contracts and independent review.
- Release receipts are verifier-generated files under the same Windows account. They defend against stale, malformed and mismatched evidence, not against a user who can rewrite TDAT and its state directly.
- Engineering memory is a lightweight JSON index, not full text-search infrastructure.

## Independent review targets

- `tools/dev/modules/Orchestration.psm1`
- `tools/dev/modules/Memory.psm1`
- `tools/dev/modules/Release.psm1`
- `tools/dev/modules/Worktree.psm1`
- `tools/dev/modules/Evidence.psm1`
- `tools/dev/modules/Diagnostics.psm1`
- `tools/dev/dev.ps1`
- `tools/dev/test_task_orchestration.py`
- `tools/dev/test_engineering_memory.py`
- `tools/dev/test_release_worktree.py`

## Independent reproduction commands

~~~powershell
Set-Location C:\Users\User\.codex\worktrees\experimental-baseline\life_manager
python -m unittest tools.dev.test_task_orchestration tools.dev.test_engineering_memory tools.dev.test_release_worktree tools.dev.test_public_launcher_contracts tools.dev.test_evidence_cache_safety tools.dev.test_session_locking_safety tools.dev.test_impact_behavior
.\dev.ps1 registry --validate
.\dev.ps1 verify governance
.\dev.ps1 task status task-does-not-exist --json
.\dev.ps1 memory search definitely-no-such-memory --json
.\dev.ps1 context compact --json
.\dev.ps1 worktree unknown --json
~~~

## Resume instruction

Inspect the capability matrix, continue execution concurrency/cancellation, deeper diagnostics signatures and safe recovery, and preserve all production publication gates until independent review and explicit owner authorization.
