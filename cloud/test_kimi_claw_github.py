import copy
import json
import os
import random
import unittest
from unittest import mock

import kimi_claw_adapter as pilot
import kimi_claw_github as github


TOKEN = "github-test-token-" + "x" * 24
BASE = "a" * 40
HEAD = "b" * 40
PR_NUMBER = 321
ALLOWED = ("docs/cloud/kimi-claw-live-result.md",)


def task(**changes):
    values = dict(
        task_id="kimi-task-1",
        workspace_id="zeus-private",
        goal="write the isolated pilot artifact",
        base_sha=BASE,
        allowed_paths=ALLOWED,
        budget_sek=0,
    )
    values.update(changes)
    return pilot.PilotTask(**values)


def pr_data(**changes):
    value = {
        "number": PR_NUMBER,
        "html_url": f"https://github.com/Carneteg/Project-Zeus/pull/{PR_NUMBER}",
        "state": "open",
        "draft": True,
        "merged": False,
        "merged_at": None,
        "base": {"sha": BASE},
        "head": {
            "sha": HEAD,
            "repo": {"full_name": "Carneteg/Project-Zeus"},
        },
        "changed_files": 1,
    }
    value.update(changes)
    return value


class Headers:
    def __init__(self, values):
        self.values = {}
        for key, value in values.items():
            self.values[key.lower()] = value if isinstance(value, list) else [value]

    def get(self, name, default=None):
        values = self.values.get(name.lower())
        return default if values is None else values[0]

    def get_all(self, name):
        return self.values.get(name.lower())


class Response:
    def __init__(self, value=None, *, status=200, raw=None, headers=None):
        self.status = status
        self.raw = json.dumps(value, separators=(",", ":")).encode() if raw is None else raw
        defaults = {
            "Content-Type": "application/json; charset=utf-8",
            "Content-Length": str(len(self.raw)),
        }
        if headers is not None:
            defaults = headers
        self.headers = Headers(defaults)

    def read(self, size=-1):
        return self.raw if size < 0 else self.raw[:size]


class Connection:
    def __init__(self, factory, response):
        self.factory = factory
        self.response = response
        self.closed = False

    def request(self, method, path, body=None, headers=None):
        self.factory.requests.append((method, path, body, dict(headers or {})))

    def getresponse(self):
        return self.response

    def close(self):
        self.closed = True


class Factory:
    def __init__(self, responses):
        self.responses = list(responses)
        self.calls = []
        self.requests = []
        self.connections = []

    def __call__(self, host, port, *, timeout, context):
        self.calls.append((host, port, timeout, context))
        if not self.responses:
            raise AssertionError("unexpected request")
        connection = Connection(self, self.responses.pop(0))
        self.connections.append(connection)
        return connection


def factory_for(metadata=None, files=None, second=None):
    metadata = pr_data() if metadata is None else metadata
    files = [{"filename": ALLOWED[0], "status": "added"}] if files is None else files
    second = copy.deepcopy(metadata) if second is None else second
    return Factory([Response(metadata), Response(files), Response(second)])


