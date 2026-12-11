"""Release evidence, state integrity and preservation tests using disposable Git worktrees."""
import hashlib
import json

from tools.dev.test_task_orchestration import TdatFixture


class TestReleaseWorktreeSafety(TdatFixture):
    def _write_governance(self, source=None, dirty=False, mode="Governance", status="passed", steps=None):
        self._receipt_seq = getattr(self, "_receipt_seq", 0) + 1
        receipt_id = f"20261211-120000-{self._receipt_seq:04d}"
        folder = self.repo / ".buildlog/verify" / receipt_id
        folder.mkdir(parents=True, exist_ok=True)
        payload = {
            "schemaVersion": 1,
            "source": source or self.git("rev-parse", "HEAD"),
            "dirty": dirty,
            "mode": mode,
            "feature": "",
            "platform": "None",
            "plannedStepCount": 1 if steps is None else len(steps),
            "status": status,
            "startedAt": "2026-12-11T12:00:00Z",
            "finishedAt": "2026-12-11T12:00:01Z",
            "powerShell": "5.1",
            "os": "fixture",
            "skipped": 0,
            "steps": steps if steps is not None else [{
                "tool": "python", "arguments": ["fixture"], "status": "PASS",
                "exitCode": 0, "seconds": 0.1, "attempts": 1, "log": "fixture"
            }],
            "reused": [],
        }
        (folder / "result.json").write_text(json.dumps(payload), encoding="utf-8")
        return folder / "result.json"

    def _make_changed_receipt(self):
        self._candidate_seq = getattr(self, "_candidate_seq", 0) + 1
        task = self.dev("task", "start", "Release candidate")
        source = self.repo / "tools/test_tdat_release_synthetic.py"
        source.write_text(
            "import unittest\nclass T(unittest.TestCase):\n def test_true(self): self.assertTrue(True)\n"
            f"# candidate {self._candidate_seq}\n",
            encoding="utf-8",
        )
        self.git("add", "tools/test_tdat_release_synthetic.py")
        self.git("-c", "user.name=TDAT fixture", "-c", "user.email=fixture@example.invalid",
                 "-c", "core.hooksPath=NUL", "commit", "-qm", "Candidate change")
        verified = self.dev("task", "verify", task["Id"])
        self.assertEqual(verified["VerificationStatus"], "Passed")
        return verified

    def _snapshot(self, *roots):
        snapshot = {}
        for root in roots:
            if not root.exists():
                continue
            for path in sorted(root.rglob("*")):
                if path.is_file():
                    snapshot[str(path.relative_to(self.repo))] = hashlib.sha256(path.read_bytes()).hexdigest()
        return snapshot

    def _gates(self, release):
        return {gate["Gate"]: gate for gate in release["GateResults"]}

    def test_valid_authoritative_evidence_satisfies_only_its_gates(self):
        self._make_changed_receipt()
        self._write_governance()
        release = self.dev("release", "plan", "Experimental")
        result = self.dev("release", "preflight", release["Id"])
        gates = self._gates(result)
        self.assertEqual(gates["Governance"]["Status"], "Passed")
        self.assertEqual(gates["Changed verification"]["Status"], "Passed")
        self.assertEqual(result["VerifiedGateCount"], 2)
        self.assertEqual(result["ReadinessStatus"], "Blocked")
        for name in ("Package configuration", "Signing prerequisites", "Owner approval", "Stable-promotion compatibility"):
            self.assertEqual(gates[name]["Status"], "Blocked")
        self.assertTrue(all(gate["ReceiptId"] for gate in result["GateResults"] if gate["Status"] == "Passed"))

    def test_missing_malformed_stale_forged_and_mismatched_receipts_are_rejected(self):
        release = self.dev("release", "plan", "Experimental")
        blocked = self.dev("release", "preflight", release["Id"])
        self.assertTrue(all(gate["Status"] == "Blocked" for gate in blocked["GateResults"]))

        malformed = self.repo / ".buildlog/verify/20261211-120001-0001/result.json"
        malformed.parent.mkdir(parents=True)
        malformed.write_text("{not-json", encoding="utf-8")
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")

        forged = self._write_governance(source="0" * 40)
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")

        wrong_mode = self._write_governance(mode="Feature")
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")

        dirty = self._write_governance(dirty=True)
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")

        empty_steps = self._write_governance(steps=[])
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")

        failed = self._write_governance(status="failed")
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")

        blocked = self._write_governance(status="blocked")
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")

        self.git("commit", "--allow-empty", "-qm", "Advance source")
        stale = self._write_governance(source=self.git("rev-parse", "HEAD~1"))
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Governance"]["Status"], "Blocked")
        self.assertTrue(forged.exists() and wrong_mode.exists() and dirty.exists() and empty_steps.exists() and
                        failed.exists() and blocked.exists() and stale.exists())

    def test_changed_receipt_rejects_caller_claims_and_source_changes(self):
        verified = self._make_changed_receipt()
        receipt = self.repo / ".buildlog/tdat/receipts" / (verified["CurrentReceipt"]["ReceiptId"] + ".json")
        detail = json.loads(receipt.read_text(encoding="utf-8"))
        detail["Verifier"]["ExecutedChecks"] = []
        receipt.write_text(json.dumps(detail), encoding="utf-8")
        release = self.dev("release", "plan", "Experimental")
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Changed verification"]["Status"], "Blocked")

        self._make_changed_receipt()
        self._write_governance()
        passed = self._gates(self.dev("release", "preflight", release["Id"]))
        self.assertEqual(passed["Changed verification"]["Status"], "Passed")
        source = self.repo / "tools/test_tdat_release_synthetic.py"
        source.write_text(source.read_text(encoding="utf-8") + "# changed\n", encoding="utf-8")
        stale = self._gates(self.dev("release", "preflight", release["Id"]))
        self.assertEqual(stale["Changed verification"]["Status"], "Blocked")
        self.assertIn("stale", stale["Changed verification"]["Detail"])
        self.git("checkout", "--", "tools/test_tdat_release_synthetic.py")
        restored = self._gates(self.dev("release", "preflight", release["Id"]))
        self.assertEqual(restored["Changed verification"]["Status"], "Passed")

        impact = self.repo / "tools/dev/modules/Impact.psm1"
        impact.write_text(impact.read_text(encoding="utf-8") + "# configuration change\n", encoding="utf-8")
        config_changed = self._gates(self.dev("release", "preflight", release["Id"]))
        self.assertEqual(config_changed["Changed verification"]["Status"], "Blocked")
        self.assertIn("stale", config_changed["Changed verification"]["Detail"])
        self.git("checkout", "--", "tools/dev/modules/Impact.psm1")
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Changed verification"]["Status"], "Passed")

        self.run_ps("""
Import-Module ./tools/dev/modules/Release.psm1 -DisableNameChecking
foreach ($name in 'Outcome','CallerOutcome','ReceiptPath','Success') {
    if ((Get-Command Invoke-ReleasePreflight).Parameters.ContainsKey($name)) { throw "Caller trust parameter exposed: $name" }
}
""")

    def test_failed_attempts_are_preserved_and_revisions_conflict(self):
        release = self.dev("release", "plan", "Experimental")
        first = self.dev("release", "preflight", release["Id"])
        self.assertEqual(first["LastAttempt"], 1)
        governance_history = [a for a in first["Attempts"] if a["Gate"] == "Governance"]
        self.assertEqual(governance_history[0]["Status"], "Blocked")

        self._make_changed_receipt()
        self._write_governance()
        second = self.dev("release", "preflight", release["Id"])
        self.assertEqual(second["LastAttempt"], 2)
        governance_history = [a for a in second["Attempts"] if a["Gate"] == "Governance"]
        self.assertEqual([a["Status"] for a in governance_history], ["Blocked", "Passed"])
        self.assertEqual(governance_history[0]["Reason"], first["GateResults"][0]["Reason"])

        self.run_ps(f"""
Import-Module ./tools/dev/modules/Release.psm1 -DisableNameChecking
$plan=Get-ReleasePlan -ReleaseId '{release['Id']}'
try {{
    Invoke-ReleasePreflight -ReleaseId '{release['Id']}' -ExpectedRevision 1
    throw 'Stale release revision was accepted'
}} catch {{
    if ($_.Exception.Message -notmatch 'revision conflict') {{ throw }}
}}
if ((Get-ReleasePlan -ReleaseId '{release['Id']}').Revision -ne $plan.Revision) {{ throw 'Conflict mutated release state' }}
""")

    def test_interrupted_and_incompatible_state_never_overwrites_valid_state(self):
        release = self.dev("release", "plan", "Experimental")
        path = self.repo / ".buildlog/tdat/releases" / (release["Id"] + ".json")
        valid = path.read_text(encoding="utf-8")
        temp = path.with_suffix(".json.tmp.interrupted")
        temp.write_text("{interrupted", encoding="utf-8")
        self.assertEqual(self.dev("release", "status", release["Id"])["Revision"], 1)
        self.assertEqual(path.read_text(encoding="utf-8"), valid)

        path.write_text("{malformed", encoding="utf-8")
        malformed = self.dev("release", "status", release["Id"], code=1)
        self.assertIn("malformed", malformed["Message"].lower())
        self.assertEqual(path.read_text(encoding="utf-8"), "{malformed")

        plan = json.loads(valid)
        plan["SchemaVersion"] = 1
        path.write_text(json.dumps(plan), encoding="utf-8")
        incompatible = self.dev("release", "status", release["Id"], code=1)
        self.assertIn("unsupported schema", incompatible["Message"].lower())

    def test_status_and_doctor_are_read_only(self):
        self.dev("release", "doctor")
        self.dev("release", "status", code=1)
        self.assertFalse((self.repo / ".buildlog/tdat/releases").exists())
        self.assertFalse((self.repo / ".buildlog/tdat/state-locks").exists())

        release = self.dev("release", "plan", "Experimental")
        before = self._snapshot(self.repo / ".buildlog/tdat/releases", self.repo / ".buildlog/tdat/state-locks")
        self.dev("release", "status", release["Id"])
        self.dev("release", "status")
        self.dev("release", "doctor")
        after = self._snapshot(self.repo / ".buildlog/tdat/releases", self.repo / ".buildlog/tdat/state-locks")
        self.assertEqual(before, after)

    def test_simulation_cannot_create_evidence_or_authorize_publication(self):
        self._make_changed_receipt()
        self._write_governance()
        release = self.dev("release", "plan", "Stable")
        before = self._snapshot(self.repo / ".buildlog/verify", self.repo / ".buildlog/tdat/receipts")
        simulated = self.dev("release", "simulate", release["Id"])
        after = self._snapshot(self.repo / ".buildlog/verify", self.repo / ".buildlog/tdat/receipts")
        self.assertEqual(before, after)
        self.assertEqual(simulated["Status"], "Simulation complete")
        self.assertEqual(simulated["ReadinessStatus"], "Blocked")
        self.assertFalse(simulated["ProductionPublicationEnabled"])
        self.assertFalse(simulated["PrivateSigningEnabled"])
        self.assertFalse(simulated["StablePromotionEnabled"])
        self.assertFalse(any(event["External"] for event in simulated["Journal"]))
        self.assertEqual(self._gates(simulated)["Governance"]["Status"], "Passed")

    def test_release_simulation_stays_blocked_for_every_unimplemented_policy_gate(self):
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
