"""Facit och domare för simuleringen av Zeus lärande (docs/zeus/LARPROV.md)."""
import json
import shutil
import unittest

from scripts.larprov import domare, facit

LAST = '5cfd7b46ca416ad2a294b087aee26145918b7ded05df45aa545baa7126d06f54'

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


@unittest.skipUnless(domare.pgbin() and shutil.which('psql') and shutil.which('unshare'), 'kräver PostgreSQL lokalt')
class Domare(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cm = domare.databas()
        cls.kor = staticmethod(cls.cm.__enter__())
        cls.addClassCleanup(cls.cm.__exit__, None, None, None)
        cls.alla = {u['id']: u for u in facit.uppgifter()}

    def doma(self, u, filer):
        return domare.doma(u, filer, self.kor)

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
