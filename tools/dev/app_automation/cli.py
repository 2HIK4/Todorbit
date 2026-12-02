"""Execute a bounded, declarative TDAT application scenario in one owned session."""

import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

from tools.dev.app_automation.persistent_sessions import (
    cleanup_persistent_session, create_persistent_session, list_all_sessions,
    resume_session, show_persistent_session,
)
from tools.dev.app_automation.session import (
    Blocked, RUNS, RUN_ID, Session, artifact, cleanup, element,
    regular_path, run_directory, safe_input, save_json, source_identity,
)
from tools.dev.app_automation.state import assert_subset
from tools.dev.app_automation.windows_desktop import ForegroundUnavailable, reserve_foreground
from tools.dev.app_automation.windows_process import ROOT, hash_file

SCENARIOS = Path(__file__).with_name("scenarios")
FOREGROUND = {"click", "drag", "resize", "scroll", "keys", "text"}
OPERATIONS = FOREGROUND | {
    "inspect", "invoke", "assert-ui", "assert-db", "assert-draft",
    "screenshot", "restart",
}
SAFE_NAME = re.compile(r"[a-z][a-z0-9-]{0,63}")
SELECTOR_FIELDS = {"selector", "wait", "limit", "includeValues"}
ASSERTION_FIELDS = {"expect", "wait", "stableMs", "sameAs", "preserve", "record"}
POSITION_FIELDS = SELECTOR_FIELDS | {"at", "anchor", "clientSize", "holdMs", "settleMs"}
GESTURE_FIELDS = POSITION_FIELDS | {"by", "moves", "segments", "cancel", "captureHeld"}
STEP_FIELDS = {
    "inspect": SELECTOR_FIELDS,
    "invoke": SELECTOR_FIELDS | {"optionalUIA"},
    "assert-ui": ASSERTION_FIELDS | SELECTOR_FIELDS | {"absent"},
    "assert-db": ASSERTION_FIELDS,
    "assert-draft": ASSERTION_FIELDS | {"title", "row"},
    "click": POSITION_FIELDS,
    "scroll": POSITION_FIELDS | {"notches"},
    "drag": GESTURE_FIELDS,
    "resize": GESTURE_FIELDS,
    "keys": {"keys", "settleMs"},
    "text": {"value", "settleMs"},
    "screenshot": set(),
    "restart": {"redeliver"},
}



def scenario_file(name, custom):
    if custom:
        return safe_input(custom)
    if not SAFE_NAME.fullmatch(name or ""):
        raise ValueError("Supply a registered scenario name or -ScenarioFile.")
    return safe_input(SCENARIOS / f"{name}.json")


def check_scenario(data):
    if data.get("version") != 1 or data.get("platform") != "windows":
        raise ValueError("A version-1 Windows scenario is required.")
    if data.keys() - {"version", "platform", "smartImport", "fixture", "fixtureRequired", "steps"}:
        raise ValueError("Unknown scenario configuration fields.")
    steps = data["steps"]
    if not isinstance(steps, list) or not 1 <= len(steps) <= 50:
        raise ValueError("Expected 1–50 ordered scenario steps.")
    names = set()
    for step in steps:
        op, name = step["op"], step["id"]
        if op not in OPERATIONS or not SAFE_NAME.fullmatch(name) or name in names:
            raise ValueError(f"Unknown operation or invalid/duplicate step ID: {op}, {name}")
        if op.startswith("assert-") and not (
            any(step.get(key) for key in ("expect", "sameAs", "preserve"))
            or step.get("absent") is True or step.get("record") is True
        ):
            raise ValueError(f"Assertion {name} requires an expectation or record: true.")
        unknown = step.keys() - STEP_FIELDS[op] - {"id", "op"}
        if unknown:
            raise ValueError(f"Unknown fields in {name}: {', '.join(sorted(unknown))}")
        previous = list(step.get("preserve", {}).values())
        if "sameAs" in step:
            previous.append(step["sameAs"])
        if any(reference not in names for reference in previous):
            raise ValueError(f"{name} references a state that has not yet been recorded.")
        names.add(name)
        selector = step.get("selector", {})
        if not isinstance(selector, dict) or selector.keys() - {"label", "role", "scope"}:
            raise ValueError("Selectors support exact label, MSAA role and observation subtree path.")
        if set(selector) & {"label", "scope"} and not all(
            isinstance(selector[k], str) and 0 < len(selector[k]) <= 300
            for k in set(selector) & {"label", "scope"}
        ):
            raise ValueError("Invalid selector label or subtree path.")
        if "scope" in selector and not re.fullmatch(r"0(?:/[0-9]+){0,31}", selector["scope"]):
            raise ValueError("A subtree path must come from the current observation.")
        if op in {"invoke", "assert-ui"} and not selector.get("label"):
            raise ValueError(f"{op} requires an exact label.")
        if not 0 <= step.get("stableMs", 0) <= 1500:
            raise ValueError("Stable-state duration exceeds 1500 ms.")
        if not 0 <= step.get("wait", 4) <= 15 or not 1 <= step.get("limit", 50) <= 150:
            raise ValueError("Observation wait or result count exceeds its bound.")
        if op in FOREGROUND:
            if not 0 <= step.get("holdMs", 0) <= 500 or not 0 <= step.get("settleMs", 0) <= 1000:
                raise ValueError("Pointer hold or settle duration exceeds its bound.")
            if op == "text" and (not isinstance(step["value"], str) or len(step["value"]) > 200):
                raise ValueError("Text input is limited to 200 characters.")
            if op == "scroll" and not 1 <= abs(step["notches"]) <= 12:
                raise ValueError("Supply 1–12 signed wheel notches.")


