"""428: dygnstaket för Opus i skriva delas i byggplanernas pott (kritisk.bygg_kr_per_dygn 500 kr) och looparnas
(kritisk.kr_per_dygn 30 kr). Tobias 2026-12-07: "Bygge 500 kr, loopar 30 kr". C-listad (budgettak)."""
import json
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
MIG = (REPO / "supabase/migrations/428_kritisk_pottar.sql").read_text(encoding="utf-8")
ATER = (REPO / "supabase/rollback/428_kritisk_pottar.sql").read_text(encoding="utf-8")
M363 = (REPO / "supabase/migrations/363_kritisk_planering.sql").read_text(encoding="utf-8")
STATUS = json.loads((REPO / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))


def block(text, start, slut="end $$;"):
    i = text.index(start)
    return text[i:text.index(slut, i) + len(slut)]


class Migration428(unittest.TestCase):
    def test_c_listad_och_beslutet_citerat(self):
        self.assertIn("[C-listad: budgettak. Kräver Tobias eget ja i DRIFT_JA.json", MIG)
        self.assertIn("\"Bygge 500 kr, loopar 30 kr\"", MIG)

    def test_kallkontrollen_vantar_363s_md5(self):
        kalla = block(MIG, "do $kalla428$", "end $kalla428$;")
        self.assertIn("'487119dcead3d848b63ab051395943af'", kalla)
        self.assertIn("'c53d0548a32146ec9b312702519d3637'", kalla)
        # Samma md5 som 363:s efterkontroll kräver.
        self.assertIn("('public.zeus_kritisk_kvar(text)', array['487119dcead3d848b63ab051395943af']", M363)
        self.assertIn("('public.zeus_vaxel_kritisk_tak_guard_363()', array['c53d0548a32146ec9b312702519d3637']", M363)
        self.assertLess(MIG.index("do $kalla428$"), MIG.index("insert into zeus_installningar"))

    def test_installningarna(self):
        self.assertIn("('kritisk.bygg_kr_per_dygn', '500', '500', 'heltal', 0, 1000, null, 'kr',", MIG)
        self.assertIn("update zeus_installningar set varde = '30', updated_at = now(),", MIG)
        # 363:s standard och intervall för looparnas pott rörs inte (363:s självtest del 1 kräver dem).
        self.assertNotRegex(MIG, r"set (standard|min|max) =")

    def test_loopernas_pott_behaller_363s_prov(self):
        kvar = block(MIG, "create or replace function zeus_kritisk_kvar(p_workspace text default 'zeus')")
        for t in ("date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm'",
                  "l.created_at >= v_fran", "exception when others then", "zeus_installning('kritisk.kr_per_dygn')",
                  "and not zeus_kritisk_byggplan_428(l.task_id);", "'pott', 'loopar'"):
            self.assertIn(t, kvar)

    def test_byggpotten(self):
        bygg = block(MIG, "create or replace function zeus_kritisk_kvar_bygg(p_workspace text default 'zeus')")
        self.assertIn("zeus_installning('kritisk.bygg_kr_per_dygn')", bygg)
        self.assertIn("and zeus_kritisk_byggplan_428(l.task_id);", bygg)
        self.assertIn("v_tak <= 1000", bygg)
        self.assertIn("revoke all on function zeus_kritisk_kvar_bygg(text) from public, anon, authenticated, service_role;\n"
                      "grant execute on function zeus_kritisk_kvar_bygg(text) to service_role;", MIG)
        self.assertIn("revoke all on function zeus_kritisk_byggplan_428(uuid) from public, anon, authenticated, service_role;", MIG)

    def test_sparren_valjer_pott_och_behaller_felet(self):
        g = block(MIG, "create or replace function zeus_vaxel_kritisk_tak_guard_363()")
        self.assertIn("v_bygg := zeus_kritisk_byggplan_428(new.task_id);", g)
        self.assertIn("case when v_bygg then zeus_kritisk_kvar_bygg(v_slug) else zeus_kritisk_kvar(v_slug) end", g)
        # 363:s självtester väntar detta prefix.
        self.assertIn("raise exception 'budget_spärr: Opus i skriva har dygnets tak % kr (%, 428);", g)
        self.assertNotIn("create trigger", MIG)

    def test_sjalvtest_och_efterkontroll(self):
        self.assertIn("revoke all on function zeus_selftest_kritisk_pottar_428() from public, anon, authenticated, service_role;", MIG)
        self.assertEqual(len(re.findall(r"^  test := '\d\. ", MIG, re.M)), 5)
        self.assertIn("from zeus_selftest_kritisk_pottar_428() s where s.ok) <> 5", MIG)

    def test_aterstallningen_ar_363s_kallor_ordagrant(self):
        for start in ("create or replace function zeus_kritisk_kvar(p_workspace text default 'zeus')",
                      "create or replace function zeus_vaxel_kritisk_tak_guard_363()"):
            self.assertIn(block(M363, start), ATER)
        self.assertLess(ATER.index(block(M363, "create or replace function zeus_kritisk_kvar(p_workspace text default 'zeus')")),
                        ATER.index("drop function if exists zeus_kritisk_byggplan_428(uuid);"))
        self.assertIn("delete from zeus_installningar where nyckel = 'kritisk.bygg_kr_per_dygn';", ATER)

    def test_status(self):
        self.assertNotIn("428", STATUS["ej_i_drift"])
        self.assertIn("428", STATUS["i_drift"])
        self.assertLess(STATUS["i_drift"].index("425"), STATUS["i_drift"].index("428"))
        self.assertIn("Driftsatt 2026-12-08 04:35 UTC av zeus-drift-godkand", STATUS["driftordning"]["428"])
        self.assertIn("Advisors väntas bli 26/0/169/1 från 26/0/169/1", STATUS["driftordning"]["428"])


if __name__ == "__main__":
    unittest.main()
