"""Fail closed when a new workflow starts using GitHub secrets.

Inventeringen omfattar hela workflow-katalogen. Både projektbygget och
infrastrukturflödet har dessutom låsta blobbar och placeringar per steg.
"""
from pathlib import Path
import hashlib
import re
import unittest
from tempfile import TemporaryDirectory
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW_DIR = ROOT / ".github" / "workflows"
CREDENTIAL_WORKFLOWS = frozenset({
    ".github/workflows/zeus-build-base.yml",
    ".github/workflows/zeus-build-live.yml",
    ".github/workflows/zeus-cloud-run.yml",
    ".github/workflows/zeus-arbetslage-synk.yml",
    ".github/workflows/zeus-agarbeslut.yml",
    ".github/workflows/zeus-project-infrastructure.yml",
    ".github/workflows/zeus-project-build.yml",
    # 315: main-only completed-run collector, fixed endpoints and no run artifacts/code.
    ".github/workflows/zeus-github-settlement.yml",
    ".github/workflows/zeus-aterstall.yml",
    ".github/workflows/zeus-sjalvbygge.yml",
    ".github/workflows/zeus-merge-vakt.yml",
    ".github/workflows/zeus-koordinator.yml",
    ".github/workflows/zeus-agentaktivitet.yml",
    # 361: händelser i koden. pull_request_target och workflow_run, alltid från main utan PR:ens kod; nyckeln bara i
    # registreringssteget (zeus-kodhandelser-push.yml har inga hemligheter).
    ".github/workflows/zeus-kodhandelser.yml",
    ".github/workflows/zeus-inget-fastnar.yml",
    ".github/workflows/zeus-forhandsvisning.yml",
    ".github/workflows/zeus-drift-godkand.yml",
    # Växeln publicera (ägarens beställning 2026-11-29): bara handstart från main, miljön zeus-drift och
    # SUPABASE_ACCESS_TOKEN bara i det enda körsteget. Formen prövas i tests/test_vaxel_publicera.py.
    ".github/workflows/zeus-vaxel-publicera.yml",
    # K4: provbänken. Bara handstart från main; nyckeln i anrops- och bokföringssteget, aldrig där modellkod körs.
    ".github/workflows/zeus-provbank.yml",
    # 514: provarloopens prov på rökprovets sandlåda. Bara handstart från main, utan indata; nyckeln bara i provsteget,
    # som läser databasen och anropar Växeln. Formen prövas i cloud/test_provarloop_prov.py.
    ".github/workflows/zeus-provarloop-prov.yml",
    # Separate protected environment and short-lived OIDC, with no database secrets.
    ".github/workflows/zeus-readback.yml",
    # Approved release only; environment setup and flag setting use separate jobs.
    ".github/workflows/zeus-readback-activate.yml",
    ".github/workflows/zeus-readback-stage.yml",
    # Separate spending OIDC audience, main/manual only; no model/database key in CI.
    # Candidate activation requires owner decision; exact source locked below.
    ".github/workflows/zeus-kimi-review.yml",
    # Zeus-private (Tobias 2026-12-10): bara push till main och natt, ingen pull_request eller workflow_dispatch.
    # ZEUS_PRIVAT_TOKEN ger bara läsrätt till Zeus-private och används bara i utcheckningssteget.
    ".github/workflows/zeus-privat-prov.yml",
})
SECRET_USAGE = re.compile(
    r"\$\{\{(?:(?!\}\}).)*\bsecrets\b(?:(?!\}\}).)*\}\}",
    re.IGNORECASE | re.DOTALL,
)


# Discover implicit grants and the protected environment gate as well.
# This is a conservative inventory signal, not a YAML or runtime policy parser.
SECRET_INHERIT = re.compile(
    r"""(?m)^[ \t]*secrets[ \t]*:[ \t]*['"]?inherit['"]?[ \t]*(?:#.*)?$"""
)
ANY_ENVIRONMENT = re.compile(
    r"""(?mi)(?:^[ \t]*|[{,][ \t]*)['"]?environment['"]?[ \t]*:"""
)
REUSABLE_WORKFLOW = re.compile(
    r"""(?m)^[ \t]*uses[ \t]*:[ \t]*['"]?[^ \t#'"\n]*\.github/workflows/[^ \t#'"\n]+"""
)


