from contextlib import redirect_stdout
from copy import deepcopy
import io
import json
from pathlib import Path
import subprocess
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
    def __init__(self, orders=ORDERS):
        self.rows = {PREFIX: {"id": REPO_ID, "full_name": REPO, "fork": False, "default_branch": "main"}}
        self.requests = []
        for o in orders:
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
            self.assertEqual(set(value), {"code", "observation", "project_requirements_verified"})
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


class TestCodeReviewInput(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        working = tempfile.TemporaryDirectory()
        cls.addClassCleanup(working.cleanup)
        cls.repo = Path(working.name)
        cls.git("init", "-q", "--object-format=sha1")
        (cls.repo / "src").mkdir()
        for name, value in {"src/file.txt": "base", "src/revert.txt": "keep", "src.md": "before src/ in Git",
                            "rename.txt": "move exactly", "script.sh": "fixture", "gone.txt": "gone"}.items():
            (cls.repo / name).write_text(value, encoding="utf-8")
        cls.base = cls.commit("base")
        (cls.repo / "src/file.txt").write_text("intermediate", encoding="utf-8")
        (cls.repo / "src/revert.txt").write_text("temporarily different", encoding="utf-8")
        (cls.repo / "temp.bin").write_bytes(b"\0temporary")
        (cls.repo / "rename.txt").rename(cls.repo / "new-name.txt")
        (cls.repo / "script.sh").chmod(0o755)
        (cls.repo / "sökväg").symlink_to("src/file.txt")
        (cls.repo / "gone.txt").unlink()
        cls.first = cls.commit("first order")
        (cls.repo / "src/file.txt").write_text("release", encoding="utf-8")
        (cls.repo / "src/revert.txt").write_text("keep", encoding="utf-8")
        (cls.repo / "temp.bin").unlink()
        cls.release = cls.commit("second order")
        cls.reset_release = cls.git("commit-tree", cls.tree_sha(cls.base), "-p", cls.first,
                                    "-m", "return to original tree").decode().strip()

    @classmethod
    def git(cls, *args):
        return subprocess.run(["git", "-C", str(cls.repo), "-c", "user.name=Local fixture",
                               "-c", "user.email=fixture@example.invalid", "-c", "core.fileMode=true", *args], check=True,
                              capture_output=True).stdout

    @classmethod
    def commit(cls, title):
        cls.git("add", "--all")
        cls.git("-c", "core.hooksPath=/dev/null", "commit", "-qm", title)
        return cls.git("rev-parse", "HEAD").decode().strip()

    @classmethod
    def tree_sha(cls, ref):
        return cls.git("rev-parse", f"{ref}^{{tree}}").decode().strip()

    @classmethod
    def blob_sha(cls, ref, path):
        return cls.git("rev-parse", f"{ref}:{path}").decode().strip()

    @classmethod
    def github_tree(cls, ref):
        rows = []
        for record in cls.git("ls-tree", "-rtz", ref).split(b"\0"):
            if record:
                metadata, path = record.split(b"\t", 1)
                mode, kind, sha = metadata.decode().split()
                rows.append({"path": path.decode(), "mode": mode, "type": kind, "sha": sha})
        return {"sha": cls.tree_sha(ref), "tree": rows, "truncated": False}

    def setUp(self):
        self.setup_release(self.release)

    def setup_release(self, release):
        self.revisions = release
        self.orders = [ORDERS[0] | {"last_commit": self.first, "mergad_sha": release},
                       ORDERS[1] | {"last_commit": self.base, "mergad_sha": self.first}]
        self.gh = GithubFixture(self.orders)
        self.token_factory = Mock(return_value="local-fixture")
        commits = []
        for sha in (self.base, self.first, release):
            tree = self.github_tree(sha)
            commit = self.gh.rows.setdefault(f"{PREFIX}/commits/{sha}", {"sha": sha})
            commit["commit"] = {"tree": {"sha": tree["sha"]}}
            self.gh.rows[f'{PREFIX}/git/trees/{tree["sha"]}?recursive=1'] = tree
            commits.append(deepcopy(commit))
        self.comparison_path = f"{PREFIX}/compare/{self.base}...{release}?per_page=100&page=1"
        files = [] if release == self.reset_release else [
            {"filename": "new-name.txt", "previous_filename": "rename.txt", "status": "renamed",
             "sha": self.blob_sha(release, "new-name.txt")},
            {"filename": "gone.txt", "status": "removed", "sha": self.blob_sha(self.base, "gone.txt")},
            {"filename": "script.sh", "status": "modified", "sha": self.blob_sha(release, "script.sh")},
            {"filename": "src/file.txt", "status": "modified", "sha": self.blob_sha(release, "src/file.txt")},
            {"filename": "sökväg", "status": "added", "sha": self.blob_sha(release, "sökväg")},
        ]
        self.comparison = {"base_commit": commits[0], "merge_base_commit": deepcopy(commits[0]), "status": "ahead",
                           "behind_by": 0, "ahead_by": 2, "total_commits": 2, "commits": commits[1:], "files": files}
        self.gh.rows[self.comparison_path] = self.comparison

    def run_cli(self, with_code_input=True):
        with tempfile.TemporaryDirectory() as working:
            case = Path(working) / "case.json"
            case.write_text(json.dumps({"repo": REPO, "repo_id": REPO_ID, "slutlig_mergad_sha": self.revisions,
                                        "orderkvitton": self.orders, "saknade_orderkvitton": []}), encoding="utf-8")
            output = io.StringIO()
            argv = ["--underlag", str(case)]
            if with_code_input:
                argv.append("--kodunderlag")

            def observe(*args, **kwargs):
                return proof.observe(*args, **kwargs, request=self.gh.get, token_factory=self.token_factory)

            with redirect_stdout(output):
                code = cli.main(argv, env={}, observe=observe)
            return code, json.loads(output.getvalue())

    def assert_no_code_input(self, expected):
        status, outcome = self.run_cli()
        self.assertEqual(status, 1)
        self.assertEqual(outcome["code"], "publication_chain_observed")
        self.assertEqual(outcome["observation"]["released_sha"], self.revisions)
        self.assertIs(outcome["project_requirements_verified"], False)
        self.assertIsNone(outcome["code_review_input"])
        self.assertEqual(outcome["code_review_input_error"], expected)

    def test_code_input_matches_actual_git_and_includes_reverted_paths(self):
        status, outcome = self.run_cli()

        self.assertEqual(status, 0)
        self.assertIsNone(outcome["code_review_input_error"])
        self.assertIs(outcome["project_requirements_verified"], False)
        review = outcome["code_review_input"]
        raw_paths = self.git("diff", "--no-renames", "--name-only", "-z", self.base, self.release)
        expected = raw_paths.decode().rstrip("\0").split("\0")
        self.assertEqual([x["path"] for x in review["net_changes"]], sorted(expected))
        self.assertEqual(review["intermediate_only_paths"], ["src/revert.txt", "temp.bin"])
        self.assertEqual(review["changed_paths"], sorted(expected + review["intermediate_only_paths"]))
        self.assertEqual([x["merge_sha"] for x in review["order_changes"]], [self.first, self.release])
        self.assertEqual((review["base_tree_sha"], review["release_tree_sha"]),
                         (self.tree_sha(self.base), self.tree_sha(self.release)))
        script = next(row for row in review["net_changes"] if row["path"] == "script.sh")
        self.assertEqual((script["before"]["mode"], script["after"]["mode"]), ("100644", "100755"))
        link = next(row for row in review["net_changes"] if row["path"] == "sökväg")
        self.assertEqual(link["after"], {"mode": "120000", "sha": self.blob_sha(self.release, "sökväg")})
        self.assertTrue(all(call[0] == "api.github.com" and call[4] == "GET" for call in self.gh.requests))

    def test_empty_net_diff_still_lists_intermediate_changes(self):
        self.setup_release(self.reset_release)

        status, outcome = self.run_cli()

        self.assertEqual(status, 0)
        review = outcome["code_review_input"]
        self.assertEqual(review["net_changes"], [])
        self.assertEqual(review["changed_paths"], review["intermediate_only_paths"])
        self.assertIn("temp.bin", review["changed_paths"])

    def test_wrong_base_or_commit_order_holds_only_code_input_open(self):
        for key in ("base_commit", "merge_base_commit", "commits"):
            with self.subTest(key=key):
                self.setup_release(self.release)
                if key == "commits":
                    self.comparison[key].reverse()
                else:
                    self.comparison[key]["sha"] = self.first
                self.assert_no_code_input("review_comparison_binding_changed")

    def test_missing_comparison_files_and_full_limit_are_inconclusive(self):
        for choice in ("omitted", "partial", "provider_limit"):
            with self.subTest(choice=choice):
                self.setup_release(self.release)
                if choice == "omitted":
                    del self.comparison["files"]
                elif choice == "partial":
                    self.comparison["files"].pop()
                else:
                    self.comparison["files"] = [self.comparison["files"][0]] * 301
                self.assert_no_code_input("incomplete_review_comparison")

    def test_corrupt_blob_id_is_inconclusive(self):
        self.comparison["files"][0]["sha"] = self.comparison["files"][0]["sha"][:-1]

        self.assert_no_code_input("invalid_review_comparison_file")

    def test_truncated_or_undeclared_missing_tree_entry_is_inconclusive(self):
        for choice in ("declared", "omitted"):
            with self.subTest(choice=choice):
                self.setup_release(self.release)
                tree = self.gh.rows[f"{PREFIX}/git/trees/{self.tree_sha(self.first)}?recursive=1"]
                if choice == "declared":
                    tree["truncated"] = True
                else:
                    tree["tree"] = [row for row in tree["tree"] if row["path"] != "src/revert.txt"]
                self.assert_no_code_input("incomplete_review_tree")

    def test_comparison_transport_error_preserves_verified_chain(self):
        original = self.gh.get

        def compared(host, path, headers, limit, *, method):
            if path == self.comparison_path:
                raise PublicationPending("fixture interruption")
            return original(host, path, headers, limit, method=method)

        self.gh.get = compared
        self.assert_no_code_input("github_read_inconclusive")
        self.gh.requests.clear()

        status, outcome = self.run_cli(with_code_input=False)

        self.assertEqual(status, 0)
        self.assertEqual(set(outcome), {"code", "observation", "project_requirements_verified"})
        self.assertEqual(len(self.gh.requests), 5)


if __name__ == "__main__":
    unittest.main()
