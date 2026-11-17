"""Reservationsfilen docs/zeus/RESERVATIONER.json (planen ända till ända 2026-11-17, K1).

Körs av kontrakt.yml ("Alla Python-tester", unittest discover -s tests); ingen workflow ändras.
Proven är byggda för att inte ge falskt rött:
- på main (push, även efter squash-merge) är GITHUB_HEAD_REF tom, och PR-provet hoppas över;
- på en PR läses bara det HEAD^1..HEAD lägger till (checkout har fetch-depth: 2); kan git inte läsa intervallet
  hoppas provet över med orsak;
- driftflödets grenar (zeus-drift-godkand/) och grenar utan claude/ eller codex/ prövas bara mot att numret är
  reserverat alls;
- lokalt utan GITHUB_HEAD_REF hoppas PR-provet över; filproven kräver ingen git-historik.
"""
import copy
import importlib.util
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location("reservationer", REPO / "scripts" / "reservationer.py")
res = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(res)


def syntetisk():
    """En minimal giltig fil, oberoende av den riktiga."""
    return {
        "version": 1,
        "samordnare": "claude",
        "agare": ["claude", "codex"],
        "regler": "Reservera innan filen skapas.",
        "migrationer": [
            {"nummer": 332, "agare": "codex", "gren": "codex/a", "pr": 884, "syfte": "a", "status": "oppen"},
            {"nummer": 333, "agare": "claude", "gren": "claude/b", "pr": None, "syfte": "b", "status": "reserverad"},
        ],
        "omraden": {
            "claude": ["scripts/**", "tests/db/**"],
            "codex": ["cloud/**"],
            "delade": ["tests/db/selftest.sh"],
        },
        "uppdrag": [
            {"id": "x", "vad": "x", "byggare": "claude", "granskare": "codex", "lage": "x", "gren": "claude/b",
             "pr": None},
        ],
    }


class DagensFil(unittest.TestCase):
    """Positiva prov: den incheckade filen och migrationerna på grenen."""

    @classmethod
    def setUpClass(cls):
        cls.data = res.ladda()

    def test_formen_ar_giltig(self):
        self.assertEqual(res.fel_i_form(self.data), [])

    def test_varje_migration_fran_332_ar_reserverad(self):
        self.assertEqual(res.fel_mot_filer(self.data, res.nummer_pa_disk()), [])

    def test_skrivomraden_overlappar_inte(self):
        self.assertEqual(res.fel_i_omraden(self.data), [])

    def test_samordnaren_ar_claude(self):
        self.assertEqual(self.data["samordnare"], "claude")
        self.assertEqual(sorted(self.data["agare"]), ["claude", "codex"])

    def test_nasta_nummer_ar_ledigt(self):
        n = res.nasta_nummer(self.data, res.nummer_pa_disk())
        self.assertNotIn(n, {r["nummer"] for r in self.data["migrationer"]})
        self.assertGreater(n, max(res.nummer_pa_disk()))

    def test_pr_lagger_bara_till_reserverade_migrationer(self):
        gren = os.environ.get("GITHUB_HEAD_REF", "").strip()
        if not gren:
            self.skipTest("inte en pull request (GITHUB_HEAD_REF saknas eller är tom, som på main och lokalt)")
        tillagda = res.tillagda_migrationer(REPO, "HEAD^1..HEAD")
        if tillagda is None:
            self.skipTest("git kan inte läsa HEAD^1..HEAD (grund klon eller ingen förälder); PR-provet hoppas över")
        self.assertEqual(res.fel_i_pr(self.data, gren, tillagda), [])


