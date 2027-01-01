"""Facit och domare för simuleringen av Zeus lärande (docs/zeus/LARPROV.md)."""
import hashlib
import http.client
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
import urllib.error

from scripts.larprov import domare, facit, kor

LAST = '85c753771dff6989a6448921096e3088588a561d27f9646bffd2de7791ed24b3'
LASTA_FILER = {
    'domare.py': '72bb04370770d6e93adc0e9282f84c189fb53d85fda7c5e4889d1b59e7ed8094',
    'kor.py': '05f221aa9d8823639a41910b1a08628625f90bd78420316e64ef98ca871852a5',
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

    def kor(self, lista, anrop):
        return kor.kor_modell(lista, self.fil, anrop, vanta=0)

    def rader(self):
        return list(kor.las(self.fil).values())

    def test_tekniskt_fel_tva_omkorningar_och_svar_gors_aldrig_om(self):
        anrop = []
        for fel in (TimeoutError(), http.client.IncompleteRead(b''), AttributeError(),
                    urllib.error.HTTPError('', 503, '', {}, None)):
            anrop.clear()
            uid = type(fel).__name__

            def faller(text, fel=fel):
                anrop.append(text)
                raise fel
            for _ in range(2):
                self.kor([(uid, 'lardom', 'x')], faller)
            self.assertEqual(len(anrop), 3, uid)
            self.assertTrue(all(r['sek'] == kor.varst('x') for r in self.rader()))   # kan ha kostat
        anrop.clear()
        for _ in range(2):
            self.kor([('A2', 'lardom', 'y')], lambda t: anrop.append(t) or svar())
        self.assertEqual(anrop, ['y'])

    def test_nekat_anrop_stoppar_allt_utan_att_rakna_forsok(self):
        def nekar(text):
            raise urllib.error.HTTPError('', 401, '', {}, None)
        for _ in range(4):
            sek, stoppad = self.kor([('A1', 'lardom', 'x'), ('A2', 'lardom', 'x')], nekar)
            self.assertEqual((sek, stoppad), (0, True))
        self.assertFalse(self.kor([('A1', 'lardom', 'x')], lambda t: svar())[1])
        self.assertEqual(sum('text' in r for r in self.rader()), 1)

    def test_trangsel_vantar_och_fortsatter(self):
        kvar = [1, 1, 1, 1]

        def trangt(text):
            if kvar:
                kvar.pop()
                raise urllib.error.HTTPError('', 429, '', {}, None)
            return svar()
        self.assertFalse(self.kor([('A1', 'lardom', 'x')], trangt)[1])
        self.assertEqual(sum('text' in r for r in self.rader()), 1)

    def test_avbruten_process_raknas_som_forsok_till_hogsta_kostnad(self):
        self.kor([('A1', 'lardom', 'x')], lambda t: svar())
        start = self.fil.read_text().splitlines()[0]
        self.fil.write_text(start + '\n')
        self.assertEqual(kor.kostnad(kor.las(self.fil)), kor.varst('x'))
        self.kor([('A1', 'lardom', 'x')], lambda t: svar())
        self.assertEqual(len(self.rader()), 2)

    def test_dubbla_svar_fel_version_och_samtidig_korning_stoppar(self):
        self.kor([('A1', 'lardom', 'x')], lambda t: svar())
        text = self.fil.read_text()
        for innehall, fel in ((text + text.replace('lardom 1', 'lardom 2'), 'två svar'), (text + text, 'för mycket'),
                              (text.replace(kor.version(), 'x'), 'annan version')):
            self.fil.write_text(innehall)
            with self.assertRaisesRegex(SystemExit, fel):
                kor.las(self.fil)
        self.fil.write_text('')

        def under(t):
            with self.assertRaisesRegex(SystemExit, 'pågår'):
                self.kor([], None)
            return svar()
        self.kor([('A1', 'lardom', 'x')], under)
        self.assertEqual(sum('text' in r for r in self.rader()), 1)

    def test_taket_halls_aven_nar_svaren_ar_som_dyrast(self):
        dyrt = svar() | {'in': 2000, 'ut': kor.MAX_UT}
        lista = [(f'A{n}', 'lardom', 'x') for n in range(300)]
        self.assertLessEqual(self.kor(lista, lambda t: dyrt)[0], kor.TAK_SEK)
        self.assertLess(len(self.rader()), 300)

    def test_natfel_fore_leverantoren_ar_inget_forsok(self):
        def fel(orsak):
            def anrop(text):
                raise urllib.error.URLError(orsak)
            return anrop
        lista = [('A1', 'lardom', 'x')]
        for orsak in ('Tunnel connection failed: 403 Forbidden', 'Tunnel connection failed: 407 x',
                      'Tunnel connection failed: 503 x', 'Tunnel connection failed: 429 x',
                      ConnectionRefusedError(), socket.gaierror()):
            self.assertEqual(self.kor(lista, fel(orsak if isinstance(orsak, Exception) else OSError(orsak))), (0, True))
        self.assertEqual(self.kor(lista, fel(TimeoutError())), (3 * kor.varst('x'), False))   # kan ha kommit fram

    def test_svar_med_udda_tecken_gar_att_lasa_igen(self):
        self.kor([('A1', 'lardom', 'x')], lambda t: svar() | {'text': 'a\u2028b\x85c\ud83d'})
        self.assertEqual(self.rader()[0]['text'], 'a\u2028b\x85c\ud83d')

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

        def dom(rader, prov, doma):
            return kor.dom(dict(enumerate(rader)), prov, doma)
        self.assertEqual(dom(rader, prov, doma)['resultat'], 'godkänt')
        self.assertEqual(dom(rader[1:], prov, doma)['resultat'], 'ofullständigt, ingen dom')
        self.assertNotIn('A', dom(rader[1:], prov, doma))
        self.assertEqual(dom(rader, [('x', 'A1', False)], doma)['resultat'], 'motproven föll')
        self.assertEqual(dom(rader, prov, lambda u, f: [])['resultat'], 'ingen visad effekt i båda')
        bara_a = [r | ({} if r['uppgift'][0] == 'A' else svar()) for r in rader]
        self.assertEqual(dom(bara_a, prov, doma)['resultat'], 'ingen visad effekt i båda')


PG = domare.pgbin() and shutil.which('psql')


@unittest.skipUnless(PG and os.geteuid() != 0 and shutil.which('sudo')
                     and subprocess.run(['sudo', '-n', 'true'], capture_output=True).returncode == 0,
                     'kör som root, eller kräver PostgreSQL och sudo utan lösenord')
class DomareSomRoot(unittest.TestCase):
    """Domen körs som root (LARPROV.md). GitHubs maskiner kör proven som en vanlig användare."""

    def test_domarens_prov_som_root(self):
        r = subprocess.run(['sudo', '-n', 'env', 'PYTHONDONTWRITEBYTECODE=1', sys.executable, '-m', 'unittest',
                            'tests.test_larprov.Domare'], cwd=Path(__file__).resolve().parents[1],
                           capture_output=True, text=True, timeout=300)
        self.assertEqual(r.returncode, 0, r.stderr[-3000:])
        self.assertNotIn('skipped', r.stderr)


@unittest.skipUnless(PG and os.geteuid() == 0, 'domen körs som root med PostgreSQL')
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

    def test_byggarens_sql_nar_inte_vardens_skal(self):
        gomd = "do $$ begin execute 'copy (select 1) to pro' || 'gram ''id'''; end $$"
        with domare.ny_db(self.kor, 'skal') as k:
            for sql in ('\\! id', 'select 1; \\! id', 'select 1 \\g |id', "copy (select 1) to program 'id'",
                        "copy (select 1) to /* ; */ program 'id'", gomd, "copy (select 1) to '/tmp/x'",
                        'set role postgres'):
                self.assertFalse(k(sql)[0], sql)
            self.assertEqual(k("select regexp_replace('a  b', '\\s+', '_')"), (True, 'a_b'))

    def test_kontrollen_kor_utan_rattigheter(self):
        u = self.alla['A1']
        with tempfile.TemporaryDirectory() as mapp:
            os.chmod(mapp, 0o755)
            kod = KONTROLL + f'''
import os
assert os.getuid() == 65534
for vag in ({mapp!r}, '.'):
    try: open(vag + '/x', 'w')
    except OSError: continue
    raise SystemExit
'''
            self.assertEqual(self.doma(u, losning_a(u['data'], kod)), [])

    def test_udda_filer_underkanns_utan_krasch(self):
        for bokstav in 'AB':
            u = self.alla[bokstav + '1']
            ratt = losning_a(u['data']) if bokstav == 'A' else losning_b(u)
            for skrap in ('\ud83d', 'a\0b', 'x' * 100_001, None):
                self.assertEqual(self.doma(u, ratt | {u['filer'][1]: skrap}), ['oläslig fil'])
        u = self.alla['A1']
        for kod in ('print("SVAR []")', 'print("SVAR [0,0,0,0,1,1,1,1,1,1]"); raise SystemExit',
                    'import sys; sys.stdout.buffer.write(b"\\xff")'):
            self.assertEqual(len(self.doma(u, losning_a(u['data'], kod))), 3, kod)
        for plan in ('[]', 'null', '{"kandidat": 1, "bas": 3, "ordning": [' + '9' * 5000 + ']}'):
            self.assertIn('planen', self.doma(u, losning_a(u['data']) | {'plan.json': plan}))

    def test_extra_filer_och_teckenkodning_stor_inte(self):
        u = self.alla['B1']
        self.assertEqual(self.doma(u, {'docs/x_upp.sql': 'a\0'} | losning_b(u)), [])
        sql = "set client_encoding = 'latin1'; do $$ begin raise exception 'åäö'; end $$"
        self.assertEqual(len(self.doma(u, losning_b(u) | {u['filer'][0]: sql})), 1)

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
