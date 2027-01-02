"""Provkörningen av byggplaner (scripts/provkor_plan.py) mot ett påhittat projekt."""
import contextlib
import io
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

from cloud import kravprov as kpm
from scripts import provkor_plan as pp

KRAV = [{'text': 'Sidan visar priset.', 'matt': 'Priset syns.'},
        {'text': 'Användare lyckas utan hjälp.', 'matt': 'Fyra av fem deltagare under 7 dagar.'}]
PROV = """import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = f => fs.readFileSync(f, 'utf8');
test('krav', () => {
  const html = read('index.html');
  const docs = read('PROJEKT.md');
  assert.match(html, /pris/);
  assert.match(docs, /deltagare/);
});
"""


def delen(nr, sokvagar, nya=(), klart=('npm test går igenom',), beror=(), mal='Ett mål som är långt nog.'):
    return {'nr': nr, 'titel': f'Del {nr}', 'mal': mal, 'klart_nar': list(klart), 'sokvagar': list(sokvagar),
            'nya': list(nya), 'beror_pa': list(beror), 'uppskattad_sek': 5}


def underlag(delar, i_ordern=None, **mer):
    db = [{'nr': d['nr'], 'ogiltiga': [], 'kallhinder': None, 'obyggbar': None, 'flode': None,
           'i_ordern': (i_ordern or {}).get(d['nr'], [])} for d in delar]
    return {'plan': {'id': 'x', 'version': 1, 'status': 'forslag', 'delar': delar}, 'projekt': {'slug': 'prov'},
            'krav': KRAV, 'installningar': {'kravprov': True, 'byggbarhet': False, 'flodesprov': True},
            'vercelignore_ok': False, 'klara': [], 'db': db} | mer


