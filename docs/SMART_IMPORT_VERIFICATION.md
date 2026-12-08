# Smart Import TDAT verification

Use [TDAT application automation](APPLICATION_AUTOMATION.md) for isolated Windows
List and Calendar inspection and the native Calendar scenario. See the
[hosted verification checkpoint](SMART_IMPORT_PHASE5B.md#hosted-android-verification-2026-12-01)
for current guest, remote Android and protected signing routes.

For the published Experimental packages, see the [Beta 31 publication record](TODORBIT_BETA_31_CANDIDATE.md). Phase 4 added reusable automation for the opt-in importer. Phase 4
establishes the harnesses. The [Phase 1–3 manifests](proposals/SMART_IMPORT_ARCHITECTURE.md)
remain the acceptance inventory. See the [Phase 5 assessment](SMART_IMPORT_PHASE5.md)
for tested scenarios and outstanding release gates.

## Commands and evidence

Run from the Smart Import checkout in PowerShell. Start with `./dev doctor`
and `./dev context smart-import`. Host Flutter suites need the locked
workspace dependencies and the standard TDAT toolchain. Use `-Plan` to see
the exact commands, and `-Resume` for an interrupted identical scope.
TDAT writes `.buildlog/verify/<run>/result.json` and bounded per-step logs.
Match the receipt to the Git source and input. A failed step leaves subsequent
steps outstanding. Platform commands report blocked prerequisites separately.

| Scope | Command | Evidence and prerequisites |
| --- | --- | --- |
| Toolkit | `./dev self-test` or `./dev verify feature smart-import-runtime-self` for native reader negatives only | Registry, fixture hashes and native reader negative controls alongside existing TDAT self-tests. Run with Dart and Python on PATH. |
| Quick | `./dev verify feature smart-import-quick` | Parser smoke, production diagnostics, public examples and fixture generator. No build. |
| Protocol | `./dev verify feature smart-import-protocol` | Parser, official examples, corpus and fixture/validator analysis. Run `python -m pip install -r tools/smart_import/requirements.txt` in a Python environment selected for TDAT, then `./dev verify feature smart-import-schema` for independent Draft 2020-12 and documentation consistency. |
| Data safety | `./dev verify feature smart-import-data-safety` | Full-table snapshots of disposable SQLite profiles, staged authorization loss, draft recovery, input revocation, transactional injection, receipt and replay checks. |
| UI | `./dev verify feature smart-import-ui` and `./dev screenshot smart-import -Json` | Offscreen Flutter preview on wide/light and 320 dp/dark/150% configurations. The capture command saves a receipt and fresh PNG/JSON pairs under `.buildlog/lab/screenshots/` with a bounded log. |
| Windows host | `./dev verify feature smart-import-windows` | Dart ingestion, Unicode/space paths and wrong/missing extension handling. |
| Windows native | `./dev runtime windows all -Scenario smart-import -ApplicationBinary <path-to-Todorbit.exe>` | Hash-checked enabled Release bundle staged under this worktree's `build` or `.buildlog`. Uses separate Roaming and Local paths, asserts a validated draft slot and SQLite no-Apply invariants. Use `cold` or `warm` to rerun a single case, or `restart` to verify forced exit and persisted draft state across a relaunch. |
| Windows portable upgrade | `./dev runtime windows upgrade -Scenario smart-import -ApplicationBinary <extracted-candidate-exe> -PreviousPortable <published-zip> -PreviousSha256 <published-hash>` | Uses a fresh schema-29 profile and targets the launched process's Flutter child window through MSAA. Confirms the exact consent button, retained planner/Sync data, receipt index, backup, older binary refusal and restored-copy startup. |
| Android host | `./dev verify feature smart-import-android` | Android byte handoff, manifest/flag and foreground Flutter intake boundaries. |
| Android native | `./dev runtime android all -Scenario smart-import -Device emulator-N -CandidateApk <file> -CandidateSha256 <hash> -FixtureApk <file> -FixtureSha256 <hash>` | Disposable, empty 16 KiB emulator and matching debug/test APKs. Requires SDK platform-tools and build-tools. Verifies vendor-MIME cold/warm VIEW, generic Share, repeat VIEW, forced process recovery, List/Calendar selection, draft replacement protection, activity recreation, live grant revocation, interrupted lease recovery, `TodoPilot`→`Life Manager` profile-transition isolation, delayed picker (`705`) after recreation, and App Lock lease acknowledgement. Use `lifecycle`, `native`, `foreground`, or an individual case name. The debug APK enables read-only `run-as` access to its synthetic draft checkpoint. |
| Performance | `./dev verify feature smart-import-performance` | JSON timing rows in the Flutter step log. Host measurement with safe rejection at 500, 1,000 and 5,000 rows. |
| Migration | `./dev verify feature smart-import-migration` | Synthetic schema-29 database reconstruction, migration gate, planner retention, receipt index and first Apply/replay after upgrade. |
| Sync | `./dev verify feature smart-import-sync` | Real local journal capture, transaction rollback, local receipt and wire schema 29. Existing `sync` suite supplies broader local exchange coverage. |
| Package config | `./dev verify feature smart-import-package-config` | Source-level build flags, Android alias/MIME and enabled/disabled installer rules. |
| Packaged artifacts | `./dev package Windows -RequireArtifacts` and `./dev package Android -RequireArtifacts` | Existing PE/CRT, installer source and APK alignment tooling. Feed the enabled Windows candidate to the native Windows command, then follow the release acceptance and signer/upgrade procedures. |
| Comprehensive host | `./dev verify feature smart-import -Resume` | Host parser, UI, data safety, platform contracts, SQLite migration and journal. Follow with schema, performance, captures, platform and owner gates below. |
| Targeted rerun | `./dev verify quick -ChangedPaths test/smart_import_safety_test.dart -Tests test/smart_import_safety_test.dart` | Reuses eligible evidence for other scopes. To isolate a Dart case, run `flutter.bat test --no-pub --concurrency=1 --plain-name "receipt-insert" test/smart_import_safety_test.dart`. This direct command produces Flutter output. Use TDAT for a receipt. |

Current Smart Import tools report managed test documents and synthetic
paths only. Do not use personal documents, profiles, installed application
directories, credentials or real Sync workspaces with these commands.
Receipt reuse uses TDAT's four fingerprints. Protocol tests that read public
resources, platform contracts, screenshot runs, benchmarks and native
artifacts run fresh. When an artifact changes, rerun the relevant gate
against its new hash.

## Fixture selection and resource limits

`./dev fixture smart-import course -Items 250 -Seed 42 -Json` creates a fresh
run folder with one deterministic document and machine-readable fixture
identity, expected outcome, byte count, item/reference counts and SHA-256.
`./dev fixture smart-import bytes-1048577 -Json` produces an over-limit
document. The [corpus](../tools/smart_import/fixtures.dart) owns the complete
name inventory and expected diagnostics. Fixtures include realistic sections,
lectures, completed work, dependencies, checklists, sessions, Unicode and
explicit offsets with fixed future dates. Mixed fixtures include conflicts.

| Limit | Exact enforcement and cases |
| --- | --- |
| Raw size | v1 allows 1,048,576 bytes and v2 allows 8,388,608 bytes, including whitespace and any BOM. The stream caps input at the v2 ceiling before decoding. The normalized document has a separate internal byte cap. Cases `bytes-1048575`, `bytes-1048576`, `bytes-1048577` exercise the v1 limit using whitespace padding. |
| Items | 250 across all seven collections. A category, project, section task, lecture subtask, checklist group, checklist item, timed event and work session each count as one. Titles, metadata, dependency edges and scalar fields do not count as items. Cases `course-249`, `course-250`, `course-251` have exact counts. |
| References | 1,000 in aggregate. Each present categoryId, projectId, parentId, taskId or groupId property counts once, and each dependsOn entry counts once. Cases `references-999`, `references-1000`, `references-1001` combine valid direct and acyclic dependency links. |
| Nesting | Ten visited value levels including the root at level one. Object keys count toward file bytes. Cases `depth-9`, `depth-10`, `depth-11` use arrays and a scalar. Inside the cap the invalid shape reports structure. |
| Values | 300,000 scalar or container values, including the root. Object keys are excluded. Cases `values-299999`, `values-300000`, `values-300001` isolate the scanner ahead of envelope validation. |

The host benchmark covers file reads, synchronous production decode and
normalization, domain validation, combined draft creation/persistence,
Undo/Redo durability, draft recovery, repository review and Apply transaction.
It uses three disposable profiles for each valid size and one rejection
probe per oversized fixture. It records
cumulative process peak RSS across serial cases. Parse timings exclude the
production streaming adapter and worker-isolate startup. A host measurement
is descriptive. UI and raster frame times, scroll, drag/resize, Calendar
navigation and per-size peak memory still require a controlled Profile-mode
comparison. Keep the cap while reviewing these measurements and exercise
the cold/warm flow with representative full courses. There is no supported
test bypass for 250-row drafts.

## Reuse and coverage matrix

| Boundary | Reused or extended infrastructure | Coverage and next evidence |
| --- | --- | --- |
| Registry, scoped runs, CI, diagnostics and reuse | Existing TDAT catalog, registry, bounded runner, logs, fingerprint checks and CI jobs | **Automatically supported** for host suites. Build and runtime evidence remains fresh. |
| Protocol and drift | Production adapter, planner, independent schema checker and existing official corpus | **Automatically supported** for listed corpus cases and collection/field inventories. Semantic case coverage is in the parser and repository suites. |
| Draft isolation and recovery | Disposable profiles, full SQLite snapshots, existing controller and draft store | **Automatically supported** for the covered draft edits, recovery, corruption, discard and checkpoint authorization. **Partial** for backup/process termination sequencing and OS notifications/widgets. |
| Atomic Apply and App Lock | Existing repository transaction, SQL trigger failures and access callbacks | **Automatically supported** for staged rollback and concurrent repository confirmation. Existing controller tests cover discard and restore uncertainty. **Partial** for foreground concurrent dialogs, delayed profile replacement and process kills at specific transaction stages. |
| List and Calendar | Production widget tree and existing TDAT screenshot harness | **Partial** for shared draft edits, compact touch layout, wide Calendar, lock and editor. Full hierarchy, bulk edit, checklist reorder, date drops, snapping, pointer drag/resize/cancel and focus traversal need additional evidence. |
| Windows file ingestion | Bounded launcher, portable migration and Sandbox packaging | **Runtime** for cold/warm argv, portable upgrade and rollback. **Guest** for installer association, Explorer and uninstall. Native Calendar pointer checks can use the isolated portable on the host. |
| Android file ingestion | Test-APK-only fixture sender and provider, existing SDK and emulator | **Environment-dependent** vendor MIME cold/warm and generic Share with real content URI grants. **Partial** for provider revocation, process recreation, picker and OS lease recovery. **Owner-dependent** OEM/provider interoperability. |
| Visual and accessibility | Existing Flutter capture helper, semantics queries and PNG/JSON lab evidence | **Partial** for List, Calendar, editor and keyboard insets. Mode-specific Day/Week/Month, custom palettes, keyboard focus, native assistive technology and visual acceptance remain open. |
| Scalability | Exact generator boundaries and serial host benchmark | **Automatically supported** for host timing and rejection. **Pending automation** for isolated UI and raster traces, native responsiveness and per-fixture memory. |
| Migration and Sync | Existing migration gate, journal and backup tools plus synthetic schema-29 fixture | **Automatically supported** for the host schema-30 transition and local wire-29 journal. **Owner-dependent** live Standard/Private and mixed-version clients. **Environment-dependent** previous signed binaries, packaged upgrades and companion behavior. |
| Release candidates | Existing package, sandbox, signing and artifact tools | **Partial** for source and Windows hash-bound runtime. Installed association, real upgrade/uninstall, Android release APK delivery and exact package sign-off remain release gates. |

## Preview capture review

Group the lab output by the filename's viewport and action. The wide/light
List, Calendar and editor frames show the overlap warning and edited
proposal. The compact/dark set includes the same surfaces and a 260 dp
simulated keyboard over the Unscheduled sheet. The widget tests check that
the existing event stays intact and App Lock removes the preview and editor.

Phase 5 shortened the field label to “Search tasks” within the titled
Unscheduled sheet. The compact regression checks rendered text overflow and
filters two proposed tasks with the simulated keyboard visible. Native IME
and TalkBack acceptance remain separate.

## Preparation and sequence for the verification phase

See the [Phase 5B handover](SMART_IMPORT_PHASE5B.md) for the staged artifacts,
current receipts, and exact Windows, Android and pairing resume procedures.
Windows UI Automation returned only the Flutter child. When verifying a
packaged dialog, bind the MSAA query to the exact launched HWND and PID
before invoking the named button. Validate saved state separately from the
accessibility action. Measure actual Android page size and start with an
empty disposable target before installing either test APK.

1. Run `./dev doctor`, check the branch/commit and run the Quick plan.
   Execute Quick, schema, data safety, migration and Sync. Review failed
   steps with `./dev diagnose last` or `./dev reproduce <failure-id>`.
   Keep a failing production assertion and its smallest fixture attached.
2. Run the UI scope and screenshot capture. Review captures by viewport and
   action, including the compact Unscheduled sheet under the simulated IME.
   Run host performance independently and save the source/toolchain and
   hardware context. Compare like-for-like Profile traces later.
3. Use one approved enabled Windows Release bundle. Build with
   `tools/build-windows-release.ps1 -SmartImport` under the existing release
   configuration, or stage an already-built bundle with its companion,
   receipt and libraries. For a local verification-only bundle, pass
   `-GoogleDriveConfigPath config/google-drive.json -AllowDisabledDrive`
   explicitly and use an ignored verification-only package output directory. Run argv checks with the normal Release bundle and
   an extracted portable ZIP. Use [Windows Sandbox and release acceptance](RELEASE.md)
   for installed mode. In the guest, snapshot
   `HKCU\Software\Classes\.todorbit\OpenWithProgids` and
   `HKCU\Software\Classes\Todorbit.Import.1`, install the enabled candidate,
   deliver the minimal and Unicode examples cold and warm from Explorer,
   upgrade a synthetic schema-29 profile, uninstall, and verify the
   Todorbit registration is removed. Test disabled and portable variants
   against separate clean guest snapshots. Never install over an active
   owner profile or invoke an unassociated file with shell execution.
4. Use a dedicated 16 KiB API 36 emulator with neither Todorbit package
   installed. In the checkout, build debug Flutter APK with
   `flutter.bat build apk --debug --flavor github --dart-define=TODORBIT_SMART_IMPORT_ENABLED=true`.
   From the Android directory, use the existing Gradle wrapper with
   `gradlew.bat :app:assembleGithubDebugAndroidTest` for the companion test
   APK, then supply both APKs and their `Get-FileHash -Algorithm SHA256`
   values to TDAT. The test provider ships only in the test APK. The runner
   scopes ADB to the explicit serial, rejects existing installs, resets
   only the test installation, and uninstalls packages it installed.
   For physical acceptance use a spare device/profile and owner-approved
   builds. Open the same synthetic fixture through Files and an OEM
   provider and share it from a generic source. Exercise Activity and
   process recreation, revoked grants, lock, Back and TalkBack.
5. Follow [Sync acceptance](GOOGLE_DRIVE_SYNC.md) with two approved isolated
   clients and an owner-controlled test Drive workspace. Repeat import
   and restore under Standard and Private Sync, verify visibility on the
   peer and compare wire 29 operations. Keep credentials off the command
   line and out of evidence. Record device/build IDs and recovery results.
6. Run mandatory exact-source [release gates](RELEASE.md) and
   [Android signer and package checks](ANDROID_RELEASE.md) only on an
   approved candidate. Keep the host and artifact receipts alongside the
   native evidence and record every outstanding manual gate before promotion.
