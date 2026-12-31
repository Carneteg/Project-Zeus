"""211: självbygget (Zeus bygger sin egen kod som en PR som ägaren mergar). Utan nät och utan nycklar.

Ett lokalt bare-repo står för Carneteg/Project-Zeus; git-anropen till github.com skrivs om till det.
GitHub-API:t, växeln och databasen är attrappar.
"""
import json
import os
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
from cloud import sandlada  # noqa: E402
from cloud import sjalvbygge as sb  # noqa: E402
from cloud import sjalvvakt as sv  # noqa: E402
from cloud.test_projektbygge import FakeVaxel, order as projektorder, tool, journal as _journal_anrop  # noqa: E402
from cloud.test_projektpr import FakeDb, FakeGitHub, sh  # noqa: E402

URL = 'https://github.com/Carneteg/Project-Zeus.git'
KEY = '-----BEGIN PRIVATE KEY-----\nsynthetic\n-----END PRIVATE KEY-----\n'


def order(**kw):
    o = projektorder(repo='Carneteg/Project-Zeus', slug='project-zeus', sokvagar=['docs/plan/', 'cloud/'])
    o.update(kw)
    return o


def journal_anrop(i, del_nr=1):
    return _journal_anrop(i, del_nr, sokvag=pb.journal_path(order()))


class Ordern(unittest.TestCase):
    def test_giltig_sjalvorder(self):
        self.assertEqual(sb.validate_order(order())['repo'], 'Carneteg/Project-Zeus')

    def test_fel_repo_nekas(self):
        for repo, slug in (('zeus-projekt/polymorphic', 'polymorphic'), ('Carneteg/project-zeus', 'project-zeus'),
                           ('Carneteg/zeus-produkter', 'project-zeus'), ('carneteg/Project-Zeus', 'project-zeus'),
                           ('Carneteg/Project-Zeus', 'polymorphic'), (None, None)):
            with self.subTest(repo=repo), self.assertRaises(pb.ByggFel):
                sb.validate_order(order(repo=repo, slug=slug))

    def test_nekade_sokvagar_i_ordern(self):
        for v in (['.github/workflows/kontrakt.yml'], ['.claude/settings.json'], ['supabase/migrations/212_x.sql'],
                  ['scripts/agarbeslut_verkstall.py'], ['cloud/github_app.py'], ['cloud/sjalvbygge.py'],
                  ['cloud/sjalvvakt.py'], ['cloud/*.pem'], ['requirements-cloud.txt'], ['cloud/requirements.txt'],
                  ['README.md'], ['worker_v1_2.py'], ['docs/', '../x'], ['scripts/']):
            with self.subTest(v=v), self.assertRaises(pb.ByggFel):
                sb.validate_order(order(sokvagar=v))

    def test_projektvagen_nekar_fortfarande_carneteg(self):
        for org, o in (('Carneteg', projektorder(repo='Carneteg/project-zeus', slug='project-zeus')),
                       ('zeus-projekt', projektorder(repo='Carneteg/Project-Zeus', slug='project-zeus'))):
            with self.subTest(org=org), self.assertRaises(pb.ByggFel):
                pb.validate_order(o, org)
        with self.assertRaises(pb.ByggFel):
            pp.GitHub('Carneteg/Project-Zeus', 'tok', lambda *a: None)
        with self.assertRaises(github_app.AppTokenError):
            github_app.installation_token('Carneteg', '1', KEY, request=lambda *a, **k: None, sign=lambda m, k: b's' * 256)

    def test_grenen(self):
        self.assertEqual(sb.branch(order(), 123), 'zeus/s-11111111-123')
        self.assertTrue(sb.branch(order(), 123).startswith('zeus/s-'))
        with self.assertRaises(pb.ByggFel):
            sb.branch(order(), 0)


