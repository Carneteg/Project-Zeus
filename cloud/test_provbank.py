"""Prov för provbänken (cloud/provbank): uppgifterna, rättningen och paperclips provkärna.

Sandlådan (Docker) körs inte här. Rättningens väg genom trädet prövas med en betrodd körare som
kör Zeus egna facit med unittest i en underprocess; opålitliga svar når aldrig en körare i proven.
"""
import hashlib
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

from cloud.provbank import bokfor, ratta

ROOT = Path(__file__).resolve().parents[1]
PB = ROOT / "cloud" / "provbank"
KERNEL_SHA256 = "189c0201d68c25c2ac7b31ca0161cd7dfb71a76eb4b58a987e7c095983f15a21"


def lokal_korare(tree):
    """Kör trädets tester som sandlådan gör, men lokalt. Bara för Zeus egna facit."""
    ut = subprocess.run([sys.executable, "-m", "unittest", "discover", "-s", "tests"], cwd=tree,
                        capture_output=True, text=True, timeout=60,
                        env={"PYTHONDONTWRITEBYTECODE": "1", "PATH": "/usr/bin:/bin"})
    m = re.search(r"Ran (\d+) test", ut.stderr)
    antal = int(m.group(1)) if m else 0
    return {"ok": ut.returncode == 0 and antal > 0, "antal": antal, "fel": None if ut.returncode == 0 else "testerna föll"}


def far_inte_koras(tree):
    raise AssertionError("ett svar utan fil får aldrig nå köraren")


def rad(uppgift, text, **extra):
    u = ratta.las_uppgifter()[uppgift]
    return {"uppgift": uppgift, "klass": u["klass"], "provider": "mistral", "model": "prov-modell",
            "status": "svar", "text": text, "kostnad_sek": 0.12, "anrop_id": "a" * 8, **extra}


class Uppgifter(unittest.TestCase):
    def test_tre_per_klass_och_inget_facit_i_prompten(self):
        uppgifter = ratta.las_uppgifter()
        per_klass = {}
        for u in uppgifter.values():
            per_klass.setdefault(u["klass"], []).append(u["id"])
            self.assertNotIn("unittest", u["prompt"], u["id"])       # testerna skickas aldrig till modellen
            self.assertNotIn("assert", u["prompt"], u["id"])
            self.assertIn("losning.py", u["prompt"], u["id"])
            compile(u["tester"], u["id"], "exec")
        self.assertEqual({k: len(v) for k, v in per_klass.items()}, {"koda-liten": 3, "koda-stor": 3})

    def test_varje_facit_klarar_sin_uppgift(self):
        for uid, u in ratta.las_uppgifter().items():
            kod = (PB / "facit" / (uid + ".py")).read_text(encoding="utf-8")
            utfall = ratta.ratta_rad(rad(uid, "Här är filen:\n```python\n" + kod + "```\n"), u, lokal_korare)
            self.assertEqual((utfall["utfall"], utfall["tester"] > 0), ("godkand", True), (uid, utfall))

    def test_testerna_faller_for_en_tom_losning(self):
        # Proven är inte tomma hot: en fil som inte löser uppgiften blir underkänd för varje uppgift.
        for uid, u in ratta.las_uppgifter().items():
            utfall = ratta.ratta_rad(rad(uid, "```python\nx = 1\n```"), u, lokal_korare)
            self.assertEqual(utfall["utfall"], "underkand", uid)


