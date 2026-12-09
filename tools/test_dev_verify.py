"""Check explicit verification plans and fail-closed command execution."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SHELL = shutil.which('pwsh') or shutil.which('powershell')


def plain_error(text):
    """Ignore PowerShell's ANSI styling and wrapped diagnostic gutters."""
    text = re.sub(r'\x1b\[[0-9;]*m', '', text)
    return ' '.join(re.sub(r'(?m)^\s*\|\s?', '', text).split())


class DiagnosticTest(unittest.TestCase):
    def test_error_text_preserves_message_across_styled_continuations(self):
        message = 'Quick requires explicit -ChangedPaths and -Tests; tests are never guessed.'
        wrapped = ('\x1b[31;1m     | Quick requires explicit -ChangedPaths and -Tests; '
                   'tests are never\x1b[0m\n\x1b[31;1m     | guessed.\x1b[0m\n')
        self.assertEqual(plain_error(wrapped), message)
        self.assertEqual(plain_error(message), message)
        self.assertNotIn('tests are never guessed', plain_error('Unexpected failure'))


class CatalogTest(unittest.TestCase):
    def test_local_device_harness_keeps_the_disposable_installation(self):
        harness = (ROOT / 'tools/test-android-update.ps1').read_text()
        self.assertIn("'drive','--keep-app-running'", harness)
        self.assertIn('AllowDebugDowngrade', harness)
        self.assertNotIn("'uninstall'", harness)

    def test_document_routes_and_feature_paths_exist(self):
        result = subprocess.run(
            [sys.executable, 'tools/dev/check-docs.py'], cwd=ROOT, capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


@unittest.skipUnless(SHELL, 'PowerShell is required for verification helper checks')
class VerifyTest(unittest.TestCase):
    def run_helper(self, *args, env=None):
        return subprocess.run([SHELL, '-NoProfile', '-File', 'tools/dev/verify.ps1', *args],
                              cwd=ROOT, env=env, capture_output=True, text=True)

    def plan(self, *args):
        result = self.run_helper(*args, '-Plan')
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_quick_refuses_to_guess_tests(self):
        result = self.run_helper('-Mode', 'Quick', '-ChangedPaths', 'lib/main.dart', '-Plan')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('tests are never guessed', plain_error(result.stderr))

    def test_governance_plan_is_self_contained_and_included_in_full(self):
        steps = self.plan('-Mode', 'Governance')
        self.assertEqual(steps, [
            {'tool': 'python', 'arguments': ['tools/dev/check-docs.py']},
            {'tool': 'python', 'arguments': ['-m', 'unittest', 'tools.test_dev_governance']},
            {'tool': 'python', 'arguments': ['-m', 'unittest', 'discover', '-s', 'tools/dev',
                                              '-p', 'test_repository_context.py', '-k', 'capability']},
            {'tool': 'git', 'arguments': ['diff', '--check', 'HEAD']},
        ])
        self.assertEqual(self.plan('-Mode', 'Full')[:2], steps[:2])

    def test_governance_rejects_mixed_platform_selection(self):
        result = self.run_helper('-Mode', 'Governance', '-Platform', 'Windows', '-Plan')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Select app or platform checks separately', plain_error(result.stderr))

    def test_every_feature_plan_uses_its_explicit_tests(self):
        catalog = json.loads((ROOT / 'tools/dev/features.json').read_text())
        for feature, group in catalog.items():
            with self.subTest(feature=feature):
                steps = self.plan('-Mode', 'Feature', '-Feature', feature)
                flutter = [step['arguments'] for step in steps
                           if step['tool'] == 'flutter' and step['arguments'][0] == 'test']
                for test in group['tests']:
                    path = Path(test)
                    if path.suffix == '.py':
                        args = ['-m', 'unittest', 'discover', '-s', path.parent.as_posix(), '-p', path.name]
                        self.assertIn({'tool': 'python', 'arguments': args}, steps)
                    else:
                        self.assertTrue(any(test in args for args in flutter))
                for args in flutter:
                    self.assertNotIn('test', args[1:])

    def test_full_includes_independent_suite_and_platform_gates(self):
        steps = self.plan('-Mode', 'Full', '-Platform', 'All', '-Device', 'emulator-5580')
        tests = next(s['arguments'] for s in steps if s['tool'] == 'flutter' and s['arguments'][0] == 'test')
        self.assertIn('test', tests[1:])
        flat = json.dumps(steps)
        for name in ('test-android-update.ps1', 'build-windows-release.ps1', 'native-self-test.ps1', 'test_prepare_android_release.py', 'test_windows_sandbox_prepare.py'):
            self.assertIn(name, flat)
        self.assertNotIn('clean', flat)

    def test_android_requires_explicit_disposable_emulator(self):
        result = self.run_helper('-Mode', 'Full', '-Platform', 'Android', '-Device', 'personal-phone', '-Plan')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('isolated disposable AVD', plain_error(result.stderr))

    @unittest.skipUnless(os.name == 'nt', 'Uses Windows native-command fixtures')
    def test_failing_selected_tests_stop_the_pipeline(self):
        with tempfile.TemporaryDirectory(prefix='todorbit-verify-command-') as directory:
            directory = Path(directory)
            (directory / 'dart.cmd').write_text('@echo off\nexit /b 0\n')
            (directory / 'flutter.cmd').write_text('@echo off\nif "%1"=="test" exit /b 17\nexit /b 0\n')
            env = dict(os.environ, PATH=str(directory) + os.pathsep + os.environ['PATH'])
            result = self.run_helper('-Mode', 'Quick', '-ChangedPaths', 'lib/data/profile_fingerprint.dart',
                                     '-Tests', 'test/cloud/cloud_transfer_history_test.dart', env=env)
            self.assertNotEqual(result.returncode, 0, result.stdout)
            self.assertIn('exit=17', result.stdout)
            self.assertNotIn('git diff --check', result.stdout)

    @unittest.skipUnless(os.name == 'nt', 'Uses Windows native-command fixtures')
    def test_native_warnings_are_retained_and_nonzero_exit_still_fails(self):
        with tempfile.TemporaryDirectory(prefix='todorbit-native-command-') as directory:
            tool = Path(directory) / 'fixture.cmd'
            script = "$ErrorActionPreference='Stop'; . ./tools/dev/native-command.ps1; Invoke-TodorbitNative -Command $env:TODORBIT_NATIVE_FIXTURE"
            env = dict(os.environ, TODORBIT_NATIVE_FIXTURE=str(tool))
            for code in (0, 17):
                tool.write_text(f'@echo off\necho expected warning 1>&2\nexit /b {code}\n')
                result = subprocess.run([SHELL, '-NoProfile', '-Command', script], cwd=ROOT,
                                        env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, code == 0, result.stderr)
                self.assertIn('expected warning', result.stdout)
                if code:
                    self.assertIn('(17)', result.stderr)

    @unittest.skipUnless(os.name == 'nt', 'Tests Windows PowerShell dev.ps1 CLI routing')
    def test_dev_verify_feature_positional_and_named_match(self):
        dev = str(ROOT / 'tools/dev/dev.ps1')
        pos = subprocess.run(
            [SHELL, '-NoProfile', '-NonInteractive', '-File', dev, 'verify', 'feature', 'settings-ui', '-Plan'],
            cwd=ROOT, capture_output=True, text=True,
        )
        named = subprocess.run(
            [SHELL, '-NoProfile', '-NonInteractive', '-File', dev, 'verify', 'feature', '-Feature', 'settings-ui', '-Plan'],
            cwd=ROOT, capture_output=True, text=True,
        )
        self.assertEqual(pos.returncode, 0, pos.stderr + pos.stdout)
        self.assertEqual(named.returncode, 0, named.stderr + named.stdout)
        self.assertEqual(json.loads(pos.stdout), json.loads(named.stdout))

    @unittest.skipUnless(os.name == 'nt', 'Tests Windows PowerShell dev.ps1 package gate')
    def test_dev_package_rejects_zero_artifacts_without_config_only(self):
        dev = str(ROOT / 'tools/dev/dev.ps1')
        if (ROOT / 'build/windows/x64/runner/Release').exists():
            return
        res = subprocess.run(
            [SHELL, '-NoProfile', '-NonInteractive', '-File', dev, 'package', 'Windows'],
            cwd=ROOT, capture_output=True, text=True,
        )
        self.assertNotEqual(res.returncode, 0)
        self.assertIn('MISSING_ARTIFACTS', res.stdout)
        cfg = subprocess.run(
            [SHELL, '-NoProfile', '-NonInteractive', '-File', dev, 'package', 'Windows', '-ConfigOnly'],
            cwd=ROOT, capture_output=True, text=True,
        )
        self.assertEqual(cfg.returncode, 0, cfg.stderr + cfg.stdout)

        win_script = str(ROOT / 'tools/verify-windows-artifact.py')
        standalone = subprocess.run(
            [sys.executable, win_script],
            cwd=ROOT, capture_output=True, text=True,
        )
        self.assertNotEqual(standalone.returncode, 0)
        self.assertEqual(json.loads(standalone.stdout)['artifact_status'], 'MISSING_ARTIFACTS')
        standalone_cfg = subprocess.run(
            [sys.executable, win_script, '--config-only'],
            cwd=ROOT, capture_output=True, text=True,
        )
        self.assertEqual(standalone_cfg.returncode, 0, standalone_cfg.stderr + standalone_cfg.stdout)


if __name__ == '__main__':
    unittest.main()