class CredentialWorkflowDiscoveryError(AssertionError):
    """A workflow credential consumer is missing from the reviewed inventory."""


def workflow_sources():
    sources = {}
    for suffix in ("*.yml", "*.yaml"):
        for path in WORKFLOW_DIR.glob(suffix):
            relative = path.relative_to(ROOT).as_posix()
            sources[relative] = path.read_text(encoding="utf-8")
    return sources


def credential_workflows(sources):
    return frozenset(
        path for path, source in sources.items()
        if any(pattern.search(source) for pattern in (
            SECRET_USAGE, SECRET_INHERIT, ANY_ENVIRONMENT, REUSABLE_WORKFLOW
        ))
    )


def validate_inventory(sources):
    discovered = credential_workflows(sources)
    missing = discovered - CREDENTIAL_WORKFLOWS
    stale = CREDENTIAL_WORKFLOWS - discovered
    if missing or stale:
        raise CredentialWorkflowDiscoveryError(
            "credential workflow inventory mismatch: "
            f"unreviewed={sorted(missing)}, stale={sorted(stale)}"
        )
    return discovered


# Befintliga schemalagda jobb före 476. Nya jobb även i dessa filer behöver egen grind.
LEGACY_SCHEDULED_JOBS = {
    "zeus-agentaktivitet.yml": {"rapportera"},
    "zeus-privat-prov.yml": {"prov"},
    "zeus-project-infrastructure.yml": {"prepare"},
    "zeus-agarbeslut.yml": {"verkstall", "synk"},
    "zeus-arbetslage-synk.yml": {"sync"},
    "zeus-aterstall.yml": {"aterstall"},
    "zeus-koordinator.yml": {"puls"},
}


def check_activation(path, source):
    # Cloud-preflight kör utan tredjepartspaket. Kräv repots blockform för jobb
    # och neka okänd form i stället för att missa ett jobb eller läsa ett stegvillkor.
    if not re.search(r"""\bschedule['"]?\s*:""", source):
        return
    error = CredentialWorkflowDiscoveryError(f"{path} saknar verifierbar aktiveringsgrind")
    jobs = re.search(r"(?m)^jobs:[ \t]*\n((?:[ \t].*\n?|#.*\n?|\n)+)", source)
    if not jobs:
        raise error
    blocks = re.split(r"(?m)^  (?=\S)", re.sub(r"(?m)^ *#.*$", "", jobs[1]))
    if len(blocks) < 2 or blocks[0].strip():
        raise error
    for block in blocks[1:]:
        name, _, body = block.partition("\n")
        if not re.fullmatch(r"[a-zA-Z_][\w-]*:\s*", name):
            raise error
        name = name.rstrip()[:-1]
        if name in LEGACY_SCHEDULED_JOBS.get(Path(path).name, set()):
            continue
        conditions = re.findall(r"(?m)^    if: *(?:>-? *\n)?([^\n]*(?:\n(?:     .*|(?=\n)))*)", body)
        if len(conditions) != 1:
            raise error
        condition = conditions[0].strip()
        # Kräv positiv opt-in först. Tillåt || i grupperade villkor som forkgrinden,
        # men inte som alternativ till aktiveringen på uttryckets yttersta nivå.
        outer = re.sub(r"'(?:''|[^'])*'", "''", condition)
        while re.search(r"\([^()]*\)", outer):
            outer = re.sub(r"\([^()]*\)", "group", outer)
        if not re.match(r"^vars\.[A-Z][A-Z0-9_]*_AKTIV\s*==\s*'true'(?:\s*&&|$)", condition) or "||" in outer:
            raise CredentialWorkflowDiscoveryError(f"{path} / {name} saknar aktiveringsgrind")


