import copy
import datetime as dt
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import re
import stat
import unittest
from unittest.mock import patch
import urllib.error
import zipfile

import sys  # noqa: E402
sys.path.insert(0, str(Path(__file__).resolve().parent))
import forkvakt  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("pr_drift_report", ROOT / "scripts/pr_drift_report.py")
m = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(m)
NOW = dt.datetime(2026, 11, 8, 10, 0, tzinfo=dt.timezone.utc)
TASK = "e50e7318-0c51-4a5d-9c4e-1eb319139358"
REPO = {"id": m.REPO_ID, "full_name": m.REPO}
RUN = {"id": 42, "workflow_id": m.WORKFLOW_ID, "path": m.WORKFLOW_PATH,
       "event": "workflow_dispatch", "head_branch": "main", "head_sha": "a" * 40,
       "repository": REPO, "head_repository": REPO, "run_attempt": 1,
       "run_started_at": "2026-11-08T09:57:38Z", "status": "completed", "conclusion": "success"}
PR = {"number": 123, "state": "open", "base": {"ref": "main", "repo": REPO}, "head": {"sha": "b" * 40}}
RECEIPT = {"contract_version": 1, "snapshot_at": "2026-11-08T09:57:47Z", "source": "db",
           "workspace": "zeus", "task_id": TASK, "arende_id": None,
           "tasks": [{"id": TASK, "status": "klar", "created_at": "2026-11-08T09:57:00Z", "completed_at": None}],
           "attempts": [], "calls": [], "runs": [], "arende_status": None,
           "accounting": {"booked_sek": 0.0896, "reserved_sek": 0, "uncertain_calls": 0,
                          "call_count": 0, "settled": True}}


def envelope(receipt=None):
    return {"receipt": copy.deepcopy(receipt or RECEIPT),
            "verified_by": {"kind": "github_oidc", "run_id": "42", "sha": "a" * 40}}


def archive(data, name="zeus-kontrollkvitto.json", extra=False, symlink=False):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", zipfile.ZIP_DEFLATED) as z:
        info = zipfile.ZipInfo(name)
        if symlink:
            info.external_attr = (stat.S_IFLNK | 0o777) << 16
        z.writestr(info, data)
        if extra:
            z.writestr("other.json", "{}")
    return stream.getvalue()


class FakeAPI:
    def __init__(self, env=None, raw=None):
        self.run = copy.deepcopy(RUN)
        self.zip = archive(raw if raw is not None else json.dumps(env or envelope()))
        self.artifact = {"id": 77, "name": "zeus-kontrollkvitto-42", "size_in_bytes": len(self.zip),
                         "expired": False, "digest": "sha256:" + hashlib.sha256(self.zip).hexdigest(),
                         "created_at": "2026-11-08T09:57:48Z", "workflow_run": {
                             "id": 42, "head_sha": "a" * 40, "repository_id": m.REPO_ID,
                             "head_repository_id": m.REPO_ID}}
        self.pr = copy.deepcopy(PR)
        self.comments = []
        self.writes = []
        self.get_pr_count = 0
        self.before_recheck = None

    def set_zip(self, value):
        self.zip = value
        self.artifact["size_in_bytes"] = len(value)
        self.artifact["digest"] = "sha256:" + hashlib.sha256(value).hexdigest()

    def request(self, path, method="GET", body=None, archive=False):
        if method != "GET":
            self.writes.append((path, method, body))
            return {}
        if path.startswith(f"/actions/workflows/{m.WORKFLOW_ID}/runs?"):
            return {"workflow_runs": [] if self.run is None else [copy.deepcopy(self.run)]}
        if path == "/actions/runs/42/artifacts?per_page=100":
            return {"total_count": 1, "artifacts": [self.artifact]}
        if path == "/actions/artifacts/77/zip":
            assert archive
            return self.zip
        if path == "/pulls/123":
            self.get_pr_count += 1
            if self.get_pr_count == 2 and self.before_recheck:
                self.before_recheck(self)
            return copy.deepcopy(self.pr)
        raise AssertionError(path)

    def pages(self, path):
        if path == "/pulls?state=open&base=main":
            return [{"number": 123}]
        if path == "/issues/123/comments":
            return self.comments
        raise AssertionError(path)


