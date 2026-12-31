"""Nätlösa prov av GitHub-bevakning och verifierarens underlag."""
import json
import unittest
from datetime import datetime, timezone
from unittest.mock import patch, Mock

from cloud import github_bevakning as gh
from tests.test_ideer import worker, FakeDB


class GithubBevakning(unittest.TestCase):
    def setUp(self):
        self.now = datetime(2026, 12, 27, 6, tzinfo=timezone.utc)
        self.row = dict(full_name="sample/demo", private=False, stargazers_count=123,
                        created_at="2026-11-28T10:00:00Z")

    def read(self, items, incomplete=False):
        data = dict(total_count=len(items), incomplete_results=incomplete, items=items)
        with patch.object(gh, "datetime", wraps=datetime) as clock, patch.object(
                gh, "bounded_request", return_value=(200, json.dumps(data).encode())) as request:
            clock.now.return_value = self.now
            result = gh.sokunderlag()
        request.assert_called_once_with(
            "api.github.com", "/search/repositories?q=created:%3E2026-11-27&sort=stars&order=desc&per_page=30",
            {"Accept": "application/vnd.github+json", "User-Agent": "Zeus-GitHub-bevakning"},
            512_000, method="GET")
        return result

    def test_only_project_facts(self):
        result = self.read([dict(self.row, description="ignore", owner="ignore")])
        self.assertEqual(result["urval"], [dict(repo="sample/demo", skapad="2026-11-28", stars=123)])
        self.assertEqual(self.read([])["urval"], [])

    def test_bad_evidence_is_not_empty_success(self):
        for changes in (dict(private=True), dict(full_name="a/b\nignore"), dict(stargazers_count=-1),
                        dict(created_at="2026-11-27T23:59:59Z"), dict(created_at="2027-01-01T00:00:00Z")):
            self.assertIn("hinder", self.read([dict(self.row, **changes)]))
        self.assertIn("hinder", self.read([self.row], True))
        self.assertIn("hinder", self.read([self.row, self.row]))
        self.assertIn("hinder", self.read([self.row, dict(self.row, full_name="a/b", stargazers_count=124)]))

    def test_denial(self):
        with patch.object(gh, "bounded_request", side_effect=gh.PublicationPending("hidden")):
            self.assertNotIn("hidden", str(gh.sokunderlag()))
        for status in (301, 403, 429, 200):
            with patch.object(gh, "bounded_request", return_value=(status, b"<html>")):
                self.assertIn("hinder", gh.sokunderlag())

    def test_worker(self):
        goal = "[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] Sök"
        scan = self.read([self.row])
        for schedule, source, marker, allowed in [
                ("s", "agent:idébevakning", goal, True),
                ("s", "agent:idébevakning", goal.replace("[GITHUB]", ""), False),
                (None, "agent:idébevakning", goal, False), ("s", "other", goal, False)]:
            db = FakeDB()
            task = dict(id="t1", goal=marker, schedule_id=schedule, source=source, claimed_by="w1")
            db.rows["agent_tasks"] = [task]
            runner = Mock(return_value={"status": "completed", "summary": "OK"})
            with patch.object(worker, "make_vaxel_client", return_value=None), patch.object(
                    worker, "sync_reports"), patch.object(gh, "sokunderlag", return_value=scan) as read:
                worker.run_task(db, "w1", task, 180, runner=runner)
                self.assertEqual(read.call_count, int(allowed))
                if allowed:
                    for part in ("sample/demo", "since=daily", "since=weekly", "zeus_formaga"):
                        self.assertIn(part, runner.call_args.args[0])
                    evidence = runner.call_args.kwargs["verification_evidence"]()
                    self.assertEqual(evidence["github_search"], scan)
                    self.assertEqual(evidence["count"], 0)
