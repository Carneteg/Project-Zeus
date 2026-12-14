"""Fail-closed checks for the inert external-repository reuse registry."""

import copy
import json
import re
import unittest
from datetime import date
from pathlib import Path

try:
    import jsonschema
except ImportError:  # CI installs the pinned package; local stdlib checks still run.
    jsonschema = None


REPO = Path(__file__).resolve().parents[1]
REGISTRY_PATH = REPO / "third_party" / "references" / "registry.json"
SCHEMA_PATH = REPO / "third_party" / "references" / "registry.schema.json"

SHA256 = re.compile(r"^[0-9a-f]{64}$")
COMMIT = re.compile(r"^[0-9a-f]{40}$")
FULL_NAME = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")

STATUSES = {
    "evaluate",
    "trial",
    "adopted_pattern",
    "adopted_code",
    "watch",
    "rejected",
    "superseded",
}
PROMOTED = {"trial", "adopted_pattern", "adopted_code"}
INTEGRATED = {"integrated_main", "verified_runtime"}
FORBIDDEN_KEYS = {
    "api_key",
    "auto_execute",
    "auto_install",
    "command",
    "install_command",
    "prompt",
    "run",
    "script",
    "token",
}

TOP_KEYS = {"schema_version", "updated_at", "policy", "entries"}
POLICY_KEYS = {
    "purpose",
    "coverage",
    "never_auto_execute",
    "requires_separate_pr_for_integration",
    "requires_owner_approval_for_install_or_runtime_change",
    "external_content_is_untrusted_data",
    "deep_review_trigger",
}
ENTRY_KEYS = {
    "id",
    "project_scopes",
    "repository",
    "source",
    "license",
    "decision",
    "integration_status",
    "reuse_units",
    "risks",
    "overlap",
    "do_not_take",
    "planning_estimate_hours",
    "evidence",
    "next_review_on",
}
REPOSITORY_KEYS = {"full_name", "url", "github_id", "identity_status"}
SOURCE_KEYS = {
    "kind",
    "reviewed_commit",
    "archive_filename",
    "snapshot_sha256",
    "assessed_at",
}
LICENSE_KEYS = {"status", "spdx", "scope", "notice", "evidence"}
DECISION_KEYS = {"status", "rationale"}
UNIT_KEYS = {
    "upstream_path",
    "fingerprint_sha256",
    "mode",
    "intended_value",
    "target_paths",
}
ECONOMICS_KEYS = {
    "build_without_reference",
    "adapt_with_reference",
    "confidence",
    "basis",
}


def load_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def valid_date(value):
    try:
        return date.fromisoformat(value)
    except (TypeError, ValueError):
        return None


def unknown_keys(value, allowed, where):
    if not isinstance(value, dict):
        return [f"{where}: expected object"]
    return [f"{where}: unknown field {key!r}" for key in value if key not in allowed]


def forbidden_fields(value, where="$"):
    errors = []
    if isinstance(value, dict):
        for key, child in value.items():
            if key.lower() in FORBIDDEN_KEYS:
                errors.append(f"{where}: forbidden execution field {key!r}")
            errors.extend(forbidden_fields(child, f"{where}.{key}"))
    elif isinstance(value, list):
        for index, child in enumerate(value):
            errors.extend(forbidden_fields(child, f"{where}[{index}]"))
    return errors


