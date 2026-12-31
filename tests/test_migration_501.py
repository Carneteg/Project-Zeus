"""501: en stoppad byggorder blir inget kort hos ägaren (Tobias 2026-12-22)."""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/501_byggorder_utan_kort.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/501_byggorder_utan_kort.sql').read_text(encoding='utf-8')


def kod(sql):
    return '\n'.join(r for r in sql.splitlines() if not r.lstrip().startswith('--')).lower()


class ByggorderUtanKort501(unittest.TestCase):
    def test_varje_kalla_har_ett_las_och_aterstalls(self):
        las = dict(re.findall(r"\(\d+, '([a-z0-9_(),]+)', '([0-9a-f]{32})'", MIG))
        self.assertEqual(las, {
            'zeus_byggorder_granskad(uuid,boolean,text)': '1a696b46ee8c450ac979272811d242f2',
            'zeus_miljo_stoppa_fraga(uuid,text)': '4f1c65e467c0d35d99a650bde2effc4a',
            'zeus_fore253_selftest_byggorder()': '0935202ff1730b173b33b55698399287',
            'zeus_fore261_selftest_nasta_atgard_251()': 'c8d0021bde23356893cc85650bafed68'})
        self.assertIn('501: senare ändring i %, återställ den först', ATER)

    def test_bara_vantande_kort_av_sorten_stangs(self):
        andringar = re.findall(r'^update public\.zeus_agarbeslut\n.*?;', MIG, re.S | re.M)
        self.assertEqual(len(andringar), 1)
        self.assertIn("where status = 'vantar' and svar is null and fragat_av = 'zeus' "
                      "and rubrik like 'Byggorder stoppad: %'", andringar[0])
        for sql in (MIG, ATER):
            self.assertNotRegex(kod(sql), r'\b(delete from|truncate|grant )')

    def test_andra_kort_rors_inte(self):
        # Triggern gäller bara skyddsregeln, vars ja annars inte når någon.
        self.assertIn("when (new.fragat_av = 'skyddsregel' and old.status = 'vantar' and new.status = 'ja')", MIG)
        self.assertEqual(kod(MIG).count('create trigger'), 1)

    def test_inga_api_rattigheter(self):
        for fn, arg in re.findall(r'create function public\.(\w+)\(([^)]*)\)', MIG):
            typer = ', '.join(a.split()[1] for a in arg.split(',') if a.strip())
            self.assertIn(f'revoke all on function public.{fn}({typer}) from public, anon, authenticated, service_role;', MIG)

    def test_registrerad_och_provad(self):
        vantar = json.loads((ROOT / 'supabase/migrations/vantar/501.json').read_text(encoding='utf-8'))
        self.assertTrue(vantar['driftordning'].startswith('Ej i drift.'))
        self.assertIn('byggorder_utan_kort_501.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
