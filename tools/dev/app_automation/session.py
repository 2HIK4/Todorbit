"""TDAT session lifecycle, verified artifact inputs and bounded MSAA operations."""

from ctypes import wintypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tempfile
import time

from tools.dev.app_automation.state import database_state, draft_state
from tools.dev.app_automation.windows_desktop import Desktop
from tools.dev.app_automation.windows_job import OwnedProcess
from tools.dev.app_automation.windows_process import (
    ROOT, candidate, hash_file, profile_path, visible_window, wait_for,
)

RUNS = ROOT / ".buildlog" / "app"
POWERSHELL = Path(os.environ.get("SystemRoot", "C:/Windows")) / "System32/WindowsPowerShell/v1.0/powershell.exe"
RUN_ID = re.compile(r"run-[a-z0-9_]{8}")


class Blocked(Exception):
    pass


def regular_path(path):
    """Reject junctions, symlinks and substituted ancestors before reading or deleting."""
    for part in [*reversed(path.parents), path]:
        flags = getattr(part.lstat(), "st_file_attributes", 0)
        if flags & stat.FILE_ATTRIBUTE_REPARSE_POINT or part.is_symlink():
            raise ValueError(f"Reparse point is outside TDAT isolation: {part}")
    return path


def tree(root):
    regular_path(root)
    files = []
    for current, directories, names in os.walk(root, followlinks=False):
        folder = Path(current)
        for name in (*directories, *names):
            path = regular_path(folder / name)
            if name in names:
                if not path.is_file() or path.stat().st_nlink != 1:
                    raise ValueError(f"Expected an unlinked regular file: {path}")
                files.append(path)
    return sorted(files)


def safe_input(value):
    path = Path(os.path.abspath(value))
    if not path.is_relative_to(ROOT) or not regular_path(path).is_file():
        raise ValueError("Use a regular file inside this worktree.")
    return path


def run_directory():
    regular_path(ROOT)
    RUNS.parent.mkdir(exist_ok=True)
    regular_path(RUNS.parent)
    RUNS.mkdir(exist_ok=True)
    regular_path(RUNS)
    return Path(tempfile.mkdtemp(prefix="run-", dir=RUNS))


def save_json(path, data):
    temporary = path.with_suffix(".tmp")
    with temporary.open("x", encoding="utf-8") as stream:
        json.dump(data, stream, ensure_ascii=False, indent=2)
        stream.write("\n")
    temporary.replace(path)


def binding(root, binary):
    expected = root / "portable" / "Todorbit.exe"
    if binary != expected or root.parent != RUNS or not RUN_ID.fullmatch(root.name):
        raise ValueError("Invalid application/profile binding.")
    roaming, local = root / "roaming", root / "local"
    for path in (root, binary, roaming, local):
        regular_path(path)
    profile = profile_path(binary, roaming)
    if profile.exists():
        regular_path(profile)
    return roaming, local, profile


def cleanup(root, stop_confirmed):
    """Only remove generated run data, with a matching receipt retained at the root."""
    if root.parent != RUNS or not RUN_ID.fullmatch(root.name) or not stop_confirmed:
        raise ValueError("Unsafe cleanup target or runtime stop is unconfirmed.")
    receipt_path = regular_path(root / "result.json")
    receipt = json.loads(receipt_path.read_text(encoding="utf-8"))
    if receipt.get("session") != root.name or receipt.get("worktree") != str(ROOT):
        raise ValueError("Cleanup receipt does not own this session.")
    if receipt.get("processStopped") is not True:
        raise ValueError("Cleanup is only available for a closed session.")
    # Preflight the entire tree before making any changes.
    tree(root)
    for name in ("portable", "roaming", "local", "input"):
        directory = root / name
        if directory.exists():
            shutil.rmtree(directory)


def source_identity():
    options = dict(cwd=ROOT, timeout=8, check=True, capture_output=True, text=True)
    return {
        "commit": subprocess.run(["git", "rev-parse", "HEAD"], **options).stdout.strip(),
        "dirty": bool(subprocess.run(["git", "status", "--porcelain"], **options).stdout.strip()),
    }


def artifact(source, root, smart_import):
    binary, hashes = candidate(source, smart_import=smart_import)
    if not (binary.parent / "PORTABLE-MODE").is_file():
        raise ValueError("Use a staged portable Windows Release bundle with PORTABLE-MODE.")
    payload = tree(binary.parent)
    if (binary.parent / "data" / "flutter_assets").is_dir() is False:
        raise ValueError("The portable Flutter assets are missing.")
    if any(file.suffix.lower() in {".sqlite", ".db", ".tdbackup", ".pfx"} for file in payload):
        raise ValueError("A staged artifact must not contain profile data or signing material.")
    manifest = {file.relative_to(binary.parent).as_posix(): hash_file(file) for file in payload}
    destination = root / "portable"
    for relative, digest in manifest.items():
        copy = destination / relative
        copy.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(binary.parent / relative, copy)
        if hash_file(copy) != digest:
            raise RuntimeError(f"Artifact changed while staging {relative}.")
    staged = destination / binary.name
    if candidate(staged, smart_import=smart_import)[1] != hashes:
        raise RuntimeError("Staged artifact identity does not match the source.")
    flags = json.loads((destination / "data/todorbit-build.json").read_text(encoding="utf-8-sig"))
    if flags.get("googleDriveEnabled") is not False:
        raise ValueError("Use a TDAT verification build with Drive disabled.")
    return staged, {
        "sourceBinary": str(binary),
        "hashes": hashes,
        "bundleSha256": hashlib.sha256(json.dumps(manifest, sort_keys=True).encode()).hexdigest(),
        "featureGates": {name: flags.get(name) for name in
                         ("smartImportEnabled", "googleDriveEnabled", "privateDriveTest")},
    }


