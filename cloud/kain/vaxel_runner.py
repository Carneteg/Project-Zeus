"""OpenClaw-free, bounded coding loop over Zeus Vaexeln.

This module is intentionally not wired into the poller or systemd service.
It turns a remote model into an untrusted planner: the model can request only
three exact file operations and never receives a shell, process, network or
Git tool.  A successful loop produces a *candidate*, not a completed Kain
delivery.  ``delivery_verifier.py`` remains the only component that can issue
a trusted delivery receipt after separate runtime isolation gates are proven.
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import re
import stat
import subprocess
import tempfile
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from pathlib import Path, PurePosixPath
from typing import Callable, Mapping, Sequence

from cloud.kain.delivery_verifier import (
    Acceptance,
    JobBinding,
    VerificationBlocked,
    parse_acceptance,
    parse_job_binding,
)


RUNNER_ID = "kain-vaxel-runner-v1"
PROMPT_VERSION = "kain-bounded-git-edit-v1"
WORKSPACE = "zeus"
EXECUTOR = "kain-runner"
_TOOL_CALL_ID = re.compile(r"^[A-Za-z0-9_-]{1,128}$")
_PROJECT_REF = re.compile(r"^[a-z0-9]{20}$")
_SCOPED_KEY = re.compile(r"^sb_secret_[A-Za-z0-9_-]{10,246}$")
_FORBIDDEN_BASENAMES = frozenset({
    ".env", "id_rsa", "id_ed25519", "credentials", "credentials.json",
    "secrets", "secrets.json", "token", "tokens.json",
})
_FORBIDDEN_SUFFIXES = (".pem", ".key", ".p12", ".pfx")
_MAX_READ_BYTES = 256_000
_MAX_REQUEST_BYTES = 1_000_000
_SECRET_PATTERNS = (
    re.compile(r"-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----"),
    re.compile(r"\bsb_secret_[A-Za-z0-9_-]{12,}"),
    re.compile(r"\bsk-(?:proj-)?[A-Za-z0-9_-]{16,}"),
    re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._~+/-]{16,}"),
    re.compile(
        r"eyJhbGciOi[A-Za-z0-9_-]{10,}\."
        r"eyJ[A-Za-z0-9_-]*cm9sZSI6InNlcnZpY2Vfcm9sZS[A-Za-z0-9_-]*"
    ),
)


class RunnerBlocked(RuntimeError):
    """The bounded model loop failed closed."""


@dataclass(frozen=True)
class RunnerPlan:
    goal: str
    read_paths: tuple[str, ...]
    acceptance: Acceptance
    acceptance_value: Mapping[str, object]
    max_rounds: int
    max_tokens_per_round: int
    budget_cap_sek: float
    expected_provider: str
    expected_model: str
    payload_sha256: str


@dataclass(frozen=True)
class VaxelReceipt:
    anrop_id: str
    trace_id: str
    provider: str
    model: str
    input_tokens: int
    output_tokens: int
    cache_read_input_tokens: int
    cache_creation_input_tokens: int
    cost_sek: float


Transport = Callable[[str, Mapping[str, str], bytes, int], tuple[int, bytes]]


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """Never construct a redirected request carrying the scoped API key."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: ANN001
        return None


def _canonical_json(value: object) -> bytes:
    return json.dumps(
        value,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
        allow_nan=False,
    ).encode("utf-8")


