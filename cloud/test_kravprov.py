"""435: låsta kravprov i molnet (cloud/kravprov.py)."""
import ast
import io
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
import unittest.mock
import urllib.error

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from cloud import kravprov as kpm  # noqa: E402
from cloud import projektbygge as pb  # noqa: E402

SQL = (ROOT / 'supabase/migrations/435_kravprov.sql').read_text(encoding='utf-8')
KP = {'krav': [{'id': 'K1', 'text': 'Sidan visar tre badplatser', 'matt': 'räkna'},
               {'id': 'K2', 'text': 'Priset visas i kronor', 'matt': 'kr'}],
      'i_ordern': ['K1'], 'bygg_leverantor': 'anthropic'}
GRON = "import test from 'node:test';\nimport assert from 'node:assert/strict';\ntest('k', () => assert.ok(true));\n"
ROD = "import test from 'node:test';\nimport assert from 'node:assert/strict';\ntest('k', () => assert.ok(false));\n"
LAS = ("import test from 'node:test';\nimport assert from 'node:assert/strict';\nimport fs from 'node:fs';\n"
       "test('k', () => assert.match(fs.readFileSync('index.html', 'utf8'), /tre badplatser/));\n")

DOKTEST = """
test('dokumentet beskriver kravet', () => {
  const d = fs.readFileSync('docs/P.md', 'utf8').toLowerCase();
  assert.ok(d.includes('ORD'));
});
"""


class Db:
    def __init__(self, pa=True, svar=None, fel=False, olast=None, olast_fel=False):
        self.pa, self.svar, self.fel, self.anrop = pa, svar, fel, []
        self.olast, self.olast_fel = olast, olast_fel

    def installning(self, nyckel):
        self.anrop.append(('installning', nyckel))
        return self.pa

    def rpc(self, name, args):
        self.anrop.append((name, args))
        if self.fel:
            raise RuntimeError('PGRST202')
        if name == 'zeus_kravprov_olasta_441':
            if self.olast_fel:
                raise RuntimeError('PGRST202')
            return self.olast
        return self.svar


class Klient:
    def __init__(self, prov, kostnad=0.0):
        self.prov, self.anrop, self.total_sek, self.kostnad = prov, [], 0.0, kostnad

    def create(self, **kw):
        self.anrop.append(kw)
        self.total_sek += self.kostnad
        return {'content': [{'type': 'tool_use', 'name': 'kravprov', 'input': {'prov': self.prov}}]}


def node_sandbox(wt, cmd, **_):
    r = subprocess.run(cmd, cwd=wt, capture_output=True, timeout=60)
    return r.returncode, (r.stdout + r.stderr).decode()


class Hamta(unittest.TestCase):
    def test_sparren_av_gor_inget_anrop(self):
        for pa in (False, None, 'true'):
            db = Db(pa=pa, svar=KP)
            self.assertIsNone(kpm.hamta(db, {'order_id': 'o'}))
            self.assertEqual([a[0] for a in db.anrop], ['installning'])

    def test_utan_installning_eller_med_fel_gors_som_forut(self):
        self.assertIsNone(kpm.hamta(object(), {'order_id': 'o'}))
        self.assertIsNone(kpm.hamta(Db(fel=True), {'order_id': 'o'}))
        self.assertIsNone(kpm.hamta(Db(svar=None), {'order_id': 'o'}))
        self.assertIsNone(kpm.hamta(Db(svar={'krav': [], 'i_ordern': []}), {'order_id': 'o'}))

    def test_svaret_rensas(self):
        svar = {'krav': [*KP['krav'], {'id': 'K9', 'text': 'x'}, {'id': 'X', 'text': 'y'}],
                'i_ordern': ['K1', 'K9'], 'bygg_leverantor': 'openai'}
        k = kpm.hamta(Db(svar=svar), {'order_id': 'o'})
        self.assertEqual([x['id'] for x in k['krav']], ['K1', 'K2'])
        self.assertEqual(k['i_ordern'], ['K1'])
        self.assertEqual(k['bygg_leverantor'], 'openai')
        self.assertEqual(k['olasta'], [])

    def test_upplasta_krav_441(self):
        # Bara giltiga krav i förslaget; före 441 i drift (fel) eller fel form: inga.
        self.assertEqual(kpm.hamta(Db(svar=KP, olast=['K2', 'K9', 'K1', 3]), {'order_id': 'o'})['olasta'], ['K1', 'K2'])
        self.assertEqual(kpm.hamta(Db(svar=KP, olast_fel=True), {'order_id': 'o'})['olasta'], [])
        self.assertEqual(kpm.hamta(Db(svar=KP, olast={'K1': 1}), {'order_id': 'o'})['olasta'], [])
        db = Db(svar=KP, olast=[])
        kpm.hamta(db, {'order_id': 'o'})
        self.assertEqual(db.anrop[-1], ('zeus_kravprov_olasta_441', {'p_order': 'o'}))


class Familjer(unittest.TestCase):
    def test_byggarens_familj_utesluts_och_google_ar_en_familj(self):
        self.assertEqual(kpm.skribentfamiljer(['anthropic', 'openai', 'deepseek'], 'anthropic'), ['openai', 'deepseek'])
        self.assertEqual(kpm.skribentfamiljer(['gemini_vertex_eu', 'google', 'openai'], 'gemini_aistudio'), ['openai'])
        self.assertEqual(kpm.skribentfamiljer(['anthropic'], 'anthropic'), [])
        self.assertEqual(kpm.skribentfamiljer(['openai'], None), [])


class Skriv(unittest.TestCase):
    def test_giltiga_prov_och_las_familjer(self):
        k = Klient([{'id': 'K1', 'innehall': GRON}, {'id': 'K2', 'innehall': GRON}, {'id': 'K3', 'innehall': GRON}])
        filer = kpm.skriv(k, KP, ['K1', 'K2'], ['openai'])
        self.assertEqual(sorted(filer), ['tests/krav/K1.krav.mjs', 'tests/krav/K2.krav.mjs'])
        self.assertEqual(k.anrop[0]['las_familjer'], ['openai'])
        self.assertIn('Sidan visar tre badplatser', k.anrop[0]['messages'][0]['content'])
        # 441: inga tautologiska prov, och provet läser bara filer (kör aldrig byggarens kod).
        self.assertIn('räkna aldrig fram dem på samma sätt som koden', k.anrop[0]['system'])
        self.assertIn('Provet får bara läsa filer', k.anrop[0]['system'])
        self.assertNotIn('API-svar', k.anrop[0]['system'])
        self.assertEqual(kpm.PROMPT_VERSION, 'zeus_kravprov_v6')

    def test_prov_som_laddar_annan_kod_underkanns(self):
        # 441 (granskningen av #1487): kör provet byggarens kod kan den skriva över assert eller förfalska
        # barnprocessens händelser; ett sådant prov godtas aldrig.
        self.assertTrue(kpm.tillatet(LAS))
        self.assertTrue(kpm.tillatet("import { readFileSync,\n  existsSync } from 'node:fs';\nimport test from 'node:test';\n"))
        for ond in ("import h from './api/handler.js';", "import './a.mjs';", "const m = await import('./a.js');",
                    "import fs from 'fs';", "require('./x')", "import { createRequire } from 'node:module';",
                    "eval('1')", "new Function('x')", "''.constructor.constructor('x')()", "export * from './a.js';",
                    "import cp from 'node:child_process';", "import vm from 'node:vm';", "globalThis.x = 1;",
                    "import x from 'node:fs' with { type: 'json' }; import y from './z.js'",
                    "test.run({ files: ['x.test.mjs'] });", "import { run } from 'node:test';",
                    "import { test as t, run as r } from 'node:test';", "delete process.env.NODE_TEST_CONTEXT;",
                    "process['bind' + 'ing']; process.binding('x');", "process.dlopen(m, './a.node');"):
            self.assertFalse(kpm.tillatet(GRON + ond + '\n'), ond)
        self.assertFalse(kpm.tillatet(None))
        with self.assertRaises(pb.ByggFel):
            kpm.skriv(Klient([{'id': 'K1', 'innehall': GRON + "import h from './api/h.js';\n"},
                              {'id': 'K2', 'innehall': GRON}]), KP, ['K1', 'K2'], ['openai'])

    def test_ett_ogiltigt_prov_far_ett_nytt_forsok_med_skalet(self):
        # Elpriskollen 2026-12-22: ett enda ogiltigt prov (K4) stoppade hela bygget och blev en fråga till ägaren.
        ond = GRON + "import h from './api/h.js';\n"

        class K(Klient):
            def create(self, **kw):
                self.prov = [{'id': 'K1', 'innehall': GRON}, {'id': 'K2', 'innehall': ond}] if not self.anrop else [
                    {'id': 'K1', 'innehall': ROD}, {'id': 'K2', 'innehall': GRON}]
                return super().create(**kw)
        k = K([], kostnad=0.5)
        filer = kpm.skriv(k, KP, ['K1', 'K2'], ['openai'])
        self.assertEqual(len(k.anrop), 2)
        andra = k.anrop[1]['messages'][0]['content']
        self.assertIn('- K2: provet importerar eller anropar något som inte är tillåtet', andra)
        self.assertNotIn('K1', andra)
        self.assertEqual(k.anrop[1]['las_familjer'], ['openai'])
        self.assertIn('assert.ok(true)', filer['tests/krav/K1.krav.mjs'])  # ett giltigt prov skrivs inte om
        self.assertEqual(k.total_sek, 1.0)

    def test_hogst_tva_forsok(self):
        k = Klient([{'id': 'K1', 'innehall': GRON}])
        with self.assertRaisesRegex(pb.ByggFel, r'giltigt prov för varje krav \(K2\)'):
            kpm.skriv(k, KP, ['K1', 'K2'], ['openai'])
        self.assertEqual(len(k.anrop), 2)

    def test_svar_i_fel_form_stoppar_utan_krasch(self):
        for svar in (None, 'text', {'content': [{'type': 'tool_use', 'name': 'kravprov', 'input': 'sträng'}]}):
            class K:
                def create(self, **_):
                    return svar
            with self.assertRaises(pb.ByggFel):
                kpm.skriv(K(), KP, ['K1', 'K2'], ['openai'])

    def test_saknat_eller_ogiltigt_prov_stoppar(self):
        for prov in ([{'id': 'K1', 'innehall': GRON}], [{'id': 'K1', 'innehall': 'x'}, {'id': 'K2', 'innehall': GRON}],
                     [{'id': 'K1', 'innehall': 'console.log(1)' * 3}, {'id': 'K2', 'innehall': GRON}]):
            with self.assertRaises(pb.ByggFel):
                kpm.skriv(Klient(prov), KP, ['K1', 'K2'], ['openai'])


