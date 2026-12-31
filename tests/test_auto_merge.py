"""286: auto-merge inom mandat (#556, ombyggd efter #681). Varje villkor med ett positivt och ett negativt fall,
kvalitetskvittot ur CI, C-listan lika med AUTONOMI.md, revert-flödet och workflowet."""
import base64
import contextlib
import datetime
import importlib.util
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forkvakt  # noqa: E402

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / "scripts"))
spec = importlib.util.spec_from_file_location("auto_merge", REPO / "scripts" / "auto_merge.py")
am = importlib.util.module_from_spec(spec)
spec.loader.exec_module(am)
v = am.v

NU = datetime.datetime(2026, 11, 5, 20, 0, tzinfo=datetime.timezone.utc)
R = "a" * 40            # den granskade headen (ACK:en)
MERGE = "b" * 40
GREN = "zeus/s-11111111-42"
ORDER = "11111111-2222-4333-8444-555555555555"

GHA = {"slug": "github-actions", "id": 15368}
GRONA = [{"id": i + 1, "name": n, "status": "completed", "conclusion": "success", "app": GHA}
         for i, n in enumerate(am.OBLIGATORISKA + (am.kvalitet.ANALYS,))] + [
        {"id": 9, "name": "Vercel", "status": "completed", "conclusion": "neutral"}]


def kandidat(**kw):
    k = {"fraga": "f1", "pr_nummer": 551, "granskad_head": R, "order_id": ORDER,
         "bygg_leverantor": "deepseek", "granskare_leverantor": "openai", "hinder": None}
    k.update(kw)
    return k


def pr(**kw):
    d = {"number": 551, "merged": False, "state": "open", "draft": False, "mergeable": True,
         "mergeable_state": "clean", "node_id": "PR_1", "base": {"ref": "main"},
         "head": {"sha": R, "ref": GREN, "repo": {"full_name": v.REPO}}}
    head = kw.pop("head", {})
    d.update(kw)
    d["head"] = {**d["head"], **head}
    return d


class FakeGitHub:
    def __init__(self, p=None, checks=GRONA, filer=("docs/plan/x.md",), merge=(200, None), prs=None):
        self.p, self.checks, self.anrop = p or pr(), checks, []
        self.filer = [f if isinstance(f, dict) else {"filename": f} for f in filer]
        self.merge_svar = merge
        self.prs = prs or {}
        self.checks_per_sha = {}
        self.innehall = {}
        self.main_sha, self.jfr = "e" * 40, "ahead"
        self.main_datum = None   # committer-datum för main (v.ja_fore); None: saknas i svaret
        self.granskningar = {}
        # Paus vid röd natt: {"schedule": nattkörningar av Kontrakt på main (senaste först)}, eller (kod, svar) för
        # ett fel. Utan körningar har natten inte körts än: ingen paus.
        self.natt = {}
        self.ref = None   # svar på /git/ref/heads/main; None: grenen pekar på main_sha

    def get(self, path):
        self.anrop.append(("GET", path))
        if path == "/actions/workflows/kontrakt.yml/runs?event=schedule&branch=main&per_page=1":
            svar = self.natt.get("schedule", [])
            return svar if isinstance(svar, tuple) else (200, {"total_count": len(svar), "workflow_runs": svar[:1]})
        if path.startswith("/contents/"):
            fil, _, ref = path[len("/contents/"):].partition("?ref=")
            if fil not in self.innehall:
                return 404, {}
            return 200, {"type": "file", "encoding": "base64", "ref": ref,
                         "content": base64.b64encode(self.innehall[fil].encode()).decode()}
        if re.match(r"^/(issues|pulls)/\d+/(comments|reviews)\?", path):
            return 200, (self.granskningar.get(path.split("?")[0], []) if "page=1" in path else [])
        if "/files" in path:
            return 200, self.filer if "page=1" in path else []
        if path == "/git/ref/heads/main":
            if self.ref is not None:
                return self.ref
            return 200, {"ref": "refs/heads/main", "object": {"type": "commit", "sha": self.main_sha}}
        if path == "/commits/" + self.main_sha:
            if self.main_datum is None:
                return 200, {"sha": self.main_sha}
            return 200, {"sha": self.main_sha, "commit": {"committer": {"date": self.main_datum}}}
        if path.startswith("/compare/"):
            return 200, {"status": self.jfr}
        if path.startswith("/commits/"):
            sha = path.split("/")[2]
            return 200, {"check_runs": [dict(r, head_sha=r.get("head_sha", sha))
                                        for r in self.checks_per_sha.get(sha, self.checks)]}
        if path.startswith("/pulls/"):
            nr = int(path.split("/")[2])
            return 200, self.prs.get(nr, self.p)
        return 404, {}

    def call(self, method, path, body=None):
        self.anrop.append((method, path, body))
        if method == "PUT" and path.endswith("/merge"):
            code, svar = self.merge_svar
            return code, svar if svar is not None else {"merged": True, "sha": MERGE}
        if method == "POST" and path == "/pulls":
            return 201, {"number": 777}
        return 404, {}

    def graphql(self, query, variables):
        self.anrop.append(("GRAPHQL", variables))
        return 200, {}

    def puts(self):
        return [a for a in self.anrop if a[0] == "PUT"]


class FakeZeus:
    def __init__(self, besluta_fel=None, lage=None):
        self.anrop, self.besluta_fel = [], besluta_fel
        self._lage = lage if lage is not None else {"pa": True, "nodstopp": False, "pausad": False,
                                                    "bevaka": [], "beslutade": []}

    def lage(self):
        return self._lage

    def kandidater(self):
        return [kandidat()]

    def besluta(self, fraga, head, gren, kv, filer, motivering):
        self.anrop.append(("besluta", fraga, head, gren, motivering))
        self.kvalitet, self.filer = kv, filer
        if self.besluta_fel:
            raise RuntimeError(self.besluta_fel)
        return 41

    def atergang(self, a, orsak):
        self.anrop.append(("atergang", a, orsak))

    def mergad(self, a, sha):
        self.anrop.append(("mergad", a, sha))

    def sjalv_mergad(self, order, sha):
        self.anrop.append(("sjalv_mergad", order, sha))

    def verkstall(self, fraga, status, text):
        self.anrop.append(("verkstall", fraga, status, text))

    def main_ci(self, a, lage, revert_pr, text):
        self.anrop.append(("main_ci", a, lage, revert_pr, text))

    def verifierad_head(self, fraga, head):
        self.anrop.append(("verifierad_head", fraga, head))

    def gron_igen(self, a, sha):
        self.anrop.append(("gron_igen", a, sha))

    def namn(self):
        return [a[0] for a in self.anrop]


class GodkandGren:
    """Gren där provet alltid godtar headen (den granskade med main intagen)."""

    def __init__(self, avvisa=None):
        self.avvisa, self.uppdaterad = avvisa, []

    def hamta(self, nr, ref):
        return self.head, "e" * 40

    def verifiera(self, granskad, head, main):
        if self.avvisa:
            raise v.Avvikelse(self.avvisa)

    def uppdatera(self, nr, ref, granskad, head, main, repo=None):
        self.uppdaterad.append((nr, ref, granskad, head))
        return "c" * 40


def kor(p=None, k=None, gren=None, **kw):
    z = FakeZeus(besluta_fel=kw.pop("besluta_fel", None))
    innehall = kw.pop("innehall", {})
    gh = FakeGitHub(p, **kw)
    gh.innehall = innehall
    skriv = FakeGitHub(p, **kw)
    if gren is not None:
        gren.head = (p or pr())["head"]["sha"]
    ut = am.hantera(gh, skriv, z, k or kandidat(), gren)
    return gh, skriv, z, ut


