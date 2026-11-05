"""Prov för Qodo-pilotens isolering (cloud/qodo_tester.py, .github/workflows/zeus-qodo-tester.yml).

Fyndet (Qodo, High): kod från PR:en kunde starta en frikopplad process som överlevde städningen av processgruppen och
skrev en fil med QODO_API_KEY i utkatalogen mellan kontrollen och artefaktuppladdningen. Nu körs Qodo och PR:ens kod
som en egen användare som inte kan skriva i runnerns kataloger, allt den startat dödas och prövas vara borta, och
paketet skrivs först därefter i en NY katalog som prövas där. Bara den katalogen laddas upp.

Sudo och användare är attrapper här. Det riktiga provet (en riktig användare och en frikopplad process) körs bara med
ZEUS_ISOLERINGSPROV=1 som root, eftersom det skapar och tar bort en systemanvändare.
"""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch
import uuid

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud import qodo_tester as qt  # noqa: E402

NYCKEL = "qodo-hemlig-isolering-42"


class Svar:
    def __init__(self, kod=0, ut=b""):
        self.returncode, self.stdout = kod, ut


class FalskSh:
    """Loggar varje kommando. svar(cmd) ger Svar; standard är kod 0, `id -u` ger 1 (användaren finns inte)."""
    def __init__(self, svar=None):
        self.anrop, self.svar = [], svar or (lambda cmd: None)

    def __call__(self, cmd, **k):
        self.anrop.append(list(cmd))
        s = self.svar(cmd)
        if s is not None:
            return s
        if cmd[:2] == ["id", "-u"]:
            return Svar(1)
        if cmd[:2] == ["id", "-Gn"]:
            return Svar(0, b"zeus-qodo\n")
        if cmd[0] == "pgrep":
            return Svar(1)
        return Svar(0)


