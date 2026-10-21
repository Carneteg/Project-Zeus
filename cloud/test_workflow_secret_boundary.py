"""Byte-locked credential inventory for Codex-owned cloud workflows.

This regression deliberately does not inspect GitHub secret values, scopes,
environment settings, protection rules or administrator bypass. Any source
change to the reviewed workflows fails closed at the Git blob boundary and
requires a new inventory review.
"""
from pathlib import Path
import hashlib
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
WORKFLOWS = {
    ".github/workflows/zeus-build-live.yml": {
        "blob": "93b2ecb7412396bc6110770b4ab7176558034aee",
        "jobs": {
            "prepare": {"ZEUS_PRODUKTER_TOKEN"},
            "agent": {"SUPABASE_SERVICE_ROLE_KEY"},
            "publish": {
                "SUPABASE_SERVICE_ROLE_KEY",
                "ZEUS_PRODUKTER_TOKEN",
                "ZEUS_PUBLISH_GIT_TOKEN",
            },
            "reconcile": {"SUPABASE_SERVICE_ROLE_KEY"},
        },
    },
    ".github/workflows/zeus-build-base.yml": {
        "blob": "a4087a7de99728123d84a068535e94febd5eb22a",
        "jobs": {"prepare": {"ZEUS_PRODUKTER_TOKEN"}},
    },
    ".github/workflows/zeus-cloud-run.yml": {
        "blob": "60eb4f0bc7b00469994cc56339e479c836108c0c",
        "jobs": {"run_once": {"SUPABASE_SERVICE_ROLE_KEY"}},
    },
}
SECRET_WORD = re.compile(r"\bsecrets\b")
SECRET_REFERENCE = re.compile(
    r"\$\{\{\s*secrets\.([A-Za-z_][A-Za-z0-9_]*)\s*\}\}"
)
JOB = re.compile(r"^  ([A-Za-z0-9_-]+):\s*(?:#.*)?$", re.MULTILINE)
ENVIRONMENT = re.compile(r"^    environment:\s*zeus-cloud\s*$", re.MULTILINE)


class CredentialBoundaryError(AssertionError):
    """Workflow source violates the reviewed credential boundary."""


def git_blob_sha(data):
    prefix = f"blob {len(data)}\0".encode()
    return hashlib.sha1(prefix + data).hexdigest()


def reviewed_text(path, data=None):
    source = (ROOT / path).read_bytes() if data is None else data
    actual = git_blob_sha(source)
    expected = WORKFLOWS[path]["blob"]
    if actual != expected:
        raise CredentialBoundaryError(
            f"{path}: unreviewed workflow blob {actual}, expected {expected}"
        )
    try:
        return source.decode("utf-8")
    except UnicodeDecodeError as error:
        raise CredentialBoundaryError(f"{path}: workflow is not UTF-8") from error


def credential_inventory(text):
    marker = re.search(r"^jobs:\s*$", text, re.MULTILINE)
    if marker is None:
        raise CredentialBoundaryError("workflow has no jobs mapping")
    if SECRET_WORD.search(text[:marker.start()]):
        raise CredentialBoundaryError("workflow-level secret reference is forbidden")
    body = text[marker.end():]
    starts = list(JOB.finditer(body))
    if not starts:
        raise CredentialBoundaryError("workflow has no statically parseable jobs")
    inventory = {}
    for index, match in enumerate(starts):
        name = match.group(1)
        block = body[match.end(): starts[index + 1].start()
                     if index + 1 < len(starts) else len(body)]
        words = list(SECRET_WORD.finditer(block))
        references = SECRET_REFERENCE.findall(block)
        if len(words) != len(references):
            raise CredentialBoundaryError(
                f"{name}: unsupported or indirect secret expression"
            )
        if not references:
            continue
        if not ENVIRONMENT.search(block):
            raise CredentialBoundaryError(
                f"{name}: secret reference without environment zeus-cloud"
            )
        inventory[name] = set(references)
    return inventory


def reviewed_inventory(path, data=None):
    return credential_inventory(reviewed_text(path, data=data))


class WorkflowCredentialBoundary(unittest.TestCase):
    def test_current_sources_and_inventory_match_reviewed_blobs(self):
        actual = {
            path: reviewed_inventory(path)
            for path in WORKFLOWS
        }
        expected = {
            path: contract["jobs"]
            for path, contract in WORKFLOWS.items()
        }
        self.assertEqual(actual, expected)

    def assert_unreviewed_mutation(self, path, mutate):
        source = (ROOT / path).read_bytes()
        changed = mutate(source)
        self.assertNotEqual(changed, source)
        with self.assertRaisesRegex(
                CredentialBoundaryError, "unreviewed workflow blob"):
            reviewed_inventory(path, data=changed)

    def test_environment_removal_is_rejected_at_blob_boundary(self):
        path = ".github/workflows/zeus-cloud-run.yml"
        self.assert_unreviewed_mutation(
            path,
            lambda data: data.replace(b"    environment: zeus-cloud\n", b"", 1),
        )

    def test_quoted_or_inline_job_is_rejected_at_blob_boundary(self):
        path = ".github/workflows/zeus-build-live.yml"
        additions = (
            b'\n  "late_writer":\n    runs-on: ubuntu-latest\n'
            b'    steps:\n      - env:\n'
            b'          TOKEN: ${{ secrets.SUPABASE_SERVICE_ROLE_KEY }}\n'
            b'        run: true\n',
            b"\n  late_writer: {runs-on: ubuntu-latest, steps: []}\n",
        )
        for addition in additions:
            with self.subTest(addition=addition):
                self.assert_unreviewed_mutation(path, lambda data, a=addition: data + a)

    def test_indirect_secret_is_rejected_at_blob_boundary(self):
        path = ".github/workflows/zeus-build-live.yml"
        addition = (
            b"\n# ${{ toJSON(secrets) }} must never bypass reviewed source\n"
        )
        self.assert_unreviewed_mutation(path, lambda data: data + addition)

    def test_multiline_scalar_cannot_forge_environment_at_blob_boundary(self):
        path = ".github/workflows/zeus-build-base.yml"
        forged = (
            b'    if: "text\\\n'
            b'    environment: zeus-cloud\n'
            b'    ending"\n'
        )
        self.assert_unreviewed_mutation(
            path,
            lambda data: data.replace(
                b"    environment: zeus-cloud\n", forged, 1
            ),
        )


if __name__ == "__main__":
    unittest.main()