class Grinden(unittest.TestCase):
    def test_alla_villkor_haller_mergas_med_exakt_head_och_loggas(self):
        gh, skriv, z, ut = kor()
        self.assertEqual(skriv.puts(), [("PUT", "/pulls/551/merge", {"merge_method": "squash", "sha": R})])
        self.assertEqual(gh.puts(), [], "mergen görs med appens nyckel, inte workflowets token")
        self.assertEqual(z.namn(), ["besluta", "mergad", "sjalv_mergad", "verkstall"])
        self.assertEqual(z.anrop[1], ("mergad", 41, MERGE))
        self.assertEqual(z.anrop[2], ("sjalv_mergad", ORDER, R))
        self.assertEqual(z.anrop[3][2], "verkstalld")
        self.assertIn("Zeus beslutade inom mandat (286)", z.anrop[3][3])
        self.assertIn("auto-mergad", ut)

    def test_c_listad_fil_mergas_aldrig(self):
        for f in (".github/workflows/kontrakt.yml", "CLAUDE.md", "docs/zeus/AUTONOMI.md",
                  "supabase/migrations/240_tak.sql", "cloud/sjalvvakt.py", "contracts/zeus/governance.v1.json"):
            gh, skriv, z, ut = kor(filer=("docs/plan/x.md", f))
            self.assertEqual(skriv.puts(), [], f)
            self.assertEqual(z.anrop, [], f)
            self.assertIn("BK-C", ut)

    def test_flytt_ut_ur_c_listan_mergas_inte(self):
        gh, skriv, z, ut = kor(filer=({"filename": "docs/plan/ny.md", "previous_filename": "docs/SAMARBETE.md"},))
        self.assertEqual(skriv.puts(), [])
        self.assertIn("docs/SAMARBETE.md", ut)

    def test_rod_eller_ofullstandig_ci_mergas_inte(self):
        roda = [dict(c) for c in GRONA]
        roda[0]["conclusion"] = "failure"
        gh, skriv, z, ut = kor(checks=roda)
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("röd", ut)
        # En obligatorisk kontroll saknas: väntar.
        gh, skriv, z, ut = kor(checks=GRONA[1:])
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("saknas", ut)
        # En annan kontroll än de obligatoriska är röd: väntar ändå inte grönt.
        gh, skriv, z, ut = kor(checks=GRONA + [{"id": 20, "name": "Annat", "status": "completed", "conclusion": "failure"}])
        self.assertEqual(skriv.puts(), [])
        # Körs fortfarande.
        korande = [dict(c) for c in GRONA]
        korande[1].update(status="in_progress", conclusion=None)
        gh, skriv, z, ut = kor(checks=korande)
        self.assertEqual(skriv.puts(), [])
        # En ny körning (högre id) som blev grön efter en röd räknas.
        omkord = GRONA + [{"id": 0, "name": am.OBLIGATORISKA[0], "status": "completed", "conclusion": "failure",
                           "app": GHA}]
        gh, skriv, z, ut = kor(checks=omkord)
        self.assertEqual(len(skriv.puts()), 1)

    def test_ci_provas_pa_exakt_head(self):
        gh, skriv, z, ut = kor()
        self.assertIn(("GET", "/commits/%s/check-runs?per_page=100&page=1" % R), gh.anrop)

    def test_saknad_ack_samma_leverantor_f36_och_nodstopp_ger_ingenting(self):
        for hinder in ("ingen granskning (ACK) är registrerad för frågan",
                       "granskaren (openai) är från samma leverantör som byggaren",
                       "skyddsregeln hemlighet (F36) slog till för ordern",
                       "nödstoppet är på",
                       "auto-merge är pausad: main blev röd efter PR #550 och ingen människa har kvitterat"):
            gh, skriv, z, ut = kor(k=kandidat(hinder=hinder))
            self.assertEqual((gh.anrop, skriv.anrop, z.anrop), ([], [], []), hinder)
            self.assertIn(hinder, ut)

    def test_databasen_nekar_beslutet_ingen_merge(self):
        gh, skriv, z, ut = kor(besluta_fel="databasen nekade auto-mergen (HTTP 400): zeus_spärr: samma leverantör")
        self.assertEqual(skriv.puts(), [])
        self.assertEqual(z.namn(), ["besluta"])
        self.assertIn("samma leverantör", ut)

    def test_draft_markeras_klar_och_mergas_inte_nu(self):
        gh, skriv, z, ut = kor(pr(draft=True))
        self.assertEqual(gh.anrop[-1], ("GRAPHQL", {"id": "PR_1"}))
        self.assertEqual((skriv.puts(), z.anrop), ([], []))

    def test_c_listan_provas_fore_draft(self):
        gh, skriv, z, ut = kor(pr(draft=True), filer=(".claude/settings.json",))
        self.assertFalse([a for a in gh.anrop if a[0] == "GRAPHQL"])

    def test_efter_main_uppdateras_grenen_och_grinden_vantar(self):
        gren = GodkandGren()
        gh, skriv, z, ut = kor(pr(mergeable_state="behind"), gren=gren)
        self.assertEqual(gren.uppdaterad, [(551, GREN, R, R)])
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("väntar på CI på den nya headen", ut)
        # Utan git-arbete: väntar, inget görs.
        gh, skriv, z, ut = kor(pr(mergeable_state="behind"))
        self.assertEqual((skriv.puts(), z.anrop), ([], []))

    def test_ny_head_godtas_bara_om_den_ar_den_granskade_med_main_intagen(self):
        ny = "d" * 40
        gh, skriv, z, ut = kor(pr(head={"sha": ny}), gren=GodkandGren())
        self.assertEqual(skriv.puts(), [("PUT", "/pulls/551/merge", {"merge_method": "squash", "sha": ny})])
        gh, skriv, z, ut = kor(pr(head={"sha": ny}), gren=GodkandGren(avvisa="andra ändringar i app.js"))
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("ändrad efter granskningen", ut)
        gh, skriv, z, ut = kor(pr(head={"sha": ny}))
        self.assertEqual(skriv.puts(), [])

    def test_inte_clean_eller_inte_mergeable_vantar(self):
        for p in (pr(mergeable_state="blocked"), pr(mergeable_state="unstable"), pr(mergeable=None)):
            gh, skriv, z, ut = kor(p)
            self.assertEqual((skriv.puts(), z.anrop), ([], []))

    def test_fork_annan_gren_annan_bas_eller_stangd_mergas_inte(self):
        for p in (pr(head={"repo": {"full_name": "nagon/Project-Zeus"}}), pr(head={"ref": "claude/x"}),
                  pr(base={"ref": "dev"}), pr(state="closed"), pr(merged=True)):
            gh, skriv, z, ut = kor(p)
            self.assertEqual((skriv.puts(), z.anrop), ([], []))

    def test_nekad_merge_aterstaller_fragan(self):
        gh, skriv, z, ut = kor(merge=(405, {"message": "Head branch was modified"}))
        self.assertEqual(z.namn(), ["besluta", "atergang"])
        self.assertIn("405", z.anrop[1][2])

    def test_kandidat_med_fel_form(self):
        gh, skriv, z, ut = kor(k=kandidat(granskad_head="inte-en-sha"))
        self.assertEqual((gh.anrop, z.anrop), ([], []))


MIG = REPO / "supabase" / "migrations"


def mig(namn):
    return (MIG / namn).read_text(encoding="utf-8")


class Migrationer(unittest.TestCase):
    """Varje migration är C i auto-mergen, också en som driftflödets klassare ger BK-A och en ändrad som redan är i
    drift. Kedjan auto-merge och drift går aldrig utan en människa."""

    def test_migration_ar_alltid_c(self):
        for poster in (({"filename": "supabase/migrations/240_prov.sql", "status": "added"},),
                       ({"filename": "supabase/migrations/004_approvals_index.sql", "status": "modified"},),
                       ({"filename": "supabase/migrations/STATUS.json", "status": "modified"},),
                       ({"filename": "docs/plan/x.md", "status": "renamed",
                         "previous_filename": "supabase/migrations/240_prov.sql"},)):
            gh, skriv, z, ut = kor(filer=poster)
            self.assertEqual((skriv.puts(), z.anrop), ([], []), poster)
            self.assertIn("BK-C", ut)
            self.assertFalse([a for a in gh.anrop if a[1].startswith("/contents/")], "innehållet läses inte ens")

    def test_auto_mergen_anvander_inte_klassaren(self):
        self.assertFalse(hasattr(am, "drift_klassa"))

    def test_drift_md_ar_c(self):
        self.assertTrue(am.c_listad("docs/zeus/DRIFT.md"))


def kod_med_hemligheter():
    """Filerna som körs i en workflow med hemligheter: run:-raderna (python, node, sh) och deras Python-importer,
    rekursivt inom repot."""
    import ast
    wfdir = REPO / ".github" / "workflows"
    start = set()
    for wf in sorted(wfdir.glob("*.y*ml")):
        text = wf.read_text(encoding="utf-8")
        if "secrets." not in text:
            continue
        start.add(str(wf.relative_to(REPO)))
        for m in re.finditer(r"\b(?:python3?|node|sh|bash)(?:\s+-(?!m\b)[A-Za-z]+)*\s+(-m\s+)?([A-Za-z0-9_./-]+)((?:\s+[A-Za-z0-9_./-]+)*)", text):
            mod, arg, rest = m.group(1), m.group(2), m.group(3).split()
            if mod:
                if arg == "unittest":
                    kandidater = [a for a in rest if not a.startswith("-")]
                elif arg == "pip":
                    continue
                else:
                    kandidater = [arg]
                for k in kandidater:
                    if (REPO / k).is_dir():
                        # unittest discover -s <katalog>: allt under katalogen körs (zeus-privat-prov).
                        start |= {str(x.relative_to(REPO)) for x in (REPO / k).rglob("*.py")}
                        start.add(k.rstrip("/") + "/__init__.py")
                        continue
                    f = k.replace(".", "/") + ".py"
                    if (REPO / f).is_file():
                        start.add(f)
            elif (REPO / arg).is_file():
                start.add(arg)
    alla, ko = set(), [f for f in start if f.endswith(".py")]
    alla |= start
    while ko:
        f = ko.pop()
        try:
            trad = ast.parse((REPO / f).read_text(encoding="utf-8"))
        except (OSError, SyntaxError):
            continue
        mapp = (REPO / f).parent
        for nod in ast.walk(trad):
            namn = []
            if isinstance(nod, ast.Import):
                namn = [a.name for a in nod.names]
            elif isinstance(nod, ast.ImportFrom) and nod.module:
                namn = [nod.module] + [nod.module + "." + a.name for a in nod.names]
            for n in namn:
                for bas in (REPO, mapp):
                    kand = bas / (n.replace(".", "/") + ".py")
                    if kand.is_file():
                        rel = str(kand.relative_to(REPO))
                        if rel not in alla:
                            alla.add(rel)
                            ko.append(rel)
    # Ett paket som importeras (python -m unittest tests.x, import cloud.y) kör sin __init__.py först, också en
    # som läggs till senare (granskningen av #1532 på 410a898). Därför räknas __init__.py i varje katalog ovanför
    # en körd modul, oavsett om filen finns i dag.
    for f in list(alla):
        if f.endswith(".py"):
            for mapp in Path(f).parents:
                if str(mapp) != ".":
                    alla.add(str(mapp / "__init__.py"))
    return alla


def sfil(patch, namn="sites-admin/v3/src/js/50-ny.js", status="modified"):
    return {"filename": namn, "status": status, "patch": patch}


