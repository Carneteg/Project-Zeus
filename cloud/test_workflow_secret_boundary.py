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
        # Byggare 4 (parallell körning per projekt): indata projekt, samma concurrency-uttryck som zeus-cloud-run.yml
        # (tom projekt = gruppen zeus) och projekt-id-kontroll i gate; inga hemligheter flyttade.
        "blob": "1523d1dce21b07c1628884bfeecce2237d284c3c",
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
        # Byggare 4: indata projekt, concurrency per projekt och jobbet plats (globalt tak, bara github.token med
        # actions: read, ingen miljö). Hemligheterna kvar i run_once steg 7.
        "blob": "7c277eb51d3b29a159575797f6079ec967d9e7cf",
        "jobs": {"run_once": {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_BYGGARE_APP_KEY"}},
        "placements": [("run_once", 7, "SUPABASE_SERVICE_ROLE_KEY"), ("run_once", 7, "ZEUS_BYGGARE_APP_KEY")],
    },
    # Candidate 315: internal source/placement check, pending Claude's final review.
    # Bind stays in the existing credential step after tests, never in setup or generated code.
    ".github/workflows/zeus-project-build.yml": {
        # K1: strategin är en hemlighet i samma byggsteg, aldrig en variabel.
        # 514: ZEUS_TIMEOUT_MIN är jobbets egen tidsgräns (inputs.timeout_min), ingen hemlighet.
        "blob": "ecf0ecea255aada07ae095c443b7d71589268463",
        "jobs": {"build_order": {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_STRATEGIER_JSON", "ZEUS_BYGGARE_APP_KEY"}},
        "placements": [("build_order", 6, "SUPABASE_SERVICE_ROLE_KEY"), ("build_order", 6, "ZEUS_STRATEGIER_JSON"),
                       ("build_order", 6, "ZEUS_BYGGARE_APP_KEY")],
    },
    ".github/workflows/zeus-project-infrastructure.yml": {
        # K1: skilda behörigheter i steg 4 och 6. Uppslaget i steg 5 har ingen hemlighet.
        "blob": "b3a89b68177954eb497b0b748c3398980b11a380",
        "jobs": {"prepare": {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_PRODUKTER_TOKEN", "ZEUS_BYGGARE_APP_KEY",
                             "ZEUS_NAMN_LAS_JWT", "ZEUS_NAMN_SPARA_JWT"}},
        "placements": [("prepare", 2, "SUPABASE_SERVICE_ROLE_KEY"), ("prepare", 2, "ZEUS_PRODUKTER_TOKEN"),
                       ("prepare", 2, "ZEUS_BYGGARE_APP_KEY"), ("prepare", 3, "SUPABASE_SERVICE_ROLE_KEY"),
                       ("prepare", 3, "ZEUS_BYGGARE_APP_KEY"), ("prepare", 4, "ZEUS_NAMN_LAS_JWT"),
                       ("prepare", 6, "ZEUS_NAMN_SPARA_JWT")],
    },
    ".github/workflows/zeus-github-settlement.yml": {
        "blob": "f0ba3f1ee01cfbbc6b899f84f44f4ee8a2329cb4",
        "jobs": {"settle": {"SUPABASE_SERVICE_ROLE_KEY"}},
        "placements": [("settle", 1, "SUPABASE_SERVICE_ROLE_KEY")],
    },
    ".github/workflows/zeus-arbetslage-synk.yml": {
        # Steg 2 (2026-10-30): startar också när Kontrakt eller beslutskön blir klar; samma enda hemlighet.
        # Actions-kostnad punkt 6 (2026-11-17): bara Kontrakt; beslutskön synkar själv efter en merge.
        # Forkvakt (2026-12-09, publikt repo): bara if-villkoret, inga hemligheter flyttade.
        "blob": "8dfa5645b9a5dc254b8fb5dc7651e23cea68cf13",
        "jobs": {"sync": {"SUPABASE_SERVICE_ROLE_KEY"}},
        "placements": [("sync", 2, "SUPABASE_SERVICE_ROLE_KEY")],
    },
    ".github/workflows/zeus-agarbeslut.yml": {
        # 183: verkställer ägarens ja i beslutskön; hemligheterna bara i sista steget.
        # 211: appens nyckel (Zeus byggare) för att ta in main i en självbyggd PR så att CI startar.
        # 286: auto-merge inom mandat (scripts/auto_merge.py) i steget före, med samma två nycklar.
        # Actions-kostnad punkt 5 och 6 (2026-11-17): jobbet synk kör arbetslägessynken efter en merge, med samma
        # enda hemlighet och samma läsrättigheter som zeus-arbetslage-synk.yml; appens nyckel finns inte där.
        # Qodo på 300acfea: synk checkar ut refs/heads/main (efter mergen), fortfarande utan sparade uppgifter.
        # Paus vid röd natt (Tobias 2026-11-17): läsrätt på Actions på toppnivå; inga hemligheter flyttade.
        # Ny concurrency-grupp (2026-12-25): bara gruppnamnet och en kommentar, inga hemligheter flyttade.
        # Granskningen av 61da4290: bara kommentaren om vad som läses ändrad (natten, ingen workflow_dispatch).
        # Forkvakt (2026-12-09, publikt repo): bara if-villkoret, inga hemligheter flyttade.
        "blob": "eeab0c8e5ab56fa3ca36a9d8150d8acd742b7940",
        "jobs": {"verkstall": {"SUPABASE_SERVICE_ROLE_KEY", "ZEUS_BYGGARE_APP_KEY"},
                 "synk": {"SUPABASE_SERVICE_ROLE_KEY"}},
        "placements": [("verkstall", 3, "SUPABASE_SERVICE_ROLE_KEY"), ("verkstall", 3, "ZEUS_BYGGARE_APP_KEY"),
                       ("verkstall", 4, "SUPABASE_SERVICE_ROLE_KEY"), ("verkstall", 4, "ZEUS_BYGGARE_APP_KEY"),
                       ("synk", 2, "SUPABASE_SERVICE_ROLE_KEY")],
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
    ".github/workflows/zeus-drift-godkand.yml": {
        # Tobias 2026-11-06/07: en mergad migration i drift bara med hans ja i supabase/migrations/DRIFT_JA.json, i
        # miljön zeus-drift (bara main, ingen required reviewer; bara SUPABASE_ACCESS_TOKEN), aldrig zeus-cloud. Token bara i körsteget
        # (steg 2) i jobbet kor; forbered, bygg och kvitto har ingen miljö och ingen hemlighet. Spärrarna i övrigt:
        # tests/test_zeus_drift_godkand.py.
        "blob": "86f93c38c77f48a1b08294f82a0db508aad6475b",
        "environment": "zeus-drift",
        "jobs": {"kor": {"SUPABASE_ACCESS_TOKEN"}},
        "placements": [("kor", 2, "SUPABASE_ACCESS_TOKEN")],
    },
    # Växeln publicera (ägarens beställning 2026-11-29 "Du bygger"): bara handstart från main, miljön
    # zeus-drift och SUPABASE_ACCESS_TOKEN bara i det enda körsteget. Jobbet forbered har varken miljö
    # eller hemlighet. Formen i övrigt prövas i tests/test_vaxel_publicera.py.
    ".github/workflows/zeus-vaxel-publicera.yml": {
        "blob": "b86a7d76a23542f76373a03e9f1f5d9fa127812c",
        "environment": "zeus-drift",
        "jobs": {"publicera": {"SUPABASE_ACCESS_TOKEN"}},
        "placements": [("publicera", 2, "SUPABASE_ACCESS_TOKEN")],
    },
    ".github/workflows/zeus-provbank.yml": {
        # K4 (Tobias 2026-11-11): provbänken. Exekverarens nyckel bara i anropssteget (anropa, steg 4) och i
        # bokföringssteget (bokfor, steg 3). Jobbet ratta, som kör modellens kod i sandlådan, har ingen hemlighet
        # och ingen miljö. Spärrarna i övrigt: cloud/test_provbank.py.
        "blob": "7fc93fa44402cda7a388495b8a4b60e8957cb1f4",
        "jobs": {"anropa": {"SUPABASE_SERVICE_ROLE_KEY"}, "bokfor": {"SUPABASE_SERVICE_ROLE_KEY"}},
        "placements": [("anropa", 4, "SUPABASE_SERVICE_ROLE_KEY"), ("bokfor", 3, "SUPABASE_SERVICE_ROLE_KEY")],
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

    def test_k1_hemligheter_stannar_i_ratt_steg(self):
        bygg = ".github/workflows/zeus-project-build.yml"
        infra = ".github/workflows/zeus-project-infrastructure.yml"
        for path, gammal, ny in (
                (bygg, "secrets.ZEUS_STRATEGIER_JSON", "vars.ZEUS_STRATEGIER_JSON"),
                (infra, "vars.ZEUS_PRV_SOK_API }}", "secrets.SUPABASE_SERVICE_ROLE_KEY }}"),
                (infra, "secrets.ZEUS_NAMN_LAS_JWT", "secrets.ZEUS_NAMN_SPARA_JWT")):
            text = (ROOT / path).read_text(encoding="utf-8")
            self.assertIn(gammal, text)
            with self.assertRaises(CredentialBoundaryError):
                validate_reviewed_semantics(path, text.replace(gammal, ny, 1))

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
                ".github/workflows/zeus-vaxel-publicera.yml": "zeus-drift"}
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


if __name__ == "__main__":
    unittest.main()

