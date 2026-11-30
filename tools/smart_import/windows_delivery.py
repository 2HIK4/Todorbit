
"""Verify an explicit Windows Release bundle with synthetic, disposable argv delivery."""

import argparse
import ctypes
from ctypes import wintypes
from contextlib import closing, contextmanager
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import shutil
import subprocess
import tempfile
import time
import zipfile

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
                # The GUI owns a native companion that also opens the profile.
                # Terminate this launched PID's tree while its root still exists.
                taskkill = Path(os.environ["SystemRoot"]) / "System32/taskkill.exe"
                stopped = subprocess.run(
                    [str(taskkill), "/PID", str(process.pid), "/T", "/F"],
                    stdin=subprocess.DEVNULL, capture_output=True, timeout=10,
                    shell=False,
                )
                if stopped.returncode and process.poll() is None:
                    process.terminate()
                    process.wait(timeout=10)
                    raise RuntimeError("Could not stop the isolated candidate process tree.")
                process.wait(timeout=10)


def delivery(binary, root, fixture, title, cold, restart=False):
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
        draft = wait_for(first, lambda: read_draft(profile, title), "a durable delivered draft")
        no_apply(profile)
        # The original process must remain alive after the warm launch exited.
        if first.poll() is not None:
            raise RuntimeError("The original instance exited during delivery.")
    if restart:
        if read_draft(profile, title) != draft or no_apply(profile) != 30:
            raise RuntimeError("Forced process exit did not preserve the draft and planner.")
        with launch(binary, env, arguments) as second:
            wait_for(second, lambda: visible_window(second.pid), "the restarted portable window")
            with launch(binary, env, arguments) as duplicate:
                if duplicate.wait(timeout=12) != 0:
                    raise RuntimeError("The restarted portable did not accept routed activation.")
            if second.poll() is not None or read_draft(profile, title) != draft or no_apply(profile) != 30:
                raise RuntimeError("The restarted portable lost or applied the existing draft.")


def visible_window(pid):
    user32 = ctypes.WinDLL("user32", use_last_error=True)
    callback_type = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    user32.IsWindowVisible.argtypes = [wintypes.HWND]
    user32.EnumWindows.argtypes = [callback_type, wintypes.LPARAM]
    found = None

    @callback_type
    def find(window, _):
        nonlocal found
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(window, ctypes.byref(owner))
        if owner.value == pid and user32.IsWindowVisible(window):
            found = window
            return False
        return True

    user32.EnumWindows(find, 0)
    return found


_PLANNER_TABLES = (
    "categories", "projects", "tasks", "task_parent_links",
    "task_dependencies", "task_checklist_groups", "task_checklist",
    "fixed_events", "work_sessions", "sync_journal", "sync_capture_context",
)


def schema(file):
    if not file.is_file():
        return None
    with closing(sqlite3.connect(file.as_uri() + "?mode=ro", uri=True, timeout=0.5)) as db:
        return db.execute("PRAGMA user_version").fetchone()[0]


def snapshot(file):
    with closing(sqlite3.connect(file.as_uri() + "?mode=ro", uri=True)) as db:
        db.execute("BEGIN")
        return {table: sorted(db.execute(f"SELECT * FROM {table}").fetchall(), key=repr)
                for table in _PLANNER_TABLES}


