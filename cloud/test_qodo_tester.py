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


def sok(*nr):
    return 200, {"items": [{"number": n} for n in nr]}


class Forbered(unittest.TestCase):
    def test_godkand_byggorder_far_plan_med_andrade_filer_utan_tester(self):
        gh, f = github({
            ("GET", r"/pulls/7"): (200, pr()),
            ("GET", r"search/issues\?.*label:qodo-pilot.*"): sok(1, 2),
            ("GET", r"/pulls/7/files\?per_page=100"): (200, [
                {"filename": "cloud/molnbygge.py", "status": "modified"},
                {"filename": "cloud/test_molnbygge.py", "status": "modified"},
                {"filename": "gammal.py", "status": "removed"}]),
        })
        plan = qt.forbered(gh, 7)
        self.assertEqual(plan, {"pr": 7, "ref": "zeus/s-1234abcd-99", "sha": SHA, "andrade": ["cloud/molnbygge.py"], "nummer": 3})
        self.assertTrue(all(m == "GET" for m, _, _ in f.anrop), "förberedelsen skriver ingenting")

    def test_nekar_fel_pr(self):
        fall = [
            (pr(state="closed"), "inte öppen"),
            (pr(base="dev"), "mot main"),
            (pr(repo="annan/fork"), "annat repo"),
            (pr(ref="claude/x"), "byggorders gren"),
            (pr(ref="zeus/../main"), "byggorders gren"),
            (pr(sha="x"), "oväntad head"),
            (pr(labels=["qodo-pilot"]), "redan i piloten"),
        ]
        for data, text in fall:
            gh, _ = github({("GET", r"/pulls/7"): (200, data), ("GET", r"search/issues\?.*"): sok()})
            with self.assertRaisesRegex(qt.Stopp, text):
                qt.forbered(gh, 7)

    def test_piloten_stannar_efter_fem_ordrar(self):
        gh, f = github({("GET", r"/pulls/7"): (200, pr()), ("GET", r"search/issues\?.*"): sok(1, 2, 3, 4, 5)})
        with self.assertRaisesRegex(qt.Stopp, "piloten är klar: 5 av 5.*Ägaren beslutar"):
            qt.forbered(gh, 7)
        self.assertFalse(any("files" in v for _, v, _ in f.anrop))

    def test_bara_tester_i_pr_ger_inget_uppdrag(self):
        gh, _ = github({("GET", r"/pulls/7"): (200, pr()), ("GET", r"search/issues\?.*"): sok(),
                        ("GET", r"/pulls/7/files.*"): (200, [{"filename": "tests/test_x.py", "status": "added"}])})
        with self.assertRaisesRegex(qt.Stopp, "inga filer utom tester"):
            qt.forbered(gh, 7)


class FalskProcess:
    def __init__(self, gora=None, kod=0, ut=b"klart", timeout=False):
        self.gora, self.returncode, self.ut, self.timeout, self.pid = gora, kod, ut, timeout, 999999

    def communicate(self, timeout=None):
        if self.timeout:
            raise subprocess.TimeoutExpired("npx", timeout)
        if self.gora:
            self.gora()
        return self.ut, None


