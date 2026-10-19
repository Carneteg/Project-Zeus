"""cloud/sandlada.py without Docker: the container flags, the bundle checks
with real git, parsing and the result schema the publish step relies on.
The Docker proof is cloud/sandlada_prov.py (zeus-sandlada workflow)."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import types
import unittest

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('sandlada', REPO / 'cloud' / 'sandlada.py')
s = importlib.util.module_from_spec(spec)
spec.loader.exec_module(s)

SHA = 'a' * 40


def git(repo, *args):
    env = {'PATH': os.environ['PATH'], 'GIT_AUTHOR_NAME': 't', 'GIT_AUTHOR_EMAIL': 't@invalid',
           'GIT_COMMITTER_NAME': 't', 'GIT_COMMITTER_EMAIL': 't@invalid', 'HOME': str(repo)}
    return subprocess.run(['git', '-C', str(repo), *args], capture_output=True, text=True,
                          check=True, env=env).stdout.strip()


class ContainerFlags(unittest.TestCase):
    def test_isolation_flags(self):
        cmd = s.docker_command('/tmp/tree', 'n1')
        joined = ' '.join(cmd)
        for flag in ('--network none', '--read-only', '--cap-drop ALL', '--security-opt no-new-privileges',
                     '--user 65534:65534', '--pids-limit 256', '--rm'):
            self.assertIn(flag, joined)
        self.assertIn('dst=/w,readonly', joined)
        self.assertIn('@sha256:', s.IMAGE, 'the image is pinned by digest')

    def test_no_secret_reaches_the_container(self):
        cmd = s.docker_command('/tmp/tree', 'n1')
        envs = [cmd[i + 1] for i, x in enumerate(cmd) if x in ('--env', '-e')]
        self.assertEqual(sorted(envs), ['HOME=/tmp', 'PYTHONDONTWRITEBYTECODE=1'])
        self.assertNotIn('--env-file', cmd)
        self.assertFalse(any('docker.sock' in x for x in cmd))
        self.assertFalse(any(x.startswith('--privileged') for x in cmd))


class ExportTree(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        t = Path(self.tmp.name)
        self.origin = t / 'origin'; self.origin.mkdir()
        git(self.origin, 'init', '-q', '-b', 'main')
        (self.origin / 'a.txt').write_text('a')
        git(self.origin, 'add', '-A'); git(self.origin, 'commit', '-q', '-m', 'bas')
        self.base = git(self.origin, 'rev-parse', 'HEAD')
        self.repo = t / 'repo'
        subprocess.run(['git', 'clone', '-q', str(self.origin), str(self.repo)], check=True)
        self.t = t

    def bundle(self, files, parent='main', name='b'):
        git(self.origin, 'checkout', '-q', '--detach', parent)
        for k, v in files.items():
            p = self.origin / k; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(v)
        git(self.origin, 'add', '-A'); git(self.origin, 'commit', '-q', '-m', name)
        sha = git(self.origin, 'rev-parse', 'HEAD')
        b = self.t / f'{name}.bundle'
        git(self.origin, 'bundle', 'create', str(b), f'{parent}..HEAD')
        git(self.origin, 'checkout', '-q', 'main')
        return b, sha

    def test_exports_a_plain_tree_without_git(self):
        b, sha = self.bundle({'tests/test_x.py': 'x'})
        dest = self.t / 'w'
        self.assertEqual(s.export_tree(self.repo, b, self.base, sha, dest), 2)
        self.assertTrue((dest / 'tests' / 'test_x.py').is_file())
        self.assertFalse((dest / '.git').exists())
        self.assertNotIn('sandlada', git(self.repo, 'for-each-ref'), 'the temporary ref is removed')

    def test_refuses_a_commit_that_does_not_build_on_base(self):
        git(self.origin, 'checkout', '-q', '--orphan', 'annan')
        git(self.origin, 'rm', '-q', '-rf', '.')
        (self.origin / 'z.txt').write_text('z'); git(self.origin, 'add', '-A'); git(self.origin, 'commit', '-q', '-m', 'z')
        sha = git(self.origin, 'rev-parse', 'HEAD')
        b = self.t / 'annan.bundle'; git(self.origin, 'bundle', 'create', str(b), 'annan')
        with self.assertRaisesRegex(s.SandladaFel, 'base'):
            s.export_tree(self.repo, b, self.base, sha, self.t / 'w')

    def test_refuses_short_or_odd_shas(self):
        b, sha = self.bundle({'y.txt': 'y'})
        for bad in (sha[:12], 'HEAD', sha.upper(), sha + '0'):
            with self.assertRaises(s.SandladaFel):
                s.export_tree(self.repo, b, self.base, bad, self.t / 'w')

    def test_refuses_a_bundle_for_a_base_the_repo_does_not_have(self):
        b, sha = self.bundle({'y.txt': 'y'})
        with self.assertRaises(subprocess.CalledProcessError):
            s.export_tree(self.repo, b, 'b' * 40, sha, self.t / 'w')

    def test_symlink_out_of_the_tree_is_refused(self):
        git(self.origin, 'checkout', '-q', '--detach', 'main')
        os.symlink('/etc/passwd', self.origin / 'lank')
        git(self.origin, 'add', '-A'); git(self.origin, 'commit', '-q', '-m', 'lank')
        sha = git(self.origin, 'rev-parse', 'HEAD')
        b = self.t / 'lank.bundle'; git(self.origin, 'bundle', 'create', str(b), 'main..HEAD')
        git(self.origin, 'checkout', '-q', 'main')
        with self.assertRaisesRegex(s.SandladaFel, 'länk'):
            s.export_tree(self.repo, b, self.base, sha, self.t / 'w')
        self.assertFalse((self.t / 'w' / 'lank').exists())


class RunTests(unittest.TestCase):
    def fake(self, out, code=0):
        return lambda *a, **k: types.SimpleNamespace(stdout=out, stderr='', returncode=code)

    def test_green(self):
        r = s.run_tests('/tmp', SHA, run=self.fake('test_a (t.T.test_a) ... ok\n\nRan 1 test in 0.0s\n\nOK\n'))
        self.assertTrue(r['ok']); self.assertEqual(r['antal'], 1)
        s.validate_result(r)

    def test_red_names_the_failed_test(self):
        out = 'FAIL: test_b (t.T.test_b)\n\nRan 2 tests in 0.0s\n\nFAILED (failures=1)\n'
        r = s.run_tests('/tmp', SHA, run=self.fake(out, 1))
        self.assertFalse(r['ok']); self.assertEqual(r['fel_tester'], ['t.T.test_b'])
        s.validate_result(r)

    def test_only_skipped_is_not_green(self):
        out = 'Ran 1 test in 0.0s\n\nOK (skipped=1)\n'
        r = s.run_tests('/tmp', SHA, run=self.fake(out))
        self.assertFalse(r['ok']); self.assertIn('hoppades', r['fel'])

    def test_timeout_kills_the_container(self):
        calls = []
        def run(cmd, **k):
            calls.append(cmd)
            if cmd[:2] == ['docker', 'run']:
                raise subprocess.TimeoutExpired(cmd, 1)
            return types.SimpleNamespace(returncode=0)
        r = s.run_tests('/tmp', SHA, timeout=1, run=run)
        self.assertFalse(r['ok']); self.assertIn('tidsgränsen', r['fel'])
        self.assertEqual(calls[1][:2], ['docker', 'kill'])
        self.assertEqual(calls[1][2], calls[0][calls[0].index('--name') + 1])


class ValidateResult(unittest.TestCase):
    def base(self, **kw):
        d = {'schema': 1, 'ok': True, 'commit': SHA, 'kommando': 'python -m unittest', 'antal': 3, 'misslyckade': 0}
        d.update(kw)
        return d

    def test_accepts_a_valid_result_as_dict_or_json(self):
        self.assertTrue(s.validate_result(self.base())['ok'])
        self.assertTrue(s.validate_result(json.dumps(self.base()))['ok'])

    def test_refuses_extra_or_missing_keys(self):
        with self.assertRaises(s.SandladaFel):
            s.validate_result(self.base(publicera=True))
        d = self.base(); del d['commit']
        with self.assertRaises(s.SandladaFel):
            s.validate_result(d)

    def test_refuses_wrong_types_and_values(self):
        for bad in (self.base(ok='true'), self.base(antal=True), self.base(antal=-1), self.base(schema=2),
                    self.base(commit='HEAD'), self.base(fel_tester=['x'] * 21), self.base(utdrag=['x' * 301]),
                    self.base(fel='x' * 501)):
            with self.assertRaises(s.SandladaFel):
                s.validate_result(bad)

    def test_refuses_oversized_input(self):
        with self.assertRaises(s.SandladaFel):
            s.validate_result('{"x": "' + 'a' * s.MAX_RESULT_BYTES + '"}')


if __name__ == '__main__':
    unittest.main()
