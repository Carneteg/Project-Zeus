"""540: projektledaren svarar på förslagspanelens fynd före ägaren. Avstängt från början, och ett förslag fastnar aldrig."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '540_forslagspanel_pm.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
NYA = {'zeus_forslagspanel_borja_540', 'zeus_forslagspanel_slapp_540', 'zeus_forslagspanel_rollpaket_540',
       'zeus_forslagspanel_falt_540', 'zeus_forslagspanel_pm_text_540', 'zeus_forslagspanel_ta_emot_540',
       'zeus_forslagspanel_steg_540', 'zeus_forslagspanel_svep_540', 'zeus_selftest_forslagspanel_540'}


class Migration540(unittest.TestCase):
    def test_bara_det_som_beskrivs(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), NYA)
        self.assertEqual(set(re.findall(r'drop function if exists public\.(\w+)', ATER)), NYA)
        for fn in NYA:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        kod = re.sub(r'--[^\n]*', '', re.sub(r'(?s)\$prov540\$.*?\$prov540\$', '', MIG)).lower()
        self.assertEqual(re.findall(r'\bgrant [^;]+;', kod), ['grant select on public.zeus_forslagspanel_vantan_540 to authenticated;'])
        self.assertEqual(re.findall(r'create policy (\w+)', kod), ['zeus_forslagspanel_vantan_540_agaren_laser'])
        self.assertNotRegex(kod, r'create (or replace )?trigger|\bdelete from\b|\btruncate\b(?!\')|drop (table|function|policy)|net\.http')

    def test_avstangd_fran_borjan(self):
        self.assertIn("('forslagspanel.aktiv', 'false', 'false', 'bool'", MIG)
        self.assertNotRegex(MIG.split('create function public.zeus_selftest_forslagspanel_540')[0], r"forslagspanel\.aktiv'[^;]*= 'true' where")

    def test_kallorna_vands_exakt(self):
        fram, bak = (re.findall(r"<> '([0-9a-f]{32})'", t) for t in (MIG, ATER))
        self.assertEqual(len(fram), 6)
        self.assertEqual(fram[:3] + fram[3:], bak[3:] + bak[:3])

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/540.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (540, 'claude'))
        text = migrationsstatus.las(ROOT)['driftordning']['540']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('forslagspanel_pm_540.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