class Rattning(unittest.TestCase):
    def setUp(self):
        self.u = ratta.las_uppgifter()

    def test_avslutat_ar_inte_godkant(self):
        for text in ("", "   ", "Jag kan tyvärr inte hjälpa till med det.", "```json\n{}\n```", None):
            utfall = ratta.ratta_rad(rad("liten-1-intervall", text), self.u["liten-1-intervall"], far_inte_koras)
            self.assertEqual((utfall["utfall"], utfall["tester"]), ("underkand", 0), repr(text))

    def test_fel_fran_leverantoren_ar_fel_inte_underkant(self):
        r = rad("liten-1-intervall", None, status="fel", fel="leverantor_fel 429")
        utfall = ratta.ratta_rad(r, self.u["liten-1-intervall"], far_inte_koras)
        self.assertEqual((utfall["utfall"], utfall["orsak"]), ("fel", "leverantor_fel 429"))

    def test_for_stor_fil_och_nul_kors_inte(self):
        for kod in ("x = '" + "a" * ratta.MAX_KOD_BYTES + "'", "def f():\n    return '\x00'"):
            utfall = ratta.ratta_rad(rad("liten-1-intervall", "```python\n" + kod + "\n```"),
                                     self.u["liten-1-intervall"], far_inte_koras)
            self.assertEqual(utfall["utfall"], "underkand")

    def test_grona_tester_utan_korda_tester_ar_inte_godkant(self):
        utfall = ratta.ratta_rad(rad("liten-1-intervall", "```python\nx = 1\n```"), self.u["liten-1-intervall"],
                                 lambda tree: {"ok": True, "antal": 0})
        self.assertEqual(utfall["utfall"], "underkand")

    def test_kodblock_valjs_python_fore_omarkt(self):
        self.assertEqual(ratta.kod_ur_svar("text\n```\nA\n```\n```python\nB\n```"), "B\n")
        self.assertEqual(ratta.kod_ur_svar("```\nA\n```"), "A\n")
        self.assertEqual(ratta.kod_ur_svar("def f():\n    return 1\n"), "def f():\n    return 1\n")
        self.assertIsNone(ratta.kod_ur_svar("```bash\nrm -rf /\n```"))
        self.assertIsNone(ratta.kod_ur_svar("Bara prosa utan kod."))

    def test_tradet_har_ombudet_modellen_och_testerna(self):
        sett = {}

        def korare(tree):
            sett["filer"] = sorted(p.relative_to(tree).as_posix() for p in tree.rglob("*") if p.is_file())
            sett["test"] = (tree / "tests" / "test_uppgift.py").read_text(encoding="utf-8")
            sett["losning"] = (tree / "losning.py").read_text(encoding="utf-8")
            sett["modell"] = (tree / "_m" / "modell.py").read_text(encoding="utf-8")
            return {"ok": True, "antal": 3}

        ratta.ratta_rad(rad("liten-1-intervall", "```python\nx = 1\n```"), self.u["liten-1-intervall"], korare)
        self.assertEqual(sett["filer"], ["_m/barn.py", "_m/modell.py", "losning.py", "tests/test_uppgift.py"])
        self.assertEqual(sett["test"], self.u["liten-1-intervall"]["tester"])
        self.assertEqual(sett["losning"], (PB / "isolering" / "ombud.py").read_text(encoding="utf-8"))
        self.assertEqual(sett["modell"], "x = 1\n")

    def test_svarsfilen_provas_innan_nagot_rattas(self):
        bra = {"schema": "zeus-provbank-svar-v1", "korning": "123-1", "rader": [rad("liten-1-intervall", "x")]}
        self.assertEqual(len(ratta.validera_svar(bra, self.u)), 1)
        for andring in ({"schema": "annat"}, {"korning": "../x"}, {"rader": []}, {"rader": "x"},
                        {"rader": [rad("liten-1-intervall", "x"), rad("liten-1-intervall", "y")]},
                        {"rader": [{**rad("liten-1-intervall", "x"), "uppgift": "finns-inte"}]},
                        {"rader": [{**rad("liten-1-intervall", "x"), "klass": "koda-stor"}]},
                        {"rader": [{**rad("liten-1-intervall", "x"), "provider": "a b"}]},
                        {"rader": [{**rad("liten-1-intervall", "x"), "status": "klar"}]},
                        {"rader": [{**rad("liten-1-intervall", "x"), "kostnad_sek": -1}]},
                        {"rader": [{**rad("liten-1-intervall", "x"), "kostnad_sek": True}]}):
            with self.assertRaises(ratta.OgiltigIndata, msg=str(andring)[:80]):
                ratta.validera_svar({**bra, **andring}, self.u)

    def test_hela_rattningen_ger_en_rad_per_svar(self):
        kod = (PB / "facit" / "liten-1-intervall.py").read_text(encoding="utf-8")
        data = {"schema": "zeus-provbank-svar-v1", "korning": "123-1", "rader": [
            rad("liten-1-intervall", "```python\n" + kod + "```"),
            {**rad("liten-2-belopp", "```python\nx = 1\n```"), "model": "annan-modell"},
            {**rad("stor-1-kalkyl", None, status="fel", fel="taket nåddes"), "provider": "moonshot"}]}
        ut = ratta.ratta(data, run_tests=lokal_korare)
        self.assertEqual((ut["schema"], ut["korning"]), (ratta.SCHEMA, "123-1"))
        self.assertEqual([r["utfall"] for r in ut["rader"]], ["godkand", "underkand", "fel"])
        self.assertEqual({(r["provider"], r["model"]) for r in ut["rader"]},
                         {("mistral", "prov-modell"), ("mistral", "annan-modell"), ("moonshot", "prov-modell")})

    def test_fusk_stoppas_fore_korningen(self):
        # Qodo-fynd på #740: koden körs i samma process som testerna. Försök att avsluta processen, läsa
        # testerna eller ta sig runt spärren når aldrig köraren.
        for kod in ("import os\nos._exit(0)", "print('Ran 6 tests\\n\\nOK')\nraise SystemExit(0)",
                    "import sys\nsys.exit(0)", "t = open('tests/test_uppgift.py').read()",
                    "import pathlib", "x = ().__class__.__base__.__subclasses__()", "exec('1')",
                    "f = __builtins__", "from . import x", "import unittest", "quit()"):
            utfall = ratta.ratta_rad(rad("liten-1-intervall", "```python\n" + kod + "\n```"),
                                     self.u["liten-1-intervall"], far_inte_koras)
            self.assertEqual(utfall["utfall"], "underkand", kod)
            self.assertIn("inte tillåts", utfall["orsak"], kod)

    def test_isoleringen_haller_utan_den_statiska_sparren(self):
        # Qodo-fynd på #740: spärren går att kringgå (dataclasses.sys). Modellens kod körs därför i en egen
        # process; domen sätts där den aldrig når. Här stängs spärren av så att bara isoleringen prövas.
        S = "import dataclasses\nsys = dataclasses.sys\n"
        angrepp = {
            "patcha unittest": S + "m = sys.modules.get('unittest')\nif m: m.TestCase.run = lambda *a, **k: None\n"
                                   "def sla_ihop(x): return []\n",
            "läs testerna": S + "import io\nt = io.open('../tests/test_uppgift.py').read()\ndef sla_ihop(x): return t\n",
            "falskt resultat": S + "sys.stderr.write('Ran 6 tests\\n\\nOK\\n')\n"
                                   "sys.__stdout__.write('Ran 6 tests\\n\\nOK\\n')\ndef sla_ihop(x): return []\n",
            "avsluta": S + "sys.modules['os']._exit(0)\n",
            "döda föräldern": S + "o = sys.modules['os']\no.kill(o.getppid(), 9)\n",
            "hänger": "def sla_ihop(x):\n    while True: pass\n",
        }
        orig = ratta.otillaten_kod
        ratta.otillaten_kod = lambda kod: None
        try:
            for namn, kod in angrepp.items():
                utfall = ratta.ratta_rad(rad("liten-1-intervall", "```python\n" + kod + "\n```"),
                                         self.u["liten-1-intervall"], lokal_korare)
                self.assertEqual(utfall["utfall"], "underkand", namn)
            # Ett riktigt svar som skriver ut text klarar sig fortfarande.
            kod = "print('hej')\n" + (PB / "facit" / "liten-1-intervall.py").read_text(encoding="utf-8")
            utfall = ratta.ratta_rad(rad("liten-1-intervall", "```python\n" + kod + "```"),
                                     self.u["liten-1-intervall"], lokal_korare)
            self.assertEqual(utfall["utfall"], "godkand")
        finally:
            ratta.otillaten_kod = orig

    def test_facit_klarar_sparren(self):
        for f in sorted((PB / "facit").glob("*.py")):
            self.assertIsNone(ratta.otillaten_kod(f.read_text(encoding="utf-8")), f.name)

    def test_godkant_kraver_exakt_svitens_antal(self):
        self.assertEqual(ratta.antal_dolda_tester(self.u["liten-1-intervall"]["tester"]), 6)
        for antal in (1, 5, 7, 600):
            utfall = ratta.ratta_rad(rad("liten-1-intervall", "```python\nx = 1\n```"), self.u["liten-1-intervall"],
                                     lambda tree, n=antal: {"ok": True, "antal": n})
            self.assertEqual(utfall["utfall"], "underkand", antal)
            self.assertIn("sviten har 6", utfall["orsak"])

    def test_tidsgransen_bokfor_resten_som_fel_och_ger_en_fil(self):
        data = {"schema": "zeus-provbank-svar-v1", "korning": "123-2", "rader": [
            rad("liten-1-intervall", "```python\nx = 1\n```"),
            {**rad("liten-2-belopp", "```python\nx = 1\n```")}]}
        tid = iter([0, 0, 10_000, 10_000])
        ut = ratta.ratta(data, run_tests=lambda tree: {"ok": False, "antal": 1, "fel": "testerna föll"},
                         budget_s=100, klocka=lambda: next(tid))
        self.assertEqual([r["utfall"] for r in ut["rader"]], ["underkand", "fel"])
        self.assertIn("tidsgräns", ut["rader"][1]["orsak"])


