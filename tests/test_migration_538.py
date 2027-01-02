"""538: leadregistret. Beteendet provas i tests/db/leadregister_538.sql."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '538_leadregister.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
KOD = re.sub(r'--[^\n]*', '', MIG)


class Migration538(unittest.TestCase):
    def test_ingen_api_roll_far_kora_nagot(self):
        nya = set(re.findall(r'create function public\.(\w+)', MIG))
        self.assertEqual(len(nya), 9)
        self.assertEqual(nya, set(re.findall(r'drop function public\.(\w+)', ATER)))
        for fn in nya:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        self.assertNotIn('grant execute', KOD)

    def test_inget_befintligt_andras(self):
        self.assertNotRegex(KOD.lower(), r'create or replace|alter function|drop |disable trigger|truncate|net\.http')
        self.assertEqual(set(re.findall(r'create table public\.(\w+)', KOD)), set(re.findall(r'drop table public\.(\w+)', ATER)))

    def test_raderingen_sker_pa_ett_stalle(self):
        self.assertEqual(re.findall(r'delete from (\w+)', KOD), ['zeus_lead_meddelande'])

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/538.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (538, 'claude'))
        text = migrationsstatus.las()['driftordning']['538']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('leadregister_538.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
