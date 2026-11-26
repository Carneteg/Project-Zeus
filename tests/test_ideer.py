"""ZEUS-UPPDRAG v2.0 (migration 073) in the worker: The board assesses every
idea after the judge, with the judge's verdict and every expert in front of
it, and the weekly scouting task is the only one that gets idea_submit."""
import hashlib
import json
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res
REPO = Path(__file__).resolve().parents[1]
BOARD = json.loads((REPO / "contracts" / "rad" / "skills" / "the-board.json").read_text(encoding="utf-8"))
MAPP = "docs/rad/2026-10-16-abcd1234"


def skill(id_, namn, roll, text):
    return {"id": id_, "namn": namn, "roll": roll, "text": text, "aktiv": True,
            "sha": hashlib.sha256(text.encode("utf-8")).hexdigest()}


class TheBoard(unittest.TestCase):
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["zeus_rad"] = [{"id": "r1", "fraga": "IDÉ ATT BEDÖMA: Offertmallar", "mapp": MAPP,
                                     "skills": ["butik"], "ide_id": "i1"}]
        self.db.rows["zeus_rad_skills"] = [
            skill("butik", "Digital produktbutik", "expert", "Du bygger butiker."),
            skill("domaren", "Domaren", "domare", "Du väger experterna."),
            {k: BOARD[k] for k in ("id", "namn", "roll", "text", "sha")} | {"aktiv": True},
        ]
        self.db.rows["agent_tasks"] = [
            {"id": "e1", "rad_id": "r1", "rad_roll": "expert", "rad_skill": "butik", "status": "completed",
             "result": "KÖR: köpare finns.", "created_at": "1"},
            {"id": "d1", "rad_id": "r1", "rad_roll": "domare", "rad_skill": "domaren", "status": "completed",
             "result": "ÄNDRA (medel): pröva priset först."},
            {"id": "b1", "rad_id": "r1", "rad_roll": "board", "rad_skill": "the-board", "status": "claimed"},
        ]
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_the_board_sees_the_experts_the_judge_and_answers_with_a_code(self):
        task = {"id": "b1", "rad_id": "r1", "rad_roll": "board", "rad_skill": "the-board"}
        goal, _ = worker.prepare_rad_task(self.db, task, self.root)
        self.assertIn(BOARD["text"], goal)
        self.assertIn("KÖR: köpare finns.", goal)
        self.assertIn("DOMARENS UTLÅTANDE", goal)
        self.assertIn("ÄNDRA (medel): pröva priset först.", goal)
        self.assertIn(f"{MAPP}/the-board.md", goal)
        self.assertIn("börjar med KÖR, ÄNDRA, VÄNTA eller STOPPA (BUILD/CHANGE/WAIT/KILL)", goal)
        self.assertIn("ALLTID ägarens beslut", goal)

    def test_a_missing_judge_is_said_not_hidden(self):
        self.db.rows["agent_tasks"][1]["status"] = "failed"
        task = {"id": "b1", "rad_id": "r1", "rad_roll": "board", "rad_skill": "the-board"}
        goal, _ = worker.prepare_rad_task(self.db, task, self.root)
        self.assertIn("DOMARENS UTLÅTANDE SAKNAS (failed)", goal)

    def test_the_judge_goal_is_unchanged(self):
        task = {"id": "d1", "rad_id": "r1", "rad_roll": "domare", "rad_skill": "domaren"}
        goal, _ = worker.prepare_rad_task(self.db, task, self.root)
        self.assertIn(f"{MAPP}/utlatande.md", goal)
        self.assertNotIn("DOMARENS UTLÅTANDE", goal)

    def test_judge_and_board_weigh_the_three_signals_for_an_idea(self):
        # Migration 126: a trend alone never becomes a KÖR.
        for task in ({"id": "d1", "rad_id": "r1", "rad_roll": "domare", "rad_skill": "domaren"},
                     {"id": "b1", "rad_id": "r1", "rad_roll": "board", "rad_skill": "the-board"}):
            goal, _ = worker.prepare_rad_task(self.db, task, self.root)
            self.assertIn("SIGNALER (126)", goal)
            self.assertIn("rekommendera inte KÖR", goal)

    def test_experts_and_councils_without_an_idea_get_no_signal_rule(self):
        goal, _ = worker.prepare_rad_task(self.db, {"id": "e1", "rad_id": "r1", "rad_roll": "expert",
                                                    "rad_skill": "butik"}, self.root)
        self.assertNotIn("SIGNALER (126)", goal)
        self.db.rows["zeus_rad"][0]["ide_id"] = None
        goal, _ = worker.prepare_rad_task(self.db, {"id": "d1", "rad_id": "r1", "rad_roll": "domare",
                                                    "rad_skill": "domaren"}, self.root)
        self.assertNotIn("SIGNALER (126)", goal)

    def test_idea_submit_requires_a_signal_per_source(self):
        tool = next(t for t in agent.TOOLS if t["name"] == "idea_submit") if hasattr(agent, "TOOLS") else None
        if tool is None:
            self.skipTest("verktygslistan är inte exponerad")
        item = tool["parameters"]["properties"]["efterfragan"]["items"]
        self.assertIn("signal", item["required"])
        self.assertEqual(item["properties"]["signal"]["enum"], ["teknik", "kundproblem", "betalningsvilja"])

    def test_the_catalogue_has_one_board_with_a_checked_text(self):
        self.assertEqual(BOARD["roll"], "board")
        self.assertEqual(BOARD["sha"], hashlib.sha256(BOARD["text"].encode("utf-8")).hexdigest())


