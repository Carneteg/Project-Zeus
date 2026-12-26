"""240: byggvägen för ett importerat repo (237), utan nät.

Ett lokalt bare-repo står för det importerade repot (Carneteg/Mingle); git-anropen till github.com skrivs om till
det. GitHub-API:t, appens nycklar och växeln är attrappar. Provet gäller: nyckeln och repot, standardgrenen,
grenen zeus/<order>, ingen automatisk merge, skyddade sökvägar, ingen CI (aldrig grönt), ORDER.md som i basen,
inga Zeus-filer i repot och byggarens avsnitt för ett befintligt projekt.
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
from cloud import github_app  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import projektpr as pp  # noqa: E402
from cloud.test_projektbygge import FakeVaxel, order, tool, journal as _journal_anrop  # noqa: E402
from cloud.test_projektpr import FakeDb, sh  # noqa: E402

REPO = 'Carneteg/Mingle'
URL = f'https://github.com/{REPO}.git'
KEY = '-----BEGIN PRIVATE KEY-----\nMIIBVQ\n-----END PRIVATE KEY-----\n'


def imp(**kw):
    i = {'repo': REPO, 'las_forst': ['AGENTS.md', 'docs/IMPLEMENTATION_STATUS.md'],
         'skyddade_sokvagar': ['supabase/migrations/', 'eas.json'],
         'citat': [{'sokvag': 'docs/IMPLEMENTATION_STATUS.md', 'citat': 'Pilot is live with real users'}],
         'malprofil': {'version': 1, 'profil': {'intaktsmodell': {'vem_betalar': 'Arrangörer', 'for_vad': 'Synlighet'},
                                                'malkund': 'Unga vuxna i Stockholm', 'aldrig': ['En betalvägg']},
                       'gap': [{'nr': 1, 'steg': 'Mät aktiva användare', 'flyttar': 'validering', 'utfall': 'Veckoaktiva'}]},
         'gap_steg': {'nr': 1, 'steg': 'Mät aktiva användare'}, 'analys_id': '9' * 8 + '-0000-4000-8000-' + '0' * 12}
    i.update(kw)
    return i


def importorder(**kw):
    o = order(repo=REPO, slug='mingle', importerad=True, import_=None,
              sokvagar=['src/*', 'index.html', 'eas.json'])
    o.pop('import_')
    o['import'] = imp()
    o.update(kw)
    return o


def journal_anrop(i):
    return _journal_anrop(i, 1, sokvag=pb.journal_path(order()))


class FakeGitHub:
    def __init__(self, ci='success', gren='main', privat=True, runs=None):
        self.ci, self.gren, self.privat, self.runs, self.anrop = ci, gren, privat, runs, []

    def __call__(self, method, path, headers, body, maximum):
        assert headers['Authorization'].startswith('Bearer tok-'), headers
        self.anrop.append((method, path, json.loads(body) if body else None))
        if method == 'GET' and path == f'/repos/{REPO}':
            return 200, json.dumps({'default_branch': self.gren, 'private': self.privat}).encode()
        if method == 'POST' and path.endswith('/pulls'):
            return 201, json.dumps({'number': 9, 'html_url': f'https://github.com/{REPO}/pull/9'}).encode()
        if path.endswith('/check-runs?per_page=100'):
            runs = [] if self.ci is None else [{'name': 'test', 'status': 'completed', 'conclusion': self.ci,
                                                'app': {'slug': 'github-actions'}}]
            if self.runs is not None:
                runs = [{'name': f'jobb{i}', 'status': 'completed', 'conclusion': c, 'app': {'slug': 'github-actions'}}
                        for i, c in enumerate(self.runs)]
            return 200, json.dumps({'check_runs': runs}).encode()
        if path.endswith('/status'):
            return 200, json.dumps({'statuses': []}).encode()
        if method == 'PUT' and path.endswith('/merge'):
            return 200, json.dumps({'merged': True, 'sha': 'f' * 40}).encode()
        return 404, b'{}'


class Db(FakeDb):
    def rpc(self, name, args):
        if name == 'zeus_import_granskad':
            self.rpcs.append((name, args))
            return {'status': 'granskas', 'fraga': 'q'}
        return super().rpc(name, args)


class Flodet(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.bare = t / 'remote.git'
        self.gren = 'main'
        sh('git', 'init', '-q', '--bare', '-b', 'main', str(self.bare))
        self.seed = t / 'seed'
        sh('git', 'init', '-q', '-b', 'main', str(self.seed))
        (self.seed / 'README.md').write_text('# Mingle\n')
        (self.seed / 'package.json').write_text('{}\n')
        self.commit('init')
        self.work = t / 'work'
        self.work.mkdir()
        self.tokens = []

    def tearDown(self):
        self.tmp.cleanup()

    def commit(self, msg, gren='main'):
        sh('git', 'add', '-A', cwd=self.seed)
        sh('git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', msg, cwd=self.seed)
        sh('git', 'push', '-q', str(self.bare), f'HEAD:refs/heads/{gren}', cwd=self.seed)

    def run_git(self, cmd, **kw):
        return subprocess.run([str(self.bare) if c == URL else c for c in cmd], **kw)

    def token(self, perms):
        self.tokens.append(dict(perms))
        return 'tok-' + str(len(self.tokens))

    def kor(self, svar, gh=None, granskning=None, o=None):
        gh = gh or FakeGitHub()
        db = Db()
        granskare = FakeVaxel(granskning or [[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                               'input': {'godkand': True, 'motivering': 'Ordern är uppfylld.'}}]])
        byggare = FakeVaxel(svar)
        fabrik = {'koda-liten': byggare, 'granska': granskare}
        o = o or importorder()
        res = pp.run_order(o, db=db, tokens=self.token, vaxel_factory=lambda klass, pv: fabrik[klass],
                           workroot=self.work / 'r', run_id=123, request=gh, sandbox=lambda root, cmd, **k: (0, 'ok'),
                           run=self.run_git, sleep=lambda s: None, automerge=False, github=pp.ImportGitHub,
                           importkontext=o['import'], branch=f"zeus/{o['order_id']}-123", bevis=None, ci_timeout=600)
        return res, db, gh, byggare, granskare

    def bygg_index(self, **kw):
        return self.kor([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                         [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], **kw)

    def filer(self, branch):
        return subprocess.run(['git', '--git-dir', str(self.bare), 'diff', '--name-only', self.gren, branch],
                              capture_output=True, text=True).stdout.split()

    def test_pr_i_eget_repo_utan_automatisk_merge(self):
        res, db, gh, _, _ = self.bygg_index()
        self.assertTrue(res['ok'])
        self.assertTrue(res['vantar_pa_agaren'])
        branch = f"zeus/{order()['order_id']}-123"
        self.assertEqual(res['branch'], branch)
        self.assertEqual(self.filer('refs/heads/' + branch), ['index.html'])
        anrop = [(m, p) for m, p, _ in gh.anrop]
        self.assertNotIn(('PUT', f'/repos/{REPO}/pulls/9/merge'), anrop)
        self.assertNotIn('zeus_byggorder_granskad', db.namn())
        g = [a for n, a in db.rpcs if n == 'zeus_import_granskad'][0]
        self.assertEqual((g['p_pr'], g['p_ci'], g['p_head']), (9, 'gron', res['head']))
        self.assertEqual(g['p_filer'], ['index.html'])
        pr = [b for m, p, b in gh.anrop if m == 'POST' and p.endswith('/pulls')][0]
        self.assertEqual(pr['base'], 'main')
        self.assertIn('Zeus mergar aldrig i ett importerat repo', pr['body'])
        # Journalen står i PR:ens text (repot är privat), inte i repot.
        self.assertIn('Byggjournal (inte i repot)', pr['body'])

    def test_publikt_repo_far_varken_malprofil_agarens_ord_eller_journal(self):
        mal = ('[BYGGORDER x] Del 1: Skelett\n\nMinsta sida med CI.\n\nKlart när:\n- CI grön'
               '\n\nPROJEKTETS BASLINJE (ägarens godkända målprofil v1):\nIntäktsmål: 5000 kr om 12 månader.\n'
               'Får aldrig hända: En betalvägg\nÄgarens ord: Hemligt.\n\nRör aldrig (bara upphovspersonen): eas.json')
        for privat in (False, True):
            for rubrik in ("ägarens godkända målprofil v1", "kort startunderlag, utkast"):
                with self.subTest(privat=privat, rubrik=rubrik):
                    self.tearDown()
                    self.setUp()
                    _, _, gh, byggare, _ = self.bygg_index(gh=FakeGitHub(privat=privat), o=importorder(mal=mal.replace("ägarens godkända målprofil v1", rubrik)))
                    body = [b for m, p, b in gh.anrop if m == 'POST' and p.endswith('/pulls')][0]['body']
                    for hemligt in ('PROJEKTETS BASLINJE', 'Intäktsmål', 'Får aldrig hända', 'Ägarens ord', 'Hemligt'):
                        self.assertNotIn(hemligt, body)
                    self.assertIn('Minsta sida med CI.', body)
                    self.assertIn('Gapsteg 1: Mät aktiva användare', body)
                    self.assertIn('Del 1', body)
                    self.assertEqual('Byggjournal (inte i repot)' in body, privat)
                    # Byggaren (inte repot) får hela målet.
                    forsta = byggare.anrop[0]['messages'][0]['content']
                    forsta = forsta if isinstance(forsta, str) else ''.join(b.get('text', '') for b in forsta if isinstance(b, dict))
                    self.assertIn('PROJEKTETS BASLINJE', forsta)
                    # K1 körs aldrig på ett importerat repo, och adressen vore gissad.
                    self.assertNotIn('https://zeus-', forsta)
                    self.assertNotIn('data-avsandare', forsta)

    def test_orderkvittot_i_repot_saknar_malprofilen(self):
        (self.seed / 'docs/zeus/orders').mkdir(parents=True)
        (self.seed / 'docs/zeus/orders/README.md').write_text('Zeus ordrar.\n')
        self.commit('zeus spar')
        mal = 'Minsta sida.\n\nPROJEKTETS BASLINJE (ägarens godkända målprofil v1):\nÄgarens ord: Hemligt.'
        res = self.bygg_index(o=importorder(mal=mal))[0]
        kvitto = subprocess.run(['git', '--git-dir', str(self.bare), 'show',
                                 f"refs/heads/{res['branch']}:docs/zeus/orders/{order()['order_id']}.md"],
                                capture_output=True, text=True).stdout
        self.assertIn('Minsta sida.', kvitto)
        self.assertNotIn('Hemligt', kvitto)

    def test_nycklar_bara_las_och_sedan_contents_och_pr(self):
        self.bygg_index()
        self.assertEqual(self.tokens[0], {'contents': 'read', 'metadata': 'read'})
        self.assertEqual(self.tokens[1], github_app.IMPORT_BUILD_PERMISSIONS)
        for t in self.tokens:
            self.assertNotIn('administration', t)
            self.assertNotIn('workflows', t)

    def test_standardgrenen_anvands(self):
        (self.seed / 'README.md').write_text('# Mingle develop\n')
        self.commit('develop', 'develop')
        self.gren = 'develop'
        res, db, gh, _, _ = self.bygg_index(gh=FakeGitHub(gren='develop'))
        pr = [b for m, p, b in gh.anrop if m == 'POST' and p.endswith('/pulls')][0]
        self.assertEqual(pr['base'], 'develop')
        self.assertEqual(self.filer('refs/heads/' + res['branch']), ['index.html'])

    def test_skyddad_sokvag_blir_agarens_fraga(self):
        res, db, gh, _, _ = self.kor([[tool('write_file', 1, sokvag='EAS.json', innehall='{}')],
                                      [journal_anrop(2), tool('klar', 12, sammanfattning='Ändrade eas.')]],
                                     o=importorder(sokvagar=['EAS.json']))
        self.assertTrue(res['vantar_pa_agaren'])
        self.assertEqual(res['skyddade'], ['EAS.json (skyddat: eas.json)'])
        self.assertNotIn('PUT', [m for m, _, _ in gh.anrop])
        pr = [b for m, p, b in gh.anrop if m == 'POST' and p.endswith('/pulls')][0]
        self.assertIn('Skyddade sökvägar', pr['body'])
        self.assertEqual([a for n, a in db.rpcs if n == 'zeus_import_granskad'][0]['p_filer'], ['EAS.json'])

    def test_ingen_ci_ar_inte_gron(self):
        klocka = iter(range(0, 100000, 30))
        with mock.patch.object(pp.time, 'monotonic', lambda: next(klocka)):
            res, db, gh, _, granskare = self.bygg_index(gh=FakeGitHub(ci=None))
        self.assertEqual(res['ci'], 'ingen')
        self.assertIn('ingen CI', res['text'])
        g = [a for n, a in db.rpcs if n == 'zeus_import_granskad'][0]
        self.assertEqual(g['p_ci'], 'ingen')
        system = granskare.anrop[0]['system']
        self.assertNotIn('CI är grön.', system)
        self.assertIn('ingen CI, och det räknas inte som grönt', system)
        self.assertIn(pp.INGEN_CI, granskare.anrop[0]['messages'][0]['content'])

    def test_bara_overhoppade_jobb_ar_ingen_ci(self):
        klocka = iter(range(0, 100000, 30))
        with mock.patch.object(pp.time, 'monotonic', lambda: next(klocka)):
            res, db, gh, _, granskare = self.bygg_index(gh=FakeGitHub(runs=['skipped', 'neutral']))
        self.assertEqual(res['ci'], 'ingen')
        self.assertEqual([a for n, a in db.rpcs if n == 'zeus_import_granskad'][0]['p_ci'], 'ingen')
        self.assertNotIn('CI är grön.', granskare.anrop[0]['system'])
        gh = pp.GitHub('zeus-projekt/polymorphic', 'tok-1', FakeGitHub(runs=['skipped', 'neutral']))
        self.assertEqual(gh.ci('a' * 40)[0], 'ingen')
        self.assertEqual(pp.GitHub('zeus-projekt/polymorphic', 'tok-1', FakeGitHub(runs=['skipped', 'success'])).ci('a' * 40)[0],
                         'gron')

    def test_vanlig_order_utan_lyckat_jobb_blir_rod(self):
        # Utanför importen: bara överhoppade jobb räknas efter två minuter som att CI saknas (underkänt), aldrig grönt.
        gh = pp.GitHub('zeus-projekt/polymorphic', 'tok-1', FakeGitHub(runs=['skipped']))
        klocka = iter(range(0, 100000, 30))
        self.assertEqual(pp.wait_ci(gh, 'a' * 40, sleep=lambda s: None, now=lambda: next(klocka))[0], 'rod')

    def test_for_lang_sokvag_nekas_fore_push(self):
        # Byggarens arbetskatalog nekar redan långa sökvägar; gränsen sänks här för att pröva spärren före push.
        gh = FakeGitHub()
        with mock.patch.object(pp, 'IMPORT_MAX_SOKVAG', 5), self.assertRaisesRegex(pb.ByggFel, 'för stor för ägarens fråga'):
            self.bygg_index(gh=gh)
        self.assertNotIn('POST', [m for m, _, _ in gh.anrop])
        grenar = subprocess.run(['git', '--git-dir', str(self.bare), 'branch', '--list', 'zeus/*'],
                                capture_output=True, text=True).stdout
        self.assertEqual(grenar.strip(), '')

    def test_for_manga_filer_nekas_fore_push(self):
        gh = FakeGitHub()
        with mock.patch.object(pp, 'IMPORT_MAX_FILER', 1), self.assertRaisesRegex(pb.ByggFel, 'för stor för ägarens fråga'):
            self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x'), tool('write_file', 3, sokvag='src/a.ts', innehall='y')],
                      [journal_anrop(2), tool('klar', 12, sammanfattning='Två filer.')]], gh=gh)
        self.assertNotIn('POST', [m for m, _, _ in gh.anrop])

    def test_granserna_ar_databasens(self):
        sql = (ROOT / 'supabase/migrations/240_bygg_importerat_repo.sql').read_text(encoding='utf-8')
        self.assertIn(f'cardinality(p_filer) not between 1 and {pp.IMPORT_MAX_FILER}', sql)
        self.assertIn(f'length(f) not between 1 and {pp.IMPORT_MAX_SOKVAG}', sql)

    def test_rod_ci_underkanns_som_forut(self):
        res, db, gh, _, granskare = self.bygg_index(gh=FakeGitHub(ci='failure'))
        self.assertFalse(res['ok'])
        self.assertEqual(granskare.anrop, [])
        self.assertNotIn('zeus_import_granskad', db.namn())
        self.assertIs([a for n, a in db.rpcs if n == 'zeus_byggorder_granskad'][0]['p_godkand'], False)

    def test_order_md_i_basen_rors_inte(self):
        mall = '# Projektets egen ORDER.md\n'
        (self.seed / 'ORDER.md').write_text(mall)
        self.commit('egen order')
        res = self.bygg_index()[0]
        self.assertEqual(self.filer('refs/heads/' + res['branch']), ['index.html'])
        innehall = subprocess.run(['git', '--git-dir', str(self.bare), 'show', f"refs/heads/{res['branch']}:ORDER.md"],
                                  capture_output=True, text=True).stdout
        self.assertEqual(innehall, mall)

    def test_orderkvittot_bara_nar_projektet_har_docs_zeus_orders(self):
        (self.seed / 'docs/zeus/orders').mkdir(parents=True)
        (self.seed / 'docs/zeus/orders/README.md').write_text('Zeus ordrar.\n')
        self.commit('zeus spar')
        res = self.bygg_index()[0]
        oid = order()['order_id']
        self.assertEqual(sorted(self.filer('refs/heads/' + res['branch'])),
                         [f'docs/zeus/builds/{oid}.md', f'docs/zeus/orders/{oid}.md', 'index.html'])

    def test_byggarens_avsnitt_for_befintligt_projekt(self):
        _, _, _, byggare, _ = self.bygg_index()
        forsta = byggare.anrop[0]['messages'][0]['content']
        if isinstance(forsta, list):
            forsta = ''.join(b.get('text', '') for b in forsta if isinstance(b, dict))
        self.assertIn(pb.IMPORT_INSTRUKTION, forsta)
        self.assertIn('Detta är ett befintligt projekt. Bygg vidare på befintlig kod och dess struktur, konventioner och '
                      'beroenden. Skriv inte om eller ersätt fungerande kod. Läs först de filer baslinjen citerar.', forsta)
        self.assertIn('`docs/IMPLEMENTATION_STATUS.md`: "Pilot is live with real users"', forsta)
        self.assertIn('Målprofilen', forsta)
        self.assertIn('1. Mät aktiva användare', forsta)
        self.assertIn('Rör aldrig', forsta)
        self.assertIn('blockerad med en konkret fråga', forsta)
        self.assertLess(forsta.index(pb.IMPORT_INSTRUKTION), forsta.index('# Byggorder del'))

    def test_vanlig_order_far_inget_importavsnitt(self):
        self.assertEqual(pb.import_md(None), '')


class Forbered(unittest.TestCase):
    class Db:
        def __init__(self, org='zeus-projekt'):
            self.org = org

        def installning(self, nyckel):
            return self.org if nyckel == 'projekt.github_org' else None

    ENV = {'ZEUS_BYGGARE_APP_ID': '1', 'ZEUS_BYGGARE_APP_KEY': KEY, 'GITHUB_RUN_ID': '77'}

    def test_importerad_order_far_importens_nycklar_och_ingen_merge(self):
        o = importorder()
        extra = pp._projekt_forbered(o, self.Db(), self.ENV)
        self.assertIs(extra['automerge'], False)
        self.assertIs(extra['github'], pp.ImportGitHub)
        self.assertEqual(extra['branch'], f"zeus/{o['order_id']}-77")
        self.assertEqual(extra['importkontext'], o['import'])
        anrop = []

        def falsk(owner, repo, app_id, key, *, permissions=None, **k):
            anrop.append((owner, repo, permissions))
            return 'tok-1'
        orig = github_app.installation_token_import
        github_app.installation_token_import = falsk
        try:
            extra['tokens'](github_app.IMPORT_BUILD_PERMISSIONS)
        finally:
            github_app.installation_token_import = orig
        self.assertEqual(anrop, [('Carneteg', 'Mingle', github_app.IMPORT_BUILD_PERMISSIONS)])

    def test_projektorganisationens_importerade_repo(self):
        o = importorder(repo='zeus-projekt/mingle', **{'import': imp(repo='zeus-projekt/mingle')})
        self.assertIs(pp._projekt_forbered(o, self.Db(), self.ENV)['github'], pp.ImportGitHub)

    def test_fel_repo_nekas(self):
        for o in (importorder(**{'import': imp(repo='Carneteg/Annat')}),
                  importorder(repo='Annan-Agare/Mingle', **{'import': imp(repo='Annan-Agare/Mingle')}),
                  importorder(repo='Carneteg/Project-Zeus', **{'import': imp(repo='Carneteg/Project-Zeus')}),
                  importorder(**{'import': None})):
            with self.subTest(repo=o['repo']), self.assertRaises(pb.ByggFel):
                pp._projekt_forbered(o, self.Db(), self.ENV)

    def test_vanlig_order_gar_projektvagen(self):
        with self.assertRaises(pb.ByggFel):
            # Utan importerad gäller 186:s regel: Carneteg nekas.
            pp._projekt_forbered(order(repo='Carneteg/Mingle'), self.Db(), self.ENV)

    def test_import_github_mergar_aldrig(self):
        gh = pp.ImportGitHub(REPO, 'tok-1', FakeGitHub())
        with self.assertRaises(pb.ByggFel):
            gh.merge(9, 'a' * 40, 'x')
        for repo in ('Carneteg/Project-Zeus', 'carneteg/zeus-produkter', 'Carneteg/..', 'x'):
            with self.subTest(repo=repo), self.assertRaises(pb.ByggFel):
                pp.ImportGitHub(repo, 'tok-1', FakeGitHub())


class Nyckeln(unittest.TestCase):
    def request(self):
        anrop = []

        def req(host, path, headers, maximum, method='GET', body=None):
            anrop.append((method, path, json.loads(body) if body else None))
            if path.endswith('/installation'):
                return 200, json.dumps({'id': 5, 'account': {'login': 'Carneteg'}}).encode()
            return 201, json.dumps({'token': 't' * 40}).encode()
        return req, anrop

    def test_bygg_nyckel_for_exakt_repot(self):
        req, anrop = self.request()
        github_app.installation_token_import('Carneteg', 'Mingle', '1', KEY, permissions=github_app.IMPORT_BUILD_PERMISSIONS,
                                             request=req, sign=lambda m, k: b'x' * 256)
        self.assertEqual(anrop[0][1], '/repos/Carneteg/Mingle/installation')
        self.assertEqual(anrop[1][2], {'permissions': github_app.IMPORT_BUILD_PERMISSIONS, 'repositories': ['Mingle']})

    def test_standard_ar_bara_lasning(self):
        req, anrop = self.request()
        github_app.installation_token_import('Carneteg', 'Mingle', '1', KEY, request=req, sign=lambda m, k: b'x' * 256)
        self.assertEqual(anrop[1][2]['permissions'], {'contents': 'read', 'metadata': 'read'})

    def test_aldrig_administration_workflows_eller_skrivbar_ci(self):
        for perms in ({'administration': 'write'}, {'workflows': 'write'}, {'checks': 'write'}, {'statuses': 'write'},
                      {'metadata': 'write'}, {'contents': 'admin'}):
            with self.subTest(perms=perms), self.assertRaises(github_app.AppTokenError):
                github_app.installation_token_import('Carneteg', 'Mingle', '1', KEY, permissions=perms,
                                                     request=lambda *a, **k: (200, b'{}'), sign=lambda m, k: b'x' * 256)


class Skyddade(unittest.TestCase):
    def test_samma_tolkning_som_databasen(self):
        # Provtabellen som tests/db/skydd_237.sql kör mot zeus_sokvag_skyddad.
        tabell = json.loads((ROOT / 'tests/fixtures/skyddade_sokvagar_237.json').read_text(encoding='utf-8'))
        for f in tabell['fall']:
            with self.subTest(order=f['order'], skyddad=f['skyddad']):
                self.assertIs(pb.sokvag_skyddad(f['order'], f['skyddad']), f['konflikt'])

    def test_utan_snedstreck_ar_ingen_mapp(self):
        self.assertEqual(pb.skyddade_traffar(['manuscript/ch1.md'], ['manuscript']), [])
        self.assertEqual(pb.skyddade_traffar(['manuscript'], ['manuscript']), ['manuscript (skyddat: manuscript)'])
        self.assertEqual(pb.skyddade_traffar(['manuscript/ch1.md'], ['manuscript/']),
                         ['manuscript/ch1.md (skyddat: manuscript/)'])

    def test_tolkningen(self):
        s = ['supabase/migrations/', 'eas.json', 'canon/*.md']
        self.assertEqual(pb.skyddade_traffar(['src/a.ts', 'Supabase/Migrations/001.sql', 'EAS.json', 'canon/x/y.md'], s),
                         ['Supabase/Migrations/001.sql (skyddat: supabase/migrations/)', 'EAS.json (skyddat: eas.json)',
                          'canon/x/y.md (skyddat: canon/*.md)'])
        self.assertEqual(pb.skyddade_traffar(['src/eas.json.bak'], s), [])


if __name__ == '__main__':
    unittest.main()
