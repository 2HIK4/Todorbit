# Todorbit engineering protocol audit and rollout

## Baseline

Audited `c5731c2` on `codex/todorbit-release-candidate` and reused the checkout on
`codex/todorbit-engineering-protocol`. Three unrelated untracked storage and
architecture-audit documents were present and excluded. The audit was scoped to
active entry points and sampled historical receipts where they established an
existing gate.

| Area | Original state and action |
| --- | --- |
| Instructions and skills | One root `AGENTS.md` and three scoped repository skills were available. The applicable local Codex instructions and skills were consistent with bounded discovery and verification. Gemini and Claude lacked native entry files. Verification tiers and Gemini/Codex duties were duplicated across root instructions and the workflow. Replaced those copies with authoritative testing policy and agent-independent roles. |
| Architecture and design | The architecture map, architecture boundaries, UI skill, design and theming references, shared controls and tokens already provided owners. The Design System mixes existing components and proposed work. The protocol points agents to these owners and requires source evidence before claiming proposed adoption. |
| TDAT and the engineering harness | The PowerShell planner, Flutter feature catalog, Python link/architecture checks, isolated profile and platform scripts, and per-step JSON logs already existed. Missing pieces were a quick governance-only entry, scoped instruction discovery checks, route fixtures and a terminal receipt state. Extended the existing helper, validator and tests. |
| Testing, CI and releases | Lightweight CI, on-demand verification, platform gates, packaging and manual readiness already had separate routes. Exact-source evidence, the review queue, review history and deferred backlog already existed. The new gate runs in the existing Lightweight CI job. Hosted execution and repository rules still need evidence, and the existing release gates retain their authority. |
| Documentation and public surfaces | README and contributor onboarding, platform/user guides, changelog, release notes and the approved Pages workflow serve different audiences. The development setup guide linked to a storage document present only as unrelated untracked work. The tracked guide now gives storage guidance without that dependency. Public release text and screenshots were outside the boundaries changed here. |
| Continuous learning and handoffs | The engineering skill encouraged root-cause diagnosis and focused regression coverage. Progress tracked handoff checkpoints. Neither an agent-independent learning loop nor a complete owner-dependent stop/handoff contract had one authoritative home. The protocol now owns both, and the existing skill records the verified clean-snapshot lesson. |

## Authority and enforcement

Start with [AGENTS.md](../AGENTS.md), then read the
[Permanent Engineering Protocol](TODORBIT_ENGINEERING_PROTOCOL.md) and
applicable path guidance. Architecture, Design System, skills, Testing and
Release own their respective constraints and procedures. Task scope and
authorization come from the owner within applicable runtime/security controls.
TDAT and CI execute the selected checks. The protocol's Definition of Done
controls completion of the affected work.

**D** means deterministic enforcement for the stated contract. **E** means
evidence or recorded observations. **R** means review and judgment. **O** means
owner-dependent authority or access.