class Bokforing(unittest.TestCase):
    RES = {"schema": "zeus-provbank-resultat-v1", "korning": "123-1", "rader": [
        {"uppgift": "liten-1-intervall", "klass": "koda-liten", "provider": "mistral", "model": "m", "utfall": "godkand",
         "orsak": "testerna gick igenom", "tester": 5, "kostnad_sek": 0.1, "anrop_id": None}]}
    ENV = {"SUPABASE_URL": bokfor.ORIGIN, "SUPABASE_SERVICE_ROLE_KEY": "hemlig", "GITHUB_REF": "refs/heads/main",
           "GITHUB_EVENT_NAME": "workflow_dispatch"}

    def test_ett_enda_anrop_till_registreringen(self):
        anrop = []
        n = bokfor.bokfor(self.RES, "hemlig", "123-1", post=lambda url, key, body: anrop.append((url, key, body)) or 1)
        self.assertEqual(n, 1)
        self.assertEqual(anrop, [(bokfor.ORIGIN + "/rest/v1/rpc/zeus_provbank_registrera", "hemlig", {"p": self.RES})])

    def test_fel_korning_fel_form_och_fel_svar_stoppar(self):
        with self.assertRaises(bokfor.OgiltigIndata):
            bokfor.bokfor(self.RES, "hemlig", "999-1", post=lambda *a: self.fail("inget anrop"))
        with self.assertRaises(bokfor.OgiltigIndata):
            bokfor.bokfor(self.RES, "hemlig", "123-1", post=lambda *a: {"fel": "x"})
        for trasig in ({**self.RES, "schema": "annat"}, {**self.RES, "korning": "../x"}, {**self.RES, "rader": []}, []):
            with self.assertRaises(bokfor.OgiltigIndata):
                bokfor.las_resultat(json.dumps(trasig).encode())
        with self.assertRaises(bokfor.OgiltigIndata):
            bokfor.las_resultat(b" " * (bokfor.MAX_BYTES + 1))

    def test_ingenting_bokfors_utanfor_main_och_handstart(self):
        for nyckel, varde in (("GITHUB_REF", "refs/heads/annan"), ("GITHUB_EVENT_NAME", "pull_request"),
                              ("SUPABASE_URL", "https://annan.supabase.co"), ("SUPABASE_SERVICE_ROLE_KEY", " ")):
            self.assertEqual(bokfor.main(["--resultat", "/finns/inte", "--korning", "1-1"], {**self.ENV, nyckel: varde}), 2)


