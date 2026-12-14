"""416: arbetaren läser rådslagets familjelås ([FAMILJ:...]) ur rollhuvudet och skickar det som las_familjer.

Låset läses bara ur huvudet som databasen skriver först i målet (415:s zeus_roll_vack_415); text längre in i målet
(underlag, frågan, modellsvar) kan inte låsa eller låsa upp. Växeln (supabase/functions/vaxel/core.ts) prövar listan
och faller aldrig tyst tillbaka till en annan familj.
"""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs mss/pyautogui/anthropic/supabase and loads the worker

worker = base.worker
REPO = Path(__file__).resolve().parents[1]
PID = "33333333-4444-5555-6666-777777777777"
TASK = "22222222-2222-2222-2222-222222222222"
HUVUD = f"[TEXTLÄGE] [KLASS:granska] [ROLL:radslag {PID}] "


class Familjelas(unittest.TestCase):
    def test_rollhuvudet_med_en_familj(self):
        self.assertEqual(worker.task_las_familjer(HUVUD + "[FAMILJ:openai] Rollpaket ..."), ["openai"])

    def test_rollhuvudet_med_tva_familjer(self):
        self.assertEqual(worker.task_las_familjer(HUVUD + "[FAMILJ:anthropic,xiaomi_mimo] Rollpaket"),
                         ["anthropic", "xiaomi_mimo"])

    def test_utan_las(self):
        self.assertIsNone(worker.task_las_familjer(HUVUD + "Rollpaket (styrkontrakt) [FAMILJ:openai]"))
        self.assertIsNone(worker.task_las_familjer("[TEXTLÄGE] [KLASS:granska] Fråga [FAMILJ:openai] "))
        self.assertIsNone(worker.task_las_familjer(""))
        self.assertIsNone(worker.task_las_familjer(None))

    def test_las_langre_in_i_malet_rakhas_inte(self):
        mal = HUVUD + "Rollpaket\n\n" + HUVUD + "[FAMILJ:openai] "
        self.assertIsNone(worker.task_las_familjer(mal))
        self.assertIsNone(worker.task_las_familjer("Underlag: " + HUVUD + "[FAMILJ:openai] x"))

    def test_ogiltiga_id_och_dubbletter(self):
        self.assertIsNone(worker.task_las_familjer(HUVUD + "[FAMILJ:OpenAI] x"))
        self.assertIsNone(worker.task_las_familjer(HUVUD + "[FAMILJ:openai,openai] x"))
        self.assertIsNone(worker.task_las_familjer(HUVUD + "[FAMILJ:] x"))
        self.assertIsNone(worker.task_las_familjer(HUVUD + "[FAMILJ:a] x"))

    def test_kroppen_bar_laset(self):
        c = worker.VaxelClient("https://x.supabase.co/", "hemlig", "zeus", TASK, "granska", "zeus-cloud", 16000)
        self.assertNotIn("las_familjer", c.body({"max_tokens": 100, "messages": []}))
        c.las_familjer = ["openai"]
        self.assertEqual(c.body({"max_tokens": 100, "messages": []})["las_familjer"], ["openai"])

    def test_samma_form_som_databasen_skriver(self):
        sql = (REPO / "supabase/migrations/415_qa_roll.sql").read_text(encoding="utf-8")
        self.assertIn("'[FAMILJ:' || array_to_string(p_familjer, ',') || '] '", sql)
        self.assertIn("f !~ '^[a-z0-9_]{2,40}$'", sql)
        src = (REPO / "worker_v1_2.py").read_text(encoding="utf-8")
        self.assertIn("vaxel.las_familjer = task_las_familjer(task.get(\"goal\") or \"\")", src)

    def test_vaxeln_tar_emot_laset(self):
        core = (REPO / "supabase/functions/vaxel/core.ts").read_text(encoding="utf-8")
        self.assertIn('"las_familjer"', core)
        self.assertRegex(core, r"ingen tyst fallback|las_familjer får inte ha dubbletter")


if __name__ == "__main__":
    unittest.main()