class Negativa(unittest.TestCase):
    """Negativa prov med syntetiska data: varje regel nekar det den ska neka."""

    def test_syntetisk_ar_godkand(self):
        d = syntetisk()
        self.assertEqual(res.fel_i_form(d), [])
        self.assertEqual(res.fel_mot_filer(d, [331, 332, 333]), [])
        self.assertEqual(res.fel_i_omraden(d), [])

    def test_oreserverat_nummer_nekas(self):
        fel = res.fel_mot_filer(syntetisk(), [331, 332, 333, 334])
        self.assertEqual(len(fel), 1)
        self.assertIn("migration 334", fel[0])
        self.assertIn("inte reserverad", fel[0])

    def test_aldre_nummer_an_332_kravs_inte(self):
        self.assertEqual(res.fel_mot_filer(syntetisk(), [100, 286, 331]), [])

    def test_fil_for_struket_nummer_nekas(self):
        d = syntetisk()
        d["migrationer"][1]["status"] = "struken"
        self.assertIn("struket", " ".join(res.fel_mot_filer(d, [333])))

    def test_dubbla_nummer_nekas(self):
        d = syntetisk()
        d["migrationer"].append(dict(d["migrationer"][0], gren="claude/c", agare="claude"))
        self.assertIn("migration 332: numret är reserverat två gånger", res.fel_i_form(d))

    def test_okand_agare_status_och_falt_nekas(self):
        d = syntetisk()
        d["migrationer"][0]["agare"] = "kimi"
        d["migrationer"][1]["status"] = "klar"
        del d["migrationer"][1]["syfte"]
        d["migrationer"].append({"nummer": 331, "agare": "claude", "gren": "claude/x", "pr": "884", "syfte": "x",
                                 "status": "oppen"})
        fel = " | ".join(res.fel_i_form(d))
        for del_ in ("okänd ägare 'kimi'", "okänd status 'klar'", "fältet syfte saknas", "gäller från 332",
                     "pr ska vara ett PR-nummer"):
            self.assertIn(del_, fel)

    def test_saknade_toppfalt_nekas(self):
        d = syntetisk()
        del d["omraden"]
        self.assertEqual(res.fel_i_form(d), ["fältet omraden saknas"])
        self.assertEqual(res.fel_i_form([]), ["filen är inte ett JSON-objekt"])

    def test_samordnaren_maste_vara_agare(self):
        d = syntetisk()
        d["samordnare"] = "zeus"
        self.assertIn("samordnaren 'zeus' finns inte bland ägarna", res.fel_i_form(d))

    def test_byggaren_granskar_inte_sitt_eget(self):
        d = syntetisk()
        d["uppdrag"][0]["granskare"] = "claude"
        self.assertIn("byggaren granskar aldrig sitt eget", " ".join(res.fel_i_form(d)))

    def test_fel_gren_nekas(self):
        d = syntetisk()
        fel = res.fel_i_pr(d, "claude/b", [332])
        self.assertEqual(len(fel), 1)
        self.assertIn("reserverad för codex/a", fel[0])
        self.assertEqual(res.fel_i_pr(d, "codex/a", [332]), [])

    def test_oreserverat_nummer_i_pr_nekas_for_alla_grenar(self):
        d = syntetisk()
        for gren in ("claude/b", "codex/a", "zeus-drift-godkand/kvitto-334-run-1", "kvitto-334"):
            self.assertTrue(res.fel_i_pr(d, gren, [334]), gren)

    def test_driftflodet_och_andra_grenar_provas_bara_mot_reservationen(self):
        d = syntetisk()
        self.assertEqual(res.fel_i_pr(d, "zeus-drift-godkand/kvitto-332-run-1", [332, 333]), [])
        self.assertEqual(res.fel_i_pr(d, "kvitto-333", [333]), [])
        # Ett prefix som bara liknar en agentgren är ingen agentgren.
        self.assertEqual(res.fel_i_pr(d, "claude-x/b", [332]), [])

    def test_pr_utan_migrationer_och_aldre_nummer_godkanns(self):
        self.assertEqual(res.fel_i_pr(syntetisk(), "claude/b", []), [])
        self.assertEqual(res.fel_i_pr(syntetisk(), "claude/b", [331]), [])

    def test_overlappande_omraden_nekas(self):
        d = syntetisk()
        d["omraden"]["codex"].append("tests/db/kort_*.sh")
        fel = res.fel_i_omraden(d)
        self.assertEqual(len(fel), 1)
        self.assertIn("'tests/db/**'", fel[0])
        self.assertIn("'tests/db/kort_*.sh'", fel[0])

    def test_delad_fil_hos_en_agare_nekas_men_inte_under_delade(self):
        d = syntetisk()
        d["omraden"]["codex"].append("tests/db/selftest.sh")
        self.assertTrue(res.fel_i_omraden(d))
        d = syntetisk()
        d["omraden"]["delade"].append("cloud/**")
        self.assertEqual(res.fel_i_omraden(d), [])

    def test_monsteroverlapp(self):
        ja = [("cloud/**", "cloud/a.py"), ("cloud/**", "**"), ("a/*.py", "a/b*"), ("tests/db/**", "tests/*/x.sh"),
              ("docs/reviews/MIGRATION-*-DRIFT-*.md", "docs/reviews/MIGRATION-332-*"), ("x", "x")]
        nej = [("cloud/**", "cloudx/a"), ("cloud/**", "cloud"), ("a/*.py", "a/b/c.py"), ("scripts/**", "tests/**"),
               ("tests/test_baslinje_*.py", "tests/db/**"), ("a/*", "a/b/*"), ("x", "y")]
        for a, b in ja:
            self.assertTrue(res.monster_overlappar(a, b), (a, b))
            self.assertTrue(res.monster_overlappar(b, a), (b, a))
        for a, b in nej:
            self.assertFalse(res.monster_overlappar(a, b), (a, b))
            self.assertFalse(res.monster_overlappar(b, a), (b, a))

    def test_nasta_nummer_aterbrukar_inte_strukna(self):
        d = syntetisk()
        d["migrationer"].append({"nummer": 340, "agare": "claude", "gren": "claude/z", "pr": None, "syfte": "z",
                                 "status": "struken"})
        self.assertEqual(res.nasta_nummer(d, [331, 332]), 341)
        self.assertEqual(res.nasta_nummer({"migrationer": []}, [331]), 332)

    def test_dagens_fil_med_en_extra_oreserverad_migration_nekas(self):
        d = copy.deepcopy(res.ladda())
        n = res.nasta_nummer(d, res.nummer_pa_disk())
        self.assertTrue(res.fel_mot_filer(d, res.nummer_pa_disk() + [n]))