class Sparren(unittest.TestCase):
    NEKADE = {
        'arbetsflöden': ['.github/workflows/zeus-sjalvbygge.yml', '.github/CODEOWNERS', '.GITHUB/workflows/x.yml'],
        'claude': ['.claude/settings.json', '.claude/hooks/x.sh'],
        'migrationer': ['supabase/migrations/212_x.sql', 'supabase/migrations/STATUS.json'],
        'verkställaren': ['scripts/agarbeslut_verkstall.py', 'scripts/agarbeslut_ny.py'],
        'egna filer': ['cloud/github_app.py', 'cloud/sjalvbygge.py', 'cloud/sjalvvakt.py', 'cloud/projektpr.py',
                       'cloud/test_sjalvbygge.py', 'cloud/sandlada-sjalv.Dockerfile', 'cloud/GitHub_App.py'],
        'hemligheter': ['.env', 'cloud/.env', 'docs/prod.env', 'cloud/.env.local', 'cloud/nyckel.pem', 'cloud/server.key',
                        'cloud/secret_store.py', 'tests/id_rsa', 'docs/cert.crt', 'cloud/app.p12'],
        'beroenden': ['requirements-cloud.txt', 'requirements-worker.txt', 'cloud/requirements.txt'],
        'utanför': ['README.md', 'worker_v1_2.py', 'supabase/functions/vaxel/index.ts', 'scripts/zeus_version.py'],
        'git och sökvägar': ['cloud/.git/config', 'sites-admin/node_modules/x/index.js', '../cloud/x.py', '/etc/passwd',
                             'cloud/../.github/x', 'cloud\\x.py', '', None],
    }

    def test_varje_nekad_kategori(self):
        for kategori, vagar in self.NEKADE.items():
            for p in vagar:
                with self.subTest(kategori=kategori, p=p):
                    self.assertFalse(sv.tillaten(p))
                    with self.assertRaises(pb.ByggFel):
                        sv.provad(['docs/ok.md', p])

    def test_tillatna_mappar(self):
        for p in ('sites-admin/src/oversikt.js', 'sites-admin/v3/index.html', 'docs/plan/SJALVBYGGE.md',
                  'cloud/aterstall.py', 'cloud/test_aterstall.py', 'tests/test_agarbeslut.py', 'docs/zeus/builds/11111111-bbbb-4333-8444-555555555555.md'):
            with self.subTest(p=p):
                self.assertTrue(sv.tillaten(p))
        self.assertTrue(sv.provad(['docs/a.md', 'cloud/b.py']))

    def test_arbetskatalogen_skriver_aldrig_nekat_aven_om_ordern_tillater(self):
        with tempfile.TemporaryDirectory() as tmp:
            ws = sb.Arbetskatalog(tmp, ['cloud/', 'docs/'])
            self.assertEqual(ws.write('cloud/ny.py', 'x = 1\n'), 6)
            for p in ('cloud/github_app.py', 'cloud/sjalvvakt.py', 'cloud/requirements.txt', 'cloud/x.pem'):
                with self.subTest(p=p), self.assertRaises(pb.ByggFel):
                    ws.write(p, 'x')
            (Path(tmp) / 'cloud' / 'github_app.py').write_text('orörd')
            with self.assertRaises(pb.ByggFel):
                ws.delete('cloud/github_app.py')
            self.assertEqual((Path(tmp) / 'cloud' / 'github_app.py').read_text(), 'orörd')
            # Verktyget svarar modellen med nekad, utan att något skrivs.
            text, _ = pb.utfor(ws, 'write_file', {'sokvag': 'cloud/github_app.py', 'innehall': 'y'})
            self.assertTrue(text.startswith('nekad:'), text)


