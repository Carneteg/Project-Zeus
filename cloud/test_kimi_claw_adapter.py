import io
import json
import os
import socket
import threading
import unittest
import urllib.error
import urllib.request
from unittest import mock

from cloud import kimi_claw_adapter as k


TOKEN = "pilot-token-with-at-least-24-chars"
HOST = "claw.example.com"
URL = f"https://{HOST}/hooks/agent"


class Response:
    def __init__(self, payload, status=200):
        self.status = status
        self.data = json.dumps(payload).encode()

    def __enter__(self): return self
    def __exit__(self, *args): return False
    def read(self, size=-1): return self.data[:size]
    def getcode(self): return self.status
    def close(self): pass


def task(**changes):
    values = dict(
        task_id="task-123",
        workspace_id="zeus",
        goal="Create docs/cloud/pilot-result.md on a dedicated branch and open a PR.",
        base_sha="a" * 40,
        allowed_paths=("docs/cloud/pilot-result.md",),
        budget_sek=0,
    )
    values.update(changes)
    return k.PilotTask(**values)


def restart_snapshot(value=None, **changes):
    value = value or task()
    values = {
        "repository": k.GITHUB_REPOSITORY,
        "task_id": value.task_id,
        "workspace_id": value.workspace_id,
        "request_sha256": k.hashlib.sha256(
            k._request_body(value, "zeus-pilot")
        ).hexdigest(),
        "base_sha": value.base_sha,
        "commit_sha": "b" * 40,
        "pr_url": "https://github.com/Carneteg/Project-Zeus/pull/999",
        "draft": True,
        "unmerged": True,
        "changed_paths": list(value.allowed_paths),
    }
    values.update(changes)
    return values


