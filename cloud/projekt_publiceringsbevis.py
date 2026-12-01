"""Read the actual GitHub merge chain behind a registered cloud release."""
from dataclasses import dataclass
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


def observe(repo, repo_id, receipts, released_sha, *, app_id, app_key, request=bounded_request,
            token_factory=github_app.installation_token):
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
    return PublicationObservation(registered["full_name"], rid, base, released_sha, orders)
