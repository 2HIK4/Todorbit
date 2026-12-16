"""Validate repository instruction routes, developer links and the feature catalog."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import unquote

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check_public_catalogue import validate_catalogue

ROOT = Path(__file__).resolve().parents[2]
PROTOCOL = 'docs/TODORBIT_ENGINEERING_PROTOCOL.md'
LIFECYCLE_HEADING = '## Worktree lifecycle'
CLOSURE_FIELDS = ('Final branch', 'Final commit', 'Remaining uncommitted changes',
                  'Unpushed commits', 'Worktree disposition', 'Reason',
                  'Storage recovered')
SKILLS = '.agents/skills'
SKILL_NAMES = ('todorbit-engineering-quality', 'todorbit-regression', 'ultimate-ui-ux', 'todorbit-app-automation')
OPENCODE_GUIDE = 'docs/OPENCODE_INTEGRATION.md'
ROOT_ROUTES = {
    PROTOCOL, 'docs/ARCHITECTURE_MAP.md', 'docs/CODEX_WORKFLOW.md',
    OPENCODE_GUIDE,
    *(f'{SKILLS}/{name}/SKILL.md' for name in SKILL_NAMES),
}
ADAPTERS = ('CLAUDE.md', 'GEMINI.md')
OPENCODE = 'opencode.json'
OPENCODE_SCHEMA = 'https://opencode.ai/config.json'
OPENCODE_DEFAULT_AGENT = 'build'
OPENCODE_DISABLED_MCP = ('browse', 'local_v2')
OPENCODE_SKILL_DENY = ('skill', 'local-*', 'deny')
OPENCODE_REVIEWER = 'reviewer'
OPENCODE_REVIEWER_ALLOWS = (
    ('read', '*', 'allow'),
    ('glob', '*', 'allow'),
    ('skill', '*', 'allow'),
)
OPENCODE_REVIEWER_DENIES = (
    ('*', '*', 'deny'),
    ('edit', '*', 'deny'),
    ('shell', '*', 'deny'),
    ('external_directory', '*', 'deny'),
    ('grep', '*', 'deny'),
    ('webfetch', '*', 'deny'),
    ('websearch', '*', 'deny'),
    ('subagent', '*', 'deny'),
    ('execute', '*', 'deny'),
    ('read', '*.env', 'deny'),
    ('read', '*.env.*', 'deny'),
    ('read', '*.jks', 'deny'),
    ('read', '*.keystore', 'deny'),
    ('read', '*.p12', 'deny'),
    ('read', '*.pfx', 'deny'),
    ('read', '*.pem', 'deny'),
    ('read', '*.key', 'deny'),
    ('read', '*key.properties', 'deny'),
    ('read', '*client_secret*.json', 'deny'),
    ('read', '~/.config/opencode/*', 'deny'),
    ('read', '~/.config/opencode/service.json', 'deny'),
    ('read', '~/.codex/auth.json', 'deny'),
    ('read', '~/.gemini/oauth_creds.json', 'deny'),
    OPENCODE_SKILL_DENY,
)
OPENCODE_REQUIRED_RULES = (
    ('external_directory', '*', 'ask'),
    ('external_directory', '~/AppData/Local/Temp/*', 'allow'),
    ('external_directory', '~/.codex/worktrees/*', 'allow'),
    ('read', '*.env', 'ask'),
    ('read', '*.env.*', 'ask'),
    ('read', '*.env.example', 'allow'),
    ('edit', '*.env', 'deny'),
    ('edit', '*.env.*', 'deny'),
    ('edit', '*.env.example', 'allow'),
    ('read', '*.jks', 'ask'),
    ('read', '*.keystore', 'ask'),
    ('read', '*key.properties', 'ask'),
    ('read', '*client_secret*.json', 'ask'),
    ('edit', '*.jks', 'deny'),
    ('edit', '*.keystore', 'deny'),
    ('edit', '*key.properties', 'deny'),
    ('edit', '*client_secret*.json', 'deny'),
    ('read', '~/AppData/Roaming/TodoPilot/*', 'ask'),
    ('edit', '~/AppData/Roaming/TodoPilot/*', 'deny'),
    ('read', '~/.config/opencode/*', 'ask'),
    ('read', '~/.config/opencode/service.json', 'deny'),
    ('read', '~/.codex/auth.json', 'deny'),
    ('read', '~/.gemini/oauth_creds.json', 'deny'),
    ('read', '~/AppData/Roaming/Life Manager/*', 'ask'),
    ('edit', '~/AppData/Roaming/Life Manager/*', 'deny'),
    ('shell', 'git push *', 'ask'),
    ('shell', 'git push --force*', 'deny'),
    ('shell', 'git push *--force*', 'deny'),
    ('shell', 'git push -f*', 'deny'),
    ('shell', 'git push * -f*', 'deny'),
    ('shell', 'git push +*', 'deny'),
    ('shell', 'git push * +*', 'deny'),
    ('shell', 'gh release create*', 'deny'),
    ('shell', 'gh release upload*', 'deny'),
    ('shell', 'gh release edit*', 'deny'),
    ('shell', 'gh release delete*', 'deny'),
    ('shell', 'dart pub publish*', 'deny'),
    ('shell', 'flutter pub publish*', 'deny'),
    OPENCODE_SKILL_DENY,
)
DEFAULTS = (
    'AGENTS.md', PROTOCOL, 'CONTRIBUTING.md', 'docs/ARCHITECTURE_MAP.md',
    'docs/ARCHITECTURE.md', 'docs/CODEX_WORKFLOW.md', 'docs/DEVELOPMENT.md',
    OPENCODE_GUIDE, 'docs/DEVELOPMENT_EFFICIENCY_BENCHMARK.md',
    '.github/PULL_REQUEST_TEMPLATE.md', 'docs/TESTING.md',
    'README.md', 'SECURITY.md', 'docs/INSTALLATION.md', 'docs/FEATURES.md',
    'docs/OPEN_SOURCE_EVIDENCE.md', 'docs/OPEN_SOURCE_READINESS.md',
    'docs/PLATFORM_SUPPORT.md', 'docs/CONTRIBUTOR_TASKS.md',
    'docs/REUSABLE_COMPONENTS.md', 'docs/ROADMAP.md', 'website/README.md',
    'docs/DEFERRED_VERIFICATION.md', 'docs/ANDROID.md', 'docs/ANDROID_SETUP.md',
    'docs/ANDROID_GOOGLE_DRIVE.md', 'docs/ANDROID_RELEASE.md', 'docs/ANDROID_UPDATES.md',
)
LINK = re.compile(r'(?<!\\)(?P<image>!)?\[(?:\\.|[^\[\]\\\n])*\]\(\s*'
                  r'(?P<target><[^>\n]+>|[^()\s]+)(?:[ \t]+[^)\n]+)?\s*\)')
NON_LINK_TEXT = re.compile(
    r'^ {0,3}(?P<fence>(?P<mark>[`~])(?P=mark){2,})[^\n]*\n'
    r'(?:.*?^ {0,3}(?P=fence)(?P=mark)*[ \t]*(?=\n|\Z)|.*\Z)'
    r'|<!--.*?(?:-->|\Z)'
    r'|(?<![`\\])(?P<ticks>`+)(?!`)(?:(?!\n[ \t]*\n).)*?(?<!`)(?P=ticks)(?!`)',
    re.M | re.S,
)


def local_links(content):
    """Read inline Markdown targets and whether they are navigable links."""
    for match in LINK.finditer(NON_LINK_TEXT.sub(' ', content)):
        target = unquote(match['target'].strip('<>').split('#', 1)[0])
        if target and not re.match(r'[a-zA-Z][a-zA-Z0-9+.-]*:|//', target):
            yield target, not match['image']


def repo_path(root, parent, value):
    path = Path(value)
    if path.anchor:
        return None
    path = (parent / path).resolve()
    return path if path.is_relative_to(root) else None


def unique_fields(pairs):
    result = {}
    folded = set()
    for key, value in pairs:
        if key.casefold() in folded:
            raise ValueError(f'duplicate key {key!r}')
        folded.add(key.casefold())
        result[key] = value
    return result


def validate_catalog(root):
    filename = 'tools/dev/features.json'
    try:
        catalog = json.loads((root / filename).read_text(encoding='utf-8-sig'),
                             object_pairs_hook=unique_fields)
    except (OSError, ValueError) as error:
        return [f'{filename}: {error}']
    if not isinstance(catalog, dict) or not catalog:
        return [f'{filename}: expected a nonempty map of feature groups']
    errors = []
    for feature, group in catalog.items():
        if not isinstance(group, dict):
            errors.append(f'{filename}: {feature}: expected a feature group')
            continue
        for field in ('paths', 'tests'):
            values = group.get(field)
            if not isinstance(values, list) or not values:
                errors.append(f'{filename}: {feature}.{field}: expected a nonempty list')
                continue
            for value in values:
                path = repo_path(root, root, value) if isinstance(value, str) and value else None
                if path is None or path == root or not path.exists():
                    errors.append(f'{filename}: {feature}.{field}: invalid or missing {value!r}')
                elif field == 'tests':
                    if (path.is_relative_to(root / 'tools') and path.is_file()
                        and path.match('test_*.py')):
                        continue
                    test_root = root / 'test'
                    if (path == test_root or not path.is_relative_to(test_root)
                        or path.is_file() and not path.name.endswith('_test.dart')
                        or path.is_dir() and not any(test.is_file() for test in path.rglob('*_test.dart'))):
                        errors.append(f'{filename}: {feature}.{field}: expected a focused Flutter test path, got {value!r}')
    return errors


def discover_routes(root):
    # Respect Git's ignore rules and include new routes being developed locally.
    output = subprocess.check_output([
        'git', 'ls-files', '-z', '--cached', '--others', '--exclude-standard', '--',
        ':(top,glob)**/AGENTS.md', ':(top,glob)**/AGENTS.override.md',
        f':(top,glob){SKILLS}/*/SKILL.md',
    ], cwd=root)
    return {name for name in output.decode('utf-8').split('\0')
            if name and (root / name).exists()}


def validate_protocol(root):
    """Keep the task contract and status vocabulary in the loaded protocol."""
    try:
        content = (root / PROTOCOL).read_text(encoding='utf-8-sig')
    except OSError as error:
        return [f'{PROTOCOL}: {error}']
    errors = []
    if '## Agent task contract' not in content.splitlines():
        errors.append(f'{PROTOCOL}: missing ## Agent task contract')
    if LIFECYCLE_HEADING not in content.splitlines():
        errors.append(f'{PROTOCOL}: missing {LIFECYCLE_HEADING}')
    if '## Definition of Done' not in content.splitlines():
        errors.append(f'{PROTOCOL}: missing ## Definition of Done')
    errors.extend(f'{PROTOCOL}: missing task status {term}'
                  for term in ('PASS', 'FAIL', 'BLOCKED', 'NOT RUN')
                  if f'**{term}**' not in content)
    return errors


def validate_opencode(root):
    """Validate the shared project loader, skill discovery and safety rules."""
    filename = OPENCODE
    try:
        config = json.loads((root / filename).read_text(encoding='utf-8-sig'),
                            object_pairs_hook=unique_fields)
    except (OSError, ValueError) as error:
        return [f'{filename}: {error}']
    if not isinstance(config, dict):
        return [f'{filename}: expected a configuration object']
    errors = []
    if config.get('$schema') != OPENCODE_SCHEMA:
        errors.append(f'{filename}: expected $schema {OPENCODE_SCHEMA}')
    if config.get('default_agent') != OPENCODE_DEFAULT_AGENT:
        errors.append(f'{filename}: default_agent must be {OPENCODE_DEFAULT_AGENT}')
    for legacy in ('permission', 'bash', 'task'):
        if legacy in config:
            errors.append(f'{filename}: {legacy}: legacy V1 field; use permissions, shell and subagent')
    instructions = config.get('instructions')
    if not isinstance(instructions, list) or PROTOCOL not in instructions:
        errors.append(f'{filename}: instructions must load {PROTOCOL}')
    else:
        for entry in instructions:
            if not isinstance(entry, str) or '://' in entry or any(char in entry for char in '*?['):
                continue
            path = repo_path(root, root, entry)
            if path is None or not path.is_file():
                errors.append(f'{filename}: instruction file missing or invalid {entry!r}')
    permissions = config.get('permissions')
    if not isinstance(permissions, list):
        return errors + [f'{filename}: permissions must be a list of rules']
    rules = []
    for index, rule in enumerate(permissions):
        if not isinstance(rule, dict) or set(rule) != {'action', 'resource', 'effect'}:
            errors.append(f'{filename}: permissions[{index}] expected action, resource and effect')
            continue
        if not all(isinstance(rule[field], str) and rule[field] for field in rule):
            errors.append(f'{filename}: permissions[{index}] fields must be nonempty strings')
            continue
        rules.append((rule['action'], rule['resource'], rule['effect']))
    missing = [rule for rule in OPENCODE_REQUIRED_RULES if rule not in rules]
    errors.extend(f'{filename}: missing permission rule {action} {resource} {effect}'
                  for action, resource, effect in missing)
    if not missing:
        positions = {}
        for index, rule in enumerate(rules):
            positions[rule] = index
        for broad, specific in (
            (('shell', 'git push *', 'ask'), ('shell', 'git push --force*', 'deny')),
            (('read', '*.env.*', 'ask'), ('read', '*.env.example', 'allow')),
            (('edit', '*.env.*', 'deny'), ('edit', '*.env.example', 'allow')),
            (('read', '~/.config/opencode/*', 'ask'),
             ('read', '~/.config/opencode/service.json', 'deny')),
            (('external_directory', '*', 'ask'),
             ('external_directory', '~/AppData/Local/Temp/*', 'allow')),
            (('external_directory', '*', 'ask'),
             ('external_directory', '~/.codex/worktrees/*', 'allow')),
        ):
            if positions[specific] < positions[broad]:
                errors.append(f'{filename}: {specific[1]} must follow {broad[1]} so the last match wins')
        sensitive = [index for index, rule in enumerate(rules)
                     if rule[2] in ('ask', 'deny')]
        if sensitive and any(rule[0] == '*' and rule[1] == '*' and rule[2] == 'allow'
                             for rule in rules[max(sensitive) + 1:]):
            errors.append(f'{filename}: broad allow rule must not follow safety rules')
    mcp_servers = ((config.get('mcp') or {}).get('servers')
                   if isinstance(config.get('mcp'), dict) else None)
    if not isinstance(mcp_servers, dict):
        errors.append(f'{filename}: mcp.servers must explicitly disable {", ".join(OPENCODE_DISABLED_MCP)}')
    else:
        for name in OPENCODE_DISABLED_MCP:
            server = mcp_servers.get(name)
            if not isinstance(server, dict):
                errors.append(f'{filename}: missing disabled MCP server {name}')
                continue
            if server.get('disabled') is not True:
                errors.append(f'{filename}: MCP server {name} must use disabled: true')
            if 'enabled' in server:
                errors.append(f'{filename}: MCP server {name} must use disabled, not enabled')
            command = server.get('command')
            if server.get('type') != 'local' or not isinstance(command, list) or not command or not all(
                    isinstance(item, str) and item for item in command):
                errors.append(f'{filename}: MCP server {name} needs a local placeholder command')
    agents = config.get('agents')
    if not isinstance(agents, dict) or not isinstance(agents.get(OPENCODE_REVIEWER), dict):
        errors.append(f'{filename}: missing read-only {OPENCODE_REVIEWER} subagent')
    else:
        reviewer = agents[OPENCODE_REVIEWER]
        if reviewer.get('mode') != 'subagent':
            errors.append(f'{filename}: {OPENCODE_REVIEWER} mode must be subagent')
        for field in ('description', 'system'):
            if not isinstance(reviewer.get(field), str) or not reviewer[field].strip():
                errors.append(f'{filename}: {OPENCODE_REVIEWER} {field} must be a nonempty string')
        reviewer_permissions = reviewer.get('permissions')
        if not isinstance(reviewer_permissions, list):
            errors.append(f'{filename}: {OPENCODE_REVIEWER} permissions must be a list of rules')
        else:
            reviewer_rules = []
            for index, rule in enumerate(reviewer_permissions):
                if not isinstance(rule, dict) or set(rule) != {'action', 'resource', 'effect'}:
                    errors.append(f'{filename}: {OPENCODE_REVIEWER} permissions[{index}] '
                                  'expected action, resource and effect')
                    continue
                if not all(isinstance(rule[field], str) and rule[field] for field in rule):
                    errors.append(f'{filename}: {OPENCODE_REVIEWER} permissions[{index}] '
                                  'fields must be nonempty strings')
                    continue
                reviewer_rules.append((rule['action'], rule['resource'], rule['effect']))
            for action, resource, effect in reviewer_rules:
                if effect != 'deny' and (action, resource, effect) not in OPENCODE_REVIEWER_ALLOWS:
                    errors.append(f'{filename}: {OPENCODE_REVIEWER} permission {action} '
                                  f'{resource} must be deny, not {effect}')
            missing = [rule for rule in (*OPENCODE_REVIEWER_DENIES, *OPENCODE_REVIEWER_ALLOWS)
                       if rule not in reviewer_rules]
            errors.extend(f'{filename}: {OPENCODE_REVIEWER} missing permission rule '
                          f'{action} {resource} {effect}'
                          for action, resource, effect in missing)
            if not missing:
                default_deny = reviewer_rules.index(('*', '*', 'deny'))
                for allow in OPENCODE_REVIEWER_ALLOWS:
                    last_allow = max(index for index, rule in enumerate(reviewer_rules)
                                     if rule == allow)
                    if reviewer_rules.index(allow) < default_deny:
                        errors.append(f'{filename}: {OPENCODE_REVIEWER} {allow[0]} allow '
                                      'must follow the default deny')
                    if any(rule[0] == allow[0] and rule[2] == 'deny'
                           for rule in reviewer_rules[:last_allow]):
                        errors.append(f'{filename}: {OPENCODE_REVIEWER} {allow[0]} allow '
                                      'must precede specific denials')
    for name in SKILL_NAMES:
        skill = root / SKILLS / name / 'SKILL.md'
        if not skill.is_file():
            errors.append(f'{filename}: canonical skill missing {skill.relative_to(root).as_posix()}')
        duplicate = root / '.opencode/skills' / name / 'SKILL.md'
        if duplicate.exists():
            errors.append(f'{filename}: duplicate skill {duplicate.relative_to(root).as_posix()}; '
                          f'reuse {SKILLS}/{name}/SKILL.md')
    for override in ('opencode.jsonc', '.opencode/opencode.json', '.opencode/opencode.jsonc'):
        if (root / override).exists():
            errors.append(f'{filename}: conflicting {override}; keep one root loader')
    return errors


def validate(files=None, *, root=ROOT):
    root = root.resolve()
    errors = validate_catalog(root)
    governance = files is None
    if governance:
        errors.extend(validate_protocol(root))
        errors.extend(validate_opencode(root))
    routes = set()
    if governance:
        try:
            routes = discover_routes(root)
        except (OSError, subprocess.CalledProcessError, UnicodeError) as error:
            errors.append(f'Could not discover repository instructions: {error}')
        for adapter in ADAPTERS:
            try:
                content = (root / adapter).read_text(encoding='utf-8-sig').strip()
            except OSError as error:
                errors.append(f'{adapter}: {error}')
                continue
            if content != '@./AGENTS.md':
                errors.append(f'{adapter}: expected only the @./AGENTS.md import')
        files = sorted(set(DEFAULTS) | ROOT_ROUTES | routes)

    for filename in files:
        file = repo_path(root, root, filename)
        if file is None or not file.is_file():
            errors.append(f'{filename}: documentation file missing or outside the repository')
            continue
        content = file.read_text(encoding='utf-8-sig')
        destinations = set()
        for target, navigable in local_links(content):
            destination = repo_path(root, file.parent, target)
            if destination is None or not destination.exists():
                errors.append(f'{filename}: broken local link {target}')
            elif navigable:
                destinations.add(destination.relative_to(root).as_posix())

        if filename == 'docs/FEATURES.md':
            errors.extend(f'{filename}: {problem}' for problem in validate_catalogue(content))
        destinations = set()
        for target, navigable in local_links(content):
            destination = repo_path(root, file.parent, target)
            if destination is None or not destination.exists():
                errors.append(f'{filename}: broken local link {target}')
            elif navigable:
                destinations.add(destination.relative_to(root).as_posix())

        if governance and filename == 'AGENTS.md':
            errors.extend(f'{filename}: missing link to {name}'
                          for name in sorted(ROOT_ROUTES - destinations))
        elif filename in routes and file.name in ('AGENTS.md', 'AGENTS.override.md'):
            # An override can replace its sibling AGENTS.md, so it needs a live
            # route that will work even when that sibling is not loaded.
            allowed = {PROTOCOL} if filename == 'AGENTS.override.md' else {PROTOCOL, 'AGENTS.md'}
            if not destinations.intersection(allowed):
                errors.append(f'{filename}: link to the shared root instructions or protocol')

        if governance and filename.startswith(f'{SKILLS}/') and file.name == 'SKILL.md':
            frontmatter = re.match(r'\A---\n(.*?)\n---(?:\n|\Z)', content, re.S)
            metadata = frontmatter[1] if frontmatter else ''
            name = re.search(r'^name:[ \t]*(.+)$', metadata, re.M)
            description = re.search(r'^description:[ \t]*(\S.*)$', metadata, re.M)
            if not name or name[1].strip().strip('"\'') != file.parent.name or not description:
                errors.append(f'{filename}: expected matching skill name and description in frontmatter')

        if filename == 'docs/ARCHITECTURE_MAP.md':
            for target in re.findall(r'`([^`]+)`', content):
                if '/' in target and not (root / target).exists():
                    errors.append(f'{filename}: missing mapped path {target}')
    return errors


def validate_worktree_report(content):
    """Check the required closure fields in each checkout's report block."""
    visible = NON_LINK_TEXT.sub(
        lambda match: match[0] if match['ticks'] else '\n' * (match[0].count('\n') + 1),
        content,
    )
    sections = re.split(r'(?m)(?=^#{1,6} )', visible)
    blocks = [section for section in sections
              if section.splitlines()[:1] == ['## Worktree closure']]
    if not blocks:
        return ['missing ## Worktree closure']

    errors = []
    for index, block in enumerate(blocks, 1):
        prefix = f'Worktree closure {index}'
        fields = {}
        for name, value in re.findall(r'(?m)^- ([^:\n]+):([^\n]*)$', block):
            if name in fields:
                errors.append(f'{prefix}: duplicate {name}')
            fields[name] = value.strip().strip('`').strip()
        errors.extend(f'{prefix}: missing {name}' for name in CLOSURE_FIELDS
                      if not fields.get(name))
        commit = fields.get('Final commit')
        if commit and not re.fullmatch(r'[0-9a-fA-F]{7,64}', commit):
            errors.append(f'{prefix}: Final commit must be a Git SHA')
        disposition = fields.get('Worktree disposition')
        if disposition and disposition not in ('REMOVED', 'RETAINED', 'BLOCKED'):
            errors.append(f'{prefix}: expected REMOVED, RETAINED or BLOCKED')
        reason = fields.get('Reason', '').casefold()
        if disposition in ('RETAINED', 'BLOCKED') and reason in ('none', 'n/a', 'not applicable', '-'):
            errors.append(f'{prefix}: {disposition} requires a reason')
    return errors


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('files', nargs='*')
    parser.add_argument('--worktree-report', type=Path, metavar='FILE')
    args = parser.parse_args()
    problems = validate(args.files or None)
    if args.worktree_report:
        try:
            report = args.worktree_report.read_text(encoding='utf-8-sig')
        except (OSError, UnicodeError) as error:
            problems.append(f'{args.worktree_report}: {error}')
        else:
            problems.extend(f'{args.worktree_report}: {error}'
                            for error in validate_worktree_report(report))
    for problem in problems:
        print(problem)
    print(f'Developer instructions, links, map and feature catalog: {len(problems)} errors')
    sys.exit(bool(problems))
