import base64
import hashlib
import io
import json
from html.parser import HTMLParser
import os
import unittest
from unittest.mock import patch

from cloud.repo_aterbruk import ReuseError
from scripts import zeus_kalljamforelse as compare


BEFORE = "Introduktion\n\nGammalt råd.\n"
AFTER = "Introduktion\n\nNytt synligt råd.\n<script>alert(1)</script>\n"


class Tags(HTMLParser):
    def __init__(self):
        super().__init__()
        self.tags = []

    def handle_starttag(self, tag, attrs):
        self.tags.append((tag, dict(attrs)))


class SourceFixture:
    def __init__(self):
        self.base = f"/repos/{compare.REPO}"
        self.calls = []
        self.responses = {self.base: {"id": compare.REPO_ID, "full_name": compare.REPO, "private": False}}
        self.blobs = {}
        self.tree_ids = {compare.BEFORE: "1" * 40, compare.AFTER: "2" * 40}
        for ref, text, date in (
            (compare.BEFORE, BEFORE, "2026-11-07T15:19:36Z"),
            (compare.AFTER, AFTER, "2026-12-01T15:05:49Z"),
        ):
            raw = text.encode("utf-8")
            blob = hashlib.sha1(f"blob {len(raw)}\0".encode() + raw).hexdigest()
            self.blobs[ref] = blob
            self.responses[self.commit(ref)] = {
                "sha": ref, "commit": {"committer": {"date": date}, "tree": {"sha": self.tree_ids[ref]}},
            }
            self.responses[self.tree(ref)] = {
                "sha": self.tree_ids[ref], "truncated": False,
                "tree": [{"path": compare.DOCUMENT, "type": "blob", "mode": "100644", "sha": blob}],
            }
            self.responses[self.file(ref)] = {
                "path": compare.DOCUMENT, "type": "file", "encoding": "base64",
                "size": len(raw), "sha": blob, "content": base64.b64encode(raw).decode("ascii"),
            }

    def commit(self, ref):
        return f"{self.base}/commits/{ref}"

    def tree(self, ref):
        return f"{self.base}/git/trees/{self.tree_ids[ref]}?recursive=1"

    def file(self, ref):
        return f"{self.base}/contents/{compare.DOCUMENT}?ref={ref}"

    def get(self, path):
        self.calls.append(path)
        return (200, self.responses[path]) if path in self.responses else (404, None)

    def read(self):
        with patch.object(compare, "APPROVED_BLOBS", self.blobs):
            return compare.read_versions(self.get)


class Kalljamforelse(unittest.TestCase):
    def test_reads_only_the_two_approved_objects_and_displays_verifiable_sources(self):
        source = SourceFixture()
        left, right = source.read()
        self.assertEqual(len(source.calls), 7)
        self.assertCountEqual(source.calls, source.responses)
        self.assertEqual((left.text, right.text), (BEFORE, AFTER))
        self.assertEqual(right.sha256, hashlib.sha256(AFTER.encode()).hexdigest())

        page = compare.render(left, right)
        tags = Tags()
        tags.feed(page)
        self.assertEqual([attrs["href"] for t, attrs in tags.tags if t == "a"], [left.url, right.url])
        self.assertEqual([attrs["datetime"] for t, attrs in tags.tags if t == "time"], [left.date, right.date])
        self.assertFalse(any(t == "script" for t, _ in tags.tags))
        self.assertIn("-Gammalt råd.", page)
        self.assertIn("+Nytt synligt råd.", page)
        self.assertIn("&lt;script&gt;alert(1)&lt;/script&gt;", page)

    def test_command_writes_utf8_html_and_only_uses_github_get(self):
        source = SourceFixture()

        def request(host, path, headers, maximum, *, method):
            self.assertEqual((host, method), ("api.github.com", "GET"))
            self.assertEqual(headers["Authorization"], "Bearer fixture")
            status, data = source.get(path)
            return status, json.dumps(data).encode()

        output = io.BytesIO()
        with io.TextIOWrapper(output, encoding="ascii") as terminal:
            with patch.dict(os.environ, {"GITHUB_TOKEN": "fixture"}), patch.object(compare, "bounded_request", request):
                with patch.object(compare, "APPROVED_BLOBS", source.blobs), patch.object(compare.sys, "stdout", terminal):
                    self.assertEqual(compare.main(), 0)
            report = output.getvalue().decode("utf-8")
        self.assertIn("Källversioner", report)
        self.assertNotIn("Bearer fixture", report)
        self.assertCountEqual(source.calls, source.responses)

    def test_refuses_wrong_or_private_repo_before_reading_any_objects(self):
        for changed in ({"id": 123}, {"private": True}, {"full_name": "other/xstate"}):
            with self.subTest(changed=changed):
                source = SourceFixture()
                source.responses[source.base].update(changed)
                with self.assertRaisesRegex(ReuseError, "repository_mismatch"):
                    source.read()
                self.assertEqual(source.calls, [source.base])

    def test_refuses_other_tree_before_reading_document(self):
        source = SourceFixture()
        source.responses[source.tree(compare.AFTER)]["sha"] = source.tree_ids[compare.BEFORE]
        with self.assertRaisesRegex(ReuseError, "tree_mismatch"):
            source.read()
        self.assertNotIn(source.file(compare.AFTER), source.calls)

    def test_refuses_replaced_object_before_reading_document(self):
        source = SourceFixture()
        source.responses[source.tree(compare.AFTER)]["tree"][0]["sha"] = "0" * 40
        with self.assertRaisesRegex(ReuseError, "document_version_mismatch"):
            source.read()
        self.assertNotIn(source.file(compare.AFTER), source.calls)

    def test_refuses_modified_bytes_missing_date_and_access_denied(self):
        for problem, expected in (("modified", "file_mismatch"), ("date", "invalid_commit_date"), ("denied", "read_failed")):
            with self.subTest(problem=problem):
                source = SourceFixture()
                if problem == "modified":
                    source.responses[source.file(compare.AFTER)]["content"] = base64.b64encode(b"modified").decode("ascii")
                elif problem == "date":
                    source.responses[source.commit(compare.AFTER)]["commit"]["committer"]["date"] = None
                else:
                    del source.responses[source.file(compare.AFTER)]
                with self.assertRaisesRegex(ReuseError, expected):
                    source.read()

    def test_same_content_has_no_diff(self):
        left, _ = SourceFixture().read()
        self.assertIn("Dokumentet har samma innehåll", compare.render(left, left))


if __name__ == "__main__":
    unittest.main()
