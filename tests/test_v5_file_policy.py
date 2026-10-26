import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

import cloud_runtime
import leverans


TASK = "11111111-2222-4333-8444-555555555555"
SCRIPT = "scripts/zeus_cloud_probe_20261027_v5.py"
TEST = "tests/test_zeus_cloud_probe_20261027_v5.py"


class ExactBuildPolicyTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name).resolve()
        self.lev = leverans.Leverans(self.root / "repo", TASK)
        self.lev.dir = self.root
        leverans.bind_moln_sokvagar(TASK, [SCRIPT, TEST])
        self.addCleanup(leverans.clear_moln_sokvagar, TASK)

    def test_equivalent_paths_share_the_exact_policy(self):
        policy = self.lev.build_policy()
        for path in (SCRIPT, "./" + SCRIPT, str(self.root / SCRIPT)):
            with self.subTest(path=path):
                self.assertIsNone(policy("write_file", {"path": path, "content": "x"}))

    def test_third_file_and_traversal_are_denied(self):
        policy = self.lev.build_policy()
        for path in ("other/unapproved.py", "../outside.py", "/etc/passwd",
                     "scripts/../" + SCRIPT):
            with self.subTest(path=path):
                self.assertFalse(policy("write_file", {"path": path, "content": "x"})["success"])

    def test_an_existing_test_cannot_be_modified(self):
        path = self.root / TEST
        path.parent.mkdir(parents=True)
        path.write_text("existing", encoding="utf-8")
        denied = self.lev.build_policy()("write_file", {"path": TEST, "content": "changed"})
        self.assertFalse(denied["success"])
        self.assertIn("befintlig", denied["message"])

    def test_an_existing_script_cannot_be_modified(self):
        path = self.root / SCRIPT
        path.parent.mkdir(parents=True)
        path.write_text("existing", encoding="utf-8")
        denied = self.lev.build_policy()("write_file", {"path": SCRIPT, "content": "changed"})
        self.assertFalse(denied["success"])
        self.assertIn("befintlig", denied["message"])

    def test_symlink_and_hidden_path_are_denied(self):
        link = self.root / SCRIPT
        link.parent.mkdir(parents=True)
        link.symlink_to(self.root / "target.py")
        policy = self.lev.build_policy()
        self.assertFalse(policy("write_file", {"path": SCRIPT, "content": "x"})["success"])
        self.assertFalse(policy("write_file", {"path": ".hidden.py", "content": "x"})["success"])

    def test_tests_scope_requires_a_matching_two_file_pair(self):
        leverans.clear_moln_sokvagar(TASK)
        for paths in ([TEST], [SCRIPT, "tests/test_zeus_cloud_probe_20261028_v5.py"],
                      [SCRIPT, TEST, "third.py"]):
            with self.subTest(paths=paths), self.assertRaises(ValueError):
                leverans.bind_moln_sokvagar(TASK, paths)

    def test_ordinary_reviewed_path_without_tests_keeps_existing_behavior(self):
        leverans.clear_moln_sokvagar(TASK)
        path = "docs/reviewed.txt"
        target = self.root / path
        target.parent.mkdir(parents=True)
        target.write_text("old", encoding="utf-8")
        leverans.bind_moln_sokvagar(TASK, [path])
        policy = self.lev.build_policy()
        self.assertIsNone(policy("write_file", {"path": path, "content": "new"}))
        self.assertFalse(policy("write_file", {"path": "docs/other.txt", "content": "x"})["success"])

    def test_new_exact_test_is_allowed(self):
        self.assertIsNone(self.lev.build_policy()("write_file", {"path": TEST, "content": "new"}))


class BuildFailureStopsTests(unittest.TestCase):
    def test_build_write_denial_is_terminal(self):
        worker_policy = lambda name, args: {"success": False, "message": "not in exact list"}
        policy = cloud_runtime.task_tool_policy(Path.cwd(), "bygge", worker_policy)
        result = policy("write_file", {"path": "other/no.py", "content": "x"})
        self.assertFalse(result["success"])
        self.assertTrue(result["terminal"])

    def test_missing_build_policy_is_terminal_for_writes(self):
        result = cloud_runtime.task_tool_policy(Path.cwd(), "bygge", None)(
            "write_file", {"path": SCRIPT, "content": "x"})
        self.assertFalse(result["success"])
        self.assertTrue(result["terminal"])


class TrustedPolicyReadTests(unittest.TestCase):
    def test_exact_frozen_paths_are_bound_to_task_and_approval(self):
        class RPC:
            def execute(self):
                return SimpleNamespace(data={
                    "task_id": TASK, "godkannande_id": "g1", "sokvagar": [SCRIPT, TEST],
                })
        class DB:
            def rpc(self, name, args):
                self.name, self.args = name, args
                return RPC()
        db = DB()
        task = {"id": TASK, "bygg_godkannande_id": "g1"}
        self.assertEqual(cloud_runtime.trusted_build_paths(db, task, "w1"), [SCRIPT, TEST])
        self.assertEqual(db.name, "zeus_moln_zeus_sokvagar_for_uppdrag")

    def test_missing_or_mismatched_policy_fails_closed(self):
        class DB:
            def __init__(self, data): self.data = data
            def rpc(self, *args):
                return SimpleNamespace(execute=lambda: SimpleNamespace(data=self.data))
        task = {"id": TASK, "bygg_godkannande_id": "g1"}
        for data in ({}, {"task_id": "other", "godkannande_id": "g1", "sokvagar": [SCRIPT]},
                     {"task_id": TASK, "godkannande_id": "g1", "sokvagar": []},
                     {"task_id": TASK, "godkannande_id": "g1", "sokvagar": [TEST]},
                     {"task_id": TASK, "godkannande_id": "g1",
                      "sokvagar": [SCRIPT, "tests/test_zeus_cloud_probe_20261028_v5.py"]}):
            with self.subTest(data=data), self.assertRaises(ValueError):
                cloud_runtime.trusted_build_paths(DB(data), task, "w1")


if __name__ == "__main__":
    unittest.main()
