
"""Exercise transient URI delivery on an explicitly selected disposable emulator."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import time
import uuid
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
APP = "io.github.hik4.todorbit"
FIXTURES = APP + ".test"
SENDER = FIXTURES + "/" + APP + ".SmartImportFixtureActivity"


class Blocked(Exception):
    pass


def check_input(path, expected, aapt, package):
    artifact = path.resolve(strict=True)
    if not artifact.is_relative_to(ROOT) or artifact.suffix.lower() != ".apk":
        raise ValueError("Stage trusted APKs within this checkout.")
    with artifact.open("rb") as stream:
        actual = hashlib.file_digest(stream, "sha256").hexdigest()
    if actual != expected.lower():
        raise ValueError("APK does not match the supplied SHA-256.")
    badging = subprocess.run([aapt, 'dump', 'badging', str(artifact)],
                             timeout=15, check=True, capture_output=True, text=True,
                             encoding='utf-8', errors='replace').stdout
    if not re.search(r"(?m)^package: name='" + re.escape(package) + "'", badging):
        raise ValueError(f"Staged APK has the wrong application ID for {package}.")
    return artifact, actual


def observe_app_nodes(xml, package):
    """Read a bounded list of visible nodes from the explicitly targeted app."""
    root = ET.fromstring(xml)
    nodes = []
    for node in root.iter("node"):
        if node.get("package") != package or node.get("visible-to-user") == "false":
            continue
        if len(nodes) >= 512:
            raise RuntimeError("Android app tree exceeds the bounded inspection limit.")
        nodes.append({key: node.get(key, "") for key in (
            "text", "content-desc", "resource-id", "class", "bounds", "enabled",
            "focused", "selected", "scrollable", "clickable",
        )})
    return nodes


class Emulator:
    def __init__(self, adb, device):
        if not re.fullmatch(r"emulator-\d+", device):
            raise Blocked("Select a disposable emulator with -Device emulator-N.")
        self.prefix = [adb, "-s", device]
        self.dump = "/data/local/tmp/tdat-import-" + uuid.uuid4().hex + ".xml"

    def run(self, *args, timeout=10):
        result = subprocess.run(
            [*self.prefix, *map(str, args)], shell=False, timeout=timeout,
            stdin=subprocess.DEVNULL, capture_output=True, text=True, encoding="utf-8",
            errors="replace",
        )
        if result.returncode:
            raise RuntimeError(f"adb {args[0]} failed (exit {result.returncode}).")
        return result.stdout.strip()

    def check_target(self):
        try:
            emulator = self.run("shell", "getprop", "ro.kernel.qemu")
            page_size = self.run("shell", "getconf", "PAGE_SIZE")
        except (RuntimeError, OSError, subprocess.TimeoutExpired) as error:
            raise Blocked("The selected emulator is unavailable.") from error
        if emulator != "1" or page_size != "16384":
            raise Blocked("Smart Import runtime requires a disposable 16 KiB emulator.")
        for package in (APP, FIXTURES):
            if f"package:{package}" in self.run("shell", "pm", "list", "packages", package).splitlines():
                raise Blocked("The selected emulator already has Todorbit or its test APK installed.")

    def start(self, component, *extras):
        details = self.run("shell", "am", "start", "-W", "-n", component, *extras, timeout=16)
        if "Status: ok" not in details:
            raise RuntimeError("Android rejected the activity launch.")

    def verify_preview(self):
        deadline = time.monotonic() + 25
        while time.monotonic() < deadline:
            try:
                self.run("shell", "uiautomator", "dump", self.dump, timeout=6)
                nodes = observe_app_nodes(
                    self.run("exec-out", "cat", self.dump, timeout=6), APP
                )
            except (RuntimeError, subprocess.TimeoutExpired, ET.ParseError):
                continue
            targets = ("TDAT Native Course", "TDAT Native Reading")
            values = {node[field] for node in nodes for field in ("text", "content-desc")}
            matched = [target for target in targets if any(target in value for value in values)]
            if len(matched) == len(targets):
                return {"appNodes": len(nodes), "fixtureLabels": matched,
                        "identifiedNodes": sum(bool(node["resource-id"]) for node in nodes)}
        raise RuntimeError("Todorbit did not expose the synthetic import preview in its UI tree.")

    def clear(self):
        if self.run("shell", "pm", "clear", APP) != "Success":
            raise RuntimeError("Could not reset the emulator-only candidate between checks.")

    def verify(self, check):
        self.clear()
        pid = None
        if check == "warm-view":
            self.start(APP + "/.MainActivity")
            pid = self.run("shell", "pidof", APP)
            if not pid:
                raise RuntimeError("Todorbit did not start before warm delivery.")
        self.start(SENDER, "--es", "mode", "share" if check == "generic-share" else "view")
        observed = self.verify_preview()
        current = self.run("shell", "pidof", APP)
        if not current or (pid and current != pid):
            raise RuntimeError("The app process was lost or recreated during warm delivery.")
        return dict(observed, pid=current, sameProcess=bool(pid))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb")
    parser.add_argument("--aapt")
    parser.add_argument("--device")
    parser.add_argument("--app", type=Path)
    parser.add_argument("--app-hash")
    parser.add_argument("--fixture-apk", type=Path)
    parser.add_argument("--fixture-hash")
    scenarios = ["cold-view", "warm-view", "generic-share"]
    parser.add_argument("scenario", choices=[*scenarios, "all"], default="all", nargs="?")
    args = parser.parse_args()
    requested = scenarios if args.scenario == "all" else [args.scenario]
    result = {"Status": "FAIL", "Platform": "Android emulator (16 KiB)", "Protocol": 1,
              "Checks": dict.fromkeys(requested, "NOT RUN"), "Observations": {},
              "EvidenceReuse": "Ineligible",
              "Cleanup": "NOT RUN"}
    installed = []
    started = time.monotonic()
    try:
        if not args.device:
            raise Blocked('Pass -Device with the serial of an authorized disposable 16 KiB emulator.')
        if not all((args.adb, args.aapt, args.app, args.app_hash, args.fixture_apk, args.fixture_hash)):
            raise Blocked('The Android SDK tools, debug APK, test APK and both SHA-256 values are required.')
        app, app_hash = check_input(args.app, args.app_hash, args.aapt, APP)
        helper, helper_hash = check_input(args.fixture_apk, args.fixture_hash, args.aapt, FIXTURES)
        if app == helper:
            raise ValueError("The candidate and test helper must be distinct.")
        result["ArtifactSha256"] = {"Candidate": app_hash, "TestApk": helper_hash}
        emulator = Emulator(args.adb, args.device)
        emulator.check_target()
        try:
            # Add -t for debug/test APKs. Never upgrade an installed package.
            for artifact, package in [(app, APP), (helper, FIXTURES)]:
                if emulator.run("install", "-t", artifact, timeout=40) != "Success":
                    raise RuntimeError(f"Could not install the staged {package} APK.")
                installed.append(package)
            for check in requested:
                result["Checks"][check] = "FAIL"
                result["Observations"][check] = emulator.verify(check)
                result["Checks"][check] = "PASS"
        finally:
            cleanup = True
            for package in reversed(installed):
                try:
                    cleanup &= emulator.run("uninstall", package) == "Success"
                except (RuntimeError, OSError, subprocess.TimeoutExpired):
                    cleanup = False
            if installed:
                try:
                    emulator.run("shell", "rm", "-f", emulator.dump)
                except (RuntimeError, OSError, subprocess.TimeoutExpired):
                    cleanup = False
                result["Cleanup"] = "PASS" if cleanup else "FAIL"
            if not cleanup:
                raise RuntimeError("Emulator cleanup failed. Reset only the disposable emulator.")
        result["Status"] = "PASS"
    except Blocked as error:
        result["Status"] = "BLOCKED"
        result["Reason"] = str(error)
    except (ValueError, RuntimeError, OSError, subprocess.SubprocessError) as error:
        result["Reason"] = str(error)
    result["DurationSeconds"] = round(time.monotonic() - started, 3)
    print(json.dumps(result))
    return {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["Status"]]


if __name__ == "__main__":
    raise SystemExit(main())
