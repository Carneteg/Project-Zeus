import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

from cloud import publish_validate as policy


SCRIPT = "scripts/zeus_cloud_probe_20261027_v5.py"
TEST = "tests/test_zeus_cloud_probe_20261027_v5.py"


class NewTestPublicationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.email", "test@example.invalid")
        self.git("config", "user.name", "Test")
        (self.repo / "README.md").write_text("base", encoding="utf-8")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.base = self.git("rev-parse", "HEAD")

    def git(self, *args):
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
        return subprocess.run(["git", "-C", str(self.repo), *args], env=env,
                              check=True, capture_output=True, text=True).stdout.strip()

    def values(self, changes):
        for name, content in changes.items():
            path = self.repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
        return self.package()

    def package(self):
        self.git("add", ".")
        self.git("commit", "-qm", "candidate")
        commit = self.git("rev-parse", "HEAD")
        bundle = self.root / "build.bundle"
        self.git("bundle", "create", str(bundle), self.base + "..HEAD")
        identity = {"task_id": "11111111-1111-4111-8111-111111111111",
                    "run_id": 123, "run_attempt": 1, "bas_sha": self.base,
                    "commit_sha": commit,
                    "paket_sha256": hashlib.sha256(bundle.read_bytes()).hexdigest(),
                    "typ": "zeus", "allowed_paths": [SCRIPT, TEST]}
        manifest = {"schema": 1, **{k: identity[k] for k in policy.IDENTITY}}
        receipt = {"schema": 1, "ok": True, "commit": commit,
                   "kommando": "python -m unittest discover -v -s tests",
                   "antal": 1, "misslyckade": 0}
        return bundle, manifest, receipt, identity

    def test_exact_new_script_and_test_are_publishable(self):
        values = self.values({SCRIPT: "print('ok')\n", TEST: "x = 1\n"})
        result = policy.validate_publication(self.repo, *values)
        self.assertEqual(result["changed_paths"], [SCRIPT, TEST])

    def test_ordinary_reviewed_zeus_path_without_tests_is_publishable(self):
        path = "docs/reviewed.txt"
        values = self.values({path: "reviewed\n"})
        values[3]["allowed_paths"] = [path]
        result = policy.validate_publication(self.repo, *values)
        self.assertEqual(result["changed_paths"], [path])

    def test_ordinary_allowlist_cannot_open_a_generic_test(self):
        path = "tests/test_generic.py"
        values = self.values({"docs/reviewed.txt": "ok\n", path: "x=1\n"})
        values[3]["allowed_paths"] = ["docs/reviewed.txt", path]
        with self.assertRaisesRegex(policy.PublicationRejected, "script and test pair"):
            policy.validate_publication(self.repo, *values)

    def test_an_existing_test_remains_protected(self):
        old = self.repo / TEST
        old.parent.mkdir(parents=True)
        old.write_text("old\n", encoding="utf-8")
        self.git("add", ".")
        self.git("commit", "-qm", "existing test")
        self.base = self.git("rev-parse", "HEAD")
        with self.assertRaisesRegex(policy.PublicationRejected, "create-only"):
            policy.validate_publication(self.repo, *self.values({SCRIPT: "print('ok')\n", TEST: "changed\n"}))

    def test_an_existing_script_remains_protected(self):
        old = self.repo / SCRIPT
        old.parent.mkdir(parents=True)
        old.write_text("old\n", encoding="utf-8")
        self.git("add", ".")
        self.git("commit", "-qm", "existing script")
        self.base = self.git("rev-parse", "HEAD")
        with self.assertRaisesRegex(policy.PublicationRejected, "create-only"):
            policy.validate_publication(
                self.repo, *self.values({SCRIPT: "changed\n", TEST: "x=1\n"}))

    def test_missing_pair_and_third_file_are_rejected(self):
        for changes in ({SCRIPT: "print('ok')\n"},
                        {SCRIPT: "print('ok')\n", TEST: "x=1\n", "third.py": "x=1\n"}):
            with self.subTest(changes=tuple(changes)):
                self.tearDown()
                self.setUp()
                with self.assertRaises(policy.PublicationRejected):
                    policy.validate_publication(self.repo, *self.values(changes))

    def test_symlink_and_hidden_file_are_rejected(self):
        for path in (SCRIPT, ".hidden.py"):
            with self.subTest(path=path):
                self.tearDown()
                self.setUp()
                if path == SCRIPT:
                    target = self.repo / SCRIPT
                    target.parent.mkdir(parents=True)
                    target.symlink_to("../README.md")
                    (self.repo / TEST).parent.mkdir(parents=True)
                    (self.repo / TEST).write_text("x=1\n", encoding="utf-8")
                    values = self.package()
                else:
                    values = self.values({SCRIPT: "print('ok')\n", TEST: "x=1\n",
                                          path: "hidden\n"})
                with self.assertRaises(policy.PublicationRejected):
                    policy.validate_publication(self.repo, *values)


if __name__ == "__main__":
    unittest.main()
