#!/usr/bin/env python3
"""Dependency vulnerability scanner for Todorbit multi-ecosystem dependencies.

Queries Open Source Vulnerabilities (OSV) API (https://api.osv.dev/v1/querybatch)
in batches for Dart/Pub, NuGet, and Maven dependencies extracted from project
manifests (pubspec.lock, *.csproj, and Gradle build files).

Includes offline static advisory verification for tracked ecosystem baselines
(e.g., Kotlin CVE-2026-53914).

Manifest-only Scope and Limitations:
    This tool performs manifest-derived vulnerability scanning based on resolved
    dependency locks and declarations. It does NOT inspect compiled native
    binaries (e.g., C/C++ engine binaries, Windows DLLs, Android ELF .so libraries),
    nor does it cover unlisted transitive sub-dependencies not captured in lockfiles.
"""

from __future__ import annotations

import argparse
import enum
import importlib.util
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
OSV_BATCH_URL = "https://api.osv.dev/v1/querybatch"
DEFAULT_BATCH_SIZE = 100
DEFAULT_TIMEOUT_SECONDS = 15
DEFAULT_MAX_RETRIES = 2
BACKOFF_FACTOR = 0.5


class ScanStatus(str, enum.Enum):
    SUCCESS_CLEAN = "SUCCESS_CLEAN"
    VULNERABILITIES_FOUND = "VULNERABILITIES_FOUND"
    OFFLINE_CLEAN = "OFFLINE_CLEAN"
    SCAN_UNAVAILABLE = "SCAN_UNAVAILABLE"
    INVALID_RESPONSE = "INVALID_RESPONSE"


class VulnerabilityScanError(Exception):
    """Base exception for dependency vulnerability scanner failures."""


class ScanUnavailableError(VulnerabilityScanError):
    """Raised when remote OSV service is unreachable, timed out, or rate-limited after retries."""


class InvalidScanResponseError(VulnerabilityScanError):
    """Raised when OSV returns an HTTP 4xx client error, malformed JSON, or mismatched results."""


# Local baseline of known resolved/monitored advisories for offline CI verification
KNOWN_FIXED_ADVISORIES: dict[str, dict[str, str]] = {
    "org.jetbrains.kotlin.android": {
        "advisory": "CVE-2026-53914",
        "min_version": "2.4.20",
        "description": "Compiler code generation vulnerability addressed in Kotlin >= 2.4.20",
    },
    "com.android.application": {
        "advisory": "AGP-SEC-BASELINE",
        "min_version": "9.1.0",
        "description": "Android Gradle Plugin baseline requirement",
    },
}


