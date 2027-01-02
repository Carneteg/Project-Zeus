"""Prov för steg 3: ordern från körning till PR, CI, granskning och utfall (utan nät).

Ett lokalt bare-repo står för projektrepot; git-anropen till github.com skrivs om till det.
GitHub-API:t och växeln är attrappar. Inga nycklar finns i provet.
"""
import contextlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import projektpr as pp  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402
from cloud import forbedomning as fbm  # noqa: E402
from cloud import sjalvbygge as sb  # noqa: E402
from cloud.test_projektbygge import FakeVaxel, order, tool, text as meddelande_text, journal as _journal_anrop  # noqa: E402


def journal_anrop(i, del_nr=1):
    return _journal_anrop(i, del_nr, sokvag=pb.journal_path(order()))

URL = 'https://github.com/zeus-projekt/polymorphic.git'


def sh(*cmd, cwd=None):
    subprocess.run(cmd, cwd=cwd, check=True, capture_output=True)


# Självbyggets GitHub (sjalvbygge.GitHub) ärver ci() och är den enda som läser CI i Zeus eget repo.
ZEUS = 'Carneteg/Project-Zeus'


class FakeGitHub:
    def __init__(self, ci='success', merge=200):
        self.ci, self.merge_status, self.anrop = ci, merge, []
        self.andra_runs, self.statuses = [], []
        # #1134: statusar per commit. Ett värde är en lista med statusar, eller en lista med sådana listor som
        # lämnas ut en i taget (den sista står kvar), så att en deploy kan gå från pending till success.
        self.sha_statuses = {}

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
            sha = path.split('/commits/')[1].split('/')[0]
            if sha in self.sha_statuses:
                v = self.sha_statuses[sha]
                if v and isinstance(v[0], list):
                    v = v.pop(0) if len(v) > 1 else v[0]
                return 200, json.dumps({'statuses': v}).encode()
            return 200, json.dumps({'statuses': self.statuses}).encode()
        if method == 'PUT' and path.endswith('/merge'):
            return self.merge_status, json.dumps({'merged': self.merge_status == 200, 'sha': 'f' * 40}).encode()
        return 404, b'{}'


def lasta_regler():
    """De fem låsta skyddsreglerna ur migration 203, så att molnbygget provas med exakt samma mönster."""
    import re
    sql = (ROOT / 'supabase/migrations/203_forbedomning.sql').read_text(encoding='utf-8')
    block = sql.split('insert into zeus_skyddsregler (project_id, namn, beskrivning, plats, monster, utfall, last) values')[1]
    block = block.split('on conflict do nothing;')[0]
    rader = re.findall(r"\(null, '([a-z_]+)', '[^']*',\s*array\[([^\]]*)\], '((?:[^']|'')*)', '(varna|blockera)', true\)", block)
    return [{'id': i, 'namn': n, 'plats': re.findall(r"'([a-z]+)'", pl), 'monster': m.replace("''", "'"), 'utfall': u}
            for i, (n, pl, m, u) in enumerate(rader, 1)]


class FakeDb:
    def __init__(self, kontext=None):
        self.rpcs, self.uppdrag, self.bilder = [], [], []
        self.kontext = kontext if kontext is not None else {'skyddsregler': lasta_regler(), 'kriterier': [], 'brief': None,
                                                            'webbadress': None}

    def rpc(self, name, args):
        self.rpcs.append((name, args))
        if name == 'zeus_byggorder_kontext':
            return self.kontext
        return {'nasta_order': None} if name == 'zeus_byggorder_granskad' else None

    def ladda_upp_bevis(self, sokvag, data):
        self.bilder.append((sokvag, data))

    def namn(self, utan=('zeus_byggorder_kontext', 'zeus_bevis_logga', 'zeus_skyddsbrott_logga')):
        return [n for n, _ in self.rpcs if n not in utan]

    def avsluta_uppdrag(self, task_id, ok, text):
        self.uppdrag.append((ok, text))


class FakeGranskare(FakeVaxel):
    """Svarar som den familj anropet låser (projektvägen frågar en familj i taget), annars som den givna modellen.
    fel: {familj: meddelande} ger Växelns fel för den familjen."""

    def __init__(self, svar, modell, fel=None):
        super().__init__(svar)
        self.modell, self.fel, self.modeller = modell, fel or {}, set()

    def create(self, **req):
        familj = (req.get('las_familjer') or [None])[0]
        if familj in self.fel:
            self.anrop.append(req)
            raise pb.ByggFel(self.fel[familj])
        svar = super().create(**req)
        self.modeller.add(f'{familj}/granskare' if familj and self.modell == 'anthropic/x' else self.modell)
        return svar


