"""Exercise the actual governance checks in disposable Git repositories."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SHELL = shutil.which('pwsh') or shutil.which('powershell')
SPEC = importlib.util.spec_from_file_location('check_docs', ROOT / 'tools/dev/check-docs.py')
CHECK = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECK)


class RepositoryFixture(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='todorbit-governance-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        env = {key: value for key, value in os.environ.items() if not key.startswith('GIT_')}
        env.update(GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL=os.devnull)
        self.enterContext(patch.dict(os.environ, env, clear=True))
        self.git('init', '--quiet', '--template=')
        for filename in CHECK.DEFAULTS:
            self.write(filename, '# Fixture document\n')
        catalogue = (ROOT / 'docs/FEATURES.md').read_text(encoding='utf-8')
        self.write('docs/FEATURES.md', catalogue)
        for link, _ in CHECK.local_links(catalogue):
            target = CHECK.repo_path(self.root, self.root / 'docs', link)
            if target and not target.exists():
                self.write(target.relative_to(self.root), '')
        self.write('AGENTS.md', '\n'.join(f'[Route]({route})'
                                         for route in sorted(CHECK.ROOT_ROUTES)))
        for filename in CHECK.ROOT_ROUTES:
            if filename.endswith('/SKILL.md'):
                name = Path(filename).parent.name
                self.write(filename, f'---\nname: {name}\ndescription: Fixture skill\n---\n')
        for filename in CHECK.ADAPTERS:
            self.write(filename, '@./AGENTS.md\n')
        self.write('tools/dev/features.json', json.dumps({
            'demo': {'paths': ['lib/example.dart'], 'tests': ['test/example_test.dart']},
        }))
        self.write('lib/example.dart', '')
        self.write('test/example_test.dart', '')

    def git(self, *args):
        return subprocess.run(['git', *args], cwd=self.root,
                              check=True, capture_output=True)

    def write(self, filename, content):
        path = self.root / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding='utf-8')

    def validate(self):
        return CHECK.validate(root=self.root)


class RoutingTests(RepositoryFixture):
    def test_accepts_valid_routes_and_ignores_markdown_examples_and_ignored_files(self):
        self.write('.gitignore', '/build/\n')
        self.write('build/AGENTS.md', '[Missing](./missing.md)')
        self.write('lib/AGENTS.md', '[Root](../AGENTS.md)\n[Example](<example file.md>)')
        self.write('lib/example file.md', '')
        self.write(CHECK.PROTOCOL, '```md\n[Sample](missing.md)\n```\n'
                                   'Write `[Inline example](missing.md)`.\n'
                                   '[External](https://example.com/path)\n')
        self.assertEqual(self.validate(), [])

    def test_valid_route_survives_literal_backticks_in_separate_paragraphs(self):
        self.write('lib/AGENTS.md', 'Literal backtick `\n\n[Root](../AGENTS.md)\n\n'
                                   'Another literal backtick `\n')
        self.assertEqual(self.validate(), [])

    def test_broken_links_and_missing_files_return_actionable_errors(self):
        self.write(CHECK.PROTOCOL, '[Missing](./nonexistent.md)')
        (self.root / 'docs/TESTING.md').unlink()
        errors = self.validate()
        self.assertIn(f'{CHECK.PROTOCOL}: broken local link ./nonexistent.md', errors)
        self.assertIn('docs/TESTING.md: documentation file missing or outside the repository', errors)

    def test_rejects_disconnected_root_and_agent_adapters(self):
        self.write('AGENTS.md', '# Root without routes')
        self.write('CLAUDE.md', '@./AGENT.md\n')
        self.write('GEMINI.md', '@./AGENTS.md\nA divergent policy.\n')
        errors = self.validate()
        self.assertIn(f'AGENTS.md: missing link to {CHECK.PROTOCOL}', errors)
        self.assertIn('CLAUDE.md: expected only the @./AGENTS.md import', errors)
        self.assertIn('GEMINI.md: expected only the @./AGENTS.md import', errors)

    def test_hidden_literal_and_image_targets_do_not_count_as_routes(self):
        self.write('AGENTS.md', f'<!--\n[Hidden]({CHECK.PROTOCOL})\n-->\n'
                               f'`[Literal]({CHECK.PROTOCOL})`\n'
                               f'![Image]({CHECK.PROTOCOL})')
        self.assertIn(f'AGENTS.md: missing link to {CHECK.PROTOCOL}', self.validate())

    def test_new_and_tracked_scoped_instructions_require_shared_routes(self):
        self.write('lib/AGENTS.md', '# Local policy')
        self.git('add', 'lib/AGENTS.md')
        self.write('lib/AGENTS.override.md', '[Root](../AGENTS.md)')
        self.write('AGENTS.override.md', '[Shadowed](AGENTS.md)')
        errors = self.validate()
        self.assertTrue(any(error.startswith('lib/AGENTS.md:') for error in errors))
        self.assertTrue(any(error.startswith('AGENTS.override.md:') for error in errors))
        self.write('lib/AGENTS.md', '[Root](../AGENTS.md)')
        self.write('AGENTS.override.md', f'[Protocol]({CHECK.PROTOCOL})')
        self.assertEqual(self.validate(), [])

    def test_skill_name_and_reference_drift_are_detected(self):
        filename = f'{CHECK.SKILLS}/reusable-lesson/SKILL.md'
        self.write(filename, '---\nname: stale-name\ndescription: Learn\n---\n[Guide](missing.md)')
        errors = self.validate()
        self.assertIn(f'{filename}: expected matching skill name and description in frontmatter', errors)
        self.assertIn(f'{filename}: broken local link missing.md', errors)

    def test_catalog_rejects_missing_and_out_of_tree_targets(self):
        self.write('tools/dev/features.json', json.dumps({
            'demo': {'paths': ['../escape'], 'tests': ['test/not_registered_test.dart']},
        }))
        errors = self.validate()
        self.assertTrue(any('demo.paths' in error and '../escape' in error for error in errors))
        self.assertTrue(any('demo.tests' in error and 'not_registered' in error for error in errors))

    def test_catalog_rejects_duplicate_keys_and_empty_test_groups(self):
        filename = 'tools/dev/features.json'
        self.write(filename, '{"demo": {}, "demo": {}}')
        self.assertEqual(self.validate(), [f"{filename}: duplicate key 'demo'"])
        self.write(filename, '{"demo": {}, "Demo": {}}')
        self.assertEqual(self.validate(), [f"{filename}: duplicate key 'Demo'"])
        self.write(filename, '{"demo": {"paths": ["lib/example.dart"], "tests": []}}')
        self.assertEqual(self.validate(), [f'{filename}: demo.tests: expected a nonempty list'])

    def test_catalog_accepts_registered_python_tool_suite(self):
        self.write('tools/test_example.py', '')
        self.write('tools/dev/features.json', json.dumps({
            'demo': {'paths': ['lib'], 'tests': ['tools/test_example.py']},
        }))
        self.assertEqual(self.validate(), [])

    def test_catalog_requires_tests_instead_of_arbitrary_existing_paths(self):
        self.write('test/no_tests/README.md', '')
        (self.root / 'test/no_tests/empty_test.dart').mkdir()
        self.write('tools/dev/features.json', json.dumps({
            'demo': {'paths': ['lib'], 'tests': ['AGENTS.md', 'test/no_tests', 'test']},
        }))
        errors = self.validate()
        self.assertEqual(len(errors), 3)
        self.assertTrue(all('expected a focused Flutter test path' in error for error in errors))


@unittest.skipUnless(SHELL, 'PowerShell is required to execute the verification helper')
class ReceiptTests(RepositoryFixture):
    def setUp(self):
        super().setUp()
        shutil.copytree(ROOT / 'tools/dev/modules', self.root / 'tools/dev/modules')
        for filename in ('tools/dev/check-docs.py', 'tools/dev/check_public_catalogue.py',
                         'tools/dev/verify.ps1'):
            shutil.copyfile(ROOT / filename, self.root / filename)
        self.git('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid',
                 'commit', '--quiet', '--allow-empty', '-m', 'Synthetic baseline')
        self.git('config', 'status.showUntrackedFiles', 'no')
        self.write('tools/test_dev_governance.py', 'import unittest\n'
                   'class Fixture(unittest.TestCase):\n'
                   '    def test_disposable(self): self.assertTrue(True)\n')

    def run_governance(self):
        result = subprocess.run(
            [SHELL, '-NoProfile', '-NonInteractive', '-File',
             str(self.root / 'tools/dev/verify.ps1'), '-Mode', 'Governance'],
            cwd=self.root, capture_output=True, text=True, timeout=30,
        )
        receipts = list(self.root.glob('.buildlog/verify/*/result.json'))
        self.assertEqual(len(receipts), 1, result.stdout + result.stderr)
        return result, json.loads(receipts[0].read_text(encoding='utf-8-sig'))

    def test_complete_governance_receipt_records_all_commands(self):
        result, receipt = self.run_governance()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(receipt['schemaVersion'], 1)
        self.assertEqual(receipt['status'], 'passed')
        self.assertEqual(receipt['mode'], 'Governance')
        self.assertEqual(receipt['plannedStepCount'], len(receipt['steps']))
        self.assertEqual([step['tool'] for step in receipt['steps']], ['python', 'python', 'git'])
        self.assertTrue(all(step['exitCode'] == 0 for step in receipt['steps']))
        self.assertEqual(receipt['source'], self.git('rev-parse', 'HEAD').stdout.decode().strip())
        self.assertTrue(receipt['dirty'])
        self.assertTrue(receipt['finishedAt'])

    def test_broken_catalog_fails_and_cannot_claim_the_later_checks_ran(self):
        self.write('tools/dev/features.json', 'not JSON')
        result, receipt = self.run_governance()
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(receipt['status'], 'failed')
        self.assertIn('rerun Governance', result.stderr)
        self.assertNotIn('-Resume', result.stderr)
        self.assertTrue(receipt['finishedAt'])
        self.assertEqual(receipt['plannedStepCount'], 3)
        self.assertEqual(len(receipt['steps']), 1)
        self.assertNotEqual(receipt['steps'][0]['exitCode'], 0)
        self.assertIn('tools/dev/features.json', Path(receipt['steps'][0]['log']).read_text(
            encoding='utf-8-sig'))


if __name__ == '__main__':
    unittest.main()
