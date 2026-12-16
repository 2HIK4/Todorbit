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
- Global compatibility skills in `~/.agents/skills`; the canonical `.agents/skills`
  definitions remain the shared Todorbit collection for OpenCode and Codex.
  Project permissions deny `local-*`, so conflicting OpenCode-only local skills
  are hidden from the model and cannot load. Useful generic skills remain
  available unless an owner explicitly changes that policy.
- Built-in `build`, `plan`, `general` and `explore` agents, plus the project
  `reviewer` subagent. `default_agent` is `build`: Build edits files, while Plan
  explores and plans without editing ordinary project files and remains useful
  only when read-only planning is requested. Todorbit uses `explore` only for
  large read-only investigations where delegation is worth the extra context,
  and `reviewer` for warranted independent review. `plan` can still run
  permission-controlled shell commands, so it is not the strict review boundary.
- Two host-global MCP servers, `browse` and `local_v2`, are disabled for this
  project by explicit `disabled: true` entries under `mcp.servers` in
  `opencode.json`. A project server definition replaces the global object, so
  the disabled entries carry placeholder commands rather than host-specific
  paths. OpenCode does not connect these servers or advertise their tools while
  disabled. To use one explicitly, temporarily replace its placeholder command
  with the local server command (plus any required `cwd`/`environment`) and set
  `disabled` to `false`; revert afterward. Do not modify global configuration or
  global skills. No paid model or reasoning variant is pinned in repository
  configuration.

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
- Keep single-agent execution as the default. Use `explore` only for a large
  read-only investigation where the parent would otherwise load many files, and
  use `reviewer` only when independent review is warranted. Subagents duplicate
  ambient instructions and tool schemas and start with cold caches; do not launch
  them automatically for routine edits. Load relevant canonical skills on demand
  and use the lowest capable reasoning effort, reserving High for complex or
  high-risk work.
- Use the public launcher `.\tools\dev\dev.ps1` in PowerShell: preview with
  `verify <mode> -Plan`, execute the selected scope, and add `-Json` for one
  compact summary containing status, scope, evidence reuse, receipt/log paths and
  failure recovery pointers. Full diagnostic logs and existing exit codes remain
  intact. Reuse valid receipts in the [test ledger](TEST_RUN_LEDGER.md), and
  report test output once. Avoid polling or repeating an unchanged suite.
- Keep the ambient instruction set limited to the three loaded instruction files:
  global `AGENTS.md`, project `AGENTS.md` and the protocol. Do not add stale byte
  counts here; measure the actual files when evaluating instruction size. Skill
  bodies are not part of that baseline. Route detailed guidance to its owning
  document or canonical skill instead of expanding all three files.
- The repository does not pin a model or variant; manual selection remains in
  effect. Use paid `deepseek/deepseek-flash` with `high` reasoning for complex or
  high-risk implementation and lower variants only when the task allows. Preserve
  session continuation (`--continue`/`--session`) and automatic provider caching
  when useful. Do not enable prompt-cache warming by default.
- No custom compaction thresholds, model limits, warming or tool-output limits
  are configured; OpenCode defaults remain until measured evidence justifies a
  change. The project-level skill and MCP hiding above is separate from those
  runtime defaults.
- Use the [development efficiency benchmark plan](DEVELOPMENT_EFFICIENCY_BENCHMARK.md)
  for the bounded four-session baseline/optimized comparison. It uses existing
  OpenCode telemetry and TDAT evidence; future Low-versus-High and subagent
  evaluations remain unapproved until measured evidence exists.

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
.\tools\dev\dev.ps1 verify governance
```

The static check validates the loader, canonical skill routes, required safety
rules, project skill/MCP restrictions and rule ordering. The live check uses the
running OpenCode service to confirm that `opencode.json` and its protocol
instruction are active, Build is the default agent, every project approval rule
reaches the `build` agent, the `reviewer` subagent is registered, the canonical
skills resolve to this repository, conflicting `local-*` skills and the
project-disabled MCP servers are hidden or disabled, and `build`, `plan` and
`reviewer` carry the expected effective rules. It also evaluates representative
permission cases without invoking a model or executing a tool. It skips
explicitly when no OpenCode CLI is installed; use `--require-cli` for a local
release checkpoint. This integration was verified with OpenCode 2.5.1 on
Windows 11; re-run the live check after an upgrade.

Useful direct checks:

```powershell
opencode debug config
opencode debug agents
opencode api skill.list --param "location[directory]=$PWD"
opencode api mcp.list --param "location[directory]=$PWD"
```

`skill.list` is the registry view; effective agent permissions determine what is
advertised at a model step. A temporary session in this repository confirmed
that its raw context contains no `local-*` skill descriptions and no `browse` or
`local_v2` tools or instructions. The live check verifies the effective rules and
MCP disabled states without creating sessions.

## Permission verification

The live check evaluates ordered rules from the effective `build`, `plan` and
`reviewer` agents for 49 representative permission cases. These cover normal repository reads and
edits, `.env`, signing-material and agent-credential reads, production-profile
reads and edits, external-directory, temporary-path and worktree access, `git
status`, bare and normal pushes, force pushes, release creation, recursive
deletion, `local-*` skill hiding, and the reviewer's edit, shell, grep, web,
external, subagent and credential restrictions. This verifies effective
configuration precedence; it does not click the client's approval UI or execute
a command.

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
  `name` and `description` frontmatter. Do not copy it into `.opencode/skills`
  or create a second Todorbit skill collection. Keep project-only hiding for
  `local-*` skills and the disabled MCP server entries synchronized with the
  static and live governance checks.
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
