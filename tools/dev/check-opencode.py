"""Verify live OpenCode discovery for the Todorbit loader, skills and agents.

The check is intentionally read-only. It uses the running OpenCode service when
the CLI is available and exits 0 with an explicit skip when it is not, so CI
does not depend on a developer desktop installation.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
PROTOCOL = 'docs/TODORBIT_ENGINEERING_PROTOCOL.md'
SKILLS = ('todorbit-engineering-quality', 'todorbit-regression', 'ultimate-ui-ux',
          'todorbit-app-automation')
DISABLED_MCP = ('browse', 'local_v2')
REVIEWER = 'reviewer'
AGENT_CASES = {
    'build': (
        ('read', 'docs/TESTING.md', 'allow'),
        ('read', '.env', 'ask'),
        ('read', '.env.example', 'allow'),
        ('read', 'android/release.jks', 'ask'),
        ('read', 'android/key.properties', 'ask'),
        ('read', 'secrets/client_secret.json', 'ask'),
        ('edit', 'lib/main.dart', 'allow'),
        ('edit', 'android/key.properties', 'deny'),
        ('edit', 'secrets/client_secret.json', 'deny'),
        ('shell', 'git status', 'allow'),
        ('shell', 'git push origin main', 'ask'),
        ('shell', 'git push --force origin main', 'deny'),
        ('shell', 'gh release create v1', 'deny'),
        ('shell', 'rm -rf .buildlog/foo', 'ask'),
        ('read', '~/AppData/Roaming/TodoPilot/todorbit.db', 'ask'),
        ('edit', '~/AppData/Roaming/TodoPilot/todorbit.db', 'deny'),
        ('read', '~/.config/opencode/opencode.json', 'ask'),
        ('read', '~/.config/opencode/service.json', 'deny'),
        ('read', '~/.codex/auth.json', 'deny'),
        ('read', '~/.gemini/oauth_creds.json', 'deny'),
        ('external_directory', '~/Documents/*', 'ask'),
        ('external_directory', '~/AppData/Local/Temp/*', 'allow'),
        ('external_directory', '~/.codex/worktrees/*', 'allow'),
        ('shell', 'git push', 'ask'),
        ('skill', 'local-todorbit', 'deny'),
    ),
    'plan': (
        ('edit', 'lib/main.dart', 'deny'),
        ('shell', 'git status', 'allow'),
        ('shell', 'git push --force origin main', 'deny'),
        ('skill', 'local-todorbit', 'deny'),
    ),
    REVIEWER: (
        ('read', 'docs/TESTING.md', 'allow'),
        ('glob', 'lib/*.dart', 'allow'),
        ('read', '.env', 'deny'),
        ('read', 'android/release.jks', 'deny'),
        ('read', 'android/key.properties', 'deny'),
        ('read', 'secrets/client_secret.json', 'deny'),
        ('read', '~/.config/opencode/opencode.json', 'deny'),
        ('read', '~/.config/opencode/service.json', 'deny'),
        ('read', '~/.codex/auth.json', 'deny'),
        ('read', '~/.gemini/oauth_creds.json', 'deny'),
        ('edit', 'lib/main.dart', 'deny'),
        ('shell', 'git status', 'deny'),
        ('shell', 'git push --force origin main', 'deny'),
        ('grep', '*', 'deny'),
        ('external_directory', '~/Documents/*', 'deny'),
        ('external_directory', '~/.codex/worktrees/*', 'deny'),
        ('webfetch', 'https://opencode.ai/docs/', 'deny'),
        ('subagent', 'general', 'deny'),
        ('skill', 'ultimate-ui-ux', 'allow'),
        ('skill', 'local-todorbit', 'deny'),
    ),
}


def normalize_resource(resource):
    """Match OpenCode's expanded home paths and Windows separators."""
    value = os.path.expanduser(resource) if resource.startswith('~') else resource
    return value.replace('\\', '/').lower()


def compile_pattern(pattern):
    return ''.join('.*' if char == '*' else '.' if char == '?' else re.escape(char)
                   for char in normalize_resource(pattern))


def matches(pattern, value):
    """Apply OpenCode's documented whole-value wildcard matching.

    Shell patterns ending in `` *`` also match the bare command, so
    ``git push *`` covers ``git push`` as well as ``git push origin main``.
    """
    pattern = normalize_resource(pattern)
    value = normalize_resource(value)
    if re.fullmatch(compile_pattern(pattern), value):
        return True
    return pattern.endswith(' *') and re.fullmatch(compile_pattern(pattern[:-2]), value) is not None


def evaluate(agent, action, resource):
    for rule in reversed(agent.get('permissions', [])):
        if (matches(rule.get('action', ''), action)
                and matches(rule.get('resource', ''), resource)):
            return rule.get('effect')
    return 'ask'


def find_cli():
    candidates = [os.environ.get('OPENCODE_CLI'), shutil.which('opencode'),
                  shutil.which('opencode-cli')]
    appdata = os.environ.get('APPDATA')
    if appdata:
        candidates.extend(str(path) for path in sorted(
            Path(appdata, 'ai.opencode.desktop', 'cli').glob('*/opencode-cli.exe'),
            reverse=True))
    return next((Path(value) for value in candidates if value and Path(value).is_file()), None)


