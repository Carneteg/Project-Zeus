"""No-network regression tests for the trusted health-only entrypoint."""
import importlib.util
import io
from pathlib import Path
from contextlib import redirect_stderr
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("moln_halsoprov", ROOT / "scripts/moln_halsoprov.py")
probe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(probe)
SHA = "a" * 40
RUN = "00000000-0000-4000-8000-000000000218"


class ProbeTests(unittest.TestCase):
    def setUp(self):
        self.env = dict(ZEUS_HEALTHCHECK_ENABLED="true", GITHUB_REPOSITORY=probe.REPO,
                        GITHUB_REF="refs/heads/main", GITHUB_EVENT_NAME="schedule",
                        ZEUS_KORNING_ID=RUN, GITHUB_SHA=SHA, GITHUB_RUN_ID="12345", GITHUB_RUN_ATTEMPT="1",
                        GITHUB_TOKEN="fake-gh", SUPABASE_SERVICE_ROLE_KEY="fake-db")
        self.calls = []

    def transport(self, url, headers, body=None):
        self.calls.append((url, headers, body))
        if url == probe.API:
            return {"commit": {"sha": SHA}}
        return dict(run_id=12345, attempt=1, commit=SHA, korning=RUN, recorded_at="2026-11-04T08:17:00Z")

    def test_probe_only_reads_main_and_records_one_bound_receipt(self):
        self.assertEqual(probe.run(ROOT, self.env, self.transport, lambda _: SHA)["commit"], SHA)
        self.assertEqual([c[0] for c in self.calls], [probe.API, probe.RPC])
        self.assertEqual(self.calls[1][2], dict(p_run_id=12345, p_attempt=1, p_commit=SHA, p_korning=RUN))
        self.assertNotIn("fake-db", str(self.calls[0]))
        self.assertNotIn("fake-gh", str(self.calls[1]))

    def test_bad_context_never_reaches_transport(self):
        for key, value in [("ZEUS_HEALTHCHECK_ENABLED", "false"), ("GITHUB_REPOSITORY", "other/repo"),
                           ("GITHUB_REF", "refs/pull/1/merge"), ("GITHUB_EVENT_NAME", "pull_request"),
                           ("GITHUB_RUN_ID", "0"), ("GITHUB_RUN_ATTEMPT", "-1"),
                           ("GITHUB_SHA", "short"), ("ZEUS_KORNING_ID", "not-a-uuid"), ("GITHUB_RUN_ID", "9007199254740992")]:
            with self.subTest(key=key, value=value):
                env = dict(self.env, **{key: value})
                with self.assertRaises(ValueError):
                    probe.run(ROOT, env, self.transport, lambda _: SHA)
                self.assertEqual(self.calls, [])

    def test_checkout_mismatch_blocks_before_credentials_are_used(self):
        with self.assertRaises(ValueError):
            probe.run(ROOT, self.env, self.transport, lambda _: "b" * 40)
        self.assertEqual(self.calls, [])

    def test_main_moved_blocks_before_database_request(self):
        def moved(url, headers, body=None):
            self.calls.append(url)
            return {"commit": {"sha": "b" * 40}}
        with self.assertRaises(ValueError):
            probe.run(ROOT, self.env, moved, lambda _: SHA)
        self.assertEqual(self.calls, [probe.API])

    def test_missing_credential_blocks_all_transport(self):
        for key in ("GITHUB_TOKEN", "SUPABASE_SERVICE_ROLE_KEY"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                probe.run(ROOT, dict(self.env, **{key: ""}), self.transport, lambda _: SHA)
        self.assertEqual(self.calls, [])

    def test_uncertain_database_response_is_not_retried(self):
        def uncertain(url, headers, body=None):
            if url == probe.API:
                return {"commit": {"sha": SHA}}
            self.calls.append(url)
            raise TimeoutError("sensitive transport detail")
        with self.assertRaises(TimeoutError):
            probe.run(ROOT, self.env, uncertain, lambda _: SHA)
        self.assertEqual(self.calls, [probe.RPC])

    def test_wrong_receipt_is_not_accepted(self):
        def wrong(url, headers, body=None):
            return {"commit": {"sha": SHA}} if url == probe.API else {"run_id": 12345}
        with self.assertRaises(RuntimeError):
            probe.run(ROOT, self.env, wrong, lambda _: SHA)

    def test_cli_does_not_leak_transport_exception(self):
        out = io.StringIO()
        with patch.object(probe, "run", side_effect=RuntimeError("SECRET")), redirect_stderr(out):
            self.assertEqual(probe.main(), 1)
        self.assertNotIn("SECRET", out.getvalue())

    def test_redirects_and_arbitrary_origins_are_refused(self):
        with self.assertRaises(RuntimeError):
            probe.NoRedirect().redirect_request(None, None, 302, "", {}, "https://elsewhere.test")
        with self.assertRaises(ValueError):
            probe.request("https://elsewhere.test", {})

    def test_workflow_is_disabled_by_default_and_probe_has_no_worker_import(self):
        workflow = (ROOT / ".github/workflows/zeus-cloud-run.yml").read_text()
        self.assertIn("vars.ZEUS_HEALTHCHECK_ENABLED == 'true'", workflow)
        self.assertNotIn("schedule:", workflow)
        self.assertLess(workflow.index("cloud_runtime.py --preflight"), workflow.index("Attest control-plane health"))
        self.assertIn("persist-credentials: false", workflow)
        source = (ROOT / "scripts/moln_halsoprov.py").read_text()
        self.assertNotIn("import worker", source)
        self.assertNotIn("claim_next_task", source)


if __name__ == "__main__":
    unittest.main()
