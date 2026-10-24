"""Authenticated, read-only GitHub reconciliation for the Kimi Claw pilot.

The reader has one fixed repository and one fixed API origin. It only performs
bounded GET requests and returns the exact snapshot accepted by
kimi_claw_adapter.reconcile_restart. It contains no dispatch path.
"""

from __future__ import annotations

from collections.abc import Mapping
import hashlib
import http.client
import json
import math
import re
import ssl

try:
    from . import kimi_claw_adapter as _pilot
except ImportError:
    import kimi_claw_adapter as _pilot


API_HOST = "api.github.com"
API_VERSION = "2026-03-10"
REPOSITORY = "Carneteg/Project-Zeus"
WEB_ORIGIN = "https://github.com"
PER_PAGE = 100
MAX_FILES = 200
MAX_PAGES = 2
MAX_RESPONSE_BYTES = 512_000
SHA_RE = re.compile(r"^[0-9a-f]{40}$")
_CONNECTION_FACTORY = http.client.HTTPSConnection


class KimiClawGitHubError(RuntimeError):
    """A fixed, secret-free GitHub reconciliation failure."""


def _fail(message: str) -> None:
    raise KimiClawGitHubError(message)


def _validate_inputs(*, token: str, pr_number: int, expected_head_sha: str,
                     timeout_seconds: float) -> None:
    if (type(token) is not str or not 20 <= len(token) <= 255 or
            any(character.isspace() or ord(character) < 32 for character in token)):
        _fail("invalid GitHub credential")
    if type(pr_number) is not int or pr_number < 1:
        _fail("invalid pull request number")
    if type(expected_head_sha) is not str or not SHA_RE.fullmatch(expected_head_sha):
        _fail("invalid expected head SHA")
    if (type(timeout_seconds) not in (int, float) or
            not math.isfinite(timeout_seconds) or
            not 1 <= timeout_seconds <= 30):
        _fail("invalid GitHub timeout")


def _headers(token: str) -> dict[str, str]:
    return {
        "Accept": "application/vnd.github+json",
        "Accept-Encoding": "identity",
        "Authorization": "Bearer " + token,
        "Host": API_HOST,
        "User-Agent": "Project-Zeus-Kimi-Claw-Reconciler/1",
        "X-GitHub-Api-Version": API_VERSION,
    }


def _header_values(headers, name: str) -> list[str]:
    getter = getattr(headers, "get_all", None)
    if callable(getter):
        values = getter(name)
        return [] if values is None else list(values)
    value = headers.get(name)
    return [] if value is None else [value]


def _decode_response(response, *, expected_container: type) -> object:
    status = getattr(response, "status", None)
    if type(status) is not int or status != 200:
        _fail("GitHub read rejected")
    headers = getattr(response, "headers", None)
    if headers is None or not hasattr(headers, "get"):
        _fail("GitHub response framing rejected")

    content_type = headers.get("Content-Type")
    if (type(content_type) is not str or
            content_type.split(";", 1)[0].strip().lower() != "application/json"):
        _fail("GitHub response type rejected")
    encodings = _header_values(headers, "Content-Encoding")
    if encodings and [value.strip().lower() for value in encodings] != ["identity"]:
        _fail("GitHub response encoding rejected")
    lengths = _header_values(headers, "Content-Length")
    transfers = _header_values(headers, "Transfer-Encoding")
    if len(lengths) > 1 or len(transfers) > 1 or (lengths and transfers):
        _fail("GitHub response framing rejected")
    declared_length = None
    if lengths:
        raw_length = lengths[0]
        if type(raw_length) is not str or not raw_length.isascii() or not raw_length.isdigit():
            _fail("GitHub response framing rejected")
        declared_length = int(raw_length)
        if declared_length > MAX_RESPONSE_BYTES:
            _fail("GitHub response too large")
    if transfers and transfers[0].strip().lower() != "chunked":
        _fail("GitHub response framing rejected")

    try:
        raw = response.read(MAX_RESPONSE_BYTES + 1)
    except Exception:
        _fail("GitHub response read failed")
    if type(raw) is not bytes or len(raw) > MAX_RESPONSE_BYTES:
        _fail("GitHub response too large")
    if declared_length is not None and len(raw) != declared_length:
        _fail("GitHub response framing rejected")
    try:
        value = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        _fail("GitHub response JSON rejected")
    if type(value) is not expected_container:
        _fail("GitHub response shape rejected")
    return value


