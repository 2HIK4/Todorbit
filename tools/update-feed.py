"""Sign approved Todorbit feed metadata and serve private loopback fixtures."""
from __future__ import annotations

import argparse
import base64
import hashlib
import http.server
import json
import re
import shutil
import subprocess
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path
from urllib.parse import quote, urlsplit

TARGET_SUFFIXES = {
    "windowsSetup": "win-x64-setup.exe",
    "windowsPortable": "win-x64-portable.zip",
    "androidArm64": "android-arm64-v8a.apk",
    "androidX64": "android-x86_64.apk",
    "androidUniversal": "android-universal.apk",
}
VERSION = re.compile(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?")
DEV_VERSION = re.compile(r"\d+\.\d+\.\d+-dev\.\d+")
DEV_FILE = re.compile(r"TodorbitDev-[A-Za-z0-9.-]+\.(exe|zip|apk)")
MAX_PACKAGE_BYTES = 1024 * 1024 * 1024


def openssl(binary: str, *args: str) -> bytes:
    return subprocess.run(
        [binary, *args], check=True, capture_output=True, timeout=30
    ).stdout


def public_key(binary: str, key: Path) -> str:
    der = openssl(binary, "pkey", "-in", str(key), "-pubout", "-outform", "DER")
    prefix = bytes.fromhex("302a300506032b6570032100")
    if not der.startswith(prefix) or len(der) != len(prefix) + 32:
        raise ValueError("An Ed25519 private key is required.")
    return base64.b64encode(der[len(prefix):]).decode("ascii")


def file_digest(file: Path) -> str:
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def package_record(track: str, version: str, definition: str, base_url: str) -> dict:
    target, separator, filename = definition.partition("=")
    if not separator or target not in TARGET_SUFFIXES:
        raise ValueError("Use TARGET=FILE with a supported platform target.")
    artifact = Path(filename)
    brand = "TodorbitDev" if track == "dev" else "Todorbit"
    name = f"{brand}-{version}-{TARGET_SUFFIXES[target]}"
    if artifact.name != name or not artifact.is_file():
        raise ValueError(f"Expected the exact package name {name}.")
    length = artifact.stat().st_size
    if not 0 < length <= MAX_PACKAGE_BYTES:
        raise ValueError("Package size is outside the updater's limit.")
    return {
        "target": target,
        "url": base_url.rstrip("/") + "/" + quote(name),
        "size": length,
        "sha256": file_digest(artifact),
    }


def approval_record(args: argparse.Namespace, release: dict | None) -> dict:
    return {
        "track": "public",
        "sequence": args.sequence,
        "commit": args.commit,
        "release": release,
    }


def signed_feed(args: argparse.Namespace) -> None:
    if not 0 < args.sequence < 2**53 or not 1 <= args.days <= 14:
        raise ValueError("Use an increasing positive sequence and 1–14 days of validity.")
    release = None
    if args.withdraw:
        if args.artifact or args.version or args.build:
            raise ValueError("A withdrawal cannot include a release.")
    else:
        if not args.base_url or not args.version or not args.artifact:
            raise ValueError("Provide an artifact, version, and delivery URL.")
        parsed = urlsplit(args.base_url)
        if (not parsed.hostname or parsed.username or parsed.password
            or parsed.query or parsed.fragment or not (
                parsed.scheme == "https" or (args.track == "dev" and
                    parsed.scheme == "http" and parsed.hostname == "127.0.0.1")
            )):
            raise ValueError("Use HTTPS or numeric loopback for a Dev feed.")
        if not VERSION.fullmatch(args.version) or len(args.version) > 80:
            raise ValueError("Use a valid version.")
        if bool(DEV_VERSION.fullmatch(args.version)) != (args.track == "dev"):
            raise ValueError("The version and track disagree.")
        if not args.build or not 0 < args.build <= 2_100_000_000:
            raise ValueError("Use a positive release build number.")
        if not args.commit or not re.fullmatch(r"[0-9a-f]{40}", args.commit):
            raise ValueError("Record the exact source commit.")
        packages = [package_record(args.track, args.version, entry, args.base_url)
                    for entry in args.artifact]
        if len({package["target"] for package in packages}) != len(packages):
            raise ValueError("Each platform target can appear only once.")
        notes = args.notes.read_text(encoding="utf-8-sig").strip() if args.notes else ""
        if len(notes.encode("utf-16-le")) // 2 > 4000:
            raise ValueError("Use concise release notes.")
        release = {
            "version": args.version, "build": args.build,
            "commit": args.commit, "notes": notes, "packages": packages,
        }
    approval = approval_record(args, release)
    if args.prepare_approval:
        if args.track != "public":
            raise ValueError("Approval review applies to the public track.")
        with args.prepare_approval.open("x", encoding="utf-8") as stream:
            json.dump(approval, stream, indent=2)
        return
    if args.track == "public":
        if not args.approval or json.loads(args.approval.read_text(encoding="utf-8-sig")) != approval:
            raise ValueError("Public signing requires the exact owner-approved release record.")
    if not args.key or not args.output:
        raise ValueError("Provide a signing key and output path.")
    public_key(args.openssl, args.key)
    now = datetime.now(timezone.utc).replace(microsecond=0)
    payload = json.dumps({
        "schema": 1, "track": args.track,
        "identity": "io.github.hik4.todorbit" + (".dev" if args.track == "dev" else ""),
        "sequence": args.sequence,
        "issued": now.strftime("%Y-%m-%dT%H:%M:%S.000Z"),
        "expires": (now + timedelta(days=args.days)).strftime("%Y-%m-%dT%H:%M:%S.000Z"),
        "release": release,
    }, ensure_ascii=True, separators=(",", ":")).encode("utf-8")
    with tempfile.TemporaryDirectory(prefix="todorbit-feed-") as directory:
        bare = Path(directory) / "payload.json"
        bare.write_bytes(payload)
        signature = openssl(args.openssl, "pkeyutl", "-sign", "-rawin",
                            "-inkey", str(args.key), "-in", str(bare))
    envelope = {name: base64.b64encode(value).decode("ascii")
                for name, value in (("payload", payload), ("signature", signature))}
    temporary = args.output.with_name(args.output.name + ".tmp")
    with temporary.open("x", encoding="utf-8") as stream:
        json.dump(envelope, stream, separators=(",", ":"))
    temporary.replace(args.output)


class FixtureHandler(http.server.BaseHTTPRequestHandler):
    directory: Path

    def do_GET(self):
        self._serve(send_body=True)

    def do_HEAD(self):
        self._serve(send_body=False)

    def _serve(self, send_body: bool):
        name = self.path.removeprefix("/")
        if name != "feed.json" and not DEV_FILE.fullmatch(name):
            self.send_error(404)
            return
        file = self.directory / name
        if not file.is_file() or file.resolve().parent != self.directory:
            self.send_error(404)
            return
        with file.open("rb") as stream:
            stats = file.stat()
            total = stats.st_size
            etag = f'"{stats.st_mtime_ns:x}-{total:x}"'
            requested = self.headers.get("Range")
            if self.headers.get("If-Range") not in (None, etag):
                requested = None
            start, end, status = 0, total - 1, 200
            if requested:
                match = re.fullmatch(r"bytes=(\d+)-(\d*)", requested)
                if match:
                    start = int(match[1])
                    end = min(total - 1, int(match[2])) if match[2] else total - 1
                if not match or not 0 <= start <= end < total:
                    self.send_response(416)
                    self.send_header("Content-Range", f"bytes */{total}")
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                status = 206
            self.send_response(status)
            self.send_header("Content-Type", "application/json" if name == "feed.json"
                             else "application/octet-stream")
            self.send_header("Content-Length", str(end - start + 1))
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Cache-Control", "no-store")
            self.send_header("ETag", etag)
            if status == 206:
                self.send_header("Content-Range", f"bytes {start}-{end}/{total}")
            self.end_headers()
            if send_body:
                stream.seek(start)
                remaining = end - start + 1
                while remaining:
                    chunk = stream.read(min(remaining, 64 * 1024))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    remaining -= len(chunk)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--openssl", default=shutil.which("openssl") or "openssl")
    commands = parser.add_subparsers(dest="command", required=True)
    public = commands.add_parser("public-key")
    public.add_argument("--key", type=Path, required=True)
    signed = commands.add_parser("sign")
    signed.add_argument("--track", choices=("public", "dev"), required=True)
    signed.add_argument("--sequence", type=int, required=True)
    signed.add_argument("--days", type=int, default=7)
    signed.add_argument("--commit")
    signed.add_argument("--version")
    signed.add_argument("--build", type=int)
    signed.add_argument("--artifact", action="append", default=[])
    signed.add_argument("--base-url")
    signed.add_argument("--notes", type=Path)
    signed.add_argument("--withdraw", action="store_true")
    signed.add_argument("--key", type=Path)
    signed.add_argument("--output", type=Path)
    signed.add_argument("--prepare-approval", type=Path)
    signed.add_argument("--approval", type=Path)
    serve = commands.add_parser("serve")
    serve.add_argument("--directory", type=Path, required=True)
    serve.add_argument("--port", type=int, default=48731)
    args = parser.parse_args()
    try:
        if args.command == "public-key":
            print(public_key(args.openssl, args.key))
        elif args.command == "sign":
            signed_feed(args)
        else:
            FixtureHandler.directory = args.directory.resolve(strict=True)
            with http.server.ThreadingHTTPServer(("127.0.0.1", args.port), FixtureHandler) as server:
                print(f"Todorbit Dev feed listening on 127.0.0.1:{args.port}", flush=True)
                server.serve_forever()
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Update feed: {error}\n")


if __name__ == "__main__":
    main()
