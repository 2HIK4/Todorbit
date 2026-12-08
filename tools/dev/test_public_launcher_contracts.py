#!/usr/bin/env python3
"""End-to-end public TDAT launcher contract tests."""

import json
import subprocess
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]
DEV = REPO_ROOT / "tools/dev/dev.ps1"


class TestPublicLauncherContracts(unittest.TestCase):
    def run_dev(self, *args):
        cmd = ["powershell", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", str(DEV), *args]
        return subprocess.run(cmd, capture_output=True, text=True, cwd=str(REPO_ROOT), timeout=90)

    def test_missing_task_status_is_structured_and_nonzero(self):
        proc = self.run_dev("task", "status", "task-does-not-exist", "--json")
        self.assertEqual(proc.returncode, 1)
        payload = json.loads(proc.stdout)
        self.assertEqual(payload["Error"], "TASK_NOT_FOUND")

    def test_empty_memory_search_is_json_array(self):
        proc = self.run_dev("memory", "search", "definitely-no-such-memory", "--json")
        self.assertEqual(proc.returncode, 0)
        payload = json.loads(proc.stdout)
        self.assertIsInstance(payload, list)

    def test_bare_context_compact_uses_tdat(self):
        proc = self.run_dev("context", "compact", "--json")
        self.assertEqual(proc.returncode, 0)
        payload = json.loads(proc.stdout)
        self.assertEqual(payload["Feature"], "tdat")

    def test_unverified_task_finish_is_rejected(self):
        started = self.run_dev("task", "start", "Public unverified task", "--json")
        self.assertEqual(started.returncode, 0)
        task = json.loads(started.stdout)
        finished = self.run_dev("task", "finish", task["Id"], "--json")
        self.assertNotEqual(finished.returncode, 0)
        payload = json.loads(finished.stdout)
        self.assertEqual(payload["Error"], "TDAT_ERROR")

    def test_unknown_worktree_subcommand_is_structured_and_nonzero(self):
        proc = self.run_dev("worktree", "unknown", "--json")
        self.assertEqual(proc.returncode, 2)
        payload = json.loads(proc.stdout)
        self.assertEqual(payload["Error"], "INVALID_REQUEST")


if __name__ == "__main__":
    unittest.main()