class ReceiptTests(unittest.TestCase):
    def test_null_artifact_workflow_run_becomes_unknown_without_aborting(self):
        for value in (None, [], "invalid"):
            api = FakeAPI()
            api.artifact["workflow_run"] = value
            with self.subTest(value=value):
                with self.assertRaises(m.Invalid):
                    m.read_receipt(api, RUN, NOW)
                run, receipt, message = m.source_report(api, NOW)
                self.assertEqual(run["id"], RUN["id"])
                self.assertIsNone(receipt)
                self.assertIn("okänt", message)
                self.assertEqual(m.publish(api, NOW), 1)
                self.assertIn("okänt", api.writes[0][2]["body"])

    def test_invalid_run_repository_is_rejected_with_controlled_error(self):
        for key in ("repository", "head_repository"):
            for value in (None, [], "invalid"):
                with self.subTest(key=key, value=value), self.assertRaises(m.Invalid):
                    m.trusted_run(dict(RUN, **{key: value}))

    def test_valid_existing_contract(self):
        self.assertEqual(m.read_receipt(FakeAPI(), RUN, NOW), RECEIPT)

    def test_untrusted_source_metadata(self):
        for key, value in [("workflow_id", 99), ("path", ".github/workflows/fake.yml"),
                           ("event", "pull_request"), ("head_branch", "evil"),
                           ("head_sha", "x" * 40), ("run_attempt", 0),
                           ("repository", {"id": 1}), ("head_repository", {"id": 1})]:
            with self.subTest(key=key), self.assertRaises(m.Invalid):
                m.trusted_run(dict(RUN, **{key: value}))

    def test_bad_digest_or_wrong_artifact_binding(self):
        for field, value in [("expired", True), ("digest", "sha256:" + "0" * 64),
                             ("size_in_bytes", m.MAX_ZIP + 1), ("created_at", "2026-11-08T08:00:00Z"),
                             ("workflow_run", {"id": 9})]:
            api = FakeAPI()
            api.artifact[field] = value
            with self.subTest(field=field), self.assertRaises(m.Invalid):
                m.read_receipt(api, RUN, NOW)

    def test_wrong_attestation(self):
        for key, value in [("run_id", "43"), ("sha", "c" * 40), ("kind", "self_declared")]:
            env = envelope()
            env["verified_by"][key] = value
            with self.subTest(key=key), self.assertRaises(m.Invalid):
                m.read_receipt(FakeAPI(env), RUN, NOW)

    def test_hostile_archives(self):
        good = json.dumps(envelope())
        for zipped in [archive(good, "../zeus-kontrollkvitto.json"), archive(good, extra=True),
                       archive(good, symlink=True), archive("x" * (m.MAX_JSON + 1)), b"broken zip"]:
            api = FakeAPI()
            api.set_zip(zipped)
            with self.subTest(size=len(zipped)):
                run, receipt, message = m.source_report(api, NOW)
                self.assertIsNone(receipt)
                self.assertIn("okänt", message)

    def test_duplicate_json_keys_and_nonfinite_numbers(self):
        for raw in ['{"receipt":{},"receipt":{}}', json.dumps(envelope()).replace("0.0896", "NaN"),
                    json.dumps(envelope()).replace("0.0896", "1e999"),
                    json.dumps(envelope()).replace("0.0896", "Infinity")]:
            with self.subTest(raw=raw[:30]):
                self.assertIsNone(m.source_report(FakeAPI(raw=raw), NOW)[1])

    def test_future_timezone_missing_and_earlier_attempt_snapshot(self):
        for snapshot in ["2026-11-08T12:00:00Z", "2026-11-08T09:57:47", "2026-11-07T09:57:47Z"]:
            env = envelope()
            env["receipt"]["snapshot_at"] = snapshot
            with self.subTest(snapshot=snapshot):
                self.assertIsNone(m.source_report(FakeAPI(env), NOW)[1])

    def test_extra_fields_and_accounting_inconsistencies(self):
        for change in [{"uncertain_calls": 1}, {"reserved_sek": 1}, {"booked_sek": -1},
                       {"booked_sek": True}, {"booked_sek": None}, {"extra": "secret"}, {"call_count": 1}]:
            env = envelope()
            env["receipt"]["accounting"].update(change)
            with self.subTest(change=change):
                self.assertIsNone(m.source_report(FakeAPI(env), NOW)[1])

    def test_unknown_cost_stays_unknown(self):
        env = envelope()
        env["receipt"]["accounting"].update(booked_sek=None, reserved_sek=None, settled=False)
        api = FakeAPI(env)
        run, receipt, msg = m.source_report(api, NOW)
        self.assertIsNotNone(receipt)
        self.assertIn("| Bokfört | okänd |", m.render(PR, run, receipt, msg, NOW))

    def test_new_failure_does_not_fall_back_to_old_success(self):
        api = FakeAPI()
        for status, conclusion in [("completed", "failure"), ("in_progress", None)]:
            api.run.update(status=status, conclusion=conclusion)
            _, receipt, msg = m.source_report(api, NOW)
            self.assertIsNone(receipt)
            self.assertIn("okänt", msg)

    def test_latest_requested_run_is_selected_without_success_filter(self):
        paths = []
        class API:
            def request(self, path):
                paths.append(path)
                return {"workflow_runs": [dict(RUN, status="completed", conclusion="failure")]}
        selected = m.latest_run(API())
        self.assertEqual(selected["conclusion"], "failure")
        self.assertIn("event=workflow_dispatch&per_page=1", paths[0])
        self.assertNotIn("status=", paths[0])

    def test_rerun_rejects_artifact_from_prior_attempt(self):
        api = FakeAPI()
        api.run.update(run_attempt=2, run_started_at="2026-11-08T10:00:00Z")
        self.assertIsNone(m.source_report(api, NOW)[1])

    def test_explicit_stale_cutoff_and_scope(self):
        text = m.render(PR, RUN, RECEIPT, None, NOW + dt.timedelta(hours=2))
        self.assertIn("Inaktuellt underlag", text)
        self.assertIn("2026-11-08T10:57:47Z", text)
        self.assertIn("inget ACK", text)
        self.assertIn("ett befintligt uppdrag", text)
        self.assertIn("b" * 40, text)
        self.assertIn("a" * 40, text)

    def test_free_text_never_reaches_comment(self):
        receipt = copy.deepcopy(RECEIPT)
        receipt["tasks"][0]["status"] = "@all /gemini review sk-secret <script>alert(1)</script>"
        receipt["arende_status"] = "sk-secret"
        receipt["arende_id"] = "sk-secret"
        env = envelope(receipt)
        _, verified, _ = m.source_report(FakeAPI(env), NOW)
        self.assertIsNotNone(verified)
        text = m.render(PR, RUN, verified, None, NOW)
        for hostile in ("@all", "/gemini", "sk-secret", "<script>"):
            self.assertNotIn(hostile, text)