def run(cli, *arguments):
    result = subprocess.run([str(cli), *arguments], cwd=ROOT, capture_output=True,
                            text=True, encoding='utf-8', errors='replace', timeout=90)
    if result.returncode:
        raise RuntimeError(f"{' '.join(arguments)} exited {result.returncode}: "
                           f'{result.stderr.strip() or result.stdout.strip()}')
    return json.loads(result.stdout)


def main(require_cli=False):
    cli = find_cli()
    if cli is None:
        if require_cli:
            print('OpenCode CLI not found; set OPENCODE_CLI to the opencode executable.')
            return 1
        print('OpenCode CLI not found; live discovery skipped. Static loader checks still apply.')
        return 0
    errors = []
    try:
        documents = run(cli, 'debug', 'config')
        sources = {Path(entry['path']).resolve() for entry in documents
                   if entry.get('type') == 'document' and entry.get('path')}
        project = next((entry for entry in documents
                        if Path(entry.get('path', '')).resolve() == (ROOT / 'opencode.json').resolve()),
                       None)
        project_info = (project or {}).get('info') or {}
        if (ROOT / 'opencode.json').resolve() not in sources or project is None:
            errors.append('project opencode.json is not an active configuration document')
        elif PROTOCOL not in (project_info.get('instructions') or []):
            errors.append(f'project opencode.json does not load {PROTOCOL}')
        if project_info.get('default_agent') != 'build':
            errors.append(f"default agent is {project_info.get('default_agent')!r}, not 'build'")
        try:
            config = json.loads((ROOT / 'opencode.json').read_text(encoding='utf-8'))
        except (OSError, ValueError) as error:
            errors.append(f'opencode.json cannot be read live: {error}')
            config = {'permissions': []}
        live_mcp = project_info.get('mcp') or {}
        live_servers = live_mcp.get('servers') if isinstance(live_mcp, dict) else None
        for name in DISABLED_MCP:
            server = (live_servers or {}).get(name) if isinstance(live_servers, dict) else None
            if not isinstance(server, dict) or server.get('disabled') is not True:
                errors.append(f'project MCP server {name} is not configured disabled in live config')
        mcp_result = run(cli, 'api', 'mcp.list', '--param', f'location[directory]={ROOT}')
        mcp_status = {entry.get('name'): (entry.get('status') or {}).get('status')
                      for entry in mcp_result.get('data', [])}
        for name in DISABLED_MCP:
            if mcp_status.get(name) != 'disabled':
                errors.append(f'project MCP server {name} live status is '
                              f'{mcp_status.get(name)!r}, not disabled')
        agents = run(cli, 'debug', 'agents')
        by_id = {agent.get('id'): agent for agent in agents}
        build = by_id.get('build')
        if build is None:
            errors.append('built-in build agent is not registered')
        else:
            rules = {(rule.get('action'), normalize_resource(rule.get('resource', '')),
                      rule.get('effect')) for rule in build.get('permissions', [])}
            errors.extend(
                f'build agent missing permission {rule.get("action")} '
                f'{rule.get("resource")} {rule.get("effect")}'
                for rule in config.get('permissions', [])
                if (rule.get('action'), normalize_resource(rule.get('resource', '')),
                    rule.get('effect')) not in rules)
        if 'plan' not in by_id:
            errors.append('built-in plan agent is not registered')
        reviewer = by_id.get(REVIEWER)
        if reviewer is None:
            errors.append(f'read-only {REVIEWER} subagent is not registered')
        elif reviewer.get('mode') != 'subagent':
            errors.append(f'{REVIEWER} agent mode is {reviewer.get("mode")!r}, not subagent')
        for agent_id, cases in AGENT_CASES.items():
            agent = by_id.get(agent_id)
            if agent is None:
                continue
            for action, resource, expected in cases:
                actual = evaluate(agent, action, resource)
                if actual != expected:
                    errors.append(f'{agent_id} permission {action} {resource}: '
                                  f'expected {expected}, got {actual}')
        skills = run(cli, 'api', 'skill.list', '--param',
                     f'location[directory]={ROOT}')
        registered = {skill.get('id'): skill for skill in skills.get('data', [])}
        for name in SKILLS:
            skill = registered.get(name)
            expected = (ROOT / '.agents/skills' / name / 'SKILL.md').resolve()
            if skill is None:
                errors.append(f'canonical skill {name} is not registered')
                continue
            if Path(skill.get('path', '')).resolve() != expected:
                errors.append(f'canonical skill {name} resolves to {skill.get("path")}, not {expected}')
            if not skill.get('content'):
                errors.append(f'canonical skill {name} has no loadable body')
            if skill.get('autoinvoke') is False:
                errors.append(f'canonical skill {name} is hidden from model discovery')
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        errors.append(str(error))
    if errors:
        for error in errors:
            print(error)
        print(f'OpenCode live discovery: {len(errors)} errors')
        return 1
    print(f"OpenCode live discovery: {len(SKILLS)} canonical skills, build default/plan agents, "
          f"{len(config.get('permissions', []))} project permission rules, disabled host MCP "
          f"servers, the read-only {REVIEWER} subagent and "
          f"{sum(len(cases) for cases in AGENT_CASES.values())} permission cases are active.")
    return 0


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--require-cli', action='store_true',
                        help='fail instead of skipping when no OpenCode CLI is installed')
    raise SystemExit(main(parser.parse_args().require_cli))
