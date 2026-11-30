
"""Verify an explicit Windows Release bundle with synthetic, disposable argv delivery."""

import argparse
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
BUILDLOG = ROOT / ".buildlog"
FIXTURE = ROOT / "docs/import-protocol/examples/minimal.todorbit"


class Blocked(Exception):
    pass


def hash_file(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def candidate(path):
    binary = path.resolve(strict=True)
    permitted = any(binary.is_relative_to(ROOT / name) for name in (".buildlog", "build"))
    if not permitted or binary.name.lower() != "todorbit.exe":
        raise ValueError("Stage the entire trusted candidate under this checkout's build or .buildlog.")
    data = binary.parent / "data"
    flags = json.loads((data / "todorbit-build.json").read_text(encoding="utf-8-sig"))
    aot = hash_file(data / "app.so")
    exe = hash_file(binary)
    if any(flags.get(key, "").lower() != digest for key, digest in (
        ("aotSha256", aot), ("mainSha256", exe)
    )):
        raise ValueError("Candidate payload hashes disagree with its Windows build receipt.")
    if flags.get("smartImportEnabled") is not True or flags.get("privateDriveTest") is True:
        raise ValueError("Supply an opt-in Windows Release build without private-test mode.")
    companion = binary.parent / "TodorbitWidget.exe"
    if not companion.is_file():
        raise ValueError("The Windows companion must be present beside the app.")
    return binary, {"exe": exe, "aot": aot, "companion": hash_file(companion)}


def profile_path(binary, roaming):
    profile = roaming / "TodoPilot"
    if (binary.parent / "PORTABLE-MODE").is_file():
        digest = hashlib.sha256(str(binary.parent).lower().encode()).hexdigest()[:16]
        profile /= "portable-" + digest
    return profile


def wait_for(process, read, description):
    deadline = time.monotonic() + 25
    while time.monotonic() < deadline:
        if process.poll() is not None:
            raise RuntimeError(f"Candidate exited before {description} (exit {process.returncode}).")
        result = read()
        if result is not None:
            return result
        time.sleep(0.15)
    raise RuntimeError(f"Timed out waiting for {description}.")


def read_draft(profile, title):
    slot = profile / "smart_import/draft-1.json"
    if not slot.is_file():
        return None
    record = json.loads(slot.read_text(encoding="utf-8"))
    payload = record["payload"]
    digest = hashlib.sha256(f"1:1:{payload}".encode()).hexdigest()
    if (record["version"], record["sequence"], record["digest"]) != (1, 1, digest):
        raise RuntimeError("The cold draft slot failed version or integrity validation.")
    draft = json.loads(payload)
    doc = draft["content"]["document"]
    if doc["title"] != title or [row["id"] for row in doc["rows"]] != ["read"]:
        raise RuntimeError("The retained draft does not match the delivered synthetic fixture.")
    return draft["id"]


def no_apply(profile):
    file = profile / "life_manager.sqlite"
    if not file.is_file():
        return None
    db = sqlite3.connect(file.as_uri() + "?mode=ro", uri=True, timeout=0.5)
    try:
        version = db.execute("PRAGMA user_version").fetchone()[0]
        if version == 0:
            return None
        if version != 30:
            raise RuntimeError(f"Expected SQLite schema 30, got {version}.")
        for table in ("tasks", "fixed_events", "sync_journal", "smart_import_receipts"):
            if db.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]:
                raise RuntimeError(f"Unexpected live writes before Apply in {table}.")
        return version
    finally:
        db.close()


@contextmanager
def launch(binary, env, args):
    # Only this exact child is stopped. Never enumerate or kill installed apps.
    with subprocess.Popen(
        [str(binary), *args], cwd=binary.parent, env=env,
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        shell=False,
    ) as process:
        try:
            yield process
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=10)


def delivery(binary, root, fixture, title, cold):
    roaming, local = root / "roaming", root / "local"
    roaming.mkdir(parents=True)
    local.mkdir()
    env = dict(os.environ, APPDATA=str(roaming), LOCALAPPDATA=str(local))
    profile = profile_path(binary, roaming)
    arguments = ["--import-file", str(fixture)]
    with launch(binary, env, arguments if cold else []) as first:
        wait_for(first, lambda: no_apply(profile), "isolated profile startup")
        if not cold:
            with launch(binary, env, arguments) as second:
                if second.wait(timeout=12) != 0:
                    raise RuntimeError("The secondary instance rejected activation.")
        wait_for(first, lambda: read_draft(profile, title), "a durable delivered draft")
        no_apply(profile)
        # The original process must remain alive after the warm launch exited.
        if first.poll() is not None:
            raise RuntimeError("The original instance exited during delivery.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path)
    parser.add_argument("sequence", choices=["cold", "warm", "all"], default="all", nargs="?")
    args = parser.parse_args()
    checks = ["cold", "warm"] if args.sequence == "all" else [args.sequence]
    result = {"Status": "FAIL", "Platform": "Windows", "Protocol": 1, "Checks": {},
              "Cleanup": "NOT RUN", "EvidenceReuse": "Ineligible"}
    started = time.monotonic()
    try:
        if os.name != "nt" or not args.binary or not args.binary.is_file():
            raise Blocked("Stage an enabled Windows Release bundle in build or .buildlog and supply -ApplicationBinary.")
        binary, hashes = candidate(args.binary)
        result["ArtifactSha256"] = hashes
        result["Portable"] = (binary.parent / "PORTABLE-MODE").is_file()
        result["FixtureSha256"] = hash_file(FIXTURE)
        fixture_document = json.loads(FIXTURE.read_text(encoding="utf-8"))
        # Following a junction would defeat checkout-local profile isolation.
        BUILDLOG.mkdir(exist_ok=True)
        if BUILDLOG.resolve() != BUILDLOG:
            raise ValueError("The isolated .buildlog root must be inside this checkout.")
        with tempfile.TemporaryDirectory(prefix="smart-import-", dir=BUILDLOG) as temporary:
            result["Cleanup"] = "PENDING"
            root = Path(temporary)
            fixture = root / "Synthétique course 日本.todorbit"
            fixture.write_bytes(FIXTURE.read_bytes())
            for check in checks:
                result["Checks"][check] = "FAIL"
                delivery(binary, root / check, fixture, fixture_document["title"], check == "cold")
                result["Checks"][check] = "PASS"
        result["Cleanup"] = "PASS"
        result["Status"] = "PASS"
    except Blocked as error:
        result["Status"] = "BLOCKED"
        result["Reason"] = str(error)
    except (ValueError, KeyError, RuntimeError, OSError, sqlite3.Error, subprocess.TimeoutExpired) as error:
        result["Reason"] = str(error)
        if result["Cleanup"] == "PENDING":
            result["Cleanup"] = "FAIL" if Path(temporary).exists() else "PASS"
    result["Checks"].update({check: "NOT RUN" for check in checks if check not in result["Checks"]})
    result["DurationSeconds"] = round(time.monotonic() - started, 3)
    print(json.dumps(result))
    return {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["Status"]]


if __name__ == "__main__":
    raise SystemExit(main())