def load_sbom_parsers(repo_root: Path):
    sbom_path = repo_root / "tools" / "generate-sbom.py"
    if not sbom_path.is_file():
        raise FileNotFoundError(f"Missing SBOM generator at {sbom_path}")
    spec = importlib.util.spec_from_file_location("generate_sbom", sbom_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load SBOM module from {sbom_path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def collect_manifest_dependencies(repo_root: Path) -> dict[str, list[dict[str, str]]]:
    mod = load_sbom_parsers(repo_root)

    scanned_candidates: list[dict[str, str]] = []
    excluded_or_unsupported: list[dict[str, str]] = []
    unresolved: list[dict[str, str]] = []

    # 1. Pub packages from pubspec.lock
    lock_path = repo_root / "pubspec.lock"
    if lock_path.is_file():
        for pkg in mod.parse_pubspec_lock(lock_path):
            name = pkg.get("name")
            version = pkg.get("version")
            if name and version:
                scanned_candidates.append({
                    "name": name,
                    "version": version,
                    "ecosystem": "Pub",
                })
            else:
                unresolved.append({
                    "name": name or "unknown",
                    "version": version or "unknown",
                    "ecosystem": "Pub",
                    "reason": "Missing package name or version in pubspec.lock",
                })

    # 2. NuGet packages from *.csproj
    for pkg in mod.parse_nuget_csproj(repo_root):
        name = pkg.get("name")
        version = pkg.get("version")
        if name and version:
            scanned_candidates.append({
                "name": name,
                "version": version,
                "ecosystem": "NuGet",
            })
        else:
            unresolved.append({
                "name": name or "unknown",
                "version": version or "unknown",
                "ecosystem": "NuGet",
                "reason": "Missing package name or version in .csproj",
            })

    # 3. Gradle components
    for comp in mod.parse_gradle_components(repo_root):
        name = comp.get("name")
        version = comp.get("version")
        if not name or not version:
            unresolved.append({
                "name": name or "unknown",
                "version": version or "unknown",
                "ecosystem": "Gradle",
                "reason": "Missing component name or version",
            })
            continue

        if ":" in name:
            # Standard Maven coordinate (group:artifact) supported by OSV Maven ecosystem
            scanned_candidates.append({
                "name": name,
                "version": version,
                "ecosystem": "Maven",
            })
        elif name == "gradle-wrapper":
            excluded_or_unsupported.append({
                "name": name,
                "version": version,
                "ecosystem": "Toolchain",
                "reason": "Gradle wrapper distribution is a toolchain binary, not an OSV package",
            })
        else:
            # Gradle plugins without standard Maven coordinate
            excluded_or_unsupported.append({
                "name": name,
                "version": version,
                "ecosystem": "Gradle-Plugin",
                "reason": "Plugin ID without Maven coordinate; monitored via local static advisories",
            })

    return {
        "scanned_candidates": scanned_candidates,
        "excluded_or_unsupported": excluded_or_unsupported,
        "unresolved": unresolved,
    }


def check_offline_advisories(dependencies: list[dict[str, str]]) -> list[dict[str, Any]]:
    findings: list[dict[str, Any]] = []
    for dep in dependencies:
        name = dep.get("name", "")
        version = dep.get("version", "")
        if name in KNOWN_FIXED_ADVISORIES:
            rule = KNOWN_FIXED_ADVISORIES[name]
            min_ver = rule["min_version"]
            dep_parts = [int(p) for p in version.split(".") if p.isdigit()]
            min_parts = [int(p) for p in min_ver.split(".") if p.isdigit()]
            if dep_parts < min_parts:
                findings.append({
                    "package": name,
                    "version": version,
                    "ecosystem": dep.get("ecosystem", "Unknown"),
                    "id": rule["advisory"],
                    "summary": rule["description"],
                    "fixed_version": min_ver,
                    "source": "Offline Advisory Database",
                })
    return findings


def query_osv_batch_chunk(
    chunk: list[dict[str, str]],
    timeout: int = DEFAULT_TIMEOUT_SECONDS,
    max_retries: int = DEFAULT_MAX_RETRIES,
    backoff_factor: float = BACKOFF_FACTOR,
) -> list[dict[str, Any]]:
    osv_queries = [
        {
            "package": {"name": dep["name"], "ecosystem": dep["ecosystem"]},
            "version": dep["version"],
        }
        for dep in chunk
    ]
    req_data = json.dumps({"queries": osv_queries}).encode("utf-8")
    req = urllib.request.Request(
        OSV_BATCH_URL,
        data=req_data,
        headers={"Content-Type": "application/json", "User-Agent": "Todorbit-Dependency-Auditor/1.0"},
        method="POST",
    )

    last_error: Exception | None = None
    for attempt in range(max_retries + 1):
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                if resp.status != 200:
                    raise InvalidScanResponseError(f"OSV returned unexpected HTTP status {resp.status}")
                raw_body = resp.read().decode("utf-8")
                try:
                    data = json.loads(raw_body)
                except json.JSONDecodeError as jde:
                    raise InvalidScanResponseError(f"OSV returned malformed JSON: {jde}") from jde

                if not isinstance(data, dict) or "results" not in data:
                    raise InvalidScanResponseError("OSV response is missing 'results' array")
                results = data["results"]
                if not isinstance(results, list):
                    raise InvalidScanResponseError("OSV 'results' field is not a JSON list")
                if len(results) != len(chunk):
                    raise InvalidScanResponseError(
                        f"OSV results count ({len(results)}) does not match queries count ({len(chunk)})"
                    )

                chunk_findings: list[dict[str, Any]] = []
                for idx, res in enumerate(results):
                    if not isinstance(res, dict):
                        continue
                    vulns = res.get("vulns", [])
                    if vulns:
                        dep = chunk[idx]
                        for v in vulns:
                            chunk_findings.append({
                                "package": dep["name"],
                                "version": dep["version"],
                                "ecosystem": dep["ecosystem"],
                                "id": v.get("id", "UNKNOWN-ADVISORY"),
                                "summary": v.get("summary", "No summary provided by OSV"),
                                "source": "OSV API",
                            })
                return chunk_findings

        except urllib.error.HTTPError as he:
            # Client errors (4xx except 429) are fatal request errors; do not retry
            if 400 <= he.code < 500 and he.code != 429:
                err_msg = ""
                try:
                    err_msg = he.read().decode("utf-8")
                except Exception:
                    pass
                raise InvalidScanResponseError(f"OSV rejected batch query: HTTP {he.code} - {err_msg}") from he

            last_error = he
            if attempt < max_retries:
                time.sleep(backoff_factor * (2 ** attempt))
            else:
                raise ScanUnavailableError(
                    f"OSV batch query failed with HTTP {he.code} after {max_retries + 1} attempts"
                ) from he

        except (urllib.error.URLError, TimeoutError, OSError) as e:
            last_error = e
            if attempt < max_retries:
                time.sleep(backoff_factor * (2 ** attempt))
            else:
                raise ScanUnavailableError(
                    f"OSV batch query network failure after {max_retries + 1} attempts: {e}"
                ) from e

    raise ScanUnavailableError(f"OSV query failed after retries: {last_error}") from last_error


def query_osv_batch(
    dependencies: list[dict[str, str]],
    batch_size: int = DEFAULT_BATCH_SIZE,
    timeout: int = DEFAULT_TIMEOUT_SECONDS,
    max_retries: int = DEFAULT_MAX_RETRIES,
) -> list[dict[str, Any]]:
    if not dependencies:
        return []

    findings: list[dict[str, Any]] = []
    for i in range(0, len(dependencies), batch_size):
        chunk = dependencies[i : i + batch_size]
        chunk_findings = query_osv_batch_chunk(chunk, timeout=timeout, max_retries=max_retries)
        findings.extend(chunk_findings)
    return findings


def scan_dependencies(
    repo_root: Path,
    allow_network: bool = True,
    timeout: int = DEFAULT_TIMEOUT_SECONDS,
    max_retries: int = DEFAULT_MAX_RETRIES,
) -> dict[str, Any]:
    manifest_data = collect_manifest_dependencies(repo_root)
    scanned_candidates = manifest_data["scanned_candidates"]
    excluded_or_unsupported = manifest_data["excluded_or_unsupported"]
    unresolved = manifest_data["unresolved"]

    all_components = scanned_candidates + excluded_or_unsupported + unresolved
    offline_findings = check_offline_advisories(all_components)

    is_offline = not allow_network or os.environ.get("TODORBIT_OFFLINE_SCAN") == "1"

    if is_offline:
        status = ScanStatus.VULNERABILITIES_FOUND if offline_findings else ScanStatus.OFFLINE_CLEAN
        return {
            "status": status,
            "scan_mode": "offline-only",
            "counts": {
                "scanned_online": 0,
                "offline_checked": len([d for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES]),
                "excluded_or_unsupported": len(excluded_or_unsupported),
                "unresolved": len(unresolved),
                "findings": len(offline_findings),
            },
            "scanned_online": [],
            "offline_checked": [d["name"] for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES],
            "excluded_or_unsupported": excluded_or_unsupported,
            "unresolved": unresolved,
            "findings": offline_findings,
            "manifest_limitations": (
                "Manifest-only static advisory check. Does not query remote OSV database or inspect compiled native binaries."
            ),
        }

    # Online mode
    try:
        osv_findings = query_osv_batch(scanned_candidates, timeout=timeout, max_retries=max_retries)
        all_findings = offline_findings + osv_findings
        status = ScanStatus.VULNERABILITIES_FOUND if all_findings else ScanStatus.SUCCESS_CLEAN
        return {
            "status": status,
            "scan_mode": "online",
            "counts": {
                "scanned_online": len(scanned_candidates),
                "offline_checked": len([d for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES]),
                "excluded_or_unsupported": len(excluded_or_unsupported),
                "unresolved": len(unresolved),
                "findings": len(all_findings),
            },
            "scanned_online": scanned_candidates,
            "offline_checked": [d["name"] for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES],
            "excluded_or_unsupported": excluded_or_unsupported,
            "unresolved": unresolved,
            "findings": all_findings,
            "manifest_limitations": (
                "Manifest-only scan across Pub, NuGet, and Maven. Does not inspect compiled C/C++ libraries, Flutter engine binaries, or unlisted transitive sub-dependencies."
            ),
        }
    except ScanUnavailableError as sue:
        return {
            "status": ScanStatus.SCAN_UNAVAILABLE,
            "scan_mode": "online",
            "error": str(sue),
            "counts": {
                "scanned_online": 0,
                "offline_checked": len([d for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES]),
                "excluded_or_unsupported": len(excluded_or_unsupported),
                "unresolved": len(unresolved),
                "findings": len(offline_findings),
            },
            "scanned_online": [],
            "offline_checked": [d["name"] for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES],
            "excluded_or_unsupported": excluded_or_unsupported,
            "unresolved": unresolved,
            "findings": offline_findings,
            "manifest_limitations": "Manifest-only scan. Remote OSV service was unavailable; scan did not complete.",
        }
    except InvalidScanResponseError as isre:
        return {
            "status": ScanStatus.INVALID_RESPONSE,
            "scan_mode": "online",
            "error": str(isre),
            "counts": {
                "scanned_online": 0,
                "offline_checked": len([d for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES]),
                "excluded_or_unsupported": len(excluded_or_unsupported),
                "unresolved": len(unresolved),
                "findings": len(offline_findings),
            },
            "scanned_online": [],
            "offline_checked": [d["name"] for d in all_components if d.get("name") in KNOWN_FIXED_ADVISORIES],
            "excluded_or_unsupported": excluded_or_unsupported,
            "unresolved": unresolved,
            "findings": offline_findings,
            "manifest_limitations": "Manifest-only scan. OSV returned an invalid or incomplete response; scan did not complete.",
        }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", type=Path, default=ROOT, help="Path to repository root")
    parser.add_argument("--json", action="store_true", help="Output results in JSON format")
    parser.add_argument("--offline-only", action="store_true", help="Skip remote OSV queries and run local advisory checks only")
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT_SECONDS, help="Timeout in seconds per remote request")
    parser.add_argument("--max-retries", type=int, default=DEFAULT_MAX_RETRIES, help="Maximum retries for transient remote errors")
    args = parser.parse_args()

    repo_root = args.repo_root.resolve()
    report = scan_dependencies(
        repo_root,
        allow_network=not args.offline_only,
        timeout=args.timeout,
        max_retries=args.max_retries,
    )

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        status = report["status"]
        counts = report.get("counts", {})
        print(f"Dependency vulnerability scan status: {status.value}")
        print(
            f"Scanned {counts.get('scanned_online', 0)} packages online (Pub, NuGet, Maven); "
            f"{counts.get('offline_checked', 0)} checked via local advisories; "
            f"{counts.get('excluded_or_unsupported', 0)} excluded/unsupported; "
            f"{counts.get('unresolved', 0)} unresolved."
        )

        if report.get("error"):
            print(f"[SECURITY GATE ERROR] Scan failed to complete: {report['error']}", file=sys.stderr)
            return 2

        if report.get("findings"):
            print(f"[VULNERABILITY ALERT] Found {len(report['findings'])} advisory issue(s):", file=sys.stderr)
            for f in report["findings"]:
                print(
                    f" - {f.get('package')}@{f.get('version')} ({f.get('ecosystem')}): {f.get('id')} - {f.get('summary')} (source: {f.get('source')})",
                    file=sys.stderr,
                )
            return 1

        if status == ScanStatus.OFFLINE_CLEAN:
            print("[OFFLINE SCAN CLEAN] Local static advisories passed. Remote OSV was intentionally not queried.")
            return 0

        print("Online dependency vulnerability scan passed cleanly: 0 known vulnerabilities found across scanned packages.")
        return 0

    if report["status"] in (ScanStatus.SCAN_UNAVAILABLE, ScanStatus.INVALID_RESPONSE):
        return 2
    if report["status"] == ScanStatus.VULNERABILITIES_FOUND:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
