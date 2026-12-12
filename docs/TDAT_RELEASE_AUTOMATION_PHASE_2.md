# TDAT Release Automation Phase 2

Implementation and evidence for the [Phase 1 audit](TDAT_RELEASE_AUTOMATION_AUDIT.md)
at commit `0e0324e`. The [TDAT command guide](DEVELOPER_AUTOMATION_TOOLKIT.md#live-release-reconciliation)
is the operator reference.

## Audit recommendation coverage

| Audit group | Implementation | Evidence and remaining boundary |
| --- | --- | --- |
| A1 · Live status and resume | Existing release plan, revision and lock now hold the live input binding, adopted GitHub IDs, observed gates, last action and historical snapshots. Resume reconciles exact remote evidence and blocks on ambiguous, missing or replaced operations. | Mocked recovery for stale preflight, process interruption, duplicate runs, unbound legacy runs, and existing drafts or tags. The observer does not issue GitHub writes. |
| A2 · Owner handoff and observation | Compact status, bounded resume, structured action, expected result, dispatch inputs, link and continuation command. Protected Android and Pages environment approvals remain external. Exact owner comments record separately authorized promotion, publication and Pages against the reviewed manifest and PR. | Mocked owner-blocking and continuation. One release ID works in a fresh process. Keep cross-worktree signing and verification evidence subject to its original input validation. |
| B1 · Candidate evidence and shared execution | One combined Android candidate dispatch uses the existing protected Windows regression/build job to produce the Windows artifacts with matching public inputs. The signing job retains its dependency. Acceptance binds exact filenames, digests, signing/provenance invocation, donor, Android runtime and applicable platform receipts. | Replay requires both jobs, reuses a Windows attempt that passed before an Android retry, and rejects changed input or bytes. Local Changed evidence still comes through the canonical TDAT verifier. A historical prose-only split receipt is not automatically upgraded to a pass. |
| B2 · Failure classification and recovery | Persist observed attempt, failed jobs, classification and next action. Unknown and deterministic failures stop. Recovery can suggest one same-run failed-jobs retry for a proven transient under existing policy. | Mocked HTTP 429, timeout, assertion, signature and authorization cases. Zero automatic hosted retries. Incomplete hosted diagnostics can still require inspection of the linked job. |
| C1 · Draft, promotion, publication and Pages | Reconcile the prior draft, exact protected head and merge, public tag, uploaded bytes and Pages job. Compare anonymous static Pages content, download manifests and the signed feed to the candidate before emitting a final release receipt. | Tests exercise partial uploads and tag conflicts, missing owner approval and receipt generation. Anonymous Pages and cryptographic checks were mocked in the full replay. Required checks and governance remain unchanged. |

## Historical and replay measurements

The replay uses the audited source, protected promotion and runtime IDs, with
the proposed combined candidate route, synthetic package bytes, future workflow
titles and mock authorizations. It does not retroactively validate or replay
the production v1.0.21 release.

| Observation | v1.0.21 history | Phase 2 replay |
| --- | --- | --- |
| Candidate dispatches on the corrected source | Separate Windows and signed Android candidate runs, each containing the Windows suite | One combined candidate run and one successful Windows job supplying the same protected prerequisite and public Windows artifacts |
| Status discovery | 37 primary-session tool invocations included `gh run view`, including diagnostics and changing state | Final replay reconciliation performed 22 unique mock query paths, including 3 workflow-list queries. Local status reads made zero remote requests. These figures have different scopes. |
| Recoverable Android upgrade failure | One failed job, then a failed-jobs rerun passed as attempt 2 | Adopts attempt 2 using the same run ID, records both when observed, and issues zero retries or extra dispatches. |
| Resuming | Three user continuation prompts supplied state and/or reauthorization | One `dev release resume <release-id>` per return. After a process restart the test locates existing runs without chat history. |
| Approval and partial publication | Owner signing and approval, human handoff and manual asset reconciliation | Owner actions remain. Exact identities, missing draft files, wrong bytes and first blocking gate are computed. The replay records zero hosted writes and emits a single final receipt with 15 gate entries. |

One Windows regression execution per coordinated release is a modeled result
from the workflow graph and replay. Hosted minutes, elapsed release time and
token savings were not measured. Existing runs without verifiable titles and
owner evidence remain historical observations. A first deployment or a legacy
Experimental release without the coordinated signed-feed procedure still
requires its applicable documented release procedure. The Pages run-name
contract must reach protected `main` through normal integration before live
reconciliation can certify its deployments. No release was dispatched,
signed, published or deployed during this implementation.

## Verification evidence

- **PASS** · TDAT Quick replay and launcher, 11 tests at implementation
  checkpoint `f664bf7`. Receipt `.buildlog/verify/20261212-221119-1824/result.json`.
  A focused nine-case replay also passed after adding the latest-Stable
  identity gate. Mocked finalization produced 15 gate records.
- **PASS** · Six affected compatibility cases run individually or in focused
  groups. Legacy simulation completion and interruption, exact combined-run
  signing and wrong-attempt rejection, legacy plan migration, read-only
  status and dry recovery all passed.
- **PASS** · TDAT Governance (including the report and command route checks)
  and registry checks. Receipts `.buildlog/verify/20261212-220555-3681/result.json`
  and `.buildlog/verify/20261212-215911-7246/result.json`. Security hygiene and the
  final Git whitespace check passed.
- **PASS** · Public launcher contracts and the six selected suites after the
  legacy timeout. Receipts `.buildlog/verify/20261212-220917-9084/result.json`
  and `.buildlog/verify/20261212-221152-3750/result.json`. The latter has two
  skips in the Smart Import runtime test harness.
- **FAIL** · The full TDAT Changed check ran the infrastructure suites that
  precede the legacy Release Manager module and stopped when that module
  reached its 300-second per-suite watchdog. Log
  `.buildlog/verify/bounded-logs/proc-20261212-220732-1115.log`. The remaining
  legacy module coverage is recorded in [Deferred verification](DEFERRED_VERIFICATION.md#tdat-live-release-reconciliation-phase-2-2026-12-12).
- **NOT RUN** · Production candidate builds, signing, runtime, publication
  and Pages deployment. Phase 2 used read-only GitHub metadata and mocked
  release transitions. This implementation was self-reviewed. Independent
  sign-off and required CI on the integration PR remain pending.


## Phase 2.1 independent acceptance

The independent review found durable-state and authorization defects before
Experimental integration. TDAT now preserves a known published state when
GitHub reports a draft regression. Explicit promotion identities must be
validated by GitHub before binding, and a failed observation cannot erase
the prior validated open state or bypass an earlier approval. A Pages
environment handoff requires the separate approval and correct publication
chronology. Android update metadata is checked against the reviewed APK
names, ABIs, version, build, sizes and digests. Approved operations waiting
to start report Waiting.

Two unchanged legacy tests passed in 47.521 seconds at Experimental
commit `39c0097` and 48.145 seconds at Phase 2 commit `772eb2c` on the
same host. Their runtimes show no material regression. The aggregate
300-second limit was too short for the observed local suite run. This
comparison does not establish a full-suite baseline. The acceptance work
reuses completed evidence and runs outstanding tests in bounded groups.

The observer remains read-only on GitHub. SBOMs and notes are matched to the
reviewed published bytes. Production release, signing and deploy workflows
were outside this acceptance. Protected integration evidence is recorded on
[PR #65](https://github.com/2HIK4/Todorbit/pull/65).
## Worktree closure

This block records the pre-commit evidence checkpoint. The delivery summary
contains the resulting commit and final status.

- Final branch: codex/tdat-release-automation
- Final commit: 0e0324e7f5baf2f3a023572374fd949f40deb3fb
- Remaining uncommitted changes: Phase 2 tooling, workflow labels, tests and documentation pending commit
- Unpushed commits: one audit commit relative to origin/feature/todorbit-beta27-refinement
- Worktree disposition: RETAINED
- Reason: Keep the attached checkout for Phase 2 integration and preserve local verification receipts.
- Storage recovered: N/A
