"""Prov 2026-12-12: ett omförsök av kritisk planering skickar underkannanden >= 1 till Växeln.

Växeln (supabase/functions/vaxel/core.ts, kritiskSkrivaProv) prövar då toppklassen direkt i stället för skriva-klassens
förstahandsmodell. Ett vanligt kritiskt mål skickar inget underkännande, och ett befintligt antal skrivs aldrig över.
"""
import unittest

from tests.test_kritisk_planering_363 import BYGGPLAN, TASK, WS, Fabrik, worker


class OmforsokTillToppklassen(Fabrik):
    def test_test_fabrikens_egna_prov_ar_arvda(self):
        self.assertTrue(hasattr(self, "test_kritiskt_mal_far_kontrollen_och_taket_galler"))

    def test_omforsok_skickar_ett_underkannande(self):
        goal = BYGGPLAN + "\n\nOmförsök (356): förra planförslaget för projektet nekades (delarna numreras fel)."
        c = worker.make_vaxel_client(self.db, {"id": TASK, "workspace_id": WS, "goal": goal})
        body = c.body({"max_tokens": 10, "messages": []})
        self.assertIs(body.get("kritisk"), True)
        self.assertEqual(body.get("underkannanden"), 1)

    def test_vanligt_kritiskt_mal_skickar_inget_underkannande(self):
        c = worker.make_vaxel_client(self.db, {"id": TASK, "workspace_id": WS, "goal": BYGGPLAN})
        body = c.body({"max_tokens": 10, "messages": []})
        self.assertIs(body.get("kritisk"), True)
        self.assertNotIn("underkannanden", body)

    def test_markoren_utan_kritiskt_huvud_ger_inget_underkannande(self):
        goal = "[KLASS:skriva] Skriv en text. Omförsök (356): något."
        c = worker.make_vaxel_client(self.db, {"id": TASK, "workspace_id": WS, "goal": goal})
        self.assertNotIn("underkannanden", c.body({"max_tokens": 10, "messages": []}))

    def test_markoren_mitt_i_texten_ger_inget_underkannande(self):
        goal = BYGGPLAN + " Citerad text: Omförsök (356): något."
        c = worker.make_vaxel_client(self.db, {"id": TASK, "workspace_id": WS, "goal": goal})
        self.assertNotIn("underkannanden", c.body({"max_tokens": 10, "messages": []}))


if __name__ == "__main__":
    unittest.main()
