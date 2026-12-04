"""Sign approved Todorbit feed metadata and serve private loopback fixtures."""
from __future__ import annotations

import argparse
import base64
import hashlib
import http.server
import json
import os
import re
import shutil
import subprocess
import tempfile
from datetime import datetime, timedelta, timezone
from urllib.request import Request, urlopen
from pathlib import Path
from urllib.parse import quote, urlsplit

TARGET_SUFFIXES = {
    "windowsSetup": "win-x64-setup.exe",
    "windowsPortable": "win-x64-portable.zip",
    "androidArm64": "android-arm64.apk",
    "androidX64": "android-x64.apk",
    "androidUniversal": "android-universal.apk",
}
VERSION = re.compile(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?")
DEV_VERSION = re.compile(r"\d+\.\d+\.\d+-dev\.\d+")
DEV_FILE = re.compile(r"TodorbitDev-[A-Za-z0-9.-]+\.(exe|zip|apk)")
MAX_PACKAGE_BYTES = 1024 * 1024 * 1024
MAX_FEED_BYTES = 128 * 1024
ED25519_SPKI = bytes.fromhex("302a300506032b6570032100")
PUBLIC_REPOSITORY = "2HIK4/Todorbit"
PUBLIC_FEED = "https://2hik4.github.io/Todorbit/updates/feed.json"


def openssl(binary: str, *args: str) -> bytes:
    return subprocess.run(
        [binary, *args], check=True, capture_output=True, timeout=30
    ).stdout


def passin(name: str | None) -> list[str]:
    if name is None:
        return []
    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name) or not os.environ.get(name):
        raise ValueError("The OpenSSL passphrase environment variable is unavailable.")
    return ["-passin", f"env:{name}"]


def public_key(binary: str, key: Path, pass_env: str | None = None) -> str:
    der = openssl(binary, "pkey", "-in", str(key), *passin(pass_env),
                  "-pubout", "-outform", "DER")
    prefix = ED25519_SPKI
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
    public_key(args.openssl, args.key, args.key_pass_env)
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
                            "-inkey", str(args.key), *passin(args.key_pass_env), "-in", str(bare))
    envelope = {name: base64.b64encode(value).decode("ascii")
                for name, value in (("payload", payload), ("signature", signature))}
    temporary = args.output.with_name(args.output.name + ".tmp")
    with temporary.open("x", encoding="utf-8") as stream:
        json.dump(envelope, stream, separators=(",", ":"))
    temporary.replace(args.output)


def verify_envelope(data: bytes, binary: str, encoded_key: str) -> dict:
    if len(data) > MAX_FEED_BYTES:
        raise ValueError("Update feed exceeds the metadata limit.")
    envelope = json.loads(data)
    if not isinstance(envelope, dict) or set(envelope) != {"payload", "signature"}:
        raise ValueError("Invalid signed feed envelope.")
    key = base64.b64decode(encoded_key, validate=True)
    payload = base64.b64decode(envelope["payload"], validate=True)
    signature = base64.b64decode(envelope["signature"], validate=True)
    if len(key) != 32 or len(signature) != 64:
        raise ValueError("Invalid Ed25519 key or signature.")
    with tempfile.TemporaryDirectory(prefix="todorbit-verify-feed-") as directory:
        key_file, body, sig = (Path(directory) / name for name in ("key.der", "payload", "signature"))
        key_file.write_bytes(ED25519_SPKI + key)
        body.write_bytes(payload)
        sig.write_bytes(signature)
        openssl(binary, "pkeyutl", "-verify", "-rawin", "-pubin", "-keyform", "DER",
                "-inkey", str(key_file), "-in", str(body), "-sigfile", str(sig))
    document = json.loads(payload)
    if not isinstance(document, dict):
        raise ValueError("Invalid feed payload.")
    return document


