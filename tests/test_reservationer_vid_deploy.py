"""K8 (Tobias 2026-11-29): uppdragsraderna bäddas in vid deploy, inte i den incheckade sidan.

Före K8 bäddade build.mjs in hela docs/zeus/RESERVATIONER.json i sites-admin/v3/index.html som en enda
rad på 108 000 tecken. Varje part som tar ett uppdrag skriver i reservationsfilen, så varannan PR
krockade två gånger: en gång i källan, där konflikten går att lösa rad för rad, och en gång i den
genererade sidan, där den bara går att bygga om. Konflikten slog till fyra gånger på ett dygn 28/11.

Nu bygger `node sites-admin/build.mjs` sidan med `const OF_RESERV=null;`, och deployen
(sites-admin/vercel.json buildCommand) kör `node build.mjs --reservationer` så att den publicerade
sidan har raderna. Proven nedan håller tre saker: den incheckade sidan bär aldrig datan, `--check` är
oberoende av reservationsfilen, och deploybygget är både komplett och sanerat.
"""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SIDA = "sites-admin/v3/index.html"
RESERVATIONER = "docs/zeus/RESERVATIONER.json"
BYGG = ["node", "sites-admin/build.mjs"]


def kor(rot, *flaggor):
    return subprocess.run(BYGG + list(flaggor), cwd=rot, capture_output=True, text=True, timeout=180)


class IncheckadSida(unittest.TestCase):
    def test_sidan_har_platshallaren_och_ingen_uppdragsdata(self):
        html = (ROOT / SIDA).read_text(encoding="utf-8")
        self.assertIn("const OF_RESERV=null;", html)
        fil = json.loads((ROOT / RESERVATIONER).read_text(encoding="utf-8"))
        uppdrag = fil["uppdrag"]
        self.assertGreater(len(uppdrag), 20, "reservationsfilen ska ha uppdrag att hålla utanför sidan")
        for u in uppdrag:
            self.assertNotIn(u["id"], html, "uppdragets id får inte ligga i den incheckade sidan")
        self.assertNotIn('"uppdrag":[{', html)

    def test_bygget_utan_flagga_ar_det_incheckade(self):
        r = kor(ROOT, "--check")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_check_och_reservationer_gar_inte_ihop(self):
        r = kor(ROOT, "--check", "--reservationer")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("går inte ihop", r.stderr)


class Deploybygget(unittest.TestCase):
    """Kopian är hela bygget läst ur repot; bara reservationsfilen byts ut per prov."""

    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.rot = Path(cls.temp.name) / "repo"
        for d in ("sites-admin", "contracts", "docs/projekt/import"):
            shutil.copytree(ROOT / d, cls.rot / d)
        (cls.rot / "docs/zeus").mkdir(parents=True)
        shutil.copy2(ROOT / RESERVATIONER, cls.rot / RESERVATIONER)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def skriv_reservationer(self, uppdrag):
        fil = json.loads((ROOT / RESERVATIONER).read_text(encoding="utf-8"))
        fil["uppdrag"] = uppdrag
        (self.rot / RESERVATIONER).write_text(json.dumps(fil, ensure_ascii=False, indent=2), encoding="utf-8")

    def test_check_ar_oberoende_av_reservationsfilen(self):
        self.skriv_reservationer([{"id": "prov-k8", "vad": "en rad som inte finns i repots fil"}])
        r = kor(self.rot, "--check")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_flaggan_baddar_in_uppdragen_och_check_faller_da(self):
        self.skriv_reservationer([{"id": "prov-k8", "vad": "en rad som ska nå den publicerade sidan"}])
        r = kor(self.rot, "--reservationer")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        html = (self.rot / SIDA).read_text(encoding="utf-8")
        self.assertIn("prov-k8", html)
        self.assertIn("en rad som ska nå den publicerade sidan", html)
        # Deploybygget får aldrig checkas in oupptäckt.
        self.assertEqual(kor(self.rot, "--check").returncode, 1)
        kor(self.rot)

    def test_deploybygget_saneras(self):
        self.skriv_reservationer([{"id": "prov-k8-sanering",
                                   "vad": "rör docs/IMPLEMENTATION_STATUS.md",
                                   "lage": "kräver SUPABASE_SERVICE_ROLE_KEY"}])
        r = kor(self.rot, "--reservationer")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        html = (self.rot / SIDA).read_text(encoding="utf-8")
        self.assertIn("prov-k8-sanering", html)
        self.assertNotIn("docs/IMPLEMENTATION_STATUS.md", html)
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", html)
        self.assertIn("rör [fil]", html)
        self.assertIn("kräver [env]", html)
        kor(self.rot)


class Deploykonfigurationen(unittest.TestCase):
    def test_vercel_bygger_sidan_med_uppdragsraderna(self):
        conf = json.loads((ROOT / "sites-admin/vercel.json").read_text(encoding="utf-8"))
        self.assertEqual(conf["buildCommand"], "node build.mjs --reservationer")
        self.assertEqual(conf["outputDirectory"], ".")
        self.assertIn(RESERVATIONER, conf["ignoreCommand"])


if __name__ == "__main__":
    unittest.main()