def utlatande(godkand=True, motivering='Ordern är uppfylld och CI är grön.', kriterier=(), fynd=()):
    return [{'type': 'tool_use', 'id': 'g', 'name': 'utlatande', 'input': {
        'godkand': godkand, 'motivering': motivering, 'kriterier': list(kriterier),
        **({} if fynd is None else {'fynd': [{'typ': t, 'text': x} for t, x in fynd]})}}]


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

    def kor(self, svar, gh, granskning=None, db=None, *, familjer=None, granskarens_modell='anthropic/x',
            run_id=123, typad=False, bevis=None, prov=None, granskarfel=None, provning=None, byggkvitto_535=False, publicering=None, **kw):
        db = db or FakeDb()
        granskare = FakeGranskare(granskning or [utlatande()], granskarens_modell, granskarfel)
        byggare = FakeVaxel(svar)
        fabrik = {'koda-liten': byggare, 'granska': granskare}
        res = pp.run_order(order(**kw), db=db, tokens=self.token,
                           vaxel_factory=lambda klass, pv: fabrik[klass], workroot=self.work / 'r',
                           run_id=run_id, request=gh, byggkvitto_535=byggkvitto_535, sandbox=lambda root, cmd, **k: (0, 'ok'),
                           run=self.run_git, sleep=lambda s: None, granskarfamiljer=familjer, prov=prov,
                           **({'granskning_typad': True} if typad else {}), **({'bevis': bevis} if bevis else {}), **({'provning': provning} if provning else {}),
                           **({'publicering': publicering} if publicering else {}))
        return res, db, granskare

    # Ägarbeslutet 2026-12-24: på projektvägen stoppar sakfel mergen, övriga fynd följs upp, och utan granskning ingen merge.
    BYGG = [[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
            [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]]

    def test_ett_byggkvitto_fore_inlamning_trots_flera_varv_och_granskning(self):
        db = FakeDb()
        db.kontext['brief'] = {'produkt': 'Privat produkt'}
        self.kor(self.BYGG, FakeGitHub(), db=db, run_id=456, byggkvitto_535=True)
        namn = db.namn(utan=())
        self.assertIn('zeus_byggkvitto_535', pp.RPC)
        self.assertEqual(namn.count('zeus_byggkvitto_535'), 1)
        i = namn.index('zeus_byggkvitto_535')
        self.assertLess(i, namn.index('zeus_byggorder_inlamnad'))
        self.assertEqual(db.rpcs[i][1]['p_run'], 456)
        self.assertEqual(db.rpcs[i][1]['p_order'], order()['order_id'])

    def test_github_som_inte_svarar_vid_publiceringen_kors_inte_om(self):
        """Då är bygget redan betalt; en omkörning skulle bygga allt en gång till."""
        def token(perms):
            if perms != pp.github_app.BUILD_READ_PERMISSIONS:
                raise pp.github_app.GitHubSvaradeInte('installation')
            return 'tok'
        with mock.patch.object(self, 'token', token), self.assertRaises(pp.github_app.AppTokenError) as e:
            self.kor(self.BYGG, FakeGitHub())
        self.assertEqual(str(e.exception), 'installation')

    def merges(self, gh):
        return [b for m, p, b in gh.anrop if m == 'PUT' and p.endswith('/merge')]

    def kommentarer(self, gh):
        return [b['body'] for m, p, b in gh.anrop if m == 'POST' and p.endswith('/issues/7/comments')]

    FAMILJER = staticmethod(lambda: ['anthropic', 'openai', 'xiaomi_mimo'])  # byggaren är anthropic

    def typat(self, gh, svar=None, **kw):
        return self.kor(self.BYGG, gh, svar, granskare=None, typad=True, **{'familjer': self.FAMILJER, **kw})

    def hindrad(self, gh, res, db):
        """Ingen granskning, alltså ingen merge: hindret är anmält och delen är inte underkänd (ingen rättning)."""
        self.assertEqual((res['ok'], res['verifieringsarbete']), (False, 'reservgranskare_saknas'))
        self.assertEqual(self.merges(gh), [])
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskningshinder'])

    def test_sakfel_stoppar_mergen_och_ger_en_rattning(self):
        gh = FakeGitHub()
        res, db, _ = self.typat(gh, [utlatande(False, 'Räkningen är fel på omställningsdygnen.', fynd=[
            ('sakfel', 'elpris.js slår ihop de två timmarna 02 i oktober, så snittet blir fel.'),
            ('process', 'Journalen saknar rubriken för delen.')])])
        self.assertEqual((res['ok'], res['granskning']), (False, 'sakfel'))
        self.assertEqual(self.merges(gh), [])
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskad'])
        args = db.rpcs[-1][1]
        self.assertIs(args['p_godkand'], False)
        self.assertTrue(args['p_motivering'].startswith('Granskaren: Sakfel: elpris.js slår ihop'))
        self.assertNotIn('Journalen', args['p_motivering'])  # rättningen gäller felet
        self.assertIn('stoppar mergen', self.kommentarer(gh)[0])

    # 539: granskaren lämnar det arbetssätt som löste felet, bara i en godkänd rättning.
    RATTMAL = order()['mal'] + '\n\nRättning 1 av 2. Granskningen underkände förra försöket: Granskaren: Sakfel: elpris.js räknar fel.'
    RAD = 'Räkna dygnets timmar ur tidsstämpeln i elpris.js, aldrig ur listans ordning.'

    def rattning(self, rad=RAD, *, mal=RATTMAL, db=None, run_id=123, mer=None, **kw):
        svar = utlatande(**kw)
        svar[0]['input']['arbetssatt'] = rad
        gh = FakeGitHub()
        res, db, granskare = self.typat(gh, [svar], mal=mal, db=db, run_id=run_id, **(mer or {}))
        return res, [a for n, a in db.rpcs if n == 'zeus_projektlardom_spara_539'], db, granskare

    def test_godkand_rattning_sparar_granskarens_arbetssatt(self):
        res, sparade, db, granskare = self.rattning('  ' + self.RAD.replace(' ', '\n', 1))
        self.assertTrue(res['ok'])
        self.assertEqual(sparade, [{'p_order': order()['order_id'], 'p_arbetssatt': self.RAD}])
        self.assertEqual(db.namn()[-1], 'zeus_projektlardom_spara_539')
        req = granskare.anrop[0]
        self.assertIn(pp.GRANSKA_ARBETSSATT, req['system'])
        self.assertIn('arbetssatt', req['tools'][0]['input_schema']['properties'])
        self.assertNotIn('arbetssatt', req['tools'][0]['input_schema']['required'])
        self.assertNotIn('arbetssatt', pp.GRANSKA_TOOL_TYPAD['input_schema']['properties'])

    def test_forsta_forsoket_fragar_inte_och_sparar_inte(self):
        res, sparade, _, granskare = self.rattning(mal=order()['mal'])
        self.assertTrue(res['ok'])
        self.assertEqual(sparade, [])
        self.assertNotIn(pp.GRANSKA_ARBETSSATT, granskare.anrop[0]['system'])
        self.assertNotIn('arbetssatt', granskare.anrop[0]['tools'][0]['input_schema']['properties'])

    def test_bara_den_senaste_rubriken_raknas_som_rattning(self):
        # Rubrikerna så som 251, 513 och 521 skriver dem efter det gamla målet.
        for rubrik in ('Utredningsorder (251): CI föll', 'Nytt försök efter ägarens ja. Granskarens fel i koden: x',
                       'Nytt försök som Zeus startar själv. Det förra försöket stoppades av: x'):
            with self.subTest(rubrik):
                self.assertFalse(pp.ar_rattning({'mal': self.RATTMAL + '\n\n' + rubrik}))
                self.assertTrue(pp.ar_rattning({'mal': 'Mål.\n\n' + rubrik + self.RATTMAL}))
        self.assertTrue(pp.ar_rattning({'mal': self.RATTMAL + '\n\nRättning 2 av 2. ' + pp.RATTNING + 'Ett annat fel.'}))
        self.assertFalse(pp.ar_rattning({'mal': 'Mål. ' + pp.RATTNING + '\n\nKlart när:\n- Sidan finns.'}))  # felet klipptes bort av ett långt mål
        kallor = ''.join((ROOT / 'supabase/migrations' / f).read_text(encoding='utf-8') for f in (
            '251_nasta_atgard.sql', '513_omstart_av_stoppad_del.sql', '521_sjalvstart.sql'))
        for rubrik in pp.ANDRA_FORSOK:  # byter databasen ord måste listan följa med
            self.assertIn(rubrik.replace('\n', '\\n'), kallor)

    def test_del_som_faller_efter_mergen_sparar_inget(self):
        def publicering(order, db, gh, sha, *, sleep):
            order['_k1_byggd'] = {}
            return {'klar': False, 'text': 'kvittot är ofullständigt'}

        def provning(*a):
            return {'utfall': 'underkand', 'motivering': 'Provaren: Dubbelklick ger två bokningar.', 'kostnad_sek': 0}
        provning.forhinder = lambda *a: None
        res, sparade, _, _ = self.rattning(mer={'publicering': publicering})
        self.assertEqual((res['ok'], res['granskning'], sparade), (False, 'godkand', []))
        self.work = self.work.parent / 'provaren'
        self.work.mkdir()
        with mock.patch.object(pp, 'provarunderlag', return_value={'krav': []}), \
                mock.patch.object(pp, 'vanta_deploy', return_value='klar'):
            res, sparade, _, _ = self.rattning(run_id=402, mer={'provning': provning})
        self.assertEqual((res['ok'], res['granskning'], sparade), (False, 'godkand', []))

    def test_ouppfyllt_kriterium_sparar_inget(self):
        db = FakeDb(kontext={**FakeDb().kontext, 'kriterier': [{'nr': 1, 'text': 'Målet är gjort.'}]})
        res, sparade, _, _ = self.rattning(db=db, godkand=False, kriterier=[
            {'nr': 1, 'uppfyllt': False, 'motivering': 'Provet syns inte.'}], fynd=[('bevis_saknas', 'Provet syns inte i diffen.')])
        self.assertEqual((res['ok'], sparade), (True, []))

    def test_underkand_rattning_sparar_inget(self):
        res, sparade, _, _ = self.rattning(godkand=False, fynd=[('sakfel', 'elpris.js räknar fortfarande fel i oktober.')])
        self.assertEqual((res['ok'], sparade), (False, []))

    def test_oanvandbart_arbetssatt_sparas_inte_och_stoppar_inget(self):
        for nr, rad in enumerate(('', 'För kort.', 'x' * 251, None, 7, ['lista'], self.RAD + ' sk-ant-' + 'a1' * 20)):
            with self.subTest(rad=str(rad)[:20]):
                self.work = self.work.parent / f'rad{nr}'
                self.work.mkdir()
                res, sparade, _, _ = self.rattning(rad, run_id=400 + nr)
                self.assertEqual((res['ok'], sparade), (True, []))

    def test_databasens_nej_till_arbetssattet_andrar_inte_utfallet(self):
        class Nej(FakeDb):
            fel = RuntimeError('zeus_spärr: 539')

            def rpc(self, name, args):
                svar = super().rpc(name, args)
                if name == 'zeus_projektlardom_spara_539':
                    raise self.fel
                return svar
        res, sparade, _, _ = self.rattning(db=Nej())
        self.assertEqual((res['ok'], len(sparade)), (True, 1))
        avbrott = Nej()
        avbrott.fel = pp.Avbruten()
        self.work = self.work.parent / 'avbrott'
        self.work.mkdir()
        with self.assertRaises(pp.Avbruten):  # GitHubs avbrott sväljs aldrig
            self.rattning(db=avbrott, run_id=401)

    def test_godkand_med_ett_sakfel_stoppar_anda(self):
        gh = FakeGitHub()
        res, _, _ = self.typat(gh, [utlatande(True, fynd=[('sakfel', 'Priset visas i öre men märks som kronor.')])])
        self.assertEqual((res['ok'], res['granskning'], self.merges(gh)), (False, 'sakfel', []))

    def test_bevis_saknas_och_process_mergas_och_foljs_upp(self):
        gh = FakeGitHub()
        res, db, _ = self.typat(gh, [utlatande(False, 'Koden stämmer men provet syns inte.', fynd=[
            ('bevis_saknas', 'Provets kontroll av markören syns inte i diffen.'),
            ('process', 'Journalen saknar rubriken för delen.')])])
        self.assertEqual((res['ok'], res['granskning'], len(self.merges(gh))), (True, 'uppfoljning', 1))
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskad', 'zeus_granskning_uppfoljning_508'])
        args = db.rpcs[-1][1]
        self.assertEqual((args['p_order'], args['p_pr'], args['p_head']), (order()['order_id'], res['pr'], res['head']))
        self.assertEqual([f['typ'] for f in args['p_fynd']], ['bevis_saknas', 'process'])
        self.assertIn('stoppar inte', self.kommentarer(gh)[0])

    PLAN = [{'nr': 10, 'titel': 'Publicering', 'mal': 'Adresser och\nsäkerhetsheaders.', 'sokvagar': ['vercel.json', 'index.html']}]

    OK1 = [{'nr': 1, 'uppfyllt': True, 'motivering': 'Syns i diffen.'}]

    def med_plan(self, svar, delar=None):
        gh = FakeGitHub()
        db = FakeDb(kontext={**FakeDb().kontext, 'kriterier': [{'nr': 1, 'text': 'Målet är gjort.'}]})
        db.andra_delar = mock.Mock(side_effect=[self.PLAN if delar is None else delar])
        res, _, granskare = self.typat(gh, [svar], db=db)
        return res, granskare.anrop[0]['system'], granskare.anrop[0]['messages'][0]['content'], gh

    def test_krav_som_en_namngiven_annan_del_bygger_stoppar_inte(self):
        # Pant del 2 och 9 (2026-12-26): kravet hörde till filer som bara en senare del får ändra.
        res, system, text, gh = self.med_plan(utlatande(False, 'Delen är gjord, adressen saknas.', kriterier=[
            {'nr': 1, 'uppfyllt': False, 'motivering': 'Adressen /om kräver vercel.json.'}],
            fynd=[('bevis_saknas', 'Del 10: adressen /om kräver vercel.json.')]))
        self.assertEqual((res['ok'], res['granskning'], len(self.merges(gh))), (True, 'uppfoljning', 1))
        self.assertIn(pp.GRANSKA_PLANDEL, system)
        self.assertIn('- Del 10: Publicering. Mål: Adresser och säkerhetsheaders. Filer: `vercel.json`, `index.html`', text)

    def test_sakfel_i_den_egna_delen_stoppar_ocksa_med_planen(self):
        res, system, _, gh = self.med_plan(utlatande(False, 'Länken saknas.', kriterier=self.OK1, fynd=[
            ('sakfel', 'index.html saknar länken till om.html.'), ('bevis_saknas', 'Del 10: adressen /om kräver vercel.json.')]))
        self.assertEqual((res['ok'], res['granskning'], self.merges(gh)), (False, 'sakfel', []))
        self.assertIn('Går kravet att uppfylla i orderns egna filer är det ett sakfel', system)
        self.assertIn('Hittar du ingen sådan del gäller inget undantag', system)

    def test_utan_andra_delar_eller_vid_lasfel_galler_inget_undantag(self):
        for delar in ([], [{'nr': 3, 'titel': 'Utan filer'}]):
            self.assertEqual(pp.pb.plandelar_md(delar), '')
        res, system, text, _ = self.med_plan(utlatande(kriterier=self.OK1), RuntimeError('x'))
        self.assertTrue(res['ok'])
        self.assertNotIn(pp.GRANSKA_PLANDEL, system)
        self.assertNotIn('Planens andra delar', text)

    def test_byggaren_ser_planens_andra_delar_i_ordern(self):
        o = {**order(), 'plandelar_md': pp.pb.plandelar_md(self.PLAN)}
        self.assertIn('Byggaren: stoppa inte för ett sådant krav', pp.pb.order_md(o))
        self.assertNotIn('Planens andra delar', pp.pb.order_md(order()))

    def test_andra_delar_ar_planens_utom_den_egna_och_de_godkanda(self):
        class Tabell:
            def __init__(self, namn):
                self.namn, self.filter = namn, {}

            def select(self, _):
                return self

            def eq(self, k, v):
                self.filter[k] = v
                return self

            def execute(self):
                if self.namn == 'zeus_byggplaner':
                    data = [{'delar': [{'nr': n} for n in (1, 2, 3)]}]
                else:
                    data = [{'del_nr': 1}] if 'status' in self.filter else [{'plan_id': 'p', 'del_nr': 2}]
                return mock.Mock(data=data)
        klient = mock.Mock(table=Tabell)
        self.assertEqual(pp.Databas(klient, 'w').andra_delar('o'), [{'nr': 3}])

    def test_mergad_del_loggas_utan_de_kriterier_som_saknar_bevis(self):
        kontext = {**FakeDb().kontext, 'kriterier': [{'nr': 1, 'text': 'Målet är gjort.'}, {'nr': 2, 'text': 'Det finns prov.'}]}
        historik = {}
        res, _, _ = self.typat(FakeGitHub(), [utlatande(False, 'Koden stämmer men provet syns inte.', kriterier=[
            {'nr': 1, 'uppfyllt': True, 'motivering': 'Syns i diffen.'}, {'nr': 2, 'uppfyllt': False, 'motivering': 'Syns inte.'}],
            fynd=[('bevis_saknas', 'Provets kontroll av markören syns inte i diffen.')])], db=FakeDb(kontext=kontext), _forsok=historik)
        self.assertTrue(res['ok'])
        self.assertEqual([k['nr'] for k in historik['kriterier']], [1])
        self.assertIn('kriterium 2 är uppfyllt: Syns inte.', res['granskningsfynd'][-1]['text'])

    def test_forsta_databasdelen_i_ett_nytt_projekt_far_grunden_i_samma_pr(self):
        from cloud import test_grund as tg
        seed = Path(self.tmp.name) / 'seed'
        tg.nytt_repo(seed)
        sh('git', 'add', '-A', cwd=seed)
        sh('git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'mall', cwd=seed)
        sh('git', 'push', '-q', str(self.bare), 'main', cwd=seed)
        bygg = [[tool('read_file', 1, sokvag='ORDER.md'), tool('write_file', 2, sokvag='api/_db.js', innehall='egen'),
                 tool('write_file', 3, sokvag='db/migrationer/001_skapa.sql', innehall=tg.SQL)], self.BYGG[1]]
        gh, historik = FakeGitHub(), {}
        res, db, granskare = self.kor(bygg, gh, granskare=None, typad=True, familjer=self.FAMILJER, _forsok=historik,
                                      sokvagar=tg.VAGAR)
        self.assertTrue(res['ok'], res)  # skyddsreglerna och sökvägsspärren släpper fram Zeus egna filer
        self.assertIn('api/_db.js', historik['grund'])
        # Zeus grund är ingen leverans, inte heller när orderns sökvägar täcker den.
        for n, vagar in enumerate((tg.VAGAR, ['db/migrationer/001_skapa.sql', 'api/rad.js', 'tests/'], ['db/', 'api/', 'index.html'])):
            with self.subTest(vagar), self.assertRaisesRegex(pb.ByggFel, 'byggaren ändrade inga filer'):
                shutil.rmtree(self.work / 'r')
                self.kor([self.BYGG[1]], FakeGitHub(), typad=True, familjer=self.FAMILJER, sokvagar=vagar, run_id=124 + n)
        visa = lambda f: subprocess.run(['git', 'show', f"{res['head']}:{f}"], cwd=self.bare, capture_output=True, text=True).stdout
        self.assertIn("import pg from 'pg'", visa('api/_db.js'))  # byggaren fick inte skriva över den
        self.assertEqual(visa('db/migrationer/001_skapa.sql'), tg.SQL)
        fraga = granskare.anrop[0]
        self.assertIn('Zeus har själv skrivit projektets grund, inte byggaren', fraga['system'])
        self.assertIn('`package-lock.json`', fraga['system'])
        self.assertIn('## Databasgrund, redan skriven av Zeus', fraga['messages'][0]['content'])

    def test_ett_fel_kravprov_skrivs_om_och_delen_gar_vidare_till_granskaren(self):
        from cloud import kravprov as kpm
        krav = {'id': 'K1', 'text': 'Sidan hälsar med Hej', 'matt': 'texten'}
        huvud = ("import test from 'node:test';\nimport assert from 'node:assert/strict';\nimport fs from 'node:fs';\n"
                 "test('k', () => assert.ok(fs.readFileSync('index.html', 'utf8').includes('%s')));\n")

        class Db(FakeDb):
            def installning(self, nyckel):
                return nyckel == 'kravprov.aktiv'

            def rpc(self, name, args):
                super().rpc(name, args)
                if name == 'zeus_kravprov_order_435':
                    return {'krav': [krav], 'i_ordern': ['K1'], 'bygg_leverantor': 'anthropic'}
                return super().rpc(name, args) if name == 'zeus_byggorder_kontext' else None

        class Skribent(FakeVaxel):
            def create(self, **req):
                self.anrop.append(req)
                self.total_sek += 1.0
                if req['tools'][0]['name'] == 'kravprov':
                    return {'content': [{'type': 'tool_use', 'name': 'kravprov', 'input': {
                        'prov': [{'id': 'K1', 'innehall': huvud % 'Hej!'}]}}]}
                return {'content': [{'type': 'tool_use', 'name': 'provdom', 'input': {
                    'fel_i': 'prov', 'skal': 'provet kräver ett utropstecken', 'innehall': huvud % 'Hej'}}]}

        def sandbox(root, cmd, **_):
            if cmd[0] != 'node':
                return 0, 'ok'
            r = subprocess.run(cmd, cwd=root, capture_output=True, timeout=60)
            return r.returncode, (r.stdout + r.stderr).decode()
        # Klar en gång: bygget nekas, och nästa klar prövar provet. Utan nekande prövas det efter bygget.
        for tak in (pb.PROV_NEKAD, 0):
            with self.subTest(tak), mock.patch.object(pb, 'PROV_NEKAD', tak):
                gh, db, historik = FakeGitHub(), Db(), {}
                bygg = [self.BYGG[0], self.BYGG[1], [tool('klar', 13, sammanfattning='Sidan finns.')]]
                granskare = FakeGranskare([utlatande()], 'anthropic/x')
                fabrik = {'koda-liten': FakeVaxel(bygg), 'granska': granskare, kpm.KLASS: Skribent([])}
                res = pp.run_order(order(_forsok=historik), db=db, tokens=self.token,
                                   vaxel_factory=lambda klass, pv: fabrik[klass], workroot=self.work / f'r{tak}',
                                   run_id=200 + tak, request=gh, sandbox=sandbox, run=self.run_git, sleep=lambda s: None,
                                   granskarfamiljer=lambda: ['anthropic', 'xiaomi_mimo'], granskning_typad=True)
                self.assertTrue(res['ok'], res)
                self.assertEqual(historik['kravprov']['omskrivna'], {'K1': 'provet kräver ett utropstecken'})
                self.assertEqual(historik['kravprov_kostnad_sek'], 2.0)
                self.assertGreaterEqual(dict(db.rpcs)['zeus_byggorder_inlamnad']['p_kostnad_sek'], 2.0)
                fraga = granskare.anrop[0]
                self.assertIn('`tests/krav/K1.krav.mjs` skrevs om av Zeus, eftersom', fraga['system'])
                self.assertIn('Lita inte på den bedömningen', fraga['system'])
                self.assertIn('provet kräver ett utropstecken', fraga['messages'][0]['content'])
                self.assertIn("includes('Hej'))", fraga['messages'][0]['content'])  # det som mergas är det nya provet
                self.assertNotIn("includes('Hej!'))", fraga['messages'][0]['content'])

    def test_en_bild_med_svenskt_namn_blir_bevis_saknas(self):
        gh = FakeGitHub()
        bygg = [[tool('write_file', 1, sokvag='src/karta-över-ån.png', innehall='bild\0'),
                 tool('write_file', 2, sokvag='index.html', innehall='<h1>Hej</h1>')], self.BYGG[1]]
        res, _, _ = self.kor(bygg, gh, granskare=None, typad=True, familjer=self.FAMILJER)
        self.assertEqual((res['ok'], [f['typ'] for f in res['granskningsfynd']]), (True, ['bevis_saknas']))
        self.assertIn('karta-över-ån.png', res['granskningsfynd'][0]['text'])

    def test_kod_som_git_visar_som_binar_mergas_aldrig(self):
        # Ett NUL-tecken räcker för att git ska dölja filen, och då har granskaren inte sett koden.
        gh = FakeGitHub()
        bygg = [[tool('write_file', 1, sokvag='index.html', innehall='<script>x()</script>\0')], self.BYGG[1]]
        res, db, reviewer = self.kor(bygg, gh, granskare=None, typad=True, familjer=self.FAMILJER)
        self.hindrad(gh, res, db)
        self.assertEqual(reviewer.anrop, [])

    def test_ett_sakfel_sist_i_en_lang_lista_stoppar(self):
        fynd = [('process', f'Journalen saknar rad {n}.') for n in range(25)] + [('sakfel', 'Priset visas i fel enhet.')]
        gh = FakeGitHub()
        res, db, _ = self.typat(gh, [utlatande(False, 'Priset är fel i sidan.', fynd=fynd)])
        self.assertEqual((res['ok'], self.merges(gh), len(res['granskningsfynd'])), (False, [], 20))
        self.assertIn('Sakfel: Priset visas i fel enhet.', db.rpcs[-1][1]['p_motivering'])

    def test_fler_fynd_an_arendet_tar_kapas_synligt(self):
        fynd = [('process', f'Journalen saknar rad {n}.') for n in range(25)]
        gh = FakeGitHub()
        res, db, _ = self.typat(gh, [utlatande(fynd=fynd)])
        p_fynd = db.rpcs[-1][1]['p_fynd']
        self.assertEqual((res['ok'], len(p_fynd), p_fynd[-1]['text']), (True, 20, 'Granskaren lämnade 6 fynd till som inte får plats här.'))

    def test_utan_fynd_mergas_utan_kommentar_och_arende(self):
        gh = FakeGitHub()
        res, db, reviewer = self.typat(gh)
        self.assertEqual((res['ok'], res['granskning'], len(self.merges(gh)), self.kommentarer(gh)), (True, 'godkand', 1, []))
        self.assertNotIn('zeus_granskning_uppfoljning_508', db.namn())
        self.assertEqual([a['las_familjer'] for a in reviewer.anrop], [['openai']])

    def test_uppfoljningen_som_inte_gar_att_lagga_syns(self):
        class Db(FakeDb):
            def rpc(self, name, args):
                svar = super().rpc(name, args)
                if name == 'zeus_granskning_uppfoljning_508':
                    raise RuntimeError('saknas')
                return svar
        gh = FakeGitHub()
        res, db, _ = self.typat(gh, [utlatande(fynd=[('process', 'Journalen saknar rubriken för delen.')])], db=Db())
        self.assertEqual((res['ok'], len(self.merges(gh))), (True, 1))
        self.assertEqual(db.namn().count('zeus_granskning_uppfoljning_508'), 2)
        self.assertIn('kunde inte läggas', res['text'])

    def test_forkontrollen_rapporterar_men_stoppar_inte(self):
        class Db(FakeDb):
            fynd = None

            def egna_erbjudanden(self, projekt):
                return {}

            def rpc(self, name, args):
                return {} if name == 'zeus_publiceringskrav_466' else super().rpc(name, args)

            def forkontroll_underlag(self, order_id):
                return {'plan_id': 'p', 'del_nr': 1, 'titel': 'Del', 'mal': 'Skriv filen.', 'sokvagar': ['index.html'],
                        'klart_nar': ['filen anger en 40-teckens commit-SHA'], 'klara': [], 'delar': [{'nr': 1}]}

            def forkontroll_spara(self, task_id, data):
                self.fynd = (len(self.uppdrag), data)
        fynd = [{'niva': 'stopp', 'delar': [1], 'grind': 'underlag', 'text': 'x'}]
        with mock.patch.object(pp.fk, 'kor', lambda _: fynd):
            res, db, _ = self.typat(FakeGitHub(), [utlatande()], db=Db())
        self.assertTrue(res['ok'])
        self.assertEqual((db.fynd[0], db.fynd[1]['stopp']), (0, 1))

    def test_annan_modell_provas_nar_den_forsta_inte_kan_granska(self):
        flagga = 'växeln HTTP 409 internt_fel: openai/gpt-6.1-sol: governance_escalation: ' + self.FLAGGA_41F7
        otypat = utlatande(False, 'Något känns fel med leveransen.', fynd=())
        for nr, (namn, svar, fel) in enumerate((
                ('växelfel', [utlatande()], {'openai': 'växeln HTTP 502 leverantor_fel: osäkert'}),
                ('styrflagga', [utlatande(fynd=[('process', 'Flaggan gäller byggjournalen, inte koden.')])], {'openai': flagga}),
                ('underkänt utan fynd', [otypat, utlatande()], None),
                ('fynd saknas', [utlatande(fynd=None), utlatande()], None),
                ('okänd typ', [utlatande(fynd=[('allvarligt', 'Något är fel i filen index.html.')]), utlatande()], None)), 1):
            with self.subTest(namn):
                gh = FakeGitHub()
                self.work = self.work.parent / f'annan{nr}'
                self.work.mkdir()
                res, _, reviewer = self.typat(gh, svar, granskarfel=fel, run_id=300 + nr)
                self.assertEqual([a['las_familjer'] for a in reviewer.anrop],
                                 [['openai']] * (2 if namn == 'styrflagga' else 1) + [['xiaomi_mimo']])  # flaggan frågas om
                self.assertEqual((res['ok'], len(self.merges(gh))), (True, 1))

    def test_ingen_modell_kan_granska_ger_hinder_och_ingen_merge(self):
        gh = FakeGitHub()
        res, db, reviewer = self.typat(gh, granskarfel={'openai': 'växeln svarade inte', 'xiaomi_mimo': 'växeln HTTP 503 : '})
        self.hindrad(gh, res, db)
        self.assertEqual(len(reviewer.anrop), 4)  # båda familjerna, två varv
        self.assertIn('openai: växeln svarade inte', db.rpcs[-1][1]['p_motivering'])
        self.assertIn('xiaomi_mimo', db.rpcs[-1][1]['p_motivering'])

    def test_svar_fran_fel_familj_raknas_inte(self):
        gh = FakeGitHub()
        res, db, _ = self.typat(gh, [utlatande()] * 4, granskarens_modell='anthropic/unexpected')
        self.hindrad(gh, res, db)
        self.assertIn('kunde inte verifieras', db.rpcs[-1][1]['p_motivering'])

    def test_bara_byggarens_familj_ger_hinder_och_ingen_merge(self):
        gh = FakeGitHub()
        res, db, reviewer = self.typat(gh, familjer=lambda: ['anthropic'])
        self.hindrad(gh, res, db)
        self.assertEqual(reviewer.anrop, [])

    def test_orderns_valda_granskare_fragas_forst_men_aldrig_byggarens_familj(self):
        for nr, (vald, vantat) in enumerate((('xiaomi_mimo', 'xiaomi_mimo'), ('anthropic', 'openai')), 1):
            with self.subTest(vald):
                gh = FakeGitHub()
                self.work = self.work.parent / f'vald{nr}'
                self.work.mkdir()
                res, _, reviewer = self.kor(self.BYGG, gh, granskare={'leverantor': vald, 'modell': 'm'}, typad=True,
                                            familjer=self.FAMILJER, run_id=320 + nr)
                self.assertEqual(reviewer.anrop[0]['las_familjer'], [vantat])
                self.assertIs(res['ok'], True)

    def test_andra_varvet_gors_inte_nar_det_forsta_tog_lang_tid(self):
        klient = FakeGranskare([], 'x', {'openai': 'växeln svarade inte'})
        tider, sov = iter((0, 301)), []
        svar = pp.granska_typat(order(), klient, ['openai'], 'diff', [], '', kriterier=[], bevis=None, dolj=None or str,
                                orderbilagor=(), sleep=sov.append, now=lambda: next(tider))
        self.assertIn('Ingen modell', svar['fel'])
        self.assertEqual((len(klient.anrop), sov), (1, []))

    # Elpriskollen del 1 (2026-12-25): granskaren flaggade bara att produktionen inte var kontrollerad, och delen stoppades.
    PRODFLAGGA = ('växeln HTTP 409 internt_fel: openai/gpt-6.1-sol: governance_escalation: [GOVERNANCE_FLAG] Kontraktets '
                  'execution.production_verification_required saknar uppföljning.')

    # Pant del 1 (2026-12-25, PR 26): flaggan gällde försöksnumret i ordern, fast ägaren hade sagt ja till omstarten.
    FORSOKSFLAGGA = ('växeln HTTP 409 internt_fel: openai/gpt-6.1-sol: governance_escalation: [GOVERNANCE_FLAG] Regeln '
                     'attempts.task_total_maximum är 2 och kräver eskalering efter maxgränsen, men ordern och orderbilagan '
                     'anger uttryckligen försök 3. Ägarens angivna ja till omstart ändrar inte governance-kontraktets '
                     'försöksgräns')

    def flaggad(self, *svar, forst=PRODFLAGGA):
        """Granskaren flaggar första gången och ger sedan svaren i tur och ordning (en sträng är ett fel)."""
        klient, kvar = FakeGranskare([], 'x'), [forst, *svar]

        def create(**req):
            klient.anrop.append(req)
            s = kvar.pop(0)
            if isinstance(s, str):
                raise pb.ByggFel(s)
            klient.modeller.add('openai/gpt-6.1-sol')
            return {'content': s}
        klient.create = create
        sov = []
        ut = pp.granska_typat(order(), klient, ['openai'], 'diff', [], '', kriterier=[], bevis=None, dolj=None,
                              orderbilagor=(), sleep=sov.append, now=lambda: 0)
        return ut, klient, sov

    def test_styrflagga_ger_en_ny_fraga_till_samma_granskare(self):
        process = [('process', 'Produktionen kontrolleras först efter mergen.')]
        ut, klient, sov = self.flaggad(utlatande(fynd=process))
        self.assertEqual((ut['granskare'], [f['typ'] for f in ut['fynd']], sov), ('openai/gpt-6.1-sol', ['process'], []))
        forsta, andra = klient.anrop
        self.assertIn('kontroll i produktion görs av Zeus efter mergen', forsta['system'])
        self.assertNotIn('tidigare svar', forsta['system'])
        self.assertIn('började med en styrflagga', andra['system'])
        self.assertIn('production_verification_required', andra['messages'][0]['content'])
        self.assertEqual(andra['las_familjer'], ['openai'])

    def test_styrflagga_om_forsoksgransen_blir_processfynd_och_sakfel_stoppar(self):
        for typ in ('process', 'sakfel'):
            ut, klient, _ = self.flaggad(utlatande(typ != 'sakfel', fynd=[(typ, 'Ordern anger försök 3, gränsen är 2.')]),
                                         forst=self.FORSOKSFLAGGA)
            self.assertEqual([f['typ'] for f in ut['fynd']], [typ])
            self.assertIn('Antalet försök och omstarter styrs av Zeus och ägaren', klient.anrop[0]['system'])
            self.assertIn('attempts.task_total_maximum är 2', klient.anrop[1]['messages'][0]['content'])

    def test_styrflagga_forsvinner_aldrig_tyst(self):
        # Ett godkännande utan flaggan som fynd, eller en ny flagga, är inget utlåtande: hinder, aldrig merge.
        for svar in (utlatande(), self.PRODFLAGGA, 'växeln svarade inte'):
            for sist in (utlatande(), self.PRODFLAGGA):
                with self.subTest(f'{str(svar)[:20]} {str(sist)[:20]}'):
                    ut, klient, sov = self.flaggad(svar, sist)
                    self.assertIn('Ingen modell', ut['fel'])
                    self.assertEqual((len(klient.anrop), sov), (3, [60]))
                    # Andra varvet får också flaggan; annars kunde ett rent svar dölja den (granskningen av #1798).
                    self.assertIn('production_verification_required', klient.anrop[2]['messages'][0]['content'])

    def test_styrflagga_foljer_med_till_en_annan_familj(self):
        for fynd, mergar in (((), False), ([('process', 'Produktionen kontrolleras efter mergen.')], True)):
            klient = FakeGranskare([utlatande(fynd=fynd)] * 2, 'anthropic/x', {'openai': self.PRODFLAGGA})
            svar = pp.granska_typat(order(), klient, ['openai', 'xiaomi_mimo'], 'diff', [], '', kriterier=[], bevis=None,
                                    dolj=None, orderbilagor=(), sleep=lambda s: None, now=lambda: 0)
            self.assertEqual('fel' not in svar, mergar)
            annan = next(a for a in klient.anrop if a['las_familjer'] == ['xiaomi_mimo'])
            self.assertIn('production_verification_required', annan['messages'][0]['content'])

    def test_lasfiler_och_binarfiler_blir_bevis_saknas(self):
        diff = ('diff --git a/package-lock.json b/package-lock.json\n--- a/package-lock.json\n+++ b/package-lock.json\n+x\n'
                'diff --git a/index.html b/index.html\n+<h1>Hej</h1>\n'
                'diff --git a/bild.png b/bild.png\nindex 1..2 100644\nBinary files a/bild.png and b/bild.png differ\n')
        kvar, bort = pp.granskningsdiff(diff)
        self.assertEqual(bort, ['package-lock.json', 'bild.png'])
        self.assertIn('+<h1>Hej</h1>', kvar)
        self.assertNotIn('+x', kvar)
        self.assertIn('diff --git a/bild.png b/bild.png\n(innehållet visas inte', kvar)
        self.assertEqual(pp.granskningsdiff('diff --git a/a.js b/a.js\n+1\n'), ('diff --git a/a.js b/a.js\n+1\n', []))

    def test_for_stor_diff_ger_hinder(self):
        gh = FakeGitHub()
        with mock.patch.object(pp, 'MAX_DIFF_TYPAD', 50):
            res, db, _ = self.typat(gh)
        self.hindrad(gh, res, db)

    # Rökprovet 41f7adae (2026-12-03): reservgranskaren openai/gpt-6.1-sol svarade med [GOVERNANCE_FLAG], och Växeln gav
    # 409 när den enda kandidaten flaggat. Utlåtandet blir underkänt med flaggtexten som fynd (råd på PR:en).
    FLAGGA_41F7 = ('[GOVERNANCE_FLAG] Regelkonflikt: kriterium 4 kräver byggjournal, men ordern tillåter endast index.html '
                   'och tests/rokprov.test.js; diffen innehåller även två dokumentationsfiler.')

    def test_styrflaggan_ar_ett_underkannande_utanfor_projektvagen(self):
        fel = 'växeln HTTP 409 internt_fel: openai/gpt-6.1-sol: governance_escalation: ' + self.FLAGGA_41F7
        gh = FakeGitHub()
        res, db, _ = self.kor(self.BYGG, gh, granskare=None, familjer=lambda: ['anthropic', 'openai'],
                              granskarfel={'openai': fel})
        self.assertIs(res['ok'], False)
        self.assertIn('styrflagga', db.rpcs[-1][1]['p_motivering'])
        self.assertEqual(self.merges(gh), [])

    def test_vaxelns_svar_vid_flagga_har_formen_som_granskningen_lasar(self):
        # Växeln (index.ts) svarar efter slingan med den sist flaggande modellen först; klienten (projektbygge.Vaxel)
        # gör det till "växeln HTTP 409 internt_fel: <meddelande>" och klipper meddelandet vid 300 tecken.
        index = (Path(pp.__file__).resolve().parents[1] / 'supabase/functions/vaxel/index.ts').read_text(encoding='utf-8')
        self.assertIn('lastGovernance = `${route.provider}/${route.model}: ${escalation}`;', index)
        self.assertIn('return json(409, errorBody("internt_fel", lastGovernance, trace, anropId, hoppade));', index)
        meddelande = ('openai/gpt-6.1-sol: governance_escalation: ' + self.FLAGGA_41F7 + ' x' * 200)[:300]
        m = pp.STYRFLAGGA.match('växeln HTTP 409 internt_fel: ' + meddelande)
        self.assertEqual(m.group(1), 'openai/gpt-6.1-sol')
        self.assertTrue(m.group(2).startswith('[GOVERNANCE_FLAG] Regelkonflikt'))

    def test_projektvagen_rod_ci_mergas_inte(self):
        gh = FakeGitHub(ci='failure')
        res, db, reviewer = self.kor(self.BYGG, gh, granskare=None, familjer=lambda: ['anthropic'], typad=True)
        self.assertIs(res['ok'], False)
        self.assertNotIn('granskning', res)
        self.assertEqual(self.merges(gh), [])
        self.assertIs(next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskad')['p_godkand'], False)
        self.assertEqual(reviewer.anrop, [])

    def test_projektvagen_utan_ci_mergas_inte(self):
        gh = FakeGitHub(ci=None)
        klocka = iter(range(0, 10 ** 6, 200))
        orig = pp.wait_ci
        with mock.patch.object(pp, 'wait_ci', lambda *a, **k: orig(*a, now=lambda: next(klocka), **k)):
            res, db, reviewer = self.kor(self.BYGG, gh, granskare=None, familjer=lambda: ['anthropic'], typad=True)
        self.assertIs(res['ok'], False)
        self.assertNotIn('granskning', res)
        self.assertEqual(self.merges(gh), [])
        args = next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskad')
        self.assertIs(args['p_godkand'], False)
        self.assertIn('ingen CI', args['p_motivering'])
        self.assertEqual(reviewer.anrop, [])

    # 514: provaren använder den publicerade delen efter mergen men före zeus_byggorder_granskad.
    class ProvDb(FakeDb):
        def __init__(self, aktiv=True, underlag={'hela': True, 'delar': []}):
            super().__init__()
            self.aktiv, self.underlag = aktiv, underlag

        def installning(self, nyckel):
            return self.aktiv if nyckel == 'provarloop.aktiv' else None

        def rpc(self, name, args):
            svar = super().rpc(name, args)
            if name == 'zeus_provarloop_underlag_514':
                if isinstance(self.underlag, Exception):
                    raise self.underlag
                return self.underlag
            return svar

    def provad(self, utfall='godkand', *, db=None, vercel='success', kasta=None, forhinder=None, **mer):
        gh, anrop = FakeGitHub(), []
        gh.sha_statuses[MERGE_SHA] = [] if vercel is None else [{'context': 'Vercel', 'state': vercel}]

        def provning(o, underlag, client, familjer, url, kostnad):
            anrop.append((underlag, familjer, url, kostnad, len(self.merges(gh)), [n for n, _ in db.rpcs]))
            if kasta:
                raise kasta
            return {'utfall': utfall, 'motivering': mer.pop('motivering', 'Provaren: Dubbelklick ger två bokningar.'),
                    'rapport': '### Provaren', 'fynd': [], 'kostnad_sek': 0.6, 'varv': 9, 'sekunder': 100, **mer}
        provning.forhinder = lambda familjer, kostnad: forhinder
        db = db or self.ProvDb()
        res, db, _ = self.typat(gh, db=db, provning=provning)
        return res, db, gh, anrop

    def test_provaren_ja_godkanner_efter_provet(self):
        res, db, gh, anrop = self.provad(fynd=[{'typ': 'bevis_saknas', 'text': 'Provaren såg ett fel som inte gick att återskapa.'}])
        self.assertIs(res['ok'], True)
        underlag, familjer, url, kostnad, mergar, fore = anrop[0]
        self.assertEqual((len(anrop), mergar, url), (1, 1, pp.produktionsadress(order()['slug'])))
        self.assertNotIn('anthropic', familjer)  # aldrig byggarens egen familj
        self.assertNotIn('zeus_byggorder_granskad', fore)
        self.assertIs(next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskad')['p_godkand'], True)
        self.assertIn('zeus_granskning_uppfoljning_508', db.namn())
        self.assertIn('### Provaren', self.kommentarer(gh))
        self.assertEqual(res['kostnad_sek'], round(kostnad + 0.6, 4))

    def test_provarens_nej_stoppar_delen_med_en_rattning(self):
        res, db, gh, _ = self.provad('underkand')
        self.assertIs(res['ok'], False)
        self.assertEqual(len(self.merges(gh)), 1)
        args = [a for n, a in db.rpcs if n == 'zeus_byggorder_granskad']
        self.assertEqual([(a['p_godkand'], a['p_motivering']) for a in args], [(False, 'Provaren: Dubbelklick ger två bokningar.')])
        self.assertIn('mergad men underkänd', res['text'])

    def test_provhinder_ar_varken_ja_eller_nej(self):
        for fall in ({'utfall': 'hinder', 'motivering': 'Provaren kunde inte starta: för lite tid.'}, {'kasta': RuntimeError('hemligt')},
                     {'vercel': None}):
            with self.subTest(fall=fall):
                self.tearDown()
                self.setUp()
                res, db, gh, _ = self.provad(**fall)
                self.assertEqual((res['ok'], res['verifieringsarbete']), (False, 'provare_saknas'))
                self.assertNotIn('zeus_byggorder_granskad', db.namn())
                self.assertEqual(db.namn().count('zeus_byggorder_granskningshinder'), 1)
                self.assertNotIn('hemligt', json.dumps(db.rpcs, ensure_ascii=False))
                # Migration 523 läser "kunde inte starta" som att inget är mergat.
                self.assertRegex(next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskningshinder')['p_motivering'],
                                 '^Provaren (kunde inte genomföra provet|stannade)')

    def test_misslyckad_deploy_underkanns_utan_prov(self):
        res, db, _, anrop = self.provad(vercel='failure')
        self.assertEqual((res['ok'], anrop), (False, []))
        self.assertIn('Produkten startar inte', next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskad')['p_motivering'])

    def test_provaren_av_andrar_inget(self):
        for db in (self.ProvDb(aktiv=False), self.ProvDb(aktiv=None), self.ProvDb(underlag=None)):
            with self.subTest(aktiv=db.aktiv):
                self.tearDown()
                self.setUp()
                res, db, gh, anrop = self.provad(db=db)
                self.assertEqual((res['ok'], anrop, len(self.merges(gh))), (True, [], 1))
        self.assertIn('zeus_provarloop_underlag_514', pp.RPC)

    def test_tillfalligt_lasfel_med_provaren_av_stoppar_inte(self):
        db = self.ProvDb(aktiv=False)
        svar = [ConnectionError('nätet')]
        riktig = db.installning
        db.installning = lambda n: (_ for _ in ()).throw(svar.pop()) if svar and n == 'provarloop.aktiv' else riktig(n)
        res, _, gh, anrop = self.provad(db=db)
        self.assertEqual((res['ok'], anrop, len(self.merges(gh)), svar), (True, [], 1, []))

    def test_olasbart_provunderlag_mergar_inget(self):
        for u in (ConnectionError('nätet'), {'delar': 'x'}):
            with self.subTest(u=u):
                self.tearDown()
                self.setUp()
                res, db, gh, anrop = self.provad(db=self.ProvDb(underlag=u))
                self.assertEqual((res['verifieringsarbete'], anrop, self.merges(gh)), ('provare_saknas', [], []))
                self.assertNotIn('zeus_byggorder_granskad', db.namn())

    def test_forhinder_mergar_inget(self):
        res, db, gh, anrop = self.provad(forhinder='Provaren kunde inte starta: för lite tid.')
        self.assertEqual((res['verifieringsarbete'], anrop, self.merges(gh)), ('provare_saknas', [], []))
        self.assertNotIn('zeus_byggorder_granskad', db.namn())
        self.assertIn('byggd; leveransen är inte provad', res['text'])

    def test_avbruten_under_provet_propagerar(self):
        with self.assertRaises(pp.Avbruten):
            self.provad(kasta=pp.Avbruten())

    def test_underkand_granskning_provas_inte(self):
        anrop = []
        res, db, _ = self.typat(FakeGitHub(), [utlatande(False, fynd=[('sakfel', 'Rubriken saknas på sidan.')])],
                                db=self.ProvDb(), provning=lambda *a: anrop.append(a))
        self.assertEqual((res['ok'], anrop), (False, []))

    def test_provets_tid_och_kostnad_ryms_i_jobbet_och_ordern(self):
        class Db:
            granskarfamiljer = None

            def installning(self, nyckel):
                return {'bygge.order_max_sek': 20}.get(nyckel, 'zeus-projekt')
        env = {'ZEUS_BYGGARE_APP_ID': '1', 'ZEUS_BYGGARE_APP_KEY': 'k', 'GITHUB_RUN_ID': '77', 'ZEUS_TIMEOUT_MIN': '20'}
        for kostnad, tak in ((1.0, pp.pvm.MAX_SEK), (12.0, 8.0)):
            with mock.patch.object(pp.pvm, 'prova') as prova, mock.patch.object(pp.bv, 'chrome', lambda: '/chrome'):
                pp._projekt_forbered(order(), Db(), env)['provning'](order(), {}, None, ['openai'], 'u', kostnad)
            kw = prova.call_args.kwargs
            self.assertEqual((kw['tak_sek'], kw['run_id'], kw['binar']), (tak, 77, '/chrome'))
            self.assertAlmostEqual(kw['tid_s'], 12 * 60, delta=5)
        # Före mergen: publiceringens väntan dras av, så 20 minuters jobb räcker i början men inte efter sex minuter.
        klocka = [0]
        p = pp.Provning(Db(), env, now=lambda: klocka[0])
        with mock.patch.object(pp.bv, 'chrome', lambda: '/chrome'):
            self.assertIsNone(p.forhinder(['openai'], 1.0))
            self.assertIn('familj', p.forhinder([], 1.0))
            self.assertIn('pengar', p.forhinder(['openai'], 19.5))
            klocka[0] = 6 * 60
            self.assertIn('tid', p.forhinder(['openai'], 1.0))
        # Domarens tid får bara förlänga bygget så långt att CI, granskning och merge hinns med.
        for jobb, tak, gatt, utrymme in ((30, 15, 0, 0), (30, 10, 0, 300), (30, 10, 120, 180), (30, 10, 900, 0), (60, None, 0, 0)):
            klocka[0] = 0
            p = pp.Provning(Db(), {'ZEUS_TIMEOUT_MIN': str(jobb)}, now=lambda: klocka[0])
            klocka[0] = gatt
            self.assertEqual(p.utrymme(tak), utrymme)
        arbete = (ROOT / '.github/workflows/zeus-project-build.yml').read_text(encoding='utf-8')
        self.assertIn('ZEUS_TIMEOUT_MIN: ${{ inputs.timeout_min }}', arbete)

    def test_langt_sakfel_haller_motiveringens_granser(self):
        gh = FakeGitHub()
        fynd = [('sakfel', 'Rubriken saknar kontrast. ' * 40)] * 8
        res, db, _ = self.typat(gh, [utlatande(False, fynd=fynd)])
        self.assertTrue(10 <= len(db.rpcs[-1][1]['p_motivering']) <= 2000)
        self.assertEqual(res['granskning'], 'sakfel')

    def test_avbruten_under_kommentaren_propagerar(self):
        gh = FakeGitHub()
        with mock.patch.object(pp.GitHub, 'kommentera', side_effect=pp.Avbruten()), self.assertRaises(pp.Avbruten):
            self.typat(gh, [utlatande(fynd=[('process', 'Journalen saknar rubriken för delen.')])])
        self.assertEqual(self.merges(gh), [])

    def test_kommentaren_som_inte_gar_att_skriva_stoppar_inte(self):
        gh = FakeGitHub()
        with mock.patch.object(pp.GitHub, 'kommentera', side_effect=RuntimeError('nätet')):
            res, _, _ = self.typat(gh, [utlatande(fynd=[('process', 'Journalen saknar rubriken för delen.')])])
        self.assertEqual((res['ok'], len(self.merges(gh))), (True, 1))

    def test_typade_fynd_doljer_hemligheter_overallt(self):
        hemlig = 'sk-ant-' + 'a' * 40
        for nr, typ in enumerate(('sakfel', 'bevis_saknas'), 1):
            with self.subTest(typ):
                gh = FakeGitHub()
                self.work = self.work.parent / f'typhemlig{nr}'
                self.work.mkdir()
                svar = utlatande(typ != 'sakfel', f'Nyckeln {hemlig} syns.', fynd=[(typ, 'x' * 580 + f' {hemlig} står i koden.')])
                res, db, _ = self.typat(gh, [svar], run_id=340 + nr)
                for t in (json.dumps(db.rpcs, ensure_ascii=False), json.dumps(res, ensure_ascii=False, default=str),
                          self.kommentarer(gh)[0]):
                    self.assertNotIn('sk-ant', t)
                    self.assertIn('[dolt]', t)

    # C2 (#1138): granskarens text är fri modelltext och döljs innan den når databasen, inte bara PR:en.
    def test_granskarens_hemlighet_doljs_i_databasens_motivering(self):
        hemlig = 'sk-ant-' + 'a' * 40
        utslag = [{'nr': 1, 'uppfyllt': False, 'motivering': f'Raden innehåller {hemlig}.'}]
        with mock.patch.object(pp, 'granska', return_value=(False, f'Nyckeln {hemlig} står i koden.', utslag)):
            res, db, _ = self.kor(self.BYGG, FakeGitHub())
        args = next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskad')
        self.assertIn('[dolt]', args['p_motivering'])
        self.assertNotIn(hemlig, json.dumps(db.rpcs, ensure_ascii=False))
        self.assertNotIn(hemlig, json.dumps(res, ensure_ascii=False, default=str))

    def test_granskarens_hemlighet_doljs_nar_granskaren_godkanner(self):
        gh = FakeGitHub()
        hemlig = 'ghp_' + 'b' * 36
        with mock.patch.object(pp, 'granska', return_value=(True, f'Godkänt, men {hemlig} syns i loggen.', [])):
            res, db, _ = self.kor(self.BYGG, gh)
        args = next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskad')
        self.assertIs(args['p_godkand'], True)
        self.assertNotIn(hemlig, args['p_motivering'])
        self.assertNotIn(hemlig, res['text'])

    def test_nyckel_vid_klippgransen_doljs_hel(self):
        # C2: granskarens text döljs före klippningen (2000 och 500 tecken). En nyckel som går över gränsen hade
        # annars kortats under mönstrets minimilängd (sk- och 20 tecken) och sparats delvis omaskerad.
        nyckel = 'sk-' + 'a' * 40
        mot = 'm' * 1982 + ' ' + nyckel  # nyckeln börjar på 1983; klippt vid 2000 återstår sk- och 14 tecken
        krit = 'k' * 482 + ' ' + nyckel  # samma vid 500
        kontext = {**FakeDb().kontext, 'kriterier': [{'nr': 1, 'text': 'Sidan går att läsa.'}]}
        svar = [[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande', 'input': {
            'godkand': False, 'motivering': mot, 'kriterier': [{'nr': 1, 'uppfyllt': False, 'motivering': krit}]}}]]
        res, db, _ = self.kor(self.BYGG, FakeGitHub(), svar, db=FakeDb(kontext), granskare=None,
                              familjer=lambda: ['anthropic', 'openai'], granskarens_modell='openai/reviewer')
        self.assertIs(res['ok'], False)
        self.assertNotIn('sk-a', json.dumps(db.rpcs, ensure_ascii=False))
        self.assertNotIn('sk-a', json.dumps(res, ensure_ascii=False, default=str))
        self.assertIn('[dolt]', db.rpcs[-1][1]['p_motivering'])

    # C2 (#1138): GitHubs avbrott får inte sväljas av bevisen eller av uppslaget av granskarfamiljer.
    def test_avbruten_under_bevisen_propagerar(self):
        for nr, fel in enumerate((pp.Avbruten(), KeyboardInterrupt()), 210):
            with self.subTest(fel=type(fel).__name__):
                gh = FakeGitHub()
                self.work = self.work.parent / f'bevis-{type(fel).__name__}'
                self.work.mkdir()

                def bevis(*a, fel=fel):
                    raise fel
                with self.assertRaises(type(fel)):
                    self.kor(self.BYGG, gh, typad=True, bevis=bevis, run_id=nr)
                self.assertEqual(self.merges(gh), [])

    def test_vanligt_fel_i_bevisen_stoppar_inte_granskningen(self):
        gh = FakeGitHub()

        def bevis(*a):
            raise RuntimeError('ingen webbläsare')
        res, db, _ = self.kor(self.BYGG, gh, bevis=bevis)
        self.assertIs(res['ok'], True)
        self.assertEqual(len(self.merges(gh)), 1)

    def test_avbruten_under_granskarfamiljer_propagerar(self):
        for nr, fel in enumerate((pp.Avbruten(), SystemExit(1)), 220):
            with self.subTest(fel=type(fel).__name__):
                gh = FakeGitHub()
                self.work = self.work.parent / f'familjer-{type(fel).__name__}'
                self.work.mkdir()

                def familjer(fel=fel):
                    raise fel
                with self.assertRaises(type(fel)):
                    self.kor(self.BYGG, gh, granskare=None, familjer=familjer, typad=True, run_id=nr)
                self.assertEqual(self.merges(gh), [])

    def test_databasfel_i_granskarfamiljer_ger_hinder(self):
        gh = FakeGitHub()

        def familjer():
            raise ConnectionError('nätet')
        res, db, _ = self.typat(gh, familjer=familjer)
        self.hindrad(gh, res, db)
        self.assertIn('ConnectionError', db.rpcs[-1][1]['p_motivering'])

    def test_bara_projektvagen_har_typad_granskning(self):
        class Db:
            granskarfamiljer = None

            def installning(self, nyckel):
                return 'zeus-projekt'
        env = {'ZEUS_BYGGARE_APP_ID': '1', 'ZEUS_BYGGARE_APP_KEY': 'k', 'GITHUB_RUN_ID': '77'}
        self.assertIs(pp._projekt_forbered(order(), Db(), env)['granskning_typad'], True)
        src = (ROOT / 'cloud' / 'sjalvbygge.py').read_text(encoding='utf-8')
        self.assertNotIn('granskning_typad', src)
        imp = (ROOT / 'cloud' / 'projektpr.py').read_text(encoding='utf-8').split('def _import_forbered')[1]
        self.assertNotIn('granskning_typad', imp.split('def _projekt_forbered')[0])

    def test_godkand_order_blir_mergad_pr(self):
        gh = FakeGitHub()
        res, db, granskare = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                                       [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], gh)
        self.assertTrue(res['ok'])
        self.assertEqual(res['pr'], 7)

        # Grenen har orderunik orderfil, orderunik journal och byggarens fil.
        files = subprocess.run(['git', '--git-dir', str(self.bare), 'show', '--name-only', '--format=',
                                'refs/heads/zeus/p-polymorphic-123'], capture_output=True, text=True).stdout.split()
        self.assertEqual(sorted(files), [
            'docs/zeus/builds/11111111-bbbb-4333-8444-555555555555.md',
            'docs/zeus/orders/11111111-bbbb-4333-8444-555555555555.md',
            'index.html',
        ])
        main = subprocess.run(['git', '--git-dir', str(self.bare), 'rev-parse', 'main'], capture_output=True, text=True).stdout
        self.assertNotEqual(main.strip(), res['head'])  # aldrig en push till main; merge sker via PR:en
        # Läsnyckeln först, sedan publiceringens; inget administration.
        self.assertEqual(self.tokens[0], {'contents': 'read', 'metadata': 'read'})
        self.assertNotIn('administration', self.tokens[1])
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskad'])
        self.assertIs([a for n, a in db.rpcs if n == 'zeus_byggorder_granskad'][0]['p_godkand'], True)
        self.assertIn(('PUT', '/repos/zeus-projekt/polymorphic/pulls/7/merge'), [(m, p) for m, p, _ in gh.anrop])
        # Granskaren fick diffen och CI.
        prompt = granskare.anrop[0]['messages'][0]['content']
        self.assertIn('<h1>Hej</h1>', prompt)
        self.assertIn('test: success', prompt)

    def test_byggstart_utan_ai_granskare_ger_aldrig_automatgodkannande(self):
        gh = FakeGitHub()
        res, db, reviewer = self.kor([
            [tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
            [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], gh, granskare=None)
        self.assertFalse(res['ok'])
        self.assertEqual(reviewer.anrop, [])
        self.assertIn('låsta kriterier', res['motivering'])
        self.assertFalse(any(method == 'PUT' and path.endswith('/merge') for method, path, _ in gh.anrop))
        self.assertEqual(res['verifieringsarbete'], 'kriteriebevis_saknas')
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad'])

    def test_reservgranskaren_maste_komma_fran_annan_familj(self):
        svar = [[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]]
        fall = [('openai/reviewer', True), ('anthropic/unexpected', False)]
        for run_id, (modell, godkand) in enumerate(fall, 1):
            with self.subTest(modell=modell):
                gh = FakeGitHub()
                self.work = self.work.parent / modell.split('/')[0]
                self.work.mkdir()
                res, db, reviewer = self.kor(svar, gh, granskare=None,
                                             familjer=lambda: ['anthropic', 'openai'],
                                             granskarens_modell=modell, run_id=run_id)
                self.assertEqual(reviewer.anrop[0]['las_familjer'], ['openai'])
                self.assertIs(res['ok'], godkand)
                inlamning = next(a for n, a in db.rpcs if n == 'zeus_byggorder_inlamnad')
                self.assertEqual((inlamning['p_pr'], inlamning['p_head']), (res['pr'], res['head']))
                merges = [payload for method, path, payload in gh.anrop if method == 'PUT' and path.endswith('/merge')]
                if godkand:
                    self.assertEqual(merges[0]['sha'], res['head'])
                    self.assertIn('zeus_byggorder_granskad', db.namn())
                else:
                    self.assertEqual(merges, [])
                    self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
                    self.assertNotIn('zeus_byggorder_granskad', db.namn())
                    hinder = next(a for n, a in db.rpcs if n == 'zeus_byggorder_granskningshinder')
                    self.assertEqual(hinder['p_head'], res['head'])

    def test_fel_vid_uppslag_av_granskarfamiljer_ar_ett_tekniskt_hinder(self):
        def familjer():
            raise TimeoutError('Databasen svarade inte')

        gh = FakeGitHub()
        res, db, reviewer = self.kor([
            [tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
            [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], gh,
            granskare=None, familjer=familjer)
        self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
        self.assertIn('Granskarfamiljerna kunde inte hämtas', res['motivering'])
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskningshinder'])
        self.assertEqual(db.rpcs[-1][1]['p_head'], res['head'])
        self.assertEqual(reviewer.anrop, [])
        self.assertFalse(any(method == 'PUT' and path.endswith('/merge') for method, path, _ in gh.anrop))

    def test_reservgranskaren_far_inte_godkanna_en_kortad_diff(self):
        gh = FakeGitHub()
        with mock.patch.object(pp, 'MAX_DIFF', 1):
            res, db, reviewer = self.kor([
                [tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], gh,
                granskare=None, familjer=lambda: ['openai'], granskarens_modell='openai/reviewer')
        self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
        self.assertIn('hela ändringen', res['motivering'])
        self.assertEqual(reviewer.anrop, [])
        self.assertNotIn('zeus_byggorder_granskad', db.namn())
        self.assertFalse(any(method == 'PUT' and path.endswith('/merge') for method, path, _ in gh.anrop))

    def test_reservgranskarens_ofullstandiga_utlatande_ar_ett_tekniskt_hinder(self):
        gh = FakeGitHub()
        kontext = {**FakeDb().kontext, 'kriterier': [{'nr': 1, 'text': 'Sidan går att läsa.'}]}
        res, db, reviewer = self.kor([
            [tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
            [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], gh,
            db=FakeDb(kontext), granskare=None, familjer=lambda: ['openai'], granskarens_modell='openai/reviewer')
        self.assertEqual(res['verifieringsarbete'], 'reservgranskare_saknas')
        self.assertIn('giltigt utlåtande', res['motivering'])
        self.assertIn('zeus_byggorder_granskningshinder', db.namn())
        self.assertNotIn('zeus_byggorder_granskad', db.namn())
        self.assertFalse(any(method == 'PUT' and path.endswith('/merge') for method, path, _ in gh.anrop))

    def test_sql_nullpar_ar_ingen_ai_granskare(self):
        gh = FakeGitHub()
        res, db, reviewer = self.kor([
            [tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
            [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], gh,
            granskare={'leverantor': None, 'modell': None})
        self.assertFalse(res['ok'])
        self.assertEqual(reviewer.anrop, [])
        self.assertFalse(any(method == 'PUT' and path.endswith('/merge') for method, path, _ in gh.anrop))
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad'])

    def _pr_filer(self):
        return subprocess.run(['git', '--git-dir', str(self.bare), 'diff', '--name-status', 'main',
                               'refs/heads/zeus/p-polymorphic-123'], capture_output=True, text=True).stdout

    def _bygg_index(self):
        return self.kor([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                         [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], FakeGitHub())[0]

    def test_order_md_i_main_rors_inte_av_pr(self):
        # Provisioneringens mall har ORDER.md i main och mallprovet kräver den; PR:en får varken ta bort
        # eller skriva om den.
        seed = Path(self.tmp.name) / 'seed'
        mall = '# Order\n\nMallens ORDER.md.\n'
        (seed / 'ORDER.md').write_text(mall)
        sh('git', 'add', '-A', cwd=seed)
        sh('git', '-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'mall', cwd=seed)
        sh('git', 'push', '-q', str(self.bare), 'main', cwd=seed)
        res = self._bygg_index()
        self.assertTrue(res['ok'])
        filer = self._pr_filer()
        self.assertNotRegex(filer, r'(?m)\tORDER\.md$')
        self.assertIn('index.html', filer)
        innehall = subprocess.run(['git', '--git-dir', str(self.bare), 'show', 'refs/heads/zeus/p-polymorphic-123:ORDER.md'],
                                  capture_output=True, text=True).stdout
        self.assertEqual(innehall, mall)

    def test_order_md_saknas_i_main_laggs_inte_till(self):
        res = self._bygg_index()
        self.assertTrue(res['ok'])
        self.assertNotRegex(self._pr_filer(), r'(?m)\tORDER\.md$')

    def test_rod_ci_underkanns_utan_granskare(self):
        gh = FakeGitHub(ci='failure')
        res, db, granskare = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                                       [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], gh)
        self.assertFalse(res['ok'])
        self.assertEqual(granskare.anrop, [])
        self.assertIn('CI är röd', db.rpcs[-1][1]['p_motivering'])
        self.assertNotIn('PUT', [m for m, _, _ in gh.anrop])

    def test_forsoket_far_pr_head_och_prov_209(self):
        # 209: tidslinjen visar PR, exakt head och projektets prov för varje försök.
        for ci, grona, roda, resultat in (('success', 1, 0, 'godkand'), ('failure', 0, 1, 'underkand')):
            with self.subTest(ci=ci):
                self.tearDown()
                self.setUp()
                o = order()
                byggare = FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                                     [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]])
                granskare = FakeVaxel([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                         'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.'}}]])
                fabrik = {'koda-liten': byggare, 'granska': granskare}
                res = pp.run_order(o, db=FakeDb(), tokens=self.token, vaxel_factory=lambda k, pv: fabrik[k],
                                   workroot=self.work / 'r', run_id=3, request=FakeGitHub(ci=ci),
                                   sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git, sleep=lambda s: None)
                u = fbm.forsok_utfall(o, resultat=resultat, sekunder=60, version='abc zeus_projektbygge_v1')
                self.assertEqual(u['pr_nummer'], 7)
                self.assertRegex(u['head_sha'], r'^[0-9a-f]{40}$')
                self.assertEqual(u['head_sha'], res['head'])
                self.assertEqual(u['tester'], {'grona': grona, 'roda': roda, 'lage': 'gron' if roda == 0 else 'rod',
                                               'ci_url': f"https://github.com/zeus-projekt/polymorphic/commit/{res['head']}/checks"})
                json.dumps(u)  # skickas som jsonb

    def test_forsok_bar_mjuk_varning_216(self):
        o = order()
        o['_forsok'] = {'mjuk_varning': {'typ': 'kostnad', 'varv': 9, 'varde': 4.1, 'tak': 5.0}}
        u = fbm.forsok_utfall(o, resultat='stoppad', fel='Stoppad vid kostnadstak', sekunder=5)
        self.assertEqual(u['mjuk_varning'], {'typ': 'kostnad', 'varv': 9, 'varde': 4.1, 'tak': 5.0})
        self.assertNotIn('mjuk_varning', fbm.forsok_utfall(order(), resultat='fel', fel='x', sekunder=5))

    def test_forsok_utan_pr_saknar_pr_falten_209(self):
        u = fbm.forsok_utfall(order(), resultat='fel', fel='Bygget stoppades: x', sekunder=5)
        for nyckel in ('pr_nummer', 'head_sha', 'tester'):
            self.assertNotIn(nyckel, u)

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

    def test_forhandsvisningsjobbet_avgor_inte(self):
        # PR #572-#574: allt var grönt utom zeus-forhandsvisning.yml, som inte är en obligatorisk kontroll.
        gh = FakeGitHub(ci='success')
        gh.andra_runs = [{'name': 'forhandsvisning', 'status': 'completed', 'conclusion': 'failure',
                          'app': {'slug': 'github-actions'}}]
        lage, rader = sb.GitHub(ZEUS, 'tok-x', gh).ci('a' * 40)
        self.assertEqual(lage, 'gron')
        self.assertIn('forhandsvisning (inte obligatorisk, avgör inte): failure', rader)

    def test_pagaende_forhandsvisning_later_inte_ci_vanta(self):
        gh = FakeGitHub(ci='success')
        gh.andra_runs = [{'name': 'forhandsvisning', 'status': 'in_progress', 'conclusion': None,
                          'app': {'slug': 'github-actions'}}]
        self.assertEqual(sb.GitHub(ZEUS, 'tok-x', gh).ci('a' * 40)[0], 'gron')

    def test_bara_forhandsvisning_ar_ingen_ci(self):
        gh = FakeGitHub(ci=None)
        gh.andra_runs = [{'name': 'forhandsvisning', 'status': 'completed', 'conclusion': 'success',
                          'app': {'slug': 'github-actions'}}]
        self.assertEqual(sb.GitHub(ZEUS, 'tok-x', gh).ci('a' * 40)[0], 'ingen')

    def test_rott_kontraktsjobb_avgor_fortfarande(self):
        gh = FakeGitHub(ci='success')
        gh.andra_runs = [
            {'name': 'forhandsvisning', 'status': 'completed', 'conclusion': 'success', 'app': {'slug': 'github-actions'}},
            {'name': 'Kontrakt, Sites, databas och worker', 'status': 'completed', 'conclusion': 'failure',
             'app': {'slug': 'github-actions'}},
        ]
        lage, rader = sb.GitHub(ZEUS, 'tok-x', gh).ci('a' * 40)
        self.assertEqual(lage, 'rod')
        self.assertIn('Kontrakt, Sites, databas och worker: failure', rader)

    def test_kundprojektets_eget_forhandsvisningsjobb_avgor(self):
        # Undantaget gäller bara Zeus eget repo. I ett kundprojekt är ett jobb som heter forhandsvisning projektets prov.
        for slut, lage in (('failure', 'rod'), ('success', 'gron')):
            with self.subTest(slut=slut):
                gh = FakeGitHub(ci='success')
                gh.andra_runs = [{'name': 'forhandsvisning', 'status': 'completed', 'conclusion': slut,
                                  'app': {'slug': 'github-actions'}}]
                lage_ut, rader = pp.GitHub('zeus-projekt/polymorphic', 'tok-x', gh).ci('a' * 40)
                self.assertEqual(lage_ut, lage)
                self.assertIn(f'forhandsvisning: {slut}', rader)
        gh = FakeGitHub(ci='success')
        gh.andra_runs = [{'name': 'forhandsvisning', 'status': 'in_progress', 'conclusion': None,
                          'app': {'slug': 'github-actions'}}]
        self.assertEqual(pp.GitHub('zeus-projekt/polymorphic', 'tok-x', gh).ci('a' * 40)[0], 'vantar')
        gh = FakeGitHub(ci=None)
        gh.andra_runs = [{'name': 'forhandsvisning', 'status': 'completed', 'conclusion': 'success',
                          'app': {'slug': 'github-actions'}}]
        self.assertEqual(pp.GitHub('zeus-projekt/polymorphic', 'tok-x', gh).ci('a' * 40)[0], 'gron')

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

    def test_granskarens_text_kan_inte_se_ut_som_molnets_fel_249(self):
        # 249: granskaren (fri modelltext) skriver som molnets CI-rad eller merge-fel; underkännandet börjar ändå med
        # GRANSKARE_PREFIX, så databasen klassar det aldrig som miljöfel. Molnets egna texter har inget prefix.
        for text in ('CI är röd: forhandsvisning: failure', 'CI är röd: x: startup_failure',
                     'Godkänd men PR #7 kunde inte mergas (HTTP 403); ordern görs om.', 'Bygget stoppades: GitHub svarade inte'):
            with self.subTest(text=text):
                self.tearDown()
                self.setUp()
                svar = [[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande', 'input': {'godkand': False, 'motivering': text}}]]
                res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                                       [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], FakeGitHub(), granskning=svar)
                mot = db.rpcs[-1][1]['p_motivering']
                self.assertFalse(res['ok'])
                self.assertTrue(mot.startswith(pp.GRANSKARE_PREFIX + text), mot)
                self.assertEqual(res['motivering'], mot)
        # Röd CI och misslyckad merge är molnets egna texter, utan prefix.
        for gh, borjan in ((FakeGitHub(ci='failure'), 'CI är röd: '), (FakeGitHub(merge=409), 'Godkänd men ')):
            with self.subTest(borjan=borjan):
                self.tearDown()
                self.setUp()
                res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                                       [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], gh)
                self.assertTrue(db.rpcs[-1][1]['p_motivering'].startswith(borjan), db.rpcs[-1][1]['p_motivering'])
        # Ett godkännande får inget prefix.
        self.tearDown()
        self.setUp()
        res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                               [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], FakeGitHub())
        self.assertFalse(db.rpcs[-1][1]['p_motivering'].startswith(pp.GRANSKARE_PREFIX))

    def test_misslyckad_merge_blir_underkand(self):
        res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                               [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]], FakeGitHub(merge=409))
        self.assertFalse(res['ok'])
        self.assertIn('kunde inte mergas', db.rpcs[-1][1]['p_motivering'])

    def test_enbart_byggjournal_raknas_inte_som_leverans(self):
        gh = FakeGitHub()
        db = FakeDb()
        with self.assertRaisesRegex(pb.ByggFel, 'byggaren ändrade inga filer'):
            self.kor([[journal_anrop(1), tool('klar', 2, sammanfattning='Bara journal')]], gh, db=db)
        self.assertEqual(gh.anrop, [])
        self.assertEqual(db.namn(), [])
        self.assertEqual(len(self.tokens), 1)  # Ingen publiceringsnyckel.

    def test_enbart_byggjournal_startar_inte_ombyggnad(self):
        gh = FakeGitHub()
        db = FakeDb()

        def prov(wt, filer):
            self.fail('enbart byggjournal ska inte utlösa ombyggnad')

        with self.assertRaisesRegex(pb.ByggFel, 'byggaren ändrade inga filer'):
            self.kor([[journal_anrop(1), tool('klar', 2, sammanfattning='Bara journal')]],
                     gh, db=db, prov=prov)
        self.assertEqual(gh.anrop, [])
        self.assertEqual(db.namn(), [])
        self.assertEqual(len(self.tokens), 1)

    def test_ombyggnad_som_aterstaller_enda_produktfilen_nekas(self):
        gh = FakeGitHub()
        db = FakeDb()
        svar = [[tool('write_file', 1, sokvag='README.md', innehall='# Beställd ändring')],
                [journal_anrop(2), tool('klar', 3, sammanfattning='Dokumentationen är klar')]]

        def prov(wt, filer):
            self.assertIn('README.md', filer)
            (wt / 'README.md').write_text('# Polymorphic\n', encoding='utf-8')

        with self.assertRaisesRegex(pb.ByggFel, 'byggaren ändrade inga filer'):
            self.kor(svar, gh, db=db, prov=prov, sokvagar=['README.md'])
        self.assertEqual(gh.anrop, [])
        self.assertEqual(db.namn(), [])
        self.assertEqual(len(self.tokens), 1)

    def test_ombyggnad_med_bestalld_dokumentation_ar_en_leverans(self):
        gh = FakeGitHub()
        svar = [[tool('write_file', 1, sokvag='README.md', innehall='# Beställd ändring')],
                [journal_anrop(2), tool('klar', 3, sammanfattning='Dokumentationen är klar')]]

        def prov(wt, filer):
            self.assertIn('README.md', filer)
            (wt / 'README.md').write_text('# Beställd ändring som provats\n', encoding='utf-8')

        res, _, _ = self.kor(svar, gh, prov=prov, sokvagar=['README.md'])
        self.assertTrue(res['ok'])
        doc = subprocess.check_output(
            ['git', '--git-dir', str(self.bare), 'show', res['head'] + ':README.md'], text=True)
        self.assertEqual(doc, '# Beställd ändring som provats\n')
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
        self.assertEqual(db.namn(), [])
        self.assertEqual(len(self.tokens), 1)  # publiceringens nyckel hämtades aldrig


MERGE_SHA = 'f' * 40  # FakeGitHub: merge-commiten
ADRESS = 'https://zeus-polymorphic.vercel.app'


def vercel(state, context='Vercel'):
    return {'context': context, 'state': state, 'target_url': 'https://vercel.com/zeus/zeus-polymorphic/x'}


class KvittoDb(FakeDb):
    """376: databasens leveranskvitto i liten skala. De fem värden databasen själv läser (PR, head, granskad sha,
    zeus_projektbyggen.url och besöksraden) står här som fält; klar bara när alla tio finns, som
    zeus_projekt_leveranskvitto_bedom."""
    NYCKEL = 'lk-0123456789abcdef'

    def __init__(self, *, url=None, besok_efter=0, **kw):
        super().__init__(**kw)
        self.url, self.besok_efter, self.besok = url, besok_efter, False
        self.kv = None

    def bedom(self):
        k = self.kv
        if k['status'] == 'klar':
            return dict(k)
        saknas = []
        if not k['last_commit']:
            saknas.append('last_commit')
        if k['vercel_status'] != 'klar':
            saknas.append('vercel_status')
        w = k['webblasarprov']
        if not w or not w['gick'] or w['priser'] < 1:
            saknas.append('webblasarprov')
        if (self.url or '').rstrip('/') != k['adress']:
            saknas.append('projekt_url')
        if not self.besok:
            saknas.append('besoksrad')
        k['saknas'] = saknas
        k['korning'] = 'fel' if k['vercel_status'] == 'fel' or (w and not w['gick']) else 'gick' if w else 'pagar'
        k['status'] = 'klar' if not saknas else 'ofullstandig'
        return dict(k)

    def rpc(self, name, args):
        if name == 'zeus_projekt_publicerad_moln':
            self.rpcs.append((name, args))
            if self.kv is None:
                self.kv = {'nyckel': self.NYCKEL, 'status': 'ofullstandig', 'webblasarprov': None,
                           'url_registrerad': False, 'adress': args['p_adress'].rstrip('/')}
            self.kv.update(last_commit=args['p_last_commit'], vercel_status=args['p_vercel'])
            if args['p_vercel'] == 'klar' and self.url is None:
                self.url, self.kv['url_registrerad'] = args['p_adress'], True
            return self.bedom()
        if name == 'zeus_projekt_webblasarprov_moln':
            self.rpcs.append((name, args))
            self.kv['webblasarprov'] = {'gick': args['p_gick'], 'priser': args['p_priser']}
            return self.bedom()
        if name == 'zeus_projekt_leveranskvitto_prova':
            self.rpcs.append((name, args))
            self.besok_efter -= 1
            self.besok = self.besok or self.besok_efter <= 0
            return self.bedom()
        return super().rpc(name, args)


def pris_prov(priser=24, gick=True):
    anrop = []

    def prov(url):
        anrop.append(url)
        return {'gick': gick, 'priser': priser if gick else 0, 'exempel': ['31,5 öre'] if gick and priser else [],
                'orsak': None if gick else 'webbläsaren blev inte klar'}
    prov.anrop = anrop
    return prov


class Publiceringen(Flodet):
    """376 (#1134): efter en lyckad merge till main lämnas leveranskvittot. Vercels produktionsstatus på merge-commiten,
    adressen och ett webbläsarprov med priser kommer från molnet; databasen sätter klar först när också besöksraden
    finns. Ett 200-svar räcker aldrig, och förhandsvisningen är aldrig ett krav."""

    def kor_pub(self, gh, *, prov=None, db=None, **kw):
        self.prov = prov or pris_prov()
        self.sovningar = []

        def publicering(order, db, gh, sha, *, sleep):
            def sov(s):
                self.sovningar.append(s)
            return pp.registrera_publicering(order, db, gh, sha, sleep=sov, prov=self.prov, **kw)
        db = db or KvittoDb()
        granskare = FakeVaxel([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                 'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.',
                                           'kriterier': []}}]])
        granskare.modeller = {'anthropic/x'}
        byggare = FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                             [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]])
        fabrik = {'koda-liten': byggare, 'granska': granskare}
        self.order = order()
        res = pp.run_order(self.order, db=db, tokens=self.token, vaxel_factory=lambda klass, pv: fabrik[klass],
                           workroot=self.work / 'r', run_id=123, request=gh,
                           sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git, sleep=lambda s: None,
                           publicering=publicering)
        return res, db

    def anrop(self, db, namn):
        return [a for n, a in db.rpcs if n == namn]

    def bas(self):
        return subprocess.run(['git', '--git-dir', str(self.bare), 'rev-parse', 'main'], check=True,
                              capture_output=True, text=True).stdout.strip()

    def test_alla_tio_varden_ger_klar(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        res, db = self.kor_pub(gh, db=KvittoDb(besok_efter=2))
        self.assertTrue(res['ok'])
        # 400: kraven frågas först; en databas utan 400 (här: inget svar) ger 376:s prov med priser.
        self.assertEqual(db.namn(), ['zeus_byggorder_inlamnad', 'zeus_byggorder_granskad', 'zeus_projekt_publicerad_moln',
                                     'zeus_projekt_provkrav_moln_400',
                                     'zeus_projekt_webblasarprov_moln', 'zeus_projekt_leveranskvitto_prova',
                                     'zeus_projekt_leveranskvitto_prova'])
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln'), [{
            'p_order': self.order['order_id'], 'p_last_commit': self.bas(), 'p_mergad_sha': MERGE_SHA,
            'p_vercel': 'klar', 'p_adress': ADRESS}])
        self.assertEqual(self.anrop(db, 'zeus_projekt_webblasarprov_moln'), [{
            'p_order': self.order['order_id'], 'p_adress': ADRESS, 'p_gick': True, 'p_priser': 24,
            'p_exempel': ['31,5 öre']}])
        # Webbläsaren öppnar adressen med markören och kvittots nyckel, så att besöksraden kan knytas till kvittot.
        self.assertEqual(self.prov.anrop, [ADRESS + '/?utm_source=zeus-leveranskvitto&utm_content=' + KvittoDb.NYCKEL])
        self.assertIs(res['publicering']['klar'], True)
        self.assertIs(res['publicering']['registrerad'], True)
        self.assertEqual(res['publicering']['utfall'], 'klar')
        self.assertEqual(res['publicering']['bevis'], 'vercel_success')
        self.assertIn('alla tio värden', res['text'])
        self.assertEqual(self.sovningar, [pp.BESOK_INTERVALL_S] * 2)
        # Statusen lästes på merge-commiten, inte på PR:ens head.
        self.assertIn(('GET', f'/repos/zeus-projekt/polymorphic/commits/{MERGE_SHA}/status'),
                      [(m, x) for m, x, _ in gh.anrop])
        self.assertNotIn('zeus_projekt_publicerad', pp.RPC)

    def test_200_svar_utan_besoksrad_ger_inte_klar(self):
        """Det granskaren annars skulle hitta: sidan svarar och priserna syns, men ingen besöksrad sparas."""
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        res, db = self.kor_pub(gh, db=KvittoDb(besok_efter=10 ** 6))
        self.assertTrue(res['ok'])
        self.assertIs(res['publicering']['klar'], False)
        self.assertEqual(res['publicering']['utfall'], 'ofullstandig')
        self.assertEqual(res['publicering']['kvitto']['saknas'], ['besoksrad'])
        self.assertIn('saknas: besoksrad', res['text'])
        self.assertNotIn('alla tio', res['text'])
        # Väntan på besöksraden är begränsad.
        self.assertEqual(self.sovningar, [pp.BESOK_INTERVALL_S] * (pp.BESOK_VANTA_S // pp.BESOK_INTERVALL_S))
        self.assertIs(self.anrop(db, 'zeus_byggorder_granskad')[0]['p_godkand'], True)

    def test_utan_vercelstatus_racker_inget_200_svar(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = []
        res, db = self.kor_pub(gh, vanta_s=40, intervall_s=20)
        self.assertTrue(res['ok'])
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln')[0]['p_vercel'], None)
        self.assertEqual(self.anrop(db, 'zeus_projekt_webblasarprov_moln'), [])
        self.assertEqual(self.prov.anrop, [])  # inget webbläsarprov utan Vercels klar
        self.assertIs(res['publicering']['registrerad'], False)
        self.assertIs(res['publicering']['klar'], False)
        self.assertEqual(res['publicering']['utfall'], 'ingen_status')
        self.assertIsNone(db.url)
        self.assertEqual(self.sovningar, [20, 20])
        self.assertFalse(hasattr(pp, 'adress_svarar'))

    def test_deploy_som_blir_klar_under_vantan(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [[], [vercel('pending')], [vercel('success')]]
        res, db = self.kor_pub(gh)
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln')[0]['p_vercel'], 'klar')
        # Två varv på Vercel, sedan ett varv tills besöksraden finns.
        self.assertEqual(self.sovningar, [pp.PUBLICERING_INTERVALL_S] * 2 + [pp.BESOK_INTERVALL_S])
        self.assertIs(res['publicering']['klar'], True)

    def test_deploy_ej_klar_ger_ofullstandigt_kvitto_och_stoppar_inget(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('pending')]
        res, db = self.kor_pub(gh)
        self.assertTrue(res['ok'])
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln')[0]['p_vercel'], 'vantar')
        self.assertEqual(self.prov.anrop, [])
        self.assertIs(res['publicering']['registrerad'], False)
        self.assertIn('inte klar', res['text'])
        self.assertIn('godkänd och mergad', res['text'])
        self.assertEqual(len(self.sovningar), pp.PUBLICERING_VANTA_S // pp.PUBLICERING_INTERVALL_S)
        self.assertIs(self.anrop(db, 'zeus_byggorder_granskad')[0]['p_godkand'], True)

    def test_misslyckad_deploy_ger_korning_fel(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('failure')]
        res, db = self.kor_pub(gh)
        self.assertTrue(res['ok'])
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln')[0]['p_vercel'], 'fel')
        self.assertEqual(res['publicering']['kvitto']['korning'], 'fel')
        self.assertIn('misslyckades', res['publicering']['text'])
        self.assertEqual(self.sovningar, [])
        self.assertEqual(self.prov.anrop, [])

    def test_webblasarprov_utan_priser_eller_som_inte_gick(self):
        for prov, saknas in ((pris_prov(priser=0), 'webblasarprov'), (pris_prov(gick=False), 'webblasarprov')):
            with self.subTest(prov=prov):
                self.tearDown()
                self.setUp()
                gh = FakeGitHub()
                gh.sha_statuses[MERGE_SHA] = [vercel('success')]
                res, db = self.kor_pub(gh, prov=prov)
                self.assertIs(res['publicering']['klar'], False)
                self.assertIn(saknas, res['publicering']['kvitto']['saknas'])
        # Ett prov som inte gick: ingen väntan på besöksraden.
        self.assertEqual(self.sovningar, [])
        self.assertIn('webbläsarprovet: webbläsaren blev inte klar', res['text'])

    def test_forhandsvisning_saknas_eller_blockerad_paverkar_inte(self):
        for pr_status in ([], [vercel('failure')], [vercel('error', 'Vercel – zeus-polymorphic')]):
            with self.subTest(pr_status=pr_status):
                self.tearDown()
                self.setUp()
                gh = FakeGitHub()
                gh.statuses = pr_status  # PR:ens head: ingen förhandsvisning, eller Vercel vägrade bygga den
                gh.sha_statuses[MERGE_SHA] = [vercel('success')]
                res, db = self.kor_pub(gh)
                self.assertTrue(res['ok'])
                self.assertIs(res['publicering']['klar'], True)

    def test_annat_vercelprojekt_raknas_inte(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success', 'Vercel – zeus-annat'), vercel('success', 'Vercel Preview')]
        res, db = self.kor_pub(gh, vanta_s=0)
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln')[0]['p_vercel'], None)
        self.assertEqual(self.prov.anrop, [])

    def test_eget_projekts_namngivna_status_raknas(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success', 'Vercel – zeus-polymorphic')]
        res, db = self.kor_pub(gh)
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln')[0]['p_vercel'], 'klar')

    def test_databasens_nej_stoppar_inte_kedjan(self):
        class NejDb(KvittoDb):
            def rpc(self, name, args):
                if name == 'zeus_projekt_publicerad_moln':
                    self.rpcs.append((name, args))
                    raise RuntimeError("{'message': 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt'}")
                return super().rpc(name, args)
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        res, db = self.kor_pub(gh, db=NejDb())
        self.assertTrue(res['ok'])
        self.assertIs(res['publicering']['registrerad'], False)
        self.assertIs(res['publicering']['klar'], False)
        self.assertIn('saknar publicera', res['publicering']['text'])
        self.assertIs(self.anrop(db, 'zeus_byggorder_granskad')[0]['p_godkand'], True)

    def test_ingen_publicering_utan_merge(self):
        gh = FakeGitHub(merge=409)
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        res, db = self.kor_pub(gh)
        self.assertFalse(res['ok'])
        self.assertEqual(self.anrop(db, 'zeus_projekt_publicerad_moln'), [])
        self.assertIsNone(res['publicering'])
        self.assertEqual(self.prov.anrop, [])

    def test_okand_merge_sha_ger_inget_kvitto(self):
        gh = FakeGitHub()
        db = KvittoDb()
        res = pp.registrera_publicering(order(), db, pp.GitHub('zeus-projekt/polymorphic', 'tok-1', gh), None,
                                        sleep=lambda s: None, prov=pris_prov())
        self.assertEqual((res['registrerad'], res['klar'], res['utfall']), (False, False, 'okand_sha'))
        self.assertEqual(db.rpcs, [])

    def test_ogiltig_slug_bygger_ingen_adress(self):
        for slug in ('x.evil.se/', 'A', 'elpris/../x', None, 'ab' * 20):
            with self.subTest(slug=slug):
                db = KvittoDb()
                res = pp.registrera_publicering(order(slug=slug), db, None, MERGE_SHA, sleep=lambda s: None,
                                                prov=lambda url: self.fail('webbläsaren startades'))
                self.assertEqual(res['utfall'], 'ogiltig_slug')
                self.assertEqual(db.rpcs, [])

    def test_ogiltig_last_commit_skickas_som_saknad(self):
        o = order()
        o['_last_commit'] = 'main'
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        db = KvittoDb(besok_efter=0)
        res = pp.registrera_publicering(o, db, pp.GitHub('zeus-projekt/polymorphic', 'tok-1', gh), MERGE_SHA,
                                        sleep=lambda s: None, prov=pris_prov())
        self.assertIsNone(self.anrop(db, 'zeus_projekt_publicerad_moln')[0]['p_last_commit'])
        self.assertIs(res['klar'], False)
        self.assertIn('last_commit', res['kvitto']['saknas'])

    def test_befintlig_adress_skrivs_inte_over(self):
        db = KvittoDb(url='https://elpriskollen.se/', besok_efter=0)
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        res, db = self.kor_pub(gh, db=db)
        self.assertTrue(res['ok'])
        self.assertEqual(db.url, 'https://elpriskollen.se/')
        self.assertIs(res['publicering']['registrerad'], False)
        self.assertIs(res['publicering']['klar'], False)
        self.assertEqual(res['publicering']['kvitto']['saknas'], ['projekt_url'])

    def test_avbrott_under_publiceringen_propagerar(self):
        def publicering(order, db, gh, sha, *, sleep):
            raise pp.Avbruten()
        byggare = FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='x')],
                             [journal_anrop(2), tool('klar', 12, sammanfattning='klart')]])
        granskare = FakeVaxel([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                 'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.',
                                           'kriterier': []}}]])
        granskare.modeller = {'anthropic/x'}
        fabrik = {'koda-liten': byggare, 'granska': granskare}
        with self.assertRaises(pp.Avbruten):
            pp.run_order(order(), db=FakeDb(), tokens=self.token, vaxel_factory=lambda k, pv: fabrik[k],
                         workroot=self.work / 'r', run_id=123, request=FakeGitHub(),
                         sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git, sleep=lambda s: None,
                         publicering=publicering)

    def test_projektvagen_lamnar_kvitto_men_inte_import_eller_sjalvbygget(self):
        class Db:
            granskarfamiljer = None

            def installning(self, nyckel):
                return 'zeus-projekt'
        extra = pp._projekt_forbered(order(), Db(), {'ZEUS_BYGGARE_APP_ID': '1', 'ZEUS_BYGGARE_APP_KEY': 'k'})
        self.assertIs(extra['publicering'], pp.registrera_publicering)
        for namn in ('zeus_projekt_publicerad_moln', 'zeus_projekt_webblasarprov_moln', 'zeus_projekt_leveranskvitto_prova'):
            self.assertIn(namn, pp.RPC)
        # Självbygget och ett importerat repo mergas aldrig av Zeus; deras förberedelser ger ingen publicering.
        src = (ROOT / 'cloud' / 'sjalvbygge.py').read_text(encoding='utf-8')
        self.assertNotIn('publicering', src)
        imp = (ROOT / 'cloud' / 'projektpr.py').read_text(encoding='utf-8').split('def _import_forbered')[1]
        self.assertNotIn('publicering', imp.split('def _projekt_forbered')[0])

    def test_adressen_ar_bara_projektets_vercel_app(self):
        self.assertEqual(pp.produktionsadress('elpriskollen'), 'https://zeus-elpriskollen.vercel.app')
        for url in ('https://zeus-x.vercel.app.evil.se', 'http://zeus-elpriskollen.vercel.app',
                    'https://elpriskollen.vercel.app', 'https://zeus-elpriskollen.vercel.app/x', None):
            with self.subTest(url=url):
                res = pp.webblasarprov(url, run=lambda *a, **k: self.fail('webbläsaren startades'), binar='/bin/chrome')
                self.assertEqual((res['gick'], res['priser']), (False, 0))


