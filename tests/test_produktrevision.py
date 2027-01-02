"""Enbart fiktiva indata. Inget projekt, kvitto eller kundkonto läses."""
from dataclasses import replace
import unittest

from scripts.produktrevision import Belagg, Mal, bedom


MAL = Mal("projekt-a", "a" * 40, "resa-1", ("a", "b", "c", "d", "e"), 4)


def rad(kalla, fall, typ, varde):
    return Belagg(MAL.projekt, MAL.release, MAL.krav, kalla, fall, typ, varde)


GRON = rad("webb", "release", "teknik", True)
UTFALL = tuple(rad("protokoll-" + f, f, "utan_hjalp", f != "e") for f in MAL.fall)


class Produktrevision(unittest.TestCase):
    def test_hela_resan_utan_hjalp(self):
        svar = bedom(MAL, (GRON,) + UTFALL)
        self.assertEqual((svar.status, svar.lyckade, svar.uppmatta), ("uppfyllt", 4, 5))

    def test_under_gransen(self):
        rader = (replace(UTFALL[0], varde=False),) + UTFALL[1:]
        self.assertEqual(bedom(MAL, rader).status, "ej_uppfyllt")

    def test_enbart_tekniskt_kvitto(self):
        self.assertEqual(bedom(MAL, (GRON,)).status, "kundmatning_saknas")

    def test_tomt_underlag(self):
        self.assertEqual(bedom(MAL, ()).status, "kundmatning_saknas")

    def test_fel_version_projekt_eller_krav_i_gront_underlag(self):
        for fel in (dict(release="b" * 40), dict(projekt="projekt-b"), dict(krav="resa-2")):
            with self.subTest(fel=fel):
                svar = bedom(MAL, UTFALL + (replace(GRON, **fel),))
                self.assertEqual(svar.status, "fel_avgransning")
                self.assertIsNone(svar.lyckade)

    def test_tekniskt_hinder(self):
        self.assertEqual(bedom(MAL, UTFALL + (replace(GRON, varde=False),)).status,
                         "tekniskt_hinder")

    def test_besok_och_provtrafik(self):
        trafik = (rad("logg", "a", "besok", True), rad("prov", "b", "testtrafik", True))
        self.assertEqual(bedom(MAL, trafik).status, "kundmatning_saknas")

    def test_okant_provfall_stoppar_aven_med_komplett_underlag(self):
        for varde in (True, False):
            prov = (rad("prov", "z", "testtrafik", varde),)
            for rader in (prov + UTFALL, UTFALL + prov):
                with self.subTest(varde=varde, forst=rader[0].typ):
                    svar = bedom(MAL, rader)
                    self.assertEqual(svar.status, "fel_urval")
                    self.assertIsNone(svar.lyckade)

    def test_nekad_testtrafik_ar_inte_ett_prov_eller_kundbevis(self):
        nej = (rad("nej", "a", "testtrafik", False),)
        self.assertEqual(bedom(MAL, nej).status, "kundmatning_saknas")
        self.assertEqual(bedom(MAL, nej + UTFALL), bedom(MAL, UTFALL))
        ja = (rad("ja", "a", "testtrafik", True),)
        for flaggor in (nej + ja, ja + nej):
            self.assertEqual(bedom(MAL, flaggor + UTFALL).status, "blandad_testtrafik")

    def test_besoksloggar_avgor_inte_kundutfallet(self):
        nej = (rad("logg-1", "a", "besok", False),)
        bada = nej + (rad("logg-2", "a", "besok", True),)
        self.assertEqual(bedom(MAL, bada).status, "kundmatning_saknas")
        for logg in (nej, bada):
            self.assertEqual(bedom(MAL, logg + UTFALL), bedom(MAL, UTFALL))

    def test_blandat_prov_och_kundfall(self):
        prov = (rad("prov", "a", "testtrafik", True),)
        for rader in (prov + UTFALL, UTFALL + prov):
            self.assertEqual(bedom(MAL, rader).status, "blandad_testtrafik")

    def test_saknat_fall_trots_fyra_lyckade(self):
        self.assertEqual(bedom(MAL, UTFALL[:-1]).status, "ofullstandigt")

    def test_motsagelse(self):
        for kalla in (UTFALL[0].kalla, "omprov"):
            nej = (replace(UTFALL[0], kalla=kalla, varde=False),)
            for rader in (UTFALL + nej, nej + UTFALL):
                self.assertEqual(bedom(MAL, rader).status, "motsagelse")

    def test_intresse_ar_inte_betalning(self):
        ja = rad("svar", "a", "intresse", True)
        svar = bedom(MAL, (ja,))
        self.assertEqual((svar.intressen, svar.betalningar), (1, 0))
        self.assertEqual(svar.status, "kundmatning_saknas")

    def test_avstamd_betalning_ar_inte_anvandarprov(self):
        kop = rad("avrakning", "b", "avstamd_ore", 1500)
        svar = bedom(MAL, (kop, kop))
        self.assertEqual((svar.status, svar.betalningar), ("kundmatning_saknas", 1))

    def test_ogiltigt_belopp(self):
        for belopp in (True, 0, -1, "1500", 1.5):
            self.assertEqual(bedom(MAL, (rad("x", "a", "avstamd_ore", belopp),)).status,
                             "ogiltigt_underlag")

    def test_dubbletter_fyller_inte_luckor(self):
        kopia = replace(UTFALL[0], kalla="annan-kalla")
        svar = bedom(MAL, UTFALL[:-1] + (UTFALL[0], kopia))
        self.assertEqual((svar.status, svar.uppmatta, svar.dubbletter), ("ofullstandigt", 4, 2))

    def test_kallreferens_far_inte_ateranvandas(self):
        self.assertEqual(bedom(MAL, UTFALL + (replace(UTFALL[0], fall="b"),)).status,
                         "motsagelse")

    def test_negativt_intresse(self):
        svar = bedom(MAL, (rad("svar", "a", "intresse", False),))
        self.assertEqual((svar.intressen, svar.betalningar, svar.uppmatta), (0, 0, 0))

    def test_utanfor_urvalet(self):
        self.assertEqual(bedom(MAL, (replace(UTFALL[0], fall="z"),)).status, "fel_urval")

    def test_ogiltigt_belagg(self):
        for fel in (dict(kalla=" "), dict(typ="okand"), dict(varde=1), dict(fall="")):
            self.assertEqual(bedom(MAL, (replace(UTFALL[0], **fel),)).status, "ogiltigt_underlag")

    def test_ogiltigt_mal(self):
        for fel in (dict(minst=True), dict(minst=0), dict(minst=6), dict(release="main"),
                    dict(fall=("a", "a"), minst=1), dict(fall=()), dict(projekt="")):
            with self.assertRaises(ValueError):
                bedom(replace(MAL, **fel), UTFALL)


if __name__ == "__main__":
    unittest.main()
