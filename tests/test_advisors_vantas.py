"""Driftflödet stoppar före apply när en migration skapar security definer-funktioner som inloggade eller anon får
köra utan att driftordningen anger "Advisors väntas bli a/b/c/d från e/f/g/h" med lika många fler WARN.

373 (2026-11-28) och 401 (2026-12-03) installerades och stoppade först efter apply på advisors. Tobias 2026-12-03:
"Felet för 401, det måste vi åtgärda så det inte sker igen"."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import zeus_drift_godkand as z  # noqa: E402

STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))


def fil(nr):
    return next((ROOT / "supabase/migrations").glob("%s_*.sql" % nr)).read_text(encoding="utf-8")


def status_med(nr, rad):
    return {"driftordning": {nr: rad}}


class Rakna(unittest.TestCase):
    def test_373_och_401_rakna_som_i_drift(self):
        self.assertEqual(z.exponerade_definer("373", fil("373"), ROOT), ["zeus_granskarprov_bestall"])
        self.assertEqual(z.exponerade_definer("401", fil("401"), ROOT),
                         ["zeus_avstamning_agare_401", "zeus_projekt_tjanst_koppla_401"])

    def test_inga_i_399_och_400(self):
        self.assertEqual(z.exponerade_definer("399", fil("399"), ROOT), [])
        self.assertEqual(z.exponerade_definer("400", fil("400"), ROOT), [])

    def test_invoker_eller_utan_grant_raknas_inte(self):
        sql = ("create function public.a() returns int language sql security invoker as $$ select 1 $$;\n"
               "grant execute on function public.a() to authenticated;\n"
               "create function public.b() returns int language sql security definer set search_path = public as $$ select 1 $$;\n"
               "grant execute on function public.b() to service_role;\n"
               "-- grant execute on function public.b() to authenticated;\n")
        self.assertEqual(z.exponerade_definer("999", sql, ROOT), [])

    def test_ersatt_befintlig_raknas_inte(self):
        sql = ("create or replace function public.zeus_granskarprov_bestall(p text, q text) returns uuid "
               "language plpgsql security definer set search_path = public as $$ begin return null; end $$;\n"
               "grant execute on function public.zeus_granskarprov_bestall(text, text) to authenticated;\n")
        self.assertEqual(z.exponerade_definer("999", sql, ROOT), [])

    def test_ny_med_anon_raknas(self):
        sql = ("create function public.ny_999() returns int language sql stable security definer "
               "set search_path = public as $$ select 1 $$;\n"
               "grant execute on function public.ny_999() to anon, authenticated;\n")
        self.assertEqual(z.exponerade_definer("999", sql, ROOT), ["ny_999"])


class Kontroll(unittest.TestCase):
    def test_401_utan_rad_stoppar(self):
        with self.assertRaises(z.Stopp) as e:
            z.advisors_vantas_kontroll("401", fil("401"), status_med("401", "Ej i drift."), ROOT)
        self.assertIn("Advisors väntas bli", str(e.exception))

    def test_401_med_fel_okning_stoppar(self):
        rad = "Advisors väntas bli 26/0/164/1 från 26/0/163/1."
        with self.assertRaises(z.Stopp):
            z.advisors_vantas_kontroll("401", fil("401"), status_med("401", rad), ROOT)

    def test_401_utan_fran_stoppar(self):
        with self.assertRaises(z.Stopp):
            z.advisors_vantas_kontroll("401", fil("401"), status_med("401", "Advisors väntas bli 26/0/165/1."), ROOT)

    def test_401_med_ratt_rad_gar(self):
        rad = "Advisors väntas bli 26/0/165/1 från 26/0/163/1."
        z.advisors_vantas_kontroll("401", fil("401"), status_med("401", rad), ROOT)

    def test_forbered_anropar_kontrollen(self):
        src = (ROOT / "scripts/zeus_drift_godkand.py").read_text(encoding="utf-8")
        i = src.index("def forbered(")
        self.assertIn("advisors_vantas_kontroll(nr, text, status, rot)", src[i:src.index("\ndef ", i + 10)])


class Invariant(unittest.TestCase):
    def test_varje_migration_som_vantar_pa_drift_har_ratt_rad(self):
        """Fångar felet redan i PR:en, inte först i driftflödet."""
        for nr in STATUS["ej_i_drift"]:
            p = list((ROOT / "supabase/migrations").glob("%s_*.sql" % nr))
            if not p:
                continue
            with self.subTest(nr=nr):
                z.advisors_vantas_kontroll(nr, p[0].read_text(encoding="utf-8"), STATUS, ROOT)

    def test_alla_raknade_i_drift_stammer_med_sin_rad(self):
        """Där driftordningen anger en väntad ökning stämmer räkningen (237, 248, 253, 264, 265, 267, 273, 286, 300,
        332, 334): räkningen är samma regel som advisors."""
        provade = 0
        for nr in STATUS["i_drift"]:
            m = z._vantas(nr, STATUS)
            p = list((ROOT / "supabase/migrations").glob("%s_*.sql" % nr))
            if not m or m.group(6) is None or not p:
                continue
            exp = z.exponerade_definer(nr, p[0].read_text(encoding="utf-8", errors="replace"), ROOT)
            if exp:
                provade += 1
                with self.subTest(nr=nr):
                    self.assertEqual(int(m.group(3)) - int(m.group(8)), len(exp))
        self.assertGreaterEqual(provade, 10)


if __name__ == "__main__":
    unittest.main()
