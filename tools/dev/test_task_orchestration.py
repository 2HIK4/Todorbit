"""Exercise TDAT task trust using the real launcher in disposable Git repositories."""
import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
PS = ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass"]


class TdatFixture(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="tdat-trust-")
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name)
        shutil.copytree(REPO_ROOT / "tools/dev", self.repo / "tools/dev",
                        ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        for name in ("dev.cmd", "dev.ps1"):
            shutil.copyfile(REPO_ROOT / name, self.repo / name)
        (self.repo / ".gitignore").write_text(".buildlog/\n__pycache__/\n", encoding="utf-8")
        self.git("init", "-q")
        self.git("add", ".")
        self.git("-c", "user.name=TDAT fixture", "-c", "user.email=fixture@example.invalid",
                 "-c", "core.hooksPath=NUL", "commit", "-qm", "Fixture baseline")

    def git(self, *args):
        return subprocess.run(["git.exe", *args], cwd=self.repo, capture_output=True,
                              text=True, check=True, timeout=25).stdout.strip()

    def run_ps(self, body):
        result = subprocess.run([*PS, "-Command", "$ErrorActionPreference='Stop'; " + body],
                                cwd=self.repo, capture_output=True, text=True, timeout=90)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result.stdout

    def dev(self, *args, code=0):
        result = subprocess.run(["cmd.exe", "/d", "/c", "dev.cmd", *args, "-Json"],
                                cwd=self.repo, capture_output=True, text=True, timeout=110)
        self.assertEqual(result.returncode, code, result.stdout + result.stderr)
        return json.loads(result.stdout)

    def start(self):
        return self.dev("task", "start", "Synthetic task")


class TestTaskOrchestration(TdatFixture):
    def test_real_receipt_allows_completion_and_rejects_same_status_content_change(self):
        task = self.start()
        source = self.repo / "tools/test_tdat_synthetic.py"
        source.write_text("import unittest\nclass T(unittest.TestCase):\n def test_true(self): self.assertTrue(True)\n", encoding="utf-8")
        before = self.git("status", "--porcelain")
        verified = self.dev("task", "verify", task["Id"])
        self.assertEqual(verified["VerificationStatus"], "Passed")
        receipt = self.repo / ".buildlog/tdat/receipts" / (verified["CurrentReceipt"]["ReceiptId"] + ".json")
        detail = json.loads(receipt.read_text(encoding="utf-8"))
        self.assertEqual(detail["Verifier"]["ExecutedChecks"], ["tools/test_tdat_synthetic.py"])
        source.write_text(source.read_text() + "# changed\n", encoding="utf-8")
        self.assertEqual(self.git("status", "--porcelain"), before)
        stale = self.dev("task", "finish", task["Id"], code=1)
        self.assertIn("stale", stale["Message"])
        updated = self.dev("task", "verify", task["Id"])
        current = receipt.with_name(updated["CurrentReceipt"]["ReceiptId"] + ".json")
        backup = current.with_suffix(".fixture")
        current.rename(backup)
        self.dev("task", "finish", task["Id"], code=1)
        backup.rename(current)
        self.assertEqual(self.dev("task", "finish", task["Id"])["Status"], "Finished")

    def test_zero_check_and_failed_verifier_never_enable_finish(self):
        task = self.start()
        blocked = self.dev("task", "verify", task["Id"], code=3)
        self.assertEqual(blocked["VerificationStatus"], "Blocked")
        self.assertEqual(blocked["CompletedVerification"], [])
        self.dev("task", "zero-policy", task["Id"], "-Feature", "Accepted", code=1)
        self.dev("task", "finish", task["Id"], code=1)
        (self.repo / "tools/test_tdat_synthetic.py").write_text(
            "import unittest\nclass T(unittest.TestCase):\n def test_bad(self): self.fail('fixture')\n", encoding="utf-8")
        failed = self.dev("task", "verify", task["Id"], code=1)
        self.assertEqual(failed["VerificationStatus"], "Failed")
        self.assertEqual(failed["CompletedVerification"], [])
        self.assertIn("Verifier failed with exit", failed["OutstandingFailures"][0]["Reason"])
        self.dev("task", "finish", task["Id"], code=1)

    def test_selected_skipped_python_suite_cannot_become_receipt(self):
        task = self.start()
        (self.repo / "tools/test_tdat_empty.py").write_text(
            "import unittest\n@unittest.skip('fixture')\n"
            "class T(unittest.TestCase):\n def test_no_execution(self): pass\n", encoding="utf-8")
        failed = self.dev("task", "verify", task["Id"], code=1)
        self.assertIn("no executed Python tests", failed["OutstandingFailures"][0]["Reason"])
        self.dev("task", "finish", task["Id"], code=1)

    def test_public_assertion_interfaces_are_removed(self):
        task = self.start()
        output = self.run_ps("""
Import-Module ./tools/dev/modules/Orchestration.psm1 -DisableNameChecking
foreach ($name in 'Add-DevelopmentTaskVerification','Set-TaskZeroCheckPolicy','Set-ExecutionStepStatus') {
    if (Get-Command $name -ErrorAction SilentlyContinue) { throw "Assertion command exposed: $name" }
}
""")
        self.assertEqual(output.strip(), "")
        self.dev("task", "finish", task["Id"], code=1)

    def test_live_owner_and_revision_conflicts_and_checkpoint_retry(self):
        self.run_ps("""
Import-Module ./tools/dev/modules/Orchestration.psm1 -DisableNameChecking
$t=New-DevelopmentTask -Objective 'Owner and interrupted pointer'
$result = & ./dev.cmd task pause $t.Id -Json | ConvertFrom-Json
if ($LASTEXITCODE -eq 0 -or $result.Message -notmatch 'live process') { throw 'Live owner was ignored' }
$pointer = Join-Path (Get-OrchestrationRoot) 'tasks/latest.json'
$handle = [IO.File]::Open($pointer,'Open','Read','Read')
try {
    $null=Save-DevelopmentTaskCheckpoint -TaskId $t.Id -Note checkpoint -ExpectedRevision 1
    $null=Save-DevelopmentTaskCheckpoint -TaskId $t.Id -Note checkpoint -ExpectedRevision 1
} finally { $handle.Dispose() }
try {
    Save-DevelopmentTaskCheckpoint -TaskId $t.Id -Note different -ExpectedRevision 1
    throw 'Stale revision accepted'
} catch { if ($_.Exception.Message -notmatch 'revision conflict') { throw } }
if ((Get-DevelopmentTask $t.Id).Checkpoints.Count -ne 1 -or (Get-DevelopmentTask).Checkpoints.Count -ne 1) {
    throw 'Checkpoint retry duplicated or split state'
}
""")

    def test_execution_outcome_comes_from_process_and_retry_is_new_attempt(self):
        self.run_ps("""
Import-Module ./tools/dev/modules/Orchestration.psm1 -DisableNameChecking
$p=New-ExecutionPlan -Objective 'Real execution' -Steps @('first','second') -MaxAttempts 2
$p=Set-ExecutionStepDependencies -ExecutionId $p.Id -StepId step-2 -Dependencies step-1 -ExpectedRevision $p.Revision
$exe=Join-Path $PSHOME 'powershell.exe'
$cmd=@('-NoProfile','-NonInteractive','-Command','if (Test-Path .buildlog/confirmed) { exit 0 }; exit 17')
$p=Invoke-ExecutionStep -ExecutionId $p.Id -StepId step-1 -ExpectedRevision $p.Revision -FilePath $exe -Arguments $cmd
if ($p.Status -ne 'Failed' -or $p.Steps[0].Result.ExitCode -ne 17) { throw 'Failed child became successful' }
Set-Content -LiteralPath .buildlog/confirmed -Value observed
try {
    Invoke-ExecutionStep -ExecutionId $p.Id -StepId step-2 -ExpectedRevision $p.Revision -FilePath $exe -Arguments $cmd
    throw 'Failed prerequisite was ignored'
} catch { if ($_.Exception.Message -notmatch 'prerequisite') { throw } }
$p=Invoke-ExecutionStep -ExecutionId $p.Id -StepId step-1 -ExpectedRevision $p.Revision -FilePath $exe -Arguments $cmd
if ($p.Steps[0].Result.Attempt -ne 2 -or $p.Status -eq 'Passed') { throw 'Retry or rollup was incorrect' }
$p=Invoke-ExecutionStep -ExecutionId $p.Id -StepId step-2 -ExpectedRevision $p.Revision -FilePath $exe -Arguments $cmd
if ($p.Status -ne 'Passed') { throw 'Successful child did not finish plan' }
""")
