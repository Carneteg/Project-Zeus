"""tests/privat.py och workflowen zeus-privat-prov (Tobias 2026-12-10, affärsdokumenten i Carneteg/Zeus-private).

Körs i Kontrakt utan det privata repot."""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import privat  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github/workflows/zeus-privat-prov.yml"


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

    def test_alla_prov_som_laser_privat_kors_i_workflowen(self):
        anvandare = sorted(f.stem for f in (ROOT / "tests").glob("test_*.py")
                           if f.name != "test_privat.py"
                           and re.search(r"\bprivat\b", f.read_text(encoding="utf-8")) and
                           re.search(r"^\s*(import privat\b|from privat import|.*import_module\(.privat.\))",
                                     f.read_text(encoding="utf-8"), re.M))
        self.assertTrue(anvandare)
        for modul in anvandare:
            self.assertIn(f"tests.{modul}", self.wf, f"{modul} läser Zeus-private men körs inte i zeus-privat-prov")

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
