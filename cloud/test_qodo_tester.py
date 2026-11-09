"""Prov för Qodo-piloten (cloud/qodo_tester.py). Qodo Command och GitHub är attrapper: inget nätverk."""
import base64
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from cloud import qodo_tester as qt

ROOT = Path(__file__).resolve().parents[1]
SHA = "a" * 40
NYCKEL = "qodo-hemlig-0123456789"
TOKEN = "ghs-hemlig-abcdef"
# P2 (granskningen av e6cd6a0): sökvägar som inte är i normal form. Varje variant skulle annars gå förbi de förankrade
# mönstren i NEKADE eller jämförelsen med befintliga filer.
ONORMALISERADE = (
    "./tests/db/test_x.py", "tests//db/test_x.py", "tests/./db/test_x.py", "cloud//test_workflow_x.py",
    "cloud/./test_workflow_x.py", "tests/../tests/db/test_x.py", "tests\\db\\x_test.py", "tests\\test_x.py",
    "", "/tests/test_x.py", "//tests/test_x.py", "tests/test_x.py/", "./tests/test_a.py", "tests//test_a.py",
    "tests/cafe\u0301_test.py", "tests/cafe\u0301/test_x.py",
)
RUNS = r"/actions/workflows/zeus-qodo-tester\.yml/runs\?status=completed&per_page=100&page=1"


def kodningar(nyckel):
    """228: nyckeln som en PR skulle kunna lägga den i en testfil. Varje form ska nekas."""
    r = nyckel.encode()
    ut = {"klartext": r, "hex": r.hex().encode(), "HEX": r.hex().upper().encode(), "baklänges": r[::-1],
          "utf-16": nyckel.encode("utf-16-le"), "procent": "%".join([""] + [f"{b:02X}" for b in r]).encode()}
    for fore in ("", "x", "xy"):
        for efter in ("", "z", "zz"):
            ut[f"base64 {fore!r}+{efter!r}"] = base64.b64encode((fore + nyckel + efter).encode())
            ut[f"urlsafe {fore!r}+{efter!r}"] = base64.urlsafe_b64encode((fore + nyckel + efter).encode()).rstrip(b"=")
    return ut


def publicera(*a, **k):
    k.setdefault("nyckel", NYCKEL)
    return qt.publicera(*a, **k)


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

    def test_rakningen_laser_nasta_sida_nar_en_sida_ar_full(self):
        # P3-5: sida 1 har 100 körningar men bara tre tagna platser; sida 2 har två till. Fem tagna: ingen plats.
        s = self.svar()
        sida1 = [(300 + i, "success" if i < 3 else "failure") for i in range(100)]
        s.update(korningar(*sida1))
        s[("GET", RUNS.replace("&page=1", "&page=2"))] = (200, {"workflow_runs": [{"id": 401}, {"id": 402}]})
        for i in (401, 402):
            s[("GET", rf"/actions/runs/{i}/jobs\?filter=all&per_page=100")] = (200, {"jobs": [{"name": "plats", "conclusion": "success"}]})
        gh, f = github(s)
        with self.assertRaisesRegex(qt.Stopp, "5 av 5 platser"):
            qt.plats(gh, 7)
        self.assertIn(("GET", RUNS.replace("\\", "").replace("&page=1", "&page=2")), [(m, v) for m, v, _ in f.anrop])
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])
        # Är alla sidor fulla stannar räkningen hellre än att räkna för lågt.
        s = self.svar()
        for sida in range(1, qt.MAX_KORNINGAR_SIDOR + 1):
            s[("GET", RUNS.replace("&page=1", f"&page={sida}"))] = (200, {"workflow_runs": [{"id": 1} for _ in range(100)]})
        s[("GET", r"/actions/runs/1/jobs\?filter=all&per_page=100")] = (200, {"jobs": []})
        gh, f = github(s)
        with self.assertRaisesRegex(qt.Stopp, "för många körningar"):
            qt.plats(gh, 7)
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])

    def test_en_korning_dar_qodo_aldrig_startade_raknas_inte(self):
        # P2-1 (granskningen av 997e5c0): föll testa före Qodo-steget (t.ex. i npm ci) lämnades nyckeln aldrig ut.
        def testa(slutsats, steg):
            return {"name": "testa", "conclusion": slutsats, "steps": steg}
        skippat = [{"name": "Installera Qodo Command", "status": "completed", "conclusion": "failure"},
                   {"name": qt.QODO_STEG, "status": "completed", "conclusion": "skipped"}]
        slappt = {"name": "slapp", "conclusion": "success"}
        fall = {
            101: [testa("failure", skippat), slappt],                                             # räknas inte
            102: [testa("failure", [{"name": qt.QODO_STEG, "status": "completed", "conclusion": "failure"}])],
            103: [testa("success", [{"name": qt.QODO_STEG, "status": "completed", "conclusion": "success"}])],
            104: [testa("failure", skippat), testa("failure", skippat), slappt],                 # omkörning
            105: [testa("failure", [])],                                                          # inga steg
        }
        s = self.svar(*[(i, "success") for i in fall])
        for i, jobb in fall.items():
            s[("GET", rf"/actions/runs/{i}/jobs\?filter=all&per_page=100")] = (200, {"jobs": [{"name": "plats", "conclusion": "success"}, *jobb]})
        gh, _ = github(s)
        self.assertEqual(qt.pilotkorningar(gh), [102, 103, 104, 105])
        self.assertEqual(qt.plats(gh, 7)["nummer"], 5)
        # Avbrutet testjobb, ett steg som inte är klart eller ett annat stegnamn räknas: hellre en plats för mycket.
        for jobb in ([testa("cancelled", skippat)], [testa("failure", [dict(skippat[1], status="in_progress")])],
                     [testa("failure", [dict(skippat[1], name="annat")])]):
            self.assertFalse(qt.qodo_startade_aldrig([{"name": "plats", "conclusion": "success"}, *jobb]), jobb)
        self.assertTrue(qt.qodo_startade_aldrig([{"name": "plats", "conclusion": "success"}, testa("failure", skippat)]))

    def test_en_hoppad_qodo_korning_raknas_tills_etiketten_bevisligen_togs_bort(self):
        # Qodo #562 (Medium 2): räknas körningen bort bara för att Qodo-steget hoppades över, men slapp misslyckades
        # med att ta bort etiketten, står PR:en kvar med etiketten (plats nekar den) medan platsen inte räknas.
        # Körningen räknas bort bara när exakt ett slapp-jobb lyckades: då togs etiketten bort (200 eller 404).
        skippat = [{"name": "Installera Qodo Command", "status": "completed", "conclusion": "failure"},
                   {"name": qt.QODO_STEG, "status": "completed", "conclusion": "skipped"}]

        def jobb(*slapp):
            return [{"name": "plats", "conclusion": "success"},
                    {"name": "testa", "conclusion": "failure", "steps": skippat},
                    *[{"name": "slapp", "conclusion": k} for k in slapp]]
        fall = {201: jobb("success"), 202: jobb("failure"), 203: jobb(), 204: jobb("cancelled"), 205: jobb("skipped"),
                206: jobb("success", "success")}
        s = self.svar(*[(i, "success") for i in fall])
        for i, j in fall.items():
            s[("GET", rf"/actions/runs/{i}/jobs\?filter=all&per_page=100")] = (200, {"jobs": j})
        gh, _ = github(s)
        self.assertEqual(qt.pilotkorningar(gh), [202, 203, 204, 205, 206])
        # Och slapp misslyckas (jobbet fallerar) när GitHub nekar borttagningen av etiketten.
        for kod in (403, 422, 500):
            g, f = github({("GET", r"/actions/runs/202/jobs\?filter=all&per_page=100"): (200, {"jobs": jobb()}),
                           ("DELETE", r"/issues/7/labels/qodo-pilot"): (kod, {"message": "nej"})})
            with self.assertRaisesRegex(qt.Stopp, f"GitHub svarade {kod} på DELETE"):
                qt.slapp(g, 7, 202)
            with patch("cloud.qodo_tester.GitHub", return_value=g), patch("sys.stderr"):
                self.assertEqual(qt.main(["slapp", "--pr", "7"], env={"GITHUB_TOKEN": TOKEN, "GITHUB_RUN_ID": "202"}), 1)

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


