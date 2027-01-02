"""Fryst facit i #1243/8309792589. Bara syntetiska data."""
from contextlib import redirect_stdout
from dataclasses import replace
from io import StringIO
import json
import unittest

from cloud.qa_matning import fixture, mat
from scripts.produktrevision import Belagg, Resultat
from scripts.produktrevision_kvitto import main, prova, provkvitto


A = Belagg("00000000-0000-4000-8000-000000000001", "a" * 40, "K3",
           "svar-1", "A", "utan_hjalp", True)
B = replace(A, kalla="svar-2", fall="B")


class Kvittoprov(unittest.TestCase):
    def setUp(self):
        self.k = provkvitto()
        self.webb = self.k["webblasarprov"]
        self.fakta = self.webb["fakta"]
        self.matning = self.fakta["webbprov"]

    def test_ingang(self):
        ut = StringIO()
        with redirect_stdout(ut):
            main()
        data = json.loads(ut.getvalue())
        self.assertIs(data["syntetiskt"], True)
        self.assertEqual(data["bara_teknik"]["status"], "kundmatning_saknas")
        self.assertEqual(data["med_observationer"]["status"], "uppfyllt")

    def test_producent_och_separata_svar(self):
        self.assertIs(self.matning["qa_k3"], True)
        self.assertEqual(prova(self.k, (A, B)), Resultat("uppfyllt", 2, 2, 0, 0))
        nej = replace(B, varde=False)
        self.assertEqual(prova(self.k, (nej, A)), Resultat("ej_uppfyllt", 1, 2, 0, 0))

    def test_andrad_titel_via_ordinarie_producent(self):
        krav = fixture()["u"]["krav"]
        self.assertEqual([k["text"] for k in krav if k["id"] == "K3"],
                         ["HTML-titel / | Zeus [QA fakta.webbprov.qa_k3 = true]"])
        for titel, status in (("Annan", "tekniskt_hinder"), ("Zeus", "uppfyllt")):
            html = f"<html><head><title>{titel}</title></head><body>Zeus</body></html>"
            self.fakta["webbprov"] = mat(krav, 200, html)
            self.assertEqual(prova(self.k, (A, B)).status, status)

    def test_webbfakta_blir_aldrig_svar_eller_affar(self):
        self.fakta.update(betalning=1, markorer={"zeus-bevis-k3": True},
                          utan_hjalp=True, intresse=True, avstamd_ore=20000)
        self.k["besok_id"] = 1
        self.assertEqual(prova(self.k), Resultat("kundmatning_saknas", 0, 0, 0, 0))

    def test_ett_fall_racker_inte(self):
        self.assertEqual(prova(self.k, (A,)), Resultat("ofullstandigt", 1, 1, 0, 0))
        self.assertEqual(prova(self.k, (A, A)), Resultat("ofullstandigt", 1, 1, 0, 0, 1))

    def test_bindning_av_kvitto(self):
        for falt in ("project_id", "order_id", "nyckel", "mergad_sha"):
            for fel in (None, "b" * 40, "a" * 8):
                with self.subTest(falt=falt, fel=fel):
                    k = dict(self.k, **{falt: fel}, head_sha=A.release)
                    self.assertEqual(prova(k, (A, B)), Resultat("fel_avgransning"))

    def test_bindning_av_observation(self):
        for fel in (dict(release="b" * 40), dict(projekt="annat"), dict(krav="K4")):
            with self.subTest(fel=fel):
                self.assertEqual(prova(self.k, (A, replace(B, **fel))).status,
                                 "fel_avgransning")

    def test_saknad_k3_ersatts_inte_av_andra_matningar(self):
        del self.matning["qa_k3"]
        self.assertEqual(prova(self.k, (A, B)), Resultat("ogiltigt_underlag"))
        for fel in (1, "true", None):
            self.matning["qa_k3"] = fel
            self.assertEqual(prova(self.k, (A, B)), Resultat("ogiltigt_underlag"))

    def test_tekniskt_hinder_trots_tva_ja(self):
        for obj, falt, fel in ((self.k, "status", "ofullstandig"),
                               (self.k, "korning", "fel"),
                               (self.webb, "gick", False),
                               (self.matning, "qa_k3", False)):
            with self.subTest(falt=falt):
                sparat = obj[falt]
                obj[falt] = fel
                self.assertEqual(prova(self.k, (A, B)), Resultat("tekniskt_hinder"))
                obj[falt] = sparat

    def test_trasig_struktur(self):
        for fel in (None, [], {"fakta": None}, {"fakta": {"webbprov": []}}):
            self.assertEqual(prova(dict(self.k, webblasarprov=fel), (A, B)),
                             Resultat("ogiltigt_underlag"))

    def test_motsagelse_och_provtrafik(self):
        extra = replace(A, kalla="extra")
        for rad, status in ((replace(extra, varde=False), "motsagelse"),
                            (replace(extra, typ="testtrafik"), "blandad_testtrafik"),
                            (replace(extra, typ="testtrafik", fall="X"), "fel_urval")):
            with self.subTest(status=status):
                self.assertEqual(prova(self.k, (A, B, rad)), Resultat(status))
