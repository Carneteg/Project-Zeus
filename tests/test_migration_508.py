"""508: granskarens sakfel går till ägaren efter sista rundan, och övriga fynd blir ett ärende (Tobias 2026-12-24)."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / 'scripts'), str(ROOT)]
import migrationsstatus  # noqa: E402
from cloud import projektpr  # noqa: E402

NAMN = '508_granskningens_utfall.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')


class Migration508(unittest.TestCase):
    def test_databasen_kanner_igen_molnets_inledning(self):
        self.assertIn(f"new.utfall like '{projektpr.SAKFEL_PREFIX}%'", MIG)
        self.assertIn('zeus_granskning_uppfoljning_508', projektpr.RPC)
        uppfoljda = re.search(r"not in \('(\w+)', '(\w+)'\)", MIG).groups()
        self.assertEqual({*uppfoljda, 'sakfel'}, set(projektpr.FYNDTYPER))

    def test_inget_befintligt_andras(self):
        kod = re.sub(r'\$prov508\$.*?\$prov508\$', '', re.sub(r'--[^\n]*', '', MIG), flags=re.S).lower()
        self.assertNotRegex(kod, r'create or replace|\b(create table|create policy|alter|drop|truncate|update public|delete from)\b|cron\.')
        self.assertEqual(set(re.findall(r'insert into (\w+)', kod)), {'agent_events'})
        skapade = set(re.findall(r'create function public\.(\w+)', MIG))
        self.assertEqual(skapade, set(re.findall(r'drop function if exists public\.(\w+)', ATER)))
        self.assertEqual(set(re.findall(r'create trigger (\w+)', MIG)), set(re.findall(r'drop trigger if exists (\w+)', ATER)))

    def test_rattigheter(self):
        for f in ('zeus_sakfel_till_agaren_508()', 'zeus_sakfel_stopp_508()', 'zeus_sakfel_fraga_kvar_508()', 'zeus_sakfel_kvar_508(uuid)', 'zeus_selftest_granskningens_utfall_508()'):
            self.assertIn(f'revoke all on function public.{f} from public, anon, authenticated, service_role;', MIG)
        self.assertIn('revoke all on function public.zeus_granskning_uppfoljning_508(uuid, integer, text, jsonb) from public, anon, authenticated;', MIG)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/508.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (508, 'claude'))
        status = migrationsstatus.las()
        text = status['driftordning']['508']
        self.assertNotIn('508', status['i_drift'])
        self.assertTrue(text.startswith('Ej i drift.'))
        for fil in ('supabase/migrations/', 'supabase/rollback/'):
            self.assertIn(hashlib.sha256((ROOT / fil / NAMN).read_bytes()).hexdigest(), text)
        kedja = (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8')
        self.assertLess(kedja.index('migrations/506_*.sql'), kedja.index('granskningens_utfall_508.sql'))


if __name__ == '__main__':
    unittest.main()
