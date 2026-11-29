#!/usr/bin/env python3
"""Unit tests for static security and supply-chain hygiene checks."""

from __future__ import annotations

import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / "tools" / "check_security_hygiene.py"
SPEC = importlib.util.spec_from_file_location("check_security_hygiene", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
hygiene = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = hygiene
SPEC.loader.exec_module(hygiene)


class SecurityHygieneTests(unittest.TestCase):
    def test_rejects_unpinned_action_and_missing_persist_credentials(self):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            wf_dir = repo / ".github" / "workflows"
            wf_dir.mkdir(parents=True)
            (wf_dir / "bad.yml").write_text(
                "name: Bad\non: push\npermissions:\n  contents: read\njobs:\n  ci-gate:\n    name: CI Gate\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v4\n",
                encoding="utf-8",
            )
            errors = hygiene.check_workflows(repo, require_ci_gate=True)
            self.assertTrue(any("40-char commit SHA" in e for e in errors))
            self.assertTrue(any("persist-credentials: false" in e for e in errors))

    def test_rejects_untrusted_github_event_interpolation_in_run(self):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            wf_dir = repo / ".github" / "workflows"
            wf_dir.mkdir(parents=True)
            (wf_dir / "inject.yml").write_text(
                "name: Inject\non: pull_request\npermissions:\n  contents: read\njobs:\n  ci-gate:\n    name: CI Gate\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo \"${{ github.event.pull_request.title }}\"\n",
                encoding="utf-8",
            )
            errors = hygiene.check_workflows(repo, require_ci_gate=True)
            self.assertTrue(any("untrusted github.event interpolation" in e for e in errors))

    def test_rejects_vulnerable_kotlin_and_missing_gradle_sha256(self):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            (repo / "android" / "gradle" / "wrapper").mkdir(parents=True)
            (repo / "android" / "settings.gradle.kts").write_text(
                'plugins {\n    id("org.jetbrains.kotlin.android") version "2.4.0" apply false\n}\n',
                encoding="utf-8",
            )
            (repo / "android" / "gradle" / "wrapper" / "gradle-wrapper.properties").write_text(
                "distributionUrl=https\\://services.gradle.org/distributions/gradle-9.3.1-all.zip\n",
                encoding="utf-8",
            )
            errors = hygiene.check_android_and_dotnet_config(repo)
            self.assertTrue(any("CVE-2026-53914" in e for e in errors))
            self.assertTrue(any("distributionSha256Sum" in e for e in errors))

    def test_rejects_write_all_permissions_and_head_ref_in_commented_run(self):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            wf_dir = repo / ".github" / "workflows"
            wf_dir.mkdir(parents=True)
            (wf_dir / "bad.yml").write_text(
                "name: Bad\non: pull_request\npermissions: write-all\njobs:\n  ci-gate:\n    name: CI Gate\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262\n        # persist-credentials: false\n      - run: | # note\n          echo ${{ github.head_ref }}\n",
                encoding="utf-8",
            )
            errors = hygiene.check_workflows(repo, require_ci_gate=True)
            self.assertTrue(any("write-all" in e for e in errors))
            self.assertTrue(any("persist-credentials: false" in e for e in errors))
            self.assertTrue(any("untrusted github.event interpolation" in e for e in errors))

    def test_rejects_run_in_shell_in_dart_source(self):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            (repo / "lib").mkdir(parents=True)
            (repo / "lib" / "bad.dart").write_text(
                "Future<void> bad() async { await Process.run('cmd', [], runInShell: true); }\n",
                encoding="utf-8",
            )
            errors = hygiene.check_source_patterns(repo)
            self.assertTrue(any("runInShell: true" in e for e in errors))

    def test_rejects_main_activity_missing_biometric_session_guards(self):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder)
            act_dir = repo / "android" / "app" / "src" / "main" / "kotlin" / "io" / "github" / "hik4" / "todorbit"
            act_dir.mkdir(parents=True)
            (act_dir / "MainActivity.kt").write_text(
                "class MainActivity : FlutterActivity() { fun authenticate() { /* unhardened */ } }\n",
                encoding="utf-8",
            )
            errors = hygiene.check_android_and_dotnet_config(repo)
            self.assertTrue(any("signal.isCanceled" in e for e in errors))
            self.assertTrue(any("currentAuthSessionId" in e for e in errors))
            self.assertTrue(any("activityVisible" in e for e in errors))


if __name__ == "__main__":
    unittest.main()