class Session:
    def __init__(self, root, binary, fixture, receipt):
        self.root, self.binary, self.fixture, self.receipt = root, binary, fixture, receipt
        self.roaming, self.local, self.profile = binding(root, binary)
        self.process = None
        self.desktop = None
        self.input_started = False
        self.winapp = None
        self.arguments = ["--import-file", str(fixture)] if fixture else []

    def open(self):
        binding(self.root, self.binary)
        env = dict(os.environ, APPDATA=str(self.roaming), LOCALAPPDATA=str(self.local),
                   TODOPILOT_ISOLATED_PROFILE=str(self.root))
        started = time.monotonic()
        self.receipt["processStopped"] = False
        self.process = OwnedProcess(self.binary, env, self.arguments)
        hwnd = wait_for(self.process, lambda: visible_window(self.process.pid), "the owned Flutter window")
        self.desktop = Desktop(self.process.pid, hwnd)
        wait_for(self.process, self.database, "the isolated SQLite profile")
        with self.desktop.physical_pixels():
            _, _, width, height = self.desktop.client()
            dpi = self.desktop.user.GetDpiForWindow
            dpi.argtypes, dpi.restype = [wintypes.HWND], wintypes.UINT
            window_dpi = dpi(hwnd)
        self.receipt.setdefault("instances", []).append({
            "pid": self.process.pid, "hwnd": hwnd, "profile": str(self.profile),
            "clientSize": [width, height], "dpi": window_dpi,
            "flutterChildHwnd": self.desktop.flutter_child(),
            "windowAndProfileReadyMs": round((time.monotonic() - started) * 1000),
        })

    def require_live(self):
        if not self.process or self.process.poll() is not None or not self.desktop.owns(self.desktop.hwnd):
            raise RuntimeError("The owned Todorbit instance is no longer available.")

    def close(self):
        if self.process is None:
            return
        process, desktop = self.process, self.desktop
        self.process = self.desktop = None
        graceful = False
        try:
            if process.poll() is None and desktop:
                try:
                    desktop.close()
                    process.wait(timeout=4)
                    graceful = True
                except (RuntimeError, subprocess.TimeoutExpired):
                    pass
        finally:
            process.close()
        self.receipt["processStopped"] = True
        self.receipt.setdefault("stops", []).append(
            "graceful main, stopped job" if graceful else "stopped job")

    def draft(self, title, row):
        binding(self.root, self.binary)
        for name in ("draft-0.json", "draft-1.json"):
            file = self.profile / "smart_import" / name
            if file.exists():
                regular_path(file)
        return draft_state(self.profile, title, row)

    def database(self):
        binding(self.root, self.binary)
        path = self.profile / "life_manager.sqlite"
        if path.exists():
            regular_path(path)
        return database_state(self.profile)

    def observe(self, step, action="inspect", *, allow_unavailable=False):
        self.require_live()
        selector = step.get("selector", {})
        request = {"label": selector.get("label"), "role": selector.get("role", 0),
                   "scope": selector.get("scope"), "values": step.get("includeValues", False),
                   "limit": step.get("limit", 50), "action": action, "wait": step.get("wait", 4)}
        script = Path(__file__).with_name("observe.ps1")
        result = subprocess.run(
            [str(POWERSHELL), "-NoProfile", "-NonInteractive", "-File", str(script),
             "-Window", str(self.desktop.hwnd), "-ProcessId", str(self.process.pid)],
            input=json.dumps(request, ensure_ascii=True), capture_output=True,
            encoding="utf-8", errors="replace", timeout=request["wait"] + 6,
            creationflags=subprocess.CREATE_NO_WINDOW, cwd=ROOT,
        )
        if result.returncode:
            reason = " ".join(result.stderr.split())
            raise RuntimeError(f"MSAA {action} failed: {reason[:600]}")
        data = json.loads(result.stdout)
        if not data["Available"] and not allow_unavailable:
            raise RuntimeError("The owned Flutter child exposed no MSAA tree.")
        return data


    def winapp_ui(self, *command):
        self.require_live()
        child = self.desktop.flutter_child()
        result = subprocess.run(
            [str(self.winapp), "ui", *command, "-w", str(child), "--json"],
            cwd=ROOT, env=dict(os.environ, WINAPP_CLI_TELEMETRY_OPTOUT="1"),
            stdin=subprocess.DEVNULL, capture_output=True, timeout=10, encoding="utf-8",
        )
        if result.returncode:
            raise RuntimeError("WinApp UIA command failed: " + result.stderr[:300])
        return json.loads(result.stdout)

def element(data):
    if not data["Complete"] or data["MatchCount"] != 1:
        raise AssertionError(
            f"A selector must resolve to exactly one element in a complete tree "
            f"(matches={data['MatchCount']}, complete={data['Complete']}).")
    node = data["Elements"][0]
    state = node["State"]
    return {"path": node["Path"], "label": node["Label"], "action": node["Action"],
            "buttonActionFallback": node["Role"] == 43 and not node["Action"],
            "role": node["Role"], "value": node["Value"], "selected": bool(state & 2),
            "focused": bool(state & 4), "expanded": bool(state & 0x200),
            "enabled": not bool(state & 1), "visible": not bool(state & 0x18000),
            "bounds": [node[key] for key in ("X", "Y", "Width", "Height")]}
