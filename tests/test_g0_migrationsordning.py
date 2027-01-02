"""G0 installerar 391 efter X7-basen, sedan 383 och 456 i klonerna."""
from pathlib import Path
import re
import unittest

from scripts import migrationsstatus, zeus_drift_godkand
from tests.db import x7_lage

ROT = Path(__file__).resolve().parents[1]


def sena_migrationer():
    skript = (ROT / "scripts/g0_repokvitto.sh").read_text()
    loop, = re.findall(r"^for nr in ([0-9 ]+); do$", skript, re.M)
    return loop.split()


def fel_i_ordning(sena):
    status = migrationsstatus.las(ROT)
    klon = ["391", "383", "456", *sena]
    bas = [Path(f).name[:3] for f in x7_lage.ordning(str(ROT)) if f != "-"]
    ordning = [nr for nr in bas if nr not in klon] + klon
    # Äldre fixturer i den gemensamma X7-basen har egna installationssteg.
    # Kontrollera alla G0-flyttar och alla migrationer från och med 456.
    fel = []
    installerade = set()
    for nr in ordning:
        for krav in zeus_drift_godkand.forutsattningar(nr, "", status):
            if (nr >= "456" or nr in klon or krav in klon) and krav not in installerade:
                fel.append((nr, krav))
        installerade.add(nr)
    return fel


class G0Ordning(unittest.TestCase):
    def test_kraver_galler_aven_mellan_bas_och_klon(self):
        sena = sena_migrationer()
        self.assertEqual(fel_i_ordning(sena), [])
        self.assertEqual(sena, ["460", "461", "462", "463", "464", "466", "469", "470", "481", "485", "486", "489", "493", "494", "495",
                                "496", "497", "498", "499", "500", "501", "505", "506", "504", "507", "508", "510", "511", "512", "513", "515", "516", "517", "520", "514", "521", "523", "524", "522", "527", "519", "518", "533", "531", "532", "534", "536", "537", "535", "540", "539", "538"])

    def test_516_efter_bank_och_sjalvtester(self):
        sena = sena_migrationer()
        sena.remove("516")
        for krav in ("506", "510"):
            self.assertIn(("516", krav), fel_i_ordning(sena))
            i = sena.index(krav)
            self.assertIn(("516", krav), fel_i_ordning(sena[:i] + ["516"] + sena[i:]))

    def test_504_i_basen_eller_fore_506_faller(self):
        sena = sena_migrationer()
        sena.remove("504")
        fel = fel_i_ordning(sena)
        self.assertIn(("504", "466"), fel)
        self.assertIn(("504", "506"), fel)
        sena.insert(sena.index("506"), "504")
        self.assertIn(("504", "506"), fel_i_ordning(sena))

    def test_510_kraver_456_och_466_i_klonen(self):
        sena = sena_migrationer()
        sena.remove("510")
        fel = fel_i_ordning(sena)
        self.assertIn(("510", "456"), fel)
        self.assertIn(("510", "466"), fel)
        sena.insert(sena.index("466"), "510")
        self.assertIn(("510", "466"), fel_i_ordning(sena))

    def test_481_i_basen_eller_fore_466_faller(self):
        sena = sena_migrationer()
        sena.remove("481")
        self.assertIn(("481", "466"), fel_i_ordning(sena))
        sena.insert(sena.index("466"), "481")
        self.assertIn(("481", "466"), fel_i_ordning(sena))
