"""489: planerarens instruktion om FLÖDE-rader, före flodesprov.aktiv = true (437, docs/zeus/KRAVPROV.md).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_flodesprov_planerare_489, 6/6 i kontrollen
efteråt). Här prövas att filerna gör det de säger: en enda exakt textinsättning i zeus_nasta_plan_lagg bakom
flodesprov.aktiv, planeringsmallen orörd, inga nya tabeller eller rättigheter, att instruktionens exempel följer 437:s
regel och molnets steg, återställningen och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT))
import migrationsstatus  # noqa: E402
from cloud import flodesprov  # noqa: E402

MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "489_flodesprov_planerare.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las(ROOT)
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/489.json").read_text(encoding="utf-8"))
NYA = ["zeus_flodesprov_instruktion_489()", "zeus_flodesprov_infoga_489(text)", "zeus_selftest_flodesprov_planerare_489()"]
FORE = "68f7b4c4d22a6dcb7028a8c7be78d5b8"
EFTER = "eab6ea8f96f68d73fe7658af33c75569"


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration489(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll489$"):SQL.index("end $kontroll489$;")]
        for namn in ("zeus_selftest_flodesprov_planerare_489", "zeus_flodesprov_regler_437", "zeus_installning",
                     FORE, "{postgres=X/postgres}|postgres|true|search_path=public"):
            self.assertIn(namn, kontroll)
        self.assertLess(SQL.index("end $kontroll489$;"), SQL.index("create function"))

    def test_bara_en_insattning_och_inga_tabeller_eller_rattigheter(self):
        kod = utan_kommentarer(SQL).lower()
        for ord_ in ("create table", "alter table", "create policy", "row level security", "create or replace",
                     "drop ", "delete ", "truncate ", "update ", "insert ", "cron.schedule", "create trigger", "grant "):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", SQL)),
                         sorted(n.split("(")[0] for n in NYA))
        for namn in NYA:
            self.assertIn(f"revoke all on function public.{namn} from public, anon, authenticated, service_role;", SQL)
        self.assertEqual(SQL.count("execute replace(fore, a, b);"), 1)
        self.assertIn("/ length(a) <> 1 then", SQL)
        self.assertNotIn("zeus_byggplan_planeringsmal(uuid)", utan_kommentarer(SQL))

    def test_insattningen_ar_bakom_sparren(self):
        byt = SQL[SQL.index("do $byt489$"):SQL.index("end $byt489$;")]
        self.assertIn("zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb", byt)
        self.assertIn("v_mal := zeus_flodesprov_infoga_489(v_mal);", byt)
        # 367 godtar efter 363:s svarsformat bara 356:s stycke: instruktionen sätts in före den sista regelraden.
        infoga = SQL[SQL.index("create function public.zeus_flodesprov_infoga_489"):]
        self.assertIn("E'\\n\\nRegler: 1–20 delar i ordning.'", infoga)
        # Ett mål som 363 kapat (också mitt i svarsformatet) lämnas orört, så att 367 kan bygga om det.
        self.assertIn("fq := strpos(reverse(coalesce(p_mal, '')), reverse(f));", infoga)
        self.assertIn("q := strpos(reverse(fore), reverse(r));", infoga)
        self.assertIn('"klass": "koda-liten"}]}', infoga)
        self.assertIn("h constant text := E'\\n\\nLärdomar från tidigare byggordrar (';", infoga)
        self.assertIn("(alla projekt)", infoga)
        instr = SQL[SQL.index("create function public.zeus_flodesprov_instruktion_489"):SQL.index("create function public.zeus_flodesprov_infoga_489")]
        self.assertNotIn("Regler:", instr)
        x7 = (ROOT / "tests/db/flodesprov_planerare_489.sql").read_text(encoding="utf-8")
        self.assertIn("stoppad_omplanering_367", x7)
        self.assertIn("nytt underkänt prov med flodesprov.aktiv på", x7)
        self.assertIn("svarsformatet i infoga är inte 367:s v_format", x7)
        self.assertIn("v_mal := zeus_byggplan_planeringsmal(p_projekt);", byt)

    def test_kontrollsummorna_flyttas_och_aterstalls(self):
        # 409:s och 439:s självtester låser zeus_nasta_plan_lagg (466). 489 flyttar summorna, återställningen tillbaka.
        par = [(FORE, EFTER), ("631a5cf2cdc943bf1de8117176b9ff8c", "03ff9b66d515262d5d9539ea94ec61ad"),
               ("cc958088a2014522240e6178c1b32194", "49a28882b926f8387cc39383b680be3a")]
        summor = SQL[SQL.index("do $summor489$"):SQL.index("end $summor489$;")]
        for fore, efter in par:
            self.assertIn(fore, SQL)
            self.assertIn(efter, SQL)
            self.assertIn(fore, ROLLBACK)
            self.assertIn(efter, ROLLBACK)
        self.assertIn("'zeus_selftest_planstopp_409()', '631a5cf2cdc943bf1de8117176b9ff8c', '03ff9b66d515262d5d9539ea94ec61ad'", summor)
        self.assertIn("'zeus_selftest_kritisk_omforsok_439()', 'cc958088a2014522240e6178c1b32194', '49a28882b926f8387cc39383b680be3a'", summor)
        self.assertIn("raise exception '489: okänt självtest", summor)
        self.assertIn("raise exception '489: oväntad följdändring", summor)
        byt = SQL[SQL.index("do $byt489$"):SQL.index("end $byt489$;")]
        self.assertIn(f"is distinct from '{EFTER}' then", byt)
        # X7 prövar 489 efter 485, och selftest.sh hoppar över den i nummerloopen.
        selftest = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertIn('"489_flodesprov_planerare.sql" ]; then continue; fi', selftest)
        x7 = (ROOT / "tests/db/incidentprov_907.sh").read_text(encoding="utf-8")
        self.assertLess(x7.index("k1_overifierad_485.sql"), x7.index("flodesprov_planerare_489.sql"))

    def test_exemplet_foljer_437_och_molnet(self):
        instr = SQL[SQL.index("create function public.zeus_flodesprov_instruktion_489"):SQL.index("revoke all on function public.zeus_flodesprov_instruktion_489")]
        rad = re.search(r"\|\| E'(FLÖDE: [^\\]+)\\n'", instr).group(1)
        m = re.match(r'^FLÖDE: ([a-z][a-z0-9_-]{0,62}) [|] ([^|]+)$', rad)
        self.assertIsNotNone(m)
        steg = [s.strip() for s in m.group(2).split(";")]
        self.assertLessEqual(len(steg), 8)
        self.assertTrue(steg[-1].startswith('vänta på "'))
        self.assertTrue(steg[0].startswith("gå till /"))
        self.assertEqual(flodesprov.GOR, ("ga_till", "klicka", "fyll_i", "vanta"))
        for ord_ in ("högst 8 steg", "högst 5 flöden", "sista steget är vänta på", "börjar med /", "80 tecken",
                     "unikt i delen", "900 tecken", "[QA ...]", "utan ; | eller citattecken", "inga ? # eller å ä ö"):
            self.assertIn(ord_, instr)

    def test_sjalvtestet_skriver_ingenting(self):
        start = SQL.index("create function public.zeus_selftest_flodesprov_planerare_489(")
        st = utan_kommentarer(SQL[start:SQL.index("$fn$;", start)]).lower()
        for ord_ in ("update ", "insert ", "delete "):
            self.assertNotIn(ord_, st)
        self.assertEqual(st.count("return next;"), 6)
        self.assertIn("where ok) <> 6 then", SQL)

    def test_aterstallningen(self):
        for namn in NYA:
            self.assertIn(f"drop function if exists public.{namn};", ROLLBACK)
        self.assertIn(FORE, ROLLBACK)
        byt = SQL[SQL.index("do $byt489$"):SQL.index("end $byt489$;")]
        # Återställningen tar bort exakt de rader som insättningen lade till.
        rader = re.findall(r"\|\| (E'[^\n]+\\n')", byt)
        self.assertEqual(len(rader), 3)
        for rad in rader:
            self.assertIn(rad, ROLLBACK)
        self.assertNotIn("delete ", ROLLBACK.lower())

    def test_listorna(self):
        # Driftsatt 2026-12-20 12:25 UTC av zeus-drift-godkand (run 50624739082): självtest 6/6, 409 och 439 4/4.
        self.assertIn("489", STATUS["i_drift"])
        self.assertIn("väntat 6/6", STATUS["driftordning"]["489"])
        self.assertIn("Advisors väntas bli 43/0/178/1 från 43/0/178/1", STATUS["driftordning"]["489"])
        self.assertEqual(RESERVATION["nummer"], 489)
        self.assertEqual(RESERVATION["gren"], "claude/flodesprov-489-rubrik")


if __name__ == "__main__":
    unittest.main()