def seed_previous_profile(file):
    with closing(sqlite3.connect(file)) as db, db:
        db.executescript("""
            PRAGMA foreign_keys=ON;
            BEGIN;
            INSERT INTO categories (id,name,created_at,updated_at)
                VALUES ('category','Synthetic course','2099-01-01','2099-01-01');
            INSERT INTO projects (id,category_id,name,created_at,updated_at)
                VALUES ('project','category','Field work','2099-01-01','2099-01-01');
            INSERT INTO tasks (id,title,status,category_id,project_id,created_at,updated_at)
                VALUES ('section','Section','notStarted','category','project','2099-01-01','2099-01-01'),
                       ('lecture','Lecture','notStarted','category','project','2099-01-01','2099-01-01');
            INSERT INTO task_parent_links (child_id,parent_id) VALUES ('lecture','section');
            INSERT INTO task_dependencies (task_id,prerequisite_id,created_at)
                VALUES ('lecture','section','2099-01-01');
            INSERT INTO task_checklist_groups (id,task_id,title,position,created_at,updated_at)
                VALUES ('group','lecture','Exercises',0,'2099-01-01','2099-01-01');
            INSERT INTO task_checklist (id,task_id,title,position,group_id,created_at,updated_at)
                VALUES ('activity','lecture','Record notes',0,'group','2099-01-01','2099-01-01');
            INSERT INTO fixed_events (id,title,starts_at,ends_at,created_at,updated_at)
                VALUES ('event','Seminar','2099-03-01T08:00:00Z','2099-03-01T09:00:00Z','2099-01-01','2099-01-01');
            INSERT INTO work_sessions (id,task_id,starts_at,ends_at,outcome,created_at,updated_at)
                VALUES ('session','lecture','2099-03-01T09:00:00Z','2099-03-01T10:00:00Z','upcoming','2099-01-01','2099-01-01');
            COMMIT;
        """)


def observe_window(process, *labels, invoke=None):
    window = wait_for(process, lambda: visible_window(process.pid), "the candidate window")
    powershell = Path(os.environ["SystemRoot"]) / "System32/WindowsPowerShell/v1.0/powershell.exe"
    command = r"""
$ErrorActionPreference='Stop'
Add-Type -Path $env:TDAT_ACCESSIBILITY_SOURCE -ReferencedAssemblies Accessibility
$hwnd=[IntPtr][long]$env:TDAT_MIGRATION_HWND
$pidValue=[uint32]$env:TDAT_MIGRATION_PID
$labels=ConvertFrom-Json $env:TDAT_ACCESSIBILITY_LABELS
$deadline=[DateTime]::UtcNow.AddSeconds(10)
while ([DateTime]::UtcNow -lt $deadline) {
    $missing=@($labels | Where-Object {
        -not [SmartImportWindowsAccessibility]::HasLabel($hwnd,$pidValue,$_)
    })
    if (!$missing.Count -and (!$env:TDAT_ACCESSIBILITY_BUTTON -or
        [SmartImportWindowsAccessibility]::InvokeButton(
            $hwnd,$pidValue,$env:TDAT_ACCESSIBILITY_BUTTON))) { exit 0 }
    Start-Sleep -Milliseconds 200
}
[SmartImportWindowsAccessibility]::Describe($hwnd,$pidValue)
exit 2
"""
    result = subprocess.run(
        [str(powershell), "-NoProfile", "-NonInteractive", "-Command", command],
        env=dict(os.environ, TDAT_MIGRATION_PID=str(process.pid), TDAT_MIGRATION_HWND=str(window),
                 TDAT_ACCESSIBILITY_SOURCE=str(Path(__file__).with_name("WindowsAccessibility.cs")),
                 TDAT_ACCESSIBILITY_LABELS=json.dumps(labels), TDAT_ACCESSIBILITY_BUTTON=invoke or ""),
        stdin=subprocess.DEVNULL, capture_output=True, timeout=18, shell=False,
        text=True, errors="replace",
    )
    if result.returncode == 2:
        expected = ", ".join((*labels, *((invoke,) if invoke else ())))
        found = " | ".join(result.stdout.strip().splitlines())[:850]
        raise Blocked(f"Candidate controls unavailable: {expected}. Visible labels: {found or 'none'}.")
    if result.returncode:
        evidence = " ".join(result.stderr.split())[:400]
        raise RuntimeError(f"Candidate accessibility automation failed: {evidence}")


def copy_database(source, destination):
    destination.parent.mkdir(parents=True)
    with closing(sqlite3.connect(source.as_uri() + "?mode=ro", uri=True)) as original:
        with closing(sqlite3.connect(destination)) as restored:
            original.backup(restored)
            if restored.execute("PRAGMA integrity_check").fetchone() != ("ok",):
                raise RuntimeError("The isolated database copy failed its integrity check.")


def stored_theme(database):
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        return db.execute(
            "SELECT value_json FROM portable_preferences WHERE key='theme'"
        ).fetchone()


