import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from cloud import elpriskollen_source as source


NAMES = ('timMedel', 'billigasteTimmar', 'billigasteFonster')


def fixture(tree):
    tree.mkdir(parents=True, exist_ok=True)
    files = {
        '.zeus/mall.json': json.dumps({'schema': 1, 'mall': 1}),
        'index.html': '<script type="module" src="./elpris.js"></script>',
        'package.json': json.dumps({'type': 'module', 'scripts': {'test': 'node --test --test-reporter=tap'}}),
        'elpris.js': '\n'.join(f'export function {name}(values) {{ return values[0]; }}' for name in NAMES),
        'tests/elpris.test.js': "import test from 'node:test';\nimport assert from 'node:assert/strict';\n"
                              "import * as p from '../elpris.js';\n" + '\n'.join(
                                  f"test('{name}', () => assert.equal(p.{name}([3]), 3));" for name in NAMES),
    }
    for key, body in files.items():
        path = tree / key
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(body)
    def git(*args):
        return subprocess.check_output(['git', '-C', str(tree), *args], text=True).strip()
    git('init', '-q')
    git('config', 'user.email', 'test@example.invalid')
    git('config', 'user.name', 'Test')
    git('remote', 'add', 'origin', 'https://github.com/zeus-projekt/elpriskollen.git')
    git('add', '.')
    git('commit', '-qm', 'Fixture')
    return git('rev-parse', 'HEAD')


class SourceTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.tree = Path(self.temp.name) / 'project'
        self.sha = fixture(self.tree)

    def test_release_identity_and_clean_checkout(self):
        self.assertEqual(source.probe_source(self.tree, '0' * 40)['static_template']['status'], 'unknown')
        (self.tree / 'extra').touch()
        self.assertEqual(source.probe_source(self.tree, self.sha)['static_template']['status'], 'unknown')
        (self.tree / 'extra').unlink()
        subprocess.run(['git', '-C', str(self.tree), 'remote', 'set-url', 'origin',
                        'https://github.com/other/elpriskollen.git'], check=True)
        self.assertEqual(source.probe_source(self.tree, self.sha)['static_template']['status'], 'unknown')

    def test_contradictory_asset_and_absent_template(self):
        self.assertEqual(source._source_checks(self.tree)['static_template']['status'], 'pass')
        (self.tree / 'index.html').write_text('<script src="//cdn.invalid/library.js"></script>')
        self.assertEqual(source._source_checks(self.tree)['no_external_libraries']['status'], 'fail')
        (self.tree / 'index.html').write_text('<main>Elpris</main>')
        (self.tree / '.zeus/mall.json').unlink()
        self.assertEqual(source._source_checks(self.tree)['static_template']['status'], 'fail')

    def test_passing_command_alone_is_insufficient(self):
        with patch.object(source, '_npm', return_value=(0, '# pass 3\n')):
            result = source.probe_source(self.tree, self.sha)
        self.assertEqual(result['npm_tests']['status'], 'unknown')
        self.assertEqual(result['static_template']['status'], 'pass')

    def test_sandbox_unavailable(self):
        with patch.object(source, '_npm', side_effect=FileNotFoundError()):
            self.assertEqual(source.probe_source(self.tree, self.sha)['npm_tests']['status'], 'unknown')

    def test_negative_controls_are_independent(self):
        before = (self.tree / 'elpris.js').read_text()
        def npm(tree):
            lines = (tree / 'elpris.js').read_text().split('return undefined;')
            if len(lines) == 1:
                return 0, '# pass 3\n'
            self.assertEqual(len(lines), 2)
            name = next(name for name in NAMES if f'{name}(values) {{' in lines[0].split('export')[-1])
            return 1, f'not ok 3 - {name}\n# fail 1\n'
        with patch.object(source, '_npm', side_effect=npm):
            self.assertEqual(source.probe_source(self.tree, self.sha)['npm_tests']['status'], 'pass')
        self.assertEqual((self.tree / 'elpris.js').read_text(), before)
