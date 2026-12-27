"""520: planeringen går till Fable. Beteendet prövas i X7 (tests/db/planering_fable_520.sql) och i Växelns Deno-prov."""
import hashlib
import re
import unittest
from pathlib import Path

from scripts import migrationsstatus
from tests.db import x7_lage

ROOT = Path(__file__).resolve().parents[1]
MIG = ROOT / "supabase/migrations/520_planering_med_fable.sql"
ATER = ROOT / "supabase/rollback/520_planering_med_fable.sql"


class PlaneringFable519(unittest.TestCase):
    def test_vaxeln_och_databasen_anger_samma_modell(self):
        core = (ROOT / "supabase/functions/vaxel/core.ts").read_text(encoding="utf-8")
        modell, = re.findall(r'PLANERINGSMODELL = \{ provider: "anthropic", model: "([^"]+)" \}', core)
        self.assertEqual(set(re.findall(r"claude-fable-[0-9-]+[0-9]", MIG.read_text(encoding="utf-8"))), {modell})

    def test_aterstallningen_byter_samma_kallor_bakat(self):
        def byte(p):
            t = p.read_text(encoding="utf-8")
            return t[t.index("do $byt$"):t.index("end $byt$;")]
        self.assertEqual(byte(MIG).replace("bakat constant boolean := false", "bakat constant boolean := true"), byte(ATER))
        self.assertNotRegex(ATER.read_text(encoding="utf-8"), r"(?i)delete from")

    def test_ingen_rad_i_routningen_och_inga_andrade_tak(self):
        sql = MIG.read_text(encoding="utf-8")
        self.assertNotRegex(sql, r"(?i)insert into (public\.)?zeus_routing")
        for rad in re.findall(r".*update zeus_installningar.*", sql):
            self.assertTrue(rad.startswith("    "), "inställningar ändras bara i självtestets block")

    def test_ordning_och_summor(self):
        order = [Path(p).name[:3] for p in x7_lage.ordning(str(ROOT))]
        for krav in ("273", "363", "428", "516"):
            self.assertLess(order.index(krav), order.index("520"))
        text = migrationsstatus.las(ROOT)["driftordning"]["520"]
        for p in (MIG, ATER):
            self.assertIn(hashlib.sha256(p.read_bytes()).hexdigest(), text)


if __name__ == "__main__":
    unittest.main()
