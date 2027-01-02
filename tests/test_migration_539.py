"""539: projektets minne. Bara de namngivna källorna byts, och återställningen ger dem exakt tillbaka."""
import hashlib
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '539_projektminne.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')


class Migration539(unittest.TestCase):
    def test_bara_det_som_beskrivs(self):
        nya = set(re.findall(r'create function public\.(\w+)', MIG))
        self.assertEqual(nya, set(re.findall(r'drop function public\.(\w+)', ATER)))
        self.assertEqual(re.findall(r'create or replace function public\.(\w+)', MIG), ['zeus_bygg_lardomar'])
        for fn in nya:
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        self.assertEqual(sorted(re.findall(r'(?m)^grant [^;]+;', MIG)), [
            'grant execute on function public.zeus_projektlardom_aterkalla_539(uuid, text) to service_role;',
            'grant execute on function public.zeus_projektlardom_spara_539(uuid, text) to service_role;',
            'grant select on public.zeus_projektlardom to authenticated;'])

    def test_kallorna_vands_exakt(self):
        fram, bak = (re.findall(r"<> '([0-9a-f]{32})'", t) for t in (MIG, ATER))
        self.assertEqual(len(fram), 3)
        self.assertEqual(fram, bak)

    def test_summor_och_kedja(self):
        text = migrationsstatus.las(ROOT)['driftordning']['539']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('projektminne_539.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
