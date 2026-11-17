"""Reservationsfilen docs/zeus/RESERVATIONER.json (planen ända till ända 2026-11-17, K1).

Körs av kontrakt.yml ("Alla Python-tester", unittest discover -s tests); ingen workflow ändras.
Proven är byggda för att inte ge falskt rött:
- på main (push, även efter squash-merge) är GITHUB_HEAD_REF tom, och PR-provet hoppas över;
- på en PR läses bara det HEAD^1..HEAD lägger till (checkout har fetch-depth: 2); kan git inte läsa intervallet
  hoppas provet över med orsak;
- driftflödets grenar (zeus-drift-godkand/) prövas bara mot att numret är reserverat alls; alla andra grenar måste
  ha en reservation med just sin gren;
- lokalt utan GITHUB_HEAD_REF hoppas PR-provet över; filproven kräver ingen git-historik.
I GitHub Actions (GITHUB_ACTIONS=true) på en PR fäller provet om git inte kan läsa HEAD^1..HEAD, så att en framtida
grund klon inte gör provet tyst grönt. Det enda jobb som kör unittest discover -s tests på pull_request (kontrakt.yml,
jobbet python) har fetch-depth: 2.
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
        last, fore = res.reservationer_i_rev(REPO, "HEAD^1")
        if tillagda is None or not last:
            orsak = "git kan inte läsa HEAD^1..HEAD (grund klon eller ingen förälder)"
            if os.environ.get("GITHUB_ACTIONS") == "true":
                self.fail(orsak + ". I CI ska checkout ha fetch-depth: 2 eller mer (kontrakt.yml); utan diffen"
                          " prövas inte PR:ens migrationer mot reservationsfilen")
            self.skipTest(orsak + "; PR-provet hoppas över utanför CI")
        self.assertEqual(res.fel_i_pr(self.data, gren, tillagda) + res.fel_i_andrade_rader(fore, self.data, gren), [])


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

    def test_uppdragens_textfalt_ska_vara_strangar(self):
        for falt, varde in (("lage", 5), ("vad", True), ("gren", None), ("id", ["x"])):
            d = syntetisk()
            d["uppdrag"][0][falt] = varde
            self.assertIn(f"uppdrag[0]: {falt} ska vara en sträng", res.fel_i_form(d), falt)

    def test_mergad_eller_i_drift_utan_fil_nekas(self):
        for status in ("mergad", "i_drift"):
            d = syntetisk()
            d["migrationer"][1]["status"] = status
            fel = res.fel_mot_filer(d, [331, 332])
            self.assertEqual(len(fel), 1, fel)
            self.assertIn(f"migration 333 står som {status} men saknas", fel[0])
            self.assertEqual(res.fel_mot_filer(d, [331, 332, 333]), [])
        self.assertEqual(res.fel_mot_filer(syntetisk(), [331]), [], "reserverad och oppen kräver ingen fil")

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

    def test_driftflodet_provas_bara_mot_reservationen(self):
        d = syntetisk()
        self.assertEqual(res.fel_i_pr(d, "zeus-drift-godkand/kvitto-332-run-1", [332, 333]), [])

    def test_gren_utan_agentprefix_maste_ha_sin_egen_reservation(self):
        """M1b: zeus/, äldre kvittogrenar och andra namn får inte ta ett nummer som är reserverat åt en annan gren."""
        d = syntetisk()
        for gren in ("kvitto-333", "zeus/bygge-1", "fix-x", "claude-x/b"):
            fel = res.fel_i_pr(d, gren, [333])
            self.assertEqual(len(fel), 1, gren)
            self.assertIn("reserverad för claude/b", fel[0])
        d["migrationer"].append({"nummer": 334, "agare": "claude", "gren": "zeus/bygge-1", "pr": None, "syfte": "z",
                                 "status": "reserverad"})
        self.assertEqual(res.fel_i_pr(d, "zeus/bygge-1", [334]), [])

    def test_samma_nummer_tva_ganger_pa_disk_nekas(self):
        """M1a: två filer med samma nummer från 332 fälls, även när numret är reserverat."""
        fel = res.fel_mot_filer(syntetisk(), [331, 331, 332, 333, 333])
        self.assertEqual(fel, ["migration 333 finns 2 gånger i supabase/migrations/ (ett nummer, en fil)"])

    def test_filnamnsmonstret_ar_lika_brett_som_supabase(self):
        """L4: bindestreck, å/ä/ö, mellanslag och .SQL räknas som migrationer."""
        for namn, n in (("337_kort-start.sql", 337), ("337_x.SQL", 337), ("338_städning av ö.sql", 338),
                        ("0339_a.sql", 339), ("332_kort_startunderlag.sql", 332)):
            self.assertEqual(res.migrationsnummer(namn), n, namn)
        for namn in ("README.md", "STATUS.json", "337.sql", "x_337.sql", "337_a.sql.bak"):
            self.assertIsNone(res.migrationsnummer(namn), namn)

    def test_andras_rader_far_inte_byta_agare_eller_gren(self):
        """L5: jämför basens fil med PR:ens. Egna rader och status, pr och syfte på andras rader får ändras."""
        fore = syntetisk()
        efter = copy.deepcopy(fore)
        efter["migrationer"][0]["gren"] = "claude/b"          # 332 ägs av codex
        fel = res.fel_i_andrade_rader(fore, efter, "claude/b")
        self.assertEqual(len(fel), 1)
        self.assertIn("ändrar gren på migration 332, som codex äger", fel[0])
        efter = copy.deepcopy(fore)
        efter["migrationer"][1]["agare"] = "codex"           # 333 ägs av claude
        self.assertIn("ändrar agare på migration 333", " ".join(res.fel_i_andrade_rader(fore, efter, "codex/a")))
        efter = copy.deepcopy(fore)
        del efter["migrationer"][0]
        self.assertIn("tar bort raden för migration 332", " ".join(res.fel_i_andrade_rader(fore, efter, "claude/b")))
        # Gren utan agentprefix äger inga rader.
        efter = copy.deepcopy(fore)
        efter["migrationer"][1]["gren"] = "zeus/x"
        self.assertTrue(res.fel_i_andrade_rader(fore, efter, "zeus/x"))
        # Tillåtet: status, pr och syfte på andras rader, allt på egna rader, och en fil som inte fanns i basen.
        efter = copy.deepcopy(fore)
        efter["migrationer"][0].update(status="mergad", pr=900, syfte="ny text")
        efter["migrationer"][1].update(gren="claude/c")
        self.assertEqual(res.fel_i_andrade_rader(fore, efter, "claude/c"), [])
        self.assertEqual(res.fel_i_andrade_rader(None, efter, "codex/a"), [])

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

    def test_sokvagar_med_a_a_o_och_mellanslag_lases(self):
        """L4: utan -z citerar git sådana namn, och då missas de."""
        m = self.rot / "supabase" / "migrations"
        (m / "337_städning av ö.sql").write_text("-- x\n")
        (m / "338_kort-start.SQL").write_text("-- y\n")
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "pr")
        self.assertEqual(res.tillagda_migrationer(self.rot, "HEAD^1..HEAD"), [337, 338])

    def test_reservationsfilen_i_basen(self):
        self.assertEqual(res.reservationer_i_rev(self.rot, "HEAD^1"), (False, None))   # ingen förälder
        self.assertEqual(res.reservationer_i_rev(self.rot, "HEAD"), (True, None))       # finns inte i basen
        fil = self.rot / "docs" / "zeus" / "RESERVATIONER.json"
        fil.parent.mkdir(parents=True)
        fil.write_text('{"migrationer": []}\n')
        _git(self.rot, "add", "-A")
        _git(self.rot, "commit", "-q", "-m", "fil")
        self.assertEqual(res.reservationer_i_rev(self.rot, "HEAD"), (True, {"migrationer": []}))


if __name__ == "__main__":
    unittest.main()
