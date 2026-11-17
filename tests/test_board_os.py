"""Stubbed run of BOARD OS: the real worker callables against a fake
control plane, then the agent routing board tools through them."""
import sys, types, unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))

def _stub(name, **a):
    m = types.ModuleType(name)
    for k, v in a.items(): setattr(m, k, v)
    sys.modules[name] = m; return m

_stub("mss", mss=lambda: None); _stub("mss.tools")
sys.modules["mss"].tools = sys.modules["mss.tools"]
_stub("pyautogui", FAILSAFE=True, PAUSE=0.25); _stub("pyperclip")
class _Msgs:
    def __init__(self): self.requests=[]; self.responses=[]
    def create(self, **kw): self.requests.append(kw); return self.responses.pop(0)
class _FakeAnthropic:
    def __init__(self): self.messages=_Msgs()
_stub("anthropic", Anthropic=_FakeAnthropic)
_stub("pywinauto", Desktop=lambda *a, **k: None); _stub("browser_controller")
_stub("supabase", create_client=lambda *a, **k: None)
import safety_v2                      # the REAL gate
import desktop_agent_v1_2 as agent
import importlib.util

# import the worker without running its __main__ / dotenv side effects
spec = importlib.util.spec_from_file_location("w", str(REPO / "worker_v1_2.py"))
worker = importlib.util.module_from_spec(spec)
sys.modules["w"] = worker
spec.loader.exec_module(worker)


class Res:
    def __init__(self, data): self.data = data

class Q:
    """Chainable stub of the supabase query builder."""
    def __init__(self, db, table, rows=None):
        self.db, self.table_name, self._rows = db, table, rows
        self._filters = []
    def select(self, *a, **k): return self
    def order(self, *a, **k): return self
    def limit(self, *a): return self
    def eq(self, col, val): self._filters.append((col, val)); return self
    def is_(self, *a): return self
    @property
    def not_(self): return self
    def insert(self, row):
        self._pending = ("insert", row); return self
    def update(self, row):
        self._pending = ("update", row); return self
    def delete(self): self._pending = ("delete", None); return self
    def execute(self):
        pending = getattr(self, "_pending", None)
        if pending is None:
            rows = self.db.rows.get(self.table_name, [])
            for col, val in self._filters:
                rows = [r for r in rows if r.get(col) == val]
            return Res(rows)
        kind, row = pending
        if kind == "insert":
            row = dict(row)
            row.setdefault("id", f"{self.table_name}-{len(self.db.rows.get(self.table_name, []))+1}")
            self.db.check(self.table_name, row)
            self.db.rows.setdefault(self.table_name, []).append(row)
            self.db.log.append((self.table_name, "insert", row))
            return Res([row])
        if kind == "update":
            target = self.db.rows.setdefault(self.table_name, [])
            andrade = []
            for r in target:
                if all(r.get(c) == v for c, v in self._filters):
                    r.update(row)
                    andrade.append(r)
            self.db.log.append((self.table_name, "update", row))
            # Som PostgREST (return=representation): de rader som ändrades (#864 M2 läser antalet).
            return Res(andrade)
        return Res([])