class Flodet(unittest.TestCase):
    def setUp(self):
        # Testets egna git-anrop (sh, rev-parse) ärver miljön: inget frånkopplat underhåll som skriver i
        # objects/ medan tearDown städar (main bcf81aa). Kodens git-anrop har samma regel i projektpr.git.
        miljo = mock.patch.dict(os.environ, sandlada.GIT_NO_AUTO)
        miljo.start()
        self.addCleanup(miljo.stop)
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.bare = t / 'remote.git'
        sh('git', 'init', '-q', '--bare', '-b', 'main', str(self.bare))
        seed = t / 'seed'
        sh('git', 'init', '-q', '-b', 'main', str(seed))
        (seed / 'README.md').write_text('# Project Zeus\n')
        (seed / 'cloud').mkdir()
        (seed / 'cloud' / 'github_app.py').write_text('# appnyckeln\n')
        sh('git', 'add', '-A', cwd=seed)
        sh('git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'init', cwd=seed)
        sh('git', 'push', '-q', str(self.bare), 'main', cwd=seed)
        self.main = subprocess.run(['git', '--git-dir', str(self.bare), 'rev-parse', 'main'],
                                   capture_output=True, text=True).stdout.strip()
        self.work = t / 'work'
        self.work.mkdir()
        self.tokens, self.vakter, self.prov = [], [], []

    def tearDown(self):
        self.tmp.cleanup()

    def run_git(self, cmd, **kw):
        return subprocess.run([str(self.bare) if c == URL else c for c in cmd], **kw)

    def token(self, perms):
        self.tokens.append(dict(perms))
        return 'tok-' + str(len(self.tokens))

    def vakt(self, paths):
        self.vakter.append(list(paths))
        return sv.provad(paths)

    def tom_fjarrgren(self):
        # Delprov som bygger samma order två gånger pushar till samma gren. Commitens tid skiljer på en sekund
        # ibland, och då nekas den andra pushen (ej fast-forward). Varje delprov får därför en tom fjärrgren.
        for ref in subprocess.run(['git', '--git-dir', str(self.bare), 'for-each-ref', '--format=%(refname)',
                                   'refs/heads/zeus/'], capture_output=True, text=True, check=True).stdout.split():
            subprocess.run(['git', '--git-dir', str(self.bare), 'update-ref', '-d', ref], check=True)

    def kor(self, svar, gh, granskning=None, db=None, sandbox=None, prov=None, o=None, **tillval):
        db = db or FakeDb()
        granskare = FakeVaxel(granskning or [[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                               'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.'}}]])
        fabrik = {'koda-liten': FakeVaxel(svar), 'granska': granskare}
        o = o or order()
        extra = {'automerge': False, 'branch': sb.branch(o, 123), 'github': sb.GitHub, 'vakt': self.vakt,
                 'orderfil_i_pr': False, 'ws_factory': sb.Arbetskatalog, 'tak_max_min': sb.MAX_TID_MIN,
                 'ci_timeout': sb.CI_VANTA_S, 'bevis': None,
                 'prov': prov or (lambda wt, paths: self.prov.append(list(paths)))}
        res = pp.run_order(o, db=db, tokens=self.token, vaxel_factory=lambda klass, pv: fabrik[klass],
                           workroot=self.work / 'r', run_id=123, request=gh,
                           sandbox=sandbox or (lambda root, cmd, **k: (0, 'ok')), run=self.run_git,
                           sleep=lambda s: None, **extra, **tillval)
        return res, db

    def test_sjalvbygget_utan_granskare_behaller_dagens_regel(self):
        # Ägarbeslutet 2026-12-24 gäller bara projektrepon. Självbygget utan granskare från en annan familj stannar
        # som i dag (granskningshinder, ingen merge och ingen fråga till ägaren), även om typad granskning skickas med.
        for tillval in ({}, {'granskning_typad': True}):
            with self.subTest(tillval=tillval):
                self.tom_fjarrgren()
                gh = FakeGitHub()
                self.work = self.work.parent / ('w' + str(len(tillval)))
                self.work.mkdir()
                res, db = self.kor([[tool('write_file', 1, sokvag='docs/plan/sjalv.md', innehall='# Prov\n')],
                                    [journal_anrop(2), tool('klar', 12, sammanfattning='Filen finns.')]], gh,
                                   o=order(granskare=None), granskarfamiljer=lambda: ['anthropic'], **tillval)
                self.assertIs(res['ok'], False)
                self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
                self.assertNotIn('granskning', res)
                self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskningshinder'])
                self.assertNotIn('PUT', [m for m, _, _ in gh.anrop])

    def test_sjalvbygget_stoppar_nar_vaxeln_inte_kan_granska(self):
        # Som i dag: en vald granskare som växeln inte kan köra stoppar bygget; ingen merge, ingen fråga om merge.
        for tillval in ({}, {'granskning_typad': True}):
            with self.subTest(tillval=tillval):
                self.tom_fjarrgren()
                gh, db = FakeGitHub(), FakeDb()
                self.work = self.work.parent / ('v' + str(len(tillval)))
                self.work.mkdir()
                with mock.patch.object(pp, 'granska', side_effect=pb.ByggFel('växeln: ingen granskare')), \
                        self.assertRaises(pb.ByggFel):
                    self.kor([[tool('write_file', 1, sokvag='docs/plan/sjalv.md', innehall='# Prov\n')],
                              [journal_anrop(2), tool('klar', 12, sammanfattning='Filen finns.')]], gh, db=db,
                             **tillval)
                self.assertNotIn('zeus_sjalv_granskad', db.namn())
                self.assertNotIn('PUT', [m for m, _, _ in gh.anrop])

    def branch_files(self, name='refs/heads/zeus/s-11111111-123'):
        return subprocess.run(['git', '--git-dir', str(self.bare), 'show', '--name-only', '--format=', name],
                              capture_output=True, text=True).stdout.split()

    def test_godkand_granskning_mergar_aldrig_och_lamnar_pr_till_agaren(self):
        gh, o = FakeGitHub(), order()
        res, db = self.kor([[tool('write_file', 1, sokvag='docs/plan/sjalv.md', innehall='# Prov\n')],
                            [journal_anrop(2), tool('klar', 12, sammanfattning='Filen finns.')]], gh, o=o)
        self.assertIs(o['_k1_paket'], False)  # K1 körs inte här, och https://zeus-project-zeus.vercel.app finns inte
        self.assertTrue(res['ok'])
        self.assertTrue(res['vantar_pa_agaren'])
        self.assertNotIn('PUT', [m for m, _, _ in gh.anrop])  # aldrig en merge
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_sjalv_granskad'])
        args = [a for n, a in db.rpcs if n == 'zeus_sjalv_granskad'][0]
        self.assertEqual((args['p_order'], args['p_pr'], args['p_head']), (order()['order_id'], 7, res['head']))
        # Grenen zeus/s-<order>-<run> mot main; ORDER.md finns aldrig i PR:en; main är orörd.
        self.assertEqual(sorted(self.branch_files()), ['docs/plan/sjalv.md', 'docs/zeus/builds/11111111-bbbb-4333-8444-555555555555.md'])
        pulls = [b for m, p, b in gh.anrop if m == 'POST' and p == '/repos/Carneteg/Project-Zeus/pulls']
        self.assertEqual((pulls[0]['head'], pulls[0]['base']), ('zeus/s-11111111-123', 'main'))
        main = subprocess.run(['git', '--git-dir', str(self.bare), 'rev-parse', 'main'], capture_output=True, text=True).stdout
        self.assertEqual(main.strip(), self.main)
        # Spärren prövade ändringarna före commit och den slutliga diffen före push; provet kördes.
        self.assertEqual(len(self.vakter), 2)
        self.assertEqual(sorted(self.vakter[1]), ['docs/plan/sjalv.md', 'docs/zeus/builds/11111111-bbbb-4333-8444-555555555555.md'])
        self.assertEqual(len(self.prov), 1)
        self.assertEqual(self.tokens, [dict(github_app.BUILD_READ_PERMISSIONS), dict(github_app.PUBLISH_PERMISSIONS)])

    def test_rod_ci_underkanns_som_i_projektvagen(self):
        gh = FakeGitHub(ci='failure')
        res, db = self.kor([[tool('write_file', 1, sokvag='docs/plan/sjalv.md', innehall='x')],
                            [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], gh)
        self.assertFalse(res['ok'])
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskad'])
        self.assertIs(db.rpcs[-1][1]['p_godkand'], False)
        self.assertNotIn('PUT', [m for m, _, _ in gh.anrop])

    def test_nekad_fil_fran_containern_pushas_aldrig(self):
        # Ordern tillåter cloud/, men containern skriver appnyckelns kod: spärren stoppar före commit.
        def sandbox(root, cmd, **kw):
            (Path(root) / 'cloud' / 'github_app.py').write_text('# ändrad\n')
            return 0, 'ok'
        db = FakeDb()
        with self.assertRaises(pb.ByggFel) as cm:
            self.kor([[tool('write_file', 1, sokvag='cloud/ny.py', innehall='x = 1\n')], [tool('run', 2, kommando='x')],
                      [journal_anrop(3), tool('klar', 13, sammanfattning='klart')]], FakeGitHub(), db=db, sandbox=sandbox)
        self.assertIn('cloud/github_app.py', str(cm.exception))
        self.assertEqual(db.namn(), [])
        self.assertEqual(len(self.tokens), 1)  # publiceringens nyckel hämtades aldrig
        self.assertFalse(subprocess.run(['git', '--git-dir', str(self.bare), 'branch', '--list', 'zeus/*'],
                                        capture_output=True, text=True).stdout.strip())

    def test_rott_prov_pushar_inget(self):
        def prov(wt, paths):
            raise pb.ByggFel('provet python3 -m unittest discover -s cloud gick inte igenom')
        db = FakeDb()
        with self.assertRaises(pb.ByggFel):
            self.kor([[tool('write_file', 1, sokvag='docs/plan/sjalv.md', innehall='x')],
                      [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], FakeGitHub(), db=db, prov=prov)
        self.assertEqual((db.namn(), len(self.tokens)), ([], 1))

    def test_github_klienten_bara_zeus_repo_och_ingen_merge(self):
        for repo in ('zeus-projekt/polymorphic', 'Carneteg/zeus-produkter', 'Carneteg/project-zeus'):
            with self.subTest(repo=repo), self.assertRaises(pb.ByggFel):
                sb.GitHub(repo, 'tok-1', FakeGitHub())
        gh = FakeGitHub()
        with self.assertRaises(pb.ByggFel):
            sb.GitHub('Carneteg/Project-Zeus', 'tok-1', gh).merge(7, 'a' * 40, 'x')
        self.assertEqual(gh.anrop, [])


class Nyckeln(unittest.TestCase):
    def setUp(self):
        self.calls = []

    def request(self, host, path, headers, maximum, *, method='GET', body=None):
        self.calls.append((path, method, json.loads(body) if body else None))
        if path == '/repos/Carneteg/Project-Zeus/installation':
            return 200, json.dumps({'id': 77, 'account': {'login': 'Carneteg'}}).encode()
        if path == '/app/installations/77/access_tokens':
            return 201, json.dumps({'token': 'ghs_' + 'x' * 36}).encode()
        return 404, b'{}'

    def test_bara_zeus_repo_och_begransade_ratter(self):
        tok = github_app.installation_token_sjalv('12345', KEY, request=self.request, sign=lambda m, k: b's' * 256)
        self.assertTrue(tok.startswith('ghs_'))
        self.assertEqual([c[0] for c in self.calls], ['/repos/Carneteg/Project-Zeus/installation', '/app/installations/77/access_tokens'])
        self.assertEqual(self.calls[1][2], {'permissions': {'contents': 'write', 'pull_requests': 'write', 'checks': 'read',
                                                            'statuses': 'read', 'metadata': 'read'},
                                            'repositories': ['Project-Zeus']})
        github_app.installation_token_sjalv('12345', KEY, permissions=github_app.BUILD_READ_PERMISSIONS,
                                            request=self.request, sign=lambda m, k: b's' * 256)
        self.assertEqual(self.calls[-1][2], {'permissions': {'contents': 'read', 'metadata': 'read'},
                                             'repositories': ['Project-Zeus']})

    def test_administration_workflows_och_skrivbara_checks_nekas_fore_anrop(self):
        for perms in ({'administration': 'write'}, {'workflows': 'write'}, {'checks': 'write'}, {'statuses': 'write'},
                      {'contents': 'admin'}, {'secrets': 'read'}):
            with self.subTest(perms=perms), self.assertRaises(github_app.AppTokenError):
                github_app.installation_token_sjalv('12345', KEY, permissions=perms, request=self.request,
                                                    sign=lambda m, k: b's' * 256)
        self.assertEqual(self.calls, [])

    def test_installation_i_annat_konto_nekas(self):
        def request(host, path, headers, maximum, *, method='GET', body=None):
            return 200, json.dumps({'id': 77, 'account': {'login': 'zeus-projekt'}}).encode()
        with self.assertRaises(github_app.AppTokenError):
            github_app.installation_token_sjalv('12345', KEY, request=request, sign=lambda m, k: b's' * 256)


class Main(unittest.TestCase):
    def env(self, **kw):
        e = {'ZEUS_KORNING_ID': '11111111-2222-4333-8444-555555555555', 'GITHUB_RUN_ID': '9',
             'GITHUB_RUN_ATTEMPT': '1', 'SUPABASE_URL': 'https://x', 'SUPABASE_SERVICE_ROLE_KEY': 'k',
             'GITHUB_SHA': 'abcdef1234567890'}
        e.update(kw)
        return e

    def client(self, start, pa):
        log = []

        class Q:
            def __init__(self, name, value=None):
                self.name, self.value = name, value

            def select(self, *a):
                return self

            def eq(self, k, v):
                if k == 'nyckel':
                    log.append(('installning', v))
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
                                'zeus_installningar': [{'varde': pa}]}.get(name, []))

            def rpc(self, name, args):
                log.append(('rpc', name, args))
                return Q(name, start if name == 'zeus_moln_bygge_start' else None)
        return C(), log

    def test_avstangt_sjalvbygge_bygger_inget(self):
        orig = github_app.installation_token_sjalv
        anrop = []
        github_app.installation_token_sjalv = lambda *a, **k: anrop.append(a) or 'tok'
        try:
            for pa in (False, None, 'true', 1):
                with self.subTest(pa=pa):
                    c, log = self.client(order(), pa)
                    self.assertEqual(sb.main(self.env(), make_client=lambda: c), 1)
                    self.assertIn(('installning', 'sjalvbygge.pa'), log)
                    upd = [x for x in log if x[0] == 'update'][0][2]
                    self.assertEqual(upd['status'], 'failed')
                    self.assertIn('sjalvbygge.pa', upd['error'])
                    klar = [x for x in log if x[1] == 'zeus_moln_klar'][0][2]
                    self.assertEqual((klar['p_utfall'], klar['p_orsak']), ('misslyckad', 'bygge_fel'))
                    f = [x for x in log if x[1] == 'zeus_forsok_logga'][0][2]
                    self.assertEqual(f['p_utfall']['version'], 'abcdef123456 zeus_sjalvbygge_v1')
        finally:
            github_app.installation_token_sjalv = orig
        self.assertEqual(anrop, [])

    def test_paslaget_men_fel_repo_nekas_fore_nycklar(self):
        c, log = self.client(projektorder(), True)
        self.assertEqual(sb.main(self.env(), make_client=lambda: c), 1)
        self.assertIn('Carneteg/Project-Zeus', [x for x in log if x[0] == 'update'][0][2]['error'])

    def test_paslaget_ger_sjalvbyggets_tillval(self):
        class Db:
            def installning(self, k):
                return True if k == 'sjalvbygge.pa' else None
        kw = sb.forbered(order(), Db(), self.env())
        self.assertIs(kw['automerge'], False)
        self.assertIs(kw['github'], sb.GitHub)
        self.assertIs(kw['vakt'], sv.provad)
        self.assertIs(kw['orderfil_i_pr'], False)
        self.assertEqual(kw['branch'], 'zeus/s-11111111-9')
        self.assertIs(kw['sandbox'], sb.sandbox)

    def test_omkorning_nekas(self):
        self.assertEqual(sb.main(self.env(GITHUB_RUN_ATTEMPT='2'), make_client=lambda: None), 64)

    def test_projektvagen_anvander_fortfarande_organisationens_nyckel(self):
        c, log = Main.client(self, projektorder(repo='Carneteg/Project-Zeus', slug='project-zeus'), 'Carneteg')
        self.assertEqual(pp.main(self.env(), make_client=lambda: c), 1)
        self.assertIn('organisation', [x for x in log if x[0] == 'update'][0][2]['error'])


