"""Exercise Sandbox staging with inert packages; never install on the host."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SHELL = shutil.which('pwsh') or shutil.which('powershell')


@unittest.skipUnless(SHELL, 'PowerShell required')
class SandboxPreparationTest(unittest.TestCase):
    def stage(self, version, *, bad_digest=False, schema=26, verification_only=False,
              smart_import=False, previous=False, bad_previous_digest=False, capture=False):
        temporary = tempfile.TemporaryDirectory(prefix='todorbit-sandbox-prepare-')
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        (root/'tools').mkdir()
        (root/'lib/data').mkdir(parents=True)
        (root/'pubspec.yaml').write_text(f'name: fixture\nversion: {version}+31\n')
        (root/'lib/data/app_database.dart').write_text(f'const currentSchemaVersion = {schema};')
        for name in ('prepare-windows-sandbox-acceptance.ps1', 'windows-sandbox-acceptance.ps1'):
            shutil.copyfile(ROOT/'tools'/name, root/'tools'/name)
        packages = root/'packages'
        packages.mkdir()
        hashes = {}
        for suffix in ('setup.exe', 'portable.zip'):
            prefix = 'verification-only-' if verification_only else ''
            name = f'Todorbit-{prefix}{version}-win-x64-{suffix}'
            data = b'inert fixture: never executable'
            (packages/name).write_bytes(data)
            digest = '0'*64 if bad_digest else hashlib.sha256(data).hexdigest()
            (packages/(name+'.sha256')).write_text(f'{digest}  {name}\n')
            hashes[suffix] = digest
        args = [SHELL, '-NoProfile', '-NonInteractive', '-File',
                str(root/'tools/prepare-windows-sandbox-acceptance.ps1'),
                '-PackagesDirectory', str(packages)]
        if verification_only or smart_import:
            fixtures = root/'docs/import-protocol/examples'
            fixtures.mkdir(parents=True)
            for name in ('minimal.todorbit', 'unicode.todorbit'):
                (fixtures/name).write_text('{}')
        if verification_only:
            (packages/'windows-artifacts.json').write_text(json.dumps({
                'source': 'a'*40, 'build': f'{version}+31', 'smartImport': True,
                'drive': False, 'installerSha256': hashes['setup.exe'],
                'portableSha256': hashes['portable.zip'],
            }))
            args.append('-VerificationOnly')
        elif smart_import:
            args.append('-SmartImport')
        if previous:
            helpers = root/'tools/dev/app_automation'
            helpers.mkdir(parents=True)
            shutil.copyfile(ROOT/'tools/dev/app_automation/WindowsAccessibility.cs',
                            helpers/'WindowsAccessibility.cs')
            for flag, suffix in (('PreviousSetup', 'setup.exe'), ('PreviousPortable', 'portable.zip')):
                source = packages/f'Todorbit-1.0.19-beta.31-win-x64-{suffix}'
                payload = suffix.encode()
                source.write_bytes(payload)
                digest = hashlib.sha256(payload).hexdigest()
                if bad_previous_digest and flag == 'PreviousPortable':
                    digest = '0'*64
                args.extend([f'-{flag}', str(source), f'-{flag}Sha256', digest])
        if capture:
            args.append('-CaptureSoftwareUpdates')
        result = subprocess.run(args, capture_output=True, text=True, timeout=30)
        return root, result

    def test_prerelease_assets_and_installer_display_keep_beta_identity(self):
        root, result = self.stage('1.0.19-beta.19')
        self.assertEqual(result.returncode, 0, result.stderr)
        manifest = json.loads(next(root.glob('.buildlog/*/payload/packages.json')).read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['version'], '1.0.19-beta.19')
        self.assertEqual(manifest['installerVersion'], '1.0.19-beta.19')
        self.assertEqual(manifest['schemaVersion'], 26)
        self.assertEqual(manifest['tableCount'], 52)
        self.assertEqual(len(manifest['hashes']), 2)
        configuration = next(root.glob('.buildlog/*/*.wsb')).read_text(encoding='utf-8-sig')
        self.assertIn('<ReadOnly>true</ReadOnly>', configuration)
        self.assertNotIn(str(ROOT), configuration)

    def test_stable_assets_remain_compatible(self):
        root, result = self.stage('1.0.18')
        self.assertEqual(result.returncode, 0, result.stderr)
        manifest = json.loads(next(root.glob('.buildlog/*/payload/packages.json')).read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['version'], manifest['installerVersion'])

    def test_tampered_package_sidecar_fails_before_vm_configuration(self):
        root, result = self.stage('1.0.19-beta.8', bad_digest=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Package sidecar mismatch', result.stderr)
        self.assertEqual(list(root.glob('.buildlog/*/*.wsb')), [])

    def test_schema27_counts_the_named_checklist_group_table(self):
        root, result = self.stage('1.0.19-beta.12', schema=27)
        self.assertEqual(result.returncode, 0, result.stderr)
        manifest = json.loads(next(root.glob('.buildlog/*/payload/packages.json')).read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['schemaVersion'], 27)
        self.assertEqual(manifest['tableCount'], 53)

    def test_schema28_counts_alarm_configuration(self):
        root, result = self.stage('1.0.19-beta.14', schema=28)
        self.assertEqual(result.returncode, 0, result.stderr)
        manifest = json.loads(next(root.glob('.buildlog/*/payload/packages.json')).read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['schemaVersion'], 28)
        self.assertEqual(manifest['tableCount'], 54)

    def test_schema29_counts_resource_subtask_assignments(self):
        root, result = self.stage('1.0.19-beta.22', schema=29)
        self.assertEqual(result.returncode, 0, result.stderr)
        manifest = json.loads(next(root.glob('.buildlog/*/payload/packages.json')).read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['schemaVersion'], 29)
        self.assertEqual(manifest['tableCount'], 55)

    def test_schema30_verification_only_payload_is_offline(self):
        root, result = self.stage('1.0.19-beta.30', schema=30, verification_only=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = next(root.glob('.buildlog/*/payload'))
        manifest = json.loads((payload/'packages.json').read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['tableCount'], 56)
        self.assertTrue(manifest['verificationOnly'])
        self.assertEqual(manifest['artifactSource'], 'a'*40)
        self.assertTrue((payload/'unicode.todorbit').is_file())
        configuration = next(root.glob('.buildlog/*/*.wsb')).read_text(encoding='utf-8-sig')
        self.assertIn('<Networking>Disable</Networking>', configuration)
        self.assertIn('<ClipboardRedirection>Disable</ClipboardRedirection>', configuration)
        self.assertIn('-NonInteractive', configuration)

    def test_tampered_verification_only_package_cannot_emit_a_vm_configuration(self):
        root, result = self.stage('1.0.19-beta.30', schema=30, verification_only=True, bad_digest=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Verification-only package digest mismatch', result.stderr)
        self.assertEqual(list(root.glob('.buildlog/*/*.wsb')), [])

    def test_schema30_smart_import_candidate_payload_stages_examples(self):
        root, result = self.stage('1.0.19-beta.31', schema=30, smart_import=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = next(root.glob('.buildlog/*/payload'))
        manifest = json.loads((payload/'packages.json').read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['tableCount'], 56)
        self.assertFalse(manifest['verificationOnly'])
        self.assertTrue(manifest['smartImport'])
        self.assertTrue((payload/'minimal.todorbit').is_file())
        self.assertTrue((payload/'unicode.todorbit').is_file())

    def test_previous_setup_and_portable_are_bound_to_one_release(self):
        root, result = self.stage('1.0.19-beta.32', schema=30, smart_import=True,
                                  previous=True, capture=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = next(root.glob('.buildlog/*/payload'))
        manifest = json.loads((payload/'packages.json').read_text(encoding='utf-8-sig'))
        self.assertEqual(manifest['previousVersion'], '1.0.19-beta.31')
        self.assertTrue(manifest['captureSoftwareUpdates'])
        for name in ('previous-setup.exe', 'previous-portable.zip', 'WindowsAccessibility.cs'):
            self.assertEqual(manifest['hashes'][name], hashlib.sha256((payload/name).read_bytes()).hexdigest())
        config = (payload.parent/'Todorbit-Acceptance.wsb').read_text(encoding='utf-8-sig')
        self.assertIn('-NoProfile -NonInteractive', config)

    def test_wrong_previous_portable_digest_prevents_vm_configuration(self):
        root, result = self.stage('1.0.19-beta.32', previous=True, bad_previous_digest=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Prior portable.zip digest mismatch', result.stderr)
        self.assertEqual(list(root.glob('.buildlog/*/*.wsb')), [])

    def test_unreviewed_schema_cannot_emit_a_vm_configuration(self):
        root, result = self.stage('1.0.19-beta.12', schema=31)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Review the Sandbox table count', result.stderr)
        self.assertEqual(list(root.glob('.buildlog/*/*.wsb')), [])


if __name__ == '__main__':
    unittest.main()