class Webblasarprovet(unittest.TestCase):
    """376: webbläsarprovet startar Chrome med en tom miljö mot projektets Vercel-adress och räknar priserna i den
    färdiga DOM:en (skript och stilar räknas inte)."""
    URL = ADRESS + '/?utm_source=zeus-leveranskvitto&utm_content=lk-0123456789abcdef'

    def kor(self, dom, kod=0):
        self.args = []

        def run(args, **kw):
            self.args.append((args, kw))
            return subprocess.CompletedProcess(args, kod, dom.encode('utf-8'), b'')
        return pp.webblasarprov(self.URL, run=run, binar='/usr/bin/chrome')

    def test_priserna_raknas_i_den_fardiga_sidan(self):
        dom = ('<html><head><style>.x{content:"9 kr"}</style><script>var p = "5 öre";</script></head><body>'
               '<p>Snitt 45,3 öre/kWh.</p><ol><li><span>00:00</span><span>31,5 öre</span></li>'
               '<li><span>01:00</span><span>-2,1 öre</span></li><li>1 234 kr</li></ol>'
               '<footer>Spotpris i öre/kWh</footer></body></html>')
        res = self.kor(dom)
        self.assertEqual({k: res[k] for k in ('gick', 'priser', 'exempel', 'orsak')},
                         {'gick': True, 'priser': 4, 'exempel': ['45,3 öre', '31,5 öre', '-2,1 öre', '1 234 kr'],
                          'orsak': None})
        self.assertNotIn('http_status', res)  # utan 400:s krav görs ingen HTTP-hämtning
        args, kw = self.args[0]
        # Webbläsarens egen process med verklig tidsbudget (webblasare_dom.py), inte Chromes virtuella tid.
        self.assertEqual(args, [sys.executable, str(ROOT / 'cloud' / 'webblasare_dom.py'), '/usr/bin/chrome', self.URL,
                                str(pp.WEBBLASARE_BUDGET_MS), pp.WEBBLASARE_UA])
        self.assertTrue(pp.WEBBLASARE_SKRIPT.is_file())
        self.assertEqual(sorted(kw['env']), ['HOME', 'PATH'])  # inga nycklar till webbläsaren
        self.assertEqual(kw['timeout'], pp.WEBBLASARE_S)
        self.assertGreater(pp.WEBBLASARE_S * 1000, pp.WEBBLASARE_BUDGET_MS * 2)  # start och stängning ryms
        self.assertEqual(res['svarade_inte'], [])

    def test_user_agent_ar_ingen_robot_for_besok(self):
        """Edge Function besok (supabase/functions/besok/logik.ts) kastar robotar; webbläsarprovets besök ska räknas."""
        ts = (ROOT / 'supabase/functions/besok/logik.ts').read_text(encoding='utf-8')
        m = re.search(r'^const ROBOT = /(.+)/([a-z]*);$', ts, re.MULTILINE)
        self.assertIsNotNone(m, 'ROBOT-mönstret i logik.ts har ändrat form')
        robot = re.compile(m.group(1).replace('\\/', '/'), re.IGNORECASE if 'i' in m.group(2) else 0)
        kort = re.search(r'webblasare\.length < (\d+)', ts)
        self.assertIsNotNone(kort)
        self.assertIsNone(robot.search(pp.WEBBLASARE_UA), pp.WEBBLASARE_UA)
        self.assertGreaterEqual(len(pp.WEBBLASARE_UA), int(kort.group(1)))
        # Kontroll av provet: Chromes egen headless-sträng fångas av samma mönster.
        self.assertIsNotNone(robot.search('Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) '
                                          'HeadlessChrome/131.0.0.0 Safari/537.36'))

    def test_prov_som_inte_ger_ett_svar(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        db = KvittoDb()
        res = pp.registrera_publicering(order(), db, pp.GitHub('zeus-projekt/polymorphic', 'tok-1', gh), MERGE_SHA,
                                        sleep=lambda s: None, prov=lambda url: None)
        self.assertIs(res['klar'], False)
        self.assertEqual([a['p_gick'] for n, a in db.rpcs if n == 'zeus_projekt_webblasarprov_moln'], [False])

    def test_sida_utan_priser(self):
        res = self.kor('<html><body><p class="tom">Hämtar priser…</p><p>Spotpris i öre/kWh</p></body></html>')
        self.assertEqual((res['gick'], res['priser'], res['orsak']), (True, 0, 'inga priser på sidan'))

    def test_webblasaren_som_inte_gick(self):
        self.assertEqual(self.kor('', kod=0)['gick'], False)
        self.assertEqual(self.kor('<html>31 öre</html>', kod=1)['gick'], False)

        def tid(args, **kw):
            raise subprocess.TimeoutExpired(args, 1)
        self.assertEqual(pp.webblasarprov(self.URL, run=tid, binar='/usr/bin/chrome')['orsak'], 'webbläsaren blev inte klar')
        with mock.patch.object(pp.bv, 'chrome', return_value=None):
            self.assertEqual(pp.webblasarprov(self.URL, run=lambda *a, **k: self.fail('start'))['orsak'],
                             'ingen webbläsare i körningen')


class WebblasarprovetsTidsgrans(unittest.TestCase):
    """2026-12-08: en värd som aldrig svarar (HaV från molnet) ska inte ta hela provet. DOM:en läses när budgeten
    är slut, och värdarna som inte svarade rapporteras."""
    URL = Webblasarprovet.URL

    def kor(self, dom, logg, kod=0, **kw):
        def run(args, **_):
            return subprocess.CompletedProcess(args, kod, dom.encode('utf-8'), logg.encode('utf-8'))
        return pp.webblasarprov(self.URL, run=run, binar='/usr/bin/chrome', **kw)

    def test_sidan_provas_trots_vard_som_inte_svarade(self):
        logg = ('[pageerror] Uncaught TypeError: x is undefined\n'
                'ZEUS-SVARADE-INTE:gw.havochvatten.se,evil host;rm\n')
        res = self.kor('<html><body><p>Badplats 21 °C</p></body></html>', logg, krav=[{'typ': 'sida'}],
                       hamta=lambda url: (200, b''))
        self.assertIs(res['gick'], True)
        self.assertEqual(res['svarade_inte'], ['gw.havochvatten.se'])  # bara giltiga värdnamn
        self.assertEqual(res['konsolfel'], 1)
        self.assertNotIn('svarade_inte', pp.FAKTA_NYCKLAR)  # databasens fakta är oförändrade

    def test_ingen_sida_namner_varden(self):
        res = self.kor('', 'ZEUS-SVARADE-INTE:zeus-a.vercel.app\n', kod=2)
        self.assertIs(res['gick'], False)
        self.assertEqual(res['orsak'], 'webbläsaren gav ingen sida (kod 2); svarade inte: zeus-a.vercel.app')
        self.assertLessEqual(len(res['orsak']), 200)  # 400 sparar högst 200 tecken

    def test_kvittots_text_namner_varden(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        res = pp.registrera_publicering(order(), KvittoDb(), pp.GitHub('zeus-projekt/polymorphic', 'tok-1', gh),
                                        MERGE_SHA, sleep=lambda s: None, besok_vanta_s=0,
                                        prov=lambda url: {**pris_prov(priser=0)(url), 'svarade_inte': ['gw.havochvatten.se']})
        self.assertIn('svarade inte: gw.havochvatten.se', res['text'])

    def test_processgruppen_dodas_vid_tidsgransen(self):
        start = time.monotonic()
        with self.assertRaises(subprocess.TimeoutExpired):
            pp.kor_processgrupp(['sh', '-c', 'sleep 30 & sleep 30'], timeout=1, env={'PATH': '/usr/bin:/bin'})
        self.assertLess(time.monotonic() - start, 10)
        p = pp.kor_processgrupp(['sh', '-c', 'printf dom; printf logg >&2'], timeout=10, env={'PATH': '/usr/bin:/bin'})
        self.assertEqual((p.returncode, p.stdout, p.stderr), (0, b'dom', b'logg'))


class WebblasareDom(unittest.TestCase):
    """cloud/webblasare_dom.py med en låtsad Playwright: budgeten tar slut medan ett anrop väntar."""

    def test_dom_lases_nar_tiden_tar_slut(self):
        from cloud import webblasare_dom as wd
        nu = [0.0]
        handelser = {}
        goto_tid = []
        start_kw = {}

        class Anrop:
            def __init__(self, url):
                self.url = url

        class Sida:
            def on(self, namn, f):
                handelser[namn] = f

            def goto(self, url, wait_until, timeout):
                goto_tid.append(timeout)
                self.hav = Anrop('https://gw.havochvatten.se/x')
                smhi = Anrop('https://opendata-download-metfcst.smhi.se/y')
                for a in (Anrop(url), self.hav, smhi):
                    handelser['request'](a)
                handelser['requestfinished'](smhi)
                handelser['pageerror'](type('E', (), {'name': 'TypeError', 'message': 'x'})())

            def wait_for_load_state(self, lage, timeout):
                if lage == 'networkidle':
                    nu[0] += timeout / 1000
                    raise TimeoutError('networkidle')

            def wait_for_timeout(self, ms):
                raise AssertionError('ingen vila när tiden redan är slut')

            def content(self):
                return '<html><body>Delvis</body></html>'

        class Webblasare:
            stangd = False

            def new_context(self, user_agent):
                self.ua = user_agent
                return type('K', (), {'new_page': lambda _: Sida()})()

            def close(self):
                Webblasare.stangd = True

        class PW:
            def __enter__(self):
                def launch(_, **kw):
                    start_kw.update(kw)
                    nu[0] += 20  # en långsam start ska inte äta sidans budget
                    return Webblasare()
                return type('P', (), {'chromium': type('C', (), {'launch': launch})()})()

            def __exit__(self, *a):
                return False

        dom, fel, vardar = wd.oppna('/usr/bin/chrome', 'https://zeus-a.vercel.app/', 15, 'UA',
                                    playwright=PW, klocka=lambda: nu[0])
        self.assertEqual(dom, '<html><body>Delvis</body></html>')
        # Huvudsidan räknas också som väntande i låtsasversionen; havochvatten finns med, smhi inte.
        self.assertEqual(vardar, ['gw.havochvatten.se', 'zeus-a.vercel.app'])
        self.assertEqual(fel, ['[pageerror] Uncaught TypeError: x'])
        self.assertIsNotNone(pp.OHANTERAT.search(fel[0]))
        self.assertTrue(Webblasare.stangd)
        self.assertEqual(goto_tid, [15000])
        # Sidans skript körs aldrig utan Chromes sandbox (Playwrights standard är --no-sandbox).
        self.assertIs(start_kw['chromium_sandbox'], True)
        self.assertNotIn('--no-sandbox', start_kw['args'])

    def test_verkliga_startargument_har_sandbox(self):
        """Playwright startar en låtsad Chrome som bara skriver ner sina argument: inget --no-sandbox."""
        try:
            import playwright  # noqa: F401
        except ImportError:
            self.skipTest('playwright saknas i den här miljön')
        with tempfile.TemporaryDirectory() as tmp:
            logg = Path(tmp) / 'argv.txt'
            falsk = Path(tmp) / 'chrome'
            falsk.write_text(f'#!/bin/sh\nprintf "%s\\n" "$@" > {logg}\nexit 1\n', encoding='utf-8')
            falsk.chmod(0o755)
            p = subprocess.run([sys.executable, str(pp.WEBBLASARE_SKRIPT), str(falsk), 'https://zeus-a.vercel.app/', '2000',
                                'UA'], capture_output=True, timeout=60,
                               env={'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'HOME': tmp})
            self.assertEqual(p.returncode, 3, p.stderr.decode(errors='replace')[-500:])  # ingen sida, inget grönt
            argv = logg.read_text(encoding='utf-8').splitlines()
        self.assertTrue(argv, 'den låtsade webbläsaren startades inte')
        self.assertNotIn('--no-sandbox', argv)

    def test_webblasare_som_kastar_ger_kod_och_orsak(self):
        from cloud import webblasare_dom as wd
        import contextlib
        import io

        def oppna(*a, vantar, felrader, **kw):
            vantar['r'] = 'gw.havochvatten.se'
            felrader.append('[pageerror] Uncaught Error: x')
            raise RuntimeError('content\nkastade')
        fel = io.StringIO()
        with mock.patch.object(wd, 'oppna', oppna), contextlib.redirect_stderr(fel):
            kod = wd.main(['x', '/usr/bin/chrome', 'https://zeus-a.vercel.app/', '15000', 'UA'])
        self.assertEqual(kod, 3)
        self.assertEqual(fel.getvalue().splitlines(), ['[pageerror] Uncaught Error: x',
                                                       '[webblasare] RuntimeError: content kastade',
                                                       'ZEUS-SVARADE-INTE:gw.havochvatten.se'])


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
        # 252: utan småtak visas ingen gräns per order i stället för talet 99 999 999.
        self.assertIn('egna ordrar och står i målet', fbm.underlag_md(order(forsok=2), ws, {}))
        self.assertNotIn('egna ordrar och står i målet', fbm.underlag_md(order(forsok=0), ws, {}))
        md = fbm.underlag_md(order(), ws, {'kvar_sek': 99999999})
        self.assertIn('Kvar av orderns budget: ingen gräns per order (bara Zeus gemensamma månadstak).', md)
        self.assertNotIn('99999999', md)

        class Trasig:
            def create(self, **req):
                raise pb.ByggFel('växeln svarade inte')
        self.assertIsNone(fbm.forbedom(order(), ws, Trasig(), db))
        self.assertIsNone(fbm.forbedom(order(), ws, FakeVaxel([[{'type': 'text', 'text': 'vet inte'}]]), db))

    def test_utan_svar_lases_uppdragets_status(self):
        # 227: förbedömningen ger inget svar. Är uppdraget inte längre igång avbryts bygget; annars fortsätter det.
        class Db:
            def __init__(self, status):
                self.status = status

            def rpc(self, name, args):
                if name == 'zeus_byggorder_forbedomning_underlag':
                    return {'kvar_sek': 100, 'risk': [], 'forsok': [], 'modeller': []}
                raise RuntimeError('svaret kom aldrig fram')

            def uppdrag_status(self, task_id):
                return self.status
        ws = pb.Arbetskatalog(self.work, ['index.html'])
        (self.work / 'index.html').write_text('<h1>x</h1>')
        with self.assertRaises(fbm.UppdragetInteIgang) as cm:
            fbm.forbedom(order(), ws, FakeVaxel([[{'type': 'text', 'text': json.dumps(BED)}]]), Db('pending'))
        self.assertEqual(str(cm.exception), 'pending')
        self.assertIsNone(fbm.forbedom(order(), ws, FakeVaxel([[{'type': 'text', 'text': json.dumps(BED)}]]), Db('running')))
        self.assertIsNone(fbm.forbedom(order(), ws, FakeVaxel([[{'type': 'text', 'text': 'vet inte'}]]), Db(None)))
        # run_order gör det till Vantar: inget byggs.
        byggare = FakeVaxel([[tool('klar', 1, sammanfattning='x')]])

        def forbedom(o, w):
            raise fbm.UppdragetInteIgang('pending')
        with self.assertRaises(pp.Vantar):
            pp.run_order(order(), db=FakeDb(), tokens=self.token, vaxel_factory=lambda k, p: byggare,
                         workroot=self.work / 'rs', run_id=1, request=FakeGitHub(), run=self.run_git,
                         sleep=lambda s: None, forbedom=forbedom)
        self.assertEqual(byggare.anrop, [])

    def test_forbedomningen_haller_sig_inom_klassens_tak(self):
        # 204: växeln svarar 400 när max_tokens är över klassens tak (zeus_klasser.max_tokens_tak för klassa).
        sql = (ROOT / 'supabase' / 'migrations' / '038_leverantorer_installningar.sql').read_text(encoding='utf-8')
        tak = int(re.search(r"\('klassa', '[^']*', (\d+)\)", sql).group(1))
        self.assertLessEqual(fbm.MAX_TOKENS, tak)

        class Db:
            def rpc(self, name, args):
                return {'kvar_sek': 100} if name == 'zeus_byggorder_forbedomning_underlag' else {'bygg': True}
        ws = pb.Arbetskatalog(self.work, ['index.html'])
        v = FakeVaxel([[{'type': 'text', 'text': json.dumps(BED)}]])
        fbm.forbedom(order(), ws, v, Db())
        self.assertEqual(v.anrop[0]['max_tokens'], fbm.MAX_TOKENS)

    def test_vanta_bygger_inget_och_ar_inget_stopp(self):
        # 227: ingen ledig leverantör: databasen har lämnat tillbaka uppdraget; run_order kastar Vantar, inte ByggFel.
        byggare = FakeVaxel([[tool('klar', 1, sammanfattning='x')]])
        with self.assertRaises(pp.Vantar) as cm:
            pp.run_order(order(), db=FakeDb(), tokens=self.token, vaxel_factory=lambda k, p: byggare,
                         workroot=self.work / 'rv', run_id=1, request=FakeGitHub(), run=self.run_git,
                         sleep=lambda s: None,
                         forbedom=lambda o, ws: {'bygg': False, 'vanta': True, 'orsak': 'Förbedömningen: alla upptagna'})
        self.assertNotIsInstance(cm.exception, pb.ByggFel)
        self.assertIn('alla upptagna', str(cm.exception))
        self.assertEqual(byggare.anrop, [])

    def test_utredningsorder_ersatter_uppdraget(self):
        # 251: förbedömningen lade en utredningsorder; run_order kastar Ersatt (en Vantar), inget byggs.
        byggare = FakeVaxel([[tool('klar', 1, sammanfattning='x')]])
        with self.assertRaises(pp.Ersatt) as cm:
            pp.run_order(order(), db=FakeDb(), tokens=self.token, vaxel_factory=lambda k, p: byggare,
                         workroot=self.work / 're', run_id=1, request=FakeGitHub(), run=self.run_git,
                         sleep=lambda s: None,
                         forbedom=lambda o, ws: {'bygg': False, 'vanta': True, 'utredningsorder': 'u-1',
                                                 'orsak': 'Förbedömningen (251): samma_fel, utredningsorder u-1'})
        self.assertNotIsInstance(cm.exception, pb.ByggFel)
        self.assertIsInstance(cm.exception, pp.Vantar)
        self.assertEqual(byggare.anrop, [])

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
        # Projektvägen: publiceringskontrollens krav står i första meddelandet, med projektets adress.
        self.assertIn(f"`{pp.produktionsadress(o['slug'])}/`", forsta)

    def test_forbedomningens_granskare_foljer_med(self):
        # 226: byter förbedömningen byggare och granskare följer granskaren med i ordern (och historiken).
        fabrik_klasser = []

        def fabrik(klass, pv):
            fabrik_klasser.append(klass)
            if klass == 'granska':
                return FakeVaxel([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                    'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.'}}]])
            return FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                              [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]])
        o = order()
        res = pp.run_order(o, db=FakeDb(), tokens=self.token, vaxel_factory=fabrik, workroot=self.work / 'r3',
                           run_id=3, request=FakeGitHub(), sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git,
                           sleep=lambda s: None,
                           forbedom=lambda o, ws: {'bygg': True, 'klass': 'koda-stor', 'leverantor': 'moonshot',
                                                   'modell': 'kimi-k3', 'granskare_leverantor': 'gemini_vertex_eu',
                                                   'granskare_modell': 'gemini-3.5-flash-lite'})
        self.assertTrue(res['ok'])
        self.assertEqual(o['granskare'], {'leverantor': 'gemini_vertex_eu', 'modell': 'gemini-3.5-flash-lite'})
        self.assertEqual(o['_forsok']['granskare'], 'gemini_vertex_eu/gemini-3.5-flash-lite')

    def test_forbedomningen_kan_ta_bort_inaktuell_granskare(self):
        # 226: byter förbedömningen byggare och granskare följer granskaren med i ordern (och historiken).
        fabrik_klasser = []

        def fabrik(klass, pv):
            fabrik_klasser.append(klass)
            if klass == 'granska':
                self.fail('En borttagen granskare får inte anropas')
                return FakeVaxel([[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande',
                                    'input': {'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.'}}]])
            return FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                              [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]])
        o = order()
        res = pp.run_order(o, db=FakeDb(), tokens=self.token, vaxel_factory=fabrik, workroot=self.work / 'r3',
                           run_id=3, request=FakeGitHub(), sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git,
                           sleep=lambda s: None,
                           forbedom=lambda o, ws: {'bygg': True, 'klass': 'koda-stor', 'leverantor': 'moonshot',
                                                   'modell': 'kimi-k3', 'granskare_leverantor': None,
                                                   'granskare_modell': None})
        self.assertFalse(res['ok'])
        self.assertIsNone(o['granskare'])
        self.assertIsNone(o['_forsok']['granskare'])
        self.assertEqual(o['_forsok']['verifieringsarbete'], 'kriteriebevis_saknas')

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

    def test_inget_underhall_i_bakgrunden(self):
        # Ett frånkopplat `git maintenance --auto` skrev i objects/ under städningen (main bcf81aa, test_sjalvbygge).
        sett = []
        pp.git('/x.git', '/x', 'status', run=lambda cmd, **kw: sett.append(kw['env']) or
               subprocess.CompletedProcess(cmd, 0, '', ''))
        pp.git('/x.git', '/x', 'fetch', token='t', run=lambda cmd, **kw: sett.append(kw['env']) or
               subprocess.CompletedProcess(cmd, 0, '', ''))
        for env in sett:
            konf = {env[f'GIT_CONFIG_KEY_{i}']: env[f'GIT_CONFIG_VALUE_{i}'] for i in range(int(env['GIT_CONFIG_COUNT']))}
            self.assertEqual((konf['gc.auto'], konf['maintenance.auto']), ('0', 'false'))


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

    def test_vanta_avslutar_korningen_utan_forsok(self):
        # 227: körningen avslutas som avbruten med orsaken vantar_leverantor; inget försök loggas och uppdraget
        # markeras inte som misslyckat (databasen har redan satt det till pending).
        c, log = self.client(order())
        with mock.patch.object(pp, 'run_order', side_effect=pp.Vantar('alla upptagna')), \
                mock.patch.object(pp, '_projekt_forbered', return_value={}):
            self.assertEqual(pp.main(self.env(), make_client=lambda: c), 0)
        namn = [x[1] for x in log if x[0] == 'rpc']
        self.assertNotIn('zeus_forsok_logga', namn)
        self.assertEqual([x for x in log if x[0] == 'update'], [])
        klar = [x for x in log if x[1] == 'zeus_moln_klar'][0][2]
        self.assertEqual((klar['p_utfall'], klar['p_orsak']), ('avbruten', 'vantar_leverantor'))
        self.assertEqual(pp.VANTAR_ORSAK, 'vantar_leverantor')

    def test_verifieringsarbete_blir_inte_underkant_bygge_eller_positiv_leverans(self):
        c, log = self.client(order())
        res = {'ok': False, 'verifieringsarbete': 'kriteriebevis_saknas',
               'motivering': 'Låsta kriterier saknar provbevis.',
               'text': 'PR byggd; leveransen är inte verifierad.'}
        with mock.patch.object(pp, 'run_order', return_value=res), \
                mock.patch.object(pp, '_projekt_forbered', return_value={}):
            self.assertEqual(pp.main(self.env(), make_client=lambda: c), 0)
        calls = [x[1] for x in log if x[0] == 'rpc']
        self.assertNotIn('zeus_byggorder_granskad', calls)
        self.assertNotIn('zeus_import_granskad', calls)
        self.assertNotIn('zeus_sjalv_granskad', calls)
        attempt = [x for x in log if x[1] == 'zeus_forsok_logga'][0][2]['p_utfall']
        self.assertEqual(attempt['resultat'], 'stoppad')
        self.assertNotIn('kriterier', attempt)
        self.assertIn('saknar provbevis', attempt['fel'])
        update = [x for x in log if x[0] == 'update'][0][2]
        self.assertIn('inte verifierad', update['result'])

    def test_saknad_reservgranskare_ger_synligt_korningsfel(self):
        c, log = self.client(order())
        res = {'ok': False, 'verifieringsarbete': 'reservgranskare_saknas',
               'motivering': 'Ingen annan granskarfamilj är tillgänglig.',
               'text': 'PR 7 väntar på en annan granskarfamilj.'}
        with mock.patch.object(pp, 'run_order', return_value=res), \
                mock.patch.object(pp, '_projekt_forbered', return_value={}):
            self.assertEqual(pp.main(self.env(), make_client=lambda: c), 1)
        update = next(x[2] for x in log if x[0] == 'update')
        self.assertEqual(update['status'], 'failed')
        self.assertEqual(update['error'], res['text'])
        avslut = next(x[2] for x in log if x[1] == 'zeus_moln_klar')
        self.assertEqual((avslut['p_utfall'], avslut['p_orsak']), ('misslyckad', 'reservgranskare_saknas'))

    def test_ersatt_avslutar_korningen_med_egen_orsak(self):
        # 251: ett uppdrag som ersattes av en utredningsorder avslutas som avbruten med orsaken ersatt_utredning,
        # inte vantar_leverantor; inget försök loggas och uppdraget markeras inte (databasen har avslutat det).
        c, log = self.client(order())
        with mock.patch.object(pp, 'run_order', side_effect=pp.Ersatt('utredningsorder u-1')), \
                mock.patch.object(pp, '_projekt_forbered', return_value={}):
            self.assertEqual(pp.main(self.env(), make_client=lambda: c), 0)
        namn = [x[1] for x in log if x[0] == 'rpc']
        self.assertNotIn('zeus_forsok_logga', namn)
        self.assertEqual([x for x in log if x[0] == 'update'], [])
        klar = [x for x in log if x[1] == 'zeus_moln_klar'][0][2]
        self.assertEqual((klar['p_utfall'], klar['p_orsak']), ('avbruten', 'ersatt_utredning'))
        self.assertRegex(pp.ERSATT_ORSAK, r'^[a-z0-9_:]{1,80}$')

    def test_avbruten_under_kontexten_bokfors_som_avbruten(self):
        # C2: GitHubs avbrott medan skyddsreglerna läses (zeus_byggorder_kontext) blir inte "skyddsreglerna kunde
        # inte läsas" (ByggFel, bygge_fel) utan en avbruten körning.
        c, log = self.client(order())
        rpc = c.rpc

        def avbryt_vid_kontexten(name, args):
            if name == 'zeus_byggorder_kontext':
                raise pp.Avbruten()
            return rpc(name, args)
        c.rpc = avbryt_vid_kontexten
        with mock.patch.object(pp, '_projekt_forbered', return_value={'tokens': lambda p: 'tok', 'request': None}), \
                mock.patch.object(pp, 'git', return_value='a' * 40):
            self.assertEqual(pp.main(self.env(), make_client=lambda: c), 130)
        klar = next(x[2] for x in log if x[1] == 'zeus_moln_klar')
        self.assertEqual((klar['p_utfall'], klar['p_orsak']), ('avbruten', 'avbruten'))
        upd = next(x[2] for x in log if x[0] == 'update')
        self.assertNotIn('skyddsreglerna', json.dumps(upd, ensure_ascii=False))

    def test_omkorning_nekas(self):
        self.assertEqual(pp.main(self.env(GITHUB_RUN_ATTEMPT='2'), make_client=lambda: None), 64)

    def test_stoppad_fore_start(self):
        c, log = self.client(None)
        self.assertEqual(pp.main(self.env(), make_client=lambda: c), 0)
        self.assertEqual([x[1] for x in log], ['zeus_moln_bygge_start'])

    def test_ogiltig_order_avslutar_uppdrag_och_korning(self):
        c, log = self.client(order(repo='Carneteg/polymorphic'))
        self.assertEqual(pp.main(self.env(GITHUB_SHA='abcdef1234567890'), make_client=lambda: c), 1)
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
        self.assertEqual(f['p_utfall']['version'], 'abcdef123456 zeus_projektbygge_v1')

    def test_github_som_inte_svarar_fore_start_ger_ett_tillfalligt_fel(self):
        """Databasen kör om uppdraget själv när felet är tillfälligt (exekverare.tillfalliga_fel, läst i drift 2026-12-23)."""
        tillfalligt = re.compile(r'timeout|timed out|connection|temporar|tillfällig|slutade svara', re.I)
        for fel, text, omkorning in (
                (pp.github_app.GitHubSvaradeInte('installation'), 'GitHub svarade inte före start (tillfälligt fel)', True),
                (pp.github_app.AppTokenError('installation'), 'installation', False)):
            c, log = self.client(order())
            with self.subTest(text), mock.patch.object(pp.github_app, 'installation_token', side_effect=fel) as nyckel, \
                    contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(pp.main(self.env(), make_client=lambda: c), 1)
                nyckel.assert_called_once()
                upd = [x[2] for x in log if x[0] == 'update']
                self.assertEqual([(u['status'], u['error']) for u in upd], [('failed', 'Bygget stoppades: ' + text)])
                self.assertEqual(bool(tillfalligt.search(upd[0]['error'])), omkorning)
                self.assertNotIn('zeus_byggorder_kontext', [x[1] for x in log])

    def test_publika_loggen_visar_utfall_men_inte_texten(self):
        """Jobbloggen är publik (Tobias 2026-12-23). Databasen får texten som förut."""
        hemligt = 'granskarens omdöme HEMLIGPLAN 4711 kr'
        fall = [({'return_value': {'ok': ok, 'pr': 7, 'motivering': hemligt, 'text': f'PR #7: {hemligt}'}}, 0, ord_)
                for ok, ord_ in ((True, 'godkand, PR 7'), (False, 'underkand, PR 7'))]
        fall += [({'side_effect': pp.Ersatt(hemligt)}, 0, 'utredningsorder'),
                 ({'side_effect': pp.Vantar(hemligt)}, 0, 'ledig leverantör'),
                 ({'side_effect': pp.pb.ByggFel(hemligt)}, 1, 'Bygget stoppades: ByggFel'),
                 ({'side_effect': ValueError(hemligt)}, 1, 'Oväntat fel: ValueError')]
        for kor, kod, synligt in fall:
            c, log = self.client(order())
            ut = io.StringIO()
            with self.subTest(synligt), mock.patch.object(pp, 'run_order', **kor), \
                    mock.patch.object(pp, '_projekt_forbered', return_value={}), \
                    contextlib.redirect_stdout(ut), contextlib.redirect_stderr(ut):
                self.assertEqual(pp.main(self.env(), make_client=lambda: c), kod)
                self.assertIn(synligt, ut.getvalue())
                self.assertNotIn('HEMLIGPLAN', ut.getvalue())
                if 'return_value' in kor or synligt.endswith('ByggFel'):
                    self.assertIn('HEMLIGPLAN', json.dumps([x[2] for x in log if x[0] == 'update'], ensure_ascii=False))

    def test_ofangat_fel_visar_kodrader_och_typ(self):
        def start():
            raise RuntimeError(meddelande)
        meddelande = 'Failing row contains (4711)'
        ut = io.StringIO()
        with contextlib.redirect_stderr(ut):
            self.assertEqual(pp.kor_publikt(start), 1)
            self.assertEqual(pp.kor_publikt(lambda: 130), 130)
        self.assertIn('in start', ut.getvalue())
        self.assertEqual(ut.getvalue().splitlines()[-1], 'RuntimeError')

    def test_utan_organisation_stoppas_bygget(self):
        c, log = self.client(order(), org='')
        self.assertEqual(pp.main(self.env(), make_client=lambda: c), 1)
        self.assertIn('organisation', [x for x in log if x[0] == 'update'][0][2]['error'])


