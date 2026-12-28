"""524: Zeus får godkänna en plan som ersätter en godkänd plan när den bär alla krav som återstår av förslaget."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '524_plan_ersatter_plan.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
NYA = {'zeus_forslag_kvarkrav_524', 'zeus_agarens_ja_524', 'zeus_forslag_kravstycke_524', 'zeus_ja_i_rad_524',
       'zeus_forslag_ram_524', 'zeus_texter_524', 'zeus_agarord_524',
       'zeus_selftest_plan_ersatter_plan_524'}
BYTTA = {'zeus_produktforslag_plan_jamfor_433', 'zeus_teknisk_plan_jamfor_426', 'zeus_produktforslag_planmal_433',
         'zeus_projekt_byggstopp_425'}
BYTE = r"byt524\('public\.(\w+)\([^']*', '(\w{32})', '(\w{32})'"


class Migration524(unittest.TestCase):
    def test_bara_nya_funktioner_utan_api_roll_och_fyra_byten(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), NYA)
        self.assertEqual(set(re.findall(r'drop function if exists public\.(\w+)', ATER)), NYA)
        self.assertNotIn('create or replace', MIG)
        for fn in NYA | BYTTA:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        self.assertNotRegex(re.sub(r'--[^\n]*', '', MIG).lower(),
                            r'\bgrant\b|\bcron\.|create trigger|create table|disable trigger|\bdelete\b|\btruncate\b|\bupdate zeus_')

    def test_aterstallningen_ar_bytena_baklanges(self):
        fram, ater = re.findall(BYTE, MIG), re.findall(BYTE, ATER)
        self.assertEqual({f for f, _, _ in fram}, BYTTA)
        self.assertEqual(ater, [(f, efter, fore) for f, fore, efter in reversed(fram)])

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/524.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (524, 'claude'))
        text = migrationsstatus.las()['driftordning']['524']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('plan_ersatter_plan_524.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
