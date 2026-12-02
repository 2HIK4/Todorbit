
"""Negative controls for native evidence readers, without launching apps."""

import hashlib
import json
from pathlib import Path
import os
import re
import shutil
import sqlite3
import subprocess
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import uuid
import zipfile

from tools.smart_import import android_delivery, windows_delivery


class WindowsEvidenceTest(unittest.TestCase):
    def test_upgrade_rejects_escaped_archive_members_before_launch(self):
        with TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            scratch = root / 'scratch'
            bundle = root / 'bundle'
            bundle.mkdir()
            (bundle / 'PORTABLE-MODE').touch()
            old = root / 'previous.zip'
            with zipfile.ZipFile(old, 'w') as archive:
                archive.writestr('Todorbit/../../outside.txt', 'synthetic')
            with patch.object(windows_delivery, 'BUILDLOG', root), patch.object(windows_delivery, 'launch') as launch:
                with self.assertRaisesRegex(ValueError, 'outside the portable package'):
                    windows_delivery.portable_upgrade(bundle / 'Todorbit.exe', scratch, old, {})
                launch.assert_not_called()
            self.assertFalse((root / 'outside.txt').exists())

    def test_draft_requires_integrity_and_the_expected_document(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            directory = root / "smart_import"
            directory.mkdir()
            file = directory / "draft-1.json"
            self.assertIsNone(windows_delivery.read_draft(root, "Reading"))
            doc = {"title": "Reading", "rows": [{"id": "read"}]}
            payload = json.dumps({"id": "synthetic", "content": {"document": doc}})
            record = {
                "version": 1, "sequence": 1, "payload": payload,
                "digest": hashlib.sha256(f"1:1:{payload}".encode()).hexdigest(),
            }
            file.write_text(json.dumps(record), encoding="utf-8")
            self.assertEqual(windows_delivery.read_draft(root, "Reading"), "synthetic")
            with self.assertRaisesRegex(RuntimeError, "does not match"):
                windows_delivery.read_draft(root, "Another title")
            file.write_text(json.dumps({**record, "digest": "0" * 64}), encoding="utf-8")
            with self.assertRaisesRegex(RuntimeError, "integrity"):
                windows_delivery.read_draft(root, "Reading")

    def test_preapply_evidence_fails_if_receipt_exists(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            connection = sqlite3.connect(root / "life_manager.sqlite")
            try:
                with connection:
                    connection.execute("PRAGMA user_version=30")
                    for table in ("tasks", "fixed_events", "sync_journal", "smart_import_receipts"):
                        connection.execute(f"CREATE TABLE {table} (id TEXT)")
                self.assertEqual(windows_delivery.no_apply(root), 30)
                with connection:
                    connection.execute("INSERT INTO smart_import_receipts VALUES ('unexpected')")
                with self.assertRaisesRegex(RuntimeError, "smart_import_receipts"):
                    windows_delivery.no_apply(root)
            finally:
                connection.close()


class AndroidEvidenceTest(unittest.TestCase):
    def test_ui_observation_is_package_scoped_and_keeps_native_resource_id(self):
        xml = (
            '<hierarchy><node package="unrelated" text="other"/>'
            f'<node package="{android_delivery.APP}" text="visible" resource-id="smart_import.workspace"/>'
            f'<node package="{android_delivery.APP}" text="hidden" visible-to-user="false"/>'
            '</hierarchy>'
        )
        (node,) = android_delivery.observe_app_nodes(xml, android_delivery.APP)
        self.assertEqual(node["text"], "visible")
        self.assertEqual(node["resource-id"], "smart_import.workspace")

    def test_requires_explicit_emulator_and_refuses_existing_installation(self):
        with self.assertRaises(android_delivery.Blocked):
            android_delivery.Emulator("adb", "physical-device")
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        responses = ["1", "16384", f"package:{android_delivery.APP}"]
        with patch.object(emulator, "run", side_effect=responses) as adb:
            with self.assertRaisesRegex(android_delivery.Blocked, "already has"):
                emulator.check_target()
            self.assertEqual(adb.call_count, 3)
            self.assertTrue(all(call.args[0] == "shell" for call in adb.call_args_list))

    def test_install_accepts_adb_progress_before_terminal_success(self):
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        artifact = Path("candidate.apk")
        with patch.object(emulator, "run", return_value="Performing Streamed Install\nSuccess") as adb:
            emulator.install(artifact, android_delivery.APP)
            adb.assert_called_once_with("install", "-t", artifact, timeout=40)
        with patch.object(emulator, "run", return_value="Performing Streamed Install\nFailure [test]"):
            with self.assertRaisesRegex(RuntimeError, "confirm installation"):
                emulator.install(artifact, android_delivery.APP)

    def test_android_receipt_keeps_running_after_a_scenario_failure(self):
        emulator = unittest.mock.Mock()
        emulator.check_target.return_value = 16384
        emulator.verify.side_effect = [RuntimeError("no preview"), *([{"pid": "42"}] * (len(android_delivery.SCENARIOS) - 1))]
        emulator.failure_diagnostics.return_value = {"VisiblePackages": ["synthetic.launcher"]}
        emulator.run.return_value = "Success"
        emulator.deliveries = []
        with patch("sys.argv", [
            "runner", "--adb", "adb", "--aapt", "aapt", "--device", "emulator-5554",
            "--app", "app.apk", "--app-hash", "app-hash",
            "--fixture-apk", "fixture.apk", "--fixture-hash", "fixture-hash", "all",
        ]), patch.object(android_delivery, "check_input", side_effect=[
            (Path("app.apk"), "app-hash"), (Path("fixture.apk"), "fixture-hash"),
        ]), patch.object(android_delivery, "Emulator", return_value=emulator), patch(
            "builtins.print"
        ) as output:
            self.assertEqual(android_delivery.main(), 1)
        receipt = json.loads(output.call_args.args[0])
        self.assertEqual(receipt["PageSize"], 16384)
        self.assertEqual(receipt["Cleanup"], "PASS")
        self.assertEqual(receipt["Checks"]["cold-view"], "FAIL")
        self.assertEqual(receipt["Checks"]["replacement-protection"], "PASS")
        self.assertEqual(receipt["FailureDiagnostics"]["cold-view"]["Reason"], "no preview")
        self.assertEqual(emulator.verify.call_count, len(android_delivery.SCENARIOS))

    def test_activity_wait_timeout_needs_the_expected_app_and_visible_postcondition(self):
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        with patch.object(emulator, "run", return_value=(
            f"Status: timeout\nActivity: {android_delivery.APP}/.MainActivity"
        )):
            emulator.start(android_delivery.APP + "/.MainActivity")
        with patch.object(emulator, "run", return_value="Status: timeout\nActivity: other"):
            with self.assertRaisesRegex(RuntimeError, "rejected"):
                emulator.start(android_delivery.SENDER)

    def test_repeat_delivery_requires_a_new_target_dispatch(self):
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        with patch.object(emulator, "start") as start, patch.object(
            emulator, "fixture_starts", side_effect=[{"first"}, {"first"}, {"first", "second"}]
        ), patch.object(android_delivery.time, "sleep"):
            emulator.start_fixture("view")
        start.assert_called_once_with(
            android_delivery.SENDER, "--activity-multiple-task", "--es", "mode", "view",
        )
        self.assertEqual(emulator.deliveries, [{"mode": "view", "start": "second"}])

    def test_android_checkpoint_requires_matching_digest_and_slot(self):
        payload = json.dumps({"id": "draft-1", "revision": 0, "content": {"document": {
            "title": "TDAT Native Course", "rows": [{"id": "read"}],
        }}})
        digest = hashlib.sha256(f"1:1:{payload}".encode()).hexdigest()
        slot = {"version": 1, "sequence": 1, "payload": payload, "digest": digest}
        self.assertEqual(android_delivery.draft_checkpoint({"draft-1.json": json.dumps(slot)})["id"],
                         "draft-1")
        with self.assertRaisesRegex(RuntimeError, "Invalid durable Android draft"):
            android_delivery.draft_checkpoint({"draft-0.json": json.dumps(slot)})
        slot["digest"] = "0" * 64
        with self.assertRaisesRegex(RuntimeError, "Invalid durable Android draft"):
            android_delivery.draft_checkpoint({"draft-1.json": json.dumps(slot)})

    def test_recovery_checks_the_new_process_and_exact_checkpoint(self):
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        methods = {"clear": None, "start_fixture": None, "verify_preview": {"fixtureLabels": []}}
        for check, pids in [("duplicate-view", ["42", "42"]), ("process-recovery", ["42", "", "52"])]:
            with self.subTest(check=check), patch.multiple(
                emulator, **{key: unittest.mock.Mock(return_value=value) for key, value in methods.items()}
            ), patch.object(emulator, "run", side_effect=pids) as adb, patch.object(
                emulator, "checkpoint", return_value={"id": "draft-1"}
            ):
                result = emulator.verify(check)
                self.assertEqual(result["previousPid"], "42")
                self.assertEqual(result["pid"], pids[-1])
                if check == "process-recovery":
                    adb.assert_any_call("shell", "am", "force-stop", android_delivery.APP)
                self.assertEqual(emulator.start_fixture.call_count, 2)

    def test_distinct_delivery_requires_confirmation_and_preserves_draft(self):
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        with patch.object(emulator, "clear"), patch.object(emulator, "start_fixture") as start, patch.object(
            emulator, "verify_preview", return_value={}
        ) as preview, patch.object(emulator, "run", return_value="42"), patch.object(
            emulator, "checkpoint", side_effect=[{"id": "first"}, {"id": "replaced"}]
        ), patch.object(emulator, "preview_control", return_value={"enabled": "true"}) as control, patch.object(
            emulator, "tap_control"
        ) as tap:
            with self.assertRaisesRegex(RuntimeError, "replaced the retained draft"):
                emulator.verify("replacement-protection")
            control.assert_called_once_with("Close Smart Import")
            tap.assert_called_once_with("Close Smart Import", {"enabled": "true"})
            start.assert_called_with("replacement")
            preview.assert_called_with("Keep this draft", "Start new draft")

    def test_android_tab_click_uses_current_bounds_and_checks_selection(self):
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        node = {"bounds": "[10,60][110,100]", "enabled": "true",
                "resource-id": "smart_import.preview.calendar"}
        with patch.object(emulator, "preview_tab", return_value=node) as observe, patch.object(
            emulator, "run"
        ) as adb:
            self.assertEqual(emulator.tap_tab("Calendar"), node["resource-id"])
            adb.assert_called_once_with("shell", "input", "tap", 60, 80)
            observe.assert_called_with("Calendar", selected=True)
        node["bounds"] = "[10,60][10,100]"
        with patch.object(emulator, "preview_tab", return_value=node), patch.object(
            emulator, "run"
        ) as adb:
            with self.assertRaisesRegex(RuntimeError, "empty bounds"):
                emulator.tap_tab("Calendar")
            adb.assert_not_called()

    def test_verifies_artifact_hash_and_application_id_before_adb(self):
        with TemporaryDirectory() as temp:
            root = Path(temp)
            apk = root / "synthetic.apk"
            apk.write_bytes(b"synthetic")
            digest = hashlib.sha256(apk.read_bytes()).hexdigest()
            with patch.object(android_delivery, "ROOT", root), patch.object(
                android_delivery.subprocess, "run", return_value=SimpleNamespace(
                    stdout="package: name='unrelated.package' versionCode='1'",
                ),
            ) as reader:
                with self.assertRaisesRegex(ValueError, "SHA-256"):
                    android_delivery.check_input(apk, "0" * 64, "aapt2", android_delivery.APP)
                reader.assert_not_called()
                with self.assertRaisesRegex(ValueError, "wrong application ID"):
                    android_delivery.check_input(apk, digest, "aapt2", android_delivery.APP)
                reader.assert_called_once()

    def test_android_request_codes_are_distinct_across_main_and_flavors(self):
        root = Path(__file__).resolve().parents[1] / "android" / "app" / "src"
        delivery = (root / "main/kotlin/io/github/hik4/todorbit/SmartImportDelivery.kt").read_text(encoding="utf-8")
        main = (root / "main/kotlin/io/github/hik4/todorbit/MainActivity.kt").read_text(encoding="utf-8")
        updater = (root / "github/kotlin/io/github/hik4/todorbit/AndroidUpdater.kt").read_text(encoding="utf-8")

        picker_code = int(re.search(r"SMART_IMPORT_PICKER\s*=\s*(\d+)", delivery).group(1))
        updater_codes = {
            int(a or b)
            for a, b in re.findall(r"request\s*==\s*(\d+)|startActivityForResult\([^;]+?,\s*(\d+)\)", updater)
        }
        main_codes = {
            int(c)
            for c in re.findall(
                r"(?:requestCode\s*[!=]=\s*|startActivityForResult\([^)]+?,\s*|startIntentSenderForResult\([^,]+,\s*|requestPermissions\([^,]+,\s*)(\d+)",
                main,
            )
        }
        self.assertEqual(updater_codes, {703, 704})
        self.assertEqual(main_codes, {700, 701, 702})
        self.assertNotIn(picker_code, updater_codes)
        self.assertNotIn(picker_code, main_codes)

    def test_android_scenarios_stay_aligned_across_driver_runtime_and_workflow(self):
        root = Path(__file__).resolve().parents[1]
        workflow = (root / ".github/workflows/android-16k-runtime.yml").read_text(encoding="utf-8")
        runtime_ps = (root / "tools/dev/modules/Runtime.psm1").read_text(encoding="utf-8")
        native_checks = (root / "android/app/src/androidTest/kotlin/io/github/hik4/todorbit/SmartImportNativeChecks.kt").read_text(encoding="utf-8")
        for scenario in android_delivery.SCENARIOS:
            self.assertIn(f"- {scenario}", workflow)
            self.assertIn(f"'{scenario}'", runtime_ps)
        for native_case in android_delivery.NATIVE:
            self.assertIn(f'"{native_case}"', native_checks)

    def test_app_lock_verifies_lease_observation_and_locked_acknowledgement(self):
        emulator = android_delivery.Emulator("adb", "emulator-5554")
        instrument = unittest.mock.Mock()
        with patch.object(emulator, "start_fixture") as start, patch.object(
            emulator, "require_fixture_event"
        ) as require_event, patch.object(emulator, "native_request") as req, patch.object(
            emulator, "native_state"
        ) as state, patch.object(emulator, "finish_fixture_activity") as finish, patch.object(
            emulator, "observe_labels", side_effect=[{"appNodes": 5}, {"appNodes": 5}]
        ), patch.object(emulator, "run") as adb, patch.object(
            emulator, "ui_nodes", return_value=[{"text": "Todorbit is locked", "content-desc": ""}]
        ):
            result = emulator.verify_app_lock(instrument, set())
        self.assertTrue(result["appLockDuringProviderRead"])
        self.assertTrue(result["lockedLeaseAcknowledged"])
        start.assert_called_once_with("locked")
        finish.assert_called_once()
        self.assertEqual([c.args[0] for c in req.call_args_list], ["cover", "observe-lock", "acknowledge-lock"])
        self.assertEqual([c.args[1] for c in state.call_args_list], ["covered", "lock-lease-observed", "lock-acknowledged"])
        self.assertEqual(
            [c.args[1] for c in require_event.call_args_list],
            ["lock-query-held", "overlay-awaiting-return", "lock-data-opened"],
        )
        adb.assert_called_once_with("shell", "run-as", android_delivery.FIXTURES, "touch", "cache/tdat-release-lock")

    def test_isolated_launcher_detaches_child_stdio_and_checks_startup_liveness(self):
        root = Path(__file__).resolve().parents[1]
        source = (root / "tools/isolated-launcher/Program.cs").read_text(encoding="utf-8")
        for token in (
            "CreateProcessW(",
            "DETACHED_PROCESS",
            "CREATE_NEW_PROCESS_GROUP",
            "CREATE_UNICODE_ENVIRONMENT",
            "WaitForInputIdle",
            "process.HasExited",
            "launcher-receipt.json",
        ):
            self.assertIn(token, source)

    def test_isolated_launcher_returns_promptly_while_todorbit_stays_running(self):
        root = Path(__file__).resolve().parents[1]
        staged = root / ".buildlog/smart-import-live-sync/Release/Todorbit.exe"
        if os.name != "nt" or not shutil.which("dotnet") or not staged.is_file():
            self.skipTest("Requires Windows, dotnet, and staged .buildlog Release Todorbit.exe")
        profile = None
        pid = None
        def stop_pid(pid):
            subprocess.run(
                ["taskkill", "/PID", str(pid), "/T", "/F"],
                capture_output=True, timeout=10,
            )
            subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command",
                 f"Wait-Process -Id {pid} -Timeout 5 -ErrorAction SilentlyContinue"],
                capture_output=True, timeout=10,
            )

        try:
            completed = subprocess.run(
                [
                    "dotnet", "run", "--project", "tools/isolated-launcher/isolated-launcher.csproj",
                    "-c", "Release", "--", str(staged),
                ],
                cwd=root, capture_output=True, text=True, timeout=30, check=True,
            )
            receipt = json.loads(completed.stdout.strip().splitlines()[-1])
            pid = int(receipt["ProcessId"])
            profile = Path(receipt["Profile"])
            self.assertTrue((profile / "launcher-receipt.json").is_file())
            probe = subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command",
                 f"Get-Process -Id {pid} -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Id"],
                capture_output=True, text=True, timeout=10, check=True,
            )
            self.assertEqual(probe.stdout.strip(), str(pid))
        finally:
            if pid is not None:
                stop_pid(pid)
            if profile is not None and profile.exists():
                shutil.rmtree(profile, ignore_errors=True)

    def test_isolated_launcher_persistent_lifecycle_and_protections(self):
        root = Path(__file__).resolve().parents[1]
        staged = root / ".buildlog/smart-import-live-sync/Release-sync-fixed/Todorbit.exe"
        other_staged = root / ".buildlog/smart-import-live-sync/Release/Todorbit.exe"
        launcher = root / "tools/isolated-launcher/bin/Release/net10.0-windows/TodorbitIsolatedLauncher.exe"
        if os.name != "nt" or not launcher.is_file() or not staged.is_file():
            self.skipTest("Requires Windows, built TodorbitIsolatedLauncher.exe, and staged Release-sync-fixed Todorbit.exe")

        session_id = f"test-regression-{uuid.uuid4().hex[:12]}"
        profile = None
        pids = []

        def stop_pid(pid):
            subprocess.run(
                ["taskkill", "/PID", str(pid), "/T", "/F"],
                capture_output=True, timeout=10,
            )
            subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command",
                 f"Wait-Process -Id {pid} -Timeout 5 -ErrorAction SilentlyContinue"],
                capture_output=True, timeout=10,
            )

        def is_running(pid):
            probe = subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command",
                 f"Get-Process -Id {pid} -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Id"],
                capture_output=True, text=True, timeout=10,
            )
            return probe.returncode == 0 and probe.stdout.strip() == str(pid)

        try:
            # 1. Create and launch persistent session (bounded timeout while app stays running)
            created = subprocess.run(
                [str(launcher), str(staged), "--persistent", "--name", session_id],
                cwd=root, capture_output=True, text=True, timeout=30, check=True,
            )
            receipt1 = json.loads(created.stdout.strip().splitlines()[-1])
            pid1 = int(receipt1["ProcessId"])
            pids.append(pid1)
            profile = Path(receipt1["Profile"])
            self.assertEqual(receipt1["Lifecycle"], "persistent")
            self.assertEqual(receipt1["SessionId"], session_id)
            self.assertNotIn("Temp", profile.parts)
            self.assertTrue((profile / "launcher-owner.txt").is_file())
            self.assertTrue((profile / "launcher-meta.json").is_file())
            self.assertTrue(is_running(pid1))

            # 2. Duplicate instance protection while running
            dup = subprocess.run(
                [str(launcher), str(staged), "--resume", session_id],
                cwd=root, capture_output=True, text=True, timeout=15,
            )
            self.assertNotEqual(dup.returncode, 0)
            self.assertIn("already running", dup.stderr + dup.stdout)

            # 3. Cleanup while running must be refused
            busy_cleanup = subprocess.run(
                [str(launcher), "--cleanup", session_id],
                cwd=root, capture_output=True, text=True, timeout=15,
            )
            self.assertNotEqual(busy_cleanup.returncode, 0)
            self.assertIn("active profile", busy_cleanup.stderr + busy_cleanup.stdout)

            # 4. Close and verify persistence across launcher termination
            stop_pid(pid1)
            self.assertFalse(is_running(pid1))
            self.assertTrue((profile / "launcher-owner.txt").is_file())

            # 5. Resume using the same verified executable
            resumed = subprocess.run(
                [str(launcher), str(staged), "--resume", str(profile)],
                cwd=root, capture_output=True, text=True, timeout=30, check=True,
            )
            receipt2 = json.loads(resumed.stdout.strip().splitlines()[-1])
            pid2 = int(receipt2["ProcessId"])
            pids.append(pid2)
            self.assertTrue(is_running(pid2))
            stop_pid(pid2)
            self.assertFalse(is_running(pid2))

            # 6. Incorrect executable rejection
            if other_staged.is_file():
                wrong_exe = subprocess.run(
                    [str(launcher), str(other_staged), "--resume", session_id],
                    cwd=root, capture_output=True, text=True, timeout=15,
                )
                self.assertNotEqual(wrong_exe.returncode, 0)
                self.assertIn("Resume a profile created by this launcher", wrong_exe.stderr + wrong_exe.stdout)

            # 7. Production profile isolation
            prod_path = Path(os.environ["APPDATA"]) / "TodoPilot"
            prod_attempt = subprocess.run(
                [str(launcher), str(staged), "--resume", str(prod_path)],
                cwd=root, capture_output=True, text=True, timeout=15,
            )
            self.assertNotEqual(prod_attempt.returncode, 0)
            self.assertIn("production profile", prod_attempt.stderr + prod_attempt.stdout)

            # 8. Missing ownership marker rejection
            owner_file = profile / "launcher-owner.txt"
            owner_backup = owner_file.read_text(encoding="utf-8")
            owner_file.unlink()
            missing_marker = subprocess.run(
                [str(launcher), str(staged), "--resume", session_id],
                cwd=root, capture_output=True, text=True, timeout=15,
            )
            self.assertNotEqual(missing_marker.returncode, 0)
            self.assertIn("Missing ownership marker", missing_marker.stderr + missing_marker.stdout)
            owner_file.write_text(owner_backup, encoding="utf-8")

            # 9. Partially deleted profile diagnostic (missing Roaming)
            roaming = profile / "Roaming"
            shutil.rmtree(roaming)
            incomplete = subprocess.run(
                [str(launcher), str(staged), "--resume", session_id],
                cwd=root, capture_output=True, text=True, timeout=15,
            )
            self.assertNotEqual(incomplete.returncode, 0)
            self.assertIn("incomplete", incomplete.stderr + incomplete.stdout)

            # 10. Controlled cleanup succeeds once stopped
            cleaned = subprocess.run(
                [str(launcher), "--cleanup", session_id],
                cwd=root, capture_output=True, text=True, timeout=15, check=True,
            )
            self.assertTrue(json.loads(cleaned.stdout.strip().splitlines()[-1])["Cleaned"])
            self.assertFalse(profile.exists())
        finally:
            for pid in pids:
                stop_pid(pid)
            if profile is not None and profile.exists():
                shutil.rmtree(profile, ignore_errors=True)


if __name__ == "__main__":
    unittest.main()
