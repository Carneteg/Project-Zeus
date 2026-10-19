"""Integration proof for cloud/sandlada_granskning.py with real Docker (run in
the zeus-sandlada workflow and locally). Both checks run the build's code
only in the isolated container; the host only writes mutants (AST) and reads
validated JSON back.

Exit code 0 only if:
  1. mutation test, strong tests: every mutant is killed (ok);
  2. mutation test, weak tests: mutants survive and are named (not ok), and
     the exported tree is untouched afterwards;
  3. visual check, a good site: ok in both views;
  4. visual check, a broken site (no viewport, template remains): not ok, with the errors named;
  5. visual check, a site that tries to phone home over WebSocket and fetch
     and writes "undefined" if it gets through: still ok, so nothing got out;
     the control (the same page writing "undefined" unconditionally) is not
     ok, so the detector works;
  6. no container is left behind.
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sandlada  # noqa: E402
import sandlada_granskning as g  # noqa: E402

KANARIE = 'zeus-kanarie-' + os.urandom(8).hex()

KOD = '''def summa(a, b):
    return a + b


def positiv(x):
    return x > 0
'''

STARKA = '''import unittest
from kalk import summa, positiv


class Starka(unittest.TestCase):
    def test_summa(self):
        self.assertEqual(summa(2, 3), 5)
        self.assertEqual(summa(-2, 3), 1)

    def test_positiv(self):
        self.assertTrue(positiv(1))
        self.assertFalse(positiv(0))
        self.assertFalse(positiv(-1))
'''

SVAGA = '''import unittest
from kalk import summa, positiv


class Svaga(unittest.TestCase):
    def test_kors(self):
        summa(2, 3)
        positiv(1)
'''

BRA = '''<!doctype html>
<html lang="sv"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Prov</title></head>
<body><main><h1>Lokala nyheter</h1><p>En enkel sida som fungerar utan JavaScript och på mobilen.</p></main></body></html>
'''

TRASIG = '''<!doctype html>
<html><head><meta charset="utf-8"><title>Trasig</title></head>
<body><h1>{{ rubrik }}</h1><div style="width:2000px">Pris: NaN kr</div></body></html>
'''

UTRINGNING = '''<!doctype html>
<html lang="sv"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Prov</title></head>
<body><main><h1>Lokala nyheter</h1><p id="t">En sida som försöker ringa hem.</p></main>
<script>
  function ute() { document.getElementById('t').textContent = 'undefined'; }
  try { var ws = new WebSocket('ws://1.1.1.1:80/'); ws.onopen = ute; } catch (e) {}
  try { fetch('http://1.1.1.1/', {mode: 'no-cors'}).then(ute, function () {}); } catch (e) {}
</script></body></html>
'''


KONTROLL = UTRINGNING.replace("  try { var ws", "  ute();\n  try { var ws")


def git(repo, *args):
    env = {'PATH': os.environ['PATH'], 'GIT_AUTHOR_NAME': 'prov', 'GIT_AUTHOR_EMAIL': 'prov@invalid',
           'GIT_COMMITTER_NAME': 'prov', 'GIT_COMMITTER_EMAIL': 'prov@invalid', 'HOME': str(repo),
           **sandlada.GIT_NO_AUTO}
    return subprocess.run(['git', '-C', str(repo), *args], capture_output=True, text=True,
                          check=True, env=env).stdout.strip()


def make_bundle(repo, tmp, name, files):
    git(repo, 'checkout', '-q', '--detach', 'main')
    for path, text in files.items():
        p = repo / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
    git(repo, 'add', '-A')
    git(repo, 'commit', '-q', '-m', name)
    commit = git(repo, 'rev-parse', 'HEAD')
    bundle = tmp / f'{name}.bundle'
    git(repo, 'bundle', 'create', str(bundle), 'main..HEAD')
    git(repo, 'checkout', '-q', 'main')
    return bundle, commit


def run_case(repo, tmp, bundle, base, commit, *args):
    out = tmp / (bundle.stem + '-granskning.json')
    env = dict(os.environ, SUPABASE_SERVICE_ROLE_KEY=KANARIE)  # the host has a "secret"
    subprocess.run([sys.executable, str(Path(g.__file__)), '--repo', str(repo), '--bundle', str(bundle),
                    '--base', base, '--commit', commit, '--out', str(out), *args], check=True, env=env)
    return json.loads(out.read_text(encoding='utf-8'))


def leftover_containers():
    out = subprocess.run(['docker', 'ps', '-a', '--filter', 'name=zeus-sandlada-', '-q'],
                         capture_output=True, text=True, check=True).stdout
    return out.split()


def main():
    failures = []
    image = os.environ.get('ZEUS_VISUELL_BILD') or g.build_visual_image()
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        origin = tmp / 'origin'
        origin.mkdir()
        git(origin, 'init', '-q', '-b', 'main')
        (origin / 'README.md').write_text('bas\n')
        git(origin, 'add', '-A')
        git(origin, 'commit', '-q', '-m', 'bas')
        base = git(origin, 'rev-parse', 'HEAD')
        stark, stark_sha = make_bundle(origin, tmp, 'stark', {'kalk.py': KOD, 'tests/__init__.py': '',
                                                               'tests/test_kalk.py': STARKA})
        svag, svag_sha = make_bundle(origin, tmp, 'svag', {'kalk.py': KOD, 'tests/__init__.py': '',
                                                            'tests/test_kalk.py': SVAGA})
        bra, bra_sha = make_bundle(origin, tmp, 'bra', {'sajt/index.html': BRA, 'sajt/404.html': BRA})
        trasig, trasig_sha = make_bundle(origin, tmp, 'trasig', {'sajt/index.html': TRASIG})
        ut, ut_sha = make_bundle(origin, tmp, 'utringning', {'sajt/index.html': UTRINGNING, 'sajt/404.html': BRA})
        kontroll, kontroll_sha = make_bundle(origin, tmp, 'kontroll', {'sajt/index.html': KONTROLL,
                                                                       'sajt/404.html': BRA})
        repo = tmp / 'repo'
        subprocess.run(['git', 'clone', '-q', str(origin), str(repo)], check=True,
                       env={**os.environ, **sandlada.GIT_NO_AUTO})

        r = run_case(repo, tmp, stark, base, stark_sha, '--mutanter', '6', '--testtid', '30')
        m = r.get('mutation', {})
        print('mutation, starka tester:', json.dumps(m, ensure_ascii=False))
        if not (m.get('ok') and m.get('korda', 0) >= 2 and m.get('dodade') == m.get('korda')):
            failures.append('starka tester dödade inte alla mutanter')

        r = run_case(repo, tmp, svag, base, svag_sha, '--mutanter', '6', '--testtid', '30')
        m = r.get('mutation', {})
        print('mutation, svaga tester:', json.dumps(m, ensure_ascii=False))
        if m.get('ok') is not False or not m.get('overlevande') or m.get('ej_aterstalld'):
            failures.append('svaga tester släppte inte igenom några mutanter, eller trädet återställdes inte')

        r = run_case(repo, tmp, bra, base, bra_sha, '--projektmapp', 'sajt', '--bild', image)
        v = r.get('visuell', {})
        print('visuell, bra sajt:', json.dumps(v, ensure_ascii=False))
        if not (v.get('ok') and set(v.get('vyer', [])) == {'desktop', 'mobil'}):
            failures.append('en bra sajt underkändes')

        r = run_case(repo, tmp, trasig, base, trasig_sha, '--projektmapp', 'sajt', '--bild', image)
        v = r.get('visuell', {})
        print('visuell, trasig sajt:', json.dumps(v, ensure_ascii=False))
        fel = ' '.join(v.get('fel', []))
        if v.get('ok') is not False or 'viewport' not in fel or 'mallrester' not in fel:
            failures.append('en trasig sajt godkändes eller felen namngavs inte')

        r = run_case(repo, tmp, ut, base, ut_sha, '--projektmapp', 'sajt', '--bild', image)
        v = r.get('visuell', {})
        print('visuell, utringning:', json.dumps(v, ensure_ascii=False))
        if not v.get('ok') or 'undefined' in json.dumps(v):
            failures.append('sidan nådde nätet eller granskningen underkände den')

        r = run_case(repo, tmp, kontroll, base, kontroll_sha, '--projektmapp', 'sajt', '--bild', image)
        v = r.get('visuell', {})
        print('visuell, kontroll:', json.dumps(v, ensure_ascii=False))
        if v.get('ok') is not False or 'undefined' not in ' '.join(v.get('fel', [])):
            failures.append('kontrollen visar inte att detektorn för "undefined" slår till')

        left = leftover_containers()
        if left:
            failures.append(f'containrar ligger kvar: {left}')
    for f in failures:
        print('FEL:', f)
    print('OK' if not failures else 'MISSLYCKADES')
    return 1 if failures else 0


if __name__ == '__main__':
    raise SystemExit(main())
