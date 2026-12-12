"""Owner-only Stable PR promotion using the reviewed TDAT checkout and one durable ledger."""

import argparse
from contextlib import closing
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import urllib.request

if __package__:
    from . import release_authorization as approval
else:
    import release_authorization as approval


ROOT = Path(__file__).resolve().parents[2]
REPO = "repos/" + approval.REPOSITORY
EXPERIMENTAL = "feature/todorbit-beta27-refinement"
STABLE_PROTECTION = 28308507
CI_GATE = {"context": "CI Gate", "integration_id": 15368}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def github(token, path, *, data=None):
    headers = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
               "User-Agent": "Todorbit-TDAT", "X-GitHub-Api-Version": "2022-11-28"}
    body = approval.canonical(data) if data is not None else None
    if body is not None:
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request("https://api.github.com/" + path, data=body, headers=headers,
                                     method="PUT" if body is not None else "GET")
    # A merge request is sent once, with no redirects, retries or automatic fallback.
    with urllib.request.build_opener(NoRedirect()).open(request, timeout=30) as response:
        return json.load(response)


def check_protection(read, app_id):
    rules = read(f"{REPO}/rules/branches/main?per_page=100")
    by_type = {rule["type"]: rule for rule in rules if rule["ruleset_id"] == STABLE_PROTECTION}
    required = by_type.get("required_status_checks", {}).get("parameters", {})
    if not ({"deletion", "non_fast_forward", "pull_request", "required_status_checks"} <= by_type.keys()
            and required.get("strict_required_status_checks_policy") is True
            and required.get("do_not_enforce_on_create") is False
            and CI_GATE in required.get("required_status_checks", [])
            and "merge" in by_type["pull_request"]["parameters"].get("allowed_merge_methods", [])):
        raise approval.Rejected("Stable must retain its strict protected PR and CI Gate requirements.")
    primary = read(f"{REPO}/rulesets/{STABLE_PROTECTION}")
    if primary.get("enforcement") != "active" or primary.get("bypass_actors") != []:
        raise approval.Rejected("The Stable PR and CI ruleset must have a visible, empty bypass list.")
    updates = {rule["ruleset_id"] for rule in rules if rule["type"] == "update"}
    if len(updates) != 1 or STABLE_PROTECTION in updates:
        raise approval.Rejected("Stable needs a separate, exclusive update restriction.")
    restriction = read(f"{REPO}/rulesets/{next(iter(updates))}")
    if (restriction.get("enforcement") != "active" or restriction.get("target") != "branch"
            or restriction.get("conditions") != {"ref_name": {"include": ["refs/heads/main"], "exclude": []}}
            or restriction.get("rules") != [
                {"type": "update", "parameters": {"update_allows_fetch_and_merge": False}}
            ]
            or restriction.get("bypass_actors") != [
                {"actor_id": app_id, "actor_type": "Integration", "bypass_mode": "pull_request"}
            ]):
        raise approval.Rejected("Only the owner-managed promotion App may update Stable through a PR.")


def check_target(read, payload):
    stable = read(f"{REPO}/branches/main")
    candidate = read(f"{REPO}/branches/feature%2Ftodorbit-beta27-refinement")
    pr = read(f"{REPO}/pulls/{payload['pullRequest']}")
    base, head = pr["base"], pr["head"]
    if (stable["protected"] is not True or candidate["protected"] is not True
            or stable["commit"]["sha"] != payload["expectedStableHead"]
            or candidate["commit"]["sha"] != payload["candidateHead"]
            or base["repo"]["full_name"] != approval.REPOSITORY or head["repo"]["full_name"] != approval.REPOSITORY
            or (base["ref"], base["sha"]) != ("main", payload["expectedStableHead"])
            or (head["ref"], head["sha"]) != (EXPERIMENTAL, payload["candidateHead"])
            or pr["state"] != "open" or pr["draft"] is not False or pr["merged"] is not False
            or pr["mergeable"] is not True or pr["mergeable_state"] != "clean"):
        raise approval.Rejected("The open Stable PR, protected refs or GitHub merge requirements changed.")
    comparison = read(f"{REPO}/compare/{payload['expectedStableHead']}...{payload['candidateHead']}")
    if comparison.get("status") != "ahead":
        raise approval.Rejected("The reviewed Experimental candidate must contain the exact Stable base.")


