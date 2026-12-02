"""Validate repository instruction routes, developer links and the feature catalog."""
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
SKILLS = '.agents/skills'
ROOT_ROUTES = {
    PROTOCOL, 'docs/ARCHITECTURE_MAP.md', 'docs/CODEX_WORKFLOW.md',
    *(f'{SKILLS}/{name}/SKILL.md' for name in
      ('todorbit-engineering-quality', 'todorbit-regression', 'ultimate-ui-ux', 'todorbit-app-automation')),
}
ADAPTERS = ('CLAUDE.md', 'GEMINI.md')
DEFAULTS = (
    'AGENTS.md', PROTOCOL, 'CONTRIBUTING.md', 'docs/ARCHITECTURE_MAP.md',
    'docs/ARCHITECTURE.md', 'docs/CODEX_WORKFLOW.md', 'docs/DEVELOPMENT.md',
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


def validate(files=None, *, root=ROOT):
    root = root.resolve()
    errors = validate_catalog(root)
    governance = files is None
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


if __name__ == '__main__':
    problems = validate(sys.argv[1:] or None)
    for problem in problems:
        print(problem)
    print(f'Developer instructions, links, map and feature catalog: {len(problems)} errors')
    sys.exit(bool(problems))
