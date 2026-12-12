# Todorbit Permanent Engineering Protocol

This protocol governs work by maintainers and all coding agents, including
Codex, Gemini, OpenCode, Antigravity and Claude. Apply it before changes and
again when reviewing or handing them over.

## Authority and discovery

1. Runtime, tool and security controls govern what can be done. The owner's
   task sets scope, acceptance criteria and authorization. Escalate any
   material conflict with a repository safety or release invariant before
   acting on it.
2. [AGENTS.md](../AGENTS.md) is the shared entry point. This protocol owns
   permanent engineering policy and the Definition of Done. Path-scoped
   instructions may add local constraints and must route to the shared entry
   point or this protocol. Keep agent-specific entry files as imports only.
3. Load the applicable skills and owned references from the root instructions.
   [Architecture](ARCHITECTURE.md) defines boundaries and invariants.
   [Design](DESIGN.md), [UI Design System](UI_DESIGN_SYSTEM.md) and
   [Theming](THEMING.md) define design guidance, component reuse and tokens.
   Treat proposed design additions as proposals until source and evidence
   establish their adoption.
4. [Testing](TESTING.md) owns check selection and evidence reuse.
   [Release](RELEASE.md) and [Android release](ANDROID_RELEASE.md) own release
   gates. The TDAT and CI commands in the [developer workflow](CODEX_WORKFLOW.md)
   execute those checks. Escalate inconsistencies to the owning document or
   tool, and correct them there.

Codex, OpenCode and Antigravity support the root entry directly. OpenCode also
discovers the canonical skills in `.agents/skills` and loads this protocol
through the project `opencode.json` loader. Reuse instructions already in
context. Gemini CLI and Claude Code import
the root entry via their native context files. GitHub Copilot routes through
[its repository adapter](../.github/copilot-instructions.md). For another client that does not
discover it automatically, start the task by explicitly loading `AGENTS.md`.
[OpenCode instructions](https://opencode.ai/docs/instructions/),
[Gemini CLI context](https://geminicli.com/docs/cli/gemini-md/),
[Claude Code instructions](https://code.claude.com/docs/en/memory),
[Antigravity rules](https://antigravity.google/docs/rules/). See the
[OpenCode integration guide](OPENCODE_INTEGRATION.md) for loader, permission
and live-discovery details.

## Agent task contract

**Build → Test → Owner confirmation → Release.** Use the owner's request as
the scope. Resolve routine engineering and verification decisions in the task.
State assumptions only when they affect the result. Present a testable change
for owner confirmation when applicable, then follow the protected release
process when the owner authorizes publication.

Report the result and material limitations once. Use **PASS**, **FAIL**,
**BLOCKED** or **NOT RUN** for verification when helpful. Reuse a PR or TDAT
receipt as evidence. Use a brief checkpoint when an interruption would
otherwise lose information needed to resume.

## Permanent policies

### A. Discover instructions before editing

Inspect the actual worktree and applicable global, repository and path-scoped
instructions. Use the [architecture map](ARCHITECTURE_MAP.md) to identify
affected boundaries and locate TDAT commands, the applicable skills and, for UI,
the Design System. Load only references needed for the task.

### B. Synchronize documentation

Update the docs whose audience or instructions are affected. Preserve
historical evidence.

### C. Turn recurring failures into prevention

Fix the root cause. Add focused regression coverage for a meaningful behavior
gap when practical. Improve shared guidance for recurring problems.

### D. Extend existing automation

Reuse maintained scripts, fixtures, and CI. Improve TDAT when a recurring
gap justifies it. Preserve test registration, failure signals, evidence
invalidation, approval boundaries and profile isolation. When adding a CLI
capability, update the toolkit guide, relevant tests and
[tools/dev/context_capabilities.json](../tools/dev/context_capabilities.json).

### E. Verify by risk and impact

Follow [Testing](TESTING.md). Run focused checks and affected critical
invariants before completion. Use matching receipts and required CI. Widen
verification when a concrete risk, failure or gate calls for it.

### F. Preserve maintainable architecture

Follow subsystem ownership and dependency direction. Keep presentation,
domain, services, infrastructure and persistence concerns in their existing
layers. Reuse components and owners, fix issues at the responsible boundary and
keep changes scoped. Verify compatibility and measure performance claims.

### G. Design and inspect the real experience

Use shared controls and tokens. Verify the affected journey and relevant
platforms, states, themes, sizes and inputs in proportion to the change.
Distinguish automated, rendered and physical evidence. Use isolated profiles.

### H. Protect data and security

Preserve offline-first behavior, conflict handling, backup/restore, encryption,
forward migrations and updater compatibility. Use synthetic data and verified
disposable profiles for tests that may write data. Keep public and developer
update authority and signing material separate. Preserve legacy release
classification compatibility during the signed-feed migration.
Follow subsystem safety tests and existing security and manual gates.

### I. Integrate and release deliberately

Inspect Git and worktree state, preserve unrelated work and isolate concurrency
as needed. Follow branch, PR and CI rules. Review the diff and use understandable
commits. Publication and Experimental-to-Stable promotion require explicit
authorization and the applicable release gates. Preserve branch protections.

Use [TDAT Release Manager](DEVELOPER_AUTOMATION_TOOLKIT.md#release-manager)
for deterministic planning, evidence inspection, simulation, artifact inventory
and handoff. For app promotion, the owner authorizes the reviewed candidate
by merging the exact protected Stable PR in GitHub after the required evidence
and CI pass. Public publication and deployment each require separate explicit
owner authorization. Signing environment approval applies to its signing job.
A TDAT simulation or local inventory carries no production authority. A
tooling-only PR may use normal protected integration when explicitly authorized
and independently shown to exclude app release changes.

### J. Review independently when warranted

Review your own diff for routine changes. Get independent review where a
required gate or material safety risk warrants it. Keep required sign-off
pending until obtained. Any supported agent can implement and verify a change.

### K. Spend context and compute on evidence

Use bounded discovery and verification. Prefer existing evidence and
automation. Diagnose before retrying. Avoid duplicate reports, speculative
verification and idle monitoring.

### L. Stop and hand over owner-dependent work

Finish independent work first. When progress requires the owner, stop
polling and give the exact action and link. Record the blocker and enough
state to resume in the existing PR, receipt or Progress entry.

## Worktree lifecycle

Check Git status before editing. Inspect worktree registrations when choosing
a baseline or creating a checkout. Reuse an appropriate checkout when safe.
Preserve unrelated changes and processes.

Review the diff and commit only task changes when integration is authorized.
Before removing a task checkout, verify its work is on a durable ref and
preserve needed evidence, unique commits, uncommitted work and user data.
Remove eligible linked checkouts without force. Leave unrelated worktrees
alone. Mention an outstanding checkout or local-only commit when it affects
the next step. Use the [Governance report check](TESTING.md#governance-checks)
when a formal closure report has been requested.

## Definition of Done

- The requested outcome works through its normal entry points, with
  compatibility and safety preserved.
- The diff was reviewed and relevant checks passed or have matching evidence.
  Required critical checks and applicable CI or release gates passed.
- Relevant instructions are current. The owner knows what to try or what
  remains blocked, when applicable.
