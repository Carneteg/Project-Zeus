"""440: projektledaren ser om ett tidigare beslut blev utfört, och en omkörning som nattfönstret nekade prövas igen.

Beteendet prövas i databasen av tests/db/beslut_utfall_440.sh (slutprov 440: självtest 5/5, beteende 9/9, återställning
och nio mutationer). Här prövas att filerna gör det de säger: kontrollen överst innan något ändras, att bara de fyra
funktionerna ändras med exakta textinsättningar och md5-kontroll, att inget raderas och inga rättigheter ges, att
återställningen är exakt omvänd, och listorna (vantar/440.json med sha256, SLUTPROV, CI.md, reservationen).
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

MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "440_beslut_utfall.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/440.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/beslut_utfall_440.sh").read_text(encoding="utf-8")
MD5 = {
    "zeus_projektledare_mal(uuid,text,jsonb)": ("4b93c49f9f0918cdf02be2280a91deaf", "511525228294d589526c235c3bdcf238"),
    "zeus_projektledare_steg_390(uuid)": ("3ffadf93e257c9716f887aaf93d3fcbb", "781ee3613e8cffcb56ab0a475722cd63"),
    "zeus_selftest_projektledare_fore_plan_410()": ("27f855b5349c3867dd0b5a7317d9cdf3", "6098a3e06209c300c8b6e3fadb9a12d3"),
    "zeus_selftest_projektledare_agerar_425()": ("f59a564bca68099f498418594ec60d98", "3cf38c650af2f93a3429bcb243e31586"),
}


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def block(text, namn):
    return text[text.index("do $%s$" % namn):text.index("end $%s$;" % namn)]


def konstant(text, namn, tagg):
    return re.search(r"%s constant text := \$%s\$(.*?)\$%s\$;" % (namn, tagg, tagg), text, re.S).group(1)


def sha(namn):
    return hashlib.sha256(namn.read_bytes()).hexdigest()


class Migration440(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll440$;")
        for annat in ("do $mal440$", "do $steg440$", "do $sjalvtest440$", "create function public.zeus_selftest_beslut_utfall_440"):
            self.assertLess(slut, SQL.index(annat))
        kontroll = block(SQL, "kontroll440")
        self.assertIn("440: redan installerad", kontroll)
        for fn, (fore, _efter) in MD5.items():
            self.assertIn("'public.%s', '%s'" % (fn, fore), kontroll)
        self.assertIn("{postgres=X/postgres,service_role=X/postgres}|postgres|true|v|search_path=public, pg_temp,lock_timeout=500ms",
                      kontroll)

    def test_bara_exakta_insattningar_med_md5(self):
        kod = utan_kommentarer(SQL).lower()
        for ord_ in ("drop ", "delete from", "truncate ", "alter table", "create or replace", "grant ", "update ", "insert "):
            self.assertNotIn(ord_, kod)
        self.assertEqual(kod.count("execute replace("), 4)
        mal = block(SQL, "mal440")
        self.assertIn("execute replace(replace(v_def, k_ankare, k_ny || k_ankare), k_tak, k_tak_ny);", mal)
        self.assertIn("k_tak constant text := $t$left(v_underlag::text, 10000)$t$;", mal)
        self.assertIn("k_tak_ny constant text := $t$left((v_underlag - 'tidigare_beslut')::text, 16000)\n"
                      "      || coalesce(E'\\nTidigare beslut (440; JSON, alltid hela, nyast först): ' || (v_underlag -> 'tidigare_beslut')::text, '')$t$;", mal)
        self.assertIn("'%s'" % MD5["zeus_projektledare_mal(uuid,text,jsonb)"][1], mal)
        steg = block(SQL, "steg440")
        self.assertIn("execute replace(v_def, k_ankare, k_ankare || k_ny);", steg)
        self.assertIn("'%s'" % MD5["zeus_projektledare_steg_390(uuid)"][1], steg)
        st = block(SQL, "sjalvtest440")
        for fn in ("zeus_selftest_projektledare_fore_plan_410()", "zeus_selftest_projektledare_agerar_425()"):
            self.assertIn("'%s'" % MD5[fn][1], st)
        for b in (mal, steg):
            self.assertIn("står inte exakt en gång. Ingenting ändrat.", b)

    def test_utfallet_i_underlaget(self):
        ny = konstant(block(SQL, "mal440"), "k_ny", "n")
        self.assertIn("'id', d.id, 'verkstalld', d.verkstalld,", ny)
        self.assertIn("where e.event_type in ('projektledare_agerar_425', 'projektledare_steg_390')", ny)
        self.assertIn("and e.data ->> 'beslut' = d.id::text", ny)
        self.assertIn("and e.data ->> 'project_id' = p_project::text", ny)
        self.assertIn("order by e.event_type = 'projektledare_agerar_425' desc, e.created_at desc, e.id desc", ny)
        self.assertIn("'detalj', left(e.data ->> 'detalj', 200)", ny)

    def test_nattfonstret(self):
        ny = konstant(block(SQL, "steg440"), "k_ny", "n")
        self.assertIn("if a.orsak = 'omkorning_nekad_425' and public.zeus_felko_nattfonster_419(v_nu) then", ny)
        self.assertIn("a.nasta_at := least(a.uppfoljning_at,", ny)
        self.assertIn("((v_nu at time zone 'Europe/Stockholm')::date + time '03:46') at time zone 'Europe/Stockholm');", ny)

    def test_sjalvtest_och_kontroll_efterat(self):
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", SQL)
        st = SQL[SQL.index("create function public.zeus_selftest_beslut_utfall_440()"):SQL.index("do $efter440$")]
        self.assertEqual(st.count("return next;"), 5)
        self.assertIn("revoke all on function public.zeus_selftest_beslut_utfall_440() from public, anon, authenticated, service_role;", SQL)

    def test_aterstallning_ar_exakt_omvand(self):
        self.assertEqual(konstant(ROLLBACK, "m_bort", "n"), konstant(block(SQL, "mal440"), "k_ny", "n"))
        self.assertEqual(konstant(ROLLBACK, "s_bort", "n"), konstant(block(SQL, "steg440"), "k_ny", "n"))
        for fn, (fore, efter) in MD5.items():
            self.assertIn("'%s'" % fore, ROLLBACK, fn)
        self.assertIn("drop function if exists public.zeus_selftest_beslut_utfall_440();", ROLLBACK)
        self.assertIn("execute replace(v_def, t_bort, $t$left(v_underlag::text, 10000)$t$);", ROLLBACK)
        self.assertIn("t_bort constant text := $t$left((v_underlag - 'tidigare_beslut')::text, 16000)", ROLLBACK)
        self.assertNotIn("delete from", utan_kommentarer(ROLLBACK).lower())

    def test_provet(self):
        self.assertIn("ANTAL=9", PROV)
        self.assertEqual(len(re.findall(r"(?m)^mutera m\d+ ", PROV)), 9)
        self.assertIn('test "$r" = 5/5', PROV)

    def test_listorna(self):
        self.assertNotIn("440", STATUS["ej_i_drift"])
        self.assertIn("440", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["440"]
        self.assertIn("Driftsatt 2026-12-10 12:18 UTC av zeus-drift-godkand", ordning)
        self.assertIn("Självtest i drift: zeus_selftest_beslut_utfall_440 5/5", ordning)
        self.assertIn("sha256 migration " + sha(MIGRATIONER / NAMN), ordning)
        self.assertIn("återställning " + sha(ROOT / "supabase/rollback" / NAMN), ordning)
        self.assertIn("Självtest: select * from zeus_selftest_beslut_utfall_440(); väntat 5/5", ordning)
        self.assertIn("Inte C-listad", ordning)
        for fn, (fore, efter) in MD5.items():
            self.assertIn("%s -> %s" % (fore, efter), ordning, fn)
        self.assertIn(" 426:4 430:4 440:4 ", KEDJA)
        self.assertIn('if [ "$(basename "$f")" = "440_beslut_utfall.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 440; then :; elif ! sh "$DIR/beslut_utfall_440.sh" "$DB"', KEDJA)
        self.assertIn("| `slut-4` | Basen, sedan 332, 336, 337, 340, 440, 342,", CI)
        self.assertEqual(RESERVATION["nummer"], 440)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/projektledare-utfall")


if __name__ == "__main__":
    unittest.main()