class OutcomeTests(unittest.TestCase):
    def receipt(self, root_status="completed", others=()):
        receipt = copy.deepcopy(RECEIPT)
        receipt["tasks"][0]["status"] = root_status
        for number, status in enumerate(others, 1):
            task = copy.deepcopy(receipt["tasks"][0])
            task.update(id=f"00000000-0000-0000-0000-{number:012d}", status=status)
            receipt["tasks"].insert(0, task)
        return receipt

    def test_live_shape_finds_root_by_id_and_preserves_failed_linked_task(self):
        receipt = self.receipt(others=("failed",))
        for tasks in (receipt["tasks"], list(reversed(receipt["tasks"]))):
            receipt["tasks"] = tasks
            text = m.render(PR, RUN, receipt, None, NOW)
            self.assertIn("| Uppdragets registrerade status | Klart |", text)
            self.assertIn("| Kedjan: klara / misslyckade / avbrutna / ej avslutade / okända | 1 / 1 / 0 / 0 / 0 |", text)

    def test_paid_settled_failure_is_not_success_even_with_completed_child(self):
        receipt = self.receipt("failed", ("completed",))
        self.assertTrue(receipt["accounting"]["settled"])
        text = m.render(PR, RUN, receipt, None, NOW)
        self.assertIn("| Uppdragets registrerade status | Misslyckat |", text)
        self.assertNotIn("| Uppdragets registrerade status | Klart |", text)

    def test_unfinished_states_have_fixed_labels_and_are_not_completed(self):
        for state, label in (("pending", "Väntar"), ("claimed", "Tilldelat"),
                             ("running", "Pågår"), ("waiting_approval", "Väntar på beslut")):
            with self.subTest(state=state):
                text = m.render(PR, RUN, self.receipt(state), None, NOW)
                self.assertIn(f"| Uppdragets registrerade status | {label} |", text)
                self.assertIn("| 0 / 0 / 0 / 1 / 0 |", text)

    def test_cancelled_is_separate_from_failed_and_completed(self):
        text = m.render(PR, RUN, self.receipt("cancelled"), None, NOW)
        self.assertIn("| Uppdragets registrerade status | Avbrutet |", text)
        self.assertIn("| 0 / 0 / 1 / 0 / 0 |", text)

    def test_untrusted_or_test_status_is_unknown_without_echo(self):
        for state in ("completed\nprivate-status sk-secret", "<script>@all</script>",
                      "COMPLETED", "done_test", "klar", ""):
            with self.subTest(case=repr(state)):
                text = m.render(PR, RUN, self.receipt(state), None, NOW)
                self.assertIn("| Uppdragets registrerade status | Okänt |", text)
                self.assertIn("| 0 / 0 / 0 / 0 / 1 |", text)
                for private in ("private-status", "sk-secret", "<script>", "@all", "done_test"):
                    self.assertNotIn(private, text)

    def test_missing_root_does_not_infer_success_from_related_tasks(self):
        receipt = self.receipt(others=("completed",))
        receipt["tasks"] = [task for task in receipt["tasks"] if task["id"] != TASK]
        self.assertEqual(m.task_outcomes(receipt), ("Okänt", "1 / 0 / 0 / 0 / 0"))

    def test_duplicate_identity_fails_closed_even_outside_root(self):
        for root in (True, False):
            receipt = self.receipt(others=("failed",))
            original = receipt["tasks"][-1 if root else 0]
            duplicate = copy.deepcopy(original)
            duplicate["status"] = "completed"
            receipt["tasks"].append(duplicate)
            self.assertEqual(m.task_outcomes(receipt), ("Okänt", "Okänt"))

    def test_empty_chain_has_unknown_root_and_zero_counts(self):
        receipt = self.receipt()
        receipt["tasks"] = []
        self.assertEqual(m.task_outcomes(receipt), ("Okänt", "0 / 0 / 0 / 0 / 0"))

    def test_outcome_is_snapshot_fact_and_never_an_ack(self):
        text = m.render(PR, RUN, self.receipt(), None, NOW + dt.timedelta(hours=2))
        self.assertIn("Inaktuellt underlag", text)
        self.assertIn("Uppdragets registrerade status", text)
        self.assertIn("inget ACK", text)
        self.assertIn("varken PR-koden eller hela Zeus drift", text)


