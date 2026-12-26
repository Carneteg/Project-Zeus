"""514: provarloopens spärr och provarens underlag. Beteendet prövas i tests/db/provarloop_514.sql och cloud/test_provare.py."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '514_provarloop.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
FUNKTIONER = {'zeus_provarloop_underlag_514', 'zeus_selftest_provarloop_514'}


class Migration514(unittest.TestCase):
    def test_bara_tva_funktioner_och_en_installning_som_ar_av(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), FUNKTIONER)
        self.assertEqual(set(re.findall(r'drop function if exists public\.(\w+)', ATER)), FUNKTIONER)
        kod = re.sub(r'--[^\n]*', '', MIG).lower()
        self.assertNotRegex(kod, r'create (?:or replace|table|trigger|policy|index)|\bcron\b|\bdelete\b|\btruncate\b|\bdrop\b')
        self.assertEqual(re.findall(r"\('([a-z_.]+)', '(\w+)', '(\w+)', 'bool'", MIG), [('provarloop.aktiv', 'false', 'false')])
        self.assertIn("nyckel = 'provarloop.aktiv'", ATER)

    def test_bara_molnet_laser_underlaget(self):
        self.assertEqual(re.findall(r'grant [^;]+;', MIG),
                         ['grant execute on function public.zeus_provarloop_underlag_514(uuid) to service_role;'])
        self.assertIn('revoke all on function public.zeus_provarloop_underlag_514(uuid) from public, anon, authenticated;', MIG)
        self.assertIn('revoke all on function public.zeus_selftest_provarloop_514() from public, anon, authenticated, service_role;', MIG)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/514.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (514, 'claude'))
        text = migrationsstatus.las()['driftordning']['514']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('provarloop_514.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))
        inst = json.loads((ROOT / 'contracts/installningar.json').read_text(encoding='utf-8'))
        self.assertIn('"provarloop.aktiv"', json.dumps(inst))


if __name__ == '__main__':
    unittest.main()