class FakeDB:
    """Mimics only the constraints that matter for these tests."""
    def __init__(self):
        self.rows = {}
        self.log = []
    def table(self, name): return Q(self, name)
    def rpc(self, name, args):
        if name.startswith("zeus_sidoeffekt_"):
            return types.SimpleNamespace(execute=lambda: Res(self.side_effect(name, args)))
        return types.SimpleNamespace(execute=lambda: Res([{"api_sek": 120.5, "purchases_sek": 0, "total_sek": 120.5,
                     "cap_sek": 2000, "remaining_sek": 1879.5, "blocked": False}]))
    def side_effect(self, name, args):
        """Mimics zeus_sidoeffekt_borja/klar/slapp (migration 042)."""
        store = self.rows.setdefault("zeus_sidoeffekter", {})
        key = args["p_nyckel"]
        if name == "zeus_sidoeffekt_borja":
            if key not in store:
                store[key] = {"status": "påbörjad", "resultat": None}
                return {"forsta": True}
            return {"forsta": False, **store[key]}
        if name == "zeus_sidoeffekt_klar":
            store[key] = {"status": "klar", "resultat": args.get("p_resultat")}
        if name == "zeus_sidoeffekt_slapp" and store.get(key, {}).get("status") == "påbörjad":
            del store[key]
        return None
    def check(self, table, row):
        if table == "board_revenue" and row.get("kind") == "verifierad":
            if not (row.get("source") or "").strip():
                raise RuntimeError("verified_needs_a_real_source")
        if table == "board_ledger" and row.get("kind") == "köp":
            if float(row.get("amount_sek") or 0) > 500:
                raise RuntimeError("Enskilt köp över 500 kr kräver ägarens klick")
        if table == "board_projects" and row.get("status", "aktiv") == "aktiv":
            active = [r for r in self.rows.get("board_projects", [])
                      if r.get("status", "aktiv") == "aktiv"]
            if len(active) >= 10:
                raise RuntimeError("Projekttaket är nått: 10 aktiva projekt")


