from __future__ import annotations

import hashlib
import json
import os
import stat
import subprocess
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path

from cloud.kain.delivery_verifier import (
    RuntimeEvidence,
    TrustedProfile,
    TrustedTest,
    VerificationBlocked,
    parse_acceptance,
    validate_receipt,
    verify_delivery,
)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class DeliveryVerifierTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name).resolve()
        subprocess.run(("git", "init", "-q", str(self.root)), check=True)
        subprocess.run(("git", "-C", str(self.root), "config", "user.email", "test@example.invalid"), check=True)
        subprocess.run(("git", "-C", str(self.root), "config", "user.name", "Verifier Test"), check=True)
        (self.root / "target.txt").write_text("before\n", encoding="utf-8")
        subprocess.run(("git", "-C", str(self.root), "add", "target.txt"), check=True)
        subprocess.run(("git", "-C", str(self.root), "commit", "-q", "-m", "base"), check=True)
        self.base = subprocess.check_output(("git", "-C", str(self.root), "rev-parse", "HEAD"), text=True).strip()
        self.base_tree = subprocess.check_output(
            ("git", "-C", str(self.root), "rev-parse", f"{self.base}^{{tree}}"), text=True
        ).strip()
        self.runtime = RuntimeEvidence(True, True, True, True, True, True, True)
        self.binding = {
            "job_id": "00000000-0000-4000-8000-000000000001",
            "workspace_id": "00000000-0000-4000-8000-000000000002",
            "fence": 7,
            "attempt": 1,
            "agent_profile": "kain-main",
            "payload_sha256": "a" * 64,
            "base_commit": self.base,
            "base_tree": self.base_tree,
        }
        self.acceptance = {
            "schema_version": 1,
            "kind": "git_patch_v1",
            "verifier_profile": "text-change-v1",
            "allowed_paths": ["target.txt"],
            "required_paths": ["target.txt"],
            "allowed_operations": ["modify"],
            "allowed_modes": {"target.txt": [0o644]},
            "max_files": 1,
            "max_total_bytes": 1000,
            "max_file_bytes": 1000,
            "test_ids": ["content-v1"],
        }
        self.test_script = self.root.parent / (self.root.name + "-trusted-test.py")
        self.test_script.write_text(
            "from pathlib import Path\n"
            "raise SystemExit(0 if Path('target.txt').read_text() == 'after\\n' else 1)\n",
            encoding="utf-8",
        )
        self.registry = {
            "content-v1": TrustedTest(
                "content-v1",
                ("/usr/bin/python3", str(self.test_script)),
                sha256(Path("/usr/bin/python3")),
                10,
                ((str(self.test_script), sha256(self.test_script)),),
            )
        }

    def trusted_profile(self) -> TrustedProfile:
        return TrustedProfile("text-change-v1", self.registry)

    def tearDown(self) -> None:
        self.test_script.unlink(missing_ok=True)
        self.temp.cleanup()

    def verify(self) -> dict:
        return verify_delivery(
            worktree=self.root,
            binding_value=self.binding,
            acceptance_value=self.acceptance,
            runtime=self.runtime,
            trusted_profile=self.trusted_profile(),
        )

    def test_verified_receipt_is_bound_to_job_base_files_tests_and_verifier(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        receipt = self.verify()
        self.assertEqual(receipt["outcome"], "verified")
        self.assertEqual(receipt["job_id"], self.binding["job_id"])
        self.assertEqual(receipt["fence"], 7)
        self.assertEqual(receipt["base_commit"], self.base)
        self.assertEqual(receipt["changed_files"][0]["path"], "target.txt")
        self.assertEqual(receipt["changed_files"][0]["operation"], "modify")
        self.assertEqual(receipt["tests"][0]["test_id"], "content-v1")
        self.assertEqual(len(receipt["verifier_profile_sha256"]), 64)
        self.assertEqual(len(receipt["receipt_sha256"]), 64)
        validated = validate_receipt(
            receipt_value=receipt,
            binding_value=self.binding,
            acceptance_value=self.acceptance,
            runtime=self.runtime,
            expected_verifier_sha256=receipt["verifier_sha256"],
            expected_verifier_profile="text-change-v1",
            expected_verifier_profile_sha256=receipt["verifier_profile_sha256"],
        )
        self.assertEqual(validated, receipt)
        changed_definition = replace(self.registry["content-v1"], timeout_s=9)
        changed_profile_receipt = verify_delivery(
            worktree=self.root,
            binding_value=self.binding,
            acceptance_value=self.acceptance,
            runtime=self.runtime,
            trusted_profile=TrustedProfile(
                "text-change-v1", {"content-v1": changed_definition}
            ),
        )
        self.assertNotEqual(
            receipt["verifier_profile_sha256"],
            changed_profile_receipt["verifier_profile_sha256"],
        )

    def test_cross_job_replay_tampering_and_model_writable_channel_are_rejected(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        receipt = self.verify()
        cases = [
            (dict(self.binding, fence=8), receipt),
            (self.binding, dict(receipt, job_id="00000000-0000-4000-8000-000000000002")),
            (self.binding, dict(receipt, receipt_sha256="0" * 64)),
        ]
        for binding, candidate in cases:
            with self.subTest(binding=binding), self.assertRaises(VerificationBlocked):
                validate_receipt(
                    receipt_value=candidate,
                    binding_value=binding,
                    acceptance_value=self.acceptance,
                    runtime=self.runtime,
                    expected_verifier_sha256=receipt["verifier_sha256"],
                    expected_verifier_profile="text-change-v1",
                    expected_verifier_profile_sha256=receipt["verifier_profile_sha256"],
                )
        changed = [dict(receipt["changed_files"][0], sha256="b" * 64)]
        tampered = dict(receipt, changed_files=changed)
        unhashed = dict(tampered)
        unhashed.pop("receipt_sha256")
        tampered["receipt_sha256"] = hashlib.sha256(
            json.dumps(
                unhashed, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False
            ).encode("utf-8")
        ).hexdigest()
        with self.assertRaisesRegex(VerificationBlocked, "manifest mismatch"):
            validate_receipt(
                receipt_value=tampered,
                binding_value=self.binding,
                acceptance_value=self.acceptance,
                runtime=self.runtime,
                expected_verifier_sha256=receipt["verifier_sha256"],
                expected_verifier_profile="text-change-v1",
                expected_verifier_profile_sha256=receipt["verifier_profile_sha256"],
            )
        malformed_mode = dict(receipt)
        malformed_mode["changed_files"] = [
            dict(receipt["changed_files"][0], mode=[])
        ]
        with self.assertRaisesRegex(VerificationBlocked, "metadata is malformed"):
            validate_receipt(
                receipt_value=malformed_mode,
                binding_value=self.binding,
                acceptance_value=self.acceptance,
                runtime=self.runtime,
                expected_verifier_sha256=receipt["verifier_sha256"],
                expected_verifier_profile="text-change-v1",
                expected_verifier_profile_sha256=receipt["verifier_profile_sha256"],
            )
        with self.assertRaisesRegex(VerificationBlocked, "trusted_control_channel"):
            validate_receipt(
                receipt_value=receipt,
                binding_value=self.binding,
                acceptance_value=self.acceptance,
                runtime=replace(self.runtime, trusted_control_channel=False),
                expected_verifier_sha256=receipt["verifier_sha256"],
                expected_verifier_profile="text-change-v1",
                expected_verifier_profile_sha256=receipt["verifier_profile_sha256"],
            )
        with self.assertRaisesRegex(VerificationBlocked, "binding mismatch"):
            validate_receipt(
                receipt_value=receipt,
                binding_value=self.binding,
                acceptance_value=self.acceptance,
                runtime=self.runtime,
                expected_verifier_sha256=receipt["verifier_sha256"],
                expected_verifier_profile="text-change-v1",
                expected_verifier_profile_sha256="0" * 64,
            )

    def test_ignored_file_is_rejected(self) -> None:
        (self.root / ".gitignore").write_text("ignored/\n", encoding="utf-8")
        subprocess.run(("git", "-C", str(self.root), "add", ".gitignore"), check=True)
        subprocess.run(("git", "-C", str(self.root), "commit", "-q", "-m", "ignore rule"), check=True)
        self.base = subprocess.check_output(
            ("git", "-C", str(self.root), "rev-parse", "HEAD"), text=True
        ).strip()
        self.base_tree = subprocess.check_output(
            ("git", "-C", str(self.root), "rev-parse", f"{self.base}^{{tree}}"), text=True
        ).strip()
        self.binding["base_commit"] = self.base
        self.binding["base_tree"] = self.base_tree
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        (self.root / "ignored").mkdir()
        (self.root / "ignored" / "forbidden.py").write_text("raise SystemExit(1)\n", encoding="utf-8")
        with self.assertRaisesRegex(VerificationBlocked, "ignored paths"):
            self.verify()

    def test_model_claim_and_raw_command_fields_are_rejected(self) -> None:
        for field, value in (("verified", True), ("command", "pytest"), ("summary", "klart")):
            bad = dict(self.acceptance)
            bad[field] = value
            with self.subTest(field=field), self.assertRaises(VerificationBlocked):
                parse_acceptance(bad)

    def test_allowed_modes_must_cover_paths_and_stay_safe(self) -> None:
        for modes in ({}, {"target.txt": [0o666]}, {"other.txt": [0o644]}):
            bad = dict(self.acceptance, allowed_modes=modes)
            with self.subTest(modes=modes), self.assertRaises(VerificationBlocked):
                parse_acceptance(bad)

    def test_unproven_runtime_gate_blocks_before_delivery(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        for field in self.runtime.__dataclass_fields__:
            with self.subTest(field=field), self.assertRaisesRegex(VerificationBlocked, field):
                verify_delivery(
                    worktree=self.root,
                    binding_value=self.binding,
                    acceptance_value=self.acceptance,
                    runtime=replace(self.runtime, **{field: False}),
                    trusted_profile=self.trusted_profile(),
                )

    def test_wrong_base_and_dirty_index_are_rejected(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        wrong = dict(self.binding, base_commit="b" * 40)
        with self.assertRaisesRegex(VerificationBlocked, "HEAD"):
            verify_delivery(worktree=self.root, binding_value=wrong,
                            acceptance_value=self.acceptance, runtime=self.runtime,
                            trusted_profile=self.trusted_profile())
        subprocess.run(("git", "-C", str(self.root), "add", "target.txt"), check=True)
        with self.assertRaisesRegex(VerificationBlocked, "index"):
            self.verify()

    def test_wrong_base_tree_and_untrusted_profile_are_rejected(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        wrong_tree = dict(self.binding, base_tree="b" * 40)
        with self.assertRaisesRegex(VerificationBlocked, "base tree"):
            verify_delivery(
                worktree=self.root,
                binding_value=wrong_tree,
                acceptance_value=self.acceptance,
                runtime=self.runtime,
                trusted_profile=self.trusted_profile(),
            )
        with self.assertRaisesRegex(VerificationBlocked, "trusted verifier profile"):
            verify_delivery(
                worktree=self.root,
                binding_value=self.binding,
                acceptance_value=self.acceptance,
                runtime=self.runtime,
                trusted_profile=TrustedProfile("other-v1", self.registry),
            )

    def test_forbidden_and_missing_required_paths_are_rejected(self) -> None:
        (self.root / "other.txt").write_text("after\n", encoding="utf-8")
        with self.assertRaisesRegex(VerificationBlocked, "forbidden path"):
            self.verify()
        (self.root / "other.txt").unlink()
        (self.root / "allowed.txt").write_text("after\n", encoding="utf-8")
        acceptance = dict(self.acceptance)
        acceptance["allowed_paths"] = ["target.txt", "allowed.txt"]
        acceptance["allowed_modes"] = {"target.txt": [0o644], "allowed.txt": [0o644]}
        with self.assertRaisesRegex(VerificationBlocked, "required"):
            verify_delivery(worktree=self.root, binding_value=self.binding,
                            acceptance_value=acceptance, runtime=self.runtime,
                            trusted_profile=self.trusted_profile())

    def test_path_traversal_backslash_git_and_case_collisions_are_rejected(self) -> None:
        bad_lists = [
            ["."],
            ["../target.txt"],
            ["C:\\target.txt"],
            [".git/config"],
            ["A.txt", "a.txt"],
            ["e\u0301.txt"],
        ]
        for paths in bad_lists:
            bad = dict(self.acceptance)
            bad["allowed_paths"] = paths
            bad["required_paths"] = [paths[0]]
            with self.subTest(paths=paths), self.assertRaises(VerificationBlocked):
                parse_acceptance(bad)

    def test_symlink_and_hardlink_are_rejected(self) -> None:
        (self.root / "target.txt").unlink()
        (self.root / "outside.txt").write_text("after\n", encoding="utf-8")
        (self.root / "target.txt").symlink_to(self.root / "outside.txt")
        with self.assertRaisesRegex(VerificationBlocked, "regular files"):
            self.verify()
        (self.root / "target.txt").unlink()
        os.link(self.root / "outside.txt", self.root / "target.txt")
        with self.assertRaisesRegex(VerificationBlocked, "regular files"):
            self.verify()

    def test_delete_add_and_limits_are_enforced(self) -> None:
        (self.root / "target.txt").unlink()
        with self.assertRaisesRegex(VerificationBlocked, "forbidden operation"):
            self.verify()
        self.acceptance["allowed_operations"] = ["delete"]
        self.test_script.write_text("raise SystemExit(0)\n", encoding="utf-8")
        self.registry["content-v1"] = replace(
            self.registry["content-v1"],
            assets_sha256=((str(self.test_script), sha256(self.test_script)),),
        )
        self.assertEqual(self.verify()["changed_files"][0]["operation"], "delete")

        subprocess.run(("git", "-C", str(self.root), "restore", "target.txt"), check=True)
        (self.root / "target.txt").write_text("x" * 1001, encoding="utf-8")
        self.acceptance["allowed_operations"] = ["modify"]
        with self.assertRaisesRegex(VerificationBlocked, "per-file"):
            self.verify()

    def test_unapproved_file_mode_is_rejected(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        (self.root / "target.txt").chmod(0o755)
        with self.assertRaisesRegex(VerificationBlocked, "unapproved file mode"):
            self.verify()

    def test_unknown_test_or_modified_executable_is_rejected(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        self.acceptance["test_ids"] = ["unknown-v1"]
        with self.assertRaisesRegex(VerificationBlocked, "unknown trusted test"):
            self.verify()
        self.acceptance["test_ids"] = ["content-v1"]
        altered = replace(self.registry["content-v1"], executable_sha256="0" * 64)
        with self.assertRaisesRegex(VerificationBlocked, "hash mismatch"):
            verify_delivery(worktree=self.root, binding_value=self.binding,
                            acceptance_value=self.acceptance, runtime=self.runtime,
                            trusted_profile=TrustedProfile("text-change-v1", {"content-v1": altered}))

    def test_failed_test_and_workspace_mutation_are_rejected(self) -> None:
        (self.root / "target.txt").write_text("wrong\n", encoding="utf-8")
        with self.assertRaisesRegex(VerificationBlocked, "trusted test failed"):
            self.verify()

        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        self.test_script.write_text(
            "from pathlib import Path\nPath('target.txt').write_text('tampered\\n')\n",
            encoding="utf-8",
        )
        self.registry["content-v1"] = replace(
            self.registry["content-v1"],
            argv=("/usr/bin/python3", str(self.test_script)),
            assets_sha256=((str(self.test_script), sha256(self.test_script)),),
        )
        with self.assertRaisesRegex(VerificationBlocked, "changed during"):
            self.verify()

    def test_timed_out_trusted_test_is_killed_and_rejected(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        self.test_script.write_text("import time\ntime.sleep(10)\n", encoding="utf-8")
        self.registry["content-v1"] = replace(
            self.registry["content-v1"],
            timeout_s=1,
            assets_sha256=((str(self.test_script), sha256(self.test_script)),),
        )
        with self.assertRaisesRegex(VerificationBlocked, "timed out"):
            self.verify()

    def test_symlink_worktree_and_non_absolute_worktree_are_rejected(self) -> None:
        (self.root / "target.txt").write_text("after\n", encoding="utf-8")
        link = self.root.parent / (self.root.name + "-link")
        link.symlink_to(self.root, target_is_directory=True)
        try:
            with self.assertRaisesRegex(VerificationBlocked, "worktree"):
                verify_delivery(worktree=link, binding_value=self.binding,
                                acceptance_value=self.acceptance, runtime=self.runtime,
                                trusted_profile=self.trusted_profile())
            with self.assertRaisesRegex(VerificationBlocked, "worktree"):
                verify_delivery(worktree=Path("relative"), binding_value=self.binding,
                                acceptance_value=self.acceptance, runtime=self.runtime,
                                trusted_profile=self.trusted_profile())
        finally:
            link.unlink(missing_ok=True)


if __name__ == "__main__":
    unittest.main()
