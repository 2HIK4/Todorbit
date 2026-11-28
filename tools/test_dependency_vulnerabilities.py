#!/usr/bin/env python3
"""Unit tests for dependency vulnerability scanning and offline advisory checks."""

from __future__ import annotations

import importlib.util
import json
import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / "tools" / "check_dependency_vulnerabilities.py"
SPEC = importlib.util.spec_from_file_location("check_dependency_vulnerabilities", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
scanner = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = scanner
SPEC.loader.exec_module(scanner)


class DependencyVulnerabilityTests(unittest.TestCase):
    def test_collects_manifest_dependencies(self):
        deps = scanner.collect_manifest_dependencies(ROOT)
        self.assertGreater(len(deps), 20)
        ecosystems = {d["ecosystem"] for d in deps}
        self.assertIn("Pub", ecosystems)
        self.assertIn("NuGet", ecosystems)

    def test_offline_advisory_flags_vulnerable_kotlin(self):
        test_deps = [
            {"name": "org.jetbrains.kotlin.android", "version": "2.4.0", "ecosystem": "Gradle"},
            {"name": "org.jetbrains.kotlin.android", "version": "2.4.21", "ecosystem": "Gradle"},
        ]
        findings = scanner.check_offline_advisories(test_deps)
        self.assertEqual(len(findings), 1)
        self.assertEqual(findings[0]["package"], "org.jetbrains.kotlin.android")
        self.assertEqual(findings[0]["id"], "CVE-2026-53914")

    def test_osv_batch_query_parsing(self):
        mock_response = {
            "results": [
                {
                    "vulns": [
                        {
                            "id": "GHSA-test-1234",
                            "summary": "Mock test vulnerability",
                        }
                    ]
                },
                {"vulns": []},
            ]
        }
        test_deps = [
            {"name": "vulnerable-pkg", "version": "1.0.0", "ecosystem": "Pub"},
            {"name": "safe-pkg", "version": "2.0.0", "ecosystem": "Pub"},
        ]

        class MockHttpResponse:
            def read(self):
                return json.dumps(mock_response).encode("utf-8")
            def __enter__(self):
                return self
            def __exit__(self, exc_type, exc_val, exc_tb):
                pass

        with patch("urllib.request.urlopen", return_value=MockHttpResponse()):
            findings = scanner.query_osv_batch(test_deps)
            self.assertEqual(len(findings), 1)
            self.assertEqual(findings[0]["package"], "vulnerable-pkg")
            self.assertEqual(findings[0]["id"], "GHSA-test-1234")

    def test_current_repo_dependencies_clean(self):
        findings = scanner.scan_dependencies(ROOT, allow_network=False)
        self.assertEqual(findings, [], f"Found unexpected local advisories: {findings}")


if __name__ == "__main__":
    unittest.main()
