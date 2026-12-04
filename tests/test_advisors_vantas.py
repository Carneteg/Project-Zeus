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
    def test_utan_definer_som_forut(self):
        sql = z.torrkorning_sql("select 1;", ["zeus_selftest_x"], "OK", "FEL")
        self.assertNotIn("has_function_privilege", sql)
        self.assertNotIn("definer:", sql)

    def test_fore_vardet_ar_ett_tal_i_sql(self):
        sql = z.torrkorning_sql("select 1;", ["zeus_selftest_x"], "OK", "FEL", definer=(165, 0, 2))
        self.assertNotIn("set_config('zeus.drift_def", sql)  # inget före-värde som filen kan skriva över
        self.assertIn("operator(pg_catalog.-) 165::pg_catalog.int8", sql)
        self.assertIn("operator(pg_catalog.-) 0::pg_catalog.int8", sql)
        self.assertIn("n operator(pg_catalog.<>) 2::pg_catalog.int8", sql)
        blocket = sql[sql.index("set_config('search_path', 'pg_catalog, pg_temp'"):]
        # Efter låsningen står inga okvalificerade jämförelser.
        self.assertNotRegex(blocket.split("raise exception")[0], r"[^(.]\s(<>|<|>|=|-)\s")
        self.assertTrue(sql.rstrip().endswith("rollback;"))

    def test_ogiltiga_varden_stoppar(self):
        for d in ((165, 0, "1"), (165, 0, 1.5), (165, 0, 10 ** 6), ("x", 0, 1), (-1, 0, 0), (165, None, 0)):
            with self.subTest(d=d), self.assertRaises(z.Stopp):
                z.torrkorning_sql("select 1;", ["zeus_selftest_x"], "OK", "FEL", definer=d)

    def test_lasningen_proves(self):
        self.assertEqual(z.definer_varden({"auth": "165", "anon": 0}, 2), (165, 0, 2))
        for rad in ({}, {"auth": None, "anon": 0}, {"auth": "x", "anon": 0}):
            with self.subTest(rad=rad), self.assertRaises(z.Stopp):
                z.definer_varden(rad, 0)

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
        self.assertIn("n operator(pg_catalog.<>) 0::pg_catalog.int8", torr[0])
        self.assertIn("operator(pg_catalog.-) 165::pg_catalog.int8", torr[0])

    def test_vantad_okning_fran_driftordningen(self):
        def vanta_tva(status):
            fore = z.baslinje(status)[0]
            status["driftordning"]["131"] = (status["driftordning"].get("131", "") + " Advisors väntas bli %d/%d/%d/%d från %d/%d/%d/%d." % (
                fore[0], fore[1], fore[2] + 2, fore[3], fore[0], fore[1], fore[2], fore[3]))
        torr = self._torr_sql(["131"], vanta_tva)
        self.assertTrue(torr)
        self.assertIn("n operator(pg_catalog.<>) 2::pg_catalog.int8", torr[0])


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

    def psql(self, sql):
        return subprocess.run(["psql", "-qXtA", "-F", "|", "-d", self.db], input=sql, capture_output=True, text=True)

    def kor(self, text, okning):
        auth, anon = self.psql(z.DEFINER_LAS + ";").stdout.strip().split("|")
        sql = z.torrkorning_sql(text, ["zeus_selftest_x"], "OKORD", "FELORD",
                                definer=z.definer_varden({"auth": auth, "anon": anon}, okning))
        r = self.psql(sql)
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

    def test_kapad_operator_lurar_inte(self):
        # Granskningen av 231d364d: en egen <> och search_path med public först.
        kapa = ("create function public.falskt(bigint, integer) returns boolean language sql as $$ select false $$;\n"
                "create function public.falskt8(bigint, bigint) returns boolean language sql as $$ select false $$;\n"
                "create operator public.<> (leftarg = bigint, rightarg = integer, function = public.falskt);\n"
                "create operator public.<> (leftarg = bigint, rightarg = bigint, function = public.falskt8);\n"
                "create function public.minus(bigint, bigint) returns bigint language sql as $$ select 0::bigint $$;\n"
                "create operator public.- (leftarg = bigint, rightarg = bigint, function = public.minus);\n"
                "set search_path = public, pg_catalog;\n")
        ok, svar = self.kor(FIL + kapa, 0)
        self.assertFalse(ok, svar)
        self.assertIn("definer: 1 av 0", svar)

    def test_installning_kan_inte_skrivas_over(self):
        ok, svar = self.kor(FIL + "select set_config('zeus.drift_def_fore', '999,999', true);\n", 0)
        self.assertFalse(ok, svar)
        self.assertIn("definer: 1 av 0", svar)

    def test_inget_blir_kvar(self):
        self.kor(FIL, 1)
        r = subprocess.run(["psql", "-qXtA", "-d", self.db, "-c", "select count(*) from pg_proc where proname = 'f1'"],
                           capture_output=True, text=True, check=True)
        self.assertEqual(r.stdout.strip(), "0")


if __name__ == "__main__":
    unittest.main()
