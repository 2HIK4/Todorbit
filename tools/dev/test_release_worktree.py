"""Release evidence, state integrity and preservation tests using disposable Git worktrees."""
import hashlib
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

from tools.dev.test_task_orchestration import TdatFixture
from tools.dev import release_authorization as approval
from tools.dev import release_promotion as promotion


@unittest.skipUnless(shutil.which("ssh-keygen"), "Requires OpenSSH for the signature rehearsal")
class TestProtectedReleaseApproval(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="tdat-approval-fixture-")
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.fixture_key = self.root / "synthetic"
        self.ssh = shutil.which("ssh-keygen")
        subprocess.run([self.ssh, "-q", "-t", "ed25519", "-N", "", "-f", str(self.fixture_key)],
                       check=True, capture_output=True, timeout=15)
        self.public = " ".join(self.fixture_key.with_suffix(".pub").read_text().split()[:2])
        result = subprocess.run([self.ssh, "-lf", str(self.fixture_key.with_suffix(".pub")), "-E", "sha256"],
                                check=True, capture_output=True, text=True, timeout=15)
        self.fingerprint = result.stdout.split()[1]
        self.ledger = self.root / "approved.db"
        approval.init_ledger(self.ledger, self.public, self.fingerprint)
        self.snapshot = {"source": "a" * 40, "stable": "b" * 64, "windows": "c" * 64, "android": "d" * 64}
        receipts = {name: "e" * 64 for name in approval.COMPATIBILITY_CHECKS}
        self.statement = approval.canonical(approval.compatibility_statement(self.snapshot, receipts))
        self.evidence = (self.statement, self.sign(self.statement, approval.COMPATIBILITY_NAMESPACE))
        self.context = {**self.snapshot, "operation": "StablePromotion", "payload": "f" * 64,
                        "signing": "1" * 64, "verification": "2" * 64,
                        "compatibility": hashlib.sha256(self.statement).hexdigest()}

    def sign(self, raw, namespace):
        return subprocess.run([self.ssh, "-Y", "sign", "-f", str(self.fixture_key), "-n", namespace],
                              input=raw, capture_output=True, check=True, timeout=15).stdout

    def issue(self):
        return approval.issue(self.ledger, self.context, self.evidence, self.public, self.fingerprint, now=10)

    def reserve(self, raw, signature, context=None, now=11):
        return approval.reserve(self.ledger, context or self.context, self.evidence, raw, signature,
                                self.public, self.fingerprint, now=now)

    def test_only_one_concurrent_reservation_and_no_reissue_replay(self):
        raw = self.issue()
        signature = self.sign(raw, approval.APPROVAL_NAMESPACE)

        def attempt():
            try:
                return self.reserve(raw, signature)["status"]
            except approval.Rejected:
                return "blocked"

        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(lambda _: attempt(), range(2)))
        self.assertCountEqual(results, ["reserved", "blocked"])
        fresh = self.issue()
        with self.assertRaisesRegex(approval.Rejected, "operation and source"):
            self.reserve(fresh, self.sign(fresh, approval.APPROVAL_NAMESPACE))
        with self.assertRaises(FileExistsError):
            approval.init_ledger(self.ledger, self.public, self.fingerprint)

    def test_wrong_namespace_changed_inputs_expiry_and_invalidation(self):
        raw = self.issue()
        with self.assertRaisesRegex(approval.Rejected, "Signature did not verify"):
            self.reserve(raw, self.sign(raw, approval.COMPATIBILITY_NAMESPACE))
        signature = self.sign(raw, approval.APPROVAL_NAMESPACE)
        with self.assertRaisesRegex(approval.Rejected, "validity period"):
            self.reserve(raw, signature, now=10 + approval.APPROVAL_SECONDS)
        with self.assertRaisesRegex(approval.Rejected, "inputs changed"):
            self.reserve(raw, signature, {**self.context, "stable": "4" * 64})
        with self.assertRaisesRegex(approval.Rejected, "invalidated"):
            self.reserve(raw, signature)
        raw = self.issue()
        approval.invalidate(self.ledger, json.loads(raw)["nonce"], self.public, self.fingerprint)
        with self.assertRaisesRegex(approval.Rejected, "invalidated"):
            self.reserve(raw, self.sign(raw, approval.APPROVAL_NAMESPACE))

    def test_compatibility_requires_current_artifacts_and_separate_signed_statement(self):
        with self.assertRaisesRegex(approval.Rejected, "does not match"):
            approval.verify_compatibility({**self.snapshot, "windows": "3" * 64}, *self.evidence, self.public)
        with self.assertRaisesRegex(approval.Rejected, "Signature did not verify"):
            approval.verify_compatibility(self.snapshot, self.statement,
                                          self.sign(self.statement, approval.APPROVAL_NAMESPACE), self.public)
        with self.assertRaisesRegex(approval.Rejected, "differs from the operation evidence"):
            approval.issue(self.ledger, {**self.context, "compatibility": "3" * 64},
                           self.evidence, self.public, self.fingerprint)
        with self.assertRaisesRegex(approval.Rejected, "fingerprint does not match"):
            approval.init_ledger(self.root / "untrusted.db", self.public, "SHA256:not-enrolled")

    def test_rehearsal_binds_signing_verification_compatibility_and_operation(self):
        stable_head = "7" * 40
        request = {"Operation": "StablePromotion", "RequestFingerprint": "8" * 64,
                   "StableBaseline": {"Commit": stable_head, "Fingerprint": self.snapshot["stable"]},
                   "StableCompatibilitySnapshot": self.snapshot, "SourceCommit": self.snapshot["source"],
                   "WindowsInventory": self.snapshot["windows"], "AndroidInventory": self.snapshot["android"]}
        checks = [{"Artifact": name, "Kind": kind, "Status": "PASS", "Sha256": "9" * 64, "Log": "run 1"}
                  for name in ("setup.exe", "portable.zip", "universal.apk", "arm64.apk", "x64.apk")
                  for kind in (("Provenance", "ApkSignature") if name.endswith(".apk") else ("Provenance",))]
        signing = {"Status": "Passed", "ProductionAuthorized": False, "SourceCommit": self.snapshot["source"],
                   "StableBaselineFingerprint": self.snapshot["stable"], "WindowsInventory": self.snapshot["windows"],
                   "AndroidInventory": self.snapshot["android"], "AndroidSignerSha256": "5" * 64, "Checks": checks}
        preflight = {"SourceCommit": self.snapshot["source"], "GateResults": [
            {"Gate": gate, "Status": "Passed", "ReceiptId": "fixture", "ReceiptHash": "6" * 64}
            for gate in ("Governance", "Changed verification", "Package configuration")
        ]}
        payload = {"repository": approval.REPOSITORY, "branch": "main", "pullRequest": 42,
                   "candidateHead": self.snapshot["source"], "expectedStableHead": stable_head}

        def context():
            return approval.prepare_context(request, approval.canonical(signing), approval.canonical(preflight),
                                            approval.canonical(payload), self.evidence, self.public, "5" * 64)

        current = context()
        raw = approval.issue(self.ledger, current, self.evidence, self.public, self.fingerprint, now=10)
        for check in checks:
            check["Log"] = "run 2"
        self.assertEqual(context(), current)
        signature = self.sign(raw, approval.APPROVAL_NAMESPACE)
        self.assertEqual(self.reserve(raw, signature, context())["status"], "reserved")
        checks[-1]["Sha256"] = "0" * 64
        with self.assertRaisesRegex(approval.Rejected, "matching Android signer checks"):
            context()

    def test_protected_promotion_reserves_once_and_reconciles_lost_response(self):
        repo = promotion.REPO
        source = self.snapshot["source"]
        base = "b" * 40
        merged = "c" * 40
        app = 44
        payload = approval.canonical({"repository": approval.REPOSITORY, "branch": "main",
                                      "pullRequest": 70, "expectedStableHead": base, "candidateHead": source})
        context = {**self.context, "payload": hashlib.sha256(payload).hexdigest()}
        rules = [{"type": name, "ruleset_id": promotion.STABLE_PROTECTION,
                  "parameters": params} for name, params in (
            ("deletion", {}), ("non_fast_forward", {}), ("pull_request", {"allowed_merge_methods": ["merge"]}),
            ("required_status_checks", {"strict_required_status_checks_policy": True,
                                        "do_not_enforce_on_create": False,
                                        "required_status_checks": [promotion.CI_GATE]}))]
        rules.append({"type": "update", "ruleset_id": 9})
        info = {
            f"{repo}/rules/branches/main?per_page=100": rules,
            f"{repo}/rulesets/{promotion.STABLE_PROTECTION}": {"enforcement": "active", "bypass_actors": []},
            f"{repo}/rulesets/9": {"enforcement": "active", "target": "branch",
                                  "conditions": {"ref_name": {"include": ["refs/heads/main"], "exclude": []}},
                                  "rules": [{"type": "update", "parameters": {"update_allows_fetch_and_merge": False}}],
                                  "bypass_actors": [{"actor_type": "Integration", "actor_id": app,
                                                     "bypass_mode": "pull_request"}]},
            f"{repo}/branches/main": {"protected": True, "commit": {"sha": base}},
            f"{repo}/branches/feature%2Ftodorbit-beta27-refinement": {"protected": True, "commit": {"sha": source}},
            f"{repo}/pulls/70": {"state": "open", "draft": False, "merged": False, "mergeable": True,
                                 "mergeable_state": "clean",
                                 "base": {"repo": {"full_name": approval.REPOSITORY}, "ref": "main", "sha": base},
                                 "head": {"repo": {"full_name": approval.REPOSITORY},
                                          "ref": promotion.EXPERIMENTAL, "sha": source}},
            f"{repo}/compare/{base}...{source}": {"status": "ahead"},
            f"{repo}/git/commits/{merged}": {"parents": [{"sha": base}, {"sha": source}], "tree": {"sha": "d" * 40}},
            f"{repo}/git/commits/{source}": {"tree": {"sha": "d" * 40}},
        }
        calls = []

        def lose_response(number, data):
            calls.append((number, data))
            raise TimeoutError

        raw = approval.issue(self.ledger, context, self.evidence, self.public, self.fingerprint)
        signature = self.sign(raw, approval.APPROVAL_NAMESPACE)

        def execute():
            return promotion.promote(self.ledger, info.__getitem__, lose_response, app, context, payload,
                                     self.evidence, raw, signature, self.public, self.fingerprint)

        rules.pop()
        with self.assertRaisesRegex(approval.Rejected, "exclusive update"):
            execute()
        rules.append({"type": "update", "ruleset_id": 9})
        restriction = info[f"{repo}/rulesets/9"]["rules"][0]["parameters"]
        restriction["update_allows_fetch_and_merge"] = True
        with self.assertRaisesRegex(approval.Rejected, "only|Only"):
            execute()
        restriction["update_allows_fetch_and_merge"] = False
        info[f"{repo}/pulls/70"]["head"]["sha"] = "e" * 40
        with self.assertRaisesRegex(approval.Rejected, "requirements changed"):
            execute()
        self.assertEqual(calls, [])
        info[f"{repo}/pulls/70"]["head"]["sha"] = source
        with self.assertRaises(TimeoutError):
            execute()
        with self.assertRaisesRegex(approval.Rejected, "already reserved"):
            execute()
        with self.assertRaisesRegex(approval.Rejected, "unresolved"):
            promotion.reconcile(self.ledger, info.__getitem__)
        self.assertEqual(calls, [(70, {"sha": source, "merge_method": "merge"})])
        info[f"{repo}/pulls/70"].update(merged=True, merge_commit_sha=merged)
        info[f"{repo}/branches/main"]["commit"]["sha"] = merged
        self.assertEqual(promotion.reconcile(self.ledger, info.__getitem__)["mergeCommit"], merged)
        self.assertEqual(promotion.reconcile(self.ledger, info.__getitem__)["status"], "no-pending-promotion")
        second_ledger = self.root / "closed.sqlite3"
        approval.init_ledger(second_ledger, self.public, self.fingerprint)
        raw = approval.issue(second_ledger, context, self.evidence, self.public, self.fingerprint)
        signature = self.sign(raw, approval.APPROVAL_NAMESPACE)
        held = approval.reserve(second_ledger, context, self.evidence, raw, signature, self.public, self.fingerprint,
                                promotion=payload)
        info[f"{repo}/pulls/70"].update(state="closed", merged=False, closed_at="2026-12-12T00:00:00Z")
        info[f"{repo}/branches/main"]["commit"]["sha"] = base
        self.assertEqual(promotion.reconcile(second_ledger, info.__getitem__)["status"], "closed-unmerged")
        with self.assertRaisesRegex(approval.Rejected, "no longer pending"):
            promotion.send_reserved_merge(second_ledger, info.__getitem__, lose_response, app, held["nonce"],
                                          payload, json.loads(payload))
        self.assertEqual(len(calls), 1)
        with self.assertRaisesRegex(approval.Rejected, "already reserved"):
            approval.reserve(second_ledger, context, self.evidence, raw, signature, self.public, self.fingerprint,
                             promotion=payload)


