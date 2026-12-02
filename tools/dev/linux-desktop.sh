#!/usr/bin/env bash
# Ubuntu x86-64 build, package and installed runtime probes for TDAT.
set -euo pipefail
cd "$(dirname "$0")/../.."
export LC_ALL=C.UTF-8

output="$PWD/.buildlog/linux"
bundle="$PWD/build/linux/x64/release/bundle"
commit="$(git rev-parse HEAD)"
version="$(sed -n 's/^version: \([^+]*\)+[0-9]*$/\1/p' pubspec.yaml | tr -d '\r')"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+-beta\.[0-9]+$ ]] || {
  echo "Linux packages are currently limited to Experimental beta versions." >&2
  exit 1
}
debian_version="${version/-beta./~beta.}"
package="Todorbit-$version-linux-amd64.deb"
sums="Todorbit-$version-LINUX-SHA256SUMS.txt"
app_id=io.github.hik4.todorbit
mkdir -p "$output"

require_clean_checkout() {
  local changes
  changes="$(git status --porcelain)" || return
  if [[ -n "$changes" ]]; then
    printf 'Linux candidate needs a clean checkout. Found:\n%s\n' "$changes" >&2
    return 1
  fi
}

case "${1:-}" in
  build)
    rm -f -- "$output/build-commit"
    [[ "$(uname -sm)" == "Linux x86_64" ]]
    require_clean_checkout
    python3 -c 'import json; config = json.load(open("config/google-drive.json")); assert config["GOOGLE_DRIVE_ENABLED"] is False and not config["GOOGLE_DRIVE_CLIENT_ID"] and not config["GOOGLE_DRIVE_CLIENT_SECRET"], "Linux candidate requires the tracked disabled Drive configuration"'
    flutter pub get --enforce-lockfile
    flutter build linux --release --no-pub --dart-define-from-file=config/google-drive.json
    test -x "$bundle/todorbit"
    test -f "$bundle/lib/libapp.so"
    test -f "$bundle/data/icudtl.dat"
    require_clean_checkout
    flutter --version --machine > "$output/flutter-version.json"
    printf '%s\n' "$commit" > "$output/build-commit"
    ;;
  package)
    [[ "$(cat "$output/build-commit")" == "$commit" ]]
    require_clean_checkout
    stage="$(mktemp -d "$output/staging.XXXXXXXX")"
    trap 'rm -rf -- "$stage"' EXIT
    chmod 0755 "$stage"
    install -d "$stage/DEBIAN" "$stage/usr/bin" "$stage/usr/lib/todorbit"
    cp -a "$bundle/." "$stage/usr/lib/todorbit/"
    ln -s ../lib/todorbit/todorbit "$stage/usr/bin/todorbit"
    install -Dm644 "linux/packaging/$app_id.desktop" "$stage/usr/share/applications/$app_id.desktop"
    install -Dm644 "linux/packaging/$app_id.metainfo.xml" "$stage/usr/share/metainfo/$app_id.metainfo.xml"
    install -Dm644 assets/app_icon.png "$stage/usr/share/icons/hicolor/256x256/apps/$app_id.png"
    install -Dm644 LICENSE "$stage/usr/share/doc/todorbit/copyright"
    install -Dm644 THIRD_PARTY_NOTICES.md "$stage/usr/share/doc/todorbit/THIRD_PARTY_NOTICES.md"
    desktop-file-validate "$stage/usr/share/applications/$app_id.desktop"
    cat > "$stage/DEBIAN/control" <<EOF
Package: todorbit
Version: $debian_version
Section: office
Priority: optional
Architecture: amd64
Maintainer: Todorbit maintainers <2HIK4@users.noreply.github.com>
Depends: libc6 (>= 2.39), libgcc-s1, libstdc++6, libgtk-3-0t64, libglib2.0-0t64, libsecret-1-0, libepoxy0, libegl1, libgl1, libblkid1, liblzma5
Recommends: libgl1-mesa-dri
Homepage: https://github.com/2HIK4/Todorbit
Description: Local-first task and schedule planner
 Todorbit Experimental provides a desktop workspace for tasks, projects,
 calendars, habits, goals, and work sessions.
EOF
    git_timestamp="$(git show -s --format=%ct "$commit")"
    SOURCE_DATE_EPOCH="$git_timestamp" dpkg-deb --root-owner-group --build "$stage" "$output/$package"
    (
      cd "$output"
      sha256sum "$package" > "$sums"
    )
    python3 - "$output" "$package" "$commit" "$version" "$app_id" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import sys

output, name, commit, version, application = sys.argv[1:]
root = Path(output)
artifact = root / name
with artifact.open("rb") as binary:
    digest = hashlib.file_digest(binary, "sha256").hexdigest()
record = {
    "applicationId": application,
    "artifact": name,
    "sha256": digest,
    "sizeBytes": artifact.stat().st_size,
    "sourceCommit": commit,
    "version": version,
    "channel": "experimental",
    "platform": "linux-x64",
    "driveEnabled": False,
    "osRelease": Path("/etc/os-release").read_text(),
    "flutter": json.loads((root / "flutter-version.json").read_text()),
    "githubRunId": os.getenv("GITHUB_RUN_ID"),
    "githubRunAttempt": os.getenv("GITHUB_RUN_ATTEMPT"),
}
(root / "provenance.json").write_text(json.dumps(record, indent=2) + "\n")
PY
    ;;
  verify)
    rm -f -- "$output/result.json"
    (cd "$output" && sha256sum --check "$sums")
    [[ "$(dpkg-query -W -f='${Version} ${Architecture}' todorbit)" == "$debian_version amd64" ]]
    installed=/usr/lib/todorbit/todorbit
    test -x "$installed"
    extracted="$(mktemp -d "$output/verify.XXXXXXXX")"
    trap 'rm -rf -- "$extracted"' EXIT
    dpkg-deb --extract "$output/$package" "$extracted"
    diff --recursive --brief "$extracted/usr/lib/todorbit" /usr/lib/todorbit
    {
      ldd "$installed"
      for library in /usr/lib/todorbit/lib/*.so; do
        ldd "$library"
      done
    } > "$output/runtime-libraries.txt"
    if grep -F 'not found' "$output/runtime-libraries.txt"; then exit 1; fi
    timeout --kill-after=15 150 xvfb-run -a -s '-screen 0 1440x1000x24' \
      dbus-run-session -- bash tools/dev/linux-desktop-smoke.sh "$output"
    python3 - "$output" "$commit" "$package" <<'PY'
import hashlib
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
provenance = json.loads((root / "provenance.json").read_text())
if provenance["sourceCommit"] != sys.argv[2] or provenance["artifact"] != sys.argv[3]:
    sys.exit("Package provenance does not match the source and artifact.")
with (root / sys.argv[3]).open("rb") as binary:
    digest = hashlib.file_digest(binary, "sha256").hexdigest()
if provenance["sha256"] != digest:
    sys.exit("The installed package does not match the provenance hash.")
receipt = {
    "status": "pass",
    "scope": "Ubuntu installed .deb, isolated Xvfb/X11, Mesa Softpipe and D-Bus",
    "sourceCommit": provenance["sourceCommit"],
    "artifact": provenance["artifact"],
    "sha256": provenance["sha256"],
    "checks": ["installed bundle identity", "dynamic libraries", "window size persistence",
               "single instance", "task creation and edit", "SQLite integrity and restart persistence"],
}
(root / "result.json").write_text(json.dumps(receipt, indent=2) + "\n")
PY
    ;;
  *)
    echo 'Usage: dev linux <build|package|verify>' >&2
    exit 2
    ;;
esac
