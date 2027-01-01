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
from unittest import mock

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

    def test_a_real_idea_expert_binds_the_report_and_names_each_signal(self):
        task = {"id": "e1", "rad_id": "r1", "rad_roll": "expert", "rad_skill": "butik"}
        options = {}
        goal, _ = worker.prepare_rad_task(self.db, task, self.root, agent_options=options)
        self.assertEqual(options.pop("council_signal_report"), f"{MAPP}/butik.md")
        self.assertEqual(set(options), {"report_readback"})
        rules = goal.split("LEVERANS:", 1)[-1]
        self.assertIn("både rapporten och finish_task.summary", rules)
        for name in ("Tekniksignal:", "Kundproblem:", "Betalningsvilja:"):
            self.assertIn(name, rules)
        self.assertNotIn("rekommendera inte KÖR", rules)
        self.db.rows["zeus_rad"][0]["ide_id"] = None
        options = {}
        goal, _ = worker.prepare_rad_task(self.db, task, self.root, agent_options=options)
        self.assertEqual(set(options), {"report_readback"})
        self.assertNotIn("Betalningsvilja:", goal)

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
                return Res([] if self.filter == ("status", "klar") else rows)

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

    def test_only_completed_internal_receipts_for_this_task_count(self):
        db = FakeDB()
        good = dict(nyckel="r1", task_id="t1", typ="spaning_intern", status="klar",
                    resultat={"kandidat": {"titel": "Prov"}})
        db.rows["zeus_sidoeffekter"] = [
            good, dict(good, nyckel="r2", status="påbörjad"),
            dict(good, nyckel="r3", task_id="t2"),
            dict(good, nyckel="r4", typ="annat"), dict(good, nyckel="r5", resultat=None),
            dict(good, nyckel="r6", resultat="fel"), dict(good, nyckel="r7", resultat=[1])]
        self.assertEqual(worker._internal_findings(db, "t1"), {"r1": {"titel": "Prov"}})

    def test_internal_scout_requires_license_before_saving(self):
        db = FakeDB()
        daily = worker.make_idea_ops(db, "t1", github_required=True)["idea_submit"]
        card = dict(titel="Prov", problem="Kö", risker="Licens", anvandning="zeus_formaga",
                    github=dict(repo="https://github.com/example/example", trend="nytt", licens="  "))
        self.assertFalse(daily(card)["success"])
        self.assertFalse(db.rows.get("zeus_sidoeffekter"))

    def test_internal_scout_reads_back_separate_candidate(self):
        worker.idempotent = self.saved
        db = FakeDB()
        submit = worker.make_idea_ops(db, "t1")["idea_submit"]
        card = dict(titel="Prov", problem="Lång väntan", risker="Licens", anvandning="zeus_formaga")
        daily = worker.make_idea_ops(db, "t2", github_required=True)["idea_submit"]
        self.assertFalse(daily(dict(card, github=None))["success"])
        with mock.patch.object(worker, "_internal_findings", return_value={}):
            self.assertFalse(submit(card)["success"])
        key, = db.rows["zeus_sidoeffekter"]
        saved = db.rows["zeus_sidoeffekter"][key]["resultat"]["kandidat"]
        with mock.patch.object(worker, "_internal_findings", return_value={key: saved}):
            self.assertTrue(submit(card)["redan_utfort"])
            self.assertFalse(submit(dict(card, problem="Ändrat"))["success"])
            self.assertFalse(submit(dict(card, github={}))["success"])
        self.assertEqual(len(db.rows["zeus_sidoeffekter"]), 1)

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

    def test_only_a_complete_search_page_marks_the_exact_url_as_read(self):
        url = "https://api.github.com/search/repositories?q=created:%3E2026-12-01&per_page=30"
        scan = dict(url=url, antal=1, urval=[dict(repo="sample/demo")])
        for item, ready in ((scan, True), (dict(scan, hinder="timeout"), False),
                            (dict(scan, urval=[]), False), (None, False)):
            with self.subTest(item=item), mock.patch.object(agent, "FETCHED_URLS", {}):
                state = {"external_verification_evidence": {"github_search": item}}
                agent._remember_scout_search(state)
                self.assertEqual(agent._normalize_url(url) in agent.FETCHED_URLS, ready)
                self.assertNotIn(agent._normalize_url(url + "&page=2"), agent.FETCHED_URLS)
                if ready:
                    with mock.patch.object(agent.nathamtning, "urlopen") as network:
                        result = agent.execute_tool("fetch_url", {"url": url}, None)
                    network.assert_not_called()
                    self.assertFalse(result["success"])
                    self.assertIn("github_search.urval", result["message"])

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
        self.assertIn('name.startswith("board_") or name in ("idea_submit", "idea_incomplete", "systemkarta_spara", "leveranssteg_foresla", "fordelning_spara", "fordelning_besluta", "budget_begar") or name.startswith(("utskick_", "projekt_"))', src)

    def test_only_a_scheduled_scouting_task_gets_the_tool(self):
        marker = worker.IDEA_SCOUT_MARKER
        project = "33333333-4444-4555-8666-777777777777"
        evidence = f"[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE {project}] [KRITISK] Underlag: {marker}"
        cases = ((f"[TEXTLÄGE] {marker} Hitta idéer.", "schema", True),
                 (f"[TEXTLÄGE] {marker} Hitta idéer.", None, False),
                 ("[TEXTLÄGE] Följ upp.", "schema", False),
                 (evidence, "schema", False))
        with mock.patch.object(worker, "make_vaxel_client", return_value=None), mock.patch.object(worker, "sync_reports"):
            for goal, schedule_id, expected in cases:
                with self.subTest(goal=goal, schedule_id=schedule_id):
                    db = FakeDB()
                    task = {"id": "t1", "goal": goal, "schedule_id": schedule_id, "claimed_by": "w1"}
                    db.rows["agent_tasks"] = [task]
                    runner = mock.Mock(return_value={"status": "completed", "summary": "OK"})
                    worker.run_task(db, "w1", task, 180, runner=runner)
                    runner.assert_called_once()
                    kwargs = runner.call_args.kwargs
                    self.assertEqual("idea_submit" in (kwargs["board_ops"] or {}), expected)
                    self.assertEqual("verification_evidence" in kwargs, expected)

    def test_the_schedule_and_the_marker_agree(self):
        sql = (REPO / "supabase" / "migrations" / "073_ideer_och_mandat.sql").read_text(encoding="utf-8")
        self.assertIn("'[TEXTLÄGE] [IDÉBEVAKNING] ", sql)
        self.assertIn(worker.IDEA_SCOUT_MARKER.replace("[", "\\[").replace("]", "\\]"), sql)


if __name__ == "__main__":
    unittest.main()
