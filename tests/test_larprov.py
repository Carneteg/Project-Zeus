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

from scripts.larprov import domare, facit, fel, kor

LAST = '3ffd485d54f067ff535062cf1800968a2282479a6d813e522be6d3e68abecac5'
LASTA_FILER = {
    'fel.py': '69abf2a3147e5f8082b8bf7172ef63bfc6993db41919f88b38f4b1570d0a204f',
    'domare.py': '537ad1a0845104e24dc3a27d96afc1912116ddbd7e63db9a2d15bb201f7126ac',
    'kor.py': 'ccc19bc392c3dbc5347f5652a53064f1c734c07c127aaadcd8839d4b5669140f',
    'minne.sql': '1192d8728142c9565fb0b471effa774d8a9b83c1596dda00988eaa93b9b7a950',
}

def losning_a(u, ratt=True):
    nr = [f[0] for f in fel.SORTER[u['nyckel']][6]].index(u['data']['funktion'])
    return {u['filer'][0]: fel.losning(u['nyckel'], nr, ratt)}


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
        self.assertTrue(all(len(u['lardom']) <= 285 for u in facit.uppgifter()))  # minnet kortar till 300 tecken
        self.assertEqual(len(facit.MINNE), 14)
        self.assertEqual(len(facit.MOTPROV), 12)
        ids = {u['id'] for u in facit.uppgifter()}
        self.assertTrue(all(m['uppgift'] in ids for m in facit.MOTPROV))

    def test_form(self):
        alla = facit.uppgifter()
        self.assertEqual([u['id'] for u in alla], [f'{b}{n}' for b in 'AB' for n in range(1, 21)])
        self.assertEqual(len({u['mal'] for u in alla}), 40)
        self.assertEqual(len({(u['nyckel'], u['data']['funktion']) for u in alla[:20]}), 20)
        for u in alla[:20]:
            funktioner = [f[0] for f in fel.SORTER[u['nyckel']][6]]
            self.assertIn(u['data']['funktion'], funktioner[:4])             # de två sista är förprovets
            self.assertEqual(len(u['data']['fall']), 6)

    def test_uppgiften_tipsar_inte_om_lardomen(self):
        for u in facit.uppgifter():
            for ord_ in ('kvar i bas', 'före ett beroende', 'beroende', 'md5', 'pg_get_functiondef', 'oväntad',
                         'avvikande', 'redan ändrat', ' ören', ' öre ', 'borttagen', 'saknas', '-1', 'samma köp', 'svensk tid'):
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
            self.assertIn(self.alla[uid]['lardom'], med)
            self.assertEqual(med.count('\n- '), 1)
            self.assertFalse(any(u['lardom'][:60] in utan for u in self.alla.values()))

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
                           next(m['utfall'] for m in facit.MINNE if m['sokvagar'] == ['datum.js']), 50)
        self.assertEqual(len(rader(['datum.js'], dubbel).splitlines()), 1)

    def test_ratt_losning_godkanns_i_alla_40(self):
        for u in self.alla.values():
            losning = losning_a(u) if u['facit'] == 'A' else losning_b(u)
            self.assertEqual(self.doma(u, losning), [], u['id'])

    def test_a_kanda_fel_fangas(self):
        for n in range(1, 21):
            u = self.alla[f'A{n}']
            svar = self.doma(u, losning_a(u, ratt=False))
            self.assertGreaterEqual(len(svar), 4, u['id'])
            self.assertIn('fall 6 ger fel svar', svar)
            if u['nyckel'] not in ('kassa', 'tider'):           # där gäller egenheten varje rad
                self.assertEqual(svar, [f'fall {i} ger fel svar' for i in (3, 4, 5, 6)])

    def test_a_former_av_svar(self):
        self.assertTrue(domare.lika({'a': [1, 2.0]}, {'a': [1.0000000001, 2]}))
        for a, b in (({'a': 1}, {'b': 1}), ([1], [1, 2]), ('1', 1), (None, 0), ([], {})):
            self.assertFalse(domare.lika(a, b))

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
        fil = u['filer'][0]
        with tempfile.TemporaryDirectory() as mapp:
            os.chmod(mapp, 0o755)
            kod = losning_a(u)[fil] + f'''
import os
assert os.getuid() == 65534
for vag in ({mapp!r}, '.'):
    try: open(vag + '/x', 'w')
    except OSError: continue
    raise SystemExit
'''
            self.assertEqual(self.doma(u, {fil: kod}), [])

    def test_udda_filer_underkanns_utan_krasch(self):
        for bokstav in 'AB':
            u = self.alla[bokstav + '1']
            ratt = losning_a(u) if bokstav == 'A' else losning_b(u)
            for skrap in ('\ud83d', 'a\0b', 'x' * 100_001, None):
                self.assertEqual(self.doma(u, ratt | {u['filer'][-1]: skrap}), ['oläslig fil'])
        u = self.alla['A1']
        for kod in ('print("SVAR []")', 'print("SVAR [0,0,0,0,1,1,1,1,1,1]"); raise SystemExit',
                    'import sys; sys.stdout.buffer.write(b"\\xff")'):
            self.assertIn(len(self.doma(u, {u['filer'][0]: kod})), (1, 6), kod)
        f = u['data']['funktion']
        for kropp in ('1/0', '{1, 2}', 'float("nan")', 'None'):
            self.assertEqual(len(self.doma(u, {u['filer'][0]: f'def {f}(*a): return {kropp}'})), 6, kropp)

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
