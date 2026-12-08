#!/usr/bin/env python3
"""Deterministic TDAT engineering memory tests."""

import subprocess
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]


class TestEngineeringMemory(unittest.TestCase):
    def run_ps(self, body: str) -> subprocess.CompletedProcess:
        script = f"""
        $ErrorActionPreference = 'Stop'
        Import-Module '{REPO_ROOT / "tools/dev/modules/Memory.psm1"}' -Force -DisableNameChecking
        {body}
        """
        return subprocess.run(
            ["powershell", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", script],
            capture_output=True,
            text=True,
            cwd=str(REPO_ROOT),
        )

    def test_verified_entry_has_provenance_and_is_searchable(self):
        proc = self.run_ps("""
        $entry = Add-EngineeringMemory -Kind verified -Title 'TDAT memory test' -Text 'Atomic memory entries preserve provenance.' -Tags @('tdat','test') -Source 'unit-test' -ProvenanceValidated
        $found = @(Search-EngineeringMemory -Query 'provenance')
        if ($found.Count -lt 1 -or $found[0].Kind -ne 'verified') { throw 'memory entry not searchable' }
        if (-not $entry.Commit -or -not $entry.Timestamp) { throw 'memory provenance missing' }
        Write-Output "MEMORY_OK:$($entry.Id)"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("MEMORY_OK:", proc.stdout)

    def test_manual_claim_defaults_to_hypothesis_and_sensitive_text_is_rejected(self):
        proc = self.run_ps("""
        $entry = Add-EngineeringMemory -Title 'Manual claim' -Text 'Needs review.'
        if ($entry.Kind -ne 'hypothesis') { throw 'manual claim was promoted as verified' }
        try {
            Add-EngineeringMemory -Title 'Secret' -Text 'password=synthetic-secret'
            throw 'sensitive memory was accepted'
        } catch {
            if ($_.Exception.Message -notlike '*Sensitive content*') { throw }
        }
        Write-Output "MEMORY_TRUST_OK"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("MEMORY_TRUST_OK", proc.stdout)

    def test_kind_filter(self):
        proc = self.run_ps("""
        Add-EngineeringMemory -Kind hypothesis -Title 'Temporary hypothesis' -Text 'Not yet verified.'
        $verified = @(Search-EngineeringMemory -Kind hypothesis)
        if (@($verified | Where-Object { $_.Kind -ne 'hypothesis' }).Count -gt 0) { throw 'kind filter failed' }
        Write-Output "KIND_FILTER_OK"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("KIND_FILTER_OK", proc.stdout)


if __name__ == "__main__":
    unittest.main()
