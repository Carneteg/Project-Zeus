"""537: supportchefen granskar bara svarstexten i supportprovet."""
import hashlib
import json
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import migrationsstatus  # noqa: E402

NAMN = '537_supportprov_svarstext.sql'
MIG = (ROOT / 'supabase/migrations' / NAMN).read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback' / NAMN).read_text(encoding='utf-8')
KALLA = (ROOT / 'supabase/migrations/536_supportprov_godkannande.sql').read_text(encoding='utf-8')
REGEL = ('5c0659403d94bf99a990f4d552d6aea9', '391c0f7c87820096acc460d95371372e')
CHEF = ('167d6df10ab41c83f0692f902b001a4d', '799f08178a63c79db94e1bdbe5061656')


def funktion(text):
    start = text.index('function public.zeus_support_prov_regel_531')
    return text[start:text.index('$fn$;', start)]


class Migration537(unittest.TestCase):
    def test_tva_funktioner_byts_med_kontroll_fore_och_efter(self):
        for text, fore, efter in ((MIG, 0, 1), (ATER, 1, 0)):
            self.assertEqual(re.findall(r"'([0-9a-f]{32})'", text), [REGEL[fore], CHEF[fore], REGEL[efter], CHEF[efter]])
            self.assertEqual(re.findall(r'create or replace function public\.(\w+)', text), ['zeus_support_prov_regel_531'])
            self.assertEqual(len(re.findall(r'\bexecute\b', text)), 1)
            kod = re.sub(r'--[^\n]*', '', text).lower()
            if text is MIG:
                sparr = 'revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;'
                self.assertEqual(kod.count(sparr), 1)
                kod = kod.replace(sparr, '')
            self.assertNotRegex(kod, r'\b(grant|revoke|insert|update|delete|truncate|drop|alter)\b|\bcron\.|\bnet\.http')

    def test_aterstallningen_ar_536s_text(self):
        self.assertEqual(funktion(ATER), funktion(KALLA))

    def test_chefens_text_sager_oppet_vad_koden_gor(self):
        text = funktion(MIG)
        chef = text[text.index("    else E'"):]
        self.assertIn('Koden prövar släppet för sig', chef)
        self.assertNotIn('har godkänt', chef)
        self.assertNotIn('ATGARD:', chef)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/537.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (537, 'claude'))
        text = migrationsstatus.las()['driftordning']['537']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('supportprov_svarstext_537.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