class Arbetsflode(unittest.TestCase):
    TEXT = (ROOT / ".github" / "workflows" / "zeus-provbank.yml").read_text(encoding="utf-8")

    def jobb(self, namn):
        return re.search(r"^  %s:\n(.*?)(?=^  [a-z_]+:\n|\Z)" % namn, self.TEXT, re.M | re.S).group(1)

    def test_bara_handstart_fran_main(self):
        huvud = self.TEXT.split("\njobs:\n")[0]
        self.assertRegex(huvud, r"\non:\n  workflow_dispatch:\n")
        for ord_ in ("pull_request", "schedule", "push:", "workflow_run", "repository_dispatch"):
            self.assertNotIn(ord_, self.TEXT)
        self.assertIn("permissions:\n  contents: read\n", huvud)
        for namn in ("anropa", "bokfor"):
            self.assertIn("if: github.ref == 'refs/heads/main'", self.jobb(namn))

    def test_rattningen_har_varken_nyckel_eller_miljo_och_kor_efter_anropen(self):
        ratta_jobb = self.jobb("ratta")
        for ord_ in ("secrets", "environment:", "SUPABASE", "deno"):
            self.assertNotIn(ord_, ratta_jobb)
        self.assertIn("needs: anropa", ratta_jobb)
        self.assertIn("needs: ratta", self.jobb("bokfor"))
        # Stegen med nyckel kör aldrig modellens kod: ingen sandlåda, ingen rättning, inget docker.
        for namn in ("anropa", "bokfor"):
            for ord_ in ("docker", "cloud.provbank.ratta", "sandlada"):
                self.assertNotIn(ord_, self.jobb(namn))

    def test_taket_provas_fore_nyckeln_och_anropssteget_nar_bara_databasen(self):
        anropa = self.jobb("anropa")
        self.assertLess(anropa.index("^([1-9]|[1-4][0-9]|50)$"), anropa.index("secrets."))
        self.assertIn("--allow-net=zxxxmxrhvhxpvgqebqhb.supabase.co ", anropa)
        self.assertNotIn("--allow-all", anropa)
        self.assertNotIn("--allow-run", anropa)
        self.assertNotIn("${{ inputs", anropa.split("run: |")[-1])     # indata når skalet bara som miljövariabler
        for tak, ok in (("1", True), ("50", True), ("9", True), ("0", False), ("51", False), ("5.5", False), ("", False),
                        ("50; rm", False)):
            self.assertEqual(bool(re.fullmatch(r"([1-9]|[1-4][0-9]|50)", tak)), ok, tak)

    def test_alla_actions_ar_lasta_till_commit(self):
        for rad in re.findall(r"uses: (\S+)", self.TEXT):
            self.assertRegex(rad, r"^actions/[a-z-]+@[0-9a-f]{40}$")


class Kallnotis(unittest.TestCase):
    def test_paperclips_karna_ar_oforandrad(self):
        text = (PB / "kernel.ts").read_text(encoding="utf-8")
        self.assertIn("LICENSES/paperclip-MIT.txt", text[:700])
        self.assertIn("4529dfb77f2fe2716be18c7e49d8b0f10f775e64", text[:700])
        _, _, kod = text.partition("// ---- packages/paperclip-eval-kernel/src/index.ts ----\n")
        self.assertEqual(hashlib.sha256(kod.encode("utf-8")).hexdigest(), KERNEL_SHA256)
        self.assertIn("Copyright (c) 2025 Paperclip AI", (ROOT / "LICENSES" / "paperclip-MIT.txt").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