def _git(rot, *args):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@example.invalid", GIT_COMMITTER_NAME="t",
               GIT_COMMITTER_EMAIL="t@example.invalid", GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull)
    subprocess.run(["git", "-C", str(rot), *args], check=True, capture_output=True, env=env)


class GitLasning(unittest.TestCase):
    """tillagda_migrationer mot ett tillfälligt git-repo, som kontrakt.yml ser det."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.rot = Path(self._tmp.name)
        (self.rot / "supabase" / "migrations" / "strukna").mkdir(parents=True)
        _git(self.rot, "init", "-q")
        (self.rot / "supabase" / "migrations" / "331_a.sql").write_text("-- a\n")
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "bas")

    def tearDown(self):
        self._tmp.cleanup()

    def test_utan_foralder_ger_none(self):
        self.assertIsNone(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"))

    def test_utan_git_ger_none(self):
        with tempfile.TemporaryDirectory() as tom:
            self.assertIsNone(res.tillagda_migrationer(Path(tom), "HEAD^1..HEAD"))

    def test_tillagda_och_omdopta_raknas_men_inte_andrade_och_strukna(self):
        m = self.rot / "supabase" / "migrations"
        (m / "331_a.sql").write_text("-- a ändrad\n")
        (m / "334_b.sql").write_text("-- b\n")
        (m / "STATUS.json").write_text("{}\n")
        (m / "strukna" / "335_c.sql").write_text("-- c\n")
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "pr")
        self.assertEqual(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"), [334])
        # En omnumrering (git mv) räknas som en ny fil, inte som ett namnbyte.
        _git(self.rot, "mv", "supabase/migrations/334_b.sql", "supabase/migrations/336_b.sql")
        _git(self.rot, "commit", "-q", "-m", "omnumrering")
        self.assertEqual(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"), [336])


if __name__ == "__main__":
    unittest.main()