class FalskIsolering:
    """Isoleringen utan sudo: kopiorna görs lokalt och varje steg loggas i ordning."""
    node = "/usr/bin/node"

    def __init__(self, bas):
        self.bas, self.logg = Path(bas), []

    def forbered(self, rot, qodo_rot):
        self.logg.append("forbered")
        shutil.copytree(rot, self.bas / "arbete", symlinks=True)
        return self.bas / "arbete", Path("/iso/qodo")

    def kommando(self, cmd):
        return ["sudo", "-u", "zeus-qodo", "--", *cmd]

    def stoppa(self):
        self.logg.append("stoppa")

    def stang_natet(self):
        self.logg.append("nät")

    nekat = ()

    def nekade(self):
        raise AssertionError("kor_qodo får aldrig läsa de nekade namnen (bara antalet)")

    def antal_nekade(self):
        return len(self.nekat)

    def hemta(self, arbete, behall):
        self.logg.append("hemta")
        bild = qt.ogonblicksbild(arbete)
        return bild, {k: (Path(arbete) / k).read_bytes() for k in bild
                      if behall(k) and not bild[k].startswith("symlink:")}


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
        self.bin = Path(self.tmp.name) / "qodo" / "node_modules" / "@qodo" / "command" / "bin" / "qodo.js"
        self.bin.parent.mkdir(parents=True)
        self.bin.write_text("// attrapp")

    def kor(self, gora=None, **kw):
        anrop = {}
        self.iso = FalskIsolering(Path(self.tmp.name) / ("iso" + str(len(list(Path(self.tmp.name).glob("iso*"))))))

        def popen(cmd, **k):
            anrop.update(cmd=cmd, **k)
            self.iso.logg.append("qodo")
            return FalskProcess(gora, **kw)
        ut, self.paket = qt.kor_qodo(self.rot, ["cloud/molnbygge.py"], NYCKEL, run=popen, qodo_bin=self.bin,
                                        isolering=self.iso)
        return ut, anrop

    def test_antalet_nekade_anslutningar_star_i_stoppet_nar_qodo_faller(self):
        # Qodo #562 (Medium 1): faller Qodo (kod skild från 0) står antalet anslutningar som nätspärren nekade i
        # Stopp-meddelandet. Inga värdnamn: de kan bära nyckeln (granskningarna av 2eecda2 och 975f6a0).
        iso = FalskIsolering(Path(self.tmp.name) / "isoN")
        iso.nekat = ("telemetri.example", "annan.example")

        def popen(cmd, **k):
            return FalskProcess(kod=2)
        with patch("builtins.print"), self.assertRaises(qt.Stopp) as fel:
            qt.kor_qodo(self.rot, ["cloud/molnbygge.py"], NYCKEL, run=popen, qodo_bin=self.bin, isolering=iso)
        self.assertEqual(str(fel.exception), "Qodo avslutade med kod 2; nätspärren nekade 2 anslutningar")
        self.assertNotIn("example", str(fel.exception))
        self.assertEqual(iso.logg[-2:], ["stoppa", "nät"], "antalet läses efter att nätet stängts")
        iso.nekat = ()
        with patch("builtins.print"), self.assertRaises(qt.Stopp) as fel:
            qt.kor_qodo(self.rot, ["cloud/molnbygge.py"], NYCKEL, run=popen, qodo_bin=self.bin,
                        isolering=FalskIsolering(Path(self.tmp.name) / "isoM"))
        self.assertEqual(str(fel.exception), "Qodo avslutade med kod 2")

    def test_runnern_vantar_kortare_an_sandladans_tidsgrans(self):
        # Qodo #562 (Low 3): RuntimeMaxSec=QODO_TIMEOUT_S dödade Qodo innan runnerns väntan tog slut, så en Qodo som
        # hängde rapporterades som "avslutade med kod N". Nu går runnerns tidsgräns ut först.
        self.assertLess(qt.QODO_VANTA_S, qt.QODO_TIMEOUT_S)
        self.assertEqual(qt.QODO_TIMEOUT_S, 20 * 60, "sandlådans tidsgräns är oförändrad")
        tider = []

        class Proc(FalskProcess):
            def communicate(self, timeout=None):
                tider.append(timeout)
                raise subprocess.TimeoutExpired("node", timeout)
        iso = FalskIsolering(Path(self.tmp.name) / "isoT")
        with patch("builtins.print"), self.assertRaisesRegex(qt.Stopp, "svarade inte inom"):
            qt.kor_qodo(self.rot, ["cloud/molnbygge.py"], NYCKEL, run=lambda cmd, **k: Proc(), qodo_bin=self.bin,
                        isolering=iso)
        self.assertEqual(tider, [qt.QODO_VANTA_S])
        self.assertEqual(iso.logg[-2:], ["stoppa", "nät"])

    def test_bara_nya_tillatna_testfiler_halls_i_minnet(self):
        # Qodo #562 (Low 4): behall gällde varje ny fil; nu bara nya tillåtna testfiler. Andra nya filer stoppar ändå.
        sett = []
        iso = FalskIsolering(Path(self.tmp.name) / "isoB")
        hemta = iso.hemta

        def spion(arbete, behall):
            sett.extend((n, behall(n)) for n in ("tests/test_ny.py", "ny.bin", "cloud/molnbygge.py", "tests/db/test_x.py"))
            return hemta(arbete, behall)
        iso.hemta = spion
        with patch("builtins.print"):
            qt.kor_qodo(self.rot, ["cloud/molnbygge.py"], NYCKEL, run=lambda cmd, **k: FalskProcess(), qodo_bin=self.bin,
                        isolering=iso)
        self.assertEqual(sett, [("tests/test_ny.py", True), ("ny.bin", False), ("cloud/molnbygge.py", False),
                                ("tests/db/test_x.py", False)])

    def skriv(self, namn, text="x"):
        # Qodo skriver i isoleringens kopia, aldrig i runnerns utcheckning.
        p = self.iso.bas / "arbete" / namn
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)

    def test_bara_qodo_nyckeln_i_miljon_och_lasta_cli(self):
        with patch.dict("os.environ", {"GITHUB_TOKEN": TOKEN, "SUPABASE_SERVICE_ROLE_KEY": "srk"}):
            ut, anrop = self.kor(lambda: self.skriv("cloud/test_molnbygge_qodo.py", "def test_x(): pass\n"))
        self.assertEqual(ut, ["cloud/test_molnbygge_qodo.py"])
        self.assertEqual(anrop["cmd"][:4], ["sudo", "-u", "zeus-qodo", "--"])
        self.assertEqual(anrop["cmd"][4], "/usr/bin/node")
        self.assertEqual(anrop["cmd"][5:10], ["/iso/qodo/node_modules/@qodo/command/bin/qodo.js", "--ci", "--yes",
                                              "--permissions=rw", "--tools=filesystem"])
        self.assertIn("cloud/molnbygge.py", anrop["cmd"][10])
        self.assertIn("BARA NYA testfiler", anrop["cmd"][10])
        self.assertNotIn(NYCKEL, " ".join(anrop["cmd"]), "nyckeln går aldrig på kommandoraden")
        self.assertEqual(anrop["env"]["QODO_API_KEY"], NYCKEL)
        self.assertNotIn("GITHUB_TOKEN", anrop["env"])
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", anrop["env"])
        self.assertEqual(self.iso.logg, ["forbered", "qodo", "stoppa", "nät", "hemta"])
        self.assertEqual(self.paket, [("cloud/test_molnbygge_qodo.py", b"def test_x(): pass\n")])
        self.assertFalse((self.rot / "cloud" / "test_molnbygge_qodo.py").exists())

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
            qt.kor_qodo(self.rot, ["a"], NYCKEL, run=lambda *a, **k: self.fail("startad utan paket"), qodo_bin=self.rot / "saknas.js",
                        isolering=FalskIsolering(self.tmp.name))

    def test_befintliga_filer_far_aldrig_andras_eller_tas_bort(self):
        for gora in (lambda: self.skriv("cloud/molnbygge.py", "x = 2\n"),
                     lambda: self.skriv("cloud/test_molnbygge.py", "def test_omskriven(): pass\n"),
                     lambda: (self.iso.bas / "arbete" / "cloud" / "test_molnbygge.py").unlink()):
            with self.assertRaisesRegex(qt.Stopp, "ändrade eller tog bort befintliga filer"):
                self.kor(gora)

    def test_nya_filer_utanfor_tillatna_tester_nekas(self):
        for namn in (".github/workflows/x.yml", "supabase/migrations/999_x.sql", "cloud/ny.py",
                     "tests/db/ny_225.sql", "cloud/test_workflow_ny.py", "tests/selftest.sh", "tests/db/selftest.sh"):
            with self.assertRaisesRegex(qt.Stopp, "annat än tillåtna testfiler", msg=namn):
                self.kor(lambda n=namn: self.skriv(n))

    def test_en_ny_symlink_nekas_aven_med_testfilnamn(self):
        # P3-5: namnet är en tillåten testfil, men det är en länk.
        with self.assertRaisesRegex(qt.Stopp, "annat än tillåtna testfiler"):
            self.kor(lambda: (self.iso.bas / "arbete" / "tests" / "test_lank.py").symlink_to("/etc/passwd"))

    def test_nya_filer_som_krockar_i_skiftlage_nekas(self):
        # P2-1: en ny sökväg vars mapp finns med annat skiftläge, eller som bara skiljer i skiftläge från en fil.
        (self.rot / "tests" / "test_finns.py").write_text("x")
        for namn in ("Cloud/test_molnbygge_q.py", "cloud/test_Molnbygge.py", "Tests/test_ny.py"):
            with self.assertRaisesRegex(qt.Stopp, "krockar", msg=namn):
                self.kor(lambda n=namn: self.skriv(n))

    def test_bakstreck_och_namn_utanfor_nfc_nekas(self):
        # P2/P3: på Linux är \\ ett vanligt tecken i ett filnamn, och ett NFD-namn ser ut som ett NFC-namn.
        for namn in ("tests\\db\\x_test.py", "tests\\test_x.py", "tests/cafe\u0301_test.py"):
            with self.assertRaisesRegex(qt.Stopp, "annat än tillåtna testfiler", msg=repr(namn)):
                self.kor(lambda n=namn: self.skriv(n))

    def test_nfc_krock_med_befintlig_fil_nekas(self):
        # Ett befintligt NFD-namn och en ny fil med samma namn i NFC.
        (self.rot / "cloud" / "test_cafe\u0301.py").write_text("x")
        with self.assertRaisesRegex(qt.Stopp, "krockar"):
            self.kor(lambda: self.skriv("cloud/test_caf\u00e9.py"))

    def test_git_mappen_raknas_inte_och_inga_tester_ar_ett_utfall(self):
        ut, _ = self.kor(lambda: (self.iso.bas / "arbete" / ".git" / "HEAD").write_text("annan"))
        self.assertEqual(ut, [])

    def test_fel_och_tidsgrans_stoppar_och_nyckeln_maskas(self):
        with self.assertRaisesRegex(qt.Stopp, "kod 2"):
            self.kor(kod=2)
        with self.assertRaisesRegex(qt.Stopp, f"inom {qt.QODO_VANTA_S // 60} minuter"):
            self.kor(timeout=True)
        with patch("builtins.print") as p:
            self.kor(ut=("läckte " + NYCKEL).encode())
        self.assertNotIn(NYCKEL, " ".join(str(c) for c in p.call_args_list))
        self.assertEqual(self.iso.logg, ["forbered", "qodo", "stoppa", "nät", "hemta"])
        with self.assertRaisesRegex(qt.Stopp, "QODO_API_KEY saknas"):
            qt.kor_qodo(self.rot, ["a"], "", run=lambda *a, **k: self.fail("Qodo startades utan nyckel"), qodo_bin=self.bin)

    def test_fel_och_tidsgrans_dodar_ocksa_allt_och_inget_hamtas(self):
        for kw in ({"kod": 2}, {"timeout": True}):
            with self.assertRaises(qt.Stopp):
                self.kor(**kw)
            self.assertEqual(self.iso.logg, ["forbered", "qodo", "stoppa", "nät"], kw)

    def test_stoppas_aven_nar_qodo_inte_kunde_startas(self):
        self.iso = FalskIsolering(Path(self.tmp.name) / "isox")

        def popen(cmd, **k):
            raise OSError("ingen sudo")
        with self.assertRaises(OSError):
            qt.kor_qodo(self.rot, ["a"], NYCKEL, run=popen, qodo_bin=self.bin, isolering=self.iso)
        self.assertEqual(self.iso.logg, ["forbered", "stoppa", "nät"])

    # ---------------------------------------------------------------- 228: nyckeln i genererade filer

    def test_nyckeln_i_en_genererad_fil_nekas_i_klartext_och_kodad(self):
        for namn, v in kodningar(NYCKEL).items():
            with self.subTest(namn):
                # Qodo skriver i isoleringens kopia (self.iso skapas i kor innan Qodo körs).
                def gora(v=v):
                    fil = self.iso.bas / "arbete" / "tests" / "test_lacka.py"
                    fil.parent.mkdir(parents=True, exist_ok=True)
                    fil.write_bytes(b"X = '" + v + b"'\ndef test(): pass\n")
                with self.assertRaisesRegex(qt.Stopp, "innehåller Qodo-nyckeln") as fel:
                    self.kor(gora)
                self.assertNotIn(NYCKEL, str(fel.exception))

    def test_nyckeln_i_ett_filnamn_nekas_utan_att_namnet_loggas(self):
        with self.assertRaisesRegex(qt.Stopp, "ett filnamn innehåller Qodo-nyckeln") as fel:
            self.kor(lambda: self.skriv(f"tests/test_{NYCKEL}.py", "def test(): pass\n"))
        self.assertNotIn(NYCKEL, str(fel.exception))

    def test_vanliga_tester_och_en_annan_hemlighet_ar_inget_falsklarm(self):
        ut, _ = self.kor(lambda: self.skriv("tests/test_ok.py", "TOKEN = 'ghs-hemlig-abcdef'\nX = 'qodo-hemlig'\ndef test(): pass\n"))
        self.assertEqual(ut, ["tests/test_ok.py"])

    def test_qodos_utdata_loggas_aldrig_med_nyckeln_i_nagon_form(self):
        for namn, v in kodningar(NYCKEL).items():
            with self.subTest(namn), patch("builtins.print") as p:
                self.kor(ut=b"svar " + v + b" slut")
                logg = " ".join(str(c) for c in p.call_args_list).encode()
                self.assertFalse(qt.innehaller_nyckel(logg, NYCKEL), namn)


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
                    "tests/db/selftest.sh", "cloud/ny.py",
                    # P2-1: skiftläget kringgår inte NEKADE.
                    "tests/DB/x.sql", "tests/DB/Selftest.sh", "Cloud/test_workflow_x.py", "cloud/test_Workflow_x.py",
                    "TESTS/db/test_x.py", "tests/SELFTEST.SH"):
            self.assertFalse(qt.tillaten_testfil(nej), nej)

    def test_bara_normaliserade_sokvagar(self):
        for nej in ONORMALISERADE:
            self.assertFalse(qt.normaliserad(nej), repr(nej))
            self.assertFalse(qt.tillaten_testfil(nej), repr(nej))
        for ok in ("tests/test_x.py", "tests/a/test_x.py", "tests/caf\u00e9_test.py", "cloud/test_ny.py"):
            self.assertTrue(qt.normaliserad(ok), ok)
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d)
            (rot / "tests" / "db").mkdir(parents=True)
            (rot / "tests" / "test_a.py").write_text("a")
            (rot / "tests" / "db" / "test_x.py").write_text("x")
            for nej in ONORMALISERADE:
                with self.assertRaises(qt.Stopp, msg=repr(nej)):
                    qt.las_testfiler(rot, [nej])

    def test_krock_jamfor_normaliserat_och_i_nfc(self):
        self.assertEqual(qt.krockar(["./tests/test_a.py", "tests//test_a.py"], ["tests/test_a.py"]),
                         ["./tests/test_a.py", "tests//test_a.py"])
        # Samma namn i NFC och NFD krockar, åt båda hållen.
        self.assertEqual(qt.krockar(["tests/caf\u00e9/test_a.py"], ["tests/cafe\u0301/test_b.py"]), ["tests/caf\u00e9/test_a.py"])
        self.assertEqual(qt.krockar(["tests/caf\u00e9_test.py"], ["tests/cafe\u0301_test.py"]), ["tests/caf\u00e9_test.py"])
        self.assertEqual(qt.krockar(["tests/Caf\u00e9_test.py"], ["tests/cafe\u0301_test.py"]), ["tests/Caf\u00e9_test.py"])

    def test_under_tests_kravs_ett_testfilnamn(self):
        # P3-2: tests/ tar inte emot vad som helst.
        for ok in ("tests/test_x.py", "tests/a/b/test_x.py", "tests/x.test.mjs", "tests/a/x.test.js", "tests/test_x.mjs"):
            self.assertTrue(qt.tillaten_testfil(ok), ok)
        for nej in ("tests/x.py", "tests/hjalp.py", "tests/a/data.json", "tests/x.sh", "tests/x.txt", "tests/a/x.cjs",
                    "tests/kontrakt.mjs", "tests/.env"):
            self.assertFalse(qt.tillaten_testfil(nej), nej)

    def test_python_laddar_aldrig_en_ny_fil_av_sig_sjalv(self):
        # P3-2: __init__, conftest, sitecustomize och usercustomize nekas på alla nivåer, som fil eller mapp.
        for namn in ("__init__", "conftest", "sitecustomize", "usercustomize", "Conftest", "SITECUSTOMIZE"):
            for vag in (f"tests/{namn}.py", f"{namn}.py", f"cloud/{namn}.py", f"tests/a/{namn}.py",
                        f"tests/{namn}/test_x.py", f"{namn}/test_x.py", f"a/{namn}/b_test.py"):
                self.assertFalse(qt.tillaten_testfil(vag), vag)

    def test_krock_i_skiftlage_och_fil_som_mapp(self):
        filer = ["cloud/molnbygge.py", "tests/test_a.py", "sites-admin/test-x.cjs"]
        nya = ["Cloud/test_n.py", "tests/TEST_A.py", "cloud/molnbygge.py/test_x.py", "Sites-Admin/test-y.cjs",
               "tests/test_b.py", "tests/Test_B.py", "cloud/test_ny.py", "nytt/test_n.py"]
        self.assertEqual(qt.krockar(nya, filer), nya[:4] + ["tests/Test_B.py"])
        self.assertEqual(qt.krockar(["tests/sub/test_x.py"], [], ["tests/Sub"]), ["tests/sub/test_x.py"])
        self.assertEqual(qt.krockar(["tests/sub/test_x.py"], [], ["tests/sub"]), [])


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
        ut = publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 4, [("tests/test_a.py", b"def test(): pass\n")], "https://x/run")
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
            publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [("tests/test_a.py", b"ny")])
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])

    def test_skiftlage_och_fil_som_mapp_skrivs_aldrig_over(self):
        # P2-1: samma regel i publicera, mot trädet i head (blobbar och mappar).
        for ny in ("tests/test_A.py", "Cloud/test_q.py", "cloud/molnbygge.py/test_q.py", "TESTS/test_q.py"):
            s = self.svar(finns=("tests/test_a.py",))
            s[("GET", r"/git/trees/t{40}\?recursive=1")] = (200, {"truncated": False, "tree": [
                {"path": "cloud", "type": "tree"}, {"path": "cloud/molnbygge.py", "type": "blob"},
                {"path": "tests", "type": "tree"}, {"path": "tests/test_a.py", "type": "blob"}]})
            gh, f = github(s)
            with self.assertRaisesRegex(qt.Stopp, "redan finns i head", msg=ny):
                publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [(ny, b"ny")])
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], ny)

    def test_onormaliserade_sokvagar_skriver_ingenting(self):
        # P2: paketet från testa-jobbet kan vara omskrivet; publicera prövar varje sökväg igen.
        for ny in ONORMALISERADE:
            gh, f = github(self.svar(finns=("tests/test_a.py",)))
            with self.assertRaisesRegex(qt.Stopp, "otillåtna sökvägar", msg=repr(ny)):
                publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [(ny, b"ny")])
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], repr(ny))
        # Även en normaliserad sökväg prövas mot mönstren igen i publicera.
        for ny in ("tests/db/test_x.py", "Cloud/test_workflow_x.py", ".github/workflows/x.yml", "tests/conftest.py"):
            gh, f = github(self.svar())
            with self.assertRaisesRegex(qt.Stopp, "otillåtna sökvägar", msg=ny):
                publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [(ny, b"ny")])
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], ny)

    def test_nfc_krock_mot_head_skrivs_aldrig_over(self):
        s = self.svar()
        s[("GET", r"/git/trees/t{40}\?recursive=1")] = (200, {"truncated": False, "tree": [
            {"path": "tests", "type": "tree"}, {"path": "tests/cafe\u0301_test.py", "type": "blob"}]})
        gh, f = github(s)
        with self.assertRaisesRegex(qt.Stopp, "redan finns i head"):
            publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [("tests/caf\u00e9_test.py", b"ny")])
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])

    def test_ett_avkortat_trad_skriver_ingenting(self):
        # P3-5: kan trädet inte läsas helt går det inte att pröva att testerna är nya.
        s = self.svar()
        s[("GET", r"/git/trees/t{40}\?recursive=1")] = (200, {"truncated": True, "tree": [{"path": "cloud/molnbygge.py"}]})
        gh, f = github(s)
        with self.assertRaisesRegex(qt.Stopp, "för stort"):
            publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [("tests/test_a.py", b"a")])
        self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [])

    def test_utan_tester_redovisas_ordern_men_inget_skrivs_i_grenen(self):
        gh, f = github(self.svar())
        ut = publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 1, [])
        self.assertIsNone(ut["commit"])
        self.assertFalse(any(v.startswith("/git/") for _, v, _ in f.anrop))

    def test_femte_platsen_lamnar_beslutet_till_agaren(self):
        gh, f = github(self.svar())
        publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 5, [])
        kommentar = next(b for m, v, b in f.anrop if v == "/issues/7/comments")["body"]
        self.assertIn("5/5", kommentar)
        self.assertIn("ägaren beslutar", kommentar)

    def test_andrad_pr_eller_saknad_plats_skriver_ingenting(self):
        for kw in (dict(sha="e" * 40), dict(ref="zeus/annan"), dict(state="closed"), dict(labels=[])):
            gh, f = github(self.svar(**kw))
            with self.assertRaises(qt.Stopp, msg=str(kw)):
                publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 1, [("tests/test_a.py", b"a")])
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], str(kw))
        for ref, sha, nr in (("main", SHA, 1), ("zeus/s-1", "x", 1), ("zeus/../main", SHA, 1), ("zeus/s-1", SHA, 6), ("zeus/s-1", SHA, 0)):
            gh, f = github(self.svar())
            with self.assertRaises(qt.Stopp):
                publicera(gh, 7, ref, sha, nr, [])
            self.assertEqual(f.anrop, [])

    # ---------------------------------------------------------------- 228

    def test_nyckeln_i_en_fil_skriver_ingenting_alls(self):
        for namn, v in kodningar(NYCKEL).items():
            with self.subTest(namn):
                gh, f = github(self.svar())
                with self.assertRaisesRegex(qt.Stopp, "innehåller Qodo-nyckeln") as fel:
                    publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [("tests/test_a.py", b"ok"), ("tests/test_b.py", b"x" + v)])
                self.assertEqual(f.anrop, [], "inget anrop till GitHub, inte ens en läsning, före provet")
                self.assertNotIn(NYCKEL, str(fel.exception))
        gh, f = github(self.svar())
        with self.assertRaisesRegex(qt.Stopp, "ett filnamn"):
            publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [(f"tests/test_{NYCKEL}.py", b"ok")])
        self.assertEqual(f.anrop, [])

    def test_utan_nyckel_provas_inget_och_inget_skrivs(self):
        gh, f = github(self.svar())
        with self.assertRaisesRegex(qt.Stopp, "QODO_API_KEY saknas i publiceringen"):
            qt.publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [("tests/test_a.py", b"ok")])
        self.assertEqual(f.anrop, [])


