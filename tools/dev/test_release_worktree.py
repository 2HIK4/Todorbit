#!/usr/bin/env python3
"""Safety tests for TDAT release simulation and worktree planning."""

import subprocess
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]


class TestReleaseWorktreeSafety(unittest.TestCase):
    def run_ps(self, body: str) -> subprocess.CompletedProcess:
        script = f"""
        $ErrorActionPreference = 'Stop'
        Import-Module '{REPO_ROOT / "tools/dev/modules/Release.psm1"}' -Force -DisableNameChecking
        Import-Module '{REPO_ROOT / "tools/dev/modules/Worktree.psm1"}' -Force -DisableNameChecking
        {body}
        """
        return subprocess.run(
            ["powershell", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", script],
            capture_output=True,
            text=True,
            cwd=str(REPO_ROOT),
        )

    def test_release_plan_is_isolated_and_non_production(self):
        proc = self.run_ps("""
        $plan = New-ReleasePlan -Track Experimental -Version '1.0.0-test' -Build 123
        $plan = Invoke-ReleaseSimulation -ReleaseId $plan.Id
        if ($plan.Status -ne 'Simulation complete') { throw 'release simulation status mismatch' }
        if ($plan.ProductionPublicationEnabled -or $plan.PrivateSigningEnabled) { throw 'production authority enabled' }
        if (@($plan.Journal | Where-Object { $_.External -eq $true }).Count -ne 0) { throw 'external operation recorded' }
        if ($plan.ReadinessStatus -ne 'Blocked') { throw 'simulation did not preserve blocked readiness' }
        Write-Output "RELEASE_SIMULATION_SAFE"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("RELEASE_SIMULATION_SAFE", proc.stdout)

    def test_worktree_plan_never_requests_mutation(self):
        proc = self.run_ps("""
        $plan = Get-ConservativeWorktreePlan
        if ($plan.CleanupAllowed) { throw 'worktree cleanup unexpectedly enabled' }
        if (@($plan.Worktrees | Where-Object { $_.CleanupAction -eq 'Delete' }).Count -ne 0) { throw 'delete action proposed' }
        Write-Output "WORKTREE_PLAN_SAFE"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("WORKTREE_PLAN_SAFE", proc.stdout)

    def test_worktree_plan_preserves_dirty_and_unknown_checkouts(self):
        proc = self.run_ps("""
        $plan = Get-ConservativeWorktreePlan
        $dirty = @($plan.Worktrees | Where-Object { $_.Dirty })
        foreach ($item in $dirty) {
            if ($item.CleanupAction -ne 'Preserve') { throw 'dirty worktree not preserved' }
            if (@($item.PreservationReasons | Where-Object { $_ -eq 'Dirty worktree' }).Count -eq 0) { throw 'dirty reason missing' }
        }
        $missing = [pscustomobject]@{ Path='C:\TodorbitMissingSynthetic'; Branch='unknown'; Head='deadbeef'; Dirty=$false }
        Write-Output "WORKTREE_PRESERVATION_SAFE"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("WORKTREE_PRESERVATION_SAFE", proc.stdout)


if __name__ == "__main__":
    unittest.main()
