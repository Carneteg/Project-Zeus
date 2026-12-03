"""Torrkörningen mäter ökningen av exponerade security definer-funktioner före apply.

401 (2026-12-03) och 373 (2026-11-28) installerades och stoppade först efter apply: varje ny security
definer-funktion i public som authenticated får köra ger en advisors-WARN i hink 3, och driftordningen väntade
ingen ökning. Nu räknar torrkörningen sådana funktioner i katalogen före och efter filen, i samma transaktion som
rullas tillbaka, och apply körs bara om ökningen är den väntade (anon får inte öka). Tobias 2026-12-03:
"Felet för 401, det måste vi åtgärda så det inte sker igen"."""
import os
import shutil
import subprocess
import sys
import unittest
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "tests"))
import zeus_drift_godkand as z  # noqa: E402
import test_zeus_drift_godkand as t  # noqa: E402

FIL = ("create function public.f1() returns int language sql security definer set search_path = public as $$ select 1 $$;\n"
       "revoke all on function public.f1() from public, anon, authenticated;\n"
       "grant execute on function public.f1() to authenticated;\n")


class Sql(unittest.TestCase):
    def test_utan_okning_som_forut(self):
        sql = z.torrkorning_sql("select 1;", ["zeus_selftest_x"], "OK", "FEL")
        self.assertNotIn("zeus.drift_def_fore", sql)
        self.assertNotIn("definer:", sql)

    def test_med_okning_mats_fore_och_efter(self):
        sql = z.torrkorning_sql("select 1;", ["zeus_selftest_x"], "OK", "FEL", definer_okning=2)
        rader = sql.split("\n")
        # Mätningen före står på samma rad som transaktionens id, före filen (rad 3).
        self.assertIn("zeus.drift_def_fore", rader[1])
        self.assertEqual(rader[2], "select 1;")
        self.assertLess(sql.index("zeus.drift_def_fore"), sql.index("select 1;"))
        self.assertIn("has_function_privilege('authenticated'", sql)
        self.assertIn("has_function_privilege('anon'", sql)
        self.assertIn("if n <> 2 or nfel > 0", sql)
        self.assertTrue(sql.rstrip().endswith("rollback;"))

    def test_ogiltig_okning_stoppar(self):
        for v in ("1", 1.5, 10 ** 6, True):
            with self.subTest(v=v), self.assertRaises(z.Stopp):
                z.torrkorning_sql("select 1;", ["zeus_selftest_x"], "OK", "FEL", definer_okning=v)

    def test_raknevarket_visar_definer(self):
        self.assertEqual(z._rakneverk("rader: inga | zeus_selftest_x 1/1 definer: 2/0 | definer: 2 av 0 anon 0"),
                         "rader: inga | zeus_selftest_x 1/1 definer: 2/0 | definer: 2 av 0 anon 0")


class Korning(unittest.TestCase):
    """Flödet skickar driftordningens väntade ökning (hink 3, annars 0) till torrkörningen."""

    @classmethod
    def setUpClass(cls):
        t.setUpModule()

    @classmethod
    def tearDownClass(cls):
        t.tearDownModule()

    def _torr_sql(self, nummer, status_andring=None):
        api = t.FakeApi()
        status, plan, godkand = t.status_och_plan(nummer)
        if status_andring:
            status_andring(status)
        k = z.Korning(z.Supabase(t.TOKEN, http=api), z.GitHub("gh-prov", http=api), t.RUN, t.MAIN,
                      logg=lambda _t: None, nu=lambda: t.NU, vanta=lambda _s: None)
        try:
            k.kor(plan, godkand, status)
        except z.Stopp:
            pass
        return [b["query"] for (_u, _m, _h, b) in api.anrop if b and str(b.get("query", "")).startswith("begin;")]

    def test_ingen_vantad_okning_ger_noll(self):
        torr = self._torr_sql(["131"])
        self.assertTrue(torr)
        self.assertIn("if n <> 0 or nfel > 0", torr[0])

    def test_vantad_okning_fran_driftordningen(self):
        def vanta_tva(status):
            fore = z.baslinje(status)[0]
            status["driftordning"]["131"] = (status["driftordning"].get("131", "") + " Advisors väntas bli %d/%d/%d/%d från %d/%d/%d/%d." % (
                fore[0], fore[1], fore[2] + 2, fore[3], fore[0], fore[1], fore[2], fore[3]))
        torr = self._torr_sql(["131"], vanta_tva)
        self.assertTrue(torr)
        self.assertIn("if n <> 2 or nfel > 0", torr[0])


PG = os.environ.get("ZEUS_PG_PROV") == "1" and shutil.which("psql")


@unittest.skipUnless(PG, "kräver Postgres (ZEUS_PG_PROV=1 och PG*-variablerna)")
class MotPostgres(unittest.TestCase):
    """Samma SQL mot en riktig Postgres med Supabase-stubbarna: rätt ökning går igenom, allt annat stoppar."""

    @classmethod
    def setUpClass(cls):
        cls.db = "defprov_" + uuid.uuid4().hex[:8]
        subprocess.run(["psql", "-qX", "-d", "postgres", "-c", 'create database "%s"' % cls.db], check=True)
        subprocess.run(["psql", "-qX", "-d", cls.db, "-f", str(ROOT / "tests/db/supabase_stubs.sql")],
                       check=True, capture_output=True)
        subprocess.run(["psql", "-qX", "-d", cls.db, "-c",
                        "create function public.zeus_selftest_x() returns table(test text, ok boolean) "
                        "language sql as $$ select 'a'::text, true $$;"], check=True)

    @classmethod
    def tearDownClass(cls):
        subprocess.run(["psql", "-qX", "-d", "postgres", "-c", 'drop database "%s"' % cls.db])

    def kor(self, text, okning):
        sql = z.torrkorning_sql(text, ["zeus_selftest_x"], "OKORD", "FELORD", definer_okning=okning)
        r = subprocess.run(["psql", "-qXtA", "-d", self.db], input=sql, capture_output=True, text=True)
        return z.tolka_raise(400, {"message": r.stderr}, "OKORD", "FELORD")

    def test_vantad_okning_gar_igenom(self):
        ok, svar = self.kor(FIL, 1)
        self.assertTrue(ok, svar)
        self.assertIn("definer: 1/1", svar)

    def test_ovantad_okning_stoppar(self):
        ok, svar = self.kor(FIL, 0)
        self.assertFalse(ok)
        self.assertIn("definer: 1 av 0", svar)

    def test_anon_stoppar(self):
        ok, svar = self.kor(FIL + "grant execute on function public.f1() to anon;\n", 1)
        self.assertFalse(ok)
        self.assertIn("anon 1", svar)

    def test_dynamisk_sql_raknas(self):
        dyn = ("do $d$ begin execute 'create function public.f3() returns int language sql security definer "
               "as $x$ select 3 $x$'; end $d$;\n")
        ok, svar = self.kor(dyn, 0)
        self.assertFalse(ok)
        self.assertIn("definer: 1 av 0", svar)

    def test_inget_blir_kvar(self):
        self.kor(FIL, 1)
        r = subprocess.run(["psql", "-qXtA", "-d", self.db, "-c", "select count(*) from pg_proc where proname = 'f1'"],
                           capture_output=True, text=True, check=True)
        self.assertEqual(r.stdout.strip(), "0")


if __name__ == "__main__":
    unittest.main()
