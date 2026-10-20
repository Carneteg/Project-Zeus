"""Offline cross-review of PR107; run from a checkout containing its code.

Only known review fixtures execute. No Docker, provider, database or remote Git.
These are component checks, never evidence of a live product delivery.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
import leverans
import projekt
from cloud import sandlada
from cloud import publish_validate

TASK = '12345678-1234-4234-8234-123456789abc'
SHA = 'a' * 40
GOOD = ('import unittest\nfrom pathlib import Path\n'
        'class Page(unittest.TestCase):\n'
        '    def test_title(self):\n'
        '        self.assertIn("Ready", Path("demo/index.html").read_text())\n')


class Review(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='zeus-review107-')
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / 'repo'
        self.repo.mkdir()
        self.env = {'PATH': os.environ.get('PATH', '/usr/bin:/bin'),
                    'HOME': str(self.root), 'GIT_CONFIG_NOSYSTEM': '1',
                    'GIT_CONFIG_GLOBAL': os.devnull, 'GIT_TERMINAL_PROMPT': '0',
                    'GIT_AUTHOR_NAME': 'review', 'GIT_AUTHOR_EMAIL': 'review@example.invalid',
                    'GIT_COMMITTER_NAME': 'review', 'GIT_COMMITTER_EMAIL': 'review@example.invalid'}
        self.git('init', '-q', '-b', 'main')
        (self.repo / 'README.md').write_text('known review fixture\n')
        self.git('add', 'README.md')
        self.git('commit', '-qm', 'base')
        self.lev = projekt.ProjektLeverans(self.repo, TASK, 'demo')
        self.lev.dir = self.repo
        self.lev.env = dict(self.env)
        self.lev.base = self.lev.main = self.git('rev-parse', 'HEAD')
        self.lev.mapp.mkdir()
        self.lev.testmapp.mkdir(parents=True)

    def git(self, *args):
        return subprocess.run(['git', '-c', 'core.hooksPath=' + os.devnull, '-C', str(self.repo), *args],
                              env=self.env, check=True, capture_output=True, text=True, timeout=15).stdout.strip()

    def files(self):
        (self.lev.mapp / 'index.html').write_text('<h1>Ready</h1>')
        (self.lev.testmapp / 'test_page.py').write_text(GOOD)

    def discover(self):
        return subprocess.run([sys.executable, '-B', *leverans.test_command(self.lev.testkatalog)],
                              cwd=self.repo, env=self.env, capture_output=True, text=True, timeout=15)

    def test_scope_and_symlink_never_reach_another_product(self):
        policy = self.lev.build_policy()
        self.assertIsNone(policy('write_file', {'path': 'zeus_tests/demo/test_page.py'}))
        for path in ('zeus_tests/other/test_page.py', 'zeus_tests/demo/helper.py',
                     'zeus_tests/demo/sub/test_page.py', 'zeus_tests/demo/../other/test_page.py',
                     'tests/test_page.py', '.git/config'):
            self.assertFalse(policy('write_file', {'path': path})['success'], path)
        other = self.root / 'outside'
        other.mkdir()
        (self.lev.testmapp / 'test_link.py').symlink_to(other / 'page.py')
        self.assertFalse(policy('write_file', {'path': 'zeus_tests/demo/test_link.py'})['success'])

    def test_static_check_rejects_missing_tests_and_secret(self):
        (self.lev.mapp / 'index.html').write_text('Ready')
        self.assertFalse(self.lev.kontroll()['ok'])
        self.files()
        self.assertTrue(self.lev.kontroll()['ok'])
        # Synthetic marker only; never a real credential.
        (self.lev.testmapp / 'test_key.py').write_text("x = 'sk_live_NOT_A_CREDENTIAL'\n")
        self.assertFalse(self.lev.kontroll()['ok'])

    def test_commit_head_and_review_diff_include_both_owned_folders(self):
        self.files()
        (self.repo / 'other').mkdir()
        (self.repo / 'other/index.html').write_text('not staged')
        sha, files = self.lev.commit()
        self.assertEqual(sorted(files), ['demo/index.html', 'zeus_tests/demo/test_page.py'])
        self.assertEqual(sorted(self.lev.huvud()[1]), sorted(files))
        diff, cut = self.lev.diff(sha, self.lev.mappar)
        self.assertFalse(cut)
        self.assertIn('zeus_tests/demo/test_page.py', diff)
        self.assertNotIn('other/index.html', diff)

    def test_rollback_to_older_release_removes_its_tests_but_not_neighbour(self):
        self.files()
        release, _ = self.lev.commit()
        (self.repo / 'other').mkdir()
        (self.repo / 'other/index.html').write_text('neighbour')
        self.git('add', 'other')
        self.git('commit', '-qm', 'neighbour')
        (self.lev.mapp / 'index.html').write_text('broken')
        (self.lev.testmapp / 'test_page.py').write_text(GOOD.replace('Ready', 'broken'))
        self.lev.commit()
        self.lev.aterstall_till(release)
        self.assertEqual((self.lev.testmapp / 'test_page.py').read_text(), GOOD)
        self.assertEqual((self.repo / 'other/index.html').read_text(), 'neighbour')
        self.lev.aterstall_till(self.lev.base)
        self.assertFalse((self.lev.testmapp / 'test_page.py').exists())
        self.assertEqual((self.repo / 'other/index.html').read_text(), 'neighbour')

    def test_real_discovery_turns_red_for_product_fault(self):
        self.files()
        green = self.discover()
        self.assertEqual(green.returncode, 0, green.stderr)
        self.assertIn('Ran 1 test', green.stderr)
        (self.lev.mapp / 'index.html').write_text('<h1>Broken</h1>')
        red = self.discover()
        self.assertNotEqual(red.returncode, 0)
        self.assertIn('failures=1', red.stderr)

    def test_real_discovery_cannot_borrow_neighbour_tests(self):
        neighbour = self.repo / 'zeus_tests/other'
        neighbour.mkdir()
        (neighbour / 'test_other.py').write_text('import unittest\nclass T(unittest.TestCase):\n def test_ok(self): pass\n')
        result = self.discover()
        self.assertIn('Ran 0 tests', result.stderr)
        # Python 3.12 can return 0 for empty discovery; the runner must reject it.
        self.assertEqual(leverans.parse_unittest(result.stderr), (0, 0))
        receipt = sandlada.run_tests(self.repo, SHA, katalog='zeus_tests/demo',
            stream=lambda *a, **k: (result.returncode, result.stderr.encode(), None), remove=lambda name: None)
        self.assertFalse(receipt['ok'])

    def test_receipt_binds_command_to_project_folder(self):
        receipt = sandlada.run_tests(self.repo, SHA, katalog='zeus_tests/demo',
            stream=lambda *a, **k: (0, b'Ran 1 test in 0.01s\n\nOK\n', None), remove=lambda name: None)
        sandlada.validate_result(receipt)
        with self.assertRaises(sandlada.SandladaFel):
            sandlada.validate_result({**receipt, 'katalog': 'zeus_tests/other'})
        with self.assertRaises(sandlada.SandladaFel):
            sandlada.validate_result({**receipt, 'kommando': 'python -m unittest discover -v -s tests'})

    def test_known_publisher_dependency_still_fails_closed(self):
        receipt = {'schema': 1, 'ok': True, 'commit': SHA, 'antal': 1, 'misslyckade': 0,
                   'kommando': 'python -m unittest discover -v -s zeus_tests/demo', 'katalog': 'zeus_tests/demo'}
        with self.assertRaisesRegex(publish_validate.PublicationRejected, 'Invalid test fields'):
            publish_validate._test_result(receipt, SHA)


if __name__ == '__main__':
    unittest.main(verbosity=2)