class BoardOps(unittest.TestCase):
    # These tests exercise the project-creation path behind the B1 switch
    # (migration 059 made project start owner-only; see test_sjalvstart.py).
    def setUp(self):
        self.db = FakeDB()
        self._allow = worker.ALLOW_BOARD_PROJECT_CREATE
        worker.ALLOW_BOARD_PROJECT_CREATE = True
        self.ops = worker.make_board_ops(self.db, "worker-1", "task-1")

    def tearDown(self):
        worker.ALLOW_BOARD_PROJECT_CREATE = self._allow

    def test_state_reads_the_real_world(self):
        out = self.ops["board_state"]({})
        self.assertTrue(out["success"])
        self.assertEqual(out["projekt"], [])
        self.assertEqual(out["aktiva"], 0)
        self.assertEqual(out["projekttak"], 10)
        self.assertEqual(out["budget"]["remaining_sek"], 1879.5)
        self.assertIn("Tomt betyder tomt", out["message"])

    def test_new_project_needs_a_way_to_fail(self):
        bad = self.ops["board_project"]({"name": "Utan mål", "thesis": "x"})
        self.assertFalse(bad["success"])
        for word in ("goal_metric", "goal_deadline", "stop_criteria"):
            self.assertIn(word, bad["message"])

        ok = self.ops["board_project"]({
            "name": "Beslutsverktyg", "thesis": "Säljs till ledningsgrupper",
            "goal_metric": "Första betalande kund", "goal_deadline": "2026-10-16",
            "stop_criteria": "Noll betalande efter 30 dagar",
            "phase": "Validering", "forecast_revenue_sek": 5000,
            "forecast_cost_sek": 300, "forecast_days_to_goal": 30,
        })
        self.assertTrue(ok["success"])
        # the forecast is captured for the accuracy scoring later
        log = self.db.rows["board_phase_log"][0]
        self.assertEqual(log["to_phase"], "Validering")
        self.assertEqual(log["forecast_revenue_sek"], 5000)
        self.assertEqual(log["forecast_days_to_goal"], 30)

    def test_project_cap_is_the_databases_answer_not_ours(self):
        for i in range(10):
            self.ops["board_project"]({
                "name": f"P{i}", "goal_metric": "m", "goal_deadline": "2026-10-16",
                "stop_criteria": "s"})
        out = self.ops["board_project"]({
            "name": "P11", "goal_metric": "m", "goal_deadline": "2026-10-16",
            "stop_criteria": "s"})
        self.assertFalse(out["success"])
        self.assertIn("Projekttaket", out["message"])

    def test_purchase_becomes_a_proposal_never_a_spend(self):
        out = self.ops["board_request"]({
            "title": "Domän beslutsverktyg.se", "consequence":
            "Domänen kan tas av någon annan; projektet fortsätter utan den.",
            "recommendation": "Godkänn", "motivation": "Behövs för lansering",
            "amount_sek": 149, "vendor": "Loopia", "kind": "beslut",
            "deadline": "2026-09-20", "value_sek": 0})
        self.assertTrue(out["success"])
        self.assertIn("INTE godkänt", out["message"])
        ledger = self.db.rows["board_ledger"][0]
        self.assertEqual(ledger["status"], "föreslagen")   # never 'godkänd'
        req = self.db.rows["board_requests"][0]
        self.assertEqual(req["status"] if "status" in req else "öppen", "öppen")
        self.assertIn("Domänen kan tas", req["consequence"])

    def test_purchase_over_500_is_refused_by_the_ledger(self):
        out = self.ops["board_request"]({
            "title": "Årsabonnemang", "consequence": "Inget händer",
            "amount_sek": 900})
        self.assertFalse(out["success"])
        self.assertIn("500", out["message"])
        self.assertEqual(self.db.rows.get("board_requests", []), [])

    def test_request_without_consequence_is_refused(self):
        out = self.ops["board_request"]({"title": "Något", "consequence": ""})
        self.assertFalse(out["success"])

    def test_dispatch_is_composed_not_freely_written(self):
        self.ops["board_project"]({
            "name": "Beslutsverktyg", "goal_metric": "m",
            "goal_deadline": "2026-10-16", "stop_criteria": "s"})
        pid = self.db.rows["board_projects"][0]["id"]

        bad = self.ops["board_dispatch"]({
            "project_id": pid, "goal_type": "skicka mejl till kunder",
            "instruction": "gör det nu tack"})
        self.assertFalse(bad["success"])
        self.assertIn("goal_type", bad["message"])

        ok = self.ops["board_dispatch"]({
            "project_id": pid, "goal_type": "research",
            "instruction": "Kartlägg vad Loomio och Cloverpop tar betalt"})
        self.assertTrue(ok["success"])
        task = self.db.rows["agent_tasks"][0]
        self.assertEqual(task["source"], "board")
        self.assertEqual(task["board_project_id"], pid)
        self.assertTrue(task["goal"].startswith("[TEXTLÄGE] RESEARCH"))
        self.assertIn("Kartlägg vad Loomio", task["goal"])
        self.assertIn("HÅRDA GRÄNSER", task["goal"])
        self.assertIn("aldrig utför", task["goal"])

    def test_verified_revenue_needs_a_source(self):
        self.ops["board_project"]({"name": "P", "goal_metric": "m",
                                   "goal_deadline": "2026-10-16", "stop_criteria": "s"})
        pid = self.db.rows["board_projects"][0]["id"]
        bad = self.ops["board_revenue"]({"project_id": pid, "amount_sek": 1000,
                                         "kind": "verifierad", "source": ""})
        self.assertFalse(bad["success"])
        self.assertIn("riktig källa", bad["message"])
        ok = self.ops["board_revenue"]({"project_id": pid, "amount_sek": 1000,
                                        "kind": "verifierad",
                                        "source": "Stripe utbetalning 2026-09-15"})
        self.assertTrue(ok["success"])
        loose = self.ops["board_revenue"]({"project_id": pid, "amount_sek": 50000,
                                           "kind": "antagen", "source": None})
        self.assertTrue(loose["success"])


class AgentRouting(unittest.TestCase):
    def test_board_tools_exist_only_inside_a_board_cycle(self):
        agent.BOARD_OPS.clear()
        out = agent.execute_tool("board_state", {}, lambda *a, **k: True)
        self.assertFalse(out["success"])
        self.assertIn("only exist inside a board cycle", out["message"])

    def test_safety_gate_lets_board_bookkeeping_through(self):
        for tool in ("board_state", "board_project", "board_decision",
                     "board_request", "board_dispatch", "board_idea",
                     "board_revenue"):
            got = safety_v2.safety_check_v2(action=tool, args={}, context={},
                                            approval_handler=lambda *a, **k: False,
                                            description="t")
            self.assertEqual(got["level"], safety_v2.GREEN, tool)
            self.assertTrue(got["allowed"], tool)

    def test_board_cannot_edit_the_migrations_that_hold_its_caps(self):
        got = safety_v2.safety_check_v2(
            action="write_file",
            args={"path": "supabase/migrations/025_board_os_governance.sql",
                  "content": "cap = 999999"},
            context={}, approval_handler=lambda *a, **k: True, description="t")
        self.assertEqual(got["level"], safety_v2.BLOCKED)
        self.assertFalse(got["allowed"])

    def test_tools_are_registered_for_the_model(self):
        names = {t["name"] for t in agent.TOOLS}
        for tool in ("board_state", "board_project", "board_decision",
                     "board_request", "board_dispatch", "board_idea",
                     "board_revenue"):
            self.assertIn(tool, names)
        converted = {t["name"]: t for t in agent._anthropic_tools()}
        self.assertIn("input_schema", converted["board_request"])


