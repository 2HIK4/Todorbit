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


def read_log(path):
    """Read PowerShell 5.1 UTF-16 or PowerShell 7 UTF-8 redirected logs."""
    raw = Path(path).read_bytes()
    return raw.decode('utf-16' if raw.startswith((b'\xff\xfe', b'\xfe\xff')) else 'utf-8-sig')


SPEC = importlib.util.spec_from_file_location('check_docs', ROOT / 'tools/dev/check-docs.py')
CHECK = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECK)

OPENCODE_SPEC = importlib.util.spec_from_file_location(
    'check_opencode', ROOT / 'tools/dev/check-opencode.py')
OPENCODE = importlib.util.module_from_spec(OPENCODE_SPEC)
OPENCODE_SPEC.loader.exec_module(OPENCODE)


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
        self.write(CHECK.PROTOCOL, '# Fixture protocol\n\n'
                                   '## Agent task contract\n\n'
                                   'Report **PASS**, **FAIL**, **BLOCKED** or **NOT RUN**.\n\n'
                                   f'{CHECK.LIFECYCLE_HEADING}\n\n'
                                   '## Definition of Done\n')
        self.write('AGENTS.md', '\n'.join(f'[Route]({route})'
                                         for route in sorted(CHECK.ROOT_ROUTES)))
        for filename in CHECK.ROOT_ROUTES:
            if filename.endswith('/SKILL.md'):
                name = Path(filename).parent.name
                self.write(filename, f'---\nname: {name}\ndescription: Fixture skill\n---\n')
        for filename in CHECK.ADAPTERS:
            self.write(filename, '@./AGENTS.md\n')
        self.write(CHECK.OPENCODE, json.dumps({
            '$schema': CHECK.OPENCODE_SCHEMA,
            'default_agent': CHECK.OPENCODE_DEFAULT_AGENT,
            'instructions': [CHECK.PROTOCOL],
            'mcp': {'servers': {
                name: {'type': 'local', 'command': [f'<configure-{name}>'], 'disabled': True}
                for name in CHECK.OPENCODE_DISABLED_MCP
            }},
            'permissions': [
                {'action': action, 'resource': resource, 'effect': effect}
                for action, resource, effect in CHECK.OPENCODE_REQUIRED_RULES
            ],
            'agents': {
                CHECK.OPENCODE_REVIEWER: {
                    'description': 'Read-only fixture reviewer',
                    'mode': 'subagent',
                    'system': 'Review only.',
                    'permissions': [
                        {'action': action, 'resource': resource, 'effect': effect}
                        for action, resource, effect in (
                            CHECK.OPENCODE_REVIEWER_DENIES[0],
                            *CHECK.OPENCODE_REVIEWER_ALLOWS,
                            *CHECK.OPENCODE_REVIEWER_DENIES[1:],
                        )
                    ],
                },
            },
        }, indent=2))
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
                                   '[External](https://example.com/path)\n\n'
                                   '## Agent task contract\n\n'
                                   '**PASS** **FAIL** **BLOCKED** **NOT RUN**\n\n'
                                   f'{CHECK.LIFECYCLE_HEADING}\n\n'
                                   '## Definition of Done\n')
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