class KimiClawAdapterTests(unittest.TestCase):
    def success(self, request, *, hostname, timeout):
        self.request = request
        self.hostname = hostname
        self.timeout = timeout
        return Response({
            "ok": True,
            "runId": "hook-run-12345",
            "completion": {
                "status": "ok",
                "replyDisposition": "silent",
                "delivered": False,
                "deliveryAttempted": True,
            },
        })

    def dispatch(self, **changes):
        transport = changes.pop("opener", self.success)
        values = dict(
            task=task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
            attempt_ordinal=1,
        )
        values.update(changes)
        with mock.patch.object(k, "_DISPATCH_TRANSPORT", transport):
            return k.dispatch(**values)

    def test_exact_documented_contract_and_no_secret_in_body(self):
        receipt = self.dispatch()
        self.assertEqual(receipt.run_id, "hook-run-12345")
        self.assertEqual(self.request.full_url, URL)
        self.assertEqual(self.request.method, "POST")
        self.assertEqual(self.request.headers["Authorization"], "Bearer " + TOKEN)
        self.assertNotIn(TOKEN.encode(), self.request.data)
        expected_hash = k.hashlib.sha256(self.request.data).hexdigest()
        self.assertEqual(self.request.headers["Idempotency-key"], "zeus-" + expected_hash)
        self.assertEqual(receipt.request_sha256, expected_hash)
        body = json.loads(self.request.data)
        self.assertTrue(body["waitForCompletion"])
        self.assertFalse(body["deliver"])
        self.assertEqual(body["sessionMode"], "isolated")
        envelope = json.loads(body["message"])
        self.assertEqual(envelope["authority"], "simulation-only")
        self.assertEqual(envelope["task"]["allowed_paths"], ["docs/cloud/pilot-result.md"])

    def test_same_payload_reuses_body_bound_key(self):
        first = self.dispatch()
        first_key = self.request.headers["Idempotency-key"]
        first_body = self.request.data
        second = self.dispatch()
        self.assertEqual(self.request.data, first_body)
        self.assertEqual(self.request.headers["Idempotency-key"], first_key)
        self.assertEqual(first.request_sha256, second.request_sha256)

    def test_every_authority_relevant_payload_change_gets_a_new_key(self):
        self.dispatch()
        baseline = self.request.headers["Idempotency-key"]
        variants = (
            {"task": task(task_id="task-124")},
            {"task": task(workspace_id="zeus-other")},
            {"task": task(goal="Create a different allowed result.")},
            {"task": task(base_sha="b" * 40)},
            {"task": task(allowed_paths=("docs/cloud/other-result.md",))},
            {"task": task(budget_sek=1)},
            {"agent_id": "zeus-pilot-other"},
        )
        keys = set()
        for changes in variants:
            with self.subTest(changes=changes):
                self.dispatch(**changes)
                key = self.request.headers["Idempotency-key"]
                self.assertNotEqual(key, baseline)
                keys.add(key)
        self.assertEqual(len(keys), len(variants))

    def test_key_is_opaque_and_legacy_caller_key_cannot_control_it(self):
        goal = "raw-goal-must-not-appear"
        workspace = "raw-workspace-must-not-appear"
        receipt = self.dispatch(task=task(goal=goal, workspace_id=workspace))
        key = self.request.headers["Idempotency-key"]
        self.assertRegex(key, r"^zeus-[0-9a-f]{64}$")
        self.assertEqual(key, "zeus-" + receipt.request_sha256)
        for raw in (TOKEN, goal, workspace, "task-123"):
            self.assertNotIn(raw, key)

        transport = mock.Mock()
        with mock.patch.object(k, "_DISPATCH_TRANSPORT", transport), \
                self.assertRaises(TypeError):
            k.dispatch(
                task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                attempt_ordinal=1, idempotency_key="caller-controlled-key",
            )
        transport.assert_not_called()

    def test_public_callers_cannot_replace_secret_bearing_transport(self):
        for name in ("opener", "resolver", "connection_factory"):
            injected = mock.Mock()
            with self.subTest(name=name), self.assertRaises(TypeError):
                k.dispatch(
                    task(), hook_url=URL, pinned_hostname=HOST,
                    hook_token=TOKEN, attempt_ordinal=1,
                    **{name: injected},
                )
            injected.assert_not_called()

    def test_attempt_ordinal_is_mandatory_exact_positive_int(self):
        invalid = (True, False, 0, -1, 1.0, "1", None)
        for attempt_ordinal in invalid:
            transport = mock.Mock()
            resolver = mock.Mock()
            connection = mock.Mock()
            with mock.patch.object(k, "_DISPATCH_TRANSPORT", transport), \
                    mock.patch.object(k, "_DNS_RESOLVER", resolver), \
                    mock.patch.object(k, "_PINNED_CONNECTION_FACTORY", connection), \
                    self.subTest(attempt_ordinal=attempt_ordinal), \
                    self.assertRaisesRegex(k.KimiClawPilotError, "invalid attempt ordinal"):
                k.dispatch(
                    task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                    attempt_ordinal=attempt_ordinal,
                )
            transport.assert_not_called()
            resolver.assert_not_called()
            connection.assert_not_called()

    def test_retry_attempts_never_reach_transport_or_network(self):
        for attempt_ordinal in (2, 3, 999):
            transport = mock.Mock()
            resolver = mock.Mock()
            connection = mock.Mock()
            with mock.patch.object(k, "_DISPATCH_TRANSPORT", transport), \
                    mock.patch.object(k, "_DNS_RESOLVER", resolver), \
                    mock.patch.object(k, "_PINNED_CONNECTION_FACTORY", connection), \
                    mock.patch.object(k.socket, "socket") as create_socket, \
                    self.subTest(attempt_ordinal=attempt_ordinal), \
                    self.assertRaisesRegex(k.KimiClawPilotError, "dispatch blocked"):
                k.dispatch(
                    task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                    attempt_ordinal=attempt_ordinal,
                )
            transport.assert_not_called()
            resolver.assert_not_called()
            connection.assert_not_called()
            create_socket.assert_not_called()

    def test_exact_restart_snapshot_returns_terminal_no_dispatch(self):
        value = task()
        decision = k.reconcile_restart(
            value, attempt_ordinal=2, snapshot=restart_snapshot(value))
        self.assertEqual(decision.status, "already_materialized_no_dispatch")
        self.assertFalse(decision.dispatch_allowed)
        self.assertEqual(decision.task_id, value.task_id)
        self.assertEqual(decision.commit_sha, "b" * 40)
        self.assertRegex(decision.request_sha256, r"^[0-9a-f]{64}$")

    def test_restart_snapshot_every_binding_mismatch_fails_closed(self):
        value = task()
        base = restart_snapshot(value)
        variants = {
            "repository": "Other/Repo",
            "task_id": "other-task",
            "workspace_id": "other-workspace",
            "request_sha256": "0" * 64,
            "base_sha": "c" * 40,
            "commit_sha": value.base_sha,
            "pr_url": "https://github.com/Carneteg/Project-Zeus/pull/0",
            "draft": False,
            "unmerged": False,
            "changed_paths": ["docs/cloud/other.md"],
        }
        for field, replacement in variants.items():
            snapshot = dict(base)
            snapshot[field] = replacement
            with self.subTest(field=field), self.assertRaisesRegex(
                    k.KimiClawPilotError, "reconciliation mismatch"):
                k.reconcile_restart(
                    value, attempt_ordinal=2, snapshot=snapshot)

    def test_restart_snapshot_rejects_unknown_missing_and_wrong_types(self):
        value = task()
        bad_snapshots = []
        unknown = restart_snapshot(value)
        unknown["authorization"] = "dispatch"
        bad_snapshots.append(unknown)
        missing = restart_snapshot(value)
        missing.pop("request_sha256")
        bad_snapshots.append(missing)
        for field, replacement in (
            ("changed_paths", tuple(value.allowed_paths)),
            ("draft", 1),
            ("unmerged", 1),
            ("commit_sha", 7),
            ("pr_url", 7),
        ):
            snapshot = restart_snapshot(value)
            snapshot[field] = replacement
            bad_snapshots.append(snapshot)
        for snapshot in bad_snapshots:
            with self.subTest(snapshot=snapshot), self.assertRaisesRegex(
                    k.KimiClawPilotError, "reconciliation mismatch"):
                k.reconcile_restart(
                    value, attempt_ordinal=2, snapshot=snapshot)

    def test_reconciliation_never_authorizes_or_leaks_raw_task_data(self):
        raw_goal = "raw-goal-must-remain-private"
        raw_workspace = "raw-workspace-must-remain-private"
        value = task(goal=raw_goal, workspace_id=raw_workspace)
        decision = k.reconcile_restart(
            value, attempt_ordinal=7, snapshot=restart_snapshot(value))
        encoded = json.dumps(k.asdict(decision), sort_keys=True)
        self.assertNotIn(raw_goal, encoded)
        self.assertNotIn(TOKEN, encoded)
        self.assertFalse(decision.dispatch_allowed)

        mismatch = restart_snapshot(value, request_sha256="0" * 64)
        with self.assertRaises(k.KimiClawPilotError) as caught:
            k.reconcile_restart(value, attempt_ordinal=7, snapshot=mismatch)
        self.assertNotIn(raw_goal, str(caught.exception))
        self.assertNotIn(raw_workspace, str(caught.exception))
        self.assertNotIn(TOKEN, str(caught.exception))

    def test_reconciliation_accepts_retry_ordinals_only(self):
        value = task()
        for attempt_ordinal in (True, False, -1, 0, 1, 2.0, "2"):
            with self.subTest(attempt_ordinal=attempt_ordinal), \
                    self.assertRaisesRegex(
                        k.KimiClawPilotError, "requires a retry ordinal"):
                k.reconcile_restart(
                    value,
                    attempt_ordinal=attempt_ordinal,
                    snapshot=restart_snapshot(value),
                )

    def test_default_transport_pins_ip_and_ignores_environment_proxy(self):
        created = []

        class Connection:
            def __init__(self, hostname, pinned_ip, *, timeout):
                self.hostname, self.pinned_ip, self.timeout = hostname, pinned_ip, timeout
                self.closed = False
                created.append(self)

            def request(self, method, path, body, headers):
                self.method, self.path, self.body, self.headers = method, path, body, headers

            def getresponse(self):
                return Response({
                    "ok": True,
                    "runId": "hook-run-12345",
                    "completion": {
                        "status": "ok",
                        "replyDisposition": "silent",
                        "delivered": False,
                    },
                })

            def close(self):
                self.closed = True

        def resolver(hostname, port, *, type):
            self.assertEqual((hostname, port, type), (HOST, 443, socket.SOCK_STREAM))
            return [(socket.AF_INET, socket.SOCK_STREAM, 6, "", ("93.184.216.34", 443))]

        with mock.patch.object(k, "_DNS_RESOLVER", resolver), \
                mock.patch.object(k, "_PINNED_CONNECTION_FACTORY", Connection), \
                mock.patch.dict(os.environ, {"HTTPS_PROXY": "http://proxy.invalid:8080"}), \
                mock.patch.object(urllib.request, "build_opener",
                                  side_effect=AssertionError("proxy-aware urllib used")):
            k.dispatch(
                task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                attempt_ordinal=1,
            )
        self.assertEqual(len(created), 1)
        connection = created[0]
        self.assertEqual(connection.hostname, HOST)
        self.assertEqual(connection.pinned_ip, "93.184.216.34")
        self.assertEqual(connection.path, "/hooks/agent")
        self.assertEqual(connection.headers["Authorization"], "Bearer " + TOKEN)
        self.assertTrue(connection.closed)

    def test_mixed_dns_answers_fail_closed_in_both_orders(self):
        safe = (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("93.184.216.34", 443))
        private = (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("10.0.0.1", 443))
        for answer in ([safe, private], [private, safe]):
            with self.subTest(answer=answer), self.assertRaisesRegex(
                    k.KimiClawPilotError, "non-global"):
                k._resolve_global_addresses(
                    HOST, timeout=1, resolver=lambda *_a, **_k: answer)

    def test_every_non_global_address_class_is_rejected(self):
        unsafe = (
            "127.0.0.1", "10.0.0.1", "169.254.169.254", "224.0.0.1",
            "240.0.0.1", "0.0.0.0", "::1", "fc00::1", "fe80::1",
            "ff02::1", "::",
        )
        for address in unsafe:
            family = socket.AF_INET6 if ":" in address else socket.AF_INET
            answer = [(family, socket.SOCK_STREAM, 6, "", (address, 443))]
            with self.subTest(address=address), self.assertRaisesRegex(
                    k.KimiClawPilotError, "non-global"):
                k._resolve_global_addresses(
                    HOST, timeout=1, resolver=lambda *_a, **_k: answer)

    def test_scoped_ipv6_is_rejected(self):
        answer = [(socket.AF_INET6, socket.SOCK_STREAM, 6, "", ("fe80::1%eth0", 443))]
        with self.assertRaisesRegex(k.KimiClawPilotError, "scoped"):
            k._resolve_global_addresses(
                HOST, timeout=1, resolver=lambda *_a, **_k: answer)

    def test_dns_timeout_fails_closed(self):
        release = threading.Event()
        slots = threading.BoundedSemaphore(1)

        def blocked(*_a, **_k):
            release.wait()
            return []

        try:
            with self.assertRaisesRegex(k.KimiClawPilotError, "timed out"):
                k._resolve_global_addresses(
                    HOST, timeout=0.01, resolver=blocked, resolver_slots=slots)
        finally:
            release.set()
        self.assertTrue(slots.acquire(timeout=1), "resolver worker did not release its slot")
        slots.release()

    def test_resolver_worker_cap_is_hard_and_slots_follow_workers(self):
        slots = threading.BoundedSemaphore(k.MAX_DNS_RESOLVER_THREADS)
        release = threading.Event()
        started = threading.Semaphore(0)

        def blocked(*_a, **_k):
            started.release()
            release.wait()
            return []

        for _ in range(k.MAX_DNS_RESOLVER_THREADS):
            with self.assertRaisesRegex(k.KimiClawPilotError, "timed out"):
                k._resolve_global_addresses(
                    HOST, timeout=0.01, resolver=blocked, resolver_slots=slots)
            self.assertTrue(started.acquire(timeout=1), "resolver worker did not start")

        rejected_resolver = mock.Mock()
        with self.assertRaisesRegex(k.KimiClawPilotError, "capacity exhausted"):
            k._resolve_global_addresses(
                HOST, timeout=1, resolver=rejected_resolver, resolver_slots=slots)
        rejected_resolver.assert_not_called()

        release.set()
        for _ in range(k.MAX_DNS_RESOLVER_THREADS):
            self.assertTrue(slots.acquire(timeout=1), "resolver worker kept its slot")
        for _ in range(k.MAX_DNS_RESOLVER_THREADS):
            slots.release()

        answer = [(socket.AF_INET, socket.SOCK_STREAM, 6, "", ("93.184.216.34", 443))]
        self.assertEqual(
            k._resolve_global_addresses(
                HOST, timeout=1, resolver=lambda *_a, **_k: answer,
                resolver_slots=slots),
            ("93.184.216.34",),
        )

    def test_capacity_rejection_starts_no_dns_tls_or_socket(self):
        slots = threading.BoundedSemaphore(1)
        self.assertTrue(slots.acquire(blocking=False))
        resolver = mock.Mock()
        connection = mock.Mock()
        with mock.patch.object(k, "_DNS_RESOLVER_SLOTS", slots), \
                mock.patch.object(k, "_DNS_RESOLVER", resolver), \
                mock.patch.object(k, "_PINNED_CONNECTION_FACTORY", connection), \
                mock.patch.object(k.socket, "socket") as create_socket, \
                self.assertRaisesRegex(k.KimiClawPilotError, "capacity exhausted"):
            k.dispatch(
                task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                attempt_ordinal=1,
            )
        resolver.assert_not_called()
        connection.assert_not_called()
        create_socket.assert_not_called()
        slots.release()

    def test_rejected_dns_creates_no_tls_connection(self):
        connection = mock.Mock()
        resolver = lambda *_a, **_k: [
            (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("127.0.0.1", 443))
        ]
        with mock.patch.object(k, "_DNS_RESOLVER", resolver), \
                mock.patch.object(k, "_PINNED_CONNECTION_FACTORY", connection), \
                self.assertRaisesRegex(k.KimiClawPilotError, "non-global"):
            k.dispatch(
                task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                attempt_ordinal=1,
            )
        connection.assert_not_called()

    def test_resolver_is_called_once_before_pinned_connection(self):
        resolver = mock.Mock(return_value=[
            (socket.AF_INET, socket.SOCK_STREAM, 6, "", ("93.184.216.34", 443))
        ])
        connection = mock.Mock(side_effect=OSError("stop before network"))
        with mock.patch.object(k, "_DNS_RESOLVER", resolver), \
                mock.patch.object(k, "_PINNED_CONNECTION_FACTORY", connection), \
                self.assertRaisesRegex(k.KimiClawPilotError, "transport failed"):
            k.dispatch(
                task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                attempt_ordinal=1,
            )
        resolver.assert_called_once()
        connection.assert_called_once_with(HOST, "93.184.216.34", timeout=180)

    def test_pinned_tls_socket_uses_numeric_ip_and_hostname_sni(self):
        raw_socket = mock.Mock()
        context = mock.Mock()
        wrapped_socket = mock.Mock()
        context.wrap_socket.return_value = wrapped_socket
        with mock.patch.object(k.ssl, "create_default_context", return_value=context), \
                mock.patch.object(k.socket, "socket", return_value=raw_socket) as create_socket, \
                mock.patch.object(k.socket, "create_connection",
                                  side_effect=AssertionError("would resolve again")):
            connection = k._PinnedHTTPSConnection(
                HOST, "93.184.216.34", timeout=180)
            connection.connect()
        create_socket.assert_called_once_with(socket.AF_INET, socket.SOCK_STREAM)
        raw_socket.settimeout.assert_called_once_with(180)
        raw_socket.connect.assert_called_once_with(("93.184.216.34", 443))
        context.wrap_socket.assert_called_once_with(raw_socket, server_hostname=HOST)
        self.assertIs(connection.sock, wrapped_socket)

    def test_hostname_is_separately_pinned_and_path_is_exact(self):
        for url, hostname in (
            (URL, "other.example.com"),
            ("https://127.0.0.1/hooks/agent", "127.0.0.1"),
            ("https://localhost/hooks/agent", "localhost"),
            (f"https://{HOST}/prefix/hooks/agent", HOST),
            (f"https://{HOST}:444/hooks/agent", HOST),
            (f"https://{HOST}:bad/hooks/agent", HOST),
        ):
            with self.subTest(url=url, hostname=hostname), self.assertRaises(k.KimiClawPilotError):
                self.dispatch(hook_url=url, pinned_hostname=hostname)

    def test_admission_without_completion_is_rejected(self):
        with self.assertRaisesRegex(k.KimiClawPilotError, "not completion"):
            self.dispatch(opener=lambda *_a, **_k: Response({"ok": True, "runId": "hook-run-12345"}))

    def test_non_ok_completion_is_rejected(self):
        payload = {"ok": True, "runId": "hook-run-12345", "completion": {
            "status": "error", "replyDisposition": "silent"}}
        with self.assertRaisesRegex(k.KimiClawPilotError, "did not complete"):
            self.dispatch(opener=lambda *_a, **_k: Response(payload))

    def test_delivery_error_is_rejected_even_when_status_ok(self):
        payload = {"ok": True, "runId": "hook-run-12345", "completion": {
            "status": "ok", "replyDisposition": "silent", "deliveryError": "delivery-failed"}}
        with self.assertRaisesRegex(k.KimiClawPilotError, "did not complete"):
            self.dispatch(opener=lambda *_a, **_k: Response(payload))

    def test_query_credentials_and_non_https_are_rejected(self):
        for url in ("http://claw.example.com/hooks/agent", "https://claw.example.com/hooks/agent?token=x",
                    "https://user:pass@claw.example.com/hooks/agent", "https://claw.example.com/other"):
            with self.subTest(url=url), self.assertRaises(k.KimiClawPilotError):
                self.dispatch(hook_url=url)

    def test_task_scope_is_closed(self):
        for bad in ("/etc/passwd", "../secret", "docs\\secret.txt", "docs//file.md"):
            with self.subTest(path=bad), self.assertRaises(k.KimiClawPilotError):
                self.dispatch(task=task(allowed_paths=(bad,)))

    def test_full_git_sha_and_nonnegative_budget_required(self):
        with self.assertRaises(k.KimiClawPilotError):
            self.dispatch(task=task(base_sha="abc"))
        with self.assertRaises(k.KimiClawPilotError):
            self.dispatch(task=task(budget_sek=-1))

    def test_nonfinite_boolean_and_excessive_budgets_fail_before_transport(self):
        invalid = (
            float("nan"), float("inf"), float("-inf"),
            True, False, k.MAX_PILOT_BUDGET_SEK + 0.0001,
        )
        for budget in invalid:
            transport = mock.Mock()
            resolver = mock.Mock()
            connection = mock.Mock()
            with mock.patch.object(k, "_DISPATCH_TRANSPORT", transport), \
                    mock.patch.object(k, "_DNS_RESOLVER", resolver), \
                    mock.patch.object(k, "_PINNED_CONNECTION_FACTORY", connection), \
                    self.subTest(budget=budget), self.assertRaises(k.KimiClawPilotError):
                k.dispatch(
                    task(budget_sek=budget),
                    hook_url=URL,
                    pinned_hostname=HOST,
                    hook_token=TOKEN,
                    attempt_ordinal=1,
                )
            transport.assert_not_called()
            resolver.assert_not_called()
            connection.assert_not_called()

    def test_zero_and_pilot_budget_limit_are_accepted(self):
        for budget in (0, 0.0, k.MAX_PILOT_BUDGET_SEK,
                       float(k.MAX_PILOT_BUDGET_SEK)):
            with self.subTest(budget=budget):
                self.assertEqual(
                    self.dispatch(task=task(budget_sek=budget)).completion_status,
                    "ok",
                )

    def test_json_nonfinite_defense_has_fixed_error_before_transport(self):
        transport = mock.Mock()
        unsafe = task(goal="do-not-reflect-this", budget_sek=float("nan"))
        with mock.patch.object(k.PilotTask, "validate", return_value=None), \
                mock.patch.object(k, "_DISPATCH_TRANSPORT", transport), \
                self.assertRaisesRegex(k.KimiClawPilotError, "invalid task payload") as caught:
            k.dispatch(
                unsafe,
                hook_url=URL,
                pinned_hostname=HOST,
                hook_token=TOKEN,
                attempt_ordinal=1,
            )
        transport.assert_not_called()
        self.assertNotIn("do-not-reflect-this", str(caught.exception))

    def test_http_errors_are_redacted(self):
        def denied(*_a, **_k):
            raise urllib.error.HTTPError(URL, 401, TOKEN, {}, io.BytesIO(TOKEN.encode()))
        with self.assertRaisesRegex(k.KimiClawPilotError, "authentication rejected") as caught:
            self.dispatch(opener=denied)
        self.assertNotIn(TOKEN, str(caught.exception))

    def test_redirect_http_error_is_redacted_and_not_retried(self):
        calls = 0
        def redirected(*_a, **_k):
            nonlocal calls
            calls += 1
            raise urllib.error.HTTPError(URL, 302, TOKEN, {"Location": "https://attacker.example"}, None)
        with self.assertRaisesRegex(k.KimiClawPilotError, "HTTP 302") as caught:
            self.dispatch(opener=redirected)
        self.assertEqual(calls, 1)
        self.assertNotIn(TOKEN, str(caught.exception))

    def test_transport_errors_are_redacted(self):
        def failed(*_a, **_k):
            raise urllib.error.URLError(TOKEN)
        with self.assertRaisesRegex(k.KimiClawPilotError, "transport failed") as caught:
            self.dispatch(opener=failed)
        self.assertNotIn(TOKEN, str(caught.exception))

    def test_invalid_json_and_oversized_response_fail_closed(self):
        class Invalid(Response):
            def __init__(self): self.status, self.data = 200, b"not-json"
        with self.assertRaisesRegex(k.KimiClawPilotError, "invalid JSON"):
            self.dispatch(opener=lambda *_a, **_k: Invalid())
        class Huge(Response):
            def __init__(self): self.status, self.data = 200, b"x" * (k.MAX_RESPONSE_BYTES + 1)
        with self.assertRaisesRegex(k.KimiClawPilotError, "too large"):
            self.dispatch(opener=lambda *_a, **_k: Huge())

    def test_receipt_contains_no_endpoint_or_token(self):
        value = k.receipt_json(self.dispatch())
        self.assertNotIn(TOKEN, value)
        self.assertNotIn(HOST, value)
        self.assertIn('"provider":"kimi-claw/openclaw-hook"', value)


if __name__ == "__main__":
    unittest.main()

