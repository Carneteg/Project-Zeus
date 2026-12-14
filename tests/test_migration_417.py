"""417: supporten (supportagent och supportchef, bara testpersoner).

Beteendet prövas i databasen (tests/db/support_417.sh och .sql, slutprov 417 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: kontrollen överst, att bara testpersoner tas emot, att rollpaketen står ordagrant, att inget
skickas utåt och inget ägarreserverat skrivs, att rollmandatet inte ändras, rättigheterna, cron-tiden, återställningen
och listorna (STATUS, SLUTPROV, CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "417_support.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
ROLLBACK_416 = (ROOT / "supabase/rollback/416_radslag.sql").read_text(encoding="utf-8")
ROLLBACK_415 = (ROOT / "supabase/rollback/415_qa_roll.sql").read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/support_417.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/support_417.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/417.json").read_text(encoding="utf-8"))
ROLLER = ROOT / "docs/zeus/roller"


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def utan_sjalvtest(sql):
    return sql[:sql.index("function public.zeus_selftest_support_417()")]


class Migration417(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll417$;")
        self.assertLess(slut, SQL.index("alter table public.zeus_rollhandelse"))
        self.assertLess(slut, SQL.index("create table public.zeus_support_arende"))
        self.assertIn("417: redan installerad; ingenting ändrat.", SQL[:slut])
        self.assertIn("zeus_radslag_starta(uuid,text,jsonb,jsonb,text,text,text)') is null", SQL[:slut])

    def test_bara_testpersoner(self):
        self.assertIn("testperson boolean not null check (testperson)", SQL)
        self.assertIn("if p_testperson is distinct from true then", SQL)
        self.assertIn("BK-B 6", SQL)
        # Ingen e-postadress eller mobilnummer i frågan, och kundreferensen är en pseudonym.
        self.assertIn("fraga !~* '[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}'", SQL)
        self.assertIn("kund_ref ~ '^[a-z0-9_-]{2,40}$'", SQL)

    def test_rollpaketen_star_ordagrant(self):
        for fil in ("supportagent.md", "supportchef.md", "_gemensamt.md"):
            text = (ROLLER / fil).read_text(encoding="utf-8")
            self.assertIn("$rp$" + text + "$rp$", SQL, fil)

    def test_inget_skickas_utat_och_inget_agarreserverat_skrivs(self):
        ren = utan_kommentarer(utan_sjalvtest(SQL))
        for tabell in ("zeus_projektmandat", "zeus_projektbudget", "zeus_byggplaner", "zeus_rollmandat",
                       "zeus_projektmandat_tillagg", "zeus_byggorder", "zeus_utskick"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|update|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        self.assertNotRegex(ren, r"(?i)net\.http_|http_post|pg_net")
        self.assertEqual(len(re.findall(r"(?i)insert\s+into\s+zeus_agarbeslut\b", ren)), 1)
        self.assertNotRegex(ren, r"(?i)update\s+(public\.)?zeus_agarbeslut\b")
        self.assertNotRegex(ren, r"(?i)insert\s+into\s+agent_tasks")
        self.assertNotRegex(ren, r"(?i)\bdelete\s+from")

    def test_bara_roll_loggens_villkor_andras(self):
        ren = utan_kommentarer(SQL)
        self.assertEqual(re.findall(r"(?i)alter table (public\.\w+)", ren),
                         ["public.zeus_rollhandelse", "public.zeus_rollhandelse", "public.zeus_support_arende"])
        self.assertNotRegex(ren, r"(?i)create\s+or\s+replace\s+function\s+public\.zeus_rollhandelse")
        namn = re.findall(r"(?i)create\s+(?:or\s+replace\s+)?function\s+public\.([a-z0-9_]+)\(", ren)
        for n in namn:
            self.assertRegex(n, r"_417$|^zeus_support_ta_emot$", n)

    def test_rattigheter_och_cron(self):
        ren = utan_kommentarer(SQL)
        grants = re.findall(r"(?i)grant\s+[^;]+;", ren)
        self.assertEqual(sorted(g.strip() for g in grants), sorted([
            "grant select on table public.zeus_support_arende to authenticated;",
            "grant execute on function public.zeus_support_ta_emot(uuid, text, text, boolean) to service_role;",
        ]))
        self.assertEqual(re.findall(r"cron\.schedule\('([^']+)', '([^']+)'", SQL),
                         [("zeus-support-svep", "9,39 0,3-23 * * *")])

    def test_aterstallningen_och_tidigare(self):
        self.assertIn("cron.unschedule('zeus-support-svep')", ROLLBACK)
        self.assertIn("drop table if exists public.zeus_support_arende;", ROLLBACK)
        self.assertIn("check (roll in ('pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi'));", ROLLBACK)
        self.assertIn("raderas bara med ägarens SQL-villkor", ROLLBACK)
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)delete\s+from\s+public\.zeus_rollhandelse")
        for rb in (ROLLBACK_416, ROLLBACK_415):
            self.assertIn("to_regclass('public.zeus_support_arende') is not null", rb)

    def test_provet_kor_mutationer_och_aterstallning(self):
        self.assertIn("support_417.sql", PROV_SH)
        self.assertIn("supabase/rollback/417_support.sql", PROV_SH)
        self.assertIn("416_radslag.sql", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m[0-9]+ ", PROV_SH)), 11)
        self.assertIn("ANTAL=16", PROV_SH)
        self.assertEqual(len(re.findall(r"insert into prov417 values \((\d+),", PROV_SQL)), 16)

    def test_listorna(self):
        # I drift sedan 2026-12-07 (zeus-drift-godkand run 47784073995).
        self.assertNotIn("417", STATUS["ej_i_drift"])
        self.assertIn("417", STATUS["i_drift"])
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 416:2 417:3 (?:\d{3}:\d )*401:2"$')
        self.assertIn("417_support.sql", KEDJA)
        self.assertIn("support_417.sh", KEDJA)
        self.assertIn("390, 417, 392, 405, 395, 403 |", CI)
        self.assertEqual(RESERVATION["nummer"], 417)
        self.assertEqual(RESERVATION["gren"], "claude/support-roll-414")

    def test_sha256_i_status(self):
        text = STATUS["driftordning"]["417"]
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertIn("SQL sha256 " + sql, text)
        self.assertIn("återställningen " + rb, text)
        self.assertIn("zeus_selftest_support_417(); väntat 6/6", text)


if __name__ == "__main__":
    unittest.main()
