import unittest

from worker_v1_2 import build_rad_goal


class StyrelsensProduktprov(unittest.TestCase):
    def test_bara_ideernas_styrelse_forebereder_produkttester(self):
        rad = {"mapp": "docs/rad/prov", "fraga": "Visa vattenstånd."}
        skill = {"id": "test", "namn": "Roll", "text": "Rollens uppgift."}
        for roll in ("board", "domare", "expert"):
            for ar_ide in (False, True):
                with self.subTest(roll=roll, ar_ide=ar_ide):
                    ctx = {**rad, "ide_id": "id" if ar_ide else None}
                    goal = build_rad_goal(ctx, {**skill, "roll": roll},
                                          experts=None if roll == "expert" else [])
                    self.assertEqual("Nästa 3 tester:" in goal, ar_ide and roll == "board")
