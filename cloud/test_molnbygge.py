"""Step 3: the agent job parks the build (cloud/molnbygge.py) and the test
job tests it (cloud/molnbygge_test.py). Real git repositories and bundles;
the database and the container are stand-ins."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import molnbygge as mb  # noqa: E402
import molnbygge_test as mt  # noqa: E402
import sandlada  # noqa: E402

TASK = '12345678-1234-1234-1234-123456789abc'
RUN = {'GITHUB_RUN_ID': '4242', 'GITHUB_RUN_ATTEMPT': '2'}


def git(repo, *args):
    env = {'PATH': os.environ['PATH'], 'GIT_AUTHOR_NAME': 't', 'GIT_AUTHOR_EMAIL': 't@invalid',
           'GIT_COMMITTER_NAME': 't', 'GIT_COMMITTER_EMAIL': 't@invalid', 'HOME': str(repo), **sandlada.GIT_NO_AUTO}
    return subprocess.run(['git', '-C', str(repo), *args], capture_output=True, text=True, check=True,
                          env=env).stdout.strip()


class Lev:
    """The worker's Leverans/ProjektLeverans, as far as the parking uses it."""

    def __init__(self, repo, slug=None, kontroll=None):
        self.dir, self.slug, self._kontroll = repo, slug, kontroll
        self.base = git(repo, 'rev-parse', 'HEAD')
        self.files = {}

    def commit(self):
        if not self.files:
            return None
        for k, v in self.files.items():
            p = self.dir / k; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(v)
        git(self.dir, 'add', '-A'); git(self.dir, 'commit', '-q', '-m', 'bygge')
        return git(self.dir, 'rev-parse', 'HEAD'), sorted(self.files)

    def kontroll(self):
        return self._kontroll or {'ok': True, 'fel': []}


class Rpc:
    def __init__(self, data=None, error=None):
        self.calls, self.data, self.error = [], data, error

    def rpc(self, name, args):
        self.calls.append((name, args))
        outer = self

        class Q:
            def execute(self):
                if outer.error:
                    raise outer.error
                return type('R', (), {'data': outer.data if outer.data is not None else
                                      {'id': 'lage-1', 'steg': 'parkerad', 'ny': True}})()
        return Q()


def godkand(lev, sha, files, tester):
    godkand.seen = tester
    return {'granskning_id': 'g1', 'utlatande': 'godkann', 'godkand': True}


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        t = Path(self.tmp.name)
        self.origin = t / 'origin'; self.origin.mkdir()
        git(self.origin, 'init', '-q', '-b', 'main')
        (self.origin / 'README.md').write_text('bas\n')
        git(self.origin, 'add', '-A'); git(self.origin, 'commit', '-q', '-m', 'bas')
        self.repo = t / 'repo'
        subprocess.run(['git', 'clone', '-q', str(self.origin), str(self.repo)], check=True,
                       env={**os.environ, **sandlada.GIT_NO_AUTO})
        self.ut = t / 'ut'
        self.t = t


class RunIdentity(unittest.TestCase):
    def test_only_github_run_variables_in_range(self):
        self.assertEqual(mb.run_identity(RUN), (4242, 2))
        for bad in ({}, {'GITHUB_RUN_ID': '0', 'GITHUB_RUN_ATTEMPT': '1'}, {'GITHUB_RUN_ID': '1', 'GITHUB_RUN_ATTEMPT': '101'},
                    {'GITHUB_RUN_ID': '-1', 'GITHUB_RUN_ATTEMPT': '1'}, {'GITHUB_RUN_ID': '1e3', 'GITHUB_RUN_ATTEMPT': '1'}):
            with self.assertRaises(mb.MolnbyggeFel):
                mb.run_identity(bad)


