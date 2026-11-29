#!/usr/bin/env python3
"""Static security and workflow supply-chain hygiene checks for Todorbit."""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ACTION_USES_RE = re.compile(r"^\s*(?:-\s*)?uses:\s*([^\s#]+)")
PINNED_ACTION_RE = re.compile(r"^[^@]+@[0-9a-f]{40}$")
DANGEROUS_RUN_INTERP_RE = re.compile(
    r"\$\{\{\s*(?:github\.head_ref|github\.event\.(?:issue\.(?:title|body)|"
    r"pull_request\.(?:title|body|head\.(?:ref|label))|"
    r"discussion\.(?:title|body)|comment\.body|review\.body|"
    r"head_commit\.message|commits\[[^\]]+\]\.message))\s*\}\}"
)
PRIVATE_KEY_RE = re.compile(r"-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY-----")


def check_workflows(repo_root: Path, require_ci_gate: bool = True) -> list[str]:
    errors: list[str] = []
    workflows_dir = repo_root / ".github" / "workflows"
    if not workflows_dir.is_dir():
        return ["Missing .github/workflows directory."]

    workflow_files = sorted(workflows_dir.glob("*.yml")) + sorted(workflows_dir.glob("*.yaml"))
    if not workflow_files:
        return ["No workflow files found under .github/workflows."]

    found_ci_gate = False
    for wf_path in workflow_files:
        text = wf_path.read_text(encoding="utf-8")
        lines = text.splitlines()
        rel = wf_path.relative_to(repo_root).as_posix()

        perm_match = re.search(r"(?m)^permissions:\s*(.*)$", text)
        if not perm_match:
            errors.append(f"{rel}: missing explicit top-level 'permissions:' block.")
        else:
            perm_value = perm_match.group(1).split("#", 1)[0].strip()
            if perm_value in {"write-all", "read-all"}:
                errors.append(f"{rel}: overly broad top-level permissions '{perm_value}'.")

        if re.search(r"(?m)^  ci-gate:\s*$", text) and re.search(r"(?m)^\s*name:\s*CI Gate\s*$", text):
            found_ci_gate = True

        in_run_block = False
        run_indent = -1
        for idx, line in enumerate(lines, start=1):
            stripped = line.strip()
            indent = len(line) - len(line.lstrip(" "))

            if in_run_block:
                if stripped and indent <= run_indent:
                    in_run_block = False
                elif DANGEROUS_RUN_INTERP_RE.search(line):
                    errors.append(f"{rel}:{idx}: untrusted github.event interpolation inside run step.")

            if re.match(r"^\s*(?:-\s*)?run:\s*", line):
                if DANGEROUS_RUN_INTERP_RE.search(line):
                    errors.append(f"{rel}:{idx}: untrusted github.event interpolation inside run step.")
                if re.match(r"^\s*(?:-\s*)?run:\s*[|>][0-9+-]*(?:\s+#.*)?$", line):
                    in_run_block = True
                    run_indent = indent

            uses_match = ACTION_USES_RE.match(line)
            if uses_match:
                ref = uses_match.group(1)
                if not ref.startswith("./") and not PINNED_ACTION_RE.match(ref):
                    errors.append(f"{rel}:{idx}: action '{ref}' must be pinned to a full 40-char commit SHA.")

                if ref.startswith("actions/checkout@"):
                    step_start = idx - 1
                    while step_start > 0 and not re.match(r"^\s*-\s+", lines[step_start]):
                        if (len(lines[step_start]) - len(lines[step_start].lstrip(" "))) < indent:
                            break
                        step_start -= 1
                    step_indent = len(lines[step_start]) - len(lines[step_start].lstrip(" "))
                    step_lines = [lines[step_start]]
                    for look_line in lines[step_start + 1:]:
                        if look_line.strip() and (len(look_line) - len(look_line.lstrip(" "))) <= step_indent:
                            break
                        step_lines.append(look_line)
                    has_persist_false = any(
                        re.match(r"^\s*persist-credentials:\s*false(?:\s+#.*)?$", item)
                        for item in step_lines
                    )
                    if not has_persist_false:
                        errors.append(f"{rel}:{idx}: actions/checkout must set 'persist-credentials: false'.")

    if require_ci_gate and not found_ci_gate:
        errors.append("Missing aggregate 'ci-gate' ('CI Gate') job in .github/workflows/.")

    return errors


