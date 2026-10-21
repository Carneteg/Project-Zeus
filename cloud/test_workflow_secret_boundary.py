"""Static credential-boundary regression for Codex-owned cloud workflows.

This test deliberately does not inspect GitHub secret values, scopes, environment
settings, protection rules or administrator bypass. It proves only the reviewed
source invariant: a job that references a secret must name zeus-cloud.

The parser accepts a deliberately small workflow dialect and rejects unknown job
syntax. That is intentional: a security test must fail closed instead of silently
misreading valid but unsupported YAML.
"""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
WORKFLOWS = {
    ".github/workflows/zeus-build-live.yml": {
        "prepare": {"ZEUS_PRODUKTER_TOKEN"},
        "agent": {"SUPABASE_SERVICE_ROLE_KEY"},
        "publish": {
            "SUPABASE_SERVICE_ROLE_KEY",
            "ZEUS_PRODUKTER_TOKEN",
            "ZEUS_PUBLISH_GIT_TOKEN",
        },
        "reconcile": {"SUPABASE_SERVICE_ROLE_KEY"},
    },
    ".github/workflows/zeus-build-base.yml": {
        "prepare": {"ZEUS_PRODUKTER_TOKEN"},
    },
    ".github/workflows/zeus-cloud-run.yml": {
        "run_once": {"SUPABASE_SERVICE_ROLE_KEY"},
    },
}
SECRET_WORD = re.compile(r"\bsecrets\b")
SECRET_REFERENCE = re.compile(
    r"\$\{\{\s*secrets\.([A-Za-z_][A-Za-z0-9_]*)\s*\}\}"
)
JOB_CANDIDATE = re.compile(
    r"^  ([^ \t\r\n][^:\r\n]*):[ \t]*(?:#.*)?$", re.MULTILINE
)
PLAIN_KEY = re.compile(r"[A-Za-z0-9_-]+")
JOB_PROPERTY = re.compile(
    r"^    ([^ \t\r\n][^:\r\n]*):(.*)$", re.MULTILINE
)
ALLOWED_JOB_PROPERTIES = {
    "if", "needs", "runs-on", "timeout-minutes", "environment",
    "outputs", "steps",
}


class CredentialBoundaryError(AssertionError):
    """Workflow source violates the static credential boundary."""


def _plain_key(raw, context):
    if not PLAIN_KEY.fullmatch(raw):
        raise CredentialBoundaryError(f"{context}: unsupported YAML key {raw!r}")
    return raw


def _job_properties(name, block):
    properties = {}
    for match in JOB_PROPERTY.finditer(block):
        key = _plain_key(match.group(1), name)
        if key not in ALLOWED_JOB_PROPERTIES:
            raise CredentialBoundaryError(
                f"{name}: unsupported job property {key!r}"
            )
        if key in properties:
            raise CredentialBoundaryError(
                f"{name}: duplicate job property {key!r}"
            )
        value = match.group(2).strip()
        if value.startswith(("|", ">", "&", "*")):
            raise CredentialBoundaryError(
                f"{name}: multiline or aliased job property {key!r}"
            )
        if value.count("'") % 2 or value.count('"') % 2:
            raise CredentialBoundaryError(
                f"{name}: multiline quoted job property {key!r}"
            )
        properties[key] = value
    if "steps" not in properties:
        raise CredentialBoundaryError(f"{name}: job has no literal steps mapping")
    if properties["steps"]:
        raise CredentialBoundaryError(f"{name}: steps must be a literal mapping")
    return properties


def job_blocks(text):
    marker = re.search(r"^jobs:\s*$", text, re.MULTILINE)
    if marker is None:
        raise CredentialBoundaryError("workflow has no jobs mapping")
    header = text[:marker.start()]
    if SECRET_WORD.search(header):
        raise CredentialBoundaryError("workflow-level secret reference is forbidden")
    body = text[marker.end():]
    starts = list(JOB_CANDIDATE.finditer(body))
    if not starts:
        raise CredentialBoundaryError("workflow has no statically parseable jobs")
    blocks = {}
    for index, match in enumerate(starts):
        name = _plain_key(match.group(1), "jobs")
        if name in blocks:
            raise CredentialBoundaryError(f"duplicate job {name!r}")
        block = body[match.end(): starts[index + 1].start()
                     if index + 1 < len(starts) else len(body)]
        blocks[name] = block
    return blocks


def credential_inventory(text):
    inventory = {}
    for name, block in job_blocks(text).items():
        properties = _job_properties(name, block)
        secret_words = list(SECRET_WORD.finditer(block))
        references = SECRET_REFERENCE.findall(block)
        if len(secret_words) != len(references):
            raise CredentialBoundaryError(
                f"{name}: unsupported or indirect secret expression"
            )
        if not references:
            continue
        if properties.get("environment") != "zeus-cloud":
            raise CredentialBoundaryError(
                f"{name}: secret reference without environment zeus-cloud"
            )
        inventory[name] = set(references)
    return inventory


class WorkflowCredentialBoundary(unittest.TestCase):
    def test_current_codex_owned_workflows_match_reviewed_inventory(self):
        actual = {
            path: credential_inventory((ROOT / path).read_text())
            for path in WORKFLOWS
        }
        self.assertEqual(actual, WORKFLOWS)

    def test_credential_job_without_protected_environment_is_rejected(self):
        bad = """name: bad
jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - env:
          TOKEN: ${{ secrets.WRITE_TOKEN }}
        run: true
"""
        with self.assertRaisesRegex(
                CredentialBoundaryError, "publish: secret reference without"):
            credential_inventory(bad)

    def test_workflow_level_secret_is_rejected(self):
        bad = """name: bad
env:
  TOKEN: ${{ secrets.WRITE_TOKEN }}
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - run: true
"""
        with self.assertRaisesRegex(
                CredentialBoundaryError, "workflow-level secret"):
            credential_inventory(bad)

    def test_indirect_bracket_or_whole_secrets_expression_is_rejected(self):
        for expression in (
            "${{ secrets['WRITE_TOKEN'] }}",
            "${{ toJSON(secrets) }}",
        ):
            with self.subTest(expression=expression):
                bad = f"""name: bad
jobs:
  publish:
    environment: zeus-cloud
    runs-on: ubuntu-latest
    steps:
      - env:
          TOKEN: {expression}
        run: true
"""
                with self.assertRaisesRegex(
                        CredentialBoundaryError, "unsupported or indirect"):
                    credential_inventory(bad)

    def test_quoted_job_name_cannot_hide_an_unprotected_writer(self):
        bad = """name: bad
jobs:
  safe:
    environment: zeus-cloud
    runs-on: ubuntu-latest
    steps:
      - run: true
  "late_writer":
    runs-on: ubuntu-latest
    steps:
      - env:
          TOKEN: ${{ secrets.WRITE_TOKEN }}
        run: true
"""
        with self.assertRaisesRegex(CredentialBoundaryError,
                                    "unsupported YAML key"):
            credential_inventory(bad)

    def test_multiline_scalar_cannot_forge_environment_property(self):
        bad = """name: bad
jobs:
  publish:
    runs-on: ubuntu-latest
    name: "text
    environment: zeus-cloud
    ending"
    steps:
      - env:
          TOKEN: ${{ secrets.WRITE_TOKEN }}
        run: true
"""
        with self.assertRaisesRegex(
                CredentialBoundaryError,
                "unsupported job property|'multiline quoted job property"):
            credential_inventory(bad)


if __name__ == "__main__":
    unittest.main()