class Parkera(Base):
    def test_parks_exactly_the_commit_with_its_sha256_and_writes_the_manifest_last(self):
        lev = Lev(self.repo); lev.files = {'app.py': 'x = 1\n'}
        c = Rpc()
        svar, data = mb.parkera(c, {'id': TASK}, 'w1', lev, godkand, self.ut, RUN)
        sha = git(self.repo, 'rev-parse', 'HEAD')
        bundle = self.ut / mb.BUNDLE
        digest = hashlib.sha256(bundle.read_bytes()).hexdigest()
        self.assertEqual(c.calls, [('zeus_moln_bygge_parkera', {
            'p_task': TASK, 'p_worker': 'w1', 'p_run_id': 4242, 'p_run_attempt': 2, 'p_paket_sha256': digest,
            'p_bas_sha': lev.base, 'p_commit_sha': sha, 'p_minuter': mb.PARK_MINUTES})])
        self.assertEqual(json.loads((self.ut / mb.MANIFEST).read_text()), data)
        self.assertEqual(data, {'schema': 1, 'task_id': TASK, 'run_id': 4242, 'run_attempt': 2, 'bas_sha': lev.base,
                                'commit_sha': sha, 'paket_sha256': digest, 'typ': 'zeus'})
        heads = git(self.origin, 'bundle', 'list-heads', str(bundle)).splitlines()
        self.assertEqual(len(heads), 1); self.assertTrue(heads[0].startswith(sha))
        self.assertNotIn('zeus-moln', git(self.repo, 'for-each-ref'), 'the temporary ref is gone')
        self.assertIsNone(godkand.seen['ok'], 'the reviewer is told the tests have not run yet')

    def test_project_carries_the_trusted_folder_and_its_static_check(self):
        lev = Lev(self.repo, slug='bokning'); lev.files = {'bokning/index.html': '<h1>x</h1>'}
        _, data = mb.parkera(Rpc(), {'id': TASK}, 'w1', lev, godkand, self.ut, RUN)
        self.assertEqual((data['typ'], data['projekt_slug']), ('projekt', 'bokning'))
        lev = Lev(self.repo, slug='bokning', kontroll={'ok': False, 'fel': ['bokning/a.js innehåller något som liknar en nyckel']})
        lev.files = {'bokning/a.js': 'x'}
        with self.assertRaisesRegex(mb.MolnbyggeFel, 'liknar en nyckel'):
            mb.parkera(Rpc(), {'id': TASK}, 'w1', lev, godkand, self.t / 'ut2', RUN)
        self.assertFalse((self.t / 'ut2').exists())

    def test_nothing_is_parked_or_written_without_an_approved_review(self):
        for gr in (lambda *a: {'utlatande': 'godkann', 'godkand': False}, lambda *a: {'utlatande': 'godkann'},
                   lambda *a: None, None):
            lev = Lev(self.repo); lev.files = {f'f{id(gr)}.py': 'x'}
            c = Rpc()
            with self.assertRaisesRegex(mb.MolnbyggeFel, 'granskningen'):
                mb.parkera(c, {'id': TASK}, 'w1', lev, gr, self.ut, RUN)
            self.assertEqual(c.calls, [])
            self.assertFalse((self.ut / mb.MANIFEST).exists())

    def test_no_change_or_no_run_identity_parks_nothing(self):
        with self.assertRaisesRegex(mb.MolnbyggeFel, 'inga filer'):
            mb.parkera(Rpc(), {'id': TASK}, 'w1', Lev(self.repo), godkand, self.ut, RUN)
        lev = Lev(self.repo); lev.files = {'a.py': 'x'}
        with self.assertRaisesRegex(mb.MolnbyggeFel, 'run_id'):
            mb.parkera(Rpc(), {'id': TASK}, 'w1', lev, godkand, self.ut, {})

    def test_a_refused_parking_leaves_no_artifact(self):
        for c in (Rpc(error=RuntimeError('zeus_spärr: bara ett pågående bygge')), Rpc(data={})):
            lev = Lev(self.repo); lev.files = {f'b{id(c)}.py': 'x'}
            with self.assertRaisesRegex(mb.MolnbyggeFel, 'parkeringen'):
                mb.parkera(c, {'id': TASK}, 'w1', lev, godkand, self.ut, RUN)
            self.assertFalse((self.ut / mb.BUNDLE).exists())
            self.assertFalse((self.ut / mb.MANIFEST).exists())

    def test_leverera_raises_the_parked_signal_and_refuses_another_task(self):
        class Parkerat(Exception):
            pass
        fn = mb.leverera(Rpc(), {'id': TASK}, 'w1', self.ut, env=RUN, parkerad_exc=Parkerat)
        lev = Lev(self.repo); lev.files = {'a.py': 'x'}
        with self.assertRaisesRegex(Parkerat, 'Molnbygge: parkerat'):
            fn(Rpc(), TASK, lev, granskare=godkand)
        with self.assertRaisesRegex(mb.MolnbyggeFel, 'annat uppdrag'):
            fn(Rpc(), '00000000-0000-0000-0000-000000000000', lev, granskare=godkand)


GRON = {'schema': 1, 'ok': True, 'kommando': 'python -m unittest discover', 'antal': 3, 'misslyckade': 0}


