"""451: kostnad per godkänt resultat som ett tal (H6 i docs/zeus/HARNESS-PLAN.md).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_kostnad_451, 5/5 i kontrollen efteråt) och av
tests/db/kostnad_451.sql i nummerloopen (räknade värden på egna rader). Här prövas att filerna gör det de säger:
kontrollen överst, bara nya objekt, rättigheterna, att vyn är security_invoker, återställningen och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAMN = "451_kostnad_per_godkand.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/kostnad_451.sql").read_text(encoding="utf-8")
SELFTEST_SH = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/451.json").read_text(encoding="utf-8"))


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


KOD = utan_kommentarer(SQL)


class Migration451(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll451$"):SQL.index("end $kontroll451$;")]
        self.assertIn("451: redan installerad", kontroll)
        for namn in ("zeus_byggorder", "zeus_byggplaner", "zeus_vaxel_log", "cache_las_tokens", "foreslagen_av_task"):
            self.assertIn(namn, kontroll)
        self.assertLess(SQL.index("end $kontroll451$;"), SQL.index("create function"))

    def test_bara_nya_objekt(self):
        kod = KOD.lower()
        for ord_ in ("create or replace", "alter ", "drop ", "delete from", "truncate ", "update ", "insert into",
                     "create table", "create trigger", "create policy", "cron.schedule", "zeus_installningar"):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", KOD)),
                         ["zeus_kostnad_del_451", "zeus_selftest_kostnad_451"])
        self.assertEqual(re.findall(r"create view public\.(\w+)", KOD), ["zeus_kostnad_per_godkand_vecka"])

    def test_rattigheter(self):
        self.assertIn("create view public.zeus_kostnad_per_godkand_vecka with (security_invoker = true) as", KOD)
        self.assertEqual(re.findall(r"grant [^;]+;", KOD), [
            "grant execute on function public.zeus_kostnad_del_451(boolean, text) to authenticated, service_role;",
            "grant select on public.zeus_kostnad_per_godkand_vecka to authenticated;",
        ])
        for objekt in ("function public.zeus_kostnad_del_451(boolean, text)", "public.zeus_kostnad_per_godkand_vecka",
                       "function public.zeus_selftest_kostnad_451()"):
            self.assertIn(f"revoke all on {objekt} from public, anon, authenticated, service_role;", KOD)
        delen = KOD[KOD.index("create function public.zeus_kostnad_del_451"):KOD.index("create view")]
        self.assertNotIn("security definer", delen)
        self.assertIn("immutable", delen)

    def test_vyn(self):
        vy = KOD[KOD.index("create view"):KOD.index("create function public.zeus_selftest")]
        self.assertIn("v.status is distinct from 'hoppad'", vy)
        self.assertIn("o.status = 'godkand'", vy)
        self.assertIn("p.foreslagen_av_task", vy)
        self.assertIn("order by u.task_id, u.planering", vy)
        self.assertIn("grouping sets ((r.vecka, r.project_id), (r.vecka))", vy)
        self.assertIn("generate_series(0, 7)", vy)
        self.assertIn("'Europe/Stockholm'", vy)
        self.assertIn("case when s.godkanda > 0 then round(s.kr / s.godkanda, 2) end as kr_per_godkand", vy)

    def test_sjalvtestet_och_provet(self):
        st = KOD[KOD.index("create function public.zeus_selftest_kostnad_451"):KOD.index("do $efter451$")]
        self.assertEqual(st.count("return next;"), 5)
        self.assertIn("stable", st)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", SQL)
        self.assertIn("set local session_replication_role = replica;", PROV)
        self.assertIn("r.cachemiss_procent <> 51.9", PROV)
        self.assertIn("r.kr_totalt <> fore.kr_totalt + 11.00", PROV)
        self.assertIn('if [ "$(basename "$f")" = "451_kostnad_per_godkand.sql" ]; then\n'
                      '    $Q -d "$DB" -c \'begin\' -f "$DIR/kostnad_451.sql" -c \'rollback\'', SELFTEST_SH)

    def test_aterstallning(self):
        rader = [r for r in utan_kommentarer(ROLLBACK).split("\n") if r.strip()]
        self.assertEqual(rader, [
            "drop function if exists public.zeus_selftest_kostnad_451();",
            "drop view if exists public.zeus_kostnad_per_godkand_vecka;",
            "drop function if exists public.zeus_kostnad_del_451(boolean, text);",
        ])

    def test_listorna(self):
        self.assertNotIn("451", STATUS["ej_i_drift"])
        self.assertIn("451", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["451"]
        self.assertIn("av zeus-drift-godkand", ordning)
        self.assertIn("run 49145401611", ordning)
        self.assertIn("Självtest i drift: zeus_selftest_kostnad_451 5/5", ordning)
        self.assertIn("Advisors 26/0/173/1", ordning)
        self.assertIn("Kräver 185 och 129", ordning)
        self.assertIn("väntat 5/5", ordning)
        self.assertIn("Inte C-listad", ordning)
        self.assertEqual(RESERVATION["nummer"], 451)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/harness-h6")


if __name__ == "__main__":
    unittest.main()
