"""Prov för Qodo-piloten (cloud/qodo_tester.py). Qodo Command och GitHub är attrapper: inget nätverk."""
import base64
import json
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from cloud import qodo_tester as qt

ROOT = Path(__file__).resolve().parents[1]
SHA = "a" * 40
NYCKEL = "qodo-hemlig-0123456789"
TOKEN = "ghs-hemlig-abcdef"
RUNS = r"/actions/workflows/zeus-qodo-tester\.yml/runs\?status=completed&per_page=100&page=1"


def pr(nr=7, ref="zeus/s-1234abcd-99", sha=SHA, state="open", labels=(), repo=qt.REPO, base="main"):
    return {"number": nr, "state": state, "labels": [{"name": n} for n in labels],
            "head": {"ref": ref, "sha": sha, "repo": {"full_name": repo}}, "base": {"ref": base}}


class FalskGitHub:
    """Svarar på (metod, väg) och sparar varje anrop."""

    def __init__(self, svar):
        self.svar, self.anrop = dict(svar), []

    def __call__(self, url, method, headers, body):
        assert headers["Authorization"] == "Bearer " + TOKEN
        vag = url.replace("https://api.github.com/repos/" + qt.REPO, "").replace("https://api.github.com/", "")
        self.anrop.append((method, vag, body))
        for (m, monster), s in self.svar.items():
            if m == method and re.fullmatch(monster, vag):
                return s(body) if callable(s) else s
        return 404, {"message": "okänd väg " + vag}


def github(svar):
    f = FalskGitHub(svar)
    return qt.GitHub(TOKEN, request=f), f


def korningar(*utfall):
    """Avslutade körningar: (id, platsjobbets slutsats). Jobben besvaras per körning."""
    svar = {("GET", RUNS): (200, {"workflow_runs": [{"id": i} for i, _ in utfall]})}
    for i, slutsats in utfall:
        jobb = [{"name": "plats", "conclusion": slutsats}, {"name": "testa", "conclusion": "failure"}]
        svar[("GET", rf"/actions/runs/{i}/jobs\?filter=all&per_page=100")] = (200, {"jobs": jobb})
    return svar


class Plats(unittest.TestCase):
    def svar(self, *utfall, **kw):
        s = {("GET", r"/pulls/7"): (200, pr(**kw)),
             ("GET", r"/pulls/7/files\?per_page=100"): (200, [
                 {"filename": "cloud/molnbygge.py", "status": "modified"},
                 {"filename": "cloud/test_molnbygge.py", "status": "modified"},
                 {"filename": "gammal.py", "status": "removed"}]),
             ("POST", r"/issues/7/labels"): (200, [{"name": "qodo-pilot"}])}
        s.update(korningar(*utfall))
        return s

    def test_platsen_tas_med_etiketten_och_raknas_mot_korhistoriken(self):
        # Två tagna platser (även en där Qodo sedan misslyckades), en nekad körning och den egna räknas inte.
        gh, f = github(self.svar((101, "success"), (102, "success"), (103, "failure"), (104, "skipped"), (999, "success")))
        plan = qt.plats(gh, 7, egen_korning=999)
        self.assertEqual(plan, {"pr": 7, "ref": "zeus/s-1234abcd-99", "sha": SHA, "andrade": ["cloud/molnbygge.py"], "nummer": 3})
        skriv = [(m, v) for m, v, _ in f.anrop if m != "GET"]
        self.assertEqual(skriv, [("POST", "/issues/7/labels")], "platsjobbet skriver bara etiketten")
        self.assertEqual(f.anrop[-1][:2], ("POST", "/issues/7/labels"), "etiketten sätts sist, efter alla prov")
        self.assertFalse(any(v.startswith("search/") for _, v, _ in f.anrop), "räkningen går inte via etikettsökningen")

    def test_fem_tagna_platser_stoppar_innan_qodo_och_utan_etikett(self):
        # Fem körningar där platsen togs, oavsett om resten av körningen misslyckades.
        gh, f = github(self.svar(*[(100 + i, "success") for i in range(5)]))
        with self.assertRaisesRegex(qt.Stopp, "5 av 5 platser.*Ägaren beslutar"):
            qt.plats(gh, 7)
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])

    def test_en_borttagen_etikett_ger_ingen_ny_plats(self):
        # Etiketterna är borta från alla PR:er, men körhistoriken har fem tagna platser.
        s = self.svar(*[(200 + i, "success") for i in range(5)])
        gh, _ = github(s)
        with self.assertRaises(qt.Stopp):
            qt.plats(gh, 7)

    def test_nekar_fel_pr(self):
        fall = [
            (dict(state="closed"), "inte öppen"),
            (dict(base="dev"), "mot main"),
            (dict(repo="annan/fork"), "annat repo"),
            (dict(ref="claude/x"), "byggorders gren"),
            (dict(ref="zeus/../main"), "byggorders gren"),
            (dict(sha="x"), "oväntad head"),
            (dict(labels=["qodo-pilot"]), "redan i piloten"),
        ]
        for kw, text in fall:
            gh, f = github(self.svar(**kw))
            with self.assertRaisesRegex(qt.Stopp, text):
                qt.plats(gh, 7)
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], text)

    def test_bara_tester_i_pr_ger_inget_uppdrag_och_ingen_plats(self):
        s = self.svar()
        s[("GET", r"/pulls/7/files\?per_page=100")] = (200, [{"filename": "tests/test_x.py", "status": "added"}])
        gh, f = github(s)
        with self.assertRaisesRegex(qt.Stopp, "inga filer utom tester"):
            qt.plats(gh, 7)
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])