HEMLIG = 'sk-proj-' + 'abcdefghijklmnopqrstuvwxyz123456'


class Styrskydd(Flodet):
    """203: skyddsregler (F36), tak per körning (F37), körhistorik (F38), kriterier (F39), BRIEF (F66), bevis (F69)."""

    def test_lasta_reglerna_traffar_samma_som_i_databasen(self):
        from cloud import skydd as sk
        regler = lasta_regler()
        self.assertEqual(sorted(r['namn'] for r in regler),
                         ['externa_meddelanden', 'hemlighet_i_svar', 'pengar', 'publicering', 'radering'])
        traffar = {'pengar': 'curl https://api.stripe.com/v1/charges -d amount=100',
                   'externa_meddelanden': 'curl -X POST https://hooks.slack.com/services/T0/B0/x',
                   'publicering': 'npx vercel deploy --prod', 'radering': 'DROP TABLE users;',
                   'hemlighet_i_svar': f'const key = "{HEMLIG}"'}
        logg = []
        s = sk.Skydd(regler, logg.extend)
        for r in s.regler:
            self.assertTrue(r.monster.search(traffar[r.namn]), r.namn)
            self.assertIsNotNone(s.kontrollera(r.plats[0], traffar[r.namn], 'prov'), r.namn)
        self.assertTrue(s.regler[[r.namn for r in s.regler].index('radering')].monster.search('rm -rf / '))
        for vardag in ('npm test', 'rm -rf node_modules', 'rm -rf dist/', 'class="desk-layout-container-wrapper-x"',
                       'box-shadow: 0 0 2px', 'git status', 'delete from cart where id = $1;', 'import Stripe from "stripe"'):
            for plats in ('input', 'verktyg', 'output'):
                self.assertIsNone(s.kontrollera(plats, vardag, 'prov'), vardag)
        # Hemligheten loggas aldrig, bara var den fanns.
        self.assertTrue(logg)
        self.assertFalse([b for b in logg if HEMLIG in b['utdrag']])
        # En blockerande regel som inte går att tolka stoppar allt; en varnande hoppas över.
        with self.assertRaises(ValueError):
            sk.Skydd([{'id': 1, 'namn': 'x', 'plats': ['output'], 'monster': '(abc', 'utfall': 'blockera'}], logg.extend)
        self.assertEqual(sk.Skydd([{'id': 1, 'namn': 'x', 'plats': ['output'], 'monster': '(abc', 'utfall': 'varna'}],
                                  logg.extend).trasiga, ['x'])

    def test_hemlighet_i_ordern_stoppar_fore_bygget(self):
        db = FakeDb()
        byggare = FakeVaxel([[tool('klar', 1, sammanfattning='x')]])
        with self.assertRaises(pb.ByggFel) as cm:
            pp.run_order(order(mal=f'Använd nyckeln {HEMLIG} mot API:t.'), db=db, tokens=self.token,
                         vaxel_factory=lambda k, p: byggare, workroot=self.work / 'r', run_id=1, request=FakeGitHub(),
                         run=self.run_git, sleep=lambda s: None)
        self.assertEqual(str(cm.exception), 'Skyddsregeln hemlighet_i_svar blockerade ordern innan något byggdes.')
        self.assertEqual(byggare.anrop, [])
        brott = [a for n, a in db.rpcs if n == 'zeus_skyddsbrott_logga'][0]['p_brott']
        self.assertEqual((brott[0]['plats'], brott[0]['kalla']), ('input', 'ordern'))
        self.assertNotIn(HEMLIG, json.dumps(db.rpcs))

    def test_kontext_som_saknas_bygger_inget(self):
        db = FakeDb(kontext={'kriterier': []})
        with self.assertRaises(pb.ByggFel) as cm:
            pp.run_order(order(), db=db, tokens=self.token, vaxel_factory=lambda k, p: FakeVaxel([]),
                         workroot=self.work / 'r', run_id=1, request=FakeGitHub(), run=self.run_git, sleep=lambda s: None)
        self.assertTrue(str(cm.exception).startswith('skyddsreglerna kunde inte läsas'))

    def test_blockerat_kommando_nekas_och_upprepat_stoppar(self):
        db = FakeDb()
        kord = []
        deploy = [tool('run', i, kommando='npx vercel deploy --prod') for i in range(3)]
        byggare = FakeVaxel([[tool('run', 9, kommando='npm test')], [deploy[0]], [deploy[1]], [deploy[2]]])
        with self.assertRaises(pb.ByggFel) as cm:
            pp.run_order(order(), db=db, tokens=self.token, vaxel_factory=lambda k, p: byggare,
                         workroot=self.work / 'r', run_id=1, request=FakeGitHub(), run=self.run_git, sleep=lambda s: None,
                         sandbox=lambda root, cmd, **k: kord.append(cmd) or (0, 'ok'))
        self.assertEqual(str(cm.exception), 'Skyddsregeln publicering blockerade byggarens kommandon 3 gånger')
        self.assertEqual(kord, [['sh', '-c', 'npm test']])  # deploy kördes aldrig
        self.assertIn('nekad: skyddsregeln publicering', json.dumps(byggare.anrop[2]['messages'][-1], ensure_ascii=False))
        brott = [a['p_brott'][0] for n, a in db.rpcs if n == 'zeus_skyddsbrott_logga']
        self.assertEqual([(b['plats'], b['stopp']) for b in brott], [('verktyg', False), ('verktyg', False), ('verktyg', True)])
        self.assertEqual(len(self.tokens), 1)

    def test_blockerad_leverans_pushas_inte(self):
        db = FakeDb()
        with self.assertRaises(pb.ByggFel) as cm:
            self.kor([[tool('write_file', 1, sokvag='index.html', innehall='<script>db.exec("DROP TABLE users;")</script>')],
                      [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], FakeGitHub(), db=db)
        self.assertEqual(str(cm.exception), 'Skyddsregeln radering blockerade leveransen; inget pushades.')
        self.assertEqual(len(self.tokens), 1)  # ingen publiceringsnyckel
        self.assertNotIn('zeus_byggorder_inlamnad', db.namn())
        self.assertEqual([a['p_brott'][0]['plats'] for n, a in db.rpcs if n == 'zeus_skyddsbrott_logga'], ['output'])

    def test_ordern_i_order_md_blockerar_inte_leveransen(self):
        # Ordern får nämna en betaltjänst (pengar gäller kommandon och leveransen, inte Zeus egen ORDER.md).
        res, db, _ = self.kor([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Betala</h1>')],
                               [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]], FakeGitHub(),
                              mal='Förbered betalning; anropen till api.stripe.com görs senare efter ägarens ja.')
        self.assertTrue(res['ok'])
        self.assertNotIn('zeus_skyddsbrott_logga', [n for n, _ in db.rpcs])

    def test_tak_per_korning(self):
        ws = pb.Arbetskatalog(self.work, ['index.html'])
        lasa = [[tool('list_files', i)] for i in range(50)]
        u = pb.bygg(order(), FakeVaxel(list(lasa), kostnad=0.5), ws, tak={'sek': 1.2, 'min': 15, 'steg': 40},
                    sandbox=lambda root, cmd, **k: (0, 'ok'))
        self.assertEqual(u['orsak'], 'Stoppad vid kostnadstak: försöket nådde 1.5 kr (tak 1.2 kr)')
        self.assertEqual(u['verktyg'], {'list_files': 3})
        u = pb.bygg(order(), FakeVaxel(list(lasa), kostnad=0.01), ws, tak={'sek': 5, 'min': 15, 'steg': 4})
        self.assertEqual((u['orsak'], u['varv']), ('Stoppad vid stegtak (4 steg)', 4))
        klocka = iter([0, 10, 10 * 60 + 1, 10 * 60 + 2])
        u = pb.bygg(order(), FakeVaxel(list(lasa), kostnad=0.01), ws, tak={'sek': 5, 'min': 10, 'steg': 40},
                    now=lambda: next(klocka))
        self.assertEqual(u['orsak'], 'Stoppad vid tidstak (10 min)')
        # 207: ägarens godkända tid gäller även över de gamla 15 minuterna.
        klocka = iter([0, 10, 20 * 60, 30 * 60 + 1, 30 * 60 + 2])
        u = pb.bygg(order(), FakeVaxel(list(lasa), kostnad=0.01), ws, tak={'sek': 5, 'min': 30, 'steg': 40},
                    now=lambda: next(klocka))
        self.assertEqual(u['orsak'], 'Stoppad vid tidstak (30 min)')
        # Taket kan aldrig höja orderns budget eller tidsgräns.
        u = pb.bygg(order(budget_sek=1), FakeVaxel(list(lasa), kostnad=0.5), ws, tak={'sek': 99, 'min': 999, 'steg': 999})
        self.assertTrue(u['orsak'].startswith('Stoppad vid kostnadstak'), u['orsak'])

    def test_standardtaket_foljer_det_som_ar_kvar(self):
        # 204: utan förbedömning är kostnadstaket orderns budget, men aldrig mer än det som är kvar.
        self.assertEqual(pp.standardtak_sek({'budget_sek': 200}, {'kvar_sek': 125.3857}), 125.39)
        self.assertEqual(pp.standardtak_sek({'budget_sek': 200}, {'kvar_sek': 500}), 200)
        self.assertEqual(pp.standardtak_sek({'budget_sek': 200}, {'kvar_sek': -3}), 0)
        self.assertEqual(pp.standardtak_sek({'budget_sek': 200}, {}), 200)
        self.assertEqual(pp.standardtak_sek({'budget_sek': 200}, {'kvar_sek': 'x'}), 200)
        # 252: databasen utan småtak (kvar = zeus_obegransad_sek()) ger inget kostnadstak.
        self.assertEqual(pp.standardtak_sek({'budget_sek': 200}, {'kvar_sek': 99999999}), pb.OBEGRANSAD_SEK)
        o = order(budget_sek=200)
        db = FakeDb(kontext={'skyddsregler': lasta_regler(), 'kriterier': [], 'brief': None, 'webbadress': None,
                             'kvar_sek': 42.5})
        with self.assertRaises(pb.ByggFel):
            pp.run_order(o, db=db, tokens=self.token, vaxel_factory=lambda k, p: FakeVaxel([]),
                         workroot=self.work / 'r', run_id=1, request=FakeGitHub(), run=self.run_git,
                         sleep=lambda s: None, forbedom=lambda o, ws: None)
        self.assertEqual(o['_forsok']['tak']['sek'], 42.5)
        # Ett tak på 0 kr betyder stopp, inte "inget tak".
        ws = pb.Arbetskatalog(self.work, ['index.html'])
        u = pb.bygg(order(), FakeVaxel([[tool('list_files', 1)]]), ws, tak={'sek': 0, 'min': 15, 'steg': 40})
        self.assertEqual((u['orsak'], u['varv']), ('Stoppad vid kostnadstak: försöket nådde 0.0 kr (tak 0.0 kr)', 0))

    def test_kriterier_brief_bevis_och_korhistorik(self):
        db = FakeDb(kontext={'skyddsregler': lasta_regler(),
                             'kriterier': [{'nr': 1, 'text': 'Ordern är uppfylld.'}, {'nr': 7, 'text': 'Fungerar på 375 px.'}],
                             'brief': {'initiativ': 'Första kund', 'produkt': 'En snabb intern app.', 'teknik': 'Statisk sida.',
                                       'milstolpe': 'Landningssida: en sida'},
                             'webbadress': 'https://polymorphic.se'})
        gh = FakeGitHub()
        gh.andra_runs = [{'name': 'Vercel', 'status': 'completed', 'conclusion': 'success', 'app': {'slug': 'vercel'},
                          'details_url': 'https://polymorphic-git-zeus.vercel.app/'}]
        bilder = []

        def tagare(url, enhet, tema):
            bilder.append((url, enhet, tema))
            return b'\x89PNG\r\n\x1a\n' + b'x'

        granskning = [[{'type': 'tool_use', 'id': 'g', 'name': 'utlatande', 'input': {
            'godkand': True, 'motivering': 'Ordern är uppfylld och CI är grön.',
            'kriterier': [{'nr': 1, 'uppfyllt': True, 'motivering': 'ja'}, {'nr': 7, 'uppfyllt': False, 'motivering': 'rullar'}]}}]]
        o = order()
        byggare = FakeVaxel([[tool('write_file', 1, sokvag='index.html', innehall='<h1>Hej</h1>')],
                             [journal_anrop(2), tool('klar', 12, sammanfattning='Sidan finns.')]])
        granskare = FakeVaxel(granskning)
        fabrik = {'koda-liten': byggare, 'granska': granskare}
        res = pp.run_order(o, db=db, tokens=self.token, vaxel_factory=lambda k, pv: fabrik[k], workroot=self.work / 'r',
                           run_id=5, request=gh, sandbox=lambda root, cmd, **k: (0, 'ok'), run=self.run_git,
                           sleep=lambda s: None, bevis=lambda *a: __import__('cloud.bevis', fromlist=['x']).skarmdumpar(
                               *a, tagare=tagare))
        # F39: granskaren godkände men kriterium 7 är inte uppfyllt: underkänt, med utslaget i körhistoriken.
        self.assertFalse(res['ok'])
        self.assertIn('kriterium 7', res['motivering'])
        self.assertEqual([u['uppfyllt'] for u in o['_forsok']['kriterier']], [True, False])
        self.assertIn('7. Fungerar på 375 px.', granskare.anrop[0]['messages'][0]['content'])
        # F66: BRIEF först hos byggaren.
        self.assertTrue(meddelande_text(byggare.anrop[0]['messages'][0]).startswith('## BRIEF: Första kund'))
        # F69: 8 bilder (före på produktionen, efter på förhandsvisningen), i orderns mapp, och texten till granskaren.
        self.assertEqual(len(bilder), 8)
        self.assertEqual(sorted({u for u, _, _ in bilder}), ['https://polymorphic-git-zeus.vercel.app/', 'https://polymorphic.se'])
        rader = [a for n, a in db.rpcs if n == 'zeus_bevis_logga'][0]['p_bevis']
        self.assertEqual([r['slag'] for r in rader], ['skarmdump'] * 8)
        for r in rader:
            self.assertRegex(r['sokvag'], pp.BEVIS_SOKVAG)
            self.assertTrue(r['sokvag'].startswith(f"{o['project_id']}/{o['order_id']}/"))
        self.assertEqual(len(db.bilder), 8)
        self.assertIn('Skärmdumpar: 8 av 8', granskare.anrop[0]['messages'][0]['content'])
        # F38: körhistoriken till försöksloggen.
        u = fbm.forsok_utfall(o, resultat='underkand', fel='x', sammanfattning='y', sekunder=60, version='abc zeus_projektbygge_v1')
        self.assertEqual((u['steg'], u['verktyg'], u['granskare'], u['tak']['steg'], u['version']),
                         (2, {'write_file': 2, 'klar': 1}, 'gemini_vertex_eu/gemini-3-pro', 40, 'abc zeus_projektbygge_v1'))
        self.assertEqual(len(u['kriterier']), 2)

    def test_bevis_utan_adress_och_otillaten_adress(self):
        from cloud import bevis as bv
        o = order()
        rader, text = bv.skarmdumpar(o, None, None, lambda *a: None, tagare=lambda *a: self.fail('ingen bild'))
        self.assertEqual([r['slag'] for r in rader], ['ingen_webbyta'])
        rader, _ = bv.skarmdumpar(o, 'https://polymorphic.se', 'https://evil.example.com/', lambda *a: None,
                                  tagare=lambda *a: None)
        self.assertEqual(sorted({(r['slag'], r['fas']) for r in rader}), [('saknas', 'efter'), ('saknas', 'fore')])
        self.assertEqual([r['orsak'] for r in rader if r['fas'] == 'efter'], ['Adressen är inte tillåten för skärmdumpar.'])
        self.assertFalse(bv.tillaten('https://evil.example.com/', 'https://polymorphic.se'))
        self.assertTrue(bv.tillaten('https://polymorphic.se/om', 'https://polymorphic.se'))
        self.assertFalse(bv.tillaten('http://x.vercel.app/', None))
        self.assertFalse(bv.tillaten('https://user:pw@x.vercel.app/', None))
        with self.assertRaises(pb.ByggFel):
            pp.Databas(None, 'w').ladda_upp_bevis('../x.png', b'x')

    def test_skarmdump_kor_chrome_utan_nycklar(self):
        from cloud import bevis as bv
        anrop = []

        def run(args, **kw):
            anrop.append((args, kw))
            ut = [a for a in args if a.startswith('--screenshot=')][0].split('=', 1)[1]
            Path(ut).write_bytes(b'\x89PNG\r\n\x1a\nbild')
        data = bv.ta('https://polymorphic.se', 'mobil', 'mork', run=run, binar='/usr/bin/chrome')
        self.assertTrue(data.startswith(b'\x89PNG'))
        args, kw = anrop[0]
        self.assertIn('--window-size=375,812', args)
        self.assertIn('--force-dark-mode', args)
        self.assertEqual(args[-1], 'https://polymorphic.se')
        self.assertEqual(set(kw['env']), {'PATH', 'HOME'})
        self.assertIsNone(bv.ta('https://polymorphic.se', 'desktop', 'ljus', run=lambda a, **k: None, binar='/usr/bin/chrome'))


class Workflowet(unittest.TestCase):
    def test_grindar_i_flodet(self):
        src = (ROOT / '.github' / 'workflows' / 'zeus-project-build.yml').read_text()
        self.assertIn("github.ref == 'refs/heads/main' && github.run_attempt == 1", src)
        self.assertIn('group: zeus-build-${{ inputs.korning_id }}', src)  # en exekverare åt gången, som molnkörningen
        # 343 L1 / 207: timeout från indata, aldrig över Zeus-taket 215 (tid_tak 200 + 15).
        self.assertIn('timeout_min:', src)
        self.assertIn('inputs.timeout_min', src)
        self.assertNotRegex(src, r'(?m)^\s*timeout-minutes:\s*240\s*$')
        self.assertIn('215', src)
        self.assertIn('persist-credentials: false', src)
        for line in src.splitlines():
            if 'uses:' in line:
                self.assertRegex(line, r'@[0-9a-f]{40}$')
        # Nycklarna finns bara i byggsteget.
        steg = src.split('      - name: ')
        med = [s.split('\n')[0] for s in steg if 'secrets.' in s]
        self.assertEqual(med, ['Build exactly the requested order'])


class FelkoKrav(unittest.TestCase):
    """419: byggaren stoppade för att filer saknades; kravet sparas med revisionen som utcheckningen läste."""
    setUp, tearDown, run_git, token = Flodet.setUp, Flodet.tearDown, Flodet.run_git, Flodet.token

    def bas(self):
        return subprocess.run(['git', '-C', str(self.bare), 'rev-parse', 'main'], check=True, capture_output=True,
                              text=True).stdout.strip()

    def bygg(self, db, svar=None):
        byggare = FakeVaxel(svar or [[tool('blockerad', 1, orsak='HaV-id:n och inspelade svar saknas i repot.',
                                           saknade_filer=['tests/fixtures/svar.json', 'data/hav-id.json'])]])
        with self.assertRaises(pb.ByggFel) as cm:
            pp.run_order(order(), db=db, tokens=self.token, vaxel_factory=lambda k, p: byggare,
                         workroot=self.work / 'r', run_id=1, request=FakeGitHub(), run=self.run_git,
                         sleep=lambda s: None)
        return str(cm.exception)

    def krav(self, db):
        return [a for n, a in db.rpcs if n == 'zeus_felko_krav_spara_419']

    def test_kravet_sparas_med_den_lasta_revisionen(self):
        db = FakeDb()
        fel = self.bygg(db)
        self.assertTrue(fel.startswith('byggaren stoppade: ordern går inte att bygga: HaV-id:n'))
        self.assertIn('zeus_felko_krav_spara_419', pp.RPC)
        self.assertEqual(self.krav(db), [{'p_korning': order()['korning_id'], 'p_las_sha': self.bas(),
                                          'p_saknade': ['data/hav-id.json', 'tests/fixtures/svar.json']}])

    def test_bara_filer_som_saknas_i_den_lasta_revisionen(self):
        utfall = {'klar': False, 'sammanfattning': None, 'orsak': 'byggaren stoppade: ordern går inte att bygga: x',
                  'varv': 1, 'kostnad_sek': 0, 'modeller': [], 'verktyg': {}, 'mjuk_varning': None}
        for saknade, vant in ((['README.md', 'data/x.json'], [['data/x.json']]), (['README.md', 'package.json'], [])):
            with self.subTest(saknade=saknade), mock.patch.object(pb, 'bygg', return_value={**utfall, 'saknade_filer': saknade}):
                db = FakeDb()
                shutil.rmtree(self.work / 'r', ignore_errors=True)
                self.bygg(db)
                self.assertEqual([a['p_saknade'] for a in self.krav(db)], vant)

    def test_pathspec_magi_andrar_inte_utfallet(self):
        # Granskningen på PR #1387: :(bogus)x och :!README.md gav rc 128 i git ls-tree och ByggFel utan "ordern går inte
        # att bygga", alltså felsignaturen ovrigt i stället för blockerad. Nu nekas de, och ls-tree läser sökvägen literalt.
        utfall = {'klar': False, 'sammanfattning': None, 'orsak': 'byggaren stoppade: ordern går inte att bygga: x',
                  'varv': 1, 'kostnad_sek': 0, 'modeller': [], 'verktyg': {}, 'mjuk_varning': None}
        for saknade, vant in (([':(bogus)x', ':!README.md'], []), ([':(bogus)x', 'data/x.json', 'a*b?.json'],
                                                                    [['a*b?.json', 'data/x.json']])):
            with self.subTest(saknade=saknade), mock.patch.object(pb, 'bygg', return_value={**utfall, 'saknade_filer': saknade}):
                db = FakeDb()
                shutil.rmtree(self.work / 'r', ignore_errors=True)
                self.assertEqual(self.bygg(db), 'byggaren stoppade: ordern går inte att bygga: x')
                self.assertEqual([sorted(a['p_saknade']) for a in self.krav(db)], vant)

    def test_fel_i_filtreringen_andrar_inte_utfallet(self):
        def i_basen(p):
            raise pb.ByggFel('git ls-tree misslyckades')
        db = FakeDb()
        self.assertIsNone(pp.spara_felko_krav(db, order(), 'a' * 40, ['data/x.json'], i_basen))
        self.assertEqual(self.krav(db), [])

    def test_utan_saknade_filer_inget_krav(self):
        db = FakeDb()
        self.bygg(db, [[tool('blockerad', 1, orsak='Ordern motsäger sig själv om sidans titel.')]])
        self.assertEqual(self.krav(db), [])

    def test_fel_vid_kravet_andrar_inte_utfallet(self):
        class Db(FakeDb):
            def rpc(self, name, args):
                if name == 'zeus_felko_krav_spara_419':
                    raise RuntimeError('PGRST202')
                return super().rpc(name, args)
        self.assertTrue(self.bygg(Db()).startswith('byggaren stoppade: ordern går inte att bygga: HaV-id:n'))


if __name__ == '__main__':
    unittest.main()


# ---------------------------------------------------------------- 400: innehållsprovet för alla projekttyper

class Sidfakta400(unittest.TestCase):
    """400: molnet räknar det som syns i den färdiga DOM:en; databasen avgör ur projektets kriterier vad som krävs."""

    def test_projekttyper(self):
        fall = {
            'informationssida med data': ('<main><p>Värde: <span data-zeus-prov="matvarde">12,4</span> (källa 06:00)</p></main>',
                                          {'markorer': {'matvarde': '12,4'}, 'priser': 0}),
            'prissajt': ('<ul><li>31,5 öre</li><li>1 234 kr</li></ul>', {'priser': 2}),
            'formulär': ('<form action="/api/anmalan"><input name="epost"><button>Skicka</button></form>', {'formular': 1}),
            'butik': ('<a href="https://buy.stripe.com/test_abc">Köp guiden</a>', {'betalning': 2}),
            'saas': ('<form><input type="password" name="l"></form><a href="/in">Logga in</a>', {'inloggning': 2}),
            'innehåll': ('<article><h1>Om tjänsten</h1><p>Text utan siffror.</p></article>', {'priser': 0, 'markorer': {}}),
        }
        for namn, (dom, vant) in fall.items():
            with self.subTest(namn=namn):
                f = pp.sidfakta('<html><body>' + dom + '</body></html>')
                for k, v in vant.items():
                    self.assertEqual(f[k], v, (k, f))
                self.assertGreater(f['text_tecken'], 0)
                self.assertEqual(f['konsolfel'], 0)

    def test_trasig_sida(self):
        dom = '<html><body><p>Värde: <span data-zeus-prov="matvarde"></span></p><script>x()</script></body></html>'
        logg = ('[1203/032201.1:INFO:CONSOLE(3)] "Uncaught ReferenceError: x is not defined", source: https://zeus-a.vercel.app/ (3)\n'
                '[1203/032201.2:INFO:CONSOLE(4)] "laddar", source: https://zeus-a.vercel.app/ (4)\n')
        f = pp.sidfakta(dom, logg)
        self.assertEqual(f['markorer'], {'matvarde': ''})
        self.assertEqual(f['konsolfel'], 1)

    def test_webblasarprov_med_krav_hamtar_status_och_api(self):
        hamtade = []

        def hamta(url):
            hamtade.append(url)
            return (404, b'') if url.endswith('.app/') else (200, b'{"status": "ok"}')

        def run(args, **kw):
            return subprocess.CompletedProcess(args, 0, b'<html><body><p>404</p></body></html>', b'')
        res = pp.webblasarprov(Webblasarprovet.URL, run=run, binar='/usr/bin/chrome', hamta=hamta,
                               krav=[{'typ': 'sida'}, {'typ': 'api', 'sokvag': '/api/status'},
                                     {'typ': 'api', 'sokvag': 'https://annan.se/x'}])
        self.assertEqual(res['http_status'], 404)
        self.assertEqual(res['api'], {'/api/status': {'status': 200, 'json': True}})
        self.assertEqual(hamtade, [ADRESS + '/', ADRESS + '/api/status'])  # bara projektets egen adress
        self.assertIsNone(res['orsak'])


class Undersidor509(unittest.TestCase):
    """509: formulär, betalning och inloggning får finnas på undersidan som kravet gäller (Elpriskollen PR 34)."""
    KNAPP = b'<html><body><p>Pro</p><a href="https://buy.stripe.com/test_x">Best\xc3\xa4ll</a></body></html>'
    TOM = b'<html><body><p>Inget h\xc3\xa4r</p></body></html>'

    def prov(self, sidor, krav, status=None):
        self.oppnade = []

        def run(args, **kw):
            url = args[3]
            self.oppnade.append(url)
            stig = '/' + url[len(ADRESS):].split('?')[0].lstrip('/')
            if sidor.get(stig) is TimeoutError:
                raise subprocess.TimeoutExpired(args, 1)
            return subprocess.CompletedProcess(args, 0, sidor.get(stig, self.TOM), b'')
        return pp.webblasarprov(Webblasarprovet.URL, run=run, binar='/usr/bin/chrome', krav=krav,
                                hamta=lambda url: ((status or {}).get(url[len(ADRESS):], 200), b''))

    @staticmethod
    def betalning(*sidor):
        return [{'typ': 'sida'}, {'typ': 'betalning', 'sidor': list(sidor)}]

    def test_knapp_pa_ratt_sida_godtas(self):
        res = self.prov({'/pro': self.KNAPP}, self.betalning('/pro'))
        self.assertEqual(res['betalning'], 2)  # länken och knappen
        self.assertEqual(self.oppnade[1:], [ADRESS + '/pro?utm_source=zeus-leveranskvitto'])

    def test_saknad_knapp_stoppas(self):
        self.assertEqual(self.prov({}, self.betalning('/pro'))['betalning'], 0)
        # Knappen finns på en sida som kravet inte gäller, eller kravet har inga sidor (en databas utan 509).
        self.assertEqual(self.prov({'/annan': self.KNAPP}, self.betalning('/pro'))['betalning'], 0)
        self.assertEqual(self.prov({'/pro': self.KNAPP}, [{'typ': 'betalning'}])['betalning'], 0)
        self.assertEqual(len(self.oppnade), 1)

    def test_sida_som_inte_svarar_ger_inget(self):
        for svar in (404, 500, 'annan_vard', None):
            with self.subTest(svar=svar):
                res = self.prov({'/pro': self.KNAPP}, self.betalning('/pro'), {'/pro': svar})
                self.assertEqual((res['betalning'], len(self.oppnade)), (0, 1))
        res = self.prov({'/pro': TimeoutError}, self.betalning('/pro'))
        self.assertEqual((res['gick'], res['betalning']), (True, 0))

    def test_startsidan_racker_och_oppnar_inga_undersidor(self):
        self.assertEqual(self.prov({'/': self.KNAPP}, self.betalning('/pro'))['betalning'], 2)
        self.assertEqual(len(self.oppnade), 1)

    def test_varje_krav_raknas_bara_pa_sina_egna_sidor(self):
        res = self.prov({'/pro': self.KNAPP + b'<form></form>'}, [
            {'typ': 'betalning', 'sidor': ['/pro']}, {'typ': 'formular', 'sidor': ['/kontakt']}])
        self.assertEqual((res['betalning'], res['formular']), (2, 0))

    def test_dold_knapp_raknas_inte(self):
        for dom in (b'<body><p>Pro</p><div hidden>' + self.KNAPP + b'</div></body>', b'<body><p>Pro</p><!--' + self.KNAPP + b'--></body>'):
            self.assertEqual(self.prov({'/pro': dom}, self.betalning('/pro'))['betalning'], 0)

    def test_textdelens_egna_sidor_ska_svara(self):
        krav = [{'typ': 'sida', 'sidor': ['/villkor']}]
        self.assertEqual(self.prov({}, krav)['http_status'], 200)
        self.assertEqual(self.prov({}, krav, {'/villkor': 404})['http_status'], 404)
        res = self.prov({}, krav, {'/villkor': 'annan_vard'})
        self.assertEqual((res['http_status'], res['annan_vard']), (None, True))
        self.assertEqual(self.prov({}, krav, {'/': 500})['http_status'], 500)  # startsidans fel döljs inte

    def test_bara_vanliga_sidor_och_ett_tak(self):
        self.prov({}, self.betalning('https://annan.se/x', '//annan.se', '/api/../x', '/logout', '/avregistrera',
                                     '/checkout', '/betala', 7, '/'))
        self.assertEqual(len(self.oppnade), 1)
        self.prov({}, self.betalning(*[f'/s{i}' for i in range(15)]))
        self.assertEqual(len(self.oppnade), 1 + pp.UNDERSIDOR_MAX)


class KvittoDb400(KvittoDb):
    """400: databasen med kraven ur projektets kriterier. ok avgör om innehållsprovet räknas (som
    zeus_leveranskvitto_innehall_400); prov_ok är en lista med ett utfall per prov."""

    def __init__(self, *, krav=None, prov_ok=(True,), **kw):
        super().__init__(**kw)
        self.krav = krav or [{'typ': 'sida'}, {'typ': 'varden'}]
        self.prov_ok = list(prov_ok)
        self.arende = []

    def bedom(self):
        k = self.kv
        if k['status'] == 'klar':
            return dict(k)
        w = k['webblasarprov']
        if w is not None and 'ok' in w:
            k['webblasarprov'] = {'gick': w['gick'], 'priser': 1 if w['ok'] else 0}
            r = super().bedom()
            k['webblasarprov'] = w
            return r
        return super().bedom()

    def rpc(self, name, args):
        if name == 'zeus_projekt_provkrav_moln_400':
            self.rpcs.append((name, args))
            return {'krav': self.krav, 'generiskt': False}
        if name == 'zeus_projekt_innehallsprov_moln_400':
            self.rpcs.append((name, args))
            ok = self.prov_ok.pop(0) if len(self.prov_ok) > 1 else self.prov_ok[0]
            self.kv['webblasarprov'] = {'gick': args['p_fakta']['gick'], 'ok': ok and args['p_fakta']['gick']}
            r = self.bedom()
            r['innehall'] = {'ok': ok, 'brister': [] if ok else ['inga värden på sidan']}
            return r
        if name == 'zeus_projekt_leveranskvitto_arende_400':
            self.rpcs.append((name, args))
            self.arende.append(args['p_order'])
            r = self.bedom()
            r['arende'] = None if r['status'] == 'klar' else 'a-1'
            return r
        return super().rpc(name, args)


def fakta_prov(gick=True):
    anrop = []

    def prov(url, krav=None):
        anrop.append((url, krav))
        return {'gick': gick, 'priser': 0, 'exempel': [], 'markorer': {'matvarde': '7'}, 'text_tecken': 40,
                'konsolfel': 0, 'formular': 0, 'betalning': 0, 'inloggning': 0, 'http_status': 200, 'api': {},
                'orsak': None if gick else 'webbläsaren blev inte klar'}
    prov.anrop = anrop
    return prov


class Publiceringen400(Publiceringen):
    """400: kraven frågas, fakta lämnas, ett andra prov görs före ett ofullständigt kvitto och ärendet öppnas
    eller stängs. En databas utan 400 ger 376:s väg (Publiceringen ovan)."""

    def test_informationssida_utan_priser_blir_klar(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        db = KvittoDb400(besok_efter=1)
        res, db = self.kor_pub(gh, prov=fakta_prov(), db=db)
        self.assertIs(res['publicering']['klar'], True)
        self.assertEqual(self.anrop(db, 'zeus_projekt_webblasarprov_moln'), [])
        fakta = self.anrop(db, 'zeus_projekt_innehallsprov_moln_400')[0]['p_fakta']
        self.assertEqual(fakta['markorer'], {'matvarde': '7'})
        self.assertEqual(self.prov.anrop[0][1], db.krav)
        self.assertEqual(db.arende, [self.order['order_id']])  # stänger ett eventuellt ärende

    def test_ofullstandigt_kvitto_far_nytt_prov_och_arende(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        db = KvittoDb400(prov_ok=(False, False))
        res, db = self.kor_pub(gh, prov=fakta_prov(), db=db)
        self.assertIs(res['publicering']['klar'], False)
        self.assertEqual(len(self.anrop(db, 'zeus_projekt_innehallsprov_moln_400')), 2)  # ett nytt prov
        self.assertEqual(db.arende, [self.order['order_id']])
        self.assertIn('inga värden på sidan', res['publicering']['text'])
        self.assertTrue(res['ok'])  # kedjan stoppas aldrig av kvittot

    def test_andra_provet_kan_ge_klar(self):
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        db = KvittoDb400(prov_ok=(False, True))
        res, db = self.kor_pub(gh, prov=fakta_prov(), db=db)
        self.assertIs(res['publicering']['klar'], True)

    def test_arendets_fel_stoppar_inget(self):
        class FelDb(KvittoDb400):
            def rpc(self, name, args):
                if name == 'zeus_projekt_leveranskvitto_arende_400':
                    raise RuntimeError('nätet')
                return super().rpc(name, args)
        gh = FakeGitHub()
        gh.sha_statuses[MERGE_SHA] = [vercel('success')]
        res, db = self.kor_pub(gh, prov=fakta_prov(), db=FelDb(prov_ok=(False,)))
        self.assertTrue(res['ok'])
        self.assertIs(res['publicering']['klar'], False)


class Granskningen400(unittest.TestCase):
    """400: granskningens fynd på 59cc0ee5 i molnets del (mallsidan, felgränsen, mallens formulär, WEBBPROV från 387,
    omdirigering bara till samma värd, markörnamn utan skiftläge)."""

    def test_mallsidan_felgransen_och_mallens_formular(self):
        mall = (ROOT / 'projektmall/index.html').read_text(encoding='utf-8')
        f = pp.sidfakta(mall)
        self.assertIs(f['mall'], True)
        self.assertEqual(f['formular'], 0)  # mallens låtsade formulär (example.invalid) räknas inte
        self.assertIs(pp.sidfakta('<html><body><h2>Application error: a client-side exception has occurred</h2></body></html>')['felgrans'], True)
        self.assertIs(pp.sidfakta('<html><head><title>500</title></head><body><p>Fel</p></body></html>')['felgrans'], True)
        self.assertIs(pp.sidfakta('<main><p>404: NOT_FOUND</p></main>')['felgrans'], True)
        # Vanlig text om fel är ingen felgräns.
        for vanlig in ('<main><h1>Badplatser</h1><p>Something went wrong? Kontakta oss så hjälper vi till.</p></main>',
                       '<main><h1>Elpris</h1><p>Om hämtningen ger internal server error visas gårdagens priser.</p></main>'):
            self.assertIs(pp.sidfakta(vanlig)['felgrans'], False, vanlig)
        f = pp.sidfakta('<main><form action="/api/anmalan"><input name="e"></form><p>Riktig sida.</p></main>')
        self.assertEqual((f['mall'], f['felgrans'], f['formular']), (False, False, 1))

    def test_markornamn_utan_skiftlage(self):
        f = pp.sidfakta('<p><span DATA-ZEUS-PROV="MatVarde">7</span></p>')
        self.assertEqual(f['markorer'], {'matvarde': '7'})

    def test_webbprov_fran_387(self):
        krav = [{'typ': 'webbprov', 'id': 'rubrik', 'art': 'text', 'varde': 'Om tjänsten'},
                {'typ': 'webbprov', 'id': 'temp', 'art': 'tal', 'varde': '°C'},
                {'typ': 'webbprov', 'id': 'pris', 'art': 'tal', 'varde': 'kr'}]
        f = pp.sidfakta('<h1>Om tjänsten</h1><p>Vattnet håller 17,4 °C i dag.</p>', krav=krav)
        self.assertEqual(f['webbprov'], {'rubrik': True, 'temp': True, 'pris': False})

    def test_webbprov_dolda_varden_raknas_inte(self):
        # Codex prov på #1294: vattenpilotens värden bara i en inaktiv flik godkändes. Synligt godkänns, dolt inte.
        krav = [{'typ': 'webbprov', 'id': 'niva', 'art': 'tal', 'varde': 'cm'},
                {'typ': 'webbprov', 'id': 'temp', 'art': 'tal', 'varde': '°C'}]
        synlig = '<main><p>Nivå 7,1 cm</p><p>Vatten 5,3 °C</p></main>'
        self.assertEqual(pp.sidfakta(synlig, krav=krav)['webbprov'], {'niva': True, 'temp': True})
        self.assertEqual(pp.sidfakta('<main><p>Väntar på uppgifter</p></main>', krav=krav)['webbprov'],
                         {'niva': False, 'temp': False})
        dolda = [
            '<main><p>Väntar på uppgifter</p><section role="tabpanel" hidden=""><div><p>Nivå 7,1 cm</p>'
            '<p>Vatten 5,3 °C</p></div></section></main>',
            '<main><div style="color:red; display: none"><p>7,1 cm 5,3 °C</p></div></main>',
            '<main><div style="visibility:hidden">7,1 cm 5,3 °C</div></main>',
            '<main><template><p>7,1 cm 5,3 °C</p></template></main>',
            '<main><noscript>7,1 cm 5,3 °C</noscript></main>',
            '<main><details><summary>Mer</summary><p>7,1 cm 5,3 °C</p></details></main>',
            '<main><details><summary>Mätning</summary>Nivå 7,1 cm, vatten 5,3 &deg;C</details></main>',
            '<main><details><summary>Mätning</summary>7,1 cm<b>x</b>5,3 &#176;C</details></main>',
            '<main><div hidden><p>7,1 cm<br>5,3 °C</div></main>',
            '<main><div hidden><p>7,1 cm 5,3 °C',
        ]
        for dom in dolda:
            f = pp.sidfakta(dom, krav=krav)
            self.assertEqual(f['webbprov'], {'niva': False, 'temp': False}, dom)
        # Det som står utanför det dolda räknas fortfarande, och en öppen <details> visas.
        f = pp.sidfakta('<main><div hidden>5,3 °C</div><p>Nivå 7,1 cm</p></main>', krav=krav)
        self.assertEqual(f['webbprov'], {'niva': True, 'temp': False})
        f = pp.sidfakta('<details open><summary>Mätning</summary><p>7,1 cm 5,3 °C</p></details>', krav=krav)
        self.assertEqual(f['webbprov'], {'niva': True, 'temp': True})
        f = pp.sidfakta('<details><summary>Nivå 7,1 cm</summary>dolt</details><p>5,3 °C</p>', krav=krav)
        self.assertEqual(f['webbprov'], {'niva': True, 'temp': True})
        # Främmande sluttaggar ger inte kvadratisk tid.
        import time
        t0 = time.monotonic()
        pp.synlig_dom('<b>' * 20000 + '</i>' * 20000 + '<p>7,1 cm</p>')
        self.assertLess(time.monotonic() - t0, 3)
        # Markörer och priser i dolda delar räknas inte heller.
        f = pp.sidfakta('<div hidden><span data-zeus-prov="niva">7,1</span></div><p>Text</p>')
        self.assertEqual(f['markorer'], {})

    def test_omdirigering_till_annan_vard(self):
        import http.server
        import threading

        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                if self.path == '/annan':
                    self.send_response(302)
                    self.send_header('Location', 'http://localhost:%d/mal' % self.server.server_port)
                elif self.path == '/samma':
                    self.send_response(302)
                    self.send_header('Location', '/mal')
                else:
                    self.send_response(200)
                self.end_headers()
                if self.path == '/mal':
                    self.wfile.write(b'{"ok": true}')

            def log_message(self, *a):
                pass
        srv = http.server.HTTPServer(('127.0.0.1', 0), H)
        t = threading.Thread(target=srv.serve_forever, daemon=True)
        t.start()
        try:
            bas = 'http://127.0.0.1:%d' % srv.server_port
            self.assertEqual(pp.http_hamta(bas + '/annan', timeout=5)[0], 'annan_vard')
            self.assertEqual(pp.http_hamta(bas + '/samma', timeout=5), (200, b'{"ok": true}'))
        finally:
            srv.shutdown()

    def test_webblasarprov_med_annan_vard(self):
        def run(args, **kw):
            return subprocess.CompletedProcess(args, 0, b'<html><body><p>Sida</p></body></html>', b'')
        res = pp.webblasarprov(Webblasarprovet.URL, run=run, binar='/usr/bin/chrome',
                               hamta=lambda url: ('annan_vard', b''), krav=[{'typ': 'sida'}])
        self.assertEqual((res['annan_vard'], res['http_status']), (True, None))


class H2Avbrott(unittest.TestCase):
    def test_avbrott_markeras_sa_att_provkontrollen_inte_svaljer_det(self):
        # C2 (#1138): projektbygge.bygg släpper igenom fel med avbryter_bygget (prövas i test_projektbygge).
        self.assertTrue(pp.Avbruten.avbryter_bygget)

    def test_h2_prov_nekad_och_prov_rott_foljer_med_forsoket(self):
        o = {'_forsok': {'prov_nekad': 2, 'prov_rott': 'npm test: slutkod 1'}}
        u = fbm.forsok_utfall(o, resultat='godkand', sekunder=5)
        self.assertEqual((u['prov_nekad'], u['prov_rott']), (2, 'npm test: slutkod 1'))
        self.assertNotIn('prov_nekad', fbm.forsok_utfall({}, resultat='fel', fel='x', sekunder=5))
        src = (Path(__file__).resolve().parents[1] / 'cloud/projektpr.py').read_text(encoding='utf-8')
        self.assertIn("historik['prov_nekad'] = utfall['prov_nekad']", src)
        self.assertIn("historik['prov_rott'] = utfall['prov_rott']", src)
