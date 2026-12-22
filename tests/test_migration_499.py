"""499: beslutskön tar med produktförslag som väntar på ägaren (Tobias 2026-12-22)."""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIG = (ROOT / 'supabase/migrations/499_beslutsko_forslag.sql').read_text(encoding='utf-8')
ATER = (ROOT / 'supabase/rollback/499_beslutsko_forslag.sql').read_text(encoding='utf-8')
KONTRAKT = json.loads((ROOT / 'contracts/views/zeus_beslutsko.row.schema.json').read_text(encoding='utf-8'))
KLIENT = (ROOT / 'sites-admin/v3/src/js/67b-forslag-i-beslut.js').read_text(encoding='utf-8')


def kod(sql):
    return '\n'.join(r for r in sql.splitlines() if not r.lstrip().startswith('--')).lower()


class BeslutskoForslag499(unittest.TestCase):
    def test_kontraktet_och_klienten_godtar_raden(self):
        # Klienten kastar hela kön om en rad inte följer kontraktet, så det måste godta raden före vyändringen.
        self.assertIn('produktforslag', KONTRAKT['properties']['kalla']['enum'])
        self.assertIn('zeus_produktforslag_svara', json.dumps(KONTRAKT['properties']['svar']))
        self.assertIn("select 'produktforslag'::text", MIG)
        self.assertIn("'zeus_produktforslag_svara'::text", MIG)

    def test_samma_urval_som_klienten(self):
        self.assertIn("f.status = 'forslag' and bp.status = 'aktiv'", MIG)
        self.assertIn("coalesce(bp.phase, '') not in ('Pausat', 'Avvecklat')", MIG)
        igang = re.search(r'const\s+fibIgang\s*=.*', KLIENT).group(0)
        for ord_ in ("'aktiv'", "'Pausat'", "'Avvecklat'"):
            self.assertIn(ord_, igang)

    def test_vyn_forblir_security_invoker_och_inga_rattigheter_andras(self):
        for sql in (MIG, ATER):
            self.assertIn('with (security_invoker = true) as', sql)
            self.assertNotRegex(kod(sql), r'\bgrant\b')
        self.assertEqual(re.findall(r'\brevoke\b.*', kod(MIG)),
                         ['revoke all on function public.zeus_selftest_beslutsko_forslag_499() '
                          'from public, anon, authenticated, service_role;'])

    def test_inga_rader_andras_och_aterstallningen_stoppar_pa_senare_andring(self):
        for sql in (MIG, ATER):
            self.assertNotRegex(kod(sql), r'\b(insert into|update \w|delete from|truncate|drop table|drop view)')
        self.assertIn('beslutskön läser redan produktförslagen', MIG)
        self.assertIn('senare ändring i zeus_beslutsko, återställ den först', ATER)


if __name__ == '__main__':
    unittest.main()
