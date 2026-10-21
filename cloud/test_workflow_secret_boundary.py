"""Static credential-boundary regression for Codex-owned cloud workflows.

This test deliberately does not inspect GitHub secret values, scopes, environment
settings, protection rules or administrator bypass. It proves only the reviewed
source invariant: a job that references a secret must name zeus-cloud.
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
SECRET_MARKER = re.compile(r"\bsecrets(?:\.|\[)")
SECRET_REFERENCE = re.compile(
    r"\$\{\{\s*secrets\.([A-Za-z_][A-Za-z0-9_]*)\s*\}\}"
)
JOB = re.compile(r"^  ([A-Za-z0-9_-]+):\s*(?:#.*)?$", re.MULTILINE)
PROTECTED_ENVIRONMENT = re.compile(
    r"^    environment:\s*zeus-cloud\s*$", re.MULTILINE
)


class CredentialBoundaryError(AssertionError):
    """Workflow source violates the static credential boundary."""


def job_blocks(text):
    marker = re.search(r"^jobs:\s*$", text, re.MULTILINE)
    if marker is None:
        raise CredentialBoundaryError("workflow has no jobs mapping")
    header = text[:marker.start()]
    if SECRET_MARKER.search(header):
        raise CredentialBoundaryError("workflow-level secret reference is forbidden")
    body = text[marker.end():]
    starts = list(JOB.finditer(body))
    if not starts:
        raise CredentialBoundaryError("workflow has no statically parseable jobs")
    return {
        match.group(1): body[match.end(): starts[index + 1].start()
                            if index + 1 < len(starts) else len(body)]
        for index, match in enumerate(starts)
    }


def credential_inventory(text):
    inventory = {}
    for name, block in job_blocks(text).items():
        markers = list(SECRET_MARKER.finditer(block))
        references = SECRET_REFERENCE.findall(block)
        if len(markers) != len(references):
            raise CredentialBoundaryError(
                f"{name}: unsupported or indirect secret expression"
            )
        if not references:
            continue
        if not PROTECTED_ENVIRONMENT.search(block):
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

    def test_indirect_or_bracket_secret_expression_is_rejected(self):
        bad = """name: bad
jobs:
  publish:
    environment: zeus-cloud
    runs-on: ubuntu-latest
    steps:
      - env:
          TOKEN: ${{ secrets['WRITE_TOKEN'] }}
        run: true
"""
        with self.assertRaisesRegex(
                CredentialBoundaryError, "unsupported or indirect"):
            credential_inventory(bad)


if __name__ == "__main__":
    unittest.main()
