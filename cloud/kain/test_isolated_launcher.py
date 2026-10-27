from __future__ import annotations

import hashlib
import os
import signal
import subprocess
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path
from unittest import mock

from cloud.kain.isolated_launcher import (
    CgroupDomain,
    CommandPin,
    IsolatedLauncher,
    IsolationBlocked,
    LaunchPolicy,
    _freeze_tree,
)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class FakeDomain:
    def create(self) -> None:
        pass

    def preexec(self, _max_output_bytes: int | None = None):
        return lambda: None

    def terminate(self, _grace_s: float) -> None:
        pass

    def remove(self) -> None:
        pass


class LauncherTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.repo = self.root / "source"
        self.run_root = self.root / "runs"
        self.cgroup_root = self.root / "cgroup"
        self.repo.mkdir()
        self.run_root.mkdir()
        self.cgroup_root.mkdir()
        (self.cgroup_root / "cgroup.controllers").write_text("cpu memory pids\n", encoding="ascii")
        subprocess.run(("git", "init", "-q", "-b", "main", str(self.repo)), check=True)
        subprocess.run(("git", "-C", str(self.repo), "config", "user.name", "Test"), check=True)
        subprocess.run(("git", "-C", str(self.repo), "config", "user.email", "test@example.invalid"), check=True)
        (self.repo / "target.txt").write_text("before\n", encoding="utf-8")
        (self.repo / "keep.txt").write_text("keep\n", encoding="utf-8")
        self.commit("base")
        self.true = Path("/usr/bin/true")
        self.assertTrue(self.true.is_file() and not self.true.is_symlink())

    def commit(self, message: str) -> None:
        subprocess.run(("git", "-C", str(self.repo), "add", "-A"), check=True)
        subprocess.run(("git", "-C", str(self.repo), "commit", "-q", "-m", message), check=True)
        self.base = subprocess.check_output(
            ("git", "-C", str(self.repo), "rev-parse", "HEAD"), text=True
        ).strip()

    def policy(self, **changes) -> LaunchPolicy:
        pin = CommandPin((str(self.true),), sha256(self.true))
        policy = LaunchPolicy(
            source_repo=self.repo,
            base_commit=self.base,
            run_root=self.run_root,
            cgroup_root=self.cgroup_root,
            bubblewrap=self.true,
            writable_paths=("target.txt", "new.txt"),
            model=pin,
            verifier=pin,
            model_timeout_s=2,
            verifier_timeout_s=2,
            term_grace_s=0.05,
            max_output_bytes=128,
        )
        return replace(policy, **changes)

    def test_prepares_unique_raw_worktree_and_exact_git_pointer(self) -> None:
        first = IsolatedLauncher(self.policy())
        first_worktree = first.prepare()
        second_worktree = IsolatedLauncher(self.policy()).prepare()
        self.assertNotEqual(first_worktree, second_worktree)
        self.assertEqual((first_worktree / "target.txt").read_text(), "before\n")
        self.assertEqual((first_worktree / "new.txt").read_bytes(), b"")
        pointer = (first_worktree / ".git").read_text().strip()
        self.assertRegex(pointer, r"^gitdir: /.*/control\.git/worktrees/worktree$")
        common = subprocess.check_output(
            ("git", "-C", str(first_worktree), "rev-parse", "--git-common-dir"), text=True
        ).strip()
        self.assertEqual(Path(common).resolve(), (first_worktree.parent / "control.git").resolve())
        status = subprocess.check_output(
            ("git", "-C", str(first_worktree), "status", "--porcelain"), text=True
        )
        self.assertEqual(status, "?? new.txt\n")

    def test_poisoned_local_config_is_rejected_without_following_include(self) -> None:
        outside = self.root / "poison.cfg"
        outside.write_text("[filter \"evil\"]\nclean = /bin/sh -c pwn\n", encoding="utf-8")
        subprocess.run(("git", "-C", str(self.repo), "config", "include.path", str(outside)), check=True)
        with self.assertRaisesRegex(IsolationBlocked, "config contains"):
            IsolatedLauncher(self.policy()).prepare()

    def test_worktree_config_is_rejected_and_failed_prepare_is_cleaned(self) -> None:
        subprocess.run(("git", "-C", str(self.repo), "config", "extensions.worktreeConfig", "true"), check=True)
        subprocess.run(("git", "-C", str(self.repo), "config", "--worktree", "core.hooksPath", "/bin/false"), check=True)
        before = tuple(self.run_root.iterdir())
        launcher = IsolatedLauncher(self.policy())
        with self.assertRaisesRegex(IsolationBlocked, "worktree Git config"):
            launcher.prepare()
        self.assertEqual(tuple(self.run_root.iterdir()), before)
        self.assertIsNone(launcher._run_dir)

    def test_poisoned_filter_and_textconv_config_are_rejected(self) -> None:
        for key in (
            "filter.evil.clean", "diff.evil.textconv", "core.hooksPath",
            "uploadpack.packObjectsHook", "core.alternateRefsCommand", "protocol.ext.allow",
        ):
            with self.subTest(key=key):
                subprocess.run(("git", "-C", str(self.repo), "config", key, "/bin/true"), check=True)
                with self.assertRaisesRegex(IsolationBlocked, "config contains"):
                    IsolatedLauncher(self.policy()).prepare()
                subprocess.run(("git", "-C", str(self.repo), "config", "--unset-all", key), check=True)

    def test_poisoned_attributes_are_rejected_before_materialization(self) -> None:
        values = ("*.txt filter=evil\n", "*.txt diff=evil\n", "*.txt working-tree-encoding=UTF-16\n")
        for index, value in enumerate(values):
            with self.subTest(value=value):
                (self.repo / ".gitattributes").write_text(value, encoding="utf-8")
                subprocess.run(("git", "-C", str(self.repo), "add", ".gitattributes"), check=True)
                subprocess.run(("git", "-C", str(self.repo), "commit", "-q", "-m", f"attributes-{index}"), check=True)
                self.base = subprocess.check_output(
                    ("git", "-C", str(self.repo), "rev-parse", "HEAD"), text=True
                ).strip()
                with self.assertRaisesRegex(IsolationBlocked, "attributes"):
                    IsolatedLauncher(self.policy()).prepare()
                subprocess.run(
                    ("git", "-C", str(self.repo), "rm", "-q", ".gitattributes"),
                    check=True, stderr=subprocess.DEVNULL,
                )
                subprocess.run(("git", "-C", str(self.repo), "commit", "-q", "-m", f"attributes-clean-{index}"), check=True)
                self.base = subprocess.check_output(
                    ("git", "-C", str(self.repo), "rev-parse", "HEAD"), text=True
                ).strip()

    def test_tracked_symlink_and_redirected_source_are_rejected(self) -> None:
        (self.repo / "link").symlink_to("target.txt")
        self.commit("symlink")
        with self.assertRaisesRegex(IsolationBlocked, "symlink"):
            IsolatedLauncher(self.policy()).prepare()

        source_link = self.root / "source-link"
        source_link.symlink_to(self.repo, target_is_directory=True)
        with self.assertRaisesRegex(IsolationBlocked, "source repository"):
            IsolatedLauncher(self.policy(source_repo=source_link)).prepare()

    def test_linked_worktree_dotgit_redirect_is_rejected(self) -> None:
        linked = self.root / "linked"
        subprocess.run(("git", "-C", str(self.repo), "worktree", "add", "-q", "--detach", str(linked), self.base), check=True)
        with self.assertRaisesRegex(IsolationBlocked, "source .git"):
            IsolatedLauncher(self.policy(source_repo=linked)).prepare()

    def test_model_mounts_only_exact_allowlist_and_hides_git(self) -> None:
        launcher = IsolatedLauncher(self.policy())
        worktree = launcher.prepare()
        argv = launcher.model_argv()
        binds = [argv[index + 1:index + 3] for index, item in enumerate(argv) if item == "--bind"]
        self.assertEqual(binds, [
            (str(worktree / "target.txt"), str(worktree / "target.txt")),
            (str(worktree / "new.txt"), str(worktree / "new.txt")),
        ])
        self.assertIn(("/dev/null", str(worktree / ".git")), [
            argv[index + 1:index + 3] for index, item in enumerate(argv) if item == "--ro-bind"
        ])
        self.assertNotIn("--unshare-net", argv)
        self.assertNotIn("--clearenv", argv)
        self.assertNotIn(("/etc", "/etc"), [
            argv[index + 1:index + 3] for index, item in enumerate(argv) if item == "--ro-bind"
        ])

    def test_model_secrets_are_environment_only_and_loader_injection_is_rejected(self) -> None:
        launcher = IsolatedLauncher(self.policy())
        launcher.prepare()
        secret = "provider-secret-value"
        self.assertNotIn(secret, launcher.model_argv())
        self.assertEqual(launcher.model_environment({"PROVIDER_TOKEN": secret})["PROVIDER_TOKEN"], secret)
        for key in ("LD_PRELOAD", "PYTHONPATH", "GIT_CONFIG_GLOBAL", "BASH_ENV", "PATH"):
            with self.subTest(key=key), self.assertRaisesRegex(IsolationBlocked, "unsafe entry"):
                launcher.model_environment({key: "poison"})

    def test_verifier_is_networkless_secretless_and_read_only(self) -> None:
        launcher = IsolatedLauncher(self.policy())
        worktree = launcher.prepare()
        argv = launcher.verifier_argv()
        self.assertIn("--unshare-net", argv)
        self.assertIn("--clearenv", argv)
        self.assertNotIn("--bind", argv)
        run_dir = worktree.parent
        self.assertIn((str(run_dir), str(run_dir)), [
            argv[index + 1:index + 3] for index, item in enumerate(argv) if item == "--ro-bind"
        ])

    def test_freeze_rejects_hardlink_and_symlink(self) -> None:
        launcher = IsolatedLauncher(self.policy())
        worktree = launcher.prepare()
        outside = self.root / "outside"
        outside.write_text("x", encoding="utf-8")
        (worktree / "target.txt").unlink()
        os.link(outside, worktree / "target.txt")
        with self.assertRaisesRegex(IsolationBlocked, "hardlink"):
            _freeze_tree(worktree)
        (worktree / "target.txt").unlink()
        (worktree / "target.txt").symlink_to(outside)
        with self.assertRaisesRegex(IsolationBlocked, "symlink"):
            _freeze_tree(worktree)

    def test_output_limit_and_timeout_are_terminal(self) -> None:
        launcher = IsolatedLauncher(self.policy())
        with self.assertRaisesRegex(IsolationBlocked, "output exceeded"):
            launcher._execute(
                ("/usr/bin/python3", "-c", "import sys;sys.stdout.write('x'*1000)"),
                2, FakeDomain(),
            )
        with self.assertRaisesRegex(IsolationBlocked, "timed out"):
            launcher._execute(
                ("/usr/bin/python3", "-c", "import time;time.sleep(5)"),
                1, FakeDomain(),
            )

    def test_command_and_asset_hashes_are_pinned(self) -> None:
        bad = CommandPin((str(self.true),), "0" * 64)
        with self.assertRaisesRegex(IsolationBlocked, "hash mismatch"):
            IsolatedLauncher(self.policy(model=bad)).prepare()
        asset = self.root / "asset"
        asset.write_text("trusted", encoding="utf-8")
        pin = CommandPin((str(self.true),), sha256(self.true), ((str(asset), "0" * 64),))
        with self.assertRaisesRegex(IsolationBlocked, "asset hash mismatch"):
            IsolatedLauncher(self.policy(verifier=pin)).prepare()


