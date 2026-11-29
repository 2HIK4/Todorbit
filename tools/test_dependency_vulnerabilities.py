#!/usr/bin/env python3
"""Comprehensive regression unit tests for dependency vulnerability scanning.

Covers:
- Successful clean responses
- Known vulnerabilities detection
- Network timeouts and bounded retry handling
- HTTP failures (500, 503)
- Rate limiting (HTTP 429) and backoff
- Malformed JSON responses
- Missing or incomplete result arrays
- Unsupported ecosystems safely categorized
- Explicit offline-only execution
- Unexpected exceptions not silently swallowed
- Current repository dependencies clean
"""

from __future__ import annotations

import importlib.util
import io
import json
import sys
import unittest
import urllib.error
from pathlib import Path
from unittest.mock import MagicMock, call, patch

ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / "tools" / "check_dependency_vulnerabilities.py"
SPEC = importlib.util.spec_from_file_location("check_dependency_vulnerabilities", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
scanner = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = scanner
SPEC.loader.exec_module(scanner)


class MockHttpResponse:
    def __init__(self, body_dict_or_str: dict | str, status: int = 200):
        if isinstance(body_dict_or_str, dict):
            self.content = json.dumps(body_dict_or_str).encode("utf-8")
        else:
            self.content = body_dict_or_str.encode("utf-8")
        self.status = status

    def read(self) -> bytes:
        return self.content

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        pass


class DependencyVulnerabilityTests(unittest.TestCase):
    def test_collects_manifest_dependencies_and_categorizes_correctly(self):
        data = scanner.collect_manifest_dependencies(ROOT)
        candidates = data["scanned_candidates"]
        excluded = data["excluded_or_unsupported"]
        unresolved = data["unresolved"]

        self.assertGreater(len(candidates), 20)
        candidate_ecosystems = {d["ecosystem"] for d in candidates}
        self.assertIn("Pub", candidate_ecosystems)
        self.assertIn("NuGet", candidate_ecosystems)
        self.assertIn("Maven", candidate_ecosystems)
        self.assertNotIn("Gradle", candidate_ecosystems)

        excluded_names = {d["name"] for d in excluded}
        self.assertIn("gradle-wrapper", excluded_names)
        self.assertEqual(len(unresolved), 0, f"Found unresolved dependencies: {unresolved}")

    def test_successful_clean_response(self):
        test_chunk = [
            {"name": "safe-pub-pkg", "version": "1.0.0", "ecosystem": "Pub"},
            {"name": "safe-nuget-pkg", "version": "2.0.0", "ecosystem": "NuGet"},
        ]
        mock_response = {
            "results": [
                {"vulns": []},
                {"vulns": []},
            ]
        }
        with patch("urllib.request.urlopen", return_value=MockHttpResponse(mock_response)):
            findings = scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=1)
            self.assertEqual(findings, [])

    def test_known_vulnerabilities_detected(self):
        test_chunk = [
            {"name": "vulnerable-pkg", "version": "1.0.0", "ecosystem": "Pub"},
            {"name": "safe-pkg", "version": "2.0.0", "ecosystem": "Pub"},
        ]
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
        with patch("urllib.request.urlopen", return_value=MockHttpResponse(mock_response)):
            findings = scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=1)
            self.assertEqual(len(findings), 1)
            self.assertEqual(findings[0]["package"], "vulnerable-pkg")
            self.assertEqual(findings[0]["id"], "GHSA-test-1234")
            self.assertEqual(findings[0]["source"], "OSV API")

    def test_network_timeouts_bounded_retries_and_raises(self):
        test_chunk = [{"name": "pkg-a", "version": "1.0.0", "ecosystem": "Pub"}]
        with patch("urllib.request.urlopen", side_effect=TimeoutError("Request timed out")) as mock_url:
            with patch("time.sleep") as mock_sleep:
                with self.assertRaises(scanner.ScanUnavailableError) as ctx:
                    scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=2, backoff_factor=0.01)
                self.assertIn("network failure after 3 attempts", str(ctx.exception))
                self.assertEqual(mock_url.call_count, 3)
                self.assertEqual(mock_sleep.call_count, 2)

    def test_http_failures_500_503_bounded_retries_and_raises(self):
        test_chunk = [{"name": "pkg-a", "version": "1.0.0", "ecosystem": "Pub"}]
        http_err = urllib.error.HTTPError(
            url=scanner.OSV_BATCH_URL,
            code=503,
            msg="Service Unavailable",
            hdrs={},
            fp=io.BytesIO(b"Service overloaded"),
        )
        with patch("urllib.request.urlopen", side_effect=http_err) as mock_url:
            with patch("time.sleep"):
                with self.assertRaises(scanner.ScanUnavailableError) as ctx:
                    scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=2, backoff_factor=0.01)
                self.assertIn("HTTP 503 after 3 attempts", str(ctx.exception))
                self.assertEqual(mock_url.call_count, 3)

    def test_rate_limiting_429_handles_retry_and_backoff(self):
        test_chunk = [{"name": "pkg-a", "version": "1.0.0", "ecosystem": "Pub"}]
        http_429 = urllib.error.HTTPError(
            url=scanner.OSV_BATCH_URL,
            code=429,
            msg="Too Many Requests",
            hdrs={},
            fp=io.BytesIO(b"Rate limit exceeded"),
        )
        # Attempt 1: 429, Attempt 2: Success
        success_resp = MockHttpResponse({"results": [{"vulns": []}]})
        with patch("urllib.request.urlopen", side_effect=[http_429, success_resp]) as mock_url:
            with patch("time.sleep") as mock_sleep:
                findings = scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=2, backoff_factor=0.01)
                self.assertEqual(findings, [])
                self.assertEqual(mock_url.call_count, 2)
                self.assertEqual(mock_sleep.call_count, 1)

    def test_http_400_client_error_fails_immediately_without_retry(self):
        test_chunk = [{"name": "bad-pkg", "version": "1.0.0", "ecosystem": "Pub"}]
        http_400 = urllib.error.HTTPError(
            url=scanner.OSV_BATCH_URL,
            code=400,
            msg="Bad Request",
            hdrs={},
            fp=io.BytesIO(b'{"message": "invalid ecosystem"}'),
        )
        with patch("urllib.request.urlopen", side_effect=http_400) as mock_url:
            with patch("time.sleep") as mock_sleep:
                with self.assertRaises(scanner.InvalidScanResponseError) as ctx:
                    scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=2)
                self.assertIn("HTTP 400", str(ctx.exception))
                self.assertEqual(mock_url.call_count, 1)
                self.assertEqual(mock_sleep.call_count, 0)

    def test_malformed_json_raises_invalid_scan_response(self):
        test_chunk = [{"name": "pkg-a", "version": "1.0.0", "ecosystem": "Pub"}]
        with patch("urllib.request.urlopen", return_value=MockHttpResponse("<html>Not JSON</html>")):
            with self.assertRaises(scanner.InvalidScanResponseError) as ctx:
                scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=1)
            self.assertIn("malformed JSON", str(ctx.exception))

    def test_missing_or_incomplete_result_arrays(self):
        test_chunk = [
            {"name": "pkg-a", "version": "1.0.0", "ecosystem": "Pub"},
            {"name": "pkg-b", "version": "2.0.0", "ecosystem": "Pub"},
        ]
        # Case A: Missing 'results' key
        with patch("urllib.request.urlopen", return_value=MockHttpResponse({"status": "ok"})):
            with self.assertRaises(scanner.InvalidScanResponseError) as ctx:
                scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=1)
            self.assertIn("missing 'results' array", str(ctx.exception))

        # Case B: Results count mismatch (sent 2 queries, got 1 result)
        mismatch_resp = {"results": [{"vulns": []}]}
        with patch("urllib.request.urlopen", return_value=MockHttpResponse(mismatch_resp)):
            with self.assertRaises(scanner.InvalidScanResponseError) as ctx:
                scanner.query_osv_batch_chunk(test_chunk, timeout=5, max_retries=1)
            self.assertIn("results count (1) does not match queries count (2)", str(ctx.exception))

    def test_unsupported_ecosystems_safely_excluded(self):
        raw_components = [
            {"name": "dev.flutter.flutter-plugin-loader", "version": "1.0.0", "ecosystem": "gradle-plugin"},
            {"name": "gradle-wrapper", "version": "9.3.1", "ecosystem": "gradle-wrapper"},
            {"name": "androidx.core:core", "version": "1.17.0", "ecosystem": "maven"},
        ]
        # Verify parser maps Maven coordinate to Maven, and others to excluded
        with patch.object(scanner, "load_sbom_parsers") as mock_mod:
            mock_inst = MagicMock()
            mock_inst.parse_pubspec_lock.return_value = []
            mock_inst.parse_nuget_csproj.return_value = []
            mock_inst.parse_gradle_components.return_value = raw_components
            mock_mod.return_value = mock_inst

            data = scanner.collect_manifest_dependencies(ROOT)
            self.assertEqual(len(data["scanned_candidates"]), 1)
            self.assertEqual(data["scanned_candidates"][0]["ecosystem"], "Maven")
            self.assertEqual(len(data["excluded_or_unsupported"]), 2)
            excluded_names = {x["name"] for x in data["excluded_or_unsupported"]}
            self.assertIn("dev.flutter.flutter-plugin-loader", excluded_names)
            self.assertIn("gradle-wrapper", excluded_names)

    def test_explicit_offline_only_execution(self):
        # Clean offline case
        report = scanner.scan_dependencies(ROOT, allow_network=False)
        self.assertEqual(report["status"], scanner.ScanStatus.OFFLINE_CLEAN)
        self.assertEqual(report["scan_mode"], "offline-only")
        self.assertEqual(report["findings"], [])
        self.assertIn("Manifest-only static advisory check", report["manifest_limitations"])

        # Offline advisory failure case
        vulnerable_dep = [{"name": "org.jetbrains.kotlin.android", "version": "2.4.0", "ecosystem": "Gradle-Plugin"}]
        findings = scanner.check_offline_advisories(vulnerable_dep)
        self.assertEqual(len(findings), 1)
        self.assertEqual(findings[0]["package"], "org.jetbrains.kotlin.android")
        self.assertEqual(findings[0]["id"], "CVE-2026-53914")

    def test_unexpected_exceptions_not_swallowed(self):
        with patch.object(scanner, "collect_manifest_dependencies", side_effect=RuntimeError("Corrupt manifest")):
            with self.assertRaises(RuntimeError) as ctx:
                scanner.scan_dependencies(ROOT, allow_network=True)
            self.assertIn("Corrupt manifest", str(ctx.exception))

    def test_current_repo_dependencies_clean(self):
        # Run real scan on the actual repository
        report = scanner.scan_dependencies(ROOT, allow_network=True)
        self.assertIn(report["status"], (scanner.ScanStatus.SUCCESS_CLEAN, scanner.ScanStatus.OFFLINE_CLEAN))
        self.assertEqual(report["findings"], [], f"Found unexpected vulnerabilities: {report['findings']}")
        self.assertGreater(report["counts"]["scanned_online"], 50)


if __name__ == "__main__":
    unittest.main()
