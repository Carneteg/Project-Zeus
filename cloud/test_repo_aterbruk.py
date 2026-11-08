"""Network-free contract probes. These are not database or production proofs."""
import base64
import copy
import hashlib
import json
import unittest
from unittest.mock import patch

from cloud import repo_aterbruk as r


SHA = "a" * 40
LICENSE = "A test licence fixture, not an upstream licence proof.\n"
CODE = "def twice(value):\n    return value * 2\n"


def card(**values):
    data = {"repo": "example/sample", "sha": SHA, "need_id": "87", "relevant": True,
            "level": "module", "files": ["src/pure.py"], "license": "MIT",
            "overlap": ["existing utility"], "do_not_take": ["runtime"],
            "replaced_code": ["cloud/example_adapter.py"], "maintenance_risk": "pinned upstream"}
    data.update(values)
    return data


def blob(text):
    raw = text.encode()
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


class Fixture:
    def __init__(self, files=None):
        self.files = {"LICENSE": LICENSE, "src/pure.py": CODE, **(files or {})}
        self.calls = []
        self.responses = {}
        self.base = "/repos/example/sample"
        self.responses[self.base] = (200, {"full_name": "example/sample", "id": 42, "default_branch": "main"})
        self.responses[self.base + "/commits/main"] = (200, {"sha": SHA})
        self.responses[self.base + "/git/trees/" + SHA + "?recursive=1"] = (200, {
            "truncated": False, "tree": [{"path": path, "sha": blob(text), "type": "blob", "mode": "100644"}
                                         for path, text in self.files.items()]})
        for path, text in self.files.items():
            self.responses[self.base + "/contents/" + path + "?ref=" + SHA] = (200, {
                "type": "file", "path": path, "sha": blob(text), "encoding": "base64",
                "content": base64.b64encode(text.encode()).decode(), "size": len(text.encode())})

    def get(self, path):
        self.calls.append(path)
        return copy.deepcopy(self.responses.get(path, (404, None)))

    def reader(self):
        return r.PinnedReader(r.github_link("https://github.com/example/sample"), self.get).pin()

    def proof(self, path, sha):
        return {"allowed": True, "spdx": "MIT", "sha": sha, "license_path": "LICENSE",
                "license_sha256": hashlib.sha256(LICENSE.encode()).hexdigest()}


class LinkTests(unittest.TestCase):
    def test_root_and_locked_blob(self):
        self.assertEqual(r.github_link("https://github.com/example/sample.git/").repo, "example/sample")
        link = r.github_link("https://github.com/example/sample/blob/" + SHA + "/src/pure.py")
        self.assertEqual((link.ref, link.path), (SHA, "src/pure.py"))

    def test_untrusted_link_forms_fail(self):
        for value in ["http://github.com/o/r", "https://github.com.evil/o/r", "https://user@github.com/o/r",
                      "https://github.com/o/r?x=1", "https://github.com/o/r#x", "https://github.com/o/r/../../x",
                      "https://github.com/o/r/blob/main/%2e%2e/key", "https://github.com/o/r;echo",
                      " https://github.com/o/r", "https://github.com/o/r\n", "https://github.com/o/r/issues/1"]:
            with self.subTest(value=value), self.assertRaises(r.ReuseError):
                r.github_link(value)

    def test_paths_do_not_normalize_attacks(self):
        for path in ["/root", "../x", "x//y", "x/./y", "x\\y", "x\x00y", "x/Ａ.py", "x/\u200b.py"]:
            self.assertFalse(r.path_ok(path), path)


class ReaderTests(unittest.TestCase):
    def test_all_content_uses_the_same_commit_and_cache(self):
        f = Fixture()
        reader = f.reader()
        self.assertEqual(reader.read("src/pure.py"), CODE)
        self.assertEqual(reader.read("src/pure.py"), CODE)
        self.assertEqual(len([p for p in f.calls if "/contents/" in p]), 1)
        self.assertTrue(all(p.endswith("?ref=" + SHA) for p in f.calls if "/contents/" in p))

    def test_relocated_repository_is_not_accepted(self):
        f = Fixture()
        f.responses[f.base][1]["full_name"] = "other/repo"
        with self.assertRaisesRegex(r.ReuseError, "repository_mismatch"):
            f.reader()

    def test_incomplete_tree_never_gives_a_safe_import(self):
        f = Fixture()
        f.responses[f.base + "/git/trees/" + SHA + "?recursive=1"][1]["truncated"] = True
        with self.assertRaisesRegex(r.ReuseError, "incomplete_tree"):
            f.reader()

    def test_symlink_and_executable_file_rejected_without_content_read(self):
        for mode in ["120000", "160000", "100755"]:
            f = Fixture()
            f.responses[f.base + "/git/trees/" + SHA + "?recursive=1"][1]["tree"][1]["mode"] = mode
            reader = f.reader()
            with self.assertRaisesRegex(r.ReuseError, "not_regular_file"):
                reader.read("src/pure.py")
            self.assertFalse(any("/contents/" in p for p in f.calls))

    def test_contents_identity_and_bytes_are_checked(self):
        for key, value in [("path", "other.py"), ("sha", "b" * 40), ("type", "symlink"),
                           ("content", base64.b64encode(b"changed").decode()), ("size", True)]:
            f = Fixture()
            f.responses[f.base + "/contents/src/pure.py?ref=" + SHA][1][key] = value
            with self.subTest(key=key), self.assertRaises(r.ReuseError):
                f.reader().read("src/pure.py")

    def test_secret_is_not_returned_to_model(self):
        f = Fixture({"src/pure.py": 'api_key = "a-very-long-test-value"'})
        with self.assertRaisesRegex(r.ReuseError, "secret_detected"):
            f.reader().read("src/pure.py")

    def test_no_anonymous_retry_on_read_failure(self):
        f = Fixture()
        f.responses[f.base] = (403, {"token": "not-propagated"})
        with self.assertRaisesRegex(r.ReuseError, "read_failed"):
            f.reader()
        self.assertEqual(f.calls, [f.base])


