"""Read-only GitHub reconciliation for the live section of a TDAT release plan."""
from argparse import Namespace
from datetime import datetime, timezone
from hashlib import sha1, sha256
from importlib.util import module_from_spec, spec_from_file_location
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from urllib.parse import urlencode

REPO = "2HIK4/Todorbit"
WEB = f"https://github.com/{REPO}"
SOURCE_BRANCH = "feature/todorbit-beta27-refinement"
SHA = re.compile(r"[0-9a-f]{40}\Z")
DIGEST = re.compile(r"[0-9a-f]{64}\Z")
TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+(?:-[a-z0-9]+(?:[.-][a-z0-9]+)*)?\Z")


class Blocked(Exception):
    def __init__(self, category, message):
        super().__init__(message)
        self.category = category


def fingerprint(value):
    return sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def classify(status, diagnostic=""):
    if re.search(r"HTTP (?:429|50[0234])\b|Too Many Requests", diagnostic, re.I):
        return "TransientService"
    if status == "timed_out" or re.search(r"failed to start dart development service|runner lost", diagnostic, re.I):
        return "Infrastructure"
    if status == "waiting":
        return "OwnerAction"
    if status == "action_required" or re.search(r"HTTP (?:401|403)\b", diagnostic):
        return "Authorization"
    if re.search(r"signature|attestation|provenance|checksum", diagnostic, re.I):
        return "SigningOrSecurity"
    if re.search(r"assertion|tests? failed|failed tests?|expect\(", diagnostic, re.I):
        return "SourceOrTest"
    return "Unknown"


class GitHub:
    def __init__(self):
        self.deadline = time.monotonic() + 95
        self.requests = 0

    def get(self, path, *, missing=False, **query):
        self.requests += 1
        remaining = self.deadline - time.monotonic()
        if remaining <= 0:
            raise Blocked("Infrastructure", "The bounded GitHub observation window expired. Resume to refresh.")
        endpoint = f"repos/{REPO}" + (f"/{path}" if path else "")
        if query:
            endpoint += "?" + urlencode(query)
        try:
            result = subprocess.run(
                ["gh.exe", "api", "--hostname", "github.com", "--method", "GET", endpoint],
                capture_output=True, encoding="utf-8", errors="replace",
                timeout=min(remaining, 15), env={**os.environ, "GH_PROMPT_DISABLED": "1", "GIT_TERMINAL_PROMPT": "0"},
            )
        except FileNotFoundError as error:
            raise Blocked("MissingPrerequisite", "Install GitHub CLI (gh.exe).") from error
        except subprocess.TimeoutExpired as error:
            raise Blocked("Infrastructure", "A bounded GitHub read timed out. Resume to refresh.") from error
        if result.returncode:
            if missing and re.search(r"HTTP 404\b", result.stderr):
                return None
            reason = classify("", result.stderr)
            raise Blocked(reason, f"GitHub could not verify {path}. Resolve access or service availability and resume.")
        return json.loads(result.stdout)

    def pages(self, path, key=None, **query):
        items = []
        for page in range(1, 6):
            data = self.get(path, per_page=100, page=page, **query)
            batch = data[key] if key else data
            if not isinstance(batch, list):
                raise Blocked("InconsistentState", f"Unexpected response shape for {path}.")
            items.extend(batch)
            if len(batch) < 100:
                if key and data.get("total_count", len(items)) > len(items):
                    raise Blocked("InconsistentState", f"Incomplete GitHub results for {path}.")
                return items
        raise Blocked("InconsistentState", f"Too many results to establish unique identity for {path}.")

    def tag(self, tag):
        ref = self.get(f"git/ref/tags/{tag}", missing=True)
        if ref is None:
            return None
        obj = ref["object"]
        for _ in range(4):
            if not SHA.fullmatch(obj["sha"]):
                break
            if obj["type"] == "commit":
                return obj["sha"]
            if obj["type"] != "tag":
                break
            obj = self.get(f"git/tags/{obj['sha']}")["object"]
        raise Blocked("InconsistentState", f"Cannot resolve the commit for {tag}.")