def reconcile(ledger, read, expected_nonce=None):
    with closing(approval.open_ledger(ledger)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        select = "SELECT nonce, payload, merge_sha, closed_unmerged FROM promotion_attempts"
        if expected_nonce is None:
            row = db.execute(select + " WHERE merge_sha IS NULL AND closed_unmerged = 0").fetchone()
        else:
            row = db.execute(select + " WHERE nonce = ?", (expected_nonce,)).fetchone()
        if row is None:
            return {"status": "no-pending-promotion"}
        nonce, raw, recorded, closed = row
        if recorded:
            return {"status": "merged", "nonce": nonce, "mergeCommit": recorded}
        if closed:
            return {"status": "closed-unmerged", "nonce": nonce}
        payload = approval.parse_document(raw)
        pr = read(f"{REPO}/pulls/{payload['pullRequest']}")
        stable = read(f"{REPO}/branches/main")
        if (pr.get("state") == "closed" and pr.get("merged") is False and pr.get("closed_at")
                and pr["base"]["repo"]["full_name"] == approval.REPOSITORY and pr["base"]["ref"] == "main"
                and stable["commit"]["sha"] == payload["expectedStableHead"]):
            db.execute("UPDATE promotion_attempts SET closed_unmerged = 1 WHERE nonce = ? AND merge_sha IS NULL",
                       (nonce,))
            return {"status": "closed-unmerged", "nonce": nonce}
        merge_sha = pr.get("merge_commit_sha")
        if pr.get("merged") is not True or not approval.is_hex(merge_sha, 40):
            raise approval.Rejected("Reserved outcome is unresolved. No merge will be resent.")
        merged = read(f"{REPO}/git/commits/{merge_sha}")
        candidate = read(f"{REPO}/git/commits/{payload['candidateHead']}")
        if ([parent["sha"] for parent in merged["parents"]] !=
                [payload["expectedStableHead"], payload["candidateHead"]]
                or merged["tree"]["sha"] != candidate["tree"]["sha"] or stable["commit"]["sha"] != merge_sha):
            raise approval.Rejected("Observed merge differs from the reserved promotion. Keep the reservation for investigation.")
        db.execute("UPDATE promotion_attempts SET merge_sha = ? WHERE nonce = ? AND merge_sha IS NULL",
                   (merge_sha, nonce))
    return {"status": "merged", "nonce": nonce, "mergeCommit": merge_sha}


def send_reserved_merge(ledger, read, merge, app_id, nonce, payload_raw, payload):
    with closing(approval.open_ledger(ledger)) as db, db:
        # Reconciliation cannot release this reservation during the checks or the one network write.
        db.execute("BEGIN IMMEDIATE")
        row = db.execute("SELECT payload FROM promotion_attempts WHERE nonce = ? AND merge_sha IS NULL "
                         "AND closed_unmerged = 0", (nonce,)).fetchone()
        if row != (payload_raw,):
            raise approval.Rejected("The reservation is no longer pending. No merge was sent.")
        check_protection(read, app_id)
        check_target(read, payload)
        merge(payload["pullRequest"], {"sha": payload["candidateHead"], "merge_method": "merge"})


def promote(ledger, read, merge, app_id, context, payload_raw, evidence, request, signature, key, fingerprint):
    payload = approval.parse_document(payload_raw)
    if (payload.get("repository") != approval.REPOSITORY or payload.get("branch") != "main"
            or payload.get("candidateHead") != context["source"]
            or not approval.is_hex(payload.get("expectedStableHead"), 40)
            or type(payload.get("pullRequest")) is not int or payload["pullRequest"] <= 0):
        raise approval.Rejected("The approved payload must identify an exact Todorbit Stable PR.")
    check_protection(read, app_id)
    check_target(read, payload)
    reservation = approval.reserve(ledger, context, evidence, request, signature, key, fingerprint,
                                   promotion=payload_raw)
    # The sole Stable writer is confined to this executor and its single pending reservation.
    # Keep the reservation on every failure, including a lost response after a successful merge.
    send_reserved_merge(ledger, read, merge, app_id, reservation["nonce"], payload_raw, payload)
    return reconcile(ledger, read, reservation["nonce"])


def tdat_report(plan, action, *extra, allowed_exit=0):
    env = os.environ.copy()
    for name in ("TDAT_PROMOTION_TOKEN", "TDAT_RULES_TOKEN"):
        for key in tuple(env):
            if key.upper() == name:
                del env[key]
    result = subprocess.run([str(ROOT / "dev.cmd"), "release", action, plan, *extra, "-Json"], cwd=ROOT,
                            env=env, capture_output=True, timeout=600, check=False)
    if result.returncode != allowed_exit:
        raise approval.Rejected(f"Fresh TDAT {action} did not return the expected result.")
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ledger", type=Path, required=True)
    parser.add_argument("--app-id", type=int, required=True)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("reconcile")
    for name in ("context", "promote"):
        sub = commands.add_parser(name)
        sub.add_argument("plan")
        for field in ("payload", "compatibility", "compatibility_signature"):
            sub.add_argument(field, type=Path)
        if name == "context":
            sub.add_argument("output", type=Path)
        else:
            sub.add_argument("approval", type=Path)
            sub.add_argument("approval_signature", type=Path)
    args = parser.parse_args()
    try:
        if args.app_id <= 0:
            raise approval.Rejected("Select the dedicated promotion GitHub App ID.")
        audit_token = os.environ["TDAT_RULES_TOKEN"]

        def read(path):
            return github(audit_token, path)

        policy = json.loads(Path(__file__).with_name("release_policy.json").read_bytes())
        fingerprint = policy["OwnerApprovalFingerprint"]
        key = approval.normalize_key(policy["OwnerApprovalPublicKey"], fingerprint)
        with closing(approval.open_ledger(args.ledger)) as db:
            approval.read_authority(db, key, fingerprint)
        if args.command == "reconcile":
            print(json.dumps(reconcile(args.ledger, read)))
            return 0
        if not re.fullmatch(r"release-[0-9]{8}-[0-9]{6}-[0-9a-f]{8}", args.plan):
            raise approval.Rejected("Invalid TDAT plan ID.")
        payload_raw = approval.read_limited(args.payload)
        evidence = tuple(approval.read_limited(path) for path in (args.compatibility, args.compatibility_signature))
        # The owner runs this from the independently reviewed, access-controlled checkout.
        request = tdat_report(args.plan, "approval-request", "-Operation", "StablePromotion", allowed_exit=3)
        signing = tdat_report(args.plan, "verify-signing")
        preflight = tdat_report(args.plan, "preflight")
        context = approval.prepare_context(json.loads(request), signing, preflight, payload_raw,
                                           evidence, key, policy["ApprovedAndroidSignerSha256"])
        if args.command == "context":
            check_protection(read, args.app_id)
            check_target(read, approval.parse_document(payload_raw))
            approval.write_new(args.output, approval.canonical(context))
        else:
            token = os.environ["TDAT_PROMOTION_TOKEN"]
            if not token.startswith("ghs_") or token == audit_token:
                raise approval.Rejected("Supply the separate promotion App installation token on the owner executor.")

            def merge(number, data):
                return github(token, f"{REPO}/pulls/{number}/merge", data=data)

            result = promote(args.ledger, read, merge, args.app_id, context, payload_raw, evidence,
                             approval.read_limited(args.approval), approval.read_limited(args.approval_signature),
                             key, fingerprint)
            print(json.dumps(result))
        return 0
    except (ValueError, KeyError, TypeError, OSError, sqlite3.Error, subprocess.SubprocessError) as error:
        print(f"BLOCKED — {error}" if isinstance(error, approval.Rejected)
              else "BLOCKED — Protected promotion could not be verified. Inspect the ledger with reconcile before any further action.")
        return 3


if __name__ == "__main__":
    raise SystemExit(main())
