"""485: K1 godtar overifierade antaganden och kräver namnprov bara när namnkontrollen finns."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import zeus_drift_godkand  # noqa: E402
import migrationsstatus  # noqa: E402

NAME = "485_k1_overifierad.sql"
MIG = (ROOT / "supabase/migrations" / NAME).read_text()
ATER = (ROOT / "supabase/rollback" / NAME).read_text()
K466 = (ROOT / "supabase/migrations/466_k1.sql").read_text()
KOD = re.sub(r"--[^\n]*", "", MIG)


class TestMigration485(unittest.TestCase):
    def test_ingen_radering(self):
        low = KOD.lower()
        self.assertNotRegex(low, r"\b(delete|truncate|drop|update)\b")
        self.assertNotIn("create or replace", low)
        self.assertNotRegex(low, r"\bgrant\b")

    def test_bytena_traffar_466_exakt(self):
        # Varje "före"-text i byte 1 och 2 står exakt en gång i 466:s trigger.
        for fore in re.findall(r"\$a\$(.*?)\$a\$", MIG, re.S)[:2]:
            self.assertEqual(K466.count(fore), 1, fore[:60])
        self.assertIn("raise exception '485: fel träffantal", MIG)

    def test_radkontroll(self):
        self.assertIn("if rad ->> 'kalla' = 'overifierad' then", MIG)
        self.assertIn("'^https://[^ ]+'", MIG)
        self.assertIn("(rad ->> 'datum')::date <= current_date", MIG)
        self.assertIn("language plpgsql stable", MIG)

    def test_namnkontroll(self):
        self.assertIn("to_regrole('zeus_namn_las_466') is not null and to_regrole('zeus_namn_spara_466') is not null", MIG)
        self.assertIn("'namnkontroll_ej_aktiv_485'", MIG)
        self.assertIn("and zeus_namnkontroll_aktiv_485() and not exists(select from zeus_namnkvitto_466", MIG)

    def test_rattigheter_och_aterstallning(self):
        for fn in ("zeus_forslagsrad_ok_485(jsonb)", "zeus_namnkontroll_aktiv_485()",
                   "zeus_selftest_k1_overifierad_485()"):
            self.assertIn(f"revoke all on function public.{fn} from public, anon, authenticated, service_role;", MIG)
            self.assertIn(f"drop function if exists public.{fn};", ATER)
        self.assertIn("raise exception '485: senare ändring i %'", ATER)
        self.assertIn("drop table if exists public.zeus_kalla_485;", ATER)
        self.assertEqual(len(re.findall(r"return query select '\d+\. ", MIG)), 12)

    def test_registrering_och_ordning(self):
        res = json.loads((ROOT / "docs/zeus/reservationer/migrationer/485.json").read_text())
        self.assertEqual((res["nummer"], res["agare"]), (485, "claude"))
        self.assertIn("466", zeus_drift_godkand.forutsattningar("485", MIG, {}))
        self.assertIn("485_k1_overifierad.sql", (ROOT / "tests/db/selftest.sh").read_text())
        self.assertIn("k1_overifierad_485.sql", (ROOT / "tests/db/incidentprov_907.sh").read_text())

    def test_i_drift(self):
        # Driftsatt 2026-12-19 av zeus-drift-godkand (run 50473164215): självtest 12/12, 466:s 10/10.
        self.assertIn("485", migrationsstatus.las()["i_drift"])


if __name__ == "__main__":
    unittest.main()
