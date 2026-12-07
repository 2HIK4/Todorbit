# Development storage maintenance

Generated directories are not all disposable. `.buildlog/`, `build/` and
`.dart_tool/` have also been used for isolated profiles, release archives,
temporary source changes and diagnostic evidence. Git ignore rules establish
tracking policy, not permission to delete their contents.

Use this procedure for the storage steps in the
[mandatory worktree lifecycle](TODORBIT_ENGINEERING_PROTOCOL.md#worktree-lifecycle).
The protocol owns checkout disposition and final report requirements.

## Retention policy

- Retain concise command/source/artifact receipts, checksums, failure diagnostics,
  fixture recipes and accepted screenshots with the associated task ledger.
  Keep evidence for unresolved defects until their investigation is complete.
- Keep one complete, hash-verified offline package set for each published version
  needed for supported upgrades or historical regression work. Keep private Play
  bundles private. Publication alone does not replace an offline archive.
- Preserve signing/OAuth configuration, secrets, profiles, databases, backups,
  recovery files, fixtures, golden baselines, skills and any uncommitted work.
  A disposable test profile still needs an explicit ownership/purpose check.
- After a task is complete, review its compiler scratch directories, extracted
  duplicate packages and temporary SDK copies. Remove only confirmed reproducible
  artifacts after checking active processes and preserving the associated evidence.
  Thirty days is a review interval, never an automatic deletion deadline.
- Reuse pinned SDKs, dependency caches and persistent isolated checkouts instead
  of downloading or copying them for every task. Review before adding another
  toolchain. Keep at least one usable installed toolchain and the dependencies
  needed for the current project. Cache removal can require recompilation or
  downloads; it is not a routine verification step.
- Use `.buildlog/verify/<task>/` for receipts/logs and clearly separate `packages/`,
  `profiles/` and `scratch/` within new task folders. Record when a task finishes
  and which artifacts may be regenerated. Keep source experiments in Git branches
  or registered worktrees, with ownership recorded.
- Review storage monthly and after release publication; investigate `.buildlog/`
  above 10 GiB or a new task's scratch above 2 GiB. These are review triggers,
  not quotas or deletion rules. CI's existing 14-day artifact retention is
  separate from the durable local release/evidence archive.

## Safe manual procedure

1. Check status, registered worktrees, current Progress checkpoint and relevant
   release/test ledgers. Inspect active compiler, emulator, packaging and app
   processes. Do not terminate unrelated processes or touch external caches.
2. Make one read-only metadata inventory using native Windows enumeration or
   Python `os.scandir`; do not follow any reparse point. Record bytes/files,
   errors and skipped links. Reuse that manifest for grouping and classification
   instead of rescanning the USB volume for every question. Report logical bytes
   separately from volume free space; sparse emulator disks can differ greatly.
3. Classify explicit paths as disposable, preserve or uncertain. Check contents
   and provenance even if ignored. Preserve unknown items; document what would
   establish their ownership or reproducibility later. Save the deletion plan
   and baseline identities before deleting.
4. Resolve each target beneath its authorized repository or linked checkout root.
   Check its ancestors and contents
   for reparse points. Use literal Windows paths and bounded batches. Never use
   `git clean -fdx`, whole-folder `.buildlog` removal, permission changes or a
   data reset as cleanup. Leave locked or changed files for investigation.
5. Record removed paths/bytes and failures. Confirm tracked files, protected
   artifacts, configuration and tool discovery remain intact. Use targeted checks
   for maintenance edits; do not rebuild unchanged applications to validate
   removal of reproducible compiler outputs. Run `git diff --check` and record a
   compact checkpoint. Rebuild only when actual development needs the outputs.

## Performance

The [2026-11-03 measurements](SMART_SYNC_VERIFICATION.md#buildtest-slowdown-findings-and-scoped-corrections)
identify USB StoreJet D metadata/durable-write latency and overlapping heavy
processes/RAM pressure. Prefer existing protected C NVMe build/temp contexts for
heavy verification when available, run compilers/emulators/Sandbox sequentially,
and retain their source/artifact identities in repository receipts. External
contexts and global SDKs require their own explicit cleanup authorization.
Storage reduction is not proof of a build speedup, a disk fault or antivirus
interference. Do not change security settings to address unproven causes.

See the [2026-11-04 cleanup receipt](STORAGE_CLEANUP_2026_11_04.md) for the measured
inventory, reviewed deletion scope, preservation checks and remaining work, and
the [2026-12-07 worktree cleanup receipt](WORKTREE_CLEANUP_2026_12_07.md) for
the subsequent repository worktree audit, recovery branches and cleanup.