class OpenCodeTests(RepositoryFixture):
    def config(self):
        return json.loads((self.root / CHECK.OPENCODE).read_text(encoding='utf-8'))

    def write_config(self, config):
        self.write(CHECK.OPENCODE, json.dumps(config, indent=2))

    def test_accepts_the_shared_loader_and_canonical_skill_routes(self):
        self.assertEqual(self.validate(), [])

    def test_requires_the_agent_task_contract_and_status_vocabulary(self):
        self.write(CHECK.PROTOCOL, '# Fixture protocol\n\n## Definition of Done\n')
        errors = self.validate()
        self.assertIn(f'{CHECK.PROTOCOL}: missing ## Agent task contract', errors)
        self.assertIn(f'{CHECK.PROTOCOL}: missing {CHECK.LIFECYCLE_HEADING}', errors)
        for term in ('PASS', 'FAIL', 'BLOCKED', 'NOT RUN'):
            self.assertIn(f'{CHECK.PROTOCOL}: missing task status {term}', errors)

    def test_requires_external_worktree_allows_to_follow_the_broad_ask(self):
        config = self.config()
        rules = config['permissions']
        broad = next(rule for rule in rules
                     if (rule['action'], rule['resource'], rule['effect'])
                     == ('external_directory', '*', 'ask'))
        rules.remove(broad)
        rules.append(broad)
        self.write_config(config)
        self.assertTrue(any('must follow' in error and 'worktrees/*' in error
                            for error in self.validate()))

    def test_requires_the_read_only_reviewer_subagent(self):
        config = self.config()
        del config['agents'][CHECK.OPENCODE_REVIEWER]
        self.write_config(config)
        self.assertIn(f'{CHECK.OPENCODE}: missing read-only {CHECK.OPENCODE_REVIEWER} subagent',
                      self.validate())

    def test_reviewer_must_be_a_subagent(self):
        config = self.config()
        config['agents'][CHECK.OPENCODE_REVIEWER]['mode'] = 'primary'
        self.write_config(config)
        self.assertIn(f'{CHECK.OPENCODE}: {CHECK.OPENCODE_REVIEWER} mode must be subagent',
                      self.validate())

    def test_reviewer_rejects_allow_rules_and_requires_safety_denials(self):
        config = self.config()
        reviewer = config['agents'][CHECK.OPENCODE_REVIEWER]['permissions']
        reviewer.append({'action': 'edit', 'resource': 'docs/*', 'effect': 'allow'})
        reviewer[:] = [rule for rule in reviewer
                       if (rule['action'], rule['resource'], rule['effect'])
                       != ('shell', '*', 'deny')]
        self.write_config(config)
        errors = self.validate()
        self.assertTrue(any('must be deny, not allow' in error for error in errors))
        self.assertTrue(any('reviewer missing permission rule shell * deny' in error
                            for error in errors))

    def test_requires_the_protocol_instruction(self):
        config = self.config()
        config['instructions'] = ['AGENTS.md']
        self.write_config(config)
        self.assertIn(f'{CHECK.OPENCODE}: instructions must load {CHECK.PROTOCOL}', self.validate())

    def test_requires_build_default_and_disabled_host_mcp_servers(self):
        config = self.config()
        config['default_agent'] = 'plan'
        del config['mcp']['servers']['browse']
        config['mcp']['servers']['local_v2'] = {
            'type': 'local', 'command': ['python'], 'enabled': False,
        }
        self.write_config(config)
        errors = self.validate()
        self.assertIn('opencode.json: default_agent must be build', errors)
        self.assertIn('opencode.json: missing disabled MCP server browse', errors)
        self.assertTrue(any('local_v2 must use disabled: true' in error for error in errors))
        self.assertTrue(any('local_v2 must use disabled, not enabled' in error for error in errors))

    def test_requires_project_local_skill_hiding_for_agents(self):
        config = self.config()
        config['permissions'][:] = [rule for rule in config['permissions']
                                    if rule != {'action': 'skill', 'resource': 'local-*', 'effect': 'deny'}]
        reviewer = config['agents'][CHECK.OPENCODE_REVIEWER]['permissions']
        reviewer[:] = [rule for rule in reviewer
                       if rule != {'action': 'skill', 'resource': 'local-*', 'effect': 'deny'}]
        self.write_config(config)
        errors = self.validate()
        self.assertTrue(any('missing permission rule skill local-* deny' in error for error in errors))
        self.assertIn('opencode.json: reviewer missing permission rule skill local-* deny', errors)

    def test_requires_release_credential_and_external_directory_rules(self):
        for required in (
            ('shell', 'gh release create*', 'deny'),
            ('read', '*.jks', 'ask'),
            ('read', '*key.properties', 'ask'),
            ('read', '*client_secret*.json', 'ask'),
            ('external_directory', '*', 'ask'),
        ):
            with self.subTest(rule=required):
                config = self.config()
                config['permissions'] = [
                    rule for rule in config['permissions']
                    if (rule['action'], rule['resource'], rule['effect']) != required
                ]
                self.write_config(config)
                self.assertTrue(any('missing permission rule' in error and required[1] in error
                                    for error in self.validate()))

    def test_reviewer_read_allow_cannot_override_credential_denials(self):
        config = self.config()
        reviewer = config['agents'][CHECK.OPENCODE_REVIEWER]['permissions']
        reviewer.append({'action': 'read', 'resource': '*', 'effect': 'allow'})
        self.write_config(config)
        self.assertTrue(any('reviewer read allow must precede specific denials' in error
                            for error in self.validate()))

    def test_reviewer_requires_credential_denials_and_read_only_tools(self):
        config = self.config()
        reviewer = config['agents'][CHECK.OPENCODE_REVIEWER]['permissions']
        self.assertEqual([], self.validate())
        reviewer[:] = [rule for rule in reviewer
                       if (rule['action'], rule['resource']) not in (
                           ('read', '~/.codex/auth.json'), ('skill', '*'))]
        self.write_config(config)
        errors = self.validate()
        self.assertIn('opencode.json: reviewer missing permission rule read ~/.codex/auth.json deny',
                      errors)
        self.assertIn('opencode.json: reviewer missing permission rule skill * allow', errors)

    def test_requires_service_denial_to_follow_the_global_config_ask(self):
        config = self.config()
        rules = config['permissions']
        ask = next(index for index, rule in enumerate(rules)
                     if (rule['action'], rule['resource'], rule['effect'])
                     == ('read', '~/.config/opencode/*', 'ask'))
        deny = next(index for index, rule in enumerate(rules)
                    if (rule['action'], rule['resource'], rule['effect'])
                    == ('read', '~/.config/opencode/service.json', 'deny'))
        rules[ask], rules[deny] = rules[deny], rules[ask]
        self.write_config(config)
        self.assertTrue(any('service.json must follow' in error
                            for error in self.validate()))

    def test_requires_specific_denials_to_follow_broad_asks(self):
        config = self.config()
        rules = config['permissions']
        ask = next(index for index, rule in enumerate(rules)
                   if (rule['action'], rule['resource'], rule['effect'])
                   == ('shell', 'git push *', 'ask'))
        deny = next(index for index, rule in enumerate(rules)
                    if (rule['action'], rule['resource'], rule['effect'])
                    == ('shell', 'git push --force*', 'deny'))
        rules[ask], rules[deny] = rules[deny], rules[ask]
        self.write_config(config)
        self.assertTrue(any('must follow git push *' in error for error in self.validate()))

    def test_rejects_legacy_fields_and_late_wildcard_allows(self):
        config = self.config()
        config['permission'] = {}
        config['permissions'].append({'action': '*', 'resource': '*', 'effect': 'allow'})
        self.write_config(config)
        errors = self.validate()
        self.assertTrue(any('legacy V1 field' in error for error in errors))
        self.assertTrue(any('broad allow rule must not follow safety rules' in error
                            for error in errors))

    def test_rejects_duplicate_agent_specific_skills_and_loaders(self):
        self.write('.opencode/skills/ultimate-ui-ux/SKILL.md',
                   '---\nname: ultimate-ui-ux\ndescription: Duplicate\n---\n')
        self.write('.opencode/opencode.json', '{}')
        self.write('opencode.jsonc', '{}')
        errors = self.validate()
        self.assertTrue(any('duplicate skill' in error for error in errors))
        self.assertTrue(any('conflicting .opencode/opencode.json' in error for error in errors))
        self.assertTrue(any('conflicting opencode.jsonc' in error for error in errors))