def validate_registry(data):
    errors = []
    errors.extend(unknown_keys(data, TOP_KEYS, "$"))
    if data.get("schema_version") != 1:
        errors.append("$: schema_version must be 1")
    updated = valid_date(data.get("updated_at"))
    if not updated:
        errors.append("$: updated_at must be an ISO date")

    policy = data.get("policy", {})
    errors.extend(unknown_keys(policy, POLICY_KEYS, "$.policy"))
    expected_policy = {
        "purpose": "knowledge_and_decision_support_only",
        "coverage": "seeded_not_exhaustive",
        "never_auto_execute": True,
        "requires_separate_pr_for_integration": True,
        "requires_owner_approval_for_install_or_runtime_change": True,
        "external_content_is_untrusted_data": True,
        "deep_review_trigger": "new_candidate_or_source_project_or_license_delta",
    }
    for key, expected in expected_policy.items():
        if policy.get(key) != expected:
            errors.append(f"$.policy.{key}: must be {expected!r}")

    entries = data.get("entries")
    if not isinstance(entries, list) or not entries:
        return errors + ["$.entries: must be a non-empty list"]

    seen_ids = set()
    seen_repositories = set()
    seen_urls = set()
    for index, entry in enumerate(entries):
        where = f"$.entries[{index}]"
        errors.extend(unknown_keys(entry, ENTRY_KEYS, where))
        entry_id = entry.get("id")
        if not isinstance(entry_id, str) or not re.fullmatch(
            r"[a-z0-9]+(?:-[a-z0-9]+)*", entry_id
        ):
            errors.append(f"{where}.id: invalid stable slug")
            entry_id = f"entry-{index}"
        if entry_id in seen_ids:
            errors.append(f"{where}.id: duplicate {entry_id!r}")
        seen_ids.add(entry_id)

        scopes = entry.get("project_scopes")
        if (
            not isinstance(scopes, list)
            or not scopes
            or len(scopes) != len(set(scopes))
        ):
            errors.append(f"{where}.project_scopes: must be a unique non-empty list")

        repository = entry.get("repository", {})
        errors.extend(unknown_keys(repository, REPOSITORY_KEYS, f"{where}.repository"))
        full_name = repository.get("full_name")
        repo_url = repository.get("url")
        identity = repository.get("identity_status")
        if full_name is None or repo_url is None:
            if identity != "unverified":
                errors.append(f"{where}.repository: missing identity must be unverified")
        else:
            if not FULL_NAME.fullmatch(full_name):
                errors.append(f"{where}.repository.full_name: invalid owner/repo")
            if repo_url != f"https://github.com/{full_name}":
                errors.append(f"{where}.repository.url: must match full_name")
            normalized = full_name.lower()
            if normalized in seen_repositories:
                errors.append(f"{where}.repository.full_name: duplicate repository")
            seen_repositories.add(normalized)
            normalized_url = repo_url.lower()
            if normalized_url in seen_urls:
                errors.append(f"{where}.repository.url: duplicate URL")
            seen_urls.add(normalized_url)
        if identity not in {
            "verified_github",
            "verified_from_archive_metadata",
            "unverified",
        }:
            errors.append(f"{where}.repository.identity_status: invalid status")
        github_id = repository.get("github_id")
        if github_id is not None and (
            not isinstance(github_id, int) or isinstance(github_id, bool) or github_id < 1
        ):
            errors.append(f"{where}.repository.github_id: invalid GitHub ID")

        source = entry.get("source", {})
        errors.extend(unknown_keys(source, SOURCE_KEYS, f"{where}.source"))
        assessed = valid_date(source.get("assessed_at"))
        if not assessed:
            errors.append(f"{where}.source.assessed_at: invalid date")
        elif updated and assessed > updated:
            errors.append(f"{where}.source.assessed_at: later than registry update")
        source_kind = source.get("kind")
        commit = source.get("reviewed_commit")
        snapshot = source.get("snapshot_sha256")
        if source_kind not in {"github_commit", "archive_snapshot"}:
            errors.append(f"{where}.source.kind: invalid source kind")
        if commit is not None and not COMMIT.fullmatch(commit):
            errors.append(f"{where}.source.reviewed_commit: full commit required")
        if snapshot is not None and not SHA256.fullmatch(snapshot):
            errors.append(f"{where}.source.snapshot_sha256: invalid SHA-256")
        if source_kind == "github_commit" and not commit:
            errors.append(f"{where}.source: github_commit requires reviewed_commit")
        if source_kind == "archive_snapshot" and not (
            source.get("archive_filename") and snapshot
        ):
            errors.append(f"{where}.source: archive_snapshot requires locked archive")

        licence = entry.get("license", {})
        errors.extend(unknown_keys(licence, LICENSE_KEYS, f"{where}.license"))
        licence_status = licence.get("status")
        if licence_status not in {"verified", "partial", "missing"}:
            errors.append(f"{where}.license.status: invalid status")
        if licence_status == "missing" and licence.get("spdx") is not None:
            errors.append(f"{where}.license.spdx: missing licence must be null")
        for key in ("scope", "notice"):
            if not isinstance(licence.get(key), str) or not licence[key].strip():
                errors.append(f"{where}.license.{key}: required")
        licence_evidence = licence.get("evidence", [])
        if licence_status in {"verified", "partial"} and not licence_evidence:
            errors.append(f"{where}.license.evidence: required for {licence_status} licence")
        if licence_status == "missing" and licence_evidence:
            errors.append(f"{where}.license.evidence: missing licence cannot have evidence")
        if not isinstance(licence_evidence, list):
            errors.append(f"{where}.license.evidence: must be a list")
            licence_evidence = []
        for evidence_index, licence_proof in enumerate(licence_evidence):
            proof_where = f"{where}.license.evidence[{evidence_index}]"
            proof_kind = licence_proof.get("kind") if isinstance(licence_proof, dict) else None
            if proof_kind == "github_url":
                errors.extend(unknown_keys(licence_proof, {"kind", "url"}, proof_where))
                proof_url = licence_proof.get("url", "")
                expected_prefix = (
                    f"https://github.com/{full_name}/blob/{commit}/"
                    if full_name and commit
                    else None
                )
                if not expected_prefix or not proof_url.startswith(expected_prefix):
                    errors.append(
                        f"{proof_where}: GitHub licence URL must bind repository and reviewed_commit"
                    )
            elif proof_kind == "archive_member":
                errors.extend(unknown_keys(
                    licence_proof,
                    {"kind", "path", "fingerprint_sha256"},
                    proof_where,
                ))
                proof_path = Path(str(licence_proof.get("path", "")))
                if source_kind != "archive_snapshot" or not snapshot:
                    errors.append(f"{proof_where}: archive evidence requires archive_snapshot source")
                if (
                    not str(proof_path)
                    or proof_path.is_absolute()
                    or ".." in proof_path.parts
                ):
                    errors.append(f"{proof_where}.path: unsafe archive member")
                if not SHA256.fullmatch(str(licence_proof.get("fingerprint_sha256", ""))):
                    errors.append(f"{proof_where}.fingerprint_sha256: invalid SHA-256")
            else:
                errors.append(f"{proof_where}.kind: invalid licence evidence kind")

        decision = entry.get("decision", {})
        errors.extend(unknown_keys(decision, DECISION_KEYS, f"{where}.decision"))
        status = decision.get("status")
        if status not in STATUSES:
            errors.append(f"{where}.decision.status: invalid status")
        if not isinstance(decision.get("rationale"), str) or not decision["rationale"].strip():
            errors.append(f"{where}.decision.rationale: required")
        if status in PROMOTED:
            if not commit:
                errors.append(f"{where}: promoted status requires reviewed_commit")
            if licence_status != "verified":
                errors.append(f"{where}: promoted status requires verified licence")
            if identity == "unverified":
                errors.append(f"{where}: promoted status requires verified identity")

        integration = entry.get("integration_status")
        if integration not in {
            "reference_only",
            "prototype_offline",
            "planned",
            "integrated_main",
            "verified_runtime",
        }:
            errors.append(f"{where}.integration_status: invalid status")
        evidence = entry.get("evidence", [])
        if not isinstance(evidence, list):
            errors.append(f"{where}.evidence: must be a list")
            evidence = []
        if status in PROMOTED and not evidence:
            errors.append(f"{where}: promoted status requires implementation evidence")
        if status == "trial" and integration not in {"planned", "prototype_offline"}:
            errors.append(f"{where}: trial requires planned or prototype_offline status")
        if status in {"adopted_pattern", "adopted_code"} and integration not in INTEGRATED:
            errors.append(f"{where}: adopted status requires integrated_main or verified_runtime")
        if integration in {"prototype_offline", "integrated_main", "verified_runtime"} and not evidence:
            errors.append(f"{where}: implementation status requires evidence")

        units = entry.get("reuse_units")
        if not isinstance(units, list):
            errors.append(f"{where}.reuse_units: must be a list")
            units = []
        for unit_index, unit in enumerate(units):
            unit_where = f"{where}.reuse_units[{unit_index}]"
            errors.extend(unknown_keys(unit, UNIT_KEYS, unit_where))
            if not SHA256.fullmatch(str(unit.get("fingerprint_sha256", ""))):
                errors.append(f"{unit_where}.fingerprint_sha256: invalid SHA-256")
            for key in ("upstream_path", "intended_value"):
                if not isinstance(unit.get(key), str) or not unit[key].strip():
                    errors.append(f"{unit_where}.{key}: required")
        if status == "rejected" and units:
            errors.append(f"{where}: rejected entry cannot select reuse units")
        if status in {"adopted_pattern", "adopted_code"}:
            if not units or any(not unit.get("target_paths") for unit in units):
                errors.append(f"{where}: adopted status requires target_paths")
            for unit in units:
                for target in unit.get("target_paths", []):
                    target_path = Path(target)
                    if (
                        target_path.is_absolute()
                        or ".." in target_path.parts
                        or not (REPO / target_path).is_file()
                    ):
                        errors.append(f"{where}: missing, unsafe or non-file target path {target!r}")
            if not any(
                Path(item).parts
                and Path(item).parts[0] == "tests"
                and (REPO / item).is_file()
                for item in evidence
                if isinstance(item, str)
            ):
                errors.append(f"{where}: adopted status requires test evidence")
        if status == "adopted_code":
            if not any(
                Path(item).parts
                and Path(item).parts[0] == "LICENSES"
                and (REPO / item).is_file()
                for item in evidence
                if isinstance(item, str)
            ):
                errors.append(f"{where}: adopted_code requires local licence evidence")

        risks = entry.get("risks")
        if not isinstance(risks, list) or not risks:
            errors.append(f"{where}.risks: non-empty list required")

        economics = entry.get("planning_estimate_hours")
        if economics is not None:
            errors.extend(unknown_keys(economics, ECONOMICS_KEYS, f"{where}.planning_estimate_hours"))
            scratch = economics.get("build_without_reference", {})
            adapted = economics.get("adapt_with_reference", {})
            for label, interval in (("build_without_reference", scratch), ("adapt_with_reference", adapted)):
                low, high = interval.get("min"), interval.get("max")
                if not all(isinstance(value, (int, float)) and not isinstance(value, bool) for value in (low, high)):
                    errors.append(f"{where}.planning_estimate_hours.{label}: numeric interval required")
                elif low < 0 or high < low:
                    errors.append(f"{where}.planning_estimate_hours.{label}: invalid interval")
            if all(isinstance(value, (int, float)) and not isinstance(value, bool)
                   for value in (scratch.get("min"), scratch.get("max"), adapted.get("min"), adapted.get("max"))):
                if adapted["min"] > scratch["min"] or adapted["max"] > scratch["max"]:
                    errors.append(f"{where}.planning_estimate_hours: adaptation cannot claim more work saved than baseline")
            if economics.get("confidence") not in {"low", "medium", "high"}:
                errors.append(f"{where}.planning_estimate_hours.confidence: invalid")
            if not isinstance(economics.get("basis"), str) or not economics["basis"].strip():
                errors.append(f"{where}.planning_estimate_hours.basis: required")

        if integration in INTEGRATED and not evidence:
            errors.append(f"{where}: integrated status requires evidence")
        for item in evidence:
            if not isinstance(item, str):
                errors.append(f"{where}.evidence: entries must be strings")
                continue
            if Path(item).is_absolute() or ".." in Path(item).parts or not (REPO / item).is_file():
                errors.append(f"{where}.evidence: missing, unsafe or non-file path {item!r}")

        next_review = entry.get("next_review_on")
        if next_review is not None:
            parsed_review = valid_date(next_review)
            if not parsed_review:
                errors.append(f"{where}.next_review_on: invalid date")
            elif assessed and parsed_review < assessed:
                errors.append(f"{where}.next_review_on: before assessed_at")

    errors.extend(forbidden_fields(data))
    return errors


