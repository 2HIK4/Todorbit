#!/usr/bin/env python3
"""Generate a deterministic SPDX 2.3 Software Bill of Materials (SBOM) for Todorbit."""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT_SPDX_ID = "SPDXRef-Todorbit-App"
DEFAULT_CREATED = "2026-11-28T00:00:00Z"


def sanitize_spdx_id(value: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9.-]+", "-", value).strip("-")
    return cleaned or "item"


def read_pubspec_version(repo_root: Path) -> str:
    pubspec = (repo_root / "pubspec.yaml").read_text(encoding="utf-8")
    match = re.search(r"(?m)^version:\s*([^\s#]+)", pubspec)
    return match.group(1) if match else "0.0.0"


def parse_pubspec_lock(lock_path: Path) -> list[dict[str, str]]:
    if not lock_path.is_file():
        return []
    packages: list[dict[str, str]] = []
    current: dict[str, str] | None = None
    in_packages = False
    for raw_line in lock_path.read_text(encoding="utf-8").splitlines():
        if not raw_line.strip() or raw_line.lstrip().startswith("#"):
            continue
        if re.match(r"^packages:\s*$", raw_line):
            in_packages = True
            continue
        if in_packages and not raw_line.startswith(" "):
            break
        if not in_packages:
            continue
        pkg_match = re.match(r"^  ([A-Za-z0-9_.-]+):\s*$", raw_line)
        if pkg_match:
            if current is not None:
                packages.append(current)
            current = {"name": pkg_match.group(1), "ecosystem": "pub"}
            continue
        if current is None:
            continue
        kv_match = re.match(r"^    ([A-Za-z0-9_]+):\s*(.+?)\s*$", raw_line)
        if kv_match:
            key, val = kv_match.group(1), kv_match.group(2).strip().strip('"').strip("'")
            if key in {"dependency", "source", "version"}:
                current[key] = val
            continue
        nested_match = re.match(r"^      sha256:\s*(.+?)\s*$", raw_line)
        if nested_match:
            sha_val = nested_match.group(1).strip().strip('"').strip("'")
            if re.fullmatch(r"[0-9a-f]{64}", sha_val):
                current["sha256"] = sha_val
    if current is not None:
        packages.append(current)
    return sorted(packages, key=lambda item: item["name"])


def parse_nuget_csproj(repo_root: Path) -> list[dict[str, str]]:
    packages: list[dict[str, str]] = []
    for csproj in sorted(repo_root.rglob("*.csproj")):
        rel = csproj.relative_to(repo_root).as_posix()
        if any(part in {"build", ".build", ".buildlog", "obj", "bin"} for part in csproj.parts):
            continue
        tree = ET.parse(csproj)
        for elem in tree.getroot().iter():
            tag = elem.tag.split("}", 1)[-1]
            if tag == "PackageReference":
                name = elem.attrib.get("Include", "").strip()
                version = elem.attrib.get("Version", "").strip()
                if name and version:
                    packages.append({
                        "name": name,
                        "version": version,
                        "ecosystem": "nuget",
                        "source": rel,
                    })
    deduped = {(p["name"], p["version"]): p for p in packages}
    return [deduped[key] for key in sorted(deduped)]


