from pathlib import Path
from unittest import mock
import json
import tempfile
import unittest

from cloud import utredning_las as u


class UtredningLas(unittest.TestCase):
    def test_only_explicit_pr_numbers_are_bound(self):
        self.assertEqual(u.pr_nummer("migration 261, PR #634 och merge-vakt #638"), [634, 638])
        self.assertEqual(u.pr_nummer("migration 261 och task 123"), [])

    def test_tracked_tree_is_read_only_and_secrets_are_hidden(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "docs").mkdir()
            (root / "docs" / "a.md").write_text("bevis", encoding="utf-8")
            (root / ".env").write_text("SECRET=x", encoding="utf-8")
            reader = u.UtredningLasare(
                root, tracked=["docs/a.md", ".env"], sha="a" * 40
            )
            listed = reader.lista()
            self.assertIn("docs/a.md", listed["paths"])
            self.assertNotIn(".env", listed["paths"])
            self.assertEqual(reader.las("docs/a.md")["content"], "bevis")
            self.assertFalse(reader.las("../.env")["success"])

    def test_pr_filtered_diff_and_checks_are_virtual_bound_evidence(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "README.md").write_text("x", encoding="utf-8")
            head = "b" * 40

            def request(_host, path, headers, _maximum, method="GET"):
                self.assertEqual(method, "GET")
                self.assertIn("Bearer test-token", headers["Authorization"])
                if path.endswith("/pulls/634"):
                    return 200, json.dumps({
                        "number": 634, "state": "closed", "merged": True,
                        "title": "test", "head": {"sha": head}, "base": {"sha": "c" * 40},
                        "user": {"login": "Carneteg"}, "changed_files": 3,
                        "merge_commit_sha": "d" * 40,
                    }).encode()
                if "/pulls/634/files" in path:
                    return 200, json.dumps([
                        {"filename": "cloud/a.py", "status": "modified", "additions": 1,
                         "deletions": 0, "patch": "@@ -1 +1 @@\n+x"},
                        {"filename": ".env.production", "status": "modified", "additions": 1,
                         "deletions": 0, "patch": "@@\n+SECRET=x"},
                        {"filename": "renamed.txt", "previous_filename": ".env.local",
                         "status": "renamed", "patch": "@@\n-SECRET=old\n+SECRET=new"},
                    ]).encode()
                if "/check-runs" in path:
                    return 200, json.dumps({"check_runs": [{
                        "name": "CI", "status": "completed", "conclusion": "success",
                    }]}).encode()
                if path.endswith("/status"):
                    return 200, json.dumps({
                        "statuses": [{"context": "CI", "state": "success"}]
                    }).encode()
                raise AssertionError(path)

            reader = u.UtredningLasare(
                root, "test-token", [634], request=request,
                tracked=["README.md"], sha="a" * 40,
            )
            paths = reader.lista("__bevis__/")["paths"]
            self.assertIn("__bevis__/pull_request_634.diff", paths)
            diff = reader.las("__bevis__/pull_request_634.diff")["content"]
            self.assertIn("diff --git a/cloud/a.py", diff)
            self.assertNotIn(".env.production", diff)
            self.assertNotIn("SECRET=x", diff)
            self.assertNotIn("SECRET=old", diff)
            self.assertNotIn("renamed.txt", diff)
            meta = json.loads(reader.las("__bevis__/pull_request_634.json")["content"])
            self.assertFalse(meta["diff_complete"])
            self.assertEqual(meta["filtered_files"], 2)
            self.assertFalse(meta["checks_complete"], "okänd sidräkning är inte komplett")
            checks = json.loads(
                reader.las("__bevis__/pull_request_634_checks.json")["content"]
            )
            self.assertEqual(checks["head_sha"], head)
            self.assertEqual(checks["checks"][0]["conclusion"], "success")

    def test_a_push_during_reading_cannot_label_new_diff_with_old_head(self):
        with tempfile.TemporaryDirectory() as d:
            old = {"number": 7, "head": {"sha": "b" * 40}, "base": {"sha": "c" * 40}}
            new = dict(old, head={"sha": "d" * 40})
            payloads = [old, [], {"check_runs": []}, {"statuses": []}, new]
            with mock.patch.object(u.UtredningLasare, "_get", side_effect=[
                json.dumps(p).encode() for p in payloads
            ]):
                with self.assertRaises(u.UtredningLasFel):
                    u.UtredningLasare(d, "token", [7], tracked=[], sha="a" * 40)

    def test_a_partial_diff_is_explicitly_incomplete(self):
        with tempfile.TemporaryDirectory() as d:
            meta = {"number": 7, "head": {"sha": "b" * 40},
                    "base": {"sha": "c" * 40}, "changed_files": 101}
            files = [{"filename": f"file{n}.txt", "patch": "+x"} for n in range(100)]
            payloads = [meta, files, {"check_runs": [], "total_count": 0},
                        {"statuses": [], "total_count": 0}, meta]
            with mock.patch.object(u.UtredningLasare, "_get", side_effect=[
                json.dumps(p).encode() for p in payloads
            ]):
                reader = u.UtredningLasare(d, "token", [7], tracked=[], sha="a" * 40)
            result = json.loads(reader.las("__bevis__/pull_request_7.json")["content"])
            self.assertFalse(result["diff_complete"])
            self.assertTrue(result["checks_complete"])

    def test_missing_check_permissions_do_not_hide_repo_and_diff(self):
        with tempfile.TemporaryDirectory() as d:
            meta = {"number": 7, "head": {"sha": "b" * 40},
                    "base": {"sha": "c" * 40}, "changed_files": 1}
            payloads = [
                json.dumps(meta).encode(),
                json.dumps([{"filename": "a.py", "patch": "+x"}]).encode(),
                u.UtredningLasFel("GitHub-beviset kunde inte läsas (403)"),
                json.dumps(meta).encode(),
            ]
            with mock.patch.object(u.UtredningLasare, "_get", side_effect=payloads):
                reader = u.UtredningLasare(d, "token", [7], tracked=[], sha="a" * 40)
            pr = json.loads(reader.las("__bevis__/pull_request_7.json")["content"])
            checks = json.loads(
                reader.las("__bevis__/pull_request_7_checks.json")["content"]
            )
            self.assertFalse(pr["checks_complete"])
            self.assertIn("minsta läsrättigheter", checks["availability"])
            self.assertIn("diff --git a/a.py", reader.las(
                "__bevis__/pull_request_7.diff"
            )["content"])

    def test_open_requests_read_permissions_only(self):
        seen = {}

        def token_factory(app_id, key, permissions):
            seen.update(app_id=app_id, key=key, permissions=permissions)
            return "token"

        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "README.md").write_text("x", encoding="utf-8")

            def request(_host, path, _headers, _maximum, method="GET"):
                head = "b" * 40
                if path.endswith("/pulls/7"):
                    return 200, json.dumps({
                        "number": 7, "head": {"sha": head}, "base": {"sha": "c" * 40},
                    }).encode()
                if "/pulls/7/files" in path:
                    return 200, b"[]"
                if "/check-runs" in path:
                    return 200, b'{"check_runs":[]}'
                if path.endswith("/status"):
                    return 200, b'{"statuses":[]}'
                raise AssertionError(path)

            with mock.patch.object(
                u.UtredningLasare, "_git",
                side_effect=["a" * 40, "README.md\0"],
            ):
                u.oppna(
                    "PR #7",
                    env={"ZEUS_BYGGARE_APP_ID": "1", "ZEUS_BYGGARE_APP_KEY": "key"},
                    root=root, request=request, token_factory=token_factory,
                )
        self.assertEqual(seen["permissions"], {
            "contents": "read", "pull_requests": "read", "metadata": "read",
        })


if __name__ == "__main__":
    unittest.main()
