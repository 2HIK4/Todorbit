"""Deterministic, read-only replay of the audited 1.0.21+58 release."""
import copy
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from tools.dev import release_live as live
from tools.dev.test_task_orchestration import TdatFixture


SOURCE = "39c009704b80a9a655c57e4ec006b433281b1d15"
HEAD = "83ea58009dd185fbfb5805985033c87531b7b729"
MERGE = "957fcb6c84508e6cd807d937b66420af49a3c12d"
BASE = "31a156e42c7a4f6ee2755e99e74ad2535d60900b"
OLD = "1" * 40
AFTER = "2026-12-12T18:28:51Z"
BEFORE = "2026-12-12T18:20:00Z"
WINDOWS, ANDROID = live.package_names("1.0.21")
RUNS = {"android-release.yml": (49001153607, 1, "candidate"),
        "android-16k-runtime.yml": (49008019347, 2, "runtime"),
        "pages.yml": (49010200241, 1, "deploy")}


class RecordedGitHub:
    """Historical identities with Phase 2 run titles and mock authorization records."""
    def __init__(self):
        self.requests = []
        self.releases = []
        self.duplicates = set()
        self.missing_runs = set()
        self.android_waiting = False
        self.pages_waiting = False
        self.runtime_failure = False
        self.android_attempt = 1
        self.check_pass = True
        self.merged = True
        self.comments = []
        self.tag_commit = SOURCE
        self.latest_override = None

    def get(self, path, **_):
        self.requests.append(path)
        if path == f"branches/{live.SOURCE_BRANCH}":
            return {"protected": True, "commit": {"sha": SOURCE}}
        if path == "branches/main":
            return {"protected": True, "commit": {"sha": MERGE if self.merged else BASE}}
        if path.startswith("compare/"):
            return {"status": "ahead", "merge_base_commit": {"sha": path.split("/")[1].split("...")[0]}}
        if path == "releases/latest":
            if self.latest_override is not None:
                return {"id": self.latest_override}
            return next((item for item in self.releases if not item["draft"]), {"id": 55})
        if path == "releases/tags/v1.0.20":
            names = live.package_names("1.0.20")
            return {"id": 55, "draft": False, "prerelease": False, "published_at": BEFORE,
                    "assets": [self.asset(name, chr(ord("a") + i) * 64, 4, 800 + i)
                               for i, name in enumerate(sum((list(part) for part in names), []))]}
        if path == "pulls/64":
            return {"base": {"ref": "main", "sha": BASE}, "head": {"sha": HEAD, "repo": {"full_name": live.REPO}},
                    "state": "closed" if self.merged else "open", "merged": self.merged,
                    "merged_at": "2026-12-12T18:28:22Z",
                    "merge_commit_sha": MERGE if self.merged else None}
        if path.endswith("/pending_deployments"):
            return [{"environment": {"name": "github-pages" if self.pages_waiting else "android-signing"}}]
        if path == "actions/runs/49010200241":
            return {"created_at": "2026-12-12T18:29:05Z"}
        raise AssertionError(path)

    @staticmethod
    def asset(name, digest, size, asset_id=1):
        return {"name": name, "digest": f"sha256:{digest}", "size": size, "state": "uploaded", "id": asset_id}

    def tag(self, tag):
        self.requests.append(f"tag:{tag}")
        if tag == "v1.0.20":
            return OLD
        return self.tag_commit

    def pages(self, path, key=None, **query):
        self.requests.append(path)
        if path.startswith("rules/branches/"):
            return [{"type": "required_status_checks", "parameters": {
                "required_status_checks": [{"context": "CI Gate", "integration_id": 15368}]}}]
        if path.endswith("/check-runs"):
            return [{"name": "CI Gate", "app": {"id": 15368}, "head_sha": path.split("/")[1],
                     "conclusion": "success" if self.check_pass else "failure"}]
        if path == "releases":
            return copy.deepcopy(self.releases)
        if path == "issues/64/comments":
            return self.comments
        if path.endswith("/jobs"):
            number = int(path.split("/")[2])
            job = next(record[2] for record in RUNS.values() if record[0] == number)
            failure = job == "runtime" and self.runtime_failure
            attempt = self.android_attempt if job == "candidate" else 2 if job == "runtime" and not failure else 1
            reports = [{"name": job, "conclusion": "failure" if failure else "success", "id": 300, "run_attempt": attempt,
                        "steps": [{"name": "dependency: HTTP 429", "conclusion": "failure"}] if failure else []}]
            if job == "candidate":
                reports.append({"name": "windows-regression / windows", "conclusion": "success", "id": 301, "run_attempt": 1})
            return reports
        workflow = path.split("/")[2]
        number, attempt, job = RUNS[workflow]
        if job == "candidate":
            attempt = self.android_attempt
        if workflow in self.missing_runs:
            return []
        status = "waiting" if (self.android_waiting and job == "candidate") or (self.pages_waiting and job == "deploy") else "completed"
        conclusion = "failure" if self.runtime_failure and job == "runtime" else "success"
        if conclusion == "failure":
            attempt = 1
        titles = {
            "candidate": "TDAT Android+Windows feed=true smart=true verify=false notes=docs/v1.md",
            "runtime": (f"TDAT Android 16KiB candidate={RUNS['android-release.yml'][0]} apk={self.x64}"
                        f" baseline=804:{'e' * 64} asset= debug=false downloads=false"),
            "deploy": "TDAT Pages approved=true",
        }
        run = {"head_sha": query["head_sha"], "head_branch": query["branch"], "path": f".github/workflows/{workflow}",
               "event": query["event"], "head_repository": {"full_name": live.REPO},
               "display_title": titles[job], "id": number, "run_attempt": attempt,
               "status": status, "conclusion": conclusion}
        return [run, {**run, "id": number + 1}] if workflow in self.duplicates else [run]


