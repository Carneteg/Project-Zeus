"""cloud/sandlada.py without Docker: the container flags, the bundle checks
with real git, parsing and the result schema the publish step relies on.
The Docker proof is cloud/sandlada_prov.py (zeus-sandlada workflow)."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import sys
import types
import unittest
from unittest.mock import patch

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('sandlada', REPO / 'cloud' / 'sandlada.py')
s = importlib.util.module_from_spec(spec)
spec.loader.exec_module(s)

SHA = 'a' * 40


def git(repo, *args):
    env = {'PATH': os.environ['PATH'], 'GIT_AUTHOR_NAME': 't', 'GIT_AUTHOR_EMAIL': 't@invalid',
           'GIT_COMMITTER_NAME': 't', 'GIT_COMMITTER_EMAIL': 't@invalid', 'HOME': str(repo), **s.GIT_NO_AUTO}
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
        subprocess.run(['git', 'clone', '-q', str(self.origin), str(self.repo)], check=True,
                       env={**os.environ, **s.GIT_NO_AUTO})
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

    def test_refuses_a_too_large_bundle_before_git_reads_it(self):
        b, sha = self.bundle({'y.txt': 'y'})
        with patch.object(s, 'MAX_BUNDLE_BYTES', 10), patch.object(s, '_git', side_effect=AssertionError('git ran')):
            with self.assertRaisesRegex(s.SandladaFel, 'för stort'):
                s.export_tree(self.repo, b, self.base, sha, self.t / 'w')

    def test_git_never_starts_background_gc(self):
        # En gc i bakgrunden skriver vidare i repot efter anropet; den får aldrig starta.
        env = s._env()
        out = subprocess.run(['git', '-C', str(self.repo), 'config', '--get', 'gc.auto'], capture_output=True,
                             text=True, env=env).stdout.strip()
        self.assertEqual(out, '0')
        out = subprocess.run(['git', '-C', str(self.repo), 'config', '--get', 'maintenance.auto'], capture_output=True,
                             text=True, env=env).stdout.strip()
        self.assertEqual(out, 'false')

    def test_refuses_a_too_large_tree_before_extracting_anything(self):
        b, sha = self.bundle({f'f{i}.txt': 'x' for i in range(5)})
        with patch.object(s, 'MAX_TREE_FILES', 3), patch.object(s, '_extract', side_effect=AssertionError('extracted')):
            with self.assertRaisesRegex(s.SandladaFel, 'för stort'):
                s.export_tree(self.repo, b, self.base, sha, self.t / 'w')
        self.assertNotIn('sandlada', git(self.repo, 'for-each-ref'))
        b, sha = self.bundle({'stor.txt': 'x' * 5000}, name='stor')
        with patch.object(s, 'MAX_TREE_BYTES', 1000):
            with self.assertRaisesRegex(s.SandladaFel, 'för stort'):
                s.export_tree(self.repo, b, self.base, sha, self.t / 'w2')
        self.assertFalse((self.t / 'w2').exists())

    def test_refuses_a_submodule_entry(self):
        git(self.origin, 'checkout', '-q', '--detach', 'main')
        git(self.origin, 'update-index', '--add', '--cacheinfo', '160000,' + self.base + ',sub')
        git(self.origin, 'commit', '-q', '-m', 'sub')
        sha = git(self.origin, 'rev-parse', 'HEAD')
        b = self.t / 'sub.bundle'; git(self.origin, 'bundle', 'create', str(b), 'main..HEAD')
        git(self.origin, 'checkout', '-q', 'main')
        with self.assertRaisesRegex(s.SandladaFel, 'filtyp'):
            s.export_tree(self.repo, b, self.base, sha, self.t / 'w')

    def test_refuses_a_commit_that_does_not_build_on_base(self):
        git(self.origin, 'checkout', '-q', '--orphan', 'annan')
        git(self.origin, 'rm', '-q', '-rf', '.')
        (self.origin / 'z.txt').write_text('z'); git(self.origin, 'add', '-A'); git(self.origin, 'commit', '-q', '-m', 'z')
        sha = git(self.origin, 'rev-parse', 'HEAD')
        b = self.t / 'annan.bundle'; git(self.origin, 'bundle', 'create', str(b), 'annan')
        with self.assertRaisesRegex(s.SandladaFel, 'base'):
            s.export_tree(self.repo, b, self.base, sha, self.t / 'w')
        self.assertNotIn('sandlada', git(self.repo, 'for-each-ref'), 'the ref is removed after an ancestry failure too')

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
    def fake(self, out, code=0, stopped=None):
        return lambda cmd, timeout, on_stop=None: (code, out.encode(), stopped)

    def test_green(self):
        r = s.run_tests('/tmp', SHA, stream=self.fake('test_a (t.T.test_a) ... ok\n\nRan 1 test in 0.0s\n\nOK\n'),
                        remove=lambda n: None)
        self.assertTrue(r['ok']); self.assertEqual(r['antal'], 1)
        s.validate_result(r)

    def test_red_names_the_failed_test(self):
        out = 'FAIL: test_b (t.T.test_b)\n\nRan 2 tests in 0.0s\n\nFAILED (failures=1)\n'
        r = s.run_tests('/tmp', SHA, stream=self.fake(out, 1), remove=lambda n: None)
        self.assertFalse(r['ok']); self.assertEqual(r['fel_tester'], ['t.T.test_b'])
        s.validate_result(r)

    def test_only_skipped_is_not_green(self):
        r = s.run_tests('/tmp', SHA, stream=self.fake('Ran 1 test in 0.0s\n\nOK (skipped=1)\n'), remove=lambda n: None)
        self.assertFalse(r['ok']); self.assertIn('hoppades', r['fel'])
        s.validate_result(r)

    def test_only_skipped_or_expected_failures_is_not_green(self):
        # antal > hoppade + forvantade_fel, as in publish_validate and zeus_moln_bygge_testfel.
        out = 'Ran 2 tests in 0.0s\n\nOK (skipped=1, expected failures=1)\n'
        r = s.run_tests('/tmp', SHA, stream=self.fake(out), remove=lambda n: None)
        self.assertFalse(r['ok']); self.assertIn('väntades misslyckas', r['fel'])
        s.validate_result(r)
        r = s.run_tests('/tmp', SHA, stream=self.fake('Ran 2 tests in 0.0s\n\nOK (skipped=1)\n'), remove=lambda n: None)
        self.assertTrue(r['ok'], 'one test really ran')

    def test_nonzero_exit_without_failures_is_red_with_a_reason(self):
        r = s.run_tests('/tmp', SHA, stream=self.fake('Ran 1 test in 0.0s\n\nOK\n', 137), remove=lambda n: None)
        self.assertFalse(r['ok']); self.assertIn('137', r['fel'])
        s.validate_result(r)

    def test_timeout_and_flood_remove_the_container(self):
        for stopped, text in (('tid', 'tidsgränsen'), ('utdata', 'utdata')):
            removed = []
            def stream(cmd, timeout, on_stop=None):
                on_stop()
                return None, b'', stopped
            r = s.run_tests('/tmp', SHA, timeout=1, stream=stream, remove=removed.append)
            self.assertFalse(r['ok']); self.assertIn(text, r['fel'])
            self.assertTrue(removed and all(n.startswith('zeus-sandlada-') for n in removed))
            s.validate_result(r)


class ProjectTestFolder(unittest.TestCase):
    """#104/#105: a project's tests are exactly zeus_tests/<slug>, the same
    folder and command in the run, the receipt and the mutants."""
    def fake(self, out, code=0):
        seen = []
        def stream(cmd, timeout, on_stop=None):
            seen.append(cmd)
            return code, out.encode(), None
        return stream, seen

    def test_the_command_runs_only_the_project_folder_and_the_receipt_names_it(self):
        stream, seen = self.fake('Ran 1 test in 0.0s\n\nOK\n')
        r = s.run_tests('/tmp', SHA, stream=stream, remove=lambda n: None, katalog='zeus_tests/bokning')
        self.assertTrue(r['ok'])
        self.assertEqual(seen[0][-7:], ['python', '-m', 'unittest', 'discover', '-v', '-s', 'zeus_tests/bokning'])
        self.assertEqual(r['katalog'], 'zeus_tests/bokning')
        self.assertEqual(r['kommando'], 'python -m unittest discover -v -s zeus_tests/bokning')
        s.validate_result(r)

    def test_zeus_builds_keep_tests_and_no_folder_field(self):
        stream, seen = self.fake('Ran 1 test in 0.0s\n\nOK\n')
        r = s.run_tests('/tmp', SHA, stream=stream, remove=lambda n: None)
        self.assertEqual(tuple(seen[0][-7:]), s.TEST_COMMAND)
        self.assertNotIn('katalog', r)

    def test_zero_tests_or_a_missing_folder_is_red_and_says_where(self):
        for out, code in (('\nRan 0 tests in 0.0s\n\nNO TESTS RAN\n', 5),
                          ("ImportError: Start directory is not importable: 'zeus_tests/bokning'\n", 1)):
            stream, _ = self.fake(out, code)
            r = s.run_tests('/tmp', SHA, stream=stream, remove=lambda n: None, katalog='zeus_tests/bokning')
            self.assertFalse(r['ok']); self.assertEqual(r['antal'], 0)
            self.assertIn('zeus_tests/bokning', r['fel'])
            s.validate_result(r)

    def test_a_failing_project_test_is_red(self):
        stream, _ = self.fake('FAIL: test_rubrik (test_sida.Sida.test_rubrik)\n\nRan 1 test in 0.0s\n\nFAILED (failures=1)\n', 1)
        r = s.run_tests('/tmp', SHA, stream=stream, remove=lambda n: None, katalog='zeus_tests/bokning')
        self.assertFalse(r['ok']); self.assertEqual(r['misslyckade'], 1)
        s.validate_result(r)

    def test_free_strings_and_other_folders_are_refused_before_any_container(self):
        for katalog in ('tests/bokning', 'zeus_tests/../tests', 'zeus_tests/bokning/x', 'zeus_tests/b',
                        'zeus_tests/-bok', 'zeus_tests/bokning; rm -rf /', 'zeus_tests', '', 'tests '):
            with self.assertRaises(s.SandladaFel, msg=katalog):
                s.run_tests('/tmp', SHA, stream=lambda *a, **k: self.fail('a container started'),
                            remove=lambda n: None, katalog=katalog)

    def test_a_receipt_whose_command_does_not_match_its_folder_is_refused(self):
        stream, _ = self.fake('Ran 1 test in 0.0s\n\nOK\n')
        r = s.run_tests('/tmp', SHA, stream=stream, remove=lambda n: None, katalog='zeus_tests/bokning')
        for change in ({'kommando': 'python -m unittest discover -v -s tests'},
                       {'katalog': 'zeus_tests/annat-projekt'}, {'katalog': 'tests'}, {'katalog': 5}):
            with self.assertRaises(s.SandladaFel, msg=change):
                s.validate_result({**r, **change})


class StreamOutput(unittest.TestCase):
    """stream_output with a real process, no Docker."""

    def test_flood_is_stopped_and_memory_stays_bounded(self):
        stopped = []
        code, tail, why = s.stream_output(
            [sys.executable, '-c', 'import sys\nwhile True: sys.stdout.write("x" * 65536)'],
            timeout=30, limit=1_000_000, tail_bytes=10_000, on_stop=lambda: stopped.append(1))
        self.assertEqual(why, 'utdata'); self.assertIsNone(code)
        self.assertLessEqual(len(tail), 10_000); self.assertEqual(stopped, [1])

    def test_timeout_is_stopped(self):
        code, tail, why = s.stream_output([sys.executable, '-c', 'import time; time.sleep(30)'], timeout=1)
        self.assertEqual(why, 'tid')

    def test_normal_output_keeps_the_end(self):
        code, tail, why = s.stream_output(
            [sys.executable, '-c', 'print("a" * 50000); print("Ran 3 tests")'], timeout=30, tail_bytes=1000)
        self.assertEqual((code, why), (0, None)); self.assertTrue(tail.rstrip().endswith(b'Ran 3 tests'))


class ValidateResult(unittest.TestCase):
    def base(self, **kw):
        d = {'schema': 1, 'ok': True, 'commit': SHA, 'kommando': 'python -m unittest', 'antal': 3, 'misslyckade': 0}
        d.update(kw)
        return d

    def test_accepts_a_valid_result_as_dict_or_json(self):
        self.assertTrue(s.validate_result(self.base())['ok'])
        self.assertTrue(s.validate_result(json.dumps(self.base()))['ok'])

    def test_size_limit_applies_to_a_dict_too(self):
        d = self.base(ok=False, misslyckade=1, utdrag=['x' * 300] * 3)
        self.assertFalse(s.validate_result(d)['ok'])
        with patch.object(s, 'MAX_RESULT_BYTES', 500):
            with self.assertRaisesRegex(s.SandladaFel, 'för stort'):
                s.validate_result(d)

    def test_numbers_must_be_finite_and_reasonable(self):
        for bad in (self.base(sekunder=float('nan')), self.base(sekunder=float('inf')), self.base(sekunder=-1),
                    self.base(antal=s.MAX_TESTS + 1)):
            with self.assertRaises(s.SandladaFel):
                s.validate_result(bad)
        with self.assertRaises(s.SandladaFel):
            s.validate_result('{"schema": 1, "ok": true, "commit": "%s", "kommando": "x", "antal": 1, "misslyckade": 0, "sekunder": NaN}' % SHA)

    def test_counts_must_agree_with_ok(self):
        for bad in (self.base(misslyckade=1), self.base(hoppade=3), self.base(antal=0), self.base(fel='x'),
                    self.base(misslyckade=4, ok=False), self.base(ok=False),
                    self.base(hoppade=1, forvantade_fel=2), self.base(forvantade_fel=3)):
            with self.assertRaises(s.SandladaFel):
                s.validate_result(bad)
        self.assertFalse(s.validate_result(self.base(ok=False, misslyckade=1))['ok'])
        self.assertFalse(s.validate_result(self.base(ok=False, fel='tidsgränsen 900 s', antal=0))['ok'])
        self.assertFalse(s.validate_result(self.base(ok=False, forvantade_fel=3))['ok'], 'red without a real test')
        self.assertTrue(s.validate_result(self.base(hoppade=1, forvantade_fel=1))['ok'])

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
