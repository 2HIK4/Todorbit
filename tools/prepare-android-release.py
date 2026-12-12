"""Verify signed Android candidates and prepare unpublished GitHub assets.

Requires Android SDK build-tools on PATH and the expected durable certificate.
Never signs packages, creates keys, modifies tags, or publishes a release.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import urllib.request
import zipfile


def _ensure_android_tools_on_path():
    if shutil.which('apksigner') and shutil.which('aapt2'):
        return
    candidates = []
    for var in ['ANDROID_HOME', 'ANDROID_SDK_ROOT']:
        val = os.environ.get(var)
        if val:
            candidates.append(Path(val) / 'build-tools')
    candidates.append(Path.home() / 'AppData' / 'Local' / 'Android' / 'Sdk' / 'build-tools')
    for bt_dir in candidates:
        if bt_dir.is_dir():
            versions = sorted(bt_dir.iterdir(), reverse=True)
            for v in versions:
                if (v / 'apksigner.bat').is_file() or (v / 'apksigner').is_file() or (v / 'aapt2.exe').is_file() or (v / 'aapt2').is_file():
                    os.environ['PATH'] = str(v) + os.pathsep + os.environ.get('PATH', '')
                    break
            if shutil.which('apksigner') and shutil.which('aapt2'):
                break
    java_home = os.environ.get('JAVA_HOME')
    if not java_home:
        for jcand in [Path('C:/Program Files/Android/openjdk/jdk-21.0.8'), Path('C:/Program Files/Android/openjdk')]:
            if (jcand / 'bin' / 'java.exe').is_file():
                os.environ['JAVA_HOME'] = str(jcand)
                os.environ['PATH'] = str(jcand / 'bin') + os.pathsep + os.environ.get('PATH', '')
                break
    elif shutil.which('java') is None and (Path(java_home) / 'bin' / 'java.exe').is_file():
        os.environ['PATH'] = str(Path(java_home) / 'bin') + os.pathsep + os.environ.get('PATH', '')


_ensure_android_tools_on_path()


def run(*args):
    executable = shutil.which(args[0])
    if executable is None:
        raise ValueError(f'Required tool is not on PATH: {args[0]}')
    return subprocess.check_output((executable, *args[1:]), text=True, stderr=subprocess.STDOUT)


def sha256(file):
    with file.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def minimum_sdk(badging):
    # Recent aapt2 uses minSdkVersion; older builds emit sdkVersion.
    values = re.findall(r"^(?:minSdkVersion|sdkVersion):'(\d+)'\s*$", badging, re.MULTILINE)
    if len(values) != 1:
        raise ValueError('Expected exactly one APK minimum SDK declaration')
    return int(values[0])


def verify_project_notices(file):
    prefix = 'base/' if file.suffix.lower() == '.aab' else ''
    asset = prefix + 'assets/flutter_assets/THIRD_PARTY_NOTICES.md'
    expected = Path(__file__).resolve().parents[1] / 'THIRD_PARTY_NOTICES.md'
    with zipfile.ZipFile(file) as archive:
        try:
            bundled = archive.read(asset)
        except KeyError as error:
            raise ValueError(f'{file.name} is missing the project third-party notice') from error
    if bundled.replace(b'\r\n', b'\n') != expected.read_bytes().replace(b'\r\n', b'\n'):
        raise ValueError(f'{file.name} contains an outdated project third-party notice')


def apk_signer_digest(file):
    signature = run('apksigner', 'verify', '--verbose', '--print-certs', str(file))
    certs = re.findall(r'^Signer #\d+ certificate SHA-256 digest: ([a-fA-F0-9]{64})\s*$',
                       signature, re.MULTILINE)
    if len(certs) != 1 or 'CN=Android Debug' in signature:
        raise ValueError('APK must have exactly one non-debug signer')
    return certs[0].lower()


def verify_apk(file, version, code, expected, expected_abis):
    if apk_signer_digest(file) != expected:
        raise ValueError('APK signer is not the approved production identity')
    abis = verify_apk_metadata(file, version, code, expected_abis)
    run('python', str(Path(__file__).with_name('verify-android-artifact.py')), str(file))
    return abis


def certificate_digest(value):
    expected = value.replace(':', '').lower()
    if not re.fullmatch(r'[a-f0-9]{64}', expected):
        raise ValueError('Expected production certificate SHA-256 is required')
    return expected


def verify_apk_metadata(file, version, code, expected_abis):
    badging = run('aapt2', 'dump', 'badging', str(file))
    identity = re.search(r"package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", badging)
    if not identity or identity.groups() != ('io.github.hik4.todorbit', str(code), version):
        raise ValueError('APK package/version does not match requested release (ABI offsets are forbidden)')
    if 'application-debuggable' in badging:
        raise ValueError('Debuggable APK cannot be a production release')
    abi_line = re.search(r'native-code: ([^\n]+)', badging)
    abis = re.findall(r"'([^']+)'", abi_line[1]) if abi_line else []
    if set(abis) != set(expected_abis) or minimum_sdk(badging) != 26:
        raise ValueError('APK architecture/minimum SDK does not match requested artifact')
    return abis


def verify_bundle(file, version, code):
    cache = Path(os.environ.get('GRADLE_USER_HOME', Path.home() / '.gradle')) / 'caches/modules-2/files-2.1'
    jars = []
    for module in ['com.android.tools.build/bundletool', 'com.android.tools.build/aapt2-proto', 'com.google.protobuf/protobuf-java']:
        candidates = list((cache / module).glob('*/*/*.jar'))
        if not candidates:
            raise ValueError(f'Build dependencies missing for AAB verification: {module}')
        jars.append(max(candidates, key=lambda p: tuple(map(int, re.findall(r'\d+', p.parent.parent.name)))))
    return run('java', '--class-path', os.pathsep.join(map(str, jars)),
               str(Path(__file__).with_name('VerifyAndroidBundle.java')), str(file), version, str(code))


def request_json(url):
    headers = {'Accept': 'application/vnd.github+json', 'User-Agent': 'Todorbit-Android-Release'}
    token = os.environ.get('GH_TOKEN') or os.environ.get('GITHUB_TOKEN')
    if not token:
        try:
            token = subprocess.check_output(['gh', 'auth', 'token'], text=True).strip()
        except Exception:
            token = None
    if token:
        headers['Authorization'] = 'Bearer ' + token
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=30) as response:
                data = response.read(8 * 1024 * 1024 + 1)
            if len(data) > 8 * 1024 * 1024:
                raise ValueError('Release response too large')
            return json.loads(data)
        except Exception:
            if attempt == 2:
                raise


def published_floor():
    floor = 0
    # Include prereleases: versionCode cannot go backwards when changing channel.
    for page in range(1, 11):
        releases = request_json(f'https://api.github.com/repos/2HIK4/Todorbit/releases?per_page=100&page={page}')
        if not isinstance(releases, list):
            raise ValueError('Invalid GitHub releases response')
        for release in releases:
            if release.get('draft'):
                continue
            tag = release.get('tag_name', '')
            name = f'Todorbit-{tag.removeprefix("v")}-android-update.json'
            for asset in release.get('assets', []):
                if asset.get('name') != name:
                    continue
                url = asset.get('browser_download_url')
                if url != f'https://github.com/2HIK4/Todorbit/releases/download/{tag}/{name}':
                    raise ValueError('Unexpected published Android metadata source')
                manifest = request_json(url)
                code = manifest.get('versionCode')
                if not isinstance(code, int) or manifest.get('packageName') != 'io.github.hik4.todorbit':
                    raise ValueError('Invalid published Android version metadata')
                floor = max(floor, code)
        if len(releases) < 100:
            return floor
    raise ValueError('Release pagination exceeded; inspect version-code history manually')


def main():
    import sys
    if sys.argv[1:2] == ['signer-fingerprint']:
        signer = argparse.ArgumentParser()
        signer.add_argument('artifact', type=Path)
        print(apk_signer_digest(signer.parse_args(sys.argv[2:]).artifact))
        return

    if sys.argv[1:2] in (['metadata'], ['signed-metadata']):
        signed = sys.argv[1] == 'signed-metadata'
        metadata = argparse.ArgumentParser()
        metadata.add_argument('artifact', type=Path)
        metadata.add_argument('version')
        metadata.add_argument('code', type=int)
        metadata.add_argument('architecture', choices=('universal', 'arm64', 'x64'))
        if signed:
            metadata.add_argument('--certificate-sha256', required=True)
        args = metadata.parse_args(sys.argv[2:])
        abis = {'universal': ['arm64-v8a', 'x86_64'], 'arm64': ['arm64-v8a'], 'x64': ['x86_64']}
        if signed:
            verify_apk(args.artifact, args.version, args.code, certificate_digest(args.certificate_sha256),
                       abis[args.architecture])
        else:
            verify_apk_metadata(args.artifact, args.version, args.code, abis[args.architecture])
            run(sys.executable, str(Path(__file__).with_name('verify-android-artifact.py')), str(args.artifact))
        return
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk', type=Path, required=True)
    parser.add_argument('--arm64-apk', type=Path)
    parser.add_argument('--x64-apk', type=Path)
    parser.add_argument('--aab', type=Path)
    parser.add_argument('--apk-only', action='store_true',
                        help='Prepare GitHub APK assets without a Play AAB; APK/signing/version gates remain required')
    parser.add_argument('--verify-only', action='store_true',
                        help='Verify signing at or below the published version floor')
    parser.add_argument('--version', required=True)
    parser.add_argument('--version-code', type=int, required=True)
    parser.add_argument('--certificate-sha256', required=True)
    parser.add_argument('--notes', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if args.apk_only and args.aab:
        parser.error('--apk-only cannot be combined with --aab')
    if not args.apk_only and not args.aab:
        parser.error('--aab is required unless --apk-only is explicitly selected')
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?', args.version):
        raise ValueError('Version must match the shared release tag without v')
    expected = certificate_digest(args.certificate_sha256)
    abis = verify_apk(args.apk, args.version, args.version_code, expected, ['arm64-v8a', 'x86_64'])
    splits = []
    for arch, file, apk_abis in [('arm64', args.arm64_apk, ['arm64-v8a']), ('x64', args.x64_apk, ['x86_64'])]:
        if file:
            verify_apk(file, args.version, args.version_code, expected, apk_abis)
            splits.append((arch, file, apk_abis))
    if args.aab:
        run('python', str(Path(__file__).with_name('verify-android-artifact.py')), str(args.aab))
        # jarsigner establishes bundle integrity; keytool establishes its signer.
        bundle_result = run('jarsigner', '-verify', str(args.aab))
        if 'jar verified.' not in bundle_result:
            raise ValueError('AAB signature verification failed')
        bundle_cert = run('keytool', '-printcert', '-jarfile', str(args.aab))
        fingerprint = re.search(r'SHA256:\s*([A-Fa-f0-9:]+)', bundle_cert)
        if not fingerprint or fingerprint[1].replace(':', '').lower() != expected:
            raise ValueError('AAB certificate differs from the approved production identity')
        print(verify_bundle(args.aab, args.version, args.version_code))
    for artifact in [args.apk, *(file for _, file, _ in splits), args.aab]:
        if artifact:
            verify_project_notices(artifact)
    floor = published_floor()
    if args.verify_only:
        if args.version_code > floor:
            raise ValueError('Verification-only version code must not exceed the published floor')
        print(f'Verification mode: version code {args.version_code}, published floor {floor}')
    elif args.version_code <= floor:
        raise ValueError('Android version code must exceed every published stable/pre-release code')
    if not args.notes.read_text(encoding='utf-8').strip():
        raise ValueError('Markdown release notes must not be empty')
    args.output.mkdir(parents=True, exist_ok=True)
    if any(args.output.iterdir()):
        raise ValueError('Android preparation requires an empty output directory')

    package_prefix = f'Todorbit-{args.version}-android'
    checksum_prefix = 'ANDROID'
    if args.verify_only:
        package_prefix += '-verification'
        checksum_prefix += '-VERIFICATION'
    apk_path = args.output / f'{package_prefix}-universal.apk'
    shutil.copyfile(args.apk, apk_path)
    split_files = []
    for arch, file, apk_abis in splits:
        path = args.output / f'{package_prefix}-{arch}.apk'
        shutil.copyfile(file, path)
        split_files.append((path, apk_abis))
    files = [apk_path]
    if not args.verify_only:
        manifest_apks = [
            {'name': path.name, 'abis': apk_abis, 'size': path.stat().st_size, 'sha256': sha256(path)}
            for path, apk_abis in [*reversed(split_files), (apk_path, abis)]
        ]
        manifest = {'formatVersion': 1, 'packageName': 'io.github.hik4.todorbit',
                    'versionName': args.version, 'versionCode': args.version_code,
                    'minSdk': 26, 'apks': manifest_apks}
        manifest_path = args.output / f'Todorbit-{args.version}-android-update.json'
        manifest_path.write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')
        notes_path = args.output / 'ANDROID-RELEASE-NOTES.md'
        shutil.copyfile(args.notes, notes_path)
        files.extend((manifest_path, notes_path))
    files.extend(path for path, _ in split_files)
    (args.output / f'{checksum_prefix}-SHA256SUMS.txt').write_text(
        ''.join(f'{sha256(f)}  {f.name}\n' for f in files), encoding='utf-8',
    )
    if args.aab:
        bundle_path = args.output / f'{package_prefix}-play.aab'
        shutil.copyfile(args.aab, bundle_path)
        (args.output / f'{checksum_prefix}-PLAY-SHA256SUMS.txt').write_text(
            f'{sha256(bundle_path)}  {bundle_path.name}\n', encoding='utf-8',
        )
    purpose = 'signing verification for' if args.verify_only else 'verified, unpublished'
    print(f'Prepared {purpose} Android {args.version} ({args.version_code}) in {args.output}')


if __name__ == '__main__':
    main()
