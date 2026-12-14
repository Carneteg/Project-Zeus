"""450: förslagspanelen i skuggläge (idékö 48, docs/zeus/FORSLAGSPANEL.md steg 2; Tobias 2026-12-10).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_forslagspanel_450, 6/6 i kontrollen efteråt)
och av slutprovet tests/db/forslagspanel_450.sh. Här prövas att filerna gör det de säger: kontrollen överst, en ny
tabell med bara ägarens läspolicy, inga ersatta funktioner eller triggrar, ingen ändring i 431:s tabeller eller 433:s
väg, rättigheten bara för service_role på startfunktionen, 415:s rollväg och 444:s svarskontroll, cron utanför
fönstret, återställningen och listorna.
"""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAMN = "450_forslagspanel_skugga.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/450.json").read_text(encoding="utf-8"))
NYA = ["zeus_forslagspanel_lins_450(int)", "zeus_forslagspanel_skribent_450(uuid)",
       "zeus_forslagspanel_medlemmar_450(int, text)", "zeus_forslagspanel_rollpaket_450()",
       "zeus_forslagspanel_uppdrag_450(uuid, int)", "zeus_forslagspanel_starta_450(uuid)",
       "zeus_forslagspanel_avgor_450(uuid)", "zeus_forslagspanel_svep_450()", "zeus_selftest_forslagspanel_450()"]
TABELL = "zeus_forslagspanel_fynd_450"


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def del_(start, slut):
    i = SQL.index(start)
    return SQL[i:SQL.index(slut, i)]


