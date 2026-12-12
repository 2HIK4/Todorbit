"""Failure-path checks for the unpublished Android candidate gate."""
import importlib.util
import contextlib
import io
import json
import os
import shutil
import subprocess
import textwrap
from pathlib import Path
import tempfile
import unittest
from urllib.parse import urlsplit
from unittest.mock import patch
import zipfile

spec = importlib.util.spec_from_file_location('prepare_android', __file__.replace('test_prepare_android_release.py', 'prepare-android-release.py'))
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)


class SignedMetadataTests(unittest.TestCase):
    def test_signed_metadata_passes_the_normalized_pin_to_the_apk_verifier(self):
        command = ['prepare', 'signed-metadata', 'candidate.apk', '1.2.3', '4', 'arm64',
                   '--certificate-sha256', ':'.join(['AB'] * 32)]
        with patch('sys.argv', command), patch.object(release, 'verify_apk') as verifier:
            release.main()
            verifier.assert_called_once_with(Path('candidate.apk'), '1.2.3', 4, 'ab' * 32, ['arm64-v8a'])
        command[-1] = 'not-a-pin'
        with patch('sys.argv', command), patch.object(release, 'verify_apk') as verifier:
            with self.assertRaisesRegex(ValueError, 'Expected production certificate'):
                release.main()
            verifier.assert_not_called()


class MinimumSdkTests(unittest.TestCase):
    def test_current_and_legacy_badging(self):
        for label in ('minSdkVersion', 'sdkVersion'):
            with self.subTest(label=label):
                self.assertEqual(release.minimum_sdk(f"{label}:'26'\ntargetSdkVersion:'36'\n"), 26)

    def test_preserves_other_minimum_for_policy_rejection(self):
        self.assertEqual(release.minimum_sdk("minSdkVersion:'35'\n"), 35)

    def test_missing_malformed_or_ambiguous_minimum_fails_closed(self):
        for badging in ("targetSdkVersion:'36'\n", "minSdkVersion:'unknown'\n",
                        "sdkVersion:'26'\nminSdkVersion:'35'\n"):
            with self.subTest(badging=badging), self.assertRaises(ValueError):
                release.minimum_sdk(badging)