class SitesAdmin(unittest.TestCase):
    """Kommandobryggan körs med Tobias session: hela sites-admin/ är C. Klientproven är BK-A bara ensamma."""

    OMVAGAR = {
        "svaraBeslut på hela kön": "+for(const r of rader) svaraBeslut(k(r.id),'ja');",
        "styrAnrop med skyddat namn": "+await styrAnrop('zeus_installning_satt',{p_nyckel:'nodstopp'});",
        "sammansatt namn": "+await sb.rpc('zeus'+'_automerge_kvittera',{p_id:1});",
        "sb[m]": "+await sb[m](n,{});",
        "utvSkriv via hjälpfunktion": "+await utvSkriv(namn,args);",
    }

    def test_omvagar_via_hjalpfunktioner_ar_c(self):
        for etikett, rad in self.OMVAGAR.items():
            f = sfil("@@ -1 +1 @@\n" + rad + "\n")
            self.assertTrue(am.fil_orsak(f), etikett)
            gh, skriv, z, ut = kor(filer=(f,))
            self.assertEqual((skriv.puts(), z.anrop), ([], []), etikett)
            self.assertIn("BK-C", ut)

    def test_hela_sites_admin_ar_c(self):
        for namn in ("sites-admin/src/js/03-overview.js", "sites-admin/v3/src/css/a.css", "sites-admin/build.mjs",
                     "sites-admin/index.html", "sites-admin/v3/index.html", "sites-admin/README.md",
                     "sites-admin/dashboard-contracts.js"):
            self.assertTrue(am.fil_orsak(sfil("+const a=1;\n", namn)), namn)
        self.assertFalse(hasattr(am, "sites_orsak"), "tillåtlistan för diffen är borttagen")

    PROV = ({"filename": "sites-admin/test-beslut.cjs", "status": "modified"},
            {"filename": "sites-admin/tests/kort.test.mjs", "status": "added"})

    def undantag_pa(self):
        orig = am.KLIENTPROV_UNDANTAG
        am.KLIENTPROV_UNDANTAG = True
        self.addCleanup(setattr, am, "KLIENTPROV_UNDANTAG", orig)

    def kor_prov(self, lagen, truncated=False):
        z = FakeZeus()
        gh, skriv = FakeGitHub(filer=self.PROV), FakeGitHub(filer=self.PROV)
        orig = gh.get

        def get(path):
            if path.startswith("/git/trees/"):
                gh.anrop.append(("GET", path))
                return 200, {"truncated": truncated, "tree": [{"path": p, "mode": m} for p, m in lagen.items()]}
            return orig(path)
        gh.get = get
        return gh, skriv, z, am.hantera(gh, skriv, z, kandidat(), None)

    def test_undantaget_for_klientprov_ar_avstangt(self):
        """P3-2: även efter ägarbeställd Qodo-borttagning (#747) förblir klientprov C."""
        self.assertIs(am.KLIENTPROV_UNDANTAG, False)
        gh, skriv, z, ut = kor(filer=self.PROV)
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("undantaget för klientproven är avstängt", ut)
        self.assertFalse((REPO / ".github" / "workflows" / "zeus-qodo-tester.yml").exists(),
                         "Qodo-workflowen är borttagen enligt #747; klientundantaget förblir avstängt")
        kod = (REPO / "scripts" / "auto_merge.py").read_text(encoding="utf-8")
        self.assertIn("undantaget för klientproven är avstängt", kod)

    def test_klientprov_ensamma_som_vanliga_filer_ar_bk_a_nar_undantaget_ar_pa(self):
        self.undantag_pa()
        lagen = {"sites-admin/test-beslut.cjs": "100644", "sites-admin/tests/kort.test.mjs": "100644"}
        gh, skriv, z, ut = self.kor_prov(lagen)
        self.assertEqual(len(skriv.puts()), 1, ut)
        self.assertIn(("GET", "/git/trees/%s?recursive=1" % R), gh.anrop, "läget läses på exakt head")

    def test_symlank_eller_annat_lage_ar_c(self):
        """P3-3: ett klientprov är BK-A bara med läget 100644."""
        self.undantag_pa()
        for lage in ("120000", "100755", "160000", None):
            lagen = {"sites-admin/test-beslut.cjs": lage, "sites-admin/tests/kort.test.mjs": "100644"}
            gh, skriv, z, ut = self.kor_prov({k: v_ for k, v_ in lagen.items() if v_})
            self.assertEqual((skriv.puts(), z.anrop), ([], []), lage)
            self.assertIn("inte en vanlig fil", ut)
        gh, skriv, z, ut = self.kor_prov({"sites-admin/test-beslut.cjs": "100644",
                                          "sites-admin/tests/kort.test.mjs": "100644"}, truncated=True)
        self.assertEqual(skriv.puts(), [], "ett trunkerat träd ger C")

    def test_klientprov_med_annan_fil_ar_c(self):
        self.undantag_pa()
        for annan in ("docs/plan/x.md", "sites-admin/src/js/a.js"):
            gh, skriv, z, ut = kor(filer=({"filename": "sites-admin/test-beslut.cjs", "status": "modified"},
                                          {"filename": annan, "status": "modified"}))
            self.assertEqual((skriv.puts(), z.anrop), ([], []), annan)
            self.assertIn("BK-C", ut)

    def test_klientprov_som_flyttas_eller_tas_bort_ar_c(self):
        self.undantag_pa()
        for f in ({"filename": "sites-admin/test-beslut.cjs", "status": "removed"},
                  {"filename": "sites-admin/test-ny.cjs", "status": "renamed", "previous_filename": "sites-admin/build.mjs"},
                  {"filename": "sites-admin/test-x.mjs", "status": "added"},
                  {"filename": "sites-admin/tests/x.test.cjs", "status": "added"}):
            self.assertTrue(am.fil_orsak(dict(f, mode="100644"), True), f)


class Skarpning(unittest.TestCase):
    """NACK P2 och P3 i grinden."""

    def test_obligatorisk_kontroll_fran_annan_app_raknas_inte(self):
        falska = [dict(c, app={"slug": "ond-app"}) for c in GRONA]
        gh, skriv, z, ut = kor(checks=falska)
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("saknas", ut)
        # En röd körning från en annan app med samma namn räknas som röd.
        gh, skriv, z, ut = kor(checks=GRONA + [{"id": 50, "name": am.OBLIGATORISKA[0], "status": "completed",
                                                "conclusion": "failure", "app": {"slug": "ond-app"}}])
        self.assertEqual(skriv.puts(), [])
        self.assertIn("röd", ut)

    def test_grenen_ska_hora_till_ordern(self):
        gh, skriv, z, ut = kor(pr(head={"ref": "zeus/s-22222222-42"}))
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("hör inte till ordern", ut)
        gh, skriv, z, ut = kor()
        self.assertEqual(z.anrop[0][3], GREN, "grenen skickas till databasen")

    def test_verifierad_head_registreras_fore_beslutet(self):
        ny = "d" * 40
        gh, skriv, z, ut = kor(pr(head={"sha": ny}), gren=GodkandGren())
        self.assertEqual(z.namn()[:2], ["verifierad_head", "besluta"])
        self.assertEqual(z.anrop[0], ("verifierad_head", "f1", ny))
        gh, skriv, z, ut = kor()
        self.assertNotIn("verifierad_head", z.namn())

    def test_pr_las_igen_fore_atergang(self):
        # GitHub svarar fel men PR:en är mergad: mergen rapporteras, ingen återgång.
        z, gh = FakeZeus(), FakeGitHub(merge=(502, {"message": "Bad gateway"}))
        skriv = FakeGitHub(merge=(502, {"message": "Bad gateway"}))
        laser = iter([pr(), pr(merged=True, state="closed", merge_commit_sha=MERGE,
                               merged_at="2026-11-11T14:00:00Z")])
        gh.get = lambda path, _g=gh.get: (200, next(laser)) if path == "/pulls/551" else _g(path)
        ut = am.hantera(gh, skriv, z, kandidat(), None)
        self.assertEqual(z.namn(), ["besluta", "mergad", "sjalv_mergad", "verkstall"])
        self.assertTrue(ut.startswith(am.MERGAD))
        # PR:en går inte att läsa igen: beslutet står kvar (stada tar det nästa körning).
        z, gh = FakeZeus(), FakeGitHub()
        skriv = FakeGitHub(merge=(502, {}))
        laser = iter([(200, pr()), (500, {})])
        gh.get = lambda path, _g=gh.get: next(laser) if path == "/pulls/551" else _g(path)
        ut = am.hantera(gh, skriv, z, kandidat(), None)
        self.assertEqual(z.namn(), ["besluta"])
        self.assertIn("okänt", ut)

    def test_en_merge_per_korning(self):
        z = FakeZeus()
        z.kandidater = lambda: [kandidat(), kandidat(fraga="f2", pr_nummer=552)]
        gh, skriv = FakeGitHub(), FakeGitHub()
        self.assertEqual(am.kor(gh, skriv, z, None, NU), 0)
        self.assertEqual(len(skriv.puts()), 1)
        self.assertEqual(z.namn().count("besluta"), 1)

    def test_pausen_havs_bara_nar_main_ar_gron_igen_efter_mergen(self):
        lage = {"bevaka": [], "pausade": [{"id": 41, "pr_nummer": 551, "merge_sha": MERGE, "gron_igen": False}]}
        gh, z = FakeGitHub(), FakeZeus()
        am.bevaka(gh, gh, z, None, lage, NU)
        self.assertEqual(z.anrop, [("gron_igen", 41, "e" * 40)])
        for andra in ({"main_sha": MERGE}, {"jfr": "identical"}, {"jfr": "behind"}, {"checks": []}):
            gh, z = FakeGitHub(), FakeZeus()
            for k_, v_ in andra.items():
                setattr(gh, k_, v_)
            am.bevaka(gh, gh, z, None, lage, NU)
            self.assertEqual(z.anrop, [], andra)

    def test_texten_till_fragan_ar_en_rad_och_kort(self):
        t = am.enrad("rad 1\nrad 2\r\n\trad 3 " + "x" * 5000)
        self.assertNotIn("\n", t)
        self.assertLessEqual(len(t), 300)
        self.assertTrue(t.startswith("rad 1 rad 2 rad 3"))


