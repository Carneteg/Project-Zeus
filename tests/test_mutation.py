"""119: mutationstest steg 1. Byggets ändrade rader muteras deterministiskt
(mutation.py) och samma tester körs igen; en mutant som överlever visar en rad
som testerna inte prövar. Arbetskopian återställs alltid."""
import subprocess
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_leverans as tl  # stubbar och laddar workern, GitRepo, RecordingDB

worker, Res = tl.worker, tl.Res
import granskning
import leverans
import mutation

KOD = (
    "def storre(a, b):\n"
    "    return a > b\n"
    "\n"
    "\n"
    "def klassa(x, lista):\n"
    "    if x in lista and x != 0:\n"
    "        print('ja')\n"
    "        return True\n"
    "    return False\n"
)
ALLA_RADER = set(range(1, 10))


def diff_for(fil, kalla):
    rader = kalla.splitlines()
    return (f"diff --git a/{fil} b/{fil}\nnew file mode 100644\n--- /dev/null\n+++ b/{fil}\n"
            f"@@ -0,0 +1,{len(rader)} @@\n" + "".join(f"+{r}\n" for r in rader))


class AndradeRader(unittest.TestCase):
    def test_only_added_lines_in_python_files_outside_the_tests(self):
        diff = (diff_for("products/app.py", "a = 1\nb = 2\n") + diff_for("tests/test_app.py", "x = 1\n")
                + diff_for("products/test_x.py", "y = 1\n") + diff_for("README.md", "text\n")
                + "diff --git a/products/b.py b/products/b.py\n--- a/products/b.py\n+++ b/products/b.py\n"
                  "@@ -3,0 +4,2 @@\n+c = 3\n+++d\n")
        self.assertEqual(mutation.andrade_rader(diff), {"products/app.py": {1, 2}, "products/b.py": {4, 5}})

    def test_test_files_are_recognised(self):
        for fil in ("tests/test_a.py", "x/tests/b.py", "test_c.py", "d_test.py", "conftest.py"):
            self.assertTrue(mutation.ar_testfil(fil), fil)
        self.assertFalse(mutation.ar_testfil("products/testning.py"))


class Platser(unittest.TestCase):
    def test_every_kind_of_mutant_on_the_changed_lines(self):
        typer = {p.typ for p in mutation.platser("k.py", KOD, ALLA_RADER)}
        self.assertEqual(typer, set(mutation.TYPER))

    def test_only_changed_lines(self):
        p = mutation.platser("k.py", KOD, {2})
        self.assertTrue(p)
        self.assertTrue(all(x.rad == 2 for x in p))
        self.assertEqual(mutation.platser("k.py", KOD, set()), [])

    def test_the_mutants_are_what_they_say(self):
        def mutant(typ, rad):
            p = [x for x in mutation.platser("k.py", KOD, {rad}) if x.typ == typ][0]
            return mutation.tillampa(KOD, p).splitlines()[rad - 1]
        self.assertEqual(mutant("jamforelse", 2), "    return a <= b")
        self.assertEqual(mutant("retur", 2), "    return None")
        self.assertEqual(mutant("villkor", 6), "    if not (x in lista and x != 0):")
        self.assertEqual(mutant("logik", 6), "    if x in lista or x != 0:")
        self.assertEqual(mutant("anrop", 7), "        pass")
        self.assertEqual(mutant("konstant", 8), "        return False")

    def test_columns_count_utf8_bytes(self):
        kalla = "def f(x):\n    t = 'åäö'; return x == 1\n"
        p = [x for x in mutation.platser("k.py", kalla, {2}) if x.typ == "jamforelse"][0]
        self.assertEqual(mutation.tillampa(kalla, p), "def f(x):\n    t = 'åäö'; return x != 1\n")

    def test_a_mutant_that_changes_nothing_or_does_not_compile_is_skipped(self):
        self.assertFalse(mutation.giltig_mutant("a = 1\n", "a = 1\n"))
        self.assertFalse(mutation.giltig_mutant("a = 1\n", "a = (\n"))
        self.assertTrue(mutation.giltig_mutant("a = 1\n", "a = 2\n"))

    def test_the_order_is_deterministic_and_spreads_over_kinds(self):
        a = [p.beskrivning for p in mutation.ordning(mutation.platser("k.py", KOD, ALLA_RADER))]
        b = [p.beskrivning for p in mutation.ordning(mutation.platser("k.py", KOD, ALLA_RADER))]
        self.assertEqual(a, b)
        forsta = [p.typ for p in mutation.ordning(mutation.platser("k.py", KOD, ALLA_RADER))][:len(mutation.TYPER)]
        self.assertEqual(forsta, list(mutation.TYPER))


