"""Anonymous public deployment checks. Does not change hosting or Google state."""
from argparse import ArgumentParser
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
from html.parser import HTMLParser
import json
import re
from pathlib import Path
from urllib.parse import urljoin
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent / "dist"
BASE = "https://2hik4.github.io/Todorbit/"
RELEASE_BASE = "https://github.com/2HIK4/Todorbit/releases"
REPO = "https://api.github.com/repos/2HIK4/Todorbit"
HEADERS = {"User-Agent": "Todorbit-website-deployment-check", "Accept": "*/*"}


def request(url, method="GET"):
    with urlopen(Request(url, headers=HEADERS, method=method), timeout=30) as response:
        assert response.status == 200, f"HTTP {response.status}: {url}"
        assert response.url.startswith("https://"), f"Non-HTTPS final URL: {url}"
        return response.read() if method == "GET" else b""


def check_file(path):
    relative = path.relative_to(ROOT).as_posix()
    public = request(urljoin(BASE, relative))
    expected = path.read_bytes()
    # Git normalizes text line endings on the Linux Actions checkout.
    if path.suffix != ".png":
        expected = expected.replace(b"\r\n", b"\n")
    assert public == expected, f"Published bytes differ: {relative}"
    return {"file": relative, "sha256": sha256(public).hexdigest()}


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.external = set()

    def handle_starttag(self, tag, attrs):
        href = dict(attrs).get("href", "")
        if tag == "a" and href.startswith("https://"):
            self.external.add(href)


def published_release(download_links):
    tags = {
        link.removeprefix(RELEASE_BASE + "/download/").split("/", 1)[0]
        for link in download_links
    }
    assert len(tags) == 1, "Website must link to one published release"
    tag = tags.pop()
    assert re.fullmatch(r"v\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?", tag), f"Invalid release tag: {tag}"
    release = json.loads(request(REPO + "/releases/tags/" + tag))
    assert release["tag_name"] == tag and not release["draft"] and release["published_at"]
    assert release["prerelease"] == ("-" in tag), f"GitHub release classification differs for {tag}"
    version = tag.removeprefix("v")
    checksums = {
        f"Todorbit-{version}-SHA256SUMS.txt": [
            f"Todorbit-{version}-win-x64-setup.exe", f"Todorbit-{version}-win-x64-portable.zip",
        ],
        "ANDROID-SHA256SUMS.txt": [
            f"Todorbit-{version}-android-{architecture}.apk"
            for architecture in ("universal", "arm64", "x64")
        ],
    }
    assets = {asset["name"]: asset for asset in release["assets"] if asset["state"] == "uploaded"}
    assert set(checksums).union(*checksums.values()) <= assets.keys(), f"Incomplete release: {tag}"
    return tag, checksums, assets


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument(
        "--preview",
        action="store_true",
        help="Check local preview links and published SHA-256 assets without comparing live deployed bytes.",
    )
    args = parser.parse_args()

    links = Links()
    for page in ROOT.glob("*.html"):
        links.feed(page.read_text(encoding="utf-8"))
    download_links = {link for link in links.external if link.startswith(RELEASE_BASE + "/download/")}
    tag, checksums, assets = published_release(download_links)
    packages = [name for names in checksums.values() for name in names]
    required_names = [*checksums, *(name for name in packages if not name.endswith(("-arm64.apk", "-x64.apk")))]
    expected_links = {assets[name]["browser_download_url"] for name in required_names}
    assert download_links == expected_links, f"Update the website's package and checksum links to {tag}"
    assert RELEASE_BASE + "/tag/" + tag in links.external, f"Link to the release notes for {tag}"
    for filename, platform_packages in checksums.items():
        body = request(assets[filename]["browser_download_url"]).decode("utf-8")
        entries = (line.split(maxsplit=1) for line in body.splitlines() if line.strip())
        hashes = {name: digest for digest, name in entries}
        for name in platform_packages:
            assert "sha256:" + hashes[name] == assets[name]["digest"], f"Checksum metadata differs for {name}"

    file_hashes = []
    blob_prefix = "https://github.com/2HIK4/Todorbit/blob/main/"
    repo_root = ROOT.parent.parent
    remote_links = set()
    for url in sorted(links.external):
        if args.preview and url.startswith(blob_prefix):
            rel = url.removeprefix(blob_prefix).split("#", 1)[0]
            assert (repo_root / rel).exists(), f"Missing local target for preview link: {rel}"
        else:
            remote_links.add(url)
    with ThreadPoolExecutor(max_workers=6) as pool:
        if not args.preview:
            assert request(BASE) == (ROOT / "index.html").read_bytes().replace(b"\r\n", b"\n"), (
                "The live homepage differs from this checkout. Use --preview before approved deployment."
            )
            # Pages upload omits the .nojekyll build marker from the served artifact.
            files = sorted(p for p in ROOT.rglob("*") if p.is_file() and p != ROOT / ".nojekyll")
            file_hashes = list(pool.map(check_file, files))
        list(pool.map(lambda url: request(url, "HEAD"), sorted(remote_links)))
    print(json.dumps({
        "mode": "preview" if args.preview else "published",
        "base": BASE,
        "public_release": tag,
        "files": file_hashes,
        "external_links": len(links.external),
        "packages_with_matching_sha256_metadata": packages,
        "result": "PASS",
        "rendered_browser_qa": "UNVERIFIED",
    }, indent=2))


if __name__ == "__main__":
    main()