def capture(session, name):
    session.require_live()
    path = session.root / f"{name}.png"
    captured = subprocess.run(
        [sys.executable, "-m", "tools.dev.app_automation.windows_desktop",
         str(session.process.pid), str(session.desktop.hwnd)],
        cwd=ROOT, stdin=subprocess.DEVNULL, capture_output=True, timeout=3,
        creationflags=subprocess.CREATE_NO_WINDOW,
    )
    if captured.returncode or not captured.stdout.startswith(b"\x89PNG"):
        raise RuntimeError("Client screenshot failed: " + captured.stderr.decode(errors="replace")[:300])
    image = captured.stdout
    with path.open("xb") as handle:
        handle.write(image)
    return {"path": path.name, "sha256": hash_file(path), "capture": "PrintWindow client"}


def pointer_points(session, step):
    desktop = session.desktop
    with desktop.physical_pixels():
        if "clientSize" in step and tuple(step["clientSize"]) != desktop.client()[2:]:
            raise RuntimeError("Client size differs from the measured coordinate checkpoint.")
        if "selector" in step:
            node = element(session.observe(step))
            if not node["visible"] or not node["enabled"]:
                raise RuntimeError("Pointer selector is not visible and enabled.")
            x, y, w, h = node["bounds"]
            if w <= 0 or h <= 0:
                raise RuntimeError("Pointer selector has no usable bounds.")
            fx, fy = step.get("anchor", [0.5, 0.5])
            if not all(0 <= n <= 1 for n in (fx, fy)):
                raise ValueError("Anchor fractions must be inside the selected element.")
            left, top, _, _ = desktop.client()
            origin = [x + round(fx * (w - 1)) - left, y + round(fy * (h - 1)) - top]
        else:
            origin = step["at"]
        points = [desktop.point(origin)]
        if step["op"] in {"drag", "resize"}:
            if "moves" in step:
                moves = step["moves"]
            else:
                dx, dy = step["by"]
                segments = step.get("segments", 8)
                if type(segments) is not int or not 3 <= segments <= 24:
                    raise ValueError("A segmented gesture needs 3–24 moves.")
                moves = [[round(dx * n / segments), round(dy * n / segments)]
                         for n in range(1, segments + 1)]
            if not 3 <= len(moves) <= 24:
                raise ValueError("A segmented gesture needs 3–24 moves.")
            points.extend(desktop.point([origin[0] + x, origin[1] + y]) for x, y in moves)
        return points