class FalskProcess:
    def __init__(self, gora=None, kod=0, ut=b"klart", timeout=False):
        self.gora, self.returncode, self.ut, self.timeout, self.pid = gora, kod, ut, timeout, 999999

    def communicate(self, timeout=None):
        if self.timeout:
            raise subprocess.TimeoutExpired("node", timeout)
        if self.gora:
            self.gora()
        return self.ut, None


class KorQodo(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.rot = Path(self.tmp.name) / "pr"
        (self.rot / "cloud").mkdir(parents=True)
        (self.rot / "cloud" / "molnbygge.py").write_text("x = 1\n")
        (self.rot / "cloud" / "test_molnbygge.py").write_text("def test_gammal(): pass\n")
        (self.rot / "tests" / "db").mkdir(parents=True)
        (self.rot / ".git").mkdir()
        (self.rot / ".git" / "HEAD").write_text("ref")
        self.bin = Path(self.tmp.name) / "qodo.js"
        self.bin.write_text("// attrapp")

    def kor(self, gora=None, **kw):
        anrop = {}

        def popen(cmd, **k):
            anrop.update(cmd=cmd, **k)
            return FalskProcess(gora, **kw)
        with patch("cloud.qodo_tester.os.killpg"):
            ut = qt.kor_qodo(self.rot, ["cloud/molnbygge.py"], NYCKEL, run=popen, qodo_bin=self.bin)
        return ut, anrop

    def skriv(self, namn, text="x"):
        p = self.rot / namn
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)

    def test_bara_qodo_nyckeln_i_miljon_och_lasta_cli(self):
        with patch.dict("os.environ", {"GITHUB_TOKEN": TOKEN, "SUPABASE_SERVICE_ROLE_KEY": "srk"}):
            ut, anrop = self.kor(lambda: self.skriv("cloud/test_molnbygge_qodo.py", "def test_x(): pass\n"))
        self.assertEqual(ut, ["cloud/test_molnbygge_qodo.py"])
        self.assertEqual(anrop["cmd"][:4], ["node", str(self.bin), "--ci", "--yes"])
        self.assertIn("cloud/molnbygge.py", anrop["cmd"][4])
        self.assertIn("BARA NYA testfiler", anrop["cmd"][4])
        self.assertEqual(anrop["env"]["QODO_API_KEY"], NYCKEL)
        self.assertNotIn("GITHUB_TOKEN", anrop["env"])
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", anrop["env"])
        self.assertTrue(anrop["start_new_session"], "Qodo körs i en egen processgrupp som dödas efteråt")
        self.assertEqual(anrop["cwd"], str(self.rot))

    def test_lasta_paketet_ar_installerat_med_lockfil(self):
        self.assertEqual(qt.QODO_BIN, ROOT / "cloud" / "qodo" / "node_modules" / "@qodo" / "command" / "bin" / "qodo.js")
        pkg = json.loads((ROOT / "cloud" / "qodo" / "package.json").read_text())
        lock = json.loads((ROOT / "cloud" / "qodo" / "package-lock.json").read_text())
        self.assertEqual(pkg["dependencies"], {"@qodo/command": qt.QODO_VERSION})
        self.assertEqual(lock["packages"]["node_modules/@qodo/command"]["version"], qt.QODO_VERSION)
        for namn, p in lock["packages"].items():
            if namn:
                self.assertTrue(p.get("integrity", "").startswith("sha512-"), namn + " saknar låst kontrollsumma")
        with self.assertRaisesRegex(qt.Stopp, "npm ci"):
            qt.kor_qodo(self.rot, ["a"], NYCKEL, run=lambda *a, **k: self.fail("startad utan paket"), qodo_bin=self.rot / "saknas.js")

    def test_befintliga_filer_far_aldrig_andras_eller_tas_bort(self):
        for gora in (lambda: self.skriv("cloud/molnbygge.py", "x = 2\n"),
                     lambda: self.skriv("cloud/test_molnbygge.py", "def test_omskriven(): pass\n"),
                     lambda: (self.rot / "cloud" / "test_molnbygge.py").unlink()):
            with self.assertRaisesRegex(qt.Stopp, "ändrade eller tog bort befintliga filer"):
                self.kor(gora)
            self.skriv("cloud/molnbygge.py", "x = 1\n")
            self.skriv("cloud/test_molnbygge.py", "def test_gammal(): pass\n")

    def test_nya_filer_utanfor_tillatna_tester_nekas(self):
        for namn in (".github/workflows/x.yml", "supabase/migrations/999_x.sql", "cloud/ny.py",
                     "tests/db/ny_225.sql", "cloud/test_workflow_ny.py", "tests/selftest.sh", "tests/db/selftest.sh"):
            with self.assertRaisesRegex(qt.Stopp, "annat än tillåtna testfiler", msg=namn):
                self.kor(lambda n=namn: self.skriv(n))
            (self.rot / namn).unlink()

    def test_git_mappen_raknas_inte_och_inga_tester_ar_ett_utfall(self):
        ut, _ = self.kor(lambda: (self.rot / ".git" / "HEAD").write_text("annan"))
        self.assertEqual(ut, [])

    def test_fel_och_tidsgrans_stoppar_och_nyckeln_maskas(self):
        with self.assertRaisesRegex(qt.Stopp, "kod 2"):
            self.kor(kod=2)
        with self.assertRaisesRegex(qt.Stopp, "inom 20 minuter"):
            self.kor(timeout=True)
        with patch("builtins.print") as p:
            self.kor(ut=("läckte " + NYCKEL).encode())
        self.assertNotIn(NYCKEL, " ".join(str(c) for c in p.call_args_list))
        with self.assertRaisesRegex(qt.Stopp, "QODO_API_KEY saknas"):
            qt.kor_qodo(self.rot, ["a"], "", run=lambda *a, **k: self.fail("Qodo startades utan nyckel"), qodo_bin=self.bin)


