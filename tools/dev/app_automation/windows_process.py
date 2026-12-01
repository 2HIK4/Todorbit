"""Shared Windows portable runtime and process ownership for TDAT."""

import ctypes
from ctypes import wintypes
from contextlib import contextmanager
import hashlib
import json
from pathlib import Path
import time

from tools.dev.app_automation.windows_job import OwnedProcess

ROOT = Path(__file__).resolve().parents[3]


def hash_file(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()

def candidate(path, *, smart_import=True):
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
    if (smart_import and flags.get("smartImportEnabled") is not True) or flags.get("privateDriveTest") is True:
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

@contextmanager
def launch(binary, env, args):
    process = OwnedProcess(binary, env, args)
    try:
        yield process
    finally:
        process.close()

def visible_window(pid):
    user32 = ctypes.WinDLL("user32", use_last_error=True)
    callback_type = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    user32.GetClassNameW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
    user32.IsWindowVisible.argtypes = [wintypes.HWND]
    user32.EnumWindows.argtypes = [callback_type, wintypes.LPARAM]
    found = None

    @callback_type
    def find(window, _):
        nonlocal found
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(window, ctypes.byref(owner))
        if owner.value == pid and user32.IsWindowVisible(window):
            name = ctypes.create_unicode_buffer(128)
            user32.GetClassNameW(window, name, len(name))
            if name.value == "FLUTTER_RUNNER_WIN32_WINDOW":
                found = window
                return False
        return True

    user32.EnumWindows(find, 0)
    return found