class PolicyTests(unittest.TestCase):
    def test_25_includes_actual_reserved_and_next_call(self):
        self.assertTrue(r.assessment_room("10", "10", "5"))
        self.assertFalse(r.assessment_room("10", "10", "5.0001"))

    def test_unknown_cost_is_not_zero(self):
        for value in [None, True, "NaN", "Infinity", "-1", "unknown"]:
            with self.subTest(value=value), self.assertRaises(r.ReuseError):
                r.assessment_room(value, 0, 0)

    def test_open_need_and_three_candidate_limit(self):
        r.verify_card(card(), {"87"}, 2)
        with self.assertRaisesRegex(r.ReuseError, "candidate_limit"):
            r.verify_card(card(), {"87"}, 3)
        with self.assertRaisesRegex(r.ReuseError, "no_open_need"):
            r.verify_card(card(), set(), 0)
        r.verify_card(card(relevant=False, need_id=None), set(), 0)

    def test_three_answers_remain_distinct(self):
        self.assertEqual(r.decision_outcome(False, "module", "no", "", []),
                         {"status": "archived", "override": False, "import": False})
        self.assertEqual(r.decision_outcome(True, "module", "take", "", [])["status"], "ready_for_import")
        self.assertEqual(r.decision_outcome(False, "module", "take", "", [])["status"], "needs_reason")
        self.assertTrue(r.decision_outcome(False, "module", "take_with_reason", "owner source", [])["override"])
        with self.assertRaisesRegex(r.ReuseError, "reason_required"):
            r.decision_outcome(False, "module", "take_with_reason", " ", [])

    def test_override_never_opens_security_or_licence_gates(self):
        for finding in ["license_not_verified", "installation_script", "secret_detected", "network_code"]:
            out = r.decision_outcome(False, "framework", "take_with_reason", "owner source", [finding])
            self.assertEqual(out["status"], "blocked")
            self.assertFalse(out["import"])

    def test_dynamic_python_and_non_python_fail_closed(self):
        self.assertEqual(r.executable_findings("x.py", CODE), [])
        for text in ["import os", "import socket", "eval('1')", "x.__class__", "__builtins__"]:
            self.assertTrue(r.executable_findings("x.py", text), text)
        self.assertIn("unsupported_executable_language", r.executable_findings("x.ts", "const a = 1"))

    def test_case_variants_use_the_same_scanner(self):
        self.assertEqual(r.executable_findings("pure.PY", CODE), [])
        self.assertEqual(r.executable_findings("notes.MD", "a note"), [])
        self.assertIn("dynamic_code", r.executable_findings("pure.Py", "eval('1')"))

    def test_first_module_lane_rejects_imports_and_attribute_calls(self):
        for text in ["from collections.abc import Iterable", "import re._compiler", "from re import _compiler", "from math import *", "from .collections import abc"]:
            self.assertIn("unapproved_import", r.executable_findings("pure.py", text))
        self.assertIn("dynamic_code", r.executable_findings("pure.py", "import re\nx = re._compiler"))

    def test_allowed_module_escape_and_indirect_call_are_blocked(self):
        # Scanner input only; never execute these upstream payloads.
        for text in ["import enum\nenum.sys.modules['os'].system('clear')",
                     "from enum import sys as s\ns.modules['os'].system('clear')",
                     "def fn(callback):\n    return callback('clear')"]:
            self.assertTrue(r.executable_findings("pure.py", text), text)

    def test_secret_labels_in_json_yaml_and_short_values_are_blocked(self):
        for text in ['{"api_key": "example-key-value"}', 'api_key: example-key-value',
                     'api_key = "x"', '{"access_token":"short"}']:
            self.assertIn("secret_detected", r.executable_findings("data.json", text))

    def test_lifecycle_scripts_never_run_and_are_blocked(self):
        with patch("subprocess.run", side_effect=AssertionError("must not execute")):
            for event in r.LIFECYCLE:
                text = json.dumps({"license": "MIT", "scripts": {event: "echo test"}})
                self.assertIn("installation_script", r.manifest_findings("package.json", text, "framework"))
            self.assertIn("installation_script", r.executable_findings("install.sh", "echo test"))

    def test_dependencies_require_framework_even_with_allowed_licence(self):
        text = json.dumps({"license": "ISC", "dependencies": {"something": "1.0.0"}})
        self.assertIn("module_has_dependencies", r.manifest_findings("package.json", text, "module"))
        self.assertNotIn("module_has_dependencies", r.manifest_findings("package.json", text, "framework"))

    def test_non_string_licence_is_a_finding_not_an_exception(self):
        for value in [{"type": "MIT"}, ["MIT"], 42, True]:
            with self.subTest(value=value):
                self.assertIn("forbidden_manifest_license", r.manifest_findings("package.json", json.dumps({"license": value}), "module"))


