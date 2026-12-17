"""G-S behöver 466 även när PostgreSQL godtar triggern utan hjälpfunktionen."""
import unittest

from scripts import migrationsstatus, zeus_drift_godkand as drift


class Projektstart(unittest.TestCase):
    def test_beroende_och_effekt(self):
        status = migrationsstatus.las()
        rad = status["driftordning"]["481"]
        self.assertIn("466", drift.forutsattningar("481", "", status))
        self.assertIn("Lokal pantinsamling", rad)
        self.assertIn("Bygge", rad)
        status["driftordning"]["481"] = rad.replace("Kräver 466", "efter 466")
        self.assertNotIn("466", drift.forutsattningar("481", "", status))
