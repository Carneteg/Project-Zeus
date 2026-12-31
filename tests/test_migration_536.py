"""536: supportprovets uppdrag säger vem som har godkänt åtgärden."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '536_supportprov_godkannande.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
KALLA = (ROOT / 'supabase/migrations/531_support_privat_prov.sql').read_text(encoding='utf-8')
FORE, EFTER = '8ac1777194dd74b2c19d85b8339a73e6', '5c0659403d94bf99a990f4d552d6aea9'


def funktion(text):
    start = text.index('function public.zeus_support_prov_regel_531')
    return text[start:text.index('$fn$;', start)]


class Migration536(unittest.TestCase):
    def test_bara_regeltexten_byts_med_kontroll_fore_och_efter(self):
        for text, summor in ((MIG, [FORE, EFTER]), (ATER, [EFTER, FORE])):
            self.assertEqual(re.findall(r"'([0-9a-f]{32})'", text), summor)
            self.assertEqual(re.findall(r'create or replace function public\.(\w+)', text), ['zeus_support_prov_regel_531'])
            kod = re.sub(r'--[^\n]*', '', text).lower()
            if text is MIG:
                sparr = 'revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;'
                self.assertEqual(kod.count(sparr), 1)
                kod = kod.replace(sparr, '')
            self.assertNotRegex(kod, r'\b(grant|revoke|insert|update|delete|truncate|drop|alter)\b|\bcron\.|\bnet\.http')

    def test_aterstallningen_ar_531s_text(self):
        self.assertEqual(funktion(ATER), funktion(KALLA))

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/536.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (536, 'claude'))
        text = migrationsstatus.las()['driftordning']['536']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('supportprov_godkannande_536.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
