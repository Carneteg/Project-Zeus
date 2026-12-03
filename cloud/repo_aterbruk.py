"""Selective reuse: read-only, pinned intake and a side-effect-free import plan.

This module grants no authority, creates no task, spends no money and writes
no upstream code. The database must bind an assessment to an open need, book
all calls against its 25 SEK reservation and authenticate the owner's answer.
Only a trusted executor may use an approved plan after re-reading that state.
The existing 237 project import, 250 reader and 211 self-build remain intact.
"""
from __future__ import annotations

import ast
import base64
from dataclasses import asdict, dataclass
from decimal import Decimal, InvalidOperation
import hashlib
import json
from pathlib import PurePosixPath
import re
import unicodedata
from urllib.parse import quote, urlsplit


SHA = re.compile(r"[0-9a-f]{40}")
INDEX_SHA = re.compile(r"[0-9a-f]{64}")
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,99}")
LICENSES = frozenset({"MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "0BSD", "ISC"})
LEVELS = frozenset({"study", "module", "framework"})
ANSWERS = frozenset({"no", "take", "take_with_reason"})
MAX_ASSESSMENT = Decimal("25")
MAX_FILE = 200_000
MAX_FILES = 100
MAX_TOTAL = 2_000_000
MAX_INVENTORY_PATHS = 100
CONTROL = re.compile(r"[\x00-\x1f\x7f]")
SECRET_PATH = re.compile(r"(^|/)(\.env(?:\..*)?|\.npmrc|\.netrc|credentials?\.json|id_rsa.*|id_ed25519.*)$|secret|credential|\.(pem|key|p12|pfx|jks|keystore)$", re.I)
SECRET_TEXT = re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----|\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-(?:proj-)?[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16})\b|(?<![\w])['\"]?(?:password|api[_-]?key|access[_-]?token|client[_-]?secret|service[_-]?role[_-]?key|authorization|token)['\"]?\s*[:=]\s*(?:['\"][^'\"\r\n]+['\"]|[^\s,'\"}\]#]+)", re.I)
INSTALL_NAMES = frozenset({"setup.py", "setup.sh", "install.sh", "postinstall.js", "preinstall.js", "makefile", "dockerfile"})
MANIFESTS = frozenset({"package.json", "pyproject.toml", "setup.cfg", "cargo.toml", "go.mod", "composer.json", "gemfile", "requirements.txt"})
DEPENDENCY_LOCKS = frozenset({"package-lock.json", "pnpm-lock.yaml", "yarn.lock", "uv.lock", "poetry.lock",
                              "pipfile.lock", "cargo.lock", "go.sum", "gemfile.lock", "composer.lock"})
LIFECYCLE = frozenset({"preinstall", "install", "postinstall", "prepare", "prepublish", "prepublishOnly"})
NETWORK = re.compile(r"\b(?:fetch|XMLHttpRequest|WebSocket|EventSource|sendBeacon|axios|requests|urllib|httpx|aiohttp|socket|webbrowser|curl|wget|net|https?|dns|grpc)\b", re.I)
# Conservative executable subset for a Zeus-cell module. Unknown language or
# dynamic access is a stop, not an assertion that a regex proves code safe.
# No module import is a proven pure boundary: even enum exposes sys. Keep
# the first executable lane to local arithmetic/collection helpers. A later
# executor must also enforce JSON-only inputs/outputs and a network-free
# process; this scanner is never itself execution authorization.
SAFE_CALLS = frozenset({"abs", "all", "any", "bool", "chr", "dict", "divmod", "enumerate", "float", "int", "len", "list", "max", "min", "ord", "pow", "range", "round", "set", "sorted", "str", "sum", "tuple", "zip"})
DYNAMIC = frozenset({"eval", "exec", "compile", "__import__", "getattr", "setattr", "delattr", "globals", "locals", "vars", "open", "input", "breakpoint", "help", "dir", "type", "object", "memoryview"})


class ReuseError(ValueError):
    """Fixed error code only; never carries fetched contents or credentials."""


def path_ok(path):
    return (isinstance(path, str) and 0 < len(path) <= 400
            and not CONTROL.search(path) and "\\" not in path
            and unicodedata.normalize("NFKC", path) == path
            and not any(unicodedata.category(c) == "Cf" for c in path)
            and all(p not in ("", ".", "..") for p in path.split("/")))


@dataclass(frozen=True)
class Link:
    repo: str
    ref: str | None = None
    path: str | None = None


def github_link(value):
    """One HTTPS GitHub repo/tree/blob/commit URL; never a shell argument."""
    if not isinstance(value, str) or value != value.strip() or CONTROL.search(value):
        raise ReuseError("invalid_link")
    u = urlsplit(value)
    if (u.scheme != "https" or u.netloc != "github.com" or u.query or u.fragment
            or "%" in u.path or "\\" in u.path):
        raise ReuseError("invalid_link")
    parts = u.path.rstrip("/").split("/")[1:]
    if len(parts) < 2 or not all(NAME.fullmatch(x) for x in parts[:2]):
        raise ReuseError("invalid_repository")
    owner, repo = parts[:2]
    if repo.endswith(".git"):
        repo = repo[:-4]
    if not NAME.fullmatch(repo) or repo in (".", ".."):
        raise ReuseError("invalid_repository")
    if len(parts) == 2:
        return Link(owner + "/" + repo)
    if (len(parts) < 4 or parts[2] not in ("tree", "blob", "commit")
            or not NAME.fullmatch(parts[3])):
        raise ReuseError("invalid_ref")
    if parts[2] == "blob":
        path = "/".join(parts[4:])
        if not path_ok(path):
            raise ReuseError("invalid_path")
    elif len(parts) != 4:
        raise ReuseError("invalid_ref")
    else:
        path = None
    return Link(owner + "/" + repo, parts[3], path)


def amount(value):
    if isinstance(value, bool) or value is None:
        raise ReuseError("unknown_cost")
    try:
        result = Decimal(str(value))
    except (InvalidOperation, ValueError):
        raise ReuseError("unknown_cost") from None
    if not result.is_finite() or result < 0:
        raise ReuseError("unknown_cost")
    return result


def assessment_room(actual, reserved, next_worst_case):
    """Necessary local preflight; DB must repeat atomically before each call."""
    return amount(actual) + amount(reserved) + amount(next_worst_case) <= MAX_ASSESSMENT


@dataclass(frozen=True)
class SourceLock:
    """Identity and ordered index fingerprint of one external repository snapshot."""

    repo: str
    repository_id: int
    sha: str
    tree_sha: str
    index_sha256: str


class PinnedReader:
    """GET-only facade over an injected Zeus-byggare App reader.

    get(path) returns (HTTP status, decoded JSON). It must use the existing
    bounded HTTP transport, a short-lived read token and no redirects. No
    anonymous fallback and no cloning are provided here.
    """

    def __init__(self, link, get):
        self.link, self._get = link, get
        self.base = "/repos/" + link.repo
        self._reset()

    def _reset(self):
        self.sha = None
        self.repository_id = None
        self.source_lock = None
        self.entries = {}
        self._cache = {}
        self._cached_size = 0

    def _read(self, suffix):
        try:
            status, data = self._get(self.base + suffix)
        except Exception:
            raise ReuseError("read_failed") from None
        if status != 200 or data is None:
            raise ReuseError("read_failed")
        return data

    def pin(self, *, expected: SourceLock | None = None):
        """Pin a GitHub commit/tree or replay the exact previously saved source lock."""
        self._reset()
        if expected is not None and (
            not isinstance(expected, SourceLock)
            or not isinstance(expected.repo, str)
            or type(expected.repository_id) is not int or expected.repository_id <= 0
            or not isinstance(expected.sha, str) or not SHA.fullmatch(expected.sha)
            or not isinstance(expected.tree_sha, str) or not SHA.fullmatch(expected.tree_sha)
            or not isinstance(expected.index_sha256, str) or not INDEX_SHA.fullmatch(expected.index_sha256)
        ):
            raise ReuseError("invalid_source_lock")
        if expected is not None and (
            expected.repo.lower() != self.link.repo.lower()
            or (isinstance(self.link.ref, str) and SHA.fullmatch(self.link.ref) and self.link.ref != expected.sha)
        ):
            raise ReuseError("source_lock_mismatch")
        info = self._read("")
        if (not isinstance(info, dict) or not isinstance(info.get("full_name"), str)
                or info["full_name"].lower() != self.link.repo.lower()
                or type(info.get("id")) is not int or info["id"] <= 0
                or (expected is not None and (info["id"] != expected.repository_id
                                             or info["full_name"] != expected.repo))):
            raise ReuseError("repository_mismatch")
        ref = expected.sha if expected is not None else (self.link.ref or info.get("default_branch"))
        if not isinstance(ref, str) or not re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", ref):
            raise ReuseError("invalid_ref")
        commit = self._read("/commits/" + quote(ref, safe=""))
        sha = commit.get("sha") if isinstance(commit, dict) else None
        if not isinstance(sha, str) or not SHA.fullmatch(sha):
            raise ReuseError("invalid_sha")
        if SHA.fullmatch(ref) and ref != sha:
            raise ReuseError("commit_mismatch")
        try:
            tree_sha = commit["commit"]["tree"]["sha"]
        except (KeyError, TypeError):
            raise ReuseError("invalid_tree_sha") from None
        if not isinstance(tree_sha, str) or not SHA.fullmatch(tree_sha):
            raise ReuseError("invalid_tree_sha")
        if expected is not None and tree_sha != expected.tree_sha:
            raise ReuseError("tree_mismatch")
        tree = self._read("/git/trees/" + tree_sha + "?recursive=1")
        if (not isinstance(tree, dict) or tree.get("truncated") is not False
                or not isinstance(tree.get("tree"), list) or len(tree["tree"]) > 100_000):
            raise ReuseError("incomplete_tree")
        if tree.get("sha") != tree_sha:
            raise ReuseError("tree_mismatch")
        entries = {}
        for item in tree["tree"]:
            if (not isinstance(item, dict) or not path_ok(item.get("path")) or item["path"] in entries
                    or (item.get("type"), item.get("mode")) not in (
                        ("blob", "100644"), ("blob", "100755"), ("blob", "120000"),
                        ("tree", "040000"), ("commit", "160000"),
                    )
                    or not isinstance(item.get("sha"), str) or not SHA.fullmatch(item["sha"])):
                raise ReuseError("invalid_tree")
            entries[item["path"]] = item
        index = [[path, item["type"], item["mode"], item["sha"]] for path, item in sorted(entries.items())]
        digest = hashlib.sha256(json.dumps(index, ensure_ascii=True, separators=(",", ":")).encode("ascii")).hexdigest()
        if expected is not None and expected.index_sha256 != digest:
            raise ReuseError("tree_index_mismatch")
        self.sha, self.entries, self.repository_id = sha, entries, info["id"]
        self.source_lock = SourceLock(info["full_name"], info["id"], sha, tree_sha, digest)
        return self

    def inventory(self):
        """Return path metadata for external reuse. License candidates require separate review."""
        if self.source_lock is None:
            raise ReuseError("not_pinned")
        groups = {"files": [], "test_candidates": [], "dependency_candidates": [], "license_candidates": []}
        for path, item in sorted(self.entries.items()):
            if (SECRET_PATH.search(path) or item["type"] != "blob"
                    or item["mode"] not in {"100644", "100755"}):
                continue
            parts = PurePosixPath(path.lower()).parts
            name = parts[-1]
            groups["files"].append(path)
            if (any(part in {"test", "tests", "__tests__", "spec"} for part in parts[:-1])
                    or name.startswith("test_") or name.endswith(("_test.py", "_test.go"))
                    or ".test." in name or ".spec." in name):
                groups["test_candidates"].append(path)
            if name in MANIFESTS or name in DEPENDENCY_LOCKS:
                groups["dependency_candidates"].append(path)
            if re.match(r"^(licen[cs]e|copying|notice)(?:$|[.-])", name):
                groups["license_candidates"].append(path)
        return {
            "source": asdict(self.source_lock),
            "purpose": "external_reuse",
            "tree_entries": len(self.entries),
            "counts": {name: len(paths) for name, paths in groups.items()},
            "paths": {name: paths[:MAX_INVENTORY_PATHS] for name, paths in groups.items()},
            "paths_truncated": {name: len(paths) > MAX_INVENTORY_PATHS for name, paths in groups.items()},
        }

    def read(self, path):
        if self.sha is None:
            raise ReuseError("not_pinned")
        if not path_ok(path) or SECRET_PATH.search(path):
            raise ReuseError("forbidden_path")
        if path in self._cache:
            return self._cache[path]
        if len(self._cache) >= MAX_FILES:
            raise ReuseError("too_many_files")
        entry = self.entries.get(path, {})
        if entry.get("type") != "blob" or entry.get("mode") != "100644":
            raise ReuseError("not_regular_file")
        data = self._read("/contents/" + quote(path, safe="/") + "?ref=" + self.sha)
        if (not isinstance(data, dict) or data.get("type") != "file" or data.get("path") != path
                or data.get("encoding") != "base64" or data.get("sha") != entry.get("sha")
                or type(data.get("size")) is not int or not 0 <= data["size"] <= MAX_FILE):
            raise ReuseError("file_mismatch")
        try:
            raw = base64.b64decode("".join(data["content"].split()), validate=True)
            text = raw.decode("utf-8", errors="strict")
        except (ValueError, KeyError, AttributeError, UnicodeError):
            raise ReuseError("invalid_content") from None
        blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
        if len(raw) != data["size"] or blob != entry["sha"] or "\0" in text:
            raise ReuseError("file_mismatch")
        if self._cached_size + len(raw) > MAX_TOTAL:
            raise ReuseError("too_much_content")
        if SECRET_TEXT.search(text):
            raise ReuseError("secret_detected")
        self._cache[path] = text
        self._cached_size += len(raw)
        return text


def executable_findings(path, text, own_cell=True):
    """Return fixed findings; unknown/dynamic code is never silently passed."""
    findings = []
    name = PurePosixPath(path).name.lower()
    if name in INSTALL_NAMES or path.lower().endswith((".sh", ".bash", ".ps1", ".bat", ".cmd")):
        findings.append("installation_script")
    if SECRET_PATH.search(path) or SECRET_TEXT.search(text):
        findings.append("secret_detected")
    if own_cell and NETWORK.search(text):
        findings.append("network_code")
    if path.lower().endswith(".py") and own_cell:
        try:
            tree = ast.parse(text)
        except (SyntaxError, RecursionError):
            return sorted(set(findings + ["unparseable_code"]))
        local_functions = {n.name for n in ast.walk(tree) if isinstance(n, ast.FunctionDef)}
        for node in ast.walk(tree):
            if isinstance(node, (ast.Import, ast.ImportFrom)):
                findings.append("unapproved_import")
            if isinstance(node, ast.Name) and (node.id in DYNAMIC or node.id.startswith("__")):
                findings.append("dynamic_code")
            if isinstance(node, ast.Attribute):
                findings.append("dynamic_code")
            if isinstance(node, ast.Call) and (not isinstance(node.func, ast.Name)
                                              or node.func.id not in SAFE_CALLS | local_functions):
                findings.append("dynamic_code")
            if isinstance(node, (ast.ClassDef, ast.AsyncFunctionDef)):
                findings.append("dynamic_code")
    elif own_cell and PurePosixPath(path).suffix.lower() not in (".json", ".txt", ".md"):
        # The first safe executable lane is Python. JS/TS/native code needs a
        # separately reviewed scanner; a framework answer cannot bypass this.
        findings.append("unsupported_executable_language")
    return sorted(set(findings))


def manifest_findings(path, text, level):
    """Inspect, never execute. Only an explicit dependency-free npm manifest
    is supported in the first module lane; other manifests fail closed."""
    name = PurePosixPath(path).name.lower()
    if name not in MANIFESTS:
        return []
    if name != "package.json":
        return ["manifest_requires_review"]
    try:
        data = json.loads(text)
    except (ValueError, TypeError):
        return ["invalid_manifest"]
    if not isinstance(data, dict):
        return ["invalid_manifest"]
    findings = []
    scripts = data.get("scripts", {})
    if not isinstance(scripts, dict):
        findings.append("invalid_manifest")
    elif any(k in scripts for k in LIFECYCLE):
        findings.append("installation_script")
    dependency_fields = ("dependencies", "optionalDependencies", "peerDependencies", "bundledDependencies", "bundleDependencies")
    if level == "module" and any(data.get(k) for k in dependency_fields):
        findings.append("module_has_dependencies")
    lic = data.get("license")
    if lic is not None and (not isinstance(lic, str) or lic not in LICENSES):
        findings.append("forbidden_manifest_license")
    return sorted(set(findings))


def decision_outcome(relevant, level, answer, reason, findings):
    """Interpret an authenticated stored answer; this is not authentication.
    Relevance can be overridden, immutable scan failures cannot."""
    if type(relevant) is not bool or level not in LEVELS or answer not in ANSWERS:
        raise ReuseError("invalid_decision")
    if not isinstance(reason, str) or len(reason) > 4000 or SECRET_TEXT.search(reason):
        raise ReuseError("invalid_reason")
    if answer == "no":
        return {"status": "archived", "override": False, "import": False}
    override = answer == "take_with_reason"
    if override and not reason.strip():
        raise ReuseError("reason_required")
    if findings:
        return {"status": "blocked", "override": override, "import": False}
    if not relevant and not override:
        return {"status": "needs_reason", "override": False, "import": False}
    return {"status": "study" if level == "study" else "ready_for_import",
            "override": override, "import": level != "study"}


def verify_card(card, open_need_ids, candidates_for_need):
    """Validate an assessment before DB publication; reject invented needs.
    candidates_for_need is read under the DB lock, not supplied by a model."""
    required = {"repo", "sha", "need_id", "relevant", "level", "files", "license", "overlap", "do_not_take", "replaced_code", "maintenance_risk"}
    if not isinstance(card, dict) or not required <= card.keys():
        raise ReuseError("incomplete_assessment")
    if (not isinstance(card["sha"], str) or not SHA.fullmatch(card["sha"])
            or github_link("https://github.com/" + str(card["repo"])).repo != card["repo"]):
        raise ReuseError("invalid_source")
    if card["level"] not in LEVELS or type(card["relevant"]) is not bool:
        raise ReuseError("invalid_assessment")
    if card["relevant"] and card["need_id"] not in open_need_ids:
        raise ReuseError("no_open_need")
    if card["relevant"] and (type(candidates_for_need) is not int or not 0 <= candidates_for_need < 3):
        raise ReuseError("candidate_limit")
    for key in ("files", "overlap", "do_not_take", "replaced_code"):
        if not isinstance(card[key], list) or not all(isinstance(x, str) and x.strip() for x in card[key]):
            raise ReuseError("invalid_assessment")
    if any(not path_ok(p) for p in card["files"]):
        raise ReuseError("invalid_path")
    if len(card["files"]) != len(set(card["files"])) or len(card["files"]) > MAX_FILES:
        raise ReuseError("invalid_file_set")
    if card["level"] != "study" and (not card["files"] or not card["replaced_code"]):
        raise ReuseError("missing_replacement")
    if not isinstance(card["maintenance_risk"], str) or not card["maintenance_risk"].strip():
        raise ReuseError("missing_maintenance_risk")
    return card


def import_plan(reader, card, *, license_check, answer, reason="", open_need_ids=(), candidates_for_need=0):
    """Compute candidate bytes and receipt only. Never writes or imports code.

    license_check is the trusted #559 per-file licence verifier, adapted for
    the owner's allowlist. It must inspect ancestor licences and manifests on
    reader.sha. A model's SPDX string is not a licence proof.
    DB authorization, cross-provider exact-head review, adapter+test, toggles,
    two-error circuit breaker and self-change/revert logging remain release
    prerequisites; returning a plan fulfils none of them.
    """
    verify_card(card, open_need_ids, candidates_for_need)
    if reader.sha != card["sha"] or reader.link.repo != card["repo"]:
        raise ReuseError("source_changed")
    if answer == "no":
        return {"outcome": decision_outcome(card["relevant"], card["level"], answer, reason, []), "receipt": None, "files": {}}
    if card["level"] == "study":
        return {"outcome": decision_outcome(card["relevant"], "study", answer, reason, []), "receipt": None, "files": {}}
    findings = []
    selected = card["files"]
    if len(selected) != len(set(selected)) or not 1 <= len(selected) <= MAX_FILES:
        raise ReuseError("invalid_file_set")
    output, proofs = {}, []
    # Include owner and repo to avoid collisions between forks with equal names.
    prefix = "third_party/" + card["repo"].replace("/", "--") + "@" + reader.sha + "/"
    manifests_by_folder = {}
    for entry in reader.entries:
        parts = entry.split("/")
        if parts[-1].lower() in MANIFESTS:
            folder = "/".join(parts[:-1]) or "."
            manifests_by_folder.setdefault(folder, []).append(entry)
    checked_manifests = set()
    for path in selected:
        if any(p.lower() in ("third_party", "vendor", "external", "deps", "node_modules") for p in path.split("/")):
            findings.append("nested_third_party")
        text = reader.read(path)
        findings += executable_findings(path, text)
        proof = license_check(path, reader.sha)
        if (not isinstance(proof, dict) or proof.get("allowed") is not True
                or proof.get("spdx") not in LICENSES or proof.get("spdx") != card["license"]
                or proof.get("sha") != reader.sha
                or not path_ok(proof.get("license_path"))):
            findings.append("license_not_verified")
            continue
        license_text = reader.read(proof["license_path"])
        fingerprint = hashlib.sha256(license_text.encode()).hexdigest()
        if proof.get("license_sha256") != fingerprint:
            findings.append("license_changed")
        proofs.append({"path": path, "spdx": proof["spdx"], "license_path": proof["license_path"], "license_sha256": fingerprint})
        output[prefix + path] = text
        output[prefix + proof["license_path"]] = license_text
        # Read every manifest on the source path before proposing a byte to copy.
        parts = path.split("/")[:-1]
        for i in range(len(parts) + 1):
            folder = "/".join(parts[:i]) or "."
            for entry in manifests_by_folder.get(folder, []):
                if entry not in checked_manifests:
                    findings += manifest_findings(entry, reader.read(entry), card["level"])
                    checked_manifests.add(entry)
    findings = sorted(set(findings))
    outcome = decision_outcome(card["relevant"], card["level"], answer, reason, findings)
    receipt = {"schema_version": 1, "repo": card["repo"], "sha": reader.sha,
               "need_id": card["need_id"], "level": card["level"], "assessment": card,
               "answer": answer, "owner_reason": reason, "relevance_override": outcome["override"],
               "scan": {"status": "blocked" if findings else "passed", "findings": findings,
                        "limits": "static Python subset; not a runtime safety proof"},
               "licenses": proofs,
               "files": {p: hashlib.sha256(v.encode()).hexdigest() for p, v in sorted(output.items())},
               "release_status": "not_authorized"}
    if not outcome["import"]:
        output = {}
    else:
        output[prefix + "ZEUS-RECEIPT.json"] = json.dumps(receipt, ensure_ascii=False, sort_keys=True, indent=2) + "\n"
    return {"outcome": outcome, "receipt": receipt, "files": output}
