"""521: Zeus startar själv om en stoppad del en gång, inom godkänd plan och budget."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '521_sjalvstart.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
NYA = {'zeus_felpunkter_521', 'zeus_sjalvstart_skal_521', 'zeus_sjalvstart_hinder_521', 'zeus_sjalvstart_mal_521',
       'zeus_sjalvstart_521', 'zeus_sjalvstart_svep_521', 'zeus_selftest_sjalvstart_521'}


class Migration521(unittest.TestCase):
    def test_bara_nya_funktioner_utan_api_roll_och_513s_svep(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), NYA)
        self.assertEqual(set(re.findall(r'drop function public\.(\w+)', ATER)), NYA)
        self.assertNotIn('create or replace', MIG)
        for fn in NYA | {'zeus_omstart_svep_513'}:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(),
                            r'\bgrant\b|\bcron\.|create trigger|create table|disable trigger|\bdelete\b|\btruncate\b')
        # Migrationen kontrollerar före och efter, återställningen tvärtom.
        self.assertEqual(re.findall(r"'(\w{32})'", ATER), re.findall(r"'(\w{32})'", MIG)[::-1])

    def test_uppdraget_ger_byggaren_k1s_matt(self):
        self.assertIn("'K1 stoppar' in order['mal']", (ROOT / 'cloud/projektbygge.py').read_text(encoding='utf-8'))

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/521.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (521, 'claude'))
        text = migrationsstatus.las()['driftordning']['521']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('sjalvstart_521.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
