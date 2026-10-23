import io
import json
import unittest
import urllib.error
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


class KimiClawAdapterTests(unittest.TestCase):
    def success(self, request, timeout):
        self.request = request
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
        values = dict(
            task=task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
            idempotency_key="zeus-task-123-attempt-1", opener=self.success,
        )
        values.update(changes)
        return k.dispatch(**values)

    def test_exact_documented_contract_and_no_secret_in_body(self):
        receipt = self.dispatch()
        self.assertEqual(receipt.run_id, "hook-run-12345")
        self.assertEqual(self.request.full_url, URL)
        self.assertEqual(self.request.method, "POST")
        self.assertEqual(self.request.headers["Authorization"], "Bearer " + TOKEN)
        self.assertNotIn(TOKEN.encode(), self.request.data)
        self.assertEqual(self.request.headers["Idempotency-key"], "zeus-task-123-attempt-1")
        body = json.loads(self.request.data)
        self.assertTrue(body["waitForCompletion"])
        self.assertFalse(body["deliver"])
        self.assertEqual(body["sessionMode"], "isolated")
        envelope = json.loads(body["message"])
        self.assertEqual(envelope["authority"], "simulation-only")
        self.assertEqual(envelope["task"]["allowed_paths"], ["docs/cloud/pilot-result.md"])

    def test_default_transport_installs_no_redirect_handler(self):
        fake_opener = mock.Mock()
        fake_opener.open.return_value = self.success(None, 180)
        with mock.patch.object(urllib.request, "build_opener", return_value=fake_opener) as build:
            k.dispatch(
                task(), hook_url=URL, pinned_hostname=HOST, hook_token=TOKEN,
                idempotency_key="zeus-task-123-attempt-1",
            )
        self.assertEqual(len(build.call_args.args), 1)
        self.assertIsInstance(build.call_args.args[0], k._NoRedirect)
        sent = fake_opener.open.call_args.args[0]
        self.assertEqual(sent.full_url, URL)
        self.assertEqual(sent.headers["Authorization"], "Bearer " + TOKEN)

    def test_redirect_is_not_authorized(self):
        handler = k._NoRedirect()
        redirected = handler.redirect_request(
            urllib.request.Request(URL, headers={"Authorization": "Bearer " + TOKEN}),
            None, 302, "Found", {}, "https://attacker.example/hooks/agent",
        )
        self.assertIsNone(redirected)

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
