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
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import aterstall as at  # noqa: E402
from cloud import github_app  # noqa: E402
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


class FakeClient:
    """Supabase-klienten som main ser: rpc(...).execute().data och table(...).select().eq().execute().data."""

    def __init__(self, begaran, org='zeus-projekt'):
        self.begaran, self.org, self.rpcs = begaran, org, []

    class _Q:
        def __init__(self, data):
            self.data = data

        def select(self, *a):
            return self

        def eq(self, *a):
            return self

        def execute(self):
            return self

    def table(self, name):
        assert name == 'zeus_installningar', name
        return self._Q([{'varde': self.org}])

    def rpc(self, name, args):
        self.rpcs.append((name, args))
        return self._Q(self.begaran if name == 'zeus_kod_aterstallning_ta' else {'status': 'klar'})


class Main(unittest.TestCase):
    # Samma lokala projektrepo och attrapper som ovan, utan att köra om de proven.
    setUp, tearDown, run_git, token, begaran = (Aterstallning.setUp, Aterstallning.tearDown, Aterstallning.run_git,
                                                Aterstallning.token, Aterstallning.begaran)
    ENV = {'SUPABASE_URL': 'https://x', 'SUPABASE_SERVICE_ROLE_KEY': 'k', 'ZEUS_BYGGARE_APP_ID': '1',
           'ZEUS_BYGGARE_APP_KEY': 'nyckel'}

    def app_token(self, org, app_id, key, *, permissions, repositories):
        self.assertEqual((org, app_id, key, repositories), ('zeus-projekt', '1', 'nyckel', ['polymorphic']))
        return self.token(permissions)

    def kor_main(self, c, token=None, gh=None):
        with mock.patch.object(at.github_app, 'installation_token', token or self.app_token):
            return at.main(self.ENV, make_client=lambda: c, request=gh or FakeGitHub(), run=self.run_git)

    def klar(self, c):
        return [a for n, a in c.rpcs if n == 'zeus_kod_aterstallning_klar']

    def test_inget_vantar(self):
        c = FakeClient(None)
        self.assertEqual(self.kor_main(c), 0)
        self.assertEqual([n for n, _ in c.rpcs], ['zeus_kod_aterstallning_ta'])
        self.assertEqual(self.tokens, [])

    def test_repo_utanfor_org_ger_kvitto_utan_nycklar(self):
        for repo in ('annan-org/polymorphic', 'Carneteg/Project-Zeus', 'zeus-projekt/Polymorphic',
                     'zeus-projekt/polymorphic\n', 'zeus-projekt/a/b', None):
            with self.subTest(repo=repo):
                c = FakeClient(self.begaran(repo=repo))
                self.assertEqual(self.kor_main(c), 1)
                (kvitto,) = self.klar(c)
                self.assertEqual(kvitto['p_id'], 7)
                self.assertFalse(kvitto['p_utfall']['ok'])
                self.assertIn('<org>/<slug>', kvitto['p_utfall']['fel'])
        self.assertEqual(self.tokens, [])

    def test_utan_organisation_tas_ingen_begaran(self):
        for org in ('', 'Carneteg', None):
            c = FakeClient(self.begaran(), org=org)
            self.assertEqual(self.kor_main(c), 1)
            self.assertEqual(c.rpcs, [])

    def test_nyckelfel_ger_kvitto(self):
        def trasig(*a, **k):
            raise github_app.AppTokenError('installation')
        c = FakeClient(self.begaran())
        self.assertEqual(self.kor_main(c, token=trasig), 1)
        (kvitto,) = self.klar(c)
        self.assertEqual(kvitto['p_utfall'], {'ok': False, 'fel': 'appens nyckel kunde inte hämtas (installation)'})

    def test_oväntat_fel_ger_kvitto_utan_detaljer(self):
        def trasig(*a, **k):
            raise RuntimeError('hemlig detalj nyckel')
        c = FakeClient(self.begaran())
        self.assertEqual(self.kor_main(c, token=trasig), 1)
        (kvitto,) = self.klar(c)
        self.assertEqual(kvitto['p_utfall'], {'ok': False, 'fel': 'oväntat fel i återställningen: RuntimeError'})

    def test_lyckad_aterstallning_ger_kvitto_ok(self):
        c, gh = FakeClient(self.begaran()), FakeGitHub()
        self.assertEqual(self.kor_main(c, gh=gh), 0)
        (kvitto,) = self.klar(c)
        utfall = kvitto['p_utfall']
        self.assertTrue(utfall['ok'], utfall)
        self.assertEqual((kvitto['p_id'], utfall['pr_nummer'], utfall['bas_sha']), (7, 41, self.main))
        self.assertEqual(utfall['pr_url'], f'https://github.com/{REPO}/pull/41')
        ny = sh('git', '--git-dir', str(self.bare), 'rev-parse', 'refs/heads/zeus/aterstall-7')
        self.assertEqual(utfall['ny_sha'], ny)
        self.assertEqual(self.tokens[0], dict(github_app.BUILD_READ_PERMISSIONS))
        self.assertEqual(self.tokens[1], dict(github_app.PUBLISH_PERMISSIONS))


class Workflowet(unittest.TestCase):
    def test_grindar_i_flodet(self):
        src = (ROOT / '.github' / 'workflows' / 'zeus-aterstall.yml').read_text()
        self.assertIn("cron: '*/15 * * * *'", src)
        self.assertIn('workflow_dispatch:', src)
        self.assertIn("github.ref == 'refs/heads/main' && github.run_attempt == 1", src)
        self.assertIn('group: zeus-aterstall\n  cancel-in-progress: false', src)
        self.assertIn('    environment: zeus-cloud\n', src)
        self.assertIn('timeout-minutes: 15', src)
        self.assertIn('persist-credentials: false', src)
        self.assertIn('permissions:\n  contents: read\n', src)
        bygge = (ROOT / '.github' / 'workflows' / 'zeus-project-build.yml').read_text()
        uses = [ln.strip() for ln in src.splitlines() if 'uses:' in ln]
        self.assertEqual(uses, [ln.strip() for ln in bygge.splitlines() if 'uses:' in ln])
        for line in uses:
            self.assertRegex(line, r'@[0-9a-f]{40}$')
        # Proven körs före nycklarna; nycklarna finns bara i sista steget.
        steg = src.split('      - ')
        med = [s for s in steg if 'secrets.' in s]
        self.assertEqual(len(med), 1)
        self.assertTrue(med[0].startswith('name: Take and run the next restore request'))
        self.assertIn('run: python cloud/aterstall.py', med[0])
        self.assertLess(src.index('python -m unittest cloud.test_aterstall -v'), src.index('secrets.'))


if __name__ == '__main__':
    unittest.main()