def check_android_and_dotnet_config(repo_root: Path) -> list[str]:
    errors: list[str] = []

    settings = repo_root / "android" / "settings.gradle.kts"
    if settings.is_file():
        content = settings.read_text(encoding="utf-8")
        kotlin_match = re.search(r'id\("org\.jetbrains\.kotlin\.android"\)\s+version\s+"([^"]+)"', content)
        if not kotlin_match:
            errors.append("android/settings.gradle.kts: missing org.jetbrains.kotlin.android plugin version.")
        else:
            version_parts = tuple(int(part) for part in re.findall(r"\d+", kotlin_match.group(1))[:3])
            if version_parts < (2, 4, 20):
                errors.append(
                    f"android/settings.gradle.kts: Kotlin {kotlin_match.group(1)} is below fixed threshold 2.4.20 (CVE-2026-53914)."
                )

    wrapper = repo_root / "android" / "gradle" / "wrapper" / "gradle-wrapper.properties"
    if wrapper.is_file():
        props = wrapper.read_text(encoding="utf-8")
        if "distributionUrl=http\\://" in props or "distributionUrl=http://" in props:
            errors.append("android/gradle/wrapper/gradle-wrapper.properties: insecure http:// distributionUrl.")
        if not re.search(r"(?m)^distributionSha256Sum=[0-9a-f]{64}\s*$", props):
            errors.append("android/gradle/wrapper/gradle-wrapper.properties: missing valid distributionSha256Sum.")

    manifest = repo_root / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    if manifest.is_file():
        manifest_text = manifest.read_text(encoding="utf-8")
        if 'android:allowBackup="false"' not in manifest_text:
            errors.append("android/app/src/main/AndroidManifest.xml: missing android:allowBackup=\"false\".")
        if 'android:usesCleartextTraffic="true"' in manifest_text:
            errors.append("android/app/src/main/AndroidManifest.xml: usesCleartextTraffic must not be true.")

    widget_csproj = repo_root / "experiments" / "widget-shell-probe" / "widget-shell-probe.csproj"
    if widget_csproj.is_file():
        csproj_text = widget_csproj.read_text(encoding="utf-8")
        if "<EnableNETAnalyzers>true</EnableNETAnalyzers>" not in csproj_text:
            errors.append("experiments/widget-shell-probe/widget-shell-probe.csproj: EnableNETAnalyzers must be true.")

    main_activity = repo_root / "android" / "app" / "src" / "main" / "kotlin" / "io" / "github" / "hik4" / "todorbit" / "MainActivity.kt"
    if main_activity.is_file():
        act_text = main_activity.read_text(encoding="utf-8")
        for req_term, desc in (
            ("signal.isCanceled", "MainActivity.kt must check signal.isCanceled before allowing authentication"),
            ("currentAuthSessionId", "MainActivity.kt must track currentAuthSessionId against stale/superseded callbacks"),
            ("activityVisible", "MainActivity.kt must verify activityVisible before/during authentication"),
        ):
            if req_term not in act_text:
                errors.append(desc)

    notices = repo_root / "THIRD_PARTY_NOTICES.md"
    if notices.is_file():
        notices_text = notices.read_text(encoding="utf-8")
        for required_term in ("NOTICES.Z", "androidx.core:core", "apksig"):
            if required_term not in notices_text:
                errors.append(f"THIRD_PARTY_NOTICES.md: missing required Android/third-party component reference '{required_term}'.")

    return errors


def check_source_patterns(repo_root: Path) -> list[str]:
    errors: list[str] = []
    for root_dir in ("lib", "experiments", "tools"):
        base = repo_root / root_dir
        if not base.is_dir():
            continue
        for file_path in sorted(base.rglob("*")):
            if not file_path.is_file():
                continue
            if any(part in {"build", ".build", ".buildlog", "obj", "bin", "__pycache__"} for part in file_path.parts):
                continue
            if file_path.suffix not in {".dart", ".py", ".ps1", ".cs", ".kt", ".java"}:
                continue
            rel = file_path.relative_to(repo_root).as_posix()
            text = file_path.read_text(encoding="utf-8", errors="replace")
            if PRIVATE_KEY_RE.search(text) and not rel.startswith("tools/test_"):
                errors.append(f"{rel}: embedded private key material detected.")
            if file_path.suffix == ".dart" and re.search(r"\brunInShell\s*:\s*true\b", text):
                errors.append(f"{rel}: runInShell: true is disallowed in Dart production code.")
    return errors


def run_all_checks(repo_root: Path, require_ci_gate: bool = True) -> list[str]:
    return (
        check_workflows(repo_root, require_ci_gate=require_ci_gate)
        + check_android_and_dotnet_config(repo_root)
        + check_source_patterns(repo_root)
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run static security hygiene checks.")
    parser.add_argument("--repo-root", default=str(Path(__file__).resolve().parents[1]))
    parser.add_argument("--no-require-ci-gate", action="store_true")
    args = parser.parse_args(argv)

    repo_root = Path(args.repo_root).resolve()
    errors = run_all_checks(repo_root, require_ci_gate=not args.no_require_ci_gate)
    if errors:
        for err in errors:
            print(f"[SECURITY HYGIENE FAIL] {err}", file=sys.stderr)
        return 1
    print("Security hygiene checks passed cleanly.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