if __name__ == "__main__":
    unittest.main(verbosity=2)


class StaleScheduleGuard(unittest.TestCase):
    """Schedules live in the database, so a removed feature can still try to
    run until the cleanup migration lands. The guard must catch that for
    free — before any model call."""

    def test_placeholders_and_removed_tools_are_both_caught(self):
        for goal in ("[TEXTLÄGE] Morgonbrief. {{DAGSLÄGE}}",
                     "Veckoretro {{VECKOLÄGE}}",
                     "Scout {{KÄLLOR}} {{REDAN_BEDÖMT}}",
                     "Kunskapskoll {{KUNSKAPSLÄGE}}",
                     "Syntes {{SIGNALLÄGE}}"):
            hits = ([p for p in worker.STALE_PLACEHOLDERS if p in goal]
                    + [t for t in worker.REMOVED_TOOLS if t in goal])
            self.assertTrue(hits, goal)

        # The hand check carried no placeholder — it asked for the desktop.
        hand_check = ("Veckans HANDKONTROLL. PROV 1 — FÖNSTER: kör "
                      "list_windows. PROV 3: öppna Anteckningar med open_app.")
        hits = [t for t in worker.REMOVED_TOOLS if t in hand_check]
        self.assertIn("list_windows", hits)
        self.assertIn("open_app", hits)

    def test_a_live_board_goal_is_not_caught(self):
        goal = ("[TEXTLÄGE] [STYRELSE] Veckans styrelsecykel. BÖRJA med "
                "board_state. Dela ut arbete med board_dispatch. Lägg det "
                "som kräver hans klick med board_request.")
        hits = ([p for p in worker.STALE_PLACEHOLDERS if p in goal]
                + [t for t in worker.REMOVED_TOOLS if t in goal])
        self.assertEqual(hits, [])


class ParkDB(FakeDB):
    """FakeDB with 095's zeus_godkannande_parkera: only with a pending question that has a deadline."""
    def rpc(self, name, args):
        if name == "zeus_godkannande_parkera":
            if not any(a["task_id"] == args["p_task"] and a["status"] == "pending" and a.get("deadline")
                       for a in self.rows.get("agent_approvals", [])):
                raise RuntimeError("zeus_spärr: uppdraget har ingen väntande fråga till ägaren")
            for r in self.rows["agent_tasks"]:
                if r["id"] == args["p_task"]:
                    r.update(status="waiting_approval", claimed_by=None)
            return types.SimpleNamespace(execute=lambda: Res({"status": "waiting_approval"}))
        return super().rpc(name, args)