class ProvkorPlan(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.repo = Path(t.name).resolve()
        self.skriv('index.html', '<h1>Sidan</h1>')
        self.skriv('PROJEKT.md', '# Projektet')
        self.skriv('app.js', 'export const a = 1;')
        subprocess.run(['git', 'init', '-q', str(self.repo)], check=True)

    def skriv(self, namn, innehall):
        p = self.repo / namn
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(innehall, encoding='utf-8')

    def skriv_prov(self, kid='K2', innehall=PROV):
        self.skriv(kpm.fil(kid), kpm.markor(KRAV[int(kid[1]) - 1]) + innehall)

    def kor(self, u, k1=(), klara=None):
        subprocess.run(['git', '-C', str(self.repo), 'add', '-A'], check=True)
        return pp.provkor(u, self.repo, klara, k1_fel=lambda *_: None if k1 is None else list(k1))

    def fynd(self, ut, niva, grind):
        return [f for f in ut['fynd'] if f['niva'] == niva and f['grind'].startswith(grind)]

    def test_ren_plan_ger_inga_stopp(self):
        ut = self.kor(underlag([delen(1, ['app.js'])], {1: ['K1', 'K2']}, krav=KRAV[:1]))
        self.assertEqual([f for f in ut['fynd'] if f['niva'] in ('stopp', 'slut')], [])

    def test_alla_planfel_pa_en_gang(self):
        d1, d2 = delen(1, ['.vercelignore']), delen(3, ['app.js'], klart=())
        u = underlag([d1, d2])
        u['db'][0]['ogiltiga'] = ['.vercelignore']
        ut = self.kor(u)
        self.assertEqual({(tuple(f['delar']), f['text'].split(':')[0]) for f in self.fynd(ut, 'stopp', 'planspärren')},
                         {((1,), 'otillåten sökväg'), ((2,), 'har nummer 3 men ska ha 2; ska ha 1–10 klart-när')})

    def test_byggbarhet_foljer_sparren(self):
        for pa, niva in ((False, 'risk'), (True, 'stopp')):
            u = underlag([delen(1, ['app.js'])])
            u['installningar']['byggbarhet'] = pa
            u['db'][0]['obyggbar'] = 'obyggbar: del 1'
            self.assertEqual(len(self.fynd(self.kor(u), niva, 'byggbarhet')), 1)

    def test_forslag_provas_mot_repots_filer(self):
        u = underlag([delen(1, ['app.js', 'ny.js', 'saknas.js'], ['ny.js'])])
        u['plan']['id'] = None
        self.assertIn('saknas.js', self.fynd(self.kor(u), 'stopp', 'källkontrollen')[0]['text'])

    def test_agaruppgift_saknas_och_finns(self):
        d = delen(1, ['app.js'], mal='Visa företagsnamn och postadress i sidfoten.')
        text = self.fynd(self.kor(underlag([d])), 'stopp', 'ägaruppgifter')[0]['text']
        self.assertIn('företagsnamn, postadress', text)
        self.skriv('PROJEKT.md', 'Avsändare: Exempel AB, Storgatan 1, 111 22 Exempelstad')
        self.assertEqual(self.fynd(self.kor(underlag([d])), 'stopp', 'ägaruppgifter'), [])

    def test_nekad_uppgift_ar_inget_krav(self):
        d = delen(1, ['app.js'], klart=['Ingen postadress hittas på', 'Sidan byggs utan avsändare'])
        self.assertEqual(self.fynd(self.kor(underlag([d])), 'stopp', 'ägaruppgifter'), [])

    def test_nekat_led_doljer_inte_resten_av_raden(self):
        d = delen(1, ['app.js'], klart=['Sidfoten visar företagsnamn och postadress, utan spårning'])
        self.assertEqual(len(self.fynd(self.kor(underlag([d])), 'stopp', 'ägaruppgifter')), 1)

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_prov_som_fangar_fel_ger_risk_inte_stopp(self):
        for fanga in ("try { assert.match(docs, /deltagare/); } catch {}",
                      "assert.throws(() => assert.match(docs, /deltagare/));"):
            self.skriv_prov(innehall=PROV.replace('assert.match(docs, /deltagare/);', fanga))
            ut = self.kor(underlag([delen(1, ['index.html'])], {1: ['K2']}))
            self.assertEqual(self.fynd(ut, 'stopp', 'kravprov'), [], fanga)
            self.assertTrue(any('/deltagare/' in f['text'] for f in self.fynd(ut, 'risk', 'kravprov')), fanga)

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_kravprov_som_bara_namns_i_klart_nar(self):
        self.skriv_prov()
        d = delen(1, ['index.html'], klart=['Kravprovet K2 går igenom'])
        self.assertEqual(len(self.fynd(self.kor(underlag([d])), 'stopp', 'kravprov')), 1)
        d = delen(1, ['index.html'], klart=['Kravprovet K2 ingår inte i den här delen'])
        self.assertEqual(self.fynd(self.kor(underlag([d])), 'stopp', 'kravprov'), [])

    def test_avsandaradress_ur_miljon_ar_inget_foretagsnamn(self):
        d = delen(1, ['app.js'], klart=['Avsändaradressen läses från miljövariabeln LARM_AVSANDARE'])
        ut = self.kor(underlag([d]))
        self.assertEqual(self.fynd(ut, 'stopp', 'ägaruppgifter'), [])
        self.assertIn('LARM_AVSANDARE', self.fynd(ut, 'info', 'ägaruppgifter')[0]['text'])

    def test_lucka_epost_och_oppen_fraga_ar_inget_krav_pa_uppgiften(self):
        # Godkända ordrar fick falskt stopp i historikmätningen 2027-01-01.
        for rad in ('En markerad plats för säljarens namn, organisationsnummer och telefon', 'Visa e-postadress i texten',
                    'Firmans postadress är en öppen fråga till ägaren', 'Sidan nämner Firman som avsändare'):
            self.assertEqual(self.fynd(self.kor(underlag([delen(1, ['app.js'], klart=[rad])])), 'stopp', ''), [], rad)
        for kvar in ('En markerad plats för telefon; sidan visar organisationsnummer',
                     'En markerad plats för logotypen samt sidan visar organisationsnummer',
                     'Postadress visas på sidan. Öppen fråga: färgen'):
            self.assertEqual(len(self.fynd(self.kor(underlag([delen(1, ['app.js'], klart=[kvar])])), 'stopp', '')), 1)

    def test_forra_forsokets_fel_ar_inget_krav(self):
        mal = ('Ett mål som är långt nog.\n\nRättning 1 av 2. Granskningen underkände förra försöket: företagsnamn saknas'
               '\n\nRättning 2 av 2. Granskningen underkände förra försöket: postadress')
        self.assertEqual(self.fynd(self.kor(underlag([delen(1, ['app.js'], mal=mal)])), 'stopp', ''), [])
        self.assertEqual(len(self.fynd(self.kor(underlag([delen(1, ['app.js'], mal='Visa postadress på sidan.' + mal)])),
                                       'stopp', '')), 1)

    def test_underlag_som_ordern_sager_att_den_bar(self):
        lank = 'Betallänken står ordagrant i ordern'
        for rad, stopp in ((lank, 1), (lank + ': https://buy.stripe.com/test_abc12345', 0),
                           ('Filen anger en 40 teckens commit-SHA', 1),
                           ('Filen anger en 40-teckens commit-SHA', 1),
                           ('README behöver inte ange exakt commit-SHA', 0),
                           ('Ingen 40-teckens commit-SHA skrivs in', 0),
                           ('Sidan visar exakt commit-SHA ur miljövariabeln VERCEL_GIT_COMMIT_SHA', 0),
                           ('Inga nya sidor, och filen anger exakt commit-SHA', 1),
                           ('Filen anger exakt commit-SHA utan förkortning och inga hemligheter', 1),
                           ('README finns inte ännu och ska ange exakt commit-SHA', 1),
                           ('Filen anger en 40 teckens commit-SHA: ' + 'a1' * 20, 0),
                           ('README anger exakt commit-meddelande', 0), ('Betallänken är inte ordagrant i ordern', 0),
                           ('Länken som verktyget betallank ger', 0)):
            ut = self.kor(underlag([delen(1, ['app.js'], klart=[rad])]))
            self.assertEqual(len(self.fynd(ut, 'stopp', 'underlag')), stopp, rad)

    def test_del_som_far_andra_sidan_kan_ratta_k1(self):
        ut = self.kor(underlag([delen(1, ['index.html']), delen(2, ['app.js'], beror=(1,))]), k1=['målytor'])
        self.assertEqual([f['delar'] for f in self.fynd(ut, 'risk', 'publiceringsgrinden')], [[1]])
        self.assertEqual([f['delar'] for f in self.fynd(ut, 'stopp', 'publiceringsgrinden')], [[2]])
        for sokvag, niva in (('tests/*', 'stopp'), ('docs/', 'stopp'), ('*.html', 'risk'), ('sidor/ny.html', 'risk')):
            ut = self.kor(underlag([delen(1, [sokvag])]), k1=['målytor'])
            self.assertEqual(len(self.fynd(ut, niva, 'publiceringsgrinden')), 1, sokvag)

    def test_kod_utan_skriptfil(self):
        klart = ['kallor.json anger källan, och sidfoten läser från den']
        self.assertEqual(len(self.fynd(self.kor(underlag([delen(1, ['index.html'], klart=klart)])), 'risk', 'sökvägar')), 1)
        self.assertEqual(self.fynd(self.kor(underlag([delen(1, ['app.js'], klart=klart)])), 'risk', 'sökvägar'), [])

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_kravprov_visar_alla_kontroller_och_deras_filer(self):
        self.skriv_prov()
        x = pp.kor_kravprov(self.repo, 'K2')
        self.assertTrue(x['rott'])
        self.assertEqual(x['lasta'], ['index.html', 'PROJEKT.md'])
        self.assertEqual(x['fel'], [{'vad': '/pris/', 'kallor': ['index.html']},
                                    {'vad': '/deltagare/', 'kallor': ['PROJEKT.md']}])
        self.skriv('index.html', 'pris')
        self.skriv('PROJEKT.md', 'deltagare')
        self.assertFalse(pp.kor_kravprov(self.repo, 'K2')['rott'])

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_kravprov_som_delen_inte_kan_gora_gront(self):
        self.skriv_prov()
        for sokvagar, stopp in ((['index.html'], 1), (['index.html', 'PROJEKT.md'], 0)):
            ut = self.kor(underlag([delen(1, sokvagar)], {1: ['K2']}))
            self.assertEqual(len(self.fynd(ut, 'stopp', 'kravprov')), stopp, sokvagar)
        # En tidigare del får ändra filen: risk, inte stopp.
        ut = self.kor(underlag([delen(1, ['PROJEKT.md']), delen(2, ['index.html'], beror=[1])], {2: ['K2']}))
        self.assertEqual(self.fynd(ut, 'stopp', 'kravprov'), [])
        self.assertTrue(any('tidigare del' in f['text'] for f in self.fynd(ut, 'risk', 'kravprov')))

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_kravprov_kor_inte_otillaten_kod_och_skriver_inget(self):
        self.skriv_prov(innehall=PROV + "\nimport 'node:child_process';\n")
        self.assertIsNone(pp.kor_kravprov(self.repo, 'K2'))
        self.skriv_prov(innehall=PROV + "\nfs.writeFileSync('ny.txt', 'x');\n")
        pp.kor_kravprov(self.repo, 'K2')
        self.assertFalse((self.repo / 'ny.txt').exists())

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_samma_dom_som_kedjan(self):
        import_ = "import test from 'node:test';\nimport assert from 'node:assert/strict';\nimport fs from 'node:fs';\n"
        sandbox = lambda wt, k: (lambda u: (u.returncode, u.stdout))(  # noqa: E731
            subprocess.run(k, cwd=wt, capture_output=True, text=True))
        for namn, kropp, gron in (
                ('grönt', "test('a', () => assert.ok(fs.readFileSync('index.html', 'utf8')));", True),
                ('rött', "test('a', () => assert.ok(false));", False),
                ('överhoppat', "test('a', {skip: true}, () => {});", False),
                ('utan test', "fs.existsSync('index.html');", False),
                ('kastar', "test('a', () => { throw new Error('x'); });", False),
                ('fångad kontroll', "test('a', () => { try { assert.match('a', /b/); } catch {} });", True),
                ('väntat fel', "test('a', () => assert.throws(() => assert.ok(false)));", True),
                ('läser mapp', "test('a', () => assert.ok(fs.readdirSync('.').includes('index.html')));", True)):
            self.skriv_prov(innehall=import_ + kropp + '\n')
            with self.subTest(namn):
                self.assertEqual(kpm.kor(self.repo, ['K2'], sandbox), {'K2': gron})
                self.assertEqual(pp.kor_kravprov(self.repo, 'K2')['rott'], not gron)

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_kravprov_nar_varken_nat_eller_filer_utanfor(self):
        self.skriv_prov(innehall="import test from 'node:test';\nimport assert from 'node:assert/strict';\n"
                        "test('a', () => assert.equal(typeof fetch + typeof WebSocket, 'undefinedundefined'));\n")
        self.assertFalse(pp.kor_kravprov(self.repo, 'K2')['rott'])
        (self.repo / 'lank').symlink_to('/etc')
        self.assertIsNone(pp.kor_kravprov(self.repo, 'K2'))

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_kravprov_som_laser_en_saknad_fil_utanfor_delen(self):
        self.skriv_prov(innehall=PROV.replace("read('PROJEKT.md')", "read('saknas.md')"))
        ut = self.kor(underlag([delen(1, ['index.html'])], {1: ['K2']}))
        self.assertIn('saknas.md', self.fynd(ut, 'stopp', 'kravprov (474)')[0]['text'])
        ut = self.kor(underlag([delen(1, ['index.html', 'saknas.md'], ['saknas.md'])], {1: ['K2']}))
        self.assertEqual(self.fynd(ut, 'stopp', 'kravprov'), [])

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_fil_efter_en_rod_kontroll_ar_inget_stopp(self):
        self.skriv_prov(innehall=PROV.replace('assert.match(docs, /deltagare/);', "fs.existsSync('valfri.html');"))
        ut = self.kor(underlag([delen(1, ['index.html'])], {1: ['K2']}))
        self.assertEqual(self.fynd(ut, 'stopp', 'kravprov'), [])

    @unittest.skipUnless(shutil.which('node'), 'node saknas')
    def test_last_mapp_ar_inget_stopp_nar_delen_skriver_i_den(self):
        self.skriv('docs/a.md', 'x')
        self.skriv_prov(innehall="import test from 'node:test';\nimport assert from 'node:assert/strict';\n"
                        "import fs from 'node:fs';\n"
                        "test('a', () => assert.ok(fs.readdirSync('docs').includes('b.md')));\n")
        for sokvag, stopp in (('docs/b.md', 0), ('app.js', 1)):
            ut = self.kor(underlag([delen(1, [sokvag], [sokvag])], {1: ['K2']}))
            self.assertEqual(len(self.fynd(ut, 'stopp', 'kravprov')), stopp, sokvag)

    def test_krav_for_en_annan_text_racknas_inte(self):
        self.skriv(kpm.fil('K2'), '// krav gammalt\n' + PROV)
        ut = self.kor(underlag([delen(1, ['index.html'])], {1: ['K2']}))
        self.assertEqual(self.fynd(ut, 'stopp', 'kravprov'), [])

    def test_krav_utan_del_och_krav_i_verkligheten(self):
        ut = self.kor(underlag([delen(1, ['index.html'])], {1: ['K1']}))
        self.assertIn('K2 finns inte i någon del', self.fynd(ut, 'slut', 'kravtäckning')[0]['text'])
        self.assertTrue(any(f['text'].startswith('K2 mäts') for f in self.fynd(ut, 'risk', 'kravprov')))

    def test_vercelignore_utesluter_nya_sidor(self):
        self.skriv('.vercelignore', '# bara sidan\n/*\n!/index.html\n!/app.js\n')
        ut = self.kor(underlag([delen(1, ['app.js']), delen(2, ['pro.html', 'api/a.js', 'tests/a.test.js'],
                                                            ['pro.html', 'api/a.js', 'tests/a.test.js'])]))
        f, = self.fynd(ut, 'slut', 'publicering')
        self.assertEqual(f['delar'], [2])
        self.assertIn('api/a.js, pro.html. ', f['text'])
        self.assertIn('ingen ny plan kan rätta det', f['text'])

    def test_clean_urls(self):
        d = delen(1, ['om.html'], ['om.html'])
        self.assertIn('/om', self.fynd(self.kor(underlag([d])), 'slut', 'publicering')[0]['text'])
        self.skriv('vercel.json', '{"cleanUrls": true}')
        self.assertEqual(self.fynd(self.kor(underlag([d])), 'slut', 'publicering'), [])

    def test_k1_fel_i_koden_stoppar_tills_en_del_rattar_det(self):
        delar = [delen(1, ['app.js']), delen(2, ['index.html'], mal='Rätta målytor på sidan.'), delen(3, ['app.js'])]
        ut = self.kor(underlag(delar), k1=['målytor', 'metadata /', 'strategi data', 'sitemap.xml'])
        self.assertEqual([f['delar'] for f in self.fynd(ut, 'stopp', 'publiceringsgrinden')], [[1]])
        slut = ' '.join(f['text'] for f in self.fynd(ut, 'slut', 'publiceringsgrinden'))
        self.assertIn('sitemap.xml', slut)
        self.assertIn('strategi data', slut)
        self.assertEqual(len(self.fynd(self.kor(underlag(delar), k1=None), 'info', 'publiceringsgrinden')), 1)

    def test_ny_sida_utan_avsandare_stoppas_av_k1(self):
        # Hände 2026-12-22: ordern förbjöd avsändare och K1 krävde den, så delen kunde aldrig bli godkänd.
        def niva(*klart, sida='om.html'):
            ut = self.kor(underlag([delen(1, [sida], [sida], klart=klart)]))
            return [f['niva'] for f in ut['fynd'] if 'data-avsandare' in f['text']]
        self.assertEqual(niva('Ingen postadress hittas på; sidorna innehåller ingen avsändare än'), ['stopp'])
        self.assertEqual(niva('Sidorna byggs utan avsändaruppgifter'), ['stopp'])
        self.assertEqual(niva('Sidfoten visar avsändaren', 'Ingen avsändare i sidhuvudet'), ['risk'])
        for forbud in ('Sidorna byggs ej med avsändaruppgifter', 'Avsändaren visas inte'):
            self.assertEqual(niva(forbud), ['stopp'], forbud)
        for tillatet in ('Ingen avsändare hittas på', 'Avsändaren visas utan postadress', 'Ingen sida saknar avsändare',
                         'Sidfoten visar avsändaren men utan logotyp'):
            self.assertEqual(niva(tillatet), ['risk'], tillatet)
        self.assertEqual(niva('Sidan finns'), ['risk'])
        self.assertEqual(niva('Sidan finns', sida='app.js'), [])
        self.skriv('om.html', '<h1>Om</h1>')
        self.assertEqual(niva('Sidan ändras utan avsändare'), [])

    def test_sidan_raknas_bara_for_delen_som_skapar_den(self):
        d = [delen(1, ['om.html'], ['om.html']), delen(2, ['om.html'], klart=('Sidan har ingen avsändare',), beror=(1,))]
        ut = self.kor(underlag(d))
        self.assertEqual([f['delar'] for f in ut['fynd'] if 'data-avsandare' in f['text']], [[1]])

    def test_k1_som_inte_kan_koras(self):
        u = underlag([delen(1, ['app.js'])])
        ut = pp.provkor(u, self.repo, k1_fel=lambda *_: ValueError('x'))
        self.assertIn('K1 kan inte pröva', self.fynd(ut, 'stopp', 'publiceringsgrinden')[0]['text'])

    def test_k1_skiljer_startfel_fran_sidfel(self):
        u = {'projekt': {'slug': 'prov'}}
        for text, saknas in (('BrowserType.launch: Executable missing', True), ('Page.wait_for_function: Timeout', False)):
            with mock.patch.object(pp.k1, 'granska', side_effect=RuntimeError(text)):
                self.assertEqual(pp.kor_k1(u, self.repo) is None, saknas, text)

    def test_vercel_json_som_lista_faller_inte_rapporten(self):
        self.skriv('vercel.json', '[]')
        self.assertEqual(len(self.fynd(self.kor(underlag([delen(1, ['om.html'], ['om.html'])])), 'slut', 'publicering')), 1)

    def test_k1_testprojekt_tal_projektklassen(self):
        u = underlag([delen(1, ['app.js'])], projekt={'slug': 'prov', 'k1': {'projektklass': 'test'}})
        self.assertEqual(self.fynd(self.kor(u, k1=['projektklass eller skuggläge']), 'stopp', 'publicering'), [])
        u['projekt']['k1'] = {'projektklass': 'skarp'}
        self.assertEqual(len(self.fynd(self.kor(u, k1=['projektklass eller skuggläge']), 'stopp', 'publicering')), 1)

    def test_kallkontroll_av_monster_mappar_och_antaganden(self):
        self.skriv('src/a.js', '')
        for s, finns in (('src', 1), ('src/', 1), ('src/*.js', 1), ('lib/', 0), ('lib/*', 0)):
            u = underlag([delen(1, [s])])
            u['plan']['id'] = None
            self.assertEqual(self.fynd(self.kor(u), 'stopp', 'källkontrollen') == [], bool(finns), s)
        u = underlag([delen(1, ['app.js']) | {'antaganden': ['en fri text', 'borta.js']}])
        u['plan']['id'] = None
        self.assertTrue(self.fynd(self.kor(u), 'stopp', 'källkontrollen')[0]['text'].endswith('nya: borta.js'))

    def test_klara_delar_provas_inte_och_beroende_vantar(self):
        delar = [delen(1, ['app.js'], mal='Visa postadress på sidan.'), delen(2, ['app.js'], beror=[1]),
                 delen(3, ['app.js'], beror=[2])]
        self.assertEqual(self.kor(underlag(delar))['vantar'], {2: [1], 3: [2]})
        ut = self.kor(underlag(delar), klara=[1])
        self.assertEqual((self.fynd(ut, 'stopp', 'ägaruppgifter'), ut['vantar']), ([], {}))

    def test_sql_ar_en_select_och_tar_bara_uuid(self):
        i = '00000000-0000-0000-0000-000000000000'
        for s in (pp.sql(plan=i), pp.sql(uppdrag=i)):
            self.assertTrue(s.startswith('with kalla as ('))
            self.assertNotRegex(s, re.compile(r'\b(insert|update|delete|perform|alter|create|drop)\b|;', re.I))
        self.assertIn("'```json\\s*(\\{.*\\})\\s*```'", pp.sql(uppdrag=i))
        for daligt in ("x' or true --", '', i + "'"):
            with self.assertRaises(ValueError):
                pp.sql(plan=daligt)

    def test_tomt_underlag_ger_ett_tydligt_fel(self):
        u = self.repo / 'u.json'
        u.write_text('[]')
        ut = io.StringIO()
        with contextlib.redirect_stderr(ut), self.assertRaises(SystemExit):
            pp.main(['--underlag', str(u), '--repo', str(self.repo)])
        self.assertIn('underlaget är tomt', ut.getvalue())

    def test_rapporten_ar_ingen_grind(self):
        u = self.repo.parent / (self.repo.name + '.json')
        self.addCleanup(u.unlink, missing_ok=True)
        u.write_text(json.dumps([{'underlag': underlag([delen(1, ['app.js'], mal='Visa postadress på sidan.')],
                                                       projekt={})}]))
        subprocess.run(['git', '-C', str(self.repo), 'add', '-A'], check=True)
        ut = io.StringIO()
        with contextlib.redirect_stdout(ut):
            self.assertEqual(pp.main(['--underlag', str(u), '--repo', str(self.repo)]), 0)
        self.assertIn('## Stoppar bygget (1)', ut.getvalue())


if __name__ == '__main__':
    unittest.main()
