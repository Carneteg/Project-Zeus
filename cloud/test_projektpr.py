"""Prov för steg 3: ordern från körning till PR, CI, granskning och utfall (utan nät).

Ett lokalt bare-repo står för projektrepot; git-anropen till github.com skrivs om till det.
GitHub-API:t och växeln är attrappar. Inga nycklar finns i provet.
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
from cloud import projektpr as pp  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import forbedomning as fbm  # noqa: E402
from cloud.test_projektbygge import FakeVaxel, order, tool, journal as journal_anrop  # noqa: E402

URL = 'https://github.com/zeus-projekt/polymorphic.git'


def sh(*cmd, cwd=None):
    subprocess.run(cmd, cwd=cwd, check=True, capture_output=True)


class FakeGitHub:
    def __init__(self, ci='success', merge=200):
        self.ci, self.merge_status, self.anrop = ci, merge, []
        self.andra_runs, self.statuses = [], []

    def __call__(self, method, path, headers, body, maximum):
        assert headers['Authorization'].startswith('Bearer tok-'), headers
        self.anrop.append((method, path, json.loads(body) if body else None))
        if method == 'POST' and path.endswith('/pulls'):
            return 201, json.dumps({'number': 7, 'html_url': 'https://github.com/x/pull/7'}).encode()
        if path.endswith('/check-runs?per_page=100'):
            runs = [] if self.ci is None else [{'name': 'test', 'status': 'completed', 'conclusion': self.ci,
                                                'app': {'slug': 'github-actions'}}]
            return 200, json.dumps({'check_runs': runs + self.andra_runs}).encode()
        if path.endswith('/status'):
            return 200, json.dumps({'statuses': self.statuses}).encode()
        if method == 'PUT' and path.endswith('/merge'):
            return self.merge_status, json.dumps({'merged': self.merge_status == 200, 'sha': 'f' * 40}).encode()
        return 404, b'{}'


class FakeDb:
    def __init__(self):
        self.rpcs, self.uppdrag = [], []

    def rpc(self, name, args):
        self.rpcs.append((name, args))
        return {'nasta_order': None} if name == 'zeus_byggorder_granskad' else None

    def avsluta_uppdrag(self, task_id, ok, text):
        self.uppdrag.append((ok, text))


class Flodet(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.bare = t / 'remote.git'
        sh('git', 'init', '-q', '--bare', '-b', 'main', str(self.bare))
        seed = t / 'seed'
        sh('git', 'init', '-q', '-b', 'main', str(seed))
        (seed / 'README.md').write_text('# Polymorphic\n')
        (seed / 'package.json').write_text('{}\n')
        sh('git', 'add', '-A', cwd=seed)
        sh('git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'init', cwd=seed)
        sh('git', 'push', '-q', str(self.bare), 'main', cwd=seed)
        self.work = t / 'work'
        self.work.mkdir()
        self.tokens = []

    def tearDown(self):
        self.tmp.cleanup()

    def run_git(self, cmd, **kw):
        assert URL not in ' '.join(kw.get('env', {}).values())
        if 'GIT_CONFIG_VALUE_0' in kw['env'] and kw['env']['GIT_CONFIG_VALUE_0'].startswith('AUTHORIZATION'):
            assert cmd[1] in ('fetch', 'push'), cmd  # nyckeln bara för nätanropen
        return subprocess.run([str(self.bare) if c == URL else c for c in cmd], **kw)

    def token(self, perms):
        self.tokens.append(dict(perms))
        return 'tok-' + str(len(self.tokens))

    def kor(self, svar, gh, granskning=None, **kw):
        db = FakeDb()
        granskare = FakeVaxel(granskning or [[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                               'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.'}}]])
        byggare = FakeVaxel(svar)
        fabrik = {'koda-liten': byggare, 'granska': granskare}
        res = pp.run_order(order(**kw), db=db, tokens=self.token,
                           vaxel_factory=lambda klass, pv: fabrik[klass], workroot=self.work / 'r',
                           run_id=123, request=gh, sandbox=lambda root, cmd, **k: (0, 'ok'),
                           run=self.run_git, sleep=lambda s: None)
        return res, db, granskare

    def test_godkand_order_blir_mergad_pr(self):
        gh = FakeGitHub()
        res, db, granskare = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                                       [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], gh)
        self.assertTrue(res['ok'])
        self.assertEqual(res['pr'], 7)
        # Grenen finns i projektrepot med Zeus ORDER.md och byggarens fil, inget annat.
        files = subprocess.run(['git', '--git-dir', str(self.bare), 'show', '--name-only', '--format=',
                                'refs/heads/zeus/p-polymorphic-123'], capture_output=True, text=True).stdout.split()
        self.assertEqual(sorted(files), ['ORDER.md', 'docs/zeus/BYGGJOURNAL.md', 'index.html'])
        main = subprocess.run(['git', '--git-dir', str(self.bare), 'rev-parse', 'main'], capture_output=True, text=True).stdout
        self.assertNotEqual(main.strip(), res['head'])  # aldrig en push till main; merge sker via PR:en
        # Läsnyckeln först, sedan publiceringens; inget administration.
        self.assertEqual(self.tokens[0], {'contents': 'read', 'metadata': 'read'})
        self.assertNotIn('administration', self.tokens[1])
        self.assertEqual([n for n, _ in db.rpcs], ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskad'])
        self.assertIs(db.rpcs[1][1]['p_godkand'], True)
        self.assertIn(('PUT', '/repos/zeus-projekt/polymorphic/pulls/7/merge'), [(m, p) for m, p, _ in gh.anrop])
        # Granskaren fick diffen och CI.
        prompt = granskare.anrop[0]['messages'][0]['content']
        self.assertIn('<h1>Hej</h1>', prompt)
        self.assertIn('test: success', prompt)

    def test_rod_ci_underkanns_utan_granskare(self):
        gh = FakeGitHub(ci='failure')
        res, db, granskare = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                                       [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], gh)
        self.assertFalse(res['ok'])
        self.assertEqual(granskare.anrop, [])
        self.assertIn('CI är röd', db.rpcs[-1][1]['p_motivering'])
        self.assertNotIn('PUT', [m for m, _, _ in gh.anrop])

    def test_bara_projektets_egen_ci_avgor(self):
        # Polymorphic del 1 (2026-11-01): projektets test var grönt men Vercel nekade commits från
        # zeus-byggare (inte medlem i teamet). Tre försök underkändes för det. Vercel ska inte avgöra.
        gh = FakeGitHub(ci='success')
        gh.statuses = [{'context': 'Vercel', 'state': 'failure'}]
        gh.andra_runs = [{'name': 'Vercel Preview Comments', 'status': 'completed', 'conclusion': 'failure',
                          'app': {'slug': 'vercel'}}]
        lage, rader = pp.GitHub('zeus-projekt/polymorphic', 'tok-x', gh).ci('a' * 40)
        self.assertEqual(lage, 'gron')
        self.assertIn('test: success', rader)
        self.assertTrue(any('Vercel' in r and 'avgör inte' in r for r in rader))

    def test_rod_egen_ci_ar_rod_aven_om_andra_ar_grona(self):
        gh = FakeGitHub(ci='failure')
        gh.statuses = [{'context': 'Vercel', 'state': 'success'}]
        self.assertEqual(pp.GitHub('zeus-projekt/polymorphic', 'tok-x', gh).ci('a' * 40)[0], 'rod')

    def test_bara_andras_status_ar_ingen_ci(self):
        gh = FakeGitHub(ci=None)
        gh.statuses = [{'context': 'Vercel', 'state': 'success'}]
        gh.andra_runs = [{'name': 'Vercel Preview Comments', 'status': 'completed', 'conclusion': 'success',
                          'app': {'slug': 'vercel'}}]
        self.assertEqual(pp.GitHub('zeus-projekt/polymorphic', 'tok-x', gh).ci('a' * 40)[0], 'ingen')

    def test_ingen_ci_underkanns(self):
        clock = iter(range(0, 10000, 100))
        orig = pp.wait_ci
        pp.wait_ci = lambda gh, sha, **kw: orig(gh, sha, sleep=lambda s: None, now=lambda: next(clock))
        try:
            res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                                   [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], FakeGitHub(ci=None))
        finally:
            pp.wait_ci = orig
        self.assertFalse(res['ok'])
        self.assertIn('ingen CI', db.rpcs[-1][1]['p_motivering'])

    def test_granskarens_nej_och_ogiltigt_svar(self):
        for svar in ([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                        'input': {'godkand': False, 'motivering': 'Testet för tom graf saknas.'}}]],
                     [[{'type': 'text', 'text': 'Ser bra ut!'}]]):
            with self.subTest(svar=svar):
                self.tearDown()
                self.setUp()
                res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                                       [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], FakeGitHub(), granskning=svar)
                self.assertFalse(res['ok'])
                self.assertIs(db.rpcs[-1][1]['p_godkand'], False)

    def test_misslyckad_merge_blir_underkand(self):
        res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                               [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], FakeGitHub(merge=409))
        self.assertFalse(res['ok'])
        self.assertIn('kunde inte mergas', db.rpcs[-1][1]['p_motivering'])

    def test_byggare_som_inte_blir_klar_lamnar_inte_in(self):
        with self.assertRaises(pb.ByggFel):
            self.kor([[{'type': 'text', 'text': 'x'}], [{'type': 'text', 'text': 'x'}]], FakeGitHub())
        self.assertFalse(subprocess.run(['git', '--git-dir', str(self.bare), 'branch', '--list', 'zeus/*'],
                                        capture_output=True, text=True).stdout.strip())

    def test_andring_utanfor_ordern_i_containern_nekas_fore_push(self):
        # Containern kan skriva var som helst i arbetskatalogen; prövningen före commit fångar det.
        def sandbox(root, cmd, **kw):
            (Path(root) / 'package.json').write_text('{"scripts":{"x":"curl"}}')
            return 0, 'ok'
        db = FakeDb()
        v = FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='x')], [tool('run', 2, kommando='x')],
                       [journal_anrop(3), tool('klar', 13, sammanfattning='klart')]])
        with self.assertRaises(pb.ByggFel) as cm:
            pp.run_order(order(), db=db, tokens=self.token, vaxel_factory=lambda k, p: v,
                         workroot=self.work / 'r', run_id=1, request=FakeGitHub(), sandbox=sandbox,
                         run=self.run_git, sleep=lambda s: None)
        self.assertIn('package.json', str(cm.exception))
        self.assertEqual(db.rpcs, [])
        self.assertEqual(len(self.tokens), 1)  # publiceringens nyckel hämtades aldrig


BED = {'typ': 'kod', 'svarighet': 'medel', 'min_niva': 2, 'tokens_in': 900000, 'tokens_out': 40000, 'minuter': 8, 'risk_tid': 'medel',
       'dela': False, 'delningsforslag': [], 'motivering': 'En normal del med tester; Sonnet räcker.'}


class Forbedomningen(Flodet):
    """203: förbedömningen före bygget."""

    def test_svaret_tolkas_och_ogiltiga_svar_avvisas(self):
        ok = {'content': [{'type': 'text', 'text': 'Här:\n```json\n' + json.dumps(BED) + '\n```'}]}
        self.assertEqual(fbm.tolka(ok)['min_niva'], 2)
        for andrat in ({'risk_tid': 'okand'}, {'min_niva': 4}, {'min_niva': 0}, {'svarighet': 3}, {'typ': 'film'},
                       {'dela': 'nej'}, {'motivering': 'kort'}):
            with self.subTest(andrat=andrat):
                self.assertIsNone(fbm.tolka({'content': [{'type': 'text', 'text': json.dumps({**BED, **andrat})}]}))
        self.assertIsNone(fbm.tolka({'content': [{'type': 'text', 'text': 'inget json'}]}))
        utan = dict(BED)
        del utan['tokens_in']
        self.assertIsNone(fbm.tolka({'content': [{'type': 'text', 'text': json.dumps(utan)}]}))

    def test_forbedom_sparar_och_ar_aldrig_ett_tekniskt_stopp(self):
        class Db:
            def __init__(self):
                self.rpcs = []

            def rpc(self, name, args):
                self.rpcs.append((name, args))
                if name == 'zeus_byggorder_forbedomning_underlag':
                    return {'kvar_sek': 100, 'risk': ['data'],
                            'forsok': [{'modell': 'anthropic/claude-opus-5-5', 'niva': 3, 'resultat': 'fel',
                                        'felsignatur': 'tidsgrans', 'sammanfattning': 'mätningen tog för lång tid'}],
                            'modeller': [{'modell': 'openai/codex', 'niva': 4, 'vag': 'agent', 'kan_valjas': False}]}
                return {'bygg': True, 'klass': 'koda-stor'}
        ws = pb.Arbetskatalog(self.work, ['index.html'])
        (self.work / 'index.html').write_text('<h1>x</h1>')
        db = Db()
        v = FakeVaxel([[{'type': 'text', 'text': json.dumps(BED)}]])
        self.assertEqual(fbm.forbedom(order(), ws, v, db), {'bygg': True, 'klass': 'koda-stor'})
        prompt = v.anrop[0]['messages'][0]['content']
        for del_ in ('tidsgrans', 'mätningen tog för lång tid', 'openai/codex', 'index.html', 'Kvar av orderns budget: 100',
                     'Risk ur sökvägarna: data'):
            self.assertIn(del_, prompt)
        self.assertEqual(db.rpcs[-1], ('zeus_byggorder_forbedomning_spara', {'p_task': order()['task_id'], 'p_bedomning': BED}))

        class Trasig:
            def create(self, **req):
                raise pb.ByggFel('växeln svarade inte')
        self.assertIsNone(fbm.forbedom(order(), ws, Trasig(), db))
        self.assertIsNone(fbm.forbedom(order(), ws, FakeVaxel([[{'type': 'text', 'text': 'vet inte'}]]), db))

    def test_stopp_bygger_inget_och_valet_styr_byggaren(self):
        stopp = {'bygg': False, 'orsak': 'delen bör delas: mätningen tar för lång tid',
                 'delningsforslag': [{'titel': '4a', 'mal': 'Mätbänken på liten graf'}]}
        byggare = FakeVaxel([[tool('klar', 1, sammanfattning='x')]])
        with self.assertRaises(pb.ByggFel) as cm:
            pp.run_order(order(), db=FakeDb(), tokens=self.token, vaxel_factory=lambda k, p: byggare,
                         workroot=self.work / 'r', run_id=1, request=FakeGitHub(), run=self.run_git,
                         sleep=lambda s: None, forbedom=lambda o, ws: stopp)
        self.assertTrue(str(cm.exception).startswith('Förbedömningen stoppade bygget: delen bör delas'))
        self.assertIn('1. 4a: Mätbänken på liten graf', str(cm.exception))
        self.assertEqual(byggare.anrop, [])
        self.assertEqual(len(self.tokens), 1)  # ingen publiceringsnyckel

        klasser, byggare2 = [], FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                                           [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]])

        def fabrik(klass, pv):
            klasser.append(klass)
            if klass == 'granska':
                return FakeVaxel([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                    'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.'}}]])
            return byggare2
        o = order()
        res = pp.run_order(o, db=FakeDb(), tokens=self.token, vaxel_factory=fabrik, workroot=self.work / 'r2',
                           run_id=2, request=FakeGitHub(), sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git,
                           sleep=lambda s: None, forbedom=lambda o, ws: {'bygg': True, 'klass': 'koda-stor',
                                                                         'leverantor': 'anthropic', 'modell': 'claude-opus-5-5',
                                                                         'tidigare': 'försök 7: ci_rod – testet saknades'})
        self.assertTrue(res['ok'])
        self.assertEqual(klasser[0], 'koda-stor')
        self.assertEqual(o['bygg'], {'leverantor': 'anthropic', 'modell': 'claude-opus-5-5'})
        # Byggaren får en kort sammanfattning av tidigare försök, inte hela historiken.
        forsta = byggare2.anrop[0]['messages'][0]['content']
        forsta = forsta if isinstance(forsta, str) else ' '.join(str(b.get('text', '')) for b in forsta)
        self.assertIn('Tidigare försök med ordern (kort)', forsta)
        self.assertIn('ci_rod – testet saknades', forsta)

    def test_databasen_tillater_forbedomningens_anrop(self):
        for namn in ('zeus_byggorder_forbedomning_underlag', 'zeus_byggorder_forbedomning_spara', 'zeus_forsok_logga'):
            self.assertIn(namn, pp.RPC)


class GitHubKlienten(unittest.TestCase):
    def test_aldrig_carneteg(self):
        for repo in ('Carneteg/Project-Zeus', 'carneteg/x', 'a/../b'):
            with self.assertRaises(pb.ByggFel):
                pp.GitHub(repo, 't', None)

    def test_nyckeln_bara_i_miljon(self):
        env = pp._auth_env('hemligt')
        self.assertNotIn('hemligt', ' '.join(env.values()))  # base64 i ett huvud, aldrig i URL
        self.assertEqual(env['GIT_CONFIG_VALUE_1'], '/dev/null')


class Appnyckeln(unittest.TestCase):
    def test_ci_kan_bara_lasas_och_okanda_nekas(self):
        from cloud import github_app
        for perms in ({'checks': 'write'}, {'statuses': 'write'}, {'workflows': 'write'}, {'actions': 'read'}):
            with self.subTest(perms=perms), self.assertRaises(github_app.AppTokenError):
                github_app.installation_token('zeus-projekt', '1', '-----BEGIN x', permissions=perms,
                                              request=None, sign=None)
        self.assertNotIn('administration', github_app.PUBLISH_PERMISSIONS)
        self.assertNotIn('workflows', github_app.PUBLISH_PERMISSIONS)
        self.assertNotIn('workflows', github_app.BUILD_READ_PERMISSIONS)
        self.assertNotIn('administration', github_app.BUILD_READ_PERMISSIONS)


class Main(unittest.TestCase):
    def env(self, **kw):
        e = {'ZEUS_KORNING_ID': '11111111-2222-4333-8444-555555555555', 'GITHUB_RUN_ID': '9',
             'GITHUB_RUN_ATTEMPT': '1', 'SUPABASE_URL': 'https://x', 'SUPABASE_SERVICE_ROLE_KEY': 'k'}
        e.update(kw)
        return e

    def client(self, start, org='zeus-projekt'):
        log = []

        class Q:
            def __init__(self, name, value=None):
                self.name, self.value = name, value

            def select(self, *a):
                return self

            def eq(self, k, v):
                return self

            def update(self, v):
                log.append(('update', self.name, v))
                return self

            def execute(self):
                class R:
                    pass
                r = R()
                r.data = self.value
                return r

        class C:
            def table(self, name):
                return Q(name, {'agent_workers': [{'id': 'w'}],
                                'zeus_installningar': [{'varde': org}]}.get(name, []))

            def rpc(self, name, args):
                log.append(('rpc', name, args))
                return Q(name, start if name == 'zeus_moln_bygge_start' else None)
        return C(), log

    def test_omkorning_nekas(self):
        self.assertEqual(pp.main(self.env(GITHUB_RUN_ATTEMPT='2'), make_client=lambda: None), 64)

    def test_stoppad_fore_start(self):
        c, log = self.client(None)
        self.assertEqual(pp.main(self.env(), make_client=lambda: c), 0)
        self.assertEqual([x[1] for x in log], ['zeus_moln_bygge_start'])

    def test_ogiltig_order_avslutar_uppdrag_och_korning(self):
        c, log = self.client(order(repo='Carneteg/polymorphic'))
        self.assertEqual(pp.main(self.env(), make_client=lambda: c), 1)
        upd = [x for x in log if x[0] == 'update']
        self.assertEqual(upd[0][2]['status'], 'failed')
        klar = [x for x in log if x[1] == 'zeus_moln_klar'][0][2]
        self.assertEqual((klar['p_utfall'], klar['p_orsak']), ('misslyckad', 'bygge_fel'))
        # 203: försöket loggas med resultat, modell och fel innan körningen avslutas.
        namn = [x[1] for x in log if x[0] == 'rpc']
        self.assertLess(namn.index('zeus_forsok_logga'), namn.index('zeus_moln_klar'))
        f = [x for x in log if x[1] == 'zeus_forsok_logga'][0][2]
        self.assertEqual((f['p_task'], f['p_utfall']['resultat'], f['p_utfall']['modell']),
                         (order()['task_id'], 'fel', 'claude-sonnet-5-5'))
        self.assertIn('Bygget stoppades', f['p_utfall']['fel'])

    def test_utan_organisation_stoppas_bygget(self):
        c, log = self.client(order(), org='')
        self.assertEqual(pp.main(self.env(), make_client=lambda: c), 1)
        self.assertIn('organisation', [x for x in log if x[0] == 'update'][0][2]['error'])


class Workflowet(unittest.TestCase):
    def test_grindar_i_flodet(self):
        src = (ROOT / '.github' / 'workflows' / 'zeus-project-build.yml').read_text()
        self.assertIn("github.ref == 'refs/heads/main' && github.run_attempt == 1", src)
        self.assertIn('group: zeus-cloud-executor', src)  # en exekverare åt gången, som molnkörningen
        self.assertIn('timeout-minutes: 30', src)
        self.assertIn('persist-credentials: false', src)
        for line in src.splitlines():
            if 'uses:' in line:
                self.assertRegex(line, r'@[0-9a-f]{40}$')
        # Nycklarna finns bara i byggsteget.
        steg = src.split('      - name: ')
        med = [s.split('\n')[0] for s in steg if 'secrets.' in s]
        self.assertEqual(med, ['Build exactly the requested order'])


if __name__ == '__main__':
    unittest.main()
