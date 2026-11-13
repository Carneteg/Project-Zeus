"""308: ett läge per projekt, en källa (projektresan etapp 1; Tobias 2026-11-13)."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/308_projekt_lage.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/308_projekt_lage.sql").read_text(encoding="utf-8")
SCHEMA = json.loads((ROOT / "contracts/rpc/zeus_projektens_lage.response.schema.json").read_text(encoding="utf-8"))


class Migration308(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_projekt_lage_308"])

    def test_laser_bara(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        fn = MIG.split("create or replace function zeus_projektens_lage()", 1)[1].split("end $$;", 1)[0]
        self.assertNotRegex(fn, r"(?i)\b(insert|update|delete)\b")
        self.assertIn("returns jsonb language plpgsql stable security definer set search_path = public", MIG)

    def test_bara_agaren_och_zeus(self):
        self.assertIn("if not (public.is_admin() or zeus_request_role() in ('service_role', '')) then", MIG)
        self.assertIn("revoke all on function zeus_projektens_lage() from public, anon;", MIG)
        self.assertIn("grant execute on function zeus_projektens_lage() to authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_projekt_lage_308() from public, anon, authenticated, service_role;", MIG)

    def test_samma_kalla_som_hem(self):
        """Väntar på dig är projektets rader i zeus_beslutsko (som Hem) plus ägarens ärenden, utan 269:s speglar."""
        self.assertIn("from zeus_beslutsko k where k.project_id = bp.id", MIG)
        self.assertIn("(a.ansvarig = 'agaren' or a.kalla = 'underlag_vakt')", MIG)
        self.assertIn("b.bunt = 'utredning269:' || a.id", MIG)

    def test_kontraktet_och_funktionen_har_samma_nycklar(self):
        nycklar = re.findall(r"'([a-z_]+)', ", MIG.split("v := v || jsonb_build_array(jsonb_build_object(", 1)[1].split("));", 1)[0])
        self.assertEqual(sorted(nycklar), sorted(SCHEMA["items"]["required"]))
        self.assertEqual(SCHEMA["items"]["properties"]["station"]["enum"], ["ide", "baslinje", "byggplan", "bygg", "mal"])

    def test_aterstallningen(self):
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, ["drop function if exists zeus_selftest_projekt_lage_308();",
                                 "drop function if exists zeus_projektens_lage();",
                                 "drop function if exists zeus_projekt_planhinder_308(text, text);"])

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift står 308 under ej_i_drift, efter kvittot under i_drift; provet gäller båda lägena.
        self.assertIn("308", status["ej_i_drift"] + status["i_drift"])
        self.assertIn("Projektresan, etapp 1", status["driftordning"]["308"])
        self.assertTrue({"230", "237", "253", "306"} <= set(z.forutsattningar("308", MIG, status)))


if __name__ == "__main__":
    unittest.main()