def parse_gradle_components(repo_root: Path) -> list[dict[str, str]]:
    components: list[dict[str, str]] = []
    settings_path = repo_root / "android" / "settings.gradle.kts"
    if settings_path.is_file():
        settings_text = settings_path.read_text(encoding="utf-8")
        for plugin_id, version in re.findall(r'id\("([^"]+)"\)\s+version\s+"([^"]+)"', settings_text):
            components.append({
                "name": plugin_id,
                "version": version,
                "ecosystem": "gradle-plugin",
            })
    app_gradle = repo_root / "android" / "app" / "build.gradle.kts"
    if app_gradle.is_file():
        gradle_text = app_gradle.read_text(encoding="utf-8")
        for line in gradle_text.splitlines():
            match = re.search(
                r'(?:implementation|api|testImplementation|androidTestImplementation|githubImplementation)\s*\(\s*"([A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+:[^"$]+)"\s*\)',
                line,
            )
            if match:
                group, artifact, version = match.group(1).split(":", 2)
                components.append({
                    "name": f"{group}:{artifact}",
                    "version": version,
                    "ecosystem": "maven",
                })
    wrapper_props = repo_root / "android" / "gradle" / "wrapper" / "gradle-wrapper.properties"
    if wrapper_props.is_file():
        props_text = wrapper_props.read_text(encoding="utf-8")
        url_match = re.search(r"distributionUrl=.*gradle-([0-9][0-9A-Za-z.-]*)-(?:bin|all)\.zip", props_text)
        sha_match = re.search(r"distributionSha256Sum=([0-9a-f]{64})", props_text)
        if url_match:
            entry = {
                "name": "gradle-wrapper",
                "version": url_match.group(1),
                "ecosystem": "gradle-wrapper",
            }
            if sha_match:
                entry["sha256"] = sha_match.group(1)
            components.append(entry)
    deduped = {(c["ecosystem"], c["name"], c["version"]): c for c in components}
    return [deduped[key] for key in sorted(deduped)]