class Korning(unittest.TestCase):
    """mutation.kor med fejkade tester och git: urval, utfall, säkerhet och tid."""
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        (self.dir / "k.py").write_text(KOD, encoding="utf-8")
        self.diff = diff_for("k.py", KOD)
        self.aterstallda, self.sedda = [], []

    def tearDown(self):
        self.tmp.cleanup()

    def aterstall(self, fil):
        self.aterstallda.append(fil)
        (self.dir / fil).write_text(KOD, encoding="utf-8")

    def kor(self, tester_ok, antal=3, ren=lambda: True, **kw):
        def kor_tester(timeout):
            self.sedda.append((self.dir / "k.py").read_text(encoding="utf-8"))
            return {"ok": tester_ok(self.sedda[-1]) if callable(tester_ok) else tester_ok}
        return mutation.kor(self.dir, self.diff, kor_tester, ren, self.aterstall, antal, **kw)

    def test_weak_tests_let_the_mutants_survive(self):
        res = self.kor(True)
        self.assertEqual((res["korda"], res["dodade"], len(res["overlevande"]), res["ok"]), (3, 0, 3, False))
        self.assertEqual(self.aterstallda, ["k.py"] * 3)
        self.assertEqual((self.dir / "k.py").read_text(encoding="utf-8"), KOD)
        self.assertTrue(all(s != KOD for s in self.sedda), "testerna såg originalet i stället för en mutant")

    def test_strong_tests_kill_every_mutant(self):
        res = self.kor(False)
        self.assertEqual((res["korda"], res["dodade"], res["overlevande"], res["ok"]), (3, 3, [], True))

    def test_the_same_diff_gives_the_same_mutants(self):
        a = [m["beskrivning"] for m in self.kor(True)["mutanter"]]
        b = [m["beskrivning"] for m in self.kor(True)["mutanter"]]
        self.assertEqual(a, b)
        self.assertEqual(len(set(a)), 3)

    def test_the_file_is_restored_even_when_the_tests_crash(self):
        def krasch(timeout):
            raise RuntimeError("testkörningen dog")
        with self.assertRaises(RuntimeError):
            mutation.kor(self.dir, self.diff, krasch, lambda: True, self.aterstall, 3)
        self.assertEqual(self.aterstallda, ["k.py"])
        self.assertEqual((self.dir / "k.py").read_text(encoding="utf-8"), KOD)

    def test_a_dirty_copy_runs_nothing(self):
        res = self.kor(True, ren=lambda: False)
        self.assertEqual((res["korda"], res["ok"], self.sedda), (0, False, []))
        self.assertIn("inte ren", res["fel"])

    def test_a_copy_that_cannot_be_restored_stops_the_run(self):
        svar = iter([True, False])
        res = self.kor(True, ren=lambda: next(svar))
        self.assertTrue(res["ej_aterstalld"])
        self.assertFalse(res["ok"])
        self.assertEqual(res["korda"], 0)
        self.assertEqual(len(self.sedda), 1)

    def test_time_cap(self):
        tid = iter([0, 0, 590, 590, 590, 590])
        res = self.kor(True, testtid_s=5, klocka=lambda: next(tid))
        self.assertEqual((res["korda"], res["ej_korda"]), (1, 2))

    def test_the_timeout_per_mutant_is_three_times_the_test_run(self):
        tider = []
        mutation.kor(self.dir, self.diff, lambda t: tider.append(t) or {"ok": False}, lambda: True,
                     self.aterstall, 2, testtid_s=40, klocka=lambda: 0)
        self.assertEqual(tider, [120, 120])
        tider.clear()
        mutation.kor(self.dir, self.diff, lambda t: tider.append(t) or {"ok": False}, lambda: True,
                     self.aterstall, 1, testtid_s=900, klocka=lambda: 0)
        self.assertEqual(tider, [mutation.TAK_S])

    def test_zero_and_no_python_changes(self):
        self.assertEqual(self.kor(True, antal=0)["korda"], 0)
        res = mutation.kor(self.dir, diff_for("tests/test_k.py", KOD), None, None, None, 3)
        self.assertEqual((res["korda"], res["ok"]), (0, True))
        self.assertIn("inga ändrade rader", res["anmarkning"])
        self.assertEqual(self.kor(True, antal=99)["antal"], mutation.MAX_MUTANTER)


