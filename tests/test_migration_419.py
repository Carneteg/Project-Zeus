"""419: ett byggs uppdrag i felkön körs om när projektrepots main fick en commit efter felet (Tobias 2026-12-06).

Beteendet prövas i databasen (tests/db/felko_omkorning_419.sh och .sql, slutprov 419 i tests/db/selftest.sh) och
molnets steg i cloud/test_felko_repo.py. Här prövas att filerna gör det de säger: kontrollen överst, att ingen befintlig
funktion ersätts och inga rader skrivs, spärrarna, rättigheterna, självtestet och återställningen, provets isolering,
listorna (STATUS, SLUTPROV, CI.md, nattprovet, reservationen), workflow-steget och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "419_felko_kor_om_vid_ny_main.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/felko_omkorning_419.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/felko_omkorning_419.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/419.json").read_text(encoding="utf-8"))
WORKFLOW = (ROOT / ".github/workflows/zeus-project-infrastructure.yml").read_text(encoding="utf-8")
NYA = ["zeus_felko_nattfonster_419", "zeus_felko_omkorning_hinder_419", "zeus_felko_repo_kandidater_419",
       "zeus_felko_repo_signal_419", "zeus_selftest_felko_omkorning_419"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def kropp(namn):
    start = SQL.index("create function public." + namn + "(")
    return SQL[start:SQL.index("\n$$;", start)]


class Migrationen(unittest.TestCase):
    def test_kontrollen_overst_fore_allt_annat(self):
        kod = utan_kommentarer(SQL)
        self.assertLess(kod.index("do $kontroll419$"), kod.index("create function"))
        self.assertIn("raise exception '419: redan installerad; ingenting ändrat.'", SQL)
        for krav in ("zeus_felsignatur(text)", "zeus_byggorder_budget_las(uuid)", "zeus_kanvas_blockerar(uuid)",
                     "zeus_byggplan_sparra(uuid,text)", "zeus_budget_globalt_tak()"):
            self.assertIn("'public." + krav + "'", SQL)

    def test_bara_nya_funktioner_och_inga_rader(self):
        kod = utan_kommentarer(SQL).lower()
        self.assertNotIn("create or replace", kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", kod)), sorted(NYA))
        for ord_ in ("alter table", "create table", "cron.schedule", "insert into zeus_installningar",
                     "insert into zeus_agarbeslut", "drop ", "delete from", "truncate"):
            self.assertNotIn(ord_, kod)
        # Raderna skrivs bara i signalen (agent_events och uppdragets felkö), inte vid installationen.
        self.assertEqual(kod.count("insert into agent_events"), 2)
        self.assertEqual(kod.count("update agent_tasks"), 1)

    def test_sparrarna_i_hindret(self):
        h = kropp("zeus_felko_omkorning_hinder_419")
        for bit in ("zeus_installning('nodstopp')", "zeus_felko_nattfonster_419(", "zeus_felsignatur(t.error) is distinct from 'blockerad'",
                    "o.status not in ('planerad', 'byggs')", "v_plan is distinct from 'godkand'", "zeus_projekt_pausar(",
                    "zeus_kanvas_blockerar(o.id)", "zeus_budget_global_total() >= zeus_budget_globalt_tak()",
                    "zeus_byggorder_kvar_sek(o.id)", "zeus_byggplan_kvar(o.project_id) < 0",
                    "k.status in ('begard', 'startad')", "'felko_omkorning_419') >= 2"):
            self.assertIn(bit, h)
        natt = kropp("zeus_felko_nattfonster_419")
        self.assertIn("'Europe/Stockholm'", natt)
        self.assertIn("time '03:00'", natt)
        self.assertIn("< time '03:45'", natt)

    def test_signalen(self):
        s = kropp("zeus_felko_repo_signal_419")
        self.assertIn("zeus_request_role() not in ('service_role', '')", s)
        self.assertIn("p_sha !~ '^[0-9a-f]{40}$'", s)
        self.assertIn("p_commit_at <= t.felko_at", s)
        self.assertIn("zeus_felko_omkorning_hinder_419(p_task)", s)
        self.assertIn("for update", s)
        self.assertIn("'felko_kor_igen', jsonb_build_object('aktor', 'zeus', 'via', 'felko_repo_419'", s)
        self.assertIn("'felko_omkorning_419'", s)
        self.assertIn("'orsak'", s)
        self.assertIn("where id = p_task and status = 'failed' and i_felko", s)
        self.assertLess(s.index("zeus_byggorder_budget_las"), s.index("from agent_tasks where id = p_task for update"))

    def test_rattigheter(self):
        for fn, args in (("zeus_felko_repo_signal_419", "uuid, text, timestamptz"), ("zeus_felko_repo_kandidater_419", "")):
            self.assertIn(f"revoke all on function public.{fn}({args}) from public, anon, authenticated;", SQL)
            self.assertIn(f"grant execute on function public.{fn}({args}) to service_role;", SQL)
        for fn, args in (("zeus_felko_omkorning_hinder_419", "uuid"), ("zeus_felko_nattfonster_419", "timestamptz"),
                         ("zeus_selftest_felko_omkorning_419", "")):
            self.assertIn(f"revoke all on function public.{fn}({args}) from public, anon, authenticated, service_role;", SQL)
        self.assertNotIn("to authenticated", utan_kommentarer(SQL))
        self.assertNotIn("to anon", utan_kommentarer(SQL))

    def test_sjalvtestet_har_fem_delar(self):
        st = SQL[SQL.index("create function public.zeus_selftest_felko_omkorning_419()"):]
        self.assertEqual(st.count("union all"), 4)

    def test_aterstallningen(self):
        for fn in NYA:
            self.assertIn(f"drop function if exists public.{fn}(", ROLLBACK)
        self.assertNotIn("delete", ROLLBACK.lower())
        self.assertNotIn("update", ROLLBACK.lower())


class Provet(unittest.TestCase):
    def test_isolering(self):
        self.assertIn("case \"$BASE\" in zeus_selftest|zeus_selftest_*)", PROV_SH)
        self.assertIn("\nbegin;\n", PROV_SQL)
        self.assertTrue(PROV_SQL.rstrip().endswith("rollback;"))
        self.assertEqual(len(re.findall(r"pg_temp\.ok419\(", PROV_SQL)) - 1, 19)
        self.assertIn("= 19 ", PROV_SH)
        self.assertIn("= 5/5", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m\d ", PROV_SH)), 4)
        for n in ("407_borttagning_vakter", "411_granskarval_utan_granskare", "412_avstamd_anslutning_provas", "418_plan_sparr"):
            self.assertIn(n, PROV_SH)
        self.assertIn("zeus.felko_419_prov_tid", PROV_SQL)

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]* 364:4 419:4 365:4 ')
        self.assertIn('if [ "$(basename "$f")" = "419_felko_kor_om_vid_ny_main.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 419; then :; elif ! sh "$DIR/felko_omkorning_419.sh" "$DB"', KEDJA)
        self.assertIn("355, 364, 419, 365, 366, 418, 386, 415, 388, 404 |", CI)

    def test_nattprovet_hoppar_over_419(self):
        probe = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        start = probe.index("if number == 419:")
        self.assertIn("continue", probe[start:probe.index("\n            dependency = ", start)])

    def test_workflow_steget(self):
        self.assertIn("run: python -m cloud.felko_repo", WORKFLOW)
        steg = WORKFLOW[WORKFLOW.index("(419)"):]
        self.assertIn("ZEUS_BYGGARE_APP_KEY: ${{ secrets.ZEUS_BYGGARE_APP_KEY }}", steg)
        self.assertNotIn("ZEUS_PRODUKTER_TOKEN", steg)


class Listorna(unittest.TestCase):
    def test_status(self):
        self.assertIn("419", STATUS["ej_i_drift"])
        self.assertNotIn("419", STATUS["i_drift"])
        text = STATUS["driftordning"]["419"]
        self.assertIn(hashlib.sha256(SQL.encode()).hexdigest(), text)
        self.assertIn(hashlib.sha256(ROLLBACK.encode()).hexdigest(), text)
        self.assertIn("supabase/rollback/419_felko_kor_om_vid_ny_main.sql", text)
        self.assertIn("select count(*) filter (where ok is true), count(*) from public.zeus_selftest_felko_omkorning_419()", text)
        self.assertIn("väntat 5/5", text)
        self.assertEqual(text.count("Advisors väntas bli 26/0/168/1 från 26/0/168/1"), 1)

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 419)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/felko-kor-om")
        self.assertEqual(RESERVATION["status"], "reserverad")


if __name__ == "__main__":
    unittest.main()
