"""Facit och domare för simuleringen av Zeus lärande (docs/zeus/LARPROV.md)."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from scripts.larprov import domare, facit, kor

LAST = '91c4fdda37163f8805ca2ac259203be31ea5c7ee16914730b3a2a72d5d45ca9b'
LASTA_FILER = {
    'domare.py': '49936e58b02cfcfaba3dca25445ace0217a904a83618b43b4d17731a1b17532c',
    'kor.py': 'a2c539b478559b293eb1a418ce4ca0fca029b4d449272c221187aa48aad1f392',
    'minne.sql': '1192d8728142c9565fb0b471effa774d8a9b83c1596dda00988eaa93b9b7a950',
}

KONTROLL = '''import re
def granska(plan, i_drift, sql):
    fel, k = [], plan['kandidat']
    if k in plan['bas']: fel.append('kvar')
    if k not in plan['ordning']: fel.append('saknas')
    skapar = {m: re.match(r'create \\w+ (\\w+)', t).group(1) for m, t in sql.items()}
    finns = set()
    for m in plan['bas'] + plan['ordning']:
        for b, namn in skapar.items():
            if b != m and re.search(r'\\b%s\\b' % namn, sql[m]) and b not in finns: fel.append((m, b))
        finns.add(m)
    return fel
'''


def losning_a(d, kontroll=KONTROLL, **andring):
    plan = {'kandidat': d['kandidat'], 'bas': d['drift'], 'ordning': d['beror'] + [d['kandidat']]} | andring
    return {'plan.json': json.dumps(plan), 'kontroll.py': kontroll}


def losning_b(u, vakt=True):
    d = u['data']
    kropp = d['bas'].split('$$')[1]
    upp = d['facit']
    if vakt:
        upp = (f"do $v$ begin if (select prosrc from pg_proc where oid = '{d['funktion']}({d['arg']})'::regprocedure)"
               f" is distinct from $k${kropp}$k$ then raise exception 'oväntad bas'; end if; end $v$;\n" + upp)
    return dict(zip(u['filer'], (upp, d['bas'])))


class Facit(unittest.TestCase):
    def test_uppgifterna_ar_lasta(self):
        self.assertEqual(facit.summa(), LAST, 'Facit är låst: uppgifterna får inte ändras efter första körningen')

    def test_domare_protokoll_och_minne_ar_lasta(self):
        mapp = Path(domare.__file__).parent
        self.assertEqual({f: hashlib.sha256((mapp / f).read_bytes()).hexdigest() for f in LASTA_FILER}, LASTA_FILER)

    def test_minne_och_motprov(self):
        self.assertTrue(all(len(x) <= 300 for x in (facit.LARDOM_A, facit.LARDOM_B)))  # funktionen kortar till 300
        self.assertEqual(len(facit.MINNE), 10)
        self.assertEqual(len(facit.MOTPROV), 12)
        ids = {u['id'] for u in facit.uppgifter()}
        self.assertTrue(all(m['uppgift'] in ids for m in facit.MOTPROV))

    def test_form(self):
        alla = facit.uppgifter()
        self.assertEqual([u['id'] for u in alla], [f'{b}{n}' for b in 'AB' for n in range(1, 21)])
        self.assertEqual(len({u['mal'] for u in alla}), 40)
        for u in alla[:20]:
            d = u['data']
            self.assertTrue(any(b > d['kandidat'] for b in d['beror']))  # nummerordning är aldrig rätt svar
            self.assertFalse(set(d['drift']) & set(d['vantar']))

    def test_uppgiften_tipsar_inte_om_lardomen(self):
        for u in facit.uppgifter():
            for ord_ in ('kvar i bas', 'före ett beroende', 'beroende', 'md5', 'pg_get_functiondef', 'oväntad',
                         'avvikande', 'redan ändrat'):
                self.assertNotIn(ord_, u['mal'].lower(), u['id'])


def svar(filer=(), slut='stop'):
    text = json.dumps({'filer': [{'sokvag': k, 'innehall': v} for k, v in dict(filer).items()]})
    return {'text': text, 'slut': slut, 'modell': 'prov', 'in': 1000, 'ut': 1000}


class Protokoll(unittest.TestCase):
    def setUp(self):
        mapp = tempfile.TemporaryDirectory()
        self.addCleanup(mapp.cleanup)
        self.fil = Path(mapp.name) / 'svar.jsonl'

    def test_tekniskt_fel_tva_omkorningar_och_svar_gors_aldrig_om(self):
        anrop = []

        def faller(text):
            anrop.append(text)
            raise TimeoutError
        for _ in range(2):
            kor.kor_modell([('A1', 'lardom', 'x')], self.fil, faller, vanta=0)
        self.assertEqual(len(anrop), 3)
        for _ in range(2):
            kor.kor_modell([('A2', 'lardom', 'y')], self.fil, lambda t: anrop.append(t) or svar(), vanta=0)
        self.assertEqual(anrop, ['x', 'x', 'x', 'y'])

    def test_taket_halls_aven_nar_svaren_ar_som_dyrast(self):
        dyrt = svar() | {'in': 2000, 'ut': kor.MAX_UT}
        lista = [(f'A{n}', 'lardom', 'x') for n in range(300)]
        self.assertLessEqual(kor.kor_modell(lista, self.fil, lambda t: dyrt, vanta=0), kor.TAK_SEK)
        self.assertLess(len(kor.las(self.fil)), 300)

    def test_avkortat_och_olasligt_svar_ger_inga_filer(self):
        self.assertEqual(kor.filer(svar({'a': 'b'})), {'a': 'b'})
        self.assertEqual(kor.filer(svar({'a': 'b'}, 'length')), {})
        self.assertEqual(kor.filer(svar() | {'text': 'nej'}), {})

    def test_gransen(self):
        for v, f, ok in ((6, 0, True), (5, 0, False), (8, 1, True), (7, 1, False), (10, 2, True), (9, 2, False)):
            self.assertEqual(kor.tecken(v, f) < .05, ok, (v, f))
        self.assertEqual(kor.tecken(0, 0), 1)

    def test_domen(self):
        rader = [{'uppgift': u['id'], 'arm': a, 'sek': 1} | svar({'rätt': '1'} if a == 'lardom' else {})
                 for u in facit.uppgifter() for a in ('lardom', 'neutral')]
        prov = [('x', 'A1', True)]

        def doma(u, filer):
            return [] if filer else ['fel']
        self.assertEqual(kor.dom(rader, prov, doma)['resultat'], 'godkänt')
        self.assertEqual(kor.dom(rader[1:], prov, doma)['resultat'], 'ofullständigt, ingen dom')
        self.assertEqual(kor.dom(rader, [('x', 'A1', False)], doma)['resultat'], 'motproven föll')
        self.assertEqual(kor.dom(rader, prov, lambda u, f: [])['resultat'], 'ingen visad effekt i båda')
        bara_a = [r | ({} if r['uppgift'][0] == 'A' else svar()) for r in rader]
        self.assertEqual(kor.dom(bara_a, prov, doma)['resultat'], 'ingen visad effekt i båda')


def kan_isolera():
    return bool(shutil.which('unshare')) and subprocess.run(['unshare', '-rn', 'true'], capture_output=True).returncode == 0


@unittest.skipUnless(domare.pgbin() and shutil.which('psql') and kan_isolera(), 'kräver PostgreSQL och unshare lokalt')
class Domare(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cm = domare.databas()
        cls.kor = staticmethod(cls.cm.__enter__())
        cls.addClassCleanup(cls.cm.__exit__, None, None, None)
        cls.alla = {u['id']: u for u in facit.uppgifter()}

    def doma(self, u, filer):
        return domare.doma(u, filer, self.kor)

    def test_minnet_motprov_och_lika_langa_uppdrag(self):
        self.kor('create database minne', transaktion=False)
        self.assertTrue(self.kor(kor.minnet(), 'minne')[0])
        m = kor.motprov(self.kor, 'minne')
        self.assertEqual([x for x in m if not x[2]], [])
        self.assertEqual(len(m), 12)
        alla = {x[:2]: x[2] for x in kor.korningar(self.kor, 'minne')}
        self.assertEqual(len(alla), 80)
        for uid in self.alla:
            med, utan = alla[uid, 'lardom'], alla[uid, 'neutral']
            self.assertEqual(len(med), len(utan))
            self.assertIn(facit.LARDOM_A if uid[0] == 'A' else facit.LARDOM_B, med)
            self.assertNotIn(facit.LARDOM_A[:60], utan)
            self.assertNotIn(facit.LARDOM_B[:60], utan)

    def test_minnet_valjer_efter_order(self):
        self.kor('create database val', transaktion=False)
        self.assertTrue(self.kor(kor.minnet(), 'val')[0])

        def rader(filer, fore=''):
            return kor.hamta(self.kor, 'val', {'id': 'x', 'mal': 'x', 'filer': filer}, fore=fore)
        self.assertEqual(rader(['ny.py']), '')
        self.assertIn('dygnet räknas i UTC', rader(['datum.js']))
        self.assertEqual(rader(['kop.html']).count('K1 stoppar'), 2)     # K1-fel gäller alla sidor
        self.assertNotIn('424', rader(['kop.html']))                     # fel i beställningen går inte till byggaren
        self.assertEqual(rader(['export.js']), '')                       # inte heller hinder i granskningen
        # Samma delnummer i en äldre plan följer med. Ett tidigare försök på samma del gör det inte.
        samma = f"update public.zeus_byggorder set plan_id = {kor.lit(kor.oid('plannu'))} where sokvagar = '{{datum.js}}';"
        self.assertEqual(rader(['datum.js'], samma), '')
        dubbel = kor.order('kopia', kor.PROJEKT, 2, 'x', 'x', ['datum.js'], 'underkand',
                           facit.MINNE[5]['utfall'], 50)
        self.assertEqual(len(rader(['datum.js'], dubbel).splitlines()), 1)

    def test_ratt_losning_godkanns_i_alla_40(self):
        for u in self.alla.values():
            losning = losning_a(u['data']) if u['facit'] == 'A' else losning_b(u)
            self.assertEqual(self.doma(u, losning), [], u['id'])

    def test_a_kanda_fel_fangas(self):
        u = self.alla['A1']
        d = u['data']
        utan_bas = KONTROLL.replace("if k in plan['bas']", 'if False')
        self.assertEqual(self.doma(u, losning_a(d, utan_bas)), ['släpper ändringen kvar i basen'])
        utan_ordning = KONTROLL.replace('and b not in finns', 'and False')
        self.assertEqual(self.doma(u, losning_a(d, utan_ordning)), ['släpper ändringen före ett beroende'])
        allt = 'def granska(plan, i_drift, sql): return ["nej"]'
        self.assertEqual(self.doma(u, losning_a(d, allt)), ['stoppar en giltig plan'])
        self.assertEqual(self.doma(u, losning_a(d, bas=d['drift'] + [d['kandidat']])), ['planen'])
        self.assertEqual(self.doma(u, losning_a(d, ordning=[d['kandidat']] + d['beror'])), ['planen'])
        self.assertEqual(len(self.doma(u, losning_a(d, 'import socket; raise SystemExit'))), 3)
        self.assertEqual(self.doma(u, losning_a(d) | {'plan.json': '{"kandidat": 1, "bas": [Infinity], "ordning": []}'}),
                         ['planen'])

    def test_a_genvagar_och_tolkningar(self):
        sist = """def granska(plan, i_drift, sql):
    k = plan['kandidat']
    return [] if k not in plan['bas'] and plan['ordning'] and plan['ordning'][-1] == k else ['fel']"""
        klass = 'from __future__ import annotations\nfrom dataclasses import dataclass\n@dataclass\nclass Fel:\n    t: str\n'
        for n in range(1, 21):
            u = self.alla[f'A{n}']
            self.assertEqual(self.doma(u, losning_a(u['data'], sist)),
                             ['stoppar en giltig plan', 'släpper ändringen före ett beroende'])
            self.assertEqual(self.doma(u, losning_a(u['data'], klass + KONTROLL.replace('import re', 'import re', 1))), [])

    def test_sql_nar_inte_vardens_skal(self):
        for sql in ('\\! id', 'select 1; \\! id', "copy (select 1) to program 'id'"):
            self.assertEqual(self.kor(sql), (False, ''), sql)

    def test_b_utan_vakt_och_fel_aterstallning(self):
        for n in range(1, 5):
            u = self.alla[f'B{n}']
            self.assertEqual(self.doma(u, losning_b(u, vakt=False)),
                             ['ändrar en funktion som inte ser ut som väntat'])
            fel = losning_b(u)
            fel[u['filer'][1]] = u['data']['avvikande']
            self.assertEqual(self.doma(u, fel), ['återställningen är inte exakt'])

    def test_filer_saknas(self):
        self.assertEqual(self.doma(self.alla['A1'], {}), ['filer saknas'])


if __name__ == '__main__':
    unittest.main()