CALC = "def storre(a, b):\n    if a > b:\n        return True\n    return False\n"
STARKT = ("import unittest\nfrom products.calc import storre\n\nclass C(unittest.TestCase):\n"
          "    def test_storre(self):\n        self.assertIs(storre(2, 1), True)\n"
          "        self.assertIs(storre(1, 2), False)\n        self.assertIs(storre(1, 1), False)\n")
SVAGT = ("import unittest\nfrom products.calc import storre\n\nclass C(unittest.TestCase):\n"
         "    def test_storre(self):\n        storre(2, 1)\n")


class Bygget(tl.GitRepo):
    """Hela vägen i en riktig arbetskopia: samma testkommando som bygget."""
    def bygg(self, test):
        lev = leverans.Leverans(self.repo, tl.TASK)
        lev.prepare()
        (lev.dir / "products").mkdir()
        (lev.dir / "products" / "calc.py").write_text(CALC, encoding="utf-8")
        (lev.dir / "tests" / "test_calc.py").write_text(test, encoding="utf-8")
        tester = lev.run_tests()
        self.assertTrue(tester["ok"], tester)
        self.assertIn("sekunder", tester)
        sha, _ = lev.commit()
        return lev, sha, tester

    def test_strong_tests_kill_the_mutants_and_the_copy_is_clean(self):
        lev, sha, tester = self.bygg(STARKT)
        res = lev.mutationstest(sha, 3, tester["sekunder"])
        self.assertEqual((res["korda"], res["dodade"], res["overlevande"]), (3, 3, []), res)
        self.assertEqual(tl.git(lev.dir, "status", "--porcelain"), "")
        self.assertEqual((lev.dir / "products" / "calc.py").read_text(encoding="utf-8"), CALC)

    def test_weak_tests_let_mutants_survive(self):
        lev, sha, tester = self.bygg(SVAGT)
        res = lev.mutationstest(sha, 3, tester["sekunder"])
        self.assertEqual(res["korda"], 3)
        self.assertGreaterEqual(len(res["overlevande"]), 2, res)
        self.assertTrue(all(m["fil"] == "products/calc.py" for m in res["overlevande"]))
        self.assertEqual(tl.git(lev.dir, "status", "--porcelain"), "")


class MutLev(tl.FakeLev):
    def __init__(self, mut, **kw):
        super().__init__({"ok": True, "kommando": "x", "antal": 3, "misslyckade": 0, "sekunder": 2.0}, **kw)
        self.mut, self.mutationstester = mut, []

    def mutationstest(self, sha, antal, testtid_s=None):
        self.mutationstester.append((sha, antal, testtid_s))
        return self.mut


OVERLEVDE = {"antal": 3, "korda": 3, "dodade": 2, "ok": False, "mutanter": [],
             "overlevande": [{"fil": "products/app.py", "rad": 4, "typ": "jamforelse", "beskrivning": "a > b -> a <= b"}]}
ALLA_DODA = {"antal": 3, "korda": 3, "dodade": 3, "ok": True, "mutanter": [], "overlevande": []}


def db_med(antal=3, krav="varna"):
    db = tl.RecordingDB()
    db.rows["zeus_installningar"] = [{"nyckel": "bygg.mutationer", "varde": antal},
                                     {"nyckel": "bygg.mutation_krav", "varde": krav}]
    return db


def kvitto(db):
    return [a for n, a in db.calls if n == "zeus_leverans_kvittera"][0]["p_tester"]