class IdeaScouting(unittest.TestCase):
    def test_internal_finding_creates_one_read_only_review_per_slot(self):
        db = FakeDB()
        task_id = "c0a80343-7f3b-4d2e-9b1a-343000000001"

        def check(table, row):
            if any(existing["id"] == row["id"] for existing in db.rows.get(table, [])):
                raise ValueError("duplicate")
            row["status"] = "pending"

        db.check = check
        self.assertNotIn("idea_review_internal", worker.make_idea_ops(db, task_id))
        review = worker.make_idea_ops(db, task_id, github_scouting=True)["idea_review_internal"]
        args = {"slot": 1, "repo": "https://github.com/Owner/Project", "finding": "Metod för intern granskning."}
        first = review(args)
        self.assertTrue(first["success"])
        self.assertEqual(first, review(args))
        self.assertFalse(review(dict(args, finding="Ett annat konkret fynd."))["success"])
        self.assertFalse(review(dict(args, slot=4))["success"])
        self.assertFalse(review(dict(args, repo="https://github.com/owner/.."))["success"])
        row, = db.rows["agent_tasks"]
        self.assertEqual(row["id"], first["review_task_id"])
        self.assertEqual(row["source"], "board")
        self.assertTrue(row["goal"].startswith(worker.GITHUB_REVIEW_GOAL))
        self.assertIn(task_id, row["goal"])
        self.assertIn("https://github.com/owner/project", row["goal"])
        row["status"] = "failed"
        self.assertFalse(review(args)["success"])

    def setUp(self):
        self.saved = worker.idempotent
        worker.idempotent = lambda client, task_id, name, fn, **kw: fn

    def tearDown(self):
        worker.idempotent = self.saved

    def test_resumed_scout_evidence_counts_durable_ideas_for_the_task(self):
        rows = [
            {"id": "i1", "titel": "Första", "status": "analys", "created_at": "1",
             "kort": {"problem": "p", "malgrupp": "m",
                      "efterfragan": [{"signal": "kundproblem", "kalla": "K", "url": "https://x",
                                       "belagg": "Ett belägg"}]}},
            {"id": "i2", "titel": "Andra", "status": "analys", "created_at": "2",
             "kort": {"problem": "p2", "efterfragan": []}},
        ]

        class Query:
            def select(self, columns):
                self.columns = columns
                return self
            def eq(self, column, value):
                self.filter = (column, value)
                return self
            def execute(self):
                return Res(rows)

        class DB:
            def table(self, name):
                self.name = name
                self.query = Query()
                return self.query

        db = DB()
        evidence = worker.idea_verification_evidence(db, "t1")
        self.assertEqual(db.name, "zeus_ideer")
        self.assertEqual(db.query.filter, ("bevakning_task_id", "t1"))
        self.assertEqual(evidence["task_id"], "t1")
        self.assertEqual(evidence["count"], 2)
        self.assertEqual([x["id"] for x in evidence["ideas"]], ["i1", "i2"])
        self.assertTrue(evidence["ideas"][0]["required_fields_present"]["problem"])
        self.assertEqual(evidence["ideas"][0]["demand_evidence"][0]["signal"], "kundproblem")

    def test_idea_submit_sends_the_card_with_the_scouting_task(self):
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append((name, args))
                return types.SimpleNamespace(execute=lambda: Res({"ide_id": "i9", "status": "analys"}))
        ops = worker.make_idea_ops(DB(), "t1")
        card = {"titel": "Offertmallar", "anvandning": "affarside", "problem": "p", "malgrupp": "m",
                "efterfragan": [{"belagg": "b", "kalla": "k", "url": "https://x"}], "konkurrenter": "k",
                "intaktsmodell": "i", "kostnad": "c", "risker": "r", "stoppvillkor": "s", "extra": "ignoreras"}
        out = ops["idea_submit"](card)
        self.assertTrue(out["success"])
        name, args = calls[0]
        self.assertEqual(name, "zeus_ide_skapa")
        self.assertEqual(args["p_bevakning_task"], "t1")
        self.assertEqual(args["p_titel"], "Offertmallar")
        self.assertEqual(args["p_kort"]["anvandning"], "affarside")
        self.assertNotIn("extra", args["p_kort"])
        self.assertEqual(set(args["p_kort"]), set(worker.IDEA_CARD_FIELDS))

    def test_idea_submit_requires_an_explicit_use_class(self):
        tool = next(t for t in agent.TOOLS if t["name"] == "idea_submit")
        props = tool["parameters"]["properties"]
        self.assertIn("anvandning", tool["parameters"]["required"])
        self.assertEqual(props["anvandning"]["enum"], ["affarside", "zeus_formaga"])
        self.assertIn("anvandning", worker.IDEA_CARD_FIELDS)

    def test_the_github_part_is_passed_only_when_given(self):
        calls = []

        class DB(FakeDB):
            def rpc(self, name, args):
                calls.append(args)
                return types.SimpleNamespace(execute=lambda: Res({"ide_id": "i9"}))
        ops = worker.make_idea_ops(DB(), "t1")
        ops["idea_submit"]({"titel": "x", "github": {"repo": "https://github.com/a/b", "licens": "MIT",
                                                      "trend": "Trending idag", "extra": "nej"}})
        ops["idea_submit"]({"titel": "y", "github": None})
        self.assertEqual(calls[0]["p_kort"]["github"],
                         {"repo": "https://github.com/a/b", "licens": "MIT", "trend": "Trending idag"})
        self.assertNotIn("github", calls[1]["p_kort"])

    def test_the_daily_github_schedule_uses_the_same_marker(self):
        sql = (REPO / "supabase" / "migrations" / "075_github_bevakning.sql").read_text(encoding="utf-8")
        self.assertIn("'[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] ", sql)
        self.assertIn("https://github.com/trending", sql)

    def test_a_refusal_is_an_answer(self):
        class DB(FakeDB):
            def rpc(self, name, args):
                raise RuntimeError("zeus_spärr: veckans tak för idéer (5) är nått")
        out = worker.make_idea_ops(DB(), "t1")["idea_submit"]({"titel": "x"})
        self.assertFalse(out["success"])
        self.assertIn("veckans tak", out["message"])

    def test_the_agent_routes_idea_submit_through_the_task_ops(self):
        names = [t["name"] for t in agent.TOOLS]
        self.assertIn("idea_submit", names)
        src = Path(agent.__file__).read_text(encoding="utf-8")
        self.assertIn('name.startswith("board_") or name in ("idea_submit", "idea_review_internal", "idea_incomplete", "systemkarta_spara", "leveranssteg_foresla", "fordelning_spara", "fordelning_besluta", "budget_begar") or name.startswith(("utskick_", "projekt_"))', src)

    def test_only_a_scheduled_scouting_task_gets_the_tool(self):
        src = Path(worker.__file__).read_text(encoding="utf-8")
        self.assertIn("if IDEA_SCOUT_MARKER in goal and task.get(\"schedule_id\")", src)

    def test_the_schedule_and_the_marker_agree(self):
        sql = (REPO / "supabase" / "migrations" / "073_ideer_och_mandat.sql").read_text(encoding="utf-8")
        self.assertIn("'[TEXTLÄGE] [IDÉBEVAKNING] ", sql)
        self.assertIn(worker.IDEA_SCOUT_MARKER.replace("[", "\\[").replace("]", "\\]"), sql)


if __name__ == "__main__":
    unittest.main()