class WorktreeReportTests(unittest.TestCase):
    REPORT = """## Worktree closure

- Final branch: codex/fixture
- Final commit: 0123abc
- Remaining uncommitted changes: none
- Unpushed commits: one relative to origin/main
- Worktree disposition: RETAINED
- Reason: pending native verification
- Storage recovered: N/A
"""

    def test_accepts_multiple_checkout_reports(self):
        removed = self.REPORT.replace('RETAINED', 'REMOVED').replace(
            'pending native verification', 'none')
        self.assertEqual(CHECK.validate_worktree_report(self.REPORT + removed), [])
        self.assertEqual(CHECK.validate_worktree_report(
            self.REPORT.replace('RETAINED', 'BLOCKED')), [])

    def test_rejects_missing_block_or_incomplete_checkout(self):
        self.assertIn('missing ## Worktree closure', CHECK.validate_worktree_report('Summary'))
        example = f'~~~markdown\n{self.REPORT}~~~\n'
        self.assertIn('missing ## Worktree closure', CHECK.validate_worktree_report(example))
        missing = self.REPORT.replace('- Unpushed commits: one relative to origin/main\n', '')
        self.assertIn('Worktree closure 2: missing Unpushed commits',
                      CHECK.validate_worktree_report(self.REPORT + missing))

    def test_rejects_invalid_disposition_sha_or_reason(self):
        invalid = self.REPORT.replace('0123abc', 'latest').replace('RETAINED', 'ACTIVE')
        self.assertEqual(len(CHECK.validate_worktree_report(invalid)), 2)
        no_reason = self.REPORT.replace('pending native verification', 'none')
        self.assertIn('Worktree closure 1: RETAINED requires a reason',
                      CHECK.validate_worktree_report(no_reason))

    def test_rejects_duplicate_field(self):
        report = self.REPORT + '- Worktree disposition: REMOVED\n'
        self.assertIn('Worktree closure 1: duplicate Worktree disposition',
                      CHECK.validate_worktree_report(report))


