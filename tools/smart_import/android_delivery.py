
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
LIFECYCLE = ("duplicate-view", "process-recovery", "preview-tabs", "replacement-protection")
FOREGROUND = ("delayed-picker", "app-lock")
NATIVE = ("activity-recreation", "grant-revocation", "interrupted-lease", "profile-transition", *FOREGROUND)
SCENARIOS = ("cold-view", "warm-view", "generic-share", *LIFECYCLE, *NATIVE)
DRAFT_DIR = "files/TodoPilot/smart_import"
FIXTURES = APP + ".test"
SENDER = FIXTURES + "/" + APP + ".SmartImportFixtureActivity"
INSTRUMENTATION = FIXTURES + "/" + APP + ".WidgetRenderInstrumentation"
NATIVE_DIR = "cache/tdat-native"
PLANNER_EMPTY = ("tasks=0,fixed_events=0,work_sessions=0,sync_journal=0,"
                 "smart_import_receipts=0")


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


def draft_checkpoint(slots):
    if not slots:
        raise RuntimeError("No durable draft slots in the synthetic Android profile.")
    checkpoints = []
    for filename, text in slots.items():
        slot = json.loads(text)
        version, sequence, payload = (slot[key] for key in ("version", "sequence", "payload"))
        digest = hashlib.sha256(f"1:{sequence}:{payload}".encode()).hexdigest()
        if (version != 1 or type(sequence) is not int or sequence < 1 or
                filename != f"draft-{sequence % 2}.json" or slot["digest"] != digest):
            raise RuntimeError("Invalid durable Android draft slot.")
        checkpoints.append((sequence, digest, json.loads(payload)))
    sequence, digest, draft = max(checkpoints, key=lambda checkpoint: checkpoint[0])
    document = draft["content"]["document"]
    if document["title"] != "TDAT Native Course" or [row["id"] for row in document["rows"]] != ["read"]:
        raise RuntimeError("The durable Android draft does not match the synthetic fixture.")
    return {"id": draft["id"], "revision": draft["revision"], "sequence": sequence, "digest": digest}


