"""Public readiness, docs/FEATURES integrity, TDAT worktree hygiene, and website regression tests."""
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools' / 'dev'))
from check_public_catalogue import validate_catalogue, validate_readme_catalogue


class PublicReadinessHygieneTests(unittest.TestCase):
    def test_features_catalogue_integrity_and_readme_parity(self):
        catalogue = (ROOT / 'docs/FEATURES.md').read_text(encoding='utf-8')
        readme = (ROOT / 'README.md').read_text(encoding='utf-8')
        self.assertEqual(validate_catalogue(catalogue), [])
        self.assertEqual(validate_readme_catalogue(readme, catalogue), [])

    def test_catalogue_validator_catches_regressions(self):
        catalogue = (ROOT / 'docs/FEATURES.md').read_text(encoding='utf-8')
        self.assertEqual(validate_catalogue(catalogue), [])
        dup = catalogue.replace('| **F02** |', '| **F01** |', 1)
        self.assertTrue(any('duplicate' in err for err in validate_catalogue(dup)))
        bad_total = catalogue.replace('| **Total** | **15 areas** | **53** |', '| **Total** | **15 areas** | **54** |', 1)
        self.assertTrue(any('Total row lists 54' in err for err in validate_catalogue(bad_total)))
        no_total = re.sub(r'^\| \*\*Total\*\* .*$', '', catalogue, flags=re.M)
        self.assertTrue(any('missing Total' in err for err in validate_catalogue(no_total)))

    def test_website_does_not_reference_stale_54_feature_count(self):
        index_html = (ROOT / 'website/dist/index.html').read_text(encoding='utf-8')
        self.assertNotIn('54-feature', index_html)

    def test_public_docs_and_website_contain_no_local_paths(self):
        public_paths = [
            ROOT / 'README.md',
            ROOT / 'CONTRIBUTING.md',
            ROOT / 'SECURITY.md',
            ROOT / 'docs/FEATURES.md',
            ROOT / 'docs/OPEN_SOURCE_EVIDENCE.md',
            ROOT / 'docs/OPEN_SOURCE_READINESS.md',
            ROOT / 'docs/PLATFORM_SUPPORT.md',
            ROOT / 'docs/CONTRIBUTOR_TASKS.md',
            ROOT / 'docs/INSTALLATION.md',
            ROOT / 'docs/ROADMAP.md',
            ROOT / 'docs/PRIVACY.md',
            *sorted((ROOT / 'website/dist').rglob('*.html')),
            *sorted((ROOT / 'website/dist').rglob('*.css')),
        ]
        for path in public_paths:
            content = path.read_text(encoding='utf-8')
            self.assertFalse(
                re.search(r'AI_Projects|C:\\Users|C:/Users', content, re.I),
                f'Personal/local workstation path leaked in public file: {path.relative_to(ROOT)}',
            )

    def test_doctor_and_runtime_worktree_safety_guards(self):
        doctor = (ROOT / 'tools/dev/modules/Doctor.psm1').read_text(encoding='utf-8')
        self.assertIn('-C', doctor)
        self.assertIn('HEAD', doctor)
        runtime = (ROOT / 'tools/dev/modules/Runtime.psm1').read_text(encoding='utf-8')
        self.assertIn('prepare-windows-plugins.ps1', runtime)

    def test_website_static_verification_passes(self):
        result = subprocess.run(
            [sys.executable, 'website/verify.py'],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == '__main__':
    unittest.main()
