"""500: bara byggda delar av ersatta planer räknas mot förslagets kostnad, och .vercelignore får stå i en plan."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "500_planregler.sql"
MIG = (ROOT / "supabase/migrations" / NAME).read_text()
ATER = (ROOT / "supabase/rollback" / NAME).read_text()
K185 = (ROOT / "supabase/migrations/185_byggplan_byggorder.sql").read_text()
K433 = (ROOT / "supabase/migrations/433_produktforslag_fore_plan.sql").read_text()
KOD = re.sub(r"--[^\n]*", "", MIG)


def fn(text, namn):
    m = re.search(rf"function (public\.)?{namn}\(", text)
    i = m.start()
    j = text.index("$", text.index(" as $", i) + 5)
    tagg = text[text.index(" as $", i) + 4:j + 1]
    return text[i:text.index(tagg, j + 1) + len(tagg)].replace(tagg, "$$").replace("function public.", "function ")


class TestMigration500(unittest.TestCase):
    def test_inga_rader_och_ingen_radering(self):
        low = KOD.lower()
        self.assertNotRegex(low, r"\b(delete|truncate|drop|alter|insert|update)\b")
        self.assertNotRegex(low, r"\bgrant\b")

    def test_kallkontroll_fore_ersattning(self):
        for md5, namn in (("5e4a81a6f4188ed9307cd870b0aa2eea", "zeus_byggorder_sokvag_ok"),
                          ("8a0aa9c6a5a6b5950864a54c7921a8b6", "zeus_produktforslag_planram_433")):
            self.assertIn(f"'{md5}'", MIG)
            self.assertLess(MIG.index(md5), MIG.index(f"create or replace function public.{namn}"))

    def test_bara_vercelignore_laggs_till(self):
        gammal = fn(K185, "zeus_byggorder_sokvag_ok")
        ny = re.sub(r"--[^\n]*", "", fn(MIG, "zeus_byggorder_sokvag_ok"))
        self.assertIn("p = '.vercelignore'", ny)
        self.assertEqual(ny.count("vercelignore"), gammal.count("vercelignore") + 1)
        self.assertNotRegex(ny, r"'\.(github|env|git)")

    def test_ramen_raknar_bara_byggda_delar(self):
        ny = fn(MIG, "zeus_produktforslag_planram_433")
        self.assertNotIn("svar = 'ja'", ny)
        self.assertIn("pl.status in ('godkand', 'klar', 'sparrad')", ny)
        self.assertIn("zeus_planram_byggt_500(pl.delar, array(", ny)
        self.assertIn("o.status = 'godkand' and o.created_at >= f.besvarad_at", ny)
        self.assertIn("greatest(f.kostnad_sek - v_anvant, 0)", ny)  # ramen höjs inte
        hjalp = fn(MIG, "zeus_planram_byggt_500")
        self.assertIn("btrim(d ->> 'nr')::int end = any(coalesce(p_byggda, '{}'))", hjalp)
        self.assertIn("immutable", hjalp)

    def test_beteende_med_rader_provas(self):
        prov = (ROOT / "tests/db/produktforslag_433.sh").read_text()
        self.assertIn('"$DIR/planregler_500.sql"', prov)
        self.assertIn("= 88/0", prov)
        self.assertIn("= 23/7", prov)

    def test_aterstallning_ger_originalen(self):
        self.assertEqual(fn(ATER, "zeus_byggorder_sokvag_ok"), fn(K185, "zeus_byggorder_sokvag_ok"))
        self.assertEqual(fn(ATER, "zeus_produktforslag_planram_433"), fn(K433, "zeus_produktforslag_planram_433"))
        self.assertIn("drop function if exists public.zeus_selftest_planregler_500();", ATER)
        self.assertIn("drop function if exists public.zeus_planram_byggt_500(jsonb, int[]);", ATER)

    def test_rattigheter_och_sjalvtest(self):
        for f in ("zeus_selftest_planregler_500()", "zeus_planram_byggt_500(jsonb, int[])"):
            self.assertIn(f"revoke all on function public.{f} from public, anon, authenticated, service_role;", MIG)
        self.assertEqual(len(re.findall(r"return query select '\d\.", MIG)), 6)

    def test_registrering(self):
        res = json.loads((ROOT / "docs/zeus/reservationer/migrationer/500.json").read_text())
        self.assertEqual((res["nummer"], res["agare"]), (500, "claude"))
        status = migrationsstatus.las()
        self.assertIn("500", status["i_drift"])
        self.assertNotIn("500", status["ej_i_drift"])


if __name__ == "__main__":
    unittest.main()