def check_companion_schema(binary, env, database, accepted):
    original_theme = stored_theme(database)
    before = hash_file(database)
    requested = "light" if original_theme == ('"dark"',) else "dark"
    companion = binary.with_name("TodorbitWidget.exe")
    result = subprocess.run(
        [str(companion), "--widget-command", f"theme-{requested}"],
        cwd=companion.parent, env=env, stdin=subprocess.DEVNULL,
        capture_output=True, timeout=15, shell=False,
    )
    if result.returncode != (0 if accepted else 2):
        raise RuntimeError(f"Companion returned unexpected exit code {result.returncode}.")
    theme = stored_theme(database)
    if accepted and theme != (json.dumps(requested),):
        raise RuntimeError("The compatible companion did not persist the test theme.")
    if not accepted:
        if theme != original_theme:
            raise RuntimeError("The prior companion persisted a theme in the rejected future schema.")
        if hash_file(database) != before:
            raise RuntimeError("The prior companion changed the rejected future database bytes.")


def check_previous_binary(binary, root, upgraded, backup, before):
    for label, source, expected in (("future", upgraded, 30), ("restored", backup, 29)):
        roaming, local = root / label / "roaming", root / label / "local"
        local.mkdir(parents=True)
        restored = profile_path(binary, roaming) / "life_manager.sqlite"
        copy_database(source, restored)
        original_hash = hash_file(restored)
        env = dict(os.environ, APPDATA=str(roaming), LOCALAPPDATA=str(local))
        with launch(binary, env, []) as process:
            if label == "future":
                observe_window(process, "Retry opening Todorbit")
            else:
                observe_window(process, "New task")
        if schema(restored) != expected or snapshot(restored) != before:
            raise RuntimeError(f"The previous binary changed the {label} database.")
        if label == "future" and hash_file(restored) != original_hash:
            raise RuntimeError("The previous binary wrote to the rejected future schema.")
        check_companion_schema(binary, env, restored, accepted=label == "restored")


