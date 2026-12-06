"""410: projektledaren före första planen, ägargrinden per åtgärdsklass, produktbevis före lansering och hinder.

Beteendet prövas i databasen (tests/db/projektledare_fore_plan_410.sh och .sql, slutprov 410 i tests/db/selftest.sh).
Här prövas att filerna gör det de säger: kontrollen överst, de exakta ersättningarna och deras md5-värden i migrationen,
självtestet och återställningen, att inget ägarreserverat skrivs (kort, budget, mandat, godkännanden), att inga
projekt ansluts av migrationen, att provets fixturer inte skriver positiva kvitton, rättigheterna, listorna (STATUS,
SLUTPROV, CI.md, reservationen) och sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "410_projektledare_fore_plan.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/projektledare_fore_plan_410.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/projektledare_fore_plan_410.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/410.json").read_text(encoding="utf-8"))
PROBE = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")

# Ersatta funktioner: före (driftens 2026-12-04, md5 av pg_get_functiondef) och efter.
ERSATTA = {
    "zeus_projektledare_steg_390(uuid)": ("f95dea2942a7f9b7ee168f6be3cf2a8d", "6742daf2ff1ec8d81d44301cc8607157"),
    "zeus_selftest_nasta_steg_230()": ("e3cc4b489342a51bc412ad43b7adb7db", "6916a43690b65a0d66ce1467744ccf00"),
    "zeus_fore261_selftest_beslutsrouting_253()": ("74c69c71fada0d9d5f501d6f036fa642", "9c141494b9275ced6dbf02b7735b746b"),
    "zeus_selftest_beteende_262()": ("7223b57880556cbe851de2f12ffcee18", "8530c7101e9bf544333827fc556799c8"),
    "zeus_selftest_g0_388()": ("87854081a2b0cb24c9881ba57562c62f", "36d34296c8769fe803cd4e980a457769"),
}
VY_FORE = "d27b57e2af15aea6b970d3b7c5633022"
KRAV_ID = "f4100000-0000-4000-8000-000000000410"
# 409 (#1339) och 394 (#1233) ersätter dessa; 410 får inte röra dem.
ANDRAS = ["zeus_plan_omforsok_356", "zeus_nasta_plan_lagg", "zeus_byggplan_planera", "zeus_selftest_g0_kedja_400",
          "zeus_uppdrag_kravd_formaga", "zeus_projektslut_atgard_390", "zeus_projektslut_kvitton_390",
          "zeus_projektledare_start_390", "zeus_projektledare_svep_390"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration410(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll410$"):SQL.index("end $kontroll410$;")]
        self.assertLess(SQL.index("end $kontroll410$;"), SQL.index("create table public."))
        self.assertIn("410: redan installerad; ingenting ändrat.", kontroll)
        self.assertIn(ERSATTA["zeus_projektledare_steg_390(uuid)"][0], kontroll)
        self.assertIn(VY_FORE, kontroll)
        self.assertIn("zeus_fasgrind_typ_check", kontroll)

    def test_md5_ar_samma_i_migrationen_sjalvtestet_och_aterstallningen(self):
        sjalvtest = SQL[SQL.index("create function public.zeus_selftest_projektledare_fore_plan_410()"):]
        for fn, (fore, efter) in ERSATTA.items():
            self.assertIn(fore, SQL, fn)
            self.assertIn(efter, SQL, fn)
            self.assertIn(fore, ROLLBACK, fn)
            self.assertIn(efter, ROLLBACK, fn)
        self.assertIn(ERSATTA["zeus_projektledare_steg_390(uuid)"][1], sjalvtest)
        self.assertIn(VY_FORE, ROLLBACK)

    def test_ror_inte_409_394_eller_390_ovriga(self):
        ren = utan_kommentarer(SQL)
        for fn in ANDRAS:
            self.assertNotRegex(ren, r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\b" % fn, fn)
        # Bara 390:s steg och fyra självtester ersätts genom pg_get_functiondef + execute.
        ersatta = set(re.findall(r"'public\.([a-z0-9_]+)\([^)]*\)'(?:::regprocedure)?, '[0-9a-f]{32}'", ren))
        self.assertEqual(ersatta, {"zeus_selftest_nasta_steg_230", "zeus_fore261_selftest_beslutsrouting_253",
                                   "zeus_selftest_beteende_262"})
        self.assertNotRegex(ren, r"(?i)\bdrop\s+(function|trigger|table)")
        self.assertNotIn("cron.schedule", ren)
        self.assertNotRegex(ren, r"(?i)create\s+trigger")

    def test_inget_agarreserverat_skrivs(self):
        # Ankarna ($a$…$a$) är text ur de äldre självtesterna som 410 letar efter, inte 410:s egna satser.
        ren = re.sub(r"\$a\$.*?\$a\$", "", utan_kommentarer(SQL), flags=re.S)
        for tabell in ("zeus_agarbeslut", "zeus_projektmandat", "zeus_projektmandat_tillagg", "zeus_modell_godkannande",
                       "zeus_installningar", "zeus_projekt_leveranskvitton", "zeus_byggplaner", "zeus_budget"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|update|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        self.assertNotIn("zeus_agarbeslut_skapa", ren)
        self.assertNotIn("zeus_projektmandat_tillagg_lagg", ren)

    def test_migrationen_ansluter_inga_projekt(self):
        ren = utan_kommentarer(SQL)
        topp = ren[:ren.index("create function")]
        self.assertNotIn("zeus_projektledare_arbete_390", topp.split("$kontroll410$")[-1])
        # Bara startfunktionen skriver arbetsläget; inga anrop utanför funktionskroppar.
        self.assertEqual(len(re.findall(r"insert into zeus_projektledare_arbete_390", ren)), 1)
        self.assertNotRegex(ren, r"(?im)^\s*select\s+(public\.)?zeus_projektledare_start_(390|410)\(")
        self.assertNotRegex(ren, r"(?im)^\s*perform\s+(public\.)?zeus_projektledare_start_(390|410)\(")

    def test_rattigheter(self):
        self.assertIn("grant execute on function public.zeus_projektledare_start_410(uuid) to service_role;", SQL)
        self.assertIn("grant execute on function public.zeus_produktbevis_410(uuid) to authenticated, service_role;", SQL)
        grants = re.findall(r"(?im)^grant [^;]+;", utan_kommentarer(SQL))
        self.assertEqual(len([g for g in grants if "execute" in g]), 2)
        for tabell in ("zeus_projektledare_hinder_410", "zeus_projektledare_start_410"):
            self.assertIn("alter table public.%s enable row level security;" % tabell, SQL)
            self.assertIn("revoke all on public.%s from public, anon, authenticated, service_role;" % tabell, SQL)

    def test_produktbeviset_och_kontraktet(self):
        self.assertIn("values ('%s', 'produktbevis'" % KRAV_ID, SQL)
        self.assertIn("WHEN (u.typ = 'produktbevis'::text) THEN 'byggplan_klar'::text", SQL)
        self.assertIn("with (security_invoker = true)", SQL)
        kontrakt = json.loads((ROOT / "contracts/views/zeus_fasgrind_status.row.schema.json").read_text(encoding="utf-8"))
        self.assertNotIn("produktbevis", kontrakt["properties"]["typ"]["enum"])
        self.assertIn("byggplan_klar", kontrakt["properties"]["typ"]["enum"])
        self.assertIn("delete from public.zeus_fasgrind where id = '%s';" % KRAV_ID, ROLLBACK)

    def test_hinder_har_agare_nasta_forsok_och_kriterium(self):
        tabell = SQL[SQL.index("create table public.zeus_projektledare_hinder_410"):]
        tabell = tabell[:tabell.index(");\n")]
        for kolumn in ("agare text not null", "nasta_forsok_at timestamptz not null", "klart_kriterium text not null",
                       "klart_text text not null"):
            self.assertIn(kolumn, tabell)
        self.assertIn("'zeus', 'projektledare', 'tobias'", tabell)
        self.assertNotIn("'claude'", tabell)
        self.assertNotIn("'codex'", tabell)

    def test_provets_fixturer_skriver_inga_positiva_kvitton(self):
        ren = utan_kommentarer(PROV_SQL)
        self.assertNotRegex(ren, r"(?i)insert\s+into\s+zeus_projekt_leveranskvitton")
        self.assertNotRegex(ren, r"(?i)insert\s+into\s+zeus_projektbyggen")
        self.assertNotRegex(ren, r"(?i)insert\s+into\s+zeus_vaxel_log")
        self.assertNotRegex(ren, r"(?i)insert\s+into\s+zeus_projektledare_beslut")
        self.assertIn("rollback;", PROV_SQL.strip().splitlines()[-1])
        self.assertIn("_pl410_", PROV_SQL)
        self.assertIn("zeus_selftest|zeus_selftest_*", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m[0-9]+ ", PROV_SH)), 10)

    def test_listorna(self):
        self.assertNotIn("410", STATUS["ej_i_drift"])
        self.assertIn("410", STATUS["i_drift"])
        self.assertIn("410", STATUS["driftordning"])
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 409:2 410:2 (?:\d{3}:\d )*401:2"$')
        self.assertIn('if hoppa 410; then :; elif ! sh "$DIR/projektledare_fore_plan_410.sh" "$DB"', KEDJA)
        self.assertIn('"410_projektledare_fore_plan.sql" ]; then continue; fi', KEDJA)
        self.assertIn("385, 409, 410, 384, 401 |", CI)
        self.assertEqual(RESERVATION["nummer"], 410)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/projektledare-fore-plan")
        self.assertIn("if number == 410:", PROBE)

    def test_sha256_i_status(self):
        text = STATUS["driftordning"]["410"]
        sql_sha = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb_sha = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertIn("SQL sha256 %s" % sql_sha, text)
        self.assertIn("återställningen %s" % rb_sha, text)

    def test_inga_modell_id(self):
        for text in (SQL, ROLLBACK, PROV_SQL, PROV_SH):
            self.assertNotRegex(text, r"(?i)claude-(opus|sonnet|haiku)-[0-9]")


if __name__ == "__main__":
    unittest.main()
