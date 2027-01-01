"""537: koden avgör släppet i supportprovet, och supportchefen granskar svarstexten."""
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
KALLA_531 = (ROOT / 'supabase/migrations/531_support_privat_prov.sql').read_text(encoding='utf-8')
KALLA = (ROOT / 'supabase/migrations/536_supportprov_godkannande.sql').read_text(encoding='utf-8')
REGEL = ('5c0659403d94bf99a990f4d552d6aea9', '75195fb7974829ae71f8f27580ae000d')
SVAR = ('d44df4e6c544266c35b45a03f67f507b', '8c0768456159b7d2a1f72cb30eeada20')

RATT = ('revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;',
        'revoke all on function public.zeus_support_prov_svar_531(uuid, text, uuid) from public, anon, authenticated;',
        'grant execute on function public.zeus_support_prov_svar_531(uuid, text, uuid) to service_role;')


def funktion(text, namn='zeus_support_prov_regel_531'):
    start = text.index('function public.' + namn)
    return text[start:text.index('$fn$;', start)]


class Migration537(unittest.TestCase):
    def test_tva_funktioner_byts_med_kontroll_fore_och_efter(self):
        for text, fore, efter in ((MIG, 0, 1), (ATER, 1, 0)):
            self.assertEqual(re.findall(r"'([0-9a-f]{32})'", text), [REGEL[fore], SVAR[fore], REGEL[efter], SVAR[efter]])
            self.assertEqual(re.findall(r'create or replace function public\.(\w+)', text), ['zeus_support_prov_regel_531', 'zeus_support_prov_svar_531'])
            kod = re.sub(r'--[^\n]*', '', text).lower()
            for rad in RATT:
                self.assertEqual(kod.count(rad), 1)
                kod = kod.replace(rad, '')
            self.assertNotRegex(kod, r'\b(grant|revoke|insert|update|delete|truncate|drop|alter)\b|\bcron\.|\bnet\.http')

    def test_aterstallningen_ar_531s_svar_och_536s_text(self):
        self.assertEqual(funktion(ATER), funktion(KALLA))
        self.assertEqual(funktion(ATER, 'zeus_support_prov_svar_531'), funktion(KALLA_531, 'zeus_support_prov_svar_531'))

    def test_uppdraget_ar_sant_mot_koden(self):
        text = funktion(MIG)
        chef = text[text.index("    else E'"):]
        self.assertIn('oavsett vad du svarar', chef)
        self.assertIn('Kod, inte ditt utlåtande, avgör den', chef)
        self.assertNotIn('har godkänt', chef)
        svar = funktion(MIG, 'zeus_support_prov_svar_531')
        slapp = svar[svar.index('v_slapp := '):].split(';')[0]
        self.assertNotIn('utlatande', slapp)

    def test_registrerad_och_provad_i_kedjan(self):
        res = json.loads((ROOT / 'docs/zeus/reservationer/migrationer/537.json').read_text(encoding='utf-8'))
        self.assertEqual((res['nummer'], res['agare']), (537, 'claude'))
        text = migrationsstatus.las(ROOT)['driftordning']['537']
        if text.startswith('Ej i drift.'):
            for mapp in ('supabase/migrations', 'supabase/rollback'):
                self.assertIn(hashlib.sha256((ROOT / mapp / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn('supportprov_svarstext_537.sql', (ROOT / 'tests/db/incidentprov_907.sh').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
