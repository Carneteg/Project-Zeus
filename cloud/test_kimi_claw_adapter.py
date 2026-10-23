import io
import json
import unittest
import urllib.error

from cloud import kimi_claw_adapter as k


TOKEN = "pilot-token-with-at-least-24-chars"
URL = "https://claw.example.test/hooks/agent"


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
            task=task(), hook_url=URL, hook_token=TOKEN,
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
        for url in ("http://claw.example/hooks/agent", "https://claw.example/hooks/agent?token=x",
                    "https://user:pass@claw.example/hooks/agent", "https://claw.example/other"):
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
        self.assertNotIn("claw.example", value)
        self.assertIn('"provider":"kimi-claw/openclaw-hook"', value)


if __name__ == "__main__":
    unittest.main()