def check_public_payload(document: dict, now: datetime) -> dict | None:
    if (document.get("schema") != 1 or document.get("track") != "public"
            or document.get("identity") != "io.github.hik4.todorbit"
            or type(document.get("sequence")) is not int
            or not 0 < document["sequence"] < 2**53 or "release" not in document):
        raise ValueError("Expected a signed production feed.")
    issued = datetime.strptime(document["issued"], "%Y-%m-%dT%H:%M:%S.000Z").replace(tzinfo=timezone.utc)
    expires = datetime.strptime(document["expires"], "%Y-%m-%dT%H:%M:%S.000Z").replace(tzinfo=timezone.utc)
    if issued > now + timedelta(minutes=5) or expires <= now or not issued < expires <= issued + timedelta(days=14):
        raise ValueError("Update feed is outside its validity period.")
    release = document["release"]
    if release is None:
        return None
    version = release.get("version", "")
    if (not VERSION.fullmatch(version) or len(version) > 80
            or re.search(r"-dev(?:\.|$)", version, re.IGNORECASE)
            or not re.fullmatch(r"[0-9a-f]{40}", release.get("commit", ""))
            or type(release.get("build")) is not int or not 0 < release["build"] <= 2_100_000_000
            or not isinstance(release.get("notes"), str)
            or len(release["notes"].encode("utf-16-le")) // 2 > 4000):
        raise ValueError("Invalid public release identity.")
    packages = release["packages"]
    if not isinstance(packages, list) or len(packages) != len(TARGET_SUFFIXES):
        raise ValueError("Public promotion requires Windows Setup and Portable and all three Android APKs.")
    targets = set()
    for package in packages:
        target = package["target"]
        suffix = TARGET_SUFFIXES.get(target)
        if suffix is None or target in targets:
            raise ValueError("Invalid or duplicate public package target.")
        targets.add(target)
        name = f"Todorbit-{version}-{suffix}"
        url = f"https://github.com/{PUBLIC_REPOSITORY}/releases/download/v{version}/{name}"
        if (package["url"] != url or type(package["size"]) is not int
                or not 0 < package["size"] <= MAX_PACKAGE_BYTES
                or not re.fullmatch(r"[a-f0-9]{64}", package.get("sha256", ""))):
            raise ValueError(f"Invalid public package metadata for {target}.")
    return release


def read_https(url: str, limit: int) -> bytes:
    request = Request(url, headers={"User-Agent": "Todorbit-feed-promotion",
                                    "Accept": "application/json", "Cache-Control": "no-cache"})
    with urlopen(request, timeout=25) as response:
        if response.geturl() != url:
            raise ValueError("Update-feed verification does not accept redirected metadata.")
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Response exceeds the metadata limit.")
    return data


def github_metadata(resource: str) -> dict:
    url = f"https://api.github.com/repos/{PUBLIC_REPOSITORY}/{resource}"
    return json.loads(read_https(url, 2 * 1024 * 1024))


def check_published_assets(release: dict, get=github_metadata) -> None:
    tag = f'v{release["version"]}'
    published = get(f"releases/tags/{tag}")
    if published.get("draft") is not False or published.get("tag_name") != tag or not published.get("published_at"):
        raise ValueError("Publish the reviewed GitHub release before promoting the feed.")
    if get(f"commits/{tag}").get("sha") != release["commit"]:
        raise ValueError("The published tag does not match the approved source commit.")
    assets = {item["browser_download_url"]: item for item in published["assets"]}
    for package in release["packages"]:
        asset = assets.get(package["url"], {})
        if (asset.get("state") != "uploaded" or asset.get("size") != package["size"]
                or asset.get("digest") != f'sha256:{package["sha256"]}'):
            raise ValueError(f'Published bytes do not match the signed {package["target"]} asset.')


def verify_public_deployment(args: argparse.Namespace) -> None:
    from urllib.error import HTTPError

    data = args.feed.read_bytes()
    current = verify_envelope(data, args.openssl, args.public_key)
    release = check_public_payload(current, datetime.now(timezone.utc))
    try:
        previous_data = read_https(PUBLIC_FEED, MAX_FEED_BYTES)
    except HTTPError as error:
        if error.code != 404:
            raise
    else:
        previous = verify_envelope(previous_data, args.openssl, args.public_key)
        if (type(previous.get("sequence")) is not int or current["sequence"] < previous["sequence"]
                or (current["sequence"] == previous["sequence"] and json.loads(data)["payload"] != json.loads(previous_data)["payload"])):
            raise ValueError("The deployed feed has a higher or conflicting signed sequence.")
    if release is not None:
        check_published_assets(release)
    print(f'Public feed sequence {current["sequence"]} passed signature, freshness and promotion checks.')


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
    public.add_argument("--key-pass-env", help="Name of a temporary passphrase environment variable")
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
    signed.add_argument("--key-pass-env", help="Name of a temporary passphrase environment variable")
    signed.add_argument("--output", type=Path)
    signed.add_argument("--prepare-approval", type=Path)
    signed.add_argument("--approval", type=Path)
    verify_public = commands.add_parser("verify-public")
    verify_public.add_argument("--feed", type=Path, required=True)
    verify_public.add_argument("--public-key", required=True)
    serve = commands.add_parser("serve")
    serve.add_argument("--directory", type=Path, required=True)
    serve.add_argument("--port", type=int, default=48731)
    args = parser.parse_args()
    try:
        if args.command == "public-key":
            print(public_key(args.openssl, args.key, args.key_pass_env))
        elif args.command == "sign":
            signed_feed(args)
        elif args.command == "verify-public":
            verify_public_deployment(args)
        else:
            FixtureHandler.directory = args.directory.resolve(strict=True)
            with http.server.ThreadingHTTPServer(("127.0.0.1", args.port), FixtureHandler) as server:
                print(f"Todorbit Dev feed listening on 127.0.0.1:{args.port}", flush=True)
                server.serve_forever()
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Update feed: {error}\n")


if __name__ == "__main__":
    main()