class VersionGateTests(unittest.TestCase):
    def test_no_android_releases_yet(self):
        with patch.object(release, 'request_json', return_value=[{'tag_name': 'v1.0.18', 'assets': []}]):
            self.assertEqual(release.published_floor(), 0)

    def test_highest_code_includes_prereleases_and_ignores_drafts(self):
        def get(url):
            parsed = urlsplit(url)
            if parsed.scheme in ('http', 'https') and (parsed.hostname or '').lower() == 'api.github.com':
                return [
                    {'tag_name': 'v1.0.19', 'assets': [{'name': 'Todorbit-1.0.19-android-update.json', 'browser_download_url': 'https://github.com/2HIK4/Todorbit/releases/download/v1.0.19/Todorbit-1.0.19-android-update.json'}]},
                    {'tag_name': 'v1.0.20-rc.1', 'prerelease': True, 'assets': [{'name': 'Todorbit-1.0.20-rc.1-android-update.json', 'browser_download_url': 'https://github.com/2HIK4/Todorbit/releases/download/v1.0.20-rc.1/Todorbit-1.0.20-rc.1-android-update.json'}]},
                    {'draft': True, 'tag_name': 'v9.0.0'},
                ]
            if parsed.scheme in ('http', 'https') and (parsed.hostname or '').lower() == 'github.com':
                return {'packageName': 'io.github.hik4.todorbit', 'versionCode': 22 if 'rc.1' in url else 20}
            raise ValueError(f"Unexpected mock request URL: {url}")
        with patch.object(release, 'request_json', side_effect=get):
            self.assertEqual(release.published_floor(), 22)

    def test_unexpected_source_fails_closed(self):
        with patch.object(release, 'request_json', return_value=[{'tag_name': 'v1.0.19', 'assets': [{'name': 'Todorbit-1.0.19-android-update.json', 'browser_download_url': 'https://evil.example/metadata'}]}]):
            with self.assertRaises(ValueError):
                release.published_floor()

    def test_unavailable_service_never_skips_version_gate(self):
        with patch.object(release, 'request_json', side_effect=TimeoutError):
            with self.assertRaises(TimeoutError):
                release.published_floor()

    def test_url_validation_rejects_misleading_hostnames(self):
        misleading_urls = [
            'https://evil-api.github.com/repos/2HIK4/Todorbit/releases',
            'https://api.github.com.attacker.com/releases',
            'http://attacker.com/?q=api.github.com',
            'https://notgithub.com/releases/download/v1.0.19/update.json',
            'https://github.com.spoofed.org/releases',
        ]
        def validate_host(url, expected_host):
            parsed = urlsplit(url)
            return parsed.scheme in ('http', 'https') and (parsed.hostname or '').lower() == expected_host

        for bad_url in misleading_urls:
            with self.subTest(url=bad_url):
                self.assertFalse(validate_host(bad_url, 'api.github.com'))
                self.assertFalse(validate_host(bad_url, 'github.com'))

        # Legitimate URLs must validate
        self.assertTrue(validate_host('https://api.github.com/repos/2HIK4/Todorbit/releases', 'api.github.com'))
        self.assertTrue(validate_host('https://github.com/2HIK4/Todorbit/releases/download/v1/update.json', 'github.com'))


    def test_verify_only_allows_published_floor_version(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            apk, notes, output = root / 'test.apk', root / 'notes.md', root / 'output'
            notice = Path(release.__file__).resolve().parents[1] / 'THIRD_PARTY_NOTICES.md'
            with zipfile.ZipFile(apk, 'w') as artifact:
                artifact.write(notice, 'assets/flutter_assets/THIRD_PARTY_NOTICES.md')
            notes.write_text('Verification notes', encoding='utf-8')
            argv_without_verify = ['prepare', '--apk', str(apk), '--apk-only', '--version', '1.0.19-beta.10',
                                   '--version-code', '32', '--certificate-sha256', 'a' * 64,
                                   '--notes', str(notes), '--output', str(output)]
            argv_with_verify = ['prepare', '--apk', str(apk), '--apk-only', '--version', '1.0.19-beta.10',
                                '--version-code', '32', '--certificate-sha256', 'a' * 64,
                                '--notes', str(notes), '--output', str(output), '--verify-only']
            for floor in (32, 33):
                with self.subTest(floor=floor), patch('sys.argv', argv_without_verify), \
                        patch.object(release, 'verify_apk', return_value=['arm64-v8a', 'x86_64']), \
                        patch.object(release, 'published_floor', return_value=floor):
                    with self.assertRaisesRegex(ValueError, 'must exceed every published'):
                        release.main()
                    self.assertFalse(output.exists())
            with patch('sys.argv', argv_with_verify), patch.object(release, 'verify_apk', return_value=['arm64-v8a', 'x86_64']), \
                    patch.object(release, 'published_floor', return_value=31):
                with self.assertRaisesRegex(ValueError, 'must not exceed the published floor'):
                    release.main()
                self.assertFalse(output.exists())
            with patch('sys.argv', argv_with_verify), patch.object(release, 'verify_apk', return_value=['arm64-v8a', 'x86_64']), \
                    patch.object(release, 'published_floor', return_value=32), \
                    contextlib.redirect_stdout(io.StringIO()):
                release.main()
            apk_name = 'Todorbit-1.0.19-beta.10-android-verification-universal.apk'
            sums_name = 'ANDROID-VERIFICATION-SHA256SUMS.txt'
            self.assertEqual({path.name for path in output.iterdir()}, {apk_name, sums_name})
            self.assertEqual((output / sums_name).read_text().split(), [release.sha256(apk), apk_name])
            with patch('sys.argv', argv_with_verify), patch.object(release, 'verify_apk', return_value=['arm64-v8a', 'x86_64']), \
                    patch.object(release, 'published_floor', return_value=32):
                with self.assertRaisesRegex(ValueError, 'empty output directory'):
                    release.main()


class ApkVariantTests(unittest.TestCase):
    def verify(self, code=24, abis="'arm64-v8a'", signer='a' * 64):
        badging = (f"package: name='io.github.hik4.todorbit' versionCode='{code}' versionName='1.0.20-beta.1'\n"
                   f"minSdkVersion:'26'\nnative-code: {abis}\n")
        def run(*args):
            if args[0] == 'apksigner':
                return f'Signer #1 certificate SHA-256 digest: {signer}'
            if args[0] == 'aapt2':
                return badging
            return ''
        with patch.object(release, 'run', side_effect=run):
            return release.verify_apk('candidate.apk', '1.0.20-beta.1', 24, 'a' * 64, ['arm64-v8a'])

    def test_arm64_same_code(self):
        self.assertEqual(self.verify(), ['arm64-v8a'])

    def test_flutter_abi_offset_rejected(self):
        with self.assertRaisesRegex(ValueError, 'ABI offsets'):
            self.verify(code=2024)

    def test_wrong_architecture_rejected(self):
        with self.assertRaisesRegex(ValueError, 'architecture'):
            self.verify(abis="'x86_64'")

    def test_wrong_signer_rejected(self):
        with self.assertRaisesRegex(ValueError, 'production identity'):
            self.verify(signer='b' * 64)


class CandidateNoticeTests(unittest.TestCase):
    def test_requires_current_notice_in_apk_and_bundle(self):
        with tempfile.TemporaryDirectory() as folder:
            notice = Path(release.__file__).resolve().parents[1] / 'THIRD_PARTY_NOTICES.md'
            for suffix, prefix in (('apk', ''), ('aab', 'base/')):
                with self.subTest(suffix=suffix):
                    package = Path(folder) / f'test.{suffix}'
                    with zipfile.ZipFile(package, 'w') as artifact:
                        artifact.writestr('unrelated.txt', 'test fixture')
                    with self.assertRaisesRegex(ValueError, 'missing'):
                        release.verify_project_notices(package)
                    with zipfile.ZipFile(package, 'w') as artifact:
                        artifact.writestr(prefix + 'assets/flutter_assets/THIRD_PARTY_NOTICES.md', 'old notice')
                    with self.assertRaisesRegex(ValueError, 'outdated'):
                        release.verify_project_notices(package)
                    with zipfile.ZipFile(package, 'w') as artifact:
                        artifact.write(notice, prefix + 'assets/flutter_assets/THIRD_PARTY_NOTICES.md')
                    release.verify_project_notices(package)
                    crlf_notice = notice.read_text(encoding='utf-8').replace('\r\n', '\n').replace('\n', '\r\n')
                    with zipfile.ZipFile(package, 'w') as artifact:
                        artifact.writestr(prefix + 'assets/flutter_assets/THIRD_PARTY_NOTICES.md', crlf_notice.encode('utf-8'))
                    release.verify_project_notices(package)

    def test_split_apks_verify_notices_and_manifest_checksums(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            uni, arm64, x64 = root / 'uni.apk', root / 'arm64.apk', root / 'x64.apk'
            notes, output = root / 'notes.md', root / 'output'
            notice = Path(release.__file__).resolve().parents[1] / 'THIRD_PARTY_NOTICES.md'
            for artifact, label in ((uni, 'uni'), (arm64, 'arm64'), (x64, 'x64')):
                with zipfile.ZipFile(artifact, 'w') as archive:
                    archive.write(notice, 'assets/flutter_assets/THIRD_PARTY_NOTICES.md')
                    archive.writestr('assets/marker.txt', label)
            notes.write_text('Split APK notes', encoding='utf-8')
            argv = ['prepare', '--apk', str(uni), '--arm64-apk', str(arm64), '--x64-apk', str(x64),
                    '--apk-only', '--version', '1.0.19-beta.10', '--version-code', '33',
                    '--certificate-sha256', 'a' * 64, '--notes', str(notes), '--output', str(output)]
            abi_returns = [['arm64-v8a', 'x86_64'], ['arm64-v8a'], ['x86_64']]
            with patch('sys.argv', argv), patch.object(release, 'verify_apk', side_effect=abi_returns), \
                    patch.object(release, 'published_floor', return_value=32), \
                    contextlib.redirect_stdout(io.StringIO()):
                release.main()
            manifest = json.loads((output / 'Todorbit-1.0.19-beta.10-android-update.json').read_text(encoding='utf-8'))
            self.assertEqual([item['abis'] for item in manifest['apks']], [['x86_64'], ['arm64-v8a'], ['arm64-v8a', 'x86_64']])
            sums = (output / 'ANDROID-SHA256SUMS.txt').read_text(encoding='utf-8')
            for filename in (
                'Todorbit-1.0.19-beta.10-android-universal.apk',
                'Todorbit-1.0.19-beta.10-android-arm64.apk',
                'Todorbit-1.0.19-beta.10-android-x64.apk',
                'Todorbit-1.0.19-beta.10-android-update.json',
            ):
                self.assertIn(filename, sums)

    def test_split_apk_fails_when_arm64_notice_missing(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            uni, arm64 = root / 'uni.apk', root / 'arm64.apk'
            notes, output = root / 'notes.md', root / 'output'
            notice = Path(release.__file__).resolve().parents[1] / 'THIRD_PARTY_NOTICES.md'
            with zipfile.ZipFile(uni, 'w') as archive:
                archive.write(notice, 'assets/flutter_assets/THIRD_PARTY_NOTICES.md')
            with zipfile.ZipFile(arm64, 'w') as archive:
                archive.writestr('assets/empty.txt', 'missing notice')
            notes.write_text('Split APK notes', encoding='utf-8')
            argv = ['prepare', '--apk', str(uni), '--arm64-apk', str(arm64), '--apk-only',
                    '--version', '1.0.19-beta.10', '--version-code', '33',
                    '--certificate-sha256', 'a' * 64, '--notes', str(notes), '--output', str(output)]
            with patch('sys.argv', argv), patch.object(release, 'verify_apk', return_value=['arm64-v8a', 'x86_64']), \
                    patch.object(release, 'published_floor', return_value=32), \
                    self.assertRaisesRegex(ValueError, 'missing the project third-party notice'):
                release.main()


class ApkOnlyPreparationTests(unittest.TestCase):
    def test_apk_only_retains_gates_and_emits_only_github_assets(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            apk, notes, output = root/'test.apk', root/'notes.md', root/'output'
            with zipfile.ZipFile(apk, 'w') as artifact:
                notice = Path(release.__file__).resolve().parents[1] / 'THIRD_PARTY_NOTICES.md'
                artifact.write(notice, 'assets/flutter_assets/THIRD_PARTY_NOTICES.md')
            notes.write_text('Experimental test notes', encoding='utf-8')
            argv = ['prepare', '--apk', str(apk), '--apk-only', '--version', '1.0.19-beta.10',
                    '--version-code', '33', '--certificate-sha256', 'a' * 64,
                    '--notes', str(notes), '--output', str(output)]
            with patch('sys.argv', argv), patch.object(release, 'verify_apk', return_value=['arm64-v8a', 'x86_64']) as verify, \
                    patch.object(release, 'published_floor', return_value=32) as floor, \
                    patch.object(release, 'run', side_effect=AssertionError('Unexpected AAB command')), contextlib.redirect_stdout(io.StringIO()):
                release.main()
            verify.assert_called_once_with(apk, '1.0.19-beta.10', 33, 'a' * 64, ['arm64-v8a', 'x86_64'])
            floor.assert_called_once()
            manifest = json.loads((output/'Todorbit-1.0.19-beta.10-android-update.json').read_text())
            self.assertEqual(manifest['versionCode'], 33)
            self.assertEqual(manifest['apks'][0]['sha256'], release.sha256(apk))
            self.assertEqual(len(list(output.iterdir())), 4)
            self.assertFalse(list(output.glob('*.aab')))

    def test_play_candidate_checksum_stays_separate_from_github_manifest(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            apk, bundle = root / 'test.apk', root / 'test.aab'
            notes, output = root / 'notes.md', root / 'output'
            notice = Path(release.__file__).resolve().parents[1] / 'THIRD_PARTY_NOTICES.md'
            for artifact, prefix in ((apk, ''), (bundle, 'base/')):
                with zipfile.ZipFile(artifact, 'w') as archive:
                    archive.write(notice, prefix + 'assets/flutter_assets/THIRD_PARTY_NOTICES.md')
            notes.write_text('Experimental test notes', encoding='utf-8')
            argv = ['prepare', '--apk', str(apk), '--aab', str(bundle), '--version', '1.0.19-beta.10',
                    '--version-code', '33', '--certificate-sha256', 'a' * 64,
                    '--notes', str(notes), '--output', str(output)]
            with patch('sys.argv', argv), patch.object(release, 'verify_apk', return_value=['arm64-v8a', 'x86_64']), \
                    patch.object(release, 'verify_bundle'), patch.object(release, 'published_floor', return_value=32), \
                    patch.object(release, 'run', side_effect=['', 'jar verified.', 'SHA256: ' + 'a' * 64]), \
                    contextlib.redirect_stdout(io.StringIO()):
                release.main()
            self.assertNotIn('.aab', (output / 'ANDROID-SHA256SUMS.txt').read_text())
            self.assertEqual((output / 'ANDROID-PLAY-SHA256SUMS.txt').read_text().split(),
                             [release.sha256(bundle), 'Todorbit-1.0.19-beta.10-android-play.aab'])

    def test_existing_default_still_requires_aab(self):
        with patch('sys.argv', ['prepare', '--apk', 'test.apk', '--version', '1.0.19-beta.10',
                                '--version-code', '33', '--certificate-sha256', 'a' * 64,
                                '--notes', 'notes.md', '--output', 'output']), \
                contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            release.main()

    def test_apk_only_cannot_silently_skip_supplied_aab(self):
        with patch('sys.argv', ['prepare', '--apk', 'test.apk', '--apk-only', '--aab', 'test.aab',
                                '--version', '1.0.19-beta.10', '--version-code', '33',
                                '--certificate-sha256', 'a' * 64, '--notes', 'notes.md', '--output', 'output']), \
                contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            release.main()


class SigningWorkflowTests(unittest.TestCase):
    workflow = Path(__file__).resolve().parents[1] / '.github/workflows/android-release.yml'

    def test_signing_outputs_stay_in_the_selected_mode(self):
        text = self.workflow.read_text(encoding='utf-8')
        cleanup, publish = text.split('      - name: Remove credentials\n', 1)[1].split(
            '      - name: Attest GitHub Android candidate provenance\n', 1)
        attestation, upload = publish.split('      - uses: actions/upload-artifact@', 1)
        self.assertIn('if: always()', cleanup)
        self.assertNotIn('if: always()', publish)
        self.assertIn("inputs.verify_only && 'release/android-verification' || 'release/android-candidate'", text)
        self.assertIn('--output $env:CANDIDATE_OUTPUT @extra', text)
        self.assertIn("inputs.verify_only && 'Todorbit-Android-signing-verification-only' || 'Todorbit-Android-signed-unpublished-candidate'", upload)
        self.assertIn("inputs.verify_only && 'ANDROID-VERIFICATION-SHA256SUMS.txt' || 'ANDROID-SHA256SUMS.txt'", attestation)
        output = '$' + '{{ env.CANDIDATE_OUTPUT }}'
        for suffix in ('/*.apk', '/*.json'):
            self.assertIn(output + suffix, attestation)
        self.assertIn(f'          path: {output}/\n', upload)

    def test_smart_import_opt_in_is_guarded_before_signing(self):
        text = self.workflow.read_text(encoding='utf-8')
        input_block = text.split('      smart_import:\n', 1)[1].split('\npermissions:', 1)[0]
        self.assertIn('default: false', input_block)
        guard_step = text.split('      - name: Check Smart Import release gate\n', 1)[1].split(
            '\n      - name: Materialize protected signing credentials', 1)[0]
        self.assertIn('if: inputs.smart_import || !inputs.verify_only', guard_step)
        self.assertIn("refs/heads/feature/todorbit-beta27-refinement", guard_step)
        self.assertIn('Stable Smart Import requires a protected production build', guard_step)
        self.assertIn('-Distribution github -SplitPerAbi -SmartImport:$enable', text)
        self.assertIn('-Mode Release -Distribution play -Bundle', text)
        self.assertNotIn('-Distribution play -Bundle -SmartImport', text)

        shell_bin = shutil.which('pwsh') or shutil.which('powershell')
        if not shell_bin:
            self.skipTest('PowerShell is required to execute the Smart Import gate step')
        gate_script = textwrap.dedent(guard_step.split('        run: |\n', 1)[1])
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            script = root / 'smart-import-gate.ps1'
            script.write_text("$ErrorActionPreference = 'Stop'\n" + gate_script, encoding='utf-8')
            args = [shell_bin, '-NoProfile', '-NonInteractive', '-File', str(script)]

            (root / 'pubspec.yaml').write_text('name: life_manager\nversion: 1.0.19-beta.31+54\n', encoding='utf-8')
            env = os.environ.copy()
            env['GITHUB_REF'] = 'refs/heads/feature/todorbit-beta27-refinement'
            ok = subprocess.run(args, cwd=root, env=env, capture_output=True, text=True, timeout=20)
            self.assertEqual(ok.returncode, 0, ok.stderr)

            wrong_branch_env = os.environ.copy()
            wrong_branch_env['GITHUB_REF'] = 'refs/heads/main'
            wrong_branch = subprocess.run(args, cwd=root, env=wrong_branch_env, capture_output=True, text=True, timeout=20)
            self.assertNotEqual(wrong_branch.returncode, 0)
            self.assertIn('Experimental branch', wrong_branch.stderr)

            (root / 'pubspec.yaml').write_text('name: life_manager\nversion: 1.0.19+54\n', encoding='utf-8')
            stable_ver = subprocess.run(args, cwd=root, env=env, capture_output=True, text=True, timeout=20)
            self.assertNotEqual(stable_ver.returncode, 0)
            self.assertIn('Stable Smart Import requires', stable_ver.stderr)

            signed = dict(env, SMART_IMPORT='true', SIGNED_PUBLIC_FEED='true', VERIFY_ONLY='false',
                          PUBLIC_UPDATE_KEY='AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=')
            stable_signed = subprocess.run(args, cwd=root, env=signed, capture_output=True, text=True, timeout=20)
            self.assertEqual(stable_signed.returncode, 0, stable_signed.stderr)
            disabled = subprocess.run(args, cwd=root, env=dict(signed, SMART_IMPORT='false'),
                                      capture_output=True, text=True, timeout=20)
            self.assertNotEqual(disabled.returncode, 0)
            self.assertIn('Stable Smart Import requires', disabled.stderr)
            verify_only = subprocess.run(args, cwd=root, env=dict(signed, VERIFY_ONLY='true'),
                                         capture_output=True, text=True, timeout=20)
            self.assertNotEqual(verify_only.returncode, 0)
            self.assertIn('Stable Smart Import requires', verify_only.stderr)

    def test_cleanup_runs_the_workflow_script_with_disposable_files(self):
        pwsh = shutil.which('pwsh')
        if not pwsh:
            self.skipTest('PowerShell 7 is required to execute the workflow cleanup step')
        text = self.workflow.read_text(encoding='utf-8')
        step = text.split('      - name: Remove credentials\n', 1)[1].split('\n      - name:', 1)[0]
        cleanup = textwrap.dedent(step.split('        run: |\n', 1)[1])
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            paths = (root / 'android/key.properties', root / 'runner/todorbit-production.jks')
            for path in paths:
                path.parent.mkdir()
                path.write_text('disposable fixture', encoding='utf-8')
            script = root / 'cleanup.ps1'
            header = "$ErrorActionPreference = 'Stop'\n$env:RUNNER_TEMP = Join-Path $PWD 'runner'\n"
            for remaining in paths:
                with self.subTest(remaining=remaining.name):
                    # Force a removal failure without relying on host-specific locking.
                    wrapper = f"""function Remove-Item {{
    param($LiteralPath, [switch]$Force, $ErrorAction)
    foreach ($path in $LiteralPath) {{
        if ((Split-Path $path -Leaf) -ne '{remaining.name}') {{
            Microsoft.PowerShell.Management\\Remove-Item -LiteralPath $path -Force
        }}
    }}
}}
"""
                    script.write_text(header + wrapper + cleanup, encoding='utf-8')
                    args = [pwsh, '-NoProfile', '-NonInteractive', '-File', str(script)]
                    result = subprocess.run(args, cwd=root, capture_output=True, text=True, timeout=20)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn('Temporary Android signing files remain after cleanup', result.stderr)
                    self.assertEqual([path for path in paths if path.exists()], [remaining])
                    for path in paths:
                        path.write_text('disposable fixture', encoding='utf-8')
            script.write_text(header + cleanup, encoding='utf-8')
            for case in ('both files exist', 'both files already absent'):
                with self.subTest(case=case):
                    result = subprocess.run(args, cwd=root, capture_output=True, text=True, timeout=20)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertFalse(any(path.exists() for path in paths))


if __name__ == '__main__':
    unittest.main()
