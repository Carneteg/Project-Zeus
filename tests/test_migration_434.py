"""434: Zeus avgör själv varför ett projekt står still (Tobias 2026-12-08 "Godkänner 1-4", punkt 2 och 4).

Beteendet prövas i databasen av tests/db/stillestand_434.sh (slutprov 434: självtest 7/7, beteende 25/25, återställning
och sjutton mutationer). Här prövas att filerna gör det de säger: kontrollen överst innan något ändras, att inga befintliga
funktioner ersätts och inget raderas, rättigheterna, vakten, återställningen och listorna (vantar/434.json med sha256, SLUTPROV,
CI.md, reservationen).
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
NAMN = "434_stillestand.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/434.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/stillestand_434.sh").read_text(encoding="utf-8")
FUNKTIONER = (
    "zeus_byggko_varfor_434(uuid)",
    "zeus_stillestand_diagnos_434(uuid, timestamptz)",
    "zeus_stillestand_svep_434(timestamptz)",
    "zeus_stillestand_vakt_434()",
    "zeus_selftest_stillestand_434()",
)


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def sha(namn):
    return hashlib.sha256(namn.read_bytes()).hexdigest()


class Migration434(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll434$;")
        kod = utan_kommentarer(SQL)
        self.assertLess(slut, SQL.index("insert into zeus_installningar"))
        self.assertLess(slut, SQL.index("create function public.zeus_byggko_varfor_434"))
        kontroll = SQL[SQL.index("do $kontroll434$"):slut]
        for krav in ("zeus_projektledare_arbete_390", "zeus_byggdel_kallhinder(uuid,jsonb)", "zeus_kritisk_kvar(text)",
                     "zeus_arende_oppna(jsonb)", "zeus_byggdel_avsikt_hinder(uuid,jsonb)"):
            self.assertIn(krav, kontroll)
        self.assertIn("434: redan installerad", kontroll)
        self.assertNotIn("create or replace", kod.lower())

    def test_inget_ersatts_eller_raderas(self):
        kod = utan_kommentarer(SQL).lower()
        for ord_ in ("drop ", "delete from", "truncate ", "alter table public.zeus_projektledare", "create or replace"):
            self.assertNotIn(ord_, kod)
        # Den enda ändringen i en befintlig tabell: nasta_at i 390:s rad vid kvot, och lyftets ärende när rörelsen kommer.
        uppdateringar = re.findall(r"\bupdate (zeus_\w+)", kod)
        self.assertEqual(set(uppdateringar), {"zeus_stillestand", "zeus_arende", "zeus_projektledare_arbete_390"})
        for blk in re.findall(r"update zeus_projektledare_arbete_390 a\s+set ([^\n]+)", kod):
            self.assertTrue(blk.startswith("nasta_at = greatest(a.nasta_at, "), blk)

    def test_rattigheter(self):
        kod = utan_kommentarer(SQL)
        for fn in FUNKTIONER:
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL)
        self.assertNotRegex(kod, r"grant execute")
        self.assertIn("alter table public.zeus_stillestand enable row level security;", SQL)
        self.assertIn("for select to authenticated using (public.is_admin())", SQL)
        self.assertIn("grant select on public.zeus_stillestand to authenticated, service_role;", SQL)
        self.assertIn("create view public.zeus_stillestand_vecka with (security_invoker = true)", SQL)

    def test_vakten_och_ingrepp(self):
        self.assertIn("raise exception 'zeus_spärr: stilleståndsepisoderna skrivs bara av svepet (434)'", SQL)
        self.assertIn("raise exception 'zeus_spärr: en stilleståndsepisod tas aldrig bort (434)'", SQL)
        self.assertIn("check (ingrepp = (vem in ('claude', 'codex') and atgard = 'lyft'))", SQL)
        self.assertIn("create unique index zeus_stillestand_en_oppen on public.zeus_stillestand (project_id) where slut_at is null;", SQL)

    def test_lyftet_ar_info_och_utreds_inte(self):
        svep = SQL[SQL.index("create function public.zeus_stillestand_svep_434"):SQL.index("revoke all on function public.zeus_byggko_varfor_434")]
        self.assertIn("'klass', 'info', 'kalla', 'stillestand',", svep)
        self.assertIn("'migration', '434'", svep)

    def test_cron_och_installningar(self):
        self.assertIn("perform cron.schedule('zeus-stillestand-434', '2-52/10 * * * *', $c$select public.zeus_stillestand_svep_434()$c$);", SQL)
        self.assertIn("('stillestand.aktiv', 'true', 'true', 'bool'", SQL)
        self.assertIn("('stillestand.minuter', '60', '60', 'heltal', 15, 1440", SQL)

    def test_sjalvtest_och_kontroll_efterat(self):
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", SQL)
        st = SQL[SQL.index("create function public.zeus_selftest_stillestand_434()"):SQL.index("do $efter434$")]
        self.assertEqual(st.count("return next;"), 7)

    def test_aterstallning(self):
        self.assertIn("Radering av data kräver Tobias ja", ROLLBACK)
        self.assertLess(ROLLBACK.index("end $ater434$;"), ROLLBACK.index("drop table if exists public.zeus_stillestand;"))
        self.assertLess(ROLLBACK.index("drop view if exists public.zeus_stillestand_vecka;"),
                        ROLLBACK.index("drop table if exists public.zeus_stillestand;"))
        for fn in FUNKTIONER:
            self.assertIn("drop function if exists public.%s;" % fn, ROLLBACK)
        self.assertIn("perform cron.unschedule('zeus-stillestand-434');", ROLLBACK)
        self.assertIn("delete from public.zeus_installningar where nyckel in ('stillestand.aktiv', 'stillestand.minuter');", ROLLBACK)

    def test_provet(self):
        self.assertIn("ANTAL=25", PROV)
        self.assertEqual(len(re.findall(r"(?m)^mutera m\d+ ", PROV)), 17)
        self.assertIn("test \"$r\" = 7/7", PROV)

    def test_listorna(self):
        self.assertNotIn("434", STATUS["ej_i_drift"])
        self.assertIn("434", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["434"]
        self.assertIn("Driftsatt 2026-12-09 08:05 UTC av zeus-drift-godkand", ordning)
        self.assertIn("sha256 migration " + sha(MIGRATIONER / NAMN), ordning)
        self.assertIn("återställning " + sha(ROOT / "supabase/rollback" / NAMN), ordning)
        self.assertIn("Självtest: select * from zeus_selftest_stillestand_434(); väntat 7/7", ordning)
        self.assertIn("Inte C-listad", ordning)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 434:2 425:4 411:2 401:2"$')
        self.assertIn('if [ "$(basename "$f")" = "434_stillestand.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 434; then :; elif ! sh "$DIR/stillestand_434.sh" "$DB"', KEDJA)
        self.assertIn("| `slut-2` | Basen, sedan 339, 341, 412, 352, 420, 356, 434, 373, 416,", CI)
        self.assertEqual(RESERVATION["nummer"], 434)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/stillestand-434")


if __name__ == "__main__":
    unittest.main()
