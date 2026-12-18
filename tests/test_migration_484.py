"""484: för lång planmotivering kortas, och en plan vars kort blev misslyckad strandar inte som forslag."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "484_plan_motivering_kort.sql"
MIG = (ROOT / "supabase/migrations" / NAME).read_text()
ATER = (ROOT / "supabase/rollback" / NAME).read_text()
KOD = re.sub(r"--[^\n]*", "", MIG)


class TestMigration484(unittest.TestCase):
    def test_ingen_radering_och_ingen_ersattning(self):
        low = KOD.lower()
        self.assertNotRegex(low, r"\b(delete|truncate|drop|alter)\b")
        self.assertNotIn("create or replace", low)
        # Inga befintliga rader ändras vid installationen: den enda update står i triggerfunktionen.
        self.assertEqual(KOD[:KOD.index("create function public.zeus_selftest_plan_484")].lower().count("update zeus_byggplaner"), 1)
        # Självtestets skrivningar står i ett block som alltid rullas tillbaka.
        prov = KOD[KOD.index("create function public.zeus_selftest_plan_484"):]
        self.assertLess(prov.index("insert into board_projects"), prov.index("raise sqlstate 'Z0484'"))
        self.assertLess(prov.rindex("update zeus_agarbeslut"), prov.index("raise sqlstate 'Z0484'"))
        self.assertIn("exception when sqlstate 'Z0484' then null;", prov)

    def test_kortning(self):
        self.assertIn("left(p, 1984) || ' [förkortad 484]'", MIG)
        self.assertEqual(1984 + len(" [förkortad 484]"), 2000)
        self.assertIn("before insert on public.zeus_byggplaner", MIG)
        self.assertIn("create trigger zeus_byggplan_a_motivering_484", MIG)
        # Namnet sorteras före alla befintliga BEFORE INSERT-triggrar på tabellen.
        for annan in ("zeus_byggplan_baslinje_guard", "zeus_byggplaner_guard", "zeus_byggplaner_kalla",
                      "zeus_byggplaner_repo_orsak", "zeus_byggplaner_z_avsikt_guard", "zeus_byggplaner_z_repokvitto_383",
                      "zeus_byggplaner_z_parallell_guard", "zeus_byggplaner_z_sjalvbudget"):
            self.assertLess("zeus_byggplan_a_motivering_484", annan)

    def test_strandad_plan(self):
        self.assertIn("when (new.byggplan_id is not null and new.status = 'misslyckad' and old.status is distinct from 'misslyckad')", MIG)
        self.assertIn("where id = new.byggplan_id and status = 'forslag';", MIG)
        self.assertIn("a.id <> new.id and a.status = 'vantar'", MIG)
        # Ingen slinga: andra strandningen i samma projekt inom 7 dagar släpps inte (granskningen av #1653, fynd 1).
        self.assertIn("e.event_type = 'plan_strandad_484' and e.created_at > now() - interval '7 days'", MIG)
        self.assertIn("'plan_strandad_484_upprepad'", MIG)
        # Ett fel fäller aldrig ägarens svar (fynd 3), och inställningen återställs (fynd 5).
        self.assertIn("'plan_strandad_484_fel'", MIG)
        self.assertIn("set_config('zeus.byggorder_fn', coalesce(fore, ''), true)", MIG)
        self.assertLess(MIG.index("set_config('zeus.byggorder_fn', '1', true)"), MIG.index("update zeus_byggplaner"))
        self.assertLess(MIG.index("update zeus_byggplaner"), MIG.index("set_config('zeus.byggorder_fn', coalesce(fore"))

    def test_rattigheter(self):
        for fn in ("zeus_motivering_kort_484(text)", "zeus_byggplan_motivering_484()", "zeus_plan_strandad_484()",
                   "zeus_selftest_plan_484()"):
            self.assertIn(f"revoke all on function public.{fn} from public, anon, authenticated, service_role;", MIG)
            self.assertIn(f"drop function public.{fn};", ATER)
        self.assertNotRegex(KOD.lower(), r"\bgrant\b")
        self.assertEqual(len(re.findall(r"return query select '\d\.", MIG)), 9)
        for trig in ("zeus_agarbeslut_plan_strandad_484 on public.zeus_agarbeslut",
                     "zeus_byggplan_a_motivering_484 on public.zeus_byggplaner"):
            self.assertIn(f"drop trigger {trig};", ATER)

    def test_registrering(self):
        res = json.loads((ROOT / "docs/zeus/reservationer/migrationer/484.json").read_text())
        self.assertEqual((res["nummer"], res["agare"]), (484, "claude"))
        self.assertIn("484", migrationsstatus.las()["ej_i_drift"])


if __name__ == "__main__":
    unittest.main()