def resolve_created_timestamp(repo_root: Path, explicit: str | None) -> str:
    if explicit:
        return explicit
    try:
        proc = subprocess.run(
            ["git", "-C", str(repo_root), "log", "-1", "--format=%ct"],
            capture_output=True,
            text=True,
            check=True,
        )
        raw = proc.stdout.strip()
        if raw:
            return datetime.fromtimestamp(int(raw), tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return DEFAULT_CREATED


def build_sbom(repo_root: Path, created: str | None = None) -> dict:
    app_version = read_pubspec_version(repo_root)
    pub_packages = parse_pubspec_lock(repo_root / "pubspec.lock")
    nuget_packages = parse_nuget_csproj(repo_root)
    gradle_packages = parse_gradle_components(repo_root)

    packages = [
        {
            "name": "Todorbit",
            "SPDXID": ROOT_SPDX_ID,
            "versionInfo": app_version,
            "downloadLocation": "https://github.com/2HIK4/Todorbit",
            "filesAnalyzed": False,
            "licenseConcluded": "NOASSERTION",
            "licenseDeclared": "NOASSERTION",
            "copyrightText": "NOASSERTION",
            "supplier": "Organization: 2HIK4",
        }
    ]
    relationships = [
        {
            "spdxElementId": "SPDXRef-DOCUMENT",
            "relationshipType": "DESCRIBES",
            "relatedSpdxElement": ROOT_SPDX_ID,
        }
    ]

    for pkg in pub_packages:
        spdx_id = f"SPDXRef-pub-{sanitize_spdx_id(pkg['name'])}"
        version = pkg.get("version", "0.0.0")
        entry: dict = {
            "name": pkg["name"],
            "SPDXID": spdx_id,
            "versionInfo": version,
            "downloadLocation": "https://pub.dev/packages/" + pkg["name"] if pkg.get("source") == "hosted" else "NOASSERTION",
            "filesAnalyzed": False,
            "licenseConcluded": "NOASSERTION",
            "licenseDeclared": "NOASSERTION",
            "copyrightText": "NOASSERTION",
        }
        if pkg.get("source") == "hosted":
            entry["externalRefs"] = [
                {
                    "referenceCategory": "PACKAGE-MANAGER",
                    "referenceType": "purl",
                    "referenceLocator": f"pkg:pub/{pkg['name']}@{version}",
                }
            ]
        if "sha256" in pkg:
            entry["checksums"] = [{"algorithm": "SHA256", "checksumValue": pkg["sha256"]}]
        packages.append(entry)
        rel_type = "DEV_DEPENDENCY_OF" if pkg.get("dependency") == "direct dev" else "DEPENDS_ON"
        relationships.append({
            "spdxElementId": ROOT_SPDX_ID if rel_type == "DEPENDS_ON" else spdx_id,
            "relationshipType": rel_type,
            "relatedSpdxElement": spdx_id if rel_type == "DEPENDS_ON" else ROOT_SPDX_ID,
        })

    for pkg in nuget_packages:
        spdx_id = f"SPDXRef-nuget-{sanitize_spdx_id(pkg['name'])}-{sanitize_spdx_id(pkg['version'])}"
        packages.append({
            "name": pkg["name"],
            "SPDXID": spdx_id,
            "versionInfo": pkg["version"],
            "downloadLocation": f"https://www.nuget.org/packages/{pkg['name']}/{pkg['version']}",
            "filesAnalyzed": False,
            "licenseConcluded": "NOASSERTION",
            "licenseDeclared": "NOASSERTION",
            "copyrightText": "NOASSERTION",
            "externalRefs": [
                {
                    "referenceCategory": "PACKAGE-MANAGER",
                    "referenceType": "purl",
                    "referenceLocator": f"pkg:nuget/{pkg['name']}@{pkg['version']}",
                }
            ],
        })
        relationships.append({
            "spdxElementId": ROOT_SPDX_ID,
            "relationshipType": "DEPENDS_ON",
            "relatedSpdxElement": spdx_id,
        })

    for comp in gradle_packages:
        spdx_id = f"SPDXRef-{sanitize_spdx_id(comp['ecosystem'])}-{sanitize_spdx_id(comp['name'])}-{sanitize_spdx_id(comp['version'])}"
        entry = {
            "name": comp["name"],
            "SPDXID": spdx_id,
            "versionInfo": comp["version"],
            "downloadLocation": "NOASSERTION",
            "filesAnalyzed": False,
            "licenseConcluded": "NOASSERTION",
            "licenseDeclared": "NOASSERTION",
            "copyrightText": "NOASSERTION",
        }
        if comp["ecosystem"] == "maven":
            group, artifact = comp["name"].split(":", 1)
            entry["externalRefs"] = [
                {
                    "referenceCategory": "PACKAGE-MANAGER",
                    "referenceType": "purl",
                    "referenceLocator": f"pkg:maven/{group}/{artifact}@{comp['version']}",
                }
            ]
        if "sha256" in comp:
            entry["checksums"] = [{"algorithm": "SHA256", "checksumValue": comp["sha256"]}]
        packages.append(entry)
        relationships.append({
            "spdxElementId": ROOT_SPDX_ID,
            "relationshipType": "DEPENDS_ON",
            "relatedSpdxElement": spdx_id,
        })

    digest_input = json.dumps(packages, sort_keys=True, separators=(",", ":")).encode("utf-8")
    content_hash = hashlib.sha256(digest_input).hexdigest()[:16]

    return {
        "spdxVersion": "SPDX-2.3",
        "dataLicense": "CC0-1.0",
        "SPDXID": "SPDXRef-DOCUMENT",
        "name": f"Todorbit-{app_version}",
        "documentNamespace": f"https://2hik4.github.io/Todorbit/spdx/{sanitize_spdx_id(app_version)}-{content_hash}",
        "creationInfo": {
            "created": resolve_created_timestamp(repo_root, created),
            "creators": ["Tool: todorbit-generate-sbom-1.0"],
        },
        "packages": packages,
        "relationships": relationships,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate SPDX 2.3 SBOM JSON for Todorbit.")
    parser.add_argument("--repo-root", default=str(Path(__file__).resolve().parents[1]))
    parser.add_argument("--output", required=True, help="Output SPDX JSON file path ('-' for stdout).")
    parser.add_argument("--created", default=None, help="Override SPDX creationInfo.created timestamp.")
    args = parser.parse_args(argv)

    repo_root = Path(args.repo_root).resolve()
    sbom = build_sbom(repo_root, created=args.created)
    rendered = json.dumps(sbom, indent=2) + "\n"
    if args.output == "-":
        sys.stdout.write(rendered)
    else:
        out_path = Path(args.output)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(rendered, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