def exact_run(api, workflow, source, branch, title, job, previous, environment=None, required_job=None):
    path = f".github/workflows/{workflow}"
    location = f"actions/workflows/{workflow}/runs"
    runs = api.pages(location, "workflow_runs", event="workflow_dispatch", head_sha=source, branch=branch)
    matches = [
        r for r in runs if r.get("head_sha") == source and r.get("head_branch") == branch
        and r.get("path") == path and r.get("event") == "workflow_dispatch"
        and (r.get("head_repository") or {}).get("full_name", "").lower() == REPO.lower()
    ]
    selected = [r for r in matches if r.get("display_title") == title]
    if len(selected) > 1 or (not selected and matches):
        raise Blocked("InconsistentState", f"{workflow} has duplicate or unbound exact-source runs. Inspect existing runs before any dispatch.")
    if not selected:
        if previous.get("RunId"):
            raise Blocked("InconsistentState", f"The previously observed {workflow} run disappeared. Investigate before any dispatch.")
        return None

    run = selected[0]
    number, attempt = int(run["id"]), int(run["run_attempt"])
    if number <= 0 or attempt <= 0 or previous.get("RunId", number) != number or attempt < previous.get("RunAttempt", previous.get("Attempt", 1)):
        raise Blocked("InconsistentState", f"{workflow} run identity or attempt changed unexpectedly.")
    result = {"RunId": number, "RunAttempt": attempt, "Attempt": attempt, "Workflow": path, "Source": source,
              "Inputs": title, "Url": f"{WEB}/actions/runs/{number}", "Status": "Waiting"}
    if run["status"] != "completed":
        if environment and run["status"] in ("waiting", "pending", "in_progress"):
            pending = api.get(f"actions/runs/{number}/pending_deployments")
            if any(item["environment"]["name"] == environment for item in pending):
                result.update(Status="OwnerAction", Failure="OwnerAction", Environment=environment)
        return result

    history = api.pages(f"actions/runs/{number}/jobs", "jobs", filter="all")
    jobs = {}
    for entry in history:
        job_attempt = entry["run_attempt"]
        if type(job_attempt) is not int or not 1 <= job_attempt <= attempt:
            raise Blocked("InconsistentState", f"Invalid job attempt metadata for {workflow}.")
        newest = jobs.get(entry["name"])
        if newest and newest["run_attempt"] == job_attempt:
            raise Blocked("InconsistentState", f"Duplicate job identity within a {workflow} attempt.")
        if not newest or job_attempt > newest["run_attempt"]:
            jobs[entry["name"]] = entry
    expected = jobs.get(job, {})
    required = jobs.get(required_job, {})
    if (run["conclusion"] == "success" and expected.get("conclusion") == "success"
            and (required_job is None or required.get("conclusion") == "success")):
        result.update(Status="Passed", JobId=expected["id"], Attempt=expected["run_attempt"])
        if required_job:
            result.update(RequiredJobId=required["id"], RequiredJobAttempt=required["run_attempt"])
        return result

    failed = [item for item in jobs.values() if item["conclusion"] not in ("success", "skipped")]
    diagnostics = " ".join(step["name"] for item in failed for step in item.get("steps", [])
                           if step["conclusion"] == "failure")
    category = classify(run["conclusion"], diagnostics)
    result.update(Status="Failed", Failure=category, FailedJobs=[item["id"] for item in failed],
                  ObservedRetries=max(0, attempt - 1),
                  Recovery=("Review the log and use at most one same-run failed-jobs retry if repository policy permits."
                            if category in ("Infrastructure", "TransientService") and attempt == 1 else
                            "Inspect the failed job. Preserve the existing run and resolve the cause before continuing."))
    return result


def report_gate(name, status, detail, **evidence):
    return {"Gate": name, "Status": status, "Detail": detail, **evidence}


def required_checks(api, branch, sha):
    rules = api.pages(f"rules/branches/{branch}")
    required = [check for rule in rules if rule["type"] == "required_status_checks"
                for check in rule["parameters"]["required_status_checks"]]
    if not any(check["context"] == "CI Gate" and check.get("integration_id") for check in required):
        raise Blocked("InconsistentState", f"Cannot verify the protected CI Gate rule on {branch}.")
    checks = api.pages(f"commits/{sha}/check-runs", "check_runs", filter="latest")
    return all(
        len(matches := [run for run in checks if run["name"] == rule["context"]
                        and (rule.get("integration_id") is None or run["app"]["id"] == rule["integration_id"])]) == 1
        and matches[0]["head_sha"] == sha and matches[0]["conclusion"] == "success"
        for rule in required
    )


def file_hash(path):
    digest = sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def local_file(root, name):
    if not re.fullmatch(r"[a-zA-Z0-9_.+-]+", name) or name in (".", ".."):
        raise Blocked("InconsistentState", "Release filenames must be single, canonical path components.")
    path = root / name
    if path.resolve() != path or not path.is_file():
        raise Blocked("MissingPrerequisite", f"Stage {name} under {root.name}.")
    return path


def package_names(version):
    prefix = f"Todorbit-{version}"
    windows = [f"{prefix}-win-x64-{suffix}" for suffix in ("setup.exe", "portable.zip")]
    android = [f"{prefix}-android-{arch}.apk" for arch in ("arm64", "universal", "x64")]
    return windows, android


def asset_identity(asset):
    size, digest = asset.get("size"), asset.get("digest", "")
    if (asset.get("state") != "uploaded" or type(size) is not int or size < 1
            or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest or "")):
        raise Blocked("InconsistentState", f"GitHub has incomplete upload metadata for {asset.get('name')}.")
    return {"Size": size, "Sha256": digest[7:]}


def compare_assets(release, expected):
    actual = {}
    for asset in release["assets"]:
        name = asset["name"]
        if name not in expected or name in actual:
            raise Blocked("InconsistentState", f"Unexpected or duplicate GitHub release asset {name}.")
        actual[name] = asset_identity(asset)
        if actual[name] != expected[name]:
            raise Blocked("InconsistentState", f"GitHub asset {name} differs from the reviewed bytes.")
    return sorted(expected.keys() - actual.keys())