class Emulator:
    def __init__(self, adb, device):
        if not re.fullmatch(r"emulator-\d+", device):
            raise Blocked("Select a disposable emulator with -Device emulator-N.")
        self.prefix = [adb, "-s", device]
        self.launches = []
        self.deliveries = []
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
        return int(page_size)

    def install(self, artifact, package):
        output = self.run("install", "-t", artifact, timeout=40)
        # adb may prepend a streamed or pushed install status line.
        if output.splitlines()[-1:] != ["Success"]:
            raise RuntimeError(f"Could not confirm installation of the staged {package} APK.")

    def start(self, component, *extras):
        details = self.run("shell", "am", "start", "-W", "-n", component, *extras, timeout=16)
        self.launches.append(details.splitlines()[-10:])
        # am -W can time out before Flutter draws its first debug frame.
        # Visible readiness is asserted separately for each app transition.
        lines = details.splitlines()
        if "Status: ok" not in lines and not (
            "Status: timeout" in lines and f"Activity: {APP}/.MainActivity" in lines
        ):
            raise RuntimeError("Android rejected the activity launch.")

    def fixture_starts(self, mode):
        action = "SEND" if mode == "share" else "VIEW"
        logs = self.run("logcat", "-b", "system", "-d", "-s", "ActivityTaskManager:I")
        return {line for line in logs.splitlines() if f"act=android.intent.action.{action} " in line
                and f"cmp={APP}/" in line and "from uid " in line
                and ("content://io.tdat.fixtures.todorbit/" in line
                     or (mode == "share" and "typ=application/octet-stream " in line))
                and line.endswith(("result code=0", "result code=3"))}

    def start_fixture(self, mode):
        baseline = self.fixture_starts(mode)
        # Extras do not distinguish an existing task. Launch a fresh sender
        # activity so repeat VIEW actually makes a second URI dispatch.
        self.start(SENDER, "--activity-multiple-task", "--es", "mode", mode)
        deadline = time.monotonic() + 8
        while time.monotonic() < deadline:
            dispatched = self.fixture_starts(mode) - baseline
            if dispatched:
                self.deliveries.append({"mode": mode, "start": sorted(dispatched)[-1]})
                return
            time.sleep(0.2)
        raise RuntimeError("The synthetic fixture did not dispatch a new content URI.")

    def ui_xml(self):
        self.run("shell", "uiautomator", "dump", self.dump, timeout=6)
        return self.run("exec-out", "cat", self.dump, timeout=6)

    def ui_nodes(self):
        return observe_app_nodes(self.ui_xml(), APP)

    def preview_control(self, label, *, identifier=None, selected=False):
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            try:
                nodes = self.ui_nodes()
            except (RuntimeError, subprocess.TimeoutExpired, ET.ParseError):
                continue
            if selected:
                nodes = [node for node in nodes if node["selected"] == "true"]
            matches = [node for node in nodes if node["resource-id"] == identifier]
            if not matches:
                matches = [node for node in nodes if label in (node["text"], node["content-desc"])]
            if len(matches) == 1:
                return matches[0]
        raise RuntimeError(f"Expected one {'selected ' if selected else ''}{label} preview control.")

    def preview_tab(self, label, *, selected=False):
        return self.preview_control(label, identifier=f"smart_import.preview.{label.lower()}", selected=selected)

    def tap_control(self, label, node):
        bounds = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node["bounds"])
        if not bounds or node["enabled"] != "true":
            raise RuntimeError(f"The {label} preview control is unavailable.")
        left, top, right, bottom = map(int, bounds.groups())
        if left >= right or top >= bottom:
            raise RuntimeError(f"The {label} preview control has empty bounds.")
        self.run("shell", "input", "tap", (left + right) // 2, (top + bottom) // 2)

    def tap_tab(self, label):
        self.tap_control(label, self.preview_tab(label))
        return self.preview_tab(label, selected=True)["resource-id"]

    def observe_labels(self, *targets):
        deadline = time.monotonic() + 25
        while time.monotonic() < deadline:
            try:
                nodes = self.ui_nodes()
            except (RuntimeError, subprocess.TimeoutExpired, ET.ParseError):
                continue
            values = {node[field] for node in nodes for field in ("text", "content-desc")}
            matched = [target for target in targets if any(target in value for value in values)]
            if len(matched) == len(targets):
                return {"appNodes": len(nodes), "fixtureLabels": matched,
                        "identifiedNodes": sum(bool(node["resource-id"]) for node in nodes)}
        return None

    def verify_preview(self, *additional_labels):
        observed = self.observe_labels("TDAT Native Course", "TDAT Native Reading", *additional_labels)
        if observed is None:
            raise RuntimeError("Todorbit did not expose the synthetic import preview in its UI tree.")
        return observed

    def failure_diagnostics(self):
        details = {"Launches": self.launches.copy(), "Deliveries": self.deliveries.copy()}
        try:
            xml = self.ui_xml()
            details["VisiblePackages"] = sorted({node.get("package", "") for node in ET.fromstring(xml).iter("node")})
            visible = observe_app_nodes(xml, APP)
            details["TodorbitLabels"] = [
                node["text"] or node["content-desc"] for node in visible
                if node["text"] or node["content-desc"]
            ][:40]
        except (RuntimeError, OSError, ET.ParseError, subprocess.SubprocessError) as error:
            details["UiError"] = str(error)
        try:
            log = self.run("logcat", "-b", "main,system,crash", "-d", "-s",
                           "AndroidRuntime:E", "flutter:I", "ActivityTaskManager:I",
                           "ActivityManager:I", "TDATImportFixture:I")
            details["EmulatorLog"] = [line for line in log.splitlines()
                                      if APP in line or "AndroidRuntime" in line or "flutter" in line
                                      or "TDATImportFixture" in line][-80:]
        except (RuntimeError, OSError, subprocess.SubprocessError) as error:
            details["LogError"] = str(error)
        return details

    def clear(self):
        if self.run("shell", "pm", "clear", APP) != "Success":
            raise RuntimeError("Could not reset the emulator-only candidate between checks.")

    def checkpoint(self):
        names = self.run("shell", "run-as", APP, "ls", DRAFT_DIR).splitlines()
        slots = {name: self.run("exec-out", "run-as", APP, "cat", f"{DRAFT_DIR}/{name}")
                 for name in ("draft-0.json", "draft-1.json") if name in names}
        return draft_checkpoint(slots)

    def native_state(self, instrument, expected):
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            if instrument.poll() is not None:
                stdout, _ = instrument.communicate()
                raise RuntimeError(f"Native instrumentation stopped before {expected}: {stdout[-1500:]}")
            try:
                if self.run("shell", "run-as", APP, "cat", f"{NATIVE_DIR}/state", timeout=3) == expected:
                    return
            except (RuntimeError, subprocess.TimeoutExpired):
                pass
            time.sleep(0.2)
        raise RuntimeError(f"Native instrumentation did not reach {expected}.")

    def native_request(self, name):
        self.run("shell", "run-as", APP, "touch", f"{NATIVE_DIR}/{name}")

    def fixture_log(self):
        return set(self.run("logcat", "-d", "-s", "TDATImportFixture:I").splitlines())

    def require_fixture_event(self, baseline, label):
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            if any(label in line for line in self.fixture_log() - baseline):
                return
            time.sleep(0.2)
        raise RuntimeError(f"Synthetic fixture did not reach {label}.")

    def finish_fixture_activity(self):
        self.run("shell", "am", "broadcast", "-a", "io.tdat.fixtures.RETURN_PICKER", "-p", FIXTURES)

    def verify_app_lock(self, instrument, baseline):
        self.start_fixture("locked")
        self.require_fixture_event(baseline, "lock-query-held")
        self.native_request("cover")
        self.native_state(instrument, "covered")
        self.require_fixture_event(baseline, "overlay-awaiting-return")
        self.finish_fixture_activity()
        if self.observe_labels("Todorbit is locked") is None:
            raise RuntimeError("Todorbit did not lock on the real activity foreground transition.")
        self.native_request("observe-lock")
        self.native_state(instrument, "lock-lease-observed")
        self.run("shell", "run-as", FIXTURES, "touch", "cache/tdat-release-lock")
        self.require_fixture_event(baseline, "lock-data-opened")
        self.native_request("acknowledge-lock")
        self.native_state(instrument, "lock-acknowledged")
        evidence = self.observe_labels("Todorbit is locked")
        if evidence is None:
            raise RuntimeError("App Lock did not remain active after acknowledging the delayed read.")
        labels = {node[field] for node in self.ui_nodes() for field in ("text", "content-desc")}
        if any(unexpected in labels for unexpected in ("TDAT Alternate Course", "Keep this draft", "Start new draft")):
            raise RuntimeError("Locked app exposed unauthorized import preview controls.")
        return dict(evidence, appLockDuringProviderRead=True, lockedLeaseAcknowledged=True)

    def verify_native(self, check):
        command = [*self.prefix, "shell", "am", "instrument", "-w",
                   "-e", "isolated", "true", "-e", "smartImportNative", check, INSTRUMENTATION]
        with subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                              errors="replace") as instrument:
            try:
                self.native_state(instrument, "ready")
                self.start(APP + "/.MainActivity")
                if self.observe_labels("Open navigation menu") is None:
                    raise RuntimeError("Native case did not reach the synthetic workspace.")
                self.native_request("baseline")
                self.native_state(instrument, "baseline-ready")
                self.start_fixture("view")
                self.verify_preview()
                original = self.checkpoint()
                pid = self.run("shell", "pidof", APP)
                if not pid:
                    raise RuntimeError("The native scenario has no Todorbit process.")
                if check != "activity-recreation":
                    label = "Close Smart Import"
                    self.tap_control(label, self.preview_control(label))
                    if self.observe_labels("Open navigation menu") is None:
                        raise RuntimeError("Preview did not return to its foreground workspace.")
                baseline = self.fixture_log()
                if check == "grant-revocation":
                    self.start_fixture("revoke")
                    evidence = self.observe_labels("Todorbit could not read the file")
                    if evidence is None:
                        raise RuntimeError("Revocation did not show the file permission rejection.")
                    self.require_fixture_event(baseline, "query-revoked: granted->denied")
                    if any("revoked-uri-reached-open" in line for line in self.fixture_log() - baseline):
                        raise RuntimeError("The provider saw an open after the grant was revoked.")
                    evidence["grantRevokedDuringQuery"] = True
                elif check == "app-lock":
                    evidence = self.verify_app_lock(instrument, baseline)
                else:
                    if check in ("delayed-picker", "profile-transition"):
                        self.native_request("pick")
                        self.native_state(instrument, "picker-started")
                        self.require_fixture_event(baseline, "picker-awaiting-result")
                    if check == "interrupted-lease":
                        self.start_fixture("lease")
                        self.require_fixture_event(baseline, "leased-query-held")
                    self.native_request("recreate")
                    self.native_state(instrument, "recreated")
                    if self.run("shell", "pidof", APP) != pid or self.checkpoint() != original:
                        raise RuntimeError("Activity recreation lost the original process or draft.")
                    if check == "activity-recreation":
                        self.start_fixture("view")
                        evidence = self.verify_preview()
                    elif check == "profile-transition":
                        self.finish_fixture_activity()
                        self.require_fixture_event(baseline, "picker-result-returned")
                        evidence = self.observe_labels("Open navigation menu")
                        if evidence is None:
                            raise RuntimeError("Replacement profile did not return to its foreground workspace.")
                        labels = {node[field] for node in self.ui_nodes() for field in ("text", "content-desc")}
                        if any(unexpected in labels for unexpected in (
                            "TDAT Alternate Course", "TDAT Native Course", "Keep this draft", "Start new draft",
                        )):
                            raise RuntimeError("Replacement profile exposed a stale picker preview from the previous profile.")
                        evidence["replacementProfileIsolated"] = True
                    else:
                        if check == "delayed-picker":
                            self.finish_fixture_activity()
                            self.require_fixture_event(baseline, "picker-result-returned")
                        if check == "interrupted-lease":
                            self.require_fixture_event(baseline, "leased-query-canceled")
                            self.require_fixture_event(baseline, "leased-query-reopened")
                        evidence = self.verify_preview("Keep this draft", "Start new draft")
                    evidence["activityRestoredFromBundle"] = True
                    if check == "delayed-picker":
                        evidence["pickerResultAfterRecreation"] = True
                    if check == "interrupted-lease":
                        evidence["leasedQueryCanceledAndReopened"] = True
                if self.checkpoint() != original:
                    raise RuntimeError("The native lifecycle changed the retained draft.")
                self.native_request("verify")
                stdout, _ = instrument.communicate(timeout=20)
                if (instrument.returncode or "INSTRUMENTATION_CODE: -1" not in stdout
                        or f"plannerCounts={PLANNER_EMPTY}" not in stdout):
                    raise RuntimeError(f"Native planner checks failed: {stdout[-1500:]}")
                if self.checkpoint() != original:
                    raise RuntimeError("Post-verification check found the retained draft changed.")
                return dict(evidence, pid=pid, draft=original, planner=PLANNER_EMPTY)
            finally:
                if instrument.poll() is None:
                    instrument.kill()
                    instrument.communicate()

    def verify(self, check):
        self.launches.clear()
        self.deliveries.clear()
        self.clear()
        if check in NATIVE:
            return self.verify_native(check)
        pid = None
        if check == "warm-view":
            self.start(APP + "/.MainActivity")
            if self.observe_labels("Open navigation menu") is None:
                raise RuntimeError("Todorbit did not reach its workspace before warm delivery.")
            pid = self.run("shell", "pidof", APP)
            if not pid:
                raise RuntimeError("Todorbit did not start before warm delivery.")
        self.start_fixture("share" if check == "generic-share" else "view")
        observed = self.verify_preview()
        current = self.run("shell", "pidof", APP)
        if not current or (pid and current != pid):
            raise RuntimeError("The app process was lost or recreated during warm delivery.")
        if check == "replacement-protection":
            checkpoint = self.checkpoint()
            # A preview owns the foreground route until it closes. The draft persists.
            label = "Close Smart Import"
            self.tap_control(label, self.preview_control(label))
            self.start_fixture("replacement")
            observed = self.verify_preview("Keep this draft", "Start new draft")
            if self.checkpoint() != checkpoint:
                raise RuntimeError("A different incoming document replaced the retained draft.")
            return dict(observed, pid=current, draft=checkpoint)
        if check == "preview-tabs":
            checkpoint = self.checkpoint()
            calendar = self.tap_tab("Calendar")
            list_tab = self.tap_tab("List")
            observed = self.verify_preview()
            if self.checkpoint() != checkpoint:
                raise RuntimeError("Preview navigation changed the durable draft checkpoint.")
            return dict(observed, pid=current, calendarId=calendar, listId=list_tab, draft=checkpoint)
        if check in ("duplicate-view", "process-recovery"):
            checkpoint = self.checkpoint()
            if check == "process-recovery":
                self.run("shell", "am", "force-stop", APP)
            self.start_fixture("view")
            observed = self.verify_preview()
            after = self.run("shell", "pidof", APP)
            if not after or (after == current) != (check == "duplicate-view"):
                raise RuntimeError("Duplicate delivery or restart did not preserve the expected process boundary.")
            if self.checkpoint() != checkpoint:
                raise RuntimeError("Duplicate delivery or restart changed the retained draft checkpoint.")
            return dict(observed, pid=after, previousPid=current, draft=checkpoint)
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
    scenarios = SCENARIOS
    parser.add_argument("scenario", choices=[*scenarios, "all", "lifecycle", "native", "foreground"], default="all", nargs="?")
    args = parser.parse_args()
    requested = {"all": SCENARIOS, "lifecycle": LIFECYCLE, "native": NATIVE, "foreground": FOREGROUND}.get(args.scenario, [args.scenario])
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
        result["PageSize"] = emulator.check_target()
        try:
            # Add -t for debug/test APKs. Never upgrade an installed package.
            for artifact, package in [(app, APP), (helper, FIXTURES)]:
                emulator.install(artifact, package)
                installed.append(package)
            for check in requested:
                result["Checks"][check] = "FAIL"
                try:
                    result["Observations"][check] = {
                        **emulator.verify(check), "deliveryStarts": emulator.deliveries.copy(),
                    }
                except (RuntimeError, OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
                    result.setdefault("FailureDiagnostics", {})[check] = {
                        "Reason": str(error), **emulator.failure_diagnostics(),
                    }
                else:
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
        if "FAIL" in result["Checks"].values():
            result["Reason"] = "One or more Android scenarios failed. See FailureDiagnostics."
        else:
            result["Status"] = "PASS"
    except Blocked as error:
        result["Status"] = "BLOCKED"
        result["Reason"] = str(error)
    except (ValueError, KeyError, RuntimeError, OSError, subprocess.SubprocessError) as error:
        result["Reason"] = str(error)
    result["DurationSeconds"] = round(time.monotonic() - started, 3)
    print(json.dumps(result))
    return {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["Status"]]


if __name__ == "__main__":
    raise SystemExit(main())