class TestAuditedReleaseReplay(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name).resolve()
        (self.folder / "public").mkdir()
        self.api = RecordedGitHub()
        self.plan = {"Id": "release-20261212-200204-54816127", "Version": "1.0.21", "Build": 58,
                     "Track": "Stable", "SourceCommit": SOURCE, "Live": {
                         "Inputs": {"BaselineTag": "v1.0.20", "NotesPath": "docs/v1.md", "SmartImport": True},
                         "Promotion": {"Number": 64, "Head": HEAD},
                         "LocalGates": {name: {"Status": "Passed", "ReceiptHash": "a" * 64}
                                        for name in ("Governance", "Changed verification", "Package configuration")},
                         "Signing": {"Status": "Passed", "SourceCommit": SOURCE, "Build": 58,
                                     "StableBaselineTag": "v1.0.20", "Checks": []},
                     }}
        public = self.folder / "public"
        asset_names = WINDOWS + ANDROID
        for name in asset_names:
            (public / name).write_text(name)
            digest = live.file_hash(public / name)
            win = name in WINDOWS
            run = RUNS["android-release.yml"][0]
            self.plan["Live"]["Signing"]["Checks"].append(
                {"Artifact": name, "Kind": "Provenance", "Sha256": digest, "Status": "PASS",
                 "Invocation": f"{live.WEB}/actions/runs/{run}/attempts/1"})
            if not win:
                self.plan["Live"]["Signing"]["Checks"].append(
                    {"Artifact": name, "Kind": "ApkSignature", "Sha256": digest, "Status": "PASS"})
        self.api.x64 = live.file_hash(public / ANDROID[-1])
        sums = {"Todorbit-1.0.21-SHA256SUMS.txt": WINDOWS, "ANDROID-SHA256SUMS.txt": ANDROID,
                **{name + ".sha256": [name] for name in WINDOWS}}
        for manifest, names in sums.items():
            (public / manifest).write_text("".join(f"{live.file_hash(public / name)}  {name}\n" for name in names))
        for name in ("ANDROID-RELEASE-NOTES.md", "Todorbit-1.0.21-sbom.spdx.json",
                     "Todorbit-1.0.21-android-sbom.spdx.json", "Todorbit-1.0.21-android-update.json"):
            (public / name).write_text("fixture")
        (public / "Todorbit-1.0.21-android-update.json").write_text(json.dumps({
            "formatVersion": 1, "packageName": "io.github.hik4.todorbit", "versionName": "1.0.21",
            "versionCode": 58, "minSdk": 26, "apks": [
                {"name": name, "size": (public / name).stat().st_size, "sha256": live.file_hash(public / name),
                 "abis": abis} for name, abis in zip(ANDROID, [["arm64-v8a"], ["arm64-v8a", "x86_64"], ["x86_64"]])
            ]
        }))
        self.api.releases.append({"id": 21, "tag_name": "v1.0.21", "draft": False,
                                  "prerelease": False, "published_at": AFTER, "target_commitish": SOURCE,
                                  "assets": [self.api.asset(path.name, live.file_hash(path), path.stat().st_size)
                                             for path in public.iterdir()]})

    def resume(self):
        with patch.object(live, "verify_candidate_feed", return_value="f" * 64), patch.object(
            live, "verify_live_site", return_value={"FeedSha256": "f" * 64, "Sequence": 3}
        ):
            return live.snapshot(self.plan, self.api, self.folder, self.folder)

    def accept(self):
        initial = self.resume()
        record = initial["AcceptanceTemplate"]
        for item in record["receipts"]:
            file = self.folder / (item["scope"] + ".json")
            file.write_text("fixture boundary evidence")
            item.update(file=file.name, sha256=live.file_hash(file), result="Passed", detail="Fixture acceptance")
        (self.folder / "acceptance.json").write_text(json.dumps(record))
        return self.resume()

    def approve(self, state):
        decision = state["Promotion"]["ApprovalFingerprint"]
        self.api.comments = [{"body": f"TDAT approve {action} {HEAD} {decision}", "id": i,
                              "author_association": "OWNER", "user": {"login": "2HIK4"},
                              "updated_at": BEFORE}
                             for i, action in enumerate(("promote", "publish", "pages"), 1)]

    def test_stale_local_lifecycle_reconciles_existing_publication_and_reports_missing_evidence(self):
        self.plan["Live"]["LocalGates"] = {}
        result = self.resume()
        self.assertEqual(result["Publication"]["State"], "Published")
        self.assertEqual(result["Promotion"]["Merge"], MERGE)
        self.assertEqual(result["Next"]["Gate"], "Governance")
        self.assertIsNone(result["Receipt"])
        self.api.latest_override = 99
        self.assertIn("Latest Stable conflicts", self.resume()["Next"]["Reason"])

    def test_replay_resume_idempotency_and_final_receipt(self):
        unapproved = self.accept()
        self.assertEqual(unapproved["Next"]["Category"], "Authorization")
        self.approve(unapproved)
        result = self.resume()
        self.assertEqual(result["State"], "Complete", result["Next"])
        self.assertEqual(len(result["Receipt"]["Gates"]), 15)
        self.assertEqual(result["Runs"]["Runtime"]["Attempt"], 2)
        self.assertEqual(result["Runs"]["Windows"]["RunId"], result["Runs"]["Android"]["RunId"])
        self.assertNotEqual(result["Runs"]["Windows"]["JobId"], result["Runs"]["Android"]["JobId"])
        self.assertFalse(any("workflows/windows-ci.yml/runs" in path for path in self.api.requests))
        self.assertEqual(result["GitHubMutations"], 0)
        self.assertEqual(result["AutomaticWorkflowRetries"], 0)
        self.assertEqual(result, self.resume())
        self.assertEqual(len(result["Receipt"]["Fingerprint"]), 64)

    def test_owner_signing_handoff_and_continuation(self):
        self.api.android_waiting = True
        result = self.resume()
        self.assertEqual(result["State"], "AwaitingOwner")
        self.assertIn("android-signing", result["Next"]["Action"])
        self.plan["Live"]["KnownRuns"] = result["Runs"]
        self.api.android_waiting = False
        self.assertEqual(self.resume()["LastCompleted"], "Runtime")

    def test_duplicate_and_disappeared_runs_block_dispatch(self):
        self.api.duplicates.add("android-release.yml")
        result = self.resume()
        self.assertEqual(result["Next"]["Category"], "InconsistentState")
        self.assertIn("duplicate", result["Next"]["Reason"])
        self.api.duplicates.clear()
        self.plan["Live"]["KnownRuns"] = self.resume()["Runs"]
        self.api.missing_runs.add("android-release.yml")
        self.assertIn("disappeared", self.resume()["Next"]["Reason"])

    def test_failures_are_classified_and_no_retry_is_dispatched(self):
        self.api.runtime_failure = True
        result = self.resume()
        self.assertEqual(result["Next"]["Category"], "TransientService")
        self.assertEqual(result["AutomaticWorkflowRetries"], 0)
        self.assertEqual(live.classify("failure", "assertion: tests failed"), "SourceOrTest")
        self.assertEqual(live.classify("failure", "bad signature"), "SigningOrSecurity")
        self.assertEqual(live.classify("failure"), "Unknown")
        self.assertEqual(live.classify("timed_out"), "Infrastructure")
        self.assertEqual(live.classify("failure", "HTTP 403"), "Authorization")

    def test_failed_job_rerun_keeps_exact_successful_windows_attempt(self):
        self.api.android_attempt = 2
        for check in self.plan["Live"]["Signing"]["Checks"]:
            if check["Artifact"] in ANDROID and check["Kind"] == "Provenance":
                check["Invocation"] = check["Invocation"].replace("/attempts/1", "/attempts/2")
        result = self.resume()
        self.assertEqual(result["Runs"]["Windows"]["Attempt"], 1)
        self.assertEqual(result["Runs"]["Android"]["Attempt"], 2)
        self.assertEqual(result["LastCompleted"], "Runtime")

    def test_invalid_signing_binding_and_modified_digest_block(self):
        self.plan["Live"]["Signing"]["SourceCommit"] = OLD
        self.assertEqual(self.resume()["Next"]["Gate"], "Signing")
        self.plan["Live"]["Signing"]["SourceCommit"] = SOURCE
        self.plan["Live"]["Signing"]["Checks"][0]["Invocation"] = "https://example.invalid/"
        self.assertEqual(self.resume()["Next"]["Category"], "SigningOrSecurity")

    def test_protected_ci_required_and_approval_cannot_cover_changed_inputs(self):
        self.api.check_pass = False
        self.assertIsNone(self.resume()["Receipt"])
        self.api.check_pass = True
        self.approve(self.accept())
        (self.folder / "WindowsInstaller.json").write_text("changed")
        result = self.resume()
        self.assertIsNone(result["Receipt"])
        self.assertEqual(result["Next"]["Category"], "InconsistentState")

    def test_pending_pages_requires_separate_approval_before_environment_handoff(self):
        self.approve(self.accept())
        self.api.pages_waiting = True
        approval = self.api.comments.pop()
        self.assertEqual(self.resume()["Next"]["Category"], "Authorization")
        self.api.comments.append(approval)
        self.assertEqual(self.resume()["Next"]["Gate"], "Pages")
        self.assertEqual(self.resume()["Next"]["Category"], "OwnerAction")

    def test_publication_regression_preserves_previous_authoritative_identity(self):
        original = self.resume()["Publication"]
        self.plan["Live"]["KnownPublication"] = original
        self.api.releases[0]["draft"] = True
        result = self.resume()
        self.assertIn("now a draft", result["Next"]["Reason"])
        self.assertNotIn("Id", result["Publication"])
        self.assertEqual(self.resume(), result)

    def test_invalid_android_update_metadata_blocks(self):
        manifest = self.folder / "public/Todorbit-1.0.21-android-update.json"
        data = json.loads(manifest.read_bytes())
        data["versionCode"] -= 1
        manifest.write_text(json.dumps(data))
        self.assertEqual(self.resume()["Next"]["Category"], "SigningOrSecurity")

    def test_partial_draft_and_publication_conflicts(self):
        self.api.releases[0]["draft"] = True
        self.api.releases[0]["assets"].pop()
        result = self.accept()
        self.assertEqual(result["State"], "AwaitingOwner")
        self.assertEqual(len(result["Publication"]["Missing"]), 1)
        self.assertEqual(result["GitHubMutations"], 0)
        self.api.releases[0]["draft"] = False
        self.assertEqual(self.resume()["Next"]["Category"], "InconsistentState")
        self.api.tag_commit = OLD
        self.assertIn("conflicts", self.resume()["Next"]["Reason"])


