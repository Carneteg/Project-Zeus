"""Read the actual GitHub merge chain behind a registered cloud release."""
from dataclasses import dataclass
from hashlib import sha1
import json
import re
from uuid import UUID

from cloud import github_app
from cloud.preview_http import bounded_request
from cloud.publish_flow import PublicationPending


SHA = re.compile(r"[0-9a-f]{40}")
REPO = re.compile(r"(?P<org>[A-Za-z0-9][A-Za-z0-9-]{0,38})/(?P<slug>[a-z0-9][a-z0-9-]{0,60})")
REPO_ID = re.compile(r"[1-9][0-9]{0,19}")
PERMISSIONS = {"contents": "read", "metadata": "read", "pull_requests": "read"}
LIMIT = 2_000_000
MAX_COMPARE_FILES = 300  # GitHub lists at most this many changed paths.
TREE_TYPES = {"040000": "tree", "100644": "blob", "100755": "blob", "120000": "blob", "160000": "commit"}


class PublicationError(ValueError):
    """Only stable reasons leave the read port."""


@dataclass(frozen=True)
class OrderMerge:
    order_id: str
    pr: int
    head: str
    parent: str
    merge: str


@dataclass(frozen=True)
class PublicationObservation:
    repo: str
    repo_id: str
    base_sha: str
    released_sha: str
    orders: tuple[OrderMerge, ...]


@dataclass(frozen=True)
class TreeEntry:
    mode: str
    sha: str


@dataclass(frozen=True)
class ChangedPath:
    path: str
    before: TreeEntry | None
    after: TreeEntry | None


@dataclass(frozen=True)
class OrderChanges:
    order_id: str
    merge_sha: str
    changes: tuple[ChangedPath, ...]


@dataclass(frozen=True)
class CodeReviewInput:
    base_tree_sha: str
    release_tree_sha: str
    net_changes: tuple[ChangedPath, ...]
    order_changes: tuple[OrderChanges, ...]
    changed_paths: tuple[str, ...]
    intermediate_only_paths: tuple[str, ...]


@dataclass(frozen=True)
class PublicationWithCodeInput:
    observation: PublicationObservation
    code_review_input: CodeReviewInput | None
    code_review_input_error: str | None = None


def _sha(value):
    return isinstance(value, str) and SHA.fullmatch(value) is not None


def _repo_id(value):
    if type(value) not in (int, str) or not REPO_ID.fullmatch(str(value)):
        raise PublicationError("invalid_repo_id")
    return str(value)


def _uuid(value):
    try:
        return isinstance(value, str) and str(UUID(value)) == value
    except ValueError:
        return False


def _orders(receipts, released_sha):
    if not isinstance(receipts, list) or not 1 <= len(receipts) <= 20 or not _sha(released_sha):
        raise PublicationError("invalid_receipts")
    by_parent = {}
    merges, ids, prs = set(), set(), set()
    for receipt in receipts:
        if not isinstance(receipt, dict):
            raise PublicationError("invalid_receipts")
        order_id, pr = receipt.get("order_id"), receipt.get("pr_nummer")
        head, parent, merge = (receipt.get(k) for k in ("head_sha", "last_commit", "mergad_sha"))
        if (not _uuid(order_id) or type(pr) is not int or not 1 <= pr <= 2147483647
                or not all(_sha(value) for value in (head, parent, merge)) or parent == merge
                or order_id in ids or pr in prs or parent in by_parent or merge in merges):
            raise PublicationError("invalid_receipts")
        ids.add(order_id)
        prs.add(pr)
        merges.add(merge)
        by_parent[parent] = OrderMerge(order_id, pr, head, parent, merge)
    roots = set(by_parent) - merges
    if len(roots) != 1:
        raise PublicationError("incomplete_chain")
    base = last = roots.pop()
    chain = []
    for _ in receipts:
        if last not in by_parent:
            raise PublicationError("incomplete_chain")
        order = by_parent[last]
        chain.append(order)
        last = order.merge
    if last != released_sha:
        raise PublicationError("release_not_terminal_merge")
    return base, tuple(chain)


def _commit_tree(commit):
    data = commit.get("commit") if isinstance(commit, dict) else None
    tree = data.get("tree") if isinstance(data, dict) else None
    tree_sha = tree.get("sha") if isinstance(tree, dict) else None
    if not _sha(tree_sha):
        raise PublicationError("invalid_commit_tree")
    return tree_sha