class Migration450(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = del_("do $kontroll450$", "end $kontroll450$;")
        for namn in ("zeus_roll_vack_415", "zeus_roll_svar_415", "zeus_produktforslag", "zeus_forslagspanel_kontroll_444",
                     "zeus_forslag_text_444", "zeus_forslagsprov_klass_449", "is_admin()", "forslagspanel.skugga",
                     "redan installerad"):
            self.assertIn(namn, kontroll)
        slut = SQL.index("end $kontroll450$;")
        for forst in ("insert into zeus_installningar", "create table", "create function"):
            self.assertLess(slut, SQL.index(forst))

    def test_bara_en_ny_tabell_och_inga_ersatta_funktioner(self):
        kod = utan_kommentarer(SQL).lower()
        # Självtestet ändrar sin egen fixtur (rullas tillbaka); resten av filen rör inte 431:s tabeller.
        utom_st = kod[:kod.index("create function public.zeus_selftest_forslagspanel_450(")]
        self.assertNotIn("update zeus_produktforslag", utom_st)
        for ord_ in ("alter table public.zeus_produktforslag", "create or replace", "create trigger", "drop ",
                     "truncate ", "delete ", "update public.zeus_produktforslag"):
            self.assertNotIn(ord_, kod)
        self.assertEqual(re.findall(r"create table public\.(\w+)", kod), [TABELL])
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", SQL)),
                         sorted(n.split("(")[0] for n in NYA))
        # Utanför självtestet skrivs bara inställningen, händelser och fynden.
        start = SQL.index("create function public.zeus_selftest_forslagspanel_450(")
        utom_st = utan_kommentarer(SQL[:start]).lower()
        self.assertEqual(set(re.findall(r"insert into (\w+)", utom_st)), {"zeus_installningar", "agent_events", TABELL})

    def test_rls_bara_agarens_lasning(self):
        kod = utan_kommentarer(SQL)
        self.assertIn(f"alter table public.{TABELL} enable row level security;", kod)
        self.assertIn(f"revoke all on public.{TABELL} from public, anon, authenticated, service_role;", kod)
        self.assertEqual(re.findall(r"create policy (\w+)", kod), [f"{TABELL}_agaren_laser"])
        self.assertIn("for select to authenticated using (public.is_admin());", kod)
        self.assertEqual(re.findall(r"\bgrant [^;]+;", kod),
                         [f"grant select on public.{TABELL} to authenticated;",
                          "grant execute on function public.zeus_forslagspanel_starta_450(uuid) to service_role;"])
        for namn in NYA:
            self.assertIn(f"revoke all on function public.{namn} from public, anon, authenticated, service_role;", kod)

    def test_starta_gar_rollens_vag_och_ror_inte_forslaget(self):
        starta = del_("create function public.zeus_forslagspanel_starta_450", "-- ================================================================ 8.")
        self.assertIn("zeus_roll_vack_415(", starta)
        self.assertIn("'forslagspanel'", starta)
        self.assertIn("pg_advisory_xact_lock(450, hashtext(p_forslag::text))", starta)
        self.assertIn("forslagspanel.skugga", starta)
        self.assertIn("nodstopp", starta)
        self.assertIn("f.status <> 'forslag'", starta)
        self.assertIn("forslagspanel_omgang", starta)
        # Reserven i 415:s rolltak och påfyllning av en omgång som inte blev hel.
        self.assertIn("zeus_roll_kvar(f.project_id)", starta)
        self.assertIn("v_kvar - v_budget < v_budget", starta)
        self.assertIn("'komplett', jsonb_array_length(vantar) = 0", starta)
        self.assertNotIn("update ", utan_kommentarer(starta).lower())

    def test_medlemmar_kraver_godkant_prov_och_annan_familj(self):
        m = del_("create function public.zeus_forslagspanel_medlemmar_450", "-- ================================================================ 6.")
        self.assertIn("'forslagsprov_avgjort'", m)
        self.assertIn("interval '30 days'", m)
        self.assertIn("zeus_forslagsprov_klass_449(x.provider) is not null", m)
        self.assertIn("zeus_modellanslutning_familj(x.provider) is distinct from zeus_modellanslutning_familj(p_skribent)", m)
        self.assertIn("limit 5", m)

    def test_avgor_anvander_444s_kontroll_en_gang(self):
        a = del_("create function public.zeus_forslagspanel_avgor_450", "-- ================================================================ 9.")
        self.assertIn("zeus_forslagspanel_kontroll_444(", a)
        self.assertIn("zeus_roll_svar_415(", a)
        self.assertIn("'forslagspanel_svar'", a)
        self.assertIn(f"insert into {TABELL}", a)

    def test_svepet_och_cron(self):
        s = del_("create function public.zeus_forslagspanel_svep_450", "-- ================================================================ rättigheter")
        self.assertIn("'forslagspanel_fel'", s)
        self.assertIn("limit 1", s)
        self.assertIn("perform cron.schedule('zeus-forslagspanel-450', '41 * * * *'", SQL)
        self.assertIn("to_regprocedure('cron.schedule(text,text,text)') is not null", SQL)

    def test_sjalvtest_och_kontroll_efterat(self):
        start = SQL.index("create function public.zeus_selftest_forslagspanel_450(")
        st = SQL[start:SQL.index("revoke all on function public.zeus_selftest_forslagspanel_450()", start)]
        self.assertIn("set_config('zeus.produktforslag_fn'", st)
        self.assertIn("if st.alla <> 6 or st.gron <> 6 then", SQL)

    def test_aterstallningen(self):
        for namn in NYA:
            self.assertIn(f"drop function if exists public.{namn};", ROLLBACK)
        self.assertIn("perform cron.unschedule('zeus-forslagspanel-450');", ROLLBACK)
        self.assertIn(f"drop table if exists public.{TABELL};", ROLLBACK)
        self.assertIn("delete from public.zeus_installningar where nyckel = 'forslagspanel.skugga';", ROLLBACK)
        self.assertEqual(utan_kommentarer(ROLLBACK).lower().count("delete "), 1)

    def test_listorna(self):
        self.assertNotIn("450", STATUS["ej_i_drift"])
        self.assertIn("450", STATUS["i_drift"])
        d = STATUS["driftordning"]["450"]
        self.assertIn("Driftsatt 2026-12-13 06:10 UTC av zeus-drift-godkand", d)
        self.assertIn("Självtest i drift: zeus_selftest_forslagspanel_450 6/6", d)
        self.assertIn("väntat 6/6", d)
        self.assertIn("C-listad", d)
        self.assertIn("summabundna drift-ja", d)
        self.assertEqual(RESERVATION["nummer"], 450)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/forslagspanel-skugga-450")
        for rel in ("supabase/migrations/" + NAMN, "supabase/rollback/" + NAMN):
            self.assertIn(hashlib.sha256((ROOT / rel).read_bytes()).hexdigest(), d)

    def test_slutprovet_och_rollen(self):
        st = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertIn(" 450:1 ", st)
        self.assertIn(f'if [ "$(basename "$f")" = "{NAMN}" ]; then continue; fi', st)
        self.assertIn('sh "$DIR/forslagspanel_450.sh" "$DB"', st)
        self.assertTrue((ROOT / "tests/db/forslagspanel_450.sh").is_file())
        self.assertIn("'forslagspanel'", (ROOT / "cloud/test_uppdragshuvud_h7.py").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