def local_publication(folder, version, signing, runs):
    windows, android = package_names(version)
    prefix = f"Todorbit-{version}"
    manifests = {f"{prefix}-SHA256SUMS.txt": windows, "ANDROID-SHA256SUMS.txt": android}
    members = windows + android + list(manifests) + [
        "ANDROID-RELEASE-NOTES.md", f"{prefix}-sbom.spdx.json",
        f"{prefix}-android-sbom.spdx.json", f"{prefix}-android-update.json",
        *(f"{name}.sha256" for name in windows),
    ]
    directory = folder / "public"
    if directory.resolve() != directory or not directory.is_dir():
        raise Blocked("MissingPrerequisite", "Stage the normalized GitHub release files in the plan's public directory.")
    if set(path.name for path in directory.iterdir()) != set(members):
        raise Blocked("MissingPrerequisite", "The public directory must contain exactly the release download files and metadata.")
    assets = {}
    checks = [item for item in signing["Checks"] if item["Status"] == "PASS"]
    for name in members:
        path = local_file(directory, name)
        assets[name] = {"Size": path.stat().st_size, "Sha256": file_hash(path)}
        if not assets[name]["Size"]:
            raise Blocked("SigningOrSecurity", f"Empty public release file {name}.")
        if name in windows + android:
            platform = "Windows" if name in windows else "Android"
            required = {"Provenance"} if platform == "Windows" else {"Provenance", "ApkSignature"}
            aliases = [name, name.replace("-win-x64", f"+{signing['Build']}-win-x64")]
            run = runs[platform]
            invocation = f"{WEB}/actions/runs/{run['RunId']}/attempts/{run['Attempt']}"
            actual = {item["Kind"] for item in checks if item["Sha256"] == assets[name]["Sha256"]
                      and item["Artifact"] in aliases
                      and (item["Kind"] != "Provenance" or item.get("Invocation") == invocation)}
            if not required <= actual:
                raise Blocked("SigningOrSecurity", f"{name} does not match verified candidate bytes and required signing checks.")
    for manifest, names in {**manifests, **{f"{name}.sha256": [name] for name in windows}}.items():
        entries = [line.split(maxsplit=1) for line in (directory / manifest).read_text(encoding="utf-8-sig").splitlines() if line.strip()]
        if entries != [] and all(len(parts) == 2 for parts in entries):
            values = {name.strip().lstrip("*"): digest.lower() for digest, name in entries}
            if len(entries) == len(names) and values == {name: assets[name]["Sha256"] for name in names}:
                continue
        raise Blocked("SigningOrSecurity", f"{manifest} disagrees with the expected public download inventory.")
    metadata = json.loads((directory / f"{prefix}-android-update.json").read_bytes())
    identity = (metadata["formatVersion"], metadata["packageName"], metadata["versionName"],
                metadata["versionCode"], metadata["minSdk"])
    entries = metadata["apks"]
    abis = {"arm64": ["arm64-v8a"], "universal": ["arm64-v8a", "x86_64"], "x64": ["x86_64"]}
    expected = {name: (assets[name]["Size"], assets[name]["Sha256"],
                       abis[name.rsplit("-", 1)[1][:-4]]) for name in android}
    actual = {item["name"]: (item["size"], item["sha256"], item["abis"]) for item in entries}
    if identity != (1, "io.github.hik4.todorbit", version, signing["Build"], 26) or len(entries) != len(expected) or actual != expected:
        raise Blocked("SigningOrSecurity", "Android update metadata differs from the verified package set.")
    return assets


def acceptance_template(identity, assets, baseline, runtime):
    return {"schemaVersion": 1, "identity": identity, "baseline": baseline, "assets": assets,
            "androidRun": runtime["RunId"], "androidAttempt": runtime["Attempt"],
            "receipts": [{"scope": scope, "file": "", "sha256": "", "result": "", "detail": ""}
                         for scope in ("WindowsPortableUpgrade", "WindowsInstaller", "PlatformAcceptance", "MigrationDisposition")]}


def stage_acceptance(folder, template):
    path = local_file(folder, "acceptance.json")
    if path.stat().st_size > 128 * 1024:
        raise Blocked("InconsistentState", "The acceptance record exceeds its metadata size limit.")
    data = path.read_bytes()
    record = json.loads(data)
    binding = {key: value for key, value in template.items() if key != "receipts"}
    if any(record.get(key) != value for key, value in binding.items()):
        raise Blocked("InconsistentState", "Acceptance evidence is stale for the candidate, baseline or Android run attempt.")
    if {item.get("scope") for item in record.get("receipts", [])} != {
        "WindowsPortableUpgrade", "WindowsInstaller", "PlatformAcceptance", "MigrationDisposition"
    } or len(record["receipts"]) != 4:
        raise Blocked("MissingPrerequisite", "Record Windows portable, installer, platform and migration evidence in acceptance.json.")
    for item in record["receipts"]:
        allowed = {"Passed", "SameSchema"} if item["scope"] == "MigrationDisposition" else {"Passed"}
        if item.get("result") not in allowed or not item.get("detail", "").strip():
            raise Blocked("MissingPrerequisite", f"Record the observed passing result or applicable migration disposition for {item['scope']}.")
        receipt = local_file(folder, item["file"])
        if item.get("sha256") != file_hash(receipt):
            raise Blocked("InconsistentState", f"The reviewed evidence for {item['scope']} changed.")
    return sha256(data).hexdigest()