| Policy | Authoritative location | Enforcement and verification |
| --- | --- | --- |
| A. Discovery | [Protocol A](TODORBIT_ENGINEERING_PROTOCOL.md#a-discover-instructions-before-editing), root instructions | **D** Root and scoped routes, Claude/Gemini imports and basic skill metadata in the validator and disposable fixtures. **R** Actual skill selection and adherence, including global/scoped instructions and client behavior. |
| B. Documentation | [Protocol B](TODORBIT_ENGINEERING_PROTOCOL.md#b-synchronize-documentation), audience-specific docs | **D** Local link targets and mapped source paths. **R** Accuracy, public applicability and screenshot freshness. Verified developer route migration and the clean-checkout storage link. |
| C. Continuous learning | [Protocol C](TODORBIT_ENGINEERING_PROTOCOL.md#c-turn-recurring-failures-into-prevention), engineering skill | **E/R** Root cause, regression contrast and relevance of the retained lesson. Independent counterexamples and permanent routing/catalog/receipt fixtures exercise the prevention loop. |
| D. Automation | [Protocol D](TODORBIT_ENGINEERING_PROTOCOL.md#d-extend-existing-automation), [Testing](TESTING.md#governance-checks) | **D** Governance and Full plans, real command exit propagation, registered Flutter test targets and fixture-backed receipts. **R** Registration/coverage of a newly added independent suite and suitability of automation. |
| E. Verification | [Testing](TESTING.md#choose-checks-by-changed-boundary), [Protocol E](TODORBIT_ENGINEERING_PROTOCOL.md#e-verify-by-risk-and-impact) | **D** Selected checks and their command exit status. **E/R** Policy applicability, four-fingerprint reuse, actual assertions, skips and platform evidence. Required manual checks stay visible in the backlog. |
| F. Architecture | [Architecture](ARCHITECTURE.md), [Protocol F](TODORBIT_ENGINEERING_PROTOCOL.md#f-preserve-maintainable-architecture) | **D** Existing CI architecture/dependency tests and mapped paths. **R** Ownership, maintainability and compatibility beyond those assertions. No application architecture change in this patch. |
| G. UI and Design System | [Protocol G](TODORBIT_ENGINEERING_PROTOCOL.md#g-design-and-inspect-the-real-experience), [UI workflow](CODEX_WORKFLOW.md#ui-quality-workflow) | **E/R/O** Reuse, theme and responsive/accessibility review, rendered or physical behavior, measured performance where relevant. Existing widget/device checks remain. UI acceptance was outside this tooling change. |
| H. Data safety/security | [Protocol H](TODORBIT_ENGINEERING_PROTOCOL.md#h-protect-data-and-security), [architecture](ARCHITECTURE.md), [Testing](TESTING.md) | **D** Existing critical fixtures and release gates cover their documented invariants. **E/R/O** Check data paths, real OAuth, credentials and signing permissions. Governance fixtures write disposable Git repos and synthetic files. |
| I. Git, CI and releases | [Protocol I](TODORBIT_ENGINEERING_PROTOCOL.md#i-integrate-and-release-deliberately), [Release](RELEASE.md) | **D** Local diff and workflow-contract checks, existing package/release verification. **R/O** Correct base, branch protections, actual hosted result and authority to publish or promote. |
| J. Independent review | [Protocol J](TODORBIT_ENGINEERING_PROTOCOL.md#j-review-independently-when-warranted), [review tracking](CODEX_WORKFLOW.md#review-and-verification-tracking) | **E/R** Distinct reviewer context, findings, fixes and disposition. The governance change used a separate reviewer with disposable reproductions. |
| K. Efficiency | [Protocol K](TODORBIT_ENGINEERING_PROTOCOL.md#k-spend-context-and-compute-on-evidence), [developer workflow](CODEX_WORKFLOW.md) | **D** The lightweight plan selects only Git/Python steps in PowerShell. **E/R** Context selection, reuse and risk justification. Agent adapters contain one import line each. |
| L. Owner handoff | [Protocol L](TODORBIT_ENGINEERING_PROTOCOL.md#l-stop-and-hand-over-owner-dependent-work), [Progress](PROGRESS.md), [deferred verification](DEFERRED_VERIFICATION.md#def-ci-cloud) | **R/O** Complete independent work, record exact blocker and resume steps, and stop polling. Hosted acceptance is recorded as pending until an authorized push and PR. |

The [Definition of Done](TODORBIT_ENGINEERING_PROTOCOL.md#definition-of-done)
applies these requirements with justified exclusions. The validator covers
structural routing and registry contracts. Semantic policy conflicts,
documentation accuracy, risk-based test selection, reviewer independence and
owner authorization require evidence and human or agent judgment.

## Changed files

- New entry points and policy include `CLAUDE.md`, `GEMINI.md`,
  `docs/TODORBIT_ENGINEERING_PROTOCOL.md` and this audit.
- New self-tests live in `tools/test_dev_governance.py`.
- Updated routing and contributor guidance includes `AGENTS.md`, `CONTRIBUTING.md`,
  `.github/PULL_REQUEST_TEMPLATE.md`, `docs/CODEX_WORKFLOW.md`,
  `docs/DEVELOPMENT.md`, `docs/TESTING.md` and
  `.agents/skills/todorbit-engineering-quality/references/agent-workflow-efficiency.md`.
- Updated tooling and CI includes `tools/dev/check-docs.py`, `tools/dev/verify.ps1`,
  `tools/test_dev_verify.py`, `tools/test_ci_workflows.py` and
  `.github/workflows/ci.yml`.
- Updated records include `docs/DECISIONS.md`, `docs/PROGRESS.md`,
  `docs/TEST_RUN_LEDGER.md`, `docs/AI_REVIEW_HISTORY.md` and
  `docs/DEFERRED_VERIFICATION.md`.

## Verification and owner handoff

[PR #24](https://github.com/2HIK4/Todorbit/pull/24) targets Experimental.
The first adapted candidate `f64d2a8` passed hosted Governance and uploaded
a receipt for synthetic merge `e4b9863`. The downloaded receipt recorded a
clean checkout and three successful commands.
[Governance job](https://github.com/2HIK4/Todorbit/actions/runs/46285970874/job/141418567052) ·
[JSON artifact](https://github.com/2HIK4/Todorbit/actions/runs/46285970874/artifacts/15319248945).

The integration also updated `docs/DEVELOPER_AUTOMATION_TOOLKIT.md`,
`tools/dev/dev.ps1` and `tools/dev/registry.json`. Independent review found that
failed Governance runs could suggest an unsupported resume command.
Governance now runs fresh, skips checkpoint writes and reports how to retry.
The PR tracks final exact-source checks and the Experimental merge record.
[PR checks](https://github.com/2HIK4/Todorbit/pull/24/checks).

See the [test ledger](TEST_RUN_LEDGER.md#todorbit-engineering-protocol-2026-11-29)
for commands, fixture results and source fingerprints. The independent review
and correction record is in [AI Review History](AI_REVIEW_HISTORY.md).

Experimental integration uses `feature/todorbit-beta27-refinement` at base
`9b2d643`. The original `9517ce6` is the protocol source. The adapted patch
preserves the public catalogue, TDAT registry and bounded execution, and runs
Governance in the always-on Docs, Contracts and Security Hygiene job. Verify
the checkout SHA in its `governance-<run>-<attempt>` receipt and check the
aggregate `CI Gate` before merging.