class KimiClawGitHubTests(unittest.TestCase):
    def fetch(self, *, factory=None, value=None, **changes):
        chosen_factory = factory or factory_for()
        arguments = dict(
            task=task() if value is None else value,
            pr_number=PR_NUMBER,
            expected_head_sha=HEAD,
            token=TOKEN,
        )
        arguments.update(changes)
        with mock.patch.object(github, "_CONNECTION_FACTORY", chosen_factory):
            return github.fetch_restart_snapshot(**arguments)

    def test_returns_exact_restart_snapshot(self):
        snapshot = self.fetch()
        self.assertEqual(set(snapshot), pilot.RECONCILIATION_FIELDS)
        self.assertEqual(snapshot["repository"], "Carneteg/Project-Zeus")
        self.assertEqual(snapshot["base_sha"], BASE)
        self.assertEqual(snapshot["commit_sha"], HEAD)
        self.assertEqual(snapshot["changed_paths"], list(ALLOWED))
        self.assertRegex(snapshot["request_sha256"], r"^[0-9a-f]{64}$")
        self.assertNotIn(TOKEN, json.dumps(snapshot))

    def test_fixed_origin_get_headers_and_no_proxy(self):
        factory = factory_for()
        with mock.patch.dict(os.environ, {"HTTPS_PROXY": "http://attacker.invalid"}), \
                mock.patch("urllib.request.build_opener",
                           side_effect=AssertionError("proxy path used")):
            self.fetch(factory=factory)
        self.assertEqual(len(factory.requests), 3)
        expected_paths = [
            f"/repos/Carneteg/Project-Zeus/pulls/{PR_NUMBER}",
            f"/repos/Carneteg/Project-Zeus/pulls/{PR_NUMBER}/files?per_page=100&page=1",
            f"/repos/Carneteg/Project-Zeus/pulls/{PR_NUMBER}",
        ]
        for request, expected_path in zip(factory.requests, expected_paths):
            method, path, body, headers = request
            self.assertEqual((method, path, body), ("GET", expected_path, None))
            self.assertEqual(headers["Host"], "api.github.com")
            self.assertEqual(headers["Authorization"], "Bearer " + TOKEN)
            self.assertEqual(headers["X-GitHub-Api-Version"], "2026-03-10")
            self.assertNotIn(TOKEN, path)
        for host, port, timeout, _context in factory.calls:
            self.assertEqual((host, port, timeout), ("api.github.com", 443, 10))
        self.assertTrue(all(connection.closed for connection in factory.connections))

    def test_redirect_and_all_non_200_statuses_fail_without_retry(self):
        for status in (201, 301, 302, 307, 401, 403, 404, 429, 500):
            factory = Factory([Response({}, status=status)])
            with self.subTest(status=status), self.assertRaisesRegex(
                    github.KimiClawGitHubError, "read rejected") as caught:
                self.fetch(factory=factory)
            self.assertEqual(len(factory.requests), 1)
            self.assertNotIn(TOKEN, str(caught.exception))

    def test_token_is_explicit_validated_and_redacted(self):
        for bad in (None, "", "short", "x" * 19, "x" * 256,
                    "x" * 20 + "\n", "x" * 20 + " "):
            with self.subTest(token=bad), self.assertRaisesRegex(
                    github.KimiClawGitHubError, "credential") as caught:
                self.fetch(token=bad, factory=Factory([]))
            if bad:
                self.assertNotIn(str(bad), str(caught.exception))

    def test_canonical_open_draft_unmerged_exact_identity_required(self):
        variants = (
            {"number": PR_NUMBER + 1},
            {"html_url": f"https://github.com/Carneteg/Project-Zeus/pull/{PR_NUMBER}/"},
            {"html_url": f"http://github.com/Carneteg/Project-Zeus/pull/{PR_NUMBER}"},
            {"state": "closed"},
            {"draft": False},
            {"merged": True},
            {"merged_at": "2026-10-24T00:00:00Z"},
            {"base": {"sha": "c" * 40}},
            {"head": {"sha": "c" * 40, "repo": {"full_name": "Carneteg/Project-Zeus"}}},
            {"head": {"sha": HEAD, "repo": {"full_name": "Other/Repo"}}},
            {"changed_files": True},
            {"changed_files": 0},
        )
        for changes in variants:
            metadata = pr_data(**changes)
            with self.subTest(changes=changes), self.assertRaises(
                    github.KimiClawGitHubError):
                self.fetch(factory=factory_for(metadata=metadata))

    def test_head_race_is_detected_after_files_read(self):
        second = pr_data(head={
            "sha": "c" * 40,
            "repo": {"full_name": "Carneteg/Project-Zeus"},
        })
        with self.assertRaises(github.KimiClawGitHubError):
            self.fetch(factory=factory_for(second=second))

    def test_exact_paths_no_duplicates_or_extra_files(self):
        cases = (
            ([{"filename": "README.md", "status": "added"}], task()),
            ([{"filename": ALLOWED[0], "status": "added"},
              {"filename": "README.md", "status": "added"}],
             task(allowed_paths=(ALLOWED[0], "other.md"))),
            ([{"filename": ALLOWED[0], "status": "added"},
              {"filename": ALLOWED[0], "status": "added"}],
             task(allowed_paths=(ALLOWED[0], "other.md"))),
            ([{"filename": 7, "status": "added"}], task()),
            ([{}], task()),
        )
        for files, value in cases:
            metadata = pr_data(changed_files=len(files))
            with self.subTest(files=files), self.assertRaises(
                    github.KimiClawGitHubError):
                self.fetch(value=value, factory=factory_for(metadata=metadata, files=files))

    def test_only_unambiguous_added_files_can_materialize(self):
        rejected = (
            {"filename": ALLOWED[0]},
            {"filename": ALLOWED[0], "status": None},
            {"filename": ALLOWED[0], "status": 7},
            {"filename": ALLOWED[0], "status": "removed"},
            {"filename": ALLOWED[0], "status": "modified"},
            {"filename": ALLOWED[0], "status": "renamed",
             "previous_filename": "docs/cloud/old.md"},
            {"filename": ALLOWED[0], "status": "copied"},
            {"filename": ALLOWED[0], "status": "added",
             "previous_filename": "docs/cloud/old.md"},
        )
        for item in rejected:
            factory = factory_for(files=[item])
            with self.subTest(item=item), mock.patch.object(
                    github, "_CONNECTION_FACTORY", factory), mock.patch.object(
                    pilot, "dispatch",
                    side_effect=AssertionError("dispatch called")) as dispatch, \
                    self.assertRaisesRegex(
                        github.KimiClawGitHubError, "file metadata rejected"):
                github.reconcile_restart_from_github(
                    task(), attempt_ordinal=2, pr_number=PR_NUMBER,
                    expected_head_sha=HEAD, token=TOKEN,
                )
            dispatch.assert_not_called()

    def test_bounded_two_page_pagination(self):
        paths = tuple(f"docs/cloud/result-{index:03d}.md" for index in range(101))
        metadata = pr_data(changed_files=101)
        first = [{"filename": path, "status": "added"} for path in paths[:100]]
        second_files = [{"filename": paths[100], "status": "added"}]
        factory = Factory([
            Response(metadata), Response(first), Response(second_files),
            Response(copy.deepcopy(metadata)),
        ])
        snapshot = self.fetch(value=task(allowed_paths=paths), factory=factory)
        self.assertEqual(snapshot["changed_paths"], list(paths))
        self.assertIn("page=2", factory.requests[2][1])

    def test_max_files_and_page_cardinality_fail_closed(self):
        with self.assertRaises(github.KimiClawGitHubError):
            self.fetch(factory=Factory([Response(pr_data(changed_files=201))]))
        metadata = pr_data(changed_files=2)
        with self.assertRaisesRegex(github.KimiClawGitHubError, "pagination"):
            self.fetch(
                value=task(allowed_paths=(ALLOWED[0], "README.md")),
                factory=Factory([
                    Response(metadata),
                    Response([{"filename": ALLOWED[0], "status": "added"}]),
                ]),
            )

    def test_malformed_json_type_and_bounded_response_fail_closed(self):
        responses = (
            Response(raw=b"{"),
            Response([]),
            Response(raw=b"x" * (github.MAX_RESPONSE_BYTES + 1)),
            Response({}, headers={"Content-Type": "text/html", "Content-Length": "2"}),
            Response({}, headers={"Content-Type": "application/json", "Content-Length": "NaN"}),
            Response({}, headers={
                "Content-Type": "application/json",
                "Content-Length": "2",
                "Transfer-Encoding": "chunked",
            }),
            Response({}, headers={
                "Content-Type": "application/json",
                "Content-Encoding": "gzip",
                "Content-Length": "2",
            }),
            Response({}, headers={"Content-Type": "application/json", "Content-Length": "999"}),
        )
        for response in responses:
            with self.subTest(headers=response.headers.values), self.assertRaises(
                    github.KimiClawGitHubError):
                self.fetch(factory=Factory([response]))

    def test_connection_failures_are_redacted(self):
        class Failed:
            def __call__(self, *_args, **_kwargs):
                raise OSError(TOKEN)
        with self.assertRaisesRegex(github.KimiClawGitHubError, "transport failed") as caught:
            self.fetch(factory=Failed())
        self.assertNotIn(TOKEN, str(caught.exception))

    def test_retry_wrapper_is_terminal_and_never_dispatches(self):
        factory = factory_for()
        with mock.patch.object(pilot, "dispatch",
                               side_effect=AssertionError("dispatch called")) as dispatch, \
                mock.patch.object(github, "_CONNECTION_FACTORY", factory):
            decision = github.reconcile_restart_from_github(
                task(), attempt_ordinal=2, pr_number=PR_NUMBER,
                expected_head_sha=HEAD, token=TOKEN,
            )
        dispatch.assert_not_called()
        self.assertEqual(decision.status, "already_materialized_no_dispatch")
        self.assertIs(decision.dispatch_allowed, False)

    def test_non_retry_wrapper_starts_no_github_request(self):
        for ordinal in (True, False, -1, 0, 1, 2.0, "2"):
            factory = Factory([])
            with self.subTest(ordinal=ordinal), self.assertRaisesRegex(
                    github.KimiClawGitHubError, "retry ordinal"):
                github.reconcile_restart_from_github(
                    task(), attempt_ordinal=ordinal, pr_number=PR_NUMBER,
                    expected_head_sha=HEAD, token=TOKEN,
                )
            self.assertEqual(factory.requests, [])

    def test_invalid_public_inputs_start_no_connection(self):
        cases = (
            {"pr_number": True},
            {"pr_number": 0},
            {"expected_head_sha": "short"},
            {"timeout_seconds": True},
            {"timeout_seconds": 0},
            {"timeout_seconds": 31},
            {"timeout_seconds": float("nan")},
        )
        for changes in cases:
            factory = Factory([])
            with self.subTest(changes=changes), self.assertRaises(
                    github.KimiClawGitHubError):
                self.fetch(factory=factory, **changes)
            self.assertEqual(factory.requests, [])

    def test_deterministic_adversarial_metadata_fuzz(self):
        rng = random.Random(20261024)
        fields = [
            "number", "html_url", "state", "draft", "merged", "merged_at",
            "base", "head", "changed_files",
        ]
        corruptions = [
            None, True, False, 0, -1, 3.14, "", [], {}, "attacker",
        ]
        accepted = 0
        for iteration in range(80):
            field = rng.choice(fields)
            value = rng.choice(corruptions)
            metadata = pr_data()
            metadata[field] = value
            try:
                self.fetch(factory=Factory([Response(metadata)]))
            except github.KimiClawGitHubError:
                continue
            accepted += 1
        self.assertEqual(accepted, 0)


if __name__ == "__main__":
    unittest.main()
