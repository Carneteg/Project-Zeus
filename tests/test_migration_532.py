"""532: färre onödiga frågor till ägaren. Två funktioner byts med låsta källor, självtesternas summor följer med."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '532_farre_onodiga_fragor.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
NYA = {'zeus_fraga_giltig_overlamning_532', 'zeus_planmal_kommentar_532', 'zeus_projekt_fardigt_532', 'zeus_selftest_farre_fragor_532'}
SUMMOR = re.compile(r"\((\d+), '([^']+)', '([0-9a-f]{32})', '([0-9a-f]{32})'\)")


class Migration532(unittest.TestCase):
    def test_bara_det_som_beskrivs(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), NYA)
        self.assertEqual(set(re.findall(r'drop function public\.(\w+)', ATER)), NYA)
        self.assertEqual(re.findall(r'create trigger (\w+)', MIG), ['a532_planmal_kommentar'])
        self.assertEqual(re.findall(r'drop trigger (\w+)', ATER), ['a532_planmal_kommentar'])
        for fn in NYA:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        utan_kommentar = re.sub(r'--[^\n]*', '', MIG).lower()
        self.assertNotRegex(utan_kommentar, r'\bgrant\b|\bcron\.|create or replace|create table|disable trigger|\bdelete\b|\btruncate\b|drop function')

    def test_aterstallningen_vander_varje_summa(self):
        fram, bak = SUMMOR.findall(MIG), SUMMOR.findall(ATER)
        self.assertEqual(len(fram), 11)
        self.assertEqual([(n, f, efter, fore) for n, f, fore, efter in fram], bak)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/532.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (532, 'claude'))
        text = migrationsstatus.las()['driftordning']['532']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('farre_onodiga_fragor_532.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