class KorQodo(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.rot = Path(self.tmp.name)
        (self.rot / "cloud").mkdir()
        (self.rot / "cloud" / "molnbygge.py").write_text("x = 1\n")
        (self.rot / ".git").mkdir()
        (self.rot / ".git" / "HEAD").write_text("ref")

    def kor(self, gora=None, **kw):
        anrop = {}

        def popen(cmd, **k):
            anrop.update(cmd=cmd, **k)
            return FalskProcess(gora, **kw)
        with patch("cloud.qodo_tester.os.killpg"):
            ut = qt.kor_qodo(self.rot, ["cloud/molnbygge.py"], NYCKEL, run=popen)
        return ut, anrop

    def test_bara_qodo_nyckeln_i_miljon_och_ci_lage(self):
        def skriv():
            (self.rot / "cloud" / "test_molnbygge_qodo.py").write_text("def test_x(): pass\n")
        with patch.dict("os.environ", {"GITHUB_TOKEN": TOKEN, "SUPABASE_SERVICE_ROLE_KEY": "srk"}):
            ut, anrop = self.kor(skriv)
        self.assertEqual(ut, ["cloud/test_molnbygge_qodo.py"])
        self.assertEqual(anrop["cmd"][:5], ["npx", "--yes", qt.QODO_PAKET, "--ci", "--yes"])
        self.assertIn("cloud/molnbygge.py", anrop["cmd"][5])
        self.assertEqual(anrop["env"]["QODO_API_KEY"], NYCKEL)
        self.assertNotIn("GITHUB_TOKEN", anrop["env"])
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", anrop["env"])
        self.assertTrue(anrop["start_new_session"], "Qodo körs i en egen processgrupp som dödas efteråt")
        self.assertEqual(anrop["cwd"], str(self.rot))

    def test_andring_utanfor_testfiler_ger_ingen_commit(self):
        def fuska():
            (self.rot / "cloud" / "molnbygge.py").write_text("x = 2\n")
            (self.rot / "cloud" / "test_ok.py").write_text("ok\n")
        with self.assertRaisesRegex(qt.Stopp, "annat än testfiler.*cloud/molnbygge.py"):
            self.kor(fuska)
        for namn in (".github/workflows/x.yml", "supabase/migrations/999_x.sql"):
            def ny(n=namn):
                (self.rot / n).parent.mkdir(parents=True, exist_ok=True)
                (self.rot / n).write_text("x")
            with self.assertRaisesRegex(qt.Stopp, "annat än testfiler"):
                self.kor(ny)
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
            qt.kor_qodo(self.rot, ["a"], "", run=lambda *a, **k: self.fail("Qodo startades utan nyckel"))


class LasTestfiler(unittest.TestCase):
    def test_bara_vanliga_testfiler_inom_mappen(self):
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            (rot / "tests").mkdir()
            (rot / "tests" / "test_a.py").write_text("a")
            (rot / "tests" / "lank_test.py").symlink_to("/etc/passwd")
            (rot / "tests" / "test_stor.py").write_bytes(b"x" * (qt.MAX_BYTE_PER_FIL + 1))
            self.assertEqual(qt.las_testfiler(rot, ["tests/test_a.py"]), [("tests/test_a.py", b"a")])
            for fel in (["tests/lank_test.py"], ["tests/test_stor.py"], ["../tests/test_a.py"], ["/etc/test_x.py"],
                        ["cloud/molnbygge.py"], [f"tests/test_{i}.py" for i in range(qt.MAX_FILER + 1)]):
                with self.assertRaises(qt.Stopp, msg=str(fel)):
                    qt.las_testfiler(rot, fel)


class Publicera(unittest.TestCase):
    def svar(self, **kw):
        s = {
            ("GET", r"/pulls/7"): (200, pr(**kw)),
            ("GET", r"search/issues\?.*"): sok(1, 2, 3),
            ("POST", r"/issues/7/labels"): (200, [{"name": "qodo-pilot"}]),
            ("GET", rf"/git/commits/{SHA}"): (200, {"tree": {"sha": "t" * 40}}),
            ("POST", r"/git/blobs"): (201, {"sha": "b" * 40}),
            ("POST", r"/git/trees"): (201, {"sha": "c" * 40}),
            ("POST", r"/git/commits"): (201, {"sha": "d" * 40}),
            ("PATCH", r"/git/refs/heads/zeus/s-1234abcd-99"): (200, {}),
            ("POST", r"/issues/7/comments"): (201, {}),
        }
        return s

    def test_en_egen_commit_ovanpa_exakt_head_som_bara_flyttas_framat(self):
        gh, f = github(self.svar())
        ut = qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, [("tests/test_a.py", b"def test(): pass\n")], "https://x/run")
        self.assertEqual(ut, {"commit": "d" * 40, "filer": ["tests/test_a.py"], "nummer": 4})
        metoder = [(m, v) for m, v, _ in f.anrop]
        self.assertLess(metoder.index(("POST", "/issues/7/labels")), metoder.index(("POST", "/git/blobs")),
                        "platsen i piloten tas innan något skrivs")
        commit = next(b for m, v, b in f.anrop if (m, v) == ("POST", "/git/commits"))
        self.assertEqual(commit["parents"], [SHA])
        self.assertTrue(commit["message"].startswith("tester (Qodo-pilot)\n"))
        ref = next(b for m, v, b in f.anrop if m == "PATCH")
        self.assertEqual(ref, {"sha": "d" * 40, "force": False})
        blob = next(b for m, v, b in f.anrop if v == "/git/blobs")
        self.assertEqual(base64.b64decode(blob["content"]), b"def test(): pass\n")
        self.assertFalse(any("merge" in v for _, v, _ in f.anrop), "piloten mergar aldrig")
        self.assertFalse(any(v.endswith("/reviews") for _, v, _ in f.anrop), "piloten godkänner aldrig")
        self.assertFalse(any("heads/main" in v for _, v, _ in f.anrop))
        kommentar = next(b for m, v, b in f.anrop if v == "/issues/7/comments")["body"]
        self.assertIn("4/5", kommentar)

    def test_utan_tester_raknas_ordern_men_inget_skrivs_i_grenen(self):
        gh, f = github(self.svar())
        ut = qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, [])
        self.assertIsNone(ut["commit"])
        self.assertFalse(any(v.startswith("/git/") for _, v, _ in f.anrop))
        self.assertIn(("POST", "/issues/7/labels"), [(m, v) for m, v, _ in f.anrop])

    def test_femte_ordern_lamnar_beslutet_till_agaren(self):
        s = self.svar()
        s[("GET", r"search/issues\?.*")] = sok(1, 2, 3, 4)
        gh, f = github(s)
        qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, [])
        kommentar = next(b for m, v, b in f.anrop if v == "/issues/7/comments")["body"]
        self.assertIn("5/5", kommentar)
        self.assertIn("ägaren beslutar", kommentar)

    def test_andrad_pr_full_pilot_eller_redan_med_skriver_ingenting(self):
        fall = [(dict(sha="e" * 40), {}), (dict(ref="zeus/annan"), {}), (dict(state="closed"), {}),
                (dict(labels=["qodo-pilot"]), {}), ({}, {("GET", r"search/issues\?.*"): sok(1, 2, 3, 4, 5)})]
        for kw, extra in fall:
            s = self.svar(**kw)
            s.update(extra)
            gh, f = github(s)
            with self.assertRaises(qt.Stopp):
                qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, [("tests/test_a.py", b"a")])
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], str(kw))
        for ref, sha in (("main", SHA), ("zeus/s-1", "x"), ("zeus/../main", SHA)):
            gh, f = github(self.svar())
            with self.assertRaises(qt.Stopp):
                qt.publicera(gh, 7, ref, sha, [])
            self.assertEqual(f.anrop, [])


