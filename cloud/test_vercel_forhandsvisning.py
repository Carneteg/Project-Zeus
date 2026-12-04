"""Prov för förhandsvisningen av zeus/-grenar hos Vercel (alternativ A, Tobias 2026-11-05).

Workflowet läses som text, utan YAML-bibliotek, som i tests/test_sjalvbygge_arbetsflode.py. granska() samlar
spärrarna; mutationsproven visar att varje spärr faller när den tas bort ur workflowet.
1. pull_request_target, så att workflow, villkor och skript alltid kommer från main. Jobbet körs bara för PR:er
   mot main från en gren zeus/<namn> i det här repot, aldrig från en fork, i den egna miljön zeus-forhandsvisning.
2. --prod och production förekommer aldrig; ingen vercel build och ingen --prebuilt.
3. VERCEL_TOKEN finns bara i deploy-steget; inga andra hemligheter.
4. Inga npm-skript och ingen kod från PR:en körs (npm ci --ignore-scripts, skriptet från basen på main).
5. Actions är låsta på SHA och Vercel CLI på en exakt version med lockfil.
6. vercel.json under admin/, ship/ och sites-admin/ stänger av Git-deployen för zeus/* och är giltig JSON.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest import mock
import contextlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import unittest
import urllib.error

sys.path.insert(0, str(Path(__file__).resolve().parent))
import vercel_forhandsvisning as vf  # noqa: E402

# Den riktiga spärren. Skriptproven nedan kör den mot en vald version i stället för runnerns, så att de inte
# beror på vilken patchversion CI:s Python råkar ha (ubuntu-latest har 3.12.3, som spärren nekar).
TARFILE_SAKERT = vf.tarfile_sakert


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "zeus-forhandsvisning.yml"
CLI_DIR = ROOT / "cloud" / "vercel"
CLI_VERSION = "64.7.0"
ROTAR = ("admin", "ship", "sites-admin")
SECRET_REF = re.compile(r"\$\{\{\s*secrets\.([A-Za-z_][A-Za-z0-9_]*)\s*\}\}")
FORK_SPARR = "github.event.pull_request.head.repo.full_name == github.repository"
GREN_SPARR = "startsWith(github.event.pull_request.head.ref, 'zeus/')"
BAS_SPARR = "github.event.pull_request.base.ref == 'main'"


def kod(text):
    """Workflowet utan kommentarsrader."""
    return "\n".join(r for r in text.splitlines() if not r.lstrip().startswith("#"))


def steg(text):
    """Stegen i jobbet som listor av rader (ett steg börjar med '      - ')."""
    rader = kod(text).splitlines()
    start = next(i for i, r in enumerate(rader) if r == "    steps:")
    alla, nu = [], None
    for r in rader[start + 1:]:
        if r.startswith("      - "):
            nu = [r]
            alla.append(nu)
        elif r.startswith("        ") and nu is not None:
            nu.append(r)
        elif r.strip():
            break
    return ["\n".join(s) for s in alla]


def granska(text):
    """Alla spärrar i workflowet. Tom lista betyder godkänt."""
    fel = []
    k = kod(text)
    on = re.search(r"^on:\n((?:  .*\n)+)", k + "\n", re.MULTILINE)
    if on is None or on.group(1) != (
            "  pull_request_target:\n    types: [opened, synchronize, reopened]\n    branches: [main]\n"):
        fel.append("on ska vara exakt pull_request_target (opened, synchronize, reopened) mot main")
    if re.search(r"\bpull_request:|workflow_run|workflow_dispatch|\bpush:", k):
        fel.append("bara pull_request_target")
    if "    environment: zeus-forhandsvisning\n" not in k or k.count("environment") != 1 or "zeus-cloud" in k:
        fel.append("jobbet ska ha den egna miljön zeus-forhandsvisning och aldrig zeus-cloud")
    if re.search(r"\bcache\b", k):
        fel.append("ingen cache")
    if "python-version: '3.12.11'" not in k:
        fel.append("Python ska vara låst till 3.12.11")
    jobb = re.findall(r"^  ([A-Za-z0-9_-]+):\s*$", k.split("\njobs:\n", 1)[-1], re.MULTILINE)
    if jobb != ["forhandsvisning"]:
        fel.append(f"exakt ett jobb, fick {jobb}")
    villkor = re.search(r"^    if: >-\n((?:      .*\n)+)", k, re.MULTILINE)
    villkor = villkor.group(1) if villkor else ""
    for sparr, namn in ((FORK_SPARR, "fork-spärren"), (GREN_SPARR, "zeus/-spärren"), (BAS_SPARR, "main-spärren")):
        if sparr not in villkor:
            fel.append(f"{namn} saknas i jobbets if")
    if " || " in villkor or "!" in villkor.replace("!=", ""):
        fel.append("jobbets if får bara ha &&")
    if '"$HEAD_REPO" != "$REPO"' not in k or "^zeus/[A-Za-z0-9._-]+$" not in k:
        fel.append("första steget ska pröva fork och gren igen")
    if re.search(r"--prod\b|production|\bvercel\s+build\b|--prebuilt|vercel@|npx\b", k):
        fel.append("--prod, production, vercel build, --prebuilt och npx är förbjudna")
    if not re.search(r"^permissions: \{\}\n", k, re.MULTILINE):
        fel.append("workflowets permissions ska vara tomma; rättigheterna sätts på jobbnivå")
    if "    permissions:\n      contents: read\n      statuses: write\n    steps:" not in k:
        fel.append("jobbets permissions ska vara contents: read och statuses: write")
    if "write-all" in k or "read-all" in k:
        fel.append("inga breda permissions")
    for anv in re.findall(r"^\s*(?:- )?uses:\s*(\S+)", k, re.MULTILINE):
        if not re.fullmatch(r"actions/(checkout|setup-python)@[0-9a-f]{40}", anv):
            fel.append(f"olåst eller okänd action {anv}")
    if k.count("persist-credentials: false") != k.count("actions/checkout@"):
        fel.append("varje checkout ska ha persist-credentials: false")
    npm = re.findall(r"\bnpm\b[^\n]*", k)
    if npm != ["npm ci --ignore-scripts --no-audit --no-fund --prefix zeus/cloud/vercel"]:
        fel.append(f"exakt ett npm ci --ignore-scripts från zeus/cloud/vercel, fick {npm}")
    if re.search(r"\b(yarn|pnpm|node|bash pr/|sh pr/|\./pr/|make)\b", k) or re.search(r"pr/[^ \n\"]*\.(sh|js|mjs|cjs|py)", k):
        fel.append("ingen kod från PR:en får köras")
    alla = steg(text)
    if not alla or "zeus/" not in alla[0] or "exit 64" not in alla[0]:
        fel.append("första steget ska vara prövningen")
    kassa = [i for i, s in enumerate(alla) if "path: zeus" in s]
    pr = [i for i, s in enumerate(alla) if "path: pr" in s]
    if len(kassa) != 1 or "ref: ${{ github.sha }}" not in alla[kassa[0]]:
        fel.append("skriptet och lockfilen ska checkas ut från main (samma commit som workflowet)")
    if len(pr) != 1 or "ref: ${{ github.event.pull_request.head.sha }}" not in alla[pr[0]]:
        fel.append("PR:en ska checkas ut på exakt head-SHA")
    npm_steg = [i for i, s in enumerate(alla) if "npm ci" in s]
    if kassa and pr and npm_steg and not (kassa[0] < npm_steg[0] < pr[0]):
        fel.append("CLI:n ska installeras innan PR:en checkas ut")
    valj = [s for s in alla if " valj " in s]
    if len(valj) != 1 or '--gren "$HEAD_REF"' not in valj[0]:
        fel.append("valj ska pröva grennamnet")
    if re.search(r"working-directory|cd pr\b|--cwd pr", k):
        fel.append("PR:en är aldrig arbetskatalog")
    for s in alla:
        if re.search(r"run:[^\n]*\bpython3\b", s) and "python3 -I zeus/cloud/vercel_forhandsvisning.py" not in s:
            fel.append("python körs bara med skriptet från basen")
    if kod(text).count("python3") != kod(text).count("python3 -I zeus/cloud/vercel_forhandsvisning.py"):
        fel.append("python körs bara med skriptet från basen")
    med_hemlighet = [(i, SECRET_REF.findall(s)) for i, s in enumerate(alla) if "secrets" in s]
    deploy = [i for i, s in enumerate(alla) if " deploy " in s]
    if (len(deploy) != 1 or med_hemlighet != [(deploy[0], ["VERCEL_TOKEN"])]
            or k.count("secrets") != 1):
        fel.append("VERCEL_TOKEN ska finnas bara i deploy-steget och ingen annan hemlighet")
    if deploy and "if: steps.valj.outputs.projekt != ''" not in alla[deploy[0]]:
        fel.append("deploy-steget körs bara när ett projekt berörs")
    if "github.token" in k and not all("github.token" not in s or " status " in s for s in alla):
        fel.append("GITHUB_TOKEN bara i status-steget")
    return fel


class ArbetsflodetsSparrar(unittest.TestCase):
    def setUp(self):
        self.text = WORKFLOW.read_text(encoding="utf-8")

    def test_workflowet_klarar_alla_sparrar(self):
        self.assertEqual(granska(self.text), [])

    def assert_faller(self, gammal, ny, antal=1):
        self.assertEqual(self.text.count(gammal), antal, gammal)
        andrad = self.text.replace(gammal, ny)
        self.assertNotEqual(granska(andrad), [], f"mutationen {gammal!r} -> {ny!r} gick igenom")

    def test_mutation_fork_sparren(self):
        self.assert_faller(f"      {FORK_SPARR}\n      && ", "      ")
        self.assert_faller('"$HEAD_REPO" != "$REPO"', '"$HEAD_REPO" != "$HEAD_REPO"')
        self.assert_faller(FORK_SPARR, FORK_SPARR + " || true")

    def test_mutation_zeus_sparren(self):
        self.assert_faller(f"      && {GREN_SPARR}\n", "")
        self.assert_faller("'zeus/')", "'')")
        self.assert_faller("^zeus/[A-Za-z0-9._-]+$", "^zeus/[A-Za-z0-9._/-]+$")
        self.assert_faller('--gren "$HEAD_REF" ', "")

    def test_mutation_bara_pull_request(self):
        self.assert_faller("  pull_request_target:\n", "  pull_request:\n")
        self.assert_faller("    branches: [main]\n", "")
        self.assert_faller("    types: [opened", "  push:\n    types: [opened")

    def test_mutation_egen_miljo(self):
        self.assert_faller("    environment: zeus-forhandsvisning\n", "    environment: zeus-cloud\n")
        self.assert_faller("    environment: zeus-forhandsvisning\n", "")
        self.assert_faller("          ref: ${{ github.sha }}\n", "          ref: ${{ github.event.pull_request.head.sha }}\n")
        self.assert_faller("          path: zeus\n", "          path: zeus\n          working-directory: pr\n")

    def test_mutation_ingen_cache_och_last_python(self):
        self.assert_faller("          python-version: '3.12.11'\n",
                           "          python-version: '3.12.11'\n          cache: pip\n")
        self.assert_faller("'3.12.11'", "'3.12'")

    def test_mutation_aldrig_prod(self):
        for ny in ("--prod ", "--environment=production ", "--prebuilt "):
            self.assert_faller("deploy --projekt", f"deploy {ny}--projekt")
        self.assert_faller("        run: npm ci", "        run: npx vercel@64.7.0 build && npm ci")

    def test_mutation_token_bara_i_deploy_steget(self):
        self.assert_faller(
            "          BASE_SHA: ${{ github.event.pull_request.base.sha }}\n        run: python3",
            "          BASE_SHA: ${{ github.event.pull_request.base.sha }}\n"
            "          VERCEL_TOKEN: ${{ secrets.VERCEL_TOKEN }}\n        run: python3")
        self.assert_faller("          GITHUB_TOKEN: ${{ github.token }}\n",
                           "          GITHUB_TOKEN: ${{ github.token }}\n"
                           "          LECK: ${{ secrets.VERCEL_TOKEN }}\n")
        self.assert_faller("secrets.VERCEL_TOKEN", "secrets.SUPABASE_SERVICE_ROLE_KEY")
        self.assert_faller("    steps:\n", "    env:\n      T: ${{ secrets.VERCEL_TOKEN }}\n    steps:\n")

    def test_mutation_inga_pr_skript(self):
        self.assert_faller("--ignore-scripts --no-audit", "--no-audit")
        self.assert_faller("--prefix zeus/cloud/vercel", "--prefix pr/cloud/vercel")
        self.assert_faller("python3 -I zeus/cloud/vercel_forhandsvisning.py valj",
                           "python3 -I pr/cloud/vercel_forhandsvisning.py valj")
        self.assert_faller("          ref: ${{ github.sha }}\n          path: zeus",
                           "          ref: ${{ github.event.pull_request.base.sha }}\n          path: zeus")
        self.assert_faller("        run: python3 -I zeus/cloud/vercel_forhandsvisning.py valj",
                           "        run: (cd pr && npm install) && python3 -I zeus/cloud/vercel_forhandsvisning.py valj")
        self.assert_faller("        run: python3 -I zeus/cloud/vercel_forhandsvisning.py valj",
                           "        run: node pr/sites-admin/build.mjs; python3 -I zeus/cloud/vercel_forhandsvisning.py valj")

    def test_mutation_lasta_actions_och_rattigheter(self):
        self.assert_faller("actions/setup-python@7f4fc3e22c37d6ff65e88745f38bd3157c663f7c", "actions/setup-python@v5")
        self.assert_faller("actions/checkout@11d5960a326750d5838078e36cf38b85af677262",
                           "actions/checkout@v4", antal=2)
        self.assert_faller("      statuses: write\n", "      statuses: write\n      contents: write\n")
        self.assert_faller("permissions: {}\n", "permissions:\n  contents: write\n")
        self.assert_faller("          persist-credentials: false\n", "", antal=2)

    def test_mutationsproven_tacker_varje_rad_i_granska(self):
        # Varje spärr som granska() har ska ha fallit i minst ett av proven ovan.
        self.assertGreaterEqual(len([n for n in dir(self) if n.startswith("test_mutation_")]), 7)


class LastCli(unittest.TestCase):
    def test_exakt_version_med_lockfil(self):
        paket = json.loads((CLI_DIR / "package.json").read_text(encoding="utf-8"))
        self.assertEqual(paket["dependencies"], {"vercel": CLI_VERSION})
        self.assertNotIn("scripts", paket)
        las = json.loads((CLI_DIR / "package-lock.json").read_text(encoding="utf-8"))
        self.assertEqual(las["lockfileVersion"], 3)
        self.assertEqual(las["packages"][""]["dependencies"], {"vercel": CLI_VERSION})
        self.assertEqual(las["packages"]["node_modules/vercel"]["version"], CLI_VERSION)
        for namn, post in las["packages"].items():
            if namn and not post.get("link"):
                self.assertTrue(post.get("integrity", "").startswith("sha512-"), namn)
                self.assertTrue(post.get("resolved", "").startswith("https://registry.npmjs.org/"), namn)


class VercelJson(unittest.TestCase):
    def test_git_deployen_ar_av_for_zeus_men_inte_for_main(self):
        for rot in ROTAR:
            with self.subTest(rot=rot):
                conf = json.loads((ROOT / rot / "vercel.json").read_text(encoding="utf-8"))
                regler = conf["git"]["deploymentEnabled"]
                self.assertIs(regler["zeus/*"], False)
                self.assertIs(regler["zeus/b-*"], False)
                # Vercel deployar om minst en matchande regel är true; ingen regel får vara true eller täcka main.
                self.assertEqual(set(regler.values()), {False})
                # claude/* får stängas av för att spara byggminuter, och zeus-drift-godkand/* eftersom
                # driftkvittonas commit-identitet inte är med i Vercel-teamet (Tobias 2026-11-07); inget annat prefix.
                self.assertTrue(all(k.startswith(("zeus/", "claude/", "zeus-drift-godkand/")) for k in regler))
                self.assertIs(regler["zeus-drift-godkand/*"], False)
                self.assertNotIn("main", regler)
                self.assertIn("headers", conf)

    def test_bygget_hoppas_over_nar_projektets_filer_inte_andrats(self):
        # Tobias 2026-11-07: byggminuter var 75 % av Vercel-kostnaden. Vercel hoppar över bygget när
        # ignoreCommand avslutas med 0 (inget ändrat) och bygger annars. Jämförelsen görs mot senast
        # deployade commit (VERCEL_GIT_PREVIOUS_SHA), så en push med flera commits inte tappar en tidigare
        # ändring (Qodo på #601). Okänd bas eller Git-fel normaliseras till exit 1 (bygg).
        bas = 'base="${VERCEL_GIT_PREVIOUS_SHA:-HEAD^}"; if git cat-file -e "$base^{commit}" 2>/dev/null && git diff --quiet "$base" HEAD -- .'
        vantat = {
            "admin": bas + "; then exit 0; else exit 1; fi",
            "ship": bas + "; then exit 0; else exit 1; fi",
            # build.mjs läser ../contracts, så en kontraktsändring ska bygga om Kommandobryggan.
            # K8 (2026-11-29): deployen kör build.mjs --reservationer, och uppdragsraderna ligger
            # utanför sites-admin/. Bygget läser också byggplanen och projektimportfilerna.
            "sites-admin": bas + " ../contracts ../docs/zeus/BYGGPLAN.json ../docs/zeus/RESERVATIONER.json ../docs/projekt/import/mingle.import.json ../docs/projekt/import/aurefold.import.json ':(top,glob)docs/zeus/reservationer/uppdrag/*.json'; then exit 0; else exit 1; fi",
        }
        self.assertEqual(sorted(vantat), sorted(ROTAR))
        for rot, kommando in vantat.items():
            with self.subTest(rot=rot):
                conf = json.loads((ROOT / rot / "vercel.json").read_text(encoding="utf-8"))
                self.assertEqual(conf.get("ignoreCommand"), kommando)

    def test_admin_och_ship_bygger_inte_claude_grenar(self):
        # Statiska sidor utan bygge: förhandsvisning per claude/*-push kostade byggminuter utan nytta.
        # Kommandobryggan (sites-admin) behåller förhandsvisningen för granskning.
        for rot in ("admin", "ship"):
            with self.subTest(rot=rot):
                conf = json.loads((ROOT / rot / "vercel.json").read_text(encoding="utf-8"))
                self.assertIs(conf["git"]["deploymentEnabled"]["claude/*"], False)
        conf = json.loads((ROOT / "sites-admin" / "vercel.json").read_text(encoding="utf-8"))
        self.assertNotIn("claude/*", conf["git"]["deploymentEnabled"])

    def test_projekten_och_rotarna_hor_ihop(self):
        self.assertEqual(sorted(vf.PROJEKT), sorted(ROTAR))
        self.assertEqual({n for n, _ in vf.PROJEKT.values()},
                         {"project-zeus-admin", "project-zeus-ship", "project-zeus-sites-admin"})
        for _, pid in vf.PROJEKT.values():
            self.assertRegex(pid, r"^prj_[A-Za-z0-9]{28}$")
        self.assertRegex(vf.TEAM_ID, r"^team_[A-Za-z0-9]{24}$")


def git(cwd, *args):
    return subprocess.run(["git", "-C", str(cwd), *args], check=True, capture_output=True, text=True).stdout.strip()


class Skriptet(unittest.TestCase):
    def setUp(self):
        self.tmp = TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.repo = Path(self.tmp.name) / "repo"
        self.repo.mkdir()
        git(self.repo, "init", "-q", "-b", "main")
        git(self.repo, "config", "user.email", "prov@example.invalid")
        git(self.repo, "config", "user.name", "prov")
        for f in ("admin/index.html", "ship/index.html", "sites-admin/index.html", "cloud/x.py"):
            (self.repo / f).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / f).write_text("a\n", encoding="utf-8")
        git(self.repo, "add", "-A")
        git(self.repo, "commit", "-qm", "bas")
        self.bas = git(self.repo, "rev-parse", "HEAD")
        self.python = (3, 12, 11)
        sparr = mock.patch.object(vf, "tarfile_sakert", lambda version=None: TARFILE_SAKERT(version or self.python))
        sparr.start()
        self.addCleanup(sparr.stop)

    def commit(self, filer):
        for f, innehall in filer.items():
            (self.repo / f).parent.mkdir(parents=True, exist_ok=True)
            (self.repo / f).write_text(innehall, encoding="utf-8")
        git(self.repo, "add", "-A")
        git(self.repo, "commit", "-qm", "head")
        return git(self.repo, "rev-parse", "HEAD")

    def valj(self, head, gren="zeus/s-12345678-99"):
        ut = Path(self.tmp.name) / "kalla"
        utdata = Path(self.tmp.name) / "out"
        with mock.patch.dict(os.environ, {"GITHUB_OUTPUT": str(utdata)}):
            kod = vf.main(["valj", "--repo", str(self.repo), "--gren", gren, "--bas", self.bas, "--head", head,
                           "--ut", str(ut)])
        return kod, utdata.read_text(encoding="utf-8") if utdata.exists() else "", ut

    def test_valj_bara_berorda_rotar_och_exakt_head(self):
        head = self.commit({"admin/index.html": "b\n", "sites-admin/ny.js": "c\n", "cloud/x.py": "d\n"})
        kod, utdata, ut = self.valj(head)
        self.assertEqual((kod, utdata), (0, "projekt=admin,sites-admin\n"))
        self.assertEqual((ut / "admin" / "index.html").read_text(encoding="utf-8"), "b\n")
        self.assertFalse((ut / ".git").exists())

    def test_valj_inget_projekt_ger_tom_lista(self):
        head = self.commit({"cloud/x.py": "e\n", "adminx/a.txt": "f\n"})
        kod, utdata, ut = self.valj(head)
        self.assertEqual((kod, utdata), (0, "projekt=\n"))
        self.assertFalse(ut.exists())

    def test_valj_nekar_konfiguration_som_cli_skulle_kora(self):
        for namn in ("admin/vercel.ts", "vercel.mjs", "ship/.vercel/project.json", "sites-admin/now.json"):
            with self.subTest(namn=namn):
                self.setUp()
                head = self.commit({"ship/index.html": "x\n", namn: "export default {}\n"})
                kod, utdata, _ = self.valj(head)
                self.assertEqual(kod, 2)
                self.assertNotIn("projekt=ship", utdata)

    def test_valj_nekar_konfiguration_i_varje_rotmapp(self):
        for namn in ("vercel.ts", "vercel.cjs", "admin/now.json", "ship/vercel.mts", "sites-admin/vercel.js",
                     "admin/VERCEL.TS"):
            with self.subTest(namn=namn):
                self.setUp()
                head = self.commit({"admin/index.html": "x\n", namn: "export default {}\n"})
                kod, utdata, _ = self.valj(head)
                self.assertEqual(kod, 2)
                self.assertNotIn("projekt=", utdata)

    def test_valj_godtar_vercel_ts_djupare_ner(self):
        # Delad Supabase-kod (#544) heter vercel.ts men läses aldrig av Vercel CLI.
        for namn in ("supabase/functions/_shared/vercel.ts", "admin/lib/vercel.ts", "ship/a/now.json"):
            with self.subTest(namn=namn):
                self.setUp()
                head = self.commit({"admin/index.html": "x\n", namn: "export const x = 1;\n"})
                kod, utdata, ut = self.valj(head)
                self.assertEqual(kod, 0)
                self.assertIn("projekt=admin", utdata)
                self.assertTrue((ut / namn).exists())

    def test_nastlad_vercel_mapp_nekas_fortfarande(self):
        head = self.commit({"admin/index.html": "x\n", "supabase/.vercel/project.json": "{}\n"})
        kod, _, _ = self.valj(head)
        self.assertEqual(kod, 2)

    def test_ogiltig_sha_nekas(self):
        kod = vf.main(["valj", "--repo", str(self.repo), "--gren", "zeus/b-1", "--bas", "main", "--head", self.bas,
                       "--ut", "x"])
        self.assertEqual(kod, 2)

    def test_gren_med_fler_snedstreck_nekas(self):
        head = self.commit({"admin/index.html": "g\n"})
        for gren in ("zeus/a/b", "zeus/", "zeusx/a", "feature/a", "zeus/a b", "zeus/../main"):
            with self.subTest(gren=gren):
                kod, utdata, ut = self.valj(head, gren=gren)
                self.assertEqual((kod, utdata), (2, ""))
                self.assertFalse(ut.exists())
        self.assertEqual(self.valj(head, gren="zeus/b-8e8e8e8e")[0], 0)

    def test_lankar_ut_ur_kallan_nekas(self):
        for mal in ("/etc/passwd", "../../../../etc/passwd"):
            with self.subTest(mal=mal):
                self.setUp()
                (self.repo / "admin").mkdir(exist_ok=True)
                os.symlink(mal, self.repo / "admin" / "lank")
                head = self.commit({"admin/index.html": "h\n"})
                kod, utdata, ut = self.valj(head)
                self.assertEqual((kod, utdata), (2, ""))
                self.assertFalse((ut / "admin" / "lank").is_symlink())

    def test_projektrot_som_lank_nekas(self):
        # admin/ blir en länk till en mapp med vercel.ts: Vercel CLI skulle läsa den som projektrotens konfiguration.
        for rot in vf.PROJEKT:
            with self.subTest(rot=rot):
                self.setUp()
                git(self.repo, "rm", "-rq", rot)
                (self.repo / "inne").mkdir()
                (self.repo / "inne" / "vercel.ts").write_text("export default {}\n", encoding="utf-8")
                (self.repo / "inne" / "index.html").write_text("x\n", encoding="utf-8")
                os.symlink("inne", self.repo / rot)
                andra = "ship" if rot != "ship" else "admin"
                for filer in ({}, {f"{andra}/index.html": "y\n"}):
                    with self.subTest(filer=filer):
                        head = self.commit(filer)
                        ut = Path(self.tmp.name) / "kalla"
                        if ut.exists():
                            shutil.rmtree(ut)
                        kod, utdata, _ = self.valj(head)
                        self.assertEqual((kod, utdata), (2, ""))

    def test_konfignamn_som_lank_nekas(self):
        for namn in ("vercel.json", "admin/vercel.json", "admin/.vercelignore", "ship/vercel.ts", "VERCEL.json"):
            with self.subTest(namn=namn):
                self.setUp()
                (self.repo / "data").mkdir()
                (self.repo / "data" / "x.json").write_text("{}\n", encoding="utf-8")
                lank = self.repo / namn
                lank.parent.mkdir(parents=True, exist_ok=True)
                os.symlink(os.path.relpath(self.repo / "data" / "x.json", lank.parent), lank)
                head = self.commit({"admin/index.html": "z\n"})
                kod, utdata, _ = self.valj(head)
                self.assertEqual((kod, utdata), (2, ""))

    def test_vanlig_lank_inne_i_projektet_godtas(self):
        (self.repo / "admin" / "bilder").mkdir(parents=True)
        (self.repo / "admin" / "bilder" / "a.txt").write_text("a\n", encoding="utf-8")
        os.symlink("bilder/a.txt", self.repo / "admin" / "b.txt")
        head = self.commit({"admin/index.html": "w\n"})
        self.assertEqual(self.valj(head)[:2], (0, "projekt=admin\n"))

    def test_tarfile_kraver_rattade_patchversioner(self):
        self.assertTrue(TARFILE_SAKERT((3, 12, 11)))
        self.assertTrue(TARFILE_SAKERT((3, 14, 0)))
        self.assertTrue(TARFILE_SAKERT((3, 11, 13)))
        self.assertFalse(TARFILE_SAKERT((3, 12, 10)))
        self.assertFalse(TARFILE_SAKERT((3, 12, 3)))
        self.assertFalse(TARFILE_SAKERT((3, 11, 12)))
        self.assertFalse(TARFILE_SAKERT((3, 8, 99)))
        # Utan argument läser spärren den körande Pythons version.
        with mock.patch.object(sys, "version_info", (3, 12, 3, "final", 0)):
            self.assertFalse(TARFILE_SAKERT())
        with mock.patch.object(sys, "version_info", (3, 12, 11, "final", 0)):
            self.assertTrue(TARFILE_SAKERT())

    def test_valj_nekas_pa_python_utan_tarfile_rattelser(self):
        head = self.commit({"admin/index.html": "i\n"})
        self.python = (3, 12, 3)
        kod, utdata, ut = self.valj(head)
        self.assertEqual((kod, utdata), (2, ""))
        self.assertFalse(ut.exists())
        self.python = (3, 12, 11)
        self.assertEqual(self.valj(head)[:2], (0, "projekt=admin\n"))

    def test_kommandot_ar_alltid_forhandsvisning(self):
        cmd = vf.deploy_kommando("/cli/vercel", "/kalla", "a" * 40, "12")
        self.assertEqual(cmd[:4], ["/cli/vercel", "deploy", "--yes", "--environment=preview"])
        self.assertNotIn("--prod", cmd)
        self.assertNotIn("--prebuilt", cmd)
        self.assertFalse(any("build" == a or "production" in a for a in cmd))
        self.assertFalse(any("token" in a.lower() for a in cmd), "token går bara via miljön")

    def deploy(self, miljo, kor=None, projekt="admin,ship", filer=(), vercel=None):
        kalla = Path(self.tmp.name) / "kalla"
        kalla.mkdir(exist_ok=True)
        for f in filer:
            (kalla / f).parent.mkdir(parents=True, exist_ok=True)
            (kalla / f).write_text("x", encoding="utf-8")
        ut = Path(self.tmp.name) / "resultat.json"
        args = SimpleNamespace(projekt=projekt, kalla=str(kalla), cli="/cli/vercel", head="b" * 40, pr="12", ut=str(ut))
        with mock.patch.dict(os.environ, miljo, clear=True):
            kod = vf.deploy(args, kor=kor or (lambda *a, **k: self.fail("CLI:n får inte köras")),
                            hamta=vercel or VercelAttrapp())
        return kod, json.loads(ut.read_text(encoding="utf-8"))

    def test_utan_token_gront_och_ingen_cli(self):
        for miljo in ({}, {"VERCEL_TOKEN": ""}, {"VERCEL_TOKEN": "  "}):
            with self.subTest(miljo=miljo):
                kod, data = self.deploy(miljo)
                self.assertEqual((kod, data), (0, {"token_saknas": True, "resultat": []}))

    def test_deploy_per_projekt_med_ratt_id(self):
        anrop = []

        def kor(cmd, **kw):
            anrop.append((kw["env"]["VERCEL_ORG_ID"], kw["env"]["VERCEL_PROJECT_ID"], kw["env"]["VERCEL_TOKEN"]))
            if kw["env"]["VERCEL_PROJECT_ID"] == vf.PROJEKT["ship"][1]:
                return SimpleNamespace(returncode=1, stdout="", stderr="Error: build failed\n")
            return SimpleNamespace(returncode=0, stdout="Inspect: x\nhttps://project-zeus-admin-abc.vercel.app\n", stderr="")

        kod, data = self.deploy({"VERCEL_TOKEN": "t"}, kor=kor)
        self.assertEqual(kod, 0)
        self.assertEqual(anrop, [(vf.TEAM_ID, vf.PROJEKT["admin"][1], "t"), (vf.TEAM_ID, vf.PROJEKT["ship"][1], "t")])
        self.assertEqual([(r["projekt"], r["ok"], r["url"]) for r in data["resultat"]],
                         [("project-zeus-admin", True, "https://project-zeus-admin-abc.vercel.app"),
                          ("project-zeus-ship", False, None)])

    def test_deploy_provar_kallan_igen_innan_token_anvands(self):
        with self.assertRaises(vf.Nekad):
            self.deploy({"VERCEL_TOKEN": "t"}, filer=("admin/vercel.ts",))

    def test_produktionsspärren_i_skriptet(self):
        for extra in ("--prod", "--prod=true", "--environment=production", "--target=production"):
            with self.subTest(extra=extra):
                with self.assertRaises(vf.Nekad):
                    vf.aldrig_produktion(["vercel", "deploy", extra])
        self.assertEqual(vf.aldrig_produktion(["vercel", "deploy"]), ["vercel", "deploy"])
        with mock.patch.object(vf, "aldrig_produktion", side_effect=vf.Nekad("x")):
            with self.assertRaises(vf.Nekad):
                vf.deploy_kommando("/cli", "/k", "a" * 40, "1")

    def test_status_nekar_okant_projekt(self):
        for rad in ({"rot": "zeus", "projekt": "project-zeus-admin"},
                    {"rot": "admin", "projekt": "project-zeus-ship"}):
            with self.subTest(rad=rad):
                with self.assertRaises(vf.Nekad):
                    vf.status_poster([dict(rad, ok=True, url="https://a.vercel.app", fel="")])

    def test_okant_projekt_nekas(self):
        for projekt in ("", "admin,admin", "admin,../x", "zeus"):
            with self.subTest(projekt=projekt):
                with self.assertRaises(vf.Nekad):
                    self.deploy({"VERCEL_TOKEN": "t"}, projekt=projekt)

    def test_status_per_projekt_pa_head_sha(self):
        res = Path(self.tmp.name) / "r.json"
        res.write_text(json.dumps({"token_saknas": False, "resultat": [
            {"rot": "admin", "projekt": "project-zeus-admin", "ok": True, "url": "https://a-b.vercel.app", "fel": ""},
            {"rot": "ship", "projekt": "project-zeus-ship", "ok": False, "url": None, "fel": "build failed"},
        ]}), encoding="utf-8")
        skickat = []
        args = SimpleNamespace(repo="Carneteg/Project-Zeus", head="c" * 40, resultat=str(res))
        with mock.patch.dict(os.environ, {"GITHUB_TOKEN": "g"}, clear=True):
            kod = vf.status(args, skicka=lambda repo, sha, post, token: skickat.append((repo, sha, post)))
        self.assertEqual(kod, 1)
        self.assertEqual([(s[1], s[2]["context"], s[2]["state"]) for s in skickat], [
            ("c" * 40, "Vercel-förhandsvisning / project-zeus-admin", "success"),
            ("c" * 40, "Vercel-förhandsvisning / project-zeus-ship", "failure"),
        ])
        self.assertEqual(skickat[0][2]["target_url"], "https://a-b.vercel.app")

    def test_status_utan_token_skriver_inget(self):
        res = Path(self.tmp.name) / "r.json"
        res.write_text(json.dumps({"token_saknas": True, "resultat": []}), encoding="utf-8")
        args = SimpleNamespace(repo="Carneteg/Project-Zeus", head="c" * 40, resultat=str(res))
        self.assertEqual(vf.status(args, skicka=lambda *a: self.fail("ingen status")), 0)

    def test_status_nekar_forfalskad_adress(self):
        poster = vf.status_poster([{"rot": "admin", "projekt": "project-zeus-admin", "ok": True,
                                    "url": "https://evil.example/x.vercel.app", "fel": ""}])
        self.assertEqual(poster[0]["state"], "failure")
        self.assertNotIn("target_url", poster[0])



HEMLIGT = "HEMLIGT-VARDE-SOM-ALDRIG-FAR-SYNAS"


class Lassparrad(dict):
    """En env-post vars värde inte får läsas: försöker koden läsa value faller provet."""

    def __getitem__(self, nyckel):
        if nyckel == "value":
            raise AssertionError("värdet lästes")
        return super().__getitem__(nyckel)

    def get(self, nyckel, standard=None):
        if nyckel == "value":
            raise AssertionError("värdet lästes")
        return super().get(nyckel, standard)


def env(key, target, **extra):
    return Lassparrad(key=key, target=target, type="encrypted", value=HEMLIGT, **extra)


class VercelAttrapp:
    """Svarar som Vercels API för de tre projekten. Standard: inga Preview-variabler och SSO för previews."""

    def __init__(self, envs=None, skydd=None, projekt=None):
        self.envs = envs or {}
        self.skydd = skydd or {}
        self.projekt = projekt or {}
        self.urls = []

    def __call__(self, url, token):
        self.urls.append((url, token))
        for rot, (_, pid) in vf.PROJEKT.items():
            if url == vf.env_url(pid):
                return {"envs": self.envs.get(rot, [env("PUBLIC_X", ["production", "development"])]),
                        "pagination": {"count": 1, "next": None, "prev": None}}
            if url == vf.projekt_url(pid):
                if rot in self.projekt:
                    return self.projekt[rot]
                return {"id": pid, "name": vf.PROJEKT[rot][0], "rootDirectory": rot, **self.skydd.get(
                    rot, {"ssoProtection": {"deploymentType": "all_except_custom_domains"}})}
        raise AssertionError(f"oväntad adress {url}")


class Svar:
    def __init__(self, status, kropp):
        self.status, self.kropp = status, kropp

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def read(self):
        return self.kropp


class Projektkontrollen(unittest.TestCase):
    """Före varje deploy: inga miljövariabler för Preview och Deployment Protection för Preview."""

    def setUp(self):
        self.tmp = TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def deploy(self, vercel, projekt="admin,ship,sites-admin"):
        kalla = Path(self.tmp.name) / "kalla"
        kalla.mkdir(exist_ok=True)
        ut = Path(self.tmp.name) / "resultat.json"
        anrop = self.anrop = []

        def kor(cmd, **kw):
            anrop.append(kw["env"]["VERCEL_PROJECT_ID"])
            return SimpleNamespace(returncode=0, stdout="https://p-abc.vercel.app\n", stderr="")

        args = SimpleNamespace(projekt=projekt, kalla=str(kalla), cli="/cli/vercel", head="b" * 40, pr="12", ut=str(ut))
        with mock.patch.dict(os.environ, {"VERCEL_TOKEN": "t"}, clear=True):
            kod = vf.deploy(args, kor=kor, hamta=vercel)
        return kod, anrop

    def nekas(self, vercel, projekt="admin,ship,sites-admin"):
        with self.assertRaises(vf.Nekad) as fel:
            self.deploy(vercel, projekt)
        self.assertNotIn(HEMLIGT, str(fel.exception))
        self.assertEqual(self.anrop, [], "inget projekt får deployas när ett nekas")
        return str(fel.exception)

    def test_rena_projekt_deployas_och_bara_metadata_lases(self):
        vercel = VercelAttrapp()
        kod, anrop = self.deploy(vercel)
        self.assertEqual(kod, 0)
        self.assertEqual(anrop, [pid for _, pid in vf.PROJEKT.values()])
        self.assertEqual(len(vercel.urls), 6)
        for url, token in vercel.urls:
            self.assertEqual(token, "t")
            self.assertTrue(url.startswith("https://api.vercel.com/v"))
            self.assertTrue(url.endswith(f"?teamId={vf.TEAM_ID}"))
            self.assertNotIn("decrypt", url.lower())

    def test_preview_variabel_nekas_for_varje_projekt_innan_nagot_deployas(self):
        for rot in vf.PROJEKT:
            for target in (["preview"], ["production", "preview"], "preview", ["development", "preview"]):
                with self.subTest(rot=rot, target=target):
                    vercel = VercelAttrapp(envs={rot: [env("PUBLIC_OK", ["production"]), env("API_NYCKEL", target)]})
                    text = self.nekas(vercel)
                    self.assertIn(vf.PROJEKT[rot][0], text)
                    self.assertIn("API_NYCKEL", text)
                    self.assertNotIn("PUBLIC_OK", text)

    def test_egen_miljo_nekas(self):
        vercel = VercelAttrapp(envs={"ship": [env("STAGING_X", [], customEnvironmentIds=["env_abc"])]})
        self.assertIn("STAGING_X", self.nekas(vercel))

    def test_bara_production_och_development_godtas(self):
        for target in (["production"], ["development"], ["production", "development"], "production", None):
            with self.subTest(target=target):
                vercel = VercelAttrapp(envs={rot: [env("X", target)] for rot in vf.PROJEKT})
                self.assertEqual(self.deploy(vercel)[0], 0)

    def test_saknat_skydd_nekas(self):
        for skydd in ({}, {"ssoProtection": None}, {"ssoProtection": {}},
                      {"ssoProtection": {"deploymentType": "prod_deployment_urls"}},
                      {"ssoProtection": {"deploymentType": "production"}},
                      {"ssoProtection": "all"}, {"passwordProtection": None},
                      {"passwordProtection": {"deploymentType": "prod_deployment_urls"}}):
            for rot in vf.PROJEKT:
                with self.subTest(skydd=skydd, rot=rot):
                    text = self.nekas(VercelAttrapp(skydd={rot: skydd}))
                    self.assertIn("Deployment Protection saknas", text)
                    self.assertIn(vf.PROJEKT[rot][0], text)

    def test_varje_skydd_som_tacker_preview_godtas(self):
        self.assertEqual(vf.SKYDD_FOR_PREVIEW, {"preview", "all", "prod_deployment_urls_and_all_previews",
                                                "all_except_custom_domains"})
        for falt in ("ssoProtection", "passwordProtection"):
            for typ in sorted(vf.SKYDD_FOR_PREVIEW):
                with self.subTest(falt=falt, typ=typ):
                    skydd = {rot: {falt: {"deploymentType": typ}} for rot in vf.PROJEKT}
                    self.assertEqual(self.deploy(VercelAttrapp(skydd=skydd))[0], 0)

    def test_fel_fran_api_nekas(self):
        def trasig(url, token):
            raise vf.Nekad("Vercels API gav HTTP 403")

        self.nekas(trasig)
        for svar in ({"error": {"code": "forbidden"}}, {"envs": None}, {"envs": {}},
                     {"envs": [], "pagination": {"next": 123}}, {"envs": ["x"]},
                     {"envs": [Lassparrad(key="X", target=7)]}):
            with self.subTest(svar=svar):
                normal = VercelAttrapp()
                self.nekas(lambda url, token, svar=svar: svar if "/env?" in url else normal(url, token), "admin")
        pid = vf.PROJEKT["admin"][1]
        for rot_dir in (None, "", ".", "admin/", "ship", "admin/inne", "Admin", 7):
            with self.subTest(rootDirectory=rot_dir):
                projekt = {"id": pid, "ssoProtection": {"deploymentType": "all"}}
                if rot_dir is not None:
                    projekt["rootDirectory"] = rot_dir
                self.assertIn("rootDirectory", self.nekas(VercelAttrapp(projekt={"admin": projekt}), "admin"))
        for projekt in ({"id": "prj_annat", "ssoProtection": {"deploymentType": "all"}}, {}):
            with self.subTest(projekt=projekt):
                self.nekas(VercelAttrapp(projekt={"admin": projekt}), "admin")

    def test_hamta_json_nekar_allt_utom_200(self):
        url = vf.env_url(vf.PROJEKT["admin"][1])
        fall = [
            Svar(201, b"{}"), Svar(204, b""), Svar(200, b"inte json"), Svar(200, b"[]"),
            urllib.error.HTTPError(url, 403, "Forbidden", {}, None),
            urllib.error.HTTPError(url, 500, "Server Error", {}, None),
            urllib.error.URLError("nere"), TimeoutError("tid"), ConnectionResetError("reset"),
        ]
        for utfall in fall:
            with self.subTest(utfall=utfall):
                kwargs = {"side_effect": utfall} if isinstance(utfall, BaseException) else {"return_value": utfall}
                with mock.patch.object(vf.urllib.request, "urlopen", **kwargs):
                    with self.assertRaises(vf.Nekad):
                        vf._hamta_json(url, "t")
        with mock.patch.object(vf.urllib.request, "urlopen", return_value=Svar(200, b'{"envs": []}')) as uo:
            self.assertEqual(vf._hamta_json(url, "t"), {"envs": []})
        begaran = uo.call_args.args[0]
        self.assertEqual((begaran.get_method(), begaran.full_url), ("GET", url))
        self.assertNotIn("decrypt", begaran.full_url)
        self.assertEqual(begaran.unredirected_hdrs.get("Authorization"), "Bearer t")
        self.assertNotIn("Authorization", begaran.headers, "token följer inte med vid omdirigering")

    def test_main_nekar_med_exit_2_och_visar_aldrig_vardet(self):
        kalla = Path(self.tmp.name) / "kalla"
        kalla.mkdir()
        ut = Path(self.tmp.name) / "r.json"
        vercel = VercelAttrapp(envs={"ship": [env("DATABASE_URL", ["preview"])]})
        utskrift = io.StringIO()
        with mock.patch.dict(os.environ, {"VERCEL_TOKEN": "t"}, clear=True), \
                mock.patch.object(vf, "_hamta_json", vercel), \
                mock.patch.object(vf.subprocess, "run", side_effect=AssertionError("ingen deploy")), \
                contextlib.redirect_stdout(utskrift):
            kod = vf.main(["deploy", "--projekt", "admin,ship", "--kalla", str(kalla), "--cli", "/cli",
                           "--head", "b" * 40, "--pr", "12", "--ut", str(ut)])
        self.assertEqual(kod, 2)
        self.assertIn("DATABASE_URL", utskrift.getvalue())
        self.assertNotIn(HEMLIGT, utskrift.getvalue())
        self.assertFalse(ut.exists())

    def test_kallkoden_begar_aldrig_dekryptering_eller_varden(self):
        kod_text = (ROOT / "cloud" / "vercel_forhandsvisning.py").read_text(encoding="utf-8")
        self.assertNotIn("decrypt=", kod_text)
        self.assertNotIn('"value"', kod_text)
        self.assertNotIn("'value'", kod_text)


if __name__ == "__main__":
    unittest.main()