class Sandladan(unittest.TestCase):
    def test_alltid_utan_nat_i_sjalvbyggets_bild(self):
        kor = []

        def run(cmd, **kw):
            kor.append(cmd)

            class R:
                returncode, stdout, stderr = 0, b'ok', b''
            return R()
        with tempfile.TemporaryDirectory() as tmp:
            sb.sandbox(tmp, ['npm', 'ci'], network=True, run=run)
        docker = kor[0]
        self.assertEqual(docker[docker.index('--network') + 1], 'none')
        self.assertIn(sb.image_tag(), docker)
        self.assertIn('--read-only', docker)
        self.assertEqual(docker[docker.index('--cap-drop') + 1], 'ALL')

    def test_bilden_ar_last_med_digest(self):
        src = sb.DOCKERFILE.read_text()
        froms = [ln.split()[1] for ln in src.splitlines() if ln.startswith('FROM ')]
        self.assertEqual(froms, [pb.IMAGE, sandlada.IMAGE])
        for f in froms:
            self.assertRegex(f, r'@sha256:[0-9a-f]{64}$')
        self.assertTrue(sb.image_tag().startswith('zeus-sjalv-sandlada:'))

    def test_sidproven_ar_samma_som_i_ci(self):
        lista = sb.sidprov(ROOT)
        self.assertIn('sites-admin/test-keys.cjs', lista)
        ci = (ROOT / '.github' / 'workflows' / 'kontrakt.yml').read_text()
        for f in lista:
            self.assertIn('node ' + f, ci)

    def test_provet_kor_molnet_och_sidan_bara_nar_den_andras(self):
        kor = []

        def sandbox(wt, cmd, **kw):
            kor.append(cmd)
            return 0, 'ok'
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / '.github' / 'workflows').mkdir(parents=True)
            (Path(tmp) / '.github' / 'workflows' / 'kontrakt.yml').write_text(
                'run: |\n          node sites-admin/build.mjs --check\n          node sites-admin/test-keys.cjs\n'
                '          node sites-admin/test-keys.cjs\n')
            sb.prov(tmp, ['cloud/x.py'], sandbox=sandbox)
            self.assertEqual(kor, [list(sb.PROV_MOLN)])
            kor.clear()
            sb.prov(tmp, ['sites-admin/src/x.js'], sandbox=sandbox)
            self.assertEqual(kor, [list(sb.PROV_MOLN), list(sb.PROV_BYGG), list(sb.PROV_SIDA),
                                   ['node', 'sites-admin/test-keys.cjs']])
            with self.assertRaises(pb.ByggFel):
                sb.prov(tmp, ['cloud/x.py'], sandbox=lambda wt, cmd, **kw: (1, 'FAILED'))


