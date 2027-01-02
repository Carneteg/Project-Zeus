"""G-Q ärvde basen både före och efter 466. Avskriven 2027-01-02: texten står kvar i STATUS.json."""
import json
import unittest
from pathlib import Path

from scripts import zeus_drift_godkand as drift


class QaDriftordning(unittest.TestCase):
    def test_arver_bas_och_informerar_om_producent(self):
        fil = Path(__file__).resolve().parents[1] / "supabase/migrations/STATUS.json"
        rad = json.loads(fil.read_text(encoding="utf-8"))["driftordning"]["482"]
        self.assertTrue(rad.startswith("Avskriven 2027-01-02"))
        self.assertIn("Driftsätt inte 482 förrän det finns en plan för #1631", rad)
        status = {"driftordning": {"482": rad}}
        self.assertIsNone(drift.forvantat_fore("482", status))
        for bas in [(31, 0, 173, 1, 0), (35, 0, 176, 1, 0)]:
            self.assertEqual(drift.forvantat_efter("482", bas, status), bas)

        status["driftordning"]["482"] = "Advisors väntas bli 35/0/176/1 från 35/0/176/1 efter 466"
        self.assertNotEqual(drift.forvantat_efter("482", (31, 0, 173, 1, 0), status), (31, 0, 173, 1, 0))