def approvals(api, number, head, review_hash):
    comments = api.pages(f"issues/{number}/comments")
    approved = {}
    for operation in ("promote", "publish", "pages"):
        body = f"TDAT approve {operation} {head} {review_hash}"
        matches = [comment for comment in comments if comment.get("body", "").strip() == body
                   and comment.get("author_association") == "OWNER"
                   and (comment.get("user") or {}).get("login", "").casefold() == REPO.split("/")[0].casefold()]
        if matches:
            comment = min(matches, key=lambda item: item["updated_at"])
            approved[operation] = {"Url": f"{WEB}/pull/{number}#issuecomment-{int(comment['id'])}",
                                   "At": comment["updated_at"]}
    return approved


def load_feed_tools(root):
    spec = spec_from_file_location("todorbit_update_feed", root / "tools/update-feed.py")
    feed = module_from_spec(spec)
    spec.loader.exec_module(feed)
    return feed


def verify_candidate_feed(root, api, head, version, build, source, assets):
    import base64
    feed = load_feed_tools(root)
    key = api.get("actions/variables/TODORBIT_PUBLIC_UPDATE_KEY")["value"]
    blob = api.get("contents/website/dist/updates/feed.json", ref=head, missing=True)
    if not blob:
        raise Blocked("OwnerAction", "The promotion head needs the offline-signed candidate feed.")
    try:
        raw = base64.b64decode(blob["content"])
        envelope = feed.verify_envelope(raw, feed.find_openssl(), key)
        release = feed.check_public_payload(envelope, datetime.now(timezone.utc))
    except (ValueError, subprocess.CalledProcessError) as error:
        raise Blocked("SigningOrSecurity", "The candidate feed failed signature, validity or payload verification.") from error
    if not release or (release["version"], release["build"], release["commit"]) != (version, build, source):
        raise Blocked("OwnerAction", "The promotion head still serves a signed feed for a different version, build or source.")
    if any(assets.get(item["url"].rsplit("/", 1)[-1]) != {"Sha256": item["sha256"], "Size": item["size"]}
           for item in release["packages"]):
        raise Blocked("SigningOrSecurity", "The signed feed digests differ from the reviewed release assets.")
    previous_raw, previous, _ = feed.read_live_public_feed(Namespace(public_key=key, openssl=feed.find_openssl()))
    if envelope["sequence"] < previous["sequence"] or (envelope["sequence"] == previous["sequence"] and raw != previous_raw):
        raise Blocked("SigningOrSecurity", "The candidate feed does not advance or exactly match the live sequence.")
    return sha256(raw).hexdigest()


def verify_live_site(root, api, merge, feed_sha, version, source, assets):
    feed = load_feed_tools(root)
    public_key = api.get("actions/variables/TODORBIT_PUBLIC_UPDATE_KEY")["value"]
    data, document, release = feed.read_live_public_feed(
        Namespace(public_key=public_key, openssl=feed.find_openssl())
    )
    if (sha256(data).hexdigest() != feed_sha or not release or release["commit"] != source
            or release["version"] != version):
        raise Blocked("SigningOrSecurity", "Anonymous Pages feed differs from the approved promotion.")
    feed.check_public_payload(document, datetime.now(timezone.utc))
    feed.check_published_assets(release)
    spec = spec_from_file_location("todorbit_verify_live", root / "website/verify_live.py")
    website = module_from_spec(spec)
    spec.loader.exec_module(website)
    base = website.BASE
    pages = {}
    for name in ("index.html", "privacy.html", "terms.html"):
        git_blob = api.get(f"contents/website/dist/{name}", ref=merge)["sha"]
        content = feed.read_https(base + name, 2 * 1024 * 1024)
        from hashlib import sha1
        blob = sha1(f"blob {len(content)}\0".encode() + content, usedforsecurity=False).hexdigest()
        if blob != git_blob:
            raise Blocked("InconsistentState", f"Anonymous Pages {name} differs from the approved deployment commit.")
        pages[name] = sha256(content).hexdigest()
        if name == "index.html":
            links = website.Links()
            links.feed(content.decode("utf-8"))
            release_url = f"{WEB}/releases"
            windows, android = package_names(version)
            required = {f"{release_url}/tag/v{version}"}
            for filename in [*windows, next(name for name in android if "-universal." in name),
                             f"Todorbit-{version}-SHA256SUMS.txt", "ANDROID-SHA256SUMS.txt"]:
                required.add(f"{release_url}/download/v{version}/{filename}")
            if not required <= links.external:
                raise Blocked("InconsistentState", "Anonymous Pages does not link to the reviewed release and downloads.")
    for name in (f"Todorbit-{version}-SHA256SUMS.txt", "ANDROID-SHA256SUMS.txt"):
        content = website.request(f"{WEB}/releases/download/v{version}/{name}")
        if {"Size": len(content), "Sha256": sha256(content).hexdigest()} != assets[name]:
            raise Blocked("SigningOrSecurity", f"The anonymous checksum manifest {name} differs from the reviewed bytes.")
    return {"FeedSha256": feed_sha, "Sequence": document["sequence"], "Url": base, "Pages": pages}


