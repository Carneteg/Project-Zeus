"""442: ingrepp kopplas till order, projekt eller plattform (gap 1 i mätplanen för Zeus självständighet, Tobias 2026-12-12).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_ingrepp_442, 7/7 i kontrollen efteråt, i
nummerloopen i tests/db/selftest.sh). Här prövas att filerna gör det de säger: kontrollen överst, en ny tabell med RLS
och bara ägarens läspolicy, inga ersatta funktioner, triggrar eller raderingar, rättigheterna, att registreringen inte
litar på current_user i en security definer-funktion, att självtestet rullar tillbaka, återställningen och listorna.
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
NAMN = "442_ingrepp_per_order.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/442.json").read_text(encoding="utf-8"))
FUNKTIONER = ["zeus_ingrepp_registrera", "zeus_selftest_ingrepp_442"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


KOD = utan_kommentarer(SQL)


class Migration442(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll442$"):SQL.index("end $kontroll442$;")]
        self.assertIn("442: redan installerad", kontroll)
        for namn in ("zeus_byggorder", "zeus_merge_rapport", "zeus_arende", "is_admin()"):
            self.assertIn(namn, kontroll)
        self.assertLess(SQL.index("end $kontroll442$;"), SQL.index("create table"))

    def test_bara_nya_objekt(self):
        kod = KOD.lower()
        for ord_ in ("create or replace", "alter function", "drop ", "delete from", "truncate ", "update ",
                     "create trigger", "cron.schedule", "zeus_installningar"):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", KOD)), sorted(FUNKTIONER))
        self.assertEqual(re.findall(r"create table public\.(\w+)", KOD), ["zeus_ingrepp"])
        self.assertEqual(re.findall(r"create view public\.(\w+)", KOD), ["zeus_sjalvstandig_leverans_vecka"])
        self.assertEqual(re.findall(r"alter table public\.(\w+)", KOD), ["zeus_ingrepp"])
        # Den enda insert utanför självtestet är registreringens egen rad.
        sjalvtest = KOD[KOD.index("create function public.zeus_selftest_ingrepp_442"):]
        utanfor = KOD[:KOD.index("create function public.zeus_selftest_ingrepp_442")]
        self.assertEqual(re.findall(r"insert into (\w+)", utanfor), ["zeus_ingrepp"])
        self.assertEqual(re.findall(r"insert into (\w+)", sjalvtest), ["zeus_merge_rapport"])

    def test_rls_och_rattigheter(self):
        self.assertIn("alter table public.zeus_ingrepp enable row level security;", KOD)
        self.assertEqual(re.findall(r"create policy (\w+) on public\.zeus_ingrepp for (\w+) to (\w+) using \(public\.is_admin\(\)\)", KOD),
                         [("zeus_ingrepp_agaren_laser", "select", "authenticated")])
        self.assertEqual(len(re.findall(r"create policy", KOD)), 1)
        self.assertIn("revoke all on public.zeus_ingrepp from public, anon, authenticated, service_role;", KOD)
        self.assertIn("revoke all on public.zeus_sjalvstandig_leverans_vecka from public, anon, authenticated, service_role;", KOD)
        self.assertEqual(re.findall(r"grant [^;]+;", KOD), [
            "grant select on public.zeus_ingrepp to authenticated;",
            "grant execute on function public.zeus_ingrepp_registrera(text, integer, text, uuid, uuid, text) to authenticated, service_role;",
            "grant select on public.zeus_sjalvstandig_leverans_vecka to authenticated;",
        ])
        self.assertIn("revoke all on function public.zeus_selftest_ingrepp_442() from public, anon, authenticated, service_role;", KOD)
        self.assertIn("with (security_invoker = true)", KOD)

    def test_registreringen_kontrollerar_anroparen(self):
        reg = KOD[KOD.index("create function public.zeus_ingrepp_registrera"):KOD.index("create view")]
        # I en security definer-funktion är current_user alltid ägaren; kontrollen får inte bygga på den.
        self.assertNotIn("current_user", reg)
        self.assertIn("session_user::text = 'authenticator'", reg)
        self.assertIn("current_setting('request.jwt.claims', true)", reg)
        self.assertIn("public.is_admin()", reg)
        self.assertIn("ordern % hör inte till projektet %", reg)
        self.assertIn("registrerad_av text not null default session_user", KOD)

    def test_vyn_raknar_ingrepp_och_plattformsmerges(self):
        vy = KOD[KOD.index("create view public.zeus_sjalvstandig_leverans_vecka"):KOD.index("create function public.zeus_selftest")]
        self.assertIn("o.status = 'godkand'", vy)
        self.assertIn("i.skapad_at between o.created_at and o.uppdaterad_at", vy)
        self.assertIn("a.ansvarig in ('claude', 'codex', 'agaren')", vy)
        self.assertIn("m.via_verkstallare is not true", vy)
        self.assertIn("lower(i.repo) = 'carneteg/project-zeus'", vy)
        self.assertIn("generate_series(0, 7)", vy)
        self.assertIn("'Europe/Stockholm'", vy)

    def test_sjalvtestet_rullar_tillbaka(self):
        self.assertIn("raise exception 'zeus_selftest_442_rulla_tillbaka';", SQL)
        st = KOD[KOD.index("create function public.zeus_selftest_ingrepp_442"):KOD.index("do $efter442$")]
        self.assertEqual(st.count("return next;"), 8)  # 7 prov och en rad om beteendet faller oväntat
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", SQL)
        self.assertIn("442: självtestet lämnade rader i zeus_ingrepp", SQL)

    def test_aterstallning(self):
        rader = [r for r in utan_kommentarer(ROLLBACK).split("\n") if r.strip()]
        self.assertEqual(rader, [
            "drop function if exists public.zeus_selftest_ingrepp_442();",
            "drop view if exists public.zeus_sjalvstandig_leverans_vecka;",
            "drop function if exists public.zeus_ingrepp_registrera(text, integer, text, uuid, uuid, text);",
            "drop table if exists public.zeus_ingrepp;",
        ])

    def test_listorna(self):
        self.assertNotIn("442", STATUS["ej_i_drift"])
        self.assertIn("442", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["442"]
        self.assertIn("Driftsatt 2026-12-12", ordning)
        self.assertIn("Kräver 185, 217 och 253", ordning)
        self.assertIn("väntat 7/7", ordning)
        self.assertIn("Inte C-listad", ordning)
        self.assertEqual(RESERVATION["nummer"], 442)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/ingrepp-per-order-442")


if __name__ == "__main__":
    unittest.main()