class Grind(unittest.TestCase):
    def test_samma_text_som_databasen(self):
        self.assertIsNone(kpm.grind(['K1'], {'K1': False, 'K2': True}, {'K1': True, 'K2': True}))
        self.assertIsNone(kpm.grind([], {}, {}))
        t = kpm.grind(['K1', 'K3'], {'K2': True}, {'K1': True, 'K2': False})
        self.assertTrue(t.startswith('kravprov: orderns krav går inte igenom: K3; gick igenom före bygget men inte efter: K2.'))
        self.assertEqual(kpm.grind(['K1'], {'K1': True}, {'K1': False}),
                         'kravprov: orderns krav går inte igenom: K1. Kraven i tests/krav/ är låsta; ändra koden, inte proven.')
        # Självtestet i 435 bär samma förväntade texter.
        self.assertIn("'kravprov: orderns krav går inte igenom: K3; gick igenom före bygget men inte efter: K2.%'", SQL)
        self.assertIn("= 'kravprov: orderns krav går inte igenom: K1. Kraven i tests/krav/ är låsta; ändra koden, inte proven.'", SQL)

    def test_lasta_prov(self):
        kpm.lasta([('A', '100644', 'tests/krav/K1.krav.mjs'), ('M', '100644', 'index.html')], {'tests/krav/K1.krav.mjs': 'x'})
        with self.assertRaises(pb.ByggFel):
            kpm.lasta([('M', '100644', 'tests/krav/K2.krav.mjs')], {'tests/krav/K1.krav.mjs': 'x'})
        with self.assertRaises(pb.ByggFel):
            kpm.lasta([('A', '100644', 'tests/krav/ny.js')], {})


