"""Fail-closed verifier for bounded Kain coding deliveries.

This module is deliberately not wired into ``host_runner.py`` yet.  A receipt
is trustworthy only when the launcher can prove that the model process is
gone, the worktree is frozen and the control channel is outside the model's
write boundary.  The current host cannot prove those properties.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import resource
import secrets
import signal
import stat
import subprocess
import tempfile
import time
import unicodedata
import uuid
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Mapping, Sequence


VERIFIER_ID = "kain-delivery-verifier-v1"
_HEX40 = re.compile(r"^[0-9a-f]{40}$")
_HEX64 = re.compile(r"^[0-9a-f]{64}$")
_UTC_SECOND = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
_SAFE_ID = re.compile(r"^[a-z0-9][a-z0-9._-]{0,99}$")
_OPERATIONS = frozenset({"add", "modify", "delete"})
_SAFE_FILE_MODES = frozenset({0o600, 0o644, 0o700, 0o755})
_RUNTIME_GATES = (
    "trusted_control_channel",
    "model_terminated",
    "workspace_frozen",
    "git_metadata_readonly",
    "subprocess_boundary_isolated",
    "network_isolated",
    "secrets_absent",
)


class VerificationBlocked(RuntimeError):
    """A trusted verifier precondition or delivery invariant was not met."""


@dataclass(frozen=True)
class JobBinding:
    job_id: str
    workspace_id: str
    fence: int
    attempt: int
    agent_profile: str
    payload_sha256: str
    base_commit: str
    base_tree: str


@dataclass(frozen=True)
class Acceptance:
    verifier_profile: str
    allowed_paths: tuple[str, ...]
    required_paths: tuple[str, ...]
    allowed_operations: frozenset[str]
    allowed_modes: Mapping[str, frozenset[int]]
    max_files: int
    max_total_bytes: int
    max_file_bytes: int
    test_ids: tuple[str, ...]
    sha256: str


@dataclass(frozen=True)
class RuntimeEvidence:
    trusted_control_channel: bool
    model_terminated: bool
    workspace_frozen: bool
    git_metadata_readonly: bool
    subprocess_boundary_isolated: bool
    network_isolated: bool
    secrets_absent: bool


@dataclass(frozen=True)
class TrustedTest:
    test_id: str
    argv: tuple[str, ...]
    executable_sha256: str
    timeout_s: int = 120
    assets_sha256: tuple[tuple[str, str], ...] = ()


@dataclass(frozen=True)
class TrustedProfile:
    profile_id: str
    tests: Mapping[str, TrustedTest]


@dataclass(frozen=True)
class TestResult:
    test_id: str
    exit_code: int
    duration_ms: int
    output_sha256: str


@dataclass(frozen=True)
class ChangedFile:
    path: str
    operation: str
    mode: int | None
    size: int
    sha256: str


def _canonical_json(value: object) -> bytes:
    return json.dumps(
        value,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
        allow_nan=False,
    ).encode("utf-8")


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _safe_path(value: object) -> str:
    if not isinstance(value, str) or not value:
        raise VerificationBlocked("path must be a non-empty string")
    if "\\" in value or "\x00" in value or unicodedata.normalize("NFC", value) != value:
        raise VerificationBlocked("path is not canonical")
    path = PurePosixPath(value)
    if path.is_absolute() or value == "." or value != path.as_posix():
        raise VerificationBlocked("path must be a canonical relative POSIX path")
    if any(part in ("", ".", "..") for part in path.parts):
        raise VerificationBlocked("path traversal is forbidden")
    if path.parts[0] == ".git" or any(ord(char) < 32 or ord(char) == 127 for char in value):
        raise VerificationBlocked("protected or control-character path")
    return value


def _unique_strings(value: object, field: str, *, paths: bool = False) -> tuple[str, ...]:
    if not isinstance(value, list) or not value:
        raise VerificationBlocked(f"{field} must be a non-empty list")
    result: list[str] = []
    seen: set[str] = set()
    casefolded: set[str] = set()
    for raw in value:
        item = _safe_path(raw) if paths else raw
        if not isinstance(item, str) or (not paths and not _SAFE_ID.fullmatch(item)):
            raise VerificationBlocked(f"invalid {field} entry")
        if item in seen or (paths and item.casefold() in casefolded):
            raise VerificationBlocked(f"duplicate or case-colliding {field} entry")
        seen.add(item)
        casefolded.add(item.casefold())
        result.append(item)
    return tuple(result)


def parse_job_binding(value: object) -> JobBinding:
    expected = {
        "job_id", "workspace_id", "fence", "attempt", "agent_profile",
        "payload_sha256", "base_commit", "base_tree",
    }
    if not isinstance(value, dict) or set(value) != expected:
        raise VerificationBlocked("job binding fields do not match v1")
    for field in ("job_id", "workspace_id"):
        try:
            parsed = uuid.UUID(value[field])
        except (AttributeError, TypeError, ValueError):
            raise VerificationBlocked(f"invalid {field}") from None
        if str(parsed) != value[field]:
            raise VerificationBlocked(f"invalid {field}")
    if not isinstance(value["agent_profile"], str) or not _SAFE_ID.fullmatch(value["agent_profile"]):
        raise VerificationBlocked("invalid agent_profile")
    for field in ("fence", "attempt"):
        if not isinstance(value[field], int) or isinstance(value[field], bool) or value[field] < 1:
            raise VerificationBlocked(f"invalid {field}")
    if not isinstance(value["payload_sha256"], str) or not _HEX64.fullmatch(value["payload_sha256"]):
        raise VerificationBlocked("invalid payload_sha256")
    if not isinstance(value["base_commit"], str) or not _HEX40.fullmatch(value["base_commit"]):
        raise VerificationBlocked("invalid base_commit")
    if not isinstance(value["base_tree"], str) or not _HEX40.fullmatch(value["base_tree"]):
        raise VerificationBlocked("invalid base_tree")
    return JobBinding(**value)


def parse_acceptance(value: object) -> Acceptance:
    expected = {
        "schema_version", "kind", "verifier_profile", "allowed_paths",
        "required_paths", "allowed_operations", "max_files",
        "allowed_modes", "max_total_bytes", "max_file_bytes", "test_ids",
    }
    if not isinstance(value, dict) or set(value) != expected:
        raise VerificationBlocked("acceptance fields do not match git_patch_v1")
    if value["schema_version"] != 1 or value["kind"] != "git_patch_v1":
        raise VerificationBlocked("unsupported acceptance contract")
    profile = value["verifier_profile"]
    if not isinstance(profile, str) or not _SAFE_ID.fullmatch(profile):
        raise VerificationBlocked("invalid verifier_profile")
    allowed_paths = _unique_strings(value["allowed_paths"], "allowed_paths", paths=True)
    required_paths = _unique_strings(value["required_paths"], "required_paths", paths=True)
    if not set(required_paths).issubset(allowed_paths):
        raise VerificationBlocked("required_paths must be allowed")
    operations = value["allowed_operations"]
    if (
        not isinstance(operations, list)
        or not operations
        or any(not isinstance(op, str) or op not in _OPERATIONS for op in operations)
        or len(set(operations)) != len(operations)
    ):
        raise VerificationBlocked("invalid allowed_operations")
    raw_modes = value["allowed_modes"]
    if not isinstance(raw_modes, dict) or set(raw_modes) != set(allowed_paths):
        raise VerificationBlocked("allowed_modes must cover exactly allowed_paths")
    allowed_modes: dict[str, frozenset[int]] = {}
    for path in allowed_paths:
        modes = raw_modes[path]
        if (
            not isinstance(modes, list)
            or not modes
            or any(
                not isinstance(mode, int)
                or isinstance(mode, bool)
                or mode not in _SAFE_FILE_MODES
                for mode in modes
            )
            or len(set(modes)) != len(modes)
        ):
            raise VerificationBlocked("invalid allowed_modes entry")
        allowed_modes[path] = frozenset(modes)
    for field, upper in (("max_files", 100), ("max_total_bytes", 10_000_000), ("max_file_bytes", 2_000_000)):
        number = value[field]
        if not isinstance(number, int) or isinstance(number, bool) or not 1 <= number <= upper:
            raise VerificationBlocked(f"invalid {field}")
    tests = _unique_strings(value["test_ids"], "test_ids")
    canonical = _canonical_json(value)
    return Acceptance(
        verifier_profile=profile,
        allowed_paths=allowed_paths,
        required_paths=required_paths,
        allowed_operations=frozenset(operations),
        allowed_modes=allowed_modes,
        max_files=value["max_files"],
        max_total_bytes=value["max_total_bytes"],
        max_file_bytes=value["max_file_bytes"],
        test_ids=tests,
        sha256=_sha256(canonical),
    )


def _git_env() -> dict[str, str]:
    return {
        "PATH": "/usr/bin:/bin",
        "LANG": "C.UTF-8",
        "LC_ALL": "C.UTF-8",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_ATTR_NOSYSTEM": "1",
        "GIT_PAGER": "cat",
        "GIT_CONFIG_COUNT": "3",
        "GIT_CONFIG_KEY_0": "core.fsmonitor",
        "GIT_CONFIG_VALUE_0": "false",
        "GIT_CONFIG_KEY_1": "core.untrackedCache",
        "GIT_CONFIG_VALUE_1": "false",
        "GIT_CONFIG_KEY_2": "core.hooksPath",
        "GIT_CONFIG_VALUE_2": "/dev/null",
    }


def _run_git(worktree: Path, *args: str) -> bytes:
    process = subprocess.run(
        ("/usr/bin/git", "-C", str(worktree), *args),
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        timeout=20,
        check=False,
        env=_git_env(),
    )
    if process.returncode != 0:
        raise VerificationBlocked("trusted git inspection failed")
    return process.stdout


def _changed_paths(worktree: Path, base_commit: str) -> tuple[ChangedFile, ...]:
    head = _run_git(worktree, "rev-parse", "HEAD").decode("ascii").strip()
    if head != base_commit:
        raise VerificationBlocked("worktree HEAD differs from bound base")
    status = _run_git(
        worktree,
        "-c", "status.renames=false", "status", "--porcelain=v2", "-z",
        "--untracked-files=all", "--ignored=matching",
    )
    records = status.split(b"\0")
    paths: list[str] = []
    for raw in records:
        if not raw:
            continue
        text = raw.decode("utf-8", errors="strict")
        if text.startswith("1 "):
            fields = text.split(" ", 8)
            if len(fields) != 9 or fields[1][0] != "." or fields[2] != "N...":
                raise VerificationBlocked("index, submodule or malformed change is forbidden")
            paths.append(_safe_path(fields[8]))
        elif text.startswith("? "):
            paths.append(_safe_path(text[2:]))
        elif text.startswith("! "):
            raise VerificationBlocked("ignored paths are forbidden")
        else:
            raise VerificationBlocked("rename, conflict or unsupported git status")
    if len(paths) != len(set(paths)) or len({path.casefold() for path in paths}) != len(paths):
        raise VerificationBlocked("duplicate or case-colliding changed path")

    changed: list[ChangedFile] = []
    for path in sorted(paths):
        target = worktree / path
        base_exists = subprocess.run(
            ("/usr/bin/git", "-C", str(worktree), "cat-file", "-e", f"{base_commit}:{path}"),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=10,
            check=False,
            env=_git_env(),
        ).returncode == 0
        if not target.exists() and not target.is_symlink():
            if not base_exists:
                raise VerificationBlocked("missing untracked path")
            blob = _run_git(worktree, "show", f"{base_commit}:{path}")
            changed.append(ChangedFile(path, "delete", None, len(blob), _sha256(blob)))
            continue
        info = target.lstat()
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise VerificationBlocked("changed paths must be single-link regular files")
        data = target.read_bytes()
        changed.append(ChangedFile(
            path,
            "modify" if base_exists else "add",
            stat.S_IMODE(info.st_mode),
            len(data),
            _sha256(data),
        ))
    return tuple(changed)


def _verify_base_tree(worktree: Path, binding: JobBinding) -> None:
    tree = _run_git(worktree, "rev-parse", f"{binding.base_commit}^{{tree}}").decode("ascii").strip()
    if tree != binding.base_tree:
        raise VerificationBlocked("base tree differs from bound tree")


def _manifest_hash(binding: JobBinding, files: Sequence[ChangedFile]) -> str:
    return _sha256(_canonical_json({
        "base_commit": binding.base_commit,
        "base_tree": binding.base_tree,
        "files": [file.__dict__ for file in files],
    }))


def _verify_executable(test: TrustedTest, worktree: Path) -> None:
    if (
        not test.argv
        or any(not isinstance(argument, str) or "\x00" in argument for argument in test.argv)
        or not Path(test.argv[0]).is_absolute()
    ):
        raise VerificationBlocked("trusted test executable must be absolute")
    executable = Path(test.argv[0]).resolve(strict=True)
    info = executable.stat()
    if not stat.S_ISREG(info.st_mode):
        raise VerificationBlocked("trusted test executable is not a regular file")
    if _sha256(executable.read_bytes()) != test.executable_sha256:
        raise VerificationBlocked("trusted test executable hash mismatch")
    if not 1 <= test.timeout_s <= 600:
        raise VerificationBlocked("trusted test timeout is outside policy")
    seen: set[str] = set()
    for raw_path, expected_sha256 in test.assets_sha256:
        asset = Path(raw_path)
        if (
            not asset.is_absolute()
            or raw_path in seen
            or not _HEX64.fullmatch(expected_sha256)
            or asset.is_symlink()
        ):
            raise VerificationBlocked("invalid trusted test asset")
        seen.add(raw_path)
        resolved = asset.resolve(strict=True)
        if resolved == worktree or worktree in resolved.parents:
            raise VerificationBlocked("trusted test asset is inside the model worktree")
        asset_info = resolved.stat()
        if not stat.S_ISREG(asset_info.st_mode) or _sha256(resolved.read_bytes()) != expected_sha256:
            raise VerificationBlocked("trusted test asset hash mismatch")


def _trusted_profile_sha256(profile: TrustedProfile,
                            test_ids: Sequence[str]) -> str:
    definitions: list[dict] = []
    for test_id in test_ids:
        test = profile.tests.get(test_id)
        if test is None or test.test_id != test_id:
            raise VerificationBlocked("unknown trusted test id")
        definitions.append({
            "test_id": test.test_id,
            "argv": list(test.argv),
            "executable_sha256": test.executable_sha256,
            "timeout_s": test.timeout_s,
            "assets_sha256": [list(asset) for asset in test.assets_sha256],
        })
    return _sha256(_canonical_json({
        "profile_id": profile.profile_id,
        "tests": definitions,
    }))


def _run_tests(worktree: Path, acceptance: Acceptance,
               registry: Mapping[str, TrustedTest]) -> tuple[TestResult, ...]:
    results: list[TestResult] = []
    for test_id in acceptance.test_ids:
        test = registry.get(test_id)
        if test is None or test.test_id != test_id:
            raise VerificationBlocked("unknown trusted test id")
        _verify_executable(test, worktree)
        start = time.monotonic()
        def limits() -> None:
            resource.setrlimit(resource.RLIMIT_FSIZE, (65536, 65536))
            resource.setrlimit(resource.RLIMIT_NOFILE, (64, 64))

        with tempfile.TemporaryFile() as output_file:
            process = subprocess.Popen(
                test.argv,
                cwd=worktree,
                stdin=subprocess.DEVNULL,
                stdout=output_file,
                stderr=subprocess.STDOUT,
                start_new_session=True,
                preexec_fn=limits,
                env={"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8"},
            )
            timed_out = False
            try:
                process.wait(timeout=test.timeout_s)
            except subprocess.TimeoutExpired:
                timed_out = True
            finally:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                process.wait()
            output_file.seek(0, os.SEEK_END)
            output_size = output_file.tell()
            output_file.seek(0)
            output = output_file.read(65536)
        if timed_out:
            raise VerificationBlocked(f"trusted test timed out ({_sha256(output)})")
        if output_size > 65536:
            raise VerificationBlocked("trusted test output exceeded limit")
        if process.returncode != 0:
            raise VerificationBlocked(f"trusted test failed ({_sha256(output)})")
        results.append(TestResult(
            test_id=test_id,
            exit_code=0,
            duration_ms=round((time.monotonic() - start) * 1000),
            output_sha256=_sha256(output),
        ))
    return tuple(results)


def verify_delivery(*, worktree: Path, binding_value: object,
                    acceptance_value: object, runtime: RuntimeEvidence,
                    trusted_profile: TrustedProfile) -> dict:
    """Return a structured receipt only after every trusted gate passes."""
    failed_gates = [gate for gate in _RUNTIME_GATES if getattr(runtime, gate) is not True]
    if failed_gates:
        raise VerificationBlocked("runtime isolation is unproven: " + ",".join(failed_gates))
    binding = parse_job_binding(binding_value)
    acceptance = parse_acceptance(acceptance_value)
    if (
        not _SAFE_ID.fullmatch(trusted_profile.profile_id)
        or trusted_profile.profile_id != acceptance.verifier_profile
    ):
        raise VerificationBlocked("acceptance does not name the trusted verifier profile")
    profile_sha256 = _trusted_profile_sha256(trusted_profile, acceptance.test_ids)
    if (
        not worktree.is_absolute()
        or worktree.is_symlink()
        or not worktree.is_dir()
        or worktree.resolve(strict=True) != worktree
    ):
        raise VerificationBlocked("worktree must be an absolute non-symlink directory")
    files_before = _changed_paths(worktree, binding.base_commit)
    _verify_base_tree(worktree, binding)
    if not files_before or len(files_before) > acceptance.max_files:
        raise VerificationBlocked("changed file count is outside acceptance")
    changed_paths = {file.path for file in files_before}
    if not changed_paths.issubset(acceptance.allowed_paths):
        raise VerificationBlocked("delivery changed a forbidden path")
    if not set(acceptance.required_paths).issubset(changed_paths):
        raise VerificationBlocked("delivery omitted a required path")
    if any(file.operation not in acceptance.allowed_operations for file in files_before):
        raise VerificationBlocked("delivery used a forbidden operation")
    if any(
        file.mode is not None and file.mode not in acceptance.allowed_modes[file.path]
        for file in files_before
    ):
        raise VerificationBlocked("delivery used an unapproved file mode")
    if any(file.size > acceptance.max_file_bytes for file in files_before):
        raise VerificationBlocked("delivery exceeded per-file size")
    if sum(file.size for file in files_before) > acceptance.max_total_bytes:
        raise VerificationBlocked("delivery exceeded total size")

    manifest_before = _manifest_hash(binding, files_before)
    tests = _run_tests(worktree, acceptance, trusted_profile.tests)
    files_after = _changed_paths(worktree, binding.base_commit)
    manifest_after = _manifest_hash(binding, files_after)
    if files_after != files_before or manifest_after != manifest_before:
        raise VerificationBlocked("worktree changed during trusted verification")

    verifier_sha256 = _sha256(Path(__file__).read_bytes())
    receipt = {
        "schema_version": 1,
        "kind": "kain_delivery_receipt_v1",
        "outcome": "verified",
        "job_id": binding.job_id,
        "workspace_id": binding.workspace_id,
        "fence": binding.fence,
        "attempt": binding.attempt,
        "agent_profile": binding.agent_profile,
        "payload_sha256": binding.payload_sha256,
        "acceptance_sha256": acceptance.sha256,
        "base_commit": binding.base_commit,
        "base_tree": binding.base_tree,
        "result_manifest_sha256": manifest_after,
        "changed_files": [file.__dict__ for file in files_after],
        "verifier_id": VERIFIER_ID,
        "verifier_sha256": verifier_sha256,
        "verifier_profile": acceptance.verifier_profile,
        "verifier_profile_sha256": profile_sha256,
        "tests": [test.__dict__ for test in tests],
        "verified_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "nonce": secrets.token_hex(16),
    }
    receipt["receipt_sha256"] = _sha256(_canonical_json(receipt))
    return receipt


def validate_receipt(*, receipt_value: object, binding_value: object,
                     acceptance_value: object, runtime: RuntimeEvidence,
                     expected_verifier_sha256: str,
                     expected_verifier_profile: str,
                     expected_verifier_profile_sha256: str) -> dict:
    """Validate a receipt received over an already trusted control channel.

    This function authenticates no transport.  The runtime evidence is a hard
    prerequisite precisely because a model-writable spool can forge a
    byte-perfect receipt.
    """
    failed_gates = [gate for gate in _RUNTIME_GATES if getattr(runtime, gate) is not True]
    if failed_gates:
        raise VerificationBlocked("runtime isolation is unproven: " + ",".join(failed_gates))
    binding = parse_job_binding(binding_value)
    acceptance = parse_acceptance(acceptance_value)
    if (
        not isinstance(expected_verifier_sha256, str)
        or not _HEX64.fullmatch(expected_verifier_sha256)
        or not isinstance(expected_verifier_profile_sha256, str)
        or not _HEX64.fullmatch(expected_verifier_profile_sha256)
    ):
        raise VerificationBlocked("expected verifier or profile hash is malformed")
    if (
        not isinstance(expected_verifier_profile, str)
        or not _SAFE_ID.fullmatch(expected_verifier_profile)
        or acceptance.verifier_profile != expected_verifier_profile
    ):
        raise VerificationBlocked("acceptance does not name the trusted verifier profile")
    expected = {
        "schema_version", "kind", "outcome", "job_id", "workspace_id", "fence",
        "attempt", "agent_profile", "payload_sha256", "acceptance_sha256",
        "base_commit", "base_tree", "result_manifest_sha256", "changed_files", "verifier_id",
        "verifier_sha256", "verifier_profile", "verifier_profile_sha256",
        "tests", "verified_at", "nonce", "receipt_sha256",
    }
    if not isinstance(receipt_value, dict) or set(receipt_value) != expected:
        raise VerificationBlocked("receipt fields do not match v1")
    receipt = dict(receipt_value)
    fixed = {
        "schema_version": 1,
        "kind": "kain_delivery_receipt_v1",
        "outcome": "verified",
        "job_id": binding.job_id,
        "workspace_id": binding.workspace_id,
        "fence": binding.fence,
        "attempt": binding.attempt,
        "agent_profile": binding.agent_profile,
        "payload_sha256": binding.payload_sha256,
        "acceptance_sha256": acceptance.sha256,
        "base_commit": binding.base_commit,
        "base_tree": binding.base_tree,
        "verifier_id": VERIFIER_ID,
        "verifier_sha256": expected_verifier_sha256,
        "verifier_profile": acceptance.verifier_profile,
        "verifier_profile_sha256": expected_verifier_profile_sha256,
    }
    if any(receipt.get(field) != value for field, value in fixed.items()):
        raise VerificationBlocked("receipt binding mismatch")
    if (
        not isinstance(receipt["result_manifest_sha256"], str)
        or not _HEX64.fullmatch(receipt["result_manifest_sha256"])
        or not isinstance(receipt["verified_at"], str)
        or not _UTC_SECOND.fullmatch(receipt["verified_at"])
        or not isinstance(receipt["nonce"], str)
        or not re.fullmatch(r"[0-9a-f]{32}", receipt["nonce"])
    ):
        raise VerificationBlocked("receipt metadata is malformed")
    changed = receipt["changed_files"]
    if not isinstance(changed, list) or not 1 <= len(changed) <= acceptance.max_files:
        raise VerificationBlocked("receipt changed_files is malformed")
    seen_paths: set[str] = set()
    previous_path: str | None = None
    for file in changed:
        if not isinstance(file, dict) or set(file) != {"path", "operation", "mode", "size", "sha256"}:
            raise VerificationBlocked("receipt changed file is malformed")
        path = _safe_path(file["path"])
        if (
            path in seen_paths
            or path not in acceptance.allowed_paths
            or (previous_path is not None and path <= previous_path)
        ):
            raise VerificationBlocked("receipt changed path mismatch")
        seen_paths.add(path)
        previous_path = path
        if (
            not isinstance(file["operation"], str)
            or file["operation"] not in acceptance.allowed_operations
        ):
            raise VerificationBlocked("receipt operation mismatch")
        if (
            not isinstance(file["size"], int)
            or isinstance(file["size"], bool)
            or not 0 <= file["size"] <= acceptance.max_file_bytes
            or not isinstance(file["sha256"], str)
            or not _HEX64.fullmatch(file["sha256"])
            or (file["operation"] == "delete" and file["mode"] is not None)
            or (
                file["operation"] != "delete"
                and (
                    not isinstance(file["mode"], int)
                    or isinstance(file["mode"], bool)
                    or file["mode"] not in acceptance.allowed_modes[path]
                )
            )
        ):
            raise VerificationBlocked("receipt changed file metadata is malformed")
    if not set(acceptance.required_paths).issubset(seen_paths):
        raise VerificationBlocked("receipt omitted required path")
    if sum(file["size"] for file in changed) > acceptance.max_total_bytes:
        raise VerificationBlocked("receipt total size exceeded")
    expected_manifest = _sha256(_canonical_json({
        "base_commit": binding.base_commit,
        "base_tree": binding.base_tree,
        "files": changed,
    }))
    if receipt["result_manifest_sha256"] != expected_manifest:
        raise VerificationBlocked("receipt manifest mismatch")
    tests = receipt["tests"]
    received_test_ids = (
        [test.get("test_id") if isinstance(test, dict) else None for test in tests]
        if isinstance(tests, list)
        else None
    )
    if received_test_ids != list(acceptance.test_ids):
        raise VerificationBlocked("receipt test ids mismatch")
    for test in tests:
        if (
            set(test) != {"test_id", "exit_code", "duration_ms", "output_sha256"}
            or test["exit_code"] != 0
            or not isinstance(test["duration_ms"], int)
            or isinstance(test["duration_ms"], bool)
            or test["duration_ms"] < 0
            or not isinstance(test["output_sha256"], str)
            or not _HEX64.fullmatch(test["output_sha256"])
        ):
            raise VerificationBlocked("receipt test result is malformed")
    supplied_hash = receipt.pop("receipt_sha256")
    if not isinstance(supplied_hash, str) or not _HEX64.fullmatch(supplied_hash):
        raise VerificationBlocked("receipt hash is malformed")
    if _sha256(_canonical_json(receipt)) != supplied_hash:
        raise VerificationBlocked("receipt hash mismatch")
    receipt["receipt_sha256"] = supplied_hash
    return receipt