class ReferenceRegistry(unittest.TestCase):
    def setUp(self):
        self.registry = load_json(REGISTRY_PATH)

    @staticmethod
    def entry(data, entry_id):
        return next(entry for entry in data["entries"] if entry["id"] == entry_id)

    def assert_invalid(self, mutate, needle):
        broken = copy.deepcopy(self.registry)
        mutate(broken)
        errors = validate_registry(broken)
        self.assertTrue(
            any(needle in error for error in errors),
            f"Expected {needle!r} in {errors!r}",
        )

    def test_registry_is_valid(self):
        self.assertEqual(validate_registry(self.registry), [])

    def test_schema_is_valid_json(self):
        schema = load_json(SCHEMA_PATH)
        self.assertEqual(schema["$schema"], "https://json-schema.org/draft/2020-12/schema")
        self.assertFalse(schema["additionalProperties"])

    @unittest.skipUnless(jsonschema, "jsonschema is installed in CI")
    def test_registry_matches_the_json_schema(self):
        schema = load_json(SCHEMA_PATH)
        jsonschema.Draft202012Validator.check_schema(schema)
        validator = jsonschema.Draft202012Validator(
            schema, format_checker=jsonschema.FormatChecker()
        )
        self.assertEqual(list(validator.iter_errors(self.registry)), [])

    def test_initial_review_is_present_but_not_claimed_as_integration(self):
        by_id = {entry["id"]: entry for entry in self.registry["entries"]}
        expected = {
            "routellm",
            "litellm",
            "langfuse",
            "autogen",
            "crewai",
            "openclaw",
            "langgraph",
            "temporal",
            "rea",
            "vllm",
            "fastpix-supabase",
            "nextjs",
            "fastapi",
            "awesome",
            "public-apis",
            "awesome-openrouter",
            "ts-morph",
            "ast-grep",
            "500-ai-agents-projects",
            "ecc",
            "agent-tincan",
            "andrej-karpathy-skills",
            "ever-teams",
            "ever-works",
            "last30days-skill",
            "openbot",
            "pandaos",
            "xstate", "gorules-zen", "json-rules-engine", "open-saas",
            "next-saas-stripe-starter", "medusa", "openhands", "metagpt",
            "swe-agent", "hatchet", "trigger-dev", "inngest",
            # 2026-12-10: de fem agent-skillpaketen (tråden "Ta in värdefulla agent-skills i Zeus"), bara referens.
            "elephant-goldfish-model", "cloudflare-security-audit-skill", "mattpocock-skills",
            "addyosmani-agent-skills", "kepano-obsidian-skills",
        }
        # Ägarbeslut 2026-11-11: kod från exakt dessa två källor är införd. Allt annat är fortsatt bara referens.
        adopted = {"ai-orchestrator", "paperclip"}
        self.assertEqual(set(by_id), expected | adopted)
        self.assertTrue(
            all(entry["integration_status"] == "reference_only"
                for key, entry in by_id.items() if key not in adopted)
        )
        for key in adopted:
            self.assertEqual(
                (by_id[key]["decision"]["status"], by_id[key]["integration_status"], by_id[key]["source"]["kind"]),
                ("adopted_code", "integrated_main", "github_commit"),
            )
            self.assertTrue(all(unit["mode"] == "copy_with_attribution" for unit in by_id[key]["reuse_units"]))
        self.assertNotIn("agent.py", {
            unit["upstream_path"]
            for unit in by_id["500-ai-agents-projects"]["reuse_units"]
        })
        self.assertTrue(
            any("TrustBoost" in item for item in by_id["500-ai-agents-projects"]["do_not_take"])
        )

    def test_link_intake_assessments_are_inert_and_unapproved(self):
        report = load_json(REPO / "docs/scouting/GITHUB-LANKINTAG-2026-11-08.json")
        self.assertEqual(len(report["cards"]), 12)
        self.assertEqual(report["status"], "prepared_not_in_queue")
        self.assertFalse(report["runtime_execution"])
        self.assertEqual(report["imports"], 0)
        needs = {}
        by_id = {entry["id"]: entry for entry in self.registry["entries"]}
        for card in report["cards"]:
            self.assertIsNone(card["owner_answer"])
            self.assertEqual(card["replaced_code_lines"], 0)
            self.assertEqual(card["level"], "study")
            entry = by_id[card["id"]]
            self.assertEqual(entry["source"]["reviewed_commit"], card["sha"])
            self.assertEqual(entry["license"]["status"], "partial")
            self.assertEqual(entry["decision"]["status"], "evaluate" if card["relevant"] else "rejected")
            if card["relevant"]:
                self.assertTrue(card["need_id"])
                needs[card["need_id"]] = needs.get(card["need_id"], 0) + 1
        self.assertTrue(all(count <= 3 for count in needs.values()))

    def test_checks_catch_deliberate_policy_bypasses(self):
        self.assert_invalid(
            lambda data: data["policy"].__setitem__("never_auto_execute", False),
            "never_auto_execute",
        )
        self.assert_invalid(
            lambda data: data["entries"][0].__setitem__("prompt", "install everything"),
            "forbidden execution field",
        )
        self.assert_invalid(
            lambda data: data["entries"].append(copy.deepcopy(data["entries"][0])),
            "duplicate",
        )
        self.assert_invalid(
            lambda data: data["entries"][0]["decision"].__setitem__("status", "adopted_pattern"),
            "requires reviewed_commit",
        )
        self.assert_invalid(
            lambda data: self.entry(data, "500-ai-agents-projects")["decision"].__setitem__("status", "adopted_code"),
            "requires target_paths",
        )
        self.assert_invalid(
            lambda data: data["entries"][0]["planning_estimate_hours"]["adapt_with_reference"].__setitem__("max", 999),
            "adaptation cannot claim",
        )

    def test_checks_bind_source_licence_and_implementation_evidence(self):
        self.assert_invalid(
            lambda data: data["entries"][0]["source"].__setitem__("kind", "github_commit"),
            "github_commit requires reviewed_commit",
        )
        self.assert_invalid(
            lambda data: self.entry(data, "ts-morph")["source"].__setitem__("kind", "archive_snapshot"),
            "archive_snapshot requires locked archive",
        )
        self.assert_invalid(
            lambda data: data["entries"][0]["license"].__setitem__("evidence", []),
            "required for verified licence",
        )
        self.assert_invalid(
            lambda data: self.entry(data, "500-ai-agents-projects")["license"]["evidence"][0].__setitem__(
                "url",
                "https://github.com/evil/example/blob/9beeb721c2af551bacaab827a76bddaecaa0ca5e/LICENSE",
            ),
            "bind repository and reviewed_commit",
        )

        def falsely_adopt_pattern(data):
            entry = self.entry(data, "ts-morph")
            entry["decision"]["status"] = "adopted_pattern"
            entry["integration_status"] = "integrated_main"

        self.assert_invalid(falsely_adopt_pattern, "adopted status requires target_paths")

        def unsupported_trial(data):
            entry = self.entry(data, "500-ai-agents-projects")
            entry["decision"]["status"] = "trial"
            entry["integration_status"] = "planned"

        self.assert_invalid(unsupported_trial, "promoted status requires implementation evidence")

        self.assert_invalid(
            lambda data: self.entry(data, "500-ai-agents-projects").__setitem__(
                "integration_status", "prototype_offline"
            ),
            "implementation status requires evidence",
        )

        def url_only_trial(data):
            entry = self.entry(data, "500-ai-agents-projects")
            entry["decision"]["status"] = "trial"
            entry["integration_status"] = "planned"
            entry["evidence"] = ["https://example.invalid/not-an-existing-file"]

        self.assert_invalid(url_only_trial, "missing, unsafe or non-file path")

        def url_only_prototype(data):
            entry = self.entry(data, "500-ai-agents-projects")
            entry["integration_status"] = "prototype_offline"
            entry["evidence"] = ["https://example.invalid/not-an-existing-file"]

        self.assert_invalid(url_only_prototype, "missing, unsafe or non-file path")

    def test_directories_are_not_implementation_evidence(self):
        def adopted_with_test_directory(data):
            entry = self.entry(data, "ts-morph")
            entry["decision"]["status"] = "adopted_pattern"
            entry["integration_status"] = "integrated_main"
            entry["reuse_units"] = [{
                "upstream_path": "src/example.ts",
                "fingerprint_sha256": "0" * 64,
                "mode": "adapt_pattern",
                "intended_value": "negative test",
                "target_paths": ["third_party/references/README.md"],
            }]
            entry["evidence"] = ["tests/"]

        self.assert_invalid(adopted_with_test_directory, "requires test evidence")

        def adopted_code_with_licence_directory(data):
            entry = self.entry(data, "ts-morph")
            entry["decision"]["status"] = "adopted_code"
            entry["integration_status"] = "integrated_main"
            entry["reuse_units"] = [{
                "upstream_path": "src/example.ts",
                "fingerprint_sha256": "0" * 64,
                "mode": "copy_with_attribution",
                "intended_value": "negative test",
                "target_paths": ["third_party/references/README.md"],
            }]
            entry["evidence"] = [
                "tests/test_reference_registry.py",
                "LICENSES/",
            ]

        self.assert_invalid(
            adopted_code_with_licence_directory,
            "requires local licence evidence",
        )


if __name__ == "__main__":
    unittest.main()
