"""449: klassprovet (444) väljer klassen granska bara för en modell som är godkänd för granska, annars skriva.

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_forslagsprov_klass_449, 3/3 i kontrollen
efteråt) och av tests/db/forslagsprov_449.sh. Här prövas att filerna gör det de säger: kontrollen överst med 444:s
md5, att textersättningarna finns exakt en gång i 444, att återställningen är exakt omvänd, rättigheterna och listorna.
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

NAMN = "449_forslagsprov_klass.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
SQL444 = (ROOT / "supabase/migrations/444_forslagsprov.sql").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/449.json").read_text(encoding="utf-8"))
MD5 = {"zeus_forslagsprov_starta_444(text)": "079b08912553631d16e67ca892db322c",
       "zeus_forslagsprov_svep_444()": "f69bd91bbba81617c2e77c0d1a1068d2",
       "zeus_selftest_forslagsprov_444()": "c51224f5c09fdac4ee0dcf6ed100b654"}


def par(sql, prefix):
    """Textstyckena ($g1$..$g1$ och $n1$..$n1$) i varje ersättningsblock."""
    ut = []
    for block in re.findall(r"do \$(\w+)\$\n(.*?)\nend \$\1\$;", sql, re.S):
        if not block[0].endswith(prefix):
            continue
        g = re.findall(r"g(\d) constant text := \$g\1\$(.*?)\$g\1\$;", block[1], re.S)
        n = re.findall(r"n(\d) constant text := \$n\1\$(.*?)\$n\1\$;", block[1], re.S)
        if g:
            ut.append((block[0], [x[1] for x in g], [x[1] for x in n]))
    return ut


class Migration449(unittest.TestCase):
    def test_kontroll_overst_med_444s_kallor(self):
        kontroll = SQL[SQL.index("do $kontroll449$"):SQL.index("end $kontroll449$;")]
        self.assertLess(SQL.index("do $kontroll449$"), SQL.index("create function"))
        for f, m in MD5.items():
            self.assertIn(f"md5(pg_get_functiondef('public.{f}'::regprocedure)) is distinct from '{m}'", kontroll)
        self.assertIn("449: redan installerad", kontroll)
        self.assertIn("zeus_granskarprov_version(text,text)", kontroll)

    def test_ersattningarna_finns_exakt_en_gang_i_444(self):
        block = par(SQL, "449")
        self.assertEqual([b[0] for b in block], ["starta449", "svep449", "selftest449"])
        for namn, gamla, nya in block:
            self.assertEqual(len(gamla), len(nya))
            for g, n in zip(gamla, nya):
                self.assertEqual(SQL444.count(g), 1, namn)
                self.assertNotEqual(g, n)
            self.assertIn("zeus_forslagsprov_klass_449(", "".join(nya), namn)

    def test_aterstallningen_ar_exakt_omvand(self):
        fram = {b[0]: (b[1], b[2]) for b in par(SQL, "449")}
        bak = {b[0][:-1]: (b[1], b[2]) for b in par(ROLLBACK, "449r")}
        self.assertEqual(set(fram), set(bak))
        for k, (g, n) in fram.items():
            self.assertEqual(bak[k], (n, g))
        for f, m in MD5.items():
            self.assertIn(f"md5(pg_get_functiondef('public.{f}'::regprocedure)) is distinct from '{m}'", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_forslagsprov_klass_449(text);", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_selftest_forslagsprov_klass_449();", ROLLBACK)
        self.assertNotRegex(ROLLBACK.lower(), r"\b(delete|truncate|drop table|update)\b")

    def test_klassen_som_vaxelns_kandidatgrind(self):
        f = SQL[SQL.index("create function public.zeus_forslagsprov_klass_449"):SQL.index("revoke all on function public.zeus_forslagsprov_klass_449")]
        self.assertIn("security invoker", f)
        self.assertIn("g.klass = 'granska'", f)
        self.assertIn("g.godkand", f)
        self.assertIn("g.promptversion is null or g.promptversion = zeus_granskarprov_version(g.provider, g.model)", f)
        self.assertIn("klass = 'skriva' and provider = p_provider) then 'skriva'", f)

    def test_inget_nytt_schema_eller_api_ratt(self):
        kod = "\n".join(r.split("--", 1)[0] for r in SQL.split("\n")).lower()
        for ord_ in ("create table", "alter table", "create trigger", "create policy", "cron.schedule", "zeus_installningar (", "drop "):
            self.assertNotIn(ord_, kod)
        self.assertNotRegex(kod, r"\bgrant\b")
        self.assertEqual(kod.count("create function"), 2)
        self.assertIn("revoke all on function public.zeus_forslagsprov_klass_449(text) from public, anon, authenticated, service_role;", SQL)
        self.assertIn("revoke all on function public.zeus_selftest_forslagsprov_klass_449() from public, anon, authenticated, service_role;", SQL)

    def test_sjalvtestet_och_kontrollen_efterat(self):
        self.assertIn("array_fill(null::text, array[3])", SQL)
        self.assertIn("if st.alla <> 3 or st.gron <> 3 then", SQL)
        self.assertIn("from public.zeus_selftest_forslagsprov_444() s", SQL)

    def test_listorna(self):
        self.assertNotIn("449", STATUS["ej_i_drift"])
        self.assertIn("449", STATUS["i_drift"])
        self.assertIn("Driftsatt 2026-12-12 16:12 UTC av zeus-drift-godkand", STATUS["driftordning"]["449"])
        self.assertIn("Självtest i drift: zeus_selftest_forslagsprov_klass_449 3/3", STATUS["driftordning"]["449"])
        ordning = STATUS["driftordning"]["449"]
        self.assertIn("väntat 3/3", ordning)
        self.assertIn("Inte C-listad och inte destruktiv", ordning)
        for rel in ("supabase/migrations/" + NAMN, "supabase/rollback/" + NAMN):
            self.assertIn(hashlib.sha256((ROOT / rel).read_bytes()).hexdigest(), ordning)
        self.assertEqual(RESERVATION["nummer"], 449)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/forslagsprov-klass-449")

    def test_slutprovet(self):
        st = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertIn(" 449:1 ", st)
        self.assertIn('if [ "$(basename "$f")" = "449_forslagsprov_klass.sql" ]; then continue; fi', st)
        self.assertIn('sh "$DIR/forslagsprov_449.sh" "$DB"', st)
        self.assertIn("if number == 449:", (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