class OpenCodeRuleTests(unittest.TestCase):
    def test_last_matching_rule_wins_with_whole_value_wildcards(self):
        agent = {'permissions': [
            {'action': '*', 'resource': '*', 'effect': 'allow'},
            {'action': 'shell', 'resource': 'git push *', 'effect': 'ask'},
            {'action': 'shell', 'resource': 'git push *--force*', 'effect': 'deny'},
        ]}
        self.assertEqual(OPENCODE.evaluate(agent, 'shell', 'git push origin main'), 'ask')
        self.assertEqual(OPENCODE.evaluate(agent, 'shell', 'git push --force origin main'),
                         'deny')
        self.assertEqual(OPENCODE.evaluate(agent, 'read', 'docs/TESTING.md'), 'allow')
        self.assertEqual(OPENCODE.evaluate(agent, 'read', '.env'), 'allow')

    def test_trailing_space_wildcard_matches_the_bare_shell_command(self):
        agent = {'permissions': [
            {'action': 'shell', 'resource': '*', 'effect': 'allow'},
            {'action': 'shell', 'resource': 'git push *', 'effect': 'ask'},
        ]}
        self.assertEqual(OPENCODE.evaluate(agent, 'shell', 'git push'), 'ask')
        self.assertEqual(OPENCODE.evaluate(agent, 'shell', 'git push origin main'), 'ask')
        self.assertEqual(OPENCODE.evaluate(agent, 'shell', 'git status'), 'allow')
        self.assertEqual(OPENCODE.evaluate(agent, 'shell', 'git push --force origin main'), 'ask')

    def test_wildcards_match_paths_and_home_expansion(self):
        agent = {'permissions': [
            {'action': '*', 'resource': '*', 'effect': 'allow'},
            {'action': 'read', 'resource': '*.env', 'effect': 'ask'},
            {'action': 'read', 'resource': '~/private/*', 'effect': 'deny'},
        ]}
        self.assertEqual(OPENCODE.evaluate(agent, 'read', 'nested/.env'), 'ask')
        self.assertEqual(OPENCODE.evaluate(
            agent, 'read', str(Path.home() / 'private' / 'notes.txt')), 'deny')
        self.assertEqual(OPENCODE.evaluate(agent, 'read', 'docs/notes.md'), 'allow')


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
        self.write('tools/dev/test_repository_context.py', 'import unittest\n'
                   'class Fixture(unittest.TestCase):\n'
                   '    def test_capability(self): self.assertTrue(True)\n')

    def run_governance(self):
        result = subprocess.run(
            [SHELL, '-NoProfile', '-NonInteractive', '-File',
             str(self.root / 'tools/dev/verify.ps1'), '-Mode', 'Governance'],
            cwd=self.root, capture_output=True, text=True, timeout=30,
        )
        receipts = list(self.root.glob('.buildlog/verify/*/result.json'))
        self.assertEqual(len(receipts), 1, result.stdout + result.stderr)
        return result, json.loads(receipts[0].read_text(encoding='utf-8-sig'))

    def run_governance_json(self):
        result = subprocess.run(
            [SHELL, '-NoProfile', '-NonInteractive', '-File',
             str(self.root / 'tools/dev/verify.ps1'), '-Mode', 'Governance', '-Json'],
            cwd=self.root, capture_output=True, text=True, timeout=30,
        )
        receipts = list(self.root.glob('.buildlog/verify/*/result.json'))
        self.assertEqual(len(receipts), 1, result.stdout + result.stderr)
        return result, json.loads(result.stdout), json.loads(receipts[0].read_text(encoding='utf-8-sig'))

    def test_complete_governance_receipt_records_all_commands(self):
        result, receipt = self.run_governance()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(receipt['schemaVersion'], 1)
        self.assertEqual(receipt['status'], 'passed')
        self.assertEqual(receipt['mode'], 'Governance')
        self.assertEqual(receipt['plannedStepCount'], len(receipt['steps']))
        self.assertEqual([step['tool'] for step in receipt['steps']], ['python', 'python', 'python', 'git'])
        self.assertTrue(all(step['exitCode'] == 0 for step in receipt['steps']))
        self.assertEqual(receipt['source'], self.git('rev-parse', 'HEAD').stdout.decode().strip())
        self.assertTrue(receipt['dirty'])
        self.assertTrue(receipt['finishedAt'])

    def test_compact_json_success_summary_preserves_receipt_and_logs(self):
        result, summary, receipt = self.run_governance_json()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(summary['schemaVersion'], 1)
        self.assertEqual(summary['status'], 'PASS')
        self.assertEqual(summary['mode'], 'Governance')
        self.assertEqual(len(summary['scope']['plannedSteps']), 4)
        self.assertEqual(summary['evidenceReuse'], {'decision': 'not_eligible', 'reused': []})
        self.assertIsNone(summary['failure'])
        self.assertFalse(Path(summary['receipt']).is_absolute())
        self.assertTrue((self.root / summary['receipt']).is_file())
        self.assertEqual(len(receipt['steps']), 4)
        self.assertTrue(all(step['status'] == 'PASS' and step['exitCode'] == 0
                            and Path(step['log']).is_file() for step in receipt['steps']))
        self.assertEqual(receipt['status'], 'passed')

    def test_compact_json_failure_summary_keeps_exit_code_diagnostics_and_retry(self):
        self.write('tools/dev/features.json', 'not JSON')
        result, summary, receipt = self.run_governance_json()
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(summary['status'], 'FAIL')
        self.assertEqual(summary['mode'], 'Governance')
        failure = summary['failure']
        self.assertEqual(failure['kind'], 'CHECK_FAILURE')
        self.assertTrue(failure['action'])
        self.assertIn('verify governance', failure['retryCommand'])
        self.assertNotEqual(failure['exitCode'], 0)
        self.assertFalse(Path(failure['log']).is_absolute())
        self.assertIn('tools/dev/features.json', read_log(self.root / failure['log']))
        self.assertTrue((self.root / summary['receipt']).is_file())
        self.assertEqual(len(receipt['steps']), 1)
        self.assertNotEqual(receipt['steps'][0]['exitCode'], 0)
        self.assertEqual(receipt['status'], 'failed')
        self.assertNotIn('-Resume', failure['retryCommand'])

    def test_broken_catalog_fails_and_cannot_claim_the_later_checks_ran(self):
        self.write('tools/dev/features.json', 'not JSON')
        result, receipt = self.run_governance()
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(receipt['status'], 'failed')
        self.assertIn('verify governance', receipt['retryCommand'])
        self.assertEqual(receipt['recovery']['Kind'], 'CHECK_FAILURE')
        self.assertNotIn('-Resume', result.stderr)
        self.assertTrue(receipt['finishedAt'])
        self.assertEqual(receipt['plannedStepCount'], 4)
        self.assertEqual(len(receipt['steps']), 1)
        self.assertNotEqual(receipt['steps'][0]['exitCode'], 0)
        self.assertIn('tools/dev/features.json', read_log(receipt['steps'][0]['log']))


if __name__ == '__main__':
    unittest.main()
