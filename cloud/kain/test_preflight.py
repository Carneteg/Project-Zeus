"""Offline runtime-path regressions; never call OpenClaw or the gateway."""

import errno
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from cloud.kain import preflight


class PreflightTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.repo = self.home / "repo"
        for path in (self.repo, self.home / ".local/state/kain",
                     self.home / ".openclaw/agents/kain-main"):
            path.mkdir(parents=True)

    def test_actual_roundtrip_preserves_policy_and_removes_only_probe_files(self):
        policy = self.home / ".openclaw/exec-approvals.json"
        policy.write_text('{"security":"deny","private":"canary"}')
        before = {p.relative_to(self.home): p.read_bytes()
                  for p in self.home.rglob("*") if p.is_file()}
        result = preflight.check(self.home, self.repo)
        self.assertEqual(result["status"], "ok")
        self.assertFalse(result["delivery_verified"])
        after = {p.relative_to(self.home): p.read_bytes()
                 for p in self.home.rglob("*") if p.is_file()}
        self.assertEqual(before, after)

    def test_approvals_parent_erofs_fails_despite_writable_profile(self):
        real_open = os.open
        approvals_parent = self.home / ".openclaw"
        def read_only_parent(path, flags, *args, **kwargs):
            if Path(path) == approvals_parent:
                raise OSError(errno.EROFS, "secret-canary")
            return real_open(path, flags, *args, **kwargs)
        with mock.patch.object(preflight.os, "open", side_effect=read_only_parent):
            result = preflight.check(self.home, self.repo)
        self.assertEqual(result, {"schema_version": 1, "status": "blocked",
                                  "check": "exec_approvals_parent"})
        self.assertNotIn("secret-canary", json.dumps(result))

    def test_atomic_rename_error_blocks_and_cleans_up(self):
        with mock.patch.object(preflight, "_rename_noreplace", side_effect=OSError(errno.EROFS, "ro")):
            result = preflight.check(self.home, self.repo)
        self.assertEqual(result["status"], "blocked")
        self.assertEqual(list(self.home.rglob(".zeus-kain-preflight-*")), [])

    def test_missing_directory_is_not_created(self):
        missing = self.home / ".openclaw/agents/kain-main"
        missing.rmdir()
        self.assertEqual(preflight.check(self.home, self.repo)["check"], "agent_state")
        self.assertFalse(missing.exists())

    def test_symlink_is_rejected_without_writing_target(self):
        path = self.home / ".openclaw/agents/kain-main"
        path.rmdir()
        path.symlink_to(self.repo, target_is_directory=True)
        self.assertEqual(preflight.check(self.home, self.repo)["check"], "agent_state")
        self.assertEqual(list(self.repo.iterdir()), [])

    def test_cleanup_preserves_substituted_file(self):
        real_rename = preflight._rename_noreplace
        def substitute(src, dst, fd):
            real_rename(src, dst, fd)
            # Keep our inode alive so the filesystem cannot reuse it.
            os.rename(dst, "original-probe", src_dir_fd=fd, dst_dir_fd=fd)
            other = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=fd)
            os.write(other, b"do-not-delete")
            os.close(other)
        with mock.patch.object(preflight, "_rename_noreplace", side_effect=substitute):
            with self.assertRaises(preflight.PreflightError):
                preflight.probe_directory(self.repo)
        substituted = list(self.repo.glob("*.done"))
        self.assertEqual(len(substituted), 1)
        self.assertEqual(substituted[0].read_bytes(), b"do-not-delete")

    def test_atomic_target_collision_never_overwrites_foreign_file(self):
        real_rename = preflight._rename_noreplace
        def collide(src, dst, fd):
            other = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=fd)
            os.write(other, b"foreign-target")
            os.close(other)
            real_rename(src, dst, fd)
        with mock.patch.object(preflight, "_rename_noreplace", side_effect=collide):
            with self.assertRaises((OSError, preflight.PreflightError)):
                preflight.probe_directory(self.repo)
        remaining = list(self.repo.iterdir())
        self.assertEqual(len(remaining), 1)
        self.assertEqual(remaining[0].read_bytes(), b"foreign-target")

    def test_missing_atomic_rename_support_fails_closed(self):
        with mock.patch.object(preflight.ctypes, "CDLL", return_value=object()):
            self.assertEqual(preflight.check(self.home, self.repo)["status"], "blocked")
        self.assertEqual(list(self.home.rglob(".zeus-kain-preflight-*")), [])

    def test_service_runs_preflight_before_poller_without_widening_sandbox(self):
        service = Path(__file__).with_name("kain-poller.service").read_text()
        self.assertLess(service.index("ExecCondition="), service.index("ExecStart="))
        self.assertIn("ExecCondition=/usr/bin/python3 -m cloud.kain.preflight", service)
        self.assertIn("ProtectHome=read-only", service)
        self.assertIn("ReadWritePaths=__REPO__ %h/.local/state/kain %h/.openclaw/agents/kain-main", service)


if __name__ == "__main__":
    unittest.main()