def _tree_path(path):
    return (isinstance(path, str) and 0 < len(path) <= 4096
            and all(part not in ("", ".", "..", ".git") for part in path.split("/"))
            and not any(ord(char) < 32 or ord(char) == 127 or 0xD800 <= ord(char) <= 0xDFFF for char in path))


def _tree_entries(data, root_sha):
    """Verify every directory's Git tree hash, then return the exact leaves."""
    rows = data.get("tree")
    if data.get("sha") != root_sha or data.get("truncated") is not False or not isinstance(rows, list):
        raise PublicationError("incomplete_review_tree")
    entries = {}
    for row in rows:
        if not isinstance(row, dict):
            raise PublicationError("invalid_review_tree")
        path, mode, sha = (row.get(key) for key in ("path", "mode", "sha"))
        if (not _tree_path(path) or path in entries or not isinstance(mode, str) or mode not in TREE_TYPES
                or row.get("type") != TREE_TYPES[mode] or not _sha(sha)):
            raise PublicationError("invalid_review_tree")
        entries[path] = TreeEntry(mode, sha)
    directories = {"": root_sha, **{path: entry.sha for path, entry in entries.items() if entry.mode == "040000"}}
    children = {directory: [] for directory in directories}
    for path, entry in entries.items():
        directory, _, name = path.rpartition("/")
        if directory not in directories:
            raise PublicationError("incomplete_review_tree")
        name = name.encode("utf-8")
        tree = entry.mode == "040000"
        key = name + b"/" if tree else name
        record = (b"40000" if tree else entry.mode.encode("ascii")) + b" " + name + b"\0" + bytes.fromhex(entry.sha)
        children[directory].append((key, record))
    for directory, expected in directories.items():
        raw = b"".join(record for _, record in sorted(children[directory]))
        digest = sha1(b"tree " + str(len(raw)).encode("ascii") + b"\0" + raw, usedforsecurity=False).hexdigest()
        if digest != expected:
            raise PublicationError("incomplete_review_tree")
    return {path: entry for path, entry in entries.items() if entry.mode != "040000"}


def _changes(before, after):
    return tuple(ChangedPath(path, before.get(path), after.get(path))
                 for path in sorted(before.keys() | after.keys()) if before.get(path) != after.get(path))


def _check_comparison_files(files, net):
    if not isinstance(files, list) or len(files) > MAX_COMPARE_FILES:
        raise PublicationError("incomplete_review_comparison")
    expected = {change.path: change for change in net}
    covered = set()
    for row in files:
        if not isinstance(row, dict) or not _tree_path(row.get("filename")):
            raise PublicationError("invalid_review_comparison_file")
        path, status = row["filename"], row.get("status")
        change = expected.get(path)
        if change is None or path in covered:
            raise PublicationError("incomplete_review_comparison")
        before, after = change.before, change.after
        if status == "renamed":
            previous = row.get("previous_filename")
            origin = expected.get(previous) if _tree_path(previous) else None
            if (previous == path or previous in covered or origin is None or origin.before is None
                    or origin.after is not None or before is not None or after is None):
                raise PublicationError("invalid_review_comparison_file")
            covered.add(previous)
        elif status == "removed":
            if before is None or after is not None:
                raise PublicationError("invalid_review_comparison_file")
        elif status in ("added", "copied"):
            if before is not None or after is None:
                raise PublicationError("invalid_review_comparison_file")
        elif status not in ("modified", "changed") or before is None or after is None:
            raise PublicationError("invalid_review_comparison_file")
        if row.get("sha") != (after or before).sha:
            raise PublicationError("invalid_review_comparison_file")
        covered.add(path)
    if covered != expected.keys():
        raise PublicationError("incomplete_review_comparison")


