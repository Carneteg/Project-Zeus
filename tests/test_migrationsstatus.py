"""scripts/migrationsstatus.py: STATUS.json plus supabase/migrations/vantar/NNN.json (2026-12-08)."""

import json
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / "scripts"))
import migrationsstatus as ms  # noqa: E402


class Migrationsstatus(unittest.TestCase):
    def rot(self, status, vantar=None):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        d = Path(t.name)
        (d / "supabase/migrations").mkdir(parents=True)
        (d / "supabase/migrations/STATUS.json").write_text(json.dumps(status), encoding="utf-8")
        if vantar is not None:
            (d / "supabase/migrations/vantar").mkdir()
            for namn, innehall in vantar.items():
                (d / "supabase/migrations/vantar" / namn).write_text(innehall, encoding="utf-8")
        return d

    STATUS = {"beskrivning": "x", "i_drift": ["100", "102", "101"], "ej_i_drift": ["103"],
              "driftordning": {"101": "Driftsatt.", "103": "Ej i drift. Kräver 101."}}

    def test_utan_katalog_ar_det_status_som_den_ar(self):
        self.assertEqual(ms.las(self.rot(self.STATUS)), self.STATUS)

    def test_vantande_filer_laggs_sist_i_nummerordning_och_i_drift_hoppas_over(self):
        rot = self.rot(self.STATUS, {"105.json": '{"driftordning": "Ej i drift. Kräver 103."}',
                                     "104.json": '{"driftordning": "Ej i drift."}',
                                     "102.json": '{"driftordning": "Gammal text, redan i drift."}',
                                     "README.md": "Förklaring."})
        s = ms.las(rot)
        self.assertEqual(s["i_drift"], ["100", "102", "101"])
        self.assertEqual(s["ej_i_drift"], ["103", "104", "105"])
        self.assertEqual(s["driftordning"]["105"], "Ej i drift. Kräver 103.")
        self.assertNotIn("102", s["driftordning"])
        self.assertEqual(s["beskrivning"], "x")

    def test_fel_stoppar(self):
        for namn, innehall in (("103.json", '{"driftordning": "Dubbelt."}'),
                               ("12.json", '{"driftordning": "x"}'),
                               ("104.txt", "x"),
                               ("104.json", '{"driftordning": ""}'),
                               ("104.json", '{"driftordning": "x", "annat": 1}'),
                               ("104.json", '["x"]'),
                               ("104.json", "inte json")):
            with self.subTest(namn=namn, innehall=innehall):
                with self.assertRaises(ValueError):
                    ms.las(self.rot(self.STATUS, {namn: innehall}))

    def test_repots_lage_gar_att_lasa(self):
        s = ms.las(REPO)
        self.assertFalse(set(s["i_drift"]) & set(s["ej_i_drift"]))
        for nr in s["ej_i_drift"]:
            self.assertTrue(list((REPO / "supabase/migrations").glob(nr + "_*.sql")), nr)


if __name__ == "__main__":
    unittest.main()