def execute(session, step, saved):
    op = step["op"]
    if op == "inspect":
        data = session.observe(step)
        return {"completeTree": data["Complete"], "matchCount": data["MatchCount"],
                "elements": [element({
            "Complete": True, "MatchCount": 1, "Elements": [node],
        }) for node in data["Elements"]]}
    if op == "invoke":
        if step.get("optionalUIA") and session.winapp:
            if session.input_started:
                raise RuntimeError("WinApp activation is only available before physical input starts.")
            session.require_live()
            selector = step["selector"]
            # Resolve the same exact match via the owned MSAA tree before calling UIA.
            matched = element(session.observe(step))
            observed = session.winapp_ui("invoke", selector["label"])
            return {"matched": matched, "backend": "WinApp UIA", "evidence": observed}
        return {"matched": element(session.observe(step, "invoke")),
                "evidence": "action dispatched"}
    if op in {"assert-ui", "assert-draft", "assert-db"}:
        def read():
            if op == "assert-ui":
                data = session.observe(dict(step, wait=min(1, step.get("wait", 4))), allow_unavailable=True)
                if not data["Available"]:
                    raise AssertionError("The owned Flutter child exposed no labelled MSAA tree.")
                if not data["Elements"] and data["Complete"] and step.get("absent"):
                    return {"exists": False}
                return {"exists": True, **element(data)}
            if op == "assert-draft":
                return session.draft(step["title"], step.get("row"))
            return session.database()

        deadline = time.monotonic() + step.get("wait", 4)
        stable_since = None
        while True:
            try:
                actual = read()
                if actual is None:
                    raise AssertionError("State is not available.")
                if "sameAs" in step and actual != saved[step["sameAs"]]:
                    prior = saved[step["sameAs"]]
                    differences = sorted(key for key in actual.keys() | prior.keys()
                                         if key not in actual or key not in prior or actual[key] != prior[key])
                    raise AssertionError(f"State differs from {step['sameAs']} in {', '.join(differences)}.")
                for field, prior in step.get("preserve", {}).items():
                    assert_subset(actual, {field: saved[prior][field]})
                assert_subset(actual, step.get("expect", {}))
                if step.get("absent"):
                    assert_subset(actual, {"exists": False})
                now = time.monotonic()
                if stable_since is None:
                    stable_since = now
                if (now - stable_since) * 1000 >= step.get("stableMs", 0):
                    saved[step["id"]] = actual
                    return actual
                if now >= deadline:
                    raise AssertionError("Expectation did not remain stable within the wait budget.")
                time.sleep(0.15)
            except AssertionError:
                stable_since = None
                if time.monotonic() >= deadline:
                    raise
                time.sleep(0.15)
    if op == "screenshot":
        return capture(session, step["id"])
    if op == "restart":
        session.close()
        if not step.get("redeliver"):
            session.arguments = []
        session.open()
        return session.receipt["instances"][-1]
    session.require_live()
    desktop = session.desktop
    points = None if op in {"keys", "text"} else pointer_points(session, step)
    evidence = {}
    with desktop.ready_for_input(activate=not session.input_started):
        session.input_started = True
        if op == "keys":
            desktop.shortcut(step["keys"])
        elif op == "text":
            desktop.text(step["value"])
        else:
            def active():
                evidence["heldScreenshot"] = capture(session, step["id"] + "-held")

            desktop.pointer(points, hold_ms=step.get("holdMs", 0),
                            cancel=step.get("cancel", False), scroll=step.get("notches", 0),
                            active=active if step.get("captureHeld") else None)
            evidence["screenPoints"] = points
        if step.get("settleMs"):
            time.sleep(step["settleMs"] / 1000)
    return {"evidence": "input dispatched", **evidence}


