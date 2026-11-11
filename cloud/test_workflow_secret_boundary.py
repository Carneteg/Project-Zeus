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
        # Publiceringen av typ 'zeus' går via appen Zeus byggare (vars.ZEUS_BYGGARE_APP_ID och nyckeln),
        # bara i publiceringssteget; den tidigare separata skrivtoken-hemligheten fanns aldrig i miljön.
        "blob": "bce2e1227814304c3ad19814dffe8857f95e6087",
        "jobs": {
            "prepare": {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_PRODUKTER_TOKEN"},
            "agent": {"SUPABASE_SERVICE_ROLE_KEY"},
            "publish": {
                "SUPABASE_SERVICE_ROLE_KEY",
                "ZEUS_PRODUKTER_TOKEN",
                "ZEUS_BYGGARE_APP_KEY",
            },
            "reconcile": {"SUPABASE_SERVICE_ROLE_KEY"},
        },
        "placements": [
            ("prepare", 2, "SUPABASE_SERVICE_ROLE_KEY"),
            ("prepare", 4, "ZEUS_PRODUKTER_TOKEN"),
            ("agent", 6, "SUPABASE_SERVICE_ROLE_KEY"),
            ("publish", 7, "SUPABASE_SERVICE_ROLE_KEY"),
            ("publish", 7, "ZEUS_PRODUKTER_TOKEN"),
            ("publish", 7, "ZEUS_BYGGARE_APP_KEY"),
            ("reconcile", 4, "SUPABASE_SERVICE_ROLE_KEY"),
            ("reconcile", 5, "SUPABASE_SERVICE_ROLE_KEY"),
        ],
    },
    ".github/workflows/zeus-build-base.yml": {
        "blob": "a4087a7de99728123d84a068535e94febd5eb22a",
        "jobs": {"prepare": {"ZEUS_PRODUKTER_TOKEN"}},
        "placements": [("prepare", 2, "ZEUS_PRODUKTER_TOKEN")],
    },
    ".github/workflows/zeus-cloud-run.yml": {
        # 172 (#287): korning_id in, cloud/v172_dispatch.py runs; the secrets only in the same last step.
        # 250: appens nyckel (Zeus byggare) för att planeraren ska läsa projektets privata repo.
        "blob": "e5f93fbe3e4ad6e407874320d52ea09b6df734c2",
        "jobs": {"run_once": {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_BYGGARE_APP_KEY"}},
        "placements": [("run_once", 7, "SUPABASE_SERVICE_ROLE_KEY"), ("run_once", 7, "ZEUS_BYGGARE_APP_KEY")],
    },
    ".github/workflows/zeus-arbetslage-synk.yml": {
        # Steg 2 (2026-10-30): startar också när Kontrakt eller beslutskön blir klar; samma enda hemlighet.
        "blob": "5ac82947606c2fcebed393500595ad8686ff8439",
        "jobs": {"sync": {"SUPABASE_SERVICE_ROLE_KEY"}},
        "placements": [("sync", 2, "SUPABASE_SERVICE_ROLE_KEY")],
    },
    ".github/workflows/zeus-agarbeslut.yml": {
        # 183: verkställer ägarens ja i beslutskön; hemligheterna bara i sista steget.
        # 211: appens nyckel (Zeus byggare) för att ta in main i en självbyggd PR så att CI startar.
        "blob": "62970d177d623abf6897a68fff5bee93111edf15",
        "jobs": {"verkstall": {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_BYGGARE_APP_KEY"}},
        "placements": [("verkstall", 3, "SUPABASE_SERVICE_ROLE_KEY"), ("verkstall", 3, "ZEUS_BYGGARE_APP_KEY")],
    },
    ".github/workflows/zeus-forhandsvisning.yml": {
        # Alternativ A (Tobias 2026-11-05): förhandsvisning av zeus/-grenar hos Vercel. pull_request_target från main,
        # den egna miljön zeus-forhandsvisning (bara VERCEL_TOKEN, bara main), aldrig zeus-cloud. Token bara i
        # deploy-steget (steg 6). Spärrarna i övrigt: cloud/test_vercel_forhandsvisning.py.
        "blob": "6cde7c2309f5d1f939bc81e2eaca2c5c33877b55",
        "environment": "zeus-forhandsvisning",
        "jobs": {"forhandsvisning": {"VERCEL_TOKEN"}},
        "placements": [("forhandsvisning", 6, "VERCEL_TOKEN")],
    },
    ".github/workflows/zeus-edge-deploy.yml": {
        # Fas 2 steg 7 (Tobias 2026-11-05): deploy av edge functions efter merge. #557 (2026-11-11): egen miljö
        # zeus-edge-deploy (bara main) och egen nyckel SUPABASE_EDGE_DEPLOY_TOKEN, skild från migrationsdriften
        # (zeus-drift) och aldrig zeus-cloud. Nyckeln bara i sista steget i planera (1) och driftsatt (2);
        # testjobbet (deno test) har ingen. Spärrarna i övrigt: tests/test_edge_deploy.py.
        "blob": "15f5485cf7a356bb6b70dab4ef9c48e40c4c8792",
        "environment": "zeus-edge-deploy",
        "jobs": {"planera": {"SUPABASE_EDGE_DEPLOY_TOKEN"}, "driftsatt": {"SUPABASE_EDGE_DEPLOY_TOKEN"}},
        "placements": [("planera", 1, "SUPABASE_EDGE_DEPLOY_TOKEN"), ("driftsatt", 2, "SUPABASE_EDGE_DEPLOY_TOKEN")],
    },
    ".github/workflows/zeus-qodo-tester.yml": {
        # 225/228: Qodo-piloten. QODO_API_KEY bara i Qodo-steget (testa, steg 5, efter grinden QODO_PILOT_ISOLERAD
        # i steg 0) och i publiceringssteget (publicera, steg 3), där den bara används för att pröva testfilerna mot
        # nyckeln; jobbet plats har ingen hemlighet. Spärrarna i övrigt: cloud/test_qodo_tester.py.
        "blob": "d530140bca4c91fd0c945c882dc1c8e64e63c9fb",
        "jobs": {"testa": {"QODO_API_KEY"}, "publicera": {"QODO_API_KEY"}},
        "placements": [("testa", 5, "QODO_API_KEY"), ("publicera", 3, "QODO_API_KEY")],
    },
    ".github/workflows/zeus-drift-godkand.yml": {
        # Tobias 2026-11-06/07: en mergad migration i drift bara med hans ja i supabase/migrations/DRIFT_JA.json, i
        # miljön zeus-drift (bara main, ingen required reviewer; bara SUPABASE_ACCESS_TOKEN), aldrig zeus-cloud. Token bara i körsteget
        # (steg 2) i jobbet kor; forbered, bygg och kvitto har ingen miljö och ingen hemlighet. Spärrarna i övrigt:
        # tests/test_zeus_drift_godkand.py.
        "blob": "f52371b163d800d8490f6366c66cfce9e2c0a5f7",
        "environment": "zeus-drift",
        "jobs": {"kor": {"SUPABASE_ACCESS_TOKEN"}},
        "placements": [("kor", 2, "SUPABASE_ACCESS_TOKEN")],
    },
}
SECRET_WORD = re.compile(r"\bsecrets\b")
SECRET_REFERENCE = re.compile(
    r"\$\{\{\s*secrets\.([A-Za-z_][A-Za-z0-9_]*)\s*\}\}"
)
JOB = re.compile(r"^  ([A-Za-z0-9_-]+):\s*(?:#.*)?$", re.MULTILINE)
DEFAULT_ENVIRONMENT = "zeus-cloud"


def environment_line(name):
    return re.compile(r"^    environment:\s*%s\s*$" % re.escape(name), re.MULTILINE)


ENVIRONMENT = environment_line(DEFAULT_ENVIRONMENT)
STEP_ITEM = re.compile(r"^      -(?:\s|$)")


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


def credential_inventory(text, environment=DEFAULT_ENVIRONMENT):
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
        if not environment_line(environment).search(block):
            raise CredentialBoundaryError(
                f"{name}: secret reference without environment {environment}"
            )
        inventory[name] = set(references)
    return inventory


def credential_placements(text):
    marker = re.search(r"^jobs:\s*$", text, re.MULTILINE)
    if marker is None:
        raise CredentialBoundaryError("workflow has no jobs mapping")
    if SECRET_WORD.search(text[:marker.start()]):
        raise CredentialBoundaryError("workflow-level secret reference is forbidden")
    current_job = None
    step_index = -1
    in_steps = False
    placements = []
    for line in text[marker.end():].splitlines():
        job = JOB.fullmatch(line)
        if job is not None:
            current_job = job.group(1)
            step_index = -1
            in_steps = False
            continue
        indentation = len(line) - len(line.lstrip(" "))
        if line.strip() and indentation == 4:
            in_steps = line.strip() == "steps:"
            step_index = -1
        if STEP_ITEM.match(line):
            if not in_steps:
                raise CredentialBoundaryError(
                    "step-like entry outside the jobs steps sequence"
                )
            step_index += 1
        words = list(SECRET_WORD.finditer(line))
        references = SECRET_REFERENCE.findall(line)
        if len(words) != len(references):
            raise CredentialBoundaryError(
                "unsupported, indirect or multiline secret expression"
            )
        if references and (
                current_job is None or not in_steps or step_index < 0):
            raise CredentialBoundaryError(
                "secret reference outside a statically identified step"
            )
        placements.extend(
            (current_job, step_index, secret)
            for secret in references
        )
    return placements


def validate_reviewed_semantics(path, text):
    environment = WORKFLOWS[path].get("environment", DEFAULT_ENVIRONMENT)
    inventory = credential_inventory(text, environment)
    placements = credential_placements(text)
    contract = WORKFLOWS[path]
    if inventory != contract["jobs"]:
        raise CredentialBoundaryError(f"{path}: unexpected credential inventory")
    if placements != contract["placements"]:
        raise CredentialBoundaryError(f"{path}: unexpected credential placements")
    return inventory, placements


def reviewed_contract(path, data=None):
    text = reviewed_text(path, data=data)
    return validate_reviewed_semantics(path, text)


class WorkflowCredentialBoundary(unittest.TestCase):
    def test_current_sources_and_inventory_match_reviewed_blobs(self):
        actual = {
            path: reviewed_contract(path)
            for path in WORKFLOWS
        }
        expected = {
            path: (contract["jobs"], contract["placements"])
            for path, contract in WORKFLOWS.items()
        }
        self.assertEqual(actual, expected)

    def assert_unreviewed_mutation(self, path, mutate):
        source = (ROOT / path).read_bytes()
        changed = mutate(source)
        self.assertNotEqual(changed, source)
        with self.assertRaisesRegex(
                CredentialBoundaryError, "unreviewed workflow blob"):
            reviewed_contract(path, data=changed)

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

    def test_duplicate_secret_in_wrong_step_is_rejected_semantically(self):
        path = ".github/workflows/zeus-build-live.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        needle = (
            "      - name: Install trusted hash-locked dependencies "
            "without service credentials\n"
            "        run: python -m pip install --require-hashes "
            "--no-deps -r requirements-cloud.txt\n"
        )
        changed = text.replace(
            needle,
            needle.replace(
                "        run:",
                "        env:\n"
                "          LEAK: ${{ secrets.SUPABASE_SERVICE_ROLE_KEY }}\n"
                "        run:",
            ),
            1,
        )
        self.assertNotEqual(changed, text)
        self.assertEqual(
            credential_inventory(changed),
            WORKFLOWS[path]["jobs"],
            "the old job-to-secret set alone must reproduce the gap",
        )
        with self.assertRaisesRegex(
                CredentialBoundaryError, "unexpected credential placements"):
            validate_reviewed_semantics(path, changed)

    def test_step_index_counts_every_yaml_sequence_item(self):
        path = ".github/workflows/zeus-build-live.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        original = (
            "      - name: One agent task, park only, no product test "
            "or publication\n"
            "        id: agent\n"
        )
        reordered = (
            "      - name: Harmless inserted step\n"
            "        run: 'true'\n"
            "      - id: agent\n"
            "        name: One agent task, park only, no product test "
            "or publication\n"
        )
        changed = text.replace(original, reordered, 1)
        self.assertNotEqual(changed, text)
        self.assertEqual(
            credential_inventory(changed),
            WORKFLOWS[path]["jobs"],
            "the job-to-secret inventory must remain unchanged",
        )
        with self.assertRaisesRegex(
                CredentialBoundaryError, "unexpected credential placements"):
            validate_reviewed_semantics(path, changed)

    def test_stale_step_index_cannot_accept_job_level_secret(self):
        path = ".github/workflows/zeus-build-live.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        step_scoped = (
            "        env:\n"
            "          SUPABASE_URL: https://zxxxmxrhvhxpvgqebqhb.supabase.co\n"
            "          SUPABASE_SERVICE_ROLE_KEY: "
            "${{ secrets.SUPABASE_SERVICE_ROLE_KEY }}\n"
            "        run: python -m cloud.reconcile_job verify\n"
        )
        for job_env in ("env:", '"env":', "env :"):
            with self.subTest(job_env=job_env):
                job_scoped_after_steps = (
                    "        run: python -m cloud.reconcile_job verify\n"
                    f"    {job_env}\n"
                    "      SUPABASE_SERVICE_ROLE_KEY: "
                    "${{ secrets.SUPABASE_SERVICE_ROLE_KEY }}\n"
                )
                changed = text.replace(
                    step_scoped, job_scoped_after_steps, 1
                )
                self.assertNotEqual(changed, text)
                self.assertEqual(
                    credential_inventory(changed),
                    WORKFLOWS[path]["jobs"],
                    "the old job-to-secret set alone must reproduce the gap",
                )
                with self.assertRaisesRegex(
                        CredentialBoundaryError,
                        "outside a statically identified step"):
                    credential_placements(changed)


    def test_preview_token_outside_deploy_step_is_rejected(self):
        path = ".github/workflows/zeus-forhandsvisning.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        needle = "          GITHUB_TOKEN: ${{ github.token }}\n"
        changed = text.replace(
            needle,
            needle + "          VERCEL_TOKEN: ${{ secrets.VERCEL_TOKEN }}\n",
            1,
        )
        self.assertNotEqual(changed, text)
        self.assertEqual(
            credential_inventory(changed, "zeus-forhandsvisning"),
            WORKFLOWS[path]["jobs"],
            "the job-to-secret set alone must reproduce the gap",
        )
        with self.assertRaisesRegex(
                CredentialBoundaryError, "unexpected credential placements"):
            validate_reviewed_semantics(path, changed)
        self.assert_unreviewed_mutation(
            path, lambda data: data.replace(needle.encode(), b"", 1))


    def test_preview_never_uses_zeus_cloud(self):
        path = ".github/workflows/zeus-forhandsvisning.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        changed = text.replace(
            "    environment: zeus-forhandsvisning\n",
            "    environment: zeus-cloud\n",
            1,
        )
        self.assertNotEqual(changed, text)
        with self.assertRaisesRegex(
                CredentialBoundaryError, "without environment zeus-forhandsvisning"):
            validate_reviewed_semantics(path, changed)
        self.assertEqual(WORKFLOWS[path]["environment"], "zeus-forhandsvisning")
        egna = {path: "zeus-forhandsvisning", ".github/workflows/zeus-drift-godkand.yml": "zeus-drift",
                ".github/workflows/zeus-edge-deploy.yml": "zeus-edge-deploy"}
        self.assertTrue(all(
            contract.get("environment", DEFAULT_ENVIRONMENT) == egna.get(other, DEFAULT_ENVIRONMENT)
            for other, contract in WORKFLOWS.items()
        ))

    def test_drift_token_only_in_zeus_drift_environment_and_run_step(self):
        path = ".github/workflows/zeus-drift-godkand.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        self.assertEqual(validate_reviewed_semantics(path, text)[0], {"kor": {"SUPABASE_ACCESS_TOKEN"}})
        start = text.index("    environment: zeus-drift\n")
        kor = (text[:start], text[start:])
        for andrad, fel in (
                (text.replace("    environment: zeus-drift\n", "    environment: zeus-cloud\n", 1),
                 "without environment zeus-drift"),
                (text.replace("    environment: zeus-drift\n", "", 1), "without environment zeus-drift"),
                (kor[0] + kor[1].replace("          python-version: '3.12'\n",
                                         "          python-version: '3.12'\n"
                                         "          token: ${{ secrets.SUPABASE_ACCESS_TOKEN }}\n", 1),
                 "unexpected credential placements"),
                (text.replace("          ZEUS_DRIFT_KVITTON: ${{ needs.kor.outputs.kvitton }}\n",
                              "          ZEUS_DRIFT_KVITTON: ${{ needs.kor.outputs.kvitton }}\n"
                              "          NYCKEL: ${{ secrets.SUPABASE_ACCESS_TOKEN }}\n", 1),
                 "without environment zeus-drift"),
                (text.replace("          GITHUB_TOKEN: ${{ github.token }}\n",
                              "          GITHUB_TOKEN: ${{ github.token }}\n"
                              "          NYCKEL: ${{ secrets.SUPABASE_SERVICE_ROLE_KEY }}\n", 1),
                 "unexpected credential inventory")):
            with self.subTest(fel=fel):
                self.assertNotEqual(andrad, text)
                with self.assertRaisesRegex(CredentialBoundaryError, fel):
                    validate_reviewed_semantics(path, andrad)
        self.assert_unreviewed_mutation(
            path, lambda data: data.replace(b"      cancel-in-progress: false\n", b"      cancel-in-progress: true\n", 1))
        # Qodo på c4e18809: utcheckningen i jobbet med token sparar inga inloggningsuppgifter, och det prövas här
        # och inte bara genom blob-pinnen. Samma sak för varje annan utcheckning i workflowet.
        kor_jobb = re.search(r"^  kor:\n(.*?)(?=^  [A-Za-z0-9_-]+:\n|\Z)", text, re.M | re.S).group(1)
        self.assertEqual(kor_jobb.count("uses: actions/checkout@"), 1)
        self.assertIn("      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262\n"
                      "        with:\n          ref: ${{ github.sha }}\n          persist-credentials: false\n", kor_jobb)
        self.assertEqual(text.count("uses: actions/checkout@"), text.count("          persist-credentials: false\n"))
        self.assert_unreviewed_mutation(
            path, lambda data: data.replace(b"          persist-credentials: false\n", b"", 2))

    def test_edge_deploy_token_only_in_last_steps_and_never_in_tests(self):
        path = ".github/workflows/zeus-edge-deploy.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        needle = "          EDGE_PLAN: ${{ needs.planera.outputs.plan }}\n"
        changed = text.replace(
            needle,
            needle + "          SUPABASE_ACCESS_TOKEN: ${{ secrets.SUPABASE_EDGE_DEPLOY_TOKEN }}\n",
            1,
        )
        self.assertNotEqual(changed, text)
        with self.assertRaisesRegex(
                CredentialBoundaryError, "without environment zeus-edge-deploy"):
            validate_reviewed_semantics(path, changed)
        self.assert_unreviewed_mutation(
            path, lambda data: data.replace(needle.encode(), b"", 1))

    def test_edge_deploy_has_its_own_environment_and_key(self):
        # #557 (2026-11-11): nyckeln delas inte med migrationsdriften, och miljön är aldrig zeus-cloud eller zeus-drift.
        path = ".github/workflows/zeus-edge-deploy.yml"
        text = (ROOT / path).read_text(encoding="utf-8")
        for ny in ("zeus-cloud", "zeus-drift"):
            changed = text.replace(
                "    environment: zeus-edge-deploy\n", "    environment: %s\n" % ny, 1)
            self.assertNotEqual(changed, text)
            with self.assertRaisesRegex(
                    CredentialBoundaryError, "without environment zeus-edge-deploy"):
                validate_reviewed_semantics(path, changed)
        delad = text.replace("secrets.SUPABASE_EDGE_DEPLOY_TOKEN", "secrets.SUPABASE_ACCESS_TOKEN", 1)
        self.assertNotEqual(delad, text)
        with self.assertRaises(CredentialBoundaryError):
            validate_reviewed_semantics(path, delad)
        self.assertEqual(WORKFLOWS[path]["environment"], "zeus-edge-deploy")


if __name__ == "__main__":
    unittest.main()