class PublishTests(unittest.TestCase):
    def test_invalid_pr_structure_is_skipped_without_any_write(self):
        invalid = [None, [], "invalid"]
        invalid += [dict(PR, **{key: value})
                    for key in ("base", "head") for value in (None, [], "invalid")]
        invalid += [dict(PR, base={"ref": "main", "repo": value})
                    for value in (None, [], "invalid")]
        for pr in invalid:
            api = FakeAPI()
            api.pr = pr
            with self.subTest(pr=pr):
                self.assertFalse(m.target(pr))
                self.assertEqual(m.publish(api, NOW), 0)
                self.assertEqual(api.writes, [])

    def test_creates_one_comment(self):
        api = FakeAPI()
        self.assertEqual(m.publish(api, NOW), 1)
        self.assertEqual(api.writes[0][:2], ("/issues/123/comments", "POST"))

    def owned(self, body):
        return {"id": 987, "body": body, "user": {"id": 41898282, "type": "Bot", "login": "github-actions[bot]"}}

    def test_existing_bot_comment_is_idempotent(self):
        api = FakeAPI()
        api.comments = [self.owned(m.render(PR, RUN, RECEIPT, None, NOW))]
        self.assertEqual(m.publish(api, NOW), 0)
        self.assertEqual(api.writes, [])

    def test_updates_only_verified_bot_comment(self):
        api = FakeAPI()
        api.comments = [self.owned(m.MARKER + "\n<!-- source:41:1 -->\nold")]
        self.assertEqual(m.publish(api, NOW), 1)
        self.assertEqual(api.writes[0][:2], ("/issues/comments/987", "PATCH"))

    def test_human_marker_forgery_is_not_overwritten(self):
        api = FakeAPI()
        forged = self.owned(m.MARKER + "\n<!-- source:41:1 -->\nforged")
        forged["user"]["id"] = 123
        api.comments = [forged]
        m.publish(api, NOW)
        self.assertEqual(api.writes[0][1], "POST")

    def test_deleted_account_with_null_user_does_not_abort_publication(self):
        api = FakeAPI()
        api.comments = [{"id": 456, "body": m.MARKER + "\nold", "user": None}]
        self.assertEqual(m.publish(api, NOW), 1)
        self.assertEqual(api.writes[0][:2], ("/issues/123/comments", "POST"))

    def test_missing_body_or_invalid_user_is_not_an_owned_comment(self):
        for comment in [{"body": None, "user": {"id": 41898282}},
                        {"body": m.MARKER + "\n", "user": []},
                        {"body": m.MARKER + "\n"}]:
            self.assertFalse(m.owned_comment(comment))

    def test_verified_bot_comment_with_missing_source_marker_is_repaired(self):
        api = FakeAPI()
        api.comments = [self.owned(m.MARKER + "\ncorrupted metadata")]
        self.assertEqual(m.publish(api, NOW), 1)
        self.assertEqual(api.writes[0][:2], ("/issues/comments/987", "PATCH"))
        self.assertIn("<!-- source:42:1 -->", api.writes[0][2]["body"])

    def test_older_source_does_not_overwrite_newer(self):
        api = FakeAPI()
        api.comments = [self.owned(m.MARKER + "\n<!-- source:43:1 -->\nnewer")]
        self.assertEqual(m.publish(api, NOW), 0)
        self.assertEqual(api.writes, [])

    def test_newer_report_skips_only_that_pr_and_still_updates_next_pr(self):
        class TwoPRs(FakeAPI):
            def pages(self, path):
                if path == "/pulls?state=open&base=main":
                    return [{"number": 123}, {"number": 124}]
                if path == "/issues/124/comments":
                    return []
                return super().pages(path)

            def request(self, path, method="GET", body=None, archive=False):
                if path == "/pulls/124" and method == "GET":
                    return dict(copy.deepcopy(PR), number=124)
                return super().request(path, method, body, archive)

        api = TwoPRs()
        api.comments = [self.owned(m.MARKER + "\n<!-- source:43:1 -->\nnewer")]
        self.assertEqual(m.publish(api, NOW), 1)
        self.assertEqual(len(api.writes), 1)
        self.assertEqual(api.writes[0][:2], ("/issues/124/comments", "POST"))

    def test_head_changed_during_publication(self):
        api = FakeAPI()
        api.before_recheck = lambda a: a.pr["head"].update(sha="c" * 40)
        self.assertEqual(m.publish(api, NOW), 0)
        self.assertEqual(api.writes, [])

    def test_non_main_closed_or_foreign_pr_not_written(self):
        for pr in [dict(PR, state="closed"), dict(PR, base={"ref": "develop", "repo": REPO}),
                   dict(PR, base={"ref": "main", "repo": {"id": 1}})]:
            api = FakeAPI()
            api.pr = pr
            self.assertEqual(m.publish(api, NOW), 0)
            self.assertEqual(api.writes, [])

    def test_no_readback_yet_is_explicit_unknown(self):
        api = FakeAPI()
        api.run = None
        m.publish(api, NOW)
        self.assertIn("Ingen läsning", api.writes[0][2]["body"])
        self.assertIn("okänt", api.writes[0][2]["body"])

    def test_removed_run_history_replaces_existing_report_with_unknown(self):
        api = FakeAPI()
        api.run = None
        api.comments = [self.owned(m.MARKER + "\n<!-- source:42:1 -->\nprevious receipt")]
        self.assertEqual(m.publish(api, NOW), 1)
        self.assertEqual(api.writes[0][:2], ("/issues/comments/987", "PATCH"))
        self.assertIn("Ingen läsning", api.writes[0][2]["body"])
        self.assertNotIn("previous receipt", api.writes[0][2]["body"])

    def test_safe_failure_diagnosis_distinguishes_read_and_write_without_details(self):
        for fail_write, expected_stage in [(False, "lasunderlag"), (True, "kommentarskrivning")]:
            api = FakeAPI()
            request = api.request
            def failing(path, method="GET", body=None, archive=False):
                if (method != "GET") == fail_write:
                    raise ValueError("Bearer private-token https://signed.example/?secret=value")
                return request(path, method, body, archive)
            api.request = failing
            error = io.StringIO()
            env = {"GITHUB_REPOSITORY": m.REPO, "GITHUB_REF": "refs/heads/main",
                   "GITHUB_EVENT_NAME": "workflow_dispatch", "ZEUS_REPORT_GITHUB_TOKEN": "test-token"}
            with self.subTest(fail_write=fail_write), patch.dict(os.environ, env, clear=True), \
                    patch.object(m, "GitHub", return_value=api), patch.object(m.sys, "stderr", error):
                self.assertEqual(m.entrypoint(), 1)
            self.assertIn("Steg=" + expected_stage, error.getvalue())
            self.assertIn("kategori=format", error.getvalue())
            for secret in ("private-token", "https://", "Bearer", "secret=value"):
                self.assertNotIn(secret, error.getvalue())

    def test_guard_rejects_pr_context_before_network(self):
        with patch.dict(os.environ, {"GITHUB_REPOSITORY": m.REPO, "GITHUB_REF": "refs/pull/1/merge",
                                    "GITHUB_EVENT_NAME": "pull_request"}, clear=True), patch.object(m, "GitHub") as api:
            with self.assertRaises(m.Invalid):
                m.main()
            api.assert_not_called()


