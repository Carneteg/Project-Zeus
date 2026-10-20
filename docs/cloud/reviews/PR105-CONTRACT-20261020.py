"""Offline review evidence for #105; expectations describe CURRENT main, not a fix.

Run from the repository root: PYTHONPATH=. python3 -B <this file> -v
Only fixed fixtures in temporary directories, local Git and optional Node are used.
No network, Docker, credentials, database or generated application code is run.
"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from projekt import ProjektLeverans


class ContractEvidence(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='zeus-pr105-review-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.work = self.root / 'work'
        self.work.mkdir()
        self.env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1',
                        GIT_AUTHOR_NAME='Review', GIT_AUTHOR_EMAIL='review@example.invalid',
                        GIT_COMMITTER_NAME='Review', GIT_COMMITTER_EMAIL='review@example.invalid')
        self.git('init', '-q', '-b', 'main')
        (self.work / 'README.md').write_text('fixed testless base', encoding='utf-8')
        self.git('add', '--', 'README.md')
        self.git('commit', '-qm', 'base')
        self.lev = ProjektLeverans(self.work, '11111111-1111-4111-8111-111111111111', 'demo')
        self.lev.dir = self.work
        self.lev.base = self.lev.main = self.git('rev-parse', 'HEAD')
        self.lev.env = self.env
        (self.work / 'demo').mkdir()
        (self.work / 'demo/index.html').write_text('<h1>fixed fixture</h1>', encoding='utf-8')
        self.test_path = self.work / 'tests/demo/test_page.py'
        self.test_path.parent.mkdir(parents=True)
        self.test_path.write_text('# fixed review fixture, never executed\n', encoding='utf-8')

    def git(self, *args):
        return subprocess.run(['git', '-c', 'core.hooksPath=/dev/null', '-c', 'gc.auto=0',
                               '-C', str(self.work), *args], env=self.env, check=True,
                              capture_output=True, text=True, timeout=30).stdout.strip()

    def test_agent_policy_denies_proposed_test_path_but_allows_product(self):
        policy = self.lev.build_policy()
        self.assertIsNone(policy('write_file', {'path': str(self.work / 'demo/index.html')}))
        self.assertIs(policy('write_file', {'path': str(self.test_path)})['success'], False)

    def test_commit_omits_new_test_even_when_file_exists(self):
        sha, changed = self.lev.commit()
        self.assertEqual(changed, ['demo/index.html'])
        self.assertEqual(self.git('ls-tree', '-r', '--name-only', sha), 'README.md\ndemo/index.html')
        self.assertIn('?? tests/', self.git('status', '--porcelain'))

    def test_prestaging_proposed_test_is_rejected_not_a_workaround(self):
        self.git('add', '--', 'tests/demo/test_page.py')
        with self.assertRaisesRegex(RuntimeError, 'utanför sin mapp'):
            self.lev.commit()

    def test_tests_slug_collides_with_proposed_shared_namespace(self):
        other = ProjektLeverans(self.work, '22222222-2222-4222-8222-222222222222', 'tests')
        other.dir = self.work
        self.assertEqual(other.mapp / 'demo/test_page.py', self.test_path)
        # Existing policy treats another project's proposed test as product content.
        self.assertIsNone(other.build_policy()('write_file', {'path': str(self.test_path)}))

    @unittest.skipUnless(shutil.which('node'), 'Node unavailable; do not claim this case ran')
    def test_node_glob_runs_only_first_script(self):
        scripts = self.root / 'node-fixtures'
        scripts.mkdir()
        (scripts / 'test-a.cjs').write_text('console.log("A");\n', encoding='utf-8')
        (scripts / 'test-b.cjs').write_text('console.log("B");\n', encoding='utf-8')
        output = subprocess.run(['bash', '-c', 'node test-*.cjs'], cwd=scripts,
                                capture_output=True, text=True, timeout=10, check=True)
        self.assertEqual(output.stdout, 'A\n')
        self.assertNotIn('B', output.stdout)


if __name__ == '__main__':
    unittest.main()
