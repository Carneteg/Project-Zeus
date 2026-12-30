"""533: granskat och gröna prov räcker för mergevakten. Vakten byts med låst källa, självtesternas summor följer med."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import merge_vakt  # noqa: E402
import migrationsstatus  # noqa: E402

NAMN = '533_granskat_racker.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
NYA = {'zeus_merge_granskad_533', 'zeus_selftest_granskat_racker_533'}
BYTTA = ['zeus_merge_vakt', 'zeus_selftest_mergevakt_cockpit_ja_316', 'zeus_selftest_cockpit_fraga_320', 'zeus_selftest_agarkort_grans_395']
BYTE = re.compile(r"select pg_temp\.byt533\('public\.(\w+)\(\)', '([0-9a-f]{32})', '([0-9a-f]{32})'")


class Migration533(unittest.TestCase):
    def test_bara_det_som_beskrivs(self):
        self.assertEqual(set(re.findall(r'create function public\.(\w+)', MIG)), NYA)
        self.assertEqual(set(re.findall(r'drop function if exists public\.(\w+)', ATER)), NYA)
        self.assertEqual([f for f, _, _ in BYTE.findall(MIG)], BYTTA)
        for fn in NYA | set(BYTTA):
            self.assertRegex(MIG, rf'revoke all on function public\.{fn}\([^)]*\) from public, anon, authenticated, service_role;')
        utan_kommentar = re.sub(r'--[^\n]*', '', MIG).lower()
        self.assertNotRegex(utan_kommentar, r'\bgrant\b|\bcron\.|create table|create trigger|create policy|disable trigger|\btruncate\b|drop function')

    def test_aterstallningen_vander_varje_summa(self):
        self.assertEqual([(f, efter, fore) for f, fore, efter in reversed(BYTE.findall(MIG))], BYTE.findall(ATER))

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/533.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (533, 'claude'))
        text = migrationsstatus.las()['driftordning']['533']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('granskat_racker_533.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))
        self.assertIn('supabase/migrations/' + NAMN, merge_vakt.EGEN_KOD_FILER)


if __name__ == '__main__':
    unittest.main()