class CountingAPI(FakeAPI):
    """Several open main PRs; every GitHub call (request or page) is counted."""

    NUMBERS = (123, 124, 125, 126, 127, 128, 129, 130, 131, 132)

    def __init__(self):
        super().__init__()
        self.calls = []

    def request(self, path, method="GET", body=None, archive=False):
        self.calls.append((method, path))
        number = re.fullmatch(r"/pulls/(\d+)", path)
        if number and method == "GET":
            return dict(copy.deepcopy(PR), number=int(number.group(1)))
        return super().request(path, method, body, archive)

    def pages(self, path):
        self.calls.append(("PAGES", path))
        if path == "/pulls?state=open&base=main":
            return [{"number": n} for n in self.NUMBERS]
        if re.fullmatch(r"/issues/\d+/comments", path):
            return []
        raise AssertionError(path)

    def touched(self):
        return {int(n) for _, path in self.calls for n in re.findall(r"/(?:pulls|issues)/(\d+)", path)}


class EventScopeTests(unittest.TestCase):
    SOURCE_CALLS = 3  # latest_run, artifact list, artifact zip

    def setUp(self):
        import tempfile
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)

    def event_file(self, content):
        # Ett eget filnamn per anrop: fallen byggs innan de körs, och en delad fil skulle låta alla läsa det sista.
        self._n = getattr(self, "_n", 0) + 1
        path = Path(self.dir.name) / f"event-{self._n}.json"
        path.write_text(content if isinstance(content, str) else json.dumps(content))
        return str(path)

    def run_main(self, event_name, event_path=None):
        api = CountingAPI()
        env = {"GITHUB_REPOSITORY": m.REPO, "GITHUB_REF": "refs/heads/main",
               "GITHUB_EVENT_NAME": event_name, "ZEUS_REPORT_GITHUB_TOKEN": "test-token"}
        if event_path is not None:
            env["GITHUB_EVENT_PATH"] = event_path
        with patch.dict(os.environ, env, clear=True), patch.object(m, "GitHub", return_value=api), \
                patch.object(m.sys, "stdout", io.StringIO()):
            m.main()
        return api

    def pr_event(self, number=125, ref="main", **extra):
        return dict({"action": "synchronize",
                     "pull_request": {"number": number, "base": {"ref": ref}}}, **extra)

    def test_pull_request_target_reads_and_writes_only_its_own_pr(self):
        api = self.run_main("pull_request_target", self.event_file(self.pr_event()))
        self.assertEqual(api.touched(), {125})
        self.assertNotIn(("PAGES", "/pulls?state=open&base=main"), api.calls)
        self.assertEqual(api.writes, [("/issues/125/comments", "POST", api.writes[0][2])])

    def test_pull_request_target_call_budget(self):
        api = self.run_main("pull_request_target", self.event_file(self.pr_event()))
        # GET pull, comment page, source recheck, GET pull again, write.
        self.assertLessEqual(len(api.calls), self.SOURCE_CALLS + 6)
        self.assertEqual(len(api.calls), self.SOURCE_CALLS + 5)
        full = self.run_main("workflow_dispatch")
        self.assertEqual(len(full.calls), self.SOURCE_CALLS + 1 + 5 * len(CountingAPI.NUMBERS))

    def test_workflow_run_and_dispatch_still_cover_all_open_prs(self):
        for name in ("workflow_run", "workflow_dispatch"):
            with self.subTest(event=name):
                api = self.run_main(name, self.event_file(self.pr_event()))
                self.assertEqual(api.touched(), set(CountingAPI.NUMBERS))
                self.assertEqual(len(api.writes), len(CountingAPI.NUMBERS))

    def test_missing_or_broken_event_file_fails_closed_without_network(self):
        cases = [None, str(Path(self.dir.name) / "missing.json"), self.event_file("{not json"),
                 self.event_file('{"pull_request": {"number": 1}, "pull_request": {"number": 2}}'),
                 self.event_file([]), self.event_file({"action": "synchronize"}),
                 self.event_file(self.pr_event(number=0)), self.event_file(self.pr_event(number="125")),
                 self.event_file(self.pr_event(number=True)),
                 self.event_file({"pull_request": {"number": 125}}),
                 self.event_file(self.pr_event(ref="develop"))]
        for path in cases:
            with self.subTest(path=path):
                env = {"GITHUB_REPOSITORY": m.REPO, "GITHUB_REF": "refs/heads/main",
                       "GITHUB_EVENT_NAME": "pull_request_target", "ZEUS_REPORT_GITHUB_TOKEN": "t"}
                if path is not None:
                    env["GITHUB_EVENT_PATH"] = path
                error = io.StringIO()
                with patch.dict(os.environ, env, clear=True), patch.object(m, "GitHub") as api, \
                        patch.object(m.sys, "stderr", error):
                    self.assertEqual(m.entrypoint(), 1)
                api.assert_not_called()
                self.assertIn("Steg=handelse; kategori=kontroll.", error.getvalue())

    def test_title_or_body_edit_is_skipped_but_base_change_is_published(self):
        for changes in ({"title": {"from": "x"}}, {"body": {"from": "y"}}, {}):
            with self.subTest(changes=changes):
                path = self.event_file(self.pr_event(action="edited", changes=changes))
                with patch.dict(os.environ, {"GITHUB_REPOSITORY": m.REPO, "GITHUB_REF": "refs/heads/main",
                                             "GITHUB_EVENT_NAME": "pull_request_target",
                                             "GITHUB_EVENT_PATH": path}, clear=True), \
                        patch.object(m, "GitHub") as api, patch.object(m.sys, "stdout", io.StringIO()):
                    m.main()
                api.assert_not_called()
        changed = self.pr_event(action="edited", changes={"base": {"ref": {"from": "develop"}}})
        api = self.run_main("pull_request_target", self.event_file(changed))
        self.assertEqual(api.touched(), {125})
        self.assertEqual(len(api.writes), 1)

    def test_single_pr_keeps_target_ownership_and_recheck_guards(self):
        api = CountingAPI()
        api.request = lambda path, method="GET", body=None, archive=False: (
            dict(copy.deepcopy(PR), number=125, state="closed") if path == "/pulls/125"
            else CountingAPI.request(api, path, method, body, archive))
        self.assertEqual(m.publish(api, NOW, 125), 0)
        self.assertEqual(api.writes, [])
        api = FakeAPI()
        api.before_recheck = lambda a: a.pr["head"].update(sha="c" * 40)
        self.assertEqual(m.publish(api, NOW, 123), 0)
        self.assertEqual(api.writes, [])
        api = FakeAPI()
        api.comments = [{"id": 987, "body": m.MARKER + "\n<!-- source:43:1 -->\nnewer",
                         "user": {"id": 41898282, "type": "Bot", "login": "github-actions[bot]"}}]
        self.assertEqual(m.publish(api, NOW, 123), 0)
        self.assertEqual(api.writes, [])


