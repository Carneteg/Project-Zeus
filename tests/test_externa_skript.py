"""Prov för de tre skript som är hämtade från ai-orchestrator (scripts/prompt_check.py,
scripts/done_on_main.py, scripts/wall_check.py) och för paperclips kvotläsare i Växeln.

Skripten körs som de används: som egna processer mot ett tillfälligt git-repo. Proven täcker
både upstreams beteende som Zeus förlitar sig på och varje Zeus-ändring (märkt "Zeus:" i koden).
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SKRIPT = REPO / "scripts"

# Upstreamfilernas SHA-256 vid de låsta commits som third_party/references/registry.json anger.
PAPERCLIP_RESET = "5de10425cc3639c00f64161ac914ad3302ed77a08d98ee746659cd3992ea7f6b"
PAPERCLIP_RETRY = "17f966eeb322147e56c1c97071f608d6412c744970bdc42ff4ef5af8c6a63bd9"


def kor(skript, *args, cwd=None):
    return subprocess.run([sys.executable, str(SKRIPT / skript), *args], cwd=cwd, capture_output=True,
                          text=True, encoding="utf-8")


def git(rot, *args):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.invalid", GIT_COMMITTER_NAME="t",
               GIT_COMMITTER_EMAIL="t@example.invalid", GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull)
    ut = subprocess.run(["git", "-C", str(rot), *args], capture_output=True, text=True, encoding="utf-8", env=env)
    if ut.returncode:
        raise AssertionError(f"git {args}: {ut.stderr}")
    return ut.stdout.strip()


class Repo(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.rot = Path(self._tmp.name)
        git(self.rot, "init", "-q", "-b", "main")
        (self.rot / "a.txt").write_text("ett\n", encoding="utf-8")
        self.commit("start")

    def tearDown(self):
        self._tmp.cleanup()

    def commit(self, rubrik):
        git(self.rot, "add", "-A")
        git(self.rot, "commit", "-q", "-m", rubrik)
        return git(self.rot, "rev-parse", "HEAD")

    def fil(self, namn, text):
        p = self.rot / namn
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
        return str(p)


class PromptCheck(Repo):
    def prompt(self, kropp, huvud="# Uppdrag\n"):
        return self.fil("prompt.md", huvud + "\n---\n" + kropp)

    def kontroll(self, kropp, *args, **kw):
        ut = kor("prompt_check.py", self.prompt(kropp, **kw), "--root", str(self.rot), "--ref", "HEAD", "--json", *args)
        return ut.returncode, json.loads(ut.stdout)[0]

    def test_fardig_prompt_godtas(self):
        kod, r = self.kontroll("Read first: `a.txt`\nDONE MEANS: PR:en är mergad och CI är grön på sluthead.\n"
                               "HARD STOP: 120 minutes after launch.\nEXPECTED: 60 minutes\nFråga aldrig Tobias; välj en väg.\n")
        self.assertEqual((kod, r["refused"]), (0, []))
        self.assertEqual(r["hard_stop"], {"minutes_after_launch": 120.0})
        self.assertEqual(r["expected_minutes"], 60.0)

    def test_saknat_klart_och_saknat_stopp_nekas(self):
        kod, r = self.kontroll("Gör uppgiften.\n")
        self.assertEqual(kod, 1)
        self.assertTrue(any("DONE MEANS" in x for x in r["refused"]))
        self.assertTrue(any("HARD STOP" in x for x in r["refused"]))

    def test_klart_i_huvudet_racker_inte(self):
        kod, r = self.kontroll("HARD STOP: 60 minutes after launch\n", huvud="DONE MEANS: PR mergad\n")
        self.assertEqual(kod, 1)
        self.assertTrue(any("head only" in x for x in r["refused"]))

    def test_enbart_tid_ar_inte_klart_aven_pa_svenska(self):
        for rad in ("DONE MEANS: 90 minutes", "DONE MEANS: 90 minuter", "DONE MEANS: efter två timmar",
                    "DONE MEANS: inom en halvtimme"):
            kod, r = self.kontroll(rad + "\nHARD STOP: 120 minutes after launch\n")
            self.assertEqual(kod, 1, rad)
            self.assertTrue(any("only a time" in x for x in r["refused"]), (rad, r["refused"]))
        kod, r = self.kontroll("DONE MEANS: testerna är gröna inom 90 minuter\nHARD STOP: 120 minutes after launch\n")
        self.assertEqual((kod, r["refused"]), (0, []))

    def test_uppmaning_att_fraga_nekas_pa_bada_spraken(self):
        for rad in ("Ask the operator before merging.", "Fråga Tobias före merge.", "Fråga om något är oklart.",
                    "Stäm av med ägaren först."):
            kod, r = self.kontroll("DONE MEANS: PR mergad\nHARD STOP: 60 minutes after launch\n" + rad + "\n")
            self.assertEqual(kod, 1, rad)
            self.assertTrue(any("tells the session to ask" in x for x in r["refused"]), rad)
        for rad in ("Never ask the operator.", "Fråga aldrig Tobias.", "Du ska inte fråga ägaren."):
            kod, r = self.kontroll("DONE MEANS: PR mergad\nHARD STOP: 60 minutes after launch\n" + rad + "\n")
            self.assertEqual((kod, r["refused"]), (0, []), rad)

    def test_las_forst_fil_som_saknas_nekas(self):
        kod, r = self.kontroll("Read first: `docs/HANDOFF.md`\nDONE MEANS: PR mergad\nHARD STOP: 60 minutes after launch\n")
        self.assertEqual(kod, 1)
        self.assertTrue(any("docs/HANDOFF.md" in x for x in r["refused"]))

    def test_stopp_med_tidszon_nekas(self):
        kod, r = self.kontroll("DONE MEANS: PR mergad\nHARD STOP at 17:30 UTC\n")
        self.assertEqual(kod, 1)
        self.assertTrue(any("am, pm or a zone" in x for x in r["refused"]))

    def test_olasbar_fil_ger_2(self):
        self.assertEqual(kor("prompt_check.py", str(self.rot / "finns-inte.md")).returncode, 2)


class DoneOnMain(Repo):
    def kor(self, *args):
        return kor("done_on_main.py", "--root", str(self.rot), "--ref", "main", "--no-fetch", *args)

    def test_inget_har_hant_ger_0(self):
        start = git(self.rot, "rev-parse", "HEAD")
        self.fil("b.txt", "annat\n")
        self.commit("helt orelaterad ändring")
        ut = self.kor("--since", start, "--files", "a.txt", "--title", "återprov av modellanslutning")
        self.assertEqual(ut.returncode, 0, ut.stdout)

    def test_fil_rord_ger_1(self):
        start = git(self.rot, "rev-parse", "HEAD")
        self.fil("a.txt", "två\n")
        sha = self.commit("rättar a")
        ut = self.kor("--since", start, "--files", "a.txt")
        self.assertEqual(ut.returncode, 1)
        self.assertIn(f"BY FILES: {sha[:7]}", ut.stdout)

    def test_svenska_ord_med_a_a_o_matchar(self):
        start = git(self.rot, "rev-parse", "HEAD")
        self.fil("c.txt", "x\n")
        self.commit("Växeln: återprov läser leverantörens återställning")
        ut = self.kor("--since", start, "--title", "återprov av leverantörens återställning")
        self.assertEqual(ut.returncode, 1, ut.stdout)
        self.assertIn("BY WORDS", ut.stdout)
        self.assertIn("(shares: leverantörens, återprov, återställning)", ut.stdout)   # hela ord, inte "terst", "llning"
        # Småord räcker inte: "från" och "till" är för vanliga för att peka ut något.
        ut = self.kor("--since", start, "--title", "flytt från katalog till arkiv")
        self.assertEqual(ut.returncode, 0, ut.stdout)

    def test_vagrar_hellre_an_svarar_tomt(self):
        self.assertEqual(self.kor("--files", "a.txt").returncode, 2)                       # ingen start
        self.assertEqual(self.kor("--since", "0" * 40, "--files", "a.txt").returncode, 2)  # start som inte finns
        start = git(self.rot, "rev-parse", "HEAD")
        self.assertEqual(self.kor("--since", start, "--files", "saknas.txt").returncode, 2)  # inget att titta på
        ut = kor("done_on_main.py", "--root", str(self.rot), "--ref", "origin/main", "--no-fetch", "--since", start, "--files", "a.txt")
        self.assertEqual(ut.returncode, 2)


class WallCheck(Repo):
    NYCKEL = "sk-" + "provvarde" + "0123456789abcdef"   # byggs ihop: filen ska inte själv bära formen

    def kor(self, *args):
        return kor("wall_check.py", "--root", str(self.rot), *args)

    def test_text_med_nyckelform_stoppas(self):
        f = self.fil("body.md", f"Se loggen: {self.NYCKEL}\n")
        ut = self.kor("--shape", "api key shape", "--text-file", f)
        self.assertEqual(ut.returncode, 1)
        self.assertIn("api key shape", ut.stdout)
        ren = self.fil("ren.md", "Inget hemligt här, bara commit 32fbc210bd5b801f67445e497ce149c0218f286b.\n")
        self.assertEqual(self.kor("--shape", "api key shape", "--text-file", ren).returncode, 0)

    def test_shape_valjer_monster(self):
        f = self.fil("body.md", "commit 32fbc210bd5b801f67445e497ce149c0218f286b och 3f2c8b6e-1111-4222-8333-444455556666\n")
        alla = self.kor("--text-file", f)
        self.assertEqual(alla.returncode, 1)
        self.assertIn("long hex token", alla.stdout)
        self.assertIn("uuid", alla.stdout)
        en = self.kor("--shape", "uuid", "--text-file", f)
        self.assertEqual(en.returncode, 1)
        self.assertNotIn("long hex token", en.stdout)
        self.assertIn("1 built-in shapes", en.stdout)
        okand = self.kor("--shape", "finns inte", "--text-file", f)
        self.assertEqual(okand.returncode, 2)
        self.assertIn("unknown shape", okand.stderr)

    def test_added_laser_bara_tillagda_rader(self):
        self.fil("gammal.txt", f"gammal fixtur {self.NYCKEL}\n")
        bas = self.commit("gammal fixtur")
        self.fil("gammal.txt", f"gammal fixtur {self.NYCKEL}\nny ofarlig rad\n")
        self.fil("ny.txt", "ren\n")
        self.commit("ofarligt")
        ut = self.kor("--shape", "api key shape", "--added", f"{bas}..HEAD")
        self.assertEqual(ut.returncode, 0, ut.stdout)        # den gamla raden är inte tillagd
        self.fil("ny.txt", f"ren\nläckt {self.NYCKEL}\n")
        self.commit("läcka")
        ut = self.kor("--shape", "api key shape", "--added", f"{bas}..HEAD")
        self.assertEqual(ut.returncode, 1)
        self.assertIn("ny.txt:", ut.stdout)
        self.assertNotIn("gammal.txt", ut.stdout)
        self.assertEqual(self.kor("--shape", "api key shape", "--added", "finns-inte..HEAD").returncode, 2)
        self.assertNotIn(self.NYCKEL, ut.stdout)             # grinden skriver inte ut den funna nyckeln
        # En tillagd rad som ser ut som ett filhuvud flyttar inte resten till en undantagen sökväg.
        self.fil("smyg.txt", f"++ b/tests/falsk.py\nläckt {self.NYCKEL}\n")
        self.commit("smyg")
        ut = self.kor("--shape", "api key shape", "--added", "HEAD~1..HEAD", "--skip", "tests/*")
        self.assertEqual(ut.returncode, 1, ut.stdout)
        self.assertIn("smyg.txt:", ut.stdout)
        # En sökväg med å, ä och ö läses, inte citeras och hoppas över.
        self.fil("räkmacka.txt", f"läckt {self.NYCKEL}\n")
        self.commit("svenska tecken")
        ut = self.kor("--shape", "api key shape", "--added", "HEAD~1..HEAD")
        self.assertEqual(ut.returncode, 1, ut.stdout)
        self.assertIn("räkmacka.txt:", ut.stdout)
        # Zeus: en lokal git-inställning utan a/ och b/ får inte göra grinden blind.
        git(self.rot, "config", "diff.noprefix", "true")
        self.assertEqual(self.kor("--shape", "api key shape", "--added", f"{bas}..HEAD").returncode, 1)

    def test_ordlista_och_staged(self):
        lista = self.fil("../lista-%s.txt" % os.getpid(), "acme corp\n=order_events\n")
        try:
            self.fil("d.txt", "Kund: Acme-Corp\norder events i prosa\n")
            git(self.rot, "add", "d.txt")
            ut = self.kor("--no-built-in", "--list", lista, "--staged")
            self.assertEqual(ut.returncode, 1)
            self.assertIn("term 'acme corp'", ut.stdout)
            self.assertNotIn("order_events", ut.stdout)
        finally:
            os.unlink(lista)
        self.assertEqual(self.kor("--no-built-in").returncode, 2)   # inget att kontrollera är inte grönt


class Kallnotiser(unittest.TestCase):
    """Återanvänd kod bär källa och licens, och paperclips filer är oförändrade (ADR-002)."""

    def test_skripten_pekar_pa_kalla_och_licens(self):
        for namn in ("prompt_check.py", "done_on_main.py", "wall_check.py"):
            huvud = (SKRIPT / namn).read_text(encoding="utf-8")[:900]
            self.assertIn("7622989978b2fc4e86ce747ea1f2663a0ecfdfb2", huvud, namn)
            self.assertIn("LICENSES/ai-orchestrator-MIT.txt", huvud, namn)
        for licens, agare in (("ai-orchestrator-MIT.txt", "Copyright (c) 2026 Rob Brautigam"),
                              ("paperclip-MIT.txt", "Copyright (c) 2025 Paperclip AI")):
            text = (REPO / "LICENSES" / licens).read_text(encoding="utf-8")
            self.assertIn("MIT License", text)
            self.assertIn(agare, text)

    def test_paperclips_kod_ar_oforandrad(self):
        text = (REPO / "supabase/functions/vaxel/provider_quota_reset.ts").read_text(encoding="utf-8")
        self.assertIn("LICENSES/paperclip-MIT.txt", text[:700])
        self.assertIn("4529dfb77f2fe2716be18c7e49d8b0f10f775e64", text[:700])
        _, _, rest = text.partition("// ---- server/src/services/provider-quota-reset.ts ----\n")
        reset, _, retry = rest.partition("\n// ---- server/src/services/provider-retry-after.ts ----\n")
        self.assertEqual(hashlib.sha256(reset.encode("utf-8")).hexdigest(), PAPERCLIP_RESET)
        self.assertEqual(hashlib.sha256(retry.encode("utf-8")).hexdigest(), PAPERCLIP_RETRY)


if __name__ == "__main__":
    unittest.main()