class Slapp(unittest.TestCase):
    JOBB = r"/actions/runs/55/jobs\?filter=all&per_page=100"

    def gh(self, qodo_steg):
        steg = [{"name": qt.QODO_STEG, "status": "completed", "conclusion": qodo_steg}]
        return github({("GET", self.JOBB): (200, {"jobs": [{"name": "plats", "conclusion": "success"},
                                                           {"name": "testa", "conclusion": "failure", "steps": steg}]}),
                       ("DELETE", r"/issues/7/labels/qodo-pilot"): (200, [])})

    def test_etiketten_tas_bort_bara_nar_qodo_aldrig_startade(self):
        gh, f = self.gh("skipped")
        self.assertTrue(qt.slapp(gh, 7, 55))
        self.assertEqual([(m, v) for m, v, _ in f.anrop if m != "GET"], [("DELETE", "/issues/7/labels/qodo-pilot")])
        for utfall in ("failure", "success", "cancelled"):
            gh, f = self.gh(utfall)
            self.assertFalse(qt.slapp(gh, 7, 55))
            self.assertEqual([m for m, _, _ in f.anrop if m != "GET"], [], utfall)

    def test_ogiltiga_nummer_och_saknad_korning(self):
        gh, f = self.gh("skipped")
        for pr_nr, korning in ((0, 55), (7, 0), ("7", 55)):
            with self.assertRaises(qt.Stopp):
                qt.slapp(gh, pr_nr, korning)
        self.assertEqual(f.anrop, [])
        with patch("cloud.qodo_tester.slapp") as s, patch("sys.stderr"):
            self.assertEqual(qt.main(["slapp", "--pr", "7"], env={"GITHUB_TOKEN": TOKEN}), 1)
        s.assert_not_called()
        with patch("cloud.qodo_tester.slapp", return_value=False) as s:
            self.assertEqual(qt.main(["slapp", "--pr", "7"], env={"GITHUB_TOKEN": TOKEN, "GITHUB_RUN_ID": "55"}), 0)
        self.assertEqual(s.call_args.args[1:], (7, 55))