class TestReleaseWorktreeSafety(TdatFixture):
    def _write_governance(self, source=None, dirty=False, mode="Governance", status="passed", steps=None):
        self._receipt_seq = getattr(self, "_receipt_seq", 0) + 1
        receipt_id = f"20261211-120000-{self._receipt_seq:04d}"
        folder = self.repo / ".buildlog/verify" / receipt_id
        folder.mkdir(parents=True, exist_ok=True)
        if steps is None:
            steps = json.loads(self.run_ps("./tools/dev/verify.ps1 -Mode Governance -Plan"))
            for step in steps:
                step.update(status="PASS", exitCode=0, seconds=0.1, attempts=1, log="fixture")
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
            "steps": steps,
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

    def _package_fixture(self, configuration):
        (self.repo / "pubspec.yaml").write_text("version: 1.2.3+4\n", encoding="utf-8")
        (self.repo / "tools/verify-windows-artifact.py").write_text(configuration, encoding="utf-8")
        (self.repo / "tools/prepare-android-release.py").write_text("pass\n", encoding="utf-8")
        self.git("add", ".")
        self.git("-c", "user.name=TDAT fixture", "-c", "user.email=fixture@example.invalid",
                 "-c", "core.hooksPath=NUL", "commit", "-qm", "Package fixture")

    def test_preflight_invalidates_passes_if_source_changes_during_checks(self):
        self._package_fixture(
            "from pathlib import Path\nPath('drift.txt').write_text('changed')\n"
            "print('{\"passed\": true}')\n"
        )
        self._write_governance()
        release = self.dev("release", "plan", "Stable", "-UpdateVersion", "1.2.3", "-UpdateBuild", "4")
        result = self.dev("release", "preflight", release["Id"])
        self.assertTrue((self.repo / "drift.txt").exists())
        self.assertEqual(result["VerifiedGateCount"], 0)
        self.assertEqual(self._gates(result)["Governance"]["Status"], "Blocked")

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

        partial = self._write_governance(steps=[{"tool": "git", "arguments": ["diff", "--check", "HEAD"],
                                                  "status": "PASS", "exitCode": 0}])
        self.assertTrue(partial.exists())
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
        self.assertEqual(self._gates(self.dev("release", "preflight", release["Id"]))["Changed verification"]["Status"], "Blocked")
        release = self.dev("release", "plan", "Experimental")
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
        self._make_changed_receipt()
        release = self.dev("release", "plan", "Experimental")
        first = self.dev("release", "preflight", release["Id"])
        self.assertEqual(first["LastAttempt"], 1)
        governance_history = [a for a in first["Attempts"] if a["Gate"] == "Governance"]
        self.assertEqual(governance_history[0]["Status"], "Blocked")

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
        plan["SchemaVersion"] = 99
        path.write_text(json.dumps(plan), encoding="utf-8")
        incompatible = self.dev("release", "status", release["Id"], code=1)
        self.assertIn("unsupported schema", incompatible["Message"].lower())

    def test_legacy_release_is_read_only_until_a_successful_mutation(self):
        release = self.dev("release", "plan", "Experimental")
        directory = self.repo / ".buildlog/tdat/releases"
        state = directory / (release["Id"] + ".json")
        pointer = directory / "latest.json"
        # Schema 1 duplicated the whole plan in latest.json.
        legacy = {key: value for key, value in release.items() if key not in (
            "Revision", "Execution", "ReadinessStatus", "VerifiedGateCount",
            "MandatoryGateCount", "Attempts", "LastAttempt",
        )}
        legacy["SchemaVersion"] = 1
        legacy["Status"] = "Blocked"
        legacy["GateResults"] = [
            {"Gate": gate, "Status": "Blocked", "Detail": "Legacy gate"}
            for gate in legacy["MandatoryGates"]
        ]
        written = json.dumps(legacy).encode()
        state.write_bytes(written)
        pointer.write_bytes(written)

        status = self.dev("release", "status")
        self.assertEqual(status["ReleaseId"], release["Id"])
        self.assertEqual(status["ReadinessStatus"], "Blocked")
        self.assertEqual(state.read_bytes(), written)
        self.assertEqual(pointer.read_bytes(), written)

        legacy["PrivateSigningEnabled"] = True
        state.write_text(json.dumps(legacy), encoding="utf-8")
        self.dev("release", "simulate", code=1)
        state.write_bytes(written)

        migrated = self.dev("release", "simulate")
        self.assertEqual(migrated["SchemaVersion"], 3)
        self.assertEqual(migrated["ReadinessStatus"], "Blocked")
        self.assertEqual(migrated["GateResults"], legacy["GateResults"])
        self.assertEqual(migrated["Journal"][:-1], legacy["Journal"])
        self.assertEqual(json.loads(pointer.read_bytes())["SchemaVersion"], 2)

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
        self.assertEqual(simulated["GateResults"], [])

    def test_release_simulation_stays_blocked_for_every_unimplemented_policy_gate(self):
        release = self.dev("release", "plan", "Stable")
        simulated = self.dev("release", "simulate", release["Id"])
        self.assertEqual(simulated["ReadinessStatus"], "Blocked")
        self.assertEqual(simulated["GateResults"], [])
        self.assertEqual(simulated["MandatoryGates"], release["MandatoryGates"])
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

    def test_release_inventory_rejects_missing_duplicate_and_unexpected_packages(self):
        plan = self.dev("release", "plan", "Stable", "-UpdateVersion", "1.2.3", "-UpdateBuild", "4")
        args = ("release", "artifacts", plan["Id"], "-Platform", "Windows")
        report = self.dev(*args, code=3)
        directory = self.repo / ".buildlog/tdat/releases" / plan["Id"] / "packages/Windows"
        directory.mkdir(parents=True)
        self.assertEqual(sum(issue.startswith("Missing:") for issue in report["Problems"]), 2)
        for filename in ("Todorbit-1.2.3+4-win-x64-portable.zip", "Todorbit-1.2.3+4-win-x64-setup.exe"):
            (directory / filename).write_bytes(b"duplicate")
        (directory / "old-candidate.zip").write_bytes(b"other")
        result = self.dev(*args, code=3)
        self.assertEqual(result["Status"], "Blocked")
        self.assertTrue(any("Duplicate payload" in issue for issue in result["Problems"]))
        self.assertTrue(any("Unexpected" in issue for issue in result["Problems"]))
        self.assertTrue(all(len(item["Sha256"]) == 64 for item in result["Artifacts"]))
        self.assertFalse(result["ExternallyAuthenticated"])
        self.assertFalse(directory.with_name("Windows-inventory.json").exists())
        checked = self.dev("release", "verify-artifacts", plan["Id"], "-Platform", "Windows", code=3)
        self.assertTrue(any("stale or modified inventory" in issue for issue in checked["Problems"]))

    def test_inventory_rejects_edited_record_with_original_inventory_hash(self):
        self._package_fixture("print('{\"passed\": true}')\n")
        (self.repo / "tools/prepare-android-release.py").write_text(
            "from pathlib import Path\nimport sys\n"
            "try:\n Path(sys.argv[2]).write_bytes(b'replacement')\n"
            "except PermissionError:\n sys.exit(0)\n"
            "raise SystemExit('Package was writable during metadata verification')\n",
            encoding="utf-8",
        )
        self.git("add", "tools/prepare-android-release.py")
        self.git("-c", "user.name=TDAT fixture", "-c", "user.email=fixture@example.invalid",
                 "-c", "core.hooksPath=NUL", "commit", "-qm", "Exercise metadata read lock")
        plan = self.dev("release", "plan", "Stable", "-UpdateVersion", "1.2.3", "-UpdateBuild", "4")
        state = self.repo / ".buildlog/tdat/releases" / plan["Id"]
        directory = state / "packages/Android"
        directory.mkdir(parents=True)
        for arch in ("universal", "arm64", "x64"):
            (directory / f"Todorbit-1.2.3-android-{arch}.apk").write_bytes(arch.encode())
        self.assertEqual(self.dev("release", "artifacts", plan["Id"], "-Platform", "Android")["Status"], "Passed")
        verify = ("release", "verify-artifacts", plan["Id"], "-Platform", "Android")
        self.assertEqual(self.dev(*verify)["Status"], "Passed")
        record = state / "Android-inventory.json"
        inventory = json.loads(record.read_bytes())
        inventory["Artifacts"][0]["Sha256"] = "0" * 64
        record.write_text(json.dumps(inventory), encoding="utf-8")
        before = record.read_bytes()
        result = self.dev(*verify, code=3)
        self.assertTrue(any("stale or modified inventory" in issue for issue in result["Problems"]))
        self.assertEqual(record.read_bytes(), before)

    def test_release_audit_and_rollback_preserve_repository(self):
        plan = self.dev("release", "plan", "Experimental")
        branch = self.git("branch", "--show-current")
        (self.repo / "unsaved.txt").write_text("preserve", encoding="utf-8")
        before = self.git("status", "--porcelain")
        audit = self.dev("release", "audit")
        self.assertFalse(audit["CleanupAllowed"])
        self.assertTrue(audit["Worktrees"][0]["Dirty"])
        self.assertEqual(audit["PotentialUnpublished"][0]["Branch"], branch)
        self.assertFalse(self.dev("release", "rollback-plan", plan["Id"])["ApplyAllowed"])
        cleanup = self.dev("cleanup", "release", "-DryRun")
        self.assertTrue(cleanup["DryRun"])
        self.assertEqual(cleanup["StorageRecoveredBytes"], 0)
        self.assertEqual(self.git("status", "--porcelain"), before)

    def test_stable_promotion_request_requires_and_binds_current_baseline(self):
        result = self.run_ps("""
Import-Module ./tools/dev/modules/Release.psm1 -DisableNameChecking
$plan = New-ReleasePlan -Track Stable -Version 1.2.4 -Build 5
& (Get-Module Release) {
    param($releaseId)
    $script:fixtureBranch = @{ name='main'; protected=$true; commit=@{ sha=('a' * 40) } }
    $script:fixtureRelease = @{
        id=78; tag_name='v1.2.3'; draft=$false; prerelease=$false
        assets=@(foreach ($suffix in @('win-x64-setup.exe','win-x64-portable.zip',
                'android-universal.apk','android-arm64.apk','android-x64.apk')) {
            @{ name="Todorbit-1.2.3-$suffix"; state='uploaded'; digest=('sha256:' + 'b' * 64) }
        })
    }
    function Invoke-ReleaseCheck($name, $tool, $arguments) {
        if ($tool -cne 'gh.exe' -or $arguments[2] -cne 'github.com') { throw 'Unexpected host' }
        $data = switch -CaseSensitive ($arguments[-1]) {
            'repos/2HIK4/Todorbit/branches/main' { $script:fixtureBranch }
            'repos/2HIK4/Todorbit/releases/latest' { $script:fixtureRelease }
            default { throw 'Unexpected upstream endpoint' }
        }
        [pscustomobject]@{ Status='PASS'; Output=($data | ConvertTo-Json -Depth 8 -Compress) }
    }
    function Invoke-ReleaseArtifactInventory($id, $platform, [switch]$Verify) {
        [pscustomobject]@{
            Status='Passed'; InputFingerprint=(Get-ReleaseEvidenceContext).Fingerprint
            InventoryHash=(Get-ReleaseTextHash $platform)
        }
    }
    $script:fixtureDrift = $false
    function Test-ReleaseArtifactSnapshot($plan, $inventory) { return -not $script:fixtureDrift }
    function Lock-ReleaseArtifactInputs($context, $inventories, $locks) {}

    $initial = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureRelease.assets = @($script:fixtureRelease.assets[4..0])
    $reordered = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureBranch.commit.sha = 'c' * 40
    $updatedHead = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureRelease.assets[0].digest = 'sha256:' + 'd' * 64
    $updatedAsset = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $published = Get-ReleaseApprovalRequest $releaseId -Operation Publish
    $script:fixtureBranch.protected = $false
    $unprotected = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureBranch.protected = $true
    $script:fixtureRelease.assets[0].digest = 'unavailable'
    $missingDigest = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureRelease.assets[0].digest = @('sha256:' + 'd' * 64)
    $arrayDigest = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureRelease.assets[0].digest = 'sha256:' + 'd' * 64
    $script:fixtureBranch.commit.sha = @('c' * 40)
    $arrayCommit = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureBranch.commit.sha = ('c' * 40) + [char]10
    $newlineCommit = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureBranch.commit.sha = 'c' * 40
    $script:fixtureRelease.assets[0].digest += [char]10
    $newlineDigest = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureRelease.assets[0].digest = 'sha256:' + 'd' * 64
    $script:fixtureRelease.id = @(78)
    $arrayReleaseId = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    $script:fixtureRelease.id = 78
    $script:fixtureDrift = $true
    $changed = Get-ReleaseApprovalRequest $releaseId -Operation StablePromotion
    @($initial,$reordered,$updatedHead,$updatedAsset,$published,$unprotected,$missingDigest,
        $arrayDigest,$arrayCommit,$newlineCommit,$newlineDigest,$arrayReleaseId,$changed) |
        ConvertTo-Json -Depth 8
} $plan.Id
""")
        requests = json.loads(result)
        initial, reordered, updated_head, updated_asset, publish = requests[:5]
        self.assertEqual(initial["StableBaseline"]["Tag"], "v1.2.3")
        self.assertEqual(len(initial["StableBaseline"]["Packages"]), 5)
        self.assertEqual(len(initial["RequestFingerprint"]), 64)
        self.assertEqual(initial["RequestFingerprint"], reordered["RequestFingerprint"])
        self.assertEqual(len({r["RequestFingerprint"] for r in (initial, updated_head, updated_asset, publish)}), 4)
        for blocked in requests[5:-1]:
            self.assertIsNone(blocked["RequestFingerprint"])
            self.assertIn("protected Stable head", blocked["Blocker"])
        self.assertIsNone(requests[-1]["RequestFingerprint"])
        self.assertIn("Candidate packages or source changed", requests[-1]["Blocker"])
        self.assertTrue(all(not request["Authorized"] for request in requests))

    def test_signing_verification_checks_each_artifact_and_never_grants_authority(self):
        result = self.run_ps("""
Import-Module ./tools/dev/modules/Release.psm1 -DisableNameChecking
$plan = New-ReleasePlan -Track Stable -Version 1.2.3 -Build 4
& (Get-Module Release) {
    param($plan)
    $root = Join-Path (Get-ReleaseStatePath) "$($plan.Id)/packages"
    $windows = Join-Path $root 'Windows'
    $android = Join-Path $root 'Android'
    $null = New-Item -ItemType Directory -Path $windows,$android -Force
    foreach ($name in 'setup.exe','portable.zip') {
        Set-Content -LiteralPath (Join-Path $windows "Todorbit-1.2.3+4-win-x64-$name") -Value $name
    }
    foreach ($abi in 'universal','arm64','x64') {
        Set-Content -LiteralPath (Join-Path $android "Todorbit-1.2.3-android-$abi.apk") -Value $abi
    }
    $baseline = Join-Path (Get-ReleaseStatePath) "$($plan.Id)/baseline"
    $null = New-Item -ItemType Directory -Path $baseline
    $priorName = 'Todorbit-1.2.2-android-universal.apk'
    $priorApk = Join-Path $baseline $priorName
    Set-Content -LiteralPath $priorApk -Value 'synthetic published baseline'
    $priorDigest = 'sha256:' + (Get-ReleaseFileHash $priorApk)
    function Get-ReleaseStableBaseline {
        [pscustomobject]@{ Tag='v1.2.2'; Fingerprint=('b' * 64); Packages=@(
            [pscustomobject]@{ Name=$priorName; Digest=$priorDigest }
        ) }
    }
    function Get-ReleasePolicy {
        [pscustomobject]@{ ApprovedAndroidSignerSha256=('a' * 64) }
    }
    function Invoke-ReleaseArtifactInventory($id, $platform, [switch]$Verify) {
        $snapshot = Get-ReleaseArtifactInventory $plan $platform
        $identity = Get-ReleaseTextHash (ConvertTo-Json -InputObject @($snapshot.Artifacts) -Depth 5 -Compress)
        [pscustomobject]@{
            Status='Passed'; InputFingerprint=(Get-ReleaseEvidenceContext).Fingerprint
            InventoryHash=$identity; Platform=$platform; Directory=$snapshot.Directory; Artifacts=$snapshot.Artifacts
        }
    }
    $script:fixtureCalls = [Collections.Generic.List[string]]::new()
    $script:fixtureFailure = $null
    $script:blockedWrite = $false
    $script:fixtureAndroidPackage = Join-Path $android 'Todorbit-1.2.3-android-x64.apk'
    function Invoke-ReleaseCheck($name, $tool, $arguments) {
        $script:fixtureCalls.Add($name)
        $status = if ($script:fixtureFailure -eq $name) { 'FAIL' } else { 'PASS' }
        switch ($name) {
            'android-certificate-fingerprint' {
                $digest = if ($script:fixtureFailure -eq 'changed-pin-and-signer') { 'c' * 64 } else { 'a' * 64 }
                return [pscustomobject]@{ Status=$status; Output=$digest }
            }
            'published-android-signer' {
                if ($tool -cne 'python.exe' -or $arguments[1] -cne 'signer-fingerprint' -or
                    $arguments[-1] -cne $priorApk) { throw 'Wrong baseline signer input' }
                $digest = if ($script:fixtureFailure -in @('changed-signer','changed-pin-and-signer')) {
                    'c' * 64
                } else { 'a' * 64 }
                return [pscustomobject]@{ Status=$status; Output=$digest }
            }
            'artifact-provenance' {
                $workflow = if ($arguments[2].EndsWith('.apk')) { 'android-release.yml' } else { 'windows-ci.yml' }
                if ($tool -cne 'gh.exe' -or $plan.SourceCommit -cnotin $arguments -or
                    "2HIK4/Todorbit/.github/workflows/$workflow" -cnotin $arguments -or
                    'refs/heads/feature/todorbit-beta27-refinement' -cnotin $arguments -or
                    '--deny-self-hosted-runners' -cnotin $arguments) { throw 'Missing provenance constraints' }
                if ($script:fixtureFailure -eq 'change-artifact') {
                    try { [IO.File]::AppendAllText($script:fixtureAndroidPackage, 'changed concurrently') }
                    catch {
                        $script:blockedWrite = $true
                        $status = 'FAIL'
                    }
                }
            }
            'android-apk-signature' {
                if ($tool -cne 'python.exe' -or $arguments[1] -cne 'signed-metadata' -or
                    $arguments[-1] -cne ('a' * 64)) { throw 'Missing signer pin' }
            }
            default { throw 'Unexpected verifier' }
        }
        [pscustomobject]@{ Status=$status }
    }
    $passed = Invoke-ReleaseSigningVerification $plan.Id
    $calls = $script:fixtureCalls.ToArray()
    $failures = @(foreach ($boundary in 'android-certificate-fingerprint','changed-signer','changed-pin-and-signer',
            'artifact-provenance','android-apk-signature','change-artifact') {
        $script:fixtureFailure = $boundary
        Invoke-ReleaseSigningVerification $plan.Id
    })
    $script:fixtureFailure = $null
    $exclusive = [IO.File]::Open($priorApk, 'Open', 'ReadWrite', 'None')
    try { $unreadable = Invoke-ReleaseSigningVerification $plan.Id }
    finally { $exclusive.Dispose() }
    [pscustomobject]@{
        Fixture=$passed; CheckCalls=$calls; Failures=$failures
        BlockedWrite=$script:blockedWrite; UnreadableBaseline=$unreadable
    } | ConvertTo-Json -Depth 8
} $plan
""")
        report = json.loads(result)
        self.assertEqual(report["Fixture"]["Status"], "Passed", report["Fixture"])
        self.assertFalse(report["Fixture"]["ProductionAuthorized"])
        self.assertEqual(len(report["Fixture"]["Checks"]), 8)
        self.assertEqual(report["CheckCalls"].count("artifact-provenance"), 5)
        self.assertEqual(report["CheckCalls"].count("android-apk-signature"), 3)
        self.assertTrue(report["BlockedWrite"])
        self.assertIn("differs from the reviewed policy", report["Failures"][2]["Detail"])
        self.assertEqual(report["UnreadableBaseline"]["Status"], "Blocked")
        self.assertIn("file is in use", report["UnreadableBaseline"]["Detail"])
        self.assertIn("Todorbit-1.2.2-android-universal.apk", report["UnreadableBaseline"]["Detail"])
        self.assertTrue(all(row["Status"] == "Blocked" and not row["ProductionAuthorized"]
                            for row in report["Failures"]))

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