class PlanTests(unittest.TestCase):
    def plan(self, f, assessment=None, **kwargs):
        return r.import_plan(f.reader(), assessment or card(), license_check=kwargs.pop("license_check", f.proof),
                             answer=kwargs.pop("answer", "take"), open_need_ids={"87"}, **kwargs)

    def test_only_isolated_source_licence_and_receipt_are_proposed(self):
        plan = self.plan(Fixture())
        prefix = "third_party/example--sample@" + SHA + "/"
        self.assertEqual(set(plan["files"]), {prefix + "src/pure.py", prefix + "LICENSE", prefix + "ZEUS-RECEIPT.json"})
        self.assertEqual(plan["files"][prefix + "src/pure.py"], CODE)
        self.assertEqual(plan["receipt"]["release_status"], "not_authorized")
        self.assertEqual(plan["receipt"]["scan"]["status"], "passed")

    def test_no_or_study_proposes_no_copied_bytes(self):
        self.assertEqual(self.plan(Fixture(), answer="no")["files"], {})
        self.assertEqual(self.plan(Fixture(), card(level="study"))["files"], {})

    def test_gpl_with_owner_reason_is_still_blocked(self):
        f = Fixture()
        def gpl(path, sha):
            return {**f.proof(path, sha), "spdx": "GPL-3.0-only"}
        plan = self.plan(f, card(relevant=False, need_id=None), license_check=gpl,
                         answer="take_with_reason", reason="I want this repository")
        self.assertEqual(plan["files"], {})
        self.assertEqual(plan["outcome"]["status"], "blocked")
        self.assertEqual(plan["receipt"]["assessment"]["relevant"], False)
        self.assertEqual(plan["receipt"]["owner_reason"], "I want this repository")

    def test_licence_must_be_on_the_source_commit_with_identical_bytes(self):
        for changes in [{"sha": "b" * 40}, {"license_sha256": "0" * 64}, {"allowed": False}]:
            f = Fixture()
            plan = self.plan(f, license_check=lambda path, sha: {**f.proof(path, sha), **changes})
            self.assertEqual(plan["files"], {})
            self.assertEqual(plan["outcome"]["status"], "blocked")

    def test_install_script_in_root_manifest_blocks_nested_module(self):
        f = Fixture({"package.json": json.dumps({"license": "MIT", "scripts": {"postinstall": "echo blocked"}})})
        plan = self.plan(f, answer="take_with_reason", reason="owner source")
        self.assertEqual(plan["files"], {})
        self.assertIn("installation_script", plan["receipt"]["scan"]["findings"])

    def test_network_code_cannot_be_proposed_in_own_cell(self):
        f = Fixture({"src/pure.py": "import requests\n"})
        plan = self.plan(f)
        self.assertEqual(plan["files"], {})
        self.assertIn("network_code", plan["receipt"]["scan"]["findings"])

    def test_changed_assessment_sha_cannot_reuse_snapshot(self):
        with self.assertRaisesRegex(r.ReuseError, "source_changed"):
            self.plan(Fixture(), card(sha="b" * 40))

    def test_no_filesystem_or_git_effect_even_for_an_accepted_plan(self):
        with patch("builtins.open", side_effect=AssertionError("no write")), \
             patch("subprocess.run", side_effect=AssertionError("no git")):
            self.assertTrue(self.plan(Fixture())["outcome"]["import"])

    def test_manifest_index_scans_large_tree_only_once(self):
        class CountEntries(dict):
            scans = 0
            def __iter__(self):
                self.scans += 1
                return super().__iter__()
        f = Fixture({"src/other.py": CODE})
        reader = f.reader()
        reader.entries = CountEntries(reader.entries)
        reader.entries.update({"unrelated/" + str(i): {} for i in range(2000)})
        result = r.import_plan(reader, card(files=["src/pure.py", "src/other.py"]),
                               license_check=f.proof, answer="take", open_need_ids={"87"})
        self.assertEqual(result["outcome"]["status"], "ready_for_import")
        self.assertEqual(reader.entries.scans, 1)


if __name__ == "__main__":
    unittest.main()
