"""Nätfria parserprov från #559; ingen Scout-körning eller extern kod hämtas."""
import importlib.util
from pathlib import Path
import unittest


spec = importlib.util.spec_from_file_location(
    "scout_licens", Path(__file__).resolve().parents[1] / "scripts/scout_licens.py")
zs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(zs)


def mit(rad="Copyright (c) 2024 Acme"):
    return zs.MALLAR["MIT"].replace("Copyright (c) <year> <copyright holders>", rad)


def licensfel(text, licenser):
    # Beviset kommer från testets betrodda konfiguration, inte från texten.
    return zs._licensfil_fel(text, licenser, expected_holders=("Acme", "Acme Inc.", "Acme AB"))


class Licensparser(unittest.TestCase):
    def test_unicodevillkor_bevaras_genom_hela_restprovet(self):
        for tillagg in ("仅限非商业用途", "Только для некоммерческого использования",
                        "للاستخدام غير التجاري فقط", "商用利用禁止", "μόνο μη εμπορική χρήση",
                        "केवल गैर व्यावसायिक उपयोग", "☞", "\u0301"):
            for text in (mit() + "\n" + tillagg, tillagg + "\n" + mit()):
                with self.subTest(tillagg=tillagg, fore=text.startswith(tillagg)):
                    self.assertTrue(zs.mallrest(text, {"MIT"}, expected_holders=("Acme",)))
                    self.assertIsNotNone(zs._licensfil_fel(text, {"MIT"}, expected_holders=("Acme",)))

    def test_unicode_bevaras_ocksa_i_lang_rest(self):
        # Utöva mallrest:s längdgräns, som har en separat returväg.
        text = mit() + "\n" + "商业限制 " * 1000
        rest = zs.mallrest(text, {"MIT"}, expected_holders=("Acme",))
        self.assertIn("商业限制", rest)
        self.assertIsNotNone(licensfel(text, {"MIT"}))

    def test_verifierad_unicodeagare_godtas(self):
        for agare in ("Åsa Öberg", "王小明", "Алексей Иванов", "Acme_日本"):
            text = mit("Copyright (c) 2024 " + agare)
            with self.subTest(agare=agare):
                self.assertIsNone(zs._licensfil_fel(text, {"MIT"}, expected_holders=(agare,)))
                self.assertIsNotNone(zs._licensfil_fel(text, {"MIT"}, expected_holders=("Acme",)))

    def test_standardagare_kraver_externt_bevis(self):
        self.assertIsNotNone(zs._licensfil_fel(mit(), {"MIT"}))
        self.assertIsNone(zs._licensfil_fel(mit(), {"MIT"}, expected_holders=("Acme",)))
        self.assertIsNotNone(zs._licensfil_fel(mit(), {"MIT"}, expected_holders=("Beta",)))
        for feltyp in ("Acme", None, ("Acme\nretain author names",), (42,)):
            with self.subTest(feltyp=feltyp):
                self.assertIsNotNone(zs._licensfil_fel(mit(), {"MIT"}, expected_holders=feltyp))

    def test_varje_agare_maste_matcha_helt(self):
        for extra in ("Copyright 2025 Beta", "Copyright 2025 Acme retain author names",
                      "Copyright 2025 Acme provide source", "Copyright 2025 Acme Inc. include Acme banner"):
            self.assertIsNotNone(licensfel(mit() + "\n" + extra, {"MIT"}))
        self.assertIsNone(licensfel(mit() + "\nCopyright 2025 Acme AB", {"MIT"}))

    def test_spdx_marker_far_inte_radera_foregaende_villkor(self):
        self.assertIsNotNone(licensfel(mit() + "\nretain author names SPDX-License-Identifier: MIT", {"MIT"}))

    def test_andrad_inbyggd_mall_kraver_agarbevis(self):
        text = zs.MALLAR["WTFPL"].replace("Sam Hocevar", "Acme retain author names")
        self.assertIsNotNone(zs._licensfil_fel(text, {"WTFPL"}))
        self.assertIsNotNone(licensfel(text, {"WTFPL"}))

    def test_oforandrade_mallar_godtas(self):
        for spdx, text in zs.MALLAR.items():
            with self.subTest(spdx=spdx):
                self.assertEqual(zs.mallrest(text, {spdx}), [])
                self.assertIsNone(licensfel(text, {spdx}))

    def test_vanliga_copyright_rader_godtas(self):
        for rad in ("Copyright (c) 2024 Acme", "Copyright 2019-2024 Acme Inc.",
                    "Copyright © 2024 Acme AB", "(c) 2024 Acme", "© 2024 Acme",
                    "Copyright (c) 2024 Acme Inc. All rights reserved."):
            with self.subTest(rad=rad):
                self.assertIsNone(licensfel(mit(rad), {"MIT"}))

    def test_qodo_attribution_strip_nekas(self):
        rad = "Copyright (c) 2024 Acme attribution obligation: display Acme branding"
        self.assertTrue(zs.mallrest(mit(rad), {"MIT"}))
        self.assertIsNotNone(licensfel(mit(rad), {"MIT"}))

    def test_villkor_pa_copyright_raden_nekas(self):
        # Tidigare negativa sonder behålls tillsammans med Qodos brandingfall.
        for tillagg in (", no commercial use", " not for resale", ". Personal use only.",
                        " attribution obligation: display Acme branding", " attribution obligation",
                        " retain author names", " preserve author names", " mention Acme everywhere",
                        " provide source", " include Acme banner", " All rights reserved forever",
                        " display Acme branding", " credit Acme", " advertising clause",
                        " acknowledgement requested", ": show Acme logo", "; preserve attribution"):
            with self.subTest(tillagg=tillagg):
                self.assertIsNotNone(licensfel(mit("Copyright (c) 2024 Acme" + tillagg), {"MIT"}))

    def test_korta_tillagg_i_licensfilen_nekas(self):
        for tillagg in ("No commercial use", "No commercial use.", "Not for resale", "No military use",
                        "Display Acme branding", "Credit Acme"):
            with self.subTest(tillagg=tillagg):
                self.assertIsNotNone(licensfel(mit() + "\n" + tillagg, {"MIT"}))

    def test_tidigare_mallrestfall_behalls(self):
        for text in (mit().replace("MIT License", "The MIT License (MIT)"),
                     "SPDX-License-Identifier: MIT\n" + mit(), mit().replace("\n", "\r\n")):
            self.assertIsNone(licensfel(text, {"MIT"}))
        tillagg = "No commercial use."
        for spdx, text in zs.MALLAR.items():
            for med in (text + "\n" + tillagg, tillagg + "\n" + text):
                with self.subTest(spdx=spdx):
                    self.assertIsNotNone(licensfel(med, {spdx}))
        self.assertIsNotNone(licensfel(mit(
            "Copyright (c) 2024 Acme, not for use by any company with more than ten employees"), {"MIT"}))

    def test_normaliserade_villkor_nekas(self):
        for tillagg in (" attribution obligation： display Acme branding",
                        " attri\u200bbution obligation: display Acme branding",
                        " ATTRIBUTION OBLIGATION: DISPLAY ACME BRANDING"):
            with self.subTest(tillagg=tillagg):
                self.assertIsNotNone(licensfel(mit("Copyright (c) 2024 Acme" + tillagg), {"MIT"}))

    def test_vanliga_apache_notiser_godtas(self):
        for text in ("fastlib\nCopyright 2019-2024 Acme Inc.\n\nThis product includes software developed at Acme.",
                     "Copyright 2019 Acme Inc.\nCopyright 2020 Beta AB"):
            self.assertIsNone(zs.notis_fel(text, "fastlib", expected_holders=("Acme", "Acme Inc.", "Beta AB")))

    def test_notice_villkor_nekas(self):
        for text in ("Copyright 2024 Acme attribution obligation: display Acme branding",
                     "Copyright 2024 Acme credit Acme", "Copyright 2024 Acme: show Acme logo",
                     "Redistribution requires prior written permission from Acme Inc.",
                     "Not for commercial use.", "Ask Acme before sharing this code.",
                     "Copyright 2024 Acme Inc, no redistribution without permission",
                     "Fastlib\nDisplay Acme branding"):
            with self.subTest(text=text):
                self.assertIsNotNone(zs.notis_fel(text, "fastlib", expected_holders=("Acme", "Acme Inc.", "Beta AB")))

    def test_notice_far_inte_gissa_agare_eller_fortsattning(self):
        self.assertIsNotNone(zs.notis_fel("Copyright 2024 Acme", "fastlib"))
        for rad in ("Copyright 2024 Acme retain author names", "Copyright 2024 Acme provide source",
                    "This product includes software developed at Acme retain author names",
                    "This product includes software developed at\nAcme retain author names",
                    "fastlib retain author names", "Copyright 2024 Acme https://example.test/obligation"):
            with self.subTest(rad=rad):
                self.assertIsNotNone(zs.notis_fel(rad, "fastlib", expected_holders=("Acme",)))


if __name__ == "__main__":
    unittest.main()