def run(args):
    root = run_directory()
    receipt = {"version": 1, "session": root.name, "worktree": str(ROOT),
               "platform": "windows", "isolation": "portable-copy and new Roaming/Local",
               "backend": "MSAA with opt-in foreground SendInput", "steps": [],
               "evidenceReuse": "ineligible",
               "capabilities": ["msaa", "read-only-state", "client-capture", "restart", "job-cleanup"],
               "foregroundAuthorized": args.interactive_input,
               "environment": {"os": sys.platform, "version": sys.getwindowsversion().build if os.name == "nt" else None,
                               "python": sys.version.split()[0]},
               "processStopped": True, "cleanup": "retained"}
    session = None
    resources = ExitStack()
    try:
        receipt["toolkitSource"] = source_identity()
        path = scenario_file(args.target, args.scenario_file)
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        check_scenario(data)
        declared_steps = data["steps"]
        if args.through_step:
            index = next((i for i, step in enumerate(declared_steps) if step["id"] == args.through_step), None)
            if index is None:
                raise ValueError("The named -ThroughStep is absent from the scenario.")
            data["steps"] = data["steps"][:index + 1]
            receipt["throughStep"] = args.through_step
        receipt["scenario"] = {"path": path.relative_to(ROOT).as_posix(), "sha256": hash_file(path)}
        receipt["steps"] = [
            {"id": step["id"], "op": step["op"], "status": "NOT RUN" if i < len(data["steps"]) else "SKIPPED"}
            for i, step in enumerate(declared_steps)
        ]
        if os.name != "nt":
            raise Blocked("Live application automation requires Windows.")
        physical = any(step["op"] in FOREGROUND for step in data["steps"])
        if physical and not args.interactive_input:
            raise Blocked("This scenario needs the foreground desktop. Supply -InteractiveInput explicitly.")
        if not args.binary:
            raise Blocked("Supply a staged TDAT portable Release with -ApplicationBinary.")
        winapp = None
        if args.winapp_binary:
            if not args.interactive_input:
                raise Blocked("WinApp invocation can change foreground. Supply -InteractiveInput.")
            winapp = safe_input(args.winapp_binary)
            if winapp.name.lower() != "winapp.exe":
                raise ValueError("Supply the trusted staged WinApp CLI executable.")
            receipt["winappSha256"] = hash_file(winapp)
            receipt["capabilities"].append("optional-winapp-uia")
        source = safe_input(args.binary)
        if not any(source.is_relative_to(ROOT / subdir) for subdir in ("build", ".buildlog")):
            raise ValueError("Stage the trusted portable bundle under build or .buildlog.")
        binary, receipt["artifact"] = artifact(source, root, bool(data.get("smartImport")))
        if args.artifact_manifest:
            manifest = safe_input(args.artifact_manifest)
            metadata = json.loads(manifest.read_text(encoding="utf-8-sig"))
            supplied = metadata["receipt"]
            hashes = receipt["artifact"]["hashes"]
            if (supplied["mainSha256"].lower(), supplied["aotSha256"].lower()) != (hashes["exe"], hashes["aot"]):
                raise ValueError("Artifact manifest disagrees with the actual EXE or AOT hash.")
            receipt["artifact"].update(build=metadata["build"], sourceCommit=metadata["source"],
                                       manifestSha256=hash_file(manifest))
            for key in ("sourceBase", "applicationSourceDiffSha256"):
                if key in metadata:
                    receipt["artifact"][key] = metadata[key]
        fixture_path = args.fixture or data.get("fixture")
        fixture = None
        if data.get("fixtureRequired") and not fixture_path:
            raise Blocked("Supply the synthetic .todorbit input with -Fixture.")
        if fixture_path:
            original = safe_input(fixture_path)
            if original.suffix.lower() != ".todorbit":
                raise ValueError("Use a synthetic .todorbit fixture.")
            fixture = root / "input" / original.name
            fixture.parent.mkdir()
            fixture.write_bytes(original.read_bytes())
            receipt["fixture"] = {"path": original.relative_to(ROOT).as_posix(),
                                  "sha256": hash_file(fixture)}
        (root / "roaming").mkdir()
        (root / "local").mkdir()
        if physical:
            receipt["capabilities"].append("foreground-sendinput")
        if physical or winapp:
            resources.enter_context(reserve_foreground())
        session = Session(root, binary, fixture, receipt)
        session.winapp = winapp
        session.open()
        saved = {}
        for step, record in zip(data["steps"], receipt["steps"]):
            started = time.monotonic()
            try:
                record["result"] = execute(session, step, saved)
                record["status"] = "PASS"
            except ForegroundUnavailable as error:
                record.update(status="BLOCKED", reason=str(error))
                raise
            except Exception as error:
                record.update(status="FAIL", reason=str(error))
                raise
            finally:
                record["elapsedMs"] = round((time.monotonic() - started) * 1000)
        receipt["status"] = "PASS"
    except (Blocked, ForegroundUnavailable) as error:
        receipt.update(status="BLOCKED", reason=str(error))
    except Exception as error:
        receipt.update(status="FAIL", reason=str(error))
        if session and session.desktop:
            try:
                details = session.observe({"limit": 32, "wait": 0})
                receipt["failureUI"] = [
                    {"label": item["Label"], "role": item["Role"], "state": item["State"]}
                    for item in details["Elements"] if item["Label"]
                ]
            except Exception as observation_error:
                receipt["failureUIError"] = str(observation_error)
            try:
                receipt["failureScreenshot"] = capture(session, "failure")
            except Exception as capture_error:
                receipt["failureScreenshotError"] = str(capture_error)
    finally:
        if session:
            try:
                session.close()
            except Exception as error:
                receipt.update(status="FAIL", stopError=str(error))
        resources.close()
        path = root / "result.json"
        save_json(path, receipt)
        if receipt["status"] == "PASS" and not args.keep_session:
            try:
                cleanup(root, receipt["processStopped"])
                receipt["cleanup"] = "PASS"
            except Exception as error:
                receipt.update(status="FAIL", cleanup="FAIL", cleanupError=str(error))
            save_json(path, receipt)
    summary = {"status": receipt["status"], "receipt": str(path), "session": root.name,
               "instances": receipt.get("instances", []),
               "checks": {step["id"]: step["status"] for step in receipt["steps"]},
               "reason": receipt.get("reason") or receipt.get("stopError") or receipt.get("cleanupError")}
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "command",
        choices=[
            "run", "list", "show", "cleanup",
            "sessions", "session-create", "session-resume", "session-show", "session-cleanup",
        ],
    )
    parser.add_argument("target", nargs="?")
    parser.add_argument("--binary")
    parser.add_argument("--winapp-binary")
    parser.add_argument("--fixture")
    parser.add_argument("--scenario-file")
    parser.add_argument("--artifact-manifest")
    parser.add_argument("--through-step")
    parser.add_argument("--interactive-input", action="store_true")
    parser.add_argument("--keep-session", action="store_true")
    args = parser.parse_args()
    try:
        if args.command == "run":
            names = (args.target or "").split(",")
            if len(names) == 1:
                result = run(args)
            else:
                if (len(names) > 4 or len(set(names)) != len(names) or
                        not all(SAFE_NAME.fullmatch(name) for name in names) or
                        args.scenario_file or args.through_step):
                    raise ValueError("A batch needs 2–4 distinct scenario names and no custom file or prefix.")
                runs = []
                for name in names:
                    args.target = name
                    runs.append({"scenario": name, **run(args)})
                status = next((value for value in ("FAIL", "BLOCKED")
                               if any(case["status"] == value for case in runs)), "PASS")
                result = {"status": status, "runs": runs}
        elif args.command == "list":
            result = {"status": "PASS", "scenarios": sorted(path.stem for path in SCENARIOS.glob("*.json"))}
        elif args.command == "sessions":
            result = list_all_sessions()
        elif args.command == "session-create":
            result = create_persistent_session(args.target, args.binary)
        elif args.command == "session-resume":
            result = resume_session(args.target, args.binary)
        elif args.command == "session-show":
            result = show_persistent_session(args.target)
        elif args.command == "session-cleanup":
            result = cleanup_persistent_session(args.target)
        else:
            if not RUN_ID.fullmatch(args.target or ""):
                raise ValueError("Pass the exact closed session ID from its TDAT receipt.")
            root = RUNS / args.target
            path = regular_path(root / "result.json")
            receipt = json.loads(path.read_text(encoding="utf-8"))
            if args.command == "show":
                print(json.dumps(receipt, ensure_ascii=True))
                return 0
            cleanup(root, True)
            receipt["cleanup"] = "PASS"
            save_json(path, receipt)
            result = {"status": "PASS", "session": args.target, "receipt": str(path)}
    except Exception as error:
        result = {"status": "FAIL", "reason": str(error)}
    print(json.dumps(result, ensure_ascii=True))
    return {"PASS": 0, "FAIL": 1, "BLOCKED": 2}[result["status"]]


if __name__ == "__main__":
    sys.exit(main())