class CLista(unittest.TestCase):
    def test_c_listan_ar_lika_med_autonomi(self):
        text = (REPO / am.AUTONOMI).read_text(encoding="utf-8")
        avsnitt = re.search(r"\*\*C-listan\.\*\*(.*?)\n### BK-B", text, re.S)
        self.assertIsNotNone(avsnitt, "C-listan saknas i AUTONOMI.md")
        stigar = {t for t in re.findall(r"`([^`]+)`", avsnitt.group(1))
                  if re.fullmatch(r"[\w./-]+(/|\.(md|py|yml|yaml|json|sql|txt))", t)}
        self.assertEqual(stigar, set(am.C_FRAN_AUTONOMI),
                         "C-listan i AUTONOMI.md och scripts/auto_merge.py C_FRAN_AUTONOMI har glidit isär")
        for s in stigar:
            self.assertTrue(am.c_listad(s if not s.endswith("/") else s + "x.txt"), s)

    def test_dokumentets_ovriga_poster_tacks(self):
        text = (REPO / am.AUTONOMI).read_text(encoding="utf-8")
        avsnitt = re.search(r"\*\*C-listan\.\*\*(.*?)\n### BK-B", text, re.S).group(1)
        # Migrationer om tak, F36, nödstopp, 057, 059, RLS, larmen (217): alla migrationer är C-listade.
        for ord_ in ("057", "059", "217", "F36", "nödstoppet", "RLS"):
            self.assertIn(ord_, avsnitt)
        for f in ("supabase/migrations/057_bygggodkannande.sql", "supabase/migrations/059_projekt_start.sql",
                  "supabase/migrations/217_larm_utanfor_flodet.sql", "supabase/migrations/236_auto_merge.sql",
                  "supabase/migrations/999_ny_rls.sql"):
            self.assertTrue(am.c_listad(f), f)
        self.assertIn("hemligheter och nycklar", avsnitt)
        for f in (".env", "cloud/.env.prod", "nycklar/zeus.pem", "cloud/hemlig_nyckel.py", "cloud/secret_store.py",
                  "requirements-cloud.txt"):
            self.assertTrue(am.c_listad(f), f)

    def test_tillatna_filer(self):
        for f in ("docs/plan/SJALVBYGGE.md", "tests/test_x.py", "docs/zeus/annat.md"):
            self.assertIsNone(am.c_listad(f), f)

    def test_skiftlage_och_konstiga_sokvagar(self):
        for f in ("claude.md", ".GitHub/Workflows/x.yml", "Docs/Zeus/autonomi.md", "a/../CLAUDE.md", "a\\b", ""):
            self.assertTrue(am.c_listad(f), f)

    def test_icke_kanoniska_sokvagar_nekas(self):
        for f in ("./docs/x.md", "docs//x.md", "/docs/x.md", "docs/x.md/", " docs/x.md", "docs/x.md ", "docs/./x.md",
                  "docs/../docs/x.md", "docs/x\tmd", "docs/x\x7fmd", None, 5):
            self.assertFalse(am.kanonisk(f), repr(f))
            self.assertTrue(am.c_listad(f), repr(f))
            self.assertTrue(am.fil_orsak({"filename": f, "status": "added"}), repr(f))
        self.assertTrue(am.fil_orsak({"filename": "docs/x.md", "status": "renamed", "previous_filename": "docs//y.md"}))
        self.assertIsNone(am.fil_orsak({"filename": "docs/x.md", "status": "added"}))

    def test_all_kod_som_kors_med_hemligheter_ar_c_listad(self):
        """NACK P1-1: varje fil som en workflow med hemligheter kör (run:-rader) och allt den importerar."""
        filer = kod_med_hemligheter()
        self.assertIn("scripts/auto_merge.py", filer)
        self.assertIn("cloud/projektbygge.py", filer)
        saknas = sorted(f for f in filer if not am.c_listad(f))
        self.assertEqual(saknas, [], "kod som körs med hemligheter saknas i C-listan")
        for f in (".github/CODEOWNERS", ".github/actions/x/action.yml", "cloud/package-lock.json",
                  "cloud/forbedomning.py", "cloud/v172_dispatch.py", "scripts/zeus_drift.py"):
            self.assertTrue(am.c_listad(f), f)

    def test_grinden_och_dess_prov_ar_c_listade(self):
        for f in ("scripts/auto_merge.py", "tests/test_auto_merge.py", "tests/test_agarbeslut.py",
                  "cloud/test_workflow_secret_boundary.py", "cloud/projektpr.py", "cloud/skydd.py"):
            self.assertTrue(am.c_listad(f), f)

    def test_obligatoriska_ar_jobben_i_kontrakt(self):
        wf = (REPO / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8")
        jobb = re.findall(r"^  [a-z_-]+:\n    name: (.+)$", wf, re.M)
        # Databaskedjans hjälpjobb (snabbspåret och matrisens delar) är inte obligatoriska: jobbet databas samlar dem
        # under det obligatoriska namnet (tests/test_ci_databas_behovs.py, Workflow).
        hjalp = {"Databaskedjan, snabbspår", "Databaskedjan, grund", "Databaskedjan, del ${{ matrix.del }}"}
        self.assertEqual(len(jobb), len(am.OBLIGATORISKA) + len(hjalp))
        self.assertEqual(set(jobb) - hjalp, set(am.OBLIGATORISKA))
        self.assertTrue(hjalp <= set(jobb))


class EfterMerge(unittest.TestCase):
    def lage(self, minuter=10):
        return {"pa": True, "nodstopp": False, "pausad": False, "beslutade": [],
                "bevaka": [{"id": 41, "pr_nummer": 551, "merge_sha": MERGE,
                            "mergad_at": (NU - datetime.timedelta(minutes=minuter)).isoformat()}]}

    def test_gron_main(self):
        gh, z = FakeGitHub(), FakeZeus()
        am.bevaka(gh, gh, z, None, self.lage(), NU)
        self.assertEqual(z.anrop, [("main_ci", 41, "gron", None, "")])

    def test_rod_main_ger_revert_pr_och_paus(self):
        roda = [dict(c) for c in GRONA]
        roda[2]["conclusion"] = "failure"
        gh, z = FakeGitHub(checks=roda), FakeZeus()
        skapade = []
        orig = am.skapa_revert
        am.skapa_revert = lambda gren, skriv, nr, sha: skapade.append((nr, sha)) or 777
        try:
            ut = am.bevaka(gh, gh, z, object(), self.lage(), NU)
        finally:
            am.skapa_revert = orig
        self.assertEqual(skapade, [(551, MERGE)])
        self.assertEqual(z.anrop[0][:4], ("main_ci", 41, "rod", 777))
        self.assertIn("pausad", ut[0])

    def test_revert_som_inte_gar_ger_paus_utan_pr(self):
        roda = [dict(c) for c in GRONA]
        roda[0]["conclusion"] = "failure"
        gh, z = FakeGitHub(checks=roda), FakeZeus()
        orig = am.skapa_revert

        def fel(*a):
            raise v.Avvikelse("återställningen krockar med senare ändringar på main")
        am.skapa_revert = fel
        try:
            am.bevaka(gh, gh, z, object(), self.lage(), NU)
        finally:
            am.skapa_revert = orig
        self.assertEqual(z.anrop[0][:4], ("main_ci", 41, "rod", None))
        self.assertIn("krockar", z.anrop[0][4])

    def test_rod_kontroll_som_inte_ar_obligatorisk_ger_inte_revert(self):
        gh = FakeGitHub(checks=GRONA + [{"id": 30, "name": "rapportera", "status": "completed", "conclusion": "failure"}])
        z = FakeZeus()
        am.bevaka(gh, gh, z, None, self.lage(), NU)
        self.assertEqual(z.anrop, [("main_ci", 41, "gron", None, "")])

    def test_ingen_ci_pa_main_pausar_efter_tva_timmar(self):
        gh, z = FakeGitHub(checks=[]), FakeZeus()
        am.bevaka(gh, gh, z, None, self.lage(30), NU)
        self.assertEqual(z.anrop, [])
        # Databasdelen får 180 minuter (2026-12-08): 190 minuter utan CI är ingen paus, 196 är det.
        am.bevaka(gh, gh, z, None, self.lage(190), NU)
        self.assertEqual(z.anrop, [])
        am.bevaka(gh, gh, z, None, self.lage(196), NU)
        self.assertEqual(z.anrop[0][:4], ("main_ci", 41, "saknas", None))

    def test_avbrutet_beslut_rapporteras_eller_atergar(self):
        b = {"id": 42, "pr_nummer": 551, "fraga": "f1", "order_id": ORDER, "granskad_head": R, "head_sha": R}
        lage = {"beslutade": [b], "bevaka": []}
        gh, z = FakeGitHub(pr(merged=True, state="closed", merge_commit_sha=MERGE,
                              merged_at="2026-11-11T14:00:00Z")), FakeZeus()
        am.stada(gh, z, lage)
        self.assertEqual(z.namn(), ["mergad", "sjalv_mergad", "verkstall"])
        gh, z = FakeGitHub(pr()), FakeZeus()
        am.stada(gh, z, lage)
        self.assertEqual(z.namn(), ["atergang"])

    def test_annan_eller_ofullstandig_mergeidentitet_ger_inget_kvitto(self):
        mutations = ({"head": {"sha": "c" * 40}},
                     {"head": {"repo": {"full_name": "annan/repo"}}},
                     {"number": 999}, {"base": {"ref": "annan"}},
                     {"merged_at": None}, {"merged_at": "ogiltig"},
                     {"merge_commit_sha": "ogiltig"})
        for mutation in mutations:
            with self.subTest(mutation=mutation):
                actual = pr(merged=True, state="closed", merge_commit_sha=MERGE,
                            merged_at="2026-11-11T14:00:00Z", **{
                                k: v for k, v in mutation.items() if k not in ("merged_at", "merge_commit_sha")})
                actual.update({k: v for k, v in mutation.items() if k in ("merged_at", "merge_commit_sha")})
                b = dict(kandidat(), id=42, head_sha=R)
                z, gh = FakeZeus(), FakeGitHub(actual)
                result = am.stada(gh, z, {"beslutade": [b]})
                self.assertEqual(z.anrop, [], result)
                self.assertIn("avvikande mergeidentitet", result[0])
                # Samma skydd även när PUT misslyckades och PR:en läses igen.
                z, gh = FakeZeus(), FakeGitHub()
                laser = iter([pr(), actual])
                original = gh.get
                gh.get = lambda path: (200, next(laser)) if path == "/pulls/551" else original(path)
                result = am.hantera(gh, FakeGitHub(merge=(502, {})), z, kandidat(), None)
                self.assertEqual(z.namn(), ["besluta"], result)
                self.assertIn("avvikande mergeidentitet", result)

    def test_fore_236_gors_ingenting(self):
        z = FakeZeus(lage=None)
        z._lage = None
        gh = FakeGitHub()
        self.assertEqual(am.kor(gh, gh, z, None, NU), 0)
        self.assertEqual((gh.anrop, z.anrop), ([], []))

    def test_kor_hela_vagen(self):
        gh, z = FakeGitHub(), FakeZeus()
        skriv = FakeGitHub()
        self.assertEqual(am.kor(gh, skriv, z, None, NU), 0)
        self.assertEqual(len(skriv.puts()), 1)


def _git(cwd, *args):
    env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t",
               GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
    return subprocess.run(["git", *args], cwd=cwd, env=env, check=True, capture_output=True, text=True).stdout.strip()


@unittest.skipUnless(shutil.which("git"), "git krävs")
class Revert(unittest.TestCase):
    """Revert-PR:en är en ny commit ovanpå main på en ny gren; main och historiken rörs aldrig."""

    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="zeus-test-revert-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.origin = os.path.join(self.tmp, "origin.git")
        dev = os.path.join(self.tmp, "dev")
        work = os.path.join(self.tmp, "work")
        _git(self.tmp, "init", "--bare", "-q", "-b", "main", self.origin)
        _git(self.tmp, "clone", "-q", self.origin, dev)
        _git(dev, "checkout", "-q", "-b", "main")
        Path(dev, "a.txt").write_text("1\n", encoding="utf-8")
        _git(dev, "add", "-A")
        _git(dev, "commit", "-q", "-m", "start")
        Path(dev, "a.txt").write_text("2\n", encoding="utf-8")
        _git(dev, "commit", "-q", "-am", "squash av #551")
        self.merge = _git(dev, "rev-parse", "HEAD")
        Path(dev, "b.txt").write_text("b\n", encoding="utf-8")
        _git(dev, "add", "-A")
        _git(dev, "commit", "-q", "-m", "senare på main")
        self.main = _git(dev, "rev-parse", "HEAD")
        _git(dev, "push", "-q", "origin", "main")
        _git(self.tmp, "clone", "-q", self.origin, work)
        self.dev = dev
        self.gren = v.Gren(work, self.origin)

    def test_revert_pr_ar_en_ny_commit_ovanpa_main(self):
        skriv = FakeGitHub()
        nr = am.skapa_revert(self.gren, skriv, 551, self.merge)
        self.assertEqual(nr, 777)
        gren = "zeus/revert-551-" + self.merge[:8]
        ny = _git(self.origin, "rev-parse", "refs/heads/" + gren)
        self.assertEqual(_git(self.origin, "rev-parse", "%s^" % ny), self.main)
        self.assertEqual(_git(self.origin, "rev-parse", "refs/heads/main"), self.main, "main rördes")
        self.assertEqual(_git(self.origin, "show", "%s:a.txt" % ny), "1")
        self.assertEqual(_git(self.origin, "show", "%s:b.txt" % ny), "b")
        post = [a for a in skriv.anrop if a[0] == "POST"][0]
        self.assertEqual((post[2]["head"], post[2]["base"]), (gren, "main"))
        # En gren som redan finns rörs aldrig.
        with self.assertRaises(v.Avvikelse):
            am.skapa_revert(self.gren, skriv, 551, self.merge)

    def test_revert_med_konflikt_ger_avvikelse_och_ingen_push(self):
        Path(self.dev, "a.txt").write_text("3\n", encoding="utf-8")
        _git(self.dev, "commit", "-q", "-am", "ändrar samma rad")
        _git(self.dev, "push", "-q", "origin", "main")
        with self.assertRaises(v.Avvikelse):
            am.skapa_revert(self.gren, FakeGitHub(), 551, self.merge)
        self.assertEqual(_git(self.origin, "branch", "--list", "zeus/revert-*"), "")

    def test_sha_som_inte_finns_pa_main(self):
        with self.assertRaises(v.Avvikelse):
            am.skapa_revert(self.gren, FakeGitHub(), 551, "f" * 40)


class Workflow(unittest.TestCase):
    def setUp(self):
        self.wf = (REPO / ".github" / "workflows" / "zeus-agarbeslut.yml").read_text(encoding="utf-8")

    def test_schema_utlosare_och_ratt_ordning(self):
        self.assertIn("- cron: '*/10 * * * *'", self.wf)
        # Actions-kostnad punkt 6 (Tobias ja 2026-11-17): check_suite är borttagen som trigger.
        self.assertNotIn("check_suite", self.wf.split("permissions:")[0].split("\non:")[1])
        self.assertIn("workflows: ['Kontrakt']", self.wf)
        auto = self.wf.index("python3 scripts/auto_merge.py")
        verk = self.wf.index("python3 scripts/agarbeslut_verkstall.py")
        self.assertLess(auto, verk)
        self.assertIn("if: ${{ !cancelled() }}", self.wf[auto:verk])

    def test_minimala_rattigheter_och_concurrency(self):
        perms = re.search(r"^permissions:\n((?:  .*\n)+)", self.wf, re.M).group(1)
        self.assertEqual(perms, "  contents: write\n  pull-requests: write\n  checks: read\n  actions: read\n")
        self.assertRegex(self.wf, r"concurrency:\n  group: zeus-agarbeslut-2\n  cancel-in-progress: false")
        self.assertIn(forkvakt.villkor("github.ref == 'refs/heads/main'"), self.wf)
        self.assertIn("persist-credentials: false", self.wf)
        self.assertNotIn("pull_request_target", forkvakt.utan_vakt(self.wf))


class Kvalitet(unittest.TestCase):
    """#681: kvalitetskvittot byggs ur CI på exakt head; ett AI-utlåtande är aldrig kvalitetsbevis."""

    def kor_med(self, granskningar=None, **kw):
        z = FakeZeus()
        gh, skriv = FakeGitHub(**kw), FakeGitHub(**kw)
        gh.granskningar = granskningar or {}
        ut = am.hantera(gh, skriv, z, kandidat(), None)
        return skriv, z, ut

    def test_kvittot_och_filerna_gar_till_databasen(self):
        skriv, z, ut = self.kor_med()
        self.assertEqual(len(skriv.puts()), 1, ut)
        self.assertEqual((z.kvalitet["head_sha"], z.kvalitet["riskklass"], z.kvalitet["policy_version"]),
                         (R, "lag", "681-v1"))
        self.assertIs(z.kvalitet["blockerande_fynd"], False)
        self.assertEqual(z.filer, ["docs/plan/x.md"])
        self.assertNotIn("ACK", z.anrop[0][4])

    def test_inget_ai_svar_ar_inget_hinder(self):
        skriv, z, ut = self.kor_med(granskningar={})
        self.assertEqual(len(skriv.puts()), 1, ut)

    def test_blockerande_granskningsfynd_ger_ingen_merge(self):
        for path, post in (("/pulls/551/reviews", {"id": 1, "state": "CHANGES_REQUESTED", "commit_id": R, "body": ""}),
                           ("/pulls/551/reviews", {"id": 2, "state": "COMMENTED", "commit_id": R,
                                                   "body": "severity: high"}),
                           ("/pulls/551/comments", {"id": 3, "pull_request_review_id": 9, "body": "[P1] fel"})):
            skriv, z, ut = self.kor_med(granskningar={path: [post]})
            self.assertEqual((skriv.puts(), z.anrop), ([], []), (path, ut))
            self.assertIn("kvalitetskvittot", ut)

    def test_kod_utan_kvalitetsanalys_mergas_inte(self):
        utan_analys = [r for r in GRONA if r["name"] != am.kvalitet.ANALYS]
        skriv, z, ut = self.kor_med(filer=("tests/test_x.py",), checks=utan_analys)
        self.assertEqual((skriv.puts(), z.anrop), ([], []), ut)
        self.assertIn("risk medel", ut)

    def test_kontroller_fran_annan_app_racknas_inte(self):
        annan = [dict(r, app={"slug": "github-actions", "id": 1}) if r["name"] in am.OBLIGATORISKA else r
                 for r in GRONA]
        skriv, z, ut = self.kor_med(checks=annan)
        self.assertEqual(skriv.puts(), [], ut)


VANLIG_WF = """name: Lint
on:
  pull_request:
permissions:
  contents: read
jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262
        with:
          persist-credentials: false
      - run: python3 -m pyflakes cloud/
"""
WF = ".github/workflows/zeus-lint.yml"


def wf(namn=WF, status="modified", patch="@@ -1 +1 @@\n-# a\n+# b", **extra):
    return dict({"filename": namn, "status": status, "patch": patch}, **extra)


class WorkflowUndantag(unittest.TestCase):
    """#35: undantaget för workflows (Tobias 2026-11-16) gäller Claudes merge enligt AUTONOMI.md och SAMARBETE.md.
    I auto-mergen av självbyggda PR:er är det av (WORKFLOW_UNDANTAG_ZEUS); påslaget följer det merge_vakt."""

    def setUp(self):
        self.av = am.WORKFLOW_UNDANTAG_ZEUS
        self.addCleanup(setattr, am, "WORKFLOW_UNDANTAG_ZEUS", self.av)

    def test_undantaget_ar_av_for_sjalvbygget(self):
        self.assertIs(am.WORKFLOW_UNDANTAG_ZEUS, False)
        self.assertIn("gäller Claude", am.fil_orsak(wf(), innehall={WF: VANLIG_WF}))
        gh, skriv, z, ut = kor(filer=(wf(),), innehall={WF: VANLIG_WF})
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn("BK-C", ut)
        self.assertFalse([a for a in gh.anrop if a[1].startswith("/contents/")], "innehållet läses inte ens")

    @unittest.skipIf(am.merge_vakt.yaml is None, "PyYAML saknas: varje workflow är C")
    def test_vanlig_workflow_ar_a_nar_undantaget_ar_pa(self):
        am.WORKFLOW_UNDANTAG_ZEUS = True
        self.assertIsNone(am.fil_orsak(wf(), innehall={WF: VANLIG_WF}))
        self.assertIsNone(am.fil_orsak(wf(status="added", patch="@@ -0,0 +1 @@\n+x"), innehall={WF: VANLIG_WF}))

    def test_varje_grindworkflow_ar_c(self):
        for on in (False, True):
            am.WORKFLOW_UNDANTAG_ZEUS = on
            for stam in ("zeus-drift-godkand", "zeus-merge-vakt", "zeus-agarbeslut", "zeus-aterstall",
                         "kontrakt", "zeus-quality"):
                namn = ".github/workflows/%s.yml" % stam
                with self.subTest(on=on, namn=namn):
                    self.assertIsNotNone(am.fil_orsak(wf(namn), innehall={namn: VANLIG_WF}))
                    self.assertTrue(am.c_listad(namn))

    def test_hemligheter_och_pull_request_target_ar_c(self):
        am.WORKFLOW_UNDANTAG_ZEUS = True
        for text in (VANLIG_WF + "        env:\n          K: ${{ secrets.ZEUS_KEY }}\n",
                     VANLIG_WF.replace("pull_request:", "pull_request_target:"),
                     VANLIG_WF.replace("contents: read", "contents: write"),
                     VANLIG_WF.replace("    runs-on:", "    environment: zeus-drift\n    runs-on:"),
                     VANLIG_WF.replace("permissions:\n  contents: read\n", "")):
            with self.subTest(text=text):
                self.assertIsNotNone(am.fil_orsak(wf(), innehall={WF: text}))
        # Ett namn som självbyggets spärr nekar (*token*) är C också när innehållet håller.
        namn = ".github/workflows/zeus-token-lint.yml"
        self.assertIsNotNone(am.fil_orsak(wf(namn), innehall={namn: VANLIG_WF}))

    def test_codeowners_och_okant_ar_c(self):
        for on in (False, True):
            am.WORKFLOW_UNDANTAG_ZEUS = on
            for fil, innehall in ((wf(".github/CODEOWNERS"), {".github/CODEOWNERS": VANLIG_WF}),
                                  (wf(".github/settings.yml"), {".github/settings.yml": VANLIG_WF}),
                                  (wf(".github/workflows/sub/x.yml"), {".github/workflows/sub/x.yml": VANLIG_WF}),
                                  (wf(".github/workflows/x.json"), {".github/workflows/x.json": VANLIG_WF}),
                                  (wf(), None),
                                  (wf(patch=None), {WF: VANLIG_WF}),
                                  (wf(status="removed"), {WF: VANLIG_WF}),
                                  (wf(status="renamed", previous_filename="docs/x.yml"), {WF: VANLIG_WF}),
                                  (wf("docs/x.yml", status="renamed", previous_filename=WF), {WF: VANLIG_WF})):
                with self.subTest(on=on, fil=fil):
                    self.assertIsNotNone(am.fil_orsak(fil, innehall=innehall))

    def test_hela_vagen_med_undantaget_pa_laser_innehallet_pa_exakt_head(self):
        am.WORKFLOW_UNDANTAG_ZEUS = True
        gh, skriv, z, ut = kor(filer=(wf(),), innehall={WF: VANLIG_WF + "        env:\n          K: ${{ secrets.X }}\n"})
        self.assertIn("BK-C", ut)
        self.assertEqual((skriv.puts(), z.anrop), ([], []))
        self.assertIn(("GET", "/contents/.github/workflows?ref=%s" % R), gh.anrop)

    @unittest.skipIf(am.merge_vakt.yaml is None, "PyYAML saknas: varje workflow är C")
    def test_bypassforsoken_ar_c_nar_undantaget_ar_pa(self):
        """B1, M1, L1-L4 i granskningen av 6ed23c93: samma prövning som merge_vakt (tests/test_merge_vakt.BYPASS)."""
        am.WORKFLOW_UNDANTAG_ZEUS = True
        pin = VANLIG_WF
        lyssnare = ("name: Grind\non:\n  workflow_run:\n    workflows: ['Kontrakt']\npermissions: {}\njobs:\n"
                    "  g:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo\n")
        for text in (pin + '        env:\n          K: "${{ \\x73ecrets.ZEUS_KEY }}"\n',
                     pin.replace("  pull_request:\n", '  "\\x70ull_request_target":\n'),
                     pin.replace("  contents: read\n", '  contents: read\n  "pull-requests": "\\x77rite"\n'),
                     pin.replace("  pull_request:\n", "  workflow_call:\n"),
                     pin + "      - uses: evil/act@main\n",
                     pin.replace("        with:\n          persist-credentials: false\n", ""),
                     pin.replace("name: Lint", "name: Kontrakt"),
                     pin.replace("  lint:\n", "  lint:\n    name: Kvalitetsverifiering (681)\n")):
            with self.subTest(text=text):
                self.assertIsNotNone(am.fil_orsak(wf(), innehall={WF: text, ".github/workflows/g.yml": lyssnare}))
        self.assertIsNone(am.fil_orsak(wf(), innehall={WF: pin, ".github/workflows/g.yml": lyssnare}))
        self.assertIsNotNone(am.fil_orsak(wf(WF + "\n"), innehall={WF + "\n": pin}))
        with unittest.mock.patch.object(am.merge_vakt, "yaml", None):
            self.assertIn("PyYAML", am.fil_orsak(wf(), innehall={WF: pin}))


# ---------------------------------------------------------------- Actions-kostnad punkt 5: en uppdatering åt gången

def startad(minuter):
    """started_at för en kontroll som startade så många minuter före NU."""
    return (NU - datetime.timedelta(minutes=minuter)).isoformat().replace("+00:00", "Z")


class TurGren(GodkandGren):
    """Gren som godtar headen och registrerar varje uppdatering; avvisa_nr ger avvikelse vid uppdateringen."""

    def __init__(self, heads, avvisa_nr=()):
        super().__init__()
        self.heads, self.avvisa_nr = heads, set(avvisa_nr)

    def hamta(self, nr, ref):
        return self.heads[nr], "e" * 40

    def uppdatera(self, nr, ref, granskad, head, main, repo=None):
        if nr in self.avvisa_nr:
            raise v.Avvikelse("main kan inte tas in utan konflikt (app.js)")
        return super().uppdatera(nr, ref, granskad, head, main, repo)


class SeriellUppdatering(unittest.TestCase):
    """Punkt 5: main tas in i högst en gren per körning, lägst PR-nummer först, och bara när ingen är på väg.
    Spärrarna och mergens villkor är desamma; en PR som inte står i tur rörs inte."""

    def miljo(self, prs, fragor=(), checks_per_sha=None, filer=None):
        z = FakeZeus()
        z.kandidater = lambda: [kandidat(fraga="f%d" % nr, pr_nummer=nr) for nr in prs]
        z.fragor = lambda: list(fragor)
        gh, skriv = FakeGitHub(), FakeGitHub()
        alla = {nr: dict(p, number=nr) for nr, p in prs.items()}
        for g in (gh, skriv):
            g.prs = alla
            g.checks_per_sha = checks_per_sha or {}
        if filer:
            orig = gh.get
            gh.get = lambda path: (200, filer[int(path.split("/")[2])] if "page=1" in path else []) \
                if re.match(r"^/pulls/\d+/files", path) else orig(path)
        gren = TurGren({nr: p["head"]["sha"] for nr, p in alla.items()})
        return gh, skriv, z, gren

    def kor(self, gh, skriv, z, gren, tur=None):
        tur = tur or v.Tur()
        kod = am.kor(gh, skriv, z, gren, NU, tur)
        return kod, tur

    def test_bara_nasta_i_tur_uppdateras_lagst_pr_nummer_forst(self):
        prs = {553: pr(mergeable_state="behind"), 551: pr(mergeable_state="behind"), 552: pr(mergeable_state="dirty")}
        gh, skriv, z, gren = self.miljo(prs)
        kod, tur = self.kor(gh, skriv, z, gren)
        self.assertEqual(kod, 0)
        self.assertEqual([u[0] for u in gren.uppdaterad], [551])
        self.assertEqual(tur.uppdaterad, 551)
        self.assertEqual(skriv.puts(), [])

    def test_ordningen_ar_deterministisk_oavsett_databasens_ordning(self):
        for ordning in ([551, 552, 553], [553, 552, 551], [552, 553, 551]):
            with self.subTest(ordning=ordning):
                prs = {nr: pr(mergeable_state="behind") for nr in ordning}
                gh, skriv, z, gren = self.miljo(prs)
                self.kor(gh, skriv, z, gren)
                self.assertEqual([u[0] for u in gren.uppdaterad], [551])

    def test_en_pr_pa_vag_haller_turen(self):
        ny = "c" * 40
        korande = [dict(r, status="in_progress", conclusion=None, started_at=startad(10))
                   if r["name"] == am.OBLIGATORISKA[0] else r for r in GRONA]
        prs = {551: pr(mergeable_state="behind"), 552: pr(head={"sha": ny})}
        gh, skriv, z, gren = self.miljo(prs, checks_per_sha={ny: korande})
        gren.heads[552] = ny
        kod, tur = self.kor(gh, skriv, z, gren)
        self.assertEqual(gren.uppdaterad, [], "#552 har main intagen och CI körs: ingen annan uppdateras")
        self.assertEqual(tur.pa_vag, {552})
        self.assertEqual(skriv.puts(), [], "ingen merge utan grön CI på exakt head")
        self.assertNotIn(("verifierad_head", "f552", ny), z.anrop)

    def test_hangd_ci_haller_inte_turen(self):
        """M1 (granskningen av 5490cd2a): den senaste kontrollen startade för mer än 185 min sedan: turen släpps."""
        ny = "c" * 40
        for minuter, haller in ((184, True), (186, False), (None, False)):
            with self.subTest(minuter=minuter):
                korande = [dict(r, status="in_progress", conclusion=None,
                                started_at=startad(minuter) if minuter else None)
                           if r["name"] == am.OBLIGATORISKA[0] else r for r in GRONA]
                prs = {551: pr(mergeable_state="behind"), 552: pr(head={"sha": ny})}
                gh, skriv, z, gren = self.miljo(prs, checks_per_sha={ny: korande})
                gren.heads[552] = ny
                with contextlib.redirect_stdout(io.StringIO()) as ut:
                    _, tur = self.kor(gh, skriv, z, gren)
                self.assertEqual(tur.pa_vag, {552} if haller else set())
                self.assertEqual([u[0] for u in gren.uppdaterad], [] if haller else [551])
                self.assertEqual(v.HANGD in ut.getvalue(), not haller)
                self.assertEqual(skriv.puts(), [], "ingen merge utan grön CI på exakt head")

    def test_agarens_ja_efter_main_gar_fore_auto_kandidaterna(self):
        """M2 (granskningen av 5490cd2a): kandidat #550 och ja #10 ligger efter main. Auto-mergen tar inte in main;
        verkställaren tar in den i #10 i samma körning. En ja-fråga som passerat 72 timmar går inte före."""
        for timmar, auto_tar in ((1, False), (73, True)):
            with self.subTest(timmar=timmar):
                ja = {"id": "q10", "pr_nummer": 10, "status": "ja",
                      "besvarad_at": (NU - datetime.timedelta(hours=timmar)).isoformat(),
                      "zeus_sjalvbygge_pr": {"order_id": ORDER, "head_sha": R}}
                gh, skriv, z, gren = self.miljo({550: pr(mergeable_state="behind")}, fragor=[ja])
                gh.prs[10] = pr(number=10, mergeable_state="behind")
                gh.main_datum = startad(5)   # main rörde sig nyss: ja-frågan är inom sitt företräde
                fil = os.path.join(tempfile.mkdtemp(), "tur.json")
                with contextlib.redirect_stdout(io.StringIO()):
                    kod, tur = self.kor(gh, skriv, z, gren, v.Tur(fil))
                self.assertEqual(kod, 0)
                self.assertEqual([u[0] for u in gren.uppdaterad], [550] if auto_tar else [])
                las = v.Tur(fil)
                self.assertEqual((las.uppdaterad, las.pa_vag), (550 if auto_tar else None, set()))
                if not auto_tar:
                    las.efter[10] = lambda: "#10: main togs in (ccccccc); väntar på CI på den nya headen"
                    las.kor()
                    self.assertEqual(las.uppdaterad, 10, "verkställaren tar in main i ja-frågan samma körning")
                self.assertEqual(skriv.puts(), [])

    def test_fastnad_ja_fraga_blockerar_inte_auto_kandidaterna(self):
        """Qodo på 300acfea (Q4): ja #10 ligger efter main men har inte fått main intagen (nekad push, tillfälligt
        fel).
        Företrädet gäller 30 min efter att main rörde sig eller frågan besvarades; därefter går #550 före."""
        for main_min, ja_min, auto_tar in ((5, 300, False), (29, 300, False), (31, 300, True), (300, 10, False),
                                           (None, 300, True), (None, 10, False)):
            with self.subTest(main=main_min, ja=ja_min):
                ja = {"id": "q10", "pr_nummer": 10, "status": "ja", "besvarad_at": startad(ja_min),
                      "zeus_sjalvbygge_pr": {"order_id": ORDER, "head_sha": R}}
                gh, skriv, z, gren = self.miljo({550: pr(mergeable_state="behind")}, fragor=[ja])
                gh.prs[10] = pr(number=10, mergeable_state="behind")
                gh.main_datum = startad(main_min) if main_min is not None else None
                with contextlib.redirect_stdout(io.StringIO()):
                    kod, tur = self.kor(gh, skriv, z, gren)
                self.assertEqual(kod, 0)
                self.assertEqual([u[0] for u in gren.uppdaterad], [550] if auto_tar else [])
                self.assertEqual(skriv.puts(), [])

    def test_synken_markeras_fast_rapporten_kastar(self):
        """Qodo på 300acfea (Q2): GitHub har bekräftat mergen; synken markeras även när rapporten kastar, och
        körningen slutar där (ingen merge till, ingen uppdatering)."""
        for fall in ("svar", "omlast"):
            with self.subTest(fall=fall):
                prs = {551: pr(), 552: pr(), 553: pr(mergeable_state="behind")}
                gh, skriv, z, gren = self.miljo(prs)
                if fall == "omlast":   # svaret på PUT gick förlorat; PR:en läses om och är mergad
                    skriv.merge_svar = (502, {"message": "Bad gateway"})
                    orig = gh.get
                    gh.get = lambda path: ((200, dict(gh.prs[551], merged=True, merge_commit_sha=MERGE))
                                           if path == "/pulls/551" and skriv.puts() else orig(path))
                    am_bevis = unittest.mock.patch.object(
                        am, "_mergebelagg", lambda p, nr, head: {"merge_sha": MERGE, "head_sha": head})
                else:
                    am_bevis = contextlib.nullcontext()

                def kastar(a, sha):
                    raise RuntimeError("mergen kunde inte rapporteras (HTTP 500)")
                z.mergad = kastar
                out = os.path.join(tempfile.mkdtemp(), "out")
                with unittest.mock.patch.dict(os.environ, {"GITHUB_OUTPUT": out}), am_bevis, \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    kod, tur = self.kor(gh, skriv, z, gren)
                self.assertEqual(kod, 1)
                self.assertEqual(Path(out).read_text(encoding="utf-8"), "mergad=true\n")
                self.assertEqual([p[1] for p in skriv.puts()], ["/pulls/551/merge"], "en merge per körning")
                self.assertEqual(gren.uppdaterad, [])

    def test_avslutad_ny_kontroll_haller_inte_turen_at_en_hangd(self):
        """Qodo på 300acfea (Q3): en kontroll som körs sedan 190 min och en klar som startade för 5 min sedan."""
        ny = "c" * 40
        korande = [dict(r, status="in_progress", conclusion=None, started_at=startad(190))
                   if r["name"] == am.OBLIGATORISKA[0] else dict(r, started_at=startad(5)) for r in GRONA]
        prs = {551: pr(mergeable_state="behind"), 552: pr(head={"sha": ny})}
        gh, skriv, z, gren = self.miljo(prs, checks_per_sha={ny: korande})
        gren.heads[552] = ny
        with contextlib.redirect_stdout(io.StringIO()):
            _, tur = self.kor(gh, skriv, z, gren)
        self.assertEqual((tur.pa_vag, [u[0] for u in gren.uppdaterad]), (set(), [551]))
        self.assertEqual(skriv.puts(), [])

    def test_undantag_i_en_uppdatering_ger_turen_vidare(self):
        """M3 (granskningen av 5490cd2a): ett omappat undantag för #551 loggas, #552 prövas, ingen merge, felkod 1."""
        prs = {551: pr(mergeable_state="behind"), 552: pr(mergeable_state="behind")}
        gh, skriv, z, gren = self.miljo(prs)
        orig = gren.uppdatera

        def uppdatera(nr, *a):
            if nr == 551:
                raise OSError("node saknas")
            return orig(nr, *a)
        gren.uppdatera = uppdatera
        with contextlib.redirect_stdout(io.StringIO()) as ut:
            kod, tur = self.kor(gh, skriv, z, gren)
        self.assertEqual((kod, [u[0] for u in gren.uppdaterad], tur.uppdaterad), (1, [552], 552))
        self.assertIn("#551: uppdateringen gav ett fel (OSError: node saknas)", ut.getvalue())
        self.assertEqual(skriv.puts(), [])

    def test_redo_kandidater_mergas_lagst_pr_nummer_forst(self):
        """L4 (granskningen av 5490cd2a): sorteringen av kandidaterna (_ordning), oavsett databasens ordning."""
        for ordning in ([553, 551, 552], [551, 553], [552, 551]):
            with self.subTest(ordning=ordning):
                gh, skriv, z, gren = self.miljo({nr: pr() for nr in ordning})
                with contextlib.redirect_stdout(io.StringIO()):
                    self.kor(gh, skriv, z, gren)
                self.assertEqual([p[1] for p in skriv.puts()], ["/pulls/551/merge"])
        self.assertEqual(sorted([{"pr_nummer": "x"}, {"pr_nummer": 9}, {}], key=am._ordning)[0], {"pr_nummer": 9})

    def test_saknad_ci_haller_inte_turen(self):
        # Inga obligatoriska kontroller alls på headen: ingen körning är på väg, turen går vidare.
        ny = "c" * 40
        prs = {551: pr(mergeable_state="behind"), 552: pr(head={"sha": ny})}
        gh, skriv, z, gren = self.miljo(prs, checks_per_sha={ny: []})
        gren.heads[552] = ny
        _, tur = self.kor(gh, skriv, z, gren)
        self.assertEqual([u[0] for u in gren.uppdaterad], [551])

    def test_verkstallarens_sjalvbyggda_ja_pa_vag_haller_turen(self):
        ny = "c" * 40
        korande = [dict(GRONA[0], status="queued", conclusion=None, started_at=startad(1))]
        sjalv = {"id": "q1", "pr_nummer": 560, "status": "ja", "zeus_sjalvbygge_pr": {"order_id": ORDER, "head_sha": R}}
        prs = {551: pr(mergeable_state="behind")}
        gh, skriv, z, gren = self.miljo(prs, fragor=[sjalv], checks_per_sha={ny: korande})
        gh.prs[560] = pr(number=560, head={"sha": ny})
        _, tur = self.kor(gh, skriv, z, gren)
        self.assertEqual(gren.uppdaterad, [])
        self.assertEqual(tur.pa_vag, {560})

    def test_fragorna_kan_inte_lasas_ingen_uppdatering(self):
        gh, skriv, z, gren = self.miljo({551: pr(mergeable_state="behind")})

        def fel():
            raise RuntimeError("beslutskön kunde inte läsas (HTTP 500)")
        z.fragor = fel
        kod, _ = self.kor(gh, skriv, z, gren)
        self.assertEqual((kod, gren.uppdaterad), (1, []))

    def test_avvikelse_ger_turen_vidare_till_nasta(self):
        prs = {551: pr(mergeable_state="dirty"), 552: pr(mergeable_state="behind")}
        gh, skriv, z, gren = self.miljo(prs)
        gren.avvisa_nr = {551}
        _, tur = self.kor(gh, skriv, z, gren)
        self.assertEqual([u[0] for u in gren.uppdaterad], [552])
        self.assertEqual(tur.uppdaterad, 552)

    def test_redo_pr_mergas_och_ingen_uppdateras_samma_korning(self):
        prs = {551: pr(mergeable_state="behind"), 552: pr()}
        gh, skriv, z, gren = self.miljo(prs)
        out = os.path.join(tempfile.mkdtemp(), "out")
        with unittest.mock.patch.dict(os.environ, {"GITHUB_OUTPUT": out}):
            self.kor(gh, skriv, z, gren)
        self.assertEqual([p[1] for p in skriv.puts()], ["/pulls/552/merge"])
        self.assertEqual(skriv.puts()[0][2], {"merge_method": "squash", "sha": R})
        self.assertEqual(gren.uppdaterad, [], "main rörde sig nyss; nästa körning tar nästa i tur")
        self.assertEqual(Path(out).read_text(encoding="utf-8"), "mergad=true\n")

    def test_sparrarna_ar_desamma_c_listad_pr_kommer_aldrig_i_tur(self):
        prs = {551: pr(mergeable_state="behind"), 552: pr(mergeable_state="behind")}
        gh, skriv, z, gren = self.miljo(prs, filer={551: [{"filename": "scripts/merge_vakt.py"}],
                                                   552: [{"filename": "docs/plan/x.md"}]})
        self.kor(gh, skriv, z, gren)
        self.assertEqual([u[0] for u in gren.uppdaterad], [552])
        for hinder in ("nödstopp", "samma leverantör"):
            with self.subTest(hinder=hinder):
                gh, skriv, z, gren = self.miljo({551: pr(mergeable_state="behind")})
                z.kandidater = lambda h=hinder: [kandidat(hinder=h)]
                self.kor(gh, skriv, z, gren)
                self.assertEqual((gren.uppdaterad, skriv.puts()), ([], []))

    def test_pr_som_inte_star_i_tur_rors_inte(self):
        prs = {551: pr(mergeable_state="behind"), 552: pr(mergeable_state="behind")}
        gh, skriv, z, gren = self.miljo(prs)
        self.kor(gh, skriv, z, gren)
        skrivande = [a for a in gh.anrop + skriv.anrop if a[0] != "GET" and "552" in str(a)]
        self.assertEqual(skrivande, [], "#552 kan uppdateras och mergas manuellt; skriptet ändrar inget på den")
        self.assertNotIn(552, [u[0] for u in gren.uppdaterad])

    def test_laget_gar_till_verkstallaren_via_filen(self):
        fil = os.path.join(tempfile.mkdtemp(), "tur.json")
        gh, skriv, z, gren = self.miljo({551: pr(mergeable_state="behind")})
        self.kor(gh, skriv, z, gren, v.Tur(fil))
        las = v.Tur(fil)
        self.assertEqual((las.uppdaterad, las.pa_vag), (551, set()))
        las.efter[351] = lambda: self.fail("verkställaren får inte uppdatera när auto-mergen just uppdaterade")
        self.assertIn("en uppdatering åt gången", las.kor()[0])

    def test_hantera_utan_tur_ar_som_forut(self):
        gren = GodkandGren()
        gh, skriv, z, ut = kor(pr(mergeable_state="behind"), gren=gren)
        self.assertEqual(len(gren.uppdaterad), 1)
        self.assertIn(v.UPPDATERAD, ut)


def natt(id_, slut, event="schedule", timmar=10, **kw):
    """En avslutad körning av Kontrakt på main, så många timmar före NU."""
    r = {"id": id_, "event": event, "head_branch": "main", "status": "completed", "conclusion": slut,
         "head_sha": "%040x" % id_, "run_attempt": 1,
         "html_url": "https://github.com/Carneteg/Project-Zeus/actions/runs/%d" % id_,
         "created_at": (NU - datetime.timedelta(hours=timmar)).isoformat().replace("+00:00", "Z")}
    r.update(kw)
    return r


MAIN = "e" * 40   # FakeGitHub.main_sha
EFTER_INFORANDET = v.NATT_INFORD_SENAST + datetime.timedelta(hours=1)


class PausVidRodNatt(unittest.TestCase):
    """Tobias 2026-11-17 "883 Ja, paus vid röd natt": är den senaste nattkörningen på main inte klar och grön mergar
    auto-mergen inget och tar inte in main någonstans. Fail-closed vid API-fel."""

    def kor(self, natten, p=None, nu=NU, jfr=None):
        gh, skriv, z = FakeGitHub(p), FakeGitHub(p), FakeZeus()
        gh.natt = natten
        if jfr is not None:
            orig = gh.get

            def get(path):
                m = re.match(r"^/compare/([0-9a-f]{40})\.\.\.([0-9a-f]{40})$", path)
                return jfr(m.group(1), m.group(2)) if m else orig(path)
            gh.get = get
        gren = TurGren({551: (p or pr())["head"]["sha"]})
        ut = io.StringIO()
        with contextlib.redirect_stdout(ut):
            kod = am.kor(gh, skriv, z, gren, nu, v.Tur())
        return kod, skriv, gren, ut.getvalue()

    def assert_mergad(self, natten, **kw):
        kod, skriv, gren, ut = self.kor(natten, **kw)
        self.assertEqual((kod, len(skriv.puts())), (0, 1), ut)
        self.assertNotIn("paus", ut.split("auto-mergad")[0].replace("ingen paus", ""))
        return ut

    def assert_pausad(self, natten, **kw):
        kod, skriv, gren, ut = self.kor(natten, **kw)
        self.assertEqual(skriv.puts(), [], ut)
        self.assertEqual([a for a in skriv.anrop if a[0] != "GET"], [])
        # Ingen intagning av main heller: en PR som ligger efter main rörs inte.
        kod2, skriv2, gren2, ut2 = self.kor(natten, pr(mergeable_state="behind"), **kw)
        self.assertEqual((gren2.uppdaterad, skriv2.puts()), ([], []), ut2)
        self.assertIn("ingen automatisk merge och ingen intagning av main", ut)
        return ut

    def test_rod_natt_pausar(self):
        for slut in ("failure", "cancelled", "timed_out", "startup_failure", None):
            with self.subTest(slut=slut):
                ut = self.assert_pausad({"schedule": [natt(7, slut)]})
                self.assertIn("paus vid röd natt: körning 7", ut)

    def test_gron_natt_ger_ingen_paus(self):
        ut = self.assert_mergad({"schedule": [natt(7, "success")]})
        self.assertIn("natten är grön (körning 7)", ut)

    def test_ingen_natt_an_ger_ingen_paus_och_loggas(self):
        ut = self.assert_mergad({"schedule": []})
        self.assertIn("har ännu inte körts", ut)

    def test_api_fel_pausar(self):
        for svar in ((500, {}), (404, {"message": "Not Found"}), (200, {}), (200, {"workflow_runs": None}),
                     (200, []), (200, {"workflow_runs": [None]}),
                     (200, {"workflow_runs": [natt(7, "success", event="push")]}),
                     (200, {"workflow_runs": [natt(7, "success", head_branch="annan")]}),
                     (200, {"workflow_runs": [natt(7, "success", status="in_progress")]}),
                     (200, {"workflow_runs": [natt(7, "success", id="7")]})):
            with self.subTest(svar=svar):
                self.assert_pausad({"schedule": svar})

    def test_undantag_vid_lasning_pausar(self):
        gh, skriv, z = FakeGitHub(), FakeGitHub(), FakeZeus()

        def get(path):
            if path.startswith("/actions/"):
                raise OSError("nätet")
            return FakeGitHub.get(gh, path)
        gh.get = get
        with contextlib.redirect_stdout(io.StringIO()) as ut:
            am.kor(gh, skriv, z, None, NU, v.Tur())
        self.assertEqual(skriv.puts(), [])
        self.assertIn("nattens läge kunde inte läsas (OSError", ut.getvalue())

    def test_natten_lases_med_ratt_fraga(self):
        """En fråga om nattkörningarna, utan statusfilter (M1) och bara schedule (B1), och en jämförelse med main."""
        gh = FakeGitHub()
        gh.natt = {"schedule": [natt(7, "success")]}
        self.assertFalse(v.nattlage(gh, NU)[0])
        self.assertEqual([a[1] for a in gh.anrop if a[0] == "GET"], [
            "/git/ref/heads/main",
            "/actions/workflows/kontrakt.yml/runs?event=schedule&branch=main&per_page=1",
            "/compare/%040x...%s" % (7, MAIN)])

    def test_b1_omkord_rod_natt_haver_pausen(self):
        """B1: en omkörning av den röda nattkörningen i GitHub (samma körning, nytt försök) som blir grön häver."""
        ut = self.assert_mergad({"schedule": [natt(7, "success", run_attempt=2)]})
        self.assertIn("natten är grön (körning 7)", ut)
        ut = self.assert_pausad({"schedule": [natt(7, "failure", run_attempt=3)]})
        self.assertIn("pausen hävs av nästa gröna nattkörning, eller när Tobias kör om den röda nattkörningen", ut)

    def test_m1_pagaende_omkorning_eller_ny_natt_pausar(self):
        """M1: medan den senaste nattkörningen körs om eller körs för första gången räknas ingen äldre natt."""
        for status in ("in_progress", "queued", "waiting", "pending", "requested", "action_required"):
            for forsok in (1, 2):
                with self.subTest(status=status, forsok=forsok):
                    ut = self.assert_pausad({"schedule": [natt(7, None, status=status, run_attempt=forsok)]})
                    self.assertIn("nattkörning 7 pågår eller köar (%s, försök %d)" % (status, forsok), ut)
                    self.assertIn("hävs när den blir klar och grön", ut)
        # Oklart läge: paus (fail-closed).
        for falt in ({"status": None}, {"status": 3}, {"status": ""}, {"run_attempt": None}, {"run_attempt": 0},
                     {"run_attempt": True}, {"run_attempt": "1"}):
            with self.subTest(falt=falt):
                ut = self.assert_pausad({"schedule": [natt(7, "success", **falt)]})
                self.assertIn("nattens läge kunde inte läsas", ut)

    def test_l1_for_gammal_natt_pausar(self):
        """L1: en grön natt äldre än v.NATT_MAX_ALDER (50 timmar) räknas inte; natten har slutat gå."""
        self.assertEqual(v.NATT_MAX_ALDER, datetime.timedelta(hours=50))
        self.assert_mergad({"schedule": [natt(7, "success", timmar=49)]})
        self.assert_mergad({"schedule": [natt(7, "success", timmar=50)]})
        for timmar in (50.01, 72, 24 * 30):
            with self.subTest(timmar=timmar):
                ut = self.assert_pausad({"schedule": [natt(7, "success", timmar=timmar)]})
                self.assertIn("ingen nattkörning på 50 timmar (senaste: körning 7)", ut)
                self.assertIn("pausen hävs av nästa gröna nattkörning", ut)
                for text in ("kör om", "manuell", "workflow_dispatch"):
                    self.assertNotIn(text, ut)

    def test_l3_raden_vid_rod_natt_namnger_jobben_och_korningen(self):
        ut = self.assert_pausad({"schedule": [natt(7, "failure")]})
        self.assertIn("en röd natt i vilket jobb som helst i Kontrakt (python, sites, databasvag, databasgrund, databasdel, databas, vaxel) pausar", ut)
        self.assertIn("https://github.com/Carneteg/Project-Zeus/actions/runs/7", ut)
        for text in ("manuell", "workflow_dispatch"):
            self.assertNotIn(text, ut)

    def test_m1b_main_las_entydigt_ur_refs_heads(self):
        """M1' b: main-headen läses ur refs/heads/main; fel eller oväntad form ger paus."""
        gron = {"schedule": [natt(7, "success")]}
        for ref in ((404, {}), (500, None), (200, []), (200, {"ref": "refs/tags/main", "object": {"type": "commit",
                                                                                                  "sha": MAIN}}),
                    (200, {"ref": "refs/heads/main", "object": {"type": "tag", "sha": MAIN}}),
                    (200, {"ref": "refs/heads/main", "object": {"type": "commit", "sha": "main"}}),
                    (200, {"ref": "refs/heads/main"})):
            with self.subTest(ref=ref):
                gh, skriv, z = FakeGitHub(), FakeGitHub(), FakeZeus()
                gh.natt, gh.ref = gron, ref
                with contextlib.redirect_stdout(io.StringIO()) as ut:
                    am.kor(gh, skriv, z, TurGren({551: R}), NU, v.Tur())
                self.assertEqual(skriv.puts(), [])
                self.assertIn("refs/heads/main", ut.getvalue())
        # Inget anrop använder namnet main som revision.
        gh = FakeGitHub()
        gh.natt = {"schedule": [natt(7, "failure")]}
        v.nattlage(gh, NU)
        self.assertFalse([a for a in gh.anrop if re.search(r"(\.\.\.|/commits/)main\b", a[1])], gh.anrop)

    def test_m1b_main_ror_sig_och_gron_igen_anvander_sha(self):
        gh = FakeGitHub()
        gh.main_datum = startad(5)
        self.assertIsNotNone(v._main_rorde(gh))
        self.assertIn(("GET", "/commits/" + MAIN), gh.anrop)
        self.assertNotIn(("GET", "/commits/main"), gh.anrop)
        # git/ref misslyckas: ingen tid, bara ja-tiden räknas (som förut).
        gh = FakeGitHub()
        gh.main_datum, gh.ref = startad(5), (500, {})
        self.assertIsNone(v._main_rorde(gh))
        self.assertFalse([a for a in gh.anrop if a[1].startswith("/commits/")])
        # gron_igen: main läses ur refs/heads/main; fel ger att pausen står kvar.
        lage = {"pausade": [{"id": 1, "pr_nummer": 551, "merge_sha": MERGE}]}
        gh = FakeGitHub()
        gh.ref = (404, {})
        self.assertEqual(am.gron_igen(gh, FakeZeus(), lage), ["main kunde inte läsas (refs/heads/main); pausen står kvar"])
        gh = FakeGitHub()
        am.gron_igen(gh, FakeZeus(), lage)
        self.assertIn(("GET", "/compare/%s...%s" % (MERGE, MAIN)), gh.anrop)
        self.assertNotIn(("GET", "/commits/main"), gh.anrop)

    def test_m1_natten_maste_vara_schedule_och_finnas_pa_main(self):
        gron = {"schedule": [natt(7, "success")]}
        for status in ("diverged", "behind"):
            with self.subTest(status=status):
                self.assert_pausad(gron, jfr=lambda bas, topp, s=status: (200, {"status": s}))
        self.assert_pausad(gron, jfr=lambda bas, topp: (500, {}))
        self.assert_pausad({"schedule": [natt(7, "success", event="workflow_dispatch")]})
        self.assert_pausad({"schedule": [natt(7, "success", head_sha="inte-en-sha")]})

    def test_l1_ingen_natt_ger_paus_efter_inforandet(self):
        self.assert_mergad({}, nu=v.NATT_INFORD_SENAST - datetime.timedelta(minutes=1))
        ut = self.assert_pausad({}, nu=EFTER_INFORANDET)
        self.assertIn("ingen nattkörning på main efter 2026-11-24", ut)
        self.assert_pausad({"schedule": []}, nu=EFTER_INFORANDET + datetime.timedelta(days=30))
        # Bara en grön nattkörning häver den pausen.
        self.assert_mergad({"schedule": [natt(8, "success", created_at="2026-11-24T00:30:00Z")]},
                           nu=EFTER_INFORANDET)

    def test_l1_datumet_ar_fast_och_nara(self):
        self.assertEqual(v.NATT_INFORD_SENAST, datetime.datetime(2026, 11, 24, tzinfo=datetime.timezone.utc))

    def test_utan_kandidater_lases_natten_inte(self):
        gh, skriv, z = FakeGitHub(), FakeGitHub(), FakeZeus()
        z.kandidater = lambda: []
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(am.kor(gh, skriv, z, None, NU, v.Tur()), 0)
        self.assertFalse([a for a in gh.anrop if a[1].startswith("/actions/")])


if __name__ == "__main__":
    unittest.main()
