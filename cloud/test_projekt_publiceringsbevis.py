from contextlib import redirect_stdout
from copy import deepcopy
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

from cloud import projekt_publiceringsbevis as proof
from cloud.publish_flow import PublicationPending
from scripts import projekt_publiceringsbevis as cli


REPO = "zeus-projekt/fixturesajt"
REPO_ID = 172345
BASE, A, B, HEAD1, HEAD2 = (letter * 40 for letter in "abcde")
ORDERS = [
    {"order_id": "00000000-0000-4000-8000-000000000033", "pr_nummer": 9,
     "head_sha": HEAD2, "last_commit": A, "mergad_sha": B},
    {"order_id": "00000000-0000-4000-8000-000000000032", "pr_nummer": 8,
     "head_sha": HEAD1, "last_commit": BASE, "mergad_sha": A},
]
PREFIX = f"/repos/{REPO}"


class GithubFixture:
    def __init__(self):
        self.rows = {PREFIX: {"id": REPO_ID, "full_name": REPO, "fork": False, "default_branch": "main"}}
        self.requests = []
        for o in ORDERS:
            self.rows[f'{PREFIX}/pulls/{o["pr_nummer"]}'] = {
                "number": o["pr_nummer"], "merged": True, "merge_commit_sha": o["mergad_sha"],
                "base": {"repo": {"id": REPO_ID}, "ref": "main"},
                "head": {"repo": {"id": REPO_ID}, "sha": o["head_sha"]},
            }
            self.rows[f'{PREFIX}/commits/{o["mergad_sha"]}'] = {
                "sha": o["mergad_sha"], "parents": [{"sha": o["last_commit"]}],
            }

    def get(self, host, path, headers, limit, *, method):
        self.requests.append((host, path, headers, limit, method))
        return 200, json.dumps(self.rows[path])


class TestPubliceringsbevis(unittest.TestCase):
    def setUp(self):
        self.gh = GithubFixture()
        self.token_factory = Mock(return_value="local-fixture")
        self.opts = {"app_id": "1", "app_key": "local-fixture",
                     "token_factory": self.token_factory, "request": self.gh.get}

    def assert_rejected(self, reason, receipts=ORDERS, sha=B, repo=REPO):
        with self.assertRaisesRegex(proof.PublicationError, f"^{reason}$"):
            proof.observe(repo, REPO_ID, receipts, sha, **self.opts)

    def test_orders_reconstructed_from_actual_linear_merge_chain(self):
        result = proof.observe(REPO, REPO_ID, ORDERS, B, **self.opts)

        self.assertEqual((result.repo_id, result.base_sha, result.released_sha), (str(REPO_ID), BASE, B))
        self.assertEqual([o.pr for o in result.orders], [8, 9])
        self.assertEqual([x[1] for x in self.gh.requests],
                         [PREFIX, PREFIX + "/pulls/8", PREFIX + "/commits/" + A,
                          PREFIX + "/pulls/9", PREFIX + "/commits/" + B])
        self.assertTrue(all(x[0] == "api.github.com" and x[4] == "GET" for x in self.gh.requests))
        self.assertEqual(self.token_factory.call_args.kwargs["permissions"],
                         {"contents": "read", "metadata": "read", "pull_requests": "read"})
        self.assertEqual(self.token_factory.call_args.kwargs["repositories"], ["fixturesajt"])

    def test_stale_terminal_sha_rejected_before_credentials(self):
        self.assert_rejected("release_not_terminal_merge", sha=A)
        self.token_factory.assert_not_called()
        self.assertEqual(self.gh.requests, [])

    def test_branching_or_duplicated_snapshot_does_not_read_github(self):
        bad = deepcopy(ORDERS)
        bad[0]["last_commit"] = bad[1]["last_commit"]
        self.assert_rejected("invalid_receipts", receipts=bad)
        self.assert_rejected("invalid_receipts", receipts=[ORDERS[0], ORDERS[0]])
        self.token_factory.assert_not_called()

    def test_registered_github_repository_identity_is_required(self):
        self.gh.rows[PREFIX]["id"] = REPO_ID + 1
        self.assert_rejected("repository_binding_changed")
        self.assertEqual(len(self.gh.requests), 1)

    def test_actual_head_pr_merge_base_or_fork_can_each_refuse(self):
        for key, value in (("sha", HEAD2), ("repo", {"id": REPO_ID + 1})):
            with self.subTest(key=key):
                self.gh = GithubFixture()
                self.opts["request"] = self.gh.get
                self.gh.rows[PREFIX + "/pulls/8"]["head"][key] = value
                self.assert_rejected("pull_request_binding_changed")
        self.gh = GithubFixture()
        self.opts["request"] = self.gh.get
        self.gh.rows[PREFIX + "/pulls/8"]["merge_commit_sha"] = B
        self.assert_rejected("pull_request_binding_changed")
        self.gh = GithubFixture()
        self.opts["request"] = self.gh.get
        self.gh.rows[PREFIX + "/pulls/8"]["base"]["ref"] = "topic"
        self.assert_rejected("pull_request_binding_changed")

    def test_a_real_commit_on_wrong_ancestry_cannot_prove_publication(self):
        self.gh.rows[PREFIX + "/commits/" + A]["parents"] = [{"sha": HEAD2}]
        self.assert_rejected("commit_parent_binding_changed")

    def test_standard_merge_cannot_be_substituted_for_v5_squash(self):
        self.gh.rows[PREFIX + "/commits/" + A]["parents"] = [
            {"sha": BASE}, {"sha": HEAD1},
        ]
        self.assert_rejected("commit_parent_binding_changed")

    def test_cli_makes_no_product_attestation(self):
        with tempfile.TemporaryDirectory() as working:
            fixture = Path(working) / "case.json"
            fixture.write_text(json.dumps({"repo": REPO, "repo_id": str(REPO_ID),
                                           "slutlig_mergad_sha": B, "orderkvitton": ORDERS,
                                           "saknade_orderkvitton": []}), encoding="utf-8")
            output = io.StringIO()

            def observed(*args, **_kwargs):
                return proof.observe(*args, **self.opts)

            with redirect_stdout(output):
                exit_code = cli.main(["--underlag", str(fixture)], env={}, observe=observed)

            value = json.loads(output.getvalue())
            self.assertEqual(exit_code, 0)
            self.assertEqual(value["code"], "publication_chain_observed")
            self.assertIs(value["project_requirements_verified"], False)

    def test_rejects_internal_zeus_repo_before_credentials(self):
        self.assert_rejected("invalid_project_repo", repo="Carneteg/project-zeus")
        self.token_factory.assert_not_called()

    def test_transport_failure_returns_inconclusive_cli_receipt(self):
        with tempfile.TemporaryDirectory() as working:
            case = Path(working) / "case.json"
            case.write_text(json.dumps({"repo": REPO, "repo_id": REPO_ID, "orderkvitton": ORDERS,
                                        "slutlig_mergad_sha": B, "saknade_orderkvitton": []}))
            output = io.StringIO()

            def observe(*args, **kwargs):
                return proof.observe(*args, **kwargs, token_factory=self.token_factory)

            with patch("cloud.preview_http.public_addresses", side_effect=PublicationPending("DNS unavailable")), \
                    redirect_stdout(output):
                status = cli.main(["--underlag", str(case)], env={}, observe=observe)

        self.assertEqual(status, 1)
        self.assertEqual(json.loads(output.getvalue()), {
            "code": "github_read_inconclusive", "project_requirements_verified": False,
        })


if __name__ == "__main__":
    unittest.main()
