"""415: QA-rollen (C13) och rollernas gemensamma väckning.

Beteendet prövas i databasen (tests/db/qa_415.sh och .sql, slutprov 415 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: kontrollen överst, att inget ägarreserverat skrivs (kort, budget, mandat utöver QA:s rad),
att ingen befintlig funktion ersätts, rättigheterna, cron-tiden utanför 03:00–03:45, återställningen och listorna
(STATUS, SLUTPROV, CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "415_qa_roll.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/qa_415.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/qa_415.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/415.json").read_text(encoding="utf-8"))


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def utan_sjalvtest(sql):
    return sql[:sql.index("function public.zeus_selftest_qa_415()")]


class Migration415(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll415$;")
        self.assertLess(SQL.index("do $kontroll415$"), slut)
        self.assertLess(slut, SQL.index("insert into zeus_installningar"))
        self.assertLess(slut, SQL.index("create table public.zeus_qa_prov"))
        self.assertIn("415: redan installerad; ingenting ändrat.", SQL[:slut])

    def test_ersatter_ingen_befintlig_funktion(self):
        ren = utan_kommentarer(SQL)
        namn = re.findall(r"(?i)create\s+(?:or\s+replace\s+)?function\s+public\.([a-z0-9_]+)\(", ren)
        self.assertGreaterEqual(len(namn), 10)
        for n in namn:
            self.assertRegex(n, r"_415$|^zeus_roll_kvar$", n)
        # Kontrollen överst stoppar om någon av dem redan finns, så "or replace" ersätter aldrig något.
        self.assertIn("zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)') is not null", ren)
        self.assertNotRegex(ren, r"(?i)\bdrop\s+(function|trigger|table)")
        self.assertNotRegex(utan_kommentarer(utan_sjalvtest(SQL)), r"(?i)\bdelete\s+from")

    def test_inget_agarreserverat_skrivs(self):
        ren = utan_kommentarer(utan_sjalvtest(SQL))
        for tabell in ("zeus_agarbeslut", "zeus_projektmandat", "zeus_projektbudget", "zeus_byggplaner",
                       "zeus_projektmandat_tillagg"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|update)\s+(public\.)?%s\b" % tabell, tabell)
        # Bara standardbudgeten: rolluppdragen läggs utan egen budget.
        self.assertNotRegex(ren, r"(?i)insert\s+into\s+agent_tasks\s*\([^)]*budget")
        # Enda rollmandatraden är QA:s bedömning.
        self.assertEqual(re.findall(r"insert into public\.zeus_rollmandat \(roll, handling\) values \(([^)]*)\)", ren),
                         ["'qa', 'bedom_leverans'"])

    def test_rattigheter(self):
        ren = utan_kommentarer(SQL)
        grants = re.findall(r"(?i)grant\s+[^;]+;", ren)
        self.assertEqual(sorted(g.strip() for g in grants), sorted([
            "grant select on table public.zeus_qa_prov to authenticated;",
            "grant execute on function public.zeus_qa_vack_415(uuid, text) to service_role;",
        ]))
        self.assertIn("enable row level security", ren)
        self.assertIn("is_admin()", ren)

    def test_cron_samma_fonster_som_400_401_404(self):
        # Kedjans svep går inte under nattpasset (01–03), samma timmar som 400, 401 och 404.
        m = re.search(r"cron\.schedule\('zeus-roller-svep', '([^']+)'", SQL)
        self.assertIsNotNone(m)
        self.assertEqual(m.group(1), "7,17,27,37,47,57 0,3-23 * * *")
        self.assertEqual(SQL.count("cron.schedule("), 1)

    def test_aterstallningen(self):
        self.assertIn("416 eller 417 är installerad", ROLLBACK)
        self.assertIn("cron.unschedule", ROLLBACK)
        self.assertIn("drop table if exists public.zeus_qa_prov;", ROLLBACK)
        self.assertIn("roller.kr_per_dygn", ROLLBACK)
        self.assertIn("qa.automatisk", ROLLBACK)

    def test_provet_kor_mutationer_och_aterstallning(self):
        self.assertIn("qa_415.sql", PROV_SH)
        self.assertIn("supabase/rollback/415_qa_roll.sql", PROV_SH)
        self.assertGreaterEqual(len(re.findall(r"\bm[1-9]\b", PROV_SH)), 7)
        self.assertIn("ANTAL=14", PROV_SH)
        self.assertEqual(PROV_SQL.count("pg_temp.qa_uppdrag("), 13)

    def test_listorna(self):
        # I drift sedan 2026-12-07 (zeus-drift-godkand run 47761410799).
        self.assertNotIn("415", STATUS["ej_i_drift"])
        self.assertIn("415", STATUS["i_drift"])
        self.assertIn("415", STATUS["driftordning"])
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 415:4 (?:\d{3}:\d )*401:2"$')
        self.assertIn("415_qa_roll.sql", KEDJA)
        self.assertIn("qa_415.sh", KEDJA)
        self.assertRegex(CI, r"386, 415, (?:41[6-9], )*388, 404 \|")
        self.assertEqual(RESERVATION["nummer"], 415)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/qa-roll-412")

    def test_sha256_i_status(self):
        text = STATUS["driftordning"]["415"]
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertIn("SQL sha256 " + sql, text)
        self.assertIn("återställningen " + rb, text)
        self.assertIn("zeus_selftest_qa_415(); väntat 6/6", text)

    def test_inga_modell_id(self):
        # Modellen väljer Växeln ur zeus_routing; migrationen nämner bara klassen.
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)claude-|gpt-|gemini-|mimo-")


if __name__ == "__main__":
    unittest.main()
