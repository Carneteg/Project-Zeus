"""431: produktförslagsfasens datamodell bakom spärr (idékö 45, Tobias 2026-12-08).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_produktforslag_431, 7/7 i kontrollen efteråt).
Här prövas att filerna gör det de säger: kontrollen överst, spärren av, RLS och rättigheter, att inget befintligt
ersätts eller raderas, återställningen och listorna (STATUS, reservationen).
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "431_produktforslag.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/431.json").read_text(encoding="utf-8"))
TABELLER = ("zeus_produktforslag", "zeus_produktforslag_fraga", "zeus_agarnotis")
INTERNA = (
    "zeus_produktforslag_aktiv_431()",
    "zeus_produktforslag_vakt_431()",
    "zeus_produktforslag_skillnad_431(zeus_produktforslag, zeus_produktforslag)",
    "zeus_produktforslag_skapa_431(uuid, jsonb)",
    "zeus_produktforslag_fraga_431(uuid, uuid, text, text, text, text)",
    "zeus_produktforslag_svara_431(uuid, text, text)",
    "zeus_produktforslag_fraga_svara_431(uuid, text)",
    "zeus_selftest_produktforslag_431()",
)
AGARENS = (
    "zeus_produktforslag_svara(uuid, text, text)",
    "zeus_produktforslag_fraga_svara(uuid, text)",
    "zeus_agarnotis_last(uuid)",
)


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration431(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll431$;")
        self.assertLess(slut, SQL.index("insert into zeus_installningar"))
        self.assertLess(slut, SQL.index("create table"))
        kontroll = SQL[SQL.index("do $kontroll431$"):slut]
        self.assertIn("redan installerad", kontroll)
        self.assertIn("zeus_avsikt_spara(uuid,text,text,text,text,text,uuid,uuid)", kontroll)

    def test_sparren_ar_av(self):
        self.assertRegex(SQL, r"\('produktforslag\.aktiv', 'false', 'false', 'bool'")
        for fn in ("zeus_produktforslag_skapa_431", "zeus_produktforslag_fraga_431"):
            start = SQL.index("create function public.%s(" % fn)
            kropp = SQL[start:SQL.index("$fn$;", start)]
            self.assertIn("if not zeus_produktforslag_aktiv_431() then", kropp)
        self.assertIn("spärren är inte av efter självtestet", SQL)

    def test_rls_och_rattigheter(self):
        for t in TABELLER:
            self.assertIn("create table %s (" % t, SQL)
        self.assertIn("using (public.is_admin())", SQL)
        self.assertIn("execute format('revoke all on %I from public, anon, authenticated, service_role', t);", SQL)
        self.assertIn("execute format('grant select on %I to authenticated', t);", SQL)
        for fn in INTERNA:
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL)
        for fn in AGARENS:
            self.assertIn("revoke all on function public.%s from public, anon, service_role;" % fn, SQL)
            self.assertIn("grant execute on function public.%s to authenticated;" % fn, SQL)
            namn = fn.split("(")[0]
            start = SQL.index("create function public.%s(" % namn)
            self.assertIn("if not zeus_agarens_session() then", SQL[start:SQL.index("$fn$;", start)])
        grants = re.findall(r"^grant [^;]+;", utan_kommentarer(SQL), flags=re.M)
        self.assertEqual(len(grants), 3)

    def test_inget_befintligt_ersatts_eller_raderas(self):
        kod = utan_kommentarer(SQL).lower()
        self.assertNotIn("create or replace", kod)
        for ord_ in ("drop ", "truncate ", "alter table board_projects", "cron.schedule", "delete from zeus_installningar"):
            self.assertNotIn(ord_, kod)
        uppdaterade = set(re.findall(r"\bupdate (\w+) set\b", kod))
        self.assertEqual(uppdaterade, {"zeus_produktforslag", "zeus_agarnotis", "zeus_produktforslag_fraga", "zeus_installningar"})
        # zeus_installningar uppdateras bara i självtestet, som rullas tillbaka.
        sjalvtest = kod[kod.index("create function public.zeus_selftest_produktforslag_431"):]
        self.assertEqual(kod.count("update zeus_installningar"), sjalvtest.count("update zeus_installningar"))

    def test_granser_i_tabellen(self):
        self.assertIn("jsonb_array_length(funktioner) between 1 and 5", SQL)
        self.assertIn("jsonb_array_length(krav) between 1 and 5", SQL)
        self.assertIn("create unique index zeus_produktforslag_ett_oppet", SQL)
        self.assertIn("create unique index zeus_produktforslag_fraga_ett_amne on zeus_produktforslag_fraga (project_id, amne);", SQL)

    def test_sjalvtest_och_kontroll_efterat(self):
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", SQL)
        self.assertIn("array_fill(null::text, array[7])", SQL)
        self.assertIn("godkänn av ny version med en obesvarad fråga från förra versionen godtogs", SQL)

    def test_godkann_kraver_projektets_fragor(self):
        start = SQL.index("create function public.zeus_produktforslag_svara_431(")
        kropp = SQL[start:SQL.index("$fn$;", start)]
        self.assertIn("where q.project_id = f.project_id and q.svar is null", kropp)
        self.assertNotIn("q.forslag_id = f.id", kropp)

    def test_aterstallning(self):
        self.assertIn("återställningen skulle radera ägarens svar", ROLLBACK)
        for t in TABELLER:
            self.assertIn("drop table if exists public.%s;" % t, ROLLBACK)
        for fn in INTERNA + AGARENS:
            self.assertIn("drop function if exists public.%s;" % fn, ROLLBACK)
        self.assertIn("delete from public.zeus_installningar where nyckel = 'produktforslag.aktiv';", ROLLBACK)
        self.assertLess(ROLLBACK.index("end $ater431$;"), ROLLBACK.index("drop "))
        self.assertLess(ROLLBACK.index("begin;"), ROLLBACK.index("do $ater431$"))
        self.assertTrue(ROLLBACK.rstrip().endswith("commit;"))

    def test_listorna(self):
        self.assertNotIn("431", STATUS["ej_i_drift"])
        self.assertIn("431", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["431"]
        self.assertIn("Advisors väntas bli 26/0/172/1 från 26/0/169/1", ordning)
        self.assertIn("C-listad", ordning)
        self.assertIn("väntat 7/7", ordning)
        self.assertIn("Driftsatt 2026-12-08 ", ordning)
        self.assertIn("zeus_selftest_produktforslag_431 7/7", ordning)
        self.assertEqual(RESERVATION["nummer"], 431)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/produktforslag-431")


if __name__ == "__main__":
    unittest.main()
