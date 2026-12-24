"""507: leveranskvittot prövar varje dels egna krav på delens sidor, och hela planen vid sista delen."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
NAMN = '507_provkrav_per_del.sql'
UPP = ROOT / 'supabase/migrations' / NAMN
NER = ROOT / 'supabase/rollback' / NAMN
MIG = UPP.read_text(encoding='utf-8')
ATER = NER.read_text(encoding='utf-8')


class Migration507(unittest.TestCase):
    def test_samma_byten_och_summor_i_bada_riktningarna(self):
        fore, = re.findall(r"md5\(def\) <> '(\w{32})'", MIG)
        efter, = re.findall(r"md5\(pg_get_functiondef\(fn\)\) <> '(\w{32})'", MIG)
        self.assertIn(f"md5(def) = '{efter}'", ATER)
        self.assertIn(f"md5(pg_get_functiondef(fn)) <> '{fore}'", ATER)
        byten = [re.sub(r'\s+', ' ', re.search(r'select \* from \(values(.*?)\)\s+v\(nr, fore, efter\)', s, re.S)[1])
                 for s in (MIG, ATER)]
        self.assertEqual(*byten)

    def test_bygger_pa_502(self):
        m502 = (ROOT / 'supabase/migrations/502_betalningskrav.sql').read_text(encoding='utf-8')
        fore, = re.findall(r"md5\(def\) <> '(\w{32})'", MIG)
        self.assertIn(f"md5(pg_get_functiondef(fn)) <> '{fore}'", m502)

    def test_inga_rader_eller_rattigheter(self):
        kod = re.sub(r'--[^\n]*', '', MIG).lower()
        self.assertNotRegex(kod, r'\b(grant|insert|delete|update|alter|truncate|drop)\b')
        nya = re.findall(r'create function public\.(\w+)\(', MIG)
        self.assertEqual(len(nya), 4)
        for namn in nya:
            self.assertRegex(MIG, rf'revoke all on function public\.{namn}\([a-z, \[\]]*\) '
                                  r'from public, anon, authenticated, service_role;')
            self.assertIn(f'drop function if exists public.{namn}(', ATER)

    def test_registrerad_med_ratt_summor_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/507.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (507, 'claude'))
        vantar = ROOT / 'supabase/migrations/vantar/507.json'
        if vantar.exists():
            text = json.loads(vantar.read_text(encoding='utf-8'))['driftordning']
            for fil in (UPP, NER):
                self.assertIn(hashlib.sha256(fil.read_bytes()).hexdigest(), text)
        self.assertIn('provkrav_per_del_507.sql', (ROOT / 'tests/db/flodesprov_437.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
