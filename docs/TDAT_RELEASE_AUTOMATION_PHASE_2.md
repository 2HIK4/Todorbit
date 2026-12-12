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
| Status discovery | 37 primary-session tool invocations included `gh run view`, including diagnostics and changing state | Final replay reconciliation performed 21 unique mock query paths, including 3 workflow-list queries. Local status reads made zero remote requests. These figures have different scopes. |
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
