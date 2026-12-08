#!/usr/bin/env python3
"""Persistent TDAT execution and development task lifecycle tests."""

import json
import subprocess
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]


class TestTaskOrchestration(unittest.TestCase):
    def run_ps(self, script_body: str) -> subprocess.CompletedProcess:
        script = f"""
        $ErrorActionPreference = 'Stop'
        Import-Module '{REPO_ROOT / "tools/dev/modules/Orchestration.psm1"}' -Force -DisableNameChecking
        {script_body}
        """
        return subprocess.run(
            [
                "powershell",
                "-NoProfile",
                "-NonInteractive",
                "-ExecutionPolicy",
                "Bypass",
                "-Command",
                script,
            ],
            capture_output=True,
            text=True,
            cwd=str(REPO_ROOT),
        )

    def test_execution_plan_persists_and_updates_steps(self):
        proc = self.run_ps("""
        $plan = New-ExecutionPlan -Objective 'Test plan' -Steps @('prepare','verify')
        $plan = Set-ExecutionStepStatus -ExecutionId $plan.Id -StepId 'step-1' -Status Running
        $plan = Set-ExecutionStepStatus -ExecutionId $plan.Id -StepId 'step-1' -Status Passed -Result 'ok'
        $loaded = Get-ExecutionPlan -ExecutionId $plan.Id
        if ($loaded.Steps[0].Status -ne 'Passed' -or $loaded.Steps[0].Attempts -ne 1) { throw 'step state mismatch' }
        Write-Output "PLAN_OK:$($loaded.Id)"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("PLAN_OK:", proc.stdout)

    def test_task_lifecycle_pause_resume_checkpoint_and_finish(self):
        proc = self.run_ps("""
        $task = New-DevelopmentTask -Objective 'Test lifecycle' -AcceptanceCriteria @('verified')
        $task = Set-DevelopmentTaskStatus -TaskId $task.Id -Status Running -Note 'started'
        $task = Save-DevelopmentTaskCheckpoint -TaskId $task.Id -Note 'progress'
        $task = Set-DevelopmentTaskStatus -TaskId $task.Id -Status Paused -Note 'paused'
        $task = Set-DevelopmentTaskStatus -TaskId $task.Id -Status Running -Note 'resumed'
        $loaded = Get-DevelopmentTask -TaskId $task.Id
        if ($loaded.Status -ne 'Running' -or $loaded.Checkpoints.Count -lt 1) { throw 'task lifecycle mismatch' }
        $task.CompletedVerification = @([pscustomobject]@{ Timestamp=(Get-Date -Format 'o'); Scope='unit'; Result='PASS' })
        $path = Join-Path (Get-OrchestrationRoot) "tasks/$($task.Id).json"
        Write-AtomicJson -Path $path -Value $task
        $task = Complete-DevelopmentTask -TaskId $task.Id -Note 'done'
        if ($task.Status -ne 'Finished') { throw 'task not finished' }
        Write-Output "TASK_OK:$($task.Id)"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("TASK_OK:", proc.stdout)

    def test_corrupted_task_is_rejected(self):
        proc = self.run_ps("""
        $task = New-DevelopmentTask -Objective 'Corruption test'
        $path = Join-Path (Get-OrchestrationRoot) "tasks/$($task.Id).json"
        Set-Content -LiteralPath $path -Value 'not-json' -Encoding utf8
        $loaded = Get-DevelopmentTask -TaskId $task.Id
        if (-not $loaded.Corrupted) { throw 'corruption was not detected' }
        Write-Output "CORRUPTION_REJECTED"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("CORRUPTION_REJECTED", proc.stdout)

    def test_dependency_and_retry_limit_are_enforced(self):
        proc = self.run_ps("""
        $plan = New-ExecutionPlan -Objective 'Dependency test' -Steps @('first','second') -MaxAttempts 1
        $plan = Set-ExecutionStepDependencies -ExecutionId $plan.Id -StepId 'step-2' -Dependencies @('step-1')
        try {
            Set-ExecutionStepStatus -ExecutionId $plan.Id -StepId 'step-2' -Status Running
            throw 'blocked dependency was accepted'
        } catch {
            if ($_.Exception.Message -notlike '*blocked by dependency*') { throw }
        }
        Set-ExecutionStepStatus -ExecutionId $plan.Id -StepId 'step-1' -Status Running | Out-Null
        Set-ExecutionStepStatus -ExecutionId $plan.Id -StepId 'step-1' -Status Passed | Out-Null
        Set-ExecutionStepStatus -ExecutionId $plan.Id -StepId 'step-2' -Status Running | Out-Null
        try {
            Set-ExecutionStepStatus -ExecutionId $plan.Id -StepId 'step-2' -Status Running
            throw 'retry limit was not enforced'
        } catch {
            if ($_.Exception.Message -notlike '*retry limit*') { throw }
        }
        Write-Output "DEPENDENCY_RETRY_OK"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("DEPENDENCY_RETRY_OK", proc.stdout)

    def test_invalid_status_is_rejected(self):
        proc = self.run_ps("""
        $task = New-DevelopmentTask -Objective 'Invalid status test'
        try {
            Set-DevelopmentTaskStatus -TaskId $task.Id -Status 'Success!'
            throw 'invalid status was accepted'
        } catch {
            if ($_.Exception.Message -notlike '*Invalid task status*') { throw }
        }
        Write-Output "INVALID_STATUS_REJECTED"
        """)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("INVALID_STATUS_REJECTED", proc.stdout)


if __name__ == "__main__":
    unittest.main()