def _get_json(path: str, *, token: str, timeout_seconds: float,
              expected_container: type) -> object:
    if type(path) is not str or not path.startswith(
            "/repos/Carneteg/Project-Zeus/pulls/"):
        _fail("GitHub path rejected")
    if "://" in path or "\\" in path or "#" in path:
        _fail("GitHub path rejected")
    connection = None
    try:
        connection = _CONNECTION_FACTORY(
            API_HOST, 443, timeout=timeout_seconds,
            context=ssl.create_default_context(),
        )
        connection.request("GET", path, body=None, headers=_headers(token))
        response = connection.getresponse()
        return _decode_response(response, expected_container=expected_container)
    except KimiClawGitHubError:
        raise
    except Exception:
        _fail("GitHub transport failed")
    finally:
        if connection is not None:
            try:
                connection.close()
            except Exception:
                pass


def _pr_path(pr_number: int) -> str:
    return f"/repos/{REPOSITORY}/pulls/{pr_number}"


def _files_path(pr_number: int, page: int) -> str:
    return (
        f"/repos/{REPOSITORY}/pulls/{pr_number}/files"
        f"?per_page={PER_PAGE}&page={page}"
    )


def _nested(mapping: Mapping[str, object], key: str) -> Mapping[str, object]:
    value = mapping.get(key)
    if not isinstance(value, Mapping):
        _fail("GitHub pull request metadata rejected")
    return value


def _validated_pr(metadata: Mapping[str, object], *, pr_number: int,
                  base_sha: str, expected_head_sha: str) -> tuple[object, ...]:
    canonical_url = f"{WEB_ORIGIN}/{REPOSITORY}/pull/{pr_number}"
    base = _nested(metadata, "base")
    head = _nested(metadata, "head")
    head_repo = _nested(head, "repo")
    changed_files = metadata.get("changed_files")
    if (
        type(metadata.get("number")) is not int
        or metadata.get("number") != pr_number
        or metadata.get("html_url") != canonical_url
        or metadata.get("state") != "open"
        or metadata.get("draft") is not True
        or metadata.get("merged") is not False
        or metadata.get("merged_at") is not None
        or base.get("sha") != base_sha
        or head.get("sha") != expected_head_sha
        or head_repo.get("full_name") != REPOSITORY
        or type(changed_files) is not int
        or not 1 <= changed_files <= MAX_FILES
    ):
        _fail("GitHub pull request metadata rejected")
    return (
        metadata.get("number"), metadata.get("html_url"), metadata.get("state"),
        metadata.get("draft"), metadata.get("merged"), metadata.get("merged_at"),
        base.get("sha"), head.get("sha"), head_repo.get("full_name"),
        changed_files,
    )


def _read_files(*, token: str, pr_number: int, changed_files: int,
                timeout_seconds: float) -> list[str]:
    page_count = (changed_files + PER_PAGE - 1) // PER_PAGE
    if not 1 <= page_count <= MAX_PAGES:
        _fail("GitHub file pagination rejected")
    paths: list[str] = []
    for page in range(1, page_count + 1):
        data = _get_json(
            _files_path(pr_number, page), token=token,
            timeout_seconds=timeout_seconds, expected_container=list,
        )
        expected_count = min(PER_PAGE, changed_files - len(paths))
        if len(data) != expected_count:
            _fail("GitHub file pagination rejected")
        for item in data:
            if not isinstance(item, Mapping):
                _fail("GitHub file metadata rejected")
            filename = item.get("filename")
            # The pilot creates one new result artifact. Accepting modified or
            # renamed would widen that contract, while removed proves the path
            # is absent from head. previous_filename is therefore ambiguous
            # even if a malformed response claims status=added.
            if (
                type(filename) is not str
                or not filename
                or item.get("status") != "added"
                or "previous_filename" in item
            ):
                _fail("GitHub file metadata rejected")
            if filename in paths:
                _fail("GitHub file metadata rejected")
            paths.append(filename)
    if len(paths) != changed_files:
        _fail("GitHub file pagination rejected")
    return paths


