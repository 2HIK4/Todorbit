"""Release and preservation planning tests using disposable Git worktrees."""
import json

from tools.dev.test_task_orchestration import TdatFixture


class TestReleaseWorktreeSafety(TdatFixture):
    def test_release_simulation_stays_blocked_for_every_policy_gate(self):
        release = self.dev("release", "plan", "Stable")
        simulated = self.dev("release", "simulate", release["Id"])
        self.assertEqual(simulated["ReadinessStatus"], "Blocked")
        self.assertEqual([g["Gate"] for g in simulated["GateResults"]], release["MandatoryGates"])
        self.assertTrue(all(g["Status"] == "Blocked" for g in simulated["GateResults"]))
        self.assertFalse(any(r["External"] for r in simulated["Journal"]))
        self.assertFalse(simulated["ProductionPublicationEnabled"])
        self.assertFalse(simulated["PrivateSigningEnabled"])

    def test_incomplete_release_policy_blocks_preflight(self):
        release = self.dev("release", "plan", "Stable")
        path = self.repo / "tools/dev/release_policy.json"
        policy = json.loads(path.read_text())
        for gates in ([], policy["MandatoryGates"][:-1]):
            with self.subTest(gates=gates):
                path.write_text(json.dumps({**policy, "MandatoryGates": gates}), encoding="utf-8")
                self.dev("release", "simulate", release["Id"], code=1)
        path.unlink()
        self.dev("release", "doctor", code=1)

    def test_plan_recognizes_cross_worktree_resource_and_git_locks(self):
        self.git("worktree", "add", "--detach", ".buildlog/linked", "HEAD")
        self.git("worktree", "lock", ".buildlog/linked")
        self.run_ps("""
Import-Module ./.buildlog/linked/tools/dev/modules/Session.psm1 -DisableNameChecking
$resource = Acquire-ResourceLock -ResourceName tdat-fixture
if (-not $resource.Acquired) { throw 'Fixture could not hold the resource lock' }
try {
    Import-Module ./tools/dev/modules/Worktree.psm1 -DisableNameChecking
    $plan=Get-ConservativeWorktreePlan
    $linked=$plan.Worktrees | Where-Object Branch -eq '(detached)'
    if ($plan.CleanupAllowed -or -not $linked.Active -or -not $linked.Locked -or -not $linked.Unmerged -or
        $linked.CleanupAction -ne 'Preserve' -or 'Git administrative lock' -notin $linked.PreservationReasons) {
        throw ($plan | ConvertTo-Json -Depth 8)
    }
} finally { Release-ResourceLock -ResourceName tdat-fixture | Out-Null }
""")