class TestJob(Base):
    def park(self, files=None):
        lev = Lev(self.repo); lev.files = files or {'app.py': 'x = 1\n', 'tests/__init__.py': ''}
        _, data = mb.parkera(Rpc(), {'id': TASK}, 'w1', lev, godkand, self.ut, RUN)
        return data

    def test_tests_the_parked_commit_from_a_checkout_that_knows_only_base(self):
        data = self.park()
        seen = {}

        def run_tests(tree, commit, image=None, katalog='saknas'):
            seen['files'] = sorted(p.relative_to(tree).as_posix() for p in Path(tree).rglob('*') if p.is_file())
            seen['katalog'] = katalog
            return {**GRON, 'commit': commit}
        with patch.object(mt.sandlada, 'run_tests', side_effect=run_tests):
            result, granskad = mt.run(self.origin, self.ut, self.t / 'res')
        self.assertTrue(result['ok']); self.assertEqual(result['commit'], data['commit_sha'])
        self.assertEqual(seen['files'], ['README.md', 'app.py', 'tests/__init__.py'])
        self.assertIsNone(seen['katalog'], 'a Zeus build keeps tests/')
        self.assertEqual(json.loads((self.t / 'res' / 'test-resultat.json').read_text()), result)
        self.assertEqual(granskad, {})

    def test_a_tampered_or_missing_artifact_is_red_with_a_reason(self):
        data = self.park()
        bad = dict(data, commit_sha='f' * 40)
        (self.ut / mb.MANIFEST).write_text(json.dumps(bad))
        result, _ = mt.run(self.origin, self.ut, self.t / 'res')
        self.assertFalse(result['ok']); self.assertTrue(result.get('fel'))
        (self.ut / mb.MANIFEST).write_text('{"schema": 1, "bas_sha": "HEAD"}')
        result, _ = mt.run(self.origin, self.ut, self.t / 'res')
        self.assertFalse(result['ok']); self.assertIn('ogiltig', result['fel'])
        (self.ut / mb.MANIFEST).write_text('x' * 5000)
        result, _ = mt.run(self.origin, self.ut, self.t / 'res')
        self.assertIn('för stort', result['fel'])
        (self.ut / mb.MANIFEST).unlink()
        result, _ = mt.run(self.origin, self.ut, self.t / 'res')
        self.assertFalse(result['ok'])

    def test_mutation_only_after_green_and_the_visual_check_for_a_project(self):
        lev = Lev(self.repo, slug='bokning'); lev.files = {'bokning/index.html': '<h1>x</h1>'}
        mb.parkera(Rpc(), {'id': TASK}, 'w1', lev, godkand, self.ut, RUN)
        mut = {'antal': 1, 'korda': 1, 'dodade': 1, 'overlevande': [], 'ej_korda': 0,
               'mutanter': [{'fil': 'a.py', 'rad': 1, 'typ': 'retur', 'beskrivning': 'x', 'utfall': 'dodad'}], 'ok': True}
        vis = {'ok': True}
        seen = []

        def gron(t, c, image=None, katalog=None):
            seen.append(katalog)
            return {**GRON, 'commit': c, 'katalog': katalog, 'kommando': ' '.join(mt.sandlada.test_command(katalog))}
        with patch.object(mt.sandlada, 'run_tests', side_effect=gron), \
             patch.object(mt.granskning, 'run_mutations', return_value=mut) as rm, \
             patch.object(mt.granskning, 'run_visual', return_value=vis) as rv:
            result, granskad = mt.run(self.origin, self.ut, self.t / 'res', mutanter=3)
        self.assertEqual(granskad, {'mutation': mut, 'visuell': vis})
        self.assertEqual(rv.call_args[0][1], 'bokning')
        # #104/#105: the project's derived test folder, the same for the tests and the mutants.
        self.assertEqual(seen, ['zeus_tests/bokning'])
        self.assertEqual(rm.call_args.kwargs['katalog'], 'zeus_tests/bokning')
        self.assertEqual(result['katalog'], 'zeus_tests/bokning')
        self.assertEqual(result['kommando'], 'python -m unittest discover -v -s zeus_tests/bokning')
        with patch.object(mt.sandlada, 'run_tests', side_effect=lambda t, c, image=None, katalog=None: {
                **GRON, 'commit': c, 'ok': False, 'misslyckade': 1, 'fel_tester': ['t']}), \
             patch.object(mt.granskning, 'run_mutations') as rm, \
             patch.object(mt.granskning, 'run_visual', return_value=vis):
            mt.run(self.origin, self.ut, self.t / 'res2', mutanter=3)
        self.assertFalse(rm.called, 'no mutants for red tests')

    def test_a_project_manifest_with_a_bad_slug_or_tampered_commit_is_red_and_names_its_folder(self):
        lev = Lev(self.repo, slug='bokning'); lev.files = {'bokning/index.html': '<h1>x</h1>'}
        _, data = mb.parkera(Rpc(), {'id': TASK}, 'w1', lev, godkand, self.ut, RUN)
        for slug in ('-bokning', 'bokning-', '../x', 'zeus_tests'):
            (self.ut / mb.MANIFEST).write_text(json.dumps(dict(data, projekt_slug=slug)))
            with patch.object(mt.sandlada, 'run_tests') as rt:
                result, _ = mt.run(self.origin, self.ut, self.t / 'res')
            self.assertFalse(result['ok']); self.assertIn('projektmapp', result['fel'])
            self.assertFalse(rt.called, slug)
            self.assertNotIn('katalog', result)
        (self.ut / mb.MANIFEST).write_text(json.dumps(dict(data, commit_sha='f' * 40)))
        result, _ = mt.run(self.origin, self.ut, self.t / 'res')
        self.assertFalse(result['ok'])
        self.assertEqual(result['katalog'], 'zeus_tests/bokning')
        self.assertEqual(result['kommando'], 'python -m unittest discover -v -s zeus_tests/bokning')


if __name__ == '__main__':
    unittest.main()