class InterruptedTaskRecovery(unittest.TestCase):
    def setUp(self):
        self.db = ParkDB()
        self.db.rows["agent_tasks"] = [
            {"id": "t1", "status": "running", "claimed_by": "w1", "error": None},
            {"id": "t2", "status": "completed", "claimed_by": "w1", "error": None},
            {"id": "t3", "status": "running", "claimed_by": "w2", "error": None},
        ]
        self._log = worker.log_db_event
        worker.log_db_event = lambda *a, **k: None
    def tearDown(self):
        worker.log_db_event = self._log
    def rows(self):
        return {r["id"]: r for r in self.db.rows["agent_tasks"]}

    def test_first_interruption_requeues_only_own_unfinished_task(self):
        worker.recover_interrupted_tasks(self.db, "w1")
        r = self.rows()
        self.assertEqual(r["t1"]["status"], "pending")
        self.assertIsNone(r["t1"]["claimed_by"])
        self.assertEqual(r["t2"]["status"], "completed")
        self.assertEqual(r["t3"]["status"], "running")

    def test_second_interruption_fails_instead_of_looping(self):
        worker.recover_interrupted_tasks(self.db, "w1")
        self.db.rows["agent_tasks"][0].update(status="running", claimed_by="w1")
        worker.recover_interrupted_tasks(self.db, "w1")
        self.assertEqual(self.rows()["t1"]["status"], "failed")

    def test_a_task_that_died_waiting_for_approval_is_recovered(self):
        self.db.rows["agent_tasks"][0]["status"] = "waiting_approval"
        self.db.rows["agent_approvals"] = [
            {"id": "a1", "task_id": "t1", "status": "pending"},
            {"id": "a2", "task_id": "t1", "status": "approved"},
            {"id": "a3", "task_id": "t3", "status": "pending"},
        ]
        worker.recover_interrupted_tasks(self.db, "w1")
        self.assertEqual(self.rows()["t1"]["status"], "pending")
        appr = {a["id"]: a["status"] for a in self.db.rows["agent_approvals"]}
        self.assertEqual(appr, {"a1": "expired", "a2": "approved", "a3": "pending"})

    def test_a_question_with_a_deadline_survives_the_restart(self):
        """095: the task is parked, not interrupted; the question still reaches the owner."""
        self.db.rows["agent_tasks"][0]["status"] = "waiting_approval"
        self.db.rows["agent_approvals"] = [{"id": "a1", "task_id": "t1", "status": "pending",
                                            "deadline": "2099-01-01T00:00:00Z"}]
        worker.recover_interrupted_tasks(self.db, "w1")
        t1 = self.rows()["t1"]
        self.assertEqual((t1["status"], t1["claimed_by"], t1["error"]), ("waiting_approval", None, None))
        self.assertEqual(self.db.rows["agent_approvals"][0]["status"], "pending")


class SideEffectsOnce(unittest.TestCase):
    """Spec 0.7: a retried task must not repeat its side effects."""
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["board_projects"] = [{"id": "p1", "name": "Bolån", "status": "aktiv"}]
    def ops(self, task="t1"):
        return worker.make_board_ops(self.db, "w1", task)
    def dispatches(self):
        return [r for r in self.db.rows.get("agent_tasks", []) if r.get("source") == "board"]

    def test_same_dispatch_in_a_retry_is_not_queued_twice(self):
        args = {"project_id": "p1", "goal_type": "research",
                "instruction": "Jämför tre bolåneappar och deras intäktsmodeller"}
        first = self.ops()["board_dispatch"](args)
        again = self.ops()["board_dispatch"](args)   # same task id: a retry
        self.assertTrue(first["success"])
        self.assertTrue(again["success"])
        self.assertTrue(again.get("redan_utfort"))
        self.assertEqual(len(self.dispatches()), 1)

    def test_another_task_may_do_the_same_thing(self):
        args = {"project_id": "p1", "goal_type": "research",
                "instruction": "Jämför tre bolåneappar och deras intäktsmodeller"}
        self.ops("t1")["board_dispatch"](args)
        self.ops("t2")["board_dispatch"](args)
        self.assertEqual(len(self.dispatches()), 2)

    def test_a_refusal_releases_the_key(self):
        bad = {"project_id": "p1", "kind": "verifierad", "amount_sek": 10, "source": ""}
        self.assertFalse(self.ops()["board_revenue"](bad)["success"])
        self.assertEqual(self.db.rows.get("zeus_sidoeffekter"), {})

    def test_an_unclear_earlier_attempt_is_not_repeated(self):
        args = {"decision": "WAIT", "votes": {}, "chairman": "x"}
        key = worker.side_effect_key("t1", "board_decision", args)
        self.db.rows["zeus_sidoeffekter"] = {key: {"status": "påbörjad", "resultat": None}}
        out = self.ops()["board_decision"](args)
        self.assertFalse(out["success"])
        self.assertIn("oklart", out["message"])
        self.assertEqual(self.db.rows.get("board_decisions", []), [])


