import copy
import hashlib
import json
import re
import unittest
import zipfile
from collections import Counter
from datetime import date

from cloud.kompetens import ROOT, KORT, ROLLER, torrprov, överlämning

PID = '00000000-0000-4000-8000-000000000001'
DAG = date(2026, 12, 14)


def provdata(namn, roll):
    k = KORT[namn]
    klass = 'granska' if roll in ('qa', 'saljchef', 'marknadschef') else 'skriva'
    return dict(goal=f'[TEXTLÄGE] [KLASS:{klass}] [ROLL:{roll} {PID}] Internt prov',
                projekt=PID, roll=roll, fas=k['faser'][0], uppdrag=k['uppdrag'],
                problem=k['problem'], mål=k['mål'], analysmandat=True, budget_ok=True,
                tokenutrymme=600, idag=DAG,
                underlag={s: dict(projekt=PID, referens='syntetisk', klass='observation',
                                  kontroll=str(DAG), giltig_till=str(DAG)) for s in k['källor']})


class Kompetens(unittest.TestCase):
    def test_arkiv(self):
        katalog = ROOT/'skills/import/bibliotek'
        index = json.loads((katalog/'index.json').read_text())
        namn = Counter()
        metoder = {}
        poster = set()
        with zipfile.ZipFile(katalog/'original.zip') as z:
            for källa, lib in index.items():
                self.assertEqual('MIT', lib['licens'])
                self.assertIn('LICENSE', lib['filer'])
                for path, rad in lib['filer'].items():
                    if rad['typ'] == 'utesluten':
                        continue
                    post = källa + '/' + path + '.txt'
                    poster.add(post)
                    b = z.read(post)
                    self.assertEqual(hashlib.sha256(b).hexdigest(), rad['sha256'])
                    self.assertIn(path.split('.')[-1], ['md', 'csv', 'LICENSE'])
                    if rad['typ'] == 'metod':
                        namn[rad['namn']] += 1
                        metoder[rad['id']] = rad['sha256']
            self.assertEqual(sorted(poster), sorted(z.namelist()))
        self.assertEqual(len(metoder), 125)
        for lista in ROLLER.values():
            for n in lista:
                self.assertEqual(namn[n], 1)
        for n, k in KORT.items():
            self.assertEqual(n, k['id'].split('/')[-1])
            self.assertEqual(k['original'], metoder[k['id']])

    def test_h7a(self):
        for n, k in KORT.items():
            for roll in k['roller']:
                for fas in k['faser']:
                    d = provdata(n, roll)
                    d['fas'] = fas
                    r = torrprov(**d)
                    self.assertFalse(r['operativ'])
                    self.assertEqual(r['namn'], n)
                    self.assertIn('finish_task', r['kontroll'])
                    self.assertIn('JSON', r['kontroll'])
                    self.assertNotIn('ZEUS CONTEXT', r['prov'])
                    self.assertEqual(r['prov'], r['kontroll'] + r['tillägg'])
                    self.assertTrue(r['tillägg'].endswith(k['text']))

    def test_gränser(self):
        d = provdata('conversion-tracking', 'qa')
        for fält, fel in dict(roll='pm', fas='drift', projekt=PID[:-1]+'2', uppdrag='köp',
                              problem='', mål='', budget_ok=None, analysmandat=1,
                              tokenutrymme=2, underlag={}, goal='x '+d['goal']).items():
            with self.assertRaises(ValueError):
                torrprov(**{**d, fält: fel})
        for fält, fel in dict(projekt='Y', klass='hypotes', referens='', kontroll='2026-12-15',
                              giltig_till='2026-12-13').items():
            test = copy.deepcopy(d)
            test['underlag']['trafik'][fält] = fel
            with self.assertRaises(ValueError):
                torrprov(**test)
        d['goal'] += ' [ROLL:pm ' + PID + ']'
        self.assertEqual(torrprov(**d)['namn'], 'conversion-tracking')

    def test_kedja(self):
        plan = [('pm', ['value-proposition'], []), ('qa', ['test-scenarios'], ['a'])]
        steg = [dict(id=i, roll=r, extern=False, fran=f, belagg=['X'],
                     leverans=n[0], granskningskrav='kontroll') for i, (r, n, f) in zip('ab', plan)]
        self.assertEqual(överlämning(steg, {'X'}, plan), 2)
        for fält, fel in dict(id='a', extern=True, fran=[], belagg=['Y'], roll='pm', leverans='').items():
            with self.assertRaises(ValueError):
                överlämning([steg[0], {**steg[1], fält: fel}], {'X'}, plan)

    def test_uppföljning(self):
        from scripts.kompetensrapport import rapport, version
        namn = 'conversion-tracking'
        rad = dict(roll='qa', projekt=PID, kort=namn, version=version(KORT[namn]),
                   kvitto='1', utfall='fel')
        r = rapport(DAG)
        self.assertIsNone(r['avstämda_utfall'])
        self.assertIsNone(r['bibliotek']['pm']['ändrad'])
        self.assertEqual(len(r['roller']), 18)
        for v in r['roller'].values():
            self.assertIn('id="'+v['luckor'].split('#')[1]+'"',
                          (ROOT/'docs/zeus/KOMPETENSMATRIS.md').read_text())
        for fel in (dict(projekt='Y'), dict(version='gammal'), dict(kvitto='1')):
            with self.assertRaises(ValueError):
                rapport(DAG, projekt=PID, utfall=[rad, dict(rad, kvitto='2') | fel])
        for klass in ('fel', 'utan_nytta'):
            r = rapport(date(2027, 4, 1), {'pm': 'a'*40}, PID,
                        [dict(rad, kvitto=i, utfall=klass, dyrare=True) for i in ('1', '2')])
            self.assertTrue(r['bibliotek']['pm']['ändrad'])
            self.assertTrue(r['omgranskning'])
            self.assertIn('qa/'+namn, r['förslag'])
            self.assertFalse(r['aktiverade_här'])

    def test_okanda_kort_ger_kontrollerat_fel(self):
        from scripts.kompetensrapport import rapport
        steg = [dict(id='a', roll='pm', extern=False, fran=[], belagg=['X'],
                     leverans='okant-kort', granskningskrav='kontroll')]
        with self.assertRaisesRegex(ValueError, 'ogiltig överlämning'):
            överlämning(steg, {'X'}, [('pm', ['okant-kort'], [])])
        with self.assertRaisesRegex(ValueError, 'ogiltigt eller upprepat kvitto'):
            rapport(DAG, projekt=PID, utfall=[dict(projekt=PID, roll='qa', kort='okant-kort')])

    def test_beroenden_ar_ordningsoberoende_men_obligatoriska(self):
        plan = [('pm', ['value-proposition'], []), ('qa', ['test-scenarios'], ['a']),
                ('pm', ['value-proposition'], ['a', 'b'])]
        steg = [dict(id=i, roll=r, extern=False, fran=f, belagg=['X'],
                     leverans=n[0], granskningskrav='kontroll') for i, (r, n, f) in zip('abc', plan)]
        steg[-1]['fran'] = ['b', 'a']
        self.assertEqual(överlämning(steg, {'X'}, plan), 3)
        del steg[-1]['fran']
        with self.assertRaisesRegex(ValueError, 'ogiltig överlämning'):
            överlämning(steg, {'X'}, plan)

    def test_pakethuvud_415_417_452_458(self):
        def paket(nr, namn):
            sql = next((ROOT/'supabase/migrations').glob(f'{nr}_*.sql')).read_text()
            kropp = sql.split('function public.' + namn + '()', 1)[1].split('$$')[1]
            return ''.join(re.findall(r"'([^']*)'", kropp))

        docs = ROOT/'docs/zeus/roller'
        support = (docs/'supportagent.md').read_text() + '\n' + (docs/'_gemensamt.md').read_text()
        fall = [
                ('qa', 'granska', 'conversion-tracking', paket(415, 'zeus_qa_rollpaket_415')),
                ('qa', 'granska', 'conversion-tracking', paket(452, 'zeus_qa_rollpaket_415')),
                ('qa', 'granska', 'conversion-tracking', paket(541, 'zeus_qa_rollpaket_415')),
                ('supportagent', 'skriva', 'job-stories', support),
                ('pm', 'skriva', 'beachhead-segment', paket(452, 'zeus_produktforslag_rollpaket_433')),
        ]
        # 458 levereras i en separat PR. På kombinerad bas prövas även dess rollpaket.
        if (ROOT/'supabase/migrations/458_kommersiell_analys.sql').is_file():
            fall.append(('pm', 'skriva', 'beachhead-segment', paket(458, 'zeus_produktforslag_rollpaket_433')))
        for roll, klass, n, kontrakt in fall:
            self.assertTrue(10 <= len(kontrakt) <= 6000)
            sha = hashlib.sha256(kontrakt.encode()).hexdigest()
            d = provdata(n, roll)
            self.assertIn(f'[KLASS:{klass}]', d['goal'])
            d['goal'] = (d['goal'].removesuffix('Internt prov') +
                         f'Rollpaket (styrkontrakt, sha256 {sha}):\n{kontrakt}\n\n' +
                         'Prova med fryst underlag utan extern aktivitet.')
            r = torrprov(**d)
            self.assertTrue(r['prov'].startswith(d['goal']))
            self.assertIn('finish_task', r['prov'])
