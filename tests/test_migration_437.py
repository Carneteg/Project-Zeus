"""437: flödesprov mot publicerad adress (Tobias 2026-12-08, "Förslag 1–3"; docs/zeus/KRAVPROV.md, förslag 3).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_flodesprov_437, 7/7 i kontrollen efteråt) och i
molnet av cloud/test_flodesprov.py (riktig Chrome). Här prövas att filerna gör det de säger: kontrollen överst med md5
för 400:s tre funktioner, exakta insättningar vid ankare som finns en gång, spärren av, inga rättigheter, självtestet
utan skrivningar, återställningen som tar bort exakt det insatta, och listorna.
"""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "437_flodesprov.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
SQL_400 = (MIGRATIONER / "400_g0_kedja.sql").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/437.json").read_text(encoding="utf-8"))
NYA = ["zeus_flodesprov_regler_437(text[])", "zeus_flodesprov_krav_437(text[])", "zeus_flodesprov_fakta_437(jsonb)",
       "zeus_selftest_flodesprov_437()"]
FORE = {"zeus_order_provkrav_400(uuid)": "3d56266b469b5045ac4a32c4c02e6026",
        "zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)": "ec36438794b7695351350e2b4af31879",
        "zeus_leveranskvitto_innehall_400(jsonb)": "8c35c080a7d80b77559249866d04644c"}
ANKARE = ["  if v_webb is not null then\n    v_krav := v_krav || v_webb;\n  end if;\n",
          "  v_krav := zeus_order_provkrav_400(p_order);\n",
          "      when 'oprovbart' then\n"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration437(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll437$"):SQL.index("end $kontroll437$;")]
        for f, m in FORE.items():
            self.assertIn("'public.%s', '%s'" % (f, m), kontroll)
        self.assertIn("flodesprov.aktiv", kontroll)
        self.assertLess(SQL.index("end $kontroll437$;"), SQL.index("insert into zeus_installningar"))

    def test_ankarena_finns_en_gang_i_400(self):
        for a in ANKARE:
            self.assertEqual(SQL_400.count(a), 1, a)

    def test_insattningarna_ar_exakta(self):
        block = SQL[SQL.index("do $ersatt437$"):SQL.index("end $ersatt437$;")]
        self.assertIn("<> 1 then", block)
        self.assertIn("execute replace(v_def, r.ankare, case when r.fore then r.ny || r.ankare else r.ankare || r.ny end);",
                      block)
        self.assertEqual(block.count("'public.zeus_"), 3)

    def test_sparren_ar_av_och_reglerna_ar_rena(self):
        self.assertIn("('flodesprov.aktiv', 'false', 'false', 'bool'", SQL)
        start = SQL.index("create function public.zeus_flodesprov_regler_437(")
        regler = SQL[start:SQL.index("$fn$;", start)]
        self.assertIn("immutable", regler)
        self.assertNotIn("zeus_installning", utan_kommentarer(regler))
        start = SQL.index("create function public.zeus_flodesprov_krav_437(")
        self.assertIn("zeus_installning('flodesprov.aktiv') = 'true'::jsonb", SQL[start:SQL.index("$fn$;", start)])

    def test_sjalvtestet_skriver_ingenting(self):
        start = SQL.index("create function public.zeus_selftest_flodesprov_437(")
        st = utan_kommentarer(SQL[start:SQL.index("$fn$;", start)]).lower()
        for ord_ in ("update ", "insert ", "delete "):
            self.assertNotIn(ord_, st)
        self.assertEqual(st.count("return next;"), 7)
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", SQL)

    def test_inga_rattigheter_och_inget_raderas(self):
        kod = utan_kommentarer(SQL).lower()
        self.assertNotRegex(kod, r"\bgrant\b")
        for ord_ in ("drop ", "delete ", "truncate ", "update ", "alter table", "create table", "cron.schedule",
                     "create policy"):
            self.assertNotIn(ord_, kod)
        for fn in NYA:
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL)

    def test_aterstallning_tar_bort_exakt_det_insatta(self):
        for f, m in FORE.items():
            self.assertIn(m, ROLLBACK)
        block = SQL[SQL.index("do $ersatt437$"):SQL.index("end $ersatt437$;")]
        for rad in ("zeus_flodesprov_krav_437(o.klart_nar), ''[]''::jsonb);  -- 437: flödesprov bakom spärren\\n'",
                    "v_fakta := v_fakta || zeus_flodesprov_fakta_437(p_fakta);  -- 437: flödenas utfall\\n'",
                    "orderns FLÖDE-rader är ogiltiga eller tvetydiga'');\\n'"):
            self.assertIn(rad, block)
            self.assertIn(rad, ROLLBACK)
        self.assertIn("delete from public.zeus_installningar where nyckel = 'flodesprov.aktiv';", ROLLBACK)
        for fn in NYA:
            self.assertIn("drop function if exists public.%s;" % fn.replace(", ", ", "), ROLLBACK)

    def test_listorna(self):
        self.assertNotIn("437", STATUS["ej_i_drift"])
        self.assertIn("437", STATUS["i_drift"])
        self.assertIn("väntat 7/7", STATUS["driftordning"]["437"])
        self.assertIn("Driftsatt 2026-12-10 08:15 UTC av zeus-drift-godkand", STATUS["driftordning"]["437"])
        self.assertEqual(RESERVATION["nummer"], 437)
        self.assertEqual(RESERVATION["gren"], "claude/flodesprov-437")


if __name__ == "__main__":
    unittest.main()