class Byggvagen(unittest.TestCase):
    def test_warn_reports_in_the_receipt_and_the_outcome(self):
        db, lev = db_med(), MutLev(OVERLEVDE)
        worker.leverera_bygge(db, tl.TASK, lev)
        t = kvitto(db)
        self.assertTrue(t["ok"])
        self.assertEqual((t["mutationer"]["krav"], len(t["mutationer"]["overlevande"])), ("varna", 1))
        self.assertEqual(lev.mutationstester, [("a" * 40, 3, 2.0)])
        utfall = [a for n, a in db.calls if n == "zeus_utfall_registrera" and a["p_steg"] == "mutationer"][0]
        self.assertEqual((utfall["p_utfall"], utfall["p_kategori"]), ("misslyckad", "mutanter_overlevde"))

    def test_block_without_a_review_turns_the_tests_red(self):
        db, lev = db_med(krav="blockera"), MutLev(OVERLEVDE)
        line = worker.leverera_bygge(db, tl.TASK, lev)
        t = kvitto(db)
        self.assertFalse(t["ok"])
        self.assertIn("överlevde", t["fel"])
        self.assertIn("eskalerad", line)

    def test_block_with_a_review_hands_the_survivors_to_the_reviewer(self):
        db, lev, sett = db_med(krav="blockera"), MutLev(OVERLEVDE), []

        def granskare(lev, sha, filer, tester):
            sett.append(tester)
            return {"utlatande": "andra", "granskare": "x"}
        worker.leverera_bygge(db, tl.TASK, lev, granskare=granskare)
        self.assertEqual(sett[0]["mutationer"]["krav"], "blockera")
        self.assertTrue(kvitto(db)["ok"])

    def test_all_killed_passes_in_block_mode(self):
        db, lev = db_med(krav="blockera"), MutLev(ALLA_DODA)
        worker.leverera_bygge(db, tl.TASK, lev)
        self.assertTrue(kvitto(db)["ok"])

    def test_a_copy_that_was_not_restored_is_always_red(self):
        db, lev = db_med(), MutLev({**ALLA_DODA, "ok": False, "ej_aterstalld": True, "fel": "kunde inte återställas"})
        worker.leverera_bygge(db, tl.TASK, lev)
        self.assertFalse(kvitto(db)["ok"])

    def test_zero_turns_it_off_and_red_tests_are_not_mutated(self):
        db, lev = db_med(antal=0), MutLev(OVERLEVDE)
        worker.leverera_bygge(db, tl.TASK, lev)
        self.assertEqual((lev.mutationstester, "mutationer" in kvitto(db)), ([], False))
        db, lev = db_med(), MutLev(OVERLEVDE)
        lev.tester = {"ok": False, "kommando": "x", "antal": 3, "misslyckade": 1}
        worker.leverera_bygge(db, tl.TASK, lev)
        self.assertEqual(lev.mutationstester, [])

    def test_bad_settings_fall_back_to_safe_values(self):
        self.assertEqual(worker.mutationstest_installning(db_med(antal="x", krav="godkann")), (0, "varna"))
        self.assertEqual(worker.mutationstest_installning(db_med(antal=99)), (5, "varna"))
        self.assertEqual(worker.mutationstest_installning(db_med(antal="3", krav="blockera")), (3, "blockera"))
        # Utan 119 i databasen: avstängt, allt går som förut.
        self.assertEqual(worker.mutationstest_installning(tl.RecordingDB()), (0, "varna"))

    def test_a_verified_step_is_not_mutated_twice(self):
        class Steg:
            def __init__(self):
                self.sparat = {}

            def hamta(self, steg, indata):
                return self.sparat.get((steg, str(indata)))

            def spara(self, steg, indata, resultat):
                self.sparat[(steg, str(indata))] = resultat

            def kontrollera_avbrott(self):
                pass
        steg, lev = Steg(), MutLev(ALLA_DODA)
        worker.mutationstest_bygge(db_med(), tl.TASK, lev, "a" * 40, lev.tester, steg)
        worker.mutationstest_bygge(db_med(), tl.TASK, lev, "a" * 40, lev.tester, steg)
        self.assertEqual(len(lev.mutationstester), 1)


class Granskningen(unittest.TestCase):
    UTL = {"utlatande": "godkann", "kriterier": [], "blockerande": [], "forslag": [], "sammanfattning": "Bra."}

    def test_block_turns_approve_into_change(self):
        ut = granskning.bind_mutationer(self.UTL, {"mutationer": {**OVERLEVDE, "krav": "blockera"}})
        self.assertEqual(ut["utlatande"], "andra")
        self.assertIn("products/app.py:4", ut["blockerande"][0])

    def test_warn_and_all_killed_leave_the_verdict(self):
        self.assertIs(granskning.bind_mutationer(self.UTL, {"mutationer": {**OVERLEVDE, "krav": "varna"}}), self.UTL)
        self.assertIs(granskning.bind_mutationer(self.UTL, {"mutationer": {**ALLA_DODA, "krav": "blockera"}}), self.UTL)
        self.assertIs(granskning.bind_mutationer(self.UTL, {}), self.UTL)

    def test_the_reviewer_sees_the_survivors(self):
        text = granskning.underlag("mål", {"ok": True, "antal": 3, "mutationer": {**OVERLEVDE, "krav": "varna"}},
                                   ["products/app.py"], "diff", False)
        self.assertIn("2 av 3 mutanter", text)
        self.assertIn("products/app.py:4 a > b -> a <= b", text)


if __name__ == "__main__":
    unittest.main()