class WorkflowCredentialDiscovery(unittest.TestCase):
    def test_scheduled_credential_jobs_require_activation(self):
        sources = workflow_sources()
        for path in validate_inventory(sources):
            with self.subTest(path=path):
                check_activation(path, sources[path])

    def test_activation_cannot_be_missing_inverted_bypassed_or_step_only(self):
        path = ".github/workflows/ny.yaml"
        gate = "vars.ZEUS_NY_AKTIV == 'true'"
        source = (
            "on: {schedule: [{cron: '0 * * * *'}]}\n"
            "jobs:\n  nytt:\n    environment: zeus-cloud\n"
            "    if: " + gate + "\n    steps:\n      - if: " + gate + "\n        run: echo ok\n"
        )
        check_activation(path, source)
        for mutation in ("false", "vars.ZEUS_NY_AKTIV != 'false'", gate + " && false || true", gate + "\n     || true", "always()"):
            with self.subTest(mutation=mutation), self.assertRaises(CredentialWorkflowDiscoveryError):
                check_activation(path, source.replace(gate, mutation, 1))
        with self.assertRaises(CredentialWorkflowDiscoveryError):
            check_activation(path, source.replace("    if: " + gate + "\n", "", 1))

    def test_every_credential_workflow_is_explicitly_classified(self):
        self.assertEqual(
            validate_inventory(workflow_sources()),
            CREDENTIAL_WORKFLOWS,
        )

    def test_new_yml_or_yaml_credential_consumer_fails_closed(self):
        baseline = workflow_sources()
        for suffix in ("yml", "yaml"):
            with self.subTest(suffix=suffix):
                changed = dict(baseline)
                changed[
                    f".github/workflows/unreviewed-secret.{suffix}"
                ] = (
                    "jobs:\n"
                    "  leak:\n"
                    "    env:\n"
                    "      TOKEN: ${{ secrets.NEW_TOKEN }}\n"
                )
                with self.assertRaisesRegex(
                    CredentialWorkflowDiscoveryError,
                    "unreviewed-secret",
                ):
                    validate_inventory(changed)

    def test_direct_bracket_indirect_and_bare_secret_contexts_are_discovered(self):
        expressions = (
            "${{ secrets['TOKEN'] }}",
            "${{ toJSON(secrets) }}",
            "${{ format('{0}', secrets.TOKEN) }}",
            "${{ secrets }}",
            "${{\n  toJSON(secrets)\n}}",
        )
        for index, expression in enumerate(expressions):
            with self.subTest(expression=expression):
                path = f".github/workflows/context-{index}.yml"
                self.assertEqual(
                    credential_workflows({path: f"TOKEN: {expression}\n"}),
                    frozenset({path}),
                )


    def test_workflow_sources_reads_real_yaml_files(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            workflows = root / ".github" / "workflows"
            workflows.mkdir(parents=True)
            expected = {}
            for suffix in ("yml", "yaml"):
                path = workflows / f"consumer.{suffix}"
                source = "TOKEN: ${{ secrets.TOKEN }}\n"
                path.write_text(source, encoding="utf-8")
                expected[path.relative_to(root).as_posix()] = source
            with patch.dict(workflow_sources.__globals__, {
                "ROOT": root, "WORKFLOW_DIR": workflows,
            }):
                self.assertEqual(workflow_sources(), expected)

    def test_missing_classified_workflow_is_rejected(self):
        baseline = workflow_sources()
        for path in sorted(CREDENTIAL_WORKFLOWS):
            with self.subTest(path=path):
                changed = dict(baseline)
                del changed[path]
                with self.assertRaisesRegex(
                    CredentialWorkflowDiscoveryError, "stale=\\['"
                ):
                    validate_inventory(changed)

    def test_implicit_credentials_environment_and_reusable_calls_fail_closed(self):
        examples = (
            "jobs:\n  call:\n    secrets: inherit\n",
            "jobs:\n  deploy:\n    environment: zeus-cloud\n",
            "jobs:\n  deploy:\n    environment:\n      name: 'zeus-cloud'\n",
            "jobs:\n  deploy:\n    environment: { name: zeus-cloud }\n",
            "jobs:\n  deploy:\n    environment: ${{ inputs.target }}\n",
            "jobs:\n  deploy:\n    environment: Zeus-Cloud\n",
            "jobs:\n  deploy:\n    environment:\n      url: x\n      name: zeus-cloud\n",
            "jobs:\n  deploy:\n    environment: {url: x, name: zeus-cloud}\n",
            "jobs:\n  deploy:\n    environment:\n      name: ${{ inputs.e }}\n",
            "jobs:\r\n  deploy:\r\n    environment: zeus-cloud\r\n",
            "jobs: {deploy: {environment: zeus-cloud}}\n",
            "jobs:\n  deploy:\n    environment: staging\n",
            "jobs:\n  call:\n    uses: org/repo/.github/workflows/build.yml@v1\n",
            "jobs:\n  call:\n    uses: ./.github/workflows/build.yaml\n",
        )
        baseline = workflow_sources()
        for index, source in enumerate(examples):
            with self.subTest(index=index):
                path = f".github/workflows/unreviewed-{index}.yml"
                self.assertEqual(
                    credential_workflows({path: source}), frozenset({path})
                )
                with self.assertRaisesRegex(
                    CredentialWorkflowDiscoveryError, "unreviewed-"
                ):
                    validate_inventory({**baseline, path: source})

    def test_comments_and_unrelated_workflow_text_are_not_credentials(self):
        path = ".github/workflows/unrelated.yml"
        source = (
            "# secrets: inherit\n"
            "# environment: zeus-cloud\n"
            "# uses: org/repo/.github/workflows/build.yml@v1\n"
            "jobs:\n  harmless:\n    runs-on: ubuntu-latest\n"
        )
        self.assertEqual(credential_workflows({path: source}), frozenset())

    def test_plain_word_secrets_does_not_create_false_positive(self):
        sources = {
            ".github/workflows/comment.yml":
                "# This workflow intentionally has no secrets.\n",
        }
        self.assertEqual(credential_workflows(sources), frozenset())


    def test_preview_environment_is_separate_from_zeus_cloud(self):
        # Förhandsvisningen (zeus/-grenar) har en egen miljö med bara VERCEL_TOKEN; zeus-cloud öppnas aldrig för den.
        named = re.compile(r"(?m)^[ \t]*environment:[ \t]*([A-Za-z0-9_-]+)[ \t]*$")
        preview = ".github/workflows/zeus-forhandsvisning.yml"
        by_path = {path: set(named.findall(source)) for path, source in workflow_sources().items()}
        self.assertEqual(by_path[preview], {"zeus-forhandsvisning"})
        self.assertEqual(
            {path for path, names in by_path.items() if "zeus-forhandsvisning" in names},
            {preview},
        )
        self.assertNotIn("environment: zeus-cloud", workflow_sources()[preview])
        self.assertIn(preview, CREDENTIAL_WORKFLOWS)

    def test_readback_identity_has_a_separate_environment_and_no_database_key(self):
        source = workflow_sources()[".github/workflows/zeus-readback.yml"]
        self.assertRegex(source, r"(?m)^    environment: zeus-readback$")
        self.assertIn("github.ref == 'refs/heads/main'", source)
        self.assertIn("github.repository == 'Carneteg/Project-Zeus'", source)
        self.assertRegex(source, r"(?m)^  id-token: write$")
        self.assertRegex(source, r"(?m)^  contents: read$")
        self.assertIn("persist-credentials: false", source)
        self.assertNotRegex(source, SECRET_USAGE)
        self.assertNotRegex(source, SECRET_INHERIT)
        self.assertNotIn("zeus-cloud", source)
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", source)
        for action in re.findall(r"(?m)^      - uses: (\S+)$", source):
            self.assertRegex(action, r"^[\w/-]+@[a-f0-9]{40}$")

    def test_kimi_identity_is_exactly_inventoried_without_server_credentials(self):
        source = workflow_sources()[".github/workflows/zeus-kimi-review.yml"]
        raw = source.encode("utf-8")
        def blob(data):
            return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        expected = "abc268a137d69f38fbff8d3725f0d4d5d26070a0"
        self.assertEqual(blob(raw), expected)
        for mutation in (b"\nTOKEN: ${{ secrets.NEW_TOKEN }}\n", b"\npermissions: write-all\n"):
            self.assertNotEqual(blob(raw + mutation), expected)
        self.assertRegex(source, r"(?m)^    environment: zeus-readback$")
        self.assertIn("github.ref == 'refs/heads/main'", source)
        self.assertIn("github.actor == 'Carneteg'", source)
        self.assertIn("github.run_attempt == 1", source)
        self.assertNotRegex(source, SECRET_USAGE)
        self.assertNotRegex(source, SECRET_INHERIT)
        self.assertNotIn("zeus-cloud", source)
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", source)
        self.assertNotIn("pull_request_target", source)
        self.assertNotIn("schedule:", source)
        self.assertIn("ref: ${{ github.sha }}", source)


if __name__ == "__main__":
    unittest.main()
