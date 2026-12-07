"""416: rådslaget (C12).

Beteendet prövas i databasen (tests/db/radslag_416.sh och .sql, slutprov 416 i tests/db/selftest.sh); arbetarens
familjelås i tests/test_worker_familj_416.py. Här prövas att filerna gör det de säger: kontrollen överst, att inget
ägarreserverat skrivs utanför rådslagets kort, att ingen befintlig funktion ersätts, rättigheterna, återställningen,
att affärsfrågorna alltid går till ägaren och listorna (STATUS, SLUTPROV, CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "416_radslag.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
ROLLBACK_415 = (ROOT / "supabase/rollback/415_qa_roll.sql").read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/radslag_416.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/radslag_416.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/416.json").read_text(encoding="utf-8"))
AFFAR = ("pris", "kanal", "kund", "pengar", "juridik", "publicering")


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def utan_sjalvtest(sql):
    return sql[:sql.index("function public.zeus_selftest_radslag_416()")]


class Migration416(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll416$;")
        self.assertLess(slut, SQL.index("insert into zeus_installningar"))
        self.assertLess(slut, SQL.index("create table public.zeus_radslag"))
        self.assertIn("416: redan installerad; ingenting ändrat.", SQL[:slut])
        self.assertIn("zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)') is null", SQL[:slut])

    def test_ersatter_ingen_befintlig_funktion(self):
        ren = utan_kommentarer(SQL)
        namn = re.findall(r"(?i)create\s+(?:or\s+replace\s+)?function\s+public\.([a-z0-9_]+)\(", ren)
        self.assertGreaterEqual(len(namn), 9)
        for n in namn:
            self.assertRegex(n, r"_416$|^zeus_radslag_starta$", n)
        self.assertNotRegex(ren, r"(?i)\bdrop\s+(function|trigger|table)")
        self.assertNotRegex(utan_kommentarer(utan_sjalvtest(SQL)), r"(?i)\bdelete\s+from")
        self.assertNotIn("zeus_roller_svep_415", ren)

    def test_inget_agarreserverat_skrivs(self):
        ren = utan_kommentarer(utan_sjalvtest(SQL))
        for tabell in ("zeus_projektmandat", "zeus_projektbudget", "zeus_byggplaner", "zeus_rollmandat",
                       "zeus_projektmandat_tillagg", "zeus_byggorder"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|update)\s+(public\.)?%s\b" % tabell, tabell)
        # Ägarkortet läggs men besvaras aldrig av 416; svaret kommer bara från ägaren.
        self.assertEqual(len(re.findall(r"(?i)insert\s+into\s+zeus_agarbeslut\b", ren)), 1)
        self.assertNotRegex(ren, r"(?i)update\s+(public\.)?zeus_agarbeslut\b")
        self.assertNotRegex(ren, r"(?i)insert\s+into\s+agent_tasks")

    def test_affarsfragor_gar_alltid_till_agaren(self):
        avgor = SQL[SQL.index("function public.zeus_radslag_avgor_416("):SQL.index("function public.zeus_radslag_ur_uppdrag_416(")]
        self.assertIn("v_affar := r.kategori in (%s);" % ", ".join("'%s'" % k for k in AFFAR), avgor)
        self.assertIn("elsif ka ->> 'val' = kb ->> 'val' and not v_affar and v_mandat then", avgor)
        self.assertIn("'radslag', 'affar'", SQL)

    def test_rattigheter(self):
        ren = utan_kommentarer(SQL)
        grants = re.findall(r"(?i)grant\s+[^;]+;", ren)
        self.assertEqual(sorted(g.strip() for g in grants), sorted([
            "grant select on table public.zeus_radslag to authenticated;",
            "grant execute on function public.zeus_radslag_starta(uuid, text, jsonb, jsonb, text, text, text) to service_role;",
        ]))
        self.assertIn("enable row level security", ren)

    def test_aterstallningen_och_415(self):
        self.assertIn("417 är installerad", ROLLBACK)
        self.assertIn("drop table if exists public.zeus_radslag;", ROLLBACK)
        self.assertIn("delete from public.zeus_agarko_klass where bunt_prefix = 'radslag';", ROLLBACK)
        # 415:s återställning vägrar när 416 finns; signaturen måste vara 416:s.
        self.assertIn("to_regprocedure('public.zeus_radslag_starta(uuid,text,jsonb,jsonb,text,text,text)')", ROLLBACK_415)
        self.assertIn("create or replace function public.zeus_radslag_starta(p_project uuid, p_kategori text, p_fraga jsonb, p_alternativ jsonb,\n  p_kalla text, p_ref text, p_handling text)", SQL)

    def test_provet_kor_mutationer_och_aterstallning(self):
        self.assertIn("radslag_416.sql", PROV_SH)
        self.assertIn("supabase/rollback/416_radslag.sql", PROV_SH)
        self.assertIn("415_qa_roll.sql", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m[0-9] ", PROV_SH)), 7)
        self.assertIn("ANTAL=14", PROV_SH)
        self.assertEqual(len(re.findall(r"insert into prov416 values \((\d+),", PROV_SQL)), 14)

    def test_listorna(self):
        # I drift sedan 2026-12-07 (zeus-drift-godkand run 47781505663).
        self.assertNotIn("416", STATUS["ej_i_drift"])
        self.assertIn("416", STATUS["i_drift"])
        self.assertIn("416", STATUS["driftordning"])
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 415:4 416:2 (?:\d{3}:\d )*401:2"$')
        self.assertIn("416_radslag.sql", KEDJA)
        self.assertIn("radslag_416.sh", KEDJA)
        self.assertIn("373, 416, 907, ", CI)
        self.assertEqual(RESERVATION["nummer"], 416)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/radslag-413")

    def test_sha256_i_status(self):
        text = STATUS["driftordning"]["416"]
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertIn("SQL sha256 " + sql, text)
        self.assertIn("återställningen " + rb, text)
        self.assertIn("zeus_selftest_radslag_416(); väntat 6/6", text)

    def test_inga_modell_id(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)claude-|gpt-|gemini-|mimo-")


if __name__ == "__main__":
    unittest.main()
