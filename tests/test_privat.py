"""tests/privat/ och workflowen zeus-privat-prov (Tobias 2026-12-10, affärsdokumenten i Carneteg/Zeus-private).

Körs i Kontrakt utan det privata repot. Hjälpmodulen läses in från sin fil, utan att tests/privat läggs i sys.path."""
import ast
import importlib.util
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PRIVAT = ROOT / "tests" / "privat"
WORKFLOW = ROOT / ".github/workflows/zeus-privat-prov.yml"

_spec = importlib.util.spec_from_file_location("_zeus_privat_kontroll", PRIVAT / "zeus_privat.py")
privat = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(privat)


class PrivatText(unittest.TestCase):
    """Loggarna från Actions är publika: ett fallerande prov får aldrig skriva ut privat text."""

    def test_repr_visar_inte_innehallet(self):
        t = privat.PrivatText("hemligt ägarbeslut")
        self.assertNotIn("hemligt", repr(t))
        for del_ in (t[0:7], t.split(" ")[0], t.rsplit(" ")[0], t.partition(" ")[0]):
            self.assertIsInstance(del_, privat.PrivatText)
            self.assertNotIn("hemligt", repr(del_))

    def test_fallerande_assertin_skriver_bara_nalen(self):
        t = privat.PrivatText("hemligt ägarbeslut")
        with self.assertRaises(AssertionError) as fel:
            self.assertIn("saknas", t)
        self.assertIn("'saknas'", str(fel.exception))
        self.assertNotIn("hemligt", str(fel.exception))

    def test_omvandlingar_visar_inte_innehallet(self):
        t = privat.PrivatText("hemligt ägarbeslut\nrad två")
        for v in (str(t), f"{t}", "{}".format(t), "%s" % (t,), repr(t.strip()), repr(t.lower()), repr(t.replace("a", "b")),
                  repr(t + "x"), repr("x" + t), repr(t.splitlines()[0])):
            self.assertNotIn("hemligt", v)
        self.assertTrue("ägarbeslut" in t and t.index("ägar") == 8)
        with self.assertRaises(AssertionError) as fel:
            self.assertEqual(t, "annat")
        self.assertNotIn("hemligt", str(fel.exception))
        with self.assertRaises(AssertionError) as fel:
            self.assertMultiLineEqual(t, "annat\n")
        self.assertNotIn("hemligt", str(fel.exception))

    def test_las_ger_privat_text(self):
        self.assertIn("return PrivatText(", Path(privat.__file__).read_text(encoding="utf-8"))


class Workflowen(unittest.TestCase):
    def setUp(self):
        self.wf = WORKFLOW.read_text(encoding="utf-8")

    def test_proven_kors_isolerat_och_minst_ett_maste_koras(self):
        self.assertIn("python3 -I -m unittest discover -v -s tests/privat -t tests/privat", self.wf)
        self.assertIn("set -o pipefail", self.wf)
        self.assertRegex(self.wf, r"grep -Eq '\^Ran \[1-9\]")
        self.assertNotIn("tests.test_", self.wf)

    def test_privata_prov_ligger_bara_i_tests_privat(self):
        # Utanför tests/privat/ läser inget prov Zeus-private, och tests/privat importerar bara standardbiblioteket
        # och sina egna moduler: allt som körs med hemligheten ligger i den C-listade mappen.
        utanfor = [str(f.relative_to(ROOT)) for f in (ROOT / "tests").rglob("*.py")
                   if PRIVAT not in f.parents and f.name != "test_privat.py"
                   and re.search(r"zeus_privat|\.zeus-private|ZEUS_PRIVAT", f.read_text(encoding="utf-8"))]
        self.assertEqual(utanfor, [])
        egna = {f.stem for f in PRIVAT.rglob("*.py")}
        self.assertFalse((PRIVAT / "__init__.py").exists(), "Kontrakts discover av tests/ ska inte gå in i tests/privat")
        for f in PRIVAT.rglob("*.py"):
            for nod in ast.walk(ast.parse(f.read_text(encoding="utf-8"))):
                namn = []
                if isinstance(nod, ast.Import):
                    namn = [a.name for a in nod.names]
                elif isinstance(nod, ast.ImportFrom):
                    self.assertEqual(nod.level, 0, f"{f.name}: relativ import")
                    namn = [nod.module or ""]
                for n in namn:
                    topp = n.split(".")[0]
                    self.assertTrue(topp in egna or topp in __import__("sys").stdlib_module_names,
                                    f"{f.name} importerar {n}, som inte är standardbibliotek eller egen modul")
                if isinstance(nod, ast.Call) and getattr(nod.func, "attr", getattr(nod.func, "id", "")) in (
                        "import_module", "__import__", "exec", "eval", "spec_from_file_location"):
                    self.fail(f"{f.name}: dynamisk import eller exec")

    def test_hemligheten_bara_pa_main(self):
        on = self.wf.split("\non:\n", 1)[1].split("\npermissions:", 1)[0]
        for trigger in ("pull_request", "workflow_dispatch", "workflow_run", "pull_request_target"):
            self.assertNotIn(trigger, on)
        self.assertIn("branches: [main]", on)
        self.assertEqual(self.wf.count("secrets."), 1)
        self.assertEqual(self.wf.count("persist-credentials: false"), 2)
        self.assertIn('ZEUS_PRIVAT_KRAV: "1"', self.wf)
        for rad in re.findall(r"uses: (\S+)", self.wf):
            self.assertRegex(rad, r"@[0-9a-f]{40}$", "actions låses till en commit i en workflow med hemlighet")


if __name__ == "__main__":
    unittest.main()
