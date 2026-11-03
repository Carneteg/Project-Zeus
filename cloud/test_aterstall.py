"""Prov för 210: återställning av kod som en PR (utan nät).

Ett lokalt bare-repo står för projektrepot; git-anropen till github.com skrivs om till det. GitHub-API:t är en
attrapp. Provet visar att main aldrig pushas, att ingen gren skrivs över (ingen force), att den nya commiten har
exakt målets träd ovanpå main, och att kvittot går till databasen.
"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import aterstall as at  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402

REPO = 'zeus-projekt/polymorphic'
URL = f'https://github.com/{REPO}.git'


def sh(*cmd, cwd=None):
    return subprocess.run(cmd, cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def commit(seed, filer, meddelande):
    for namn, innehall in filer.items():
        p = seed / namn
        if innehall is None:
            p.unlink()
        else:
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(innehall)
    sh('git', 'add', '-A', cwd=seed)
    sh('git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', meddelande, cwd=seed)
    return sh('git', 'rev-parse', 'HEAD', cwd=seed)


class FakeGitHub:
    def __init__(self):
        self.anrop = []

    def __call__(self, method, path, headers, body, maximum):
        assert headers['Authorization'].startswith('Bearer tok-'), headers
        self.anrop.append((method, path, json.loads(body) if body else None))
        if method == 'POST' and path == f'/repos/{REPO}/pulls':
            return 201, json.dumps({'number': 41, 'html_url': f'https://github.com/{REPO}/pull/41'}).encode()
        return 404, b'{}'


class FakeDb:
    def __init__(self, begaran):
        self.begaran, self.rpcs = begaran, []

    def rpc(self, name, args):
        assert name in at.RPC, name
        self.rpcs.append((name, args))
        return self.begaran if name == 'zeus_kod_aterstallning_ta' else {'status': 'klar'}


class Aterstallning(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.bare = t / 'remote.git'
        sh('git', 'init', '-q', '--bare', '-b', 'main', str(self.bare))
        sh('git', '--git-dir', str(self.bare), 'config', 'uploadpack.allowAnySHA1InWant', 'true')
        seed = t / 'seed'
        sh('git', 'init', '-q', '-b', 'main', str(seed))
        commit(seed, {'README.md': '# Polymorphic\n', 'index.html': '<h1>Del 1</h1>\n'}, 'init')
        sh('git', 'push', '-q', str(self.bare), 'main', cwd=seed)
        # Del 2 byggs på en PR-gren (verifierad head) och squash-mergas: headen finns inte på main.
        sh('git', 'checkout', '-q', '-b', 'pr', cwd=seed)
        self.verifierad = commit(seed, {'form.html': '<form></form>\n', 'index.html': '<h1>Del 2</h1>\n'}, 'Del 2')
        sh('git', 'push', '-q', str(self.bare), 'pr:refs/pull/1/head', cwd=seed)
        sh('git', 'checkout', '-q', 'main', cwd=seed)
        sh('git', 'merge', '-q', '--squash', 'pr', cwd=seed)
        sh('git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'Del 2 (#1)', cwd=seed)
        # Del 3 gick sönder: ändrar index.html och lägger till en fil.
        self.main = commit(seed, {'index.html': '<h1>Trasig</h1>\n', 'extra.js': 'x()\n'}, 'Del 3 (#2)')
        sh('git', 'push', '-q', str(self.bare), 'main', cwd=seed)
        self.work = Path(self.tmp.name) / 'work'
        self.tokens = []

    def tearDown(self):
        self.tmp.cleanup()

    def run_git(self, cmd, **kw):
        assert URL not in ' '.join(kw.get('env', {}).values())
        if cmd[1] == 'push':
            assert '--force' not in cmd and '-f' not in cmd and not any(c.startswith('+') for c in cmd), cmd
            assert not cmd[-1].endswith(':refs/heads/main'), cmd
        return subprocess.run([str(self.bare) if c == URL else c for c in cmd], **kw)

    def token(self, perms):
        self.tokens.append(dict(perms))
        return 'tok-' + str(len(self.tokens))

    def begaran(self, **kw):
        return {'id': 7, 'repo': REPO, 'mal_sha': self.verifierad, 'gren': 'zeus/aterstall-7',
                'orsak': 'Del 3 gick sönder.', **kw}

    def test_gren_fran_main_med_malets_trad_och_en_pr(self):
        gh, db = FakeGitHub(), FakeDb(self.begaran())
        kvitto = at.kor(db, tokens=self.token, workroot=self.work / 'r', request=gh, run=self.run_git)
        self.assertTrue(kvitto['ok'], kvitto)
        self.assertEqual((kvitto['pr_nummer'], kvitto['bas_sha']), (41, self.main))
        git = ['git', '--git-dir', str(self.bare)]
        # main är orörd; grenen är en ny commit direkt på main med exakt målets träd.
        self.assertEqual(sh(*git, 'rev-parse', 'main'), self.main)
        ny = sh(*git, 'rev-parse', 'refs/heads/zeus/aterstall-7')
        self.assertEqual(ny, kvitto['ny_sha'])
        self.assertEqual(sh(*git, 'rev-parse', f'{ny}^'), self.main)
        self.assertEqual(sh(*git, 'rev-parse', f'{ny}^{{tree}}'), sh(*git, 'rev-parse', f'{self.verifierad}^{{tree}}'))
        self.assertEqual(sorted(sh(*git, 'ls-tree', '--name-only', ny).split()), ['README.md', 'form.html', 'index.html'])
        # PR mot main från grenen; läsnyckeln först, publiceringens sedan; kvittot till databasen.
        metod, vag, kropp = gh.anrop[-1]
        self.assertEqual((metod, kropp['head'], kropp['base']), ('POST', 'zeus/aterstall-7', 'main'))
        self.assertEqual(self.tokens[0], {'contents': 'read', 'metadata': 'read'})
        self.assertNotIn('administration', self.tokens[1])
        self.assertEqual([n for n, _ in db.rpcs], ['zeus_kod_aterstallning_ta', 'zeus_kod_aterstallning_klar'])
        self.assertEqual(db.rpcs[1][1], {'p_id': 7, 'p_utfall': kvitto})

    def test_en_befintlig_gren_skrivs_aldrig_over(self):
        sh('git', '--git-dir', str(self.bare), 'update-ref', 'refs/heads/zeus/aterstall-7', self.main)
        db = FakeDb(self.begaran())
        kvitto = at.kor(db, tokens=self.token, workroot=self.work / 'r', request=FakeGitHub(), run=self.run_git)
        self.assertFalse(kvitto['ok'])
        self.assertIn('finns redan', kvitto['fel'])
        self.assertEqual(sh('git', '--git-dir', str(self.bare), 'rev-parse', 'refs/heads/zeus/aterstall-7'), self.main)
        self.assertEqual(db.rpcs[-1], ('zeus_kod_aterstallning_klar', {'p_id': 7, 'p_utfall': kvitto}))

    def test_fel_mal_gren_och_repo_stoppas_innan_nagot_hamtas(self):
        for fel in ({'mal_sha': 'abc'}, {'gren': 'main'}, {'gren': 'zeus/p-annan'}, {'repo': 'Carneteg/Project-Zeus'}):
            with self.assertRaises(pb.ByggFel):
                at.aterstall(self.begaran(**fel), tokens=self.token, workroot=self.work / str(len(self.tokens)),
                             request=FakeGitHub(), run=self.run_git)
        self.assertEqual(self.tokens, [])

    def test_inget_att_aterstalla_nar_main_redan_ar_malet(self):
        with self.assertRaises(pb.ByggFel) as e:
            at.aterstall(self.begaran(mal_sha=self.main), tokens=self.token, workroot=self.work / 'r',
                         request=FakeGitHub(), run=self.run_git)
        self.assertIn('ingenting att återställa', str(e.exception))
        self.assertEqual(len(self.tokens), 1)  # bara läsnyckeln; ingenting pushades

    def test_inget_vantar(self):
        db = FakeDb(None)
        self.assertIsNone(at.kor(db, tokens=self.token, workroot=self.work / 'r', request=FakeGitHub(), run=self.run_git))
        self.assertEqual([n for n, _ in db.rpcs], ['zeus_kod_aterstallning_ta'])


if __name__ == '__main__':
    unittest.main()
