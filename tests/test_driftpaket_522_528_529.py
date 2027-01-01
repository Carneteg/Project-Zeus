"""Driftflödets förberedelse och hashbindning, utan databas eller verkligt ja."""
from pathlib import Path
import sys
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402


class Driftpaket(unittest.TestCase):
    fall = {
        "522": ("budgetvakt", 4, {"488", "490", "526"}),
        "528": ("provbudget", 3, {"146", "180"}),
        "529": ("utfallsvakt", 3, {"091", "210", "341", "343", "375", "376", "526"}),
    }

    def setUp(self):
        self.status = z.migrationsstatus.las(ROOT)
        # Proven ska också kunna köras efter installation.
        self.status["i_drift"] = sorted(set(self.status["i_drift"]).difference(self.fall))
        self.status["ej_i_drift"] = sorted(set(self.status["ej_i_drift"]).union(self.fall))

    def test_saknat_ja_stoppar_aven_med_provpaket(self):
        with mock.patch.object(z, "las_drift_ja", return_value={}):
            for nr in self.fall:
                with self.subTest(nr=nr), self.assertRaisesRegex(z.Stopp, "Tobias ja saknas"):
                    z.forbered([nr], status=self.status)

    def test_529_kraver_leveranskvitton(self):
        self.status["i_drift"].remove("376")
        with mock.patch.object(z, "las_drift_ja", return_value={"529": "prov"}):
            with self.assertRaisesRegex(z.Stopp, "376"):
                z.forbered(["529"], status=self.status)

    def test_alla_tre_med_separat_test_och_antal(self):
        with mock.patch.object(z, "las_drift_ja", return_value=dict.fromkeys(self.fall, "prov")):
            plan = z.forbered(list(self.fall), status=self.status)
        self.assertEqual([p["nr"] for p in plan], list(self.fall))
        for p in plan:
            nr = p["nr"]
            namn, antal, krav = self.fall[nr]
            fn = f"zeus_selftest_{namn}_{nr}"
            with self.subTest(nr=nr):
                self.assertEqual(p["sjalvtester"], [fn])
                self.assertEqual(p["antal"], {fn: antal})
                self.assertTrue(krav.issubset(p["kraver"]))
                self.assertNotIn(fn, p["text"])
                self.assertEqual(p["testtext"].lower().count("return query"), antal)
                self.assertIn(fn, p["testtext"])
                with self.assertRaisesRegex(z.Stopp, "versionsbundna"):
                    z.driftpaket(nr, "0" * 64, ROOT)
