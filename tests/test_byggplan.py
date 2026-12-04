import contextlib
import importlib.util
import io
import unittest
from unittest.mock import patch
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

    def test_aktiva_byggare_och_historisk_cursor(self):
        p = bp.las()
        self.assertEqual(bp.aktiva_byggare(p), ["claude", "codex"])
        self.assertIn("cursor", p["parter"])
        self.assertTrue(any(u["part"] == "cursor" and u["status"] == "klar" for u in p["uppgifter"]))
        self.assertIsNone(bp.nasta(p, "cursor"))
        self.assertTrue(all(bp.nasta(p, part) for part in bp.aktiva_byggare(p)))

    def test_main_skriver_de_aktiva_byggarna_och_historik_kan_lasas(self):
        p = bp.las()
        with patch.object(bp, "las_main", return_value=p), contextlib.redirect_stdout(io.StringIO()) as ut:
            self.assertEqual(bp.main(["--main"]), 0)
        self.assertEqual([rad.split(":")[0] for rad in ut.getvalue().splitlines()], ["claude", "codex"])
        with patch.object(bp, "las_main", return_value=p), contextlib.redirect_stdout(io.StringIO()) as ut:
            self.assertEqual(bp.main(["--main", "cursor"]), 0)
        self.assertEqual(ut.getvalue(), "cursor: ingen aktiv byggare\n")
        aldre = plan({"id": "K1", "part": "cursor", "status": "pågår", "reserv": "claude"})
        self.assertEqual(bp.fel(aldre), [])
        self.assertEqual(bp.nasta(aldre, "cursor")["id"], "K1")

    def test_inaktiv_byggare_och_reserv_faller_pa_vantande_rader(self):
        p = plan({"id": "A", "part": "cursor", "status": "redo", "reserv": "claude"},
                 {"id": "B", "part": "claude", "status": "hinder", "reserv": "cursor"},
                 {"id": "C", "part": "cursor", "status": "klar", "reserv": "claude"})
        p["aktiva_byggare"] = ["claude", "codex"]
        self.assertEqual(bp.fel(p), [
            "A: pågående eller väntande uppgift har en inaktiv byggare",
            "B: pågående eller väntande uppgift har en inaktiv reserv",
        ])
        self.assertIsNone(bp.nasta(p, "cursor"))

    def test_ogiltig_aktiv_lista_nekas(self):
        for aktiva in (None, [], ["claude", "tobias"], ["claude", "claude"], [{}]):
            with self.subTest(aktiva=aktiva):
                p = dict(plan(), aktiva_byggare=aktiva)
                self.assertIn("aktiva_byggare ska vara en lista av unika kända byggare", bp.fel(p))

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
        orig = bp.las
        bp.las = lambda: plan({"id": "A", "part": "claude", "status": "okänd"})
        try:
            with contextlib.redirect_stdout(io.StringIO()) as ut:
                self.assertEqual(bp.main(["claude"]), 1)
            self.assertIn("okänd status", ut.getvalue())
        finally:
            bp.las = orig

    def test_main_utan_plan_pa_main_ger_meddelande(self):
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
