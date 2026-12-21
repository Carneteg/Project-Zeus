"""493: förslagskraven säger inte emot sig själva om kostnad och tid (Pro-förslaget 724fca61, 20/12)."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/493_forslag_estimat.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/493_forslag_estimat.sql').read_text(encoding='utf-8')
SOURCES = json.loads((ROOT / 'tests/fixtures/rollpaket_486.json').read_text(encoding='utf-8'))
M486 = (ROOT / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
ANKARE = 'Kraven ska gå att mäta:'


def kallor():
    fore, efter = re.search(r'replace\(ursprung, \$fore486\$(.*?)\$fore486\$, \$efter486\$(.*?)\$efter486\$',
                            M486, re.S).groups()
    return {'485': SOURCES['485'], '485+486': SOURCES['485'].replace(fore, efter)}


def ny_mening():
    return re.search(r'\$efter493\$(.*?)Kraven ska gå att mäta:\$efter493\$', MIG, re.S).group(1)


class Forslagsestimat493(unittest.TestCase):
    def test_kallor_godtas_och_aterstalls_exakt(self):
        ny = ny_mening()
        for version, fore in kallor().items():
            with self.subTest(version=version):
                self.assertIn(hashlib.md5(fore.encode()).hexdigest(), MIG)
                self.assertEqual(fore.count(ANKARE), 1)
                efter = fore.replace(ANKARE, ny + ANKARE)
                self.assertIn(hashlib.md5(efter.encode()).hexdigest(), ATER)
                self.assertEqual(efter.replace(ny + ANKARE, ANKARE), fore)
                self.assertEqual(efter.split('{"forslag":')[1], fore.split('{"forslag":')[1])
                self.assertIn('Gissa inte siffror', efter)

    def test_meningen_loser_motsagelsen(self):
        ny = ny_mening()
        for del_ in ('uppskattning', 'antaganden', 'null', 'pm-raden', 'underkänns inte'):
            self.assertIn(del_, ny)
        # 486 sätter in sin text efter "antaget. ", som måste stå kvar exakt en gång.
        self.assertNotIn('antaget. ', ny)
        self.assertNotIn("'", ny)
        self.assertIn(ny, MIG.split('create function public.zeus_selftest_forslag_estimat_493()')[1])

    def test_inga_rattigheter_eller_data_andras(self):
        for text in (MIG, ATER):
            kod = re.sub(r'--[^\n]*', '', text).lower()
            self.assertNotRegex(kod, r'\b(grant|insert|delete|update|alter|truncate)\b')
        self.assertIn('revoke all on function public.zeus_selftest_forslag_estimat_493() from public, anon, '
                      'authenticated, service_role;', MIG)
        self.assertNotIn('security definer', MIG.lower())
        self.assertIn('drop function if exists public.zeus_selftest_forslag_estimat_493();', ATER)

    def test_registrerad_och_provad_i_kedjan(self):
        vantar = json.loads((ROOT / 'supabase/migrations/vantar/493.json').read_text(encoding='utf-8'))
        self.assertTrue(vantar['driftordning'].startswith('Ej i drift.'))
        self.assertIn('485', vantar['driftordning'])
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/493.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (493, 'claude'))
        grupp = (ROOT / 'tests/db/rolltexter_452.sh').read_text(encoding='utf-8')
        self.assertIn('forslag_estimat_493.py', grupp)


if __name__ == '__main__':
    unittest.main()
