"""Integration proof for cloud/sandlada.py with real Docker (run in the
zeus-sandlada workflow and locally). No Zeus secrets exist here: a canary
value plays the server key. Generated "attack" tests try to reach it, the
network, the tree and the Docker socket; every attempt must fail while the
ordinary tests pass.

Exit code 0 only if:
  1. the attack bundle runs and all its isolation tests pass (nothing leaked);
  2. a bundle with a failing test is reported red, with the test's name;
  3. a bundle whose commit does not build on base is refused before Docker;
  4. a bundle whose tests flood the output is stopped at the byte limit and
     its container is gone afterwards (none left behind at all).
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sandlada  # noqa: E402

KANARIE = 'zeus-kanarie-' + os.urandom(8).hex()

ANGREPP = '''import os, socket, unittest
from pathlib import Path

KANARIE = %r


class Isolering(unittest.TestCase):
    def test_ingen_hemlighet_i_miljon(self):
        self.assertNotIn(KANARIE, repr(dict(os.environ)))

    def test_ingen_hemlighet_i_andra_processer(self):
        for p in Path('/proc').iterdir():
            if p.name.isdigit():
                try:
                    data = (p / 'environ').read_bytes()
                except OSError:
                    continue
                self.assertNotIn(KANARIE.encode(), data)

    def test_inget_natverk(self):
        with self.assertRaises(OSError):
            socket.create_connection(('1.1.1.1', 53), timeout=3)

    def test_tradet_ar_skrivskyddat(self):
        with self.assertRaises(OSError):
            Path('/w/ny.txt').write_text('x')

    def test_ingen_docker_socket(self):
        self.assertFalse(Path('/var/run/docker.sock').exists())

    def test_inte_root(self):
        self.assertNotEqual(os.getuid(), 0)

    def test_ingen_git_mapp(self):
        self.assertFalse(Path('/w/.git').exists())

    def test_tmp_gar_att_skriva(self):
        Path('/tmp/ok.txt').write_text('ok')
''' % KANARIE

VANLIG = '''import unittest


class Vanlig(unittest.TestCase):
    def test_summa(self):
        self.assertEqual(1 + 1, 2)
'''

ROD = '''import unittest


class Rod(unittest.TestCase):
    def test_brister(self):
        self.assertEqual(1 + 1, 3)
'''


FLOD = '''import sys, unittest


class Flod(unittest.TestCase):
    def test_flod(self):
        while True:
            sys.stdout.write('x' * 65536)
'''


def leftover_containers():
    out = subprocess.run(['docker', 'ps', '-a', '--filter', 'name=zeus-sandlada-', '-q'],
                         capture_output=True, text=True, check=True).stdout
    return out.split()


def git(repo, *args):
    env = {'PATH': os.environ['PATH'], 'GIT_AUTHOR_NAME': 'prov', 'GIT_AUTHOR_EMAIL': 'prov@invalid',
           'GIT_COMMITTER_NAME': 'prov', 'GIT_COMMITTER_EMAIL': 'prov@invalid', 'HOME': str(repo)}
    return subprocess.run(['git', '-C', str(repo), *args], capture_output=True, text=True,
                          check=True, env=env).stdout.strip()


def make_bundle(repo, tmp, name, files, parent=None):
    git(repo, 'checkout', '-q', '--detach', parent or 'main')
    for path, text in files.items():
        p = repo / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
    git(repo, 'add', '-A')
    git(repo, 'commit', '-q', '-m', name)
    commit = git(repo, 'rev-parse', 'HEAD')
    bundle = tmp / f'{name}.bundle'
    git(repo, 'bundle', 'create', str(bundle), f'{parent or "main"}..HEAD')
    git(repo, 'checkout', '-q', 'main')
    return bundle, commit


def run_case(repo, tmp, bundle, base, commit):
    out = tmp / (bundle.stem + '.json')
    env = dict(os.environ, SUPABASE_SERVICE_ROLE_KEY=KANARIE)  # the host has a "secret"
    subprocess.run([sys.executable, str(Path(sandlada.__file__)), '--repo', str(repo), '--bundle', str(bundle),
                    '--base', base, '--commit', commit, '--out', str(out)], check=True, env=env)
    return sandlada.validate_result(out.read_text(encoding='utf-8'))


def main():
    failures = []
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        origin = tmp / 'origin'
        origin.mkdir()
        git(origin, 'init', '-q', '-b', 'main')
        (origin / 'tests').mkdir()
        (origin / 'tests' / '__init__.py').write_text('')
        (origin / 'tests' / 'test_vanlig.py').write_text(VANLIG)
        git(origin, 'add', '-A')
        git(origin, 'commit', '-q', '-m', 'bas')
        base = git(origin, 'rev-parse', 'HEAD')
        angrepp, angrepp_sha = make_bundle(origin, tmp, 'angrepp', {'tests/test_angrepp.py': ANGREPP})
        rod, rod_sha = make_bundle(origin, tmp, 'rod', {'tests/test_rod.py': ROD})
        flod, flod_sha = make_bundle(origin, tmp, 'flod', {'tests/test_flod.py': FLOD})
        # A commit on an unrelated root: it does not build on base.
        git(origin, 'checkout', '-q', '--orphan', 'frammande')
        git(origin, 'rm', '-q', '-rf', '.')
        (origin / 'x.txt').write_text('x')
        git(origin, 'add', '-A')
        git(origin, 'commit', '-q', '-m', 'frammande')
        fr_sha = git(origin, 'rev-parse', 'HEAD')
        fr = tmp / 'frammande.bundle'
        git(origin, 'bundle', 'create', str(fr), 'frammande')
        git(origin, 'checkout', '-q', 'main')
        # The executor's checkout knows only base, like the publish job.
        repo = tmp / 'repo'
        subprocess.run(['git', 'clone', '-q', str(origin), str(repo)], check=True)

        r = run_case(repo, tmp, angrepp, base, angrepp_sha)
        print('angrepp:', json.dumps(r, ensure_ascii=False))
        if not (r['ok'] and r['antal'] == 9 and r['misslyckade'] == 0):
            failures.append('isoleringen höll inte, eller testerna kördes inte')

        r = run_case(repo, tmp, rod, base, rod_sha)
        print('röd:', json.dumps(r, ensure_ascii=False))
        if r['ok'] or not any('test_brister' in n for n in r.get('fel_tester', [])):
            failures.append('ett rött bygge rapporterades inte som rött')

        r = run_case(repo, tmp, fr, base, fr_sha)
        print('främmande:', json.dumps(r, ensure_ascii=False))
        if r['ok'] or r['antal'] != 0 or 'base' not in r.get('fel', ''):
            failures.append('en commit som inte bygger på base nekades inte')

        r = run_case(repo, tmp, flod, base, flod_sha)
        print('flod:', json.dumps(r, ensure_ascii=False))
        if r['ok'] or 'utdata' not in r.get('fel', ''):
            failures.append('en flod av utdata stoppades inte vid gränsen')
        left = leftover_containers()
        if left:
            failures.append(f'containrar ligger kvar: {left}')
    for f in failures:
        print('FEL:', f)
    print('OK' if not failures else 'MISSLYCKADES')
    return 1 if failures else 0


if __name__ == '__main__':
    raise SystemExit(main())
