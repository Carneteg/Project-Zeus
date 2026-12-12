"""441: väg ut för ett felaktigt låst kravprov (435), före kravprov.aktiv = true (Tobias 2026-12-10).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_kravprov_olast_441, 6/6 i kontrollen efteråt) och
i molnet av cloud/test_kravprov.py. Här prövas att filerna gör det de säger: inga nya tabeller, policyer, inställningar
eller ersatta funktioner, rättigheten bara för service_role på uppslaget, självtestet utan skrivningar, att regeln
läser grindens egna texter (435), återställningen och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT))
import migrationsstatus  # noqa: E402
from cloud import kravprov as kpm  # noqa: E402

MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "441_kravprov_olast.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/441.json").read_text(encoding="utf-8"))
NYA = ["zeus_kravprov_olasta_regel_441(text[])", "zeus_kravprov_olasta_441(uuid)", "zeus_selftest_kravprov_olast_441()"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration441(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll441$"):SQL.index("end $kontroll441$;")]
        for namn in ("zeus_selftest_kravprov_olast_441", "zeus_forsok", "zeus_byggorder", "zeus_kravprov_grind_435"):
            self.assertIn(namn, kontroll)
        self.assertLess(SQL.index("end $kontroll441$;"), SQL.index("create function"))

    def test_inga_tabeller_policyer_installningar_eller_ersatta_funktioner(self):
        kod = utan_kommentarer(SQL).lower()
        for ord_ in ("create table", "alter table", "create policy", "row level security", "create or replace",
                     "drop ", "delete ", "truncate ", "update ", "insert ", "cron.schedule", "create trigger"):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", SQL)),
                         sorted(n.split("(")[0] for n in NYA))

    def test_rattigheter(self):
        kod = utan_kommentarer(SQL)
        for namn in NYA:
            self.assertIn(f"revoke all on function public.{namn} from public, anon, authenticated, service_role;", kod)
        self.assertEqual(re.findall(r"grant [^;]+;", kod),
                         ["grant execute on function public.zeus_kravprov_olasta_441(uuid) to service_role;"])

    def test_regeln_laser_grindens_texter(self):
        # Molnets grind (samma text som zeus_kravprov_grind_435) ska ge exakt de former regeln räknar.
        rod = kpm.grind(["K1"], {}, {"K1": False})
        tapp = kpm.grind([], {"K2": True}, {"K2": False})
        regel = SQL[SQL.index("create function public.zeus_kravprov_olasta_regel_441"):]
        self.assertTrue(rod.startswith("kravprov: orderns krav går inte igenom: "))
        self.assertTrue(tapp.startswith("kravprov: gick igenom före bygget men inte efter: "))
        self.assertIn("t.text like 'kravprov: orderns krav går inte igenom: %'", regel)
        self.assertNotIn("t.text like 'kravprov: gick igenom före bygget men inte efter: %'", regel)
        self.assertIn(". Kraven i tests/krav/", rod)
        self.assertIn("split_part(split_part(t.text, '. Kraven i tests/krav/', 1), '; gick igenom före bygget', 1)", regel)
        self.assertIn("; gick igenom före bygget men inte efter: K2", kpm.grind(["K1"], {"K2": True}, {"K2": False}))
        self.assertIn("having count(distinct t.n) >= 2", regel)
        self.assertEqual(kpm.OLAST_EFTER, 2)
        uppslag = SQL[SQL.index("create function public.zeus_kravprov_olasta_441"):]
        self.assertIn("join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr", uppslag)
        self.assertIn("f.resultat in ('fel', 'stoppad')", uppslag)

    def test_sjalvtestet_skriver_ingenting(self):
        start = SQL.index("create function public.zeus_selftest_kravprov_olast_441(")
        st = utan_kommentarer(SQL[start:SQL.index("$fn$;", start)]).lower()
        for ord_ in ("update ", "insert ", "delete "):
            self.assertNotIn(ord_, st)
        self.assertEqual(st.count("return next;"), 6)
        self.assertIn("if st.alla <> 6 or st.gron <> 6 then", SQL)

    def test_aterstallningen(self):
        for namn in NYA:
            self.assertIn(f"drop function if exists public.{namn};", ROLLBACK)
        self.assertNotIn("delete ", ROLLBACK.lower())

    def test_listorna(self):
        self.assertNotIn("441", STATUS["ej_i_drift"])
        self.assertIn("441", STATUS["i_drift"])
        self.assertIn("väntat 6/6", STATUS["driftordning"]["441"])
        self.assertIn("Driftsatt 2026-12-12 06:43 UTC av zeus-drift-godkand", STATUS["driftordning"]["441"])
        self.assertIn("Advisors väntas bli 26/0/173/1 från 26/0/173/1", STATUS["driftordning"]["441"])
        self.assertEqual(RESERVATION["nummer"], 441)
        self.assertEqual(RESERVATION["gren"], "claude/kravprov-fore-pa")


if __name__ == "__main__":
    unittest.main()
