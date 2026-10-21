"""Pure component tests; no live GitHub, content reading or runtime evidence."""
import ast
import copy
import hashlib
import inspect
import json
from types import MappingProxyType
import unittest
from unittest.mock import patch

from cloud import inventory_plan as inventory
from cloud.inventory_plan import InventoryPlanError, plan_inventory


COMMIT = "a" * 40
TREE = "b" * 40
BLOB = "c" * 40


def entry(path, size=100, mode="100644", typ="blob", sha=BLOB):
    value = {"path": path, "mode": mode, "type": typ, "sha": sha}
    if size is not None:
        value["size"] = size
    return value


def plan(entries, **kwargs):
    return plan_inventory(123, COMMIT, TREE, entries, **kwargs)


class InventoryPlanTests(unittest.TestCase):
    def assert_invalid(self, entries):
        with self.assertRaises(InventoryPlanError) as caught:
            plan(entries)
        self.assertEqual(str(caught.exception), "Invalid inventory metadata")

    def test_known_categories_and_stable_priority(self):
        result = plan([entry("README.md"), entry("docs/setup.md"),
                       entry("vercel.json"), entry(".github/workflows/ci.yaml"),
                       entry("package-lock.json"), entry("app/package.json"),
                       entry("pyproject.toml")])
        self.assertEqual([x["category"] for x in result["selected"]],
                         ["manifest", "manifest", "lockfile", "ci", "infra", "readme", "docs"])
        self.assertEqual(result["selected"][0]["path"], "pyproject.toml")
        self.assertEqual(result["not_seen_categories"], [])
        self.assertTrue(result["selection_complete"])

    def test_other_stack_manifests_and_locks(self):
        manifests = ("requirements-prod.txt", "requirements/dev.txt", "go.mod",
                     "Cargo.toml", "composer.json", "Gemfile", "pom.xml",
                     "build.gradle.kts", "deno.json")
        locks = ("yarn.lock", "uv.lock", "go.sum", "Cargo.lock", "composer.lock",
                 "Gemfile.lock", "deno.lock", "bun.lock")
        result = plan([entry(p) for p in manifests + locks])
        self.assertEqual(len(result["selected"]), len(manifests + locks))
        self.assertEqual({x["category"] for x in result["selected"]}, {"manifest", "lockfile"})

    def test_infrastructure_filenames(self):
        paths = ("docker-compose.yml", "compose.prod.yaml", "Dockerfile",
                 "Dockerfile.prod", "infra/main.tf", "infra/main.tf.json",
                 "netlify.toml", "fly.toml", "render.yaml")
        self.assertEqual([x["category"] for x in plan([entry(p) for p in paths])["selected"]],
                         ["infra"] * len(paths))

    def test_ci_is_exact_and_docs_are_narrow(self):
        result = plan([entry(".github/workflows/ci.yml"),
                       entry(".github/workflows/nested/ci.yml"),
                       entry("app/.github/workflows/ci.yml"),
                       entry("docs/architecture.md"), entry("docs/all-notes.md"),
                       entry("architecture.md"), entry("app/setup.md"),
                       entry("AGENTS.md"), entry("CLAUDE.md"), entry("main.py")])
        self.assertEqual({x["path"] for x in result["selected"]},
                         {".github/workflows/ci.yml", "docs/architecture.md", "architecture.md"})
        self.assertEqual(result["excluded_counts"]["not_allowlisted"], 7)

    def test_executable_blob_is_only_planned_not_run(self):
        result = plan([entry("Dockerfile", mode="100755")])
        self.assertEqual(result["selected"][0]["path"], "Dockerfile")
        self.assertFalse(result["execution_authorized"])

    def test_tree_symlink_and_submodule_never_selected(self):
        result = plan([entry("docs", size=None, mode="040000", typ="tree"),
                       entry("docs/README.md", mode="120000"),
                       entry("external", size=None, mode="160000", typ="commit")])
        self.assertEqual(result["selected"], [])
        for reason in ("tree", "symlink", "submodule"):
            self.assertEqual(result["excluded_counts"][reason], 1)

    def test_secret_paths_are_excluded_before_categories(self):
        paths = (".env/package.json", ".env.example", "secrets/README.md",
                 "credentials/package.json", "token/README.md", "api-key/package.json",
                 "private_key/README.md", ".ssh/README.md", ".aws/package.json",
                 "prod.tfvars", "prod.tfvars.json", "prod.tfstate", "key.pem",
                 ".github/workflows/deploy-secret.yaml", ".npmrc")
        result = plan([entry(p) for p in paths])
        self.assertEqual(result["selected"], [])
        self.assertEqual(result["excluded_counts"]["sensitive_name"], len(paths))

    def test_dependencies_and_generated_directories_are_excluded(self):
        paths = ("node_modules/a/package.json", "vendor/README.md", "dist/package.json",
                 "build/README.md", ".git/README.md", ".venv/pyproject.toml",
                 "coverage/README.md", "app/.next/package.json", "target/Cargo.toml")
        result = plan([entry(p) for p in paths])
        self.assertEqual(result["selected"], [])
        self.assertEqual(result["excluded_counts"]["generated_or_dependency"], len(paths))

    def test_binary_extensions_are_excluded(self):
        paths = ("README.pdf", "setup.exe", "architecture.png", "bun.lockb")
        result = plan([entry(p) for p in paths])
        self.assertEqual(result["selected"], [])
        self.assertEqual(result["excluded_counts"]["binary_type"], len(paths))

    def test_absolute_traversal_and_url_paths_are_invalid(self):
        for path in ("", "/package.json", "a//package.json", "./package.json",
                     "a/../package.json", "a/./package.json", "a\\package.json",
                     "C:/package.json", "https://example.test/package.json",
                     "a/%2e%2e/package.json", "a/package.json?token=x", "a/#fragment",
                     "a/package.json\x00", "a/\npackage.json", "a/\x7fpackage.json"):
            with self.subTest(path=path):
                self.assert_invalid([entry(path)])

    def test_noncanonical_unicode_and_platform_aliases_are_invalid(self):
        for path in ("a\u200b/package.json", "re\u0301po/package.json",
                     "a\uff0fpackage.json", "a /package.json", "a./package.json",
                     "con/package.json", "NUL.txt", "COM1/README.md"):
            with self.subTest(path=path):
                self.assert_invalid([entry(path)])

    def test_normalized_unicode_is_supported_as_untrusted_metadata(self):
        result = plan([entry("r\u00e9po/package.json")])
        self.assertEqual(result["selected"][0]["path"], "r\u00e9po/package.json")
        self.assertFalse(result["execution_authorized"])

    def test_path_length_boundary(self):
        path = "a" * (512 - len("/package.json")) + "/package.json"
        self.assertEqual(plan([entry(path)])["selected"][0]["path"], path)
        self.assert_invalid([entry("a" + path)])

    def test_path_depth_boundary(self):
        valid = "/".join(["a"] * 15 + ["package.json"])
        self.assertEqual(len(plan([entry(valid)])["selected"]), 1)
        self.assert_invalid([entry("a/" + valid)])

    def test_duplicate_and_case_colliding_paths_fail_closed(self):
        for paths in (("package.json", "package.json"), ("README.md", "readme.md"),
                      ("App/package.json", "app/README.md"),
                      ("STRASSE/package.json", "Stra\u00dfe/README.md")):
            with self.subTest(paths=paths):
                self.assert_invalid([entry(p) for p in paths])

    def test_non_tree_parent_cannot_shadow_children(self):
        for mode, typ in (("100644", "blob"), ("120000", "blob"), ("160000", "commit")):
            with self.subTest(mode=mode):
                self.assert_invalid([entry("a", mode=mode, typ=typ), entry("a/package.json")])
        self.assertEqual(len(plan([entry("a", size=None, mode="040000", typ="tree"),
                                  entry("a/package.json")])["selected"]), 1)

    def test_invalid_source_identity(self):
        for repo in (True, False, 0, -1, "123", 1.0, None):
            with self.subTest(repo=repo), self.assertRaises(InventoryPlanError):
                plan_inventory(repo, COMMIT, TREE, [])
        for sha in (None, False, "main", "a" * 39, "a" * 41, "A" * 40, "z" * 40):
            with self.subTest(sha=sha):
                with self.assertRaises(InventoryPlanError):
                    plan_inventory(123, sha, TREE, [])
                with self.assertRaises(InventoryPlanError):
                    plan_inventory(123, COMMIT, sha, [])

    def test_invalid_metadata_shapes(self):
        for entries in (None, {}, (), "package.json", [None], [{}],
                        [dict(entry("package.json"), content="untrusted contents")]):
            with self.subTest(entries=entries):
                self.assert_invalid(entries)
        for field, value in (("path", None), ("mode", []), ("type", {}), ("sha", None)):
            sample = entry("package.json")
            sample[field] = value
            self.assert_invalid([sample])

    def test_invalid_blob_sha_is_not_ignored_on_excluded_file(self):
        self.assert_invalid([entry("secrets/README.md", sha="z" * 40)])

    def test_invalid_sizes_and_missing_blob_size(self):
        for size in (True, False, -1, 1.0, "100", None):
            with self.subTest(size=size):
                self.assert_invalid([entry("package.json", size=size)])
        self.assertEqual(plan([entry("package.json", size=0)])["selected"][0]["size"], 0)

    def test_invalid_git_type_mode_combinations(self):
        for typ, mode in (("tree", "100644"), ("blob", "040000"), ("blob", "100664"),
                          ("commit", "100644"), ("unknown", "100644")):
            with self.subTest(typ=typ, mode=mode):
                self.assert_invalid([entry("package.json", typ=typ, mode=mode)])

    def test_raw_input_is_not_reflected_in_errors_or_exclusion_report(self):
        marker = "PRIVATE_MARKER"
        with self.assertRaises(InventoryPlanError) as caught:
            plan([entry("../" + marker)])
        self.assertNotIn(marker, str(caught.exception))
        result = plan([entry("secrets/" + marker + "/README.md")])
        self.assertNotIn(marker, json.dumps(result))

    def test_url_field_is_not_used_or_returned(self):
        value = dict(entry("package.json"), url="https://example.test/?credential=PRIVATE_MARKER")
        self.assertEqual(plan([value]), plan([entry("package.json")]))

    def test_truncated_tree_is_blocked_without_partial_selection(self):
        result = plan([entry("package.json")], truncated=True)
        self.assertEqual(result["status"], "blocked")
        self.assertEqual(result["blocked_reason"], "tree_truncated")
        self.assertEqual(result["selected"], [])
        self.assertFalse(result["selection_complete"])
        for bad in (1, None, "false"):
            with self.subTest(bad=bad), self.assertRaises(InventoryPlanError):
                plan([], truncated=bad)

    def test_entry_count_boundary(self):
        entries = [entry("other/f%05d.txt" % n) for n in range(10000)]
        self.assertEqual(plan(entries)["status"], "planned")
        result = plan(entries + [entry("package.json")])
        self.assertEqual(result["status"], "blocked")
        self.assertEqual(result["blocked_reason"], "tree_entry_limit")
        self.assertEqual(result["selected"], [])
        self.assertFalse(result["selection_complete"])

    def test_individual_byte_limit_boundary(self):
        result = plan([entry("a/package.json", 131072), entry("b/package.json", 131073)])
        self.assertEqual([x["path"] for x in result["selected"]], ["a/package.json"])
        self.assertEqual(result["excluded_counts"]["file_byte_limit"], 1)
        self.assertFalse(result["selection_complete"])

    def test_file_count_limit_boundary(self):
        result = plan([entry("p%02d/package.json" % n, 0) for n in range(41)])
        self.assertEqual(len(result["selected"]), 40)
        self.assertEqual(result["selected"][-1]["path"], "p39/package.json")
        self.assertEqual(result["excluded_counts"]["file_count_limit"], 1)
        self.assertFalse(result["selection_complete"])

    def test_total_byte_limit_boundary(self):
        entries = [entry("p%d/package.json" % n, 131072) for n in range(4)]
        self.assertTrue(plan(entries)["selection_complete"])
        result = plan(entries + [entry("README.md", 1)])
        self.assertEqual(sum(x["size"] for x in result["selected"]), 524288)
        self.assertEqual(result["excluded_counts"]["total_byte_limit"], 1)
        self.assertFalse(result["selection_complete"])

    def test_later_smaller_file_can_fit_without_exceeding_budget(self):
        entries = [entry("p%d/package.json" % n, 131072) for n in range(3)]
        entries += [entry("p3/package.json", 131071), entry("README.md", 2), entry("docs/setup.md", 1)]
        result = plan(entries)
        self.assertEqual(result["selected"][-1]["path"], "docs/setup.md")
        self.assertEqual(sum(x["size"] for x in result["selected"]), 524288)
        self.assertEqual(result["excluded_counts"]["total_byte_limit"], 1)

    def test_permutation_does_not_change_plan_or_mutate_input(self):
        entries = [entry("README.md"), entry("package.json"), entry("other.txt"),
                   entry("docs/setup.md"), entry("pnpm-lock.yaml")]
        original = copy.deepcopy(entries)
        expected = plan(entries)
        self.assertEqual(entries, original)
        self.assertEqual(plan(list(reversed(entries))), expected)

    def test_hash_is_independently_reproducible_and_binds_source(self):
        result = plan([entry("package.json")])
        payload = {k: v for k, v in result.items() if k != "plan_sha256"}
        digest = hashlib.sha256(json.dumps(payload, sort_keys=True, separators=(",", ":"),
                                          ensure_ascii=True, allow_nan=False).encode("ascii")).hexdigest()
        self.assertEqual(result["plan_sha256"], digest)
        for args in ((124, COMMIT, TREE), (123, "d" * 40, TREE), (123, COMMIT, "e" * 40)):
            with self.subTest(args=args):
                self.assertNotEqual(plan_inventory(*args, [entry("package.json")])["plan_sha256"], digest)

    def test_hash_binds_selected_blob_size_and_policy(self):
        expected = plan([entry("package.json")])["plan_sha256"]
        for value in (entry("package.json", sha="d" * 40), entry("package.json", size=101)):
            self.assertNotEqual(plan([value])["plan_sha256"], expected)
        policy = dict(inventory._LIMITS, max_files=39)
        with patch.object(inventory, "_LIMITS", MappingProxyType(policy)):
            self.assertNotEqual(plan([entry("package.json")])["plan_sha256"], expected)
        with self.assertRaises(TypeError):
            inventory._LIMITS["max_files"] = 999
        with self.assertRaises(TypeError):
            plan([], max_files=999)

    def test_missing_categories_are_only_observation_not_absence_claims(self):
        result = plan([entry("src/test_app.py")])
        self.assertEqual(result["not_seen_categories"], list(inventory._CATEGORIES))
        self.assertFalse(result["inventory_complete"])
        self.assertEqual(result["uncertainty"], "metadata_only_content_not_read")
        for forbidden in ("stack", "vulnerabilities", "no_tests", "project_complete"):
            self.assertNotIn(forbidden, result)

    def test_all_results_remain_non_authorizing_and_not_inventoried(self):
        for result in (plan([]), plan([entry("package.json")]),
                       plan([entry("README.md", 131073)]), plan([], truncated=True)):
            with self.subTest(status=result["status"]):
                self.assertIs(result["execution_authorized"], False)
                self.assertIs(result["inventory_complete"], False)

    def test_implementation_imports_only_pure_standard_library_helpers(self):
        tree = ast.parse(inspect.getsource(inventory))
        imports = set()
        calls = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imports.update(item.name for item in node.names)
            elif isinstance(node, ast.ImportFrom):
                imports.add(node.module)
            elif isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
                calls.add(node.func.id)
        self.assertEqual(imports, {"hashlib", "json", "re", "types", "unicodedata"})
        self.assertFalse({"open", "exec", "eval", "__import__", "compile"} & calls)


if __name__ == "__main__":
    unittest.main()
