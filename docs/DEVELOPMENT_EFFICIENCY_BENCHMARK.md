# Development efficiency benchmark plan

Status: **prepared, not executed**. This plan uses two representative tasks
with one baseline and one optimized session each (four sessions total). Do not
launch paid benchmark sessions until the owner approves the run and its cost
bound.

## Controlled setup

- **Baseline source:** `6c73219e07c7851792a477581e62925dcbf06c5e`.
- **Optimized source:** the commit containing this plan on
  `feature/todorbit-dev-efficiency`; record its exact SHA in the run receipt.
- **Model:** paid `deepseek/deepseek-flash` (DeepSeek V4.1 Flash 1214), variant
  `high`, selected manually. Repository configuration does not pin the model or
  variant.
- **Execution:** fresh OpenCode sessions in isolated Git worktrees of the
  recorded source, one session per run, serial on the same host, with disposable
  profiles and synthetic test data. Use identical task prompts and acceptance
  checks for the paired runs.
- **Scope:** run each task once against baseline and once against optimized
  (Task A baseline, Task A optimized, Task B baseline, Task B optimized). Do not
  mix unrelated work into the sessions.

## Representative tasks

Freeze the exact prompt text, target path and starting commit before the first
session and record them with the session IDs.

1. **Task A — TDAT developer-tooling change.** Add one deterministic,
   read-only field to an existing TDAT JSON report, update its focused Python
   test and toolkit documentation, and keep default human output unchanged.
   - Acceptance: focused Python tests pass; the field has the specified value
     and shape; default output and exit codes are preserved; governance
     documentation checks pass; no unrelated source changes.
2. **Task B — Flutter interface change.** Correct one bounded widget or
   accessibility issue in an existing Todorbit screen with a focused regression
   widget test on the affected shell, including enlarged text where relevant.
   - Acceptance: the focused regression test fails before the fix and passes
     after it; the relevant targeted check passes; no persistence or unrelated
     behavior changes; no overflowing or clipped target control in the test
     viewport.

Before execution, replace the brief wording with the exact task issue, file
paths and observable failure/expected result so both paired runs receive the
same prompt.

## Metrics

Use the owning task, issue, PR or TDAT receipt for engineering evidence. Capture
telemetry only through existing interfaces:

- `opencode stats --cost --json --project .`
- `opencode session export --sanitize <session-id>`
- session context-usage API (`/api/experimental/session/<id>/context/usage`)
- TDAT receipts and logs under `.buildlog/`

Record for each session:

- total cost, uncached input, cached input, cache-hit ratio, output tokens,
  reasoning tokens and final displayed context;
- wall-clock execution time;
- total tool calls, call types, calls before first edit, explicit skill loads,
  subagent calls and tool-output bytes;
- acceptance result, checks run, retries/failures, changed files and diff review
  quality (correctness, scope, test quality and safety preservation).

Use a blind review or fixed rubric for engineering quality. Compare paired
results and totals; do not claim percentage savings from one session. Include
failed or abandoned sessions and all child costs.

## Future evaluations

These are separate follow-ups, not part of the initial four sessions and not
adopted globally without evidence:

- **Low versus High reasoning:** rerun the completed task prompts on the
  optimized configuration with the Low variant. Adopt Low only for task classes
  where measured quality and acceptance remain equivalent and total cost or time
  improves consistently.
- **Native subagent delegation:** compare a single-agent run with a bounded
  delegation (for example an `explore` investigation or independent `reviewer`
  pass) under the same task and model. Include parent and child tokens, cost,
  wall time, re-discovery and handoff overhead. Adopt delegation only when total
  cost or completion time improves measurably or required independence justifies
  it.

Do not add a telemetry database or benchmarking framework; existing OpenCode
export/stats and TDAT receipts are the source of measurement.