@unittest.skipUnless(shutil.which('node'), 'node saknas')
class Flode(unittest.TestCase):
    def setUp(self):
        self.wt = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.wt)
        (self.wt / 'index.html').write_text('<p>tom</p>', encoding='utf-8')

    def lagg_prov(self, kid, innehall):
        """Ett prov för det gällande förslaget som skrevs i en tidigare del."""
        p = self.wt / fil_(kid)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(kpm.markor(next(x for x in KP['krav'] if x['id'] == kid)) + innehall, encoding='utf-8')

    def test_utebliven_katalog_och_lang_utskrift(self):
        for anrop in ["fs.readdirSync('prototyp')", "try { fs.readFileSync('a.html') } finally { console.log('x'.repeat(15000)) }"]:
            k = Klient([{'id': 'K1', 'innehall': LAS.split("test('k'")[0] + "test('k', () => { " + anrop + " });"},
                        {'id': 'K2', 'innehall': GRON}])
            with self.assertRaisesRegex(pb.ByggFel, '^obyggbar: K1'):
                kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda *a: k, lambda: ['openai'], 'anthropic', ['intakt.js'])
            (self.wt / fil_('K1')).unlink()
        with self.assertRaisesRegex(pb.ByggFel, '^obyggbar: K1'):
            kpm.kontrollera_lasning('K1', '… (början kortad)\n...', ['intakt.js'])

    def test_pant_fore_bygget(self):
        las = LAS.replace("'index.html'", "['prototyp', 'index.html'].join('/')")
        k = Klient([{'id': 'K1', 'innehall': las}, {'id': 'K2', 'innehall': GRON}])

        def start(vagar):
            return kpm.Kravprov(KP, self.wt, node_sandbox).forbered(
                lambda *a: k, lambda: ['openai'], 'anthropic', vagar)

        with self.assertRaisesRegex(pb.ByggFel, '^obyggbar: K1 .*prototyp/index.html'):
            start(['intakt.js'])
        # Skrivningen, tre rättningar och två omskrivningar (filen finns inte och får inte skapas).
        skrivningar = len(k.anrop)
        self.assertEqual(skrivningar, 1 + kpm.RATTNINGAR + kpm.OMSKRIVNINGAR)
        self.assertIn("utanför delens sökvägar ('prototyp/index.html')", k.anrop[-1]['messages'][0]['content'])
        self.assertIn('intakt.js', k.anrop[0]['messages'][0]['content'])
        # Låst prov från förra omgången. En tillåten ny fil får vara röd före bygget.
        self.assertFalse(start(['prototyp/*.html']).fore['K1'])
        with self.assertRaisesRegex(pb.ByggFel, '^obyggbar: K1'):
            start(['intakt.js'])
        skrivningar += kpm.OMSKRIVNINGAR
        (self.wt / 'prototyp').mkdir()
        (self.wt / 'prototyp/index.html').write_text('tre badplatser')
        self.assertTrue(start(['intakt.js']).fore['K1'])
        self.assertEqual(len(k.anrop), skrivningar)

    def test_skribenten_far_inte_krava_ordval_eller_utforda_prov_i_delens_filer(self):
        # Pant del 11 (2026-12-26): K1 krävde tabellrader med "Godkänd" och observationer från en mätning som ägaren gör
        # efter leveransen. Byggaren hade fått hitta på dem.
        k = Klient([{'id': 'K1', 'innehall': LAS}, {'id': 'K2', 'innehall': GRON}])
        kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda klass, pv: k, lambda: ['anthropic', 'openai'],
                                                          'anthropic', ['docs/P.md', 'index.html'])
        fraga = k.anrop[0]['messages'][0]['content']
        self.assertIn('Kräv där bara det som kravtexten själv nämner', fraga)
        self.assertIn('Uppfyller filen inte kravet i dag ska provet vara rött', fraga)
        self.assertIn('aldrig behöva intyga att något redan har körts, observerats eller godkänts', fraga)

    def test_prov_mot_fel_fil_skrivs_om_i_stallet_for_att_stoppa(self):
        k = Klient([{'id': 'K1', 'innehall': LAS.replace("'index.html'", "'sida/index.html'")}])
        ratt = k.create

        def create(**kw):
            if 'som saknas utanför delens' in kw['messages'][0]['content']:
                k.prov = [{'id': 'K1', 'innehall': LAS}]
            return ratt(**kw)
        k.create = create
        kr = kpm.Kravprov(dict(KP, krav=KP['krav'][:1]), self.wt, node_sandbox).forbered(
            lambda *a: k, lambda: ['xiaomi_mimo'], 'anthropic', ['index.html'])
        self.assertEqual((kr.fore, kr.rattade, len(k.anrop)), ({'K1': False}, ['K1'], 2))

    def test_en_annan_familj_far_sista_forsoket_nar_ingen_giltig_fil_kom(self):
        class K(Klient):
            modeller = {'openai/m'}

            def create(k, **kw):
                k.prov = [{'id': 'K1', 'innehall': 'kort' if 'openai' in kw['las_familjer'] else LAS}]
                return super().create(**kw)
        for familjer, gick in ((['openai', 'deepseek'], True), (['openai'], False)):
            k = K([])
            kr = kpm.Kravprov(dict(KP, krav=KP['krav'][:1]), self.wt, node_sandbox)
            if not gick:
                shutil.rmtree(self.wt / 'tests')
                self.assertRaisesRegex(pb.ByggFel, 'gav inte ett giltigt prov', kr.forbered,
                                       lambda *a: k, lambda: familjer, 'anthropic', ['index.html'])
                continue
            kr.forbered(lambda *a: k, lambda: familjer, 'anthropic', ['index.html'])
            self.assertEqual([a['las_familjer'] for a in k.anrop], [familjer, familjer, ['deepseek']])

    def omprova(self, *domar, prov=None, sida='<p>tre badplatser</p>', fore=None):
        """K1 har ett prov som är rött även mot rätt kod. domar = domarens svar i ordning: (fel_i, skäl, prov)."""
        prov = prov or LAS.replace('/tre badplatser/', '/Tre stycken badplatser/')
        if fore:
            (self.wt / 'index.html').write_text(fore, encoding='utf-8')
        ko, anrop = list(domar), []

        class K:
            total_sek, modeller = 0.0, set()

            def create(k, **kw):
                k.total_sek += 0.5
                if kw['tools'][0]['name'] == 'kravprov':
                    return {'content': [{'type': 'tool_use', 'name': 'kravprov',
                                         'input': {'prov': [{'id': 'K1', 'innehall': prov}]}}]}
                anrop.append(kw)
                fel_i, skal, nytt = ko.pop(0)
                return {'content': [{'type': 'tool_use', 'name': 'provdom',
                                     'input': {'fel_i': fel_i, 'skal': skal, 'innehall': nytt}}]}
        kr = kpm.Kravprov(dict(KP, krav=KP['krav'][:1]), self.wt, node_sandbox).forbered(
            lambda *a: K(), lambda: ['anthropic', 'xiaomi_mimo'], 'anthropic', ['index.html'])
        (self.wt / 'index.html').write_text(sida, encoding='utf-8')
        kr.domaranrop = anrop
        return kr

    def test_fel_prov_skrivs_om_efter_bygget_utan_att_delen_stannar(self):
        kr = self.omprova(('prov', 'provet kräver ordet stycken', LAS))
        # Byggaren får alltid rätta koden en gång först, och får veta att provet kan prövas.
        self.assertIn('anropa klar igen', kr.forhand())
        self.assertEqual(kr.domaranrop, [])
        self.assertIsNone(kr.forhand())
        fraga = kr.domaranrop[0]
        self.assertEqual(fraga['las_familjer'], ['xiaomi_mimo'])
        for bit in ('Sidan visar tre badplatser', 'Tre stycken badplatser', '<<<FIL index.html', 'not ok 1'):
            self.assertIn(bit, fraga['messages'][0]['content'])
        ut = kr.kontrollera([('A', '100644', fil_('K1')), ('A', '100644', 'index.html')])
        self.assertEqual((ut['efter'], ut['omskrivna'], kr.kostnad_sek),
                         ({'K1': True}, {'K1': 'provet kräver ordet stycken'}, 1.0))
        self.assertEqual(kr.skrivna[fil_('K1')], (self.wt / fil_('K1')).read_text(encoding='utf-8'))
        self.assertEqual(kr.skrivna[fil_('K1')], kpm.markor(KP['krav'][0]) + LAS)

    def fast_prov(self, *domar, vagar=('app/*',)):
        """K1 är låst från en tidigare del: index.html uppfyller kravet, men ett test kräver ett ord i ett dokument."""
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        (self.wt / 'docs').mkdir(exist_ok=True)
        (self.wt / 'docs/P.md').write_text('Gräns: tre badplatser', encoding='utf-8')
        doc = DOKTEST.replace('ORD', 'godkänt')
        self.lagg_prov('K1', LAS + doc)
        ko, anrop = list(domar), []

        class K:
            total_sek, modeller = 0.0, set()

            def create(k, **kw):
                anrop.append(kw['messages'][0]['content'])
                fel_i, skal, nytt = ko.pop(0)
                return {'content': [{'type': 'tool_use', 'name': 'provdom',
                                     'input': {'fel_i': fel_i, 'skal': skal, 'innehall': nytt}}]}
        kr = kpm.Kravprov(dict(KP, krav=KP['krav'][:1]), self.wt, node_sandbox).forbered(
            lambda *a: K(), lambda: ['xiaomi_mimo'], 'anthropic', list(vagar))
        kr.domaranrop = anrop
        return kr

    def test_last_prov_som_delen_inte_kan_gora_gront_omprovas_fore_bygget(self):
        # Pant plan 15 del 2 (2027-01-01): 35 kr byggdes innan ett ord i ett dokument utanför delen stoppade ordern.
        kr = self.fast_prov(('prov', 'kravet säger inget om ordet', LAS + DOKTEST.replace('ORD', 'badplatser')))
        self.assertEqual((kr.fore, list(kr.omskrivna), kr.oatkomliga, len(kr.domaranrop)), ({'K1': True}, ['K1'], [], 1))
        self.assertIn('Bygget har inte börjat', kr.domaranrop[0])
        self.assertIn('eftersom delen kan skriva om dem: ["app/*"]', kr.domaranrop[0])
        self.assertIn(fil_('K1'), kr.arbetsvagar())  # det rättade provet följer med PR:en
        self.assertEqual((kr.domar, kr.dom_tid), ({}, 0.0))
        self.assertNotIn('inget skäl att stoppa ordern. Bygg klart', kr.ordertext())
        self.assertTrue(kr.kontrollera([('M', '100644', 'app/a.js')])['efter']['K1'])
        # Det rättade provet är låst: tappar bygget kravet stoppas delen som förut, utan ny omprövning.
        (self.wt / 'index.html').write_text('tomt', encoding='utf-8')
        self.assertRaisesRegex(pb.ByggFel, 'orderns krav går inte igenom: K1', kr.kontrollera, [])
        self.assertEqual(len(kr.domaranrop), 1)

    def test_det_rattade_provet_far_lasa_delens_filer_fore_bygget(self):
        # Domaren flyttar gärna provet till koden som uppfyller kravet, och den får delen ofta ändra.
        kr = self.fast_prov(('prov', 'läser fel fil', LAS + DOKTEST.replace('docs/P.md', 'index.html').replace('ORD', 'tre')),
                            vagar=['index.html'])
        self.assertEqual((kr.fore, kr.oatkomliga, len(kr.domaranrop)), ({'K1': True}, [], 1))

    def test_haller_domaren_med_provet_byggs_delen_och_byggaren_far_veta_det(self):
        for domar in ([('kod', 'kravet saknas', None)], []):  # utan svar: omprövningen går inte att göra
            kr = self.fast_prov(*domar)
            self.assertEqual((kr.fore, kr.oatkomliga, kr.omskrivna, kr.domar), ({'K1': False}, ['K1'], {}, {}))
            self.assertIn('K1. Det är inget skäl att stoppa ordern. Bygg klart', kr.ordertext())
            self.assertIn('godkänt', (self.wt / fil_('K1')).read_text(encoding='utf-8'))
            with self.assertRaisesRegex(pb.ByggFel, 'orderns krav går inte igenom: K1'):
                kr.kontrollera([])

    def test_uppmjukat_prov_godtas_inte_fore_bygget(self):
        tomt = LAS + DOKTEST.replace('ORD', '')
        kr = self.fast_prov(('prov', 'fel', tomt), ('prov', 'fel', LAS))
        self.assertEqual((kr.fore, kr.oatkomliga, len(kr.domaranrop)), ({'K1': False}, ['K1'], 2))

    def test_prov_av_delens_egna_filer_omprovas_inte_fore_bygget(self):
        for vagar in (['docs/*'], ['docs/P.md']):
            kr = self.fast_prov(vagar=vagar)
            self.assertEqual((kr.fore, kr.oatkomliga, kr.domaranrop), ({'K1': False}, [], []))

    def test_omprovas_ocksa_nar_klar_aldrig_nekades(self):
        kr = self.omprova(('prov', 'provet är fel', LAS))
        self.assertIn('K1', kr.kontrollera([('A', '100644', 'index.html')])['omskrivna'])

    def test_koden_ar_fel_enligt_domaren_da_stoppas_delen(self):
        kr = self.omprova(('kod', 'sidan visar bara två', None), sida='<p>två badplatser</p>')
        kr.forhand()
        self.assertIn('sidan visar bara två', kr.forhand())
        with self.assertRaises(pb.ByggFel) as cm:
            kr.kontrollera([('A', '100644', 'index.html')])
        # 441 räknar stoppet på texten före "Kraven i tests/krav/"; skälet står efter den.
        self.assertRegex(str(cm.exception), r'^kravprov: orderns krav går inte igenom: K1\. Kraven i tests/krav/.* '
                                            r'Omprövat: K1: sidan visar bara två$')
        self.assertEqual(len(kr.domaranrop), 1)

    def test_ett_uppmjukat_prov_godtas_aldrig(self):
        delar = LAS.replace('/tre badplatser/', '/Tre stycken/') + (
            "test('pris', () => assert.match(fs.readFileSync('index.html', 'utf8'), /kr/));\n")
        tomt = LAS.replace('assert.match(', 'assert.doesNotMatch(').replace('/tre badplatser/', '/fyra/')
        fall = [
            ('rött mot koden', LAS.replace('tre', 'sju'), {}),
            ('alla filer är tomma', tomt, {}),
            ('redan före bygget', LAS.replace('/tre badplatser/', '/<p>/'), {'fore': '<p>kommer snart</p>'}),
            ('borttaget, tillagt', LAS, {'prov': delar, 'sida': 'tre badplatser, 5 kr'}),
            ('inte var rött är ändrat', delar.replace('Tre stycken', 'tre badplatser').replace('/kr/', '/k/'),
             {'prov': delar, 'sida': 'tre badplatser, 5 kr'}),
            # Det gröna testet i filen får inte dölja att det röda har blivit tomt.
            ('alla filer är tomma', delar[:delar.index("test('k'")] + "test('k', () => assert.ok(true));\n"
             + delar[delar.index("test('pris'"):], {'prov': delar, 'sida': 'tre badplatser, 5 kr'}),
            ('raderna före första', LAS.replace("test('k'", "const x = 1;\ntest('k'"), {}),
            ('översta nivån', LAS, {'prov': "import {describe, it} from 'node:test';\n" + LAS.split('\n', 1)[1]
                                    .replace("test('k'", "describe('d', () => it('k'").replace('/tre badplatser/', '/Tre/')
                                    .replace('));\n', ')));\n')}),
            # Hjälpfunktionen ligger efter testet: ensamt är testet rött för att den saknas, inte för att det prövar kravet.
            ('när det körs för sig', *(LAS.split("test('k'")[0] + "test('k', () => assert.ok(sida()%s));\n"
                                       "test('p', () => assert.ok(true));\n"
                                       "function sida() { return fs.readFileSync('index.html', 'utf8'); }\n" % v
                                       for v in ('.length >= 0', ".includes('Tre stycken')"))),
            ('förbjudet', LAS + "import('./x.js');\n", {}),
        ]
        for text, nytt, kw in fall:
            kw = {'prov': kw} if isinstance(kw, str) else kw
            with self.subTest(text):
                shutil.rmtree(self.wt / 'tests', ignore_errors=True)
                (self.wt / 'index.html').unlink(missing_ok=True)
                kr = self.omprova(('prov', 'x', nytt), ('prov', 'x', nytt), **kw)
                gammalt = (self.wt / fil_('K1')).read_text(encoding='utf-8')
                with self.assertRaisesRegex(pb.ByggFel, 'dög inte: .*' + text):
                    kr.kontrollera([('A', '100644', 'index.html')])
                self.assertIn(text, kr.domaranrop[1]['messages'][0]['content'])
                self.assertEqual((self.wt / fil_('K1')).read_text(encoding='utf-8'), gammalt)

    def test_domaren_far_bara_den_tid_som_ar_kvar(self):
        kr = self.omprova(('kod', 'x', None))
        kr.dom_tid = kpm.OMPROVA_TID - 40
        with self.assertRaises(pb.ByggFel):
            kr.kontrollera([('A', '100644', 'index.html')])
        klienter = getattr(kr.skribent, 'alla', (kr.skribent,))
        self.assertTrue(all(10 <= k.svarstid_s <= 40 for k in klienter))
        # Tar kodmodellen all tid får textmodellen bara det som är kvar.
        text, kod = unittest.mock.Mock(), unittest.mock.Mock()
        kod.create.side_effect = pb.ByggFel('tyst')
        k = kpm.Kodskribent(text, kod)
        k.slut = time.monotonic() - 1
        k.create(las_familjer=[kpm.KODFAMILJ])
        self.assertEqual(text.svarstid_s, 10)

    def test_ett_krav_som_var_gront_fore_bygget_omprovas_inte(self):
        kr = self.omprova(prov=LAS, fore='<p>tre badplatser</p>', sida='tomt')
        with self.assertRaisesRegex(pb.ByggFel, 'orderns krav går inte igenom: K1'):
            kr.kontrollera([('M', '100644', 'index.html')])
        self.assertEqual(kr.domaranrop, [])

    def test_fel_i_omprovningen_stoppar_som_forut_men_ett_avbrott_gar_igenom(self):
        with self.assertRaisesRegex(pb.ByggFel, '^kravprov: orderns krav .*omprövningen gick inte att göra'):
            self.omprova().kontrollera([('A', '100644', 'index.html')])  # inget svar kvar i kön

        class Avbrott(Exception):
            avbryter_bygget = True
        shutil.rmtree(self.wt / 'tests')
        (self.wt / 'index.html').unlink()
        kr = self.omprova()
        kr.skribent.create = unittest.mock.Mock(side_effect=Avbrott)
        self.assertRaises(Avbrott, kr.kontrollera, [('A', '100644', 'index.html')])

    def test_skriver_saknade_kor_fore_och_efter(self):
        self.lagg_prov('K2', GRON)
        k = Klient([{'id': 'K1', 'innehall': LAS}])
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda klass, pv: k, lambda: ['anthropic', 'openai'],
                                                               'anthropic')
        self.assertEqual(kr.fore, {'K1': False, 'K2': True})
        self.assertEqual(k.anrop[0]['las_familjer'], ['openai'])
        self.assertEqual(sorted(kr.arbetsvagar()), ['tests/krav/K1.krav.mjs'])
        entries = [('A', '100644', p) for p in kr.arbetsvagar()] + [('M', '100644', 'index.html')]
        with self.assertRaises(pb.ByggFel) as cm:  # byggaren har inte uppfyllt K1
            kr.kontrollera(entries)
        self.assertIn('orderns krav går inte igenom: K1', str(cm.exception))
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        ut = kr.kontrollera(entries)
        self.assertEqual(ut['efter'], {'K1': True, 'K2': True})

    def test_h2_forhand_samma_dom_som_kontrollera_utan_att_kasta(self):
        k = Klient([{'id': 'K1', 'innehall': LAS}, {'id': 'K2', 'innehall': GRON}])
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda klass, pv: k, lambda: ['anthropic', 'openai'],
                                                               'anthropic')
        self.assertIn('orderns krav går inte igenom: K1', kr.forhand())
        self.assertIn('node --test tests/krav/K1.krav.mjs', kr.forhand())  # utfallet ger bara numret; så ser byggaren varför
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        self.assertIsNone(kr.forhand())
        p = self.wt / 'tests/krav/K1.krav.mjs'
        p.write_text(p.read_text(encoding='utf-8') + '\n', encoding='utf-8')
        self.assertIn('låsta prov', kr.forhand())

    def test_h2_forhand_tappat_krav_och_olast_krav(self):
        kronor = LAS.replace('/tre badplatser/', '/kr/')
        (self.wt / 'index.html').write_text('<p>10 kr</p>', encoding='utf-8')
        self.lagg_prov('K2', kronor)
        k = Klient([{'id': 'K1', 'innehall': LAS}])
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda klass, pv: k, lambda: ['anthropic', 'openai'],
                                                               'anthropic')
        self.assertEqual(kr.fore, {'K1': False, 'K2': True})
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        self.assertIn('gick igenom före bygget men inte efter: K2', kr.forhand())
        self.assertIn('med `node --test tests/krav/K2.krav.mjs`.', kr.forhand())  # K1 är grönt och nämns inte
        kr.olasta = ['K2']  # 441: ett upplåst krav räknas inte
        self.assertIsNone(kr.forhand())

    def test_ordertext_sager_vilka_krav_delen_provas_mot(self):
        # Elpriskollen del 3 (2026-12-22): byggaren läste alla prov i tests/krav/ som orderns och stoppade delen.
        (self.wt / 'index.html').write_text('<p>10 kr</p>', encoding='utf-8')
        kronor = LAS.replace('/tre badplatser/', '/kr/')
        self.lagg_prov('K2', kronor)
        k = Klient([{'id': 'K1', 'innehall': LAS}])
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda klass, pv: k, lambda: ['anthropic', 'openai'],
                                                               'anthropic')
        text = kr.ordertext()
        self.assertIn('ska vara gröna: K1', text)
        self.assertIn('Kör dem innan du anropar klar: `node --test tests/krav/K1.krav.mjs`', text)
        self.assertNotIn('Prövas inte i denna del', text)  # K2 var grönt före och får inte tappas
        self.assertIn('ska förbli gröna: K2', text)
        bara2 = kpm.Kravprov(dict(KP, i_ordern=['K2']), self.wt, node_sandbox)
        self.assertIn('anropar klar: `node --test tests/krav/K2.krav.mjs`.', bara2.ordertext())  # aldrig en annan dels krav
        kr.olasta = ['K2']  # 441: ett upplåst prov prövas inte
        self.assertIn('Prövas inte i denna del: K2', kr.ordertext())
        self.assertNotIn('förbli gröna', kr.ordertext())
        utan = kpm.Kravprov(dict(KP, i_ordern=[]), self.wt, node_sandbox)
        utan.fore = {}
        self.assertIn('ska vara gröna: inga.', utan.ordertext())
        self.assertNotIn('Kör dem innan', utan.ordertext())
        self.assertIn('Prövas inte i denna del: K1, K2', utan.ordertext())
        order = {'del_nr': 3, 'titel': 't', 'order_id': 'o', 'forsok': 0, 'budget_sek': 1, 'mal': 'm',
                 'klart_nar': ['x'], 'sokvagar': ['a'], 'kravprov_md': text}
        self.assertIn('## Låsta kravprov i tests/krav/', pb.order_md(order))
        self.assertNotIn('Låsta kravprov', pb.order_md({**order, 'kravprov_md': None}))

    def test_prov_for_andra_delars_krav_skrivs_inte_och_gamla_ror_inte_delen(self):
        # Pant del 1 (2026-12-25): inget krav prövas i delen. Proven från ett ersatt förslag ska ligga orörda, inte
        # köras och inte kunna stoppa delen, och ingen skribent anropas.
        gammal = kpm.markor({'text': 'ett ersatt förslag'}) + LAS
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / fil_('K1')).write_text(gammal, encoding='utf-8')
        (self.wt / 'index.html').write_text('tre badplatser', encoding='utf-8')
        kr = kpm.Kravprov(dict(KP, i_ordern=[]), self.wt, node_sandbox).forbered(
            lambda *a: self.fail('ingen skribent'), lambda: ['openai'], 'anthropic', ['api/a.js'])
        self.assertEqual((kr.arbetsvagar(), kr.fore), ([], {'K1': False, 'K2': False}))
        self.assertIn('Prövas inte i denna del: K1, K2', kr.ordertext())
        (self.wt / 'index.html').write_text('annan text', encoding='utf-8')
        self.assertIsNone(kr.forhand())
        self.assertEqual(kr.kontrollera([('M', '100644', 'index.html')])['skrivna'], [])
        self.assertEqual((self.wt / fil_('K1')).read_text(encoding='utf-8'), gammal)
        (self.wt / fil_('K1')).write_text(gammal + '\n', encoding='utf-8')  # byggaren får fortfarande inte röra dem
        with self.assertRaises(pb.ByggFel):
            kr.kontrollera([('M', '100644', fil_('K1'))])

    def test_kravets_egen_del_byter_gammalt_prov_och_skribenten_ser_repots_filer(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / fil_('K1')).write_text(kpm.markor({'text': 'ett ersatt förslag'}) + GRON, encoding='utf-8')
        (self.wt / 'node_modules').mkdir()
        (self.wt / 'node_modules/x.js').write_text('x', encoding='utf-8')
        k = Klient([{'id': 'K1', 'innehall': LAS}])
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda *a: k, lambda: ['openai'], 'anthropic', ['a.js'])
        self.assertEqual(kr.arbetsvagar(), [fil_('K1')])
        self.assertEqual((self.wt / fil_('K1')).read_text(encoding='utf-8'), kpm.markor(KP['krav'][0]) + LAS)
        fraga = k.anrop[0]['messages'][0]['content']
        self.assertIn('Filer som redan finns i repot (data, högst 400): ["index.html"]', fraga)
        self.assertNotIn('K2', fraga)

    def fast(self, *svar):
        """Kravet är redan byggt i en fil som delen inte får ändra. svar = provet per anrop, (klass, prov)."""
        (self.wt / 'api').mkdir()
        (self.wt / 'api/pris.js').write_text('export const PRIS = 200;\n', encoding='utf-8')
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        (self.wt / 'egen.js').write_text('hemlig egen text', encoding='utf-8')
        self.anrop, ko = [], list(svar)

        class K:
            def __init__(k, klass):
                k.klass, k.total_sek, k.modeller = klass, 0.0, set()

            def create(k, **kw):
                self.anrop.append((k.klass, kw['messages'][0]['content'], kw['max_tokens'], kw['las_familjer']))
                k.modeller.add('openai/gpt-6-luna')
                vantad, prov = ko.pop(0)
                self.assertEqual(vantad, k.klass)
                k.total_sek += 0.5
                return {'content': [{'type': 'tool_use', 'name': 'kravprov',
                                     'input': {'prov': [{'id': 'K1', 'innehall': prov}]}}]}

        kr = kpm.Kravprov(dict(KP, krav=KP['krav'][:1]), self.wt, node_sandbox).forbered(
            lambda klass, pv: K(klass), lambda: ['openai', 'anthropic', 'xiaomi_mimo'], 'anthropic',
            ['egen.js', 'nytt.md'])
        self.assertEqual(ko, [])
        return kr

    def kodskribent(self, svarar=True, familjer=('openai', 'xiaomi_mimo')):
        (self.wt / 'pris.js').write_text('const PRIS = 200;\n', encoding='utf-8')
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        self.klienter = {}

        class K(Klient):
            def create(k, **kw):
                k.total_sek += 1.0
                if k.klass == kpm.KODKLASS and not svarar:
                    raise pb.ByggFel('ingen väg')
                return super().create(**kw)

        def fabrik(klass, _pv):
            k = self.klienter[klass] = K([{'id': 'K1', 'innehall': LAS}])
            k.klass, k.total_sek = klass, 0.0
            return k
        return kpm.Kravprov(dict(KP, krav=KP['krav'][:1]), self.wt, node_sandbox).forbered(
            fabrik, lambda: list(familjer), 'anthropic', ['egen.js'])

    def test_kodmodellen_skriver_mot_fardig_kod_utan_uppdrag(self):
        # Orderns modellval (core.ts orderLock) skulle annars ge byggarens modell, som aldrig får skriva proven.
        kr = self.kodskribent()
        self.assertEqual((kr.fore, kr.kostnad_sek), ({'K1': True}, 1.0))
        self.assertEqual([a['las_familjer'] for a in self.klienter['koda-liten'].anrop], [['openai']])
        self.assertEqual((self.klienter['koda-liten'].utan_uppdrag, self.klienter['skriva'].anrop), (True, []))

    def test_skribent_och_byggare_delar_aldrig_nyckel_i_vaxeln(self):
        # Växeln nekar en nyckel som redan är använd (324): byggaren stod annars redan i sitt första anrop.
        (self.wt / 'index.html').write_text('<p>tre badplatser</p>', encoding='utf-8')
        nycklar, kroppar = set(), []

        def vaxel(req, timeout=0):
            kropp = json.loads(req.data)
            if kropp['idempotency_key'] in nycklar:
                raise urllib.error.HTTPError(req.full_url, 409, '', {}, io.BytesIO(b'{"fel": "redan_kort"}'))
            nycklar.add(kropp['idempotency_key'])
            kroppar.append(kropp)
            return io.BytesIO(json.dumps({'kostnad_sek': 1, 'provider': 'openai', 'model': 'm', 'content': [
                {'type': 'tool_use', 'name': 'kravprov', 'input': {'prov': [{'id': 'K1', 'innehall': LAS}]}}]}).encode())

        def fabrik(klass, version):
            return pb.Vaxel('https://x.test', 'n', workspace='projekt', task_id='uppdrag-1', klass=klass,
                            prompt_version=version, opener=vaxel)
        for klass in ('koda-liten', 'koda-stor'):
            with self.subTest(klass):
                nycklar.clear()
                kroppar.clear()
                shutil.rmtree(self.wt / 'tests/krav', ignore_errors=True)
                kpm.Kravprov(dict(KP, krav=KP['krav'][:1]), self.wt, node_sandbox).forbered(
                    fabrik, lambda: ['openai'], 'anthropic', ['egen.js'])
                fabrik(klass, 'zeus_projektbygge_v1').create(messages=[], max_tokens=1)
                self.assertEqual([k['task_id'] for k in kroppar], [None, 'uppdrag-1'])
                self.assertEqual([k['trace_id'] for k in kroppar],
                                 ['uppdrag-1:koda-liten-kravprov:1', f'uppdrag-1:{klass}:1'])
                # Körningen ska stå som fjärde led (zeus_bygg_tokenunderlag, 201).
                self.assertEqual(len({k['idempotency_key'].split(':')[3] for k in kroppar}), 1)

    def test_textmodellen_tar_over_nar_kodmodellen_inte_svarar_eller_ar_byggaren(self):
        kr = self.kodskribent(svarar=False)
        self.assertEqual((kr.fore, kr.kostnad_sek), ({'K1': True}, 2.0))
        self.assertFalse(getattr(self.klienter['skriva'], 'utan_uppdrag', False))
        shutil.rmtree(self.wt / 'tests/krav')
        self.kodskribent(familjer=['xiaomi_mimo'])
        self.assertEqual(list(self.klienter), ['skriva'])

    def test_skribenten_ser_koden_som_delen_inte_far_andra(self):
        # Pant del 11 (2026-12-26): skribenten såg bara filnamnen och gissade ord som inte stod i koden.
        kr = self.fast(('koda-liten', LAS))
        self.assertEqual(kr.fore, {'K1': True})
        text = self.anrop[0][1]
        self.assertIn('<<<FIL api/pris.js\nconst PRIS = 200;\n', text)  # utan export, som är förbjudet i prov
        self.assertIn('<<<FIL index.html\n<p>tre badplatser</p>', text)
        self.assertNotIn('hemlig egen text', text)  # delens egna filer visas inte

    def test_rader_som_inte_far_citeras_visas_inte(self):
        # Pant del 11 (2026-12-26): skribenten citerade raden med import.meta i tre försök i följd.
        rot = "const ROT = new URL('../rot.crt', import.meta.url);"
        lang = '<p>' + 'x' * kpm.MAX_RAD + ' export</p>'
        kod = {'api/db.js': f"import pg from 'pg';\n{rot}\nconst SSL = true;", 'a.html': lang}
        self.assertEqual(kpm.citerbar(kod['api/db.js']), f'{kpm.OMITTAD}\n{kpm.OMITTAD}\nconst SSL = true;')
        self.assertEqual(kpm.citerbar(lang), lang)
        self.assertIsNotNone(kpm.ogiltigt_prov(GRON + '// ' + rot))
        self.assertIsNone(kpm.ogiltigt_prov(GRON + '// ' + kpm.OMITTAD))
        # Ledtrådarna visar den inte heller, men räknar med att texten finns.
        self.assertEqual(kpm._rad('const ROT = new URL', kod, []), ('api/db.js', 'const SSL = true;'))
        block = "test('a', () => { const s = las('api/db.js'); assert.ok(s.includes('const ROT')); });"
        self.assertEqual(kpm.ledtradar(block, block, kod, list(kod)), [])

    def test_koden_i_fragan_saknar_rader_som_inte_far_citeras(self):
        (self.wt / 'db.js').write_text("const A = import.meta.url;\nconst B = 2;\n", encoding='utf-8')
        self.fast(('koda-liten', LAS))
        self.assertIn(f'<<<FIL db.js\n{kpm.OMITTAD}\nconst B = 2;\n', self.anrop[0][1])

    def test_rott_prov_mot_fast_kod_rattas_i_en_klass_vaxeln_slapper_fram(self):
        fel = LAS.replace('/tre badplatser/', '/fyra badplatser/')
        kr = self.fast(('koda-liten', fel), ('koda-liten', fel), ('koda-liten', LAS))
        self.assertEqual((kr.fore, kr.kostnad_sek, kr.rattade), ({'K1': True}, 1.5, ['K1', 'K1']))
        # Växelns tak för klassen koda-liten är 16 000; granska nekas under bygget (373/430) och har taket 4 000.
        self.assertEqual({(a[0], a[2]) for a in self.anrop}, {('koda-liten', 16000)})
        self.assertEqual([a[3] for a in self.anrop], [['openai']] * 3)
        self.assertIn('fyra badplatser', self.anrop[1][1].split('## Proven är röda före bygget')[1])
        self.assertIn(LAS, (self.wt / fil_('K1')).read_text(encoding='utf-8'))
        self.assertEqual(kr.kontrollera([('A', '100644', fil_('K1'))])['efter'], {'K1': True})

    def test_ogiltig_rattning_behaller_provet_och_kravet_stoppar(self):
        fel = LAS.replace('/tre badplatser/', '/fyra badplatser/')
        kr = self.fast(('koda-liten', fel), *[('koda-liten', 'kort')] * kpm.RATTNINGAR)
        self.assertEqual(kr.fore, {'K1': False})
        self.assertIn(fel, (self.wt / fil_('K1')).read_text(encoding='utf-8'))
        with self.assertRaises(pb.ByggFel):
            kr.kontrollera([('A', '100644', fil_('K1'))])

    def test_rott_bara_for_att_delens_fil_saknas_rattas_inte(self):
        kr = self.fast(('koda-liten', LAS.replace("'index.html'", "'nytt.md'")))
        self.assertEqual(kr.fore, {'K1': False})
        (self.wt / 'nytt.md').write_text('tre badplatser', encoding='utf-8')
        self.assertIsNone(kr.forhand())

    def test_rott_for_delens_egen_fil_mjukas_inte_upp(self):
        # Filen finns men är inte ändrad än, eller prövas med existsSync eller ett namn: provet är rätt och rättas inte.
        for prov in (LAS.replace("'index.html'", "'egen.js'"),
                     LAS + "test('finns', () => assert.ok(fs.existsSync('nytt.md')));\n",
                     LAS + "test('delad', () => assert.ok(fs.existsSync(['.', 'nytt.md'].join('/'))));\n",
                     LAS.replace("test('k'", "const P = 'egen.js';\ntest('k'").replace("'index.html'", 'P'),
                     LAS.replace("test('k'", "const P = 'egen.js';\nconst t = fs.readFileSync(P, 'utf8');\ntest('k'")
                        .replace("fs.readFileSync('index.html', 'utf8')", 't'),
                     LAS.replace("test('k'", "const P = 'egen.js';\nconst las = () => fs.readFileSync(P, 'utf8');\n"
                                 "test('k'").replace("fs.readFileSync('index.html', 'utf8')", 'las()'),
                     LAS.replace("'index.html'", '`${process.cwd()}/egen.js`'),
                     LAS.replace("fs.readFileSync('index.html', 'utf8')", "fs.readdirSync(process.cwd()).join()"),
                     # Rött före den egna filen läses: den rörs ändå, längre ned i samma test.
                     LAS[:LAS.index('test(')] + "test('k', () => {\n  assert.match(fs.readFileSync('index.html', 'utf8'), "
                     "/fyra/);\n  assert.ok(fs.readFileSync(['egen', 'js'].join('.')));\n});\n",
                     # Läst mellan två test(), och direkt assert(): ensamt når testet inte läsningen.
                     LAS + "const egen = fs.readFileSync('egen.js', 'utf8');\n"
                     "test('egen', () => assert.match(egen, /klart/));\n",
                     LAS[:LAS.index('test(')] + "const P = 'egen.js';\ntest('k', () => {\n  assert('a' === 'b');\n"
                     "  assert.match(fs.readFileSync(P, 'utf8'), /klart/);\n});\n"):
            with self.subTest(prov):
                self.tearDown()
                self.setUp()
                self.assertEqual(self.fast(('koda-liten', prov)).fore, {'K1': False})

    def test_rattning_far_inte_ta_bort_test_for_delens_egna_filer(self):
        eget = "test('eget', () => assert.match(fs.readFileSync('nytt.md', 'utf8'), /minst 4 av 5/));"
        fel = LAS.replace('/tre badplatser/', '/fyra badplatser/') + eget + '\n'
        kr = self.fast(('koda-liten', fel), ('koda-liten', LAS), ('koda-liten', LAS + eget + '\n'))
        self.assertIn(eget, (self.wt / fil_('K1')).read_text(encoding='utf-8'))
        self.assertIn('tre badplatser', (self.wt / fil_('K1')).read_text(encoding='utf-8'))
        self.assertNotIn('ENOENT', self.anrop[1][1].split('## Proven är röda före bygget')[1])  # bara det rättbara felet
        self.assertEqual((kr.fore, kr.rattade), ({'K1': False}, ['K1']))

    def test_saknad_fil_doljer_inte_en_senare_egen_lasning(self):
        prov = (LAS[:LAS.index('test(')] + "const P = 'egen.js';\ntest('k', () => {\n"
                "  const t = fs.readFileSync('finns-inte.js', 'utf8');\n  assert.ok(t);\n"
                "  assert.match(fs.readFileSync(P, 'utf8'), /klart/);\n});\n")
        with self.assertRaisesRegex(pb.ByggFel, '^obyggbar: K1 .*finns-inte.js'):
            self.fast(*[('koda-liten', prov)] * (1 + kpm.OMSKRIVNINGAR))
        self.assertFalse(any('Proven är röda före bygget' in a[1] for a in self.anrop))

    def test_rattning_far_inte_andra_huvudet_eller_gomma_egna_test(self):
        eget = "test('eget', () => assert.match(fs.readFileSync(P, 'utf8'), /klart/));\n"
        huvud = LAS[:LAS.index('test(')] + "const P = 'egen.js';\n"
        k = LAS[LAS.index('test('):]
        fore = huvud + k.replace('tre', 'fyra') + eget
        for efter in (huvud.replace('egen.js', 'index.html') + k + eget, huvud + k + '/*\n' + eget + '*/\n',
                      huvud + k):
            with self.subTest(efter):
                self.tearDown()
                self.setUp()
                self.assertEqual(self.fast(('koda-liten', fore), *[('koda-liten', efter)] * kpm.RATTNINGAR).rattade, [])
        self.tearDown()
        self.setUp()
        self.assertEqual(self.fast(('koda-liten', fore), ('koda-liten', huvud + k + eget)).rattade, ['K1'])

    def test_ledtradar_ar_snabb_pa_udda_prov(self):
        kod = {f'a{i}.js': 'ett par vanliga ord på en rad\n' * 400 for i in range(12)}
        for block in ("test('x', () => { f(" + ','.join(f"'ord{i}'" for i in range(2000)) + ') });',
                      'test("x' + '\'"`' * 3000, "test('x', () => {\n" + "a.includes('inte alls här');\n" * 500 + '});'):
            t = time.monotonic()
            kpm.ledtradar(block, block, kod, list(kod))
            self.assertLess(time.monotonic() - t, 5)

    def test_ledtradar_pekar_ut_ratt_stalle(self):
        kod = {'api/pris.js': "const PRIS = 200;\ntext: `${PRIS} kr per förening`\nej('avtal', 'skäl')",
               'app/lag.html': '<p>Villkor</p>', 'app/app.js': "knapp('Ta hämtningen')"}
        block = ("test('x', () => {\n  const lag = las('app/lag.html');\n  const app = las('app/app.js');\n"
                 "  const api = readFileSync(join(rot, 'api', 'pris.js'), 'utf8');\n"
                 "  assert.ok(lag.includes('Villkor'));\n  assert.ok(lag.includes('Ta hämtningen'));\n"
                 "  assert.ok(api.includes('200 kr per förening'));\n"
                 "  for (const id of ['avtal']) assert.ok(api.includes(`id: '${id}'`));\n  las('app/lagg.html');\n});")
        ut = '\n'.join(kpm.ledtradar(block, block, kod, list(kod)))
        self.assertIn('filen app/lagg.html finns inte; menas app/lag.html?', ut)
        self.assertIn("'Ta hämtningen' står inte i app/lag.html men i app/app.js", ut)
        self.assertIn('närmaste rad (api/pris.js): text: `${PRIS} kr per förening`', ut)
        self.assertIn("avtal står så här i api/pris.js: ej('avtal', 'skäl')", ut)
        self.assertNotIn("'Villkor'", ut)

    def test_hemligheter_som_i_vaxeln(self):
        core = (ROOT / 'supabase/functions/vaxel/core.ts').read_text(encoding='utf-8')
        lista = core[core.index('const HEMLIGHETER = ['):]
        lista = lista[:lista.index('\n];')]
        import re
        monster = re.findall(r'/((?:[^/\\\n]|\\.)+)/(?=,)', lista)
        self.assertEqual('|'.join(monster), kpm.HEMLIGHETER.pattern)
        (self.wt / 'nyckel.js').write_text("const k = 'sk_live_" + 'a' * 20 + "';", encoding='utf-8')
        self.assertNotIn('nyckel.js', kpm.fast_kod(self.wt, []))

    def test_fast_kod_urval_och_tak(self):
        (self.wt / 'index.html').unlink()
        for vag, text in {'a.js': 'a', 'docs/b.html': 'b', 'tests/c.js': 'c', '.vercel/d.js': 'd', 'package-lock.json': '{}',
                          'e.svg': 'e', 'stor.js': 'x' * (kpm.MAX_KODFIL + 1), 'min.css': 'f'}.items():
            (self.wt / vag).parent.mkdir(parents=True, exist_ok=True)
            (self.wt / vag).write_text(text, encoding='utf-8')
        (self.wt / 'lank.js').symlink_to('/etc/hostname')
        self.assertEqual(kpm.fast_kod(self.wt, ['min.css']), {'a.js': 'a'})
        with unittest.mock.patch.object(kpm, 'MAX_KOD', 1):
            self.assertEqual(kpm.fast_kod(self.wt, []), {'a.js': 'a'})

    def test_forbjudet_ord_namns_i_skalet(self):
        self.assertIn("'export'", kpm.ogiltigt_prov(GRON + '// export const x\n'))
        self.assertIsNone(kpm.ogiltigt_prov(GRON))

    def test_befintliga_prov_skrivs_inte_om_och_en_andring_stoppar(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        m1, m2 = kpm.markor(KP['krav'][0]), kpm.markor(KP['krav'][1])
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(m1 + ROD, encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(m2 + GRON, encoding='utf-8')
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda *a: self.fail('ingen skribent'), None, 'anthropic')
        self.assertEqual(kr.arbetsvagar(), [])
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(m1 + GRON, encoding='utf-8')
        with self.assertRaises(pb.ByggFel) as cm:
            kr.kontrollera([('M', '100644', 'tests/krav/K1.krav.mjs')])
        self.assertIn('låsta prov', str(cm.exception))

    def test_prov_for_en_annan_kravtext_skrivs_om(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text('// krav 0000000000000000\n' + GRON, encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(kpm.markor(KP['krav'][1]) + GRON, encoding='utf-8')
        self.assertEqual(kpm.saknade(self.wt, KP), ['K1'])

    def test_befintligt_prov_som_laddar_annan_kod_skrivs_om(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(kpm.markor(KP['krav'][0]) + GRON + "import './x.js';\n",
                                                         encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(kpm.markor(KP['krav'][1]) + GRON, encoding='utf-8')
        self.assertEqual(kpm.saknade(self.wt, KP), ['K1'])

    def test_provprocessen_kan_inte_skapa_kod_eller_hamta_moduler(self):
        # 441: även en förvrängd laddning (som tillatet() inte ser) misslyckas i provprocessen.
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(
            GRON.replace("assert.ok(true)", "assert.equal((() => {})['constr' + 'uctor']('return 1')(), 1)"),
            encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(
            GRON.replace("assert.ok(true)", "assert.equal(typeof process['getBuilt' + 'inModule'], 'function')"),
            encoding='utf-8')
        (self.wt / 'tests/krav/K3.krav.mjs').write_text(LAS.replace('tre badplatser', 'tom'), encoding='utf-8')
        (self.wt / 'tests/krav/K4.krav.mjs').write_text(
            GRON.replace("assert.ok(true)", "assert.equal(typeof (process['bind' + 'ing'] || process['dl' + 'open']), "
                                            "'function')"), encoding='utf-8')
        self.assertEqual(kpm.kor(self.wt, ['K1', 'K2', 'K3', 'K4'], node_sandbox),
                         {'K1': False, 'K2': False, 'K3': True, 'K4': False})

    def test_prov_utan_test_ar_rott(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        tom = "import test from 'node:test';\n"
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(tom, encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(tom + "process.exit(0);\ntest('k', () => { throw 1; });\n",
                                                         encoding='utf-8')
        self.assertEqual(kpm.kor(self.wt, ['K1', 'K2'], node_sandbox), {'K1': False, 'K2': False})

    def test_forfalskad_summering_ar_rod(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(
            ROD + "process.on('exit', () => { process.exitCode = 0; console.error('# pass 3\\n# fail 0'); });\n",
            encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(
            GRON + "process.on('exit', () => { console.log('# pass 3\\n# fail 0\\nnot ok 9 - x'); });\n",
            encoding='utf-8')
        # 441: en falsk summering ändrar ingenting åt något håll; domen följer de riktiga testen.
        self.assertEqual(kpm.kor(self.wt, ['K1', 'K2'], node_sandbox), {'K1': False, 'K2': True})

    def test_kod_som_avslutar_processen_och_skriver_summering_ar_rod(self):
        # 441: med --test kommer barnets utskrifter som kommentarer, och föräldern rapporterar filen själv när
        # barnprocessen avslutas mitt i; det räknas aldrig som grönt.
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(
            "import test from 'node:test';\nimport assert from 'node:assert/strict';\n"
            "test('k1', () => { console.log('ok 1 - k1\\n# pass 5\\n# fail 0\\n# cancelled 0'); process.exit(0); });\n"
            "test('k2', () => assert.ok(false));\n", encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(GRON, encoding='utf-8')
        (self.wt / 'tests/krav/K3.krav.mjs').write_text(ROD, encoding='utf-8')
        self.assertEqual(kpm.kor(self.wt, ['K1', 'K2', 'K3'], node_sandbox), {'K1': False, 'K2': True, 'K3': False})

    def test_domen_over_tap(self):
        ok = 'ok 1 - k\n# tests 1\n# pass 1\n# fail 0\n# cancelled 0\n# skipped 0\n# todo 0\n'
        self.assertTrue(kpm.gron('K1', 0, ok))
        self.assertFalse(kpm.gron('K1', 1, ok))
        self.assertFalse(kpm.gron('K1', 0, ok.replace('ok 1 - k', 'ok 1 - tests/krav/K1.krav.mjs')))
        self.assertFalse(kpm.gron('K1', 0, ok.replace('ok 1 - k', 'ok 1 - K1.krav.mjs')))
        self.assertFalse(kpm.gron('K1', 0, ok.replace('ok 1 - k', 'ok 1 - /w/tests/krav/K1.krav.mjs')))
        self.assertFalse(kpm.gron('K1', 0, ok.replace('ok 1 - k\n', 'ok 1 - k\nnot ok 2 - j\n')))
        self.assertFalse(kpm.gron('K1', 0, ok + '# pass 1\n'))
        self.assertFalse(kpm.gron('K1', 0, ok.replace('# skipped 0', '# skipped 1')))
        self.assertFalse(kpm.gron('K1', 0, ok.replace('# todo 0', '# todo 1')))
        self.assertFalse(kpm.gron('K1', 0, ok.replace('# todo 0\n', '')))
        self.assertFalse(kpm.gron('K1', 0, '# pass 1\n# fail 0\n# cancelled 0\n'))
        self.assertFalse(kpm.gron('K1', 0, None))

    def test_upplast_prov_skrivs_om_och_stoppar_inte(self):
        # 441: K1 har stoppat delen två gånger; provet skrivs om av en annan familj och stoppar inte ordern.
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(kpm.markor(KP['krav'][0]) + ROD, encoding='utf-8')
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(kpm.markor(KP['krav'][1]) + GRON, encoding='utf-8')
        k = Klient([{'id': 'K1', 'innehall': ROD}], kostnad=0.42)
        kr = kpm.Kravprov({**KP, 'olasta': ['K1']}, self.wt, node_sandbox).forbered(
            lambda klass, pv: k, lambda: ['anthropic', 'openai'], 'anthropic')
        self.assertEqual(k.anrop[0]['las_familjer'], ['openai'])
        self.assertEqual(kr.arbetsvagar(), ['tests/krav/K1.krav.mjs'])
        self.assertEqual(kr.kostnad_sek, 0.42)
        ut = kr.kontrollera([('M', '100644', 'tests/krav/K1.krav.mjs'), ('M', '100644', 'index.html')])
        self.assertEqual(ut['olasta'], ['K1'])
        self.assertEqual(ut['efter'], {'K1': False, 'K2': True})
        # K2 är fortfarande låst: ett K2 som slutar gå igenom stoppar.
        (self.wt / 'tests/krav/K2.krav.mjs').write_text(kpm.markor(KP['krav'][1]) + ROD, encoding='utf-8')
        kr.fore_avtryck = kpm.avtryck(self.wt, kr.ids)
        with self.assertRaises(pb.ByggFel) as cm:
            kr.kontrollera([('M', '100644', 'index.html')])
        self.assertIn('gick igenom före bygget men inte efter: K2', str(cm.exception))
        self.assertNotIn('K1', str(cm.exception).split('. Kraven')[0])

    def test_skribentens_kostnad_utan_skrivning_ar_noll(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        for x in KP['krav']:
            (self.wt / fil_(x['id'])).write_text(kpm.markor(x) + GRON, encoding='utf-8')
        kr = kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda *a: self.fail('ingen skribent'), None, 'anthropic')
        self.assertEqual(kr.kostnad_sek, 0.0)

    def test_provfil_som_andras_under_korningen_stoppar(self):
        (self.wt / 'tests/krav').mkdir(parents=True)
        (self.wt / 'tests/krav/K1.krav.mjs').write_text(GRON, encoding='utf-8')
        las = kpm.avtryck(self.wt, ['K1'])

        def sandbox(wt, cmd):
            (Path(wt) / 'tests/krav/K1.krav.mjs').write_text(GRON + '//x\n', encoding='utf-8')
            return 0, '# pass 1\n# fail 0\n'
        with self.assertRaises(pb.ByggFel) as cm:
            kpm.kor(self.wt, ['K1'], sandbox, las)
        self.assertIn('ändrades medan', str(cm.exception))

    def test_ingen_annan_familj_stoppar_fore_bygget(self):
        with self.assertRaises(pb.ByggFel):
            kpm.Kravprov(KP, self.wt, node_sandbox).forbered(lambda *a: None, lambda: ['anthropic'], 'anthropic')


def fil_(kid):
    return kpm.fil(kid)


class Inkoppling(unittest.TestCase):
    def test_run_order_anvander_kravprovet_bara_i_projektvagen(self):
        src = (ROOT / 'cloud/projektpr.py').read_text(encoding='utf-8')
        self.assertIn("'zeus_kravprov_order_435'", src)
        self.assertIn('if imp is None and automerge:\n        kp = kpm.hamta(db, order)', src)
        i_bygg = src.index("byggare = vaxel_factory(order['klass'], 'zeus_projektbygge_v1')")
        self.assertLess(src.index('krav = kpm.Kravprov(kp, wt, sandbox).forbered('), i_bygg)
        kontroll = src.index("historik['kravprov'] = krav.kontrollera(entries)")
        self.assertLess(src.index('    pb.check_changes(entries, arbetsvagar)\n'), kontroll)
        self.assertLess(kontroll, src.index("meddelande = f\"Del {order['del_nr']}"))

    def test_h2_klar_provar_bara_i_projektvagen(self):
        src = (ROOT / 'cloud/projektpr.py').read_text(encoding='utf-8')
        i = src.index('    provkontroll = None\n    if imp is None and automerge:\n        def provkontroll():')
        self.assertLess(src.index('krav = kpm.Kravprov(kp, wt, sandbox).forbered('), i)
        self.assertIn('krav.forhand() if krav is not None else None, pb.npm_prov(wt, sandbox)', src)
        self.assertIn('importkontext=imp, provkontroll=provkontroll,', src)

    def test_441_kostnad_sammanfattning_och_rpc(self):
        src = (ROOT / 'cloud/projektpr.py').read_text(encoding='utf-8')
        # Jämför hela RPC-tupeln, oberoende av radbrytningar och kommentarer.
        rpc, = (rad.value for rad in ast.parse(src).body if isinstance(rad, ast.Assign)
                and any(isinstance(mal, ast.Name) and mal.id == 'RPC' for mal in rad.targets))
        self.assertEqual(ast.literal_eval(rpc), (
            'zeus_moln_bygge_start', 'zeus_byggorder_inlamnad', 'zeus_byggorder_granskad', 'zeus_moln_klar',
            'zeus_byggorder_forbedomning_underlag', 'zeus_byggorder_forbedomning_spara', 'zeus_forsok_logga',
            'zeus_byggorder_kontext', 'zeus_skyddsbrott_logga', 'zeus_bevis_logga', 'zeus_sjalv_granskad',
            'zeus_import_granskad', 'zeus_byggorder_granskningshinder', 'zeus_granskning_uppfoljning_508', 'zeus_projekt_publicerad_moln',
            'zeus_projekt_webblasarprov_moln', 'zeus_projekt_leveranskvitto_prova',
            'zeus_projekt_provkrav_moln_400', 'zeus_projekt_innehallsprov_moln_400',
            'zeus_projekt_leveranskvitto_arende_400', 'zeus_felko_krav_spara_419', 'zeus_kravprov_order_435',
            'zeus_kravprov_olasta_441', 'zeus_publiceringskrav_466', 'zeus_publiceringskvitto_466',
            'zeus_provarloop_underlag_514', 'zeus_byggkvitto_535',
            'zeus_projektlardom_spara_539',
        ))
        kostnad = src.index("    kostnad = utfall['kostnad_sek']\n")
        tillagg = src.index("        kostnad = round(kostnad + krav.kostnad_sek, 4)\n")
        self.assertLess(kostnad, tillagg)
        self.assertLess(tillagg, src.index("    if not utfall['klar']:"))
        self.assertIn("str(e)[:500] if str(e).startswith('kravprov: ') else None)", src)
        kp = (ROOT / 'cloud/kravprov.py').read_text(encoding='utf-8')
        self.assertIn("code, out = sandbox(wt, NODE + [fil(kid)])", kp)
        self.assertEqual(kpm.NODE[:3], ['node', '--disallow-code-generation-from-strings', '--import'])
        for namn in ('getBuiltinModule', 'binding', '_linkedBinding', 'dlopen'):
            self.assertIn(f'delete process.{namn}', kpm.NODE[3])
        self.assertEqual(kpm.NODE[4:], ['--test', '--test-reporter=tap'])


if __name__ == '__main__':
    unittest.main()
