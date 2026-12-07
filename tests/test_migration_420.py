"""420: en sanning för ägarens tal (Tobias 2026-12-06, fas 1 "En sanning", Etapp 0 Sanning & frys).

Beteendet prövas i databasen (tests/db/agarlage_420.sh och .sql, slutprov 420 i tests/db/selftest.sh) och i sidan
(sites-admin/test-v3-en-sanning.cjs). Här prövas att filerna gör det de säger: bara nya funktioner, kontrollen överst,
ägarvakten, att inga rader skrivs, rättigheterna, att klassningen är densamma som sidans, pulsskyddet, takens namn,
återställningen, provets isolering, listorna (STATUS, SLUTPROV, CI.md, nattprovet, kontrakt.yml, reservationen),
kontraktet och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "420_agarlage_en_sanning.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/agarlage_420.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/agarlage_420.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/420.json").read_text(encoding="utf-8"))
KONTRAKT = json.loads((ROOT / "contracts/rpc/zeus_agarlage.response.schema.json").read_text(encoding="utf-8"))
KLIENT = (ROOT / "sites-admin/v3/src/js/37-agarlage.js").read_text(encoding="utf-8")
VANTAR_JS = (ROOT / "sites-admin/v3/src/js/41c-vantar.js").read_text(encoding="utf-8")
NYA = ["zeus_agarlage_tid", "zeus_agarlage_klass", "zeus_agarlage_motsagelse", "zeus_agarlage_vantar", "zeus_agarlage",
       "zeus_selftest_agarlage_420"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def kropp(namn):
    start = SQL.index("create function public.%s(" % namn)
    tagg = re.search(r"\bas (\$\w*\$)", SQL[start:])
    forsta = start + tagg.end()
    return SQL[forsta:SQL.index(tagg.group(1), forsta)]


class Kallor(unittest.TestCase):
    def test_bara_nya_funktioner(self):
        self.assertEqual(sorted(re.findall(r"(?m)^create function public\.(\w+)\(", SQL)), sorted(NYA))
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)create\s+or\s+replace")
        self.assertNotRegex(ren, r"(?i)\b(drop|alter)\s+(function|trigger|view|table)")
        self.assertNotRegex(ren, r"(?i)\bcreate\s+(table|trigger|view|policy)\b")
        self.assertNotIn("cron.", ren)

    def test_inga_rader_skrivs(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)\b(insert\s+into|update\s+\w+\s+set|delete\s+from|truncate)\b")

    def test_kontrollen_overst(self):
        kontroll = SQL[SQL.index("do $kontroll420$"):SQL.index("$kontroll420$;")]
        self.assertLess(SQL.index("$kontroll420$;"), SQL.index("create function"))
        self.assertIn("420: redan installerad; ingenting ändrat.", kontroll)
        for o in ("zeus_projektens_lage()", "zeus_driftstatus()", "zeus_halsa", "zeus_felko", "zeus_cell_ekonomi",
                  "zeus_workspaces", "zeus_rokprov_lage", "zeus_tekniska_arenden_lage", "zeus_moln_korningar"):
            self.assertIn(o, kontroll)

    def test_agarvakten_och_sakerheten(self):
        k = kropp("zeus_agarlage")
        self.assertLess(k.index("if not public.is_admin() then"), k.index("zeus_agarlage_vantar()"))
        self.assertIn("raise exception 'zeus_spärr: bara ägaren läser ägarläget'", k)
        huvud = SQL[SQL.index("create function public.zeus_agarlage()"):SQL.index("create function public.zeus_agarlage()") + 200]
        self.assertIn("stable security definer set search_path = public, pg_temp", huvud)
        for namn in ("zeus_agarlage_tid", "zeus_agarlage_klass", "zeus_agarlage_motsagelse", "zeus_agarlage_vantar"):
            huvud = SQL[SQL.index("create function public.%s(" % namn):]
            huvud = huvud[:huvud.index(" as $")]
            self.assertNotIn("security definer", huvud, namn)

    def test_rattigheter(self):
        ratt = SQL[SQL.index("do $ratt420$"):SQL.index("$ratt420$;")]
        for sig in ("zeus_agarlage()", "zeus_agarlage_vantar()", "zeus_agarlage_tid(timestamptz)",
                    "zeus_agarlage_klass(text, jsonb)", "zeus_agarlage_motsagelse(text, text)", "zeus_selftest_agarlage_420()"):
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % sig, ratt)
        self.assertEqual(re.findall(r"grant execute on function public\.([\w(), ]+) to ([\w, ]+);", ratt),
                         [("zeus_agarlage()", "authenticated")])

    def test_sjalvtestet_las_bara(self):
        k = kropp("zeus_selftest_agarlage_420")
        self.assertNotRegex(k, r"(?i)\b(insert|update|delete)\b")
        self.assertEqual(len(re.findall(r"return query select '\d\. ", k)), 5)


class Innehall(unittest.TestCase):
    def test_klassningen_ar_sidans(self):
        """Varje orsakstext i sidans vantarKlass finns ordagrant i serverns klassning, och tvärtom."""
        js = VANTAR_JS[VANTAR_JS.index("function vantarKlass("):VANTAR_JS.index("// PR-numret i en")]
        k = kropp("zeus_agarlage_klass")
        js_texter = set(re.findall(r"(?:beslut|hanteras)\('([^']+)'\)", js))
        sql_texter = set(re.findall(r"'orsak', '([^']+)'", k))
        self.assertTrue(js_texter)
        self.assertEqual(js_texter - sql_texter, set(), "texter som saknas i servern")
        for fast in ("Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus.",
                     "ÅTGÄRD: AVFÄRDA ORSAK: RIKTNING", "Ditt ja att starta", "cockpit272:"):
            self.assertIn(fast, VANTAR_JS)
            self.assertIn(fast, k)
        for kalla in ("moln_okvitterad", "samma_fel", "system_ci", "merge_vakt", "ddl_vakt", "selftest"):
            self.assertIn("'%s'" % kalla, k)

    def test_vantar_utan_radtak_och_med_sidans_nycklar(self):
        k = kropp("zeus_agarlage_vantar")
        self.assertNotRegex(k, r"(?i)\blimit\b")
        for nyckel in ("'ko-' || r.id", "'lage-' || (e ->> 'project_id') || '-'", "'drift-' || r.nummer",
                       "'arbete-' || r.nyckel", "'arende-' || r.id"):
            self.assertIn(nyckel, k)

    def test_felkon_ar_count(self):
        k = kropp("zeus_agarlage")
        self.assertIn("'antal', (select count(*) from zeus_felko)", k)
        self.assertNotRegex(k[k.index("'felko'"):k.index("'halsa'")], r"(?i)\blimit\b")

    def test_ogiltig_tid_faller_inte_kallan(self):
        k = kropp("zeus_agarlage")
        self.assertNotIn("(d ->> 'kontrollerad_at')::timestamptz end", k)
        self.assertEqual(k.count("exception when others then\n          v_ogiltig := true;"), 2)

    def test_pulsskyddet(self):
        self.assertIn("select case when p is null or p < timestamptz '1970-01-02 00:00:00+00' then null else p end",
                      kropp("zeus_agarlage_tid"))
        self.assertIn("'puls', 'vilar_eller_okand'", kropp("zeus_agarlage"))

    def test_taken_har_namn_och_kallor(self):
        k = kropp("zeus_agarlage")
        self.assertIn("'etikett', 'Totaltak för hela Zeus'", k)
        self.assertIn("i.nyckel = 'budget.manadstak_totalt_sek'", k)
        self.assertIn("'etikett', 'Zeus egen drift'", k)
        self.assertIn("w.slug = 'zeus'", k)
        self.assertNotRegex(utan_kommentarer(k), r"\b500\b")

    def test_station_och_fas(self):
        k = kropp("zeus_agarlage")
        self.assertIn("'station', v_station", k)
        self.assertIn("'fas', v_fas, 'fas_steg', v_steg", k)
        self.assertIn("p_station = 'mal' and p_fas in ('Idé', 'Validering')", kropp("zeus_agarlage_motsagelse"))


class Aterstallning(unittest.TestCase):
    def test_tar_bort_exakt_420(self):
        self.assertEqual(sorted(re.findall(r"drop function if exists public\.(\w+)\(", ROLLBACK)), sorted(NYA))
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)\b(insert|update|delete|create|alter)\b")


class Prov(unittest.TestCase):
    def test_provet_ar_isolerat(self):
        self.assertIn("case \"$BASE\" in zeus_selftest|zeus_selftest_*) ;;", PROV_SH)
        self.assertIn('DB="${BASE}_agarlage420_$$"', PROV_SH)
        self.assertIn("trap cleanup EXIT", PROV_SH)
        self.assertTrue(PROV_SQL.rstrip().endswith("rollback;"))
        # Driftstatusen byts bara i provets transaktion (prov 7), aldrig i kedjans databas.
        self.assertLess(PROV_SQL.index("create or replace function public.zeus_driftstatus()"), PROV_SQL.rindex("rollback;"))
        self.assertGreater(PROV_SQL.index("create or replace function public.zeus_driftstatus()"), PROV_SQL.index("begin;"))
        self.assertEqual(len(re.findall(r"raise notice '420 OK: [1-7] ", PROV_SQL)), 7)
        for m in ("mutera 1 ", "mutera 2 ", "mutera 3 ", "mutera 4 ", "mutera 5 "):
            self.assertIn(m, PROV_SH)

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 352:2 420:2 353:3 ')
        self.assertIn('if [ "$(basename "$f")" = "420_agarlage_en_sanning.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 420; then :; elif ! sh "$DIR/agarlage_420.sh" "$DB"; then echo "prov 420 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertIn("| `slut-2` | Basen, sedan 339, 341, 412, 352, 420, 356,", CI)

    def test_nattprovet_hoppar_over_420(self):
        probe = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        start = probe.index("if number == 420:")
        self.assertIn("continue", probe[start:probe.index("\n            dependency = ", start)])

    def test_klientprovet_i_ci(self):
        kontrakt = (ROOT / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8")
        self.assertIn("node sites-admin/test-v3-en-sanning.cjs", kontrakt)


class Listor(unittest.TestCase):
    def test_status(self):
        self.assertNotIn("420", STATUS["ej_i_drift"])
        self.assertIn("420", STATUS["i_drift"])
        text = STATUS["driftordning"]["420"]
        self.assertTrue(text.startswith("Ej i drift."))
        self.assertIn(hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), text)
        self.assertEqual(len(re.findall(r"Advisors väntas bli \d+/\d+/\d+/\d+ från \d+/\d+/\d+/\d+", text)), 1)
        self.assertIn("Advisors väntas bli 26/0/169/1 från 26/0/168/1", text)

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 420)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/agarlage-en-sanning")
        self.assertEqual(RESERVATION["status"], "reserverad")


class Kontrakt(unittest.TestCase):
    def test_kontraktet_foljer_svaret(self):
        k = kropp("zeus_agarlage")
        for nyckel in KONTRAKT["required"]:
            self.assertIn("'%s'" % nyckel, k, nyckel)
        self.assertEqual(KONTRAKT["properties"]["version"], {"const": 420})
        self.assertIn("'version', 420", k)
        v = kropp("zeus_agarlage_vantar")
        for nyckel in KONTRAKT["properties"]["vantar"]["required"]:
            self.assertIn("'%s'" % nyckel, v, nyckel)

    def test_sidan_laser_kallan_och_provar_kontraktet(self):
        self.assertIn('@contract("rpc/zeus_agarlage.response.schema.json")', KLIENT)
        self.assertIn("sb.rpc('zeus_agarlage')", KLIENT)
        self.assertIn("n===d.vantar.antal", KLIENT)
        self.assertNotRegex(KLIENT, r"\.(insert|update|upsert|delete)\(")


if __name__ == "__main__":
    unittest.main()