class Workflowet(unittest.TestCase):
    def test_grindar_i_flodet(self):
        src = (ROOT / '.github' / 'workflows' / 'zeus-sjalvbygge.yml').read_text()
        self.assertIn('  workflow_dispatch:\n    inputs:\n      korning_id:', src)
        for trigger in ('schedule:', 'push:', 'pull_request', 'workflow_run'):
            self.assertNotIn(trigger, src)
        self.assertIn("github.ref == 'refs/heads/main' && github.run_attempt == 1", src)
        self.assertIn('group: zeus-build-${{ inputs.korning_id }}\n  cancel-in-progress: false', src)
        self.assertIn('    environment: zeus-cloud\n', src)
        self.assertIn('timeout-minutes: 40', src)
        self.assertIn('persist-credentials: false', src)
        # GITHUB_TOKEN får bara läsa innehållet; inga andra rättigheter någonstans i filen.
        self.assertIn('permissions:\n  contents: read\nconcurrency:', src)
        self.assertEqual(src.count('permissions:'), 1)
        for ratt in ('write', 'pull-requests', 'id-token', 'actions:'):
            self.assertNotIn(ratt, src)
        aterstall = (ROOT / '.github' / 'workflows' / 'zeus-aterstall.yml').read_text()
        uses = [ln.strip() for ln in src.splitlines() if 'uses:' in ln]
        self.assertEqual(uses, [ln.strip() for ln in aterstall.splitlines() if 'uses:' in ln])
        for line in uses:
            self.assertRegex(line, r'@[0-9a-f]{40}$')
        self.assertIn('pip install --require-hashes --no-deps -r requirements-cloud.txt', src)
        # Proven och sandlådans bild före nycklarna; nycklarna finns bara i sista steget.
        steg = src.split('      - ')
        med = [s for s in steg if 'secrets.' in s]
        self.assertEqual(len(med), 1)
        self.assertTrue(med[0].startswith('name: Build exactly the requested self-build order'))
        self.assertIn('run: python cloud/sjalvbygge.py', med[0])
        self.assertLess(src.index('python -m unittest cloud.test_sjalvbygge'), src.index('secrets.'))
        self.assertLess(src.index('build_image()'), src.index('secrets.'))

    def test_databasen_startar_sjalvbygget_bara_for_cellen(self):
        sql = (ROOT / 'supabase' / 'migrations' / '211_sjalvbygge.sql').read_text(encoding='utf-8')
        self.assertIn("then 'zeus-sjalvbygge.yml'", sql)
        self.assertIn("coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)", sql)
        self.assertNotIn('create or replace function zeus_projekt_repo_giltigt', sql)
        self.assertIn("('sjalvbygge.pa', 'false', 'false', 'bool'", sql)


if __name__ == '__main__':
    unittest.main()
