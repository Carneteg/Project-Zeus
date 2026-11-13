"""306: läshindret i underlagskön syns och loopar inte tyst (Tobias 2026-11-13: "ja till hinder-migrationen")."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/306_underlagshinder_larm.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/306_underlagshinder_larm.sql").read_text(encoding="utf-8")


def tillagg(sql, fn):
    """Tilläggets text ($tillagg$...$tillagg$) i det do-block som ändrar fn."""
    return re.findall(r"\$tillagg\$(.*?)\$tillagg\$", sql, re.S)[fn]


class Migration306(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_underlagshinder_306"])

    def test_migreringen_ar_inte_destruktiv(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])

    def test_aterstallningen_tar_bort_bara_det_306_lade_till(self):
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, [
            "drop function if exists zeus_selftest_underlagshinder_306();",
            "drop function if exists zeus_underlag_larm_306();",
            "delete from zeus_installningar where nyckel = 'underlag.larm_forsok';",
        ])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertIn("perform cron.unschedule('zeus-underlag-larm');", ATER)

    def test_aterstallningen_har_samma_tillagg(self):
        self.assertEqual(tillagg(MIG, 0), tillagg(ATER, 0))
        self.assertEqual(tillagg(MIG, 1), tillagg(ATER, 1))

    def test_ankartekniken_inte_hela_funktionen(self):
        self.assertNotRegex(MIG, r"(?i)create\s+or\s+replace\s+function\s+(public\.)?zeus_(nasta_plan_hinder|stoppvakt)\b")
        self.assertEqual(MIG.count("execute replace(v_def, v_ankare,"), 2)
        self.assertEqual(MIG.count("n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);"), 2)

    def test_larmet(self):
        self.assertIn("'kalla', 'underlag_vakt'", MIG)
        self.assertIn("'ansvarig', 'agaren'", MIG)
        # Qodo på #791: klass info, så att varken utredningen eller 269:s ägarfrågor tar larmet.
        self.assertIn("'klass', 'info', 'kalla', 'underlag_vakt'", MIG)
        self.assertNotIn("'klass', 'incident', 'kalla', 'underlag_vakt'", MIG)
        # Codex på #791: felen i följd räknas ur kvittona, och gamla larm stängs.
        self.assertIn("e.event_type = 'projektunderlag'", MIG)
        self.assertIn("perform zeus_arende_uppdatera(r.id, 'lost'", MIG)
        self.assertIn("'underlag306:' || r.project_id || ':' || r.begaran", MIG)
        self.assertIn("cron.schedule('zeus-underlag-larm', '23 * * * *'", MIG)
        for fn in ("zeus_underlag_larm_306()", "zeus_selftest_underlagshinder_306()"):
            self.assertIn("revoke all on function %s from public, anon, authenticated, service_role;" % fn, MIG)

    def test_status_och_installning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift står 306 under ej_i_drift, efter kvittot under i_drift; provet gäller båda lägena men aldrig båda listorna.
        self.assertNotEqual("306" in status["ej_i_drift"], "306" in status["i_drift"])
        ordning = status["driftordning"]["306"]
        self.assertIn("Kräver 237, 253, 261, 270 och 284", ordning)
        self.assertIn("ja till hinder-migrationen", ordning)
        self.assertEqual(sorted(set(z.forutsattningar("306", MIG, status))), ["237", "253", "261", "270", "284", "305"])
        reg = json.loads((ROOT / "contracts/installningar.json").read_text(encoding="utf-8"))
        self.assertIn("underlag.larm_forsok", {i["id"] for i in reg["installningar"]})


if __name__ == "__main__":
    unittest.main()
