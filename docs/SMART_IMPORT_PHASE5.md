
# Smart Import Phase 5 release-readiness assessment

The subsequent [TDAT application automation](APPLICATION_AUTOMATION.md)
checkpoint exercises the unresolved portable Calendar boundary. The results
below describe the Phase 5 acceptance matrix.

**BLOCKED ON OWNER ACTION.** Phase 5B passed portable upgrade and rollback.
The [Phase 5B handover](SMART_IMPORT_PHASE5B.md) tracks remaining release
gates and exact resume procedures. Verification
used the isolated Smart Import worktree and synthetic fixtures only. Local
Experimental tracking and a direct remote reference check both identified
`4b5e36065eb3dc29b11e0aa47d04e71c58f98cd6` as the Experimental head. It
matches the merge base of the Phase 5 checkout, which started at `080c6ff`.
Repeat that comparison immediately before integration. SQLite schema 30,
Sync wire schema 29 and the default-off feature gate were preserved.

## Verification matrix

| Boundary | Result | Scope and evidence |
| --- | --- | --- |
| Protocol and public resources | PASS | Windows host production decoder and corpus, all eight examples, exact cap outcomes and independent JSON Schema validators. See the [ledger](TEST_RUN_LEDGER.md#smart-import-phase-5-2026-11-30). |
| Draft and Apply | PASS, host | Real SQLite checks for premature writes, late authorization, rollback of multi-table writes and journal, receipt replay, damaged draft recovery and migration. Includes stale/repeated confirmation and deterministic injected faults. |
| App Lock and replacement | PASS, host | Host intake with bytes, a revoked read, malformed input preserving the existing draft, explicit replacement, and a deterministic late transaction barrier. Native file-queue, provider and lock timing remain open. |
| List, Calendar and accessibility | PASS, targeted host. Broader cases NOT RUN | Shared preview, rename, Calendar projection, lock closure, compact case-insensitive search and 150% text with a simulated keyboard. Native Day/Week/Month gestures, custom themes, keyboard navigation, actual IME, TalkBack and the complete candidate journey remain open. |
| Windows file delivery | PASS, host and portable cold/warm | The enabled Release portable handled a Unicode/space path and warm single-instance routing. Both produced a durable draft and empty planner/receipt state. Native runner cleanup passed. Explorer picker/drop, registry, uninstall and native pointer remain open. |
| Android delivery and lifecycle | PASS, host and debug artifact inspection. Runtime BLOCKED | Both enabled debug and matching test APKs are staged, aligned and manifest-checked. ADB reported no connected device. URI delivery, App Lock timing, grant revocation, activity/process recreation and OEM provider behavior still need native evidence. |
| Interruption | PASS, Windows portable restart and synthetic host | Forced exit preserved the editing checkpoint and zero planner writes. A newly visible portable window accepted routed activation and preserved the same draft identity. Full reopened-UI editing, kill-before-commit and kill-after-commit remain open. |
| SQLite migration and rollback | PASS, host and staged portable. Installer and Android upgrades NOT RUN | Native consent, schema-29 backup, retained data, restored-copy rollback and older main and companion binary refusal passed in Phase 5B. Installer and Android signed upgrade remain open. |
| Standard and Private Sync | PASS, synthetic; real pairing owner-dependent | Production codecs exchanged imported data between two local SQLite profiles. Checked wire schema 29, complete incoming group application, parent/checklist/session preservation, no replay duplication and local-only receipt. Real OAuth, existing remote protection and mixed-version packaged peers remain open. |
| Feature gating | PASS, source, host and Windows enabled portable | The default-off compile and release configurations passed host checks. The enabled Windows Release portable exercised argv delivery. Disabled packaged behavior and installed associations remain open. |
| Performance | PASS, host. Native Profile traces NOT RUN | Three disposable profiles per valid fixture. One rejection probe per oversized fixture. Measurements below. |

## Corrections and prevention

- **High, authorization.** An App Lock revocation during the two post-Apply
  Sync bookkeeping writes could arrive after the last access check. The
  independent reviewer identified the gap. A Drift interceptor paused the
  final Sync write and reproduced a successful commit after revocation.
  The final guard now runs at the outer transaction handoff, after Sync
  bookkeeping. The regression requires an authorization error and checks
  every persisted table and the local receipt after rollback. Guarded
  Apply also rejects nesting inside an existing transaction or Sync read
  snapshot, because that would move the review away from the commit it
  authorizes. Once the guarded handoff is accepted, later locks cannot
  recall the database commit.
- **Low, responsive search.** Flutter's inline field label competed for
  the compact panel's available width. The regression observed a real
  rendered overflow at 320 dp and 150%. The shorter “Search tasks” label
  uses the existing titled Unscheduled panel for context. The test checks
  rendered fit, verifies filtering with uppercase input and captures the
  two task rows under a simulated keyboard. Layout tokens, text scaling and
  the existing field remain in use.

The earlier failing host run also exposed a widget harness issue: both
steps of the replacement confirmation need real asynchronous I/O in the
test. The correction is in the test harness. Malformed input preserves
the saved draft identity and revision. Cancel keeps the old draft and an
explicit destructive confirmation replaces it without writing planner
rows or a receipt.

## Host performance

Windows 11 test host, Flutter 3.47.7 and Dart 3.13.5. Each valid run used
a separate temporary SQLite profile. The deterministic seed was 42.
Times are milliseconds, median and observed range, from three samples
within one Flutter host process. Timings exclude UI layout/raster,
native file delivery, and the parser worker-isolate dispatch. The
process-wide cumulative maximum RSS was approximately 233 MB.

| Items | Input bytes | Decode and normalize | Create and persist draft | Recover draft | Apply transaction |
| --- | ---: | ---: | ---: | ---: | ---: |
| 25 | 3,449 | 4.5 (2.7–95.4) | 12.3 (9.0–31.7) | 14.2 (9.2–29.3) | 61.2 (50.6–132.8) |
| 100 | 13,852 | 5.6 (4.2–7.4) | 17.3 (12.0–21.8) | 32.0 (24.8–40.8) | 204.7 (161.5–274.3) |
| 250 | 35,172 | 7.3 (7.0–11.1) | 17.3 (15.5–19.6) | 47.0 (44.8–57.0) | 329.7 (289.1–365.8) |

The 500-, 1,000- and 5,000-item fixtures were rejected. At 250 items the
median read was 1.0 ms, semantic validation 5.0 ms, Undo 54.8 ms and Redo
60.7 ms. The log preserves the per-sample values. These are descriptive
measurements. Use isolated Windows and Android Profile runs to collect
UI/raster frames and search, navigation, scrolling and drag latency. Retain
all five production caps pending those traces and examples of full courses.
A 250-item course budget includes the category, project, sections,
lectures, checklist groups/items, events and sessions. Seed 42 fits 164
lectures in 21 sections with 21 checklist groups, 21 checklist items,
21 sessions, a category and a project. It uses 455 references. Direct links and
each dependency edge consume the independent 1,000-reference budget.
The [exact counting rules](SMART_IMPORT_VERIFICATION.md#fixture-selection-and-resource-limits)
also cover raw bytes, JSON nesting and values.

## Artifact status and release-agent handoff

The verification-only Windows portable ZIP and setup executable are under
`.buildlog/phase5/verification-only/`. Their source is
`b28e2c67c0e9b5368a3658ae590e9a657fe80cae`, with `-SmartImport`,
Drive disabled and build `1.0.19-beta.30+53` unchanged. The package hashes,
EXE and AOT receipt are in `windows-artifacts.json`. Generic artifact
verification inspected nine binaries and passed. The installer compiled
for the enabled configuration and remains uninstalled.

- Windows portable argv receipt
  `.buildlog/verify/smart-import-windows-74a19769b23640849176ef2bf879815e/result.json`.
  The initial harness left companion children holding disposable SQLite
  handles. The corrected harness terminates the launched process tree,
  and the rerun verified complete cleanup. Earlier test workers were
  stopped by their verified checkout path and parent PID. The first failed
  run's synthetic scratch at `.buildlog/smart-import-kx72chio/` was retained
  after automated review blocked the combined stop and delete command. Phase
  5B verified and removed that exact synthetic directory.
- Windows forced restart receipt
  `.buildlog/verify/smart-import-windows-1c91da5830cb489692db42f6812a2f5a/result.json`.
  Run `./dev runtime windows restart -Scenario smart-import -ApplicationBinary <portable-exe>`.
  The matching Release bundle companion self-test passed in
  `.buildlog/phase5/windows-companion.log`. Phase 5B separately verified
  companion schema protection with published and candidate portable builds.
- Windows portable upgrade receipt
  `.buildlog/verify/smart-import-windows-2ffe0752339f4985998f6b8ad9af1600/result.json`.
  The runner verified the published ZIP digest, created the old profile,
  seeded planner rows, copied and rehashed the candidate, then blocked at
  the migration approval button. Phase 5B resolved this via the Flutter
  child window's MSAA tree. `./dev runtime windows upgrade` runs the
  verified automated procedure.
  Both published Windows archives and their hash records are staged in
  `.buildlog/phase5/previous-v1.0.19-beta.30/`. The prior package is from the [published Beta 30 release](https://github.com/2HIK4/Todorbit/releases/tag/v1.0.19-beta.30).

Both Android verification APKs are under `.buildlog/phase5/verification-only/`.
`android-artifacts.json` binds SHA-256 hashes to `b28e2c6`, the unchanged
version and GitHub Debug configuration. The compiled app alias is enabled
with the vendor MIME. Its fixture provider is absent from the app APK and
present in the matching test APK. TDAT Android package inspection passed,
including the alignment check. Runtime is BLOCKED until an authorized
16 KiB emulator is provided. The launcher will only install where both app
packages are absent. The published Beta 30 x64 APK is staged under
`.buildlog/phase5/previous-v1.0.19-beta.30/` with its verified SHA-256 and
publisher certificate fingerprint for the future signed upgrade.

The following gates apply before publication. A planned subjective visual
review after publication is separate from the required functional and
accessibility acceptance for the candidate.

1. Confirm Experimental still descends from the recorded base. Integrate
   via the reviewed branch procedure and regenerate exact-source CI,
   package hashes and platform receipts against the integrated source.
   Keep the stable/default build disabled and pass `-SmartImport` to both
   approved prerelease build scripts. Verify the actual enabled/disabled
   assets and their debug-only entry-point exclusions.
2. Follow the [Windows preparation](SMART_IMPORT_VERIFICATION.md#preparation-and-sequence-for-the-verification-phase)
   with an isolated Sandbox or Windows 11 guest. Use the previous published
   portable and installer with a populated synthetic profile, stage an
   independent profile backup, then run the exact candidate upgrade.
   Compare persisted tasks, groups, dependencies, sessions, events and
   Sync metadata before and after, then verify the receipt table/index,
   companion compatibility, Explorer registration and uninstall. Repeat
   disabled and portable variants in fresh guest snapshots. For rollback
   use a verified pre-upgrade snapshot with the older binary. Do not open
   the migrated schema-30 profile in a schema-29 binary as a rollback
   strategy.
3. Stage a dedicated 16 KiB Android emulator with no Todorbit packages or
   personal accounts. Use the documented debug fixture pair for the native
   URI harness with both SHA-256 values. On a separate disposable 16 KiB
   device or AVD, install the previous signed APK and upgrade to the
   matching-signer exact candidate. Keep signer, version-floor, app
   identity and APK alignment evidence. Complete URI grant revocation,
   picker disposal, activity and process recreation, and OEM provider
   cases. Resume the staged debug URI suite with the following command from
   the Smart Import checkout. Substitute the serial of the dedicated empty AVD.

   ```powershell
   $a = Get-Content .buildlog/phase5/verification-only/android-artifacts.json -Raw | ConvertFrom-Json
   $root = '.buildlog/phase5/verification-only'
   ./dev runtime android all -Scenario smart-import -Device emulator-N -CandidateApk "$root/Todorbit-verification-only-app-github-debug.apk" -CandidateSha256 $a.mainSha256 -FixtureApk "$root/Todorbit-verification-only-github-debug-androidTest.apk" -FixtureSha256 $a.fixtureSha256
   ```

   Follow the [Android release requirements](ANDROID_RELEASE.md) for the
   separately signed upgrade candidate.
4. Use owner-controlled test Drive workspaces with authorized test
   credentials. Pair two synthetic clients under Standard Sync, import a
   course, assert the peer sees the expected complete graph with no
   duplicated operations, then repeat with Private Sync and a test
   recovery code. For mixed versions, use the previous supported client
   against the new wire-29 client. Exercise restore, changed bindings,
   existing remote data protection and receipt uncertainty. Keep tokens
   and recovery material out of evidence. See [Sync procedure](GOOGLE_DRIVE_SYNC.md)
   and the [release gates](RELEASE.md).
5. Reuse matching host results where TDAT allows it. Re-run authorization,
   migration, compatibility and runtime evidence on the exact integrated
   candidate. Complete the full import journey on both available target
   platforms, including edit, reschedule, Undo/Redo, close/recover, Apply,
   and verify every persisted entity and receipt.
