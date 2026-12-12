"""443: brytare per uppdragstyp och projekt (H1 i docs/zeus/HARNESS-PLAN.md).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_brytare_443, 7/7 i kontrollen efteråt, i
nummerloopen i tests/db/selftest.sh). Här prövas att filerna gör det de säger: kontrollen överst, att inget befintligt
ersätts eller raderas, att triggrarna aldrig stoppar uppdragets egen ändring, att pausen bara skjuter upp (aldrig nekar),
att byggordrar inte räknas, att läget börjar i skugga, rättigheterna, återställningen och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAMN = "443_brytare.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/443.json").read_text(encoding="utf-8"))
FUNKTIONER = sorted([
    "zeus_brytare_typ_443", "zeus_brytare_orsak_443", "zeus_brytare_scope_443", "zeus_brytare_paus_443",
    "zeus_brytare_bedom_443", "zeus_brytare_lyckat_443", "zeus_brytare_efter_443", "zeus_brytare_fore_443",
    "zeus_selftest_brytare_443",
])


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


KOD = utan_kommentarer(SQL)


def funktion(namn):
    start = KOD.index(f"create function public.{namn}(")
    slut = KOD.index("$fn$;", start) if "$fn$" in KOD[start:start + 400] else KOD.index("$$;", start)
    return KOD[start:slut]


class Migration443(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll443$"):SQL.index("end $kontroll443$;")]
        for text in ("443: redan installerad", "zeus_arende_oppna(jsonb)", "zeus_arende_uppdatera(uuid,text,text,text,text)",
                     "zeus_installning(text)", "nasta_forsok_at", "brytare.lage", "triggrarna finns redan"):
            self.assertIn(text, kontroll)
        self.assertLess(SQL.index("end $kontroll443$;"), SQL.index("insert into zeus_installningar"))
        self.assertLess(SQL.index("end $kontroll443$;"), SQL.index("create table"))

    def test_bara_nya_objekt(self):
        kod = KOD.lower()
        for ord_ in ("create or replace", "alter function", "drop ", "delete from", "truncate ", "cron.schedule",
                     "alter trigger", "disable trigger"):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", KOD)), FUNKTIONER)
        self.assertEqual(re.findall(r"create table public\.(\w+)", KOD), ["zeus_brytare_443"])
        self.assertEqual(re.findall(r"create trigger (\w+)", KOD), ["zeus_zz_brytare_efter_443", "zeus_zz_brytare_fore_443"])
        # Utanför självtestet uppdateras bara 443:s egen tabell, aldrig agent_tasks eller andra befintliga tabeller.
        # Självtestet skriver i agent_tasks bara i undertransaktionen som rullas tillbaka.
        utanfor = KOD[:KOD.index("create function public.zeus_selftest_brytare_443")]
        sjalvtest = KOD[KOD.index("create function public.zeus_selftest_brytare_443"):KOD.index("do $efter443$")]
        self.assertEqual(set(re.findall(r"\bupdate (?!of\b|nowait\b|skip\b)(\w+)", utanfor)), {"zeus_brytare_443"})
        self.assertEqual(set(re.findall(r"insert into (\w+)", utanfor)), {"zeus_installningar", "zeus_brytare_443", "agent_events"})
        self.assertEqual(set(re.findall(r"\bupdate (?!of\b|nowait\b|skip\b)(\w+)", sjalvtest)), {"agent_tasks"})
        self.assertEqual(set(re.findall(r"insert into (\w+)", sjalvtest)), {"agent_tasks"})
        self.assertLess(sjalvtest.index("update agent_tasks"), sjalvtest.index("raise exception 'zeus_selftest_443_rulla_tillbaka';"))

    def test_installningen_borjar_i_skugga(self):
        rad = KOD[KOD.index("insert into zeus_installningar"):KOD.index("create table")]
        self.assertIn("('brytare.lage', '\"skugga\"', '\"skugga\"', 'text', null, null, '^(av|skugga|pa)$'", rad)
        for namn in ("zeus_brytare_efter_443", "zeus_brytare_fore_443"):
            self.assertIn("coalesce(zeus_installning('brytare.lage') #>> '{}', 'skugga')", funktion(namn))

    def test_triggrarna_stoppar_aldrig_uppdraget(self):
        for namn in ("zeus_brytare_efter_443", "zeus_brytare_fore_443"):
            kropp = funktion(namn)
            self.assertIn("exception when others then", kropp)
            self.assertIn("'brytare_443_fel'", kropp)
            self.assertNotIn("raise exception", kropp)
        # Brytarens egna radlås väntar aldrig in en tidsgräns.
        self.assertNotRegex(KOD, r"for update(?! nowait| skip locked)")
        self.assertIn("for update skip locked", funktion("zeus_brytare_fore_443"))
        self.assertIn("for update nowait", funktion("zeus_brytare_bedom_443"))
        self.assertIn("for update nowait", funktion("zeus_brytare_lyckat_443"))
        fore = funktion("zeus_brytare_fore_443")
        # Pausen skjuter bara upp: nasta_forsok_at sätts i läge pa och uppdraget returneras alltid.
        self.assertIn("if v_lage = 'pa' then\n      new.nasta_forsok_at := greatest(coalesce(new.nasta_forsok_at, now()), v_paus);", fore)
        self.assertEqual(fore.count("return null"), 0)
        self.assertIn("for each row when (new.status in ('failed', 'completed') and old.status is distinct from new.status)", KOD)
        self.assertIn("before insert on public.agent_tasks", KOD)

    def test_byggordrar_och_isolering(self):
        typ = funktion("zeus_brytare_typ_443")
        self.assertIn("t like '[BYGGORDER%' then null", typ)
        for namn in ("zeus_brytare_efter_443", "zeus_brytare_fore_443"):
            self.assertIn("projekt_typ is not distinct from 'bygg'", funktion(namn))
        efter = funktion("zeus_brytare_efter_443")
        self.assertIn("zeus_brytare_scope_443(t.goal, t.projekt_id, t.board_project_id, t.workspace_id) = v_scope", efter)
        self.assertIn("zeus_brytare_typ_443(t.goal) = v_typ", efter)
        self.assertIn("interval '14 days'", efter)
        self.assertIn("create unique index zeus_brytare_443_aktiv on public.zeus_brytare_443 (typ, scope_id) where upphavd_at is null;", KOD)
        # Projektet står oftast bara i huvudet ([ROLL:qa <projekt>]); scope tar det före arbetsytan.
        scope = funktion("zeus_brytare_scope_443")
        self.assertIn("coalesce(p_projekt, p_board,", scope)
        self.assertLess(scope.index("[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}"), scope.index("p_workspace)"))
        for namn in ("zeus_brytare_efter_443", "zeus_brytare_fore_443"):
            self.assertIn("zeus_brytare_scope_443(new.goal, new.projekt_id, new.board_project_id, new.workspace_id)", funktion(namn))
        paus = funktion("zeus_brytare_paus_443")
        self.assertIn("b.typ = p_typ and b.scope_id = p_scope", paus)

    def test_trappan_och_arendet(self):
        bedom = funktion("zeus_brytare_bedom_443")
        self.assertIn("p_fore_status is distinct from 'failed' or p_fore_orsak is distinct from p_orsak", bedom)
        self.assertIn("when 1 then interval '1 hour' when 2 then interval '4 hours' else interval '24 hours'", bedom)
        self.assertIn("least(b.steg + 1, 3)", bedom)
        self.assertIn("if p_lage = 'pa' then", bedom)
        self.assertIn("'klass', 'info', 'kalla', 'brytare'", bedom)
        self.assertIn("'migration', '443'", bedom)
        lyckat = funktion("zeus_brytare_lyckat_443")
        self.assertIn("zeus_arende_uppdatera(b.arende_id, 'lost',", lyckat)
        self.assertIn("lyckat_inom_paus = (p_nu < paus_till)", lyckat)

    def test_rls_och_rattigheter(self):
        self.assertIn("alter table public.zeus_brytare_443 enable row level security;", KOD)
        self.assertEqual(len(re.findall(r"create policy", KOD)), 1)
        self.assertIn("create policy zeus_brytare_443_agare on public.zeus_brytare_443 for select to authenticated using (public.is_admin());", KOD)
        self.assertIn("revoke all on public.zeus_brytare_443 from public, anon, authenticated, service_role;", KOD)
        self.assertEqual(re.findall(r"grant [^;]+;", KOD), ["grant select on public.zeus_brytare_443 to authenticated, service_role;"])
        for namn in FUNKTIONER:
            self.assertRegex(KOD, rf"revoke all on function public\.{namn}\([^)]*\) from public, anon, authenticated, service_role;")

    def test_sjalvtestet_rullar_tillbaka(self):
        self.assertIn("raise exception 'zeus_selftest_443_rulla_tillbaka';", SQL)
        st = KOD[KOD.index("create function public.zeus_selftest_brytare_443"):KOD.index("do $efter443$")]
        self.assertEqual(st.count("return next;"), 9)  # 8 prov och en rad om beteendet faller oväntat
        self.assertIn("if st.alla <> 8 or st.gron <> 8 then", SQL)
        # Ett prov går genom de riktiga triggrarna med två projekt som bara står i huvudet.
        self.assertIn("insert into agent_tasks (goal, workspace_id, created_at) values", st)
        self.assertIn("update agent_tasks set status = 'completed' where id = v_ta;", st)
        self.assertIn("not exists (select 1 from zeus_brytare_443 x where x.scope_id = v_pb)", st)
        self.assertIn("443: självtestet lämnade rader i zeus_brytare_443", SQL)

    def test_aterstallning(self):
        rader = [r for r in utan_kommentarer(ROLLBACK).split("\n") if r.strip()]
        self.assertEqual(rader[:2], [
            "drop trigger if exists zeus_zz_brytare_efter_443 on public.agent_tasks;",
            "drop trigger if exists zeus_zz_brytare_fore_443 on public.agent_tasks;",
        ])
        borttagna = sorted(re.findall(r"drop function if exists public\.(\w+)\(", ROLLBACK))
        self.assertEqual(borttagna, FUNKTIONER)
        self.assertIn("drop table if exists public.zeus_brytare_443;", rader)
        self.assertEqual(rader[-1], "delete from public.zeus_installningar where nyckel = 'brytare.lage';")

    def test_listorna(self):
        self.assertNotIn("443", STATUS["ej_i_drift"])
        self.assertIn("443", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["443"]
        self.assertIn("Driftsatt 2026-12-12 09:40 UTC av zeus-drift-godkand", ordning)
        self.assertIn("Självtest i drift: zeus_selftest_brytare_443 8/8", ordning)
        self.assertIn("väntat 8/8", ordning)
        self.assertIn("summabundna drift-ja", ordning)
        self.assertEqual(RESERVATION["nummer"], 443)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/brytare-443")


if __name__ == "__main__":
    unittest.main()
