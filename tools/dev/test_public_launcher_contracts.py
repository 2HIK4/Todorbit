"""Public launcher JSON and argument contracts."""
import json
import os
from pathlib import Path
import subprocess

from tools.dev.test_task_orchestration import PS, TdatFixture


class TestPublicLauncherContracts(TdatFixture):
    def test_verify_resume_reruns_edited_untracked_suite(self):
        first = self.repo / 'tools/test_first.py'
        first.write_text('import unittest\nclass T(unittest.TestCase):\n'
                         ' def test_first(self): self.assertTrue(True)\n')
        (self.repo / 'tools/test_second.py').write_text(
            'import os, unittest\nclass T(unittest.TestCase):\n'
            ' def test_second(self): self.assertEqual(os.getenv("TDAT_RESUME_FIXTURE"), "pass")\n')
        scope = ("& ./tools/dev/dev.ps1 verify quick -ChangedPaths 'tools/test_first.py' "
                 "-Tests @('tools/test_first.py', 'tools/test_second.py')")

        def verify(state, options=''):
            return subprocess.run([*PS, '-Command', f'{scope} {options}; exit $LASTEXITCODE'],
                                  cwd=self.repo, capture_output=True, text=True, timeout=60,
                                  env=dict(os.environ, TDAT_RESUME_FIXTURE=state))

        initial = verify('fail')
        self.assertNotEqual(initial.returncode, 0, initial.stdout)
        self.assertIn('status=PASS', initial.stdout)
        self.assertIn('test_second.py', initial.stdout)
        status = self.git('status', '--porcelain')
        first.write_text(first.read_text().replace('True)', 'False)'))
        self.assertEqual(self.git('status', '--porcelain'), status)
        resumed = verify('pass', '-Resume')
        self.assertNotEqual(resumed.returncode, 0, resumed.stdout)
        self.assertIn('test_first.py', resumed.stdout)
        self.assertIn('FAILED', resumed.stdout)

    def test_verify_json_and_array_arguments_round_trip_through_public_launcher(self):
        files = ['tools/test_array_alpha.py', 'tools/test_array_beta.py']
        for name in files:
            (self.repo / name).write_text(
                'import unittest\nclass T(unittest.TestCase):\n'
                f' def test_{Path(name).stem}(self): self.assertTrue(True)\n', encoding='utf-8')
        scope = ("& ./tools/dev/dev.ps1 verify quick "
                 "-ChangedPaths @('tools/test_array_alpha.py', 'tools/test_array_beta.py') "
                 "-Tests @('tools/test_array_alpha.py', 'tools/test_array_beta.py') -Json")
        result = subprocess.run([*PS, '-Command', f'{scope}; exit $LASTEXITCODE'],
                                cwd=self.repo, capture_output=True, text=True, timeout=90)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        summary = json.loads(result.stdout)
        self.assertEqual(summary['status'], 'PASS')
        self.assertEqual(summary['mode'], 'Quick')
        self.assertEqual(summary['scope']['changedPaths'], files)
        self.assertEqual(summary['scope']['tests'], files)
        checks = summary['scope']['plannedSteps']
        self.assertEqual(len([step for step in checks if step.startswith('python ')]), 2)
        self.assertEqual(summary['evidenceReuse']['decision'], 'not_eligible')
        self.assertTrue((self.repo / summary['receipt']).is_file())
        full_receipt = json.loads((self.repo / summary['receipt']).read_text(encoding='utf-8-sig'))
        self.assertTrue(all(step['status'] == 'PASS' for step in full_receipt['steps']))

    def test_verify_json_failure_propagates_nonzero_process_exit(self):
        test_file = self.repo / 'tools/test_json_failure.py'
        test_file.write_text('import unittest\nclass T(unittest.TestCase):\n'
                             ' def test_fail(self): self.fail("synthetic json failure")\n',
                             encoding='utf-8')
        result = subprocess.run(
            [*PS, '-File', 'tools/dev/dev.ps1', 'verify', 'quick',
             '-ChangedPaths', 'tools/test_json_failure.py',
             '-Tests', 'tools/test_json_failure.py', '-Json'],
            cwd=self.repo, capture_output=True, text=True, timeout=90)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        summary = json.loads(result.stdout)
        self.assertEqual(summary['status'], 'FAIL')
        self.assertEqual(summary['mode'], 'Quick')
        self.assertTrue(summary['failure']['kind'])
        self.assertTrue(summary['failure']['action'])
        self.assertTrue(summary['failure']['retryCommand'])
        self.assertFalse(Path(summary['failure']['log']).is_absolute())
        self.assertTrue((self.repo / summary['failure']['log']).is_file())

    def test_retry_arguments_round_trip_through_windows_powershell(self):
        self.run_ps(r"""
Import-Module ./tools/dev/modules/Diagnostics.psm1 -DisableNameChecking
$paths = @("tools/team's suite.py", ('tools/team' + [char]0x2019 + 's suite.py'),
           ('tools/team' + [char]0x2018 + 's suite.py'),
           'tools/[suite] & ; $(marker) # ` % !.py')
$retry = Format-VerificationRetry quick ([ordered]@{ ChangedPaths=$paths; Tests=$paths[1] })
$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseInput($retry, [ref]$tokens, [ref]$errors)
if ($errors.Count -or $ast.EndBlock.Statements.Count -ne 1) { throw "Invalid retry: $retry" }
$parts = @($ast.FindAll({param($node) $node -is [System.Management.Automation.Language.CommandAst]}, $true))
if ($parts.Count -ne 1) { throw 'Unexpected additional command' }
$literals = @($ast.FindAll({param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst]}, $true))
$expected = @('.\tools\dev\dev.ps1', 'verify', 'quick') + $paths + $paths[1]
$actual = @($literals | ForEach-Object Value)
if (Compare-Object $expected $actual -SyncWindow 0 -CaseSensitive) { throw 'Retry changed argument values' }
""")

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

    def test_changed_json_summary_success_and_failure_preserve_receipt_and_failure_pointer(self):
        test_file = self.repo / 'tools/test_changed_summary.py'
        test_file.write_text('import unittest\nclass T(unittest.TestCase):\n'
                             ' def test_ok(self): self.assertTrue(True)\n', encoding='utf-8')
        self.git('add', 'tools/test_changed_summary.py')
        self.git('-c', 'user.name=TDAT fixture', '-c', 'user.email=fixture@example.invalid',
                 '-c', 'core.hooksPath=NUL', 'commit', '-qm', 'Add summary fixture')
        test_file.write_text(test_file.read_text(encoding='utf-8') + '# changed\n', encoding='utf-8')
        passed = self.dev('verify', 'changed')
        self.assertEqual(passed['status'], 'PASS')
        self.assertEqual(passed['mode'], 'Changed')
        self.assertIn('tools/test_changed_summary.py', passed['scope']['tests'])
        self.assertIsNone(passed['failure'])
        self.assertTrue((self.repo / passed['receipt']).is_file())

        test_file.write_text('import unittest\nclass T(unittest.TestCase):\n'
                             ' def test_fail(self): self.fail("synthetic")\n', encoding='utf-8')
        failed = self.dev('verify', 'changed', code=1)
        self.assertEqual(failed['status'], 'FAIL')
        self.assertEqual(failed['mode'], 'Changed')
        failure = failed['failure']
        self.assertEqual(failure['kind'], 'TEST_FAILURE')
        self.assertTrue(failure['action'])
        self.assertTrue(failure['retryCommand'])
        self.assertNotEqual(failure['exitCode'], 0)
        self.assertFalse(Path(failure['log']).is_absolute())
        self.assertTrue((self.repo / failure['log']).is_file())
        self.assertIn('synthetic', (self.repo / failure['log']).read_text(encoding='utf-8-sig'))
        self.assertEqual(failed['receipt'], '')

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