def portable_upgrade(binary, root, previous, expected_hashes):
    if not (binary.parent / "PORTABLE-MODE").is_file():
        raise ValueError("The upgrade scenario requires an extracted candidate portable package.")
    roaming, local = root / "roaming", root / "local"
    roaming.mkdir(parents=True)
    local.mkdir()
    env = dict(os.environ, APPDATA=str(roaming), LOCALAPPDATA=str(local))
    root = root.resolve(strict=True)
    if not root.is_relative_to(BUILDLOG) or root.is_relative_to(binary.parent):
        raise ValueError('The upgrade scratch root must stay outside the candidate package.')
    old_install = root / 'previous'
    with zipfile.ZipFile(previous) as archive:
        for entry in archive.infolist():
            parts = entry.filename.rstrip('/').split('/')
            if parts[0] != 'Todorbit' or any(part in {'', '.', '..'} or ':' in part or chr(92) in part for part in parts):
                raise ValueError('Previous archive contains paths outside the portable package.')
        archive.extractall(old_install)
    install = root / 'Todorbit'
    (old_install / 'Todorbit').rename(install)
    running = install / "Todorbit.exe"
    if not (install / "PORTABLE-MODE").is_file():
        raise ValueError("The previous archive must be a Todorbit portable package.")
    db_path = profile_path(running, roaming) / "life_manager.sqlite"
    with launch(running, env, []) as process:
        wait_for(process, lambda: schema(db_path) == 29 or None, "schema-29 profile startup")
    seed_previous_profile(db_path)
    before = snapshot(db_path)
    install.rename(root / "previous-install")
    shutil.copytree(binary.parent, install)
    if candidate(running)[1] != expected_hashes:
        raise ValueError("The copied candidate bundle does not match the staged input hashes.")
    with launch(running, env, []) as process:
        observe_window(process, "Database upgrade required", "Back up and upgrade database")
        if schema(db_path) != 29 or snapshot(db_path) != before:
            raise RuntimeError("The candidate touched the database before migration consent.")
        observe_window(process, "Database upgrade required", invoke="Back up and upgrade database")
        wait_for(process, lambda: schema(db_path) == 30 or None, "schema-30 portable upgrade")
        if snapshot(db_path) != before:
            raise RuntimeError("The portable upgrade changed existing planner or Sync data.")
        with closing(sqlite3.connect(db_path.as_uri() + "?mode=ro", uri=True)) as db:
            if db.execute("SELECT COUNT(*) FROM smart_import_receipts").fetchone() != (0,):
                raise RuntimeError("The migrated profile has unexpected import receipts.")
            index = db.execute("PRAGMA index_info(smart_import_receipts_source)").fetchall()
            if [row[2] for row in index] != ["source_digest"]:
                raise RuntimeError("The migrated profile lacks the Smart Import source index.")
        backups = list((db_path.parent / "backups").glob("before-upgrade-*.sqlite"))
        if len(backups) != 1 or schema(backups[0]) != 29 or snapshot(backups[0]) != before:
            raise RuntimeError("The Before upgrade backup does not preserve the schema-29 profile.")
        if process.poll() is not None:
            raise RuntimeError("The upgraded app exited during validation.")
    roaming, local = root / "current/roaming", root / "current/local"
    local.mkdir(parents=True)
    current_copy = profile_path(running, roaming) / "life_manager.sqlite"
    copy_database(db_path, current_copy)
    check_companion_schema(
        running, dict(os.environ, APPDATA=str(roaming), LOCALAPPDATA=str(local)),
        current_copy, accepted=True,
    )
    install.rename(root / "candidate-install")
    (root / "previous-install").rename(install)
    check_previous_binary(running, root, db_path, backups[0], before)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path)
    parser.add_argument("--previous-portable", type=Path)
    parser.add_argument("--previous-sha256")
    parser.add_argument("sequence", choices=["cold", "warm", "restart", "upgrade", "all"], default="all", nargs="?")
    args = parser.parse_args()
    checks = ["cold", "warm"] if args.sequence == "all" else [args.sequence]
    result = {"Status": "FAIL", "Platform": "Windows", "Protocol": 1, "Checks": {},
              "Cleanup": "NOT RUN", "EvidenceReuse": "Ineligible"}
    started = time.monotonic()
    try:
        if os.name != "nt" or not args.binary or not args.binary.is_file():
            raise Blocked("Stage an enabled Windows Release bundle in build or .buildlog and supply -ApplicationBinary.")
        binary, hashes = candidate(args.binary)
        result["ArtifactSha256"] = dict(hashes)
        previous = None
        if args.sequence == "upgrade":
            if not args.previous_portable or not args.previous_sha256:
                raise Blocked("Supply the previous published portable ZIP and its verified SHA-256.")
            previous = args.previous_portable.resolve(strict=True)
            if not previous.is_relative_to(ROOT) or hash_file(previous) != args.previous_sha256.lower():
                raise ValueError("The previous ZIP must be staged in this checkout and match its SHA-256.")
            result["ArtifactSha256"]["previousPortableZip"] = args.previous_sha256.lower()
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
                if previous is None:
                    delivery(
                        binary, root / check, fixture, fixture_document["title"],
                        cold=check in {"cold", "restart"}, restart=check == "restart",
                    )
                else:
                    portable_upgrade(binary, root / check, previous, hashes)
                result["Checks"][check] = "PASS"
        result["Cleanup"] = "PASS"
        result["Status"] = "PASS"
    except Blocked as error:
        result["Status"] = "BLOCKED"
        result["Reason"] = str(error)
        if result["Cleanup"] == "PENDING":
            result["Cleanup"] = "FAIL" if Path(temporary).exists() else "PASS"
        if args.sequence == "upgrade":
            result["Checks"]["upgrade"] = "BLOCKED"
    except (ValueError, KeyError, RuntimeError, OSError, sqlite3.Error, subprocess.TimeoutExpired, zipfile.BadZipFile) as error:
        result["Reason"] = str(error)
        if result["Cleanup"] == "PENDING":
            result["Cleanup"] = "FAIL" if Path(temporary).exists() else "PASS"
    result["Checks"].update({check: "NOT RUN" for check in checks if check not in result["Checks"]})
    result["DurationSeconds"] = round(time.monotonic() - started, 3)
    print(json.dumps(result))
    return {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["Status"]]


if __name__ == "__main__":
    raise SystemExit(main())