class CgroupTerminationTests(unittest.TestCase):
    class Sequenced(CgroupDomain):
        def __init__(self, root: Path, states, pids, kills):
            super().__init__(root, "run", kill_fn=lambda pid, sig: kills.append((pid, sig)),
                             monotonic=self.clock, pause=lambda _value: None)
            self.states = iter(states)
            self.members = tuple(pids)
            self.now = 0.0

        def clock(self):
            self.now += 0.02
            return self.now

        def pids(self):
            return self.members if getattr(self, "last", True) else ()

        def populated(self):
            try:
                self.last = next(self.states)
            except StopIteration:
                self.last = False
            return self.last

    def test_term_then_cgroup_kill_covers_new_session_and_double_fork(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / "run"
            path.mkdir()
            (path / "cgroup.kill").write_text("", encoding="ascii")
            kills = []
            domain = self.Sequenced(root, [True, True, True, False], [101, 202, 303], kills)
            domain.terminate(0.01)
            self.assertEqual(kills, [
                (101, signal.SIGTERM), (202, signal.SIGTERM), (303, signal.SIGTERM)
            ])
            self.assertEqual((path / "cgroup.kill").read_text(), "1")

    def test_residual_child_is_a_terminal_block(self) -> None:
        class Residual(self.Sequenced):
            def populated(self):
                self.now += 1.0
                return True

        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / "run"
            path.mkdir()
            (path / "cgroup.kill").write_text("", encoding="ascii")
            domain = Residual(root, [], [404], [])
            with self.assertRaisesRegex(IsolationBlocked, "residual process"):
                domain.terminate(0.01)

    def test_pidfd_identity_is_rechecked_before_signal(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / "run"
            path.mkdir()
            (path / "cgroup.procs").write_text("", encoding="ascii")
            domain = CgroupDomain(root, "run")
            with (
                mock.patch.object(os, "pidfd_open", return_value=9, create=True) as opened,
                mock.patch.object(signal, "pidfd_send_signal", create=True) as sent,
                mock.patch.object(os, "close") as closed,
            ):
                domain._signal_member(123, signal.SIGTERM)
            opened.assert_called_once_with(123)
            sent.assert_not_called()
            closed.assert_called_once_with(9)


if __name__ == "__main__":
    unittest.main()
