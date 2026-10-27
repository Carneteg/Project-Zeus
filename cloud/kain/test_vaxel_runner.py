from __future__ import annotations

import hashlib
import json
import os
import subprocess
import tempfile
import unittest
import urllib.request
from pathlib import Path

from cloud.kain.vaxel_runner import (
    BoundedFiles,
    _NoRedirect,
    RunnerBlocked,
    VaxelClient,
    parse_runner_plan,
    run_candidate,
)
from cloud.kain.delivery_verifier import parse_job_binding


PROJECT_REF = "zxxxmxrhvhxpvgqebqhb"
VAXEL_URL = f"https://{PROJECT_REF}.supabase.co/functions/v1/vaxel"
KEY = "sb_secret_" + "x" * 32


def canonical(value: object) -> bytes:
    return json.dumps(
        value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False
    ).encode("utf-8")


class ScriptedTransport:
    def __init__(self, turns):
        self.turns = list(turns)
        self.calls = []

    def __call__(self, url, headers, body, timeout):
        request = json.loads(body)
        self.calls.append((url, dict(headers), request, timeout))
        turn = self.turns.pop(0)
        if callable(turn):
            turn = turn(request)
        status, value = turn
        return status, canonical(value)


class VaxelRunnerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name).resolve()
        subprocess.run(("git", "init", "-q", str(self.root)), check=True)
        subprocess.run(("git", "-C", str(self.root), "config", "user.email", "test@example.invalid"), check=True)
        subprocess.run(("git", "-C", str(self.root), "config", "user.name", "Runner Test"), check=True)
        (self.root / "source.py").write_text("VALUE = 1\n", encoding="utf-8")
        (self.root / "target.py").write_text("VALUE = 1\n", encoding="utf-8")
        subprocess.run(("git", "-C", str(self.root), "add", "."), check=True)
        subprocess.run(("git", "-C", str(self.root), "commit", "-q", "-m", "base"), check=True)
        self.base = subprocess.check_output(("git", "-C", str(self.root), "rev-parse", "HEAD"), text=True).strip()
        self.tree = subprocess.check_output(("git", "-C", str(self.root), "rev-parse", "HEAD^{tree}"), text=True).strip()
        self.acceptance = {
            "schema_version": 1,
            "kind": "git_patch_v1",
            "verifier_profile": "python-small-v1",
            "allowed_paths": ["target.py"],
            "required_paths": ["target.py"],
            "allowed_operations": ["modify"],
            "allowed_modes": {"target.py": [0o644]},
            "max_files": 1,
            "max_total_bytes": 10_000,
            "max_file_bytes": 5_000,
            "test_ids": ["python-unit-v1"],
        }
        self.plan = {
            "schema_version": 1,
            "kind": "bounded_git_edit_v1",
            "goal": "Update the target value from one to two and explain the candidate.",
            "read_paths": ["source.py", "target.py"],
            "acceptance": self.acceptance,
            "max_rounds": 4,
            "max_tokens_per_round": 512,
            "budget_cap_sek": 1.0,
            "expected_provider": "moonshot",
            "expected_model": "kimi-k3",
        }
        self.binding = {
            "job_id": "00000000-0000-4000-8000-000000000001",
            "workspace_id": "00000000-0000-4000-8000-000000000002",
            "fence": 3,
            "attempt": 1,
            "agent_profile": "kain-main",
            "payload_sha256": hashlib.sha256(canonical(self.plan)).hexdigest(),
            "base_commit": self.base,
            "base_tree": self.tree,
        }

    def tearDown(self):
        self.temp.cleanup()

    def response(self, request, content, *, cost=0.01, provider="moonshot", model="kimi-k3"):
        return {
            "contract_version": 2,
            "anrop_id": "10000000-0000-4000-8000-000000000001",
            "trace_id": request["trace_id"],
            "workspace": "zeus",
            "klass": request["klass"],
            "provider": provider,
            "model": model,
            "steg": 1,
            "content": content,
            "stop_reason": "tool_use" if any(x.get("type") == "tool_use" for x in content) else "end_turn",
            "usage": {"input_tokens": 10, "output_tokens": 5},
            "kostnad_sek": cost,
            "topp": False,
            "hoppade": [],
        }

    def client(self, turns):
        transport = ScriptedTransport(turns)
        client = VaxelClient(
            url=VAXEL_URL, api_key=KEY, project_ref=PROJECT_REF,
            transport=transport,
        )
        return client, transport

    def test_bounded_tool_loop_returns_only_an_unverified_candidate(self):
        def write_turn(request):
            return 200, self.response(request, [{
                "type": "tool_use", "id": "call00001", "name": "write_file",
                "input": {"path": "target.py", "content": "VALUE = 2\n"},
            }])

        def final_turn(request):
            prior = request["request"]["messages"]
            self.assertEqual(prior[-1]["content"][0]["type"], "tool_result")
            return 200, self.response(request, [{"type": "text", "text": "Changed the bounded target."}], cost=0.02)

        client, transport = self.client([write_turn, final_turn])
        result = run_candidate(
            worktree=self.root, binding_value=self.binding,
            plan_value=self.plan, client=client,
        )
        self.assertEqual((self.root / "target.py").read_text(), "VALUE = 2\n")
        self.assertEqual(result["outcome"], "candidate_unverified")
        self.assertTrue(result["requires_trusted_delivery_verification"])
        self.assertEqual(result["rounds"], 2)
        self.assertEqual(result["cost_sek"], 0.03)
        self.assertEqual(result["tokens_in"], 20)
        self.assertEqual(result["tokens_out"], 10)
        self.assertEqual(len(result["vaxel_receipts"]), 2)
        self.assertEqual(len(transport.calls), 2)

    def test_request_has_only_scoped_key_and_no_shell_tool(self):
        def final(request):
            tools = request["request"]["tools"]
            self.assertEqual({tool["name"] for tool in tools}, {"read_file", "write_file", "delete_file"})
            self.assertNotIn("model", request)
            return 200, self.response(request, [{"type": "text", "text": "Candidate unchanged."}])

        client, transport = self.client([final])
        run_candidate(worktree=self.root, binding_value=self.binding, plan_value=self.plan, client=client)
        _, headers, request, _ = transport.calls[0]
        self.assertEqual(headers["apikey"], KEY)
        self.assertNotIn("Authorization", headers)
        self.assertNotIn(KEY, json.dumps(request))

    def test_read_is_exact_allowlist_and_secret_content_is_blocked(self):
        parsed = parse_runner_plan(self.plan, parse_job_binding(self.binding))
        files = BoundedFiles(self.root, parsed)
        with self.assertRaisesRegex(RunnerBlocked, "allowlist"):
            files.read_file({"path": "other.py"})
        (self.root / "source.py").write_text("API = 'sb_secret_abcdefghijklmnop'\n")
        with self.assertRaisesRegex(RunnerBlocked, "credential"):
            files.read_file({"path": "source.py"})
        (self.root / "source.py").write_text(
            "eyJhbGciOiABCDEFGHIJKL.eyJ4cm9sZSI6InNlcnZpY2Vfcm9sZSabc.signature\n",
            encoding="utf-8",
        )
        with self.assertRaisesRegex(RunnerBlocked, "credential"):
            files.read_file({"path": "source.py"})

    def test_traversal_git_credentials_and_symlinks_are_blocked(self):
        for bad in ("../target.py", ".git/config", ".env", "keys/private.pem"):
            changed = dict(self.plan, read_paths=[bad])
            changed_binding = dict(self.binding, payload_sha256=hashlib.sha256(canonical(changed)).hexdigest())
            with self.subTest(path=bad), self.assertRaises(RunnerBlocked):
                parse_runner_plan(changed, parse_job_binding(changed_binding))
        parsed = parse_runner_plan(self.plan, parse_job_binding(self.binding))
        files = BoundedFiles(self.root, parsed)
        (self.root / "target.py").unlink()
        os.symlink("source.py", self.root / "target.py")
        with self.assertRaisesRegex(RunnerBlocked, "symlink"):
            files.write_file({"path": "target.py", "content": "VALUE = 2\n"})

    def test_parallel_conflicting_writes_are_rejected_before_mutation(self):
        def turn(request):
            return 200, self.response(request, [
                {"type": "tool_use", "id": "call00001", "name": "write_file", "input": {"path": "target.py", "content": "VALUE = 2\n"}},
                {"type": "tool_use", "id": "call00002", "name": "write_file", "input": {"path": "target.py", "content": "VALUE = 3\n"}},
            ])

        client, _ = self.client([turn])
        with self.assertRaisesRegex(RunnerBlocked, "conflicting"):
            run_candidate(worktree=self.root, binding_value=self.binding, plan_value=self.plan, client=client)
        self.assertEqual((self.root / "target.py").read_text(), "VALUE = 1\n")

    def test_parallel_file_limit_is_rejected_before_first_mutation(self):
        plan = json.loads(json.dumps(self.plan))
        plan["acceptance"]["allowed_paths"] = ["target.py", "source.py"]
        plan["acceptance"]["required_paths"] = ["target.py"]
        plan["acceptance"]["allowed_modes"] = {"target.py": [0o644], "source.py": [0o644]}
        plan["acceptance"]["max_files"] = 1
        binding = dict(self.binding, payload_sha256=hashlib.sha256(canonical(plan)).hexdigest())

        def turn(request):
            return 200, self.response(request, [
                {"type": "tool_use", "id": "call00001", "name": "write_file", "input": {"path": "target.py", "content": "VALUE = 2\n"}},
                {"type": "tool_use", "id": "call00002", "name": "write_file", "input": {"path": "source.py", "content": "VALUE = 2\n"}},
            ])

        client, _ = self.client([turn])
        with self.assertRaisesRegex(RunnerBlocked, "at most one"):
            run_candidate(worktree=self.root, binding_value=binding, plan_value=plan, client=client)
        self.assertEqual((self.root / "target.py").read_text(), "VALUE = 1\n")
        self.assertEqual((self.root / "source.py").read_text(), "VALUE = 1\n")

    def test_later_batch_failure_never_leaves_its_earlier_write(self):
        plan = json.loads(json.dumps(self.plan))
        plan["acceptance"]["allowed_paths"] = ["target.py", "source.py"]
        plan["acceptance"]["required_paths"] = ["target.py"]
        plan["acceptance"]["allowed_operations"] = ["modify", "delete"]
        plan["acceptance"]["allowed_modes"] = {"target.py": [0o644], "source.py": [0o644]}
        plan["acceptance"]["max_files"] = 2
        binding = dict(self.binding, payload_sha256=hashlib.sha256(canonical(plan)).hexdigest())

        def first(request):
            return 200, self.response(request, [{
                "type": "tool_use", "id": "call00001", "name": "delete_file",
                "input": {"path": "source.py"},
            }])

        def second(request):
            return 200, self.response(request, [
                {"type": "tool_use", "id": "call00002", "name": "write_file", "input": {"path": "target.py", "content": "VALUE = 2\n"}},
                {"type": "tool_use", "id": "call00003", "name": "delete_file", "input": {"path": "source.py"}},
            ])

        client, _ = self.client([first, second])
        with self.assertRaisesRegex(RunnerBlocked, "at most one"):
            run_candidate(worktree=self.root, binding_value=binding, plan_value=plan, client=client)
        self.assertFalse((self.root / "source.py").exists())
        self.assertEqual((self.root / "target.py").read_text(), "VALUE = 1\n")

    def test_unknown_tool_and_raw_command_shape_are_rejected(self):
        for name, arguments in (
            ("shell", {"command": "id"}),
            ("write_file", {"path": "target.py", "content": "VALUE = 2\n", "command": "id"}),
        ):
            def turn(request, name=name, arguments=arguments):
                return 200, self.response(request, [{
                    "type": "tool_use", "id": "call00001", "name": name, "input": arguments,
                }])
            client, _ = self.client([turn])
            with self.subTest(name=name), self.assertRaises(RunnerBlocked):
                run_candidate(worktree=self.root, binding_value=self.binding, plan_value=self.plan, client=client)

    def test_provider_model_drift_blocks_before_tool_execution(self):
        for provider, model in (("anthropic", "claude"), ("moonshot", "kimi-k3.1-pro")):
            def turn(request, provider=provider, model=model):
                return 200, self.response(request, [{
                    "type": "tool_use", "id": "call00001", "name": "write_file",
                    "input": {"path": "target.py", "content": "VALUE = 2\n"},
                }], provider=provider, model=model)
            client, _ = self.client([turn])
            with self.subTest(provider=provider, model=model), self.assertRaisesRegex(RunnerBlocked, "provider/model"):
                run_candidate(worktree=self.root, binding_value=self.binding, plan_value=self.plan, client=client)
            self.assertEqual((self.root / "target.py").read_text(), "VALUE = 1\n")

    def test_reported_cost_over_cap_blocks_before_tool_execution(self):
        capped = dict(self.plan, budget_cap_sek=0.005)
        binding = dict(self.binding, payload_sha256=hashlib.sha256(canonical(capped)).hexdigest())
        def turn(request):
            return 200, self.response(request, [{
                "type": "tool_use", "id": "call00001", "name": "write_file",
                "input": {"path": "target.py", "content": "VALUE = 2\n"},
            }], cost=0.01)
        client, _ = self.client([turn])
        with self.assertRaisesRegex(RunnerBlocked, "cost exceeded"):
            run_candidate(worktree=self.root, binding_value=binding, plan_value=capped, client=client)
        self.assertEqual((self.root / "target.py").read_text(), "VALUE = 1\n")

    def test_dirty_or_wrong_base_blocks_before_transport(self):
        for mutate_binding in (False, True):
            client, transport = self.client([])
            binding = dict(self.binding)
            if mutate_binding:
                binding["base_commit"] = "a" * 40
            else:
                (self.root / "target.py").write_text("dirty\n")
            with self.subTest(wrong_base=mutate_binding), self.assertRaises(RunnerBlocked):
                run_candidate(worktree=self.root, binding_value=binding, plan_value=self.plan, client=client)
            self.assertEqual(transport.calls, [])
            if not mutate_binding:
                subprocess.run(("git", "-C", str(self.root), "checkout", "--", "target.py"), check=True)

    def test_payload_hash_and_plan_unknown_fields_fail_closed(self):
        with self.assertRaisesRegex(RunnerBlocked, "hash"):
            parse_runner_plan(dict(self.plan, goal=self.plan["goal"] + " changed"), parse_job_binding(self.binding))
        extra = dict(self.plan, command="pytest")
        binding = dict(self.binding, payload_sha256=hashlib.sha256(canonical(extra)).hexdigest())
        with self.assertRaisesRegex(RunnerBlocked, "fields"):
            parse_runner_plan(extra, parse_job_binding(binding))
        wrong_model = dict(self.plan, expected_model="kimi-not-k3")
        binding = dict(self.binding, payload_sha256=hashlib.sha256(canonical(wrong_model)).hexdigest())
        with self.assertRaisesRegex(RunnerBlocked, "exactly"):
            parse_runner_plan(wrong_model, parse_job_binding(binding))

    def test_url_key_timeout_and_http_error_fail_closed_without_retry(self):
        for kwargs in (
            {"url": "https://evil.invalid/functions/v1/vaxel", "api_key": KEY, "project_ref": PROJECT_REF},
            {"url": VAXEL_URL, "api_key": "service-role", "project_ref": PROJECT_REF},
            {"url": VAXEL_URL + "?key=x", "api_key": KEY, "project_ref": PROJECT_REF},
            {"url": VAXEL_URL, "api_key": KEY, "project_ref": PROJECT_REF, "timeout_s": 181},
        ):
            with self.subTest(kwargs=kwargs), self.assertRaises(RunnerBlocked):
                VaxelClient(**kwargs)
        client, transport = self.client([(402, {"contract_version": 2, "fel": "budget_sparr", "meddelande": "stopp"})])
        with self.assertRaisesRegex(RunnerBlocked, "HTTP 402"):
            run_candidate(worktree=self.root, binding_value=self.binding, plan_value=self.plan, client=client)
        self.assertEqual(len(transport.calls), 1)

        client, transport = self.client([])
        with self.assertRaisesRegex(RunnerBlocked, "transcript size"):
            client.complete({"oversized": "x" * 1_000_000})
        self.assertEqual(transport.calls, [])

        request = urllib.request.Request(
            VAXEL_URL, headers={"apikey": KEY}, method="POST",
        )
        self.assertIsNone(_NoRedirect().redirect_request(
            request, None, 302, "Found", {}, "https://evil.invalid/steal",
        ))

    def test_malformed_success_and_duplicate_call_ids_fail_closed(self):
        def malformed(request):
            value = self.response(request, [{"type": "text", "text": "x"}])
            value["extra"] = True
            return 200, value
        client, _ = self.client([malformed])
        with self.assertRaisesRegex(RunnerBlocked, "fields"):
            run_candidate(worktree=self.root, binding_value=self.binding, plan_value=self.plan, client=client)

        def duplicate(request):
            return 200, self.response(request, [
                {"type": "tool_use", "id": "samecall1", "name": "read_file", "input": {"path": "source.py"}},
                {"type": "tool_use", "id": "samecall1", "name": "read_file", "input": {"path": "target.py"}},
            ])
        client, _ = self.client([duplicate])
        with self.assertRaisesRegex(RunnerBlocked, "duplicate"):
            run_candidate(worktree=self.root, binding_value=self.binding, plan_value=self.plan, client=client)

    def test_delete_requires_acceptance_and_missing_parent_is_rejected(self):
        parsed = parse_runner_plan(self.plan, parse_job_binding(self.binding))
        files = BoundedFiles(self.root, parsed)
        with self.assertRaisesRegex(RunnerBlocked, "outside acceptance"):
            files.delete_file({"path": "target.py"})
        changed = json.loads(json.dumps(self.plan))
        changed["read_paths"].append("missing/child.py")
        changed["acceptance"]["allowed_paths"] = ["missing/child.py"]
        changed["acceptance"]["required_paths"] = ["missing/child.py"]
        changed["acceptance"]["allowed_modes"] = {"missing/child.py": [0o644]}
        binding = dict(self.binding, payload_sha256=hashlib.sha256(canonical(changed)).hexdigest())
        parsed = parse_runner_plan(changed, parse_job_binding(binding))
        with self.assertRaisesRegex(RunnerBlocked, "parent"):
            BoundedFiles(self.root, parsed).write_file({"path": "missing/child.py", "content": "x\n"})


if __name__ == "__main__":
    unittest.main()