class TestLiveReleaseLauncher(TdatFixture):
    def prepare_candidate(self):
        (self.repo / "pubspec.yaml").write_text("version: 1.0.21+58\n")
        (self.repo / "docs").mkdir()
        (self.repo / "docs/v1.md").write_text("Release notes\n")
        self.git("add", ".")
        self.git("-c", "user.name=TDAT fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "Candidate")
        return ("-UpdateVersion", "1.0.21", "-UpdateBuild", "58",
                   "-BaselineRef", "v1.0.20", "-ReleaseNotesPath", "docs/v1.md")

    def test_initiation_adopts_existing_identity(self):
        options = self.prepare_candidate()
        first = self.dev("release", "initiate", "Stable", *options)
        repeated = self.dev("release", "initiate", "Stable", *options)
        self.assertEqual(first, repeated)
        result = self.dev("release", "status", first["ReleaseId"])
        self.assertEqual(result, first)
        subprocess_result = self.run_ps(
            f"$p = Get-Content '.buildlog/tdat/releases/{first['ReleaseId']}.json' -Raw | ConvertFrom-Json; "
            "$p.Execution.Mode"
        )
        self.assertEqual(subprocess_result.strip(), "Simulation")


    def test_resume_persists_observations_across_processes_and_preserves_last_known_run(self):
        observer = self.repo / "tools/dev/release_live.py"
        observer.write_text(
            "import json, pathlib, sys\n"
            "plan = json.loads(pathlib.Path(sys.argv[1]).read_bytes())\n"
            "seen = plan['Live']['KnownRuns'].get('Windows')\n"
            "observed = {} if seen else {'Windows': {'RunId': 49001153693, 'Attempt': 1}}\n"
            f"head = sys.argv[3] if len(sys.argv) == 4 else None\n"
            f"promotion = {{'Number': 64, 'Head': head, 'State': 'open'}} if head in ({HEAD!r}, {MERGE!r}) else None\n"
            f"approvals = {{'promote': {{'At': 'fixture'}}}} if head == {MERGE!r} else {{}}\n"
            "print(json.dumps({'State': 'Blocked', 'Runs': observed, 'Gates': [], "
            "'Promotion': promotion, 'Approvals': approvals, "
            "'Next': {'Category': 'Infrastructure' if seen else 'MissingPrerequisite'}}))\n"
        )
        initial = self.dev("release", "initiate", "Stable", *self.prepare_candidate())
        first = self.dev("release", "resume", initial["ReleaseId"], "-PullRequest", "99",
                         "-PromotionHead", OLD, code=3)
        self.assertEqual(first["Runs"]["Windows"]["RunId"], 49001153693)
        second = self.dev("release", "resume", initial["ReleaseId"], "-PullRequest", "64",
                          "-PromotionHead", HEAD, code=3)
        self.assertEqual(second["Next"]["Category"], "Infrastructure")
        status = self.dev("release", "report", initial["ReleaseId"], "-Detailed")
        self.assertEqual(status["KnownRuns"]["Windows"]["RunId"], 49001153693)
        self.assertEqual(status["History"][0]["Snapshot"]["Runs"]["Windows"]["RunId"], 49001153693)

        wrong = self.dev("release", "resume", initial["ReleaseId"], "-PullRequest", "64",
                         "-PromotionHead", OLD, "-ExpectedRevision", str(status["Revision"]), code=3)
        self.assertIsNone(wrong["Promotion"])
        corrected = self.dev("release", "resume", initial["ReleaseId"], "-PullRequest", "64",
                             "-PromotionHead", MERGE, "-ExpectedRevision", str(wrong["Revision"]), code=3)
        self.assertEqual(corrected["Promotion"]["Head"], MERGE)
        lost = self.dev("release", "resume", initial["ReleaseId"], code=3)
        rejected = self.dev("release", "resume", initial["ReleaseId"], "-PullRequest", "64",
                            "-PromotionHead", HEAD, "-ExpectedRevision", str(lost["Revision"]), code=1)
        self.assertIn("unapproved PR", rejected["Message"])
