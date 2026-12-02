"""Regression controls for TDAT app targeting and evidence (no desktop input)."""

import hashlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

from tools.dev.app_automation import cli, persistent_sessions, session, state, windows_process
from tools.dev.app_automation.windows_desktop import Desktop
from tools.dev.app_automation.windows_job import OwnedProcess


class ScenarioTests(unittest.TestCase):
    def test_named_scenarios_load(self):
        self.assertTrue(list(cli.SCENARIOS.glob("*.json")))
        for path in cli.SCENARIOS.glob("*.json"):
            with self.subTest(scenario=path.name):
                cli.check_scenario(json.loads(path.read_text(encoding="utf-8-sig")))

    def test_rejects_wrong_assertion_key_and_unscoped_invoke(self):
        spec = {"version": 1, "platform": "windows",
                "steps": [{"id": "db", "op": "assert-db", "expected": {"schema": 30}}]}
        with self.assertRaisesRegex(ValueError, "requires an expectation"):
            cli.check_scenario(spec)
        spec["steps"] = [{"id": "invoke", "op": "invoke", "selector": {"scope": "0/1"}}]
        with self.assertRaisesRegex(ValueError, "exact label"):
            cli.check_scenario(spec)

    def test_missing_ambiguous_and_truncated_selectors_fail(self):
        for complete, count in [(True, 0), (True, 2), (False, 1)]:
            with self.subTest(complete=complete, count=count):
                with self.assertRaisesRegex(AssertionError, "exactly one"):
                    session.element({"Complete": complete, "MatchCount": count})

    def test_unlabelled_msaa_tree_cannot_prove_absence(self):
        runtime = Mock()
        runtime.observe.return_value = {"Available": False, "Complete": False, "Elements": []}
        with self.assertRaisesRegex(AssertionError, "no labelled MSAA tree"):
            cli.execute(runtime, {"id": "missing", "op": "assert-ui", "wait": 0,
                                  "selector": {"label": "Task"}, "absent": True}, {})

    def test_wrong_result_and_added_table_are_detected(self):
        runtime = Mock()
        runtime.database.return_value = {"schema": 30, "tables": {"tasks": {"count": 1}}}
        with self.assertRaisesRegex(AssertionError, "count"):
            cli.execute(runtime, {"id": "db", "op": "assert-db", "wait": 0,
                                  "expect": {"tables": {"tasks": {"count": 0}}}}, {})
        runtime.database.return_value["tables"]["fixed_events"] = {"count": 1}
        with self.assertRaisesRegex(AssertionError, "differs"):
            cli.execute(runtime, {"id": "db", "op": "assert-db", "wait": 0, "sameAs": "old"},
                        {"old": {"schema": 30, "tables": {"tasks": {"count": 1}}}})

    def test_pointer_scenario_blocks_without_opt_in(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            case = cli.SCENARIOS / "smart-import-calendar-native.json"
            args = SimpleNamespace(through_step=None, target="test", scenario_file=None,
                                   interactive_input=False, keep_session=False)
            with patch.object(cli, "run_directory", return_value=root), patch.object(
                cli, "scenario_file", return_value=case
            ), patch.object(cli, "source_identity", return_value={}), patch.object(
                cli, "Session"
            ) as runtime:
                result = cli.run(args)
            self.assertEqual(result["status"], "BLOCKED")
            self.assertTrue(all(value == "NOT RUN" for value in result["checks"].values()))
            runtime.assert_not_called()


class IsolationTests(unittest.TestCase):
    def test_creates_run_under_new_buildlog_and_rejects_bad_binding(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            runs = root / ".buildlog" / "app"
            with patch.object(session, "ROOT", root), patch.object(session, "RUNS", runs):
                run = session.run_directory()
                self.assertTrue(run.is_relative_to(runs))
                with self.assertRaisesRegex(ValueError, "Invalid application/profile binding"):
                    session.binding(run, root / "Todorbit.exe")

    def test_cleanup_requires_exact_receipt_and_closed_job(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            runs = root / "app"
            run = runs / "run-abcdefgh"
            scratch = run / "roaming"
            scratch.mkdir(parents=True)
            unrelated = root / "unrelated"
            unrelated.mkdir()
            receipt = {"session": run.name, "worktree": str(root), "processStopped": False}
            session.save_json(run / "result.json", receipt)
            with patch.object(session, "ROOT", root), patch.object(session, "RUNS", runs):
                with self.assertRaisesRegex(ValueError, "Unsafe cleanup"):
                    session.cleanup(unrelated, True)
                with self.assertRaisesRegex(ValueError, "closed session"):
                    session.cleanup(run, True)
                receipt["processStopped"] = True
                session.save_json(run / "result.json", receipt)
                session.cleanup(run, True)
            self.assertFalse(scratch.exists())
            self.assertTrue(unrelated.exists())
            self.assertTrue((run / "result.json").exists())

    def test_stale_artifact_fails_before_launch(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            portable = root / "build" / "portable"
            data = portable / "data"
            data.mkdir(parents=True)
            binary = portable / "Todorbit.exe"
            binary.write_bytes(b"changed")
            (data / "app.so").write_bytes(b"aot")
            (data / "todorbit-build.json").write_text(
                '{"mainSha256":"stale","aotSha256":"stale","smartImportEnabled":true}',
                encoding="utf-8",
            )
            with patch.object(windows_process, "ROOT", root), self.assertRaisesRegex(
                ValueError, "hashes disagree"
            ):
                windows_process.candidate(binary)

    def test_cleanup_rejects_a_linked_artifact_before_deleting(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            runs = root / "app"
            run = runs / "run-abcdefgh"
            scratch = run / "roaming"
            scratch.mkdir(parents=True)
            unrelated = root / "outside.txt"
            unrelated.write_text("must survive", encoding="utf-8")
            os.link(unrelated, scratch / "linked.txt")
            session.save_json(run / "result.json", {
                "session": run.name, "worktree": str(root), "processStopped": True,
            })
            with patch.object(session, "ROOT", root), patch.object(session, "RUNS", runs):
                with self.assertRaisesRegex(ValueError, "unlinked regular file"):
                    session.cleanup(run, True)
            self.assertTrue((scratch / "linked.txt").is_file())
            self.assertEqual(unrelated.read_text(encoding="utf-8"), "must survive")

    def test_wrong_window_and_focus_loss_refuse_input(self):
        desktop = Desktop.__new__(Desktop)
        desktop.hwnd, desktop.owns = 17, Mock(return_value=False)
        desktop.foreground = Mock(return_value=17)
        with self.assertRaisesRegex(RuntimeError, "Lost focus"):
            desktop.guard()
        desktop.owns.return_value = True
        desktop.foreground.return_value = 42
        with self.assertRaisesRegex(RuntimeError, "Lost focus"):
            desktop.guard()

    def test_pointer_releases_injected_button_on_mid_gesture_focus_loss(self):
        desktop = Desktop.__new__(Desktop)
        desktop.move = Mock()
        desktop.guard_cursor = Mock()
        desktop.pause_at = Mock(side_effect=RuntimeError("Lost focus"))
        desktop.inject = Mock()
        with self.assertRaisesRegex(RuntimeError, "Lost focus"):
            desktop.pointer([(10, 10), (20, 20)])
        self.assertEqual([c.args[0][0].data.mouse.flags for c in desktop.inject.call_args_list], [2, 4])

    @unittest.skipUnless(sys.platform == "win32", "Windows Job Object required")
    def test_job_stops_the_child_after_main_exits(self):
        with tempfile.TemporaryDirectory() as temp:
            marker = Path(temp).resolve() / "started"
            child = "from pathlib import Path; import sys,time; Path(sys.argv[1]).touch(); time.sleep(20)"
            parent = ("import subprocess,sys,time; from pathlib import Path; "
                      "subprocess.Popen([sys.executable,'-c',sys.argv[1],sys.argv[2]]); "
                      "end=time.monotonic()+4; "
                      "exec('while not Path(sys.argv[2]).exists() and time.monotonic()<end: time.sleep(0.05)')")
            proc = OwnedProcess(Path(sys.executable), dict(os.environ), ["-c", parent, child, str(marker)])
            try:
                self.assertEqual(proc.wait(6), 0)
                self.assertTrue(marker.exists())
            finally:
                proc.close()


class EvidenceTests(unittest.TestCase):
    def test_draft_uses_nested_fields_and_rejects_slot_parity(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            slots = root / "smart_import"
            slots.mkdir()
            payload = json.dumps({"id": "draft", "revision": 0, "content": {"document": {
                "title": "Fixture",
                "rows": [{"id": "item", "fields": {
                    "title": "Event", "startsAt": "2026-11-30T10:00:00+03:00",
                }}],
            }}})
            record = {"version": 1, "sequence": 1, "payload": payload,
                      "digest": hashlib.sha256(f"1:1:{payload}".encode()).hexdigest()}
            slot = slots / "draft-1.json"
            slot.write_text(json.dumps(record), encoding="utf-8")
            observed = state.draft_state(root, "Fixture", "item")
            self.assertEqual(observed["row"]["startsAt"], "2026-11-30T07:00:00.000Z")
            slot.rename(slots / "draft-0.json")
            with self.assertRaisesRegex(RuntimeError, "Invalid durable draft slot"):
                state.draft_state(root, "Fixture", "item")

    def test_read_only_database_fingerprint_detects_change(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            db = sqlite3.connect(root / "life_manager.sqlite")
            try:
                db.executescript("PRAGMA user_version=30; CREATE TABLE tasks (id TEXT PRIMARY KEY);")
                before = state.database_state(root)
                with db:
                    db.execute("INSERT INTO tasks VALUES ('synthetic')")
                after = state.database_state(root)
                self.assertEqual(after["schema"], 30)
                self.assertNotEqual(before["tables"]["tasks"]["sha256"], after["tables"]["tasks"]["sha256"])
            finally:
                db.close()


class PersistentSessionTests(unittest.TestCase):
    def test_persistent_root_is_non_temp_and_distinct_from_production(self):
        local_base = Path(r"C:\Users\TestUser\AppData\Local") if os.name == "nt" else Path("/home/testuser/.local/share")
        with patch.dict(os.environ, {"LOCALAPPDATA": str(local_base)}):
            root = persistent_sessions.persistent_root()
        self.assertEqual(root, local_base.resolve() / "TodorbitDev" / "TDAT" / "profiles")
        self.assertNotIn("Temp", root.parts)
        self.assertNotIn("TodoPilot", root.parts)
        self.assertNotIn("Life Manager", root.parts)

    def test_resolve_session_target_rejects_production_and_outside_paths(self):
        with tempfile.TemporaryDirectory() as temp:
            local_app_data = Path(temp) / "Local"
            local_app_data.mkdir()
            with patch.dict(os.environ, {"LOCALAPPDATA": str(local_app_data)}):
                self.assertEqual(persistent_sessions.resolve_session_target("sync-client-a"), "sync-client-a")
                prod = Path(temp) / "Roaming" / "TodoPilot"
                with self.assertRaisesRegex(ValueError, "TDAT persistent root"):
                    persistent_sessions.resolve_session_target(str(prod))
                with self.assertRaisesRegex(ValueError, "TDAT persistent root"):
                    persistent_sessions.resolve_session_target("invalid space name")

    def test_safe_binary_requires_buildlog_todorbit_exe(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            outside = root / "Todorbit.exe"
            outside.write_bytes(b"exe")
            with patch.object(persistent_sessions, "ROOT", root):
                with self.assertRaisesRegex(ValueError, r"\.buildlog"):
                    persistent_sessions.safe_binary(str(outside))

    def test_temporary_cleanup_never_accepts_persistent_root_profile(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            runs = root / ".buildlog" / "app"
            runs.mkdir(parents=True)
            persistent_dir = root / "TodorbitDev" / "TDAT" / "profiles" / "sync-client-a"
            persistent_dir.mkdir(parents=True)
            with patch.object(session, "ROOT", root), patch.object(session, "RUNS", runs):
                with self.assertRaisesRegex(ValueError, "Unsafe cleanup target"):
                    session.cleanup(persistent_dir, True)


if __name__ == "__main__":
    unittest.main()
