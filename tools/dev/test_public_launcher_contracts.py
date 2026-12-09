"""Public launcher JSON and argument contracts."""
from tools.dev.test_task_orchestration import TdatFixture


class TestPublicLauncherContracts(TdatFixture):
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
