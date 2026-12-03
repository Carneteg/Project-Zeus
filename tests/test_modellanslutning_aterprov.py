import ast
import contextlib
import importlib.util
import io
import json
import sys
import types
from pathlib import Path
import unittest
from unittest.mock import MagicMock, patch


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("recovery_runner", ROOT / "scripts/modellanslutning_aterprov.py")
runner = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(runner)


def claim(n=1):
    ident = "00000000-0000-4000-8000-%012d" % n
    return {"probe_id": ident, "connection_id": ident, "workspace_id": ident,
            "workspace": "zeus", "klass": "granska", "capability": "tools",
            "idempotency_key": "connection-probe:" + ident, "provider": "anthropic", "model": "synthetic"}


class FakeZeus:
    def __init__(self, claims, outcome=(200, {})):
        self.claims = iter(claims)
        self.outcome = outcome
        self.probed = []
        self.aborted = []

    def claim(self):
        return next(self.claims, None)

    def probe(self, value):
        self.probed.append(value)
        if isinstance(self.outcome, Exception):
            raise self.outcome
        return self.outcome

    def abort_unsent(self, ident):
        self.aborted.append(ident)


class RecoveryRunnerTests(unittest.TestCase):
    def test_empty_queue_is_not_reported_as_recovered(self):
        result = runner.run(FakeZeus([]))
        self.assertTrue(result["empty"])
        self.assertEqual(result["responses"], 0)
        self.assertEqual(result["runner_cost"], "unknown")
        self.assertNotIn("recovered", result)

    def test_three_claim_limit_and_no_counter_reset(self):
        zeus = FakeZeus([claim(n) for n in range(1, 6)])
        result = runner.run(zeus)
        self.assertEqual(result["claimed"], 3)
        self.assertEqual(len(zeus.probed), 3)
        self.assertFalse(zeus.aborted)

    def test_duplicate_claim_never_calls_provider_twice(self):
        zeus = FakeZeus([claim(), claim()])
        result = runner.run(zeus)
        self.assertEqual(len(zeus.probed), 1)
        self.assertEqual(result["uncertain"], 1)

    def test_transport_unknown_retains_claim_without_retry_or_abort(self):
        zeus = FakeZeus([claim(), claim(2)], RuntimeError("secret-provider-details"))
        result = runner.run(zeus)
        self.assertEqual(len(zeus.probed), 1)
        self.assertEqual(result["uncertain"], 1)
        self.assertFalse(zeus.aborted)
        self.assertNotIn("secret", json.dumps(result))

    def test_provider_http_error_does_not_release_claim(self):
        zeus = FakeZeus([claim()], (403, {"fel": "leverantor_fel", "anrop_id": None}))
        result = runner.run(zeus)
        self.assertEqual(result["rejected"], 1)
        self.assertFalse(zeus.aborted)

    def test_confirmed_gateway_auth_rejection_can_abort_unsent(self):
        zeus = FakeZeus([claim()], (401, {"fel": "obehorig", "anrop_id": None}))
        runner.run(zeus)
        self.assertEqual(zeus.aborted, [claim()["probe_id"]])

    def test_receipt_prevents_unsent_inference(self):
        self.assertFalse(runner.definitely_unsent(400, {"fel": "ogiltigt_anrop", "anrop_id": claim()["probe_id"]}))

    def test_malformed_claim_stops_before_edge(self):
        for update in ({"probe_id": "not-uuid"}, {"idempotency_key": "wrong"},
                       {"workspace": "../another"}, {"klass": "research"}, {"capability": "execute"}):
            with self.subTest(update=update):
                zeus = FakeZeus([{**claim(), **update}])
                self.assertEqual(runner.run(zeus)["uncertain"], 1)
                self.assertFalse(zeus.probed)

    def test_main_only_and_no_network_on_wrong_configuration(self):
        env = {"GITHUB_REPOSITORY": runner.REPO, "GITHUB_REF": "refs/heads/main",
               "GITHUB_EVENT_NAME": "workflow_dispatch", "SUPABASE_URL": runner.ORIGIN,
               "SUPABASE_SERVICE_ROLE_KEY": "secret-test-value"}
        self.assertEqual(runner.config(env), "secret-test-value")
        for update in ({"GITHUB_REF": "refs/pull/12/merge"}, {"GITHUB_REPOSITORY": "other/repo"},
                       {"SUPABASE_URL": "https://elsewhere.invalid"}, {"GITHUB_EVENT_NAME": "pull_request"}):
            with self.subTest(update=update), patch.object(runner, "Zeus") as client:
                with self.assertRaises(runner.InvalidConfiguration):
                    runner.config({**env, **update})
                stderr = io.StringIO()
                with contextlib.redirect_stderr(stderr):
                    self.assertEqual(runner.main({**env, **update}), 1)
                client.assert_not_called()
                self.assertNotIn("secret-test-value", stderr.getvalue())

    def test_fixed_edge_payload_contains_no_route_or_customer_data(self):
        zeus = runner.Zeus("test-key")
        with patch.object(zeus, "post", return_value=(200, {})) as post:
            zeus.probe({**claim(), "provider": "malicious-url", "payload": "private data"})
        path, payload = post.call_args.args
        self.assertEqual(path, "/functions/v1/vaxel")
        self.assertEqual(payload["recovery_probe_id"], claim()["probe_id"])
        self.assertEqual(payload["request"]["max_tokens"], 96)
        self.assertNotIn("provider", payload)
        self.assertNotIn("private data", json.dumps(payload))

    def test_standalone_entry_cannot_bypass_runner_reservation(self):
        with patch.object(runner, "Zeus") as zeus, contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(runner.main(), 1)
        zeus.assert_not_called()
        self.assertFalse((ROOT / ".github/workflows/zeus-modellanslutning-aterprov.yml").exists())

    def bound_context(self):
        ident = claim()["probe_id"]
        env = {"GITHUB_REPOSITORY": runner.REPO, "GITHUB_REF": "refs/heads/main",
               "GITHUB_EVENT_NAME": "workflow_dispatch", "GITHUB_RUN_ID": "123",
               "ZEUS_KORNING_ID": ident, "SUPABASE_URL": runner.ORIGIN,
               "SUPABASE_SERVICE_ROLE_KEY": "secret-test-value"}
        task = {"id": ident, "claimed_by": ident, "status": "claimed",
                "source": "modellanslutning_aterprov"}
        client = MagicMock()
        client.rpc.return_value.execute.return_value.data = True
        return client, ident, task, env

    def test_binding_acceptance_precedes_first_claim_and_accounts_existing_run(self):
        client, worker, task, env = self.bound_context()
        order = []
        client.rpc.return_value.execute.side_effect = lambda: (order.append("binding") or types.SimpleNamespace(data=True))
        zeus = FakeZeus([])
        with patch.object(runner, "Zeus", side_effect=lambda key: (order.append("probe") or zeus)):
            summary = runner.run_bound_task(client, worker, task, env)
        self.assertEqual(order, ["binding", "probe"])
        self.assertEqual(summary["runner_cost"], "zeus_moln_korningar")
        client.rpc.assert_called_once_with("zeus_modellanslutning_uppdrag_starta", {
            "p_task": task["id"], "p_worker": worker, "p_korning": env["ZEUS_KORNING_ID"], "p_github_run_id": 123})

    def test_binding_rejection_or_uncertainty_never_claims(self):
        for answer in (False, None, 1, {"accepted": True}, RuntimeError("secret-test-value")):
            client, worker, task, env = self.bound_context()
            if isinstance(answer, Exception):
                client.rpc.return_value.execute.side_effect = answer
            else:
                client.rpc.return_value.execute.return_value.data = answer
            with self.subTest(answer=type(answer)), patch.object(runner, "Zeus") as zeus:
                with self.assertRaises(Exception):
                    runner.run_bound_task(client, worker, task, env)
                zeus.assert_not_called()

    def test_unbound_source_wrong_worker_run_or_branch_stops_before_rpc(self):
        changes = [({"source": "board"}, {}), ({"claimed_by": claim(2)["probe_id"]}, {}),
                   ({"status": "pending"}, {}), ({}, {"ZEUS_KORNING_ID": ""}),
                   ({}, {"GITHUB_RUN_ID": "0"}), ({}, {"GITHUB_REF": "refs/heads/feature"}),
                   ({}, {"GITHUB_EVENT_NAME": "schedule"})]
        for task_change, env_change in changes:
            client, worker, task, env = self.bound_context()
            with self.subTest(change=(task_change, env_change)), patch.object(runner, "Zeus") as zeus:
                with self.assertRaises(runner.InvalidConfiguration):
                    runner.run_bound_task(client, worker, {**task, **task_change}, {**env, **env_change})
                client.rpc.assert_not_called()
                zeus.assert_not_called()

    def test_cloud_advertises_recovery_capability(self):
        # Evaluate the actual function without importing cloud-only packages.
        node = next(n for n in ast.parse((ROOT / "cloud_runtime.py").read_text()).body
                    if isinstance(n, ast.FunctionDef) and n.name == "cloud_capabilities")
        scope = {"ROOT": ROOT, "can_park": lambda root: False,
                 "importlib": types.SimpleNamespace(util=types.SimpleNamespace(find_spec=lambda name: None))}
        exec(compile(ast.Module(body=[node], type_ignores=[]), "cloud_runtime.py", "exec"), scope)
        self.assertIn("modellanslutning_aterprov", scope["cloud_capabilities"]())

    def test_worker_dispatches_typed_task_without_model_and_sanitizes_failure(self):
        node = next(n for n in ast.parse((ROOT / "worker_v1_2.py").read_text()).body
                    if isinstance(n, ast.FunctionDef) and n.name == "run_task")
        for outcome in ({"uncertain": 0, "responses": 1}, {"uncertain": 1}, RuntimeError("private-secret")):
            writes = []
            scope = {"time": types.SimpleNamespace(time=lambda: 0), "json": json,
                     "STALE_PLACEHOLDERS": [], "REMOVED_TOOLS": [], "now_iso": lambda: "now",
                     "PROJEKTLEDARE_KRITISKT_HUVUD": types.SimpleNamespace(match=lambda goal: None),
                     "set_task_status": lambda c, t, fields, owner: writes.append(fields)}
            exec(compile(ast.Module(body=[node], type_ignores=[]), "worker_v1_2.py", "exec"), scope)
            fake = types.ModuleType("scripts.modellanslutning_aterprov")
            fake.run_bound_task = MagicMock(side_effect=outcome if isinstance(outcome, Exception) else None,
                                           return_value=outcome)
            with patch.dict(sys.modules, {"scripts.modellanslutning_aterprov": fake}):
                scope["run_task"](None, "worker", {"id": "task", "goal": "fixed text",
                                                  "source": "modellanslutning_aterprov"}, 180)
            self.assertEqual(len(writes), 1)
            self.assertEqual(writes[0]["status"], "completed" if outcome == {"uncertain": 0, "responses": 1} else "failed")
            self.assertNotIn("private-secret", json.dumps(writes))
            self.assertNotIn("recovered", json.dumps(writes))

    def test_redirects_never_forward_credentials(self):
        self.assertIsNone(runner.NoRedirect().redirect_request(None, None, 302, "", {}, "https://elsewhere.invalid"))

    def test_network_failure_is_sanitized_and_sent_once(self):
        class BrokenOpener:
            calls = 0
            def open(self, request, timeout):
                self.calls += 1
                raise RuntimeError("secret-test-key private-provider-response")
        opener = BrokenOpener()
        zeus = runner.Zeus("secret-test-key", opener)
        with self.assertRaises(runner.UncertainRequest) as raised:
            zeus.claim()
        self.assertEqual(str(raised.exception), "")
        self.assertEqual(opener.calls, 1)

    def test_claim_transport_uses_fixed_origin_and_body(self):
        class Reply(io.BytesIO):
            code = 200
        class RecordingOpener:
            def open(self, request, timeout):
                self.request, self.timeout = request, timeout
                return Reply(b"null")
        opener = RecordingOpener()
        zeus = runner.Zeus("test-only", opener)
        self.assertIsNone(zeus.claim())
        self.assertEqual(opener.request.full_url, runner.ORIGIN + "/rest/v1/rpc/zeus_modellanslutning_claim")
        self.assertEqual(json.loads(opener.request.data), {"p_id": None})
        self.assertEqual(opener.request.get_method(), "POST")

    def test_unreadable_success_response_remains_uncertain(self):
        class Reply(io.BytesIO):
            code = 200
        class BrokenReplyOpener:
            def open(self, request, timeout):
                return Reply(b"not-json-secret")
        with self.assertRaises(runner.UncertainRequest) as raised:
            runner.Zeus("test-only", BrokenReplyOpener()).claim()
        self.assertNotIn("secret", str(raised.exception))


if __name__ == "__main__":
    unittest.main()