class LasTestfiler(unittest.TestCase):
    def test_bara_vanliga_tillatna_testfiler_inom_mappen(self):
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            (rot / "tests" / "db").mkdir(parents=True)
            (rot / "tests" / "test_a.py").write_text("a")
            (rot / "tests" / "db" / "test_b.py").write_text("b")
            (rot / "tests" / "lank_test.py").symlink_to("/etc/passwd")
            (rot / "tests" / "test_stor.py").write_bytes(b"x" * (qt.MAX_BYTE_PER_FIL + 1))
            self.assertEqual(qt.las_testfiler(rot, ["tests/test_a.py"]), [("tests/test_a.py", b"a")])
            for fel in (["tests/lank_test.py"], ["tests/test_stor.py"], ["../tests/test_a.py"], ["/etc/test_x.py"],
                        ["cloud/molnbygge.py"], ["tests/db/test_b.py"], ["cloud/test_workflow_secret_discovery.py"],
                        [f"tests/test_{i}.py" for i in range(qt.MAX_FILER + 1)]):
                with self.assertRaises(qt.Stopp, msg=str(fel)):
                    qt.las_testfiler(rot, fel)

    def test_nekade_monster(self):
        for ok in ("tests/test_ny.py", "cloud/test_ny.py", "sites-admin/test-ny.cjs", "supabase/functions/vaxel/ny_test.ts"):
            self.assertTrue(qt.tillaten_testfil(ok), ok)
        for nej in ("tests/db/x.sql", "tests/db/test_x.py", "cloud/test_workflow_x.py", "tests/selftest.sh",
                    "tests/db/selftest.sh", "cloud/ny.py"):
            self.assertFalse(qt.tillaten_testfil(nej), nej)


