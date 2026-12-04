"""406: spärrättningen (Tobias 2026-12-04, "bygg spärrättningen").

Beteendet prövas i databasen (tests/db/agarko_406.sh och .sql, slutprov 406 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger: inga ersatta funktioner, kontrollen överst, att klassningen bygger på 269:s och stoppvaktens
egna mallar (exakt samma text som producenterna skriver), rättigheterna, återställningen och listorna (STATUS,
SLUTPROV, CI.md, reservationen).
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "406_agarko_rattning.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/agarko_406.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/agarko_406.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/406.json").read_text(encoding="utf-8"))

FUNKTIONER = re.findall(r"(?m)^create function public\.(\w+)\(", SQL)

# Producenternas fasta texter, som klassningen jämför med exakt.
MALL_269_REK = ("'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad "
                "försöksgräns.'")
MALL_269_JA = ("'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, "
               "modellförsök eller budgetändringar startas av svaret.'")
MALL_STOPP_REK = "'Ja – starta delen'"
MALL_STOPP_JA = "'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.'"


def utan_kommentarer(sql):
    return re.sub(r"(?m)--.*$", "", sql)


def kropp(namn):
    start = SQL.index("create function public.%s(" % namn)
    return SQL[start:SQL.index("end $", start)]


class Kallor(unittest.TestCase):
    def test_ingen_befintlig_funktion_ersatts(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)create\s+or\s+replace")
        self.assertNotRegex(ren, r"(?i)\b(drop|alter)\s+(function|trigger|view|table)")
        self.assertNotRegex(ren, r"(?i)create\s+(trigger|table|view)")
        self.assertEqual(sorted(FUNKTIONER), sorted([
            "zeus_agarko_kort_406", "zeus_agarko_dolj_406", "zeus_agarko_svep_406", "zeus_selftest_agarko_406"]))

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll406$"):SQL.index("$kontroll406$;")]
        self.assertLess(SQL.index("$kontroll406$;"), SQL.index("insert into public.zeus_agarko_klass"))
        self.assertIn("406: redan installerad", kontroll)
        for md5 in ("5420bd72df9e139a8c6d9820d4ca0c5d",   # zeus_agarbeslut_routning (253)
                    "76969530552bfdca8846fd3af2d2e343",   # zeus_arende_oppna (253)
                    "2f6d34199dfbbaa072115790d84dad6e",   # zeus_agarko_undantag_404
                    "fa18771c28116f09e30f6d711104c329",   # zeus_agarko_svep_404
                    "f4fbf63752b37d95927b2f3f5630fa17"):  # zeus_avstamning_troskel_403
            self.assertIn("'%s'" % md5, kontroll)
        for kategori in ("budget_over_mandat", "projektstart", "nyckel", "riktning", "nodstopp"):
            self.assertIn("'%s'" % kategori, kontroll)

    def test_inga_befintliga_rader_skrivs_vid_installationen(self):
        toppniva = re.sub(r"(?s)\$\$.*?\$\$|\$(\w+)\$.*?\$\1\$", "", utan_kommentarer(SQL))
        satser = re.findall(r"(?im)^\s*(insert\s+into\s+\S+|update\s+\S+|delete\b)", toppniva)
        self.assertEqual(satser, ["insert into public.zeus_agarko_klass"])
        self.assertEqual(re.findall(r"\('(agarko406-[a-z]+)', 'teknisk'", SQL), ["agarko406-utredning", "agarko406-stoppvakt"])

    def test_klassningen_bygger_pa_producenternas_mallar(self):
        k = kropp("zeus_agarko_kort_406")
        for mall in (MALL_269_REK, MALL_269_JA, MALL_STOPP_REK, MALL_STOPP_JA):
            self.assertIn(mall, re.sub(r"\s*\n\s*", " ", k))
        f269 = (MIGRATIONER / "269_utredning_till_beslut.sql").read_text(encoding="utf-8")
        self.assertIn(MALL_269_REK, f269)
        self.assertIn(MALL_269_JA.replace("'", ""), f269)
        stopp = "".join(p.read_text(encoding="utf-8") for p in MIGRATIONER.glob("[0-9][0-9][0-9]_*.sql"))
        self.assertIn(MALL_STOPP_REK, stopp)
        self.assertIn(MALL_STOPP_JA, stopp)
        # Kostnad, ägarens undantag och ägarmarkeringarna går alltid till ägaren.
        self.assertIn("coalesce(b.kostnad_sek, 0) <> 0", k)
        self.assertIn("zeus_agarko_undantag_404(null, b.kategori, b.kostnad_sek)", k)
        self.assertIn("like 'Behöver ägaren%'", k)
        self.assertIn("u.orsak in ('budget', 'nyckel', 'riktning')", k)
        self.assertIn("insufficient_balance", k)
        self.assertIn("v_kostnad >= zeus_avstamning_troskel_403()", k)
        # Granskningen av #1320 (HÖG 1): ärendets samlade kostnad, inte bara den senaste körningens.
        self.assertIn("greatest(a.antal * (a.underlag ->> 'kostnad_sek')::numeric", k)
        self.assertIn("m.okvitterad_at_315 >= a.skapad_at", k)
        self.assertIn("coalesce(a.antal, 0) < 1", k)
        self.assertIn("b.kategori is distinct from 'riktning'", k)
        self.assertIn("r.ny_kategori is distinct from 'aterupptagning'", k)
        self.assertNotIn("cockpit", k)

    def test_doljningen_som_404(self):
        d = kropp("zeus_agarko_dolj_406")
        self.assertIn("for update", d)
        self.assertIn("status = 'omklassificerad', beslutsklass = 'teknisk', omklassificerad_at = now()", d)
        self.assertIn("where id = p_id and status = 'vantar' and svar is null", d)
        self.assertIn("'kalla', 'agarko_sparr'", d)
        self.assertIn("v_sig := 'agarko404:' || b.bunt;", d)  # 404:s svep stänger ärendet
        self.assertIn("jsonb_build_object('prefix', 'utredning269', 'del', substring(b.bunt from 14))", d)
        svep = kropp("zeus_agarko_svep_406")
        self.assertNotIn("limit", svep)
        self.assertIn("exception when others", svep)
        # Granskningen av #1320 (LÅG 1): högst en felhändelse per kort och dygn.
        self.assertIn("e.data ->> 'agarbeslut_id' = q.id::text and e.created_at > now() - interval '1 day'", svep)
        self.assertIn("cron.schedule('zeus-agarko-svep-406', '8,23,38,53 0,3-23 * * *'", SQL)


class Rattigheter(unittest.TestCase):
    def test_inget_nytt_for_anon_eller_authenticated(self):
        for namn in FUNKTIONER:
            self.assertRegex(SQL, r"revoke all on function public\.%s\([^)]*\) from public, anon, authenticated" % namn,
                             namn)
        grants = re.findall(r"(?m)^grant (\w+) on (?:function )?public\.(\w+)(?:\([^)]*\))? to (\w+);", SQL)
        self.assertEqual(grants, [("execute", "zeus_selftest_agarko_406", "service_role")])
        self.assertNotIn(" to anon", SQL)
        self.assertNotIn(" to authenticated", SQL)

    def test_alla_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"(?s)create function public\.(\w+)\(.*?\bas \$(\w*)\$", SQL):
            self.assertIn("set search_path = public, pg_temp", m.group(0), m.group(1))


class AterstallningOchListor(unittest.TestCase):
    def test_aterstallningen_tar_bort_allt_406_lade(self):
        for namn in FUNKTIONER:
            self.assertRegex(ROLLBACK, r"drop function if exists public\.%s\(" % namn, namn)
        self.assertIn("cron.unschedule('zeus-agarko-svep-406')", ROLLBACK)
        self.assertIn("delete from public.zeus_agarko_klass where bunt_prefix in ('agarko406-utredning', 'agarko406-stoppvakt');",
                      ROLLBACK)
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)\b(update|insert)\b|zeus_agarbeslut|zeus_arende\b")

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b406:3 ')
        self.assertIn('if [ "$(basename "$f")" = "406_agarko_rattning.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/agarko_406.sh" "$DB"', KEDJA)
        self.assertIn("390, 406, 395, 403 |", CI)
        for last in ("395, 403 |", "353, 375", "384, 401 |", "388, 404 |"):
            self.assertIn(last, CI)
        self.assertIn("agarko_406.sql", PROV_SH)
        self.assertIn("= 12", PROV_SH)
        self.assertIn("8/8", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^insert into prov406 select \d+,", PROV_SQL)), 12)
        for kort in ("50abc906", "4ebb1233", "6ff40934"):
            self.assertIn(kort, PROV_SQL)

    def test_status(self):
        self.assertIn("406", STATUS["ej_i_drift"])
        self.assertNotIn("406", STATUS["i_drift"])
        text = STATUS["driftordning"]["406"]
        self.assertIn("Advisors väntas bli 26/0/165/1 från 26/0/165/1.", text)
        self.assertIn("Kräver 253, 269, 270, 403 och 404 i drift", text)
        self.assertIn('"bygg spärrättningen"', text)
        self.assertIn("public.zeus_selftest_agarko_406()", text)
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertIn("SQL sha256 %s, återställningen %s" % (sql, rb), text)
        ordning = list(STATUS["driftordning"])
        self.assertLess(ordning.index("404"), ordning.index("406"))

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 406)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/agarko-sparr-406")


if __name__ == "__main__":
    unittest.main()
