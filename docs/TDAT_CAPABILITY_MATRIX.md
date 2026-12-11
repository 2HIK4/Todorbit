# TDAT Capability Matrix

Baseline: `2c64927639e175342077bd7ed312f5a061dd205a`

Branch: `codex/tdat-expansion`

Baseline verification: governance PASS (`34` tests).

| Capability | Existing implementation | Maturity | Gap / current work | Priority | Risk | Acceptance |
|---|---|---|---|---|---|---|
| Independent-review correction status | P0/P1 correction implementation | Implemented with remaining release-depth limitations | P0 task, execution, concurrency, evidence, memory and worktree areas corrected; P0-06 adds source-bound local Governance/Changed/package checks, resumable simulation, artifact inventory and preservation plans. Signing, owner approval, Stable compatibility and production execution remain blocked | High | High | Correction diff passes focused release, task, evidence, memory and launcher suites plus governance |
| CLI and command routing | `tools/dev/dev.ps1` | Fully implemented | Preserve backward-compatible syntax | Medium | Low | Existing commands remain operational |
| Environment doctor | `Doctor.psm1` | Partially implemented | Add persistent baseline/repair receipts | Medium | Medium | JSON result, toolchain and lock status |
| Session locks | `Session.psm1` | Partially implemented | Add explicit heartbeat and ownership metadata | High | High | Collision and stale-lock tests pass |
| Execution plans | `Orchestration.psm1` | Partially implemented | Dependency guards and bounded attempts implemented; cancellation/concurrency remain | High | High | Atomic plan state and resumable step updates |
| Development tasks | `Orchestration.psm1`, `dev task` | Partially implemented | Add verification evidence and integration gates | High | High | Lifecycle state persists across interruption |
| Feature context | `Harness.psm1`, `feature_contexts.json` | Fully implemented for curated features | Extend module, symbol, Git and architecture retrieval | High | Medium | Context includes baseline and freshness |
| Repository map | `Harness.psm1` | Partially implemented | Extend direct/transitive and source-test indexing | Medium | Medium | Deterministic JSON topology |
| Impact analysis | `Impact.psm1` | Fully implemented at baseline | Preserve conservative platform/database/governance rules | High | High | Unknown impact fails conservatively |
| Evidence cache | `Evidence.psm1` | Fully implemented for 4 fingerprints | Evidence lookup and explicit acceptance/rejection reasons added | High | High | Changed source/config cannot reuse mismatched evidence |
| Failure diagnostics | `Diagnostics.psm1` | Partially implemented | Exit code, primary error and operational/implementation classification added; signatures and recovery remain | High | High | Concise structured failures preserve raw logs |
| Agent handoff | `Harness.psm1`, `dev handoff` | Partially implemented | Active task state integrated; compact/detailed modes remain | High | Medium | Resume works across sessions and worktrees |
| Test registry | `Registry.psm1`, `registry.json` | Fully implemented | Preserve coverage for generated TDAT tests | Medium | Medium | Registry refresh and validation pass |
| Release tooling | `Reliability.psm1`, `Release.psm1`, update/package commands | Partially implemented | Phase A adds verifier-receipt-bound Governance and Changed gates, source/config/policy fingerprints, monotonic revisions, atomic writes, attempt history and read-only `status`/`doctor`. Package, signing, owner-approval and Stable-promotion gates remain blocked; production publication/signing stay disabled | High | High | Missing, stale, malformed, failed, blocked or mismatched evidence cannot pass; simulation creates no evidence and authorizes nothing; no publication or private-key operation |
| Documentation | TDAT docs and governance checks | Partially implemented | Keep command, matrix and handoff docs synchronized | Medium | Low | Docs checks and governance pass |
| Worktree management | Session, protocol and `Worktree.psm1` | Partially implemented | Ownership and cleanup planning added; destructive cleanup remains withheld | High | High | Never delete dirty, unmerged or active work |
| Engineering memory | `Memory.psm1`, `dev memory` | Partially implemented | Search/list/add verified, hypothesis, authority and historical entries; richer indexing remains | Medium | Medium | Provenance distinguishes verified facts and hypotheses |
| Performance manager | `Benchmarks.psm1` | Partially implemented | Persist baselines and regression thresholds | Low | Medium | Measurements are honest and repeatable |