class Huvudprogram(unittest.TestCase):
    def test_provlaget_kor_aldrig_med_nyckeln_och_tar_ingen_plats(self):
        with patch("cloud.qodo_tester.sandladeprov") as prov, patch("cloud.qodo_tester.plats") as p, patch("sys.stderr"):
            self.assertEqual(qt.main(["prov"], env={"QODO_API_KEY": NYCKEL}), 1)
        prov.assert_not_called()
        with patch("cloud.qodo_tester.sandladeprov", return_value=qt.PROV_OK + "når x") as prov, \
                patch("cloud.qodo_tester.plats") as p, patch("cloud.qodo_tester.GitHub") as g, patch("sys.stdout"):
            self.assertEqual(qt.main(["prov"], env={"RUNNER_TEMP": "/r/t"}), 0)
        prov.assert_called_once_with(tmp="/r/t")
        p.assert_not_called()
        g.assert_not_called()

    def test_stopp_ger_kod_1_utan_nycklar_i_loggen(self):
        with patch("cloud.qodo_tester.plats", side_effect=qt.Stopp("nej " + TOKEN)), patch("sys.stderr") as err:
            kod = qt.main(["plats", "--pr", "7"], env={"GITHUB_TOKEN": TOKEN, "GITHUB_RUN_ID": "55"})
        self.assertEqual(kod, 1)
        self.assertNotIn(TOKEN, "".join(str(c) for c in err.write.call_args_list))

    def test_en_omkorning_tar_ingen_plats_och_kor_inte_qodo(self):
        # P3-4: GITHUB_RUN_ATTEMPT > 1 nekas i plats och i testa.
        for forsok in ("2", "3", "x"):
            with patch("cloud.qodo_tester.plats") as p, patch("cloud.qodo_tester.kor_qodo") as k, patch("sys.stderr"):
                self.assertEqual(qt.main(["plats", "--pr", "7"],
                                         env={"GITHUB_TOKEN": TOKEN, "GITHUB_RUN_ID": "55", "GITHUB_RUN_ATTEMPT": forsok}), 1)
                self.assertEqual(qt.main(["kor", "--andrade", '["a.py"]', "--dir", "pr", "--ut", "ut"],
                                         env={"QODO_API_KEY": NYCKEL, "GITHUB_RUN_ATTEMPT": forsok}), 1)
            p.assert_not_called()
            k.assert_not_called()
        with patch("cloud.qodo_tester.plats", return_value={"pr": 7, "ref": "zeus/s-1", "sha": SHA, "andrade": [], "nummer": 1}) as p:
            self.assertEqual(qt.main(["plats", "--pr", "7"], env={"GITHUB_TOKEN": TOKEN, "GITHUB_RUN_ATTEMPT": "1"}), 0)
        p.assert_called_once()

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
            with patch("cloud.qodo_tester.kor_qodo", return_value=(["tests/test_q.py"], [("tests/test_q.py", b"q")])):
                kod = qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(d / "pr"), "--ut", str(d / "ut")],
                              env={"QODO_API_KEY": NYCKEL})
            self.assertEqual(kod, 0)
            self.assertEqual(json.loads((d / "ut" / "resultat.json").read_text()), ["tests/test_q.py"])
            self.assertEqual((d / "ut" / "filer" / "tests" / "test_q.py").read_text(), "q")

    def test_kor_paketerar_inget_om_en_fil_andrats_efter_qodos_prov(self):
        # 228: kommer en fil med nyckeln förbi provet i kor_qodo prövar paketeringen exakt de bytes den skriver,
        # och utkatalogen skapas inte alls.
        for namn, v in (("klartext", NYCKEL.encode()), ("base64", base64.b64encode(("x" + NYCKEL).encode()))):
            with self.subTest(namn), tempfile.TemporaryDirectory() as d:
                d = Path(d)
                (d / "pr").mkdir()
                paket = [("tests/test_q.py", b"K = '" + v + b"'")]
                with patch("cloud.qodo_tester.kor_qodo", return_value=(["tests/test_q.py"], paket)), \
                        patch("sys.stderr") as err:
                    kod = qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(d / "pr"), "--ut", str(d / "ut")],
                                  env={"QODO_API_KEY": NYCKEL})
                self.assertEqual(kod, 1)
                self.assertFalse((d / "ut").exists(), "ingenting paketerat")
                self.assertFalse(qt.innehaller_nyckel("".join(str(c) for c in err.write.call_args_list), NYCKEL))

    def test_resultat_json_far_aldrig_nyckeln(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            namn = f"tests/test_{NYCKEL}.py"
            (d / "pr").mkdir()
            with patch("cloud.qodo_tester.kor_qodo", return_value=([namn], [(namn, b"ok")])), patch("sys.stderr") as err:
                kod = qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(d / "pr"), "--ut", str(d / "ut")],
                              env={"QODO_API_KEY": NYCKEL})
            self.assertEqual(kod, 1)
            self.assertFalse((d / "ut" / "resultat.json").exists())
            self.assertNotIn(NYCKEL, "".join(str(c) for c in err.write.call_args_list))

    def test_publicera_utan_nyckel_i_miljon_stannar(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / "filer" / "tests").mkdir(parents=True)
            (d / "filer" / "tests" / "test_q.py").write_text("ok")
            (d / "resultat.json").write_text('["tests/test_q.py"]')
            with patch("cloud.qodo_tester._req", side_effect=AssertionError("GitHub anropades")), patch("sys.stderr") as err:
                kod = qt.main(["publicera", "--pr", "7", "--ref", "zeus/s-1", "--sha", SHA, "--nummer", "1",
                               "--dir", str(d / "filer"), "--resultat", str(d / "resultat.json")], env={"GITHUB_TOKEN": TOKEN})
            self.assertEqual(kod, 1)
            self.assertIn("QODO_API_KEY saknas", "".join(str(c) for c in err.write.call_args_list))

    def test_stopp_maskar_nyckeln_aven_kodad(self):
        for namn, v in kodningar(NYCKEL).items():
            with self.subTest(namn), patch("cloud.qodo_tester.kor_qodo", side_effect=qt.Stopp("fel " + v.decode("latin-1"))), \
                    patch("sys.stderr") as err:
                qt.main(["kor", "--andrade", '["a.py"]', "--dir", "pr", "--ut", "ut"], env={"QODO_API_KEY": NYCKEL})
                self.assertFalse(qt.innehaller_nyckel("".join(str(c) for c in err.write.call_args_list), NYCKEL), namn)