def fetch_restart_snapshot(
    task: _pilot.PilotTask,
    *,
    pr_number: int,
    expected_head_sha: str,
    token: str,
    agent_id: str = "zeus-pilot",
    timeout_seconds: float = 10,
) -> dict[str, object]:
    """Return only PR #188's strict reconciliation snapshot shape."""
    _validate_inputs(
        token=token, pr_number=pr_number,
        expected_head_sha=expected_head_sha,
        timeout_seconds=timeout_seconds,
    )
    if type(task) is not _pilot.PilotTask:
        _fail("invalid pilot task")
    task.validate()
    if not _pilot.AGENT_ID_RE.fullmatch(agent_id):
        _fail("invalid pilot agent")
    allowed_paths = list(task.allowed_paths)
    if len(allowed_paths) > MAX_FILES or len(set(allowed_paths)) != len(allowed_paths):
        _fail("invalid allowed paths")

    first = _get_json(
        _pr_path(pr_number), token=token, timeout_seconds=timeout_seconds,
        expected_container=dict,
    )
    first_identity = _validated_pr(
        first, pr_number=pr_number, base_sha=task.base_sha,
        expected_head_sha=expected_head_sha,
    )
    changed_files = first_identity[-1]
    paths = _read_files(
        token=token, pr_number=pr_number, changed_files=changed_files,
        timeout_seconds=timeout_seconds,
    )
    if paths != allowed_paths:
        _fail("GitHub changed paths rejected")

    second = _get_json(
        _pr_path(pr_number), token=token, timeout_seconds=timeout_seconds,
        expected_container=dict,
    )
    second_identity = _validated_pr(
        second, pr_number=pr_number, base_sha=task.base_sha,
        expected_head_sha=expected_head_sha,
    )
    if second_identity != first_identity:
        _fail("GitHub pull request changed during read")

    request_hash = hashlib.sha256(_pilot._request_body(task, agent_id)).hexdigest()
    return {
        "repository": REPOSITORY,
        "task_id": task.task_id,
        "workspace_id": task.workspace_id,
        "request_sha256": request_hash,
        "base_sha": task.base_sha,
        "commit_sha": expected_head_sha,
        "pr_url": f"{WEB_ORIGIN}/{REPOSITORY}/pull/{pr_number}",
        "draft": True,
        "unmerged": True,
        "changed_paths": paths,
    }


def reconcile_restart_from_github(
    task: _pilot.PilotTask,
    *,
    attempt_ordinal: int,
    pr_number: int,
    expected_head_sha: str,
    token: str,
    agent_id: str = "zeus-pilot",
    timeout_seconds: float = 10,
) -> _pilot.RestartDecision:
    """Authenticate the GitHub snapshot and return terminal no-dispatch only."""
    if type(attempt_ordinal) is not int or attempt_ordinal < 2:
        _fail("GitHub reconciliation requires a retry ordinal")
    snapshot = fetch_restart_snapshot(
        task, pr_number=pr_number, expected_head_sha=expected_head_sha,
        token=token, agent_id=agent_id, timeout_seconds=timeout_seconds,
    )
    decision = _pilot.reconcile_restart(
        task, attempt_ordinal=attempt_ordinal, snapshot=snapshot,
        agent_id=agent_id,
    )
    if decision.dispatch_allowed is not False:
        _fail("GitHub reconciliation did not terminate safely")
    return decision
