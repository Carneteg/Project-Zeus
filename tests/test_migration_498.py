"""498: planeringsmålet ber inte om "högst 0.00 kr" när produktförslagets ram är förbrukad."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "498_planram_text.sql"
MIG = (ROOT / "supabase/migrations" / NAME).read_text()
ATER = (ROOT / "supabase/rollback" / NAME).read_text()
KALLA = (ROOT / "supabase/migrations/433_produktforslag_fore_plan.sql").read_text()
KOD = re.sub(r"--[^\n]*", "", MIG)


def planmal(text):
    i = text.index("function public.zeus_produktforslag_planmal_433(p_projekt uuid)")
    return text[i:text.index("end $", i)]


class TestMigration498(unittest.TestCase):
    def test_inga_rader_och_ingen_radering(self):
        low = KOD.lower()
        self.assertNotRegex(low, r"\b(delete|truncate|drop|alter|insert|update)\b")
        self.assertNotRegex(low, r"\bgrant\b")

    def test_kallkontroll_fore_ersattning(self):
        self.assertIn("'5d31dd68ef0fe73a24980e5d6045a82f'", MIG)
        self.assertLess(MIG.index("5d31dd68ef0fe73a24980e5d6045a82f"),
                        MIG.index("create or replace function public.zeus_produktforslag_planmal_433"))

    def test_bara_ramens_rad_byts(self):
        gammal = planmal(KALLA)
        ny = planmal(MIG)
        i = gammal.index("    || case when ram ->> 'kvar_sek' is not null")
        j = gammal.index("else '' end", i) + len("else '' end")
        self.assertEqual(gammal[:i] + "    || zeus_planram_text_498(f.kostnad_sek, (ram ->> 'kvar_sek')::numeric)" + gammal[j:],
                         ny.replace("$planmal498$", "$$"))

    def test_text_med_ram_kvar_ar_som_forut(self):
        gammal = "E'\\nSumman av delarna får inte vara högre än ' || round((ram ->> 'kvar_sek')::numeric, 2)"
        self.assertIn(gammal, KALLA)
        self.assertIn("else E'\\nSumman av delarna får inte vara högre än ' || round(p_kvar, 2)", MIG)
        self.assertIn("' kr (förslagets kostnad ' || round(p_kostnad, 2) || ' kr minus planer som redan godkänts under förslaget).'", MIG)
        self.assertIn("when p_kvar is null then ''", MIG)

    def test_forbrukad_ram_ber_om_verklig_kostnad(self):
        self.assertIn("when p_kvar <= 0", MIG)
        self.assertIn("mer än 0 kr: planen går då till ägaren", MIG)

    def test_rattigheter_och_aterstallning(self):
        for fn in ("zeus_planram_text_498(numeric, numeric)", "zeus_selftest_planram_498()",
                   "zeus_produktforslag_planmal_433(uuid)"):
            self.assertIn(f"revoke all on function public.{fn} from public, anon, authenticated, service_role;", MIG)
        self.assertIn("drop function if exists public.zeus_planram_text_498(numeric, numeric);", ATER)
        self.assertIn("drop function if exists public.zeus_selftest_planram_498();", ATER)
        self.assertEqual(planmal(ATER).replace("$planmal433$", "$$"), planmal(KALLA))
        self.assertEqual(len(re.findall(r"return query select '\d\.", MIG)), 5)

    def test_registrering(self):
        res = json.loads((ROOT / "docs/zeus/reservationer/migrationer/498.json").read_text())
        self.assertEqual((res["nummer"], res["agare"]), (498, "claude"))
        status = migrationsstatus.las()
        self.assertIn("498", status["i_drift"])
        self.assertNotIn("498", status["ej_i_drift"])


if __name__ == "__main__":
    unittest.main()
