import copy
import importlib.util
import unittest
from pathlib import Path

_spec = importlib.util.spec_from_file_location("byggplan", Path(__file__).resolve().parents[1] / "scripts" / "byggplan.py")
bp = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(bp)


def plan(*uppg):
    return {"parter": ["claude", "codex", "cursor", "tobias"], "statusar": ["redo", "pågår", "hinder", "klar", "struken"],
            "uppgifter": [dict({"reserv": "codex", "uppgift": "x", "klart_nar": "y", "beror_pa": []}, **u) for u in uppg]}


class Byggplan(unittest.TestCase):
    def test_filen_i_repot_ar_giltig(self):
        self.assertEqual(bp.fel(bp.las()), [])

    def test_varje_part_har_en_uppgift(self):
        p = bp.las()
        for part in ("claude", "codex", "cursor"):
            self.assertTrue(any(u["part"] == part for u in p["uppgifter"]), part)

    def test_pagaende_gar_fore_redo(self):
        p = plan({"id": "A", "part": "claude", "status": "redo"}, {"id": "B", "part": "claude", "status": "pågår"})
        self.assertEqual(bp.nasta(p, "claude")["id"], "B")

    def test_beroende_som_inte_ar_klart_spärrar(self):
        p = plan({"id": "A", "part": "codex", "status": "redo", "reserv": "claude"},
                 {"id": "B", "part": "claude", "status": "redo", "beror_pa": ["A"]},
                 {"id": "C", "part": "claude", "status": "redo"})
        self.assertEqual(bp.nasta(p, "claude")["id"], "C")
        p["uppgifter"][0]["status"] = "klar"
        self.assertEqual(bp.nasta(p, "claude")["id"], "B")

    def test_hinder_och_klar_hoppas_over(self):
        p = plan({"id": "A", "part": "claude", "status": "hinder"}, {"id": "B", "part": "claude", "status": "klar"})
        self.assertIsNone(bp.nasta(p, "claude"))

    def test_fel_listas(self):
        p = plan({"id": "A", "part": "tobias", "status": "redo"}, {"id": "A", "part": "claude", "status": "okänd", "reserv": "claude"},
                 {"id": "C", "part": "claude", "status": "redo", "beror_pa": ["Z"]})
        f = " | ".join(bp.fel(p))
        for ord_ in ("dubbla id", "otillåten part", "reserven", "okänd status", "okänd uppgift Z"):
            self.assertIn(ord_, f)

    def test_cykel_nekas(self):
        p = plan({"id": "A", "part": "claude", "status": "redo", "beror_pa": ["B"]},
                 {"id": "B", "part": "claude", "status": "redo", "beror_pa": ["A"]})
        self.assertIn("beroendena har en cykel", bp.fel(p))

    def test_klar_med_oklart_beroende_nekas(self):
        p = plan({"id": "A", "part": "claude", "status": "redo"}, {"id": "B", "part": "claude", "status": "klar", "beror_pa": ["A"]})
        self.assertIn("B: klar fast ett beroende inte är klart", bp.fel(p))

    def test_pagar_med_oklart_beroende_nekas(self):
        p = plan({"id": "A", "part": "claude", "status": "redo"}, {"id": "B", "part": "claude", "status": "pågår", "beror_pa": ["A"]})
        self.assertIn("B: pågår fast ett beroende inte är klart", bp.fel(p))

    def test_main_avbryter_vid_trasig_plan(self):
        import io, contextlib
        orig = bp.las
        bp.las = lambda: plan({"id": "A", "part": "claude", "status": "okänd"})
        try:
            with contextlib.redirect_stdout(io.StringIO()) as ut:
                self.assertEqual(bp.main(["claude"]), 1)
            self.assertIn("okänd status", ut.getvalue())
        finally:
            bp.las = orig

    def test_main_utan_plan_pa_main_ger_meddelande(self):
        import io, contextlib
        orig = bp.las_main
        bp.las_main = lambda: None
        try:
            with contextlib.redirect_stdout(io.StringIO()) as ut:
                self.assertEqual(bp.main(["--main", "claude"]), 1)
            self.assertIn("finns inte på origin/main", ut.getvalue())
        finally:
            bp.las_main = orig

    def test_uppgift_utan_id_kraschar_inte(self):
        p = plan({"part": "claude", "status": "klar", "beror_pa": ["A"]}, {"id": "A", "part": "claude", "status": "redo"})
        self.assertIn("None: saknar id", bp.fel(p))


if __name__ == "__main__":
    unittest.main()
