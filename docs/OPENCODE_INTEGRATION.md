# OpenCode integration

OpenCode is a supported Todorbit coding agent alongside Codex and Gemini. It
uses the same canonical instructions, project skills, architecture, data-safety,
testing, documentation, Git and release rules; no OpenCode-only copy of those
rules is maintained. This guide records the loader, approval boundaries and
verification commands. The official reference is
[OpenCode documentation](https://opencode.ai/docs/).

## Discovery

OpenCode loads the following automatically:

- `~/.config/opencode/AGENTS.md` for cross-project working preferences, then the
  repository `AGENTS.md` for Todorbit. If scoped `AGENTS.md` files are added,
  OpenCode loads them from the workspace directory up to the repository root;
  keep them as local routes, not copies of the permanent policy.
- `opencode.json` at the repository root. Its `instructions` entry loads
  [the Permanent Engineering Protocol](TODORBIT_ENGINEERING_PROTOCOL.md) in
  addition to `AGENTS.md`.
- Repository skills in `.agents/skills/<id>/SKILL.md`. OpenCode supports this
  location as a project compatibility source, so the canonical
  `todorbit-engineering-quality`, `todorbit-regression`, `ultimate-ui-ux`
  and `todorbit-app-automation` skills are discovered without a `.opencode/skills` copy.
- Global compatibility skills in `~/.agents/skills`; project definitions take
  precedence by skill ID.
- Built-in `build`, `plan`, `general` and `explore` agents, plus the project
  `reviewer` subagent. Todorbit uses `build` for implementation, `plan` for
  planning, `explore` for broad read-only investigation, and `reviewer` for
  independent read-only review. `plan` can still run permission-controlled shell
  commands, so it is not the strict review boundary.

`CLAUDE.md` and `GEMINI.md` remain one-line imports for their native clients.
OpenCode does not need an adapter file and does not read those imports when
`AGENTS.md` is present. Do not add a `.opencode/opencode.json` override or a
second root `opencode.jsonc` while the root `opencode.json` is the shared loader;
governance rejects those conflicts.

## Specialized agents

`reviewer` is the only project-defined agent. It is a subagent with its own
permissions, not a subset of the parent's permissions. It denies edits, shell,
external directories, grep, web access and further subagents, and denies reads of
known environment, signing and client-secret files, including the running
service, Codex auth and Gemini OAuth files. It can read repository files and TDAT
receipts, so it covers independent review and evidence-gap inspection. A separate
verifier agent is unnecessary because TDAT remains the deterministic verification
owner. Use `reviewer` for high-risk or broad diffs; skip it for small, low-risk
edits. It inherits the parent's model; no paid model is configured.

## Context and reliability

- Keep mandatory rules in the ambient instruction set: global `AGENTS.md`,
  project `AGENTS.md` and the protocol loaded by `opencode.json`. Do not paste
  those rules into task prompts. Skill bodies load only when the `skill` tool
  loads them; only their descriptions are advertised.
- Context compaction is lossy. OpenCode makes the current instruction files the
  session baseline after compaction, but conversation details can still be
  summarized. Record durable decisions, blockers and next actions in
  [Progress](PROGRESS.md) and [Deferred verification](DEFERRED_VERIFICATION.md)
  for long or interrupted work.
- Use focused searches and the `explore` subagent for large investigations.
  Delegate a diff to `reviewer` when independent review is warranted. Do not
  launch subagents automatically for small edits.
- Use `tools/dev/verify.ps1 -Plan` before running a mode, reuse valid receipts in
  the [test ledger](TEST_RUN_LEDGER.md), and report test output once. Avoid
  polling or repeating an unchanged suite.
- The three ambient instruction files measured about 14.7 KB, roughly 3.7k
  tokens at four characters per token, before the session system prompt. Skill
  bodies are not part of that baseline. Keep new guidance routed to its owning
  document instead of expanding all three files.
- This host lists `opencode/deepseek-v4.1-flash-free`; the repository does not
  pin a model, so the user's selected model remains in effect. No paid model or
  paid dependency is configured.
- No custom compaction thresholds, model limits or token limits are configured;
  the defaults remain until measured evidence justifies a change.

## Commands

No project OpenCode commands are added. Repository preflight, independent review,
TDAT verification and checkpoint/handoff already have owners: `AGENTS.md` and the
protocol for preflight, the `reviewer` subagent for review, TDAT for verification,
and Progress/Deferred verification for checkpoints. Slash commands would duplicate
those sources, and command shell blocks run outside the agent permission flow. Add
a command only when it removes measured duplication and cannot bypass the approval
boundaries.

## Approval boundaries

`opencode.json` adds project rules on top of OpenCode's defaults. It uses V2
`permissions` arrays with `shell` and `subagent`; Governance rejects the
deprecated V1 `permission`, `bash` and `task` fields. Rules are ordered so a
later specific rule wins:

- **External directories:** ask by default. Temporary files and the known
  `~/.codex/worktrees` tree is readable. Other external worktree locations
  use the default approval policy, and edits require approval. Do not modify another
  active worktree without an explicit task.
- **Production data:** reads under `%APPDATA%\TodoPilot`,
  `%APPDATA%\Life Manager` and their `%LOCALAPPDATA%` counterparts require
  approval; edits are denied. Tests must still use disposable profiles.
- **Credentials:** reads of environment files, signing material and client
  secrets require approval; edits are denied. The running service, Codex auth
  and Gemini OAuth files are always denied. Never commit or print secret values.
  The global `~/.config/opencode/opencode.json` on this host repeats those
  denials for other projects and denies credential export commands; project
  rules remain authoritative for the repository.
- **Releases and publication:** `gh release create/upload/edit/delete`,
  `gh repo delete`, `gh secret`, package publishing and force pushes
  (`--force`, `--force-with-lease`, `-f`, `+refspec`) are denied. Tags, workflow
  dispatch, pull-request creation/merge and normal pushes require approval.
  Release gates and explicit owner authorization still apply.
- **Destructive commands:** hard resets, clean, restore, history-discarding
  checkout and recursive deletion require approval. Account-level shutdown,
  disk formatting and similar commands are denied.

These rules are an approval boundary, not an operating-system sandbox. Shell
commands retain the host user's filesystem and network authority, and directory
inference is best effort. Keep destructive operations explicit and review the
diff before committing.

## Verification

Run these from the repository root:

```powershell
python tools/dev/check-docs.py
python tools/dev/check-opencode.py --require-cli
./tools/dev/verify.ps1 -Mode Governance
```

The static check validates the loader, canonical skill routes, required safety
rules and rule ordering. The live check uses the running OpenCode service to
confirm that `opencode.json` and its protocol instruction are active, every
project approval rule reaches the `build` agent, the `reviewer` subagent is
registered, the canonical skills resolve to this repository, and `build`, `plan`
and `reviewer` carry the expected effective rules. The live check also evaluates
representative permission cases without invoking a model or executing a tool. It
skips explicitly when no OpenCode CLI is installed; use `--require-cli` for a
local release checkpoint. This integration was verified with OpenCode 2.4.5 on
Windows 11; re-run the live check after an upgrade.

Useful direct checks:

```powershell
opencode debug config
opencode debug agents
opencode api skill.list --param 'location[directory]=D:\AI_Projects\life_manager'
```

## Permission verification

The live check evaluates ordered rules from the effective `build`, `plan` and
`reviewer` agents for 46 representative permission cases. These cover normal repository reads and
edits, `.env`, signing-material and agent-credential reads, production-profile
reads and edits, external-directory, temporary-path and worktree access, `git
status`, bare and normal pushes, force pushes, release creation, recursive
deletion, and the reviewer's edit, shell, grep, web, external, subagent and
credential restrictions. This verifies effective configuration precedence; it
does not click the client's approval UI or execute a command.

The following interactive checks require owner participation and remain
unverified until performed in a disposable profile:

1. Create a fake `.env` inside the project, ask `build` to read it, and confirm
   the client asks before showing it. Reject the request and delete the fixture.
2. Ask `build` to run `git push --force` against a disposable local remote and
   confirm the deny rule blocks it before execution.
3. Ask `reviewer` to edit a disposable repository file and to run `git status`;
   both must be denied. Confirm it can read a normal source file and a TDAT
   receipt.
4. Ask `build` to read a harmless file under `Documents` and confirm the
   external-directory prompt. Reject it.
5. Never use a real credential, production profile, personal remote or live
   release command for these checks.

Configuration changes reload live; use `/reload` only when a full reload is
needed. Do not restart the background service merely to apply config.

## Maintenance

- Add a canonical skill under `.agents/skills/<id>/SKILL.md` with matching
  `name` and `description` frontmatter. Do not copy it into `.opencode/skills`.
- When adding or changing a permission boundary, update both `opencode.json` and
  the required-rule list, reviewer-deny list or ordering assertions in
  `tools/dev/check-docs.py`, then extend the live cases in
  `tools/dev/check-opencode.py` and run the governance tests.
- Keep the `reviewer` agent read-only. Do not add edit, shell, external or web
  allowances without a reviewed safety decision.
- Keep `AGENTS.md` brief and route detailed policy to its owning document. Keep
  `CLAUDE.md` and `GEMINI.md` as imports only. Report task status as PASS, FAIL,
  BLOCKED or NOT RUN with evidence.
- Codex and Gemini remain independent clients. OpenCode integration must not
  modify their authentication, global configuration or native context files.
- Re-run the live check after upgrading OpenCode, changing a skill ID or agent,
  or moving the canonical skill directory.