def _sha256(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def _contains_secret(text: str) -> bool:
    return any(pattern.search(text) for pattern in _SECRET_PATTERNS)


def _safe_path(value: object) -> str:
    if not isinstance(value, str) or not value or "\\" in value or "\x00" in value:
        raise RunnerBlocked("path must be a non-empty canonical POSIX path")
    if unicodedata.normalize("NFC", value) != value:
        raise RunnerBlocked("path is not Unicode-canonical")
    path = PurePosixPath(value)
    if path.is_absolute() or value == "." or path.as_posix() != value:
        raise RunnerBlocked("path must be relative and canonical")
    if any(part in ("", ".", "..") for part in path.parts):
        raise RunnerBlocked("path traversal is forbidden")
    folded = [part.casefold() for part in path.parts]
    basename = folded[-1]
    if ".git" in folded or any(ord(char) < 32 or ord(char) == 127 for char in value):
        raise RunnerBlocked("Git metadata and control-character paths are forbidden")
    if (
        basename in _FORBIDDEN_BASENAMES
        or basename.startswith(".env.")
        or basename.endswith(_FORBIDDEN_SUFFIXES)
        or any(part in {".ssh", ".aws", "secrets", "credentials"} for part in folded)
    ):
        raise RunnerBlocked("credential-bearing paths are forbidden")
    return value


def _path_list(value: object, field: str) -> tuple[str, ...]:
    if not isinstance(value, list) or not value:
        raise RunnerBlocked(f"{field} must be a non-empty list")
    paths = tuple(_safe_path(path) for path in value)
    if len(set(paths)) != len(paths) or len({path.casefold() for path in paths}) != len(paths):
        raise RunnerBlocked(f"{field} contains duplicate or case-colliding paths")
    return paths


def parse_runner_plan(value: object, binding: JobBinding) -> RunnerPlan:
    expected = {
        "schema_version", "kind", "goal", "read_paths", "acceptance",
        "max_rounds", "max_tokens_per_round", "budget_cap_sek",
        "expected_provider", "expected_model",
    }
    if not isinstance(value, dict) or set(value) != expected:
        raise RunnerBlocked("runner plan fields do not match bounded_git_edit_v1")
    if value["schema_version"] != 1 or value["kind"] != "bounded_git_edit_v1":
        raise RunnerBlocked("unsupported runner plan")
    goal = value["goal"]
    if not isinstance(goal, str) or not 10 <= len(goal.strip()) <= 8_000:
        raise RunnerBlocked("goal must contain 10-8000 characters")
    if _contains_secret(goal):
        raise RunnerBlocked("goal appears to contain a credential")
    read_paths = _path_list(value["read_paths"], "read_paths")
    try:
        acceptance = parse_acceptance(value["acceptance"])
    except VerificationBlocked as exc:
        raise RunnerBlocked(str(exc)) from None
    for path in (*read_paths, *acceptance.allowed_paths):
        _safe_path(path)
    for field, lower, upper in (
        ("max_rounds", 1, 20),
        ("max_tokens_per_round", 64, 8_192),
    ):
        number = value[field]
        if not isinstance(number, int) or isinstance(number, bool) or not lower <= number <= upper:
            raise RunnerBlocked(f"invalid {field}")
    cap = value["budget_cap_sek"]
    if (
        not isinstance(cap, (int, float))
        or isinstance(cap, bool)
        or not math.isfinite(float(cap))
        or not 0 < float(cap) <= 25
    ):
        raise RunnerBlocked("budget_cap_sek must be finite, positive and at most 25")
    provider = value["expected_provider"]
    model = value["expected_model"]
    if provider != "moonshot" or model != "kimi-k3":
        raise RunnerBlocked("the v1 runner requires exactly moonshot/kimi-k3")
    payload_sha256 = _sha256(_canonical_json(value))
    if payload_sha256 != binding.payload_sha256:
        raise RunnerBlocked("runner plan hash differs from the bound payload")
    return RunnerPlan(
        goal=goal.strip(),
        read_paths=read_paths,
        acceptance=acceptance,
        acceptance_value=dict(value["acceptance"]),
        max_rounds=value["max_rounds"],
        max_tokens_per_round=value["max_tokens_per_round"],
        budget_cap_sek=float(cap),
        expected_provider=provider,
        expected_model=model,
        payload_sha256=payload_sha256,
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
        "GIT_CONFIG_KEY_1": "core.hooksPath",
        "GIT_CONFIG_VALUE_1": "/dev/null",
        "GIT_CONFIG_KEY_2": "core.untrackedCache",
        "GIT_CONFIG_VALUE_2": "false",
    }


def _git(worktree: Path, *args: str) -> bytes:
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
        raise RunnerBlocked("trusted Git preflight failed")
    return process.stdout


def _preflight_worktree(worktree: Path, binding: JobBinding) -> None:
    if (
        not worktree.is_absolute()
        or worktree.is_symlink()
        or not worktree.is_dir()
        or worktree.resolve(strict=True) != worktree
    ):
        raise RunnerBlocked("worktree must be an absolute non-symlink directory")
    head = _git(worktree, "rev-parse", "HEAD").decode("ascii").strip()
    tree = _git(worktree, "rev-parse", f"{binding.base_commit}^{{tree}}").decode("ascii").strip()
    if head != binding.base_commit or tree != binding.base_tree:
        raise RunnerBlocked("worktree differs from the bound Git base")
    status = _git(
        worktree, "status", "--porcelain=v2", "-z", "--untracked-files=all",
        "--ignored=matching",
    )
    if status:
        raise RunnerBlocked("worktree must be clean before the model loop")


class BoundedFiles:
    """Serial, exact-path file tools for an untrusted remote planner."""

    def __init__(self, root: Path, plan: RunnerPlan):
        self.root = root
        self.plan = plan
        self.read_paths = frozenset(plan.read_paths) | frozenset(plan.acceptance.allowed_paths)
        self.write_paths = frozenset(plan.acceptance.allowed_paths)
        self._base: dict[str, tuple[bool, int]] = {}
        self._mutations: dict[str, tuple[str, int]] = {}
        for path in self.write_paths:
            target = self.root / path
            if target.is_symlink():
                raise RunnerBlocked("symlink file targets are forbidden")
            try:
                info = target.lstat()
            except FileNotFoundError:
                self._base[path] = (False, 0)
                continue
            if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                raise RunnerBlocked("allowed write targets must be single-link regular files")
            self._base[path] = (True, info.st_size)

    def _target(self, path_value: object, *, write: bool) -> tuple[str, Path]:
        path = _safe_path(path_value)
        allowed = self.write_paths if write else self.read_paths
        if path not in allowed:
            raise RunnerBlocked("tool requested a path outside its exact allowlist")
        target = self.root / path
        parent = target.parent
        relative = PurePosixPath(path)
        current = self.root
        for part in relative.parts[:-1]:
            current = current / part
            if not current.exists() or current.is_symlink() or not current.is_dir():
                raise RunnerBlocked("tool path parent is missing, non-directory or symlinked")
        if parent != current:
            raise RunnerBlocked("tool path parent could not be resolved safely")
        if target.is_symlink():
            raise RunnerBlocked("symlink file targets are forbidden")
        return path, target

    @staticmethod
    def _fsync_directory(directory: Path) -> None:
        descriptor = os.open(directory, os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
        try:
            os.fsync(descriptor)
        finally:
            os.close(descriptor)

    def read_file(self, arguments: object) -> str:
        if not isinstance(arguments, dict) or set(arguments) != {"path"}:
            raise RunnerBlocked("read_file arguments do not match v1")
        path, target = self._target(arguments["path"], write=False)
        try:
            info = target.lstat()
        except FileNotFoundError:
            return json.dumps({"path": path, "exists": False}, separators=(",", ":"))
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise RunnerBlocked("read_file target must be a single-link regular file")
        if info.st_size > min(self.plan.acceptance.max_file_bytes, _MAX_READ_BYTES):
            raise RunnerBlocked("read_file target exceeds the task file-size limit")
        try:
            content = target.read_text(encoding="utf-8")
        except (OSError, UnicodeError):
            raise RunnerBlocked("read_file target is not readable UTF-8 text") from None
        if _contains_secret(content):
            raise RunnerBlocked("read_file target appears to contain a credential")
        return json.dumps(
            {"path": path, "exists": True, "content": content},
            ensure_ascii=False,
            separators=(",", ":"),
        )

    def write_file(self, arguments: object) -> str:
        if not isinstance(arguments, dict) or set(arguments) != {"path", "content"}:
            raise RunnerBlocked("write_file arguments do not match v1")
        path, target = self._target(arguments["path"], write=True)
        base_exists, _ = self._base[path]
        operation = "modify" if base_exists else "add"
        if operation not in self.plan.acceptance.allowed_operations:
            raise RunnerBlocked(f"{operation} is outside acceptance")
        content = arguments["content"]
        if not isinstance(content, str) or "\x00" in content:
            raise RunnerBlocked("write_file content must be UTF-8 text without NUL")
        data = content.encode("utf-8")
        if len(data) > self.plan.acceptance.max_file_bytes:
            raise RunnerBlocked("write_file content exceeds the task file-size limit")
        if _contains_secret(content):
            raise RunnerBlocked("write_file content appears to contain a credential")
        allowed_modes = self.plan.acceptance.allowed_modes[path]
        if target.exists():
            info = target.lstat()
            if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                raise RunnerBlocked("write_file target must be a single-link regular file")
            mode = stat.S_IMODE(info.st_mode)
            if mode not in allowed_modes:
                raise RunnerBlocked("existing file mode is outside acceptance")
        else:
            mode = 0o644 if 0o644 in allowed_modes else min(allowed_modes)
        descriptor, temporary = tempfile.mkstemp(prefix=".kain-write-", dir=target.parent)
        try:
            os.fchmod(descriptor, mode)
            with os.fdopen(descriptor, "wb", closefd=True) as stream:
                descriptor = -1
                stream.write(data)
                stream.flush()
                os.fsync(stream.fileno())
            if target.is_symlink():
                raise RunnerBlocked("write_file target became a symlink")
            os.replace(temporary, target)
            temporary = ""
            self._fsync_directory(target.parent)
        finally:
            if descriptor >= 0:
                os.close(descriptor)
            if temporary:
                try:
                    os.unlink(temporary)
                except FileNotFoundError:
                    pass
        self._mutations[path] = (operation, len(data))
        return json.dumps({"path": path, "written_bytes": len(data)}, separators=(",", ":"))

    def delete_file(self, arguments: object) -> str:
        if not isinstance(arguments, dict) or set(arguments) != {"path"}:
            raise RunnerBlocked("delete_file arguments do not match v1")
        if "delete" not in self.plan.acceptance.allowed_operations:
            raise RunnerBlocked("deleting a file is outside acceptance")
        path, target = self._target(arguments["path"], write=True)
        base_exists, base_size = self._base[path]
        if not base_exists:
            raise RunnerBlocked("deleting a newly added path is outside the v1 runner")
        try:
            info = target.lstat()
        except FileNotFoundError:
            raise RunnerBlocked("delete_file target does not exist") from None
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise RunnerBlocked("delete_file target must be a single-link regular file")
        target.unlink()
        self._fsync_directory(target.parent)
        self._mutations[path] = ("delete", base_size)
        return json.dumps({"path": path, "deleted": True}, separators=(",", ":"))

    def preflight_mutation(self, name: str, arguments: Mapping[str, object]) -> None:
        """Check the sole mutating call before any call in its batch is applied."""
        path, target = self._target(arguments["path"], write=True)
        base_exists, _ = self._base[path]
        if name == "write_file":
            operation = "modify" if base_exists else "add"
            if operation not in self.plan.acceptance.allowed_operations:
                raise RunnerBlocked(f"{operation} is outside acceptance")
            if target.exists():
                info = target.lstat()
                if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                    raise RunnerBlocked("write_file target must be a single-link regular file")
                if stat.S_IMODE(info.st_mode) not in self.plan.acceptance.allowed_modes[path]:
                    raise RunnerBlocked("existing file mode is outside acceptance")
            elif base_exists and self._mutations.get(path, (None, 0))[0] != "delete":
                raise RunnerBlocked("write_file target disappeared outside the tool loop")
            return
        if "delete" not in self.plan.acceptance.allowed_operations or not base_exists:
            raise RunnerBlocked("delete is outside acceptance")
        try:
            info = target.lstat()
        except FileNotFoundError:
            raise RunnerBlocked("delete_file target does not exist") from None
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
            raise RunnerBlocked("delete_file target must be a single-link regular file")

    def validate_batch_limits(self, calls: Sequence[tuple[str, str, object]]) -> None:
        """Prove the whole parallel batch fits before applying its first write."""
        projected = dict(self._mutations)
        for _, name, raw_arguments in calls:
            if name == "read_file":
                continue
            arguments = raw_arguments if isinstance(raw_arguments, dict) else {}
            path = str(arguments.get("path"))
            base_exists, base_size = self._base[path]
            if name == "write_file":
                operation = "modify" if base_exists else "add"
                if operation not in self.plan.acceptance.allowed_operations:
                    raise RunnerBlocked(f"{operation} is outside acceptance")
                projected[path] = (operation, len(str(arguments["content"]).encode("utf-8")))
            else:
                if "delete" not in self.plan.acceptance.allowed_operations or not base_exists:
                    raise RunnerBlocked("delete is outside acceptance")
                projected[path] = ("delete", base_size)
        if len(projected) > self.plan.acceptance.max_files:
            raise RunnerBlocked("parallel tool batch exceeds the accepted file count")
        if sum(size for _, size in projected.values()) > self.plan.acceptance.max_total_bytes:
            raise RunnerBlocked("parallel tool batch exceeds the accepted total size")


def _default_transport(url: str, headers: Mapping[str, str], body: bytes,
                       timeout_s: int) -> tuple[int, bytes]:
    request = urllib.request.Request(url, data=body, headers=dict(headers), method="POST")
    opener = urllib.request.build_opener(_NoRedirect())
    try:
        with opener.open(request, timeout=timeout_s) as response:
            return response.status, response.read(2_000_001)
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read(2_000_001)
    except OSError as exc:
        raise RunnerBlocked(f"Vaxel transport outcome is unknown ({type(exc).__name__})") from None


class VaxelClient:
    """Single-attempt client using only a scoped ``sb_secret_`` API key."""

    def __init__(self, *, url: str, api_key: str, project_ref: str,
                 transport: Transport = _default_transport, timeout_s: int = 150):
        parsed = urllib.parse.urlsplit(url)
        expected_host = f"{project_ref}.supabase.co"
        if (
            not _PROJECT_REF.fullmatch(project_ref)
            or parsed.scheme != "https"
            or parsed.hostname != expected_host
            or parsed.port is not None
            or parsed.username is not None
            or parsed.password is not None
            or parsed.path != "/functions/v1/vaxel"
            or parsed.query
            or parsed.fragment
        ):
            raise RunnerBlocked("Vaxel URL is not the pinned Supabase function origin")
        if (
            not isinstance(api_key, str)
            or not _SCOPED_KEY.fullmatch(api_key)
        ):
            raise RunnerBlocked("Vaxel key must be a scoped sb_secret key")
        if not 1 <= timeout_s <= 180:
            raise RunnerBlocked("Vaxel timeout is outside policy")
        self.url = url
        self._api_key = api_key
        self._transport = transport
        self.timeout_s = timeout_s

    def complete(self, request_value: Mapping[str, object]) -> Mapping[str, object]:
        body = _canonical_json(request_value)
        if len(body) > _MAX_REQUEST_BYTES:
            raise RunnerBlocked("Vaxel request exceeded the bounded transcript size")
        status, raw = self._transport(
            self.url,
            {"Content-Type": "application/json", "apikey": self._api_key},
            body,
            self.timeout_s,
        )
        if len(raw) > 2_000_000:
            raise RunnerBlocked("Vaxel response exceeded the size limit")
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except (UnicodeError, ValueError):
            raise RunnerBlocked("Vaxel returned malformed JSON") from None
        if status != 200:
            code = parsed.get("fel") if isinstance(parsed, dict) else None
            raise RunnerBlocked(f"Vaxel rejected the turn (HTTP {status}, {code or 'unknown'})")
        if not isinstance(parsed, dict):
            raise RunnerBlocked("Vaxel response must be an object")
        return parsed


def _tool_definitions() -> list[dict[str, object]]:
    path = {"type": "string", "minLength": 1, "maxLength": 500}
    return [
        {
            "name": "read_file",
            "description": "Read one explicitly allowed UTF-8 repository file.",
            "input_schema": {
                "type": "object", "additionalProperties": False,
                "required": ["path"], "properties": {"path": path},
            },
        },
        {
            "name": "write_file",
            "description": "Atomically replace one explicitly allowed UTF-8 file.",
            "input_schema": {
                "type": "object", "additionalProperties": False,
                "required": ["path", "content"],
                "properties": {"path": path, "content": {"type": "string"}},
            },
        },
        {
            "name": "delete_file",
            "description": "Delete one explicitly allowed regular file.",
            "input_schema": {
                "type": "object", "additionalProperties": False,
                "required": ["path"], "properties": {"path": path},
            },
        },
    ]


def _system_prompt(plan: RunnerPlan, binding: JobBinding) -> str:
    return (
        "You are an untrusted coding planner in Project Zeus. Work only through "
        "the supplied file tools. You have no shell, process, network, Git, package "
        "or secret access. Never claim that a task is verified, delivered, merged, "
        "installed or complete. Read what you need, make only the requested bounded "
        "file edits, then return a brief candidate summary.\n"
        f"Bound job: {binding.job_id}; base: {binding.base_commit}.\n"
        f"Readable paths: {json.dumps(plan.read_paths, ensure_ascii=False)}\n"
        f"Writable paths: {json.dumps(plan.acceptance.allowed_paths, ensure_ascii=False)}\n"
        f"Allowed operations: {json.dumps(sorted(plan.acceptance.allowed_operations))}"
    )


def _request(*, plan: RunnerPlan, binding: JobBinding, messages: Sequence[dict],
             round_number: int) -> dict[str, object]:
    return {
        "contract_version": 2,
        "workspace": WORKSPACE,
        "task_id": binding.job_id,
        "klass": "koda-liten" if plan.acceptance.max_files <= 3 else "koda-stor",
        "trace_id": f"kain:{binding.job_id}:{binding.fence}:{round_number}",
        "prompt_version": PROMPT_VERSION,
        "idempotency_key": f"kain:{binding.job_id}:{binding.attempt}:{binding.fence}:{round_number}",
        "exekverare": EXECUTOR,
        "request": {
            "system": _system_prompt(plan, binding),
            "messages": list(messages),
            "tools": _tool_definitions(),
            "tool_choice": {"type": "auto"},
            "max_tokens": plan.max_tokens_per_round,
        },
    }


def _nonnegative_int(value: object, field: str) -> int:
    if not isinstance(value, int) or isinstance(value, bool) or value < 0:
        raise RunnerBlocked(f"Vaxel response has invalid {field}")
    return value


def _validate_turn(value: Mapping[str, object], *, expected_trace: str,
                   expected_class: str,
                   plan: RunnerPlan) -> tuple[list[dict], VaxelReceipt]:
    required = {
        "contract_version", "anrop_id", "trace_id", "workspace", "klass",
        "provider", "model", "steg", "content", "stop_reason", "usage",
        "kostnad_sek", "topp", "hoppade",
    }
    if set(value) != required or value.get("contract_version") != 2:
        raise RunnerBlocked("Vaxel success fields do not match contract v2")
    if (
        value.get("trace_id") != expected_trace
        or value.get("workspace") != WORKSPACE
        or value.get("klass") != expected_class
    ):
        raise RunnerBlocked("Vaxel response binding mismatch")
    if value.get("provider") != plan.expected_provider or value.get("model") != plan.expected_model:
        raise RunnerBlocked("Vaxel selected a provider/model outside the pinned Kimi plan")
    anrop_id = value.get("anrop_id")
    try:
        import uuid
        parsed_id = uuid.UUID(str(anrop_id))
    except (ValueError, AttributeError, TypeError):
        raise RunnerBlocked("Vaxel response has invalid anrop_id") from None
    if str(parsed_id) != anrop_id:
        raise RunnerBlocked("Vaxel response has non-canonical anrop_id")
    if (
        not isinstance(value.get("steg"), int)
        or isinstance(value.get("steg"), bool)
        or int(value["steg"]) < 1
        or not isinstance(value.get("topp"), bool)
        or not (value.get("stop_reason") is None or isinstance(value.get("stop_reason"), str))
    ):
        raise RunnerBlocked("Vaxel response has malformed routing metadata")
    skipped = value.get("hoppade")
    if not isinstance(skipped, list) or any(
        not isinstance(item, dict)
        or set(item) != {"provider", "model", "orsak"}
        or any(not isinstance(item[field], str) for field in ("provider", "model", "orsak"))
        for item in skipped
    ):
        raise RunnerBlocked("Vaxel response has malformed skipped-route metadata")
    content = value.get("content")
    if not isinstance(content, list):
        raise RunnerBlocked("Vaxel response content must be a list")
    blocks: list[dict] = []
    call_ids: set[str] = set()
    for block in content:
        if not isinstance(block, dict) or block.get("type") not in {"text", "tool_use"}:
            raise RunnerBlocked("Vaxel returned an unsupported content block")
        if block["type"] == "text":
            if set(block) != {"type", "text"} or not isinstance(block.get("text"), str):
                raise RunnerBlocked("Vaxel returned a malformed text block")
            if _contains_secret(block["text"]):
                raise RunnerBlocked("Vaxel returned text that appears to contain a credential")
        else:
            if set(block) != {"type", "id", "name", "input"}:
                raise RunnerBlocked("Vaxel returned a malformed tool block")
            call_id = block.get("id")
            if not isinstance(call_id, str) or not _TOOL_CALL_ID.fullmatch(call_id) or call_id in call_ids:
                raise RunnerBlocked("Vaxel returned an invalid or duplicate tool-call id")
            if block.get("name") not in {"read_file", "write_file", "delete_file"}:
                raise RunnerBlocked("Vaxel requested an unknown tool")
            call_ids.add(call_id)
        blocks.append(dict(block))
    usage = value.get("usage")
    if not isinstance(usage, dict):
        raise RunnerBlocked("Vaxel response usage must be an object")
    allowed_usage = {
        "input_tokens", "output_tokens", "cache_read_input_tokens",
        "cache_creation_input_tokens",
    }
    if set(usage) - allowed_usage or not {"input_tokens", "output_tokens"}.issubset(usage):
        raise RunnerBlocked("Vaxel response usage fields do not match contract v2")
    cost = value.get("kostnad_sek")
    if (
        not isinstance(cost, (int, float))
        or isinstance(cost, bool)
        or not math.isfinite(float(cost))
        or float(cost) < 0
    ):
        raise RunnerBlocked("Vaxel response has invalid cost")
    receipt = VaxelReceipt(
        anrop_id=str(anrop_id),
        trace_id=expected_trace,
        provider=plan.expected_provider,
        model=plan.expected_model,
        input_tokens=_nonnegative_int(usage["input_tokens"], "input_tokens"),
        output_tokens=_nonnegative_int(usage["output_tokens"], "output_tokens"),
        cache_read_input_tokens=_nonnegative_int(usage.get("cache_read_input_tokens", 0), "cache_read_input_tokens"),
        cache_creation_input_tokens=_nonnegative_int(usage.get("cache_creation_input_tokens", 0), "cache_creation_input_tokens"),
        cost_sek=float(cost),
    )
    return blocks, receipt


def _validate_batch(blocks: Sequence[dict], files: BoundedFiles) -> list[tuple[str, str, object]]:
    calls: list[tuple[str, str, object]] = []
    mutated_paths: set[str] = set()
    for block in blocks:
        if block["type"] != "tool_use":
            continue
        name = str(block["name"])
        arguments = block["input"]
        if not isinstance(arguments, dict):
            raise RunnerBlocked("tool input must be an object")
        expected_fields = {"path", "content"} if name == "write_file" else {"path"}
        if set(arguments) != expected_fields:
            raise RunnerBlocked(f"{name} arguments do not match v1")
        path = _safe_path(arguments.get("path"))
        files._target(path, write=name != "read_file")
        if name in {"write_file", "delete_file"}:
            if path in mutated_paths:
                raise RunnerBlocked("parallel tool batch contains conflicting writes")
            mutated_paths.add(path)
        if name == "write_file":
            content = arguments.get("content")
            if not isinstance(content, str) or len(content.encode("utf-8")) > files.plan.acceptance.max_file_bytes:
                raise RunnerBlocked("write_file content is invalid or too large")
            if _contains_secret(content):
                raise RunnerBlocked("write_file content appears to contain a credential")
        calls.append((str(block["id"]), name, arguments))
    if len(mutated_paths) > 1:
        raise RunnerBlocked("v1 permits at most one mutating tool call per batch")
    files.validate_batch_limits(calls)
    for _, name, arguments in calls:
        if name != "read_file":
            files.preflight_mutation(name, arguments)
    return calls


def run_candidate(*, worktree: Path, binding_value: object, plan_value: object,
                  client: VaxelClient) -> dict[str, object]:
    """Run a bounded model loop and return an unverified candidate summary."""
    try:
        binding = parse_job_binding(binding_value)
    except VerificationBlocked as exc:
        raise RunnerBlocked(str(exc)) from None
    if binding.agent_profile != "kain-main":
        raise RunnerBlocked("the v1 runner accepts only the kain-main profile")
    plan = parse_runner_plan(plan_value, binding)
    _preflight_worktree(worktree, binding)
    files = BoundedFiles(worktree, plan)
    messages: list[dict] = [{"role": "user", "content": plan.goal}]
    receipts: list[VaxelReceipt] = []
    final_text = ""

    for round_number in range(1, plan.max_rounds + 1):
        request = _request(
            plan=plan, binding=binding, messages=messages,
            round_number=round_number,
        )
        trace = str(request["trace_id"])
        raw_turn = client.complete(request)
        blocks, receipt = _validate_turn(
            raw_turn,
            expected_trace=trace,
            expected_class=str(request["klass"]),
            plan=plan,
        )
        receipts.append(receipt)
        spent = sum(item.cost_sek for item in receipts)
        if spent > plan.budget_cap_sek + 1e-9:
            raise RunnerBlocked("reported Vaxel cost exceeded the task cap; no tool call was applied")
        calls = _validate_batch(blocks, files)
        text_blocks = [block["text"] for block in blocks if block["type"] == "text"]
        if not calls:
            final_text = "\n".join(text_blocks).strip()
            if not final_text:
                raise RunnerBlocked("model stopped without a candidate summary or tool call")
            break
        messages.append({"role": "assistant", "content": blocks})
        # Parallel calls have no ordering guarantee. Resolve every read before
        # the batch's sole possible mutation so a later read failure cannot
        # leave an earlier write behind.
        outputs: dict[str, str] = {}
        for call_id, name, arguments in calls:
            if name == "read_file":
                outputs[call_id] = files.read_file(arguments)
        for call_id, name, arguments in calls:
            if name == "write_file":
                outputs[call_id] = files.write_file(arguments)
            elif name == "delete_file":
                outputs[call_id] = files.delete_file(arguments)
        results: list[dict[str, object]] = []
        for call_id, name, arguments in calls:
            results.append({
                "type": "tool_result",
                "tool_use_id": call_id,
                "content": outputs[call_id],
            })
        messages.append({"role": "user", "content": results})
    else:
        raise RunnerBlocked("model did not stop within max_rounds")

    return {
        "schema_version": 1,
        "kind": "kain_candidate_v1",
        "outcome": "candidate_unverified",
        "runner_id": RUNNER_ID,
        "job_id": binding.job_id,
        "fence": binding.fence,
        "attempt": binding.attempt,
        "payload_sha256": plan.payload_sha256,
        "base_commit": binding.base_commit,
        "acceptance_sha256": plan.acceptance.sha256,
        "summary": final_text[:2_000],
        "rounds": len(receipts),
        "tokens_in": sum(item.input_tokens + item.cache_read_input_tokens + item.cache_creation_input_tokens for item in receipts),
        "tokens_out": sum(item.output_tokens for item in receipts),
        "cost_sek": round(sum(item.cost_sek for item in receipts), 4),
        "vaxel_receipts": [receipt.__dict__ for receipt in receipts],
        "requires_trusted_delivery_verification": True,
    }
