"""503: mandatprovet (334) får det mätkontrakt som 466 kräver. Bara provets fixturer ändras."""
import difflib
import json
from pathlib import Path
import re
import unittest

from tests.db import x7_lage

ROOT = Path(__file__).resolve().parents[1]
NAMN = '503_provfixturer_matkontrakt.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
FORE, EFTER = '099f3f013e8f4cd27e71d31149f304f5', '71552757725d6a4aa3d2c8ff595de397'


def kropp(sql):
    return re.search(r'\$p503\$(.*?)\$p503\$', sql, re.S).group(1)


class Provfixturer503(unittest.TestCase):
    def test_bara_mandatprovet_byts_och_kallan_ar_last(self):
        for sql, fran, till in ((MIG, FORE, EFTER), (ATER, EFTER, FORE)):
            self.assertEqual(re.findall(r"perform pg_temp\.byt_503\('([^']+)', '(\w+)', '(\w+)'", sql),
                             [('zeus_selftest_mandat_tillagg_334()', fran, till)])
            self.assertIn('okänd källa för', sql)

    def test_bara_fixturer_skiljer_mot_aterstallningen(self):
        """Inget prov, ingen jämförelse och inget felmeddelande får ändras; bara klass och mandatets mätkolumner."""
        andrade = [r[1:].strip() for r in difflib.ndiff(kropp(ATER).splitlines(), kropp(MIG).splitlines())
                   if r[0] in '+-']
        self.assertTrue(andrade)
        for rad in andrade:
            self.assertRegex(rad, r"^(-- 503: |update board_projects set projektklass = 'intakt' where id = pid2?;$"
                                  r"|budget_verktyg_sek, budget_annonser_sek, |values \(pid2?, ide, )")

    def test_installeras_efter_466(self):
        ordning = [Path(f).name[:3] for f in x7_lage.ordning(str(ROOT)) if f != '-']
        self.assertGreater(ordning.index('503'), ordning.index('466'))

    def test_registrerad_och_provad(self):
        vantar = json.loads((ROOT / 'supabase/migrations/vantar/503.json').read_text(encoding='utf-8'))
        self.assertTrue(vantar['driftordning'].startswith('Ej i drift. Kräver 334 och 466.'))
        self.assertIn('provfixturer_503.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
