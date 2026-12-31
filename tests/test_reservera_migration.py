"""Två fristående byggare mot samma tillfälliga Git-arkiv."""
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest
from unittest.mock import patch

from scripts import reservera_migration as las


class Nummerlas(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        rot = Path(tmp.name)
        self.server = rot / "server.git"
        las.git(rot, "init", "--bare", "-b", "main", str(self.server))
        url = patch.object(las, "URL", str(self.server))
        url.start()
        self.addCleanup(url.stop)
        self.a, self.b = rot / "a", rot / "b"
        for kund, namn in [(self.a, "codex/a"), (self.b, "claude/b")]:
            las.git(rot, "clone", str(self.server), str(kund))
            las.git(kund, "config", "user.name", "Prov")
            las.git(kund, "config", "user.email", "prov@example.invalid")
            if kund == self.a:
                self.skriv(kund, "docs/zeus/RESERVATIONER.json", {"migrationer": [{"nummer": 536}]})
                self.pusha(kund)
            las.git(kund, "checkout", "-b", namn)
            self.rad(kund, namn)
            self.pusha(kund)

    def skriv(self, kund, fil, data):
        path = kund / fil
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data), encoding="utf-8")

    def rad(self, kund, gren, n=534):
        self.skriv(kund, f"{las.RADER}/{n}.json",
                   dict(nummer=n, agare=gren.split("/")[0], gren=gren, syfte="prov", status="reserverad"))

    def pusha(self, kund):
        las.git(kund, "add", ".")
        las.git(kund, "-c", "commit.gpgsign=false", "commit", "-m", "prov")
        las.git(kund, "push", "origin", "HEAD")

    def test_ogiltigt_radformat(self):
        for rad in ([], None, "fel", 534):
            with self.subTest(rad=rad), self.assertRaisesRegex(ValueError, "ogiltig reservationsrad"):
                las.identitet(rad, 534)

    def test_inaktuell_bas_stoppar_fore_push(self):
        las.git(self.b, "checkout", "main")
        self.skriv(self.b, "ny.json", {})
        self.pusha(self.b)
        las.git(self.a, "fetch", "origin", "main")
        with self.assertRaisesRegex(ValueError, "uppdaterad med main"):
            las.reservera(self.a, 534)
        self.assertEqual(las.referenser(self.a, las.LAS + "/*"), {})

    def test_las_lases_fran_servern_i_annan_klon(self):
        sha = las.reservera(self.a, 534)
        rad = las.las_rad(self.b, sha, 534)
        self.assertEqual(las.identitet(rad, 534), ("codex", "codex/a"))
        self.assertEqual(las.git(self.b, "branch", "--show-current"), "claude/b")
        with self.assertRaisesRegex(ValueError, "Ogiltig"):
            las.las_rad(self.b, "fel", 534)

    def test_samtidig_bokning_och_omtag(self):
        start = threading.Barrier(2)
        original = las.git

        def synka(kund, *args):
            if args[0] == "push":
                start.wait(timeout=10)
            return original(kund, *args)

        with patch.object(las, "git", synka), ThreadPoolExecutor(2) as pool:
            jobb = {k: pool.submit(las.reservera, k, 534) for k in (self.a, self.b)}
        vinnare = [k for k, svar in jobb.items() if not svar.exception()]
        self.assertEqual(len(vinnare), 1)
        for kund, svar in jobb.items():
            if kund in vinnare:
                self.assertEqual(las.reservera(kund, 534), svar.result())
            else:
                self.assertIsInstance(svar.exception(), ValueError)
                with self.assertRaisesRegex(ValueError, "redan låst"):
                    las.reservera(kund, 534)

    def test_svar_forsvinner(self):
        original = las.git

        def avbrott(kund, *args):
            resultat = original(kund, *args)
            if args[0] == "push":
                raise subprocess.TimeoutExpired("git", 60)
            return resultat

        with patch.object(las, "git", avbrott):
            self.assertEqual(las.reservera(self.a, 534), original(self.a, "rev-parse", "HEAD"))

    def test_inte_ens_framflyttning_vid_gammal_lasning(self):
        sha = las.reservera(self.a, 534)
        self.rad(self.a, "codex/a", 535)
        self.pusha(self.a)
        ref = f"{las.LAS}/534"
        gamla = las.referenser(self.a, "refs/heads/main", "refs/heads/codex/a")
        with patch.object(las, "referenser", side_effect=[gamla, {ref: sha}]):
            with self.assertRaises(ValueError):
                las.reservera(self.a, 534)
        self.assertEqual(las.referenser(self.a, ref)[ref], sha)

    def test_fel_gren_upptaget_och_sql_i_forvag(self):
        self.rad(self.a, "codex/fel")
        self.rad(self.a, "codex/a", 535)
        self.rad(self.a, "codex/a", 536)
        self.skriv(self.a, "supabase/migrations/535_fel.sql", {})
        self.pusha(self.a)
        for n in (534, 535, 536):
            with self.subTest(n=n), self.assertRaises(ValueError):
                las.reservera(self.a, n)
        self.assertEqual(las.referenser(self.a, las.LAS + "/*"), {})

    def test_pr_kontrollerar_las_aven_nar_bara_sql_tillkommer(self):
        with self.assertRaisesRegex(ValueError, "saknas"):
            las.kontrollera_pr(self.a, "codex/a")
        sha = las.reservera(self.a, 534)
        rad = json.loads(las.git(self.a, "show", f"{sha}:{las.RADER}/534.json"))
        with patch.object(las, "las_rad", return_value=rad) as lasare:
            las.kontrollera_pr(self.a, "codex/a")
            lasare.assert_called_once_with(self.a, sha, 534)
            self.skriv(self.b, "supabase/migrations/534_annans.sql", {})
            self.pusha(self.b)
            with self.assertRaisesRegex(ValueError, "tillhör"):
                las.kontrollera_pr(self.b, "claude/b")

    def test_befintlig_ko_kraver_ingen_natkontakt(self):
        self.skriv(self.a, "supabase/migrations/532_aldre.sql", {})
        self.pusha(self.a)
        with patch.object(las, "referenser") as lasning:
            las.kontrollera_pr(self.a, "codex/a")
            lasning.assert_not_called()

    def test_forslag_ser_andras_las_och_aven_strukna_nummer(self):
        self.assertEqual(las.nasta(self.a), 537)
        self.rad(self.b, "claude/b", 537)
        self.pusha(self.b)
        las.reservera(self.b, 537)
        self.assertEqual(las.nasta(self.a), 538)

    def test_nytt_nummer_i_gammalt_register_nekas(self):
        self.skriv(self.a, "docs/zeus/RESERVATIONER.json", {"migrationer": [{"nummer": 537}]})
        self.pusha(self.a)
        with self.assertRaisesRegex(ValueError, "radfil"):
            las.kontrollera_pr(self.a, "codex/a")


class GemensamReservation(unittest.TestCase):
    @unittest.skipUnless(os.getenv("GITHUB_ACTIONS") == "true"
                         and os.getenv("GITHUB_EVENT_NAME") == "pull_request", "Körs på PR")
    def test_nya_migrationsnummer_har_ratt_las(self):
        las.kontrollera_pr(las.ROT, os.environ["GITHUB_HEAD_REF"])