class Utkatalogen(unittest.TestCase):
    """228 (Qodo, #546): allt i --ut laddas upp. Den ska saknas före Qodo, skapas ny efteråt och innehålla exakt
    paketet (skriv_paket och prova_paket)."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = Path(self.tmp.name)
        (self.d / "pr" / "tests").mkdir(parents=True)
        (self.d / "pr" / "tests" / "test_q.py").write_text("q")
        self.ut = self.d / "ut"

    def kor(self, gora=None):
        def qodo(*a, **k):
            if gora:
                gora()
            return ["tests/test_q.py"], [("tests/test_q.py", b"q")]
        with patch("cloud.qodo_tester.kor_qodo", side_effect=qodo) as k, patch("sys.stderr") as err:
            kod = qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(self.d / "pr"), "--ut", str(self.ut)],
                          env={"QODO_API_KEY": NYCKEL})
        return kod, k, "".join(str(c) for c in err.write.call_args_list)

    def test_saknad_katalog_ger_exakt_paketet_och_en_befintlig_nekas(self):
        kod, _, _ = self.kor()
        self.assertEqual(kod, 0)
        self.assertEqual(sorted(p.relative_to(self.ut).as_posix() for p in self.ut.rglob("*") if p.is_file()),
                         ["filer/tests/test_q.py", "resultat.json"])
        for p in sorted(self.ut.rglob("*"), reverse=True):
            p.rmdir() if p.is_dir() else p.unlink()
        # En befintlig katalog nekas även när den är tom: paketet skrivs bara i en ny katalog.
        kod, k, err = self.kor()
        self.assertEqual(kod, 1)
        k.assert_not_called()
        self.assertIn("utkatalogen finns redan", err)

    def test_en_utkatalog_som_redan_finns_nekas_innan_qodo_kor(self):
        self.ut.mkdir()
        (self.ut / "lacka.txt").write_text(NYCKEL)
        kod, k, err = self.kor()
        self.assertEqual(kod, 1)
        k.assert_not_called()
        self.assertIn("utkatalogen finns redan", err)
        self.assertFalse((self.ut / "resultat.json").exists())

    def test_fil_lank_eller_tom_fil_som_utkatalog_nekas(self):
        self.ut.write_text("")
        self.assertEqual(self.kor()[0], 1)
        self.ut.unlink()
        (self.d / "annan").mkdir()
        self.ut.symlink_to(self.d / "annan")
        kod, k, err = self.kor()
        self.assertEqual(kod, 1)
        k.assert_not_called()
        self.assertIn("symbolisk länk", err)

    def test_en_fil_som_skrivs_i_katalogen_medan_qodo_kor_nekas(self):
        def gora():
            self.ut.mkdir()
            (self.ut / "extra.txt").write_text("x")
        kod, _, err = self.kor(gora)
        self.assertEqual(kod, 1)
        self.assertIn("utkatalogen finns redan", err)
        self.assertFalse((self.ut / "resultat.json").exists())

    def test_efter_skrivningen_bara_paketet(self):
        (self.ut / "filer" / "tests").mkdir(parents=True)
        (self.ut / "filer" / "tests" / "test_q.py").write_text("q")
        (self.ut / "resultat.json").write_text('["tests/test_q.py"]')
        paket = [("tests/test_q.py", b"q")]
        qt.prova_paket(self.ut, paket, NYCKEL)
        fall = {
            "okänd fil": lambda: (self.ut / "extra.json").write_text("{}"),
            "okänd fil under filer": lambda: (self.ut / "filer" / "tests" / "test_x.py").write_text("x"),
            "okänd mapp": lambda: (self.ut / "tom").mkdir(),
            "symbolisk länk": lambda: (self.ut / "lank").symlink_to(self.ut / "resultat.json"),
            "nyckeln i en paketerad fil": lambda: (self.ut / "filer" / "tests" / "test_q.py").write_text(NYCKEL),
            "en paketerad fil saknas": lambda: (self.ut / "filer" / "tests" / "test_q.py").unlink(),
        }
        for namn, gora in fall.items():
            with self.subTest(namn), tempfile.TemporaryDirectory() as kopia:
                import shutil
                k = Path(kopia) / "ut"
                shutil.copytree(self.ut, k, symlinks=True)
                orig, self.ut = self.ut, k
                try:
                    gora()
                    with self.assertRaises(qt.Stopp) as fel:
                        qt.prova_paket(k, paket, NYCKEL)
                    self.assertNotIn(NYCKEL, str(fel.exception))
                finally:
                    self.ut = orig

    def test_uppladdningen_kors_bara_om_steget_lyckades(self):
        text = (ROOT / ".github" / "workflows" / "zeus-qodo-tester.yml").read_text(encoding="utf-8")
        upp = text.split("- uses: actions/upload-artifact@")[1].split("\n  publicera:")[0]
        self.assertNotRegex(upp, r"\bif:", "uppladdningen får inte köras efter ett stopp (if: always/failure)")

    # ------------------------------------------------------------ mutationsprov

    def test_mutation_utan_tomkrav_laddar_upp_en_frammande_fil(self):
        self.ut.mkdir()
        (self.ut / "lacka.txt").write_text("x")
        # Utan provet före Qodo nekar skriv_paket ändå (katalogen ska skapas ny).
        with patch("cloud.qodo_tester.tom_utkatalog", lambda ut: None):
            kod, k, err = self.kor()
        self.assertEqual(kod, 1)
        k.assert_called_once()
        self.assertIn("utkatalogen finns redan", err)
        verklig = qt.os.mkdir

        def mkdir(p, *a, **kw):
            try:
                verklig(p, *a, **kw)
            except FileExistsError:
                pass
        with patch("cloud.qodo_tester.tom_utkatalog", lambda ut: None), patch("cloud.qodo_tester.os.mkdir", mkdir), \
                patch("cloud.qodo_tester.prova_paket", lambda *a: None):
            self.assertEqual(self.kor()[0], 0, "mutationen fångades inte: den främmande filen skulle laddas upp")
        self.assertTrue((self.ut / "lacka.txt").exists())

    def test_mutation_utan_efterprov_slapper_en_fil_skriven_under_paketeringen(self):
        verklig = qt.os.open

        def oppna(p, *a, **k):
            if Path(p).name == "resultat.json":
                (Path(p).parent / "smuggel.txt").write_bytes(b"x")
            return verklig(p, *a, **k)
        with patch("cloud.qodo_tester.os.open", oppna):
            self.assertEqual(self.kor()[0], 1, "efterprovet ska neka filen")
        for p in sorted(self.ut.rglob("*"), reverse=True):
            p.rmdir() if p.is_dir() else p.unlink()
        self.ut.rmdir()
        with patch("cloud.qodo_tester.os.open", oppna), patch("cloud.qodo_tester.prova_paket", lambda *a: None):
            self.assertEqual(self.kor()[0], 0, "mutationen (inget efterprov) fångades inte")


class Mutationsprov(unittest.TestCase):
    """228: tas provet bort eller försvagas ska angreppen ovan gå igenom. Annars bevisar proven ingenting."""

    def angrepp_i_kor(self, v):
        with tempfile.TemporaryDirectory() as d:
            rot = Path(d) / "pr"
            rot.mkdir()
            qbin = Path(d) / "qodo" / "node_modules" / "@qodo" / "command" / "bin" / "qodo.js"
            qbin.parent.mkdir(parents=True)
            qbin.write_text("//")
            iso = FalskIsolering(Path(d) / "iso")
            arbete = iso.bas / "arbete"

            def popen(cmd, **k):
                return FalskProcess(lambda: (arbete / "tests").mkdir() or (arbete / "tests" / "test_x.py").write_bytes(v))
            with patch("builtins.print"):
                try:
                    qt.kor_qodo(rot, ["a.py"], NYCKEL, run=popen, qodo_bin=qbin, isolering=iso)
                    return False
                except qt.Stopp:
                    return True

    def angrepp_i_publicera(self, v):
        gh, f = github(Publicera().svar())
        try:
            publicera(gh, 7, "zeus/s-1234abcd-99", SHA, 2, [("tests/test_x.py", v)])
            return False
        except qt.Stopp:
            return True

    def test_utan_provet_gar_angreppen_igenom(self):
        v = kodningar(NYCKEL)["klartext"]
        self.assertTrue(self.angrepp_i_kor(v) and self.angrepp_i_publicera(v))
        with patch("cloud.qodo_tester.prova_utan_nyckel", lambda *a: None):
            self.assertFalse(self.angrepp_i_kor(v), "mutationen (inget prov i kor_qodo) fångades inte")
            self.assertFalse(self.angrepp_i_publicera(v), "mutationen (inget prov i publicera) fångades inte")

    def test_bara_klartext_slapper_igenom_kodningarna(self):
        kodat = {n: v for n, v in kodningar(NYCKEL).items() if n != "klartext"}
        for n, v in kodat.items():
            self.assertTrue(self.angrepp_i_publicera(v), n)
        with patch("cloud.qodo_tester.nyckelvarianter", lambda k: [k.encode()]), \
                patch("cloud.qodo_tester._former", lambda d: iter([d])), \
                patch("cloud.qodo_tester.MIN_NYCKEL_FOR_KODNINGAR", 10 ** 6):
            slapps = [n for n, v in kodat.items() if not self.angrepp_i_publicera(v)]
        self.assertEqual(sorted(slapps), sorted(kodat), "med bara klartext ska varje kodning gå igenom")

    def test_utan_maskning_syns_nyckeln_i_loggen(self):
        with patch("cloud.qodo_tester.maska", lambda text, *h: text), patch("sys.stderr") as err:
            with patch("cloud.qodo_tester.kor_qodo", side_effect=qt.Stopp("fel " + NYCKEL)):
                qt.main(["kor", "--andrade", '["a.py"]', "--dir", "pr", "--ut", "ut"], env={"QODO_API_KEY": NYCKEL})
        self.assertIn(NYCKEL, "".join(str(c) for c in err.write.call_args_list))


class Arbetsflodet(unittest.TestCase):
    text = (ROOT / ".github" / "workflows" / "zeus-qodo-tester.yml").read_text(encoding="utf-8")

    def jobb(self):
        delar = re.split(r"\n  (plats|testa|publicera|slapp):\n", self.text)
        return dict(zip(delar[1::2], delar[2::2]))

    def test_bara_manuell_start_fran_main(self):
        kod = "\n".join(r for r in self.text.splitlines() if not r.lstrip().startswith("#"))
        self.assertNotRegex(kod, r"pull_request(_target)?\s*:|schedule\s*:|push\s*:")
        self.assertIn("workflow_dispatch:", kod)
        self.assertEqual(kod.count("if: github.ref == 'refs/heads/main'"), 3)
        self.assertEqual(kod.count("if: always() && github.ref == 'refs/heads/main'"), 1)
        self.assertEqual(kod.count("ref: main"), 4)
        self.assertEqual(kod.count("persist-credentials: false"), 5)

    def test_platsen_tas_i_ett_eget_forsta_jobb_fore_qodo(self):
        j = self.jobb()
        self.assertEqual(list(j), ["plats", "testa", "publicera", "slapp"])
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
        # 228: publiceringen prövar filerna mot nyckeln; nyckeln finns bara i publiceringssteget, och inget steg i
        # jobbet kör kod från PR:en (bara skriptet från main).
        for namn in ("plats", "slapp"):
            self.assertNotIn("QODO_API_KEY", j[namn])
            self.assertNotIn("environment:", j[namn])
        self.assertIn("contents: write", j["publicera"])
        self.assertEqual(j["publicera"].count("QODO_API_KEY: ${{ secrets.QODO_API_KEY }}"), 1)
        steg = j["publicera"].split("- name: Testerna som en egen commit (via API)")[1]
        self.assertIn("QODO_API_KEY", steg)
        self.assertNotIn("QODO_API_KEY", j["publicera"].split("- name: Testerna som en egen commit (via API)")[0])
        self.assertNotRegex(j["publicera"], r"ref: \$\{\{ needs\.plats\.outputs\.sha")
        self.assertNotIn("SUPABASE", self.text)
        self.assertEqual(self.text.count("secrets."), 2)

    GRIND = re.compile(
        r"    steps:\n      - name: Grind för Tobias C-steg \(bara med isolerad pilot\)\n"
        r"        env:\n          ISOLERAD: \$\{\{ vars\.QODO_PILOT_ISOLERAD \}\}\n"
        r"        run: \|\n((?:          .*\n)+)      - ")

    def grind(self, namn):
        m = self.GRIND.search(self.jobb()[namn])
        self.assertIsNotNone(m, f"{namn}: grinden är inte första steget")
        return "\n".join(r[10:] for r in m.group(1).splitlines())

    def test_grinden_isolerad_pilot_gar_forst_och_utan_nyckel(self):
        # 228 (Qodo #546, High): utan Tobias C-steg (kortlivad pilotnyckel och isolering) kör inget jobb Qodo.
        for namn in ("plats", "testa"):
            run = self.grind(namn)
            self.assertIn('if [ "$ISOLERAD" != "true" ]; then', run)
            self.assertIn("exit 1", run)
            self.assertNotIn("secrets.", run)
            fore = self.jobb()[namn].split("- name: Grind för Tobias C-steg")[0]
            self.assertNotIn("QODO_API_KEY", fore, namn)
            self.assertNotIn("qodo_tester.py", fore, namn)
        self.assertEqual(self.text.count("- name: Grind för Tobias C-steg"), 2)
        self.assertEqual(self.text.count("${{ vars.QODO_PILOT_ISOLERAD }}"), 2)
        self.assertIn("needs: [plats, testa]", self.jobb()["publicera"], "publicera kör bara efter båda grindarna")
        self.assertIn("QODO_PILOT_ISOLERAD", (ROOT / "docs" / "specs" / "MODELLROLLER.md").read_text(encoding="utf-8"))

    def test_grinden_stoppar_om_variabeln_inte_ar_exakt_true(self):
        for namn in ("plats", "testa"):
            run = self.grind(namn)
            for varde, kod in ((None, 1), ("", 1), ("false", 1), ("TRUE", 1), ("true ", 1), ("1", 1), ("true", 0)):
                with self.subTest(namn=namn, varde=varde):
                    miljo = {"PATH": "/usr/bin:/bin"}
                    if varde is not None:
                        miljo["ISOLERAD"] = varde
                    r = subprocess.run(["sh", "-c", run], env=miljo, capture_output=True, text=True)
                    self.assertEqual(r.returncode, kod)
            # Mutationsprov: utan exit 1 går jobbet vidare med variabeln osatt.
            muterad = run.replace("exit 1", "true")
            self.assertEqual(subprocess.run(["sh", "-c", muterad], env={"ISOLERAD": "", "PATH": "/usr/bin:/bin"},
                                            capture_output=True).returncode, 0)

    def test_en_plats_forbrukas_inte_nar_installationen_faller(self):
        # P2-1: installationen ligger före Qodo-steget i testa; räkningen och slapp känner igen Qodo-steget på namnet.
        j = self.jobb()
        steg = re.split(r"\n      - ", j["testa"])[1:]
        npm = [i for i, st in enumerate(steg) if "npm ci" in st]
        qodo = [i for i, st in enumerate(steg) if "qodo_tester.py kor" in st]
        self.assertEqual(len(npm), 1)
        self.assertEqual(len(qodo), 1)
        self.assertLess(npm[0], qodo[0])
        self.assertTrue(steg[qodo[0]].startswith("name: " + qt.QODO_STEG + "\n"), steg[qodo[0]][:120])
        self.assertEqual(self.text.count(qt.QODO_STEG), 1)
        self.assertEqual(f"\n  {qt.TESTJOBB}:\n" in self.text, True)
        self.assertIn("needs: [plats, testa]", j["slapp"])
        self.assertIn("if: always() && github.ref == 'refs/heads/main' && needs.plats.result == 'success' "
                      "&& needs.testa.result == 'failure'", j["slapp"])
        self.assertIn("qodo_tester.py slapp", j["slapp"])
        self.assertNotIn("environment:", j["slapp"])

    def test_provlaget_ligger_i_ett_eget_workflow_utan_nyckel_och_utan_plats(self):
        # Qodo #562 (Medium 3): provkörningar i pilotens workflow hamnade i körhistoriken som räkningen bläddrar i (högst
        # MAX_KORNINGAR_SIDOR sidor). 500 prov kunde alltså stoppa piloten utan att en enda plats var tagen. Provet
        # ligger nu i ett eget workflow, så att det varken räknas eller fyller pilotens historik.
        self.assertNotIn("bara_prov", self.text)
        self.assertNotIn("qodo_tester.py prov", self.text)
        self.assertNotIn("\n  prov:\n", self.text)
        self.assertNotEqual(qt.PROVWORKFLOW, qt.WORKFLOW)
        prov = (ROOT / ".github" / "workflows" / qt.PROVWORKFLOW).read_text(encoding="utf-8")
        kod = "\n".join(r for r in prov.splitlines() if not r.lstrip().startswith("#"))
        self.assertNotRegex(kod, r"pull_request(_target)?\s*:|schedule\s*:|workflow_run\s*:")
        self.assertIn("workflow_dispatch:", kod)
        self.assertNotIn("inputs:", kod)
        self.assertEqual(re.findall(r"^  ([A-Za-z0-9_-]+):$", kod.split("\njobs:\n")[1], re.M), ["prov"])
        self.assertIn("github.repository == 'Carneteg/Project-Zeus' &&", kod)
        self.assertIn("(github.event_name == 'workflow_dispatch' && github.ref == 'refs/heads/main')", kod)
        self.assertIn("(github.event_name == 'push' && github.ref == 'refs/heads/claude/qodo-nyckel')", kod)
        self.assertIn("branches: [claude/qodo-nyckel]", kod)
        self.assertIn("    paths:\n      - .github/workflows/zeus-qodo-isoleringsprov.yml\n      - cloud/qodo_tester.py\n      - tests/test_qodo_isolering.py\n", kod)
        self.assertEqual(kod.count("qodo_tester.py prov"), 1)
        self.assertIn("ref: ${{ github.sha }}", kod)
        self.assertIn("persist-credentials: false", kod)
        self.assertIn("permissions:\n  contents: read\n", kod)
        self.assertIn("    permissions:\n      contents: read\n    steps:", kod)
        for fel in ("environment:", "secrets", "github.token", "GITHUB_TOKEN", "QODO_API_KEY", "upload-artifact",
                    "npm", "write", "actions:"):
            self.assertNotIn(fel, kod.replace("registry.npmjs.org", ""))
        for run in re.findall(r"(?ms)^        run: (.*?)(?=^      - |\Z)", kod):
            self.assertNotRegex(run, r"\bnpm\s+(?:ci|install|exec)\b|\bnpx\b")
        self.assertNotIn("group: zeus-qodo-tester\n", kod, "ett köat prov får inte ersätta en köad pilotkörning")
        for u in re.findall(r"uses: (\S+)", prov):
            self.assertRegex(u, r"@[0-9a-f]{40}$")
        self.assertEqual(re.findall(r"runs-on: (\S+)", prov), ["ubuntu-24.04"])
        # Pilotens räkning läser bara pilotens egen historik.
        gh, f = github({("GET", RUNS): (200, {"workflow_runs": []})})
        self.assertEqual(qt.pilotkorningar(gh), [])
        self.assertTrue(all(qt.PROVWORKFLOW not in v for _, v, _ in f.anrop))

    def test_installationsskripten_kors_aldrig(self):
        # P3-3: två paket i lockfilen har installationsskript; workflowet kör npm ci med --ignore-scripts.
        lock = json.loads((ROOT / "cloud" / "qodo" / "package-lock.json").read_text())
        med_skript = sorted(n for n, p in lock["packages"].items() if p.get("hasInstallScript"))
        self.assertEqual(med_skript, ["node_modules/@qodo/command", "node_modules/@scarf/scarf"])
        kod = [r for r in self.text.splitlines() if not r.lstrip().startswith("#")]
        npm = [r for r in kod if re.search(r"\bnpm\b", r) and "run:" in r]
        self.assertEqual(len(npm), 1, npm)
        self.assertRegex(npm[0], r"npm ci --ignore-scripts\b")
        self.assertIn("@qodo/command och @scarf/scarf", self.text)
        self.assertNotIn("inga installationsskript", self.text)

    def test_actions_ar_lasta(self):
        for u in re.findall(r"uses: (\S+)", self.text):
            self.assertRegex(u, r"@[0-9a-f]{40}$")

    def test_inte_obligatorisk_kontroll(self):
        kontrakt = (ROOT / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8")
        self.assertNotIn("qodo", kontrakt.lower())


if __name__ == "__main__":
    unittest.main()
