"""527: ägaren svarar själv på varje byggplan tills vidare. Ett tillägg: en vakt och ett självtest, inga byten."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '527_planja_bara_agaren.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
NYA = {'zeus_agarbeslut_vakt_527', 'zeus_selftest_planja_bara_agaren_527'}


class Migration527(unittest.TestCase):
    def test_bara_en_vakt_och_ett_sjalvtest_utan_api_roll(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), NYA)
        self.assertEqual(set(re.findall(r'drop function if exists public\.(\w+)', ATER)), NYA)
        self.assertEqual(re.findall(r'create trigger (\w+)', MIG), ['zeus_agarbeslut_a527_vakt'])
        self.assertEqual(re.findall(r'drop trigger if exists (\w+)', ATER), ['zeus_agarbeslut_a527_vakt'])
        for fn in NYA:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\(\) from public, anon, authenticated, service_role;')
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(),
                            r'\bgrant\b|\bcron\.|create or replace|create table|disable trigger|\bdelete\b|\btruncate\b|\bdrop\b')

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/527.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (527, 'claude'))
        text = migrationsstatus.las()['driftordning']['527']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('planja_bara_agaren_527.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