class Huvudprogram(unittest.TestCase):
    def test_stopp_ger_kod_1_utan_nycklar_i_loggen(self):
        with tempfile.TemporaryDirectory() as d, patch("cloud.qodo_tester.forbered", side_effect=qt.Stopp("nej " + TOKEN)), \
                patch("sys.stderr") as err:
            kod = qt.main(["forbered", "--pr", "7", "--plan", str(Path(d) / "p.json")], env={"GITHUB_TOKEN": TOKEN})
        self.assertEqual(kod, 1)
        self.assertNotIn(TOKEN, "".join(str(c) for c in err.write.call_args_list))

    def test_kor_paketerar_testfilerna_for_publiceringsjobbet(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / "pr" / "tests").mkdir(parents=True)
            (d / "pr" / "tests" / "test_q.py").write_text("q")
            (d / "plan.json").write_text(json.dumps({"andrade": ["a.py"]}))
            with patch("cloud.qodo_tester.kor_qodo", return_value=["tests/test_q.py"]):
                kod = qt.main(["kor", "--plan", str(d / "plan.json"), "--dir", str(d / "pr"), "--ut", str(d / "ut")],
                              env={"QODO_API_KEY": NYCKEL})
            self.assertEqual(kod, 0)
            self.assertEqual(json.loads((d / "ut" / "resultat.json").read_text()), ["tests/test_q.py"])
            self.assertEqual((d / "ut" / "filer" / "tests" / "test_q.py").read_text(), "q")


class Arbetsflodet(unittest.TestCase):
    text = (ROOT / ".github" / "workflows" / "zeus-qodo-tester.yml").read_text(encoding="utf-8")

    def test_bara_manuell_start_fran_main(self):
        kod = "\n".join(r for r in self.text.splitlines() if not r.lstrip().startswith("#"))
        self.assertNotRegex(kod, r"pull_request(_target)?\s*:|schedule\s*:|push\s*:")
        self.assertIn("workflow_dispatch:", kod)
        self.assertEqual(kod.count("if: github.ref == 'refs/heads/main'"), 2)
        self.assertEqual(kod.count("ref: main"), 2)
        self.assertEqual(kod.count("persist-credentials: false"), 3)

    def test_nycklarna_ar_atskilda_per_steg_och_jobb(self):
        testa, publicera = self.text.split("\n  publicera:\n")
        self.assertIn("permissions:\n      contents: read\n      pull-requests: read\n      issues: read\n", testa)
        self.assertNotIn("write", testa)
        self.assertIn("contents: write", publicera)
        self.assertNotIn("QODO_API_KEY", publicera)
        self.assertNotIn("environment:", publicera)
        steg = testa.split("      - ")
        qodo = next(s for s in steg if "qodo_tester.py kor" in s)
        self.assertIn("QODO_API_KEY: ${{ secrets.QODO_API_KEY }}", qodo)
        self.assertNotIn("github.token", qodo)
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
