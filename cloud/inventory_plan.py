"""Plan bounded read-only inventory from Git tree metadata, without any I/O.

This is not a GitHub adapter, content reader, secret scanner or authorization
gate. A trusted caller must authenticate the repository and bind the tree to
the pinned commit. Selected paths remain untrusted data, never instructions.
No source contents are read, no stack is inferred and no runtime is enabled.
"""
import hashlib
import json
import re
from types import MappingProxyType
import unicodedata


_LIMITS = MappingProxyType({
    "max_entries": 10000, "max_path_chars": 512, "max_path_depth": 16,
    "max_files": 40, "max_file_bytes": 128 * 1024,
    "max_total_bytes": 512 * 1024,
})
_CATEGORIES = ("manifest", "lockfile", "ci", "infra", "readme", "docs")
_EXCLUSIONS = ("tree", "symlink", "submodule", "sensitive_name",
               "generated_or_dependency", "binary_type", "not_allowlisted",
               "file_byte_limit", "file_count_limit", "total_byte_limit")
_SHA = re.compile(r"[0-9a-f]{40}\Z")
_OBJECTS = {("tree", "040000"), ("blob", "100644"),
            ("blob", "100755"), ("blob", "120000"), ("commit", "160000")}
_MANIFESTS = frozenset(("package.json", "requirements.txt", "pyproject.toml",
    "setup.cfg", "pipfile", "go.mod", "cargo.toml", "composer.json",
    "gemfile", "pom.xml", "build.gradle", "build.gradle.kts", "deno.json",
    "deno.jsonc"))
_LOCKFILES = frozenset(("package-lock.json", "npm-shrinkwrap.json",
    "pnpm-lock.yaml", "yarn.lock", "poetry.lock", "pdm.lock", "uv.lock",
    "pipfile.lock", "go.sum", "cargo.lock", "composer.lock", "gemfile.lock",
    "deno.lock", "bun.lock"))
_GENERATED = frozenset(("node_modules", "vendor", ".venv", "venv",
    "__pycache__", ".git", ".hg", ".svn", ".tox", ".cache", "build",
    "dist", "coverage", ".next", ".nuxt", "target", "bin", "obj",
    ".terraform", ".serverless", ".yarn"))
_BINARY = frozenset((".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico",
    ".pdf", ".zip", ".gz", ".tar", ".7z", ".exe", ".dll", ".so",
    ".pyc", ".wasm", ".woff", ".woff2", ".mp3", ".mp4", ".lockb"))
_SENSITIVE = re.compile(r"secret|credential|password|(?:^|[._-])tokens?(?:$|[._-])"
                        r"|api[._-]?keys?|private[._-]?keys?")
_PRIVATE_SUFFIXES = (".pem", ".key", ".p12", ".pfx", ".keystore",
                     ".tfstate", ".tfstate.backup", ".tfvars", ".tfvars.json")
_PRIVATE_NAMES = frozenset((".ssh", ".aws", ".azure", ".config",
    ".npmrc", ".pypirc", ".netrc", ".git-credentials", "id_rsa",
    "id_ed25519", "keys", "key"))
_DEVICES = re.compile(r"(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\..*)?\Z")


class InventoryPlanError(ValueError):
    """Invalid metadata; error messages never echo repository input."""


def _invalid():
    raise InventoryPlanError("Invalid inventory metadata")


def _sha(value):
    if type(value) is not str or not _SHA.fullmatch(value):
        _invalid()


def _path(value):
    if (type(value) is not str or not 1 <= len(value) <= _LIMITS["max_path_chars"]
            or any(c in value for c in "\\:%?#")
            or unicodedata.normalize("NFKC", value) != value
            or any(unicodedata.category(c).startswith("C") for c in value)):
        _invalid()
    parts = value.split("/")
    if (len(parts) > _LIMITS["max_path_depth"]
            or any(not p or p in (".", "..") or p != p.strip()
                   or p.endswith(".") or _DEVICES.fullmatch(p.lower())
                   for p in parts)):
        _invalid()
    return parts


def _validated_entries(entries):
    paths, spellings, result = {}, {}, []
    for entry in entries:
        if (type(entry) is not dict
                or not {"path", "mode", "type", "sha"} <= entry.keys()
                or not entry.keys() <= {"path", "mode", "type", "sha", "size", "url"}
                or type(entry["type"]) is not str or type(entry["mode"]) is not str
                or (entry["type"], entry["mode"]) not in _OBJECTS):
            _invalid()
        parts = _path(entry["path"])
        _sha(entry["sha"])
        if ("size" in entry and (type(entry["size"]) is not int or entry["size"] < 0)
                or entry["type"] == "blob" and "size" not in entry):
            _invalid()
        path = entry["path"]
        if path in paths:
            _invalid()
        paths[path] = entry["type"]
        for n in range(1, len(parts) + 1):
            prefix = "/".join(parts[:n])
            folded = prefix.casefold()
            if folded in spellings and spellings[folded] != prefix:
                _invalid()
            spellings[folded] = prefix
        result.append((entry, parts))
    for _, parts in result:
        if any(paths.get("/".join(parts[:n]), "tree") != "tree"
               for n in range(1, len(parts))):
            _invalid()
    return result


