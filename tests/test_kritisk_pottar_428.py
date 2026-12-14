"""428 (Tobias 2026-12-07, "Bygge 500 kr, loopar 30 kr"): byggplaner läser byggplanernas pott (zeus_kritisk_kvar_bygg,
kritisk.bygg_kr_per_dygn), allt annat kritiskt looparnas (zeus_kritisk_kvar, kritisk.kr_per_dygn). Saknas byggpotten
(före drift av 428) eller ger den fel läses looparnas pott som förut; ett fel där ger ett vanligt anrop."""
import os
import sys
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs mss/pyautogui/anthropic/supabase and loads the worker
from test_kritisk_planering_363 import BYGGPLAN, OMPLANERA, UTREDNING, RIKTNING, TASK, WS, ID

worker, FakeDB, Res = base.worker, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]
MIG = (REPO / "supabase/migrations/428_kritisk_pottar.sql").read_text(encoding="utf-8")


class Huvudet(unittest.TestCase):
    def test_byggplan_och_riktning_ar_byggplaner(self):
        for goal in (BYGGPLAN, RIKTNING):
            self.assertTrue(worker.BYGGPLAN_HUVUD.match(goal), goal)

    def test_loopar_ar_inte_byggplaner(self):
        for goal in (OMPLANERA, UTREDNING, f"[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE {ID}] [KRITISK] x",
                     f" [TEXTLÄGE] [BYGGPLAN {ID}] x", f"[TEXTLÄGE] [BYGGPLAN inte-ett-id] x", ""):
            self.assertFalse(worker.BYGGPLAN_HUVUD.match(goal), goal)

    def test_samma_monster_som_databasen(self):
        self.assertIn(r"'^\[TEXTLÄGE\] \[BYGGPLAN [0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\] '", MIG)
        self.assertIn(r'r"^\[TEXTLÄGE\] \[BYGGPLAN [0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\] "',
                      (REPO / "worker_v1_2.py").read_text(encoding="utf-8"))


class Pottar(unittest.TestCase):
    def db(self, svar, fel_for=()):
        db = FakeDB()
        db.anrop = []

        def rpc(name, args):
            db.anrop.append((name, args))
            if name in fel_for:
                def boom():
                    raise RuntimeError("saknas")
                return types.SimpleNamespace(execute=boom)
            return types.SimpleNamespace(execute=lambda: Res(svar[name]))
        db.rpc = rpc
        return db

    def test_byggplan_laser_byggpotten(self):
        db = self.db({"zeus_kritisk_kvar_bygg": {"tillat": True}, "zeus_kritisk_kvar": {"tillat": False}})
        self.assertTrue(worker.kritisk_tillaten(db, "zeus", True))
        self.assertEqual(db.anrop, [("zeus_kritisk_kvar_bygg", {"p_workspace": "zeus"})])

    def test_full_byggpott_ger_vanligt_anrop_utan_att_lana_looparnas(self):
        db = self.db({"zeus_kritisk_kvar_bygg": {"tillat": False}, "zeus_kritisk_kvar": {"tillat": True}})
        self.assertFalse(worker.kritisk_tillaten(db, "zeus", True))
        self.assertEqual([n for n, _ in db.anrop], ["zeus_kritisk_kvar_bygg"])

    def test_loop_laser_looparnas_pott(self):
        db = self.db({"zeus_kritisk_kvar_bygg": {"tillat": True}, "zeus_kritisk_kvar": {"tillat": False}})
        self.assertFalse(worker.kritisk_tillaten(db, "zeus"))
        self.assertEqual([n for n, _ in db.anrop], ["zeus_kritisk_kvar"])

    def test_utan_byggpott_lases_looparnas_som_fore_428(self):
        db = self.db({"zeus_kritisk_kvar": {"tillat": True}}, fel_for=("zeus_kritisk_kvar_bygg",))
        self.assertTrue(worker.kritisk_tillaten(db, "zeus", True))
        self.assertEqual([n for n, _ in db.anrop], ["zeus_kritisk_kvar_bygg", "zeus_kritisk_kvar"])

    def test_fel_i_bada_ger_vanligt_anrop(self):
        db = self.db({}, fel_for=("zeus_kritisk_kvar_bygg", "zeus_kritisk_kvar"))
        self.assertFalse(worker.kritisk_tillaten(db, "zeus", True))


class Fabrik(unittest.TestCase):
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["zeus_installningar"] = [{"nyckel": "exekverare.via_vaxel", "varde": True},
                                              {"nyckel": "exekverare.standardklass", "varde": "research"}]
        self.db.rows["zeus_workspaces"] = [{"id": WS, "slug": "zeus"}]
        self.db.rows["zeus_klasser"] = [{"klass": "skriva", "max_tokens_tak": 16000}]
        self.anrop = []

        def rpc(name, args):
            self.anrop.append(name)
            if name in ("zeus_kritisk_kvar", "zeus_kritisk_kvar_bygg"):
                return types.SimpleNamespace(execute=lambda: Res({"tillat": True}))
            return types.SimpleNamespace(execute=lambda: Res(0))
        self.db.rpc = rpc
        self._env = {k: os.environ.get(k) for k in ("SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "WORKER_NAME")}
        os.environ.update({"SUPABASE_URL": "https://x.supabase.co", "SUPABASE_SERVICE_ROLE_KEY": "k", "WORKER_NAME": "zeus-cloud"})

    def tearDown(self):
        for k, v in self._env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v

    def test_varje_mal_far_sin_pott(self):
        for goal, rpc in ((BYGGPLAN, "zeus_kritisk_kvar_bygg"), (RIKTNING, "zeus_kritisk_kvar_bygg"),
                          (OMPLANERA, "zeus_kritisk_kvar"), (UTREDNING, "zeus_kritisk_kvar")):
            self.anrop.clear()
            c = worker.make_vaxel_client(self.db, {"id": TASK, "workspace_id": WS, "goal": goal})
            self.assertIs(c.body({"max_tokens": 10, "messages": []}).get("kritisk"), True, goal)
            self.assertEqual([a for a in self.anrop if a.startswith("zeus_kritisk")], [rpc], goal)


if __name__ == "__main__":
    unittest.main()