def snapshot(plan, api, folder, root):
    inputs = plan["Live"]["Inputs"]
    previous = {"Runs": plan["Live"].get("KnownRuns", {}), "Baseline": plan["Live"].get("Baseline"),
                "Publication": plan["Live"].get("KnownPublication")}
    source, version, track = (plan[key] for key in ("SourceCommit", "Version", "Track"))
    build = plan["Build"]
    tag = f"v{version}"
    identity = {"Source": source, "Version": version, "Build": build, "Track": track, "Inputs": inputs}
    gates, runs = [], {}
    state = {"Identity": identity, "Gates": gates, "Runs": runs, "State": "Blocked",
             "Next": None, "LastCompleted": None, "Receipt": None,
             "GitHubMutations": 0, "AutomaticWorkflowRetries": 0}

    def passed(name, detail, **evidence):
        gates.append(report_gate(name, "Passed", detail, **evidence))
        state["LastCompleted"] = name

    def stop(gate, category, reason, action, expected, url=None):
        gates.append(report_gate(gate, "Blocked", reason, Category=category))
        state["State"] = {"OwnerAction": "AwaitingOwner", "Running": "Waiting", "Waiting": "Waiting"}.get(category, "Blocked")
        state["Next"] = {"Gate": gate, "Category": category, "Reason": reason, "Action": action,
                         "Expected": expected, "Url": url, "Resume": f".\\dev.cmd release resume {plan['Id']}"}
        return state

    def observe(key, *args, **kwargs):
        runs[key] = run = exact_run(api, *args, previous=previous.get("Runs", {}).get(key) or {}, **kwargs)
        return run

    smart = str(inputs["SmartImport"]).lower()
    try:
        if not SHA.fullmatch(source) or not TAG.fullmatch(tag) or not TAG.fullmatch(inputs["BaselineTag"]):
            raise Blocked("InconsistentState", "Release identity or baseline is invalid.")
        branch = api.get(f"branches/{SOURCE_BRANCH}")
        if branch["protected"] is not True:
            raise Blocked("InconsistentState", "The Experimental source branch must remain protected.")
        comparison = api.get(f"compare/{source}...{branch['commit']['sha']}")
        if (comparison["status"] not in ("ahead", "identical")
                or comparison["merge_base_commit"]["sha"] != source
                or not required_checks(api, SOURCE_BRANCH, source)):
            raise Blocked("InconsistentState", "The source needs exact successful required checks on protected Experimental.")
        passed("ProtectedSource", "Exact protected Experimental source and required checks verified.", Source=source)
        baseline_tag = inputs["BaselineTag"]
        baseline_release = api.get(f"releases/tags/{baseline_tag}")
        baseline_commit = api.tag(baseline_tag)
        if not baseline_commit or baseline_release["draft"] or not baseline_release["published_at"]:
            raise Blocked("InconsistentState", "The bound compatibility donor must be an available published release.")
        if baseline_release["prerelease"] is not (track == "Experimental"):
            raise Blocked("InconsistentState", "The compatibility donor must match the release channel.")
        donor_version = baseline_tag[1:]
        names = [*package_names(donor_version)[0], *package_names(donor_version)[1]]
        donor = {}
        donor_x64_id = None
        for asset in baseline_release["assets"]:
            if asset["name"] in names:
                if asset["name"] in donor:
                    raise Blocked("InconsistentState", "The baseline contains duplicate download assets.")
                donor[asset["name"]] = asset_identity(asset)
                if asset["name"].endswith("-android-x64.apk"):
                    donor_x64_id = int(asset["id"])
        if set(donor) != set(names):
            raise Blocked("InconsistentState", "The baseline is missing a required download asset.")
        baseline = {"Tag": baseline_tag, "Source": baseline_commit, "Id": baseline_release["id"], "Assets": donor}
        old_baseline = previous.get("Baseline")
        if old_baseline and baseline != old_baseline:
            raise Blocked("InconsistentState", "Published baseline identity changed. Preserve evidence and investigate.")
        state["Baseline"] = baseline
        passed("Baseline", "Recorded exact previously published compatibility donor.", Tag=baseline_tag)

        releases = [item for item in api.pages("releases") if item["tag_name"] == tag]
        actual_tag = api.tag(tag)
        if len(releases) > 1 or (actual_tag is not None and actual_tag != source):
            raise Blocked("InconsistentState", "Existing release/tag conflicts with the candidate source or is ambiguous.")
        release = releases[0] if releases else None
        state["Publication"] = {"Tag": tag, "TagSource": actual_tag, "State": "Missing"}
        old_publication = previous.get("Publication") or {}
        if old_publication.get("Id") and (not release or release["id"] != old_publication["Id"]):
            raise Blocked("InconsistentState", "The previously observed draft or release disappeared or was replaced.")
        if release:
            if old_publication.get("State") == "Published" and release["draft"]:
                raise Blocked("InconsistentState", "A previously public release is now a draft.")
            state["Publication"].update(Id=release["id"], State="Draft" if release["draft"] else "Published")
        if track == "Stable":
            latest = api.get("releases/latest")
            expected_latest = release if release and not release["draft"] else baseline_release
            if latest["id"] != expected_latest["id"]:
                raise Blocked("InconsistentState", "Latest Stable conflicts with the bound donor or this public release.")
            state["Publication"]["LatestStableId"] = latest["id"]
        promotion = plan["Live"].get("Promotion")
        if not promotion and release:
            marker = f"TDAT release {plan['Id']} {source}"
            related = [item for item in api.pages("pulls", base="main", state="all")
                       if marker in (item.get("body") or "").splitlines()]
            if len(related) > 1:
                raise Blocked("InconsistentState", "Several promotion PRs carry this release marker.")
            if related:
                promotion = {"Number": int(related[0]["number"]), "Head": related[0]["head"]["sha"]}
        pr = api.get(f"pulls/{promotion['Number']}") if promotion else None
        if pr:
            if (pr["head"]["sha"] != promotion["Head"] or pr["base"]["ref"] != "main"
                    or (pr["head"].get("repo") or {}).get("full_name", "").lower() != REPO.lower()):
                raise Blocked("InconsistentState", "Promotion PR head or protected target differs from the requested identity.")
            state["Promotion"] = {**promotion, "State": pr["state"], "Merge": pr["merge_commit_sha"]}

        workflow = "android-release.yml"
        title = f"TDAT Android+Windows feed=true smart={smart} verify=false notes={inputs['NotesPath']}"
        candidate = observe("Android", workflow, source, SOURCE_BRANCH, title, "candidate",
                            environment="android-signing", required_job="windows-regression / windows")
        if candidate is None:
            if branch["commit"]["sha"] != source:
                raise Blocked("InconsistentState", "The protected branch advanced before the candidate was dispatched.")
            state["DispatchInputs"] = {"signed_public_feed": True, "smart_import": inputs["SmartImport"],
                                       "verify_only": False, "notes_path": inputs["NotesPath"]}
            return stop("Candidate", "MissingPrerequisite", "No observed exact-input combined candidate dispatch.",
                        f"Verify the protected ref is still at {source}, then dispatch the combined workflow once using DispatchInputs.",
                        "One exact-input workflow supplies both Windows and Android candidates.",
                        f"{WEB}/actions/workflows/{workflow}")
        if candidate["Status"] != "Passed":
            action = ("Approve this exact run through Review deployments in android-signing."
                      if candidate["Status"] == "OwnerAction" else candidate.get("Recovery", "Return when this run changes state."))
            return stop("Candidate", candidate.get("Failure", "Running"),
                        f"Combined candidate attempt {candidate['Attempt']} is {candidate['Status']}.",
                        action, "The existing candidate and protected Windows job pass.", candidate["Url"])
        runs["Windows"] = {**candidate, "Workflow": ".github/workflows/windows-ci.yml",
                           "JobId": candidate["RequiredJobId"], "Attempt": candidate["RequiredJobAttempt"]}
        passed("Windows", "The same protected Windows job supplied regression and public packages.", Run=runs["Windows"])
        passed("Android", "The exact-input protected signing candidate job passed.", Run=candidate)

        config = plan["Live"].get("LocalGates") or {}
        for name in ("Governance", "Changed verification", "Package configuration"):
            match = config.get(name, {})
            if match.get("Status") != "Passed" or not match.get("ReceiptHash"):
                return stop(name, "MissingPrerequisite", "Exact current TDAT preflight evidence is missing.",
                            {
                                "Governance": ".\\dev.cmd verify governance",
                                "Changed verification": "Use .\\dev.cmd task verify <task-id> on the clean candidate.",
                                "Package configuration": "Correct the packaging configuration and resume.",
                            }[name],
                            "The canonical preflight evaluator accepts the receipt.")
            passed(name, "Exact current TDAT evidence accepted.", Receipt=match)

        signing = plan["Live"].get("Signing")
        if (not signing or signing.get("Status") != "Passed" or signing.get("SourceCommit") != source
                or signing.get("Build") != build or (track == "Stable" and signing.get("StableBaselineTag") != baseline_tag)):
            return stop("Signing", "MissingPrerequisite", "Exact package signing and provenance evidence is missing.",
                        f"Stage both inventories and the prior signer APK, then run .\\dev.cmd release verify-signing {plan['Id']}.",
                        "Both Windows provenance checks and all three Android signer/provenance checks pass.")
        assets = local_publication(folder, version, signing, runs)
        passed("Signing", "Exact public packages match verified signed/provenance evidence.", Receipt=signing)
        x64 = assets[f"Todorbit-{version}-android-x64.apk"]["Sha256"]
        donor_sha = donor[f"Todorbit-{donor_version}-android-x64.apk"]["Sha256"]
        title = (f"TDAT Android 16KiB candidate={runs['Android']['RunId']} apk={x64}"
                 f" baseline={donor_x64_id}:{donor_sha} asset= debug=false downloads=false")
        runtime = observe("Runtime", "android-16k-runtime.yml", source, SOURCE_BRANCH, title, "runtime")
        if runtime is None:
            if branch["commit"]["sha"] != source:
                raise Blocked("InconsistentState", "The protected branch advanced before the upgrade run was dispatched.")
            state["DispatchInputs"] = {"candidate_run_id": str(runs["Android"]["RunId"]), "sha256": x64,
                                       "previous_asset_id": str(donor_x64_id), "previous_sha256": donor_sha}
            return stop("Runtime", "MissingPrerequisite", "The exact-artifact 16 KiB upgrade run is missing.",
                        "Dispatch once using DispatchInputs. Leave asset_id and debug/testing modes unset.",
                        "The exact run's runtime job passes.", f"{WEB}/actions/workflows/android-16k-runtime.yml")
        if runtime["Status"] != "Passed":
            return stop("Runtime", runtime.get("Failure", "Running"), "The required signed APK upgrade has not passed.",
                        runtime.get("Recovery", "Return when the existing runtime attempt changes state."),
                        "The existing runtime job passes.", runtime["Url"])
        passed("Runtime", "Hosted 16 KiB runtime passed with exact signed x64 and baseline inputs.", Run=runtime)
        state["AcceptanceTemplate"] = acceptance_template(identity, assets, baseline, runtime)
        acceptance_hash = stage_acceptance(folder, state["AcceptanceTemplate"])
        state["AcceptanceSha256"] = acceptance_hash
        passed("AcceptanceEvidence", "Exact acceptance files are ready for owner review.", Sha256=acceptance_hash)

        if release:
            if (release["prerelease"] is not (track == "Experimental") or
                    (not release["draft"] and (actual_tag != source or not release["published_at"])) or
                    (release["draft"] and actual_tag is None and release["target_commitish"] != source)):
                raise Blocked("InconsistentState", "Existing publication classification or source conflicts with the plan.")
            missing = compare_assets(release, assets)
            state["Publication"].update(Id=release["id"], Missing=missing,
                                        State="Draft" if release["draft"] else "Published")
            if missing and not release["draft"]:
                raise Blocked("InconsistentState", "A published release has missing assets. Preserve the release for approved recovery.")
            if missing:
                return stop("Draft", "OwnerAction", "The existing draft has missing reviewed files.",
                            "Upload only the reported missing files to the same draft after authorization.",
                            "Every reviewed draft asset matches.", f"{WEB}/releases/edit/{tag}")
        else:
            if actual_tag is not None:
                raise Blocked("InconsistentState", "An existing tag has no visible release. Verify draft access before creating anything.")
            if (api.get("").get("permissions") or {}).get("push") is not True:
                return stop("Draft", "Authorization", "GitHub access does not establish visibility of pre-existing drafts.",
                            "Use the approved GitHub account with visibility of drafts and resume before any new draft.",
                            "The existing draft is adopted or authoritative access confirms its absence.", f"{WEB}/releases")
            return stop("Draft", "OwnerAction", "A draft is absent from the authenticated release listing.",
                        "Confirm draft-write access and absence in GitHub, then stage one owner-authorized draft at the exact source.",
                        "One draft contains all reviewed assets.", f"{WEB}/releases")
        passed("Draft", "Every expected hosted asset matches the reviewed size and SHA-256.", ReleaseId=release["id"], Assets=assets)

        if not promotion:
            return stop("Promotion", "OwnerAction", "No protected promotion PR is bound to the plan.",
                        f"Locate the existing exact PR or prepare one per Release.md with the body line "
                        f"'TDAT release {plan['Id']} {source}'. Existing PRs can be bound by exact head. "
                        f"Acceptance digest: {acceptance_hash}.",
                        "The existing exact-head protected main PR is bound.", f"{WEB}/pulls")
        number, head = promotion["Number"], promotion["Head"]
        main = api.get("branches/main")
        if main["protected"] is not True or not required_checks(api, "main", head):
            return stop("Promotion", "InconsistentState", "The exact promotion head lacks successful protected checks.",
                        "Wait for or repair the required checks. Preserve normal protected-branch review and merge.",
                        "All required checks pass at the bound head.", f"{WEB}/pull/{number}")
        try:
            feed_sha = verify_candidate_feed(root, api, head, version, build, source, assets)
        except Blocked as error:
            if error.category != "OwnerAction":
                raise
            return stop("FeedSigning", "OwnerAction", str(error),
                        "The owner reviews and signs the exact public feed offline using Release.md. "
                        "Put the signed envelope on the protected promotion PR before binding its final head.",
                        "The exact head contains the valid signed feed for all five reviewed packages.",
                        f"{WEB}/pull/{number}")
        review_hash = fingerprint({"acceptance": acceptance_hash, "feed": feed_sha, "head": head,
                                   "base": pr["base"]["sha"], "release": release["id"]})
        state["Promotion"] = {**promotion, "State": pr["state"], "Merge": pr["merge_commit_sha"],
                              "ApprovalFingerprint": review_hash, "FeedSha256": feed_sha}
        approved = approvals(api, number, head, review_hash)
        state["Approvals"] = approved
        pr_url = f"{WEB}/pull/{number}"

        def handover(operation, reason, action, url):
            return stop(operation.title(), "OwnerAction", reason,
                        f"{action} The owner records: TDAT approve {operation} {head} {review_hash}",
                        "The exact approval and corresponding GitHub operation are observable.", url)

        if not pr["merged"]:
            if pr["state"] != "open" or pr["base"]["sha"] != main["commit"]["sha"]:
                raise Blocked("InconsistentState", "Promotion closed without merge or its protected main base moved.")
            if not approved.get("promote"):
                return handover("promote", "Exact promotion and offline feed evidence require owner review.",
                                "Review acceptance, the signed feed if applicable and required CI, then merge normally.", pr_url)
            return stop("Promotion", "Waiting", "The reviewed protected PR is awaiting its normal merge.",
                        "Return when the same approved PR is merged.", "The bound protected PR is merged.", pr_url)
        if not approved.get("promote") or approved["promote"]["At"] > pr["merged_at"]:
            raise Blocked("Authorization", "No exact owner promotion approval was recorded before the merge.")
        merge = pr["merge_commit_sha"]
        if not SHA.fullmatch(merge or ""):
            raise Blocked("InconsistentState", "The merged promotion is missing its commit identity.")
        reachability = api.get(f"compare/{merge}...{main['commit']['sha']}")
        if reachability["merge_base_commit"]["sha"] != merge:
            raise Blocked("InconsistentState", "The promotion merge is no longer reachable on main.")
        passed("Promotion", "The exact reviewed promotion head merged into protected main.", Commit=merge,
               Approval=approved["promote"])
        if release["draft"]:
            if not approved.get("publish"):
                return handover("publish", "Protected promotion and public publication are separate approvals.",
                                "Authorize the exact GitHub draft and publish it via the normal procedure.", pr_url)
            return stop("Publish", "Waiting", "The approved draft has not been published.",
                        "Return when the owner-authorized draft is public.", "The same draft is published against the exact tag.", pr_url)
        if (not approved.get("publish") or approved["publish"]["At"] > release["published_at"]
                or pr["merged_at"] > release["published_at"]):
            raise Blocked("Authorization", "The exact publication approval and promotion must precede public release.")
        passed("Publication", "Published release and exact tag verified.", ReleaseId=release["id"],
               Approval=approved["publish"])
        deploy = observe("Pages", "pages.yml", merge, "main", "TDAT Pages approved=true", "deploy", environment="github-pages")
        if not deploy:
            if merge != main["commit"]["sha"]:
                raise Blocked("InconsistentState", "Protected main advanced before an exact Pages deploy was observed.")
            if not approved.get("pages"):
                return handover("pages", "Pages deployment needs separate approval.",
                                "Approve the protected main Pages workflow with publish_approved=true.", pr_url)
            return stop("Pages", "Waiting", "The approved deployment has not started.",
                        "Return once the existing approved deployment has started.", "One exact Pages deployment is observed.", pr_url)
        run_data = api.get(f"actions/runs/{deploy['RunId']}")
        if (not approved.get("pages") or approved["pages"]["At"] > run_data["created_at"]
                or release["published_at"] > run_data["created_at"]):
            raise Blocked("Authorization", "Separate approval and publication must precede the exact Pages dispatch.")
        if deploy["Status"] == "OwnerAction":
            return stop("Pages", "OwnerAction", "The exact Pages run is waiting at the protected environment.",
                        "Review the bound approval and approve the exact run in the github-pages environment.",
                        "The same run completes its deploy job.", deploy["Url"])
        if deploy["Status"] != "Passed":
            return stop("Pages", deploy.get("Failure", "Running"), "The Pages deploy job has not passed.",
                        deploy.get("Recovery", "Return when this run changes state."), "The deploy job passes.", deploy["Url"])
        passed("Pages", "The approved deploy job passed on the protected merge.", Run=deploy, Approval=approved["pages"])

        live = verify_live_site(root, api, merge, feed_sha, version, source, assets)
        passed("PublicVerification", "Anonymous website bytes and signed feed verified.", **live)
        state["State"] = "Complete"
        state["Receipt"] = {"SchemaVersion": 1, "ReleaseId": plan["Id"], "Identity": identity,
                            "Baseline": baseline, "AcceptanceSha256": acceptance_hash, "Gates": gates,
                            "Publication": state["Publication"], "Approvals": approved}
        state["Receipt"]["Fingerprint"] = fingerprint(state["Receipt"])
        return state
    except Blocked as error:
        return stop("Reconciliation", error.category, str(error),
                    "Resolve the blocker using the existing remote operation or evidence. Preserve all recorded identities.",
                    "GitHub and local evidence agree with the bound release.")
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        return stop("Reconciliation", "Unknown", f"Could not verify release evidence ({type(error).__name__}).",
                    "Inspect the applicable source, release evidence and GitHub permissions, then resume.",
                    "All required observations are available and valid.")


def main():
    plan_path = Path(sys.argv[1]).resolve()
    plan = json.loads(plan_path.read_text(encoding="utf-8-sig"))
    if len(sys.argv) == 4:
        number, head = int(sys.argv[2]), sys.argv[3]
        if number <= 0 or not SHA.fullmatch(head):
            raise ValueError("Invalid requested promotion identity.")
        plan["Live"]["Promotion"] = {"Number": number, "Head": head}
    api = GitHub()
    state = snapshot(plan, api, plan_path.with_suffix(""), Path.cwd())
    state["RemoteQueries"] = api.requests
    print(json.dumps(state, ensure_ascii=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