class Publicera(unittest.TestCase):
    def svar(self, finns=(), **kw):
        kw.setdefault("labels", ["qodo-pilot"])
        return {
            ("GET", r"/pulls/7"): (200, pr(**kw)),
            ("GET", rf"/git/commits/{SHA}"): (200, {"tree": {"sha": "t" * 40}}),
            ("GET", r"/git/trees/t{40}\?recursive=1"): (200, {"truncated": False, "tree": [{"path": p} for p in ("cloud/molnbygge.py", *finns)]}),
            ("POST", r"/git/blobs"): (201, {"sha": "b" * 40}),
            ("POST", r"/git/trees"): (201, {"sha": "c" * 40}),
            ("POST", r"/git/commits"): (201, {"sha": "d" * 40}),
            ("PATCH", r"/git/refs/heads/zeus/s-1234abcd-99"): (200, {}),
            ("POST", r"/issues/7/comments"): (201, {}),
        }

    def test_en_egen_commit_med_nya_tester_ovanpa_exakt_head(self):
        gh, f = github(self.svar())
        ut = qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 4, [("tests/test_a.py", b"def test(): pass\n")], "https://x/run")
        self.assertEqual(ut, {"commit": "d" * 40, "filer": ["tests/test_a.py"], "nummer": 4})
        commit = next(b for m, v, b in f.anrop if (m, v) == ("POST", "/git/commits"))
        self.assertEqual(commit["parents"], [SHA])
        self.assertTrue(commit["message"].startswith("tester (Qodo-pilot)\n"))
        self.assertEqual(next(b for m, v, b in f.anrop if m == "PATCH"), {"sha": "d" * 40, "force": False})
        blob = next(b for m, v, b in f.anrop if v == "/git/blobs")
        self.assertEqual(base64.b64decode(blob["content"]), b"def test(): pass\n")
        self.assertFalse(any("merge" in v for _, v, _ in f.anrop), "piloten mergar aldrig")
        self.assertFalse(any(v.endswith("/reviews") for _, v, _ in f.anrop), "piloten godkänner aldrig")
        self.assertFalse(any("heads/main" in v for _, v, _ in f.anrop))
        self.assertFalse(any(v.endswith("/labels") for _, v, _ in f.anrop), "platsen togs redan i platsjobbet")
        self.assertIn("4/5", next(b for m, v, b in f.anrop if v == "/issues/7/comments")["body"])

    def test_en_befintlig_sokvag_i_head_skrivs_aldrig_over(self):
        gh, f = github(self.svar(finns=("tests/test_a.py",)))
        with self.assertRaisesRegex(qt.Stopp, "redan finns i head"):
            qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [("tests/test_a.py", b"ny")])
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])

    def test_utan_tester_redovisas_ordern_men_inget_skrivs_i_grenen(self):
        gh, f = github(self.svar())
        ut = qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 1, [])
        self.assertIsNone(ut["commit"])
        self.assertFalse(any(v.startswith("/git/") for _, v, _ in f.anrop))

    def test_femte_platsen_lamnar_beslutet_till_agaren(self):
        gh, f = github(self.svar())
        qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 5, [])
        kommentar = next(b for m, v, b in f.anrop if v == "/issues/7/comments")["body"]
        self.assertIn("5/5", kommentar)
        self.assertIn("ägaren beslutar", kommentar)

    def test_andrad_pr_eller_saknad_plats_skriver_ingenting(self):
        for kw in (dict(sha="e" * 40), dict(ref="zeus/annan"), dict(state="closed"), dict(labels=[])):
            gh, f = github(self.svar(**kw))
            with self.assertRaises(qt.Stopp, msg=str(kw)):
                qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 1, [("tests/test_a.py", b"a")])
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], str(kw))
        for ref, sha, nr in (("main", SHA, 1), ("zeus/s-1", "x", 1), ("zeus/../main", SHA, 1), ("zeus/s-1", SHA, 6), ("zeus/s-1", SHA, 0)):
            gh, f = github(self.svar())
            with self.assertRaises(qt.Stopp):
                qt.publicera(gh, 7, ref, sha, nr, [])
            self.assertEqual(f.anrop, [])


