"""470. Isolerad arbetare med inspelade modellblock och utan nycklar eller nät."""
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base
from test_ideer import BOARD, skill

w = base.worker
HEAD = "a" * 40


class PanelWorker(unittest.TestCase):
    def setUp(self):
        self.db = base.FakeDB()
        self.rad = dict(id="r", ide_id="i", fraga="En fråga", mapp="docs/rad/uppdrag",
                        panel_470=True, panel_utfall_470="VÄNTA")
        self.db.rows["zeus_rad"] = [self.rad]
        self.db.rows["zeus_workspaces"] = [dict(id="ws", slug="projekt")]
        self.db.rows["zeus_rad_skills"] = [
            skill("design", "Design", "expert", "Granska läsbarheten."),
            skill("domaren", "Domaren", "domare", "Välj bland fyra beslut."),
            BOARD | {"aktiv": True}]
        self.expert, self.judge, self.board = self.db.rows["agent_tasks"] = [
            dict(id=roll, goal="[RÅD] [KLASS:granska]", workspace_id="ws", rad_id="r",
                 rad_skill=name, rad_roll=roll, status="claimed", claimed_by="w")
            for roll, name in (("expert", "design"), ("domare", "domaren"), ("board", "the-board"))]
        self.bind = Mock(return_value=base.Res(True))
        rpc = self.db.rpc

        def bound_rpc(name, args):
            if name == "zeus_panel_head_470":
                return Mock(execute=lambda: self.bind(args))
            return rpc(name, args)
        self.db.rpc = bound_rpc
        for manager in (patch.object(w, "_git_ut", return_value=HEAD),
                        patch.object(w, "RUNNING_HEAD", HEAD), patch.object(w, "sync_reports"),
                        patch.object(w, "make_abort_check", return_value=lambda: False),
                        patch.object(w, "log_db_event"), patch.object(w, "registrera_utfall"),
                        patch.object(w, "larande_aterkoppling"), patch.object(w.beslut, "registrera"),
                        patch("builtins.print")):
            manager.start()
            self.addCleanup(manager.stop)
        self.client = w.VaxelClient("https://example.invalid", "synthetic", "projekt",
                                    "expert", "skriva", "local", 3000)
        self.client.create = Mock()
        self.model = patch.object(w, "make_vaxel_client", return_value=self.client)
        self.route = self.model.start()
        self.addCleanup(self.model.stop)

    def test_native_search_and_raw_findings(self):
        raw = '[{"roll":"design","objekt":"mall","påstående":"ö"  }]'
        self.client.create.return_value = w._ns(dict(stop_reason="end_turn", usage={}, content=[
            dict(type="text", text="Söker"), dict(type="server_tool_use"),
            dict(type="web_search_tool_result", content=[]), dict(type="text", text=raw)]))
        with patch.object(w.agent, "run_agent", side_effect=AssertionError):
            w.run_task(self.db, "w", self.expert, 5)
        self.assertEqual(self.expert["result"], raw)
        self.assertEqual(self.expert["status"], "completed")
        self.bind.assert_called_once_with({"p_task": "expert", "p_head": HEAD})
        self.assertEqual(self.route.call_args.args[1]["goal"], "[KLASS:skriva]")
        self.client.create.assert_called_once()
        request = self.client.create.call_args.kwargs
        self.assertEqual(request["tools"], [dict(type="web_search_20250305", name="web_search", max_uses=4)])
        self.assertIn("roll=design", request["messages"][0]["content"])

    def test_wrong_head_or_no_switchboard_stops_all_roles(self):
        self.bind.return_value = base.Res(False)
        with self.assertRaisesRegex(ValueError, "revision"):
            w.prepare_rad_task(self.db, self.expert)
        self.bind.return_value = base.Res(True)
        self.route.return_value = None
        for task in self.db.rows["agent_tasks"]:
            with patch.object(w.agent, "run_agent") as run:
                w.run_task(self.db, "w", task, 5)
                run.assert_not_called()
            self.assertEqual(task["status"], "failed")
            self.assertIn("Växel", task["error"])

    def test_no_result_on_interruption_or_search_error(self):
        for stop, blocks in (("max_tokens", [dict(type="text", text="[]")]),
                             ("end_turn", [dict(type="text", text="{}")]),
                             ("end_turn", [dict(type="web_search_tool_result",
                                                content=dict(type="web_search_tool_result_error")),
                                           dict(type="text", text="[]")])):
            self.client.create.return_value = w._ns(dict(stop_reason=stop, usage={}, content=blocks))
            with self.assertRaises(ValueError):
                w.run_panel_expert("x", model_client=self.client, abort_check=lambda: False)
        self.client.create.reset_mock()
        out = w.run_panel_expert("x", model_client=self.client, abort_check=lambda: True)
        self.assertEqual(out["status"], "aborted")
        self.client.create.assert_not_called()

    def test_judge_only_summarizes_and_board_cannot_start_a_new_round(self):
        self.expert.update(status="completed", result=json.dumps([{"text": "a" * 6200, "last": "sista fyndet"}]))
        judge, _ = w.prepare_rad_task(self.db, self.judge)
        self.assertIn("sista fyndet", judge)
        self.assertNotIn("Välj bland fyra beslut", judge)
        self.assertNotIn("write_file", judge)
        self.judge.update(status="completed", result="Samlad bedömning")
        self.client.task_id = "board"
        run = Mock(return_value={"status": "completed", "summary": "VÄNTA"})
        with patch.object(w, "ide_auto_rond") as new_round:
            w.run_task(self.db, "w", self.board, 5, runner=run)
            new_round.assert_not_called()
        self.assertEqual(self.board["status"], "completed")
        goal = run.call_args.args[0]
        self.assertIn("Samlad bedömning", goal)
        self.assertIn("börjar med VÄNTA", goal)
        self.assertNotIn("write_file", goal)
        self.assertEqual(run.call_args.kwargs["allowed_tool_names"], ("finish_task",))
        self.rad["panel_utfall_470"] = None
        with self.assertRaisesRegex(ValueError, "databasutfall"):
            w.prepare_rad_task(self.db, self.board)

    def test_only_panel_roles_that_write_a_file_must_have_one(self):
        self.expert.update(status="completed", result="[]")
        self.judge.update(status="completed", result="Samlad bedömning")
        receipts = {"board_memo_evidence", "report_readback"}
        for slug, expected in (("annat-projekt", (set(), set(), set())),
                               ("zeus", (set(), {"report_readback"}, {"board_memo_evidence"}))):
            self.db.rows["zeus_workspaces"][0]["slug"] = slug
            for task, wanted in zip((self.expert, self.judge, self.board), expected):
                with self.subTest(slug=slug, role=task["rad_roll"]):
                    options = {}
                    w.prepare_rad_task(self.db, task, agent_options=options)
                    self.assertEqual(receipts & set(options), wanted)

    def test_zeus_board_keeps_the_memo_receipt(self):
        self.db.rows["zeus_workspaces"][0]["slug"] = "zeus"
        options = {}
        goal, _ = w.prepare_rad_task(self.db, self.board, agent_options=options)
        self.assertIn("the-board.md", goal)
        self.assertIn("board_memo_evidence", options)
        self.assertEqual(options["allowed_tool_names"], ("write_file", "finish_task"))