def _code_review_input(read, observation, commits):
    base, release = observation.base_sha, observation.released_sha
    comparison = read(f"/compare/{base}...{release}?per_page=100&page=1")
    markers = [comparison.get(key) for key in ("base_commit", "merge_base_commit")]
    listed = comparison.get("commits")
    merges = tuple(step.merge for step in observation.orders)
    if (any(not isinstance(mark, dict) or mark.get("sha") != base for mark in markers)
            or comparison.get("status") != "ahead" or type(comparison.get("behind_by")) is not int
            or comparison["behind_by"] != 0
            or any(type(comparison.get(key)) is not int or comparison[key] != len(merges)
                   for key in ("ahead_by", "total_commits"))
            or not isinstance(listed, list) or any(not isinstance(commit, dict) for commit in listed)
            or tuple(commit.get("sha") for commit in listed) != merges):
        raise PublicationError("review_comparison_binding_changed")
    base_commit = read(f"/commits/{base}")
    base_tree = _commit_tree(base_commit)
    if base_commit.get("sha") != base or any(_commit_tree(mark) != base_tree for mark in markers):
        raise PublicationError("review_comparison_binding_changed")
    tree_shas = tuple(_commit_tree(commit) for commit in commits)
    if tuple(_commit_tree(commit) for commit in listed) != tree_shas:
        raise PublicationError("review_comparison_binding_changed")

    trees = {sha: _tree_entries(read(f"/git/trees/{sha}?recursive=1"), sha)
             for sha in dict.fromkeys((base_tree, *tree_shas))}
    before = trees[base_tree]
    order_changes = []
    for step, sha in zip(observation.orders, tree_shas, strict=True):
        after = trees[sha]
        order_changes.append(OrderChanges(step.order_id, step.merge, _changes(before, after)))
        before = after
    net = _changes(trees[base_tree], before)
    _check_comparison_files(comparison.get("files"), net)
    paths = {change.path for order in order_changes for change in order.changes}
    return CodeReviewInput(base_tree, tree_shas[-1], net, tuple(order_changes), tuple(sorted(paths)),
                           tuple(sorted(paths - {change.path for change in net})))


def observe(repo, repo_id, receipts, released_sha, *, app_id, app_key, request=bounded_request,
            token_factory=github_app.installation_token, include_code_input=False):
    """Verify every recorded PR and commit by exact ID and first-parent SHA.

    Arguments come from the already authorized project case. This port cannot
    create a PR, write a commit, check out executable code or attest delivery.
    """
    parsed = REPO.fullmatch(repo) if isinstance(repo, str) else None
    if not parsed or parsed["org"].casefold() == "carneteg":
        raise PublicationError("invalid_project_repo")
    rid = _repo_id(repo_id)
    base, orders = _orders(receipts, released_sha)
    try:
        token = token_factory(parsed["org"], app_id, app_key, permissions=dict(PERMISSIONS),
                              repositories=[parsed["slug"]], request=request)
    except Exception:
        raise PublicationError("repo_read_unavailable") from None
    if not isinstance(token, str) or not token:
        raise PublicationError("repo_read_unavailable")
    headers = {
        "Authorization": "Bearer " + token,
        "User-Agent": "Zeus-releaseproof",
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    prefix = f"/repos/{repo}"

    def read(path):
        try:
            status, body = request("api.github.com", prefix + path, headers, LIMIT, method="GET")
            if status != 200:
                raise ValueError("provider status")
            value = json.loads(body)
            if not isinstance(value, dict):
                raise ValueError("object expected")
            return value
        except (OSError, ValueError, TypeError, PublicationPending):
            raise PublicationError("github_read_inconclusive") from None

    registered = read("")
    default = registered.get("default_branch")
    if (str(registered.get("id")) != rid or not isinstance(registered.get("full_name"), str)
            or registered["full_name"].casefold() != repo.casefold() or registered.get("fork") is not False
            or not isinstance(default, str) or not default):
        raise PublicationError("repository_binding_changed")
    commits = []
    for step in orders:
        pr = read(f"/pulls/{step.pr}")
        base_side, head_side = pr.get("base"), pr.get("head")
        base_repo = base_side.get("repo") if isinstance(base_side, dict) else None
        head_repo = head_side.get("repo") if isinstance(head_side, dict) else None
        if (pr.get("number") != step.pr or pr.get("merged") is not True
                or pr.get("merge_commit_sha") != step.merge
                or not isinstance(head_side, dict) or head_side.get("sha") != step.head
                or not isinstance(base_repo, dict) or str(base_repo.get("id")) != rid
                or not isinstance(head_repo, dict) or str(head_repo.get("id")) != rid
                or base_side.get("ref") != default):
            raise PublicationError("pull_request_binding_changed")
        commit = read(f"/commits/{step.merge}")
        parents = commit.get("parents")
        if (commit.get("sha") != step.merge or not isinstance(parents, list) or len(parents) != 1
                or not isinstance(parents[0], dict) or parents[0].get("sha") != step.parent):
            raise PublicationError("commit_parent_binding_changed")
        if include_code_input:
            commits.append(commit)
    observation = PublicationObservation(registered["full_name"], rid, base, released_sha, orders)
    if not include_code_input:
        return observation
    try:
        return PublicationWithCodeInput(observation, _code_review_input(read, observation, commits))
    except PublicationError as exc:
        return PublicationWithCodeInput(observation, None, str(exc))