class IsoleringensKommandon(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.rot = Path(self.tmp.name) / "arbetsrot"

    def test_forbered_ger_en_ny_anvandare_utan_grupper_och_egna_kopior(self):
        sh = FalskSh()
        arbete, qodo = qt.Isolering(sh=sh, arbetsrot=self.rot).forbered("/w/pr", "/w/zeus/cloud/qodo")
        self.assertEqual((arbete, qodo), (self.rot / "pr", self.rot / "qodo"))
        text = [" ".join(c) for c in sh.anrop]
        useradd = next(c for c in sh.anrop if "useradd" in c)
        self.assertEqual(useradd[:3], ["sudo", "-n", "useradd"])
        self.assertIn("--system", useradd)
        self.assertNotIn("-G", useradd)
        self.assertNotIn("--groups", useradd)
        self.assertIn(f"sudo -n cp -a -- /w/pr {self.rot}/pr", text)
        self.assertIn(f"sudo -n chown -R --no-dereference zeus-qodo:zeus-qodo -- {self.rot}/pr", text)
        self.assertIn(f"sudo -n chown -R --no-dereference root:root -- {self.rot}/qodo", text,
                      "Qodo-installationen ägs av root: användaren kan inte ändra den")
        self.assertLess(text.index("id -u zeus-qodo"), text.index(" ".join(useradd)))

    def test_forbered_nekar_befintlig_anvandare_grupper_och_befintlig_arbetsrot(self):
        with self.assertRaisesRegex(qt.Stopp, "finns redan"):
            qt.Isolering(sh=FalskSh(lambda c: Svar(0) if c[:2] == ["id", "-u"] else None), arbetsrot=self.rot).forbered("a", "b")
        sh = FalskSh(lambda c: Svar(0, b"zeus-qodo sudo docker\n") if c[:2] == ["id", "-Gn"] else None)
        with self.assertRaisesRegex(qt.Stopp, "andra grupper"):
            qt.Isolering(sh=sh, arbetsrot=self.rot).forbered("a", "b")
        self.assertFalse(any("cp" in c for c in sh.anrop), "ingenting kopieras till en användare med grupper")
        self.rot.mkdir()
        with self.assertRaisesRegex(qt.Stopp, "finns redan"):
            qt.Isolering(sh=FalskSh(), arbetsrot=self.rot).forbered("a", "b")
        with self.assertRaisesRegex(qt.Stopp, "gav kod 1"):
            qt.Isolering(sh=FalskSh(lambda c: Svar(1) if "cp" in c else None),
                         arbetsrot=Path(self.tmp.name) / "ny").forbered("a", "b")

    def test_kommandot_byter_anvandare_och_nyckeln_finns_bara_i_miljon(self):
        cmd = qt.Isolering(sh=FalskSh()).kommando(["/usr/bin/node", "qodo.js"])
        self.assertEqual(cmd[:5], ["sudo", "-n", "-H", "-u", "zeus-qodo"])
        self.assertIn("--preserve-env=QODO_API_KEY,CI,NO_COLOR", cmd)
        self.assertEqual(cmd[-3:], ["--", "/usr/bin/node", "qodo.js"])

    def test_stoppa_dodar_allt_anvandaren_har_och_proevar_att_inget_finns_kvar(self):
        kvar = iter([0, 0, 1])
        sh = FalskSh(lambda c: Svar(next(kvar)) if c[0] == "pgrep" else None)
        qt.Isolering(sh=sh, vanta=0).stoppa()
        doda = [c for c in sh.anrop if "python3" in c]
        self.assertEqual(len(doda), 3)
        self.assertEqual(doda[0][:5], ["sudo", "-n", "-u", "zeus-qodo", "--"])
        self.assertIn("os.kill(-1, signal.SIGKILL)", doda[0][-1], "kill(-1) som användaren når även frikopplade processer")
        self.assertEqual([c for c in sh.anrop if c[0] == "pgrep"][0], ["pgrep", "-u", "zeus-qodo"])

    def test_stoppa_stannar_om_nagot_lever_kvar_eller_pgrep_inte_svarar(self):
        for kod in (0, 2, 3):
            with self.assertRaisesRegex(qt.Stopp, "lever kvar"):
                qt.Isolering(sh=FalskSh(lambda c, k=kod: Svar(k) if c[0] == "pgrep" else None), vanta=0).stoppa()

    def test_hemta_kopierar_till_en_ny_katalog_som_runnern_ager(self):
        sh = FalskSh()
        ut = qt.Isolering(sh=sh, arbetsrot=self.rot).hemta(self.rot / "pr", "/tmp/g")
        self.assertEqual(ut, Path("/tmp/g/pr"))
        text = [" ".join(c) for c in sh.anrop]
        self.assertEqual(text[0], f"sudo -n cp -a -- {self.rot}/pr /tmp/g/pr")
        self.assertEqual(text[1], f"sudo -n chown -R --no-dereference {os.getuid()}:{os.getgid()} -- /tmp/g/pr")


class Paketet(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.bas = Path(self.tmp.name)
        os.chmod(self.bas, 0o700)
        self.ut = self.bas / "qodo-paket"
        self.paket = [("tests/test_q.py", b"def test(): pass\n"), ("cloud/test_r.py", b"x = 1\n")]

    def test_paketet_skrivs_i_en_ny_privat_katalog_och_provas_dar(self):
        with patch("cloud.qodo_tester.prova_paket", wraps=qt.prova_paket) as prov:
            qt.skriv_paket(self.ut, self.paket, NYCKEL)
        prov.assert_called_once_with(self.ut, self.paket, NYCKEL)
        self.assertEqual(oct(self.ut.stat().st_mode & 0o777), oct(0o700))
        self.assertEqual(json.loads((self.ut / "resultat.json").read_text()), ["tests/test_q.py", "cloud/test_r.py"])
        self.assertEqual((self.ut / "filer" / "tests" / "test_q.py").read_bytes(), b"def test(): pass\n")

    def test_en_katalog_som_redan_finns_paketeras_aldrig(self):
        # En process som hann skapa katalogen (eller en fil i den) före paketeringen ger ingen uppladdning.
        self.ut.mkdir()
        (self.ut / "lacka.txt").write_text(NYCKEL)
        with self.assertRaisesRegex(qt.Stopp, "finns redan"):
            qt.skriv_paket(self.ut, self.paket, NYCKEL)
        self.assertFalse((self.ut / "resultat.json").exists())

    def test_katalogen_ovanfor_maste_vara_runnerns_och_inte_skrivbar_for_andra(self):
        os.chmod(self.bas, 0o777)
        with self.assertRaisesRegex(qt.Stopp, "skrivbar för andra"):
            qt.skriv_paket(self.ut, self.paket, NYCKEL)
        self.assertFalse(self.ut.exists())

    def test_nyckeln_i_namn_eller_innehall_paketeras_aldrig(self):
        for paket in ([("tests/test_q.py", ("k = '" + NYCKEL + "'").encode())], [(f"tests/test_{NYCKEL}.py", b"x")]):
            with self.assertRaisesRegex(qt.Stopp, "innehåller Qodo-nyckeln"):
                qt.skriv_paket(self.ut, paket, NYCKEL)
            self.assertFalse(self.ut.exists())

    def test_provet_pa_nya_katalogen_nekar_allt_annat_an_paketet(self):
        qt.skriv_paket(self.ut, self.paket, NYCKEL)
        qt.prova_paket(self.ut, self.paket, NYCKEL)
        (self.ut / "filer" / "extra.txt").write_text("x")
        with self.assertRaisesRegex(qt.Stopp, "annat än paketet"):
            qt.prova_paket(self.ut, self.paket, NYCKEL)
        (self.ut / "filer" / "extra.txt").unlink()
        (self.ut / "filer" / "tests" / "test_q.py").write_bytes(b"annat")
        with self.assertRaisesRegex(qt.Stopp, "annat än paketet"):
            qt.prova_paket(self.ut, self.paket, NYCKEL)
        (self.ut / "filer" / "tests" / "test_q.py").unlink()
        (self.ut / "filer" / "tests" / "test_q.py").symlink_to("/etc/hostname")
        with self.assertRaisesRegex(qt.Stopp, "inte är en vanlig fil"):
            qt.prova_paket(self.ut, self.paket, NYCKEL)


class Ordningen(unittest.TestCase):
    """main kor: utkatalogen finns inte medan Qodo körs; den skapas efter att kor_qodo (med stoppa) är klar."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = Path(self.tmp.name)
        os.chmod(self.d, 0o700)
        (self.d / "granskad" / "tests").mkdir(parents=True)
        (self.d / "granskad" / "tests" / "test_q.py").write_text("q")
        self.ut = self.d / "qodo-paket"

    def kor(self, sidoeffekt):
        with patch("cloud.qodo_tester.kor_qodo", side_effect=sidoeffekt), patch("sys.stderr"):
            return qt.main(["kor", "--andrade", '["a.py"]', "--dir", str(self.d / "pr"), "--ut", str(self.ut)],
                           env={"QODO_API_KEY": NYCKEL})

    def test_paketet_skapas_efter_qodo_och_lases_ur_den_granskade_kopian(self):
        def qodo(rot, andrade, nyckel, **k):
            self.assertFalse(self.ut.exists(), "utkatalogen finns inte medan Qodo körs")
            self.assertNotIn("isolering", k, "huvudprogrammet kör alltid med den riktiga isoleringen")
            return ["tests/test_q.py"], self.d / "granskad"
        with patch("cloud.qodo_tester.skriv_paket", wraps=qt.skriv_paket) as skriv:
            self.assertEqual(self.kor(qodo), 0)
        skriv.assert_called_once_with(str(self.ut), [("tests/test_q.py", b"q")], NYCKEL)
        self.assertEqual((self.ut / "filer" / "tests" / "test_q.py").read_text(), "q")

    def test_en_process_som_skriver_i_utkatalogen_under_korningen_ger_ingen_uppladdning(self):
        def qodo(rot, andrade, nyckel, **k):
            self.ut.mkdir()
            (self.ut / "resultat.json").write_text("[]")
            (self.ut / "nyckel.txt").write_text(NYCKEL)
            return ["tests/test_q.py"], self.d / "granskad"
        self.assertEqual(self.kor(qodo), 1)
        self.assertEqual(sorted(p.name for p in self.ut.iterdir()), ["nyckel.txt", "resultat.json"],
                         "ingenting paketeras i en katalog som någon annan redan skrivit i")

    def test_kor_qodo_stoppar_innan_nagot_hamtas(self):
        """kor_qodo hämtar resultatet först efter stoppa, och stoppa körs även om Qodo kraschar."""
        src = Path(qt.__file__).read_text(encoding="utf-8")
        kropp = src[src.index("def kor_qodo("):src.index("def maska(")]
        self.assertLess(kropp.index("iso.stoppa()"), kropp.index("iso.hemta("))
        self.assertRegex(kropp, r"finally:\n\s+#[^\n]*\n\s+iso\.stoppa\(\)")
        self.assertNotIn("killpg", src, "processgruppen räcker inte: frikopplade processer lämnar den")


class Arbetsflodet(unittest.TestCase):
    text = (ROOT / ".github" / "workflows" / "zeus-qodo-tester.yml").read_text(encoding="utf-8")

    def steg(self):
        testa = re.split(r"\n  (?:plats|testa|publicera):\n", self.text)[2]
        return re.split(r"\n      - ", testa)[1:]

    def test_bara_den_nya_paketkatalogen_laddas_upp_direkt_efter_qodo_steget(self):
        steg = self.steg()
        kor = [i for i, s in enumerate(steg) if "qodo_tester.py kor" in s]
        upp = [i for i, s in enumerate(steg) if "actions/upload-artifact@" in s]
        self.assertEqual(len(kor), 1)
        self.assertEqual(upp, [kor[0] + 1], "uppladdningen kommer direkt efter Qodo-steget")
        ut = re.search(r'--ut "\$RUNNER_TEMP/([^"]+)"', steg[kor[0]]).group(1)
        self.assertEqual(ut, "qodo-paket")
        self.assertIn("path: ${{ runner.temp }}/" + ut + "\n", steg[upp[0]] + "\n")
        kod = "\n".join(r for r in self.text.splitlines() if not r.lstrip().startswith("#"))
        self.assertEqual(kod.count(ut), 2, "ingen annan del av workflowet skriver i paketkatalogen")
        self.assertNotIn("--isolering", kod)

    def test_qodo_steget_ar_det_enda_med_nyckeln_och_actions_ar_lasta(self):
        steg = self.steg()
        med_nyckel = [s for s in steg if "secrets.QODO_API_KEY" in s]
        self.assertEqual(len(med_nyckel), 1)
        self.assertIn("qodo_tester.py kor", med_nyckel[0])
        for u in re.findall(r"uses: (\S+)", self.text):
            self.assertRegex(u, r"@[0-9a-f]{40}$")


@unittest.skipUnless(os.environ.get("ZEUS_ISOLERINGSPROV") == "1" and hasattr(os, "geteuid") and os.geteuid() == 0
                     and shutil.which("useradd") and shutil.which("sudo") and shutil.which("pgrep"),
                     "riktigt isoleringsprov: kräver ZEUS_ISOLERINGSPROV=1, root, useradd, sudo och pgrep")
class RiktigIsolering(unittest.TestCase):
    def test_en_frikopplad_process_dodas_och_kan_aldrig_skriva_i_paketet(self):
        anvandare = "zq" + uuid.uuid4().hex[:8]
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        bas = Path(tmp.name)
        os.chmod(bas, 0o755)
        self.addCleanup(subprocess.run, ["userdel", anvandare], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        (bas / "pr" / "tests").mkdir(parents=True)
        (bas / "pr" / "tests" / "test_finns.py").write_text("x")
        (bas / "qodo").mkdir()
        privat = bas / "privat"
        privat.mkdir(mode=0o700)
        mal = privat / "qodo-paket"
        iso = qt.Isolering(anvandare=anvandare, arbetsrot=bas / "arbetsrot", vanta=0.1)
        arbete, _ = iso.forbered(bas / "pr", bas / "qodo")
        # PR:ens kod: dubbel fork + setsid, barnbarnet försöker skriva i paketkatalogen och lever vidare.
        skript = ("import os, time, sys\n"
                  "if os.fork(): sys.exit(0)\n"
                  "os.setsid()\n"
                  "if os.fork(): sys.exit(0)\n"
                  "open('tests/test_ny.py', 'w').write('def test(): pass\\n')\n"
                  "while True:\n"
                  "    for p in (sys.argv[1], sys.argv[1] + '/resultat.json'):\n"
                  "        try:\n"
                  "            os.makedirs(p) if p == sys.argv[1] else open(p, 'w').write('lacka')\n"
                  "        except OSError:\n"
                  "            pass\n"
                  "    time.sleep(0.05)\n")
        r = subprocess.run(iso.kommando([sys.executable, "-c", skript, str(mal)]), cwd=arbete,
                           env={"PATH": "/usr/bin:/bin", "QODO_API_KEY": NYCKEL})
        self.assertEqual(r.returncode, 0)
        time.sleep(0.5)
        self.assertEqual(subprocess.run(["pgrep", "-u", anvandare], stdout=subprocess.DEVNULL).returncode, 0,
                         "den frikopplade processen lever när Qodo-steget är klart")
        self.assertFalse(mal.exists(), "användaren kan inte skriva i runnerns kataloger")
        iso.stoppa()
        self.assertEqual(subprocess.run(["pgrep", "-u", anvandare], stdout=subprocess.DEVNULL).returncode, 1)
        granskad = iso.hemta(arbete, tempfile.mkdtemp(dir=bas))
        self.assertEqual((granskad / "tests" / "test_ny.py").read_text(), "def test(): pass\n")
        qt.skriv_paket(mal, qt.las_testfiler(granskad, ["tests/test_ny.py"]), NYCKEL)
        time.sleep(0.3)
        qt.prova_paket(mal, [("tests/test_ny.py", b"def test(): pass\n")], NYCKEL)


if __name__ == "__main__":
    unittest.main()
