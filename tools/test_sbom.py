#!/usr/bin/env python3
"""Tests for SPDX 2.3 SBOM generation."""

from __future__ import annotations

import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / "tools" / "generate-sbom.py"
SPEC = importlib.util.spec_from_file_location("generate_sbom", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
sbom_mod = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = sbom_mod
SPEC.loader.exec_module(sbom_mod)


class SbomGeneratorTests(unittest.TestCase):
    def test_generates_valid_spdx_23_for_current_repository(self):
        with tempfile.TemporaryDirectory() as folder:
            out_file = Path(folder) / "todorbit.spdx.json"
            exit_code = sbom_mod.main([
                "--repo-root", str(ROOT),
                "--output", str(out_file),
                "--created", "2026-11-28T00:00:00Z",
            ])
            self.assertEqual(exit_code, 0)
            payload = json.loads(out_file.read_text(encoding="utf-8"))

        self.assertEqual(payload["spdxVersion"], "SPDX-2.3")
        self.assertEqual(payload["dataLicense"], "CC0-1.0")
        self.assertEqual(payload["SPDXID"], "SPDXRef-DOCUMENT")
        self.assertTrue(payload["name"].startswith("Todorbit-"))

        packages_by_name = {pkg["name"]: pkg for pkg in payload["packages"]}
        self.assertIn("Todorbit", packages_by_name)
        self.assertIn("Microsoft.Data.Sqlite", packages_by_name)
        self.assertIn("SQLitePCLRaw.bundle_e_sqlite3", packages_by_name)
        self.assertIn("sqlite3", packages_by_name)
        self.assertIn("gradle-wrapper", packages_by_name)

        serialized = json.dumps(payload)
        self.assertNotIn("C:\\Users", serialized)
        self.assertNotIn("C:/Users", serialized)

        spdx_ids = [pkg["SPDXID"] for pkg in payload["packages"]]
        self.assertEqual(len(spdx_ids), len(set(spdx_ids)))

    def test_sbom_output_is_deterministic_with_fixed_timestamp(self):
        first = sbom_mod.build_sbom(ROOT, created="2026-11-28T00:00:00Z")
        second = sbom_mod.build_sbom(ROOT, created="2026-11-28T00:00:00Z")
        self.assertEqual(first, second)

    def test_sbom_default_created_is_utc_z(self):
        payload = sbom_mod.build_sbom(ROOT)
        self.assertRegex(payload["creationInfo"]["created"], r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")


if __name__ == "__main__":
    unittest.main()
