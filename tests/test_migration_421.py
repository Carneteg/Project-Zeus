"""421: en oenighet i rådslaget (416) utanför affärsfrågorna går till samma projekts projekt-vd, inte till ägaren.

Beteendet prövas i databasen (tests/db/radslag_teknik_421.sh och .sql, slutprov 421 i tests/db/selftest.sh). Här prövas
att filerna gör det de säger: kontrollen överst, att bara två 416-funktioner byts med exakt textersättning och
md5-kontroll, att affärsfrågor och handlingar utanför mandatet fortfarande går till ägaren, att inget ägarreserverat
skrivs, rättigheterna, återställningen och listorna (STATUS, SLUTPROV, CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "421_radslag_teknik_till_projektvd.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
SQL_416 = (MIGRATIONER / "416_radslag.sql").read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/radslag_teknik_421.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/radslag_teknik_421.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/421.json").read_text(encoding="utf-8"))
AFFAR = ("pris", "kanal", "kund", "pengar", "juridik", "publicering")
MD5_FORE = {"avgor": "8fae86caf01cd3d37408fd0450918946", "sjalvtest": "2fc2def79e5317473daeac694cb4e2b9"}
MD5_EFTER = {"avgor": "0418f546f9275fbd73b3974b9461dccc", "sjalvtest": "3752d42ab377740ca0eb59884892fc57"}


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def block(sql, namn):
    start = sql.index("do $%s$" % namn)
    return sql[start:sql.index("end $%s$;" % namn, start)]


class Migration421(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll421$;")
        self.assertLess(slut, SQL.index("do $avgor421$"))
        self.assertLess(slut, SQL.index("create function public.zeus_selftest_radslag_teknik_421()"))
        kontroll = SQL[:slut]
        self.assertIn("421: redan installerad; ingenting ändrat.", kontroll)
        self.assertIn("421 kräver 416 (rådslaget) och 253 (ärendena)", kontroll)
        for md5 in MD5_FORE.values():
            self.assertIn(md5, kontroll)
        self.assertIn("'{postgres=X/postgres}|true|search_path=public, pg_temp'", kontroll)

    def test_exakt_textersattning_en_gang(self):
        for namn in ("avgor421", "sjalvtest421"):
            b = block(SQL, namn)
            self.assertIn("/ length(s_gammal) <> 1 then", b)
            self.assertIn("execute replace(fore, s_gammal, s_ny);", b)
        # Det som ersätts står ordagrant i 416, en gång.
        gammal = re.search(r"s_gammal constant text := \$g\$(.*?)\$g\$;", block(SQL, "avgor421"), re.S)[1]
        self.assertEqual(SQL_416.count(gammal), 1)
        self.assertEqual(SQL_416.count("zeus_radslag_starta(pid, 'teknik', fr, alt, 'zeus', 'selftest:2', null)"), 1)

    def test_affarsfragor_och_mandatet_gar_till_agaren(self):
        ny = re.search(r"s_ny constant text := \$n\$(.*?)\$n\$;", block(SQL, "avgor421"), re.S)[1]
        self.assertIn("  elsif not v_affar and v_mandat then", ny)
        self.assertIn("v_status := 'ofullstandigt';", ny)
        self.assertIn("'project_id', r.project_id", ny)
        self.assertIn("'ansvarig', 'zeus'", ny)
        self.assertIn("'signatur', 'radslag:' || r.id", ny)
        self.assertNotIn("zeus_agarbeslut", ny)
        # Ägarens gren (else) och affärsklassningen i 416 rörs inte.
        self.assertTrue(ny.rstrip().endswith("else"))
        self.assertIn("v_affar := r.kategori in (%s);" % ", ".join("'%s'" % k for k in AFFAR), SQL_416)

    def test_inget_agarreserverat_skrivs_och_inga_nya_rattigheter(self):
        ren = utan_kommentarer(SQL)
        for tabell in ("zeus_projektmandat", "zeus_projektbudget", "zeus_byggplaner", "zeus_rollmandat",
                       "zeus_projektmandat_tillagg", "zeus_byggorder", "zeus_agarbeslut", "zeus_installningar"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|update|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        self.assertNotRegex(ren, r"(?i)\bgrant\b")
        self.assertNotRegex(ren, r"(?i)\b(drop|truncate|alter\s+table|create\s+table|create\s+trigger)\b")
        self.assertIn("revoke all on function public.zeus_selftest_radslag_teknik_421() from public, anon, authenticated, service_role;", ren)
        namn = re.findall(r"(?i)create\s+(?:or\s+replace\s+)?function\s+public\.([a-z0-9_]+)\(", ren)
        self.assertEqual(namn, ["zeus_selftest_radslag_teknik_421"])

    def test_sjalvtestet_kravs_efter_installationen(self):
        efter = SQL[SQL.index("do $efter421$"):]
        self.assertIn("if st.alla <> 3 or st.gron <> 3 then", efter)

    def test_aterstallningen(self):
        for md5 in list(MD5_FORE.values()) + list(MD5_EFTER.values()):
            self.assertIn(md5, ROLLBACK)
        self.assertIn("drop function public.zeus_selftest_radslag_teknik_421();", ROLLBACK)
        self.assertIn("421 är inte installerad; ingenting ändrat.", ROLLBACK)
        # Återställningen återger 416:s text ordagrant: omvänd ersättning av samma två textstycken.
        ny = re.search(r"s_ny constant text := \$n\$(.*?)\$n\$;", block(SQL, "avgor421"), re.S)[1]
        gammal = re.search(r"s_gammal constant text := \$g\$(.*?)\$g\$;", block(SQL, "avgor421"), re.S)[1]
        self.assertIn("a_ny constant text := $n$" + ny + "$n$;", ROLLBACK)
        self.assertIn("a_gammal constant text := $g$" + gammal + "$g$;", ROLLBACK)

    def test_provet_kor_mutationer_och_aterstallning(self):
        self.assertIn("radslag_teknik_421.sql", PROV_SH)
        self.assertIn("supabase/rollback/421_radslag_teknik_till_projektvd.sql", PROV_SH)
        for n in ("415_qa_roll.sql", "416_radslag.sql", "417_support.sql"):
            self.assertIn(n, PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m[0-9] ", PROV_SH)), 4)
        self.assertIn("ANTAL=8", PROV_SH)
        self.assertEqual(len(re.findall(r"insert into prov421 values \((\d+),", PROV_SQL)), 8)

    def test_listorna(self):
        self.assertIn("421", STATUS["ej_i_drift"])
        self.assertNotIn("421", STATUS["i_drift"])
        ej = STATUS["ej_i_drift"]
        # 421 kräver 416: 416 är i drift eller står före 421.
        self.assertTrue("416" in STATUS["i_drift"] or ej.index("416") < ej.index("421"))
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 416:2 417:3 421:3 (?:\d{3}:\d )*401:2"$')
        self.assertIn('= "421_radslag_teknik_till_projektvd.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/radslag_teknik_421.sh" "$DB"', KEDJA)
        self.assertIn("358, 389, 421, 390, 417, 392, 405, 395, 403 |", CI)
        self.assertEqual(RESERVATION["nummer"], 421)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/radslag-teknik-421")

    def test_sha256_i_status(self):
        text = STATUS["driftordning"]["421"]
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertIn("SQL sha256 " + sql, text)
        self.assertIn("återställningen " + rb, text)
        self.assertIn("zeus_selftest_radslag_teknik_421(); väntat 3/3", text)


if __name__ == "__main__":
    unittest.main()
