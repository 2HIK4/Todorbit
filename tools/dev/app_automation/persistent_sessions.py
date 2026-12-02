"""TDAT persistent isolated session management via TodorbitIsolatedLauncher."""

import json
import os
from pathlib import Path
import re
import subprocess

from tools.dev.app_automation.session import RUNS, RUN_ID, regular_path
from tools.dev.app_automation.state import database_state
from tools.dev.app_automation.windows_process import ROOT

LAUNCHER_PROJECT = ROOT / "tools" / "isolated-launcher" / "isolated-launcher.csproj"
LAUNCHER_EXE = ROOT / "tools" / "isolated-launcher" / "bin" / "Release" / "net10.0-windows" / "TodorbitIsolatedLauncher.exe"
SESSION_ID = re.compile(r"[a-z0-9][a-z0-9_-]{0,63}")


def persistent_root():
    local_app_data = os.environ.get("LOCALAPPDATA")
    if not local_app_data:
        raise RuntimeError("LOCALAPPDATA is not configured.")
    return Path(local_app_data).resolve() / "TodorbitDev" / "TDAT" / "profiles"


def launcher_command(extra_args):
    if LAUNCHER_EXE.is_file():
        return [str(LAUNCHER_EXE), *extra_args]
    return ["dotnet", "run", "--project", str(LAUNCHER_PROJECT), "-c", "Release", "--", *extra_args]


def run_launcher(extra_args, timeout=30):
    completed = subprocess.run(
        launcher_command(extra_args),
        cwd=ROOT,
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )
    if completed.returncode != 0:
        detail = (completed.stderr or completed.stdout or "").strip()
        raise RuntimeError(detail or f"TodorbitIsolatedLauncher exited with code {completed.returncode}.")
    lines = [line.strip() for line in completed.stdout.splitlines() if line.strip()]
    if not lines:
        raise RuntimeError("TodorbitIsolatedLauncher produced no JSON output.")
    return json.loads(lines[-1])


def safe_binary(binary_arg):
    if not binary_arg:
        raise ValueError("Supply a staged Todorbit.exe path with -ApplicationBinary.")
    path = Path(os.path.abspath(binary_arg))
    if not path.is_relative_to(ROOT / ".buildlog") or path.name.lower() != "todorbit.exe":
        raise ValueError("Stage Todorbit.exe inside this worktree's .buildlog.")
    regular_path(path)
    if not path.is_file():
        raise FileNotFoundError(f"Staged executable not found: {path}")
    return path


def resolve_session_target(target):
    if not target:
        raise ValueError("Supply a persistent session identifier or profile path.")
    if SESSION_ID.fullmatch(target):
        return target
    path = Path(os.path.abspath(target))
    if path.parent != persistent_root() or not SESSION_ID.fullmatch(path.name):
        raise ValueError("Use a valid persistent session identifier or a profile inside the TDAT persistent root.")
    return str(path)


def list_all_sessions():
    temporary = []
    if RUNS.is_dir():
        regular_path(RUNS)
        for entry in sorted(RUNS.iterdir(), key=lambda p: p.name):
            if entry.is_dir() and RUN_ID.fullmatch(entry.name):
                receipt_path = entry / "result.json"
                item = {"session": entry.name, "lifecycle": "temporary", "profile": str(entry)}
                if receipt_path.is_file():
                    receipt = json.loads(regular_path(receipt_path).read_text(encoding="utf-8"))
                    item.update(
                        status=receipt.get("status"),
                        cleanup=receipt.get("cleanup"),
                        processStopped=receipt.get("processStopped"),
                    )
                temporary.append(item)

    persistent = run_launcher(["--list"])
    return {
        "status": "PASS",
        "temporaryRoot": str(RUNS),
        "persistentRoot": str(persistent_root()),
        "temporary": temporary,
        "persistent": persistent,
    }


def create_persistent_session(session_id, binary_arg):
    if not session_id or not SESSION_ID.fullmatch(session_id):
        raise ValueError("Persistent session ID must match ^[a-z0-9][a-z0-9_-]{0,63}$.")
    binary = safe_binary(binary_arg)
    receipt = run_launcher([str(binary), "--persistent", "--name", session_id])
    return {"status": "PASS", **receipt}


def resume_session(target, binary_arg):
    resolved = resolve_session_target(target)
    binary = safe_binary(binary_arg)
    receipt = run_launcher([str(binary), "--resume", resolved])
    return {"status": "PASS", **receipt}


def show_persistent_session(target):
    resolved = resolve_session_target(target)
    inspection = run_launcher(["--inspect", resolved])
    profile_dir = Path(inspection["Profile"])
    db_summary = None
    roaming = profile_dir / "Roaming" / "TodoPilot"
    if roaming.is_dir():
        regular_path(roaming)
        if (roaming / "life_manager.sqlite").is_file():
            db_summary = database_state(roaming)
        else:
            portable_dbs = list(roaming.glob("portable-*/life_manager.sqlite"))
            if len(portable_dbs) == 1:
                db_summary = database_state(portable_dbs[0].parent)
    return {"status": "PASS", "session": inspection, "database": db_summary}


def cleanup_persistent_session(target):
    resolved = resolve_session_target(target)
    result = run_launcher(["--cleanup", resolved])
    return {"status": "PASS", **result}
