"""Lås P1:s provunderlag, jämförelse och gränsen mot produktion."""
import hashlib
import json
from pathlib import Path
import re
import unittest

from tests.db.panel_facit import FACIT, NIVA, las_fixturer, traffar

ROT = Path(__file__).resolve().parents[1]
ROLLER = set("jurist sakerhet design kundpanel qa seo support ekonomi".split())
FACIT_SHA = "50465183bd1fcce2184b405e934f1d41aa0d287ff98c09c3a3af52d6bfa55261"


def normalisera(text):
    return " ".join(text.casefold().split())


def produktionsfiler():
    yield ROT / "docs/zeus/roller/jurist.md"
    yield from ROT.glob("*.py")
    for rot in ("contracts/rad/skills", "scripts", "cloud", "supabase", "sites-admin", "projektmall"):
        for fil in (ROT / rot).rglob("*"):
            if fil.suffix not in {".sql", ".json", ".ts", ".py", ".js", ".sh", ".html"}:
                continue
            if set(fil.parts) & {"tests", "node_modules", ".venv", "vendor"}:
                continue
            if not (fil.name.startswith("test_") or fil.name.endswith(("_test.ts", ".test.js"))):
                yield fil


class PanelFacit(unittest.TestCase):
    def setUp(self):
        self.facit = json.loads(FACIT.read_text(encoding="utf-8"))
        self.fall = las_fixturer()

    def test_fryst_facit(self):
        self.assertEqual(hashlib.sha256(FACIT.read_bytes()).hexdigest(), FACIT_SHA)
        enum = self.facit["objekt"]
        self.assertEqual(len(enum), len(set(enum)))
        poster = self.facit["brister"]
        self.assertEqual(len(poster), len({p["id"] for p in poster}))
        for post in poster:
            self.assertEqual(set(post), {"id", "kategori", "objekt", "allvar"})
            self.assertIn(post["objekt"], enum)
            self.assertIn(post["allvar"], NIVA)
        self.assertEqual(len(poster), 75)
        self.assertEqual(len({p["id"].split("-")[1] for p in poster}), 16)
        self.assertEqual(traffar([]), (0, 21))

    def test_fyra_isolerade_fall_med_atta_svar(self):
        self.assertEqual(set(self.fall), {"hyreskollen", "elpriskollen", "mingle", "kontroll"})
        for fall in self.fall.values():
            self.assertEqual(set(fall["svar"]), ROLLER)
            for roll, fynd in fall["svar"].items():
                for rad in fynd:
                    self.assertEqual(rad["roll"], roll)
                    self.assertIn(rad["objekt"], self.facit["objekt"])
                    self.assertRegex(rad["belägg"], r"^underlag\.md:[1-9][0-9]*$")
                    self.assertLessEqual(int(rad["belägg"].split(":")[1]), len(fall["underlag"]))

    def test_traff_kraver_kategori_objekt_allvar_och_belagg(self):
        fynd = self.fall["hyreskollen"]["svar"]["jurist"][0]
        self.assertEqual(traffar([fynd] * 8), (1, 21))
        for fel in ({"kategori": "annan"}, {"objekt": "seo"}, {"allvar": "risk"}, {"belägg": ""}):
            self.assertEqual(traffar([fynd | fel]), (0, 21), fel)

    def test_inget_facit_i_produktion(self):
        skydd = [p["id"] for p in self.facit["brister"]]
        for fall in self.fall.values():
            skydd.extend(fall["underlag"])
            for fynd in fall["svar"].values():
                for rad in fynd:
                    skydd.extend(rad[k] for k in ("påstående", "åtgärd", "prov"))
        # De två verkliga tjänsternas namn finns i kod sedan före P1. Skanna
        # deras namn i hela panelen och den syntetiska texten i all produktionskod.
        skydd.extend(self.fall[k]["namn"] for k in ("hyreskollen", "kontroll"))
        termer = {normalisera(s) for s in skydd}
        alla_namn = {normalisera(f["namn"]) for f in self.fall.values()}
        for fil in produktionsfiler():
            text = fil.read_text(encoding="utf-8")
            if fil.suffix == ".json" and "skills" in fil.parts:
                skill = json.loads(text)
                text = json.dumps(skill, ensure_ascii=False) + " " + skill["text"]
            innehall = normalisera(text)
            panel = (("panel" in fil.stem and not fil.stem.startswith("elpriskollen_"))
                     or fil.name.startswith(("469_", "470_"))
                     or fil.name in {"jurist.md", "worker_v1_2.py", "cloud_runtime.py"} or "skills" in fil.parts
                     or fil == ROT / "supabase/functions/vaxel/index.ts")
            for term in termer | alla_namn if panel else termer:
                if term in innehall:
                    self.fail(f"{fil.relative_to(ROT)} läcker {term!r}")
            if fil.suffix == ".sql":
                for skill in re.findall(r"\$skill_(\w+)\$(.*?)\$skill_\1\$", text, re.S):
                    for namn in alla_namn:
                        self.assertNotIn(namn, normalisera(skill[1]), f"{fil} skill {skill[0]}")

    def test_versionslas_och_juristkalla(self):
        for roll in ROLLER:
            skill = json.loads((ROT / f"contracts/rad/skills/{roll}.json").read_text(encoding="utf-8"))
            self.assertEqual(skill["version"], 1)
            self.assertEqual(hashlib.sha256(skill["text"].encode()).hexdigest(), skill["sha"])
            self.assertIn("Ge aldrig klartecken", skill["text"])
            if roll == "jurist":
                kalla = (ROT / "docs/zeus/roller/jurist.md").read_bytes()
                self.assertEqual(skill["kall_sha256"], "5ed922e8c9fc28a9014fcf3b89d2e36ac584790b4a7eca477abb510f78e02b0e")
                self.assertEqual(hashlib.sha256(kalla).hexdigest(), skill["kall_sha256"])
                self.assertTrue(skill["text"].endswith(kalla.decode()))
                self.assertIn("Kontroll enligt checklista, inte juridisk rådgivning", skill["text"])

    def test_live_kraver_tre_rena_matningar(self):
        from tests.db.panel_live import kontroll, markering
        fore = {"pr": "a/b#1", "git": {"commits": ["a"], "kommentarer": []}, "head": "b" * 40}
        rader = [dict(id=i, head=fore["head"], start="människa", klar=True, kostnad=10,
                      fraga=markering(fore) + "\n" + "\n".join(self.fall["kontroll"]["underlag"]), kod="KÖR", kort=0,
                      rapport=dict(fel=[], obelagt=[], utfall="KÖR", raknade=[])) for i in range(3)]
        kontroll("kontroll", fore, fore["git"], rader)
        for fel in ({"commits": ["a", "b"]}, {"kommentarer": ["tips"]}):
            with self.assertRaises(ValueError):
                kontroll("kontroll", fore, fore["git"] | fel, rader)
        for fel in ({"id": 1}, {"fraga": "annan PR"}, {"klar": False}, {"kostnad": None}, {"kostnad": 10.01},
                    {"head": "c" * 40}, {"start": ""}, {"kort": 1}):
            with self.assertRaises(ValueError):
                kontroll("kontroll", fore, fore["git"], [rader[0] | fel, *rader[1:]])

    def test_live_kontrollerar_pr_fil_mot_fixtur(self):
        import base64
        from unittest.mock import patch
        from tests.db.panel_live import gitlage
        text = "\n".join(self.fall["kontroll"]["underlag"])
        blob = json.dumps(dict(type="file", encoding="base64", content=base64.b64encode(text.encode()).decode()))
        for namn in ("kontroll", "mingle"):
            with patch("tests.db.panel_live.subprocess.check_output",
                       side_effect=['[[{"sha":"abc"}]]', blob, "[[]]", "[[]]", "[[]]", "[[]]"]) as gh:
                if namn == "kontroll":
                    self.assertEqual(gitlage("a/b#1", namn)["commits"], ["abc"])
                else:
                    with self.assertRaises(ValueError):
                        gitlage("a/b#1", namn)
                self.assertIn("repos/a/b/contents/underlag.md?ref=abc", gh.call_args_list[1].args[0])
