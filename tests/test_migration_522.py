"""522: Zeus känner igen provarens stopp i omstarten och i frågan till ägaren."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
sys.path.insert(0, str(ROOT / 'cloud'))
import migrationsstatus  # noqa: E402
import provare  # noqa: E402

NAMN = '522_provarstopp.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
NYA = ['zeus_provad_522', 'zeus_inlagd_522', 'zeus_selftest_provarstopp_522']
BYTE = r"\('public\.(\w+)\([^)]*\)', '(\w{32})', '(\w{32})', array\["


class Migration522(unittest.TestCase):
    def test_tio_funktioner_byts_och_aterstallningen_ar_omvand(self):
        fram, ater = re.findall(BYTE, MIG), re.findall(BYTE, ATER)
        self.assertEqual(len(fram), 10)
        self.assertEqual(ater, [(fn, efter, fore) for fn, fore, efter in fram])
        self.assertEqual(re.findall(r'create function public\.(\w+)', MIG), NYA)
        self.assertEqual(sorted(re.findall(r'drop function public\.(\w+)', ATER)), sorted(NYA))
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(),
                            r'\bgrant\b|\bcron\.|create trigger|create table|disable trigger|\bdelete\b|\btruncate\b|provarloop\.aktiv')

    def test_inledningarna_ar_molnets(self):
        self.assertEqual(provare.PREFIX, 'Provaren: ')
        self.assertIn(f"like '{provare.PREFIX}%'", MIG)
        # Molnets texter när provet inte gick att göra; de skiljer ett prov som inte kunde börja från ett som hann börja.
        kalla = ''.join((ROOT / 'cloud' / f).read_text(encoding='utf-8') for f in ('projektpr.py', 'provare.py'))
        for text in ('Provaren kunde inte starta: Vercel blev inte klar', 'Provaren kunde inte starta: ingen modell',
                     'Provaren kunde inte genomföra provet', 'Provaren stannade med ett oväntat fel'):
            self.assertIn(text, kalla)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/522.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (522, 'claude'))
        text = migrationsstatus.las()['driftordning']['522']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('provarstopp_522.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
