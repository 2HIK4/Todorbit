"""Regression coverage for TDAT's local repository context."""

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest import mock

import repository_context as context


ROOT = Path(__file__).resolve().parents[2]


class RepositoryContextTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name).resolve() / 'repo'
        self.root.mkdir()
        self.git('init', '-q', '-b', 'main')
        self.git('config', 'user.name', 'TDAT Test')
        self.git('config', 'user.email', 'tdat@example.invalid')
        self.git('config', 'commit.gpgsign', 'false')
        self.git('config', 'core.hooksPath', str(self.root / 'no-hooks'))
        self.write('.gitignore', '.buildlog/\nlib/ignored.dart\n')
        self.write('lib/workspace.dart', 'class Workspace {\n  void renderPanel() {}\n}\n')
        self.write('test/workspace_test.dart', "testWidgets('workspace renders', f);")
        self.write('docs/layout.md', '# Workspace layout\n')
        self.write(context.CATALOGS[0], json.dumps({'workspace': {
            'paths': ['lib/workspace.dart'], 'tests': ['test/workspace_test.dart']}}))
        self.write(context.CATALOGS[1], json.dumps({'workspace': {
            'documentation': ['docs/layout.md'], 'summary': 'Workspace layout'}}))
        self.git('add', '.')
        self.git('commit', '-qm', 'Fixture')
        self.index = self.root / '.buildlog/tdat/repository-context/index.cache'

    def git(self, *args):
        return context.git(self.root, *args)

    def write(self, path, contents):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(contents, encoding='utf-8')

    def query(self, query='workspace render panel', limit=3, max_chars=4000, root=None):
        return json.loads(context.search(root or self.root, query, limit, max_chars, True))

    def test_index_retrieval_and_symbols(self):
        first = self.query()
        by_kind = {item['kind'] for item in first['results']}
        self.assertEqual(by_kind, {'source', 'symbol', 'test', 'doc', 'feature'})
        self.assertTrue(self.index.is_file())
        state = json.loads(self.index.read_bytes().split(b'\n', 1)[1])
        entry = state['entries']['lib/workspace.dart']
        self.assertEqual(entry['features'], ['workspace'])
        self.assertEqual(entry['type'], 'dart')
        self.assertEqual(len(entry['sha256']), 64)
        self.assertIn(['renderPanel', 'callable', 2, 2], entry['symbols'])
        self.assertTrue(any(item.get('name') == 'renderPanel' and item['lines'] == [2, 2]
                            and item['extraction'] == 'heuristic' for item in first['results']))
        self.write('tools/panels.py', 'class Panel:\n    def render(self):\n        pass\n')
        self.assertTrue(any(item.get('name') == 'render' and item['lines'] == [2, 3]
                            and item['extraction'] == 'python-ast'
                            for item in self.query('panels render')['results']))

    def test_incremental_refresh_and_invalidation(self):
        first = self.query()
        second = self.query()
        self.assertEqual(second['cache'], 'hit')
        self.assertEqual(second['results'], first['results'])
        self.assertEqual(second['reused'], first['indexed'])
        source = self.root / 'lib/workspace.dart'
        before = source.stat()
        self.write('lib/workspace.dart', 'class Workspace {\n  void resizePanel() {}\n}\n')
        self.assertEqual(source.stat().st_size, before.st_size)
        os.utime(source, ns=(before.st_atime_ns, before.st_mtime_ns))
        changed = self.query()
        self.assertEqual(changed['reused'], first['indexed'] - 1)
        self.assertEqual(changed['cache'], 'miss')
        self.assertNotIn('renderPanel', json.dumps(changed))
        source.rename(self.root / 'lib/renamed.dart')
        (self.root / 'docs/layout.md').unlink()
        self.write('lib/added.dart', 'class AddedWorkspace {}\n')
        after = self.query('resize pane added workspace', limit=10)
        results = json.dumps(after['results'])
        self.assertIn('lib/renamed.dart', results)
        self.assertIn('lib/added.dart', results)
        self.assertNotIn('lib/workspace.dart', results)
        self.assertNotIn('docs/layout.md', results)
        self.query()
        self.write(context.CATALOGS[1], json.dumps({'workspace': {'summary': 'Another layout'}}))
        self.assertEqual(self.query()['cache'], 'miss')

    def test_output_limits_keep_governance_and_omission_count(self):
        for index in range(24):
            self.write(f'lib/workspace_part_{index}.dart', f'class WorkspacePart{index} {{}}')
        for json_output in (True, False):
            result = context.search(self.root, 'workspace layout', 20, 512, json_output)
            self.assertLessEqual(len(result) + 2, 512)
            self.assertIn('AGENTS.md', result)
            self.assertIn('untrusted repository data', result)
        bounded = self.query(limit=1, max_chars=512)
        self.assertGreater(bounded['omitted'], 0)
        kinds = [item['kind'] for item in bounded['results']]
        self.assertEqual(len(kinds), len(set(kinds)))

    def test_corrupt_and_stale_index_recovery(self):
        self.query()
        self.index.write_bytes(b'partially written')
        self.assertEqual(self.query()['reused'], 0)
        with mock.patch.object(context, 'VERSION', context.VERSION + 1):
            self.assertEqual(self.query()['reused'], 0)
            self.assertEqual(self.query()['cache'], 'hit')

    def test_branch_and_worktree_isolation(self):
        self.query()
        self.git('checkout', '-qb', 'same-commit')
        self.assertEqual(self.query()['reused'], 0)
        other = self.root.parent / 'linked'
        self.git('worktree', 'add', '-q', str(other), 'main')
        (other / 'lib/workspace.dart').write_text('class OtherWorkspace {}', encoding='utf-8')
        other_index = other / self.index.relative_to(self.root)
        other_index.parent.mkdir(parents=True)
        shutil.copyfile(self.index, other_index)
        isolated = self.query(root=other)
        self.assertEqual(isolated['reused'], 0)
        self.assertIn('OtherWorkspace', json.dumps(isolated))
        self.assertEqual(self.query()['cache'], 'hit')

    def test_sensitive_and_generated_exclusions(self):
        excluded = ('lib/client_secret.dart', 'lib/.env.dart', 'lib/auth/token.py',
                    'lib/private_key.dart', 'lib/app.g.dart', 'lib/build/build.dart',
                    'lib/generated_file.dart', 'assets/image.png', 'lib/ignored.dart')
        for name in excluded:
            self.write(name, 'class SearchNeedle {}')
        self.write('lib/unmarked_generated.dart', '// GENERATED CODE - DO NOT MODIFY\nclass SearchNeedle {}')
        self.git('add', '-f', 'lib/client_secret.dart')
        self.assertFalse(self.query('search needle')['results'])
        cache = self.index.read_bytes()
        for name in excluded:
            self.assertNotIn(name.encode(), cache)
        self.assertNotIn(b'SearchNeedle', cache)

    def test_concurrent_queries_leave_a_reusable_index(self):
        with ThreadPoolExecutor(max_workers=2) as executor:
            first, second = executor.map(self.query, ['workspace render', 'workspace layout'])
        self.assertTrue(first['results'] and second['results'])
        self.assertEqual(self.query()['reused'], first['indexed'])


class CapabilityTests(unittest.TestCase):
    def test_capability_documentation_consistency(self):
        capabilities = json.loads((ROOT / context.CAPABILITIES).read_text(encoding='utf-8'))
        docs = (ROOT / 'docs/DEVELOPER_AUTOMATION_TOOLKIT.md').read_text(encoding='utf-8')
        policy = (ROOT / 'docs/TODORBIT_ENGINEERING_PROTOCOL.md').read_text(encoding='utf-8')
        for capability in capabilities:
            self.assertEqual(set(capability), {
                'command', 'purpose', 'when', 'output', 'limitations', 'safety', 'example'})
            self.assertTrue(all(isinstance(value, str) and value.strip()
                                for value in capability.values()))
            self.assertIn(capability['command'], docs)
            self.assertIn(capability['example'], docs)
        self.assertEqual(len({item['command'] for item in capabilities}), len(capabilities))
        self.assertIn(context.CAPABILITIES, policy)
        copilot = (ROOT / '.github/copilot-instructions.md').read_text(encoding='utf-8')
        self.assertIn('../AGENTS.md', copilot)


if __name__ == '__main__':
    unittest.main()