def _exclusion(entry, parts):
    if entry["type"] == "tree":
        return "tree"
    if entry["mode"] == "120000":
        return "symlink"
    if entry["mode"] == "160000":
        return "submodule"
    lower = [p.lower() for p in parts]
    if any(p.startswith(".env") or p in _PRIVATE_NAMES
           or _SENSITIVE.search(p) or p.endswith(_PRIVATE_SUFFIXES) for p in lower):
        return "sensitive_name"
    if any(p in _GENERATED for p in lower):
        return "generated_or_dependency"
    if any(lower[-1].endswith(suffix) for suffix in _BINARY):
        return "binary_type"
    return None


def _category(parts):
    lower = [p.lower() for p in parts]
    name = lower[-1]
    if (name in _MANIFESTS or re.fullmatch(r"requirements[-.][a-z0-9._-]+\.txt", name)
            or len(lower) >= 2 and lower[-2] == "requirements" and name.endswith(".txt")):
        return "manifest"
    if name in _LOCKFILES:
        return "lockfile"
    if ((len(lower) == 3 and lower[:2] == [".github", "workflows"]
         and name.endswith((".yml", ".yaml")))
            or lower == [".circleci", "config.yml"]
            or len(lower) == 1 and name in (".gitlab-ci.yml", "azure-pipelines.yml")):
        return "ci"
    if (name in ("vercel.json", "netlify.toml", "fly.toml", "render.yaml",
                 "serverless.yml", "serverless.yaml")
            or re.fullmatch(r"dockerfile(?:\.[a-z0-9_-]+)?", name)
            or re.fullmatch(r"(?:docker-)?compose(?:\.[a-z0-9_-]+)?\.ya?ml", name)
            or name.endswith((".tf", ".tf.json"))):
        return "infra"
    if name in ("readme", "readme.md", "readme.rst", "readme.txt"):
        return "readme"
    if (len(lower) == 1 or any(p in ("doc", "docs", "documentation") for p in lower[:-1])):
        if re.fullmatch(r"(?:architecture|setup|installation|deployment|getting-started)\.(?:md|rst|txt)", name):
            return "docs"
    return None


def _finish(result):
    encoded = json.dumps(result, sort_keys=True, separators=(",", ":"),
                         ensure_ascii=True, allow_nan=False).encode("ascii")
    result["plan_sha256"] = hashlib.sha256(encoded).hexdigest()
    return result


def plan_inventory(repo_id, commit_sha, tree_sha, entries, *, truncated=False):
    """Return an immutable-source read plan, not permission to perform reads.

    The policy is fixed: callers cannot increase limits. Complete selection
    only means that all eligible metadata fit this policy, not that the repo
    has been inventoried. Unknown names/types are never inferred as absent.
    Git tree metadata cannot establish content safety or prove its provenance.
    """
    if type(repo_id) is not int or repo_id <= 0 or type(truncated) is not bool:
        _invalid()
    _sha(commit_sha)
    _sha(tree_sha)
    if type(entries) is not list:
        _invalid()
    reason = ("tree_truncated" if truncated else
              "tree_entry_limit" if len(entries) > _LIMITS["max_entries"] else None)
    result = {
        "schema_version": "inventory-plan-v1",
        "source": {"repo_id": repo_id, "commit_sha": commit_sha, "tree_sha": tree_sha},
        "limits": dict(_LIMITS), "input_entries_count": len(entries),
        "status": "blocked" if reason else "planned", "blocked_reason": reason,
        "selected": [], "excluded_counts": dict.fromkeys(_EXCLUSIONS, 0),
        "not_seen_categories": list(_CATEGORIES), "selection_complete": not bool(reason),
        "inventory_complete": False, "uncertainty": "metadata_only_content_not_read",
        "execution_authorized": False,
    }
    if reason:
        return _finish(result)
    candidates, seen = [], set()
    for entry, parts in _validated_entries(entries):
        exclusion = _exclusion(entry, parts)
        category = None if exclusion else _category(parts)
        if exclusion or category is None:
            result["excluded_counts"][exclusion or "not_allowlisted"] += 1
            continue
        seen.add(category)
        candidates.append((_CATEGORIES.index(category), len(parts), entry["path"],
                           {"path": entry["path"], "category": category,
                            "blob_sha": entry["sha"], "size": entry["size"]}))
    total = 0
    for _, _, _, item in sorted(candidates):
        exclusion = ("file_byte_limit" if item["size"] > _LIMITS["max_file_bytes"] else
                     "file_count_limit" if len(result["selected"]) >= _LIMITS["max_files"] else
                     "total_byte_limit" if total + item["size"] > _LIMITS["max_total_bytes"] else None)
        if exclusion:
            result["excluded_counts"][exclusion] += 1
            result["selection_complete"] = False
        else:
            result["selected"].append(item)
            total += item["size"]
    result["not_seen_categories"] = [c for c in _CATEGORIES if c not in seen]
    return _finish(result)
