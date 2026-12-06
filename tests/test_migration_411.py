"""411: en byggorder utan granskare räknar inte fram granskarkandidaterna (rött i drift 2026-12-05).

Beteendet prövas i databasen (tests/db/granskarval_411.sh, slutprov 411 i tests/db/selftest.sh). Här prövas att filerna
gör det de säger: kontrollen överst, att bara zeus_granskare_valbar ersätts och att null-vägen ligger före kandidaterna,
att egenskaper och rättigheter är 279:s, att återställningen ger 279:s källa exakt, att inget skrivs, listorna (STATUS,
SLUTPROV, CI.md, reservationen) och sha256 i DRIFT_JA.json.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "411_granskarval_utan_granskare.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
M279 = (MIGRATIONER / "279_objektivt_modellval.sql").read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
DRIFT_JA = json.loads((MIGRATIONER / "DRIFT_JA.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/granskarval_411.sh").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/411.json").read_text(encoding="utf-8"))


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def valbar_279():
    start = M279.index("create or replace function zeus_granskare_valbar(")
    return M279[start:M279.index("$$;", M279.index("as $$", start)) + 3]


class Kallor(unittest.TestCase):
    def test_bara_valbar_och_sjalvtestet_skapas(self):
        ren = utan_kommentarer(SQL)
        skapade = re.findall(r"(?im)^create or replace function public\.(\w+)\(", ren)
        self.assertEqual(sorted(skapade), ["zeus_granskare_valbar", "zeus_selftest_granskarval_411"])
        self.assertNotRegex(ren, r"(?i)\b(drop|alter|truncate|delete|insert|update)\b")
        self.assertNotRegex(ren, r"(?i)\bgrant\b")

    def test_kontrollen_overst_kraver_279s_kalla(self):
        fore = SQL[SQL.index("do $fore411$"):SQL.index("end $fore411$;")]
        self.assertIn("a8a99e7e758c2a04bae4f1318b8668c5", fore)
        self.assertIn("411: redan installerad; ingenting ändrat.", fore)
        self.assertLess(SQL.index("do $fore411$"), SQL.index("create or replace function public.zeus_granskare_valbar"))
        # 279:s källa ger just den md5 som kontrollen kräver (prosrc = texten mellan $$ och $$).
        kalla = re.search(r"as \$\$(.*?)\$\$;", valbar_279(), re.S).group(1)
        self.assertEqual(hashlib.md5(kalla.encode()).hexdigest(), "a8a99e7e758c2a04bae4f1318b8668c5")

    def test_null_vagen_fore_kandidaterna(self):
        start = SQL.index("create or replace function public.zeus_granskare_valbar(")
        kropp = SQL[start:SQL.index("end $$;", start)]
        null = kropp.index("if p_provider is null or p_model is null then\n    return false;")
        self.assertLess(null, kropp.index("zeus_granskare_kandidater()"))
        self.assertEqual(kropp.count("zeus_granskare_kandidater()"), 1)
        self.assertIn("candidate->>'leverantor'=p_provider and candidate->>'modell'=p_model", kropp)
        self.assertIn("returns boolean language plpgsql stable security definer set search_path = public", kropp)
        self.assertIn("revoke all on function public.zeus_granskare_valbar(text,text) from public, anon, authenticated, "
                      "service_role;", SQL)

    def test_sjalvtestet_har_kolumnen_test_och_sex_rader(self):
        self.assertIn("returns table(test text, ok boolean, detalj text)", SQL)
        start = SQL.index("create or replace function public.zeus_selftest_granskarval_411()")
        kropp = SQL[start:SQL.index("end $$;", start)]
        self.assertEqual(kropp.count("return next;"), 6)
        self.assertIn("if v_ok <> 6 or v_n <> 6 then", SQL)

    def test_aterstallningen_ger_279s_kalla_exakt(self):
        self.assertIn(valbar_279(), ROLLBACK)
        self.assertIn("drop function if exists public.zeus_selftest_granskarval_411();", ROLLBACK)
        self.assertIn("a8a99e7e758c2a04bae4f1318b8668c5", ROLLBACK)
        self.assertIn("position('411:' in v_src) = 0", ROLLBACK)


class Listor(unittest.TestCase):
    def test_status_slutprov_ci_och_reservationen(self):
        alla = set(STATUS["i_drift"]) | set(STATUS["ej_i_drift"])
        self.assertIn("411", alla)
        self.assertIn("411", STATUS["driftordning"])
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 411:2 401:2"$')
        self.assertIn('if hoppa 411; then :; elif ! sh "$DIR/granskarval_411.sh" "$DB"; then', KEDJA)
        self.assertIn('= "411_granskarval_utan_granskare.sql" ]; then continue; fi', KEDJA)
        self.assertIn("907, 411, 385, 409, 410, 384, 401 |", CI)
        self.assertEqual(RESERVATION["nummer"], 411)
        self.assertEqual(RESERVATION["agare"], "claude")

    def test_provet_kraver_kastbar_databas_och_proven_rader(self):
        self.assertIn("zeus_selftest|zeus_selftest_*) ;;", PROV_SH)
        for rad in ("självtestet 6/6", "beteendet 3/3", "återställningen ger före-lägets schema",
                    "279:s källa (utan 411) fälls av beteendet"):
            self.assertIn(rad, PROV_SH)

    def test_drift_ja_bunden_till_filen(self):
        ja = DRIFT_JA["migrationer"].get("411")
        self.assertIsNotNone(ja, "411 saknar post i DRIFT_JA.json")
        self.assertEqual(ja["sql_sha256"], hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest())
        self.assertEqual(ja["rollback_sha256"],
                         hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest())
        self.assertIn("Ja, med grindar (Recommended)", ja["citat"])


if __name__ == "__main__":
    unittest.main()