class Huvudprogram(unittest.TestCase):
    def test_stopp_ger_kod_1_utan_nycklar_i_loggen(self):
        with patch("cloud.qodo_tester.plats", side_effect=qt.Stopp("nej " + TOKEN)), patch("sys.stderr") as err:
            kod = qt.main(["plats", "--pr", "7"], env={"GITHUB_TOKEN": TOKEN, "GITHUB_RUN_ID": "55"})
        self.assertEqual(kod, 1)
        self.assertNotIn(TOKEN, "".join(str(c) for c in err.write.call_args_list))

    def test_plats_far_sin_egen_korning_och_skriver_utdata(self):
        with tempfile.TemporaryDirectory() as d:
            ut = Path(d) / "out"
            plan = {"pr": 7, "ref": "zeus/s-1", "sha": SHA, "andrade": ["a.py"], "nummer": 2}
            with patch("cloud.qodo_tester.plats", return_value=plan) as p, patch.dict("os.environ", {"GITHUB_OUTPUT": str(ut)}):
                self.assertEqual(qt.main(["plats", "--pr", "7"], env={"GITHUB_TOKEN": TOKEN, "GITHUB_RUN_ID": "55"}), 0)
            self.assertEqual(p.call_args.args[1:], (7, 55))
            rader = ut.read_text().splitlines()
            self.assertIn('andrade=["a.py"]', rader)
            self.assertIn("nummer=2", rader)

    def test_kor_paketerar_nya_testfiler_for_publiceringsjobbet(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / "pr" / "tests").mkdir(parents=True)
            (d / "pr" / "tests" / "test_q.py").write_text("q")
            with patch("cloud.qodo_tester.kor_qodo", return_value=["tests/test_q.py"]):
                kod = qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(d / "pr"), "--ut", str(d / "ut")],
                              env={"QODO_API_KEY": NYCKEL})
            self.assertEqual(kod, 0)
            self.assertEqual(json.loads((d / "ut" / "resultat.json").read_text()), ["tests/test_q.py"])
            self.assertEqual((d / "ut" / "filer" / "tests" / "test_q.py").read_text(), "q")


class Arbetsflodet(unittest.TestCase):
    text = (ROOT / ".github" / "workflows" / "zeus-qodo-tester.yml").read_text(encoding="utf-8")

    def jobb(self):
        delar = re.split(r"\n  (plats|testa|publicera):\n", self.text)
        return dict(zip(delar[1::2], delar[2::2]))

    def test_bara_manuell_start_fran_main(self):
        kod = "\n".join(r for r in self.text.splitlines() if not r.lstrip().startswith("#"))
        self.assertNotRegex(kod, r"pull_request(_target)?\s*:|schedule\s*:|push\s*:")
        self.assertIn("workflow_dispatch:", kod)
        self.assertEqual(kod.count("if: github.ref == 'refs/heads/main'"), 3)
        self.assertEqual(kod.count("ref: main"), 3)
        self.assertEqual(kod.count("persist-credentials: false"), 4)

    def test_platsen_tas_i_ett_eget_forsta_jobb_fore_qodo(self):
        j = self.jobb()
        self.assertEqual(list(j), ["plats", "testa", "publicera"])
        self.assertIn("name: plats\n", j["plats"])
        self.assertIn("issues: write", j["plats"])
        self.assertIn("actions: read", j["plats"])
        self.assertIn("qodo_tester.py plats", j["plats"])
        self.assertIn("needs: plats", j["testa"])
        self.assertIn("needs: [plats, testa]", j["publicera"])

    def test_nycklarna_ar_atskilda_per_jobb(self):
        j = self.jobb()
        self.assertNotIn("github.token", j["testa"], "Qodo-jobbet har ingen GitHub-token")
        self.assertIn("permissions:\n      contents: read\n    steps:", j["testa"])
        self.assertIn("QODO_API_KEY: ${{ secrets.QODO_API_KEY }}", j["testa"])
        self.assertIn("npm ci --ignore-scripts", j["testa"])
        self.assertNotIn("npx", self.text)
        for namn in ("plats", "publicera"):
            self.assertNotIn("QODO_API_KEY", j[namn])
            self.assertNotIn("environment:", j[namn])
        self.assertIn("contents: write", j["publicera"])
        self.assertNotIn("SUPABASE", self.text)
        self.assertEqual(self.text.count("secrets."), 1)

    def test_actions_ar_lasta(self):
        for u in re.findall(r"uses: (\S+)", self.text):
            self.assertRegex(u, r"@[0-9a-f]{40}$")

    def test_inte_obligatorisk_kontroll(self):
        kontrakt = (ROOT / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8")
        self.assertNotIn("qodo", kontrakt.lower())


if __name__ == "__main__":
    unittest.main()
