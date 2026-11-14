"""307: återstart i Kommandobryggan lägger tillbaka projektets fas (Tobias 2026-11-13: "3. Yes")."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/307_aterstart_aterstaller_fas.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/307_aterstart_aterstaller_fas.sql").read_text(encoding="utf-8")
M081 = (ROOT / "supabase/migrations/081_projektbygge.sql").read_text(encoding="utf-8")
FORE_MD5 = "b50e1af9a1a4bbf80d859f90403ea813"


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^end \$\$;" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


class Migration307(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_aterstart_fas_307"])

    def test_migreringen_ar_inte_destruktiv(self):
        self.assertEqual(z.destruktiva_rader(MIG), [])
        self.assertEqual(z.transaktionskontroll(MIG), [])

    def test_fore_versionen_kontrolleras(self):
        self.assertIn("v <> '%s'" % FORE_MD5, MIG)
        self.assertIn("Ingenting ändrat.", MIG)

    def test_aterstallningen_ar_081_ordagrant(self):
        """Återställningen ska lägga tillbaka exakt 081:s funktion och samma rättigheter."""
        self.assertEqual(funktion(ATER, "zeus_projekt_pausa"), funktion(M081, "zeus_projekt_pausa"))
        self.assertIn("revoke execute on function zeus_projekt_pausa(uuid, boolean) from public, anon, service_role;", ATER)
        self.assertIn("grant execute on function zeus_projekt_pausa(uuid, boolean) to authenticated;", ATER)
        self.assertIn("<> '%s'" % FORE_MD5, ATER)
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(rader, ["drop function if exists zeus_selftest_aterstart_fas_307();"])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_samma_signatur_svar_och_rattigheter(self):
        f = funktion(MIG, "zeus_projekt_pausa")
        self.assertIsNotNone(f)
        self.assertIn("returns jsonb language plpgsql security definer set search_path = public as $$", f)
        self.assertIn("if not public.is_admin() then", f)
        self.assertIn("return jsonb_build_object('project_id', p_projekt, 'status', case when p_pausa then 'pausad' else 'aktiv' end);", f)
        self.assertIn("grant execute on function zeus_projekt_pausa(uuid, boolean) to authenticated;", MIG)
        self.assertIn("revoke all on function zeus_selftest_aterstart_fas_307() from public, anon, authenticated, service_role;", MIG)

    def test_fasen_sparas_och_laggs_tillbaka(self):
        f = funktion(MIG, "zeus_projekt_pausa")
        # Pausen sparar fasen som 210, återstarten läser den och sätter pausen aktiv.
        self.assertIn("insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at, pausad_at)", f)
        self.assertIn("perform set_config('zeus.paus_fn', '1', true);", f)
        self.assertIn("update board_projects set status = 'aktiv', phase = v_fas where id = p_projekt;", f)
        self.assertIn("update zeus_projekt_paus set lage = 'aktiv', upptagen_at = now() where project_id = p_projekt;", f)
        self.assertIn("'Validering')", f)

    def test_ui_anropar_fortfarande_081_vagen(self):
        """Kommandobryggan behöver ingen ändring: Hem och Styrning anropar samma funktion med samma svar."""
        hem = (ROOT / "sites-admin/v3/src/js/60-cockpit.js").read_text(encoding="utf-8")
        styr = (ROOT / "sites-admin/v3/src/js/52c-styrning-skriv.js").read_text(encoding="utf-8")
        self.assertIn("sb.rpc('zeus_projekt_pausa',{p_projekt:pid,p_pausa:pausa})", hem)
        self.assertIn("rpc:'zeus_projekt_pausa'", styr)

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        ordning = status["driftordning"]["307"]
        self.assertIn("Kräver 081 och 210", ordning)
        self.assertIn("026:s trigger board_projects_phase", ordning)
        self.assertIn("3. Yes", ordning)
        self.assertEqual(sorted(set(z.forutsattningar("307", MIG, status))), ["081", "210", "306"])


if __name__ == "__main__":
    unittest.main()
