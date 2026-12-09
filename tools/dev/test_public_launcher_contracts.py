"""Public launcher JSON and argument contracts."""
import json
import subprocess

from tools.dev.test_task_orchestration import TdatFixture


class TestPublicLauncherContracts(TdatFixture):
    def test_context_uses_public_launcher_syntax(self):
        capabilities = self.dev("context", "capabilities")
        self.assertTrue(any(item["command"].startswith("dev verify quick ") for item in capabilities))
        results = self.dev("context", "search", "repository context", "-Limit", "1",
                           "-MaxChars", "512")
        self.assertLessEqual(len(json.dumps(results, separators=(",", ":"))) + 2, 512)
        self.assertIn("AGENTS.md", results["governance"])

    def test_verify_launcher_forwards_timeouts_and_retries_same_selection(self):
        test = self.repo / "tools/test_synthetic_timeout.py"
        test.write_text("import time, unittest\nclass T(unittest.TestCase):\n"
                        " def test_slow(self): time.sleep(40)\n", encoding="utf-8")
        for expected, total, idle in (("TIMEOUT", 2, 20), ("STALLED", 20, 2)):
            with self.subTest(expected=expected):
                result = subprocess.run(
                    ["cmd.exe", "/d", "/c", "dev.cmd", "verify", "quick",
                     "-ChangedPaths", "tools/test_synthetic_timeout.py",
                     "-Tests", "tools/test_synthetic_timeout.py", "-TimeoutSeconds", str(total),
                     "-InactivityTimeoutSeconds", str(idle), "-MaxRetries", "0",
                     "-FreshEvidence"],
                    cwd=self.repo, text=True, capture_output=True, timeout=60,
                )
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(expected, result.stdout)
                receipt_file = sorted((self.repo / ".buildlog/verify").glob("*/result.json"))[-1]
                receipt = json.loads(receipt_file.read_text(encoding="utf-8-sig"))
                self.assertEqual(receipt["status"], "failed")
                self.assertEqual(receipt["recovery"]["Kind"], expected)
                self.assertEqual(receipt["steps"][0]["timeoutSeconds"], total)
                self.assertEqual(receipt["steps"][0]["inactivityTimeoutSeconds"], min(total, idle))
        retry = receipt["retryCommand"]
        self.assertIn("-MaxRetries '0' -FreshEvidence", retry)
        self.assertEqual(self.dev("diagnose", "last")["VerificationRetry"], retry)
        test.write_text("import unittest\nclass T(unittest.TestCase):\n"
                        " def test_quick(self): self.assertTrue(True)\n", encoding="utf-8")
        output = self.run_ps(retry)
        self.assertIn("test_synthetic_timeout.py", output)
        self.assertIn("status=PASS", output)

    def test_missing_task_queries_are_structured_and_nonzero(self):
        for command in ("status", "report"):
            result = self.dev("task", command, "task-does-not-exist", code=1)
            self.assertEqual(result["Error"], "TASK_NOT_FOUND")

    def test_empty_memory_search_is_array(self):
        self.assertEqual(self.dev("memory", "search", "definitely-no-such-memory"), [])

    def test_bare_compact_context_uses_tdat(self):
        self.assertEqual(self.dev("context", "compact")["Feature"], "tdat")

    def test_unverified_task_finish_is_rejected(self):
        task = self.start()
        self.assertEqual(self.dev("task", "finish", task["Id"], code=1)["Error"], "TDAT_ERROR")

    def test_invalid_worktree_command_is_structured(self):
        self.assertEqual(self.dev("worktree", "unknown", code=2)["Error"], "INVALID_REQUEST")