class TransportTests(unittest.TestCase):
    def test_permission_diagnosis_uses_closed_labels_not_raw_headers(self):
        for header, expected in (("issues=write, pull_requests=write", "issues_and_pr_write"),
                                 ("pull_requests=write,issues=write", "issues_and_pr_write"),
                                 ("issues=write; pull_requests=write", "issues_or_pr_write"),
                                 ("PULL_REQUESTS=WRITE", "pr_write"), ("issues=write", "issues_write"),
                                 ("Authorization: private-token", "unknown"),
                                 ("pull_requests=write\r\nprivate-token", "unknown"),
                                 ("x" * 201, "unknown"), (None, "unknown"), (True, "unknown")):
            with self.subTest(header=header):
                self.assertEqual(m.HTTPFailure(403, header).permission_hint, expected)

    def test_actual_http_header_rule_is_emitted_without_other_headers_or_body(self):
        api = m.GitHub("private-token")
        class Opener:
            def open(self, req, timeout):
                raise urllib.error.HTTPError(req.full_url, 403, "private-message",
                    {"X-Accepted-GitHub-Permissions": "issues=write,pull_requests=write",
                     "Authorization": "private-header"}, io.BytesIO(b"private-response"))
        api.opener = Opener()
        error = io.StringIO()
        def denied(*_):
            m.stage("kommentarskrivning")
            api.request("/issues/123/comments", "POST", {"body": "report"})
        env = {"GITHUB_REPOSITORY": m.REPO, "GITHUB_REF": "refs/heads/main",
               "GITHUB_EVENT_NAME": "workflow_dispatch", "ZEUS_REPORT_GITHUB_TOKEN": "private-token"}
        with patch.dict(os.environ, env, clear=True), patch.object(m, "publish", side_effect=denied), \
                patch.object(m.sys, "stderr", error):
            self.assertEqual(m.entrypoint(), 1)
        self.assertIn("http_status=403; permission_hint=issues_and_pr_write", error.getvalue())
        for private in ("private-token", "private-message", "private-header", "private-response",
                        "Authorization", "X-Accepted", "issues=write", "https://"):
            self.assertNotIn(private, error.getvalue())

    def test_http_diagnosis_preserves_status_for_distinct_causes(self):
        for status in (400, 401, 403, 404, 409, 422, 429, 500, 503):
            with self.subTest(status=status):
                api = m.GitHub("private-token")
                class UnreadableBody(io.BytesIO):
                    def read(self, *_):
                        raise AssertionError("error response must not be read")
                class Opener:
                    def open(self, req, timeout):
                        raise urllib.error.HTTPError(req.full_url, status, "private-message",
                                                     {"Authorization": "private-header"}, UnreadableBody(b"private-body"))
                api.opener = Opener()
                with self.assertRaises(m.HTTPFailure) as caught:
                    api.request("/issues/123/comments", "POST", {"body": "report"})
                self.assertEqual(caught.exception.status, status)
                self.assertEqual(str(caught.exception), "GitHub-anropet misslyckades")

    def test_http_error_response_closes_without_read_before_failure_or_redirect(self):
        for status, archive, location in ((403, False, None),
                                          (302, True, 'https://results.blob.core.windows.net/artifact'),
                                          (302, True, 'https://untrusted.example/artifact')):
            with self.subTest(status=status, archive=archive, location=location):
                class ErrorBody(io.BytesIO):
                    def read(self, *_):
                        raise AssertionError('HTTP error body must not be read')
                body = ErrorBody(b'private-response')
                error = urllib.error.HTTPError('https://api.github.com/private', status,
                                                'private-message', {'Location': location}, body)
                class Response(io.BytesIO):
                    status = 200
                class Opener:
                    calls = 0
                    def open(inner, req, timeout):
                        inner.calls += 1
                        if inner.calls == 1:
                            raise error
                        self.assertTrue(body.closed, 'close redirect response before following it')
                        return Response(b'zip')
                api = m.GitHub('private-token')
                api.opener = Opener()
                if status == 403:
                    with self.assertRaises(m.HTTPFailure) as caught:
                        api.request('/issues/123/comments', 'POST', {'body': 'report'})
                    self.assertEqual(caught.exception.status, 403)
                elif 'untrusted' in location:
                    with self.assertRaises(m.Invalid):
                        api.request('/actions/artifacts/77/zip', archive=True)
                    self.assertEqual(api.opener.calls, 1)
                else:
                    self.assertEqual(api.request('/actions/artifacts/77/zip', archive=True), b'zip')
                self.assertTrue(body.closed)

    def test_malformed_http_status_never_enters_diagnostic_output(self):
        for status in (True, False, 200, 302, 399, 600, "403 private-token", None, float("nan")):
            with self.subTest(status=status):
                self.assertEqual(m.HTTPFailure(status).status, 0)

    def test_http_denial_reports_only_fixed_status_and_no_response_details(self):
        api = m.GitHub("test-private-token")
        class Opener:
            def open(self, req, timeout):
                raise urllib.error.HTTPError(req.full_url, 403, "Bearer private-token",
                                             {"Authorization": "secret"}, io.BytesIO(b"private-response"))
        api.opener = Opener()
        error = io.StringIO()
        env = {"GITHUB_REPOSITORY": m.REPO, "GITHUB_REF": "refs/heads/main",
               "GITHUB_EVENT_NAME": "workflow_dispatch", "ZEUS_REPORT_GITHUB_TOKEN": "test-token"}
        def write_denied(*_):
            m.stage("kommentarskrivning")
            return api.request("/issues/123/comments", "POST", {"body": "report"})
        with patch.dict(os.environ, env, clear=True), patch.object(m, "publish", side_effect=write_denied), \
                patch.object(m.sys, "stderr", error):
            self.assertEqual(m.entrypoint(), 1)
        self.assertIn("Steg=kommentarskrivning; kategori=http; http_status=403", error.getvalue())
        for secret in ("private-token", "private-response", "Bearer", "Authorization", "https://"):
            self.assertNotIn(secret, error.getvalue())

    def assert_checkout_hardened(self, text):
        # Inspect each actual step, not occurrences in comments or other steps.
        steps = list(re.finditer(r"^( +)- (?:uses|name):.*$", text, re.MULTILINE))
        checkouts = 0
        for index, step in enumerate(steps):
            if not re.fullmatch(r" +- uses: actions/checkout@[a-f0-9]{40}", step[0]):
                continue
            checkouts += 1
            block = text[step.start():steps[index + 1].start() if index + 1 < len(steps) else len(text)]
            indent = re.escape(step[1] + "    ")
            self.assertRegex(block, r"(?m)^" + indent + r"ref: \$\{\{ github\.sha \}\}$")
            self.assertRegex(block, r"(?m)^" + indent + r"persist-credentials: false$")
        self.assertGreater(checkouts, 0)
        self.assertEqual(checkouts, len(re.findall(r"^ +- uses: actions/checkout@", text, re.MULTILINE)))

    def test_token_is_stripped_on_artifact_redirect(self):
        api = m.GitHub("test-private-token")
        seen = []
        class Response(io.BytesIO):
            status = 200
        class Opener:
            def open(self, req, timeout):
                seen.append(req)
                if len(seen) == 1:
                    raise urllib.error.HTTPError(req.full_url, 302, "Found",
                                                 {"Location": "https://results.blob.core.windows.net/artifact?signed=yes"}, None)
                return Response(b"zip")
        api.opener = Opener()
        self.assertEqual(api.request("/actions/artifacts/77/zip", archive=True), b"zip")
        self.assertEqual(seen[0].get_header("Authorization"), "Bearer test-private-token")
        self.assertIsNone(seen[1].get_header("Authorization"))

    def test_rejects_untrusted_redirect_hosts_and_url_authority(self):
        for url in ("https://evil.example/zip", "http://results.blob.core.windows.net/zip",
                    "https://a.blob.core.windows.net@evil.example/zip",
                    "https://a.blob.core.windows.net:444/zip"):
            api = m.GitHub("test-token")
            class Opener:
                def open(self, req, timeout):
                    raise urllib.error.HTTPError(req.full_url, 302, "Found", {"Location": url}, None)
            api.opener = Opener()
            with self.subTest(url=url), self.assertRaises(m.Invalid):
                api.request("/actions/artifacts/77/zip", archive=True)

    def test_workflow_has_no_db_oidc_or_pr_checkout(self):
        text = (ROOT / ".github/workflows/zeus-pr-drift-report.yml").read_text()
        self.assertIn("pull_request_target:", text)
        self.assertIn("workflow_run:", text)
        self.assert_checkout_hardened(text)
        self.assertIn("issues: read", text)
        self.assertIn("actions: read", text)
        self.assertIn("pull-requests: write", text)
        block = re.search(r"(?ms)^permissions:\n(.*?)(?=^\S|\Z)", text).group(1)
        grants = re.findall(r"(?m)^  ([\w-]+): (\w+)$", block)
        self.assertEqual(sorted(grants), sorted({"contents": "read", "actions": "read",
                                                "pull-requests": "write", "issues": "read"}.items()))
        self.assertIn(forkvakt.villkor("github.repository == 'Carneteg/Project-Zeus' && github.ref == 'refs/heads/main'"),
                      text)
        for forbidden in ("secrets.", "id-token:", "actions: write", "contents: write", "pull_request.head", "github.event."):
            self.assertNotIn(forbidden, forkvakt.utan_vakt(text))

    def test_workflow_permission_boundary_rejects_extra_or_old_write_scopes(self):
        text = (ROOT / ".github/workflows/zeus-pr-drift-report.yml").read_text()
        expected = {"contents": "read", "actions": "read",
                    "pull-requests": "write", "issues": "read"}
        def check(candidate):
            block = re.search(r"(?ms)^permissions:\n(.*?)(?=^\S|\Z)", candidate)
            self.assertIsNotNone(block)
            grants = re.findall(r"(?m)^  ([\w-]+): (\w+)$", block.group(1))
            self.assertEqual(sorted(grants), sorted(expected.items()))
        check(text)
        for wrong in (
            text.replace("  issues: read", "  issues: write"),
            text.replace("  pull-requests: write", "  pull-requests: read"),
            text.replace("  contents: read", "  contents: write"),
            text.replace("  actions: read", "  actions: write"),
            text.replace("permissions:\n", "permissions:\n  id-token: write\n"),
            text.replace("permissions:\n", "permissions:\n  checks: write\n"),
        ):
            with self.subTest(candidate=wrong), self.assertRaises(AssertionError):
                check(wrong)

    def test_checkout_guard_rejects_removed_hardening_even_with_decoy_text(self):
        text = (ROOT / ".github/workflows/zeus-pr-drift-report.yml").read_text()
        for remove in ("          ref: ${{ github.sha }}\n", "          persist-credentials: false\n"):
            mutated = text.replace(remove, "") + "\n# " + remove.strip() + "\n"
            with self.subTest(remove=remove), self.assertRaises(AssertionError):
                self.assert_checkout_hardened(mutated)
        extra = text + "\n      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262\n"
        with self.assertRaises(AssertionError):
            self.assert_checkout_hardened(extra)


if __name__ == "__main__":
    unittest.main()

