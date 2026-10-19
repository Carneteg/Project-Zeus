"""Växelplanen 3b: agentens prompt börjar likadant steg efter steg, så att
leverantörens prefixcache träffar. Målet ligger i ett eget block med en
cachebrytpunkt, och historiken flyttas i hela block i stället för ett steg i taget."""
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubbar skrivbordsmodulerna och laddar agenten

agent = base.agent


def steg(i):
    return {"step": i, "tool": "read_file", "args": {"path": f"docs/f{i}.md"}, "result": {"success": True, "content": "x" * 50}}


class Historiken(unittest.TestCase):
    def test_the_window_starts_on_a_block_boundary_and_holds_8_to_15_entries(self):
        for n in range(0, 60):
            h = [steg(i) for i in range(n)]
            w = agent.history_window(h)
            self.assertEqual(w, h[max(0, (n // 8 - 1) * 8):])
            if n >= 8:
                self.assertTrue(8 <= len(w) <= 15, (n, len(w)))
                self.assertEqual(w[0]["step"] % 8, 0)

    def test_two_steps_in_a_row_share_the_start_of_the_history_byte_for_byte(self):
        delade = 0
        for n in range(9, 60):
            fore = agent.compact_history([steg(i) for i in range(n)])
            efter = agent.compact_history([steg(i) for i in range(n + 1)])
            if fore[0]["step"] != efter[0]["step"]:
                continue  # fönstret flyttade ett block; nästa steg delar början igen
            stabil = len(fore) - 2  # de två sista visas i sin helhet och komprimeras sedan
            self.assertEqual(json.dumps(fore[:stabil], ensure_ascii=False), json.dumps(efter[:stabil], ensure_ascii=False), n)
            delade += 1
        self.assertGreater(delade, 40, "de flesta steg ska dela början")


class Prompten(unittest.TestCase):
    def setUp(self):
        self.anrop = []
        test = self

        class Klient:
            class messages:
                @staticmethod
                def create(**req):
                    test.anrop.append(req)
                    return object()

        self.sparade = (agent._model_client, agent._track_usage)
        agent._model_client = lambda: Klient
        agent._track_usage = lambda r: None

    def tearDown(self):
        agent._model_client, agent._track_usage = self.sparade

    def test_the_goal_is_a_stable_cached_block_before_what_changes(self):
        mal = "Skriv en rapport om leveranserna."
        agent.ask_agent(mal, [steg(i) for i in range(10)], {"loop_detected": False})
        agent.ask_agent(mal, [steg(i) for i in range(11)], {"loop_detected": True})
        a, b = (r["messages"][0]["content"] for r in self.anrop)
        self.assertEqual(len(a), 2)
        self.assertEqual(a[0], b[0], "målblocket ska vara byte-identiskt mellan stegen")
        self.assertEqual(a[0]["cache_control"], {"type": "ephemeral"})
        self.assertIn(mal, a[0]["text"])
        self.assertNotIn("TODAY'S DATE", a[0]["text"])
        self.assertNotIn("cache_control", a[1])
        self.assertIn("CURRENT TASK STATE", a[1]["text"])
        # Systemprompten och verktygen är också desamma mellan stegen.
        self.assertEqual(self.anrop[0]["system"], self.anrop[1]["system"])
        self.assertEqual(json.dumps(self.anrop[0]["tools"]), json.dumps(self.anrop[1]["tools"]))


if __name__ == "__main__":
    unittest.main()
