"""309: ett gammalt tekniskt larm blir ingen fråga till ägaren (Tobias 2026-11-13: "Yes to build point 2")."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/309_gamla_larm_fragas_inte.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/309_gamla_larm_fragas_inte.sql").read_text(encoding="utf-8")
M264 = (ROOT / "supabase/migrations/264_reservationer_slapps.sql").read_text(encoding="utf-8")
M269 = (ROOT / "supabase/migrations/269_utredning_till_beslut.sql").read_text(encoding="utf-8")


def block(sql, tag):
    return re.findall(r"\$%s\$(.*?)\$%s\$" % (tag, tag), sql, re.S)


class Migration309(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_gamla_larm_309"])

    def test_migreringen_ar_inte_destruktiv(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])

    def test_ankarna_finns_en_gang_i_kallan(self):
        ankare = block(MIG, "ankare")
        self.assertEqual(len(ankare), 2)
        self.assertEqual(M264.count(ankare[0]), 1)
        self.assertEqual(M269.count(ankare[1]), 1)

    def test_ankartekniken_inte_hela_funktionen(self):
        self.assertNotRegex(MIG, r"(?i)create\s+or\s+replace\s+function\s+(public\.)?zeus_(beteendevakt_kor|utredning_agarfraga_269)\b")
        self.assertEqual(MIG.count("n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);"), 2)

    def test_vakten_stanger_utan_forsoksvillkor(self):
        ny = block(MIG, "ny")[0]
        self.assertNotIn("forsok", ny)
        self.assertIn("x.status = 'oppen' loop", ny)
        self.assertIn("perform zeus_beteende_fraga_inaktuell_309(a.id);", ny)
        self.assertIn("where bunt = 'utredning269:' || p_arende and status = 'vantar';", MIG)
        self.assertIn("revoke all on function zeus_beteende_fraga_inaktuell_309(uuid) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function zeus_selftest_gamla_larm_309() from public, anon, authenticated, service_role;", MIG)

    def test_269_fragar_inte_om_gron_kontroll(self):
        t = block(MIG, "tillagg")[0]
        self.assertIn("a.kalla = 'beteendevakt'", t)
        self.assertIn("order by l.kord_at desc, l.id desc limit 1) = 'ok'", t)
        self.assertIn("perform zeus_arende_uppdatera(a.id, 'lost',", t)
        self.assertIn("return null;", t)

    def test_aterstallningen_har_samma_texter(self):
        self.assertEqual(block(MIG, "ankare"), block(ATER, "ankare"))
        self.assertEqual(block(MIG, "ny"), block(ATER, "ny"))
        self.assertEqual(block(MIG, "tillagg"), block(ATER, "tillagg"))
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, [
            "drop function if exists zeus_selftest_gamla_larm_309();",
            "drop function if exists zeus_beteende_fraga_inaktuell_309(uuid);",
        ])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("309" in status["ej_i_drift"], "309" in status["i_drift"])
        ordning = status["driftordning"]["309"]
        self.assertIn("Kräver 262, 264 och 269", ordning)
        self.assertIn("Yes to build point 2", ordning)
        self.assertTrue({"262", "264", "269"} <= set(z.forutsattningar("309", MIG, status)))


if __name__ == "__main__":
    unittest.main()
