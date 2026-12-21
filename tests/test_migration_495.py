"""495: rollpaketet säger databasens gränser (Pro-förslaget 8b96e51e godkändes men sparades inte, 21/12)."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/495_forslag_granser.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/495_forslag_granser.sql').read_text(encoding='utf-8')
K494 = json.loads((ROOT / 'tests/fixtures/rollpaket_495.json').read_text(encoding='utf-8'))['494']
M486 = (ROOT / 'supabase/migrations/486_kommersiell_analys.sql').read_text(encoding='utf-8')
ANKARE = 'Svara med en kort inledning'


def kallor():
    fore, efter = re.search(r'replace\(ursprung, \$fore486\$(.*?)\$fore486\$, \$efter486\$(.*?)\$efter486\$',
                            M486, re.S).groups()
    return {'494': K494, '494+486': K494.replace(fore, efter)}


def ny_mening():
    return re.search(r'\$efter495\$(.*?)Svara med en kort inledning\$efter495\$', MIG, re.S).group(1)


class Forslagsgranser495(unittest.TestCase):
    def test_kallor_godtas_och_aterstalls_exakt(self):
        ny = ny_mening()
        self.assertEqual(hashlib.md5(K494.encode()).hexdigest(), '416c5a67ca1e0aba8c367fc1f8cb5461')
        for version, fore in kallor().items():
            with self.subTest(version=version):
                self.assertIn(hashlib.md5(fore.encode()).hexdigest(), MIG)
                self.assertEqual(fore.count(ANKARE), 1)
                efter = fore.replace(ANKARE, ny + ANKARE)
                self.assertIn(hashlib.md5(efter.encode()).hexdigest(), ATER)
                self.assertEqual(efter.replace(ny + ANKARE, ANKARE), fore)
                self.assertEqual(efter.split('{"forslag":')[1], fore.split('{"forslag":')[1])

    def test_meningen_sager_gransen_som_foll(self):
        ny = ny_mening()
        for del_ in ('2-80 tecken', 'högst 5 ytor', 'ingar_inte 3-200', 'teamets rad 3-300', 'en rad per roll',
                     'farskhet minst 10', 'tid_dagar 0-365', 'sparas inte'):
            self.assertIn(del_, ny)
        # 486 sätter in sin text efter "antaget. ", som måste stå kvar exakt en gång.
        self.assertNotIn('antaget. ', ny)
        self.assertNotIn("'", ny)
        self.assertIn(ny, MIG.split('create function public.zeus_selftest_forslag_granser_495()')[1])

    def test_granserna_stammer_med_databasen(self):
        m431 = next((ROOT / 'supabase/migrations').glob('431_*.sql')).read_text(encoding='utf-8')
        self.assertIn("not between 2 and 80", m431)
        self.assertIn("not between 3 and 300", m431)
        self.assertIn("jsonb_array_length(ytor) <= 5", m431)

    def test_inga_rattigheter_eller_data_andras(self):
        for text in (MIG, ATER):
            kod = re.sub(r'--[^\n]*', '', text).lower()
            self.assertNotRegex(kod, r'\b(grant|insert|delete|update|alter|truncate)\b')
        self.assertIn('revoke all on function public.zeus_selftest_forslag_granser_495() from public, anon, '
                      'authenticated, service_role;', MIG)
        self.assertNotIn('security definer', MIG.lower())
        self.assertIn('drop function if exists public.zeus_selftest_forslag_granser_495();', ATER)

    def test_registrerad_och_provad_i_kedjan(self):
        vantar = json.loads((ROOT / 'supabase/migrations/vantar/495.json').read_text(encoding='utf-8'))
        self.assertTrue(vantar['driftordning'].startswith('Ej i drift.'))
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/495.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (495, 'claude'))
        grupp = (ROOT / 'tests/db/rolltexter_452.sh').read_text(encoding='utf-8')
        self.assertIn('forslag_granser_495.py', grupp)


if __name__ == '__main__':
    unittest.main()
