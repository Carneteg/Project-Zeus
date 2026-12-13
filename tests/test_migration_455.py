"""455: ägarläget (420) blir klart inom API:ts tidsgräns igen. Samma svar, färre läsningar.

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_agarlage_tid_455, 3/3 i kontrollen efteråt) och
av tests/db/agarlage_tid_455.sh (samma svar före och efter, 420:s beteende 7/7, återställning, mutationer). Här prövas
att filerna gör det de säger: kontrollen överst med 341:s och 420:s md5, att textstyckena finns i 341 och 420 så många
gånger som migrationen kräver, att återställningen är exakt omvänd, att inget raderas och listorna.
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

NAMN = "455_agarlage_inom_tidsgransen.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
SQL341 = (ROOT / "supabase/migrations/341_halsa_utan_modell.sql").read_text(encoding="utf-8")
SQL420 = (ROOT / "supabase/migrations/420_agarlage_en_sanning.sql").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/455.json").read_text(encoding="utf-8"))
MD5 = {"zeus_agarlage()": "b734c67536f0f4a54980de8d74054b32",
       "zeus_halsa_cron_jobb(timestamptz)": "f52421ff73148375b7c29200e783503b"}


def block(sql, namn):
    return sql[sql.index("do $%s$" % namn):sql.index("end $%s$;" % namn)]


def stycken(text):
    """{g1: ..., n1: ...} ur ett block: dollarciterade ($g1$..$g1$) och enkla ('...') konstanter."""
    ut = {k: v for k, v in re.findall(r"([gn]\d) constant text := \$\1\$(.*?)\$\1\$;", text, re.S)}
    ut.update({k: v for k, v in re.findall(r"([gn]\d) constant text := '([^']*)';", text)})
    return ut


class Migration455(unittest.TestCase):
    def test_kontroll_overst_med_341s_och_420s_kallor(self):
        kontroll = block(SQL, "kontroll455")
        self.assertLess(SQL.index("do $kontroll455$"), SQL.index("do $cron455$"))
        self.assertLess(SQL.index("do $kontroll455$"), SQL.index("create function"))
        for f, m in MD5.items():
            self.assertIn(f"md5(pg_get_functiondef('public.{f}'::regprocedure)) is distinct from '{m}'", kontroll)
        self.assertIn("455: redan installerad", kontroll)
        self.assertIn("zeus_selftest_agarlage_420()", kontroll)

    def test_cronfragan_finns_exakt_en_gang_i_341(self):
        s = stycken(block(SQL, "cron455"))
        self.assertEqual(set(s), {"g1", "n1"})
        # 341 skriver frågan i en $q$-sträng; slutet "$q$ using p_nu;" står på samma rad.
        self.assertEqual(SQL341.count(s["g1"]), 1)
        self.assertIn("group by d.jobid", s["n1"])
        self.assertIn("distinct on (d.jobid)", s["n1"])
        self.assertNotIn("left join lateral", s["n1"])
        self.assertIn("d.status = 'succeeded' and d.start_time <= $1", s["n1"])

    def test_halsan_lases_sex_ganger_i_420(self):
        s = stycken(block(SQL, "agarlage455"))
        self.assertEqual(set(s), {"g1", "n1", "g2", "n2"})
        self.assertEqual(s["g1"], "from zeus_halsa h")
        self.assertEqual(SQL420.count(s["g1"]), 6)
        self.assertEqual(SQL420.count(s["g2"]), 1)
        self.assertEqual(s["n2"].count("from zeus_halsa h"), 1)
        self.assertIn("into v_halsa455 from zeus_halsa h;", s["n2"])
        self.assertIn("<> 6 then", block(SQL, "agarlage455"))

    def test_aterstallningen_ar_exakt_omvand(self):
        for fram, bak in (("cron455", "cron455r"), ("agarlage455", "agarlage455r")):
            f, b = stycken(block(SQL, fram)), stycken(block(ROLLBACK, bak))
            self.assertEqual(set(f), set(b), fram)
            for k in f:
                if k.startswith("g"):
                    self.assertEqual(b[k], f["n" + k[1:]], fram + k)
                    self.assertEqual(b["n" + k[1:]], f[k], fram + k)
        self.assertIn("drop function if exists public.zeus_selftest_agarlage_tid_455();", ROLLBACK)
        self.assertNotRegex(ROLLBACK.lower(), r"\b(delete|truncate|drop table|update)\b")

    def test_inget_nytt_schema_ingen_radering_ingen_api_ratt(self):
        kod = "\n".join(r.split("--", 1)[0] for r in SQL.split("\n")).lower()
        for ord_ in ("create table", "alter table", "create index", "create trigger", "create policy", "cron.schedule",
                     "zeus_installningar (", "drop ", "delete ", "truncate", "update "):
            self.assertNotIn(ord_, kod)
        self.assertNotRegex(kod, r"\bgrant\b")
        self.assertEqual(kod.count("create function"), 1)
        self.assertIn("revoke all on function public.zeus_selftest_agarlage_tid_455() from public, anon, authenticated, service_role;", SQL)

    def test_sjalvtestet_och_kontrollen_efterat(self):
        f = SQL[SQL.index("create function public.zeus_selftest_agarlage_tid_455"):SQL.index("revoke all on function public.zeus_selftest_agarlage_tid_455")]
        self.assertIn("security definer", f)
        self.assertIn("except all", f)
        self.assertIn("from public.zeus_selftest_agarlage_420() x", f)
        self.assertIn("'{postgres=X/postgres,authenticated=X/postgres}'", f)
        self.assertIn("if st.alla <> 3 or st.gron <> 3 then", SQL)

    def test_listorna(self):
        self.assertNotIn("455", STATUS["ej_i_drift"])
        self.assertIn("455", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["455"]
        self.assertIn("Driftsatt 2026-12-13 22:56 UTC av zeus-drift-godkand", ordning)
        self.assertIn("väntat 3/3", ordning)
        self.assertIn("Inte C-listad och inte destruktiv", ordning)
        self.assertIn("Advisors väntas bli 26/0/173/1 från 26/0/173/1", ordning)
        for rel in ("supabase/migrations/" + NAMN, "supabase/rollback/" + NAMN):
            self.assertIn(hashlib.sha256((ROOT / rel).read_bytes()).hexdigest(), ordning)
        self.assertEqual(RESERVATION["nummer"], 455)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/agarlage-tidsgrans-454")

    def test_slutprovet(self):
        st = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertIn(" 455:1 ", st)
        self.assertIn('if [ "$(basename "$f")" = "455_agarlage_inom_tidsgransen.sql" ]; then continue; fi', st)
        self.assertIn('sh "$DIR/agarlage_tid_455.sh" "$DB"', st)
        self.assertIn("if number == 455:", (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