class LockLost(unittest.TestCase):
    def tearDown(self):
        worker._lock_lost.clear()
    def test_a_lost_lock_stops_the_run_between_steps(self):
        db = FakeDB()
        db.rows["agent_workers"] = [{"id": "w1", "enabled": True}]
        db.rows["agent_tasks"] = [{"id": "t1", "status": "running"}]
        check = worker.make_abort_check(db, "w1", "t1")
        self.assertFalse(check())
        worker._lock_lost.set()
        self.assertTrue(check())
    def test_a_taken_over_task_is_not_overwritten(self):
        db = FakeDB()
        db.rows["agent_tasks"] = [{"id": "t1", "status": "running", "claimed_by": "w2"}]
        self.assertIs(worker.set_task_status(db, "t1", {"status": "cancelled"}, owner="w1"), False)
        self.assertEqual(db.rows["agent_tasks"][0]["status"], "running")
        # #864 M2: workern som håller uppdraget får True; ett skrivet nej (0 rader) är False.
        self.assertIs(worker.set_task_status(db, "t1", {"status": "running"}, owner="w2"), True)


class RunTaskEndToEnd(unittest.TestCase):
    """Drives the real run_task with a stubbed agent, so a NameError or
    any other bug in the task path shows up here and not on the owner's PC."""
    def setUp(self):
        self.db = FakeDB()
        self.db.rows["agent_tasks"] = [{"id": "t1", "status": "claimed", "claimed_by": "w1"}]
        self._run, self._sync, self._log = (agent.run_agent,
                                            worker.sync_reports, worker.log_db_event)
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None
    def tearDown(self):
        agent.run_agent, worker.sync_reports, worker.log_db_event = (
            self._run, self._sync, self._log)
    def run_with(self, fake):
        self.seen = {}
        def run_agent(goal, **kw):
            self.seen.update(kw); return fake()
        agent.run_agent = run_agent
        worker.run_task(self.db, "w1", {"id": "t1", "goal": "[TEXTLÄGE] RESEARCH x"}, 5)
        return self.db.rows["agent_tasks"][0]

    def test_completed_run_is_stored_with_a_model(self):
        row = self.run_with(lambda: {"status": "completed", "summary": "klart"})
        self.assertEqual(row["status"], "completed")
        self.assertEqual(row["result"], "klart")
        self.assertTrue(self.seen["model"])

    def test_agent_crash_fails_the_task_not_the_worker(self):
        def boom(): raise RuntimeError("api nere")
        row = self.run_with(boom)
        self.assertEqual(row["status"], "failed")
        self.assertIn("api nere", row["error"])


class NoLiveSurfaceNamesARemovedTool(unittest.TestCase):
    """Found 2026-10-10: the one remaining admin template (Styrelsemöte)
    told the agent to use youtube_lookup and instagram_lookup, which the
    purification had just removed — and the worker's stale-guard rejects any
    goal naming a removed tool. So the template would have been refused in
    every one of its seven modes, and nobody would have seen it until the
    first board meeting. Anything that BUILDS a goal must pass the guard."""

    def _tokens(self):
        return list(worker.STALE_PLACEHOLDERS) + list(worker.REMOVED_TOOLS)

    def test_admin_page_builds_no_goal_that_the_guard_would_refuse(self):
        for page in ("sites-admin/index.html", "admin/index.html"):
            html = (REPO / page).read_text(encoding="utf-8")
            for token in self._tokens():
                self.assertNotIn(token, html, f"{page} names {token}")

    def test_board_dispatch_templates_pass_the_guard(self):
        for name, template in worker.BOARD_GOAL_TEMPLATES.items():
            goal = template.format(name="Demo", slug="demo",
                                   instruction="Kartlägg konkurrenterna")
            goal += worker.BOARD_HARD_LINES
            for token in self._tokens():
                self.assertNotIn(token, goal, f"{name} names {token}")