class TestReleaseExecution(TdatFixture):
    def _state_path(self, release_id):
        return self.repo / ".buildlog/tdat/releases" / (release_id + ".json")

    def _execution(self, release_id):
        return json.loads(self._state_path(release_id).read_text(encoding="utf-8"))["Execution"]

    def _write_scenario(self, steps):
        path = self.repo / ".buildlog/tdat/release-simulation.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({"SchemaVersion": 1, "Steps": steps}), encoding="utf-8")
        self.addCleanup(lambda: path.unlink() if path.exists() else None)

    def _clear_scenario(self):
        path = self.repo / ".buildlog/tdat/release-simulation.json"
        if path.exists():
            path.unlink()

    def _snapshot(self, *roots):
        snapshot = {}
        for root in roots:
            if not root.exists():
                continue
            for path in sorted(root.rglob("*")):
                if path.is_file():
                    snapshot[str(path.relative_to(self.repo))] = hashlib.sha256(path.read_bytes()).hexdigest()
        return snapshot

    def _start_async(self, *args):
        process = subprocess.Popen(["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
                                    "-File", "tools/dev/dev.ps1", *args, "-Json"],
                                   cwd=self.repo, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        def reap():
            if process.poll() is None:
                process.kill()
            process.communicate(timeout=10)

        self.addCleanup(reap)
        return process

    def _wait_execution(self, release_id, predicate, timeout=40):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            try:
                last = self._execution(release_id)
            except (FileNotFoundError, PermissionError, KeyError, json.JSONDecodeError):
                # Windows can briefly deny a read while the checkpoint is atomically replaced.
                last = None
            if last and predicate(last):
                return last
            time.sleep(0.1)
        self.fail(f"Execution condition was not reached; last state: {last}")

    def _steps(self, release):
        return {step["Id"]: step for step in release["Execution"]["Steps"]}

    def test_simulated_execution_completes_steps_without_authorizing_readiness(self):
        release = self.dev("release", "plan", "Experimental")
        self.dev("release", "preflight", release["Id"])
        before = self._snapshot(self.repo / ".buildlog/verify", self.repo / ".buildlog/tdat/receipts")
        started = self.dev("release", "start", release["Id"])
        after = self._snapshot(self.repo / ".buildlog/verify", self.repo / ".buildlog/tdat/receipts")
        self.assertEqual(before, after)
        self.assertEqual(started["Execution"]["Status"], "Passed")
        steps = started["Execution"]["Steps"]
        self.assertEqual(len(steps), 13)
        for step in steps:
            self.assertEqual(step["Status"], "Passed")
            self.assertTrue(step["Evidence"]["Simulated"])
            self.assertFalse(step["Evidence"]["Authoritative"])
        self.assertEqual(started["ReadinessStatus"], "Blocked")
        self.assertEqual(started["VerifiedGateCount"], 0)
        self.assertTrue(all(gate["Status"] == "Blocked" for gate in started["GateResults"]))
        self.assertFalse(started["ProductionPublicationEnabled"])
        self.assertFalse(started["PrivateSigningEnabled"])
        self.assertFalse(started["StablePromotionEnabled"])
        self.assertFalse(started["Execution"]["Authoritative"])
        simulated = self.dev("release", "simulate", release["Id"])
        self.assertEqual(simulated["ReadinessStatus"], "Blocked")
        self.assertEqual(simulated["Execution"]["Status"], "Passed")

    def test_interruption_then_resume_does_not_repeat_valid_steps(self):
        release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-2": {"Mode": "interrupt"}})
        first = self.dev("release", "start", release["Id"])
        self.assertEqual(first["Execution"]["Status"], "Interrupted")
        first_steps = self._steps(first)
        self.assertEqual(first_steps["step-1"]["Status"], "Passed")
        self.assertEqual(first_steps["step-1"]["Attempts"], 1)
        self.assertEqual(first_steps["step-2"]["Status"], "Interrupted")

        self._clear_scenario()
        resumed = self.dev("release", "resume", release["Id"])
        self.assertEqual(resumed["Execution"]["Status"], "Passed")
        steps = self._steps(resumed)
        self.assertEqual(steps["step-1"]["Attempts"], 1)
        self.assertEqual(steps["step-2"]["Attempts"], 2)
        events = [entry["Event"] for entry in resumed["Execution"]["History"]]
        self.assertIn("step-interrupted", events)
        self.assertIn("execution-passed", events)

    def test_evidence_and_dependent_invalidation(self):
        release = self.dev("release", "plan", "Experimental")
        completed = self.dev("release", "start", release["Id"])
        self.assertEqual(completed["Execution"]["Status"], "Passed")

        state = json.loads(self._state_path(release["Id"]).read_text(encoding="utf-8"))
        state["Execution"]["Steps"][1]["Evidence"]["Hash"] = "0" * 64
        self._state_path(release["Id"]).write_text(json.dumps(state), encoding="utf-8")
        status = self.dev("release", "status", release["Id"])
        self.assertEqual(status["ExecutionStatus"], "Interrupted")
        self.assertEqual([step["Id"] for step in status["CompletedSteps"]], ["step-1"])
        repaired = self.dev("release", "resume", release["Id"])
        self.assertEqual(repaired["Execution"]["Status"], "Passed")
        steps = self._steps(repaired)
        self.assertEqual(steps["step-1"]["Attempts"], 1)
        self.assertEqual(steps["step-2"]["Attempts"], 2)
        for step_id in ("step-3", "step-4", "step-5", "step-6"):
            self.assertEqual(steps[step_id]["Attempts"], 2)

        self.git("-c", "user.name=TDAT fixture", "-c", "user.email=fixture@example.invalid",
                 "-c", "core.hooksPath=NUL", "commit", "--allow-empty", "-qm", "Advance source")
        drifted = self.dev("release", "resume", release["Id"])
        self.assertEqual(drifted["Execution"]["Status"], "Passed")
        drifted_steps = self._steps(drifted)
        self.assertEqual(drifted_steps["step-1"]["Attempts"], 2)
        self.assertIn("inputs-invalidated", [entry["Event"] for entry in drifted["Execution"]["History"]])

    def test_bounded_transient_retry_and_no_automatic_permanent_or_sensitive_retry(self):
        transient_release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-2": {"Mode": "fail-transient", "Failures": 1}})
        retried = self.dev("release", "start", transient_release["Id"])
        self.assertEqual(retried["Execution"]["Status"], "Passed")
        self.assertEqual(self._steps(retried)["step-2"]["Attempts"], 2)
        self._clear_scenario()

        permanent_release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-2": {"Mode": "fail-permanent"}})
        permanent = self.dev("release", "start", permanent_release["Id"])
        self.assertEqual(permanent["Execution"]["Status"], "Failed")
        permanent_step = self._steps(permanent)["step-2"]
        self.assertEqual(permanent_step["Attempts"], 1)
        self.assertEqual(permanent_step["Classification"], "permanent")
        events = permanent["Execution"]["History"]
        self.assertFalse(any(event["Event"] == "step-started" and event.get("StepId") == "step-2" and
                             event.get("Attempt") == 2 for event in events))
        self._clear_scenario()
        still_failed = self.dev("release", "resume", permanent_release["Id"])
        self.assertEqual(self._steps(still_failed)["step-2"]["Attempts"], 1)

        sensitive_release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-3": {"Mode": "fail-transient", "Failures": 1}})
        sensitive = self.dev("release", "start", sensitive_release["Id"])
        self.assertEqual(sensitive["Execution"]["Status"], "Failed")
        self.assertEqual(self._steps(sensitive)["step-3"]["Attempts"], 1)
        self._clear_scenario()

    def test_inflight_input_change_cannot_stamp_stale_success(self):
        release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-1": {"Mode": "pass", "DelayMilliseconds": 4000}})
        process = self._start_async("release", "start", release["Id"])
        self._wait_execution(release["Id"], lambda execution: execution["Steps"] and execution["Steps"][0]["Status"] == "Running")
        (self.repo / "dirty-input.txt").write_text("changed during attempt", encoding="utf-8")
        stdout, stderr = process.communicate(timeout=60)
        self.assertEqual(process.returncode, 0, stderr)
        interrupted = json.loads(stdout)
        self.assertEqual(interrupted["Execution"]["Status"], "Interrupted")
        self.assertIsNone(self._steps(interrupted)["step-1"]["Evidence"])
        self.assertIn("Inputs changed", self._steps(interrupted)["step-1"]["Error"])

    def test_pause_and_resume(self):
        release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-2": {"Mode": "pass", "DelayMilliseconds": 5000}})
        process = self._start_async("release", "start", release["Id"])
        self._wait_execution(release["Id"], lambda execution: any(
            step["Id"] == "step-2" and step["Status"] == "Running" for step in execution["Steps"]))
        paused_request = self.dev("release", "pause", release["Id"])
        self.assertIn(paused_request["Execution"]["Status"], ("Running", "Paused"))
        process.communicate(timeout=60)
        self.assertEqual(process.returncode, 0)
        paused = self.dev("release", "status", release["Id"])
        self.assertEqual(paused["ExecutionStatus"], "Paused")
        self.assertEqual(paused["CompletedStepCount"], 2)
        self._clear_scenario()
        resumed = self.dev("release", "resume", release["Id"])
        self.assertEqual(resumed["Execution"]["Status"], "Passed")

    def test_abandoned_running_state_is_recovered(self):
        release = self.dev("release", "plan", "Experimental")
        self.dev("release", "start", release["Id"])
        state = json.loads(self._state_path(release["Id"]).read_text(encoding="utf-8"))
        state["Execution"]["Status"] = "Running"
        state["Execution"]["Owner"] = {"PID": 999999, "StartedTicks": "1", "Worktree": str(self.repo)}
        state["Execution"]["CompletedAt"] = None
        state["Execution"]["Steps"][0]["Status"] = "Running"
        state["Execution"]["Steps"][0]["Owner"] = {"PID": 999999, "StartedTicks": "1", "Worktree": str(self.repo)}
        self._state_path(release["Id"]).write_text(json.dumps(state), encoding="utf-8")
        recovered = self.dev("release", "resume", release["Id"])
        self.assertEqual(recovered["Execution"]["Status"], "Passed")
        steps = self._steps(recovered)
        self.assertEqual(steps["step-1"]["Attempts"], 2)
        self.assertEqual(steps["step-2"]["Attempts"], 1)
        self.assertIn("abandoned-execution-recovered",
                      [entry["Event"] for entry in recovered["Execution"]["History"]])

    def test_concurrent_execution_is_prevented(self):
        release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-1": {"Mode": "pass", "DelayMilliseconds": 4000}})
        process = self._start_async("release", "start", release["Id"])
        self._wait_execution(release["Id"], lambda execution: any(
            step["Id"] == "step-1" and step["Status"] == "Running" for step in execution["Steps"]))
        second = self.dev("release", "start", release["Id"], code=1)
        self.assertIn("already running", second["Message"])
        process.communicate(timeout=60)
        self.assertEqual(process.returncode, 0)
        self._clear_scenario()
        completed = self.dev("release", "resume", release["Id"])
        self.assertEqual(completed["Execution"]["Status"], "Passed")

    def test_ambiguous_outcome_requires_reconciliation(self):
        release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-2": {"Mode": "ambiguous"}})
        interrupted = self.dev("release", "start", release["Id"])
        self.assertEqual(interrupted["Execution"]["Status"], "Interrupted")
        self.assertTrue(interrupted["Execution"]["NeedsReconciliation"])
        self.assertEqual(self._steps(interrupted)["step-2"]["Attempts"], 1)
        self._clear_scenario()
        refused = self.dev("release", "resume", release["Id"], code=1)
        self.assertIn("reconcile", refused["Message"])
        self.assertEqual(self._execution(release["Id"])["Steps"][1]["Attempts"], 1)
        reconciled = self.dev("release", "reconcile", release["Id"], "-Step", "step-2", "-Outcome", "Passed")
        self.assertFalse(reconciled["Execution"]["NeedsReconciliation"])
        completed = self.dev("release", "resume", release["Id"])
        self.assertEqual(completed["Execution"]["Status"], "Passed")
        self.assertEqual(self._steps(completed)["step-2"]["Attempts"], 1)
        self.assertTrue(self._steps(completed)["step-2"]["Reconciled"])

    def test_revision_conflict_and_malformed_checkpoint_are_preserved(self):
        release = self.dev("release", "plan", "Experimental")
        before = self._state_path(release["Id"]).read_bytes()
        conflict = self.dev("release", "start", release["Id"], "-ExpectedRevision", "999", code=1)
        self.assertIn("revision conflict", conflict["Message"])
        self.assertEqual(self._state_path(release["Id"]).read_bytes(), before)

        self.dev("release", "start", release["Id"])
        valid = self._state_path(release["Id"]).read_bytes()
        state = json.loads(valid)
        state["Execution"]["Status"] = "Bogus"
        self._state_path(release["Id"]).write_text(json.dumps(state), encoding="utf-8")
        malformed = self.dev("release", "report", release["Id"], code=1)
        self.assertIn("invalid status", malformed["Message"])
        self.assertEqual(self._state_path(release["Id"]).read_bytes(), json.dumps(state).encode())

        state["Execution"]["Status"] = "Passed"
        state["Execution"]["Steps"][1]["Dependencies"] = ["step-99"]
        self._state_path(release["Id"]).write_text(json.dumps(state), encoding="utf-8")
        orphaned = self.dev("release", "status", release["Id"], code=1)
        self.assertIn("unknown step", orphaned["Message"])

    def test_report_is_concise_read_only_and_supports_handoff(self):
        release = self.dev("release", "plan", "Experimental")
        self._write_scenario({"step-3": {"Mode": "interrupt"}})
        self.dev("release", "start", release["Id"])
        self._clear_scenario()
        releases = self.repo / ".buildlog/tdat/releases"
        before = self._snapshot(releases)
        report = self.dev("release", "report", release["Id"])
        status = self.dev("release", "status", release["Id"])
        after = self._snapshot(releases)
        self.assertEqual(before, after)
        self.assertEqual(report["ReleaseId"], release["Id"])
        self.assertEqual(report["ExecutionStatus"], "Interrupted")
        self.assertEqual(report["CompletedStepCount"], 2)
        self.assertEqual(report["RemainingStepCount"], 11)
        self.assertIn("resume", report["NextCommand"])
        self.assertFalse(report["AIInterventionRequired"])
        self.assertTrue(report["Simulated"])
        self.assertNotIn("Steps", report)
        detailed = self.dev("release", "report", release["Id"], "-Detailed")
        self.assertEqual(len(detailed["Steps"]), 13)
        self.assertEqual(status["ExecutionStatus"], "Interrupted")
        resumed = self.dev("release", "resume", release["Id"])
        self.assertEqual(resumed["Execution"]["Status"], "Passed")
