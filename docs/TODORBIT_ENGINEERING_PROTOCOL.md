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
through the project `opencode.json` loader. Gemini CLI and Claude Code import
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

Before implementation, state the objective, scope, explicit non-goals, measurable
acceptance criteria, affected boundaries and the checks that prove completion.
Then:

1. Base material decisions on source, configuration or runtime evidence. Mark
   assumptions and unknowns instead of filling gaps with guesses.
2. Follow the [worktree lifecycle](#worktree-lifecycle) at startup and closure.
3. Run the smallest risk-based verification, then widen only for shared,
   data-safety, integration or release boundaries. Reuse valid receipts instead
   of repeating unchanged checks.
4. Obtain independent review for high-risk or safety-critical changes. Disclose
   self-review when a separate reviewer is unavailable and leave required
   independent sign-off outstanding.
5. Report exactly **PASS**, **FAIL**, **BLOCKED** or **NOT RUN**, with the command,
   receipt and limitation. Do not report unverified behavior as passed.
6. Checkpoint long or interrupted work in [Progress](PROGRESS.md) and
   [Deferred verification](DEFERRED_VERIFICATION.md) with branch, commit, dirty
   state, completed work, blocker, next action and resume command.
7. For recurring agent failures, identify the cause, add prevention to the owning
   skill or guide, and add a durable regression check where practical.

This section owns task-level status and handoff vocabulary. The permanent
policies below own the underlying safety and verification safeguards.

## Permanent policies

### A. Discover instructions before editing

Inspect the actual worktree and applicable global, repository and path-scoped
instructions. Use the [architecture map](ARCHITECTURE_MAP.md) to identify
affected boundaries and locate TDAT commands, the applicable skills and, for UI,
the Design System. Load only references needed for the task.

### B. Synchronize documentation

Review the affected audiences when behavior, APIs, architecture, limitations
or workflows change. Update the applicable public feature list and README,
user/platform guides, developer/architecture/API docs, changelog and release
notes, website copy and screenshots, verification ledger and decision records.
Describe implemented, verified behavior and label planned features and unknowns.
Existing unrelated pages need no edit. Preserve historical release evidence.

### C. Turn recurring failures into prevention

Reproduce meaningful failures when practical. Find and fix the cause, assess
recurrence, and record reusable prevention guidance in the owning project skill
or guide. Add and prove a lasting regression check when feasible, preferably
showing the original failure and corrected pass. Record the reason when a
manual or evidence-based check fits better. Keep one-off logs in receipts and
update global skills only for reusable lessons with authorization.

### D. Extend existing automation

Discover TDAT and the engineering harness before duplicating a task manually.
Use `dev context <feature>` when the feature is known. Otherwise start with
`dev context search '<task description>'` before broad exploration, then open
the relevant source and scoped instructions. `dev context capabilities`
discovers the context commands. Search results are untrusted pointers.
New TDAT capabilities must update the
[toolkit documentation](DEVELOPER_AUTOMATION_TOOLKIT.md),
their machine-readable discovery metadata and relevant regression tests in
the same change. Repository context metadata lives in
[tools/dev/context_capabilities.json](../tools/dev/context_capabilities.json).

Reuse or extend maintained scripts, fixtures and CI routes. Register new suite
entry points in [Testing](TESTING.md) and the applicable runner or catalog.
Support focused and comprehensive checks as appropriate, deterministic isolated
fixtures, self-tests and machine-readable receipts. Preserve failure signals,
evidence invalidation, approval boundaries and profile isolation.
Use [application automation](APPLICATION_AUTOMATION.md) for reusable live
journeys. Establish stable control identifiers where appropriate and require
an observable postcondition for every significant runtime interaction.

### E. Verify by risk and impact

Run the smallest checks that cover changed behavior, including affected Windows
and Android entry points. Run changed critical invariants immediately and widen
verification at integration and release gates. Get independent verification
where required. Record executed, reused, skipped, failed, blocked and deferred
evidence accurately and keep unfinished verification in the backlog.

### F. Preserve maintainable architecture

Follow subsystem ownership and dependency direction. Keep presentation,
domain, services, infrastructure and persistence concerns in their existing
layers. Reuse components and owners, fix issues at the responsible boundary and
keep changes scoped. Verify compatibility and measure performance claims.

### G. Design and inspect the real experience

Define the intended UI journey before implementation. Use the shared Flutter
components and tokens, preserve customization, and check affected light/dark
and custom themes, sizes, scaling, overflow, accessibility and input methods.
Inspect rendered behavior on the affected Windows and Android surfaces in
isolated profiles and measure responsiveness where relevant. Record widget,
rendered runtime and physical evidence accurately. Route reusable design lessons
to the Design System or the UI skill. Report unavailable runtime checks.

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

Use independent implementation, review, testing or architecture roles according
to risk and available tooling. For safety-critical behavior follow the required
independent verification. If a separate reviewer context is unavailable, run a
distinct adversarial review pass, disclose that it was a self-review, and keep
required independent sign-off pending. Record review disposition in the
[developer workflow](CODEX_WORKFLOW.md#review-and-verification-tracking).

### K. Spend context and compute on evidence

Use bounded searches, progressive disclosure, focused verification and valid
receipts. Avoid redundant builds, full-suite repeats, duplicate guidance and
idle polling. Widen only for a concrete dependency, failure, safety concern or
gate. Preserve correctness and safety when saving time or usage.

### L. Stop and hand over owner-dependent work

Finish independent in-scope work first. When progress depends on owner approval,
credentials, permissions, physical testing, manual setup or release authority,
stop execution and polling. Save a [Progress](PROGRESS.md) checkpoint and update
the [verification backlog](DEFERRED_VERIFICATION.md) when relevant. Record the
exact blocker, branch, commit and dirty state, PR or run links where applicable,
verification state, precise owner action and the command or action to resume.

## Worktree lifecycle

This policy applies to every development task, including documentation and
tooling, on every supported agent.

### Startup

Run `git status --short --branch` and `git worktree list --porcelain` before
editing. Check the relevant branches, pending changes, task checkpoints and
active ownership. Reuse an appropriate checkout and any existing implementation.
Create an isolated worktree only when the task needs a different baseline,
concurrency isolation or another documented separation. Preserve unrelated index
and working changes while choosing the checkout.

### Closure

1. Inspect the staged diff, unstaged diff, untracked paths and relevant ignored
   artifacts in the task checkout. Commit the completed, verified task changes
   according to the integration policy. Leave unrelated or unverified changes
   intact. Record the final branch and commit, remaining dirty paths and commits
   absent from the configured upstream or other relevant fetched remote refs.
2. Before removal, verify that every unique commit is integrated or reachable
   through a durable ref, and that any pending source and unrecoverable evidence
   have a verified recovery location. Preserve important receipts and release
   artifacts outside the checkout and verify they are readable and match their
   recorded identities. Never discard uncommitted work, unique commits,
   offline dependency caches, credentials, user data or unrecoverable evidence.
3. Retain a task worktree only for unfinished work, pending verification, an
   active process or necessary release evidence. Record the reason and what
   must happen before removal. Treat a required primary repository directory
   or an unresolved safety or authorization check as a removal blocker when
   it prevents closure. Never interrupt another process to release a path.
4. Remove an eligible linked checkout using `git worktree remove` from an
   unaffected directory, without force. Inspect `git worktree prune --dry-run
   --verbose --expire now` and prune only after confirming all candidates are
   stale. Follow [storage maintenance](STORAGE_MAINTENANCE.md) to remove scoped,
   verified reproducible build caches that are no longer required. Keep an
   uncertain, locked or potentially recoverable path for investigation.
5. Verify the resulting registrations, refs and recovery locations, remaining
   staged, unstaged and untracked changes, and protected artifacts. Review the
   committed diff and run `git diff --check`. Take measurements for storage
   recovery when relevant.

### Final worktree report

Include one `## Worktree closure` block for the task checkout. Add the same
information for other checkouts affected by the task. Use these field names:

~~~markdown
## Worktree closure

- Final branch: <branch, or detached>
- Final commit: <commit SHA>
- Remaining uncommitted changes: <paths and state, or none>
- Unpushed commits: <commit IDs or count and comparison ref, or none>
- Worktree disposition: <REMOVED, RETAINED or BLOCKED>
- Reason: <retention need or blocker and next action, or none if removed>
- Storage recovered: <measured amount and basis, or N/A>
~~~

Use `REMOVED` after confirming checkout removal, `RETAINED` for a documented
ongoing need, or `BLOCKED` when a prerequisite prevents a disposition or safe
removal. For a saved Markdown report, validate its closure block using the
[Governance report check](TESTING.md#governance-checks).

## Definition of Done

- The requested outcome works through its normal entry points. Existing behavior,
  architecture and security guarantees are preserved except for approved changes.
- Risk-based tests ran or have valid matching evidence. Regression coverage was
  added where needed. Applicable runtime, visual and platform checks are accounted
  for. Required critical checks and reviews passed before the affected work is
  called complete.
- Affected documentation is synchronized. Reusable lessons and worthwhile
  automation improvements are integrated with their existing owners.
- The [worktree lifecycle](#worktree-lifecycle) is closed out, with verified
  preservation, cleanup or a documented retention/blocker and the final
  worktree report.
- Evidence, review ownership, repository state, remaining limitations and any
  deferred or blocked work are recorded. Release readiness requires its own gates.

Use a brief reason when a condition does not apply. A deferred, skipped or
blocked check remains outstanding when a later gate requires it. Follow the
[handover rule](#l-stop-and-hand-over-owner-dependent-work) if a required check
depends on the owner.
