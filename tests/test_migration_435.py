"""435: låsta kravprov (Tobias 2026-12-08, "Förslag 1–3"; docs/zeus/KRAVPROV.md, förslag 1).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_kravprov_435, 7/7 i kontrollen efteråt) och i
molnet av cloud/test_kravprov.py. Här prövas att filerna gör det de säger: inga nya tabeller, policyer eller ersatta
funktioner, rättigheten bara för service_role på uppslaget, spärren av, självtestet utan skrivningar, återställningen
och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "435_kravprov.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/435.json").read_text(encoding="utf-8"))
NYA = ["zeus_kravprov_regler_435(jsonb, jsonb)", "zeus_kravprov_grind_435(jsonb, jsonb, jsonb)",
       "zeus_kravprov_order_435(uuid)", "zeus_selftest_kravprov_435()"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration435(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll435$"):SQL.index("end $kontroll435$;")]
        for namn in ("zeus_selftest_kravprov_435", "zeus_produktforslag", "zeus_byggorder", "kravprov.aktiv"):
            self.assertIn(namn, kontroll)
        self.assertLess(SQL.index("end $kontroll435$;"), SQL.index("insert into zeus_installningar"))

    def test_inga_tabeller_policyer_eller_ersatta_funktioner(self):
        kod = utan_kommentarer(SQL).lower()
        for ord_ in ("create table", "alter table", "create policy", "row level security", "create or replace",
                     "drop ", "delete ", "truncate ", "update ", "cron.schedule", "create trigger"):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", SQL)),
                         sorted(n.split("(")[0] for n in NYA))

    def test_rattigheter(self):
        kod = utan_kommentarer(SQL)
        for namn in NYA:
            self.assertIn(f"revoke all on function public.{namn} from public, anon, authenticated, service_role;", kod)
        self.assertEqual(re.findall(r"grant [^;]+;", kod),
                         ["grant execute on function public.zeus_kravprov_order_435(uuid) to service_role;"])

    def test_sparren_ar_av_och_uppslaget_foljer_den(self):
        self.assertIn("('kravprov.aktiv', 'false', 'false', 'bool'", SQL)
        uppslag = SQL[SQL.index("create function public.zeus_kravprov_order_435"):SQL.index("$fn$;", SQL.index("create function public.zeus_kravprov_order_435"))]
        self.assertIn("if not coalesce(zeus_installning('kravprov.aktiv') = 'true'::jsonb, false) then\n    return null;", uppslag)
        self.assertIn("pf.status = 'godkand'", uppslag)
        efter = SQL[SQL.index("do $efter435$"):]
        self.assertIn("kravprov.aktiv ska vara av efter installationen", efter)

    def test_sjalvtestet_skriver_ingenting(self):
        start = SQL.index("create function public.zeus_selftest_kravprov_435(")
        st = utan_kommentarer(SQL[start:SQL.index("$fn$;", start)]).lower()
        for ord_ in ("update ", "insert ", "delete "):
            self.assertNotIn(ord_, st)
        self.assertEqual(st.count("return next;"), 7)
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", SQL)

    def test_aterstallningen(self):
        for namn in NYA:
            self.assertIn(f"drop function if exists public.{namn.replace(', ', ', ')};", ROLLBACK)
        self.assertIn("delete from public.zeus_installningar where nyckel = 'kravprov.aktiv';", ROLLBACK)

    def test_listorna(self):
        self.assertNotIn("435", STATUS["ej_i_drift"])
        self.assertIn("435", STATUS["i_drift"])
        self.assertIn("väntat 7/7", STATUS["driftordning"]["435"])
        self.assertIn("Driftsatt 2026-12-09 13:14 UTC av zeus-drift-godkand", STATUS["driftordning"]["435"])
        self.assertEqual(RESERVATION["nummer"], 435)
        self.assertEqual(RESERVATION["gren"], "claude/kravprov-435")


if __name__ == "__main__":
    unittest.main()
